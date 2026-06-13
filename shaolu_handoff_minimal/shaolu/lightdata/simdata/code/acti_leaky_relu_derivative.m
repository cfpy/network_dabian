function dy = acti_leaky_relu_derivative(x)
    alpha = 0.01;
    dy = ones(size(x));  % 初始化导数全为1
    dy(x <= 0) = alpha;  % 对于x<=0的部分，导数为alpha
end