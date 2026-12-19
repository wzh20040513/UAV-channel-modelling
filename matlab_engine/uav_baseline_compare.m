%% ========================================================================
%  uav_baseline_compare.m
%  基线对比主脚本：无微多普勒 vs 有微多普勒（额定天线指向，无对准偏差）
%
%  本脚本由以下脚本合并重构而成（口径统一说明见文件头注释）：
%    - example_matlab_uav.m  六域统计特性（时间/多普勒/时延/频率/空间/角度域 + 幅度域）
%    - test2.m               三域平稳性（时间SI/空间SD/频率SB）与标准口径 FCF
%
%  口径统一（2026-12 版本，与对准偏差扫描脚本 uav_misalignment_sweep.m 保持一致）：
%    1. 平稳区间：统一使用 cp.get_stationary_interval（滑动平均 PDP + 组内标准定义），
%       弃用旧版 inline 相关系数阈值法（该法受小尺度快衰落噪声主导，物理意义缺失）
%    2. SVS：统一对所有快拍与全部子载波平均，不取单快拍
%    3. FCF：test2 的标准统计口径（先对全部天线/子载波/循环统计平均、再计算相关），
%       用于准确刻画全带宽 FCF；六域清单中的逐循环 FCF 保留旧口径作对比
%  依赖：test_get_cir.m、test_get_cir_microdoppler.m、+cp、+mf、@channel_model 等
%  结果缓存：UAV_baseline_compare_6domain_3stationarity_loop%d.mat
%% ========================================================================
clear all; close all; clc;

%% ====================== 全局字体字号统一设置 ======================
set(groot, 'DefaultAxesFontName', 'Times New Roman');
set(groot, 'DefaultTextFontName', 'Times New Roman');
set(groot, 'DefaultLegendFontName', 'Times New Roman');
set(groot, 'DefaultAxesFontSize', 14);
set(groot, 'DefaultTextFontSize', 14);
set(groot, 'DefaultLegendFontSize', 14);

%% ====================== 0. 自动保存与加载配置 ======================
loop = 100;
save_filename = sprintf('UAV_baseline_compare_6domain_3stationarity_loop%d.mat', loop);

