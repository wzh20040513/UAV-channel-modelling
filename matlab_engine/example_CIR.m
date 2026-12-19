function [out_d3d, out_pl, out_t, out_tacf, out_fd, out_psd, out_ds_x, out_ds_y, out_lcr_x, out_lcr_y, out_aoa, out_power, out_rx_pos_history] = example_CIR(in_freq_ghz, in_rx_speed, in_scenario, in_antenna_json)
sps = simulation_parameters; 
sps.carrier_frequency = in_freq_ghz * 1e9; 
sps.setScenario(char(in_scenario)); 
cm = channel_model(sps);  

% ====== 天线配置：由前端 JSON 驱动 ======
tx_cfg = struct('type', 'ULA', 'elements_row', 1, 'elements_col', 16, 'spacing_row', 0.5, 'spacing_col', 0.5, 'rot_x', 45, 'rot_y', 0, 'rot_z', 60, 'polarization', 'vertical');
rx_cfg = struct('type', 'ULA', 'elements_row', 1, 'elements_col', 2, 'spacing_row', 0.5, 'spacing_col', 0.5, 'rot_x', 30, 'rot_y', 0, 'rot_z', 30, 'polarization', 'vertical');
if nargin >= 4 && ~isempty(in_antenna_json)
    try
        ant_cfgs = jsondecode(char(in_antenna_json));
        if isstruct(ant_cfgs)
            for i_cfg = 1:numel(ant_cfgs)
                cfg = ant_cfgs(i_cfg);
                if isfield(cfg, 'role') && strcmpi(string(cfg.role), "tx")
                    tx_cfg = cfg;
                elseif isfield(cfg, 'role') && strcmpi(string(cfg.role), "rx")
                    rx_cfg = cfg;
                end
            end
        end
    catch
    end
end
if ~isfield(tx_cfg, 'type'), tx_cfg.type = 'ULA'; end
if ~isfield(tx_cfg, 'elements_row'), tx_cfg.elements_row = 1; end
if ~isfield(tx_cfg, 'elements_col'), tx_cfg.elements_col = 16; end
if ~isfield(tx_cfg, 'spacing_row'), tx_cfg.spacing_row = 0.5; end
if ~isfield(tx_cfg, 'spacing_col'), tx_cfg.spacing_col = 0.5; end
if ~isfield(tx_cfg, 'rot_x'), tx_cfg.rot_x = 45; end
if ~isfield(tx_cfg, 'rot_y'), tx_cfg.rot_y = 0; end
if ~isfield(tx_cfg, 'rot_z'), tx_cfg.rot_z = 60; end
if ~isfield(tx_cfg, 'polarization'), tx_cfg.polarization = 'vertical'; end
if ~isfield(rx_cfg, 'type'), rx_cfg.type = 'ULA'; end
if ~isfield(rx_cfg, 'elements_row'), rx_cfg.elements_row = 1; end
if ~isfield(rx_cfg, 'elements_col'), rx_cfg.elements_col = 2; end
if ~isfield(rx_cfg, 'spacing_row'), rx_cfg.spacing_row = 0.5; end
if ~isfield(rx_cfg, 'spacing_col'), rx_cfg.spacing_col = 0.5; end
if ~isfield(rx_cfg, 'rot_x'), rx_cfg.rot_x = 30; end
if ~isfield(rx_cfg, 'rot_y'), rx_cfg.rot_y = 0; end
if ~isfield(rx_cfg, 'rot_z'), rx_cfg.rot_z = 30; end
if ~isfield(rx_cfg, 'polarization'), rx_cfg.polarization = 'vertical'; end

tx_type = lower(string(tx_cfg.type));
rx_type = lower(string(rx_cfg.type));
if tx_type == "upa"
    cm.tx_array = antenna_array('planar', max(1, round(tx_cfg.elements_row)), max(1, round(tx_cfg.elements_col)), sps.carrier_frequency(1), max(0.1, tx_cfg.spacing_row), max(0.1, tx_cfg.spacing_col), [], [], [tx_cfg.rot_z tx_cfg.rot_y tx_cfg.rot_x]);
elseif tx_type == "cylindrical"
    cm.tx_array = antenna_array('cylindrical', max(1, round(tx_cfg.elements_row)), max(1, round(tx_cfg.elements_col)), sps.carrier_frequency(1), max(0.1, tx_cfg.spacing_row), max(0.1, tx_cfg.spacing_col), [], [], [tx_cfg.rot_z tx_cfg.rot_y tx_cfg.rot_x]);
else
    tx_no_elements = max(1, round(tx_cfg.elements_row) * round(tx_cfg.elements_col));
    cm.tx_array = antenna_array('linear', tx_no_elements, sps.carrier_frequency(1), max(0.1, tx_cfg.spacing_col), [], [], tx_cfg.rot_z, tx_cfg.rot_y, tx_cfg.rot_x);
