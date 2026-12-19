%% 输入为 x ，输出为 y ，画出 AMAM 和 AMPM 图
function y = amamampm(x, y, norm_value, a, b)

x = x(:);
y = y(:);
switch nargin

    case 5
        x = x(a:b);
        y = y(a:b);
    case 4
        x = x(a:end);
        y = y(a:end);
    case 2
        norm_value = 1;
end
% 
if norm_value == 0
    y1 = abs(y);% / max(abs(y));
    x1 = abs(x);% / max(abs(x));
else
    y1 = abs(y)/ max(abs(y)) * norm_value;
    x1 = abs(x)/ max(abs(x)) * norm_value;
end
subplot(1, 2, 1);
plot(x1, y1, '.');
hold on;
xlabel('Pin');
ylabel('Pout');
title('AM/AM');
z1 = angle(y./x) / pi * 180;
subplot(1, 2, 2);
plot(x1, z1, '.');
hold on;
xlabel('Pin');
ylabel('Phase');
title('AM/PM');

% %% 理想
%
% subplot(1,2,1);plot(x1,x1,'r.');hold on;
% legend('实际特性','理想特性') %可依次设置成你想要的名字
% z2=angle(x./x)/pi*180;
% subplot(1,2,2);plot(x1,z2,'r.');hold on;
% legend('实际特性','理想特性') %可依次设置成你想要的名字
