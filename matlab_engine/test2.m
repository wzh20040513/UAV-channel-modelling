clear; clc; close all;

%% ====================== 全局字体字号统一设置 ======================
set(groot, 'DefaultAxesFontName', 'Times New Roman');
set(groot, 'DefaultTextFontName', 'Times New Roman');
set(groot, 'DefaultLegendFontName', 'Times New Roman');
set(groot, 'DefaultAxesFontSize', 14);
set(groot, 'DefaultTextFontSize', 14);
set(groot, 'DefaultLegendFontSize', 14);

%% ====================== 1. 基础仿真参数（与原程序完全一致） ======================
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

%% ====================== 2. 无人机参数（与原程序完全一致） ======================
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

%% ====================== 3. 频率域参数 ======================
freq_sample = 300;
B = 120e6;
f_res = B / freq_sample; % 频率分辨率 0.4MHz

%% ====================== 4. 三域平稳性计算参数 ======================
% 时间平稳区间参数
si_window_size = 5; 
% 空间平稳距离参数
sd_window_size = 5; 
% 频率平稳带宽参数
sb_window_size = 3; 

%% ====================== 5. 公共变量与坐标轴初始化 ======================
deltaT = cm.rx_track.time_scale;
no_snap = length(deltaT);
i_txAntenna = 1;
i_rxAntenna = 1;
loop = 100;
t_mid = floor(no_snap/2); % 空间/频率域使用的中间时间快照

% 空间坐标轴（16根发射天线，半波长间距）
no_tx = 16;
no_rx = 2; % 接收天线数
lambda = 3e8 / sps.carrier_frequency;
d = 0.5 * lambda; 
SpaceLine = (0:no_tx-1) * d; % 单位：米

% 频率坐标轴（0到系统带宽）
FrequencyLine = linspace(0, B, freq_sample); % 单位：Hz
% ✅ 恢复全带宽120MHz频率轴，强制为列向量
deltaF_full = linspace(0, B/1e6, freq_sample)'; % 单位：MHz，列向量
fcf_length = length(deltaF_full); % 统一FCF长度为300

% 预分配时间平稳区间变量
SI_nomicro_all = cell(1, loop);
SI_micro_all = cell(1, loop);
valid_loop_si_nomicro = 0;
valid_loop_si_micro = 0;

% 预分配空间平稳距离变量
SD_nomicro_all = cell(1, loop);
SD_micro_all = cell(1, loop);
valid_loop_sd_nomicro = 0;
valid_loop_sd_micro = 0;

% 预分配频率平稳带宽变量
SB_nomicro_all = cell(1, loop);
SB_micro_all = cell(1, loop);
valid_loop_sb_nomicro = 0;
valid_loop_sb_micro = 0;

% ========== FCF原始数据存储（彻底解决统计误差问题） ==========
% 存储所有有效循环的H_CTF数据，维度：[发射天线, 接收天线, 频率点, 循环次数]
% 内存占用：16×2×300×100 = 960,000个复数 ≈ 15MB，完全无压力
H_nomicro_all = zeros(no_tx, no_rx, freq_sample, loop);
H_micro_all = zeros(no_tx, no_rx, freq_sample, loop);
valid_loop_fcf_nomicro = 0;
valid_loop_fcf_micro = 0;

