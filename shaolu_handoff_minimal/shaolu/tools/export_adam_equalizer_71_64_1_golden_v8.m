function export_adam_equalizer_71_64_1_golden_v8(mode)
%EXPORT_ADAM_EQUALIZER_71_64_1_GOLDEN_V8
% Generate a fixed-point golden reference for Adam v8.
%
% This script models the RTL arithmetic and control policy used by
% Adam_Equalizer_Core_v8.  It is intentionally separate from the floating
% MATLAB training scripts: the output is a bit-level reference for RTL
% simulation, not a floating-point algorithm benchmark.

if nargin < 1
    mode = 'smoke';
end

script_dir = fileparts(mfilename('fullpath'));
root_dir = fileparts(script_dir);
project_dir = fullfile(root_dir, 'adam_equalizer_71_64_1_project');

cfg = struct();
cfg.total_tap = 71;
cfg.n_hidden = 64;
cfg.data_width = 12;
cfg.state_width = 32;
cfg.master_width = 32;
cfg.master_shift = 16;
cfg.batch_size = 512;
cfg.scale_shift_h = 9;
cfg.scale_shift_o = 11;
cfg.leaky_den = 100;
cfg.bias_corr_shift = 16;
cfg.eta_q16_w = 16777;  % round(0.001 * 256 * 2^16)
cfg.eta_q16_b1 = 8389;  % round(0.001 * 128 * 2^16)
cfg.eta_q16_b2 = 1049;  % round(0.001 *  16 * 2^16)

if strcmpi(mode, 'smoke')
    data_dir = fullfile(project_dir, 'data_v8_smoke');
    cfg.num_epochs = 4;
    cfg.num_batches = 2;
    cfg.last_batch_size = 512;
    cfg.train_samples = 1024;
    cfg.valid_subset_samples = 1024;
    cfg.valid_full_samples = 2048;
    cfg.valid_interval = 1;
    cfg.lr_patience = 1;
    cfg.max_lr_decays = 1;
elseif strcmpi(mode, 'full')
    data_dir = fullfile(project_dir, 'data_v8_full');
    cfg.num_epochs = 200;
    cfg.num_batches = 20;
    cfg.last_batch_size = 202;
    cfg.train_samples = 9930;
    cfg.valid_subset_samples = 8192;
    cfg.valid_full_samples = 200000;
    cfg.valid_interval = 10;
    cfg.lr_patience = 3;
    cfg.max_lr_decays = 4;
else
    error('Unknown mode: %s', mode);
end

out_dir = fullfile(data_dir, 'expected');
if ~exist(out_dir, 'dir')
    mkdir(out_dir);
end

fprintf('Generating Adam v8 fixed golden reference: mode=%s\n', mode);

x_train = read_packed_x(fullfile(data_dir, 'x_train_packed.mem'), cfg.total_tap, cfg.data_width);
y_train = read_unsigned_mem(fullfile(data_dir, 'y_train.mem'), 2);
x_valid_subset = read_packed_x(fullfile(data_dir, 'x_valid_subset_packed.mem'), cfg.total_tap, cfg.data_width);
y_valid_subset = read_unsigned_mem(fullfile(data_dir, 'y_valid_subset.mem'), 2);
x_valid_full = read_packed_x(fullfile(data_dir, 'x_valid_full_packed.mem'), cfg.total_tap, cfg.data_width);
y_valid_full = read_unsigned_mem(fullfile(data_dir, 'y_valid_full.mem'), 2);

w1_vec = read_signed_mem(fullfile(data_dir, 'w1_init.mem'), cfg.data_width);
w2 = read_signed_mem(fullfile(data_dir, 'w2_init.mem'), cfg.data_width).';
b1 = read_signed_mem(fullfile(data_dir, 'b1_init.mem'), cfg.data_width).';
b2 = read_signed_mem(fullfile(data_dir, 'b2_init.mem'), cfg.data_width);
b2 = b2(1);
beta1_corr = read_unsigned_mem(fullfile(data_dir, 'beta1_corr_q16.mem'), 32);
beta2_corr = read_unsigned_mem(fullfile(data_dir, 'beta2_corr_q16.mem'), 32);

