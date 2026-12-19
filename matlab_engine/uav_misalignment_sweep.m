%% ========================================================================
%  uav_misalignment_sweep.m
%  天线对准偏差扫描主脚本：1、3、5、10° 偏差下有微多普勒信道统计特性
%
%  本脚本由以下脚本合并重构而成（口径统一说明见文件头注释）：
%    - test1.m  六域统计特性随对准偏差角的变化（时间/多普勒/时延/频率/空间/角度域 + 幅度域）
%    - test3.m  三域平稳性（时间SI/空间SD/频率SB）与标准口径 FCF 随偏差角的变化
%
%  口径统一（2026-12 版本，与基线对比脚本 uav_baseline_compare.m 保持一致）：
%    1. 平稳区间：统一使用 cp.get_stationary_interval，弃用 test1 原有 inline
%       相关系数阈值法（与基线脚本口径对齐）
%    2. SVS：保持 test1 全快拍 × 全子载波平均口径
%    3. 角度到指向的映射：tx 俯仰 60+δ/2、rx 俯仰 30-δ/2（δ=0 退化为额定配置）
%    4. 缓存文件名与旧版不同（口径变更），不加载旧 .mat，强制全新仿真
%  依赖：test_get_cir_microdoppler.m、+cp、+mf、@channel_model 等
%  结果缓存：UAV_misalignment_sweep_6domain_3stationarity_%.1fto%.1fdeg_loop%d.mat
%% ========================================================================
clear all; close all; clc;

%% ====================== 0. 核心参数设置 ======================
misalignment_angles = [1, 3, 5, 10];  % 对准偏差角度序列（°）
num_angles = length(misalignment_angles);
loop = 100;

plot_set = {
    {'r-', '1° deviation'}, ...
    {'b-', '3° deviation'}, ...
    {'g-.', '5° deviation'}, ...
    {'m:', '10° deviation'} ...
};
linewidth = 1.5;
markersize = 4;

% 三域平稳性窗口参数（与基线脚本一致）
si_window_size = 5;
sd_window_size = 5;
sb_window_size = 3;

%% ====================== 1. 基础仿真参数 ======================
sps = simulation_parameters;
sps.carrier_frequency = 2.6e9;
sps.setScenario('sub-6 GHz_UAV-UMa_NLoS');

move_time = 1;
samp_rate = 100;
tx_ini_position = [5 5 4];
rx_ini_position = [0 0 1];
tx_speed = 0;
rx_speed = 10;

freq_sample = 300;
B = 120e6;
i_txAntenna = 1;
i_rxAntenna = 1;
i_carrier = 1;
c_thresh_coh = 0.5;
t_mid = floor(samp_rate * move_time / 2);

% 频率轴与 FCF 参数
deltaF_full = linspace(0, B/1e6, freq_sample)';
fcf_length = length(deltaF_full);

% 角度域参数
theta_range = linspace(-pi/2, pi/2, 181);
theta_deg = theta_range * 180/pi;

%% ====================== 2. 自动保存与加载配置 ======================
% 注意：口径与 test1/test3 旧版不同（平稳区间与 SVS 统一），文件名加 sweep_v2 标识，
% 防止误加载旧版缓存
save_filename = sprintf('UAV_misalignment_sweep_v2_%.1fto%.1fdeg_loop%d.mat', ...
    min(misalignment_angles), max(misalignment_angles), loop);

