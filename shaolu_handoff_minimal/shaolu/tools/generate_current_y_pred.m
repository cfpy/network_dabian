function generate_current_y_pred()
%GENERATE_CURRENT_Y_PRED Generate bit-exact MATLAB fixed-point predictions
%for the current 12-bit board memory set under fixed/shinFPGA/mem.

script_dir = fileparts(mfilename('fullpath'));
repo_root = fileparts(script_dir);
mem_dir = fullfile(repo_root, 'fixed', 'shinFPGA', 'mem');
meta_path = fullfile(mem_dir, 'prepare_meta.mat');

if ~exist(meta_path, 'file')
    error('Missing prepare_meta.mat: %s', meta_path);
end

S = load(meta_path);
required = {'x_q', 'w1_q', 'w2_q', 'b1_q', 'b2_q', 'meta'};
for k = 1:numel(required)
    if ~isfield(S, required{k})
        error('prepare_meta.mat is missing %s', required{k});
    end
end

x_q = double(S.x_q);
w1_q = double(S.w1_q);
w2_q = double(S.w2_q);
b1_q = double(S.b1_q(:));
b2_q = double(S.b2_q(:));
meta = S.meta;

num_samples = size(x_q, 2);
main_tap = size(w2_q, 1);

z1_sum = w1_q * x_q;
z1_scaled = round_shift_signed(z1_sum, meta.scale_shift_1);
z1_bias = z1_scaled + b1_q;
hidden_q = max(sat_signed(z1_bias, meta.bit_width.hidden), 0);

z2_sum = w2_q * hidden_q;
z2_scaled = round_shift_signed(z2_sum, meta.scale_shift_2);
z2_bias = z2_scaled + b2_q;
logit_q = sat_signed(z2_bias, meta.bit_width.b2);

y_pred = zeros(main_tap, num_samples);
thr = double(meta.logit_threshold_q);
y_pred(logit_q < -thr) = 0;
y_pred(logit_q >= -thr & logit_q < 0) = 1;
y_pred(logit_q >= 0 & logit_q < thr) = 2;
y_pred(logit_q >= thr) = 3;

y_pred_mem = fullfile(mem_dir, 'y_pred.mem');
y_pred_packed = fullfile(mem_dir, 'y_pred_packed.mem');
write_u2_mem(y_pred_mem, y_pred);
write_u2_packed_mem(y_pred_packed, y_pred);

y_valid_mem = fullfile(mem_dir, 'y_valid.mem');
if exist(y_valid_mem, 'file')
    y_valid = read_u2_mem_matrix(y_valid_mem, main_tap, num_samples);
    lane_diff = (y_pred ~= y_valid);
    first_n = min(1024, num_samples);
    lane_mismatches = nnz(lane_diff);
    lane_mismatches_1024 = nnz(lane_diff(:, 1:first_n));
    sample_mismatches = nnz(any(lane_diff, 1));
    sample_mismatches_1024 = nnz(any(lane_diff(:, 1:first_n), 1));
    fprintf('matlab_y_pred_vs_y_valid_lane_mismatches=%d\n', lane_mismatches);
    fprintf('matlab_y_pred_vs_y_valid_lane_mismatches_first1024=%d\n', lane_mismatches_1024);
    fprintf('matlab_y_pred_vs_y_valid_sample_mismatches=%d\n', sample_mismatches);
    fprintf('matlab_y_pred_vs_y_valid_sample_mismatches_first1024=%d\n', sample_mismatches_1024);
    fprintf('matlab_y_pred_lane_accuracy=%.10f\n', 1 - lane_mismatches / numel(y_valid));
end

fprintf('generated_samples=%d\n', num_samples);
fprintf('generated_outputs_per_sample=%d\n', main_tap);
fprintf('y_pred_mem=%s\n', y_pred_mem);
fprintf('y_pred_packed=%s\n', y_pred_packed);
end

function y = round_shift_signed(x, shift_bits)
if shift_bits <= 0
    y = x;
    return;
end

round_offset = 2^(shift_bits - 1);
y = zeros(size(x));
pos = x >= 0;
y(pos) = floor((x(pos) + round_offset) / 2^shift_bits);
y(~pos) = -floor((abs(x(~pos)) + round_offset) / 2^shift_bits);
end

function y = sat_signed(x, bit_width)
vmin = -2^(bit_width - 1);
vmax = 2^(bit_width - 1) - 1;
y = min(max(x, vmin), vmax);
end

function write_u2_mem(path, data)
fid = fopen(path, 'w');
if fid < 0
    error('Failed to open %s for writing.', path);
end
cleanup = onCleanup(@() fclose(fid));

u = uint8(min(max(round(data(:)), 0), 3));
for i = 1:numel(u)
    fprintf(fid, '%s\n', dec2bin(u(i), 2));
end
end

function write_u2_packed_mem(path, data)
[main_tap, num_samples] = size(data);
fid = fopen(path, 'w');
if fid < 0
    error('Failed to open %s for writing.', path);
end
cleanup = onCleanup(@() fclose(fid));

for sample = 1:num_samples
    line = strings(1, main_tap);
    for k = 1:main_tap
        line(k) = string(dec2bin(uint8(data(k, sample)), 2));
    end
    fprintf(fid, '%s\n', char(strjoin(line(end:-1:1), '')));
end
end

function data = read_u2_mem_matrix(path, main_tap, num_samples)
fid = fopen(path, 'r');
if fid < 0
    error('Failed to open %s for reading.', path);
end
cleanup = onCleanup(@() fclose(fid));

values = zeros(main_tap * num_samples, 1);
idx = 0;
while true
    line = fgetl(fid);
    if ~ischar(line)
        break;
    end
    line = strtrim(line);
    if isempty(line)
        continue;
    end
    idx = idx + 1;
    values(idx) = bin2dec(line);
end

if idx ~= main_tap * num_samples
    error('Unexpected y_valid line count: actual=%d expected=%d', idx, main_tap * num_samples);
end
data = reshape(values, main_tap, num_samples);
end