w1 = reshape(w1_vec, cfg.total_tap, cfg.n_hidden);
master_w1 = sat_master(w1 * 2^cfg.master_shift, cfg);
master_w2 = sat_master(w2 * 2^cfg.master_shift, cfg);
master_b1 = sat_master(b1 * 2^cfg.master_shift, cfg);
master_b2 = sat_master(b2 * 2^cfg.master_shift, cfg);

best_w1 = w1;
best_w2 = w2;
best_b1 = b1;
best_b2 = b2;
best_valid = false;

grad_w1 = zeros(cfg.total_tap, cfg.n_hidden);
grad_w2 = zeros(1, cfg.n_hidden);
grad_b1 = zeros(1, cfg.n_hidden);
grad_b2 = 0;
m_w1 = zeros(cfg.total_tap, cfg.n_hidden);
m_w2 = zeros(1, cfg.n_hidden);
m_b1 = zeros(1, cfg.n_hidden);
m_b2 = 0;
v_w1 = zeros(cfg.total_tap, cfg.n_hidden);
v_w2 = zeros(1, cfg.n_hidden);
v_b1 = zeros(1, cfg.n_hidden);
v_b2 = 0;

epoch_count = 0;
batch_count = 0;
sample_count = 0;
subset_validation_count = 0;
best_bit_error_count = 2^32 - 1;
best_symbol_error_count = 2^32 - 1;
best_epoch = 0;
lr_decay_count = 0;
eta_q16_current = cfg.eta_q16_w;
eta_q16_current_b1 = cfg.eta_q16_b1;
eta_q16_current_b2 = cfg.eta_q16_b2;
early_stop = 0;
epoch_since_valid = 0;
no_improve_count = 0;
mse_accum = 0;
epoch_mse_last = 0;

