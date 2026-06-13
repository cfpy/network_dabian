function export_lightdata_real_0p5km_0dbm_compare()
% Export fixed-point FPGA memories for the lightdata 0.5 km 0 dBm dataset.

clc;

script_dir = fileparts(mfilename('fullpath'));
root_dir = fileparts(script_dir);
data_path = fullfile(root_dir, 'lightdata', 'realdata', 'data', ...
    'matlab_pam4_data_0.5km_128G_0dbm.mat');
out_dir = fullfile(root_dir, 'lightdata_fpga_mem', 'real_0p5km_0dbm_60000');

cfg = struct();
cfg.pre_tap = 35;
cfg.pos_tap = 35;
cfg.main_tap = 1;
cfg.total_tap = cfg.pre_tap + cfg.pos_tap + cfg.main_tap;
cfg.n_hidden = 64;
cfg.train_size = 10000;
cfg.test_size = 200000;
cfg.num_samples = 60000;
cfg.mini_batch_size = 512;
cfg.max_epochs = 200;
cfg.eta = 0.001;
cfg.beta1 = 0.9;
cfg.beta2 = 0.999;
cfg.eps = 1e-8;
cfg.leaky_alpha = 0.01;
cfg.seed = 20260505;

q = struct();
q.input_scale = 1/256;
q.w1_scale = 1/256;
q.w2_scale = 1/256;
q.b1_scale = 1/128;
q.b2_scale = 1/16;
q.hidden_scale = 1/128;
q.input_width = 12;
q.w1_width = 12;
q.w2_width = 12;
q.b1_width = 12;
q.b2_width = 12;
q.hidden_width = 12;
q.acc_width = 40;
q.scale_shift_1 = 9;
q.scale_shift_2 = 11;
q.logit_threshold_q = 18;
q.class_thresh_05_q = 8;
q.class_thresh_15_q = 24;
q.class_thresh_25_q = 40;

fprintf('DATA_PATH=%s\n', data_path);
if ~exist(data_path, 'file')
    error('Dataset not found: %s', data_path);
end

S = load(data_path);
if ~isfield(S, 'x1') || ~isfield(S, 'prbs')
    error('Dataset must contain x1 and prbs.');
end

rx = double(S.x1(:)).';
labels_raw_all = double(S.prbs(:)).';
if numel(rx) ~= 458752
    error('Unexpected x1 length: %d', numel(rx));
end
if numel(labels_raw_all) ~= 458752
    error('Unexpected prbs length: %d', numel(labels_raw_all));
