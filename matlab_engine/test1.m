clear all; close all; clc;

%% ====================== 0. 初始化 ======================
% --- 核心设置 ---
misalignment_angles = [1, 3, 5, 10];  % 对准偏差角度序列（°）
num_angles = length(misalignment_angles);
plot_set = {
    {'r-', '1° deviation'}, ...
    {'b-', '3° deviation'}, ...
    {'g-.', '5° deviation'}, ...
    {'m:', '10° deviation'} ...
};
linewidth = 1.5;
markersize = 4;

%%% === 新增开始：角度域全局参数定义 ===
% 角度范围定义：-90°到90°，共181个采样点
theta_range = linspace(-pi/2, pi/2, 181); 
theta_deg = theta_range * 180/pi;
%%% === 新增结束 ===

%% ====================== 1. 基础仿真参数 ======================
sps = simulation_parameters;
sps.carrier_frequency = 2.6e9;
sps.setScenario('sub-6 GHz_UAV-UMa_NLoS');

% 轨迹固定参数
move_time = 1;
samp_rate = 100;
tx_ini_position = [5 5 4];
rx_ini_position = [0 0 1];
tx_speed = 0;
rx_speed = 10;

% 蒙特卡洛与统计参数
freq_sample = 300;
B = 120e6;
loop = 100;
c_thresh = 0.8;
c_thresh_coh = 0.5;
i_txAntenna = 1;
i_rxAntenna = 1;
i_carrier = 1;

%% ====================== 1.5 自动保存与加载配置 ======================
% 定义智能文件名（包含所有关键参数，避免不同仿真相互覆盖）
save_filename = sprintf('UAV_channel_misalignment_%.1fto%.1fdeg_loop%d_%.1fGHz_rx%dkmph.mat', ...
    min(misalignment_angles), max(misalignment_angles), loop, sps.carrier_frequency/1e9, rx_speed);

