clear; clc; close all;

%% ====================== 1. 仿真参数与信道初始化 ======================
sps = simulation_parameters; 
sps.carrier_frequency = 2.6e9; 
sps.setScenario('sub-6 GHz_UAV-UMa_NLoS'); 

cm = channel_model(sps);   

% 天线配置
cm.tx_array = antenna_array('linear',16,sps.carrier_frequency(1),0.5,[],[],60,0,45);
cm.rx_array = antenna_array('linear',2,sps.carrier_frequency(1),0.5,[],[],30,0,30);

% 轨迹与无人机配置
[pos_est, vx_est] = droneLocalize3D();
move_time = 1;
samp_rate = 100;
tx_ini_position = [5 5 4]; 
rx_ini_position = pos_est; 
tx_speed = 0;
rx_speed = vx_est;
cm.tx_track = track('static', move_time, tx_speed, 0, tx_ini_position, [-1 1 0], samp_rate);
cm.rx_track = track('linear', move_time, rx_speed, vx_est, rx_ini_position, pos_est, samp_rate);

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

cm.clusters.num_clusters = 10; 
cm.clusters.num_rays_each_cluster = 15;
cm.sim_params.scen_para.no_snaps_update = 100;

%% ====================== 2. 基础参数与预分配 ======================
freq_sample = 300;
B = 120e6;
deltaT = cm.rx_track.time_scale;
fDmax = (rx_speed + cm.tx_track.move_speed(1))/cm.sim_params.wavelength(1);
fD = -fDmax:(2*fDmax/100):fDmax;
i_txAntenna = 1; 
i_rxAntenna1 = 1; % 第一个接收天线
i_rxAntenna2 = 2; % 第二个接收天线（用于互相关）
i_carrier = 1;
loop = 200; 
no_loop_eff = loop;

% --- DOA/DOD 扫描设置 ---
scan_angles = -90:1:90; % 扫描范围：-90° 到 90°
num_scan_angles = length(scan_angles);

% 预分配数组
% --- 自相关函数 (ACF) ---
acf11 = zeros(length(deltaT), 1); % 天线1-1的时域自相关
acf12 = zeros(length(deltaT), 1); % 天线1-2的时域自相关
doppler_spread = zeros(1, loop);
signal11 = zeros(loop, length(deltaT));
signal12 = zeros(loop, length(deltaT));
pdp_avg = zeros(freq_sample, 1); 
facf11_avg = zeros(freq_sample, 1); % 天线1-1的频域自相关
facf12_avg = zeros(freq_sample, 1); % 天线1-2的频域自相关
sacf_tx = zeros(cm.tx_array.no_elements, cm.tx_array.no_elements); 
sacf_rx = zeros(cm.rx_array.no_elements, cm.rx_array.no_elements);
asd_all = zeros(1, loop); 
asa_all = zeros(1, loop); 
ds_all = zeros(1, loop);  
pas_tx_total = zeros(num_scan_angles, 1); 
pas_rx_total = zeros(num_scan_angles, 1);

% --- 新增：互相关函数 (CCF) ---
tccf11_12 = zeros(length(deltaT), 1); % 时域互相关：天线1-1 vs 天线1-2
fccf11_12 = zeros(freq_sample, 1); % 频域互相关：天线1-1 vs 天线1-2