if exist(save_filename, 'file')
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 检测到已保存的仿真结果，正在加载...'));
    load(save_filename);
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 仿真结果加载完成，跳过循环计算'));
else
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 未找到已保存的结果，开始全新仿真'));

    %% ====================== 1. 基础仿真参数 ======================
    sps = simulation_parameters;
    sps.carrier_frequency = 2.6e9;
    sps.setScenario('sub-6 GHz_UAV-UMa_NLoS');

    cm = channel_model(sps);
    cm.tx_array = antenna_array('linear',16,sps.carrier_frequency(1),0.5,[],[],60,0,45);
    cm.rx_array = antenna_array('linear',2,sps.carrier_frequency(1),0.5,[],[],30,0,30);

    move_time = 1;
    samp_rate = 100;
    tx_ini_position = [5 5 4];
    rx_ini_position = [0 0 1];
    tx_speed = 0;
    rx_speed = 10;
    cm.tx_track = track('static', move_time, tx_speed, 0, tx_ini_position, [-1 1 0], samp_rate);
    cm.rx_track = track('linear', move_time, rx_speed, 0, rx_ini_position, [-1 1 0], samp_rate);

    cm.clusters.num_clusters = 10;
    cm.clusters.num_rays_each_cluster = 15;
    cm.sim_params.scen_para.no_snaps_update = 100;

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

    %% ====================== 3. 统计特性分析参数 ======================
    freq_sample = 300;
    B = 120e6;
    deltaT = cm.rx_track.time_scale;
    fDmax = (rx_speed + cm.tx_track.move_speed(1))/cm.sim_params.wavelength(1);
    fD = -fDmax:(2*fDmax/100):fDmax;
    i_txAntenna = 1;
    i_rxAntenna = 1;
    i_carrier = 1;
    c_thresh = 0.8;      % 相干特性阈值（平稳区间备用口径）
    c_thresh_coh = 0.5;  % 相干时间/带宽阈值

    % 三域平稳性窗口参数（与 test2/test3 一致）
    si_window_size = 5;
    sd_window_size = 5;
    sb_window_size = 3;

    no_snap = length(deltaT);
    no_freq = freq_sample;
    no_tx = 16;
    no_rx = 2;
    t_mid = floor(no_snap/2);

    % 空间轴与频率轴
    lambda = cm.sim_params.wavelength(1);
    d = 0.5 * lambda;
    SpaceLine = (0:no_tx-1) * d;
    FrequencyLine = linspace(0, B, freq_sample);
    deltaF_full = linspace(0, B/1e6, freq_sample)'; % 全带宽频率轴（MHz，列向量）
    fcf_length = length(deltaF_full);

    % 角度域参数
    theta_range = linspace(-pi/2, pi/2, 181);
    theta_deg = theta_range * 180/pi;

    %% ====================== 4. 预分配结果变量 ======================
    % --- 1. 时间域 ---
    acf_nomicro = zeros(no_snap, 1);        acf_micro = zeros(no_snap, 1);
    no_loop_eff_nomicro = loop;              no_loop_eff_micro = loop;
    signal_nomicro = zeros(loop, no_snap);   signal_micro = zeros(loop, no_snap);
    stationary_interval_nomicro = zeros(1, loop); stationary_interval_micro = zeros(1, loop);
    AFD_nomicro = zeros(loop, 1);            AFD_micro = zeros(loop, 1);
    T_c_nomicro = zeros(1, loop);            T_c_micro = zeros(1, loop);

    % --- 2. 多普勒域 ---
    doppler_spread_nomicro = zeros(1, loop); doppler_spread_micro = zeros(1, loop);

    % --- 3. 时延域 ---
    tau_nomicro = zeros(loop, no_freq);      pdp_nomicro = zeros(loop, no_freq);
    tau_micro = zeros(loop, no_freq);        pdp_micro = zeros(loop, no_freq);
    delay_spread_nomicro = zeros(1, loop);   delay_spread_micro = zeros(1, loop);
    B_c_nomicro = zeros(1, loop);            B_c_micro = zeros(1, loop);

    % --- 4. 频率域（六域清单口径） ---
    fcf_nomicro_all = zeros(loop, no_freq);  fcf_micro_all = zeros(loop, no_freq);

    % --- 5. 空间域 ---
    ccf_nomicro = zeros(no_tx, 1);           ccf_micro = zeros(no_tx, 1);
    ccf_valid_loop_nomicro = 0;              ccf_valid_loop_micro = 0;
    svs_nomicro = zeros(1, loop);            svs_micro = zeros(1, loop);

    % --- 6. 角度域 ---
    pas_aod_nomicro = zeros(loop, length(theta_range)); pas_aod_micro = zeros(loop, length(theta_range));
    angle_spread_aod_nomicro = zeros(1, loop);          angle_spread_aod_micro = zeros(1, loop);
    D_c_aod_nomicro = zeros(1, loop);                   D_c_aod_micro = zeros(1, loop);
    pas_aoa_nomicro = zeros(loop, length(theta_range)); pas_aoa_micro = zeros(loop, length(theta_range));
    angle_spread_aoa_nomicro = zeros(1, loop);          angle_spread_aoa_micro = zeros(1, loop);
    D_c_aoa_nomicro = zeros(1, loop);                   D_c_aoa_micro = zeros(1, loop);

    % --- 三域平稳性（test2 口径） ---
    SI_nomicro_all = cell(1, loop); SI_micro_all = cell(1, loop);
    SD_nomicro_all = cell(1, loop); SD_micro_all = cell(1, loop);
    SB_nomicro_all = cell(1, loop); SB_micro_all = cell(1, loop);

    % --- 标准口径 FCF 原始数据 ---
    H_nomicro_all = zeros(no_tx, no_rx, freq_sample, loop);
    H_micro_all = zeros(no_tx, no_rx, freq_sample, loop);

    %% ====================== 5. 主循环：一次信道实现，双通道统计 ======================
    % 与原 example（两条独立循环 200 次）不同：这里每次蒙特卡洛先做无微多普勒
    % 信道，再在同一实现下叠加入微多普勒调制，双通道共用一次信道实现，
    % 总信道生成量从 200 次降为 100 次，且两条曲线基于同一随机实现配对比较。
    disp('--- 主循环：无微/有微双通道，共用信道实现 ---');
    parfor i_loop = 1: loop
        % ===== 无微多普勒通道 =====
        [h_CIR, H_CTF] = test_get_cir(cm, freq_sample, B);

        % ========== 1a. 时间域 =====
        h_time = squeeze(H_CTF(i_txAntenna, i_rxAntenna, :, i_carrier));
        signal_nomicro(i_loop,:) = abs(h_time);

        [acf_sim, lags] = xcorr(h_time, 'coeff');
        acf_sim = acf_sim(lags >= 0);
        acf_sim = acf_sim(1:no_snap);
        if ~any(isnan(acf_sim))
            acf_nomicro = acf_nomicro + acf_sim;
        else
            no_loop_eff_nomicro = no_loop_eff_nomicro - 1;
        end

        acf_abs = abs(acf_sim);
        t_c_idx = find(acf_abs <= c_thresh_coh, 1);
        if ~isempty(t_c_idx)
            T_c_nomicro(i_loop) = deltaT(min(t_c_idx, no_snap));
        else
            T_c_nomicro(i_loop) = max(deltaT);
        end

        % ========== 2a. 多普勒域 =====
        doppler = linspace(-fDmax, fDmax, no_snap);
        [~, doppler_PSD] = cp.get_DopplerPSD(deltaT, acf_sim, doppler);
        [dopplers, ~] = mf.calc_ds(doppler, doppler_PSD);
        doppler_spread_nomicro(i_loop) = dopplers;

        % ========== 3a. 时延域 =====
        h_cir_snap = squeeze(h_CIR(i_txAntenna, i_rxAntenna, :, :));
        pdp_sim = mean(abs(h_cir_snap).^2, 1);
        tau_sim = linspace(0, (no_freq - 1)/B, no_freq);
        pdp_nomicro(i_loop,:) = pdp_sim;
        tau_nomicro(i_loop,:) = tau_sim;
        [delays, ~] = mf.calc_ds(tau_sim, pdp_sim);
        delay_spread_nomicro(i_loop) = delays;

        fcf_sim_band = xcorr(pdp_sim, 'coeff');
        fcf_sim_band = fcf_sim_band(no_freq:end);
        b_c_idx = find(fcf_sim_band <= c_thresh_coh, 1);
        if ~isempty(b_c_idx)
            B_c_nomicro(i_loop) = (b_c_idx-1) * (B/no_freq);
        else
            B_c_nomicro(i_loop) = B;
        end

        % ========== 4a. 频率域（逐循环口径，六域清单保留） =====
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
        fcf_nomicro_all(i_loop, :) = fcf_sim;

        % ========== 5a. 空间域 =====
        H_ref = squeeze(H_CTF(1, i_rxAntenna, :, :));
        ccf_loop = zeros(no_tx, 1);
        valid_ccf = true;
        for p = 1:no_tx
            if size(H_CTF, 1) < p
                ccf_loop(p) = NaN;
                valid_ccf = false;
                continue;
            end
            H_p = squeeze(H_CTF(p, i_rxAntenna, :, :));
            if ~any(isnan(H_ref(:))) && ~any(isnan(H_p(:))) && norm(H_ref(:))>1e-10 && norm(H_p(:))>1e-10
                ccf_loop(p) = abs( sum(H_ref(:) .* conj(H_p(:))) / (norm(H_ref(:)) * norm(H_p(:))) );
            else
                ccf_loop(p) = 0;
                valid_ccf = false;
            end
        end
        if valid_ccf
            ccf_nomicro = ccf_nomicro + ccf_loop;
            ccf_valid_loop_nomicro = ccf_valid_loop_nomicro + 1;
        end

        % SVS：全快拍 × 全子载波平均口径（统一口径）
        svs_sum = 0;
        for t = 1:size(H_CTF, 3)
            for f2 = 1:size(H_CTF, 4)
                H_mat = squeeze(H_CTF(:, :, t, f2));
                sv = svd(H_mat);
                svs_sum = svs_sum + max(sv)/min(sv);
            end
        end
        svs_nomicro(i_loop) = svs_sum / (size(H_CTF,3) * size(H_CTF,4));

        % ========== 6a. 角度域（通用波束形成法） =====
        A_tx = exp(1j * 2 * pi * d / lambda * (0:no_tx-1)' * sin(theta_range));
        A_rx = exp(1j * 2 * pi * d / lambda * (0:no_rx-1)' * sin(theta_range));
        H_tx = squeeze(H_CTF(:, i_rxAntenna, :, i_carrier));
        P_aod = zeros(size(theta_range));
        for k = 1:length(theta_range)
            a = A_tx(:, k);
            P_aod(k) = mean(abs(a' * H_tx).^2);
        end
        P_aod = P_aod / max(P_aod);
        pas_aod_nomicro(i_loop,:) = P_aod;
        [as_aod, ~] = mf.calc_ds(theta_range, P_aod);
        angle_spread_aod_nomicro(i_loop) = as_aod;
        D_c_aod_nomicro(i_loop) = lambda / (2 * as_aod);

        if no_rx > 1
            H_rx = squeeze(H_CTF(i_txAntenna, :, :, i_carrier));
            P_aoa = zeros(size(theta_range));
            for k = 1:length(theta_range)
                a = A_rx(:, k);
                P_aoa(k) = mean(abs(a' * H_rx).^2);
            end
            P_aoa = P_aoa / max(P_aoa);
            pas_aoa_nomicro(i_loop,:) = P_aoa;
            [as_aoa, ~] = mf.calc_ds(theta_range, P_aoa);
            angle_spread_aoa_nomicro(i_loop) = as_aoa;
            D_c_aoa_nomicro(i_loop) = lambda / (2 * as_aoa);
        else
            pas_aoa_nomicro(i_loop,:) = ones(size(theta_range)) / length(theta_range);
            angle_spread_aoa_nomicro(i_loop) = 30 * pi/180;
            D_c_aoa_nomicro(i_loop) = lambda / (2 * 30 * pi/180);
        end

        % ========== 7a. 幅度统计域 + 平稳区间（cp 标准口径） =====
        pdp_all = abs(squeeze(h_CIR(i_txAntenna, i_rxAntenna, :, :))).^2;
        SI_list = cp.get_stationary_interval(pdp_all, si_window_size, deltaT);
        SI_valid = SI_list(SI_list > 0);
        if ~isempty(SI_valid)
            stationary_interval_nomicro(i_loop) = median(SI_valid);
        else
            stationary_interval_nomicro(i_loop) = deltaT(end);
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
                AFD_nomicro(i_loop) = mean(deltaT(fade_ends(valid_idx)) - deltaT(fade_starts(valid_idx)));
            else
                AFD_nomicro(i_loop) = 0;
            end
        else
            AFD_nomicro(i_loop) = 0;
        end

        % ========== 8a. 三域平稳性（test2 口径） =====
        % SI_list 与域 7a 是同一份计算结果，直接复用
        if ~isempty(SI_list) && ~any(isnan(SI_list)) && any(SI_list > 0)
            SI_nomicro_all{i_loop} = SI_list;
        end

        pdp_space = abs(squeeze(h_CIR(:, i_rxAntenna, t_mid, :))).^2;
        SD_loop = cp.get_stationary_distance(pdp_space, sd_window_size, SpaceLine);
        if ~isempty(SD_loop) && ~any(isnan(SD_loop)) && any(SD_loop > 0)
            SD_nomicro_all{i_loop} = SD_loop;
        end

        h_time_mid = squeeze(h_CIR(i_txAntenna, i_rxAntenna, t_mid, :));
        SB_loop = cp.get_stationary_bandwidth(h_time_mid, sb_window_size, FrequencyLine);
        if ~isempty(SB_loop) && ~any(isnan(SB_loop)) && any(SB_loop > 0)
            SB_nomicro_all{i_loop} = SB_loop;
        end

        H_nomicro_all(:, :, :, i_loop) = H_CTF(:, :, t_mid, :);

        % ===== 有微多普勒通道（同一次信道实现叠加无人机微动调制） =====
        [h_CIR, H_CTF] = test_get_cir_microdoppler(cm, freq_sample, B, drone);

        % ========== 1b. 时间域 =====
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
        if ~isempty(t_c_idx)
            T_c_micro(i_loop) = deltaT(min(t_c_idx, no_snap));
        else
            T_c_micro(i_loop) = max(deltaT);
        end

        % ========== 2b. 多普勒域 =====
        [~, doppler_PSD] = cp.get_DopplerPSD(deltaT, acf_sim, doppler);
        [dopplers, ~] = mf.calc_ds(doppler, doppler_PSD);
        doppler_spread_micro(i_loop) = dopplers;

        % ========== 3b. 时延域 =====
        h_cir_snap = squeeze(h_CIR(i_txAntenna, i_rxAntenna, :, :));
        pdp_sim = mean(abs(h_cir_snap).^2, 1);
        pdp_micro(i_loop,:) = pdp_sim;
        tau_micro(i_loop,:) = tau_sim;
        [delays, ~] = mf.calc_ds(tau_sim, pdp_sim);
        delay_spread_micro(i_loop) = delays;

        fcf_sim_band = xcorr(pdp_sim, 'coeff');
        fcf_sim_band = fcf_sim_band(no_freq:end);
        b_c_idx = find(fcf_sim_band <= c_thresh_coh, 1);
        if ~isempty(b_c_idx)
            B_c_micro(i_loop) = (b_c_idx-1) * (B/no_freq);
        else
            B_c_micro(i_loop) = B;
        end

        % ========== 4b. 频率域（逐循环口径） =====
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

        % ========== 5b. 空间域 =====
        H_ref = squeeze(H_CTF(1, i_rxAntenna, :, :));
        ccf_loop = zeros(no_tx, 1);
        valid_ccf = true;
        for p = 1:no_tx
            if size(H_CTF, 1) < p
                ccf_loop(p) = NaN;
                valid_ccf = false;
                continue;
            end
            H_p = squeeze(H_CTF(p, i_rxAntenna, :, :));
            if ~any(isnan(H_ref(:))) && ~any(isnan(H_p(:))) && norm(H_ref(:))>1e-10 && norm(H_p(:))>1e-10
                ccf_loop(p) = abs( sum(H_ref(:) .* conj(H_p(:))) / (norm(H_ref(:)) * norm(H_p(:))) );
            else
                ccf_loop(p) = 0;
                valid_ccf = false;
            end
        end
        if valid_ccf
            ccf_micro = ccf_micro + ccf_loop;
            ccf_valid_loop_micro = ccf_valid_loop_micro + 1;
        end

        svs_sum = 0;
        for t = 1:size(H_CTF, 3)
            for f2 = 1:size(H_CTF, 4)
                H_mat = squeeze(H_CTF(:, :, t, f2));
                sv = svd(H_mat);
                svs_sum = svs_sum + max(sv)/min(sv);
            end
        end
        svs_micro(i_loop) = svs_sum / (size(H_CTF,3) * size(H_CTF,4));

        % ========== 6b. 角度域 =====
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
        D_c_aod_micro(i_loop) = lambda / (2 * as_aod);

        if no_rx > 1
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
            D_c_aoa_micro(i_loop) = lambda / (2 * as_aoa);
        else
            pas_aoa_micro(i_loop,:) = ones(size(theta_range)) / length(theta_range);
            angle_spread_aoa_micro(i_loop) = 30 * pi/180;
            D_c_aoa_micro(i_loop) = lambda / (2 * 30 * pi/180);
        end

        % ========== 7b. 幅度统计域 + 平稳区间（cp 标准口径） =====
        pdp_all = abs(squeeze(h_CIR(i_txAntenna, i_rxAntenna, :, :))).^2;
        SI_list = cp.get_stationary_interval(pdp_all, si_window_size, deltaT);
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

        % ========== 8b. 三域平稳性（test2 口径） =====
        % SI_list 与域 7b 是同一份计算结果，直接复用
        if ~isempty(SI_list) && ~any(isnan(SI_list)) && any(SI_list > 0)
            SI_micro_all{i_loop} = SI_list;
        end

        pdp_space = abs(squeeze(h_CIR(:, i_rxAntenna, t_mid, :))).^2;
        SD_loop = cp.get_stationary_distance(pdp_space, sd_window_size, SpaceLine);
        if ~isempty(SD_loop) && ~any(isnan(SD_loop)) && any(SD_loop > 0)
            SD_micro_all{i_loop} = SD_loop;
        end

        h_time_mid = squeeze(h_CIR(i_txAntenna, i_rxAntenna, t_mid, :));
        SB_loop = cp.get_stationary_bandwidth(h_time_mid, sb_window_size, FrequencyLine);
        if ~isempty(SB_loop) && ~any(isnan(SB_loop)) && any(SB_loop > 0)
            SB_micro_all{i_loop} = SB_loop;
        end

        H_micro_all(:, :, :, i_loop) = H_CTF(:, :, t_mid, :);

        if mod(i_loop, 10) == 0
            disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' loop = [', num2str(i_loop), '/', num2str(loop), ']'));
        end
    end

    %% ====================== 6. 后处理：标准口径 FCF ======================
    fcf_nomicro_std = ones(fcf_length, 1);
    fcf_micro_std = ones(fcf_length, 1);

    for f_idx = 2:fcf_length
        delta_f = f_idx - 1;
        H1 = H_nomicro_all(:, :, 1:end-delta_f, :);
        H2 = H_nomicro_all(:, :, delta_f+1:end, :);
        numerator = mean(H1 .* conj(H2), 'all');
        denom1 = mean(abs(H1).^2, 'all');
        denom2 = mean(abs(H2).^2, 'all');
        if denom1 > 1e-20 && denom2 > 1e-20 && length(H1) >= 10
            fcf_nomicro_std(f_idx) = min(max(abs(numerator) / sqrt(denom1 * denom2), 0), 1);
        else
            fcf_nomicro_std(f_idx) = fcf_nomicro_std(f_idx-1);
        end

        H1 = H_micro_all(:, :, 1:end-delta_f, :);
        H2 = H_micro_all(:, :, delta_f+1:end, :);
        numerator = mean(H1 .* conj(H2), 'all');
        denom1 = mean(abs(H1).^2, 'all');
        denom2 = mean(abs(H2).^2, 'all');
        if denom1 > 1e-20 && denom2 > 1e-20 && length(H1) >= 10
            fcf_micro_std(f_idx) = min(max(abs(numerator) / sqrt(denom1 * denom2), 0), 1);
        else
            fcf_micro_std(f_idx) = fcf_micro_std(f_idx-1);
        end
    end

    %% ====================== 7. 保存所有结果 ======================
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 仿真完成，正在保存所有结果...'));
    save(save_filename, ...% 时间域
        'acf_nomicro', 'acf_micro', 'no_loop_eff_nomicro', 'no_loop_eff_micro', ...
        'signal_nomicro', 'signal_micro', 'stationary_interval_nomicro', 'stationary_interval_micro', ...
        'AFD_nomicro', 'AFD_micro', 'T_c_nomicro', 'T_c_micro', ...% 多普勒域
        'doppler_spread_nomicro', 'doppler_spread_micro', ... % 时延域
        'tau_nomicro', 'pdp_nomicro', 'tau_micro', 'pdp_micro', ...
        'delay_spread_nomicro', 'delay_spread_micro', 'B_c_nomicro', 'B_c_micro', ...% 频率域
        'fcf_nomicro_all', 'fcf_micro_all', 'fcf_nomicro_std', 'fcf_micro_std', ...% 空间域
        'ccf_nomicro', 'ccf_micro', 'ccf_valid_loop_nomicro', 'ccf_valid_loop_micro', ...
        'svs_nomicro', 'svs_micro', ...% 角度域
        'theta_range', 'theta_deg', ...
        'pas_aod_nomicro', 'pas_aod_micro', 'angle_spread_aod_nomicro', 'angle_spread_aod_micro', ...
        'D_c_aod_nomicro', 'D_c_aod_micro', ...
        'pas_aoa_nomicro', 'pas_aoa_micro', 'angle_spread_aoa_nomicro', 'angle_spread_aoa_micro', ...
        'D_c_aoa_nomicro', 'D_c_aoa_micro', ...% 三域平稳性（保存原始 cell，平坦化在加载后统一进行）
        'SI_nomicro_all', 'SI_micro_all', 'SD_nomicro_all', 'SD_micro_all', ...
        'SB_nomicro_all', 'SB_micro_all', ...% 公共参数
        'deltaT', 'fD', 'fDmax', 'B', 'no_freq', 'no_tx', 'no_rx', ...
        'sps', 'cm', 'drone', 'loop', 'c_thresh', 'c_thresh_coh', ...
        'deltaF_full', '-v7.3');
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 结果已成功保存至: ', save_filename));
end

%% ====================== 8. 三域平稳性数据合并 ======================
% 无论是全新仿真还是加载缓存，这里都基于 cell 数组统一平坦化
if ~exist('SI_nomicro_all', 'var'), SI_nomicro_all = cell(1, loop); end
if ~exist('SI_micro_all', 'var'),  SI_micro_all  = cell(1, loop); end
if ~exist('SD_nomicro_all', 'var'), SD_nomicro_all = cell(1, loop); end
if ~exist('SD_micro_all', 'var'),  SD_micro_all  = cell(1, loop); end
if ~exist('SB_nomicro_all', 'var'), SB_nomicro_all = cell(1, loop); end
if ~exist('SB_micro_all', 'var'),  SB_micro_all  = cell(1, loop); end
SI_nomicro_flat = []; SI_micro_flat = [];
if ~isempty(SI_nomicro_all), SI_nomicro_flat = cell2mat(SI_nomicro_all(~cellfun(@isempty, SI_nomicro_all))); end
if ~isempty(SI_micro_all),  SI_micro_flat  = cell2mat(SI_micro_all(~cellfun(@isempty, SI_micro_all))); end
SD_nomicro_flat = []; SD_micro_flat = [];
if ~isempty(SD_nomicro_all), SD_nomicro_flat = cell2mat(SD_nomicro_all(~cellfun(@isempty, SD_nomicro_all))); end
if ~isempty(SD_micro_all),  SD_micro_flat  = cell2mat(SD_micro_all(~cellfun(@isempty, SD_micro_all))); end
SB_nomicro_flat = []; SB_micro_flat = [];
if ~isempty(SB_nomicro_all), SB_nomicro_flat = cell2mat(SB_nomicro_all(~cellfun(@isempty, SB_nomicro_all))); end
if ~isempty(SB_micro_all),  SB_micro_flat  = cell2mat(SB_micro_all(~cellfun(@isempty, SB_micro_all))); end

%% ====================== 9. 绘图：六域对比 ======================
disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 开始绘制基线对比图'));
color_nomicro = 'b-';
color_micro = 'r--';
linewidth = 1.5;
markersize = 4;

% ========== 域1：时间域 ==========
acf_nomicro = acf_nomicro./max(1, no_loop_eff_nomicro);
acf_micro = acf_micro./max(1, no_loop_eff_micro);
figure('Name','时间域-TACF对比');
plot(deltaT, abs(acf_nomicro)/max(abs(acf_nomicro)), color_nomicro, 'linewidth', linewidth); hold on;
plot(deltaT, abs(acf_micro)/max(abs(acf_micro)), color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('τ(s)'); ylabel('Normalized ACF'); xlim([0, 0.5]);

figure('Name','时间域-平稳区间对比');
[x_stat_nomicro, c_stat_nomicro] = mf.calc_cdf(stationary_interval_nomicro, 100);
[x_stat_micro, c_stat_micro] = mf.calc_cdf(stationary_interval_micro, 100);
plot(x_stat_nomicro, c_stat_nomicro, color_nomicro, 'linewidth', linewidth); hold on;
plot(x_stat_micro, c_stat_micro, color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('Stationary interval (s)'); ylabel('CDF of the stationary function');

figure('Name','时间域-相干时间对比');
T_c_nomicro_valid = T_c_nomicro(~isnan(T_c_nomicro) & T_c_nomicro > 0);
T_c_micro_valid = T_c_micro(~isnan(T_c_micro) & T_c_micro > 0);
if ~isempty(T_c_nomicro_valid) && ~isempty(T_c_micro_valid)
    [x_tc_nomicro, c_tc_nomicro] = mf.calc_cdf(T_c_nomicro_valid*1e3, 100);
    [x_tc_micro, c_tc_micro] = mf.calc_cdf(T_c_micro_valid*1e3, 100);
    plot(x_tc_nomicro, c_tc_nomicro, color_nomicro, 'linewidth', linewidth); hold on;
    plot(x_tc_micro, c_tc_micro, color_micro, 'linewidth', linewidth);
    grid on; legend('No micro', 'With micro', 'Location', 'best');
    xlabel('Coherence time (ms)'); ylabel('CDF of the coherence time');
else
    text(0.5, 0.5, '有效数据不足，无法绘制', 'HorizontalAlignment', 'center');
end

% ========== 域2：多普勒域 ==========
figure('Name','多普勒域-PSD对比');
[fD2_nomicro, PSDsim_nomicro] = cp.get_DopplerPSD(deltaT, acf_nomicro, fD);
[fD2_micro, PSDsim_micro] = cp.get_DopplerPSD(deltaT, acf_micro, fD);
plot(fD2_nomicro, 10*log10(abs(PSDsim_nomicro)), color_nomicro, 'Linewidth', linewidth); hold on;
plot(fD2_micro, 10*log10(abs(PSDsim_micro)), color_micro, 'Linewidth', linewidth);
grid on; xlim([min([fD2_nomicro fD2_micro]) max([fD2_nomicro fD2_micro])]);
legend('No micro', 'With micro', 'Location', 'best');
xlabel('Doppler frequency (Hz)'); ylabel('Doppler PSD (dB)');

figure('Name','多普勒域-扩展对比');
[x_doppler_nomicro, c_doppler_nomicro] = mf.calc_cdf(doppler_spread_nomicro, 100);
[x_doppler_micro, c_doppler_micro] = mf.calc_cdf(doppler_spread_micro, 100);
plot(x_doppler_nomicro, c_doppler_nomicro, color_nomicro, 'linewidth', linewidth); hold on;
plot(x_doppler_micro, c_doppler_micro, color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('Doppler spread (Hz)'); ylabel('CDF of the Doppler spread');

% ========== 域3：时延域 ==========
figure('Name','时延域-PDP对比');
pdp_nomicro_avg = mean(pdp_nomicro, 1);
pdp_micro_avg = mean(pdp_micro, 1);
tau_avg = mean(tau_nomicro, 1);
plot(tau_avg*1e9, 10*log10(pdp_nomicro_avg/max(pdp_nomicro_avg)), color_nomicro, 'linewidth', linewidth); hold on;
plot(tau_avg*1e9, 10*log10(pdp_micro_avg/max(pdp_micro_avg)), color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('Delay (ns)'); ylabel('Normalized Delay PSD (dB)');

figure('Name','时延域-扩展对比');
[x_delay_nomicro, c_delay_nomicro] = mf.calc_cdf(delay_spread_nomicro*1e9, 100);
[x_delay_micro, c_delay_micro] = mf.calc_cdf(delay_spread_micro*1e9, 100);
plot(x_delay_nomicro, c_delay_nomicro, color_nomicro, 'linewidth', linewidth); hold on;
plot(x_delay_micro, c_delay_micro, color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('Delay spread (ns)'); ylabel('CDF of delay spread');

figure('Name','时延域-相干带宽对比');
[x_bc_nomicro, c_bc_nomicro] = mf.calc_cdf(B_c_nomicro/1e6, 100);
[x_bc_micro, c_bc_micro] = mf.calc_cdf(B_c_micro/1e6, 100);
plot(x_bc_nomicro, c_bc_nomicro, color_nomicro, 'linewidth', linewidth); hold on;
plot(x_bc_micro, c_bc_micro, color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('Coherence bandwidth (MHz)'); ylabel('CDF of the coherence bandwidth');

% ========== 域4：频率域 ==========
figure('Name','频率域-FCF对比(逐循环口径)');
fcf_nomicro_avg = mean(fcf_nomicro_all, 1);
fcf_micro_avg = mean(fcf_micro_all, 1);
deltaF = linspace(0, B/1e6, no_freq);
plot(deltaF, abs(fcf_nomicro_avg), color_nomicro, 'linewidth', linewidth); hold on;
plot(deltaF, abs(fcf_micro_avg), color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('Frequency interval (MHz)'); ylabel('Normalzied FCF');
if no_freq > 1, xlim([0 max(deltaF)/2]); end

figure('Name','频率域-FCF对比(标准统计口径)');
plot(deltaF_full, fcf_nomicro_std, color_nomicro, 'linewidth', linewidth); hold on;
plot(deltaF_full, fcf_micro_std, color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('Frequency interval (MHz)'); ylabel('Normalized FCF');
xlim([0 max(deltaF_full)]); ylim([0.4 1]);

% ========== 域5：空间域 ==========
figure('Name','16发2收空间CCF对比','Position',[150,150,900,500]);
ccf_nomicro_avg = ccf_nomicro./ max(1, ccf_valid_loop_nomicro);
ccf_micro_avg = ccf_micro./ max(1, ccf_valid_loop_micro);
tx_idx = 0:no_tx-1;
valid_idx_nomicro = ~isnan(ccf_nomicro_avg);
valid_idx_micro = ~isnan(ccf_micro_avg);
plot(tx_idx(valid_idx_nomicro), abs(ccf_nomicro_avg(valid_idx_nomicro)), color_nomicro, 'linewidth', linewidth, 'MarkerSize', markersize); hold on;
plot(tx_idx(valid_idx_micro), abs(ccf_micro_avg(valid_idx_micro)), color_micro, 'linewidth', linewidth, 'MarkerSize', markersize);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('Transmit antenna number'); ylabel('Normalized SCCF');
xlim([-0.5 no_tx-0.5]); ylim([0 1.05]);

figure('Name','空间域-SVS对比');
[x_svs_nomicro, c_svs_nomicro] = mf.calc_cdf(20*log10(svs_nomicro), 100);
[x_svs_micro, c_svs_micro] = mf.calc_cdf(20*log10(svs_micro), 100);
plot(x_svs_nomicro, c_svs_nomicro, color_nomicro, 'linewidth', linewidth); hold on;
plot(x_svs_micro, c_svs_micro, color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('SVS (dB)'); ylabel('CDF of SVS');

% ========== 域6：角度域 ==========
figure('Name','角度域-AoD PAS对比','Position',[150,150,900,500]);
pas_aod_nomicro_avg = mean(pas_aod_nomicro, 1);
pas_aod_micro_avg = mean(pas_aod_micro, 1);
plot(theta_deg, 10*log10(pas_aod_nomicro_avg/max(pas_aod_nomicro_avg)), color_nomicro, 'linewidth', linewidth); hold on;
plot(theta_deg, 10*log10(pas_aod_micro_avg/max(pas_aod_micro_avg)), color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('AoD (°)'); ylabel('Normalized power (dB)');
xlim([-90 90]); ylim([-40 0]);

figure('Name','角度域-AoA PAS对比','Position',[150,150,900,500]);
pas_aoa_nomicro_avg = mean(pas_aoa_nomicro, 1);
pas_aoa_micro_avg = mean(pas_aoa_micro, 1);
plot(theta_deg, 10*log10(pas_aoa_nomicro_avg/max(pas_aoa_nomicro_avg)), color_nomicro, 'linewidth', linewidth); hold on;
plot(theta_deg, 10*log10(pas_aoa_micro_avg/max(pas_aoa_micro_avg)), color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('AoA (°)'); ylabel('Normalized power (dB)');
xlim([-90 90]); ylim([-40 0]);

figure('Name','角度域-角度扩展对比','Position',[150,150,900,500]);
[x_as_aod_nomicro, c_as_aod_nomicro] = mf.calc_cdf(angle_spread_aod_nomicro*180/pi, 100);
[x_as_aod_micro, c_as_aod_micro] = mf.calc_cdf(angle_spread_aod_micro*180/pi, 100);
[x_as_aoa_nomicro, c_as_aoa_nomicro] = mf.calc_cdf(angle_spread_aoa_nomicro*180/pi, 100);
[x_as_aoa_micro, c_as_aoa_micro] = mf.calc_cdf(angle_spread_aoa_micro*180/pi, 100);
plot(x_as_aod_nomicro, c_as_aod_nomicro, 'b-', 'linewidth', linewidth); hold on;
plot(x_as_aod_micro, c_as_aod_micro, 'b--', 'linewidth', linewidth);
plot(x_as_aoa_nomicro, c_as_aoa_nomicro, 'r-', 'linewidth', linewidth);
plot(x_as_aoa_micro, c_as_aoa_micro, 'r--', 'linewidth', linewidth);
grid on; legend('AoD-No micro', 'AoD-With micro', 'AoA-No micro', 'AoA-With micro', 'Location', 'best');
xlabel('Angular spread (°)'); ylabel('CDF of the angular spread');

figure('Name','角度域-相干距离对比','Position',[150,150,900,500]);
[x_dc_aod_nomicro, c_dc_aod_nomicro] = mf.calc_cdf(D_c_aod_nomicro*100, 100);
[x_dc_aod_micro, c_dc_aod_micro] = mf.calc_cdf(D_c_aod_micro*100, 100);
[x_dc_aoa_nomicro, c_dc_aoa_nomicro] = mf.calc_cdf(D_c_aoa_nomicro*100, 100);
[x_dc_aoa_micro, c_dc_aoa_micro] = mf.calc_cdf(D_c_aoa_micro*100, 100);
plot(x_dc_aod_nomicro, c_dc_aod_nomicro, 'b-', 'linewidth', linewidth); hold on;
plot(x_dc_aod_micro, c_dc_aod_micro, 'b--', 'linewidth', linewidth);
plot(x_dc_aoa_nomicro, c_dc_aoa_nomicro, 'r-', 'linewidth', linewidth);
plot(x_dc_aoa_micro, c_dc_aoa_micro, 'r--', 'linewidth', linewidth);
grid on; legend('AoD-No micro', 'AoD-With micro', 'AoA-No micro', 'AoA-With micro', 'Location', 'best');
xlabel('Coherence distance (cm)'); ylabel('CDF of the coherence distance');

% ========== 域7：幅度统计域 ==========
figure('Name','幅度域-LCR对比');
num_thresholds = 500;
max_signal = max([signal_nomicro(:); signal_micro(:)]);
max_deltaT = max(deltaT);
threshold = linspace(0, max_signal, num_thresholds);
LCR_time_nomicro = zeros(loop, num_thresholds);
LCR_time_micro = zeros(loop, num_thresholds);
for i_loop=1:loop
    sample = length(deltaT)-1;
    for thre_index = 1:length(threshold)
        thre = threshold(thre_index);
        crossings = sum((signal_nomicro(i_loop,1:sample-1) > thre) & (signal_nomicro(i_loop,2:sample) <= thre));
        LCR_time_nomicro(i_loop,thre_index) = crossings / max_deltaT;
        crossings = sum((signal_micro(i_loop,1:sample-1) > thre) & (signal_micro(i_loop,2:sample) <= thre));
        LCR_time_micro(i_loop,thre_index) = crossings / max_deltaT;
    end
end
avg_LCR_time_nomicro = mean(LCR_time_nomicro, 1);
avg_LCR_time_micro = mean(LCR_time_micro, 1);
plot(threshold, avg_LCR_time_nomicro, color_nomicro, 'linewidth', linewidth); hold on;
plot(threshold, avg_LCR_time_micro, color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('Normalized level'); ylabel('LCR (1/s)');
xlim([0, max(0.0001, max_signal)]);
ylim([0, max(0.0001, max([avg_LCR_time_nomicro(:); avg_LCR_time_micro(:)]))]*1.2);

figure('Name','幅度域-AFD对比');
[x_afd_nomicro, c_afd_nomicro] = mf.calc_cdf(AFD_nomicro*1e3, 100);
[x_afd_micro, c_afd_micro] = mf.calc_cdf(AFD_micro*1e3, 100);
plot(x_afd_nomicro, c_afd_nomicro, color_nomicro, 'linewidth', linewidth); hold on;
plot(x_afd_micro, c_afd_micro, color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('AFD (ms)'); ylabel('CDF of AFD');

figure('Name','幅度域-幅度CDF对比');
[x_amp_nomicro, c_amp_nomicro] = mf.calc_cdf(signal_nomicro(:), 100);
[x_amp_micro, c_amp_micro] = mf.calc_cdf(signal_micro(:), 100);
plot(x_amp_nomicro, c_amp_nomicro, color_nomicro, 'linewidth', linewidth); hold on;
plot(x_amp_micro, c_amp_micro, color_micro, 'linewidth', linewidth);
grid on; legend('No micro', 'With micro', 'Location', 'best');
xlabel('Channel amplitude'); ylabel('CDF of the channel amplitude');

% ========== 域8：三域平稳性（test2 绘图） ==========
figure('Name','时间平稳区间CDF');
hold on; grid on; x_max = 0;
if ~isempty(SI_nomicro_flat)
    [x, c] = mf.calc_cdf(SI_nomicro_flat*1e3, 100);
    x_valid = x(~isnan(x) & isfinite(x) & x>0);
    if ~isempty(x_valid), x_max = max(x_max, max(x_valid)); plot(x,c,color_nomicro,'linewidth',linewidth,'DisplayName','No micro'); end
end
if ~isempty(SI_micro_flat)
    [x, c] = mf.calc_cdf(SI_micro_flat*1e3, 100);
    x_valid = x(~isnan(x) & isfinite(x) & x>0);
    if ~isempty(x_valid), x_max = max(x_max, max(x_valid)); plot(x,c,color_micro,'linewidth',linewidth,'DisplayName','With micro'); end
end
if x_max>0 && isfinite(x_max), xlim([0, x_max*1.1]); else xlim([0, 1000]); end
legend('Location','best'); xlabel('Stationary interval (ms)'); ylabel('CDF');

figure('Name','空间平稳距离CDF');
hold on; grid on; x_max = 0;
if ~isempty(SD_nomicro_flat)
    [x, c] = mf.calc_cdf(SD_nomicro_flat*100, 100);
    x_valid = x(~isnan(x) & isfinite(x) & x>0);
    if ~isempty(x_valid), x_max = max(x_max, max(x_valid)); plot(x,c,color_nomicro,'linewidth',linewidth,'DisplayName','No micro'); end
end
if ~isempty(SD_micro_flat)
    [x, c] = mf.calc_cdf(SD_micro_flat*100, 100);
    x_valid = x(~isnan(x) & isfinite(x) & x>0);
    if ~isempty(x_valid), x_max = max(x_max, max(x_valid)); plot(x,c,color_micro,'linewidth',linewidth,'DisplayName','With micro'); end
end
if x_max>0 && isfinite(x_max), xlim([0, x_max*1.1]); else xlim([0, 100]); end
legend('Location','best'); xlabel('Stationary distance (cm)'); ylabel('CDF');

figure('Name','频率平稳带宽CDF');
hold on; grid on; x_max = 0;
if ~isempty(SB_nomicro_flat)
    [x, c] = mf.calc_cdf(SB_nomicro_flat/1e6, 100);
    x_valid = x(~isnan(x) & isfinite(x) & x>0);
    if ~isempty(x_valid), x_max = max(x_max, max(x_valid)); plot(x,c,color_nomicro,'linewidth',linewidth,'DisplayName','No micro'); end
end
if ~isempty(SB_micro_flat)
    [x, c] = mf.calc_cdf(SB_micro_flat/1e6, 100);
    x_valid = x(~isnan(x) & isfinite(x) & x>0);
    if ~isempty(x_valid), x_max = max(x_max, max(x_valid)); plot(x,c,color_micro,'linewidth',linewidth,'DisplayName','With micro'); end
end
if x_max>0 && isfinite(x_max), xlim([0, x_max*1.1]); else xlim([0, B/1e6]); end
legend('Location','best'); xlabel('Stationary bandwidth (MHz)'); ylabel('CDF');

%% ====================== 10. 命令行统计输出 ======================
disp(' ');
disp('====================== 基线对比统计结果 ======================');
disp('---------------------- 时间平稳区间 (ms) ----------------------');
% 统计前先向量化（cell2mat 结果可能为矩阵，统计须面向全体样本）
if ~isempty(SI_nomicro_flat), si_vec = SI_nomicro_flat(:); fprintf('无微多普勒：均值=%.2f，中位数=%.2f，10%%=%.2f，90%%=%.2f\n', [mean(si_vec), median(si_vec), prctile(si_vec,10), prctile(si_vec,90)]*1e3); end
if ~isempty(SI_micro_flat),  si_vec = SI_micro_flat(:);   fprintf('有微多普勒：均值=%.2f，中位数=%.2f，10%%=%.2f，90%%=%.2f\n', [mean(si_vec), median(si_vec), prctile(si_vec,10), prctile(si_vec,90)]*1e3); end
disp('---------------------- 空间平稳距离 (cm) ----------------------');
if ~isempty(SD_nomicro_flat), sd_vec = SD_nomicro_flat(:); fprintf('无微多普勒：均值=%.2f，中位数=%.2f，10%%=%.2f，90%%=%.2f\n', [mean(sd_vec), median(sd_vec), prctile(sd_vec,10), prctile(sd_vec,90)]*100); end
if ~isempty(SD_micro_flat),  sd_vec = SD_micro_flat(:);   fprintf('有微多普勒：均值=%.2f，中位数=%.2f，10%%=%.2f，90%%=%.2f\n', [mean(sd_vec), median(sd_vec), prctile(sd_vec,10), prctile(sd_vec,90)]*100); end
disp('---------------------- 频率平稳带宽 (MHz) ----------------------');
if ~isempty(SB_nomicro_flat), sb_vec = SB_nomicro_flat(:); fprintf('无微多普勒：均值=%.2f，中位数=%.2f，10%%=%.2f，90%%=%.2f\n', [mean(sb_vec), median(sb_vec), prctile(sb_vec,10), prctile(sb_vec,90)]/1e6); end
if ~isempty(SB_micro_flat),  sb_vec = SB_micro_flat(:);   fprintf('有微多普勒：均值=%.2f，中位数=%.2f，10%%=%.2f，90%%=%.2f\n', [mean(sb_vec), median(sb_vec), prctile(sb_vec,10), prctile(sb_vec,90)]/1e6); end
disp('---------------------- 标准口径 FCF ----------------------');
fprintf('无微多普勒：FCF(60MHz)=%.4f，FCF(120MHz)=%.4f\n', fcf_nomicro_std(150), fcf_nomicro_std(end));
fprintf('有微多普勒：FCF(60MHz)=%.4f，FCF(120MHz)=%.4f\n', fcf_micro_std(150), fcf_micro_std(end));
disp('=============================================================');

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
disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 基线对比完成'));
