clear, clc
   %% 下载数据集
   load('D:\整理代码\仿真及实测数据\仿真数据\data\matlab_pam4_1dbm_2km_100G_sim_real_40GHZ') %路径根据自己的文件夹位置调整

   %% 神经网络训练集和标签划分
   duplicated_array = label';
   num_samples = length(duplicated_array);
   % new_labels = (duplicated_array + 3) / 2;
   new_labels = duplicated_array ;%标签到0，1，2，3
   train_size = 10000; % 40% 作为训练集
   Ys = Ys';
   rx_data_original = Ys(:, 1:train_size);
   test_size = 100000;
   rx_data_test  = Ys(:, train_size + 1:train_size + test_size);
   labels_original = new_labels(:,1:train_size);
   duplicated_array_test = new_labels(:, train_size + 1:train_size + test_size);
   copy_num = 500;
   %% 生成滑动窗口样本
    rx_data_train = [];
    duplicated_array_train = [];
    for start_idx = 1:copy_num

        % 原始数据
        window_data = rx_data_original;
        window_label = labels_original;

        % 添加噪声增强版本
        noisy_window = window_data +  0 * randn(size(window_data));
        rx_data_train = [rx_data_train, noisy_window];
        duplicated_array_train = [duplicated_array_train, window_label];
    end
       rx_data_train = [rx_data_original, rx_data_train];
       duplicated_array_train = [labels_original, duplicated_array_train];

    %% 神经网络参数优化
    preTap = 15;         % 减少前置抽头数量
    posTap = 15;         % 减少后置抽头数量
    numHiddenUnits = 96; % 减小隐藏层大小，加速训练
    parallel = 1;
    
    % 调整批次大小和迭代次数
    num_data = train_size;     % 减小每轮数据量
    miniBatchSize = 128;       % 增大批次大小
    maxEpochs = copy_num;      % 设置固定最大轮数，避免过度依赖数据量
    
    inputSize = preTap + posTap + parallel;
    arch = [inputSize, numHiddenUnits, parallel];
    nlayer = length(arch);
   eta     = 1e-3;
   bestErrorRate = 1;%初始化误码率
   epochsSinceLastImprovement = 0;%计数器
   beta1 = 0.99; 
   beta2 = 0.999; 
   eps = 1e-8; 
%% 评估指标
   ber    = zeros(1,maxEpochs);
   train_loss = zeros(1,maxEpochs); % 新增：训练损失
   val_loss = zeros(1,maxEpochs);
   bestWeights = cell(1,nlayer);
   bestBiases  = cell(1,nlayer);
   bestValLoss = inf; % 最佳测试损失初始化
%% 神经网络参数初始化
  weight       = cell(1,nlayer);
  bias         = cell(1,nlayer);
  nabla_weight = cell(1,nlayer);
  nabla_bias   = cell(1,nlayer);
  a = cell(1,nlayer);
  z = cell(1,nlayer);
  m_weight =  cell(1,nlayer);
  v_weight =  cell(1,nlayer);
  m_bias = cell(1,nlayer);
  v_bias = cell(1,nlayer);
  m_weight_hat= cell(1,nlayer);
  v_weight_hat= cell(1,nlayer);
  m_bias_hat= cell(1,nlayer);
  v_bias_hat= cell(1,nlayer);
for in = 2:nlayer
    weight{in} = 0.1*(rand(arch(in),arch(in-1))-0.5);
    bias{in} = zeros(arch(in),1);  % 从0开始
    nabla_weight{in} = zeros(arch(in),arch(in-1));
    nabla_bias{in} = zeros(arch(in),1);
    m_weight{in} = zeros(size(weight{in}));
    v_weight{in} = zeros(size(weight{in}));
    m_bias{in} = zeros(size(bias{in}));
    v_bias{in} = zeros(size(bias{in}));
    m_weight_hat{in} = zeros(size(weight{in}));
    v_weight_hat{in} = zeros(size(weight{in}));
    m_bias_hat{in} = zeros(size(bias{in}));
    v_bias_hat{in} = zeros(size(bias{in}));
end

for in = 1:nlayer
    z{in} = zeros(arch(in),miniBatchSize);
end

accuracy= zeros(1,maxEpochs);
%% 迭代
for ip = 1:maxEpochs
    start_idx = (ip - 1) * num_data + 1;
    end_idx = ip * num_data;
    % 提取当前迭代使用的数据
    Ys = rx_data_train(:, start_idx:end_idx)';
    label = duplicated_array_train(:, start_idx:end_idx)';    
    ntrain  = length(Ys);
    total_loss = 0;
    batch_count = 0;
