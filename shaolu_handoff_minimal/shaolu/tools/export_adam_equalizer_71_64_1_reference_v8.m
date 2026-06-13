function export_adam_equalizer_71_64_1_reference_v8(mode)
%EXPORT_ADAM_EQUALIZER_71_64_1_REFERENCE_v8
% Prepare full-scale Adam v8 memory files and a smaller smoke dataset.
%
% mode:
%   'full'  - 10000-point training window coverage and full validation stream
%   'smoke' - compact dataset for fast RTL simulation

if nargin < 1
    mode = 'smoke';
end

clc;

script_dir = fileparts(mfilename('fullpath'));
root_dir = fileparts(script_dir);
data_path = fullfile(root_dir, 'lightdata', 'realdata', 'data', ...
    'matlab_pam4_data_0.5km_128G_0dbm.mat');

cfg = struct();
cfg.pre_tap = 35;
cfg.pos_tap = 35;
cfg.main_tap = 1;
cfg.total_tap = cfg.pre_tap + cfg.main_tap + cfg.pos_tap;
cfg.n_hidden = 64;
cfg.batch_size = 512;
cfg.train_points = 10000;
cfg.train_windows = cfg.train_points - cfg.total_tap + 1;
cfg.test_points = 200000;
cfg.valid_windows = cfg.test_points;
cfg.num_epochs = 200;
cfg.seed = 20260518;
cfg.eta = 0.001;
cfg.eta_shift = 16;
cfg.eta_q_w = int64(round(cfg.eta * 256 * 2^cfg.eta_shift));
cfg.eta_q_b1 = int64(round(cfg.eta * 128 * 2^cfg.eta_shift));
cfg.eta_q_b2 = int64(round(cfg.eta * 16 * 2^cfg.eta_shift));
cfg.bias_corr_shift = 16;
cfg.master_shift = 16;
cfg.valid_interval = 10;
cfg.lr_patience = 3;
cfg.max_lr_decays = 4;

if strcmpi(mode, 'full')
    out_dir = fullfile(root_dir, 'adam_equalizer_71_64_1_project', 'data_v8_full');
    cfg.num_batches = ceil(cfg.train_windows / cfg.batch_size);
    cfg.last_batch_size = cfg.train_windows - (cfg.num_batches - 1) * cfg.batch_size;
    cfg.train_samples = cfg.train_windows;
    cfg.valid_subset_samples = 8192;
    cfg.valid_full_samples = cfg.valid_windows;
elseif strcmpi(mode, 'smoke')
    out_dir = fullfile(root_dir, 'adam_equalizer_71_64_1_project', 'data_v8_smoke');
    cfg.num_epochs = 4;
    cfg.num_batches = 2;
    cfg.train_samples = 1024;
    cfg.last_batch_size = 512;
    cfg.valid_interval = 1;
    cfg.lr_patience = 1;
    cfg.max_lr_decays = 1;
    cfg.valid_subset_samples = 1024;
    cfg.valid_full_samples = 2048;
else
    error('Unknown mode: %s', mode);
end
cfg.max_updates = cfg.num_epochs * cfg.num_batches;

q = struct();
q.input_scale = 1/256;
q.w1_scale = 1/256;
q.w2_scale = 1/256;
q.b1_scale = 1/128;
q.b2_scale = 1/16;
q.input_width = 12;
q.weight_width = 12;
q.bias_width = 12;
q.state_width = 32;

fprintf('MODE=%s\n', mode);
fprintf('DATA_PATH=%s\n', data_path);
if ~exist(data_path, 'file')
    error('Dataset not found: %s', data_path);
end
if ~exist(out_dir, 'dir')
    mkdir(out_dir);
end

S = load(data_path);
rx = double(S.x1(:)).';
labels_raw = double(S.prbs(:)).';
if numel(rx) ~= 458752 || numel(labels_raw) ~= 458752
    error('Unexpected dataset length.');
