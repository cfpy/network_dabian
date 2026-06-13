function export_adam_equalizer_71_64_1_reference_v6()
%EXPORT_ADAM_EQUALIZER_71_64_1_REFERENCE_V6
% Generate a fixed-point reference for a miniBatchSize=512 Adam trainer.

clc;

script_dir = fileparts(mfilename('fullpath'));
root_dir = fileparts(script_dir);
data_path = fullfile(root_dir, 'lightdata', 'realdata', 'data', ...
    'matlab_pam4_data_0.5km_128G_0dbm.mat');
out_dir = fullfile(root_dir, 'adam_equalizer_71_64_1_project', 'data_v6');

cfg = struct();
cfg.pre_tap = 35;
cfg.pos_tap = 35;
cfg.main_tap = 1;
cfg.total_tap = cfg.pre_tap + cfg.main_tap + cfg.pos_tap;
cfg.n_hidden = 64;
cfg.batch_size = 512;
cfg.num_batches = 4;
cfg.num_epochs = 4;
cfg.train_samples = cfg.batch_size * cfg.num_batches;
cfg.valid_samples = 2048;
cfg.trace_samples = 4;
cfg.seed = 20260518;
cfg.leaky_den = int64(100);
cfg.bias_corr_shift = 16;
cfg.eta = 0.001;
cfg.eta_shift = 16;
cfg.eta_q = int64(round(cfg.eta * 2^cfg.eta_shift));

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
if numel(rx) ~= 458752 || numel(labels_raw) ~= 458752
    error('Unexpected dataset length.');