%% ====================== 3. 蒙特卡洛循环 ======================
for i_loop = 1: loop
    % ---------- 3.0 生成信道 ----------
    [h_CIR, H_CTF] = test_get_cir(cm, freq_sample, B);
    
    % ---------- 3.1 时域分析 (自相关+互相关) ----------
    % 提取两个接收天线的时域信道
    h_time11 = squeeze(H_CTF(i_txAntenna, i_rxAntenna1, 1: length(deltaT), i_carrier)); 
    h_time12 = squeeze(H_CTF(i_txAntenna, i_rxAntenna2, 1: length(deltaT), i_carrier));
    h_time11 = h_time11(:);
    h_time12 = h_time12(:);
    
    % 自相关函数
    acf11_sim = h_time11(1)' * h_time11.' / abs(h_time11(1)) ./ abs(h_time11.');
    acf12_sim = h_time12(1)' * h_time12.' / abs(h_time12(1)) ./ abs(h_time12.');
    
    % 时域互相关函数 (TCCF)
    tccf_sim = h_time11(1)' * h_time12.' / abs(h_time11(1)) ./ abs(h_time12.');
    
    if ~any(isnan(acf11_sim)) && ~any(isnan(tccf_sim))
        acf11 = acf11 + acf11_sim.';
        acf12 = acf12 + acf12_sim.';
        tccf11_12 = tccf11_12 + tccf_sim.';
    else
        no_loop_eff = no_loop_eff - 1;
    end
    
    signal11(i_loop,:) = abs(h_time11);
    signal12(i_loop,:) = abs(h_time12);
    
    % ---------- 3.2 多普勒域分析 ----------
    [doppler, doppler_PSD] = cp.get_DopplerPSD(deltaT, acf11_sim.', linspace(-fDmax, fDmax, length(deltaT)));
    [ dopplers, ~ ] = mf.calc_ds( doppler, doppler_PSD);
    doppler_spread(i_loop) = dopplers;
    
    % ---------- 3.3 时延域分析 ----------
    h_cir_4d = h_CIR;
    h_cir_snap = squeeze(h_cir_4d(i_txAntenna, i_rxAntenna1, :, :));
    if size(h_cir_snap, 1) ~= freq_sample && size(h_cir_snap, 2) == freq_sample
        h_cir_snap = h_cir_snap.';
    end
    pdp_curr = mean(abs(h_cir_snap).^2, 2); 
    if length(pdp_curr) == length(pdp_avg)
        pdp_avg = pdp_avg + pdp_curr;
    end
    
    % ---------- 3.4 频域分析 (自相关+互相关) ----------
    h_ctf_4d = H_CTF;
    h_ctf_snap11 = squeeze(h_ctf_4d(i_txAntenna, i_rxAntenna1, :, :));
    h_ctf_snap12 = squeeze(h_ctf_4d(i_txAntenna, i_rxAntenna2, :, :));
    
    if size(h_ctf_snap11, 1) ~= freq_sample && size(h_ctf_snap11, 2) == freq_sample
        h_ctf_snap11 = h_ctf_snap11.';
        h_ctf_snap12 = h_ctf_snap12.';
    end
    
    if size(h_ctf_snap11, 2) >= 1
        h_ctf_single11 = h_ctf_snap11(:, 1); 
        h_ctf_single12 = h_ctf_snap12(:, 1);
        
        % 频域自相关
        facf11_curr = xcorr(h_ctf_single11, 'coeff');
        facf11_curr = facf11_curr(length(h_ctf_single11):end);
        
        % 频域互相关函数 (FCCF)
        fccf_curr = xcorr(h_ctf_single11, h_ctf_single12, 'coeff');
        fccf_curr = fccf_curr(length(h_ctf_single11):end);
        
        if length(facf11_curr) == length(facf11_avg)
            facf11_avg = facf11_avg + facf11_curr;
            fccf11_12 = fccf11_12 + fccf_curr;
        end
    end
    
    % ---------- 3.5 空域分析 (自相关+互相关) ----------
    % 发射端SACF (包含所有互相关元素)
    h_tx = squeeze(H_CTF(:, i_rxAntenna1, 1, i_carrier)); 
    h_tx = h_tx(:); 
    norm_tx = h_tx' * h_tx;
    if norm_tx > 1e-10
        sacf_tx_curr = (h_tx * h_tx') / norm_tx; 
        sacf_tx = sacf_tx + sacf_tx_curr;
    end
    
    % 接收端SACF (包含SCCF：天线1 vs 天线2)
    h_rx = squeeze(H_CTF(i_txAntenna, :, 1, i_carrier)); 
    h_rx = h_rx(:); 
    norm_rx = h_rx' * h_rx;
    if norm_rx > 1e-10
        sacf_rx_curr = (h_rx * h_rx') / norm_rx;
        sacf_rx = sacf_rx + sacf_rx_curr;
    end
    
    % ---------- 3.6 大尺度参数 (ASD/ASA/DS) ----------
    lsp_mat = cm.lsp_vals;
    valid_rows = find(lsp_mat(:, 1) ~= 0 | lsp_mat(:, 2) ~= 0);
    if ~isempty(valid_rows)
        valid_lsp = lsp_mat(valid_rows, :);
        log10_ds_vals = valid_lsp(valid_lsp(:, 1) ~= 0, 1);
        if ~isempty(log10_ds_vals), ds_all(i_loop) = mean(10.^log10_ds_vals); end
        asd_vals = valid_lsp(valid_lsp(:, 2) ~= 0, 2);
        if ~isempty(asd_vals), asd_all(i_loop) = mean(asd_vals); end
        asa_vals = valid_lsp(valid_lsp(:, 3) ~= 0, 3);
        if ~isempty(asa_vals)
            asa_all(i_loop) = mean(asa_vals);
        else
            asa_all(i_loop) = asd_all(i_loop);
        end
    end
    
    % ---------- 3.7 DOA/DOD 波束扫描 ----------
    H_snap = squeeze(mean(H_CTF(:, :, :, 1), 3)); % [Tx, Rx]
    wl = cm.sim_params.wavelength(1);
    
    % 1. DOD 扫描
    pos_tx = cm.tx_array.element_position_gcs; % [3 x N_tx]
    N_tx = size(pos_tx, 2);
    pas_tx_curr = zeros(num_scan_angles, 1);
    for a_idx = 1:num_scan_angles
        theta = scan_angles(a_idx);
        theta_rad = deg2rad(theta);
        k_vec = [sin(theta_rad); 0; cos(theta_rad)]; % 假设在 X-Z 平面扫描
        a_tx = zeros(N_tx, 1);
        for n = 1:N_tx
            phase = 2 * pi / wl * (k_vec.' * pos_tx(:, n));
            a_tx(n) = exp(1j * phase);
        end
        power = 0;
        for rx_idx = 1:cm.rx_array.no_elements
            h = H_snap(:, rx_idx);
            power = power + abs(a_tx' * h)^2;
        end
        pas_tx_curr(a_idx) = power / cm.rx_array.no_elements;
    end
    pas_tx_total = pas_tx_total + pas_tx_curr;
    
    % 2. DOA 扫描
    pos_rx = cm.rx_array.element_position_gcs; % [3 x N_rx]
    N_rx = size(pos_rx, 2);
    pas_rx_curr = zeros(num_scan_angles, 1);
    for a_idx = 1:num_scan_angles
        theta = scan_angles(a_idx);
        theta_rad = deg2rad(theta);
        k_vec = [sin(theta_rad); 0; cos(theta_rad)];
        a_rx = zeros(N_rx, 1);
        for n = 1:N_rx
            phase = 2 * pi / wl * (k_vec.' * pos_rx(:, n));
            a_rx(n) = exp(1j * phase);
        end
        power = 0;
        for tx_idx = 1:cm.tx_array.no_elements
            h = H_snap(tx_idx, :).';
            power = power + abs(a_rx' * h)^2;
        end
        pas_rx_curr(a_idx) = power / cm.tx_array.no_elements;
    end
    pas_rx_total = pas_rx_total + pas_rx_curr;
    
    if mod(i_loop, 10) == 0
        disp(strcat(datestr(now,'yyyy-mm-dd HH:MM:ss'), ' loop = [', num2str(loop), '] - 第[', num2str(i_loop), ']次'));
    end
end

%% ====================== 4. 统计平均与结果可视化 ======================
% 归一化平均结果
acf11 = acf11 ./ max(1, no_loop_eff);
acf12 = acf12 ./ max(1, no_loop_eff);
tccf11_12 = tccf11_12 ./ max(1, no_loop_eff);
pdp_avg = pdp_avg / loop;
facf11_avg = facf11_avg / loop;
fccf11_12 = fccf11_12 / loop;
sacf_tx = sacf_tx / loop;
sacf_rx = sacf_rx / loop;

% ---------- 4.1 时域分析 (自相关+互相关) ----------
figure('Name','1. 时域分析 (ACF+CCF)');
subplot(2,1,1);
plot(deltaT, abs(acf11)/max(abs(acf11)),'b-','linewidth', 1.5, 'DisplayName','ACF (Tx1-Rx1)'); hold on;
plot(deltaT, abs(tccf11_12)/max(abs(acf11)),'r--','linewidth', 1.5, 'DisplayName','CCF (Tx1-Rx1 vs Tx1-Rx2)');
grid on; legend;
title('时域自相关 vs 时域互相关');
xlabel('时间差 (s)'); ylabel('归一化相关');

subplot(2,1,2);
num_thresholds = 500;
max_signal = max([signal11(:); signal12(:)]);
threshold = linspace(0, max_signal, num_thresholds);
LCR_time11 = zeros(loop, num_thresholds);
LCR_time12 = zeros(loop, num_thresholds);
for i_loop=1:loop
    sample = length(deltaT)-1;
    T = max(deltaT);
    for thre_index = 1:length(threshold)
        thre = threshold(thre_index);
        crossings11 = sum((signal11(i_loop,1:sample-1) > thre) & (signal11(i_loop,2:sample) <= thre));
        crossings12 = sum((signal12(i_loop,1:sample-1) > thre) & (signal12(i_loop,2:sample) <= thre));
        LCR_time11(i_loop,thre_index) = crossings11 / T;
        LCR_time12(i_loop,thre_index) = crossings12 / T;
    end
end
avg_LCR_time11 = mean(LCR_time11, 1);
avg_LCR_time12 = mean(LCR_time12, 1);
plot(threshold, avg_LCR_time11,'b-','linewidth',1.5, 'DisplayName','Rx1'); hold on;
plot(threshold, avg_LCR_time12,'r--','linewidth',1.5, 'DisplayName','Rx2');
grid on; legend;
title('两个接收天线的电平通过率 (LCR)');
xlabel('归一化幅度'); ylabel('LCR (1/s)');

% ---------- 4.2 多普勒域结果 ----------
figure('Name','2. 多普勒域分析');
subplot(2,1,1);
[fD2, PSDsim] = cp.get_DopplerPSD(deltaT, acf11, fD);
plot(fD2/1000, 10*log10(PSDsim), 'b', 'LineWidth', 1.5);
grid on;
xlabel('多普勒频率 (kHz)'); ylabel('PSD (dB)');
title('多普勒功率谱 (DPS)');
subplot(2,1,2);
[x_doppler_spread,c_doppler_spread] = mf.calc_cdf(doppler_spread, 100);
plot(x_doppler_spread,c_doppler_spread, 'Linewidth',1.5); grid on;
title('多普勒扩展 CDF');
xlabel('多普勒扩展 (Hz)'); ylabel('CDF');

% ---------- 4.3 时延域结果 ----------
figure('Name','3. 时延域分析');
tau_axis = (0:freq_sample-1)/B*1e9;
subplot(2,1,1);
plot(tau_axis, 10*log10(pdp_avg/max(pdp_avg)), 'LineWidth', 1.5); grid on;
title('功率延迟谱 (PDP)');
xlabel('时延 (ns)'); ylabel('归一化功率 (dB)');
subplot(2,1,2);
valid_ds = ds_all(ds_all ~= 0);
if ~isempty(valid_ds)
    histogram(valid_ds*1e9, 20, 'Normalization', 'pdf'); grid on;
    title(['时延扩展分布 (均值: ', num2str(mean(valid_ds)*1e9, '%.1f'), ' ns)']);
    xlabel('时延扩展 (ns)'); ylabel('PDF');
end

% ---------- 4.4 频域分析 (自相关+互相关) ----------
figure('Name','4. 频域分析 (ACF+CCF)');
freq_axis = (0:freq_sample-1)/freq_sample*B/1e6;
subplot(2,1,1);
plot(freq_axis, abs(facf11_avg), 'b-','LineWidth', 1.5, 'DisplayName','FACF (Tx1-Rx1)'); hold on;
plot(freq_axis, abs(fccf11_12), 'r--','LineWidth', 1.5, 'DisplayName','FCCF (Tx1-Rx1 vs Tx1-Rx2)');
yline(0.5, 'k--', '0.5 相关系数'); grid on; legend;
title('频域自相关 vs 频域互相关');
xlabel('频率间隔 (MHz)'); ylabel('归一化相关');

subplot(2,1,2);
coherence_bw = freq_axis(find(abs(facf11_avg) < 0.5, 1));
if isempty(coherence_bw), coherence_bw = max(freq_axis); end
histogram(doppler_spread*1e6, 20, 'Normalization', 'pdf'); grid on;
title(['相干带宽分布 (0.5准则: ', num2str(coherence_bw, '%.1f'), ' MHz)']);
xlabel('相干带宽 (MHz)'); ylabel('PDF');

% ---------- 4.5 空域分析 (自相关+互相关) ----------
figure('Name','5. 空域分析 (SACF+SCCF)');
subplot(2,2,1);
imagesc(abs(sacf_tx)); colorbar;
title('发射端空域相关矩阵 (Tx SACF)');
xlabel('Tx阵元索引'); ylabel('Tx阵元索引'); axis square;

subplot(2,2,2);
plot(0:cm.tx_array.no_elements-1, abs(sacf_tx(1,:)), 'o-', 'LineWidth', 1.5); grid on;
title('Tx阵元1与其他阵元的互相关');
xlabel('Tx阵元间距'); ylabel('归一化相关');

subplot(2,2,3);
imagesc(abs(sacf_rx)); colorbar;
title('接收端空域相关矩阵 (Rx SACF)');
xlabel('Rx阵元索引'); ylabel('Rx阵元索引'); axis square;

subplot(2,2,4);
bar([0, 1], [abs(sacf_rx(1,1)), abs(sacf_rx(1,2))], 'FaceColor', [0.2 0.6 0.8]);
grid on;
title('接收端自相关 vs 互相关');
xticks([0, 1]);
xticklabels({'自相关 (Rx1-Rx1)', '互相关 (Rx1-Rx2)'});
ylabel('归一化相关');
ylim([0, 1.1]);

% ---------- 4.6 大尺度参数 (ASD/ASA) ----------
figure('Name','6. 大尺度参数统计');
valid_asd = asd_all(asd_all ~= 0);
valid_asa = asa_all(asa_all ~= 0);
if isempty(valid_asa), valid_asa = valid_asd; end
subplot(2,2,1);
if ~isempty(valid_asd)
    histogram(valid_asd, 15, 'Normalization', 'pdf', 'FaceColor', [0.2 0.6 0.8]);
    title(['ASD 分布 (均值: ', num2str(mean(valid_asd), '%.1f'), '°)']);
    xlabel('ASD (°)'); ylabel('PDF'); grid on;
end
subplot(2,2,2);
if ~isempty(valid_asa)
    histogram(valid_asa, 15, 'Normalization', 'pdf', 'FaceColor', [0.8 0.4 0.4]);
    title(['ASA 分布 (均值: ', num2str(mean(valid_asa), '%.1f'), '°)']);
    xlabel('ASA (°)'); ylabel('PDF'); grid on;
end
subplot(2,2,3:4);
if ~isempty(valid_asd)
    [x_a, cdf_a] = sort(valid_asd);
    plot(x_a, (1:length(x_a))/length(x_a), 'b-', 'LineWidth', 2, 'DisplayName', 'ASD'); hold on;
end
if ~isempty(valid_asa)
    [x_a2, cdf_a2] = sort(valid_asa);
    plot(x_a2, (1:length(x_a2))/length(x_a2), 'r--', 'LineWidth', 2, 'DisplayName', 'ASA');
end
grid on; legend;
xlabel('角度扩展 (°)'); ylabel('CDF');
title('角度扩展 CDF');

% ---------- 4.7 DOA/DOD 功率角度谱 ----------
figure('Name','7. DOA/DOD 估计结果');
pas_tx_total = pas_tx_total / max(pas_tx_total);
pas_rx_total = pas_rx_total / max(pas_rx_total);
subplot(2,1,1);
plot(scan_angles, 10*log10(pas_tx_total + 1e-3), 'b-', 'LineWidth', 1.5);
grid on;
xlabel('离开角 DOD (°)'); ylabel('归一化功率 (dB)');
[~, idx_dod] = max(pas_tx_total);
title(['发射端 DOD 谱 (峰值方向: ', num2str(scan_angles(idx_dod)), '°)']);
xlim([-90 90]);
subplot(2,1,2);
plot(scan_angles, 10*log10(pas_rx_total + 1e-3), 'r-', 'LineWidth', 1.5);
grid on;
xlabel('到达角 DOA (°)'); ylabel('归一化功率 (dB)');
[~, idx_doa] = max(pas_rx_total);
title(['接收端 DOA 谱 (峰值方向: ', num2str(scan_angles(idx_doa)), '°)']);
xlim([-90 90]);

% 打印最终结果
disp(' ');
disp('================================== 六域 + 互相关 + DOA/DOD 分析最终结果 ==================================');
if ~isempty(valid_asd), fprintf('平均发射端角度扩展 (ASD): %.2f°\n', mean(valid_asd)); end
if ~isempty(valid_asa), fprintf('平均接收端角度扩展 (ASA): %.2f°\n', mean(valid_asa)); end
if ~isempty(valid_ds),  fprintf('平均时延扩展 (DS):         %.2f ns\n', mean(valid_ds)*1e9); end
fprintf('接收端天线互相关系数:      %.4f\n', abs(sacf_rx(1,2)));
fprintf('估计的 DOD 峰值方向:        %.1f°\n', scan_angles(idx_dod));
fprintf('估计的 DOA 峰值方向:        %.1f°\n', scan_angles(idx_doa));
disp('==========================================================================================================');