function export_adam_equalizer_71_64_1_reference()
%EXPORT_ADAM_EQUALIZER_71_64_1_REFERENCE Generate fixed-point Adam reference.
%
% This is the first hardware-validation version of the lightdata Adam
% equalizer. It uses the same algorithmic shape as lightdata/realdata/code:
%   71 inputs -> 64 Leaky-ReLU hidden units -> 1 linear output -> Adam update.
%
% The goal is not to reproduce a long floating-point MATLAB training run.
% Instead, it exports a deterministic fixed-point mini-batch reference so RTL
% and MATLAB consume exactly the same random initial weights, samples, labels,
% rounding, saturation and update rule.

clc;

script_dir = fileparts(mfilename('fullpath'));
root_dir = fileparts(script_dir);
data_path = fullfile(root_dir, 'lightdata', 'realdata', 'data', ...
    'matlab_pam4_data_0.5km_128G_0dbm.mat');
out_dir = fullfile(root_dir, 'adam_equalizer_71_64_1_project', 'data');

cfg = struct();
cfg.pre_tap = 35;
cfg.pos_tap = 35;
cfg.main_tap = 1;
cfg.total_tap = cfg.pre_tap + cfg.main_tap + cfg.pos_tap;
cfg.n_hidden = 64;
cfg.batch_size = 64;
cfg.trace_samples = 4;
cfg.seed = 20260518;
cfg.leaky_den = int64(100);
cfg.adam_step_q = int64(1);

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
q.scale_shift_1 = 9;
q.scale_shift_2 = 11;

fprintf('DATA_PATH=%s\n', data_path);
if ~exist(data_path, 'file')
    error('Dataset not found: %s', data_path);
end
if ~exist(out_dir, 'dir')
    mkdir(out_dir);
end

S = load(data_path);
if ~isfield(S, 'x1') || ~isfield(S, 'prbs')
    error('Dataset must contain x1 and prbs.');
end

rx = double(S.x1(:)).';
labels_raw = double(S.prbs(:)).';
if numel(rx) ~= 458752
    error('Unexpected x1 length: %d', numel(rx));
end
if numel(labels_raw) ~= 458752
    error('Unexpected prbs length: %d', numel(labels_raw));