end
if ~isequal(unique(labels_raw_all(:)).', [-3 -1 1 3])
    error('prbs must contain only -3/-1/1/3.');
end
if cfg.train_size + cfg.test_size > numel(rx)
    error('Requested train/test windows exceed dataset length.');
end

if ~exist(out_dir, 'dir')
    mkdir(out_dir);
end

train_rx = rx(1:cfg.train_size);
train_labels_raw = labels_raw_all(1:cfg.train_size);
test_rx = rx(cfg.train_size + 1:cfg.train_size + cfg.test_size);
test_labels_raw = labels_raw_all(cfg.train_size + 1:cfg.train_size + cfg.test_size);

[x_train, y_train_raw_window] = build_windows(train_rx, train_labels_raw, cfg);
[x_valid_all, y_valid_raw_all] = build_windows(test_rx, test_labels_raw, cfg);
if size(x_valid_all, 2) < cfg.num_samples
    error('Not enough validation windows: %d', size(x_valid_all, 2));
end

x_valid = x_valid_all(:, 1:cfg.num_samples);
y_valid_raw = y_valid_raw_all(:, 1:cfg.num_samples);
y_valid_symbol = raw_to_symbol(y_valid_raw);

rng(cfg.seed);
init.w1 = 0.1 * (rand(cfg.n_hidden, cfg.total_tap) - 0.5);
init.b1 = zeros(cfg.n_hidden, 1);
init.w2 = 0.1 * (rand(cfg.main_tap, cfg.n_hidden) - 0.5);
init.b2 = zeros(cfg.main_tap, 1);

fprintf('TRAIN_STRATEGY=A raw labels -3/-1/1/3\n');
model_a = train_one_strategy(x_train, y_train_raw_window, init, cfg);
result_a = evaluate_quantized_model(model_a, x_valid, y_valid_symbol, q, 0);
result_a.strategy = 'A';
result_a.classifier_mode = 0;
result_a.label_description = 'raw_labels_-3_-1_1_3';

fprintf('TRAIN_STRATEGY=B script labels 0/1/2/3\n');
y_train_symbol_window = raw_to_symbol(y_train_raw_window);
model_b = train_one_strategy(x_train, y_train_symbol_window, init, cfg);
result_b = evaluate_quantized_model(model_b, x_valid, y_valid_symbol, q, 1);
result_b.strategy = 'B';
result_b.classifier_mode = 1;
result_b.label_description = 'script_labels_0_1_2_3';

if result_a.bit_errors < result_b.bit_errors
    selected = result_a;
elseif result_b.bit_errors < result_a.bit_errors
    selected = result_b;
else
    selected = result_a;
end

fprintf('SELECTED_STRATEGY=%s\n', selected.strategy);
fprintf('SELECTED_BER=%.12g\n', selected.ber);
fprintf('SELECTED_SYMBOL_ERRORS=%d\n', selected.symbol_errors);
fprintf('SELECTED_BIT_ERRORS=%d\n', selected.bit_errors);

write_selected_mem(out_dir, selected, x_valid, y_valid_symbol, q, cfg);
write_meta(out_dir, cfg, q, result_a, result_b, selected, data_path, x_valid, y_valid_symbol);

fprintf('OUTPUT_DIR=%s\n', out_dir);
fprintf('DONE\n');
end

function [x_win, y_win] = build_windows(rx, labels_raw, cfg)
num_windows = numel(rx) - cfg.total_tap + 1;
if num_windows <= 0
    error('Input sequence is shorter than total tap count.');
end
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

function model = train_one_strategy(x_train, y_train, init, cfg)
w1 = init.w1;
b1 = init.b1;
w2 = init.w2;
b2 = init.b2;

m_w1 = zeros(size(w1));
v_w1 = zeros(size(w1));
m_b1 = zeros(size(b1));
v_b1 = zeros(size(b1));
m_w2 = zeros(size(w2));
v_w2 = zeros(size(w2));
m_b2 = zeros(size(b2));
v_b2 = zeros(size(b2));

num_train = size(x_train, 2);
num_batches = floor(num_train / cfg.mini_batch_size);
t = 0;

for epoch = 1:cfg.max_epochs
    epoch_loss = 0;
    for batch = 1:num_batches
        idx1 = (batch - 1) * cfg.mini_batch_size + 1;
        idx2 = batch * cfg.mini_batch_size;
        xb = x_train(:, idx1:idx2);
        yb = double(y_train(:, idx1:idx2));

        z1 = w1 * xb + b1;
        a1 = leaky_relu(z1, cfg.leaky_alpha);
        z2 = w2 * a1 + b2;

        delta2 = z2 - yb;
        grad_w2 = (delta2 * a1.') / cfg.mini_batch_size;
        grad_b2 = mean(delta2, 2);
        delta1 = (w2.' * delta2) .* leaky_relu_derivative(z1, cfg.leaky_alpha);
        grad_w1 = (delta1 * xb.') / cfg.mini_batch_size;
        grad_b1 = mean(delta1, 2);

        t = t + 1;
        [w1, m_w1, v_w1] = adam_update(w1, grad_w1, m_w1, v_w1, t, cfg);
        [b1, m_b1, v_b1] = adam_update(b1, grad_b1, m_b1, v_b1, t, cfg);
        [w2, m_w2, v_w2] = adam_update(w2, grad_w2, m_w2, v_w2, t, cfg);
        [b2, m_b2, v_b2] = adam_update(b2, grad_b2, m_b2, v_b2, t, cfg);

        epoch_loss = epoch_loss + mean(delta2(:).^2);
    end

    if mod(epoch, 20) == 0 || epoch == 1 || epoch == cfg.max_epochs
        fprintf('  epoch=%03d loss=%.8g\n', epoch, epoch_loss / num_batches);
    end
end

model = struct('w1', w1, 'b1', b1, 'w2', w2, 'b2', b2);
end

function y = leaky_relu(x, alpha)
y = max(x, alpha * x);
end

function y = leaky_relu_derivative(x, alpha)
y = ones(size(x));
y(x < 0) = alpha;
end

function [param, m, v] = adam_update(param, grad, m, v, t, cfg)
m = cfg.beta1 * m + (1 - cfg.beta1) * grad;
v = cfg.beta2 * v + (1 - cfg.beta2) * (grad .^ 2);
m_hat = m / (1 - cfg.beta1 ^ t);
v_hat = v / (1 - cfg.beta2 ^ t);
param = param - cfg.eta * m_hat ./ (sqrt(v_hat) + cfg.eps);
end

function result = evaluate_quantized_model(model, x_valid, y_valid_symbol, q, classifier_mode)
[x_q, clip_x] = quantize_signed(x_valid, q.input_scale, q.input_width);
[w1_q, clip_w1] = quantize_signed(model.w1, q.w1_scale, q.w1_width);
[w2_q, clip_w2] = quantize_signed(model.w2, q.w2_scale, q.w2_width);
[b1_q, clip_b1] = quantize_signed(model.b1, q.b1_scale, q.b1_width);
[b2_q, clip_b2] = quantize_signed(model.b2, q.b2_scale, q.b2_width);

z1_acc = double(w1_q) * double(x_q);
z1_scaled = round_shift_signed(z1_acc, q.scale_shift_1);
z1_biased = z1_scaled + double(b1_q);
z1_q = saturate_signed(z1_biased, q.hidden_width);
hidden_q = max(z1_q, 0);

z2_acc = double(w2_q) * double(hidden_q);
z2_scaled = round_shift_signed(z2_acc, q.scale_shift_2);
z2_biased = z2_scaled + double(b2_q);
logit_q = saturate_signed(z2_biased, q.b2_width);

if classifier_mode == 0
    y_pred = classify_symmetric(logit_q, q.logit_threshold_q);
else
    y_pred = classify_0123(logit_q, q);
end

y_valid_symbol = uint8(y_valid_symbol);
symbol_errors = sum(y_pred(:) ~= y_valid_symbol(:));
bit_errors = count_bit_errors(y_pred, y_valid_symbol);

result = struct();
result.model = model;
result.x_q = x_q;
result.w1_q = w1_q;
result.w2_q = w2_q;
result.b1_q = b1_q;
result.b2_q = b2_q;
result.y_pred = y_pred;
result.logit_q = logit_q;
result.clip_x = clip_x;
result.clip_w1 = clip_w1;
result.clip_w2 = clip_w2;
result.clip_b1 = clip_b1;
result.clip_b2 = clip_b2;
result.symbol_errors = double(symbol_errors);
result.bit_errors = double(bit_errors);
result.accuracy = 1 - double(symbol_errors) / numel(y_valid_symbol);
result.ber = double(bit_errors) / (numel(y_valid_symbol) * 2);
end

function y = classify_symmetric(logit_q, threshold_q)
y = zeros(size(logit_q), 'uint8');
y(logit_q >= -threshold_q & logit_q < 0) = uint8(1);
y(logit_q >= 0 & logit_q < threshold_q) = uint8(2);
y(logit_q >= threshold_q) = uint8(3);
end

function y = classify_0123(logit_q, q)
y = zeros(size(logit_q), 'uint8');
y(logit_q >= q.class_thresh_05_q & logit_q < q.class_thresh_15_q) = uint8(1);
y(logit_q >= q.class_thresh_15_q & logit_q < q.class_thresh_25_q) = uint8(2);
y(logit_q >= q.class_thresh_25_q) = uint8(3);
end

function bit_errors = count_bit_errors(pred, truth)
x = bitxor(uint8(pred), uint8(truth));
bit_errors = double(sum(bitget(x(:), 1) + bitget(x(:), 2)));
end

function [qv, clip_count] = quantize_signed(v, scale, width)
raw = round(double(v) / scale);
qmin = -2^(width - 1);
qmax = 2^(width - 1) - 1;
clip_count = double(sum(raw(:) < qmin | raw(:) > qmax));
qv = saturate_signed(raw, width);
end

function y = saturate_signed(v, width)
qmin = -2^(width - 1);
qmax = 2^(width - 1) - 1;
y = min(max(round(double(v)), qmin), qmax);
end

function y = round_shift_signed(v, shift_bits)
offset = 2^(shift_bits - 1);
y = zeros(size(v));
pos = (v >= 0);
y(pos) = floor((v(pos) + offset) / 2^shift_bits);
y(~pos) = -floor((-v(~pos) + offset) / 2^shift_bits);
end

function write_selected_mem(out_dir, selected, x_valid, y_valid_symbol, q, cfg)
x_q = selected.x_q;
if isempty(x_q)
    [x_q, ~] = quantize_signed(x_valid, q.input_scale, q.input_width);
end

write_signed_mem(fullfile(out_dir, 'w1.mem'), reshape(selected.w1_q.', [], 1), q.w1_width);
write_signed_mem(fullfile(out_dir, 'w2.mem'), reshape(selected.w2_q.', [], 1), q.w2_width);
write_signed_mem(fullfile(out_dir, 'b1.mem'), selected.b1_q(:), q.b1_width);
write_signed_mem(fullfile(out_dir, 'b2.mem'), selected.b2_q(:), q.b2_width);
write_signed_mem(fullfile(out_dir, 'x_valid.mem'), reshape(x_q, [], 1), q.input_width);
write_unsigned_mem(fullfile(out_dir, 'y_valid.mem'), y_valid_symbol(:), 2);
write_unsigned_mem(fullfile(out_dir, 'y_pred.mem'), selected.y_pred(:), 2);

assert_count(fullfile(out_dir, 'w1.mem'), cfg.total_tap * cfg.n_hidden);
assert_count(fullfile(out_dir, 'w2.mem'), cfg.n_hidden * cfg.main_tap);
assert_count(fullfile(out_dir, 'b1.mem'), cfg.n_hidden);
assert_count(fullfile(out_dir, 'b2.mem'), cfg.main_tap);
assert_count(fullfile(out_dir, 'x_valid.mem'), cfg.total_tap * cfg.num_samples);
assert_count(fullfile(out_dir, 'y_valid.mem'), cfg.main_tap * cfg.num_samples);
assert_count(fullfile(out_dir, 'y_pred.mem'), cfg.main_tap * cfg.num_samples);
end

function write_signed_mem(path, values, width)
fh = fopen(path, 'w');
if fh < 0
    error('Cannot open %s', path);
end
cleanup = onCleanup(@() fclose(fh));
modulus = 2^width;
values = round(double(values(:)));
for i = 1:numel(values)
    v = values(i);
    if v < 0
        v = v + modulus;
    end
    fprintf(fh, '%s\n', dec2bin(v, width));
end
end

function write_unsigned_mem(path, values, width)
fh = fopen(path, 'w');
if fh < 0
    error('Cannot open %s', path);
end
cleanup = onCleanup(@() fclose(fh));
values = uint32(values(:));
for i = 1:numel(values)
    fprintf(fh, '%s\n', dec2bin(values(i), width));
end
end

function assert_count(path, expected)
fh = fopen(path, 'r');
if fh < 0
    error('Cannot open %s', path);
end
cleanup = onCleanup(@() fclose(fh));
count = 0;
while ischar(fgetl(fh))
    count = count + 1;
end
if count ~= expected
    error('Unexpected line count for %s: actual=%d expected=%d', path, count, expected);
end
fprintf('MEM_COUNT %s actual=%d expected=%d\n', path, count, expected);
end

function write_meta(out_dir, cfg, q, result_a, result_b, selected, data_path, x_valid, y_valid_symbol)
summary_path = fullfile(out_dir, 'selection_summary.txt');
fh = fopen(summary_path, 'w');
if fh < 0
    error('Cannot open %s', summary_path);
end

fprintf(fh, 'data_path=%s\n', data_path);
fprintf(fh, 'selected_strategy=%s\n', selected.strategy);
fprintf(fh, 'classifier_mode=%d\n', selected.classifier_mode);
fprintf(fh, 'selected_label_description=%s\n', selected.label_description);
fprintf(fh, 'pre_tap=%d\n', cfg.pre_tap);
fprintf(fh, 'pos_tap=%d\n', cfg.pos_tap);
fprintf(fh, 'total_tap=%d\n', cfg.total_tap);
fprintf(fh, 'main_tap=%d\n', cfg.main_tap);
fprintf(fh, 'n_hidden=%d\n', cfg.n_hidden);
fprintf(fh, 'train_size=%d\n', cfg.train_size);
fprintf(fh, 'test_size=%d\n', cfg.test_size);
fprintf(fh, 'num_samples=%d\n', cfg.num_samples);
fprintf(fh, 'checked_count_hex=0x%04X\n', cfg.num_samples);
fprintf(fh, 'strategy_A_symbol_errors_60000=%d\n', result_a.symbol_errors);
fprintf(fh, 'strategy_A_bit_errors_60000=%d\n', result_a.bit_errors);
fprintf(fh, 'strategy_A_accuracy_60000=%.12g\n', result_a.accuracy);
fprintf(fh, 'strategy_A_ber_60000=%.12g\n', result_a.ber);
fprintf(fh, 'strategy_B_symbol_errors_60000=%d\n', result_b.symbol_errors);
fprintf(fh, 'strategy_B_bit_errors_60000=%d\n', result_b.bit_errors);
fprintf(fh, 'strategy_B_accuracy_60000=%.12g\n', result_b.accuracy);
fprintf(fh, 'strategy_B_ber_60000=%.12g\n', result_b.ber);
fprintf(fh, 'valid_symbol_errors_60000=%d\n', selected.symbol_errors);
fprintf(fh, 'valid_bit_errors_60000=%d\n', selected.bit_errors);
fprintf(fh, 'accuracy_60000=%.12g\n', selected.accuracy);
fprintf(fh, 'ber_60000=%.12g\n', selected.ber);
fprintf(fh, 'input_scale=%.12g\n', q.input_scale);
fprintf(fh, 'w1_scale=%.12g\n', q.w1_scale);
fprintf(fh, 'w2_scale=%.12g\n', q.w2_scale);
fprintf(fh, 'b1_scale=%.12g\n', q.b1_scale);
fprintf(fh, 'b2_scale=%.12g\n', q.b2_scale);
fprintf(fh, 'hidden_scale=%.12g\n', q.hidden_scale);
fprintf(fh, 'input_width=%d\n', q.input_width);
fprintf(fh, 'w1_width=%d\n', q.w1_width);
fprintf(fh, 'w2_width=%d\n', q.w2_width);
fprintf(fh, 'b1_width=%d\n', q.b1_width);
fprintf(fh, 'b2_width=%d\n', q.b2_width);
fprintf(fh, 'hidden_width=%d\n', q.hidden_width);
fprintf(fh, 'acc_width=%d\n', q.acc_width);
fprintf(fh, 'scale_shift_1=%d\n', q.scale_shift_1);
fprintf(fh, 'scale_shift_2=%d\n', q.scale_shift_2);
fprintf(fh, 'logit_threshold_q=%d\n', q.logit_threshold_q);
fprintf(fh, 'class_thresh_05_q=%d\n', q.class_thresh_05_q);
fprintf(fh, 'class_thresh_15_q=%d\n', q.class_thresh_15_q);
fprintf(fh, 'class_thresh_25_q=%d\n', q.class_thresh_25_q);
fprintf(fh, 'selected_clip_x=%d\n', selected.clip_x);
fprintf(fh, 'selected_clip_w1=%d\n', selected.clip_w1);
fprintf(fh, 'selected_clip_w2=%d\n', selected.clip_w2);
fprintf(fh, 'selected_clip_b1=%d\n', selected.clip_b1);
fprintf(fh, 'selected_clip_b2=%d\n', selected.clip_b2);
fprintf(fh, 'w1_mem_lines=%d\n', cfg.total_tap * cfg.n_hidden);
fprintf(fh, 'w2_mem_lines=%d\n', cfg.n_hidden * cfg.main_tap);
fprintf(fh, 'b1_mem_lines=%d\n', cfg.n_hidden);
fprintf(fh, 'b2_mem_lines=%d\n', cfg.main_tap);
fprintf(fh, 'x_valid_mem_lines=%d\n', cfg.total_tap * cfg.num_samples);
fprintf(fh, 'y_valid_mem_lines=%d\n', cfg.main_tap * cfg.num_samples);
fprintf(fh, 'y_pred_mem_lines=%d\n', cfg.main_tap * cfg.num_samples);
fprintf(fh, 'x_valid_packed_mem_lines=%d\n', cfg.num_samples);
fprintf(fh, 'y_valid_packed_mem_lines=%d\n', cfg.num_samples);
fprintf(fh, 'y_pred_packed_mem_lines=%d\n', cfg.num_samples);

fclose(fh);

prepare_path = fullfile(out_dir, 'prepare_meta.txt');
copyfile(summary_path, prepare_path);

meta_path = fullfile(out_dir, 'prepare_meta.mat');
save(meta_path, 'cfg', 'q', 'result_a', 'result_b', 'selected', ...
    'data_path', 'x_valid', 'y_valid_symbol', '-v7.3');
end
