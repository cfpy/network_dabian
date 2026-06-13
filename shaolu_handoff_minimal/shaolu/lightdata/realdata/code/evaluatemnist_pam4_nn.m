function [error,yp,a,z] = evaluatemnist_pam4_nn(hidenActiFcn,outputActiFcn,x_valid,y_valid,weight,bias,nlayer)
num = numel(y_valid);
a = x_valid;
for in = 2:nlayer-1
    w = weight{in};
    b = bias{in};
    z = bsxfun(@plus,w*a,b);
    a = hidenActiFcn(z);
end

w = weight{nlayer};
b = bias{nlayer};

z = bsxfun(@plus,w*a,b);
a = outputActiFcn(z);
yp = a;
yp(a < 0.5) = 0;
yp(a >= 0.5 & a < 1.5) = 1;
yp(a >= 1.5 & a < 2.5) = 2;
yp(a >= 2.5) = 3;
error = sum(sum(yp==y_valid))/num;
end
