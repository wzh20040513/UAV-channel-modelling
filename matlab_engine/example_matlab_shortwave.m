clear;
sps = simulation_parameters; % 仿真参数控制类
sps.carrier_frequency = 0.003e9; % 设置载波频率
sps.setScenario('ShortWave_SkyWave_NLoS'); % sub-6 GHz/cmWave/mmWave/THz_自定义场景名称，如沙漠等_LoS/NLoS   注意与Config文件夹中的scen_XXXX.conf中的XXX严格对应

sps.day = 1; % 一年中的第1天
sps.latitude = 30/180*pi; % 纬度30度
sps.hour = 12; % 该天中的第几个小时
sps.R12 = 120; % 太阳黑子数
sps.Bx = 1e-7; % 磁感应强度
% 短波独有的配置设置


cm = channel_model(sps);   % 使用上面的设置生成对应的信道

% 天线初始化  入参含义：(array_type, no_elements, carrier_frequency, element_spacing,EfieldTheta,EfieldPhi,beta_z,beta_y,beta_x)
% tx_elevation_angle = app.beta_x_Tx.Value*pi/180;
% tx_azimuth_angle = app.beta_z_Tx.Value*pi/180;
cm.tx_array = antenna_array('linear',16,sps.carrier_frequency(1),0.5,[],[],60,0,45);
cm.rx_array = antenna_array('linear',2,sps.carrier_frequency(1),0.5,[],[],30,0,30);

% 设置Tx和Rx的运动轨迹
move_time = 1;
samp_rate = 100;
tx_ini_position = [0 0 20]; % Tx初始位置
rx_ini_position = [2000000 10 15]; % Rx初始位置
tx_speed = 0;
rx_speed = 0;
cm.tx_track = track('static', move_time, tx_speed, 0, tx_ini_position, [-1 1 0], samp_rate);
cm.rx_track = track('linear', move_time, rx_speed, 0, rx_ini_position, [-1 1 0], samp_rate);
% cm.rx_track = track('linear', move_time, 100, 0, rx_ini_position, [-1 1 0], samp_rate);

cm.clusters.num_clusters = 1; % 簇数量
cm.clusters.num_rays_each_cluster = 15;
cm.sim_params.scen_para.no_snaps_update = 100;

freq_sample = 100;
B = 0.004e6;
x = (0:freq_sample-1)/B*1e9;

% 计算小尺度衰落信道矩阵
[h_CIR, H_CTF, H, delay] = test_get_cir(cm, freq_sample, B); % 注意，此处用户设置的收发端天线tx_array、rx_array和运动轨迹对象tx_track、rx_track都放到了cm里面了，所以调用test_get_channelInfo的时候的入参只用了cm；这些函数的代码都可以更改

%计算大尺度衰落
[pathloss] = test_get_lsfs(cm);
pathloss


disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' [ cm\get_sps_time ] - ', '生成时域和多普勒域信道统计特性'));
freq_sample = 300;
B = 120e6;
deltaT = cm.rx_track.time_scale;
fDmax = (rx_speed + cm.tx_track.move_speed(1))/cm.sim_params.wavelength(1);
fD = -fDmax:(2*fDmax/100):fDmax;
i_txAntenna = 1; % 下面计算第1对天线，第1个子载波上的时域和多普勒域的信道特性
i_rxAntenna = 1;
i_carrier = 1;
loop = 300; % 重复300次，可修改
acf = zeros(length(deltaT), 1);
no_loop_eff = loop;

% Calculate and plot doppler PSD
tau = squeeze(delay(i_txAntenna, i_rxAntenna, 1, :));
PSDsim = 20*log10(abs(squeeze(H(i_txAntenna, i_rxAntenna, 1, :))));
stem(tau*1e9, PSDsim, 'b');
xlim([min(tau*1e9)*0.9 max(tau*1e9)*1.2]);
ylim([min(PSDsim) max(PSDsim)]);
title('doppler PSD');