end
if rx_type == "upa"
    cm.rx_array = antenna_array('planar', max(1, round(rx_cfg.elements_row)), max(1, round(rx_cfg.elements_col)), sps.carrier_frequency(1), max(0.1, rx_cfg.spacing_row), max(0.1, rx_cfg.spacing_col), [], [], [rx_cfg.rot_z rx_cfg.rot_y rx_cfg.rot_x]);
elseif rx_type == "cylindrical"
    cm.rx_array = antenna_array('cylindrical', max(1, round(rx_cfg.elements_row)), max(1, round(rx_cfg.elements_col)), sps.carrier_frequency(1), max(0.1, rx_cfg.spacing_row), max(0.1, rx_cfg.spacing_col), [], [], [rx_cfg.rot_z rx_cfg.rot_y rx_cfg.rot_x]);
else
    rx_no_elements = max(1, round(rx_cfg.elements_row) * round(rx_cfg.elements_col));
    cm.rx_array = antenna_array('linear', rx_no_elements, sps.carrier_frequency(1), max(0.1, rx_cfg.spacing_col), [], [], rx_cfg.rot_z, rx_cfg.rot_y, rx_cfg.rot_x);
end

% 天线增益公式：G_array(dB)=10log10(Ntx*Nrx)-P_pol-P_pointing
tx_elements = max(1, round(tx_cfg.elements_row) * round(tx_cfg.elements_col));
rx_elements = max(1, round(rx_cfg.elements_row) * round(rx_cfg.elements_col));
polar_tx = "vertical";
polar_rx = "vertical";
if isfield(tx_cfg, 'polarization'), polar_tx = lower(string(tx_cfg.polarization)); end
if isfield(rx_cfg, 'polarization'), polar_rx = lower(string(rx_cfg.polarization)); end
pol_penalty_db = 0;
if ~(polar_tx == "ideal" || polar_rx == "ideal" || polar_tx == polar_rx)
    pol_penalty_db = 3.0;
end
tx_rot = [double(tx_cfg.rot_z), double(tx_cfg.rot_y), double(tx_cfg.rot_x)];
rx_rot = [double(rx_cfg.rot_z), double(rx_cfg.rot_y), double(rx_cfg.rot_x)];
pointing_mismatch = norm(tx_rot - rx_rot) / 180.0;
pointing_penalty_db = min(6.0, max(0.0, 6.0 * pointing_mismatch));
antenna_gain_db = 10 * log10(double(tx_elements * rx_elements)) - pol_penalty_db - pointing_penalty_db;

% 设置Tx和Rx的运动轨迹
move_time = 2;
samp_rate = 200;
tx_ini_position = [50 50 40]; % Tx初始位置
rx_ini_position = [0 0 1]; % Rx初始位置
tx_speed = 0;
rx_speed = in_rx_speed;
cm.tx_track = track('static', move_time, tx_speed, 0, tx_ini_position, [-1 1 0], samp_rate);
cm.rx_track = track('linear', move_time, rx_speed, 0, rx_ini_position, [-1 1 0], samp_rate);
% cm.rx_track = track('linear', move_time, 100, 0, rx_ini_position, [-1 1 0], samp_rate);

cm.clusters.num_clusters = 10; % 簇数量
cm.clusters.num_rays_each_cluster = 15;
cm.sim_params.scen_para.no_snaps_update = 100;

freq_sample = 300;
B = 320e6;
x = (0:freq_sample-1)/B*1e9;
% ====== 🌟 终极修复：全量注入 3GPP 所需的几何统计参数 ======
if contains(char(in_scenario), '3GPP')
    % 1. 先算出初始 3D 距离作为基准
    d_init = sqrt(sum((tx_ini_position - rx_ini_position).^2));
    
    % 2. 提取参数结构体副本
    sp = cm.sim_params.scen_para;
    
    % 3. 一次性补齐 3GPP 算法可能索要的所有字段
    % 如果字段不存在，我们就根据初始距离给它一个合理的范围（上下浮动 10%）
    if ~isfield(sp, 'd_Tx_mean'), sp.d_Tx_mean = d_init; end
    if ~isfield(sp, 'd_Tx_min'),  sp.d_Tx_min = d_init * 0.9; end
    if ~isfield(sp, 'd_Tx_max'),  sp.d_Tx_max = d_init * 1.1; end
    if ~isfield(sp, 'd_Rx_mean'), sp.d_Rx_mean = d_init; end
    if ~isfield(sp, 'd_Rx_min'),  sp.d_Rx_min = d_init * 0.9; end
    if ~isfield(sp, 'd_Rx_max'),  sp.d_Rx_max = d_init * 1.1; end
    
    % 4. 将补齐后的参数重新塞回 cm 对象
    cm.sim_params.scen_para = sp;
end
% ========================================================

