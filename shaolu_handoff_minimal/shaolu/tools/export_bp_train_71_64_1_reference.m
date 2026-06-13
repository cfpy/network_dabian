function export_bp_train_71_64_1_reference()
%EXPORT_BP_TRAIN_71_64_1_REFERENCE Generate fixed-point BP reference data.
%
% This script follows the current FPGA forward path:
%   71 inputs -> 64 ReLU hidden units -> 1 linear output.
% It adapts the SGD equations from sgd3/bp/bp_backpropagation.m to the
% linear output used by the lightdata FPGA design.

root_dir = fileparts(fileparts(mfilename('fullpath')));
mem_dir = fullfile(root_dir, 'lightdata_fpga_mem', 'real_0p5km_0dbm_60000');
out_dir = fullfile(root_dir, 'bp_train_71_64_1_project', 'data');

total_tap = 71;
n_hidden = 64;
train_samples = 64;
trace_samples = 4;
data_width = 12;
acc_width = 40;
scale_shift_h = 9;
scale_shift_o = 11;

eta_num = int64(1);
eta_den = int64(10);
l2_q30 = int64(round((0.1 * 0.6 / 60000) * 2^30));
l2_shift = 30;

if ~exist(out_dir, 'dir')
    mkdir(out_dir);
end

required = {'w1.mem', 'w2.mem', 'b1.mem', 'b2.mem', 'x_valid.mem', 'y_valid.mem'};
for k = 1:numel(required)
    path = fullfile(mem_dir, required{k});
    if ~exist(path, 'file')
        error('Missing source mem file: %s', path);
    end
end

w1 = read_signed_mem(fullfile(mem_dir, 'w1.mem'), data_width);
w2 = read_signed_mem(fullfile(mem_dir, 'w2.mem'), data_width);
b1 = read_signed_mem(fullfile(mem_dir, 'b1.mem'), data_width);
b2 = read_signed_mem(fullfile(mem_dir, 'b2.mem'), data_width);
x_all = read_signed_mem(fullfile(mem_dir, 'x_valid.mem'), data_width);
y_all = read_unsigned_mem(fullfile(mem_dir, 'y_valid.mem'), 2);
x_lines = read_mem_lines(fullfile(mem_dir, 'x_valid.mem'));

assert(numel(w1) == total_tap * n_hidden, 'Unexpected w1 row count.');
assert(numel(w2) == n_hidden, 'Unexpected w2 row count.');
assert(numel(b1) == n_hidden, 'Unexpected b1 row count.');
assert(numel(b2) == 1, 'Unexpected b2 row count.');
assert(numel(x_all) >= total_tap * train_samples, 'Not enough x_valid samples.');
assert(numel(y_all) >= train_samples, 'Not enough y_valid samples.');

x_train = reshape(x_all(1:total_tap * train_samples), total_tap, train_samples);
y_train = y_all(1:train_samples);

w1_init = w1;
w2_init = w2;
b1_init = b1;
b2_init = b2;

write_signed_mem(fullfile(out_dir, 'w1_init.mem'), w1_init, data_width);
write_signed_mem(fullfile(out_dir, 'w2_init.mem'), w2_init, data_width);
write_signed_mem(fullfile(out_dir, 'b1_init.mem'), b1_init, data_width);
write_signed_mem(fullfile(out_dir, 'b2_init.mem'), b2_init, data_width);
write_x_train_packed(fullfile(out_dir, 'x_train_packed.mem'), x_lines, total_tap, train_samples);
write_unsigned_mem(fullfile(out_dir, 'y_train.mem'), y_train, 2);

trace_output = zeros(trace_samples, 1, 'int64');
trace_delta2 = zeros(trace_samples, 1, 'int64');
trace_w2_0 = zeros(trace_samples, 1, 'int64');
trace_b2 = zeros(trace_samples, 1, 'int64');
trace_w1_0 = zeros(trace_samples, 1, 'int64');

mse_before = int64(0);
mse_after = int64(0);