end
if ~isequal(unique(labels_raw(:)).', [-3 -1 1 3])
    error('prbs must contain only -3/-1/1/3.');
end

[x_win, y_raw] = build_windows(rx, labels_raw, cfg);
if size(x_win, 2) < cfg.batch_size
    error('Not enough training windows.');
end
x_batch = x_win(:, 1:cfg.batch_size);
y_class = int64(raw_to_symbol(y_raw(1:cfg.batch_size)));

rng(cfg.seed, 'twister');
w1_f = 0.1 * (rand(cfg.n_hidden, cfg.total_tap) - 0.5);
w2_f = 0.1 * (rand(1, cfg.n_hidden) - 0.5);
b1_f = zeros(cfg.n_hidden, 1);
b2_f = 0;

x_q = quantize_signed(x_batch, q.input_scale, q.input_width);
w1_q = quantize_signed(w1_f, q.w1_scale, q.weight_width);
w2_q = quantize_signed(w2_f(:), q.w2_scale, q.weight_width);
b1_q = quantize_signed(b1_f, q.b1_scale, q.bias_width);
b2_q = quantize_signed(b2_f, q.b2_scale, q.bias_width);

w1_init = reshape(w1_q.', [], 1);
w2_init = w2_q(:);
b1_init = b1_q(:);
b2_init = b2_q(:);

write_signed_mem(fullfile(out_dir, 'w1_init.mem'), w1_init, q.weight_width);
write_signed_mem(fullfile(out_dir, 'w2_init.mem'), w2_init, q.weight_width);
write_signed_mem(fullfile(out_dir, 'b1_init.mem'), b1_init, q.bias_width);
write_signed_mem(fullfile(out_dir, 'b2_init.mem'), b2_init, q.bias_width);
write_x_train_packed(fullfile(out_dir, 'x_train_packed.mem'), x_q, cfg, q.input_width);
write_unsigned_mem(fullfile(out_dir, 'y_train.mem'), y_class, 2);

[ref, trace] = run_fixed_adam_batch(x_q, y_class, w1_q, w2_q, b1_q, b2_q, cfg, q);

write_signed_mem(fullfile(out_dir, 'w1_expected.mem'), reshape(ref.w1.', [], 1), q.weight_width);
write_signed_mem(fullfile(out_dir, 'w2_expected.mem'), ref.w2(:), q.weight_width);
write_signed_mem(fullfile(out_dir, 'b1_expected.mem'), ref.b1(:), q.bias_width);
write_signed_mem(fullfile(out_dir, 'b2_expected.mem'), ref.b2(:), q.bias_width);

write_signed_mem(fullfile(out_dir, 'm_w1_expected.mem'), reshape(ref.m_w1.', [], 1), q.state_width);
write_signed_mem(fullfile(out_dir, 'm_w2_expected.mem'), ref.m_w2(:), q.state_width);
write_signed_mem(fullfile(out_dir, 'm_b1_expected.mem'), ref.m_b1(:), q.state_width);
write_signed_mem(fullfile(out_dir, 'm_b2_expected.mem'), ref.m_b2(:), q.state_width);
write_unsigned_mem(fullfile(out_dir, 'v_w1_expected.mem'), reshape(ref.v_w1.', [], 1), q.state_width);
write_unsigned_mem(fullfile(out_dir, 'v_w2_expected.mem'), ref.v_w2(:), q.state_width);
write_unsigned_mem(fullfile(out_dir, 'v_b1_expected.mem'), ref.v_b1(:), q.state_width);
write_unsigned_mem(fullfile(out_dir, 'v_b2_expected.mem'), ref.v_b2(:), q.state_width);

write_signed_mem(fullfile(out_dir, 'trace_output_before.mem'), trace.output_before, 16);
write_signed_mem(fullfile(out_dir, 'trace_delta2.mem'), trace.delta2, 16);
write_signed_mem(fullfile(out_dir, 'trace_hidden0.mem'), trace.hidden0, q.weight_width);

summary_path = fullfile(out_dir, 'reference_summary.txt');
fid = fopen(summary_path, 'w');
if fid < 0
    error('Failed to write %s', summary_path);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, 'source_data=%s\n', data_path);
fprintf(fid, 'algorithm_source=lightdata/realdata/code/ber_pam4_nneq_adam_hard.m,adam.m\n');
fprintf(fid, 'fixed_point_reference=one_batch_first_adam_step\n');
fprintf(fid, 'rng_seed=%d\n', cfg.seed);
fprintf(fid, 'random_init=0.1*(rand-0.5),bias_zero\n');
fprintf(fid, 'total_tap=%d\n', cfg.total_tap);
fprintf(fid, 'n_hidden=%d\n', cfg.n_hidden);
fprintf(fid, 'batch_size=%d\n', cfg.batch_size);
fprintf(fid, 'leaky_relu_negative_divisor=%d\n', cfg.leaky_den);
fprintf(fid, 'adam_step_lsb=%d\n', cfg.adam_step_q);
fprintf(fid, 'adam_first_step_note=m_hat=avg_grad,sqrt_v_hat=abs(avg_grad),update=sign(avg_grad)*adam_step_lsb when avg_grad is nonzero\n');
fprintf(fid, 'x_train_packed_rows=%d\n', cfg.batch_size);
fprintf(fid, 'w1_rows=%d\n', cfg.total_tap * cfg.n_hidden);
fprintf(fid, 'w2_rows=%d\n', cfg.n_hidden);
fprintf(fid, 'b1_rows=%d\n', cfg.n_hidden);
fprintf(fid, 'b2_rows=1\n');
fprintf(fid, 'mse_before_sum=%d\n', ref.mse_before);
fprintf(fid, 'nonzero_grad_w1=%d\n', nnz(ref.m_w1));
fprintf(fid, 'nonzero_grad_w2=%d\n', nnz(ref.m_w2));
fprintf(fid, 'nonzero_grad_b1=%d\n', nnz(ref.m_b1));
fprintf(fid, 'nonzero_grad_b2=%d\n', nnz(ref.m_b2));

fprintf('ADAM reference data written to %s\n', out_dir);
fprintf('mse_before_sum=%d\n', ref.mse_before);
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

function [ref, trace] = run_fixed_adam_batch(x_q, y_class, w1_q, w2_q, b1_q, b2_q, cfg, q)
grad_w1 = zeros(cfg.n_hidden, cfg.total_tap, 'int64');
grad_w2 = zeros(cfg.n_hidden, 1, 'int64');
grad_b1 = zeros(cfg.n_hidden, 1, 'int64');
grad_b2 = int64(0);

trace.output_before = zeros(cfg.trace_samples, 1, 'int64');
trace.delta2 = zeros(cfg.trace_samples, 1, 'int64');
trace.hidden0 = zeros(cfg.trace_samples, 1, 'int64');
ref.mse_before = int64(0);

for sample_idx = 1:cfg.batch_size
    x = x_q(:, sample_idx);
    [hidden, z1, output_q] = forward_fixed(x, w1_q, w2_q, b1_q, b2_q, cfg, q);
    target_q = int64(y_class(sample_idx)) * int64(16);
    delta2 = int64(output_q) - target_q;
    ref.mse_before = ref.mse_before + delta2 * delta2;

    grad_b2 = grad_b2 + delta2;
    for h = 1:cfg.n_hidden
        grad_w2(h) = grad_w2(h) + delta2 * hidden(h);
        back = int64(w2_q(h)) * delta2;
        if z1(h) < 0
            back = round_div_signed(back, cfg.leaky_den);
        end
        grad_b1(h) = grad_b1(h) + back;
        for tap = 1:cfg.total_tap
            grad_w1(h, tap) = grad_w1(h, tap) + back * int64(x(tap));
        end
    end

    if sample_idx <= cfg.trace_samples
        trace.output_before(sample_idx) = output_q;
        trace.delta2(sample_idx) = delta2;
        trace.hidden0(sample_idx) = hidden(1);
    end
end

avg_w1 = round_div_signed_array(grad_w1, int64(cfg.batch_size));
avg_w2 = round_div_signed_array(grad_w2, int64(cfg.batch_size));
avg_b1 = round_div_signed_array(grad_b1, int64(cfg.batch_size));
avg_b2 = round_div_signed(grad_b2, int64(cfg.batch_size));

ref.w1 = apply_adam_first_step(w1_q, avg_w1, q.weight_width, cfg.adam_step_q);
ref.w2 = apply_adam_first_step(w2_q, avg_w2, q.weight_width, cfg.adam_step_q);
ref.b1 = apply_adam_first_step(b1_q, avg_b1, q.bias_width, cfg.adam_step_q);
ref.b2 = apply_adam_first_step(b2_q, avg_b2, q.bias_width, cfg.adam_step_q);

ref.m_w1 = avg_w1;
ref.m_w2 = avg_w2;
ref.m_b1 = avg_b1;
ref.m_b2 = avg_b2;
ref.v_w1 = abs(avg_w1);
ref.v_w2 = abs(avg_w2);
ref.v_b1 = abs(avg_b1);
ref.v_b2 = abs(avg_b2);
end

function [hidden, z1, output_q] = forward_fixed(x, w1_q, w2_q, b1_q, b2_q, cfg, q)
hidden = zeros(cfg.n_hidden, 1, 'int64');
z1 = zeros(cfg.n_hidden, 1, 'int64');
for h = 1:cfg.n_hidden
    acc = int64(0);
    for tap = 1:cfg.total_tap
        acc = acc + int64(w1_q(h, tap)) * int64(x(tap));
    end
    biased = round_shift_signed(acc, q.scale_shift_1) + int64(b1_q(h));
    z = sat_signed(biased, q.weight_width);
    z1(h) = z;
    if z < 0
        hidden(h) = sat_signed(round_div_signed(z, cfg.leaky_den), q.weight_width);
    else
        hidden(h) = z;
    end
end

acc2 = int64(0);
for h = 1:cfg.n_hidden
    acc2 = acc2 + int64(w2_q(h)) * hidden(h);
end
output_q = sat_signed(round_shift_signed(acc2, q.scale_shift_2) + int64(b2_q(1)), q.weight_width);
end

function out = apply_adam_first_step(param, avg_grad, width, step_q)
out = zeros(size(param), 'int64');
for i = 1:numel(param)
    p = int64(param(i));
    g = int64(avg_grad(i));
    if g > 0
        p = p - step_q;
    elseif g < 0
        p = p + step_q;
    end
    out(i) = sat_signed(p, width);
end
end

function qv = quantize_signed(x, scale, width)
qv = sat_signed_array(int64(round(double(x) ./ scale)), width);
end

function out = round_div_signed_array(in, denom)
out = zeros(size(in), 'int64');
for i = 1:numel(in)
    out(i) = round_div_signed(int64(in(i)), denom);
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
offset = idivide(denom, int64(2), 'floor');
if v >= 0
    q = idivide(v + offset, denom, 'floor');
else
    q = -idivide(abs(v) + offset, denom, 'floor');
end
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

function write_x_train_packed(path, x_q, cfg, width)
fid = fopen(path, 'w');
if fid < 0
    error('Failed to open %s', path);
end
cleanup = onCleanup(@() fclose(fid));
modulus = int64(2^width);
for sample_idx = 1:cfg.batch_size
    for tap = cfg.total_tap:-1:1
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