if exist(save_filename, 'file')
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 检测到已保存的对准偏差扫描结果，正在加载...'));
    load(save_filename);
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 结果加载完成，跳过计算'));
else
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 未找到已保存的结果，开始全新仿真'));

    %% ====================== 3. 无人机参数 ======================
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

    %% ====================== 4. 预分配结果 ======================
    % --- 公共参数 ---
    res_deltaT = cell(1, num_angles);
    res_fD = cell(1, num_angles);
    res_tau = cell(1, num_angles);
    res_deltaF = cell(1, num_angles);

    % --- 六域统计 ---
    res_acf = cell(1, num_angles);           % TACF
    res_Tc = cell(1, num_angles);            % 相干时间
    res_AFD = cell(1, num_angles);           % 平均衰落持续时间
    res_signal = cell(1, num_angles);        % 信号幅度
    res_stationary = cell(1, num_angles);    % 平稳区间（cp 标准口径）
    res_doppler_spread = cell(1, num_angles);% 多普勒扩展
    res_pdp = cell(1, num_angles);           % PDP
    res_delay_spread = cell(1, num_angles);  % 时延扩展
    res_Bc = cell(1, num_angles);            % 相干带宽
    res_fcf = cell(1, num_angles);           % FCF（逐循环口径）
    res_ccf = cell(1, num_angles);           % 空间互相关
    res_svs = cell(1, num_angles);           % 奇异值扩展
    res_pas_aod = cell(1, num_angles);
    res_pas_aoa = cell(1, num_angles);
    res_angle_spread_aod = cell(1, num_angles);
    res_angle_spread_aoa = cell(1, num_angles);
    res_Dc_aod = cell(1, num_angles);
    res_Dc_aoa = cell(1, num_angles);

    % --- 三域平稳性（test3 口径） ---
    res_SI = cell(1, num_angles);   % 时间平稳区间（原始样本）
    res_SD = cell(1, num_angles);   % 空间平稳距离
    res_SB = cell(1, num_angles);   % 频率平稳带宽
    res_FCF_std = cell(1, num_angles); % 标准口径 FCF
    valid_loop = zeros(1, num_angles);

    %% ====================== 5. 外层循环：遍历偏差角度 ======================
    for ang_idx = 1:num_angles
        current_deg = misalignment_angles(ang_idx);
        current_rad = current_deg * pi/180;
        disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' ====== 开始处理【', num2str(current_deg), '°】======'));

        % ---------- 5.1 初始化信道（天线指向含对准偏差） ----------
        cm = channel_model(sps);
        cm.tx_array = antenna_array('linear',16,sps.carrier_frequency(1),0.5,[],[],60+current_deg/2, 0, 45);
        cm.rx_array = antenna_array('linear',2,sps.carrier_frequency(1),0.5,[],[],30-current_deg/2,0,30);

        cm.tx_track = track('static', move_time, tx_speed, 0, tx_ini_position, [-1 1 0], samp_rate);
        cm.rx_track = track('linear', move_time, rx_speed, 0, rx_ini_position, [-1 1 0], samp_rate);
        cm.clusters.num_clusters = 10;
        cm.clusters.num_rays_each_cluster = 15;
        cm.sim_params.scen_para.no_snaps_update = 100;

        % ---------- 5.2 公共参数 ----------
        deltaT = cm.rx_track.time_scale;
        fDmax = (rx_speed + cm.tx_track.move_speed(1))/cm.sim_params.wavelength(1);
        fD = -fDmax:(2*fDmax/100):fDmax;
        no_snap = length(deltaT);
        no_freq = freq_sample;
        no_tx = 16;
        no_rx = 2;
        lambda = cm.sim_params.wavelength(1);
        d = 0.5 * lambda;

        TimeLine = deltaT;
        SpaceLine = (0:no_tx-1) * d;
        FrequencyLine = linspace(0, B, freq_sample);

        res_deltaT(ang_idx) = {deltaT};
        res_fD(ang_idx) = {fD};
        res_tau(ang_idx) = {linspace(0, (no_freq - 1)/B, no_freq)};
        res_deltaF(ang_idx) = {linspace(0, B/1e6, no_freq)};

        % ---------- 5.3 当前角度临时变量预分配 ----------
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

        pas_aod_micro = zeros(loop, length(theta_range));
        pas_aoa_micro = zeros(loop, length(theta_range));
        angle_spread_aod_micro = zeros(1, loop);
        angle_spread_aoa_micro = zeros(1, loop);
        Dc_aod_micro = zeros(1, loop);
        Dc_aoa_micro = zeros(1, loop);

        % 三域平稳性临时变量
        SI_all = [];
        SD_all = [];
        SB_all = [];
        H_all = zeros(no_tx, no_rx, freq_sample, loop);
        valid_loop_current = 0;

        % ---------- 5.4 蒙特卡洛循环 ----------
        parfor i_loop = 1: loop
            [h_CIR, H_CTF] = test_get_cir_microdoppler(cm, freq_sample, B, drone);

            % ========== 1. 时间域 =====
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

            % ========== 2. 多普勒域 =====
            doppler = linspace(-fDmax, fDmax, no_snap);
            [~, doppler_PSD] = cp.get_DopplerPSD(deltaT, acf_sim, doppler);
            [dopplers, ~] = mf.calc_ds(doppler, doppler_PSD);
            doppler_spread_micro(i_loop) = dopplers;

            % ========== 3. 时延域 =====
            h_cir_snap = squeeze(h_CIR(i_txAntenna, i_rxAntenna, :, :));
            pdp_sim = mean(abs(h_cir_snap).^2, 1);
            pdp_micro(i_loop,:) = pdp_sim;
            [delays, ~] = mf.calc_ds(linspace(0, (no_freq - 1)/B, no_freq), pdp_sim);
            delay_spread_micro(i_loop) = delays;

            fcf_sim_band = xcorr(pdp_sim, 'coeff');
            fcf_sim_band = fcf_sim_band(no_freq:end);
            b_c_idx = find(fcf_sim_band <= c_thresh_coh, 1);
            if ~isempty(b_c_idx), B_c_micro(i_loop) = (b_c_idx-1)*(B/no_freq); else, B_c_micro(i_loop) = B; end

            % ========== 4. 频率域（逐循环口径） =====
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

            % ========== 5. 空间域 =====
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

            % SVS：全快拍 × 全子载波平均口径
            svs_sum = 0;
            for t = 1:size(H_CTF, 3)
                for f2 = 1:size(H_CTF, 4)
                    H_mat = squeeze(H_CTF(:, :, t, f2));
                    sv = svd(H_mat);
                    svs_sum = svs_sum + max(sv)/min(sv);
                end
            end
            svs_micro(i_loop) = svs_sum / (size(H_CTF,3) * size(H_CTF,4));

            % ========== 6. 角度域（通用波束形成法） =====
            A_tx = exp(1j * 2 * pi * d / lambda * (0:no_tx-1)' * sin(theta_range));
            H_tx = squeeze(H_CTF(:, i_rxAntenna, :, i_carrier));
            P_aod = zeros(size(theta_range));
            for k = 1:length(theta_range)
                a = A_tx(:, k);
                P_aod(k) = mean(abs(a' * H_tx).^2);
            end
            P_aod = P_aod / max(P_aod);
            pas_aod_micro(i_loop,:) = P_aod;
            [as_aod, ~] = mf.calc_ds(theta_range, P_aod);
            angle_spread_aod_micro(i_loop) = as_aod;
            Dc_aod_micro(i_loop) = lambda / (2 * as_aod);

            if no_rx > 1
                A_rx = exp(1j * 2 * pi * d / lambda * (0:no_rx-1)' * sin(theta_range));
                H_rx = squeeze(H_CTF(i_txAntenna, :, :, i_carrier));
                P_aoa = zeros(size(theta_range));
                for k = 1:length(theta_range)
                    a = A_rx(:, k);
                    P_aoa(k) = mean(abs(a' * H_rx).^2);
                end
                P_aoa = P_aoa / max(P_aoa);
                pas_aoa_micro(i_loop,:) = P_aoa;
                [as_aoa, ~] = mf.calc_ds(theta_range, P_aoa);
                angle_spread_aoa_micro(i_loop) = as_aoa;
                Dc_aoa_micro(i_loop) = lambda / (2 * as_aoa);
            else
                pas_aoa_micro(i_loop,:) = ones(size(theta_range)) / length(theta_range);
                angle_spread_aoa_micro(i_loop) = 30 * pi/180;
                Dc_aoa_micro(i_loop) = lambda / (2 * 30 * pi/180);
            end

            % ========== 7. 幅度统计域 + 平稳区间（cp 标准口径，统一口径） =====
            pdp_all_snap = abs(squeeze(h_CIR(i_txAntenna, i_rxAntenna, :, :))).^2;
            SI_list = cp.get_stationary_interval(pdp_all_snap, si_window_size, TimeLine);
            SI_valid = SI_list(SI_list > 0);
            if ~isempty(SI_valid)
                stationary_interval_micro(i_loop) = median(SI_valid);
            else
                stationary_interval_micro(i_loop) = deltaT(end);
            end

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

            % ========== 8. 三域平稳性样本收集（test3 口径） =====
            % SI_list 与第 7 节是同一份计算结果，直接复用
            if ~isempty(SI_list) && ~any(isnan(SI_list))
                SI_all = [SI_all, SI_list];
            end

            pdp_space = abs(squeeze(h_CIR(:, i_rxAntenna, t_mid, :))).^2;
            SD_loop = cp.get_stationary_distance(pdp_space, sd_window_size, SpaceLine);
            if ~isempty(SD_loop) && ~any(isnan(SD_loop))
                SD_all = [SD_all, SD_loop];
            end

            h_time_mid = squeeze(h_CIR(i_txAntenna, i_rxAntenna, t_mid, :));
            SB_loop = cp.get_stationary_bandwidth(h_time_mid, sb_window_size, FrequencyLine);
            if ~isempty(SB_loop) && ~any(isnan(SB_loop))
                SB_all = [SB_all, SB_loop];
            end

            H_all(:, :, :, i_loop) = H_CTF(:, :, t_mid, :);
            valid_loop_current = valid_loop_current + 1;

            if mod(i_loop, 20) == 0, disp(strcat('  进度：', num2str(i_loop), '/', num2str(loop))); end
        end

        % ---------- 5.5 标准口径 FCF（test3 方法） ----------
        fcf_avg = ones(fcf_length, 1);
        if valid_loop_current > 0
            H_valid = H_all(:, :, :, 1:valid_loop_current);
            for f_idx = 2:fcf_length
                delta_f = f_idx - 1;
                H1 = H_valid(:, :, 1:end-delta_f, :);
                H2 = H_valid(:, :, delta_f+1:end, :);
                numerator = mean(H1 .* conj(H2), 'all');
                denom1 = mean(abs(H1).^2, 'all');
                denom2 = mean(abs(H2).^2, 'all');
                if denom1 > 1e-20 && denom2 > 1e-20 && length(H1) >= 10
                    fcf_avg(f_idx) = min(max(abs(numerator) / sqrt(denom1 * denom2), 0), 1);
                else
                    fcf_avg(f_idx) = fcf_avg(f_idx-1);
                end
            end
        end

        % ---------- 5.6 保存当前角度结果 ----------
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
        res_pas_aod(ang_idx) = {mean(pas_aod_micro, 1)};
        res_pas_aoa(ang_idx) = {mean(pas_aoa_micro, 1)};
        res_angle_spread_aod(ang_idx) = {angle_spread_aod_micro};
        res_angle_spread_aoa(ang_idx) = {angle_spread_aoa_micro};
        res_Dc_aod(ang_idx) = {Dc_aod_micro};
        res_Dc_aoa(ang_idx) = {Dc_aoa_micro};

        res_SI{ang_idx} = SI_all;
        res_SD{ang_idx} = SD_all;
        res_SB{ang_idx} = SB_all;
        res_FCF_std{ang_idx} = fcf_avg;
        valid_loop(ang_idx) = valid_loop_current;

        disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' ====== 【', num2str(current_deg), '°】完成 ======'));
    end

    %% ====================== 6. 保存所有结果 ======================
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 所有角度仿真完成，正在保存结果...'));
    save(save_filename, ...
        'res_deltaT', 'res_fD', 'res_tau', 'res_deltaF', ...
        'res_acf', 'res_stationary', 'res_Tc', 'res_AFD', 'res_signal', ...
        'res_doppler_spread', 'res_pdp', 'res_delay_spread', 'res_Bc', 'res_fcf', ...
        'res_ccf', 'res_svs', ...
        'res_pas_aod', 'res_pas_aoa', 'res_angle_spread_aod', 'res_angle_spread_aoa', ...
        'res_Dc_aod', 'res_Dc_aoa', ...
        'res_SI', 'res_SD', 'res_SB', 'res_FCF_std', 'valid_loop', ...
        'theta_range', 'theta_deg', 'misalignment_angles', 'num_angles', 'plot_set', ...
        'B', 'freq_sample', 'deltaF_full', 'loop', ...
        '-v7.3');
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 结果已成功保存至: ', save_filename));
end

%% ====================== 7. 绘图部分（六域随角度变化） ======================
disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 开始绘制对准偏差对比图'));
deltaT = res_deltaT{1};
fD = res_fD{1};
tau_avg = res_tau{1};
deltaF = res_deltaF{1};
tx_idx = 0:15;

% ========== 域1：时间域 ==========
figure('Name','时间域-TACF多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    acf_norm = abs(res_acf{ang_idx}) / max(abs(res_acf{ang_idx}));
    plot(deltaT, acf_norm, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('τ(s)'); ylabel('Normalized ACF'); xlim([0, 0.5]);

figure('Name','时间域-平稳区间多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_stat, c_stat] = mf.calc_cdf(res_stationary{ang_idx}, 100);
    plot(x_stat, c_stat, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('Stationary interval (s)'); ylabel('CDF');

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
xlabel('Coherence time (ms)'); ylabel('CDF of the coherence time');

% ========== 域2：多普勒域 ==========
figure('Name','多普勒域-PSD多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [fD2, PSDsim] = cp.get_DopplerPSD(deltaT, res_acf{ang_idx}, fD);
    plot(fD2, 10*log10(abs(PSDsim)), plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('Doppler frequency (Hz)'); ylabel('Doppler PSD (dB)');
xlim([min(fD) max(fD)]);

figure('Name','多普勒域-扩展多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_dop, c_dop] = mf.calc_cdf(res_doppler_spread{ang_idx}, 100);
    plot(x_dop, c_dop, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('Doppler spread (Hz)'); ylabel('CDF of the Doppler spread');

% ========== 域3：时延域 ==========
figure('Name','时延域-PDP多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    pdp_norm = 10*log10(res_pdp{ang_idx} / max(res_pdp{ang_idx}));
    plot(tau_avg*1e9, pdp_norm, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('Delay (ns)'); ylabel('Normalized Delay PSD (dB)');

figure('Name','时延域-扩展多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_del, c_del] = mf.calc_cdf(res_delay_spread{ang_idx}*1e9, 100);
    plot(x_del, c_del, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('Delay spread (ns)'); ylabel('CDF of delay spread');

figure('Name','时延域-相干带宽多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_bc, c_bc] = mf.calc_cdf(res_Bc{ang_idx}/1e6, 100);
    plot(x_bc, c_bc, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('Coherence bandwidth (MHz)'); ylabel('CDF of the coherence bandwidth');

% ========== 域4：频率域 ==========
figure('Name','频率域-FCF多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    fcf_norm = abs(res_fcf{ang_idx});
    plot(deltaF, fcf_norm, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('Frequency interval (MHz)'); ylabel('Normalzied FCF');
xlim([0 max(deltaF)]);

% ========== 域5：空间域 ==========
figure('Name','空间域-CCF多角度对比','Position',[150,150,1000,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    ccf_valid = ~isnan(res_ccf{ang_idx});
    no_tx_cur = length(res_ccf{ang_idx});
    tx_ax = 0:no_tx_cur-1;
    plot(tx_ax(ccf_valid), abs(res_ccf{ang_idx}(ccf_valid)), plot_set{ang_idx}{1}, ...
        'linewidth', linewidth, 'MarkerSize', markersize, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('Transmit antenna number'); ylabel('Normalized SCCF');
xlim([-0.5 15.5]); ylim([0 1.05]);

figure('Name','空间域-SVS对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_svs, c_svs] = mf.calc_cdf(20*log10(res_svs{ang_idx}), 100);
    plot(x_svs, c_svs, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('SVS (dB)'); ylabel('CDF of SVS');

% ========== 域6：角度域 ==========
figure('Name','角度域-AoD PAS多角度对比','Position',[150,150,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    pas_aod_norm = 10*log10(res_pas_aod{ang_idx} / max(res_pas_aod{ang_idx}));
    plot(theta_deg, pas_aod_norm, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('AoD (°)'); ylabel('Normalized power (dB)');
xlim([-90 90]); ylim([-40 0]);

figure('Name','角度域-AoA PAS多角度对比','Position',[150,150,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    pas_aoa_norm = 10*log10(res_pas_aoa{ang_idx} / max(res_pas_aoa{ang_idx}));
    plot(theta_deg, pas_aoa_norm, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('AoA (°)'); ylabel('Normalized power (dB)');
xlim([-90 90]); ylim([-40 0]);

figure('Name','角度域-角度扩展多角度对比','Position',[150,150,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_as_aod, c_as_aod] = mf.calc_cdf(res_angle_spread_aod{ang_idx}*180/pi, 100);
    plot(x_as_aod, c_as_aod, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', [plot_set{ang_idx}{2}, ' (AoD)']);
    [x_as_aoa, c_as_aoa] = mf.calc_cdf(res_angle_spread_aoa{ang_idx}*180/pi, 100);
    plot(x_as_aoa, c_as_aoa, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'LineStyle','--', 'DisplayName', [plot_set{ang_idx}{2}, ' (AoA)']);
end
legend('Location','best');
xlabel('Angular spread (°)'); ylabel('CDF of the angular spread');

figure('Name','角度域-相干距离多角度对比','Position',[150,150,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_dc_aod, c_dc_aod] = mf.calc_cdf(res_Dc_aod{ang_idx}*100, 100);
    plot(x_dc_aod, c_dc_aod, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', [plot_set{ang_idx}{2}, ' (AoD)']);
    [x_dc_aoa, c_dc_aoa] = mf.calc_cdf(res_Dc_aoa{ang_idx}*100, 100);
    plot(x_dc_aoa, c_dc_aoa, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'LineStyle','--', 'DisplayName', [plot_set{ang_idx}{2}, ' (AoA)']);
end
legend('Location','best');
xlabel('Coherence distance (cm)'); ylabel('CDF of the coherence distance');

% ========== 域7：幅度统计域 ==========
figure('Name','幅度域-LCR多角度对比','Position',[100,100,900,500]);
hold on; grid on;
num_thresholds = 500;
max_signal_all = max(cellfun(@(x) max(x(:)), res_signal));
max_deltaT = max(deltaT);
threshold = linspace(0, max_signal_all, num_thresholds);
lcr_ylim_max = 0;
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
    lcr_ylim_max = max(lcr_ylim_max, max(avg_LCR));
    plot(threshold, avg_LCR, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('Normalized level'); ylabel('LCR (1/s)');
xlim([0, max(0.0001, max_signal_all)]);
ylim([0, max(0.0001, lcr_ylim_max)*1.2]);

figure('Name','幅度域-AFD多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    [x_afd, c_afd] = mf.calc_cdf(res_AFD{ang_idx}*1e3, 100);
    plot(x_afd, c_afd, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('AFD (ms)'); ylabel('CDF of AFD');

figure('Name','幅度域-幅度CDF多角度对比','Position',[100,100,900,500]);
hold on; grid on;
for ang_idx = 1:num_angles
    amp_micro = res_signal{ang_idx}(:);
    [x_amp, c_amp] = mf.calc_cdf(amp_micro, 100);
    plot(x_amp, c_amp, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
end
legend('Location','best');
xlabel('Channel amplitude'); ylabel('CDF of the channel amplitude');

% ========== 域8：三域平稳性（test3 绘图） ==========
figure('Name','时间平稳区间CDF','Position',[100,100,800,600]);
hold on; grid on; x_max = 0;
for ang_idx = 1:num_angles
    SI_data = res_SI{ang_idx};
    if ~isempty(SI_data)
        [x, c] = mf.calc_cdf(SI_data*1e3, 100);
        x_valid = x(~isnan(x) & isfinite(x) & x>0);
        if ~isempty(x_valid)
            x_max = max(x_max, max(x_valid));
            plot(x, c, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
        end
    end
end
if x_max>0 && isfinite(x_max), xlim([0, x_max*1.1]); else xlim([0, 1000]); end
legend('Location','best'); xlabel('Stationary interval (ms)'); ylabel('CDF');

figure('Name','空间平稳距离CDF','Position',[1000,100,800,600]);
hold on; grid on; x_max = 0;
for ang_idx = 1:num_angles
    SD_data = res_SD{ang_idx};
    if ~isempty(SD_data)
        [x, c] = mf.calc_cdf(SD_data*100, 100);
        x_valid = x(~isnan(x) & isfinite(x) & x>0);
        if ~isempty(x_valid)
            x_max = max(x_max, max(x_valid));
            plot(x, c, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
        end
    end
end
if x_max>0 && isfinite(x_max), xlim([0, x_max*1.1]); else xlim([0, 100]); end
legend('Location','best'); xlabel('Stationary distance (cm)'); ylabel('CDF');

figure('Name','频率平稳带宽CDF','Position',[100,800,800,600]);
hold on; grid on; x_max = 0;
for ang_idx = 1:num_angles
    SB_data = res_SB{ang_idx};
    if ~isempty(SB_data)
        [x, c] = mf.calc_cdf(SB_data/1e6, 100);
        x_valid = x(~isnan(x) & isfinite(x) & x>0);
        if ~isempty(x_valid)
            x_max = max(x_max, max(x_valid));
            plot(x, c, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
        end
    end
end
if x_max>0 && isfinite(x_max), xlim([0, x_max*1.1]); else xlim([0, 120]); end
legend('Location','best'); xlabel('Stationary bandwidth (MHz)'); ylabel('CDF');

figure('Name','频率相关函数FCF对比','Position',[1000,800,800,600]);
hold on; grid on;
for ang_idx = 1:num_angles
    fcf_data = res_FCF_std{ang_idx};
    if ~isempty(fcf_data)
        plot(deltaF_full, fcf_data, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
    end
end
legend('Location','best');
xlabel('Frequency interval (MHz)'); ylabel('Normalized FCF');
xlim([0 max(deltaF_full)]); ylim([0.4 1]);

%% ====================== 8. 命令行统计输出 ======================
disp(' ');
disp('====================== 不同对准偏差下统计结果 ======================');
for ang_idx = 1:num_angles
    current_deg = misalignment_angles(ang_idx);
    disp(strcat('---------------------- ', num2str(current_deg), '° 偏差 ----------------------'));
    if ~isempty(res_SI{ang_idx})
        fprintf('时间平稳区间：均值=%.2fms，中位数=%.2fms，90%%分位数=%.2fms\n', ...
            mean(res_SI{ang_idx})*1e3, median(res_SI{ang_idx})*1e3, prctile(res_SI{ang_idx},90)*1e3);
    end
    % 平稳区间非零样本（真实区间值，剔除全程平稳的零值）
    si_nz = res_SI{ang_idx}(res_SI{ang_idx} > 0);
    if ~isempty(si_nz)
        fprintf('时间平稳区间（非零样本）：均值=%.2fms，中位数=%.2fms，90%%分位数=%.2fms\n', ...
            mean(si_nz)*1e3, median(si_nz)*1e3, prctile(si_nz,90)*1e3);
    end
    if ~isempty(res_SD{ang_idx})
        fprintf('空间平稳距离：均值=%.2fcm，中位数=%.2fcm，90%%分位数=%.2fcm\n', ...
            mean(res_SD{ang_idx})*100, median(res_SD{ang_idx})*100, prctile(res_SD{ang_idx},90)*100);
    end
    if ~isempty(res_SB{ang_idx})
        fprintf('频率平稳带宽：均值=%.2fMHz，中位数=%.2fMHz，90%%分位数=%.2fMHz\n', ...
            mean(res_SB{ang_idx})/1e6, median(res_SB{ang_idx})/1e6, prctile(res_SB{ang_idx},90)/1e6);
    end
    if ~isempty(res_FCF_std{ang_idx})
        fprintf('FCF(60MHz)=%.4f，FCF(120MHz)=%.4f\n', res_FCF_std{ang_idx}(150), res_FCF_std{ang_idx}(end));
    end
end
disp('=============================================================');
disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 分析完成'));

% 统一字体收尾
all_figures = findobj('Type', 'figure');
for fig = all_figures'
    axes_objs = findobj(fig, 'Type', 'axes');
    set(axes_objs, 'FontName', 'Times New Roman', 'FontSize', 14);
    text_objs = findobj(fig, 'Type', 'text');
    set(text_objs, 'FontName', 'Times New Roman', 'FontSize', 14);
    legend_objs = findobj(fig, 'Type', 'legend');
    set(legend_objs, 'FontName', 'Times New Roman', 'FontSize', 14);
end