%% ====================== 6. 第一次循环：无微多普勒 ======================
disp('--- 开始计算：无微多普勒 三域平稳性 + FCF ---');
for i_loop = 1: loop
    [h_CIR, H_CTF] = test_get_cir(cm, freq_sample, B);
    
    % ========== 1. 计算时间平稳区间 ==========
    pdp_time = abs(squeeze(h_CIR(i_txAntenna, i_rxAntenna, :, :))).^2;
    SI_loop = cp.get_stationary_interval(pdp_time, si_window_size, deltaT);
    
    if ~isempty(SI_loop) && ~any(isnan(SI_loop)) && any(SI_loop > 0)
        SI_nomicro_all{i_loop} = SI_loop;
        valid_loop_si_nomicro = valid_loop_si_nomicro + 1;
    end
    
    % ========== 2. 计算空间平稳距离 ==========
    pdp_space = abs(squeeze(h_CIR(:, i_rxAntenna, t_mid, :))).^2;
    SD_loop = cp.get_stationary_distance(pdp_space, sd_window_size, SpaceLine);
    
    if ~isempty(SD_loop) && ~any(isnan(SD_loop)) && any(SD_loop > 0)
        SD_nomicro_all{i_loop} = SD_loop;
        valid_loop_sd_nomicro = valid_loop_sd_nomicro + 1;
    end
    
    % ========== 3. 计算频率平稳带宽 ==========
    h_time = squeeze(h_CIR(i_txAntenna, i_rxAntenna, t_mid, :)); % 单时域冲激响应
    SB_loop = cp.get_stationary_bandwidth(h_time, sb_window_size, FrequencyLine);
    
    if ~isempty(SB_loop) && ~any(isnan(SB_loop)) && any(SB_loop > 0)
        SB_nomicro_all{i_loop} = SB_loop;
        valid_loop_sb_nomicro = valid_loop_sb_nomicro + 1;
    end
    
    % ========== 存储原始H_CTF数据，不做中间计算 ==========
    H_nomicro_all(:, :, :, i_loop) = H_CTF(:, :, t_mid, :); % 取中间时刻
    valid_loop_fcf_nomicro = valid_loop_fcf_nomicro + 1;
    
    if mod(i_loop, 10) == 0
        disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ...
            ' 无微多普勒 loop = [', num2str(i_loop), '/', num2str(loop), ...
            '] | 时间有效：', num2str(valid_loop_si_nomicro), ...
            ' | 空间有效：', num2str(valid_loop_sd_nomicro), ...
            ' | 频率有效：', num2str(valid_loop_sb_nomicro)));
    end
end

%% ====================== 7. 第二次循环：有微多普勒 ======================
disp('--- 开始计算：有微多普勒 三域平稳性 + FCF ---');
for i_loop = 1: loop
    [h_CIR, H_CTF] = test_get_cir_microdoppler(cm, freq_sample, B, drone);
    
    % ========== 1. 计算时间平稳区间 ==========
    pdp_time = abs(squeeze(h_CIR(i_txAntenna, i_rxAntenna, :, :))).^2;
    SI_loop = cp.get_stationary_interval(pdp_time, si_window_size, deltaT);
    
    if ~isempty(SI_loop) && ~any(isnan(SI_loop)) && any(SI_loop > 0)
        SI_micro_all{i_loop} = SI_loop;
        valid_loop_si_micro = valid_loop_si_micro + 1;
    end
    
    % ========== 2. 计算空间平稳距离 ==========
    pdp_space = abs(squeeze(h_CIR(:, i_rxAntenna, t_mid, :))).^2;
    SD_loop = cp.get_stationary_distance(pdp_space, sd_window_size, SpaceLine);
    
    if ~isempty(SD_loop) && ~any(isnan(SD_loop)) && any(SD_loop > 0)
        SD_micro_all{i_loop} = SD_loop;
        valid_loop_sd_micro = valid_loop_sd_micro + 1;
    end
    
    % ========== 3. 计算频率平稳带宽 ==========
    h_time = squeeze(h_CIR(i_txAntenna, i_rxAntenna, t_mid, :)); % 单时域冲激响应
    SB_loop = cp.get_stationary_bandwidth(h_time, sb_window_size, FrequencyLine);
    
    if ~isempty(SB_loop) && ~any(isnan(SB_loop)) && any(SB_loop > 0)
        SB_micro_all{i_loop} = SB_loop;
        valid_loop_sb_micro = valid_loop_sb_micro + 1;
    end
    
    % ========== 存储原始H_CTF数据，不做中间计算 ==========
    H_micro_all(:, :, :, i_loop) = H_CTF(:, :, t_mid, :); % 取中间时刻
    valid_loop_fcf_micro = valid_loop_fcf_micro + 1;
    
    if mod(i_loop, 10) == 0
        disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ...
            ' 有微多普勒 loop = [', num2str(i_loop), '/', num2str(loop), ...
            '] | 时间有效：', num2str(valid_loop_si_micro), ...
            ' | 空间有效：', num2str(valid_loop_sd_micro), ...
            ' | 频率有效：', num2str(valid_loop_sb_micro)));
    end