for epoch_idx = 0:cfg.num_epochs-1
    epoch_mse_work = 0;
    for batch_idx = 0:cfg.num_batches-1
        if batch_idx == cfg.num_batches - 1
            current_batch_size = cfg.last_batch_size;
        else
            current_batch_size = cfg.batch_size;
        end

        grad_w1(:) = 0;
        grad_w2(:) = 0;
        grad_b1(:) = 0;
        grad_b2 = 0;

        first_sample = batch_idx * cfg.batch_size + 1;
        for k = 0:current_batch_size-1
            sample_idx = first_sample + k;
            x = x_train(:, sample_idx).';
            y = y_train(sample_idx);
            [out_q, hidden, z1] = forward_fixed(x, w1, w2, b1, b2, cfg);
            target_q = double(y) * 16;
            delta2 = out_q - target_q;

            mse_accum = mse_accum + double(delta2) * double(delta2);
            epoch_mse_work = epoch_mse_work + double(delta2) * double(delta2);
            grad_b2 = grad_b2 + delta2;
            grad_w2 = grad_w2 + delta2 .* hidden;
            back = w2 .* delta2;
            neg = z1 < 0;
            back(neg) = round_div_signed_const(back(neg), cfg.leaky_den);
            grad_b1 = grad_b1 + back;
            grad_w1 = grad_w1 + x.' * back;
            sample_count = sample_count + 1;
        end

        update_step_idx = epoch_idx * cfg.num_batches + batch_idx + 1;
        [b2, master_b2, m_b2, v_b2] = update_one(b2, master_b2, m_b2, v_b2, ...
            grad_b2, current_batch_size, beta1_corr(update_step_idx), beta2_corr(update_step_idx), eta_q16_current_b2, cfg);
        grad_b2 = 0;
        for h = 1:cfg.n_hidden
            [w2(h), master_w2(h), m_w2(h), v_w2(h)] = update_one(w2(h), master_w2(h), m_w2(h), v_w2(h), ...
                grad_w2(h), current_batch_size, beta1_corr(update_step_idx), beta2_corr(update_step_idx), eta_q16_current, cfg);
            [b1(h), master_b1(h), m_b1(h), v_b1(h)] = update_one(b1(h), master_b1(h), m_b1(h), v_b1(h), ...
                grad_b1(h), current_batch_size, beta1_corr(update_step_idx), beta2_corr(update_step_idx), eta_q16_current_b1, cfg);
        end
        for idx = 1:numel(w1)
            [w1(idx), master_w1(idx), m_w1(idx), v_w1(idx)] = update_one(w1(idx), master_w1(idx), m_w1(idx), v_w1(idx), ...
                grad_w1(idx), current_batch_size, beta1_corr(update_step_idx), beta2_corr(update_step_idx), eta_q16_current, cfg);
        end
        batch_count = batch_count + 1;
    end

    epoch_count = epoch_count + 1;
    epoch_mse_last = epoch_mse_work;

    if epoch_idx == cfg.num_epochs - 1
        break;
    end

    if epoch_since_valid == cfg.valid_interval - 1
        epoch_since_valid = 0;
        [subset_symbol_errors, subset_bit_errors] = validate_fixed(x_valid_subset, y_valid_subset, w1, w2, b1, b2, cfg);
        subset_validation_count = subset_validation_count + 1;
        if ~best_valid || subset_bit_errors < best_bit_error_count
            best_valid = true;
            best_bit_error_count = subset_bit_errors;
            best_symbol_error_count = subset_symbol_errors;
            best_epoch = epoch_count;
            no_improve_count = 0;
            best_w1 = w1;
            best_w2 = w2;
            best_b1 = b1;
            best_b2 = b2;
        else
            if no_improve_count == cfg.lr_patience - 1
                no_improve_count = 0;
                if lr_decay_count < cfg.max_lr_decays
                    lr_decay_count = lr_decay_count + 1;
                    eta_q16_current = floor(eta_q16_current / 2);
                    eta_q16_current_b1 = floor(eta_q16_current_b1 / 2);
                    eta_q16_current_b2 = floor(eta_q16_current_b2 / 2);
                else
                    early_stop = 1;
                    break;
                end
            else
                no_improve_count = no_improve_count + 1;
            end
        end
    else
        epoch_since_valid = epoch_since_valid + 1;
    end
end

% RTL restores the best 12-bit inference weights before final validation.
w1 = best_w1;
w2 = best_w2;
b1 = best_b1;
b2 = best_b2;
master_w1 = sat_master(w1 * 2^cfg.master_shift, cfg);
master_w2 = sat_master(w2 * 2^cfg.master_shift, cfg);
master_b1 = sat_master(b1 * 2^cfg.master_shift, cfg);
master_b2 = sat_master(b2 * 2^cfg.master_shift, cfg);

[valid_symbol_error_count, valid_bit_error_count] = validate_fixed(x_valid_full, y_valid_full, w1, w2, b1, b2, cfg);
valid_checked_count = cfg.valid_full_samples;