for sample_idx = 1:train_samples
    x = x_train(:, sample_idx);
    y_class = int64(y_train(sample_idx));

    [hidden, z1, output_q] = forward_fixed(x, w1, w2, b1, b2, ...
        total_tap, n_hidden, scale_shift_h, scale_shift_o, data_width, acc_width);
    target_q = y_class * 16;
    delta2 = int64(output_q) - target_q;
    mse_before = mse_before + delta2 * delta2;

    old_w2 = w2;
    back_base = zeros(n_hidden, 1, 'int64');

    b2_update = round_div_signed(delta2 * eta_num, eta_den);
    b2(1) = sat_signed(b2(1) - b2_update, data_width);

    for h = 1:n_hidden
        if z1(h) > 0
            back_base(h) = old_w2(h) * delta2;
        else
            back_base(h) = int64(0);
        end

        w2_l2 = l2_decay(old_w2(h), l2_q30, l2_shift);
        w2_update = round_div_signed(delta2 * hidden(h) * eta_num, int64(8) * eta_den);
        w2(h) = sat_signed(old_w2(h) - w2_l2 - w2_update, data_width);

        b1_update = round_div_signed(back_base(h) * eta_num, int64(32) * eta_den);
        b1(h) = sat_signed(b1(h) - b1_update, data_width);
    end

    for h = 1:n_hidden
        for tap = 1:total_tap
            idx = (h - 1) * total_tap + tap;
            w1_l2 = l2_decay(w1(idx), l2_q30, l2_shift);
            w1_update = round_div_signed(back_base(h) * x(tap) * eta_num, int64(4096) * eta_den);
            w1(idx) = sat_signed(w1(idx) - w1_l2 - w1_update, data_width);
        end
    end

    if sample_idx <= trace_samples
        trace_output(sample_idx) = output_q;
        trace_delta2(sample_idx) = delta2;
        trace_w2_0(sample_idx) = w2(1);
        trace_b2(sample_idx) = b2(1);
        trace_w1_0(sample_idx) = w1(1);
    end

    [~, ~, output_after] = forward_fixed(x, w1, w2, b1, b2, ...
        total_tap, n_hidden, scale_shift_h, scale_shift_o, data_width, acc_width);
    delta_after = int64(output_after) - target_q;
    mse_after = mse_after + delta_after * delta_after;
end

write_signed_mem(fullfile(out_dir, 'w1_expected.mem'), w1, data_width);
write_signed_mem(fullfile(out_dir, 'w2_expected.mem'), w2, data_width);
write_signed_mem(fullfile(out_dir, 'b1_expected.mem'), b1, data_width);
write_signed_mem(fullfile(out_dir, 'b2_expected.mem'), b2, data_width);
write_signed_mem(fullfile(out_dir, 'trace_output_before.mem'), trace_output, 16);
write_signed_mem(fullfile(out_dir, 'trace_delta2.mem'), trace_delta2, 16);
write_signed_mem(fullfile(out_dir, 'trace_w2_0_after.mem'), trace_w2_0, data_width);
write_signed_mem(fullfile(out_dir, 'trace_b2_after.mem'), trace_b2, data_width);
write_signed_mem(fullfile(out_dir, 'trace_w1_0_after.mem'), trace_w1_0, data_width);

summary_path = fullfile(out_dir, 'reference_summary.txt');
fid = fopen(summary_path, 'w');
if fid < 0
    error('Failed to write summary: %s', summary_path);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, 'source_mem_dir=%s\n', mem_dir);
fprintf(fid, 'train_samples=%d\n', train_samples);
fprintf(fid, 'trace_samples=%d\n', trace_samples);
fprintf(fid, 'total_tap=%d\n', total_tap);
fprintf(fid, 'n_hidden=%d\n', n_hidden);
fprintf(fid, 'data_width=%d\n', data_width);
fprintf(fid, 'acc_width=%d\n', acc_width);
fprintf(fid, 'scale_shift_h=%d\n', scale_shift_h);
fprintf(fid, 'scale_shift_o=%d\n', scale_shift_o);
fprintf(fid, 'eta_num=%d\n', eta_num);
fprintf(fid, 'eta_den=%d\n', eta_den);
fprintf(fid, 'lambda=0.6\n');
fprintf(fid, 'n=60000\n');
fprintf(fid, 'l2_q30=%d\n', l2_q30);
fprintf(fid, 'mse_before_sum=%d\n', mse_before);
fprintf(fid, 'mse_after_sum=%d\n', mse_after);
fprintf(fid, 'w1_rows=%d\n', numel(w1));
fprintf(fid, 'w2_rows=%d\n', numel(w2));
fprintf(fid, 'b1_rows=%d\n', numel(b1));
fprintf(fid, 'b2_rows=%d\n', numel(b2));