end

%% ====================== 8. 结果后处理 ======================
% 合并时间平稳区间数据
SI_nomicro_flat = []; SI_micro_flat = [];
if valid_loop_si_nomicro > 0
    SI_nomicro_flat = cell2mat(SI_nomicro_all(~cellfun(@isempty, SI_nomicro_all)));
end
if valid_loop_si_micro > 0
    SI_micro_flat = cell2mat(SI_micro_all(~cellfun(@isempty, SI_micro_all)));
end

% 合并空间平稳距离数据
SD_nomicro_flat = []; SD_micro_flat = [];
if valid_loop_sd_nomicro > 0
    SD_nomicro_flat = cell2mat(SD_nomicro_all(~cellfun(@isempty, SD_nomicro_all)));
end
if valid_loop_sd_micro > 0
    SD_micro_flat = cell2mat(SD_micro_all(~cellfun(@isempty, SD_micro_all)));
end

% 合并频率平稳带宽数据
SB_nomicro_flat = []; SB_micro_flat = [];
if valid_loop_sb_nomicro > 0
    SB_nomicro_flat = cell2mat(SB_nomicro_all(~cellfun(@isempty, SB_nomicro_all)));
end
if valid_loop_sb_micro > 0
    SB_micro_flat = cell2mat(SB_micro_all(~cellfun(@isempty, SB_micro_all)));
end

% ========== ✅ 全带宽120MHz FCF标准计算（先统计平均，再计算相关） ==========
% FCF定义：FCF(Δf) = E[H(f)H*(f+Δf)] / sqrt(E[|H(f)|²]E[|H(f+Δf)|²])
% 这是学术论文中唯一标准的FCF计算方法，彻底消除虚假回升

fcf_nomicro_avg = ones(fcf_length, 1); % 列向量，Δf=0时FCF=1
fcf_micro_avg = ones(fcf_length, 1);

if valid_loop_fcf_nomicro > 0
    % 截取有效循环的数据
    H_valid = H_nomicro_all(:, :, :, 1:valid_loop_fcf_nomicro);
    
    for f_idx = 2:fcf_length
        delta_f = f_idx - 1; % 频率间隔（点数）
        % 所有满足|f1-f2|=delta_f的频率对
        H1 = H_valid(:, :, 1:end-delta_f, :);
        H2 = H_valid(:, :, delta_f+1:end, :);
        
        % 统计平均（对所有天线、频率、循环取平均）
        numerator = mean(H1 .* conj(H2), 'all');
        denom1 = mean(abs(H1).^2, 'all');
        denom2 = mean(abs(H2).^2, 'all');
        
        % 数值稳定性防护 + 样本数检查
        if denom1 > 1e-20 && denom2 > 1e-20 && length(H1) >= 10
            fcf_nomicro_avg(f_idx) = min(max(abs(numerator) / sqrt(denom1 * denom2), 0), 1);
        else
            % 样本数不足时，用前一个有效点平滑过渡
            fcf_nomicro_avg(f_idx) = fcf_nomicro_avg(f_idx-1);
        end
    end
end

