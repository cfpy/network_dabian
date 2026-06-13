function [weight,bias,delta_in2] = adam(hidenActiFcn,outputActiFcn,outputFcnType,weight,bias,nabla_weight,nabla_bias,nlayer,mini_batch_size,eta,a,z,y,m_weight, v_weight, m_bias, v_bias, ...
    m_weight_hat,v_weight_hat,m_bias_hat,v_bias_hat,ip,beta1,beta2,eps)
%BP_BACKPROPAGATION 此处显示有关此函数的摘要
%   此处显示详细说明
% C = (1/2)*(a{nlayer}-y).^2;
if strcmp(outputFcnType,'quadratic')
    delta = (a{nlayer}-y).*outputActiFcn(z{nlayer});
else
    delta = (a{nlayer}-y).*outputActiFcn(z{nlayer});
end
nabla_bias{end} = mean(delta,2);
nabla_weight{end} = (delta*a{end-1}')/mini_batch_size;
delta_in2 = [];  % 初始化
for in = nlayer-1:-1:2
    delta = weight{in+1}'*delta.*hidenActiFcn(z{in});
    nabla_bias{in} = mean(delta,2);
    nabla_weight{in} = (delta*a{in-1}')/mini_batch_size;
    if in == 2
        delta_in2 = delta;
    end
end

% % 为权重和偏置项分别初始化一阶矩估计（m）和二阶矩估计（v）
for in = 2:nlayer
   % weight{in} =  (1-eta*lambda/n)*weight{in} - eta*nabla_weight{in};
   % bias{in} = bias{in} - eta*nabla_bias{in};
    % 更新权重的一阶矩估计和二阶矩估计
    m_weight{in} = beta1*m_weight{in} + (1-beta1)*nabla_weight{in};
    v_weight{in} = beta2*v_weight{in} + (1-beta2)*(nabla_weight{in}.^2);
    m_weight_hat{in} = m_weight{in} / (1 - beta1^ip);
    v_weight_hat{in} = v_weight{in} / (1 - beta2^ip);
    % 更新权重
    weight{in} = weight{in} - eta * m_weight_hat{in} ./ (sqrt(v_weight_hat{in}) + eps);
    % 
    % 更新偏置项的一阶矩估计和二阶矩估计
    m_bias{in} = beta1*m_bias{in} + (1-beta1)*nabla_bias{in};
    v_bias{in} = beta2*v_bias{in} + (1-beta2)*(nabla_bias{in}.^2);
    m_bias_hat{in} = m_bias{in} / (1 - beta1^ip);
    v_bias_hat{in} = v_bias{in} / (1 - beta2^ip);
    % 更新偏置项
    bias{in} = bias{in} - eta * m_bias_hat{in} ./ (sqrt(v_bias_hat{in}) + eps);
    
end
end

