clear;
sps = simulation_parameters; % 仿真参数控制类
sps.carrier_frequency = 2.6e9; % 设置载波频率
sps.setScenario('sub-6 GHz_UAV-UMa_NLoS'); % sub-6 GHz/cmWave/mmWave/THz_自定义场景名称，如沙漠等_LoS/NLoS   注意与Config文件夹中的scen_XXXX.conf中的XXX严格对应

cm = channel_model(sps);   % 使用上面的设置生成对应的信道

% 天线初始化  入参含义：(array_type, no_elements, carrier_frequency, element_spacing,EfieldTheta,EfieldPhi,beta_z,beta_y,beta_x)
% tx_elevation_angle = app.beta_x_Tx.Value*pi/180;
% tx_azimuth_angle = app.beta_z_Tx.Value*pi/180;
cm.tx_array = antenna_array('linear',16,sps.carrier_frequency(1),0.5,[],[],60,0,45);
cm.rx_array = antenna_array('linear',2,sps.carrier_frequency(1),0.5,[],[],30,0,30);

% 设置Tx和Rx的运动轨迹
[pos_est, vx_est] = droneLocalize3D();
move_time = 1;
samp_rate = 100;
tx_ini_position = [5 5 4]; % Tx初始位置
rx_ini_position = pos_est; % Rx初始位置
tx_speed = 0;
rx_speed = vx_est;
cm.tx_track = track('static', move_time, tx_speed, 0, tx_ini_position, [-1 1 0], samp_rate);
cm.rx_track = track('linear', move_time, rx_speed, vx_est, rx_ini_position, pos_est, samp_rate);
% cm.rx_track = track('linear', move_time, 100, 0, rx_ini_position, [-1 1 0], samp_rate);
cm.drone_tx = struct(...
    'rotor_num', 4,...
    'rotor_radius', 0.2,...
    'rotor_speed', 1200*pi/30,...
    'rotor_phase', [0, pi/2, pi, 3*pi/2],...
    'vel', [0, 0, 0],...
    'pos', tx_ini_position,...
    'vibration_amp', 0.05,...
    'vibration_freq', 50);

cm.drone_rx = struct(...
    'rotor_num', 4,...
    'rotor_radius', 0.2,...
    'rotor_speed', 1200*pi/30,...
    'rotor_phase', [0, pi/2, pi, 3*pi/2],...
    'vel', [vx_est, 0, 0],...
    'pos', pos_est,...
    'vibration_amp', 0.05,...
    'vibration_freq', 50);

cm.clusters.num_clusters = 10; % 簇数量
cm.clusters.num_rays_each_cluster = 15;
cm.sim_params.scen_para.no_snaps_update = 100;

freq_sample = 100;
B = 320e6;
x = (0:freq_sample-1)/B*1e9;

% 计算小尺度衰落信道矩阵
[h_CIR, H_CTF] = test_get_cir(cm, freq_sample, B); 
% 注意，此处用户设置的收发端天线tx_array、rx_array和运动轨迹对象tx_track、rx_track都放到了cm里面了，所以调用test_get_channelInfo的时候的入参只用了cm；这些函数的代码都可以更改
% 在主程序的循环外面，先跑一次“无微多普勒”的作为对比
cm_no_micro = cm; % 复制一份
cm_no_micro.drone_tx = struct(); % 清空无人机参数
cm_no_micro.drone_rx = struct();


%计算大尺度衰落
[pathloss, gasloss] = test_get_lsfs(cm);
pathloss;
gasloss;

disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' [ cm\get_sps_time ] - ', '生成时域和多普勒域信道统计特性'));
freq_sample = 300;
B = 120e6;
deltaT = cm.rx_track.time_scale;
fDmax = (rx_speed + cm.tx_track.move_speed(1))/cm.sim_params.wavelength(1);
fD = -fDmax:(2*fDmax/100):fDmax;
i_txAntenna = 1; % 下面计算第1对天线，第1个子载波上的时域和多普勒域的信道特性
i_rxAntenna = 1;
i_carrier = 1;
loop = 200; % 重复300次，可修改
acf = zeros(length(deltaT), 1);
no_loop_eff = loop;