if valid_loop_fcf_micro > 0
    % 截取有效循环的数据
    H_valid = H_micro_all(:, :, :, 1:valid_loop_fcf_micro);
    
    for f_idx = 2:fcf_length
        delta_f = f_idx - 1; % 频率间隔（点数）
        % 所有满足|f1-f2|=delta_f的频率对
        H1 = H_valid(:, :, 1:end-delta_f, :);
        H2 = H_valid(:, :, delta_f+1:end, :);
        
        % 统计平均（对所有天线、频率、循环取平均）
        numerator = mean(H1 .* conj(H2), 'all');
        denom1 = mean(abs(H1).^2, 'all');
        denom2 = mean(abs(H2).^2, 'all');
        
        % 数值稳定性防护 + 样本数检查
        if denom1 > 1e-20 && denom2 > 1e-20 && length(H1) >= 10
            fcf_micro_avg(f_idx) = min(max(abs(numerator) / sqrt(denom1 * denom2), 0), 1);
        else
            % 样本数不足时，用前一个有效点平滑过渡
            fcf_micro_avg(f_idx) = fcf_micro_avg(f_idx-1);
        end
    end
end

% 计算统计量（均值、中位数、10%/90%分位数）
calc_stats = @(x) [mean(x), median(x), prctile(x,10), prctile(x,90)];
stats_si_nomicro = []; stats_si_micro = [];
stats_sd_nomicro = []; stats_sd_micro = [];
stats_sb_nomicro = []; stats_sb_micro = [];

if ~isempty(SI_nomicro_flat), stats_si_nomicro = calc_stats(SI_nomicro_flat); end
if ~isempty(SI_micro_flat), stats_si_micro = calc_stats(SI_micro_flat); end
if ~isempty(SD_nomicro_flat), stats_sd_nomicro = calc_stats(SD_nomicro_flat); end
if ~isempty(SD_micro_flat), stats_sd_micro = calc_stats(SD_micro_flat); end
if ~isempty(SB_nomicro_flat), stats_sb_nomicro = calc_stats(SB_nomicro_flat); end
if ~isempty(SB_micro_flat), stats_sb_micro = calc_stats(SB_micro_flat); end

%% ====================== 9. 图1：时间平稳区间CDF对比 ======================
disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 绘制时间平稳区间CDF图'));
color_nomicro = 'b-'; color_micro = 'r--'; linewidth = 1.5;

figure('Name','时间平稳区间CDF','Position',[100,100,800,600],'Visible','on');
hold on; grid on;  x_max = 0;

if ~isempty(SI_nomicro_flat)
    [x, c] = mf.calc_cdf(SI_nomicro_flat*1e3, 100); % 转换为ms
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
%title('Time Domain Stationary Interval');
set(findobj(gcf,'Type','axes'), 'FontName','Times New Roman', 'FontSize',14);
set(findobj(gcf,'Type','text'), 'FontName','Times New Roman', 'FontSize',14);
set(findobj(gcf,'Type','legend'), 'FontName','Times New Roman', 'FontSize',14);

%% ====================== 10. 图2：空间平稳距离CDF对比 ======================
disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 绘制空间平稳距离CDF图'));

figure('Name','空间平稳距离CDF','Position',[1000,100,800,600],'Visible','on');
hold on; grid on;  x_max = 0;

if ~isempty(SD_nomicro_flat)
    [x, c] = mf.calc_cdf(SD_nomicro_flat*100, 100); % 转换为cm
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
%title('Space Domain Stationary Distance');
set(findobj(gcf,'Type','axes'), 'FontName','Times New Roman', 'FontSize',14);
set(findobj(gcf,'Type','text'), 'FontName','Times New Roman', 'FontSize',14);
set(findobj(gcf,'Type','legend'), 'FontName','Times New Roman', 'FontSize',14);

%% ====================== 11. 图3：频率平稳带宽CDF对比 ======================
disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 绘制频率平稳带宽CDF图'));

figure('Name','频率平稳带宽CDF','Position',[100,800,800,600],'Visible','on');
hold on; grid on;  x_max = 0;

