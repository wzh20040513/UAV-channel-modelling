clear all; close all; clc;

%% ====================== 0. 核心参数设置 ======================
% --- 天线对准偏差序列 ---
misalignment_angles = [1, 3, 5, 10];  % 单位：度
num_angles = length(misalignment_angles);

% --- 绘图样式 ---
plot_set = {
    {'r-', '1° deviation'}, ...
    {'b-', '3° deviation'}, ...
    {'g-.', '5° deviation'}, ...
    {'m:', '10° deviation'} ...
};
linewidth = 1.5;

% --- 三域平稳性函数参数 ---
si_window_size = 5;    % 时间平稳区间滑动窗口
sd_window_size = 5;    % 空间平稳距离滑动窗口
sb_window_size = 3;    % 频率平稳带宽滑动窗口

%% ====================== 1. 基础仿真参数 ======================
sps = simulation_parameters;
sps.carrier_frequency = 2.6e9;
sps.setScenario('sub-6 GHz_UAV-UMa_NLoS');

% 轨迹参数
move_time = 1;
samp_rate = 100;
tx_ini_position = [5 5 4];
rx_ini_position = [0 0 1];
tx_speed = 0;
rx_speed = 10;

% 频率与蒙特卡洛参数
freq_sample = 300;
B = 120e6;
loop = 100;
i_txAntenna = 1;
i_rxAntenna = 1;
t_mid = floor(samp_rate * move_time / 2); % 中间时间快照索引

% 频率轴与FCF参数
f_res = B / freq_sample;
deltaF_full = linspace(0, B/1e6, freq_sample)'; % 全带宽频率轴（MHz，列向量）
fcf_length = length(deltaF_full);

%% ====================== 2. 自动保存与加载配置 ======================
save_filename = sprintf('UAV_misalignment_stationarity_fcf_%.1fto%.1fdeg_loop%d.mat', ...
    min(misalignment_angles), max(misalignment_angles), loop);

if exist(save_filename, 'file')
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 检测到已保存的结果，正在加载...'));
    load(save_filename);
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 结果加载完成，跳过计算'));
else
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 开始全新仿真'));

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
    res_SI = cell(1, num_angles);   % 时间平稳区间
    res_SD = cell(1, num_angles);   % 空间平稳距离
    res_SB = cell(1, num_angles);   % 频率平稳带宽
    res_FCF = cell(1, num_angles);  % 频率相关函数
    valid_loop = zeros(1, num_angles);

    %% ====================== 5. 外层循环：遍历对准偏差角度 ======================
    for ang_idx = 1:num_angles
        current_deg = misalignment_angles(ang_idx);
        current_rad = current_deg * pi/180;
        disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' ====== 处理【', num2str(current_deg), '°】======'));
        
        % ---------------------- 5.1 初始化信道与天线对准 ----------------------
        cm = channel_model(sps);
        cm.tx_array = antenna_array('linear',16,sps.carrier_frequency(1),0.5,[],[],60+current_deg/2, 0, 45);                
        cm.rx_array = antenna_array('linear',2,sps.carrier_frequency(1),0.5,[],[],30-current_deg/2,0,30);
        
        cm.tx_track = track('static', move_time, tx_speed, 0, tx_ini_position, [-1 1 0], samp_rate);
        cm.rx_track = track('linear', move_time, rx_speed, 0, rx_ini_position, [-1 1 0], samp_rate);
        cm.clusters.num_clusters = 10;
        cm.clusters.num_rays_each_cluster = 15;
        cm.sim_params.scen_para.no_snaps_update = 100;
        
        % ---------------------- 5.2 生成坐标轴 ----------------------
        deltaT = cm.rx_track.time_scale;
        no_snap = length(deltaT);
        no_tx = 16;
        no_rx = 2;
        lambda = cm.sim_params.wavelength(1);
        d = 0.5 * lambda;
        
        TimeLine = deltaT;
        SpaceLine = (0:no_tx-1) * d;
        FrequencyLine = linspace(0, B, freq_sample);
        
        % ---------------------- 5.3 预分配当前角度变量 ----------------------
        SI_all = [];
        SD_all = [];
        SB_all = [];
        H_all = zeros(no_tx, no_rx, freq_sample, loop); % 存储所有循环的H_CTF
        valid_loop_current = 0;
        
        % ---------------------- 5.4 蒙特卡洛循环 ----------------------
        parfor i_loop = 1: loop
            [h_CIR, H_CTF] = test_get_cir_microdoppler(cm, freq_sample, B, drone);
            
            % ========== 1. 计算时间平稳区间 ==========
            pdp_time = abs(squeeze(h_CIR(i_txAntenna, i_rxAntenna, :, :))).^2;
            SI_loop = cp.get_stationary_interval(pdp_time, si_window_size, TimeLine);
            if ~isempty(SI_loop) && ~any(isnan(SI_loop))
                SI_all = [SI_all, SI_loop];
            end
            
            % ========== 2. 计算空间平稳距离 ==========
            pdp_space = abs(squeeze(h_CIR(:, i_rxAntenna, t_mid, :))).^2;
            SD_loop = cp.get_stationary_distance(pdp_space, sd_window_size, SpaceLine);
            if ~isempty(SD_loop) && ~any(isnan(SD_loop))
                SD_all = [SD_all, SD_loop];
            end
            
            % ========== 3. 计算频率平稳带宽 ==========
            h_time = squeeze(h_CIR(i_txAntenna, i_rxAntenna, t_mid, :));
            SB_loop = cp.get_stationary_bandwidth(h_time, sb_window_size, FrequencyLine);
            if ~isempty(SB_loop) && ~any(isnan(SB_loop))
                SB_all = [SB_all, SB_loop];
            end
            
            % ========== 4. 存储原始H_CTF用于FCF计算 ==========
            H_all(:, :, :, i_loop) = H_CTF(:, :, t_mid, :);
            valid_loop_current = valid_loop_current + 1;
            
            if mod(i_loop, 20) == 0
                disp(strcat('  进度：', num2str(i_loop), '/', num2str(loop)));
            end
        end
        
        % ---------------------- 5.5 计算当前角度FCF（标准学术方法） ----------------------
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
        
        % ---------------------- 5.6 保存当前角度结果 ----------------------
        res_SI{ang_idx} = SI_all;
        res_SD{ang_idx} = SD_all;
        res_SB{ang_idx} = SB_all;
        res_FCF{ang_idx} = fcf_avg;
        valid_loop(ang_idx) = valid_loop_current;
        
        disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 【', num2str(current_deg), '°】完成，有效循环数：', num2str(valid_loop_current)));
    end

    %% ====================== 6. 保存所有结果 ======================
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 所有角度计算完成，正在保存...'));
    save(save_filename, 'res_SI', 'res_SD', 'res_SB', 'res_FCF', ...
        'misalignment_angles', 'plot_set', 'deltaF_full', 'valid_loop', '-v7.3');
    disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 结果保存完成'));