% 自动检测并加载已保存结果
if exist(save_filename, 'file')
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 检测到已保存的对准偏差仿真结果，正在加载...'));
    load(save_filename);
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 仿真结果加载完成，跳过所有循环计算'));
else
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 未找到已保存的结果，开始全新仿真'));

    %% ====================== 2. 无人机参数 ======================
    drone = struct(...
        'rotor_num',            4, ...
        'rotor_radius',         0.15, ...
        'rotor_speed',          4000 * pi/30, ...
        'rotor_phase',          [0, pi/2, pi, 3*pi/2], ...
        'pos',                  rx_ini_position, ...
        'vibration_amp',        0.0015, ...
        'vibration_freq',       15, ...
        'scatter_num_per_blade', 15, ...
        'arm_length',           0.25, ...
        'attitude_std',         3*pi/180, ...
        'attitude_corr',        0.95, ...
        'antenna_3dB',          10*pi/180);

    %% ====================== 3. 预分配结果（res_ 前缀） ======================
    % --- 公共参数 ---
    res_deltaT = cell(1, num_angles);
    res_fD = cell(1, num_angles);
    res_tau = cell(1, num_angles);
    res_deltaF = cell(1, num_angles);

    % --- 1. 时间域 ---
    res_acf = cell(1, num_angles);
    res_stationary = cell(1, num_angles);
    res_Tc = cell(1, num_angles);
    res_AFD = cell(1, num_angles);
    res_signal = cell(1, num_angles);

    % --- 2. 多普勒域 ---
    res_doppler_spread = cell(1, num_angles);

    % --- 3. 时延域 ---
    res_pdp = cell(1, num_angles);
    res_delay_spread = cell(1, num_angles);
    res_Bc = cell(1, num_angles);

    % --- 4. 频率域 ---
    res_fcf = cell(1, num_angles);

    % --- 5. 空间域 ---
    res_ccf = cell(1, num_angles);
    res_svs = cell(1, num_angles);

    %%% === 新增开始：角度域结果预分配 ===
    % --- 6. 角度域 ---
    res_pas_aod = cell(1, num_angles);       % 发射端平均PAS
    res_pas_aoa = cell(1, num_angles);       % 接收端平均PAS
    res_angle_spread_aod = cell(1, num_angles); % 发射端RMS角度扩展
    res_angle_spread_aoa = cell(1, num_angles); % 接收端RMS角度扩展
    res_Dc_aod = cell(1, num_angles);        % 发射端空域相干距离
    res_Dc_aoa = cell(1, num_angles);        % 接收端空域相干距离
    %%% === 新增结束 ===

    %% ====================== 4. 外层循环：遍历偏差角度 ======================
    for ang_idx = 1:num_angles
        current_deg = misalignment_angles(ang_idx);
        current_rad = current_deg * pi/180; % 转弧度
        disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' ====== 开始处理【', num2str(current_deg), '°】======'));
        
        % ---------------------- 4.1 【关键】使用旧代码构造方法初始化信道 ----------------------
        cm = [];
        cm = channel_model(sps);
        
        cm.tx_array = antenna_array('linear',16,sps.carrier_frequency(1),0.5,[],[],60+current_deg/2, 0, 45);                
        cm.rx_array = antenna_array('linear',2,sps.carrier_frequency(1),0.5,[],[],30-current_deg/2,0,30);
        
        % --- 其余参数保持旧代码风格 ---
        cm.tx_track = track('static', move_time, tx_speed, 0, tx_ini_position, [-1 1 0], samp_rate);
        cm.rx_track = track('linear', move_time, rx_speed, 0, rx_ini_position, [-1 1 0], samp_rate);
        cm.clusters.num_clusters = 10;
        cm.clusters.num_rays_each_cluster = 15;
        cm.sim_params.scen_para.no_snaps_update = 100;
        
        % ---------------------- 4.2 公共参数 ----------------------
        deltaT = cm.rx_track.time_scale;
        fDmax = (rx_speed + cm.tx_track.move_speed(1))/cm.sim_params.wavelength(1);
        fD = -fDmax:(2*fDmax/100):fDmax;
        no_snap = length(deltaT);
        no_freq = freq_sample;
        no_tx = 16;
        no_rx = 2;
        lambda = cm.sim_params.wavelength(1); % 波长，用于角度域计算
        d = 0.5 * lambda; % 半波长阵元间距
        
        res_deltaT(ang_idx) = {deltaT};
        res_fD(ang_idx) = {fD};
        res_tau(ang_idx) = {linspace(0, (no_freq - 1)/B, no_freq)};
        res_deltaF(ang_idx) = {linspace(0, B/1e6, no_freq)};
        
        % ---------------------- 4.3 当前角度变量预分配 ----------------------
        acf_micro = zeros(no_snap, 1);
        no_loop_eff_micro = loop;
        signal_micro = zeros(loop, no_snap);
        stationary_interval_micro = zeros(1, loop);
        AFD_micro = zeros(loop, 1);
        T_c_micro = zeros(1, loop);
        doppler_spread_micro = zeros(1, loop);
        pdp_micro = zeros(loop, no_freq);
        delay_spread_micro = zeros(1, loop);
        B_c_micro = zeros(1, loop);
        fcf_micro_all = zeros(loop, no_freq);
        ccf_micro = zeros(no_tx, 1);
        ccf_valid_loop_micro = 0;
        svs_micro = zeros(1, loop);
        
        %%% === 新增开始：角度域临时变量预分配 ===
        pas_aod_micro = zeros(loop, length(theta_range));
        pas_aoa_micro = zeros(loop, length(theta_range));
        angle_spread_aod_micro = zeros(1, loop);
        angle_spread_aoa_micro = zeros(1, loop);
        Dc_aod_micro = zeros(1, loop);
        Dc_aoa_micro = zeros(1, loop);
        %%% === 新增结束 ===
        
        % ---------------------- 4.4 蒙特卡洛循环 ----------------------
        parfor i_loop = 1: loop
            [h_CIR, H_CTF] = test_get_cir_microdoppler(cm, freq_sample, B, drone);
            
            % --- 1. 时间域 ---
            h_time = squeeze(H_CTF(i_txAntenna, i_rxAntenna, :, i_carrier));
            signal_micro(i_loop,:) = abs(h_time);
            
            [acf_sim, lags] = xcorr(h_time, 'coeff');
            acf_sim = acf_sim(lags >= 0);
            acf_sim = acf_sim(1:no_snap);
            if ~any(isnan(acf_sim))
                acf_micro = acf_micro + acf_sim;
            else
                no_loop_eff_micro = no_loop_eff_micro - 1;
            end
            
            acf_abs = abs(acf_sim);
            t_c_idx = find(acf_abs <= c_thresh_coh, 1);
            if ~isempty(t_c_idx), T_c_micro(i_loop) = deltaT(min(t_c_idx, no_snap)); else, T_c_micro(i_loop) = max(deltaT); end
            
            % --- 2. 多普勒域 ---
            doppler = linspace(-fDmax, fDmax, no_snap);
            [~, doppler_PSD] = cp.get_DopplerPSD(deltaT, acf_sim, doppler);
            [dopplers, ~] = mf.calc_ds(doppler, doppler_PSD);
            doppler_spread_micro(i_loop) = dopplers;
            
            % --- 3. 时延域 ---
            h_cir_snap = squeeze(h_CIR(i_txAntenna, i_rxAntenna, :, :));
            pdp_sim = mean(abs(h_cir_snap).^2, 1);
            pdp_micro(i_loop,:) = pdp_sim;
            [delays, ~] = mf.calc_ds(linspace(0, (no_freq - 1)/B, no_freq), pdp_sim);
            delay_spread_micro(i_loop) = delays;
            
            fcf_sim_band = xcorr(pdp_sim, 'coeff');
            fcf_sim_band = fcf_sim_band(no_freq:end);
            b_c_idx = find(fcf_sim_band <= c_thresh_coh, 1);
            if ~isempty(b_c_idx), B_c_micro(i_loop) = (b_c_idx-1)*(B/no_freq); else, B_c_micro(i_loop) = B; end
            
            % --- 4. 频率域 ---
            h_freq = squeeze(H_CTF(i_txAntenna, i_rxAntenna, 1, :));
            fcf_sim = zeros(1, no_freq);
            fcf_sim(1) = 1;
            for f_idx = 2:no_freq
                h1 = h_freq(1:end-f_idx+1);
                h2 = h_freq(f_idx:end);
                if ~isempty(h1) && ~isempty(h2)
                    fcf_sim(f_idx) = abs( (h1' * h2) / (norm(h1)*norm(h2)) );
                else
                    fcf_sim(f_idx) = 0;
                end
            end
            fcf_micro_all(i_loop, :) = fcf_sim;
            
            % --- 5. 空间域 ---
            H_ref = squeeze(H_CTF(1, i_rxAntenna, :, :));
            ccf_loop = zeros(no_tx, 1);
            valid_ccf = true;
            for p = 1:no_tx
                if size(H_CTF, 1) < p, ccf_loop(p)=NaN; valid_ccf=false; continue; end
                H_p = squeeze(H_CTF(p, i_rxAntenna, :, :));
                if ~any(isnan(H_ref(:))) && ~any(isnan(H_p(:))) && norm(H_ref(:))>1e-10 && norm(H_p(:))>1e-10
                    ccf_loop(p) = abs( sum(H_ref(:) .* conj(H_p(:))) / (norm(H_ref(:)) * norm(H_p(:))) );
                else
                    ccf_loop(p) = 0; valid_ccf = false;
                end
            end
            if valid_ccf, ccf_micro = ccf_micro + ccf_loop; ccf_valid_loop_micro = ccf_valid_loop_micro + 1; end
            
            % 奇异值扩展：所有快照和子载波平均
            svs_sum = 0;
            num_snapshots = size(H_CTF, 3);
            num_subcarriers = size(H_CTF, 4);
            for t = 1:num_snapshots
                for f = 1:num_subcarriers
                    H_mat = squeeze(H_CTF(:, :, t, f));
                    sv = svd(H_mat);
                    svs_sum = svs_sum + max(sv)/min(sv);
                end
            end
            svs_micro(i_loop) = svs_sum / (num_snapshots * num_subcarriers);
            
            %%% === 新增开始：角度域统计计算（通用波束形成法） ===
            % --- 发射端AoD PAS估计 ---
            % 构造发射端导向矢量矩阵
            A_tx = exp(1j * 2 * pi * d / lambda * (0:no_tx-1)' * sin(theta_range));
            
            % 提取信道矩阵：16发x1收x101快照
            H_tx = squeeze(H_CTF(:, i_rxAntenna, :, i_carrier));
            
            % Bartlett波束形成
            P_aod = zeros(size(theta_range));
            for k = 1:length(theta_range)
                a = A_tx(:, k);
                P_aod(k) = mean(abs(a' * H_tx).^2);
            end
            
            % 归一化并存储
            P_aod = P_aod / max(P_aod);
            pas_aod_micro(i_loop,:) = P_aod;
            
            % 计算RMS角度扩展
            [as_aod, ~] = mf.calc_ds(theta_range, P_aod);
            angle_spread_aod_micro(i_loop) = as_aod;
            
            % 计算空域相干距离
            Dc_aod_micro(i_loop) = lambda / (2 * as_aod);
            
            % --- 接收端AoA PAS估计 ---
            if no_rx > 1
                % 构造接收端导向矢量矩阵
                A_rx = exp(1j * 2 * pi * d / lambda * (0:no_rx-1)' * sin(theta_range));
                
                % 提取信道矩阵：1发x2收x101快照
                H_rx = squeeze(H_CTF(i_txAntenna, :, :, i_carrier));
                
                % Bartlett波束形成
                P_aoa = zeros(size(theta_range));
                for k = 1:length(theta_range)
                    a = A_rx(:, k);
                    P_aoa(k) = mean(abs(a' * H_rx).^2);
                end
                
                % 归一化并存储
                P_aoa = P_aoa / max(P_aoa);
                pas_aoa_micro(i_loop,:) = P_aoa;
                
                % 计算RMS角度扩展
                [as_aoa, ~] = mf.calc_ds(theta_range, P_aoa);
                angle_spread_aoa_micro(i_loop) = as_aoa;
                
                % 计算空域相干距离
                Dc_aoa_micro(i_loop) = lambda / (2 * as_aoa);
            else
                % 接收天线数=1时使用默认值
                pas_aoa_micro(i_loop,:) = ones(size(theta_range)) / length(theta_range);
                angle_spread_aoa_micro(i_loop) = 30 * pi/180;
                Dc_aoa_micro(i_loop) = lambda / (2 * 30 * pi/180);
            end
            %%% === 新增结束 ===
            
            % --- 6. 幅度统计域 ---
            pdp_all_snap = abs(squeeze(h_CIR(i_txAntenna, i_rxAntenna, :, :))).^2;
            pdp_ref = pdp_all_snap(1, :);
            R_Lambda_all = zeros(1, no_snap);
            R_Lambda_all(1) = 1;
            for t_idx = 2:no_snap
                pdp_t = pdp_all_snap(t_idx, :);
                R_Lambda_all(t_idx) = sum(pdp_ref.*pdp_t) / max(sum(pdp_ref.^2), sum(pdp_t.^2));
            end
            valid_idx = find(R_Lambda_all >= c_thresh, 1, 'last');
            if ~isempty(valid_idx), stationary_interval_micro(i_loop) = deltaT(valid_idx); else, stationary_interval_micro(i_loop) = deltaT(1); end
            
            rms_val = rms(abs(h_time));
            fade_idx = abs(h_time) < rms_val;
            fade_idx = fade_idx(:).';
            fade_transitions = diff([0, fade_idx, 0]);
            fade_starts = find(fade_transitions == 1);
            fade_ends = find(fade_transitions == -1);
            fade_starts = min(fade_starts, no_snap);
            fade_ends = min(fade_ends, no_snap);
            if ~isempty(fade_starts) && ~isempty(fade_ends)
                min_len = min(length(fade_starts), length(fade_ends));
                fade_starts = fade_starts(1:min_len);
                fade_ends = fade_ends(1:min_len);
                valid_idx = fade_ends > fade_starts;
                if any(valid_idx)
                    AFD_micro(i_loop) = mean(deltaT(fade_ends(valid_idx)) - deltaT(fade_starts(valid_idx)));
                else
                    AFD_micro(i_loop) = 0;
                end
            else
                AFD_micro(i_loop) = 0;
            end
            
            if mod(i_loop, 20) == 0, disp(strcat('  进度：', num2str(i_loop), '/', num2str(loop))); end
        end
        
        % ---------------------- 4.5 结果保存 ----------------------
        res_acf(ang_idx) = {acf_micro ./ max(1, no_loop_eff_micro)};
        res_stationary(ang_idx) = {stationary_interval_micro};
        res_Tc(ang_idx) = {T_c_micro(~isnan(T_c_micro) & T_c_micro > 0)};
        res_AFD(ang_idx) = {AFD_micro};
        res_signal(ang_idx) = {signal_micro};
        res_doppler_spread(ang_idx) = {doppler_spread_micro};
        res_pdp(ang_idx) = {mean(pdp_micro, 1)};
        res_delay_spread(ang_idx) = {delay_spread_micro};
        res_Bc(ang_idx) = {B_c_micro};
        res_fcf(ang_idx) = {mean(fcf_micro_all, 1)};
        res_ccf(ang_idx) = {ccf_micro ./ max(1, ccf_valid_loop_micro)};
        res_svs(ang_idx) = {svs_micro};
        
        %%% === 新增开始：角度域结果保存 ===
        res_pas_aod(ang_idx) = {mean(pas_aod_micro, 1)}; % 所有循环取平均
        res_pas_aoa(ang_idx) = {mean(pas_aoa_micro, 1)};
        res_angle_spread_aod(ang_idx) = {angle_spread_aod_micro};
        res_angle_spread_aoa(ang_idx) = {angle_spread_aoa_micro};
        res_Dc_aod(ang_idx) = {Dc_aod_micro};
        res_Dc_aoa(ang_idx) = {Dc_aoa_micro};
        %%% === 新增结束 ===
        
        disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' ====== 【', num2str(current_deg), '°】完成 ======\n'));
    end

    %% ====================== 仿真完成后自动保存所有结果 ======================
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 所有角度仿真完成，正在保存结果...'));
    
    % 保存所有绘图所需的结果变量和公共参数
    save(save_filename, ...% 结果变量
        'res_deltaT', 'res_fD', 'res_tau', 'res_deltaF', ...
        'res_acf', 'res_stationary', 'res_Tc', 'res_AFD', 'res_signal', ...
        'res_doppler_spread', 'res_pdp', 'res_delay_spread', 'res_Bc', 'res_fcf', ...
        'res_ccf', 'res_svs', ...
        'res_pas_aod', 'res_pas_aoa', 'res_angle_spread_aod', 'res_angle_spread_aoa', ...
        'res_Dc_aod', 'res_Dc_aoa', ... % 公共参数
        'theta_range', 'theta_deg', 'misalignment_angles', 'num_angles', 'plot_set', ...
        'linewidth', 'markersize', 'loop', 'B', 'freq_sample', ...
        '-v7.3'); % 使用v7.3格式支持大文件保存
    
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 结果已成功保存至: ', save_filename));
end

%% ====================== 5. 绘图部分（读取 res_ 开头的变量） ======================
disp('开始绘图...');
deltaT = res_deltaT{1};
fD = res_fD{1};
tau_avg = res_tau{1};
deltaF = res_deltaF{1};
tx_idx = 0:15;
no_tx = 16;

% ========== 域1：时间域特性全对比 ==========
% 图1-1：时间自相关函数TACF对比
figure('Name','时间域-TACF多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    acf_norm = abs(res_acf{ang_idx}) / max(abs(res_acf{ang_idx}));
    plot(deltaT, acf_norm, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的时间自相关函数 (TACF)');
xlabel('τ(s)');
ylabel('Normalized ACF');
xlim([0, 0.5]);

% 图1-2：信道平稳区间CDF对比
figure('Name','时间域-平稳区间多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_stat, c_stat] = mf.calc_cdf(res_stationary{ang_idx}, 100);
    plot(x_stat, c_stat, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的信道平稳区间 CDF');
xlabel('Stationary interval (s)');
ylabel('CDF');

% 图1-3：相干时间CDF对比
figure('Name','时间域-相干时间多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    Tc_valid = res_Tc{ang_idx};
    if ~isempty(Tc_valid)
        [x_tc, c_tc] = mf.calc_cdf(Tc_valid*1e3, 100);
        plot(x_tc, c_tc, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
    end
end
legend('Location','best');
%title('不同天线对准偏差下的相干时间 CDF');
xlabel('Coherence time (ms)');
ylabel('CDF of the coherence time');

% ========== 域2：多普勒域特性全对比 ==========
% 图2-1：多普勒功率谱密度PSD对比
figure('Name','多普勒域-PSD多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [fD2, PSDsim] = cp.get_DopplerPSD(deltaT, res_acf{ang_idx}, fD);
    plot(fD2, 10*log10(abs(PSDsim)), plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的多普勒功率谱密度 (PSD)');
xlabel('Doppler frequency (Hz)');
ylabel('Doppler PSD (dB)');
xlim([min(fD) max(fD)]);

% 图2-2：RMS多普勒扩展CDF对比
figure('Name','多普勒域-扩展多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_dop, c_dop] = mf.calc_cdf(res_doppler_spread{ang_idx}, 100);
    plot(x_dop, c_dop, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的 RMS 多普勒扩展 CDF');
xlabel('Doppler spread (Hz)');
ylabel('CDF of the Doppler spread');

% ========== 域3：时延域特性全对比 ==========
% 图3-1：平均功率时延谱PDP对比
figure('Name','时延域-PDP多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    pdp_norm = 10*log10(res_pdp{ang_idx} / max(res_pdp{ang_idx}));
    plot(tau_avg*1e9, pdp_norm, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的平均功率时延谱 (PDP)');
xlabel('Delay (ns)');
ylabel('Normalized Delay PSD (dB)');

% 图3-2：RMS时延扩展CDF对比
figure('Name','时延域-扩展多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_del, c_del] = mf.calc_cdf(res_delay_spread{ang_idx}*1e9, 100);
    plot(x_del, c_del, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的 RMS 时延扩展 CDF');
xlabel('Delay spread (ns)');
ylabel('CDF of delay spread');

% 图3-3：相干带宽CDF对比
figure('Name','时延域-相干带宽多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_bc, c_bc] = mf.calc_cdf(res_Bc{ang_idx}/1e6, 100);
    plot(x_bc, c_bc, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的相干带宽 CDF');
xlabel('Coherence bandwidth (MHz)');
ylabel('CDF of the coherence bandwidth');

% ========== 域4：频率域特性全对比 ==========
% 图4-1：频率相关函数FCF对比
figure('Name','频率域-FCF多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    fcf_norm = abs(res_fcf{ang_idx});
    plot(deltaF, fcf_norm, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的频率相关函数 (FCF)');
xlabel('Frequency interval (MHz)');
ylabel('Normalzied FCF');
xlim([0 max(deltaF)]);

% ========== 域5：空间域特性全对比 ==========
% 图5-1：发射天线空间互相关函数CCF对比
figure('Name','空间域-CCF多角度对比','Position',[150,150,1000,500]);
hold on; grid on; 
for ang_idx = 1:num_angles
    ccf_valid = ~isnan(res_ccf{ang_idx});
    plot(tx_idx(ccf_valid), abs(res_ccf{ang_idx}(ccf_valid)), plot_set{ang_idx}{1}, ...
        'linewidth', linewidth, 'MarkerSize', markersize, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的发射天线空间互相关函数 (CCF)');
xlabel('Transmit antenna number');
ylabel('Normalized SCCF');
xlim([-0.5 no_tx-0.5]);
ylim([0 1.05]);

% 图5-2：奇异值扩展SVS CDF对比
figure('Name','空间域-SVS对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_svs, c_svs] = mf.calc_cdf(20*log10(res_svs{ang_idx}), 100);
    plot(x_svs, c_svs, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的奇异值扩展 (SVS) CDF');
xlabel('SVS (dB)');
ylabel('CDF of SVS');

%%% === 新增开始：角度域特性全对比绘图 ===
% ========== 域6：角度域特性全对比 ==========
% 图6-1：发射端平均功率角度谱(AoD PAS)对比
figure('Name','角度域-AoD PAS多角度对比','Position',[150,150,900,500]);
hold on; grid on; 
for ang_idx = 1:num_angles
    pas_aod_norm = 10*log10(res_pas_aod{ang_idx} / max(res_pas_aod{ang_idx}));
    plot(theta_deg, pas_aod_norm, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的发射端平均功率角度谱 (AoD PAS)');
xlabel('AoD (°)');
ylabel('Noimalized power (dB)');
xlim([-90 90]);
ylim([-40 0]);

% 图6-2：接收端平均功率角度谱(AoA PAS)对比
figure('Name','角度域-AoA PAS多角度对比','Position',[150,150,900,500]);
hold on; grid on; 
for ang_idx = 1:num_angles
    pas_aoa_norm = 10*log10(res_pas_aoa{ang_idx} / max(res_pas_aoa{ang_idx}));
    plot(theta_deg, pas_aoa_norm, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的接收端平均功率角度谱 (AoA PAS)');
xlabel('AoA (°)');
ylabel('Normalized power (dB)');
xlim([-90 90]);
ylim([-40 0]);

% 图6-3：RMS角度扩展CDF对比
figure('Name','角度域-角度扩展多角度对比','Position',[150,150,900,500]);
hold on; grid on; 
for ang_idx = 1:num_angles
    [x_as_aod, c_as_aod] = mf.calc_cdf(res_angle_spread_aod{ang_idx}*180/pi, 100);
    plot(x_as_aod, c_as_aod, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', [plot_set{ang_idx}{2}, ' (AoD)']);
    
    [x_as_aoa, c_as_aoa] = mf.calc_cdf(res_angle_spread_aoa{ang_idx}*180/pi, 100);
    plot(x_as_aoa, c_as_aoa, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'LineStyle','--', 'DisplayName', [plot_set{ang_idx}{2}, ' (AoA)']);
end
legend('Location','best');
%title('不同天线对准偏差下的 RMS 角度扩展 CDF');
xlabel('Angular spread (°)');
ylabel('CDF of the angular spread');

% 图6-4：空域相干距离CDF对比
figure('Name','角度域-相干距离多角度对比','Position',[150,150,900,500]);
hold on; grid on; 
for ang_idx = 1:num_angles
    [x_dc_aod, c_dc_aod] = mf.calc_cdf(res_Dc_aod{ang_idx}*100, 100); % 转换为厘米
    plot(x_dc_aod, c_dc_aod, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', [plot_set{ang_idx}{2}, ' (AoD)']);
    
    [x_dc_aoa, c_dc_aoa] = mf.calc_cdf(res_Dc_aoa{ang_idx}*100, 100);
    plot(x_dc_aoa, c_dc_aoa, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'LineStyle','--', 'DisplayName', [plot_set{ang_idx}{2}, ' (AoA)']);
end
legend('Location','best');
%title('不同天线对准偏差下的空域相干距离 CDF');
xlabel('Coherence distance (cm)');
ylabel('CDF of the coherence distance');

% ========== 域7：幅度统计域特性全对比 ==========
% 图7-1：电平通过率LCR对比
figure('Name','幅度域-LCR多角度对比','Position',[100,100,900,500]);
hold on; grid on;
num_thresholds = 500;
% 统一计算所有角度的最大信号电平
max_signal_all = max(cellfun(@(x) max(x(:)), res_signal));
max_deltaT = max(deltaT);
threshold = linspace(0, max_signal_all, num_thresholds);

for ang_idx = 1:num_angles
    signal_micro = res_signal{ang_idx};
    LCR_time_micro = zeros(loop, num_thresholds);
    for i_loop=1:loop
        sample = length(deltaT)-1;
        T = max_deltaT;
        for thre_index = 1:length(threshold)
            thre = threshold(thre_index);
            crossings = sum((signal_micro(i_loop,1:sample-1) > thre) & (signal_micro(i_loop,2:sample) <= thre));
            LCR_time_micro(i_loop,thre_index) = crossings / T;
        end
    end
    avg_LCR = mean(LCR_time_micro, 1);
    plot(threshold, avg_LCR, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的电平通过率 (LCR)');
xlabel('Normalized level');
ylabel('LCR (1/s)');
xlim([0, max(0.0001, max_signal_all)]);
% 安全计算Y轴范围
ylim_max = max(cellfun(@(x) max(mean(x,1)), num2cell(LCR_time_micro,1)));
ylim([0, max(0.0001, ylim_max)*1.2]);

% 图7-2：平均衰落持续时间AFD CDF对比
figure('Name','幅度域-AFD多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_afd, c_afd] = mf.calc_cdf(res_AFD{ang_idx}*1e3, 100);
    plot(x_afd, c_afd, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的平均衰落持续时间 (AFD) CDF');
xlabel('AFD (ms)');
ylabel('CDF of AFD');

% 图7-3：信道幅度CDF对比
figure('Name','幅度域-幅度CDF多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    amp_micro = res_signal{ang_idx}(:);
    [x_amp, c_amp] = mf.calc_cdf(amp_micro, 100);
    plot(x_amp, c_amp, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
%title('不同天线对准偏差下的信道幅度 CDF');
xlabel('Channel amplitude');
ylabel('CDF of the channel amplitude');
disp('绘图完成！');

% 查找所有打开的图窗
all_figures = findobj('Type', 'figure');

% 遍历每个图窗，修改内部所有文本元素
for fig = all_figures'
    % 查找当前图窗内所有坐标轴对象
    axes_objs = findobj(fig, 'Type', 'axes');
    set(axes_objs, 'FontName', 'Times New Roman', 'FontSize', 14);
    
    % 查找当前图窗内所有文本对象（标题、xlabel、ylabel、zlabel、注释等）
    text_objs = findobj(fig, 'Type', 'text');
    set(text_objs, 'FontName', 'Times New Roman', 'FontSize', 14);
    
    % 查找当前图窗内所有图例对象
    legend_objs = findobj(fig, 'Type', 'legend');
    set(legend_objs, 'FontName', 'Times New Roman', 'FontSize', 14);
end