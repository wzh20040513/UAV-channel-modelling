%% 按照功率值归一化
% NMSE_ZTE.m
% 计算NMSE指标

function nmse = NMSE_ZTE(x, y, a, b)
x = x(:);
y = y(:);
switch nargin

    case 4
        x = x(a:b);
        y = y(a:b);
    case 3
        x = x(a:end);
        y = y(a:end);
    case 2

end

x = x / sqrt(mean(x .* conj(x)));
y = y / sqrt(mean(y .* conj(y)));
error = x - y;
nmse = 10 * log10(mean((abs(error)).^2)/mean((abs(x)).^2));
