%% 非合作无人机三维定位+多普勒测速（修改版：重点估计径向速度）
clear; clc; close all;

%% 1. 系统参数定义（保持不变）
c = 3e8;                % 光速 m/s
fc = 5.8e9;             % 载波频率 Hz
lambda = c/fc;          % 载波波长 m

% 三维L型天线阵列（X/Y/Z三轴）
Nr = 4;                 % 每轴天线数量
N_ant_total = 3*Nr;     % 天线总数
d_ant = lambda/2;       % 阵元间距（半波长）
rx_pos_x = (0:Nr-1)*d_ant;  % X轴天线坐标
rx_pos_y = (0:Nr-1)*d_ant;  % Y轴天线坐标
rx_pos_z = (0:Nr-1)*d_ant;  % Z轴天线坐标
base_pos = [0, 0, 0];       % 接收基站坐标原点

% LFM线性调频信号参数（测距用）
B = 100e6;             % 信号带宽 Hz
T = 10e-6;             % 脉冲宽度 s
K = B/T;               % 调频率
N = 2048;              % 采样点数
t = linspace(-T/2, T/2, N);  % 快时间轴
Fs = N / T;            % 采样率
range_res = c/(2*B);   % 距离分辨率

% 多脉冲相干处理参数（测速用）
M = 128;                 % 脉冲数
PRF = 1000;              % 脉冲重复频率
PRI = 1 / PRF;           % 脉冲重复周期
slow_time = (0:M-1) * PRI;% 慢时间轴
v_max_unamb = lambda * PRF / 4;  % 最大不模糊速度
freq_res = PRF / M;      % 多普勒频移分辨率

%% 2. 无人机真实运动参数（修改点1：三维随机运动）
% 初始三维位置（随机）
x0_true = -50 + 100*rand;
y0_true = -50 + 100*rand;
z0_true = 5 + 5*rand;
pos0_true = [x0_true, y0_true, z0_true];

% ==================== 修改开始 ====================
% 速度：三维随机运动（不再局限于X方向）
vx_true = -10 + 20*rand; % X方向速度
vy_true = -10 + 20*rand; % Y方向速度
vz_true = -2 + 4*rand;   % Z方向速度（通常慢一些）
vel_true = [vx_true, vy_true, vz_true];

% 慢时间维度位置序列（三维都随时间变化）
x_true_m = x0_true + vx_true * slow_time;
y_true_m = y0_true + vy_true * slow_time;
z_true_m = z0_true + vz_true * slow_time;
% ==================== 修改结束 ====================

% 球坐标参数
R_true_m = sqrt(x_true_m.^2 + y_true_m.^2 + z_true_m.^2);          % 斜距
theta_true = atan2(y0_true, x0_true);                              % 方位角
phi_true = asin(z0_true / norm(pos0_true));                        % 仰角

% ==================== 核心定义1：全链路统一 ====================
% 单位位置矢量 u：从基站指向目标，u = [x/R, y/R, z/R]
u_true = [cos(phi_true)*cos(theta_true), cos(phi_true)*sin(theta_true), sin(phi_true)];
% 径向速度定义：vr>0=目标靠近基站，vr<0=目标远离基站
% 物理公式：vr = -dR/dt = - (位置矢量·速度矢量)/R = -u·vel_true
vr_true = -dot(u_true, vel_true);
% 雷达标准多普勒公式：fd = 2*vr/lambda（靠近fd>0，远离fd<0，和物理规律完全一致）
fd_true = 2 * vr_true / lambda;

%% 3. 生成多脉冲阵列接收信号（含噪声）（保持不变）
s = exp(1j * pi * K * t.^2);           % 发射LFM信号
y = zeros(N_ant_total, N, M);          % 接收信号三维矩阵
SNR = 20;                              % 信噪比

