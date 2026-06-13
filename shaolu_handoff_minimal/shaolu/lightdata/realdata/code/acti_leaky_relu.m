function y = acti_leaky_relu(x)
    alpha = 0.01;
    y = max(x, alpha*x);
end