write_signed_mem(fullfile(out_dir, 'w1_expected.mem'), w1(:), cfg.data_width);
write_signed_mem(fullfile(out_dir, 'w2_expected.mem'), w2(:), cfg.data_width);
write_signed_mem(fullfile(out_dir, 'b1_expected.mem'), b1(:), cfg.data_width);
write_signed_mem(fullfile(out_dir, 'b2_expected.mem'), b2(:), cfg.data_width);
write_signed_mem(fullfile(out_dir, 'master_w1_expected.mem'), master_w1(:), cfg.master_width);
write_signed_mem(fullfile(out_dir, 'master_w2_expected.mem'), master_w2(:), cfg.master_width);
write_signed_mem(fullfile(out_dir, 'master_b1_expected.mem'), master_b1(:), cfg.master_width);
write_signed_mem(fullfile(out_dir, 'master_b2_expected.mem'), master_b2(:), cfg.master_width);
write_signed_mem(fullfile(out_dir, 'm_w1_expected.mem'), m_w1(:), cfg.state_width);
write_signed_mem(fullfile(out_dir, 'm_w2_expected.mem'), m_w2(:), cfg.state_width);
write_signed_mem(fullfile(out_dir, 'm_b1_expected.mem'), m_b1(:), cfg.state_width);
write_signed_mem(fullfile(out_dir, 'm_b2_expected.mem'), m_b2(:), cfg.state_width);
write_unsigned_mem(fullfile(out_dir, 'v_w1_expected.mem'), v_w1(:), cfg.state_width);
write_unsigned_mem(fullfile(out_dir, 'v_w2_expected.mem'), v_w2(:), cfg.state_width);
write_unsigned_mem(fullfile(out_dir, 'v_b1_expected.mem'), v_b1(:), cfg.state_width);
write_unsigned_mem(fullfile(out_dir, 'v_b2_expected.mem'), v_b2(:), cfg.state_width);
write_signed_mem(fullfile(out_dir, 'best_w1_expected.mem'), best_w1(:), cfg.data_width);
write_signed_mem(fullfile(out_dir, 'best_w2_expected.mem'), best_w2(:), cfg.data_width);
write_signed_mem(fullfile(out_dir, 'best_b1_expected.mem'), best_b1(:), cfg.data_width);
write_signed_mem(fullfile(out_dir, 'best_b2_expected.mem'), best_b2(:), cfg.data_width);

summary_path = fullfile(out_dir, 'golden_summary_v8.txt');
fid = fopen(summary_path, 'w');
if fid < 0
    error('Failed to write %s', summary_path);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, 'mode=%s\n', mode);
fprintf(fid, 'reference_type=RTL fixed-point golden model\n');
fprintf(fid, 'algorithm_relation=Floating MATLAB Adam defines the optimizer family; this golden model defines the bit-level RTL contract.\n');
fprintf(fid, 'train_samples=%d\n', cfg.train_samples);
fprintf(fid, 'num_epochs=%d\n', cfg.num_epochs);
fprintf(fid, 'num_batches=%d\n', cfg.num_batches);
fprintf(fid, 'batch_size=%d\n', cfg.batch_size);
fprintf(fid, 'last_batch_size=%d\n', cfg.last_batch_size);
fprintf(fid, 'valid_subset_samples=%d\n', cfg.valid_subset_samples);
fprintf(fid, 'valid_full_samples=%d\n', cfg.valid_full_samples);
fprintf(fid, 'epoch_count=%d\n', epoch_count);
fprintf(fid, 'batch_count=%d\n', batch_count);
fprintf(fid, 'sample_count=%d\n', sample_count);
fprintf(fid, 'subset_validation_count=%d\n', subset_validation_count);
fprintf(fid, 'valid_checked_count=%d\n', valid_checked_count);
fprintf(fid, 'valid_symbol_error_count=%d\n', valid_symbol_error_count);
fprintf(fid, 'valid_bit_error_count=%d\n', valid_bit_error_count);
fprintf(fid, 'best_symbol_error_count=%d\n', best_symbol_error_count);
fprintf(fid, 'best_bit_error_count=%d\n', best_bit_error_count);
fprintf(fid, 'best_epoch=%d\n', best_epoch);
fprintf(fid, 'lr_decay_count=%d\n', lr_decay_count);
fprintf(fid, 'eta_q16_current=%d\n', eta_q16_current);
fprintf(fid, 'eta_q16_current_b1=%d\n', eta_q16_current_b1);
fprintf(fid, 'eta_q16_current_b2=%d\n', eta_q16_current_b2);
fprintf(fid, 'early_stop=%d\n', early_stop);
fprintf(fid, 'mse_accum=%0.0f\n', mse_accum);
fprintf(fid, 'epoch_mse_last=%0.0f\n', epoch_mse_last);
fprintf(fid, 'w1_rows=%d\n', numel(w1));
fprintf(fid, 'w2_rows=%d\n', numel(w2));
fprintf(fid, 'b1_rows=%d\n', numel(b1));
fprintf(fid, 'b2_rows=1\n');
fprintf(fid, 'status=DONE\n');