for m = 1:M
    tau_m = 2 * R_true_m(m) / c;                  % 双程时延
    t_delayed = t - tau_m;                        % 时延快时间
    % 回波信号：包含LFM时延项 + 载波相位项（含多普勒调制）
    s_delayed = exp(1j * pi * K * t_delayed.^2) .* exp(-1j * 2*pi*fc*tau_m);
    
    % 三维阵列导向矢量（远场平面波标准定义，相位无符号错误）
    a_x = exp(-1j * 2*pi * rx_pos_x' * u_true(1) / lambda);
    a_y = exp(-1j * 2*pi * rx_pos_y' * u_true(2) / lambda);
    a_z = exp(-1j * 2*pi * rx_pos_z' * u_true(3) / lambda);
    a = [a_x; a_y; a_z];
    
    y(:, :, m) = awgn(a * s_delayed, SNR);  % 加入高斯白噪声
end

%% 4. MUSIC算法二维DOA估计（方位角+仰角）（保持不变）
y_all = reshape(y, N_ant_total, N*M);       % 数据重排：阵元数×快时间×慢时间 → 阵元数×总采样数
Rxx = y_all * y_all' / (N*M);              % 阵列接收数据协方差矩阵
[V, D] = eig(Rxx);                         % 特征值分解
[~, idx] = sort(diag(D), 'descend');       % 特征值降序排序
Vn = V(:, idx(2:end));                     % 噪声子空间（剔除1个大特征值对应的信号子空间）

% 角度扫描范围
theta_scan = -pi:0.005:pi;
phi_scan = 0:0.005:pi/2;
Pmusic = zeros(length(theta_scan), length(phi_scan));

% MUSIC空间谱遍历计算
for i = 1:length(theta_scan)
    for j = 1:length(phi_scan)
        th = theta_scan(i);
        ph = phi_scan(j);
        % 扫描导向矢量
        a_sx = exp(-1j*2*pi*rx_pos_x'*cos(ph)*cos(th)/lambda);
        a_sy = exp(-1j*2*pi*rx_pos_y'*cos(ph)*sin(th)/lambda);
        a_sz = exp(-1j*2*pi*rx_pos_z'*sin(ph)/lambda);
        a_s = [a_sx; a_sy; a_sz];
        % MUSIC空间谱
        Pmusic(i,j) = 1 / abs(a_s' * Vn * Vn' * a_s);
    end
end

% 提取谱峰，得到角度估计值
[~, idx_max] = max(Pmusic(:));
[i_max, j_max] = ind2sub(size(Pmusic), idx_max);
theta_est = theta_scan(i_max);
phi_est = phi_scan(j_max);

% 估计的单位位置矢量（用于后续投影计算）
u_est = [cos(phi_est)*cos(theta_est), cos(phi_est)*sin(theta_est), sin(phi_est)];

%% 5. DBF数字波束形成 + 距离门跟踪（保持不变）
% 基于估计角度的DBF加权矢量
w_dbf = [exp(-1j * 2*pi * rx_pos_x' * u_est(1) / lambda); ...
         exp(-1j * 2*pi * rx_pos_y' * u_est(2) / lambda); ...
         exp(-1j * 2*pi * rx_pos_z' * u_est(3) / lambda)] / N_ant_total;

h = conj(fliplr(s));                % LFM信号匹配滤波器
N_pulse = length(s) + length(h) - 1;% 脉冲压缩后长度

y_pulse_matrix = zeros(N_pulse, M);
peak_idx_m = zeros(1, M);

for m = 1:M
    y_dbf_m = w_dbf' * y(:, :, m);      % 波束形成，增强目标方向信号
    y_pulse_m = conv(y_dbf_m, h);       % 脉冲压缩，获得距离高分辨率
    y_pulse_matrix(:, m) = y_pulse_m;
    [~, peak_idx_m(m)] = max(abs(y_pulse_m));  % 提取每个脉冲的距离门峰值位置
end

% 初始距离估计
tau_est_first = (peak_idx_m(1) - length(s)) / Fs;
R_est_first = c * tau_est_first / 2;

% 提取距离门内的慢时间序列（用于多普勒测速）
x_slow = zeros(1, M);
for m = 1:M
    x_slow(m) = y_pulse_matrix(peak_idx_m(m), m);
end

%% 6. 高精度多普勒频移估计 + 径向速度解算（修改点2：逻辑梳理）
X_doppler = fftshift(fft(x_slow, M));       % 慢时间FFT，fftshift对齐零频
freq_axis = linspace(-PRF/2, PRF/2, M);     % 多普勒频率轴
amp_doppler = abs(X_doppler);               % 多普勒幅度谱

% 二次插值消除栅栏效应，提高频移估计精度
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

% ==================== 修改开始 ====================
% 核心步骤：直接由多普勒频移反推径向速度（这是雷达最直接的测量量）
vr_est = fd_est * lambda / 2;

% 辅助步骤：如果非要反推X方向速度（仅作为对比，非必须）
% 注意：如果目标主要运动不在X方向，这个误差会很大
vx_est = - vr_est / u_est(1); 
% ==================== 修改结束 ====================

%% 7. 三维定位解算与误差计算（保持不变）
x_est = R_est_first * cos(phi_est) * cos(theta_est);
y_est = R_est_first * cos(phi_est) * sin(theta_est);
z_est = R_est_first * sin(phi_est);
pos_est = [x_est, y_est, z_est];

% 各项误差计算
pos_error = norm(pos_est - pos0_true);
theta_error = abs(theta_est - theta_true) * 180/pi;
phi_error = abs(phi_est - phi_true) * 180/pi;
R_error = abs(R_est_first - R_true_m(1));
vx_error = abs(vx_est - vx_true);
vr_error = abs(vr_est - vr_true);  % 径向速度误差
fd_error = abs(fd_est - fd_true);

%% 8. 结果输出（修改点3：调整输出优先级）
fprintf('==========================================\n');
fprintf('      非合作无人机定位与测速系统\n');
fprintf('==========================================\n');
fprintf('【核心雷达观测值】\n');
fprintf('  真实径向速度：%.2f m/s\n', vr_true);
fprintf('  估计径向速度：%.2f m/s\n', vr_est);
fprintf('  径向速度误差：%.4f m/s\n', vr_error);
fprintf('  真实多普勒频移：%.2f Hz\n', fd_true);
fprintf('  估计多普勒频移：%.2f Hz\n', fd_est);
fprintf('  频移误差：%.2f Hz\n', fd_error);
fprintf('---------------------------------------------------\n');
fprintf('【定位结果】\n');
fprintf('  真实位置：[%.2f, %.2f, %.2f] m\n', pos0_true);
fprintf('  估计位置：[%.2f, %.2f, %.2f] m\n', pos_est);
fprintf('  定位误差：%.4f m\n', pos_error);
fprintf('  真实距离：%.2f m | 估计距离：%.2f m | 误差：%.4f m\n', R_true_m(1), R_est_first, R_error);
fprintf('---------------------------------------------------\n');
fprintf('【辅助信息】\n');
fprintf('  真实方位角：%.2f° | 估计方位角：%.2f° | 误差：%.4f°\n', theta_true*180/pi, theta_est*180/pi, theta_error);
fprintf('  真实仰角：%.2f° | 估计仰角：%.2f° | 误差：%.4f°\n', phi_true*180/pi, phi_est*180/pi, phi_error);
fprintf('  目标真实三维速度：[%.2f, %.2f, %.2f] m/s\n', vx_true, vy_true, vz_true);
fprintf('  反推X方向速度：[%.2f] m/s | 误差：%.4f m/s (仅参考)\n', vx_est, vx_error);


%% 9. 结果可视化（略作优化）
figure('Color','w','Position',[100,100,1000,500]);

% 3D定位结果图
subplot(1,2,1);
plot3(base_pos(1),base_pos(2),base_pos(3),'rs','MarkerSize',14,'MarkerFaceColor','r'); hold on;
plot3(pos0_true(1),pos0_true(2),pos0_true(3),'bo','MarkerSize',12,'MarkerFaceColor','b');
plot3(pos_est(1),pos_est(2),pos_est(3),'gd','MarkerSize',12,'MarkerFaceColor','g');
% 绘制速度矢量（新增）
quiver3(pos0_true(1),pos0_true(2),pos0_true(3), vx_true, vy_true, vz_true, 2, 'k-', 'LineWidth', 2, 'DisplayName','真实速度矢量');
plot3([base_pos(1),pos0_true(1)],[base_pos(2),pos0_true(2)],[base_pos(3),pos0_true(3)],'b--','LineWidth',1.5);
plot3([base_pos(1),pos_est(1)],[base_pos(2),pos_est(2)],[base_pos(3),pos_est(3)],'g--','LineWidth',1.5);
xlabel('X (m)'); ylabel('Y (m)'); zlabel('Z (m)');
title(sprintf('3D 定位 | 径向速度误差 = %.4f m/s', vr_error));
legend('地面基站','真实初始位置','估计初始位置','真实速度矢量','Location','best');
grid on; axis equal; view(40,30);

% 多普勒频谱图
subplot(1,2,2);
plot(freq_axis, amp_doppler, 'LineWidth', 1.5,'DisplayName','多普勒频谱'); hold on;
xline(fd_true, 'r--', 'LineWidth', 1.5, 'DisplayName','真实频移');
xline(fd_est, 'g--', 'LineWidth', 1.5, 'DisplayName','估计频移');
xlabel('多普勒频率 (Hz)'); ylabel('幅度');
title(['慢时间多普勒频谱 | vr_{true} = ', num2str(vr_true, '%.2f'), ' m/s']);
legend('Location','best');
grid on; xlim([-PRF/2, PRF/2]);
hold off;