%% 训练
 for pos = 0:floor((ntrain-inputSize+parallel)/miniBatchSize)-parallel
     batch_count = batch_count + 1;
        for tap = 1:inputSize            
            x_train(tap,:) = Ys(pos*miniBatchSize+tap:parallel:pos*miniBatchSize+tap+(miniBatchSize-1)*parallel);
        end
        for class = 1:parallel
            y_train(class,:) = (label(pos*miniBatchSize+class+preTap:parallel:pos*miniBatchSize+class+preTap+(miniBatchSize-1)*parallel));

        end
    a{1} = x_train;
    [a,z]=bp_feedforward(@acti_leaky_relu,@acti_linear,weight,bias,nlayer,a,z);
    [weight,bias] = adam(@acti_leaky_relu_derivative,@acti_linear_prime,'quadratic',weight,bias,...
        nabla_weight,nabla_bias,nlayer,miniBatchSize,eta,a,z,y_train, ...
        m_weight, v_weight, m_bias, v_bias, m_weight_hat,v_weight_hat,m_bias_hat, ...
        v_bias_hat,ip,beta1,beta2,eps);%非线性反向传播

    %训练损失
    L_total = mean((a{nlayer} - y_train).^2, 'all');
    total_loss = total_loss + L_total;
 end
    train_loss(ip) = total_loss / batch_count;
%%  测试集 
    Ys = rx_data_test';
    label = duplicated_array_test';   
 %% X偏振Q路测试集数据及标签
    for tap = 1:inputSize
     x_valid(tap,:) = Ys(tap:parallel:end-inputSize+tap);
    end
    for pos = 1:parallel
     y_valid(pos,:) = label(pos+preTap:parallel:pos+end-inputSize+preTap);
    end
 %% 测试
    [accuracy(ip),yp,a0,z0] = evaluatemnist_pam4_nn(@acti_leaky_relu,@acti_linear,x_valid,y_valid,weight,bias,nlayer);

 %% 测试集损失函数
    linear_y_valid0 =y_valid(:);
    binary_sequence=PAM4_Decode_OSC(linear_y_valid0);
    [x1_size,x2_size] = size(binary_sequence);% 获取解码后数据尺寸
    data_nrz = reshape(binary_sequence,[1,x1_size*x2_size]);

   yp0=yp(:);
   data_eq=PAM4_Decode_OSC(yp0);
   [x1_size,x2_size] = size(data_eq);% 获取解码后数据尺寸
   data_eq_nrz = reshape(data_eq,[1,x1_size*x2_size]);

    temp_error_num = sum(data_eq_nrz ~= data_nrz);
    ber(ip) = temp_error_num/length(data_eq_nrz);
    figure(1)
    semilogy((1:ip),ber(1:ip));
    title(['BER=',num2str(ber(ip),'%.15f')]); 
    xlabel('epoch')
    ylabel('Bit error rate')
%%
figure(2)
val_loss(ip) = mean((a0 - y_valid).^2, 'all');
semilogy(1:ip, train_loss(1:ip), 'b-', 'LineWidth', 1.5);
hold on;
semilogy(1:ip, val_loss(1:ip), 'r--', 'LineWidth', 1.5);
hold off;
xlabel('Epoch');
ylabel('Loss');
legend('Training Loss', 'Validation Loss');
title('Loss Curve (Log Scale)');
grid on;

% %% 学习率调整
%     if mod(ip, 20) == 0 && ip > 200
%         eta = eta * 0.9;
%         % memory.eta = memory.eta * 0.9;
%     end
    % if mod(ip, 50) == 0
    %     eta = eta * 0.95; 
    % end
    % eta = max(eta,1e-7);
%% 早停机制
    if ber(ip) == 0
        break;
    end 
    % 检查误码率是否下降
    if ber(ip) < bestErrorRate 
        bestErrorRate = ber(ip); % 更新最佳误码率
        epochsSinceLastImprovement = 0; % 重置计数器
        bestValLoss = val_loss(ip);
        % 保存最佳模型
        bestWeights = weight;
        bestBiases = bias;
    else
        epochsSinceLastImprovement = epochsSinceLastImprovement + 1; % 增加计数器
    end
end