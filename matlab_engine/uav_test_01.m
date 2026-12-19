%% 无人机微多普勒效应建模与分析
clear; clc; close all;

%% 1. 系统与无人机参数配置 
% 雷达参数
fc = 77e9;             % 载波频率 77GHz（车载/安防雷达常用）
c = 3e8;               % 光速 (m/s)
lambda = c/fc;         % 波长 (m)
PRF = 10e3;            % 脉冲重复频率 (Hz)
PRT = 1/PRF;           % 脉冲重复周期 (s)
N_pulse = 512;         % 脉冲数
t_pulse = 0:PRT:(N_pulse-1)*PRT; % 慢时间轴（脉冲维度）
B = 500e6;             % 雷达带宽 (Hz)
tau = 1/B;             % 脉宽 (s)
f_s = 2*B;             % 采样率 (Hz)
t_fast = 0:1/f_s:tau-1/f_s; % 快时间轴（距离维度）

% 无人机核心参数（四旋翼为例）
drone = struct(...
    'type', '四旋翼',...
    'rotor_num', 4,...          % 旋翼数量
    'rotor_radius', 0.2,...     % 旋翼半径 (m)
    'rotor_speed', 1200*pi/30,...% 旋翼转速 (rad/s) ：1200转/分钟
    'rotor_phase', [0, pi/2, pi, 3*pi/2],... % 各旋翼初始相位（四旋翼正交）
    'vel', [5, 0, 0],...        % 无人机整体飞行速度 [vx,vy,vz] (m/s)
    'pos', [100, 0, 50],...     % 无人机初始位置 [x,y,z] (m)，雷达在原点
    'vibration_amp', 0.05,...   % 机身振动幅度 (m)
    'vibration_freq', 50);      % 机身振动频率 (Hz)

%% 2. 微多普勒效应计算
% 2.1 计算无人机整体运动的主多普勒频移
r = sqrt(drone.pos(1)^2 + drone.pos(2)^2 + drone.pos(3)^2); % 初始距离
v_r = (drone.pos(1)*drone.vel(1) + drone.pos(2)*drone.vel(2) + drone.pos(3)*drone.vel(3))/r; % 径向速度
f_d_main = 2*v_r/lambda; % 主多普勒频移 (Hz)

% 2.2 计算旋翼旋转产生的微多普勒
f_d_rotor = zeros(drone.rotor_num, N_pulse); % 各旋翼微多普勒
for n = 1:drone.rotor_num
    % 旋翼旋转角度随时间变化
    theta = drone.rotor_speed * t_pulse + drone.rotor_phase(n);
    % 旋翼尖端径向速度分量（考虑旋转方向）
    v_rotor_r = drone.rotor_radius * drone.rotor_speed .* cos(theta);
    % 旋翼微多普勒频移
    f_d_rotor(n,:) = 2*v_rotor_r/lambda;
end
f_d_rotor_total = sum(f_d_rotor, 1); % 所有旋翼微多普勒叠加

% 2.3 计算机身振动的微多普勒
v_vib_r = 2*pi*drone.vibration_freq * drone.vibration_amp * cos(2*pi*drone.vibration_freq*t_pulse);
f_d_vib = 2*v_vib_r/lambda;

% 2.4 总微多普勒频移
f_d_total = f_d_main + f_d_rotor_total + f_d_vib;

%% 3. 生成雷达回波信号
echo = zeros(size(t_fast,2), size(t_pulse,2)); % 回波矩阵 [快时间, 慢时间]
for m = 1:N_pulse % 遍历每个脉冲（慢时间）
    % 距离随时间变化（整体运动+振动）
    r_t = r + v_r*t_pulse(m) + drone.vibration_amp*sin(2*pi*drone.vibration_freq*t_pulse(m));
    % 快时间维度回波（基带）
    tau_delay = 2*r_t/c; % 时延
    echo(:,m) = exp(1j*2*pi*fc*(t_fast - tau_delay)) .* ... % 载波相位
                exp(1j*2*pi*f_d_total(m)*t_pulse(m)) .* ...   % 微多普勒调制
                hamming(length(t_fast))'; % 加窗降低旁瓣
end
% 添加高斯白噪声
snr = 10; % 信噪比 (dB)
echo = awgn(echo, snr, 'measured');

%% 4. 时频分析
% 采用STFT进行时频分析
win_len = 64; % 窗长
win = hamming(win_len); % 汉明窗
overlap = 0.5; % 重叠率
[S, f_axis, t_axis] = stft(sum(echo,1), PRF, 'Window', win, ...
    'OverlapLength', round(overlap*win_len), 'FFTLength', 1024);

% 重新生成多普勒频率轴
n_freq = size(S, 1);  % STFT结果的频率维度（标量）
n_time = size(S, 2);  % STFT结果的时间维度（标量）
f_axis = linspace(-PRF/2, PRF/2, n_freq); % 多普勒频率轴（标量长度）
t_axis = linspace(0, N_pulse*PRT, n_time); % 时间轴（标量长度）

% 对STFT结果进行fftshift，使零频居中
S_shifted = fftshift(S, 1);
f_axis_shifted = linspace(-PRF/2, PRF/2, n_freq); % 移位后的频率轴

%% 5. 可视化
% 5.1 微多普勒频移时域曲线
figure('Color','w');
subplot(2,1,1);
plot(t_pulse, f_d_total, 'LineWidth',1.2);
hold on;
plot(t_pulse, f_d_main*ones(size(t_pulse)), 'r-', 'LineWidth',1);
plot(t_pulse, f_d_main + f_d_rotor_total, 'g--', 'LineWidth',1);
xlabel('时间 (s)'); ylabel('多普勒频移 (Hz)');
title('无人机微多普勒频移时域特性');
legend('总微多普勒','主多普勒（整体运动）','主+旋翼微多普勒');
grid on; box on;

% 5.2 时频分布图
subplot(2,1,2);
imagesc(t_axis, f_axis_shifted/1000, 20*log10(abs(S_shifted))); % 转换为kHz，dB刻度
colormap(jet); colorbar;
xlabel('时间 (s)'); ylabel('多普勒频率 (kHz)');
title('无人机微多普勒时频分布');
axis tight; box on;

% 5.3 单旋翼微多普勒对比
figure('Color','w');
for n = 1:drone.rotor_num
    subplot(2,2,n);
    plot(t_pulse, f_d_rotor(n,:), 'LineWidth',1);
    xlabel('时间 (s)'); ylabel('多普勒频移 (Hz)');
    title(['旋翼', num2str(n), '微多普勒']);
    grid on; box on;
end