if ~isempty(SB_nomicro_flat)
    [x, c] = mf.calc_cdf(SB_nomicro_flat/1e6, 100); % 转换为MHz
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
%title('Frequency Domain Stationary Bandwidth');
set(findobj(gcf,'Type','axes'), 'FontName','Times New Roman', 'FontSize',14);
set(findobj(gcf,'Type','text'), 'FontName','Times New Roman', 'FontSize',14);
set(findobj(gcf,'Type','legend'), 'FontName','Times New Roman', 'FontSize',14);

%% ====================== 图4 全带宽120MHz FCF对比（无回升终极版） ======================
disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 绘制全带宽频率相关函数FCF对比图'));

figure('Name','全带宽频率相关函数FCF对比','Position',[1000,800,800,600],'Visible','on');
hold on; grid on; 

% 两个都是列向量，直接绘制单条平滑曲线
if valid_loop_fcf_nomicro > 0
    plot(deltaF_full, fcf_nomicro_avg, color_nomicro, 'linewidth', linewidth, 'DisplayName', 'No micro');
end
if valid_loop_fcf_micro > 0
    plot(deltaF_full, fcf_micro_avg, color_micro, 'linewidth', linewidth, 'DisplayName', 'With micro');
end

legend('Location','best');
xlabel('Frequency interval (MHz)');
ylabel('Normalized FCF');
%title('Frequency Correlation Function (FCF) - Full Bandwidth 120MHz');
xlim([0 max(deltaF_full)]);
ylim([0.4 1]); % 确保所有数值完全显示
set(findobj(gcf,'Type','axes'), 'FontName','Times New Roman', 'FontSize',14);
set(findobj(gcf,'Type','text'), 'FontName','Times New Roman', 'FontSize',14);
set(findobj(gcf,'Type','legend'), 'FontName','Times New Roman', 'FontSize',14);

%% ====================== 命令行统计结果输出 ======================
disp(' ');
disp('====================== 三域平稳性统计结果 ======================');
disp('---------------------- 时间平稳区间 (ms) ----------------------');
if ~isempty(stats_si_nomicro)
    fprintf('无微多普勒：均值=%.2f，中位数=%.2f，10%%=%.2f，90%%=%.2f\n', stats_si_nomicro*1e3);
end
if ~isempty(stats_si_micro)
    fprintf('有微多普勒：均值=%.2f，中位数=%.2f，10%%=%.2f，90%%=%.2f\n', stats_si_micro*1e3);
end
disp('---------------------- 空间平稳距离 (cm) ----------------------');
if ~isempty(stats_sd_nomicro)
    fprintf('无微多普勒：均值=%.2f，中位数=%.2f，10%%=%.2f，90%%=%.2f\n', stats_sd_nomicro*100);
end
if ~isempty(SD_micro_flat)
    fprintf('有微多普勒：均值=%.2f，中位数=%.2f，10%%=%.2f，90%%=%.2f\n', stats_sd_micro*100);
end
disp('---------------------- 频率平稳带宽 (MHz) ----------------------');
if ~isempty(stats_sb_nomicro)
    fprintf('无微多普勒：均值=%.2f，中位数=%.2f，10%%=%.2f，90%%=%.2f\n', stats_sb_nomicro/1e6);
end
if ~isempty(SB_micro_flat)
    fprintf('有微多普勒：均值=%.2f，中位数=%.2f，10%%=%.2f，90%%=%.2f\n', stats_sb_micro/1e6);
end

% ========== FCF量化结果输出 ==========
disp('---------------------- FCF统计结果 ----------------------');
if valid_loop_fcf_nomicro > 0
    fprintf('无微多普勒：FCF(60MHz)=%.4f，FCF(120MHz)=%.4f\n', fcf_nomicro_avg(150), fcf_nomicro_avg(end));
end
if valid_loop_fcf_micro > 0
    fprintf('有微多普勒：FCF(60MHz)=%.4f，FCF(120MHz)=%.4f\n', fcf_micro_avg(150), fcf_micro_avg(end));
end
disp('=============================================================');
disp(' ');
disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' 三域平稳性 + 全带宽FCF对比完成'));