end
if ~isequal(unique(labels_raw(:)).', [-3 -1 1 3])
    error('prbs must contain only -3/-1/1/3.');
end

[x_win, y_raw] = build_windows(rx, labels_raw, cfg);
if strcmpi(mode, 'full')
    train_start = 1;
    valid_start = cfg.train_points + 1;
else
    train_start = 1;
    valid_start = cfg.train_samples + 1;
end

if size(x_win, 2) < valid_start + cfg.valid_full_samples - 1
    error('Not enough windows for requested mode.');
end

x_train = x_win(:, train_start:train_start + cfg.train_samples - 1);
y_train = int64(raw_to_symbol(y_raw(train_start:train_start + cfg.train_samples - 1)));
x_valid_full = x_win(:, valid_start:valid_start + cfg.valid_full_samples - 1);
y_valid_full = int64(raw_to_symbol(y_raw(valid_start:valid_start + cfg.valid_full_samples - 1)));
x_valid_subset = x_valid_full(:, 1:cfg.valid_subset_samples);
y_valid_subset = y_valid_full(1:cfg.valid_subset_samples);

rng(cfg.seed, 'twister');
w1_f = 0.1 * (rand(cfg.n_hidden, cfg.total_tap) - 0.5);
w2_f = 0.1 * (rand(1, cfg.n_hidden) - 0.5);
b1_f = zeros(cfg.n_hidden, 1);
b2_f = 0;

x_train_q = quantize_signed(x_train, q.input_scale, q.input_width);
x_valid_subset_q = quantize_signed(x_valid_subset, q.input_scale, q.input_width);
x_valid_full_q = quantize_signed(x_valid_full, q.input_scale, q.input_width);
w1_q = quantize_signed(w1_f, q.w1_scale, q.weight_width);
w2_q = quantize_signed(w2_f(:), q.w2_scale, q.weight_width);
b1_q = quantize_signed(b1_f, q.b1_scale, q.bias_width);
b2_q = quantize_signed(b2_f, q.b2_scale, q.bias_width);

write_signed_mem(fullfile(out_dir, 'w1_init.mem'), reshape(w1_q.', [], 1), q.weight_width);
write_signed_mem(fullfile(out_dir, 'w2_init.mem'), w2_q(:), q.weight_width);
write_signed_mem(fullfile(out_dir, 'b1_init.mem'), b1_q(:), q.bias_width);
write_signed_mem(fullfile(out_dir, 'b2_init.mem'), b2_q(:), q.bias_width);
write_x_matrix_packed(fullfile(out_dir, 'x_train_packed.mem'), x_train_q, cfg.total_tap, cfg.train_samples, q.input_width);
write_unsigned_mem(fullfile(out_dir, 'y_train.mem'), y_train, 2);
write_x_matrix_packed(fullfile(out_dir, 'x_valid_subset_packed.mem'), x_valid_subset_q, cfg.total_tap, cfg.valid_subset_samples, q.input_width);
write_unsigned_mem(fullfile(out_dir, 'y_valid_subset.mem'), y_valid_subset, 2);
write_x_matrix_packed(fullfile(out_dir, 'x_valid_full_packed.mem'), x_valid_full_q, cfg.total_tap, cfg.valid_full_samples, q.input_width);
write_unsigned_mem(fullfile(out_dir, 'y_valid_full.mem'), y_valid_full, 2);
write_bias_correction_mem(fullfile(out_dir, 'beta1_corr_q16.mem'), cfg.max_updates, 0.9, cfg.bias_corr_shift);
write_bias_correction_mem(fullfile(out_dir, 'beta2_corr_q16.mem'), cfg.max_updates, 0.999, cfg.bias_corr_shift);

summary_path = fullfile(out_dir, 'reference_summary_v8.txt');
fid = fopen(summary_path, 'w');
if fid < 0
    error('Failed to write %s', summary_path);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, 'mode=%s\n', mode);
fprintf(fid, 'source_data=%s\n', data_path);
fprintf(fid, 'algorithm_source=lightdata/realdata/code/ber_pam4_nneq_adam_hard.m,adam.m\n');
fprintf(fid, 'train_points=%d\n', cfg.train_points);
fprintf(fid, 'train_windows=%d\n', cfg.train_windows);
fprintf(fid, 'train_samples_used=%d\n', cfg.train_samples);
fprintf(fid, 'test_points=%d\n', cfg.test_points);
fprintf(fid, 'valid_subset_samples=%d\n', cfg.valid_subset_samples);
fprintf(fid, 'valid_full_samples=%d\n', cfg.valid_full_samples);
fprintf(fid, 'batch_size=%d\n', cfg.batch_size);
fprintf(fid, 'num_batches=%d\n', cfg.num_batches);
fprintf(fid, 'last_batch_size=%d\n', cfg.last_batch_size);
fprintf(fid, 'num_epochs=%d\n', cfg.num_epochs);
fprintf(fid, 'max_updates=%d\n', cfg.max_updates);
fprintf(fid, 'eta=%0.12g\n', cfg.eta);
fprintf(fid, 'eta_q_w=%d\n', cfg.eta_q_w);
fprintf(fid, 'eta_q_b1=%d\n', cfg.eta_q_b1);
fprintf(fid, 'eta_q_b2=%d\n', cfg.eta_q_b2);
fprintf(fid, 'bias_correction_q_shift=%d\n', cfg.bias_corr_shift);
fprintf(fid, 'master_shift=%d\n', cfg.master_shift);
fprintf(fid, 'valid_interval=%d\n', cfg.valid_interval);
fprintf(fid, 'lr_patience=%d\n', cfg.lr_patience);
fprintf(fid, 'max_lr_decays=%d\n', cfg.max_lr_decays);
fprintf(fid, 'best_model_policy=save 12-bit inference weights when subset valid bit errors improve\n');
fprintf(fid, 'master_weight_policy=32-bit signed Q16 residual parameter, initialized as 12-bit weight << 16\n');
fprintf(fid, 'full_training_runtime_note=Use RTL parameters in Adam_Equalizer_Top_v8; full 200-epoch RTL simulation is expected to be long.\n');
fprintf(fid, 'validation_stream_note=Subset validation drives early stop; full validation is streamed after best restore.\n');
fprintf(fid, 'x_train_packed_rows=%d\n', cfg.train_samples);
fprintf(fid, 'x_valid_subset_packed_rows=%d\n', cfg.valid_subset_samples);
fprintf(fid, 'x_valid_full_packed_rows=%d\n', cfg.valid_full_samples);
fprintf(fid, 'w1_rows=%d\n', cfg.total_tap * cfg.n_hidden);
fprintf(fid, 'w2_rows=%d\n', cfg.n_hidden);
fprintf(fid, 'b1_rows=%d\n', cfg.n_hidden);
fprintf(fid, 'b2_rows=1\n');
fprintf(fid, 'DONE\n');

fprintf('ADAM v8 %s data written to %s\n', mode, out_dir);
fprintf('train_samples=%d valid_subset=%d valid_full=%d num_epochs=%d num_batches=%d max_updates=%d\n', ...
    cfg.train_samples, cfg.valid_subset_samples, cfg.valid_full_samples, cfg.num_epochs, cfg.num_batches, cfg.max_updates);
fprintf('DONE\n');
end

function [x_win, y_win] = build_windows(rx, labels_raw, cfg)
num_windows = numel(rx) - cfg.total_tap + 1;
x_win = zeros(cfg.total_tap, num_windows);
for tap = 1:cfg.total_tap
    x_win(tap, :) = rx(tap:tap + num_windows - 1);
end
center = cfg.pre_tap + 1;
y_win = labels_raw(center:center + num_windows - 1);
end

function symbol = raw_to_symbol(raw)
symbol = uint8((double(raw) + 3) / 2);
end

function qv = quantize_signed(x, scale, width)
qv = sat_signed_array(int64(round(double(x) ./ scale)), width);
end

function y = sat_signed_array(x, width)
y = zeros(size(x), 'int64');
for i = 1:numel(x)
    y(i) = sat_signed(x(i), width);
end
end

function q = sat_signed(v, width)
v = int64(v);
vmin = -int64(2^(width - 1));
vmax = int64(2^(width - 1) - 1);
if v > vmax
    q = vmax;
elseif v < vmin
    q = vmin;
else
    q = v;
end
end

function write_x_matrix_packed(path, x_q, total_tap, num_samples, width)
fid = fopen(path, 'w');
if fid < 0
    error('Failed to open %s', path);
end
cleanup = onCleanup(@() fclose(fid));
modulus = int64(2^width);
for sample_idx = 1:num_samples
    for tap = total_tap:-1:1
        v = int64(x_q(tap, sample_idx));
        if v < 0
            u = v + modulus;
        else
            u = v;
        end
        fprintf(fid, '%s', dec2bin(double(u), width));
    end
    fprintf(fid, '\n');
end
end

function write_signed_mem(path, data, width)
fid = fopen(path, 'w');
if fid < 0
    error('Failed to open %s', path);
end
cleanup = onCleanup(@() fclose(fid));
modulus = int64(2^width);
for i = 1:numel(data)
    v = sat_signed(int64(data(i)), width);
    if v < 0
        u = v + modulus;
    else
        u = v;
    end
    fprintf(fid, '%s\n', dec2bin(double(u), width));
end
end

function write_unsigned_mem(path, data, width)
fid = fopen(path, 'w');
if fid < 0
    error('Failed to open %s', path);
end
cleanup = onCleanup(@() fclose(fid));
max_value = int64(2^width - 1);
for i = 1:numel(data)
    v = int64(data(i));
    if v < 0 || v > max_value
        error('Unsigned value out of range while writing %s', path);
    end
    fprintf(fid, '%s\n', dec2bin(double(v), width));
end
end

function write_bias_correction_mem(path, max_updates, beta, shift)
fid = fopen(path, 'w');
if fid < 0
    error('Failed to open %s', path);
end
cleanup = onCleanup(@() fclose(fid));
scale = 2^shift;
for t = 1:max_updates
    recip = uint32(round(scale / (1 - beta^double(t))));
    fprintf(fid, '%s\n', dec2bin(double(recip), 32));
end
end