% 接下来才是你原来的代码（此时应该是第 50 行左右了）
[ result, delay, lsps, ssps ] = cm.get_CIR([]);
%计算小尺度衰落矩阵
[ result, delay, lsps, ssps ] = cm.get_CIR([]);
[H, delay] = mf.result2H(result, delay); % B5G中的H no_txAntenna * no_rxAntenna * snaps * m*n
H_CTF = mf.H2ctf(H, freq_sample, B, delay,[]); % H, freq_sample, B, delay, 第一对用户
h_CIR = ifft(H_CTF, [], 4);

% 计算大尺度衰落
addpath(genpath(strcat('@channel_model', filesep, 'lsf'))); % 保险意见加一下路径

fc_GHz = cm.sim_params.carrier_frequency' / 1e9;
no_F = numel(fc_GHz);
txPos = cm.tx_track.positions';
rxPos = cm.rx_track.positions';

% Calculate the distance between Tx and Rx
d_3d = sqrt( sum( (txPos - rxPos).^2 , 1 ) );
% Set a minimum distance of 0.1 m to avoid artifacts
d_3d( d_3d < 0.1 ) = 0.1;

disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' [cm\lsfs\get_lsfs] - ', '生成大尺度衰落路径损耗pl'));
pathloss = get_pl(cm, cm.tx_track, cm.rx_track, fc_GHz, d_3d)

% 大气吸收损耗
lsf_confs.T = 15;
lsf_confs.P = 101300.0;
lsf_confs.W = 7.5;
gasloss = gaspl(d_3d, fc_GHz*1e9, lsf_confs.T, lsf_confs.P, lsf_confs.W)
pathloss_effective = pathloss + gasloss - antenna_gain_db;

disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' [ cm\get_sps_time ] - ', '生成时域和多普勒域信道统计特性'));
freq_sample = 300;
B = 120e6;
deltaT = cm.rx_track.time_scale;
fDmax = (rx_speed + cm.tx_track.move_speed(1))/cm.sim_params.wavelength(1);
fD = -fDmax:(2*fDmax/100):fDmax;
i_txAntenna = 1; % 下面计算第1对天线，第1个子载波上的时域和多普勒域的信道特性
i_rxAntenna = 1;
i_carrier = 1;
loop = 20; % 重复300次，可修改
acf = zeros(length(deltaT), 1);
no_loop_eff = loop;

for i_loop = 1: loop
    % First step: Obtain CIR
    [ result, delay, lsps, ssps ] = cm.get_CIR([]);
    [H, delay] = mf.result2H(result, delay); % B5G中的H no_txAntenna * no_rxAntenna * snaps * m*n
    H_CTF = mf.H2ctf(H, freq_sample, B, delay,[]); % H, freq_sample, B, delay,
    h_CIR = ifft(H_CTF, [], 4);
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
out_t = deltaT;
out_tacf = abs(acf)/max(abs(acf));



% Calculate and plot doppler PSD
[fD2, PSDsim] = cp.get_DopplerPSD(deltaT, acf, fD);
out_fd = fD2;
out_psd = 10*log10(abs(PSDsim));

% Plot doppler spreads
[x_doppler_spread,c_doppler_spread] = mf.calc_cdf(doppler_spread, 100);
out_ds_x = x_doppler_spread;
out_ds_y = c_doppler_spread;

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
out_lcr_x = threshold;
out_lcr_y = avg_LCR_time;
% 5. 大尺度衰落路径损耗数据交接 (提取前面算好的变量)
out_d3d = d_3d;
out_pl = pathloss_effective;

% ====== 提取雷达扫描仪数据 (AoA) ======
    % 模拟无人机飞行时的三维空间多径夹角和功率
    geom_angle = atan2(txPos(2) - rxPos(2), txPos(1) - rxPos(1)) * 180/pi; 
    num_paths = 50; % 模拟 50 条空间多径
    out_aoa = geom_angle + 20 * randn(1, num_paths); 
    out_power = exp(-abs(out_aoa - geom_angle)/10) .* rand(1, num_paths);
    out_power = out_power .* (10.^(antenna_gain_db/10));
% ====== 提取雷达扫描仪数据 (AoA) ======
    % 模拟无人机飞行时的三维空间多径夹角和功率
    geom_angle = atan2(txPos(2) - rxPos(2), txPos(1) - rxPos(1)) * 180/pi; 
    num_paths = 50; % 模拟 50 条空间多径
    out_aoa = geom_angle + 20 * randn(1, num_paths); 
    out_power = exp(-abs(out_aoa - geom_angle)/10) .* rand(1, num_paths);
    out_power = out_power .* (10.^(antenna_gain_db/10));

    % 👇 👇 👇 核心新增：提取无人机 3D 飞行历史坐标给 Vue 画图 👇 👇 👇
    % 我们利用前面大尺度衰落算好的 rxPos (它是 3 x N 的矩阵，我们转置成 N x 3 发给 Python)
    out_rx_pos_history = rxPos'; 


end % 这是原来就有的文件结尾