[h_CIR_no_micro, ~] = test_get_cir(cm_no_micro, freq_sample, B);
% 计算无微多普勒的 ACF (取第一个天线对为例)
h_no_micro = squeeze(h_CIR_no_micro(1, 1, :, 1));
acf_no_micro = h_no_micro(1)' * h_no_micro.' / abs(h_no_micro(1)) ./ abs(h_no_micro.');
[fd, PSD_no_micro] = cp.get_DopplerPSD(deltaT, acf_no_micro.', fD);

for i_loop = 1: loop
    % First step: Obtain CIR
    [h_CIR, H_CTF] = test_get_cir(cm, freq_sample, B);

    % Second step: Calculate ACF
    h = squeeze(H_CTF(i_txAntenna, i_rxAntenna, 1: length(deltaT), i_carrier)); % 取第i_txAntenna到i_rxAntenna对天线 可调
    acf_sim = h(1)' * h.' / abs(h(1)) ./ abs(h.');
    if numel(acf_sim(isnan(acf_sim))) > 0
        no_loop_eff = no_loop_eff - 1;
    else
        acf = acf + acf_sim.';
    end
    % Third step: Calculate DS
    doppler = linspace(-fDmax, fDmax, length(deltaT));
    [doppler, doppler_PSD] = cp.get_DopplerPSD(deltaT, acf_sim.', doppler);
    [ dopplers, ~ ] = mf.calc_ds( doppler, doppler_PSD);
    doppler_spread(i_loop) = dopplers;
    % Fourth step: Calculate stationary time
    pdp = abs(squeeze(h_CIR(i_txAntenna, i_rxAntenna,1 :length(deltaT), :))).^2;
    signal(i_loop,:) = abs(squeeze(H_CTF(i_txAntenna, i_rxAntenna, 1:length(deltaT), i_carrier)));

    if mod(i_loop, 10) == 0
        disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' loop = [', num2str(loop), '] - 第[', num2str(i_loop), ']次'));
    end
end

% Plot ACF
acf = acf./max(1, no_loop_eff);
figure;
plot(deltaT, abs(acf)/max(abs(acf)),'linewidth', 1); grid on;
title('TACF');

% Calculate and plot doppler PSD
[fD2, PSDsim] = cp.get_DopplerPSD(deltaT, acf, fD);
figure;
plot(fD2, 10*log10(abs(PSDsim)),'Linewidth',1); grid on;
xlim([min(fD2) max(fD2)]);
title('doppler PSD');
% 画对比图
figure;
plot(fD2/1000, 10*log10(PSDsim), 'b', 'LineWidth', 1.5); hold on; % 有微多普勒
plot(fd/1000, 10*log10(PSD_no_micro), 'r--', 'LineWidth', 1.5); % 无微多普勒
grid on;
legend('含微多普勒', '不含微多普勒');
xlabel('多普勒频率 (kHz)');
ylabel('PSD (dB)');
title('微多普勒效应验证');
% Plot doppler spreads
[x_doppler_spread,c_doppler_spread] = mf.calc_cdf(doppler_spread, 100);
figure;
plot(x_doppler_spread,c_doppler_spread, 'Linewidth',1);
grid on;
title('doppler spreads');

% Plot LCR time
num_thresholds = 500;
% LCR_time = zeros(num_freqs, num_thresholds);
max_signal = max(signal(:));
max_deltaT = max(deltaT);
threshold = linspace(0, max_signal, num_thresholds);

for i_loop=1:loop
    sample = length(deltaT)-1;
    T = max_deltaT;
    for thre_index = 1:length(threshold)
        thre = threshold(thre_index);
        crossings = sum((signal(i_loop,1:sample-1) > thre) & (signal(i_loop,2:sample) <= thre));
        LCR_time(i_loop,thre_index) = crossings / T;
    end
end
avg_LCR_time = mean(LCR_time, 1);
figure;
plot(threshold, avg_LCR_time,'linewidth',1);
grid on;
title('LCR in time domain');
xlim([0, max(0.0001, max_signal)]);
ylim([0, max(0.0001, max(avg_LCR_time(:)))]*1.2);