end
if ~isequal(unique(labels_raw(:)).', [-3 -1 1 3])
    error('prbs must contain only -3/-1/1/3.');
end

[x_win, y_raw] = build_windows(rx, labels_raw, cfg);
if size(x_win, 2) < cfg.train_samples + cfg.valid_samples
    error('Not enough training windows.');
end

x_train = x_win(:, 1:cfg.train_samples);
y_class = int64(raw_to_symbol(y_raw(1:cfg.train_samples)));
x_valid = x_win(:, cfg.train_samples + 1:cfg.train_samples + cfg.valid_samples);
y_valid_class = int64(raw_to_symbol(y_raw(cfg.train_samples + 1:cfg.train_samples + cfg.valid_samples)));

rng(cfg.seed, 'twister');
w1_f = 0.1 * (rand(cfg.n_hidden, cfg.total_tap) - 0.5);
w2_f = 0.1 * (rand(1, cfg.n_hidden) - 0.5);
b1_f = zeros(cfg.n_hidden, 1);
b2_f = 0;

x_q = quantize_signed(x_train, q.input_scale, q.input_width);
x_valid_q = quantize_signed(x_valid, q.input_scale, q.input_width);
w1_q = quantize_signed(w1_f, q.w1_scale, q.weight_width);
w2_q = quantize_signed(w2_f(:), q.w2_scale, q.weight_width);
b1_q = quantize_signed(b1_f, q.b1_scale, q.bias_width);
b2_q = quantize_signed(b2_f, q.b2_scale, q.bias_width);

write_signed_mem(fullfile(out_dir, 'w1_init.mem'), reshape(w1_q.', [], 1), q.weight_width);
write_signed_mem(fullfile(out_dir, 'w2_init.mem'), w2_q(:), q.weight_width);
write_signed_mem(fullfile(out_dir, 'b1_init.mem'), b1_q(:), q.bias_width);
write_signed_mem(fullfile(out_dir, 'b2_init.mem'), b2_q(:), q.bias_width);
write_x_train_packed(fullfile(out_dir, 'x_train_packed.mem'), x_q, cfg, q.input_width);
write_unsigned_mem(fullfile(out_dir, 'y_train.mem'), y_class, 2);
write_x_matrix_packed(fullfile(out_dir, 'x_valid_packed.mem'), x_valid_q, cfg.total_tap, cfg.valid_samples, q.input_width);
write_unsigned_mem(fullfile(out_dir, 'y_valid.mem'), y_valid_class, 2);

[metrics_before, pred_before] = evaluate_fixed_dataset(x_valid_q, y_valid_class, w1_q, w2_q, b1_q, b2_q, cfg, q);
[ref, trace] = run_fixed_adam_v6(x_q, y_class, w1_q, w2_q, b1_q, b2_q, cfg, q);
[metrics_after, pred_after] = evaluate_fixed_dataset(x_valid_q, y_valid_class, ref.w1, ref.w2, ref.b1, ref.b2, cfg, q);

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
write_signed_mem(fullfile(out_dir, 'r_w1_expected.mem'), reshape(ref.r_w1.', [], 1), q.state_width);
write_signed_mem(fullfile(out_dir, 'r_w2_expected.mem'), ref.r_w2(:), q.state_width);
write_signed_mem(fullfile(out_dir, 'r_b1_expected.mem'), ref.r_b1(:), q.state_width);
write_signed_mem(fullfile(out_dir, 'r_b2_expected.mem'), ref.r_b2(:), q.state_width);

write_signed_mem(fullfile(out_dir, 'trace_output_before.mem'), trace.output_before, 16);
write_signed_mem(fullfile(out_dir, 'trace_delta2.mem'), trace.delta2, 16);
write_signed_mem(fullfile(out_dir, 'trace_hidden0.mem'), trace.hidden0, q.weight_width);
write_unsigned_mem(fullfile(out_dir, 'y_valid_pred_before.mem'), pred_before, 2);
write_unsigned_mem(fullfile(out_dir, 'y_valid_pred_after.mem'), pred_after, 2);

summary_path = fullfile(out_dir, 'reference_summary_v6.txt');
fid = fopen(summary_path, 'w');
if fid < 0
    error('Failed to write %s', summary_path);
end
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, 'source_data=%s\n', data_path);
fprintf(fid, 'algorithm_source=lightdata/realdata/code/ber_pam4_nneq_adam_hard.m,adam.m\n');
fprintf(fid, 'fixed_point_reference=minibatch512_bias_corrected_adam_eta_v6\n');
fprintf(fid, 'rng_seed=%d\n', cfg.seed);
fprintf(fid, 'random_init=0.1*(rand-0.5),bias_zero\n');
fprintf(fid, 'total_tap=%d\n', cfg.total_tap);
fprintf(fid, 'n_hidden=%d\n', cfg.n_hidden);
fprintf(fid, 'batch_size=%d\n', cfg.batch_size);
fprintf(fid, 'num_batches=%d\n', cfg.num_batches);
fprintf(fid, 'num_epochs=%d\n', cfg.num_epochs);
fprintf(fid, 'train_samples=%d\n', cfg.train_samples);
fprintf(fid, 'valid_samples=%d\n', cfg.valid_samples);
fprintf(fid, 'eta=%0.12g\n', cfg.eta);
fprintf(fid, 'eta_q_shift=%d\n', cfg.eta_shift);
fprintf(fid, 'eta_q=%d\n', cfg.eta_q);
fprintf(fid, 'eta_residual_accumulator=enabled\n');
fprintf(fid, 'm_update=round((9*m_old + grad_avg)/10)\n');
fprintf(fid, 'v_update=round((999*v_old + grad_avg^2)/1000)\n');
fprintf(fid, 'bias_correction_q_shift=%d\n', cfg.bias_corr_shift);
fprintf(fid, 'm_hat=round(m_new*round(2^16/(1-0.9^t))/2^16)\n');
fprintf(fid, 'v_hat=saturate32(round(v_new*round(2^16/(1-0.999^t))/2^16))\n');
fprintf(fid, 'delta_q16=trunc((m_hat*eta_q)/(isqrt(v_hat)+1))\n');
fprintf(fid, 'residual_next=residual_old+delta_q16-delta_int*2^16\n');
fprintf(fid, 'delta_int=trunc((residual_old+delta_q16)/2^16)\n');
fprintf(fid, 'w1_rows=%d\n', cfg.total_tap * cfg.n_hidden);
fprintf(fid, 'w2_rows=%d\n', cfg.n_hidden);
fprintf(fid, 'b1_rows=%d\n', cfg.n_hidden);
fprintf(fid, 'b2_rows=1\n');
fprintf(fid, 'x_train_packed_rows=%d\n', cfg.train_samples);
fprintf(fid, 'x_valid_packed_rows=%d\n', cfg.valid_samples);
for e = 1:cfg.num_epochs
    fprintf(fid, 'epoch_%d_mse_before_sum=%d\n', e, ref.epoch_mse_before(e));
    fprintf(fid, 'epoch_%d_checksum=0x%08X\n', e, ref.epoch_checksum(e));
    for b = 1:cfg.num_batches
        linear_idx = (e - 1) * cfg.num_batches + b;
        fprintf(fid, 'epoch_%d_batch_%d_mse_before_sum=%d\n', e, b, ref.batch_mse_before(linear_idx));
        fprintf(fid, 'epoch_%d_batch_%d_checksum=0x%08X\n', e, b, ref.batch_checksum(linear_idx));
    end
end
fprintf(fid, 'final_checksum=0x%08X\n', ref.final_checksum);
fprintf(fid, 'valid_before_symbol_errors=%d\n', metrics_before.symbol_errors);
fprintf(fid, 'valid_before_bit_errors=%d\n', metrics_before.bit_errors);
fprintf(fid, 'valid_before_symbol_accuracy=%.12f\n', metrics_before.symbol_accuracy);
fprintf(fid, 'valid_before_ber=%.12g\n', metrics_before.ber);
fprintf(fid, 'valid_after_symbol_errors=%d\n', metrics_after.symbol_errors);
fprintf(fid, 'valid_after_bit_errors=%d\n', metrics_after.bit_errors);
fprintf(fid, 'valid_after_symbol_accuracy=%.12f\n', metrics_after.symbol_accuracy);
fprintf(fid, 'valid_after_ber=%.12g\n', metrics_after.ber);

write_unsigned_mem(fullfile(out_dir, 'epoch_mse_expected.mem'), ref.epoch_mse_before, 64);
write_unsigned_mem(fullfile(out_dir, 'epoch_checksum_expected.mem'), ref.epoch_checksum, 32);

fprintf('ADAM v6 reference data written to %s\n', out_dir);
fprintf('final_checksum=0x%08X\n', ref.final_checksum);
fprintf('valid_after_symbol_errors=%d\n', metrics_after.symbol_errors);
fprintf('valid_after_bit_errors=%d\n', metrics_after.bit_errors);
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

function [ref, trace] = run_fixed_adam_v6(x_q, y_class, w1_q, w2_q, b1_q, b2_q, cfg, q)
m_w1 = zeros(size(w1_q), 'int64');
m_w2 = zeros(size(w2_q), 'int64');
m_b1 = zeros(size(b1_q), 'int64');
m_b2 = int64(0);
v_w1 = zeros(size(w1_q), 'int64');
v_w2 = zeros(size(w2_q), 'int64');
v_b1 = zeros(size(b1_q), 'int64');
v_b2 = int64(0);
r_w1 = zeros(size(w1_q), 'int64');
r_w2 = zeros(size(w2_q), 'int64');
r_b1 = zeros(size(b1_q), 'int64');
r_b2 = int64(0);

trace.output_before = zeros(cfg.trace_samples, 1, 'int64');
trace.delta2 = zeros(cfg.trace_samples, 1, 'int64');
trace.hidden0 = zeros(cfg.trace_samples, 1, 'int64');
trace_count = 0;

total_batches = cfg.num_epochs * cfg.num_batches;
batch_mse_before = zeros(total_batches, 1, 'int64');
batch_checksum = zeros(total_batches, 1, 'uint32');
epoch_mse_before = zeros(cfg.num_epochs, 1, 'uint64');
epoch_checksum = zeros(cfg.num_epochs, 1, 'uint32');

for epoch = 1:cfg.num_epochs
    epoch_mse_before(epoch) = uint64(0);
    for batch = 1:cfg.num_batches
        linear_batch = (epoch - 1) * cfg.num_batches + batch;
        grad_w1 = zeros(cfg.n_hidden, cfg.total_tap, 'int64');
        grad_w2 = zeros(cfg.n_hidden, 1, 'int64');
        grad_b1 = zeros(cfg.n_hidden, 1, 'int64');
        grad_b2 = int64(0);

        first_sample = (batch - 1) * cfg.batch_size + 1;
        last_sample = batch * cfg.batch_size;
        for sample_idx = first_sample:last_sample
            x = x_q(:, sample_idx);
            [hidden, z1, output_q] = forward_fixed(x, w1_q, w2_q, b1_q, b2_q, cfg, q);
            target_q = int64(y_class(sample_idx)) * int64(16);
            delta2 = int64(output_q) - target_q;
            batch_mse_before(linear_batch) = batch_mse_before(linear_batch) + delta2 * delta2;
            epoch_mse_before(epoch) = epoch_mse_before(epoch) + uint64(delta2 * delta2);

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

            if trace_count < cfg.trace_samples
                trace_count = trace_count + 1;
                trace.output_before(trace_count) = output_q;
                trace.delta2(trace_count) = delta2;
                trace.hidden0(trace_count) = hidden(1);
            end
        end

        avg_w1 = round_div_signed_array(grad_w1, int64(cfg.batch_size));
        avg_w2 = round_div_signed_array(grad_w2, int64(cfg.batch_size));
        avg_b1 = round_div_signed_array(grad_b1, int64(cfg.batch_size));
        avg_b2 = round_div_signed(grad_b2, int64(cfg.batch_size));

        update_step = int64(linear_batch);
        [w1_q, m_w1, v_w1, r_w1] = adam_update_array(w1_q, m_w1, v_w1, r_w1, avg_w1, update_step, q.weight_width, q.state_width, cfg);
        [w2_q, m_w2, v_w2, r_w2] = adam_update_array(w2_q, m_w2, v_w2, r_w2, avg_w2, update_step, q.weight_width, q.state_width, cfg);
        [b1_q, m_b1, v_b1, r_b1] = adam_update_array(b1_q, m_b1, v_b1, r_b1, avg_b1, update_step, q.bias_width, q.state_width, cfg);
        [b2_q, m_b2, v_b2, r_b2] = adam_update_array(b2_q, m_b2, v_b2, r_b2, avg_b2, update_step, q.bias_width, q.state_width, cfg);

        batch_checksum(linear_batch) = checksum_state(w1_q, w2_q, b1_q, b2_q, m_w1, m_w2, m_b1, m_b2, v_w1, v_w2, v_b1, v_b2, r_w1, r_w2, r_b1, r_b2);
    end
    epoch_checksum(epoch) = batch_checksum(epoch * cfg.num_batches);
end

ref.w1 = w1_q;
ref.w2 = w2_q;
ref.b1 = b1_q;
ref.b2 = b2_q;
ref.m_w1 = m_w1;
ref.m_w2 = m_w2;
ref.m_b1 = m_b1;
ref.m_b2 = m_b2;
ref.v_w1 = v_w1;
ref.v_w2 = v_w2;
ref.v_b1 = v_b1;
ref.v_b2 = v_b2;
ref.r_w1 = r_w1;
ref.r_w2 = r_w2;
ref.r_b1 = r_b1;
ref.r_b2 = r_b2;
ref.batch_mse_before = batch_mse_before;
ref.batch_checksum = batch_checksum;
ref.epoch_mse_before = epoch_mse_before;
ref.epoch_checksum = epoch_checksum;
ref.final_checksum = batch_checksum(end);
end

function [param_out, m_out, v_out, r_out] = adam_update_array(param, m, v, r, grad_avg, update_step, param_width, state_width, cfg)
param_out = zeros(size(param), 'int64');
m_out = zeros(size(m), 'int64');
v_out = zeros(size(v), 'int64');
r_out = zeros(size(r), 'int64');
for i = 1:numel(param)
    [param_out(i), m_out(i), v_out(i), r_out(i)] = adam_update_one(param(i), m(i), v(i), r(i), grad_avg(i), update_step, param_width, state_width, cfg);
end
end

function [param_next, m_next, v_next, r_next] = adam_update_one(param, m_old, v_old, r_old, grad_avg, update_step, param_width, state_width, cfg)
m_next = sat_signed(round_div_signed(int64(9) * int64(m_old) + int64(grad_avg), int64(10)), state_width);
v_raw = round_div_unsigned(uint64(999) * uint64(v_old) + uint64(abs(int64(grad_avg)) * abs(int64(grad_avg))), uint64(1000));
v_next = min(int64(v_raw), int64(2^state_width - 1));
m_hat = round_mul_shift_signed(m_next, bias_corr_beta1_recip_q(update_step, cfg.bias_corr_shift), cfg.bias_corr_shift);
v_hat_raw = round_mul_shift_unsigned(uint64(v_next), uint64(bias_corr_beta2_recip_q(update_step, cfg.bias_corr_shift)), cfg.bias_corr_shift);
v_hat = min(int64(v_hat_raw), int64(2^state_width - 1));
denom = int64(floor(sqrt(double(v_hat)))) + int64(1);
delta_q16 = trunc_div_signed(int64(m_hat) * int64(cfg.eta_q), denom);
resid_sum = int64(r_old) + delta_q16;
delta = trunc_div_signed(resid_sum, int64(2^cfg.eta_shift));
r_next = sat_signed(resid_sum - delta * int64(2^cfg.eta_shift), state_width);
param_next = sat_signed(int64(param) - delta, param_width);
end

function recip = bias_corr_beta1_recip_q(update_step, corr_shift)
scale = double(2^corr_shift);
recip = int64(round(scale / (1 - 0.9^double(update_step))));
end

function recip = bias_corr_beta2_recip_q(update_step, corr_shift)
scale = double(2^corr_shift);
recip = int64(round(scale / (1 - 0.999^double(update_step))));
end

function q = round_mul_shift_signed(v, mult, shift_bits)
q = round_shift_signed(int64(v) * int64(mult), shift_bits);
end

function q = round_mul_shift_unsigned(v, mult, shift_bits)
offset = bitshift(uint64(1), shift_bits - 1);
q = bitshift(uint64(v) * uint64(mult) + offset, -shift_bits);
end

function [hidden, z1, output_q] = forward_fixed(x, w1_q, w2_q, b1_q, b2_q, cfg, q)
hidden = zeros(cfg.n_hidden, 1, 'int64');
z1 = zeros(cfg.n_hidden, 1, 'int64');
for h = 1:cfg.n_hidden
    acc = int64(0);
    for tap = 1:cfg.total_tap
        acc = acc + int64(w1_q(h, tap)) * int64(x(tap));
    end
    z = sat_signed(round_shift_signed(acc, q.scale_shift_1) + int64(b1_q(h)), q.weight_width);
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

function [metrics, pred] = evaluate_fixed_dataset(x_q, y_class, w1_q, w2_q, b1_q, b2_q, cfg, q)
num_samples = size(x_q, 2);
pred = zeros(num_samples, 1, 'int64');
symbol_errors = int64(0);
bit_errors = int64(0);
for sample_idx = 1:num_samples
    [~, ~, output_q] = forward_fixed(x_q(:, sample_idx), w1_q, w2_q, b1_q, b2_q, cfg, q);
    pred(sample_idx) = classify_output_q(output_q);
    if pred(sample_idx) ~= y_class(sample_idx)
        symbol_errors = symbol_errors + 1;
    end
    bit_errors = bit_errors + pam4_bit_errors(pred(sample_idx), y_class(sample_idx));
end
metrics.symbol_errors = symbol_errors;
metrics.bit_errors = bit_errors;
metrics.symbol_accuracy = 1 - double(symbol_errors) / double(num_samples);
metrics.ber = double(bit_errors) / double(num_samples * 2);
end

function cls = classify_output_q(output_q)
if output_q < 8
    cls = int64(0);
elseif output_q < 24
    cls = int64(1);
elseif output_q < 40
    cls = int64(2);
else
    cls = int64(3);
end
end

function nerr = pam4_bit_errors(a, b)
x = bitxor(uint8(a), uint8(b));
nerr = int64(bitand(x, 1) ~= 0) + int64(bitand(x, 2) ~= 0);
end

function checksum = checksum_state(w1, w2, b1, b2, m_w1, m_w2, m_b1, m_b2, v_w1, v_w2, v_b1, v_b2, r_w1, r_w2, r_b1, r_b2)
checksum = uint32(0);
checksum = checksum_xor_array(checksum, b2);
checksum = checksum_xor_array(checksum, m_b2);
checksum = checksum_xor_array(checksum, v_b2);
checksum = checksum_xor_array(checksum, r_b2);
checksum = checksum_xor_array(checksum, w2);
checksum = checksum_xor_array(checksum, b1);
checksum = checksum_xor_array(checksum, m_w2);
checksum = checksum_xor_array(checksum, v_w2);
checksum = checksum_xor_array(checksum, r_w2);
checksum = checksum_xor_array(checksum, m_b1);
checksum = checksum_xor_array(checksum, v_b1);
checksum = checksum_xor_array(checksum, r_b1);
checksum = checksum_xor_array(checksum, reshape(w1.', [], 1));
checksum = checksum_xor_array(checksum, reshape(m_w1.', [], 1));
checksum = checksum_xor_array(checksum, reshape(v_w1.', [], 1));
checksum = checksum_xor_array(checksum, reshape(r_w1.', [], 1));
end

function checksum = checksum_xor_array(checksum, data)
for i = 1:numel(data)
    checksum = bitxor(checksum, uint32(typecast(int32(data(i)), 'uint32')));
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

function q = round_div_unsigned(v, denom)
q = idivide(uint64(v) + idivide(uint64(denom), uint64(2), 'floor'), uint64(denom), 'floor');
end

function q = trunc_div_signed(v, denom)
v = int64(v);
denom = int64(denom);
if v >= 0
    q = idivide(v, denom, 'floor');
else
    q = -idivide(abs(v), denom, 'floor');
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
write_x_matrix_packed(path, x_q, cfg.total_tap, cfg.train_samples, width);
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