end

%% ====================== 7. 绘图部分 ======================
disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 开始绘制对比图'));
set(groot, 'DefaultAxesFontName', 'Times New Roman');
set(groot, 'DefaultTextFontName', 'Times New Roman');
set(groot, 'DefaultLegendFontName', 'Times New Roman');
set(groot, 'DefaultAxesFontSize', 14);
plot_set = {
    {'r-', '1° deviation'}, ...
    {'b-', '3° deviation'}, ...
    {'g-.', '5° deviation'}, ...
    {'m:', '10° deviation'} ...
};
linewidth = 1.5;
% ========== 图1：时间平稳区间CDF对比 ==========
figure('Name','时间平稳区间CDF','Position',[100,100,800,600]);
hold on; grid on; 
x_max = 0;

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
legend('Location','best');
xlabel('Stationary interval (ms)');
ylabel('CDF');
%title('Time Domain Stationary Interval vs Misalignment Angle');

% ========== 图2：空间平稳距离CDF对比 ==========
figure('Name','空间平稳距离CDF','Position',[1000,100,800,600]);
hold on; grid on; 
x_max = 0;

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
legend('Location','best');
xlabel('Stationary distance (cm)');
ylabel('CDF');
%title('Space Domain Stationary Distance vs Misalignment Angle');

% ========== 图3：频率平稳带宽CDF对比 ==========
figure('Name','频率平稳带宽CDF','Position',[100,800,800,600]);
hold on; grid on; 
x_max = 0;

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
legend('Location','best');
xlabel('Stationary bandwidth (MHz)');
ylabel('CDF');
%title('Frequency Domain Stationary Bandwidth vs Misalignment Angle');

% ========== 图4：全带宽FCF对比（标准方法无回升） ==========
figure('Name','频率相关函数FCF对比','Position',[1000,800,800,600]);
hold on; grid on; 

for ang_idx = 1:num_angles
    fcf_data = res_FCF{ang_idx};
    if ~isempty(fcf_data)
        plot(deltaF_full, fcf_data, plot_set{ang_idx}{1}, 'linewidth', linewidth, 'DisplayName', plot_set{ang_idx}{2});
    end
end

legend('Location','best');
xlabel('Frequency interval (MHz)');
ylabel('Normalized FCF');
%title('Frequency Correlation Function vs Misalignment Angle');
xlim([0 max(deltaF_full)]);
ylim([0.4 1]);

%% ====================== 8. 命令行统计结果输出 ======================
disp(' ');
disp('====================== 不同对准偏差下统计结果 ======================');
for ang_idx = 1:num_angles
    current_deg = misalignment_angles(ang_idx);
    disp(strcat('---------------------- ', num2str(current_deg), '° 偏差 ----------------------'));
    
    if ~isempty(res_SI{ang_idx})
        fprintf('时间平稳区间：均值=%.2fms，中位数=%.2fms，90%%分位数=%.2fms\n', ...
            mean(res_SI{ang_idx})*1e3, median(res_SI{ang_idx})*1e3, prctile(res_SI{ang_idx},90)*1e3);
    end
    
    if ~isempty(res_SD{ang_idx})
        fprintf('空间平稳距离：均值=%.2fcm，中位数=%.2fcm，90%%分位数=%.2fcm\n', ...
            mean(res_SD{ang_idx})*100, median(res_SD{ang_idx})*100, prctile(res_SD{ang_idx},90)*100);
    end
    
    if ~isempty(res_SB{ang_idx})
        fprintf('频率平稳带宽：均值=%.2fMHz，中位数=%.2fMHz，90%%分位数=%.2fMHz\n', ...
            mean(res_SB{ang_idx})/1e6, median(res_SB{ang_idx})/1e6, prctile(res_SB{ang_idx},90)/1e6);
    end
    
    if ~isempty(res_FCF{ang_idx})
        fprintf('FCF(60MHz)=%.4f，FCF(120MHz)=%.4f\n', res_FCF{ang_idx}(150), res_FCF{ang_idx}(end));
    end
end
disp('=============================================================');
disp(' ');
disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 分析完成'));

