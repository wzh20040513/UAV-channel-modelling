function [pos_est, vr_est] = droneLocalize3D()
% 非合作无人机三维定位 + 多普勒测速（纯净版 - 径向速度输出）
% 【约定】：径向速度 > 0 表示靠近基站，< 0 表示远离
% 输出：
%   pos_est - 估计三维坐标 [x, y, z] (m)
%   vr_est  - 估计径向速度 (m/s)

%% 1. 系统参数
c = 3e8;
fc = 5.8e9;
lambda = c/fc;

% 三维L型阵列
Nr = 4;
N_ant_total = 3*Nr;
d_ant = lambda/2;
rx_pos_x = (0:Nr-1)*d_ant;
rx_pos_y = (0:Nr-1)*d_ant;
rx_pos_z = (0:Nr-1)*d_ant;

% LFM信号参数
B = 100e6;
T = 10e-6;
K = B/T;
N = 2048;
t = linspace(-T/2, T/2, N);
Fs = N / T;

% 多脉冲参数
M = 128;
PRF = 1000;
PRI = 1 / PRF;
slow_time = (0:M-1) * PRI;

%% 2. 随机生成无人机真实状态（修改点1：支持三维运动）
x0_true = -50 + 100*rand;
y0_true = -50 + 100*rand;
z0_true = 5 + 5*rand;
pos0_true = [x0_true, y0_true, z0_true];

% 三维随机速度（不再局限于X方向）
vx_true = -10 + 20*rand;
vy_true = -10 + 20*rand;
vz_true = -2 + 4*rand;
vel_true = [vx_true, vy_true, vz_true];

% 慢时间维度位置序列（三维都随时间变化）
x_true_m = x0_true + vx_true * slow_time;
y_true_m = y0_true + vy_true * slow_time;
z_true_m = z0_true + vz_true * slow_time;

R_true_m = sqrt(x_true_m.^2 + y_true_m.^2 + z_true_m.^2);
theta_true = atan2(y0_true, x0_true);
phi_true = asin(z0_true / norm(pos0_true));

% 物理定义统一：靠近为正
u_true = [cos(phi_true)*cos(theta_true), cos(phi_true)*sin(theta_true), sin(phi_true)];
vr_true = -dot(u_true, vel_true); % 真实径向速度（用于内部验证，不输出）
fd_true = 2 * vr_true / lambda;

%% 3. 生成阵列接收信号
s = exp(1j * pi * K * t.^2);
y = zeros(N_ant_total, N, M);
SNR = 20;

for m = 1:M
    tau_m = 2 * R_true_m(m) / c;
    t_delayed = t - tau_m;
    s_delayed = exp(1j * pi * K * t_delayed.^2) .* exp(-1j * 2*pi*fc*tau_m);
    
    a_x = exp(-1j * 2*pi * rx_pos_x' * u_true(1) / lambda);
    a_y = exp(-1j * 2*pi * rx_pos_y' * u_true(2) / lambda);
    a_z = exp(-1j * 2*pi * rx_pos_z' * u_true(3) / lambda);
    a = [a_x; a_y; a_z];
    
    y(:, :, m) = awgn(a * s_delayed, SNR);
end

%% 4. MUSIC二维测角
y_all = reshape(y, N_ant_total, N*M);
Rxx = y_all * y_all' / (N*M);
[V, D] = eig(Rxx);
[~, idx] = sort(diag(D), 'descend');
Vn = V(:, idx(2:end));

theta_scan = -pi:0.005:pi;
phi_scan = 0:0.005:pi/2;
Pmusic = zeros(length(theta_scan), length(phi_scan));

for i = 1:length(theta_scan)
    for j = 1:length(phi_scan)
        th = theta_scan(i);
        ph = phi_scan(j);
        a_sx = exp(-1j*2*pi*rx_pos_x'*cos(ph)*cos(th)/lambda);
        a_sy = exp(-1j*2*pi*rx_pos_y'*cos(ph)*sin(th)/lambda);
        a_sz = exp(-1j*2*pi*rx_pos_z'*sin(ph)/lambda);
        a_s = [a_sx; a_sy; a_sz];
        Pmusic(i,j) = 1 / abs(a_s' * Vn * Vn' * a_s);
    end
end

[~, idx_max] = max(Pmusic(:));
[i_max, j_max] = ind2sub(size(Pmusic), idx_max);
theta_est = theta_scan(i_max);
phi_est = phi_scan(j_max);

% 修改点2：计算完整的三维单位矢量（不再只提取x分量）
u_est = [cos(phi_est)*cos(theta_est), cos(phi_est)*sin(theta_est), sin(phi_est)];

%% 5. DBF + 距离门跟踪
% 修改点3：使用完整的三维导向矢量进行波束形成
a_est_x = exp(-1j * 2*pi * rx_pos_x' * u_est(1) / lambda);
a_est_y = exp(-1j * 2*pi * rx_pos_y' * u_est(2) / lambda);
a_est_z = exp(-1j * 2*pi * rx_pos_z' * u_est(3) / lambda);
w_dbf = [a_est_x; a_est_y; a_est_z] / N_ant_total;

h = conj(fliplr(s));
N_pulse = length(s) + length(h) - 1;

y_pulse_matrix = zeros(N_pulse, M);
peak_idx_m = zeros(1, M);

for m = 1:M
    y_dbf_m = w_dbf' * y(:, :, m);
    y_pulse_m = conv(y_dbf_m, h);
    y_pulse_matrix(:, m) = y_pulse_m;
    [~, peak_idx_m(m)] = max(abs(y_pulse_m));
end

tau_est_first = (peak_idx_m(1) - length(s)) / Fs;
R_est_first = c * tau_est_first / 2;

x_slow = zeros(1, M);
for m = 1:M
    x_slow(m) = y_pulse_matrix(peak_idx_m(m), m);
end

%% 6. 多普勒估计 + 径向速度解算（修改点4：核心输出变更）
X_doppler = fftshift(fft(x_slow, M));
freq_axis = linspace(-PRF/2, PRF/2, M);
amp_doppler = abs(X_doppler);

[amp_peak, idx_fd] = max(amp_doppler);
if idx_fd <= 1 || idx_fd >= M
    fd_est = freq_axis(idx_fd);
else
    y1 = amp_doppler(idx_fd-1);
    y2 = amp_doppler(idx_fd);
    y3 = amp_doppler(idx_fd+1);
    delta = 0.5 * (y1 - y3) / (y1 - 2*y2 + y3);
    idx_fd_precise = idx_fd + delta;
    fd_est = interp1(1:M, freq_axis, idx_fd_precise, 'linear', 'extrap');
end

if abs(fd_est) > PRF/2
    warning('多普勒频移超范围，存在速度模糊！');
end

% 核心公式：直接由多普勒频移得到径向速度（雷达核心观测量）
vr_est = fd_est * lambda / 2;

%% 7. 定位解算
x_est = R_est_first * cos(phi_est) * cos(theta_est);
y_est = R_est_first * cos(phi_est) * sin(theta_est);
z_est = R_est_first * sin(phi_est);
pos_est = [x_est, y_est, z_est];

end