fprintf('Golden summary written: %s\n', summary_path);
fprintf('epoch_count=%d sample_count=%d subset_validations=%d early_stop=%d lr_decay=%d final_bit_errors=%d\n', ...
    epoch_count, sample_count, subset_validation_count, early_stop, lr_decay_count, valid_bit_error_count);
fprintf('DONE\n');
end

function [out_q, hidden, z1] = forward_fixed(x, w1, w2, b1, b2, cfg)
hidden_acc = x * w1;
z1 = sat_data(round_shift_signed(hidden_acc, cfg.scale_shift_h) + b1, cfg);
hidden = z1;
neg = z1 < 0;
hidden(neg) = sat_data(round_div_signed_const(z1(neg), cfg.leaky_den), cfg);
output_acc = hidden * w2(:);
out_q = sat_data(round_shift_signed(output_acc, cfg.scale_shift_o) + b2, cfg);
end

function [symbol_errors, bit_errors] = validate_fixed(x_valid, y_valid, w1, w2, b1, b2, cfg)
symbol_errors = 0;
bit_errors = 0;
for i = 1:size(x_valid, 2)
    out_q = forward_fixed(x_valid(:, i).', w1, w2, b1, b2, cfg);
    pred = class_from_output(out_q);
    y = y_valid(i);
    if pred ~= y
        symbol_errors = symbol_errors + 1;
    end
    bit_errors = bit_errors + bitxor_count(pred, y);
end
end

function [p_next, master_next, m_next, v_next] = update_one(~, master_old, m_old, v_old, grad, denom, beta1_corr, beta2_corr, eta_q16_current, cfg)
grad_avg = round_div_signed_const(grad, denom);
m_wide = round_div_signed_const(m_old * 9 + grad_avg, 10);
m_next = sat_state_signed(m_wide, cfg);
v_raw = round_div_unsigned_const(v_old * 999 + abs(grad_avg) * abs(grad_avg), 1000);
v_next = sat_state_unsigned(v_raw, cfg);
m_hat = round_mul_shift_signed(m_next, beta1_corr, cfg.bias_corr_shift);
v_hat_raw = round_mul_shift_unsigned(v_next, beta2_corr, cfg.bias_corr_shift);
v_hat = sat_state_unsigned(v_hat_raw, cfg);
denom2 = isqrt32(v_hat) + 1;
delta = trunc_div_signed(m_hat * eta_q16_current, denom2);
master_next = sat_master(master_old - delta, cfg);
p_next = master_to_data(master_next, cfg);
end

function cls = class_from_output(out_q)
if out_q < 8
    cls = 0;
elseif out_q < 24
    cls = 1;
elseif out_q < 40
    cls = 2;
else
    cls = 3;
end
end

function n = bitxor_count(a, b)
x = bitxor(uint8(a), uint8(b));
n = double(bitand(x, 1) ~= 0) + double(bitand(x, 2) ~= 0);
end

function y = round_shift_signed(x, shift_bits)
offset = 2^(shift_bits - 1);
y = zeros(size(x));
pos = x >= 0;
y(pos) = floor((x(pos) + offset) / 2^shift_bits);
y(~pos) = -floor((-x(~pos) + offset) / 2^shift_bits);
end

function y = round_div_signed_const(x, denom)
offset = floor(denom / 2);
y = zeros(size(x));
pos = x >= 0;
y(pos) = floor((x(pos) + offset) / denom);
y(~pos) = -floor((-x(~pos) + offset) / denom);
end

function y = round_div_unsigned_const(x, denom)
y = floor((x + floor(denom / 2)) / denom);
end

function y = trunc_div_signed(x, denom)
y = zeros(size(x));
pos = x >= 0;
y(pos) = floor(x(pos) / denom);
y(~pos) = -floor((-x(~pos)) / denom);
end

function y = round_mul_shift_signed(x, mult, shift_bits)
prod = x .* double(mult);
offset = 2^(shift_bits - 1);
y = zeros(size(x));
pos = prod >= 0;
y(pos) = floor((prod(pos) + offset) / 2^shift_bits);
y(~pos) = -floor((-prod(~pos) + offset) / 2^shift_bits);
end

function y = round_mul_shift_unsigned(x, mult, shift_bits)
y = floor((x .* double(mult) + 2^(shift_bits - 1)) / 2^shift_bits);
end

function y = sat_data(x, cfg)
y = min(max(round(x), -2^(cfg.data_width - 1)), 2^(cfg.data_width - 1) - 1);
end

function y = sat_master(x, cfg)
y = min(max(round(x), -2^(cfg.master_width - 1)), 2^(cfg.master_width - 1) - 1);
end

function y = sat_state_signed(x, cfg)
y = min(max(round(x), -2^(cfg.state_width - 1)), 2^(cfg.state_width - 1) - 1);
end

function y = sat_state_unsigned(x, cfg)
y = min(max(round(x), 0), 2^cfg.state_width - 1);
end

function y = master_to_data(x, cfg)
y = sat_data(round_shift_signed(x, cfg.master_shift), cfg);
end

function r = isqrt32(x)
r = floor(sqrt(double(x)));
while (r + 1) * (r + 1) <= x
    r = r + 1;
end
while r * r > x
    r = r - 1;
end
end

function data = read_signed_mem(path, width)
lines = read_binary_lines(path);
data = zeros(numel(lines), 1);
limit = 2^(width - 1);
modulus = 2^width;
for i = 1:numel(lines)
    u = bin2dec(lines{i});
    if u >= limit
        data(i) = u - modulus;
    else
        data(i) = u;
    end
end
end

function data = read_unsigned_mem(path, width)
lines = read_binary_lines(path);
data = zeros(numel(lines), 1);
max_value = 2^width - 1;
for i = 1:numel(lines)
    u = bin2dec(lines{i});
    if u < 0 || u > max_value
        error('Unsigned value out of range in %s', path);
    end
    data(i) = u;
end
end

function x = read_packed_x(path, total_tap, width)
lines = read_binary_lines(path);
x = zeros(total_tap, numel(lines));
for sample = 1:numel(lines)
    line = lines{sample};
    if numel(line) ~= total_tap * width
        error('Unexpected packed width in %s line %d', path, sample);
    end
    for tap = 1:total_tap
        base = (total_tap - tap) * width + 1;
        chunk = line(base:base + width - 1);
        u = bin2dec(chunk);
        if u >= 2^(width - 1)
            x(tap, sample) = u - 2^width;
        else
            x(tap, sample) = u;
        end
    end
end
end

function lines = read_binary_lines(path)
fid = fopen(path, 'r');
if fid < 0
    error('Failed to open %s', path);
end
cleanup = onCleanup(@() fclose(fid));
lines = {};
while true
    t = fgetl(fid);
    if ~ischar(t)
        break;
    end
    t = strtrim(t);
    if ~isempty(t)
        lines{end+1, 1} = t; %#ok<AGROW>
    end
end
end

function write_signed_mem(path, data, width)
fid = fopen(path, 'w');
if fid < 0
    error('Failed to open %s', path);
end
cleanup = onCleanup(@() fclose(fid));
modulus = 2^width;
for i = 1:numel(data)
    v = round(data(i));
    v = min(max(v, -2^(width - 1)), 2^(width - 1) - 1);
    if v < 0
        u = v + modulus;
    else
        u = v;
    end
    fprintf(fid, '%s\n', dec2bin(u, width));
end
end

function write_unsigned_mem(path, data, width)
fid = fopen(path, 'w');
if fid < 0
    error('Failed to open %s', path);
end
cleanup = onCleanup(@() fclose(fid));
max_value = 2^width - 1;
for i = 1:numel(data)
    v = round(data(i));
    v = min(max(v, 0), max_value);
    fprintf(fid, '%s\n', dec2bin(v, width));
end
end