fprintf('BP reference data written to %s\n', out_dir);
fprintf('mse_before_sum=%d mse_after_sum=%d\n', mse_before, mse_after);
end

function [hidden, z1, output_q] = forward_fixed(x, w1, w2, b1, b2, total_tap, n_hidden, scale_shift_h, scale_shift_o, data_width, acc_width)
hidden = zeros(n_hidden, 1, 'int64');
z1 = zeros(n_hidden, 1, 'int64');

for h = 1:n_hidden
    acc = int64(0);
    for tap = 1:total_tap
        idx = (h - 1) * total_tap + tap;
        acc = acc + x(tap) * w1(idx);
    end
    scaled = round_shift_signed(acc, scale_shift_h);
    linear = sat_signed(scaled + b1(h), data_width);
    z1(h) = linear;
    if linear < 0
        hidden(h) = int64(0);
    else
        hidden(h) = linear;
    end
end

acc2 = int64(0);
for h = 1:n_hidden
    acc2 = acc2 + hidden(h) * w2(h);
end
scaled2 = round_shift_signed(acc2, scale_shift_o);
output_q = sat_signed(scaled2 + b2(1), data_width);

unused = acc_width; %#ok<NASGU>
end

function lines = read_mem_lines(path)
fid = fopen(path, 'r');
if fid < 0
    error('Failed to open %s', path);
end
cleanup = onCleanup(@() fclose(fid));
lines = {};
while true
    line = fgetl(fid);
    if ~ischar(line)
        break;
    end
    line = strtrim(line);
    if ~isempty(line)
        lines{end + 1, 1} = line; %#ok<AGROW>
    end
end
end

function values = read_signed_mem(path, width)
lines = read_mem_lines(path);
values = zeros(numel(lines), 1, 'int64');
limit = int64(2^width);
sign_bit = int64(2^(width - 1));
for i = 1:numel(lines)
    u = int64(bin2dec(lines{i}));
    if u >= sign_bit
        values(i) = u - limit;
    else
        values(i) = u;
    end
end
end

function values = read_unsigned_mem(path, width)
lines = read_mem_lines(path);
values = zeros(numel(lines), 1, 'int64');
max_value = 2^width - 1;
for i = 1:numel(lines)
    values(i) = int64(bin2dec(lines{i}));
    if values(i) < 0 || values(i) > max_value
        error('Unsigned value out of range in %s line %d', path, i);
    end
end
end

function write_x_train_packed(path, x_lines, total_tap, train_samples)
fid = fopen(path, 'w');
if fid < 0
    error('Failed to open %s', path);
end
cleanup = onCleanup(@() fclose(fid));
for sample_idx = 1:train_samples
    first = (sample_idx - 1) * total_tap + 1;
    group = x_lines(first:first + total_tap - 1);
    for k = numel(group):-1:1
        fprintf(fid, '%s', group{k});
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

function q = round_shift_signed(v, shift_bits)
v = int64(v);
if shift_bits <= 0
    q = v;
    return;
end
offset = bitshift(int64(1), shift_bits - 1);
if v >= 0
    q = bitshift(v + offset, -shift_bits);
else
    q = -bitshift(abs(v) + offset, -shift_bits);
end
end

function q = round_div_signed(v, denom)
v = int64(v);
denom = int64(denom);
recip_shift = 56;
switch double(denom)
    case 10
        reciprocal_q56 = 7205759403792794;
        offset = int64(5);
    case 80
        reciprocal_q56 = 900719925474099;
        offset = int64(40);
    case 320
        reciprocal_q56 = 225179981368525;
        offset = int64(160);
    case 40960
        reciprocal_q56 = 1759218604442;
        offset = int64(20480);
    otherwise
        reciprocal_q56 = round(2^recip_shift / double(denom));
        offset = idivide(denom, int64(2), 'floor');
end
if v >= 0
    abs_rounded = v + offset;
    q_abs = floor(double(abs_rounded) * double(reciprocal_q56) / 2^recip_shift);
    q = int64(q_abs);
else
    abs_rounded = abs(v) + offset;
    q_abs = floor(double(abs_rounded) * double(reciprocal_q56) / 2^recip_shift);
    q = -int64(q_abs);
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

function q = l2_decay(w, l2_q30, l2_shift)
q = round_shift_signed(int64(w) * int64(l2_q30), l2_shift);
end
