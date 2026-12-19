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
[pos_est, vr_est] = droneLocalize3D();


move_time = 1;
samp_rate = 100;
tx_ini_position = [5 5 4]; 
rx_ini_position = pos_est; 
tx_speed = 0;
rx_speed = vr_est;
cm.tx_track = track('static', move_time, tx_speed, 0, tx_ini_position, [-1 1 0], samp_rate);
cm.rx_track = track('linear', move_time, rx_speed, vr_est, rx_ini_position, pos_est, samp_rate);

% 设置无人机参数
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
    'vel', vr_est,...              % 【修复 2/4】直接用向量
    'pos', pos_est,...
    'vibration_amp', 0.05,...
    'vibration_freq', 50);

cm.clusters.num_clusters = 10; 
cm.clusters.num_rays_each_cluster = 15;
cm.sim_params.scen_para.no_snaps_update = 100;

% --- 【新增】准备两个信道对象 ---
cm_list = {cm, cm}; % 1: 有微多普勒, 2: 无微多普勒
cm_list{2}.drone_tx = struct(); % 清空第2个的无人机参数
cm_list{2}.drone_rx = struct();
mode_names = {'含微多普勒', '不含微多普勒'};
colors = {'b-', 'r--'};
colors_fill = {[0.2 0.6 0.8], [0.8 0.4 0.4]};

%% ====================== 2. 基础参数与预分配 ======================
freq_sample = 300;
B = 120e6;
deltaT = cm.rx_track.time_scale;
c = 3e8;
lambda = c / sps.carrier_frequency(1);
fDmax = (norm(vr_est) + norm(tx_speed)) / lambda;
fD = linspace(-fDmax*1.5, fDmax*1.5, 2048); % 高分辨率

i_txAntenna = 1; 
i_rxAntenna1 = 1; 
i_rxAntenna2 = 2; 
i_carrier = 1;
loop = 200; 

% --- DOA/DOD 扫描设置 ---
scan_angles = -90:1:90; 
num_scan_angles = length(scan_angles);

% --- 【修改】用 Cell 数组存储两套结果 ---
for sim_mode = 1:2
    results{sim_mode}.acf11 = zeros(length(deltaT), 1);
    results{sim_mode}.acf12 = zeros(length(deltaT), 1);
    results{sim_mode}.tccf11_12 = zeros(length(deltaT), 1);
    results{sim_mode}.doppler_spread = zeros(1, loop);
    results{sim_mode}.signal11 = zeros(loop, length(deltaT));
    results{sim_mode}.signal12 = zeros(loop, length(deltaT));
    results{sim_mode}.pdp_avg = zeros(freq_sample, 1);
    results{sim_mode}.facf11_avg = zeros(freq_sample, 1);
    results{sim_mode}.fccf11_12 = zeros(freq_sample, 1);
    results{sim_mode}.sacf_tx = zeros(cm.tx_array.no_elements, cm.tx_array.no_elements);
    results{sim_mode}.sacf_rx = zeros(cm.rx_array.no_elements, cm.rx_array.no_elements);
    results{sim_mode}.asd_all = zeros(1, loop);
    results{sim_mode}.asa_all = zeros(1, loop);
    results{sim_mode}.ds_all = zeros(1, loop);
    results{sim_mode}.pas_tx_total = zeros(num_scan_angles, 1);
    results{sim_mode}.pas_rx_total = zeros(num_scan_angles, 1);
    results{sim_mode}.no_loop_eff = loop;
end

%% ====================== 3. 【核心修改】双模式蒙特卡洛循环 ======================
for sim_mode = 1:2
    curr_cm = cm_list{sim_mode};
    disp(['>>> 正在仿真模式: ', mode_names{sim_mode}]);
    
    for i_loop = 1: loop
        % ---------- 3.0 生成信道 ----------
        [h_CIR, H_CTF] = test_get_cir(curr_cm, freq_sample, B);
        
        % ---------- 3.1 时域分析 ----------
        h_time11 = squeeze(H_CTF(i_txAntenna, i_rxAntenna1, 1: length(deltaT), i_carrier)); 
        h_time12 = squeeze(H_CTF(i_txAntenna, i_rxAntenna2, 1: length(deltaT), i_carrier));
        h_time11 = h_time11(:);
        h_time12 = h_time12(:);
        
        acf11_sim = h_time11(1)' * h_time11.' / abs(h_time11(1)) ./ abs(h_time11.');
        acf12_sim = h_time12(1)' * h_time12.' / abs(h_time12(1)) ./ abs(h_time12.');
        tccf_sim = h_time11(1)' * h_time12.' / abs(h_time11(1)) ./ abs(h_time12.');
        
        if ~any(isnan(acf11_sim)) && ~any(isnan(tccf_sim))
            results{sim_mode}.acf11 = results{sim_mode}.acf11 + acf11_sim.';
            results{sim_mode}.acf12 = results{sim_mode}.acf12 + acf12_sim.';
            results{sim_mode}.tccf11_12 = results{sim_mode}.tccf11_12 + tccf_sim.';
        else
            results{sim_mode}.no_loop_eff = results{sim_mode}.no_loop_eff - 1;
        end
        
        results{sim_mode}.signal11(i_loop,:) = abs(h_time11);
        results{sim_mode}.signal12(i_loop,:) = abs(h_time12);
        
        % ---------- 3.2 多普勒域分析 ----------
        [doppler, doppler_PSD] = cp.get_DopplerPSD(deltaT, acf11_sim.', linspace(-fDmax, fDmax, length(deltaT)));
        [ dopplers, ~ ] = mf.calc_ds( doppler, doppler_PSD);
        results{sim_mode}.doppler_spread(i_loop) = dopplers;
        
        % ---------- 3.3 时延域分析 ----------
        h_cir_snap = squeeze(h_CIR(i_txAntenna, i_rxAntenna1, :, :));
        if size(h_cir_snap, 1) ~= freq_sample && size(h_cir_snap, 2) == freq_sample
            h_cir_snap = h_cir_snap.';
        end
        pdp_curr = mean(abs(h_cir_snap).^2, 2); 
        if length(pdp_curr) == length(results{sim_mode}.pdp_avg)
            results{sim_mode}.pdp_avg = results{sim_mode}.pdp_avg + pdp_curr;
        end
        
        % ---------- 3.4 频域分析 ----------
        h_ctf_snap11 = squeeze(H_CTF(i_txAntenna, i_rxAntenna1, :, :));
        h_ctf_snap12 = squeeze(H_CTF(i_txAntenna, i_rxAntenna2, :, :));
        
        if size(h_ctf_snap11, 1) ~= freq_sample && size(h_ctf_snap11, 2) == freq_sample
            h_ctf_snap11 = h_ctf_snap11.';
            h_ctf_snap12 = h_ctf_snap12.';
        end
        
        if size(h_ctf_snap11, 2) >= 1
            h_ctf_single11 = h_ctf_snap11(:, 1); 
            h_ctf_single12 = h_ctf_snap12(:, 1);
            
            facf11_curr = xcorr(h_ctf_single11, 'coeff');
            facf11_curr = facf11_curr(length(h_ctf_single11):end);
            fccf_curr = xcorr(h_ctf_single11, h_ctf_single12, 'coeff');
            fccf_curr = fccf_curr(length(h_ctf_single11):end);
            
            if length(facf11_curr) == length(results{sim_mode}.facf11_avg)
                results{sim_mode}.facf11_avg = results{sim_mode}.facf11_avg + facf11_curr;
                results{sim_mode}.fccf11_12 = results{sim_mode}.fccf11_12 + fccf_curr;
            end
        end
        
        % ---------- 3.5 空域分析 ----------
        h_tx = squeeze(H_CTF(:, i_rxAntenna1, 1, i_carrier)); 
        h_tx = h_tx(:); 
        norm_tx = h_tx' * h_tx;
        if norm_tx > 1e-10
            sacf_tx_curr = (h_tx * h_tx') / norm_tx; 
            results{sim_mode}.sacf_tx = results{sim_mode}.sacf_tx + sacf_tx_curr;
        end
        
        h_rx = squeeze(H_CTF(i_txAntenna, :, 1, i_carrier)); 
        h_rx = h_rx(:); 
        norm_rx = h_rx' * h_rx;
        if norm_rx > 1e-10
            sacf_rx_curr = (h_rx * h_rx') / norm_rx;
            results{sim_mode}.sacf_rx = results{sim_mode}.sacf_rx + sacf_rx_curr;
        end
        
        % ---------- 3.6 大尺度参数 ----------
        lsp_mat = curr_cm.lsp_vals;
        valid_rows = find(lsp_mat(:, 1) ~= 0 | lsp_mat(:, 2) ~= 0);
        if ~isempty(valid_rows)
            valid_lsp = lsp_mat(valid_rows, :);
            log10_ds_vals = valid_lsp(valid_lsp(:, 1) ~= 0, 1);
            if ~isempty(log10_ds_vals), results{sim_mode}.ds_all(i_loop) = mean(10.^log10_ds_vals); end
            asd_vals = valid_lsp(valid_lsp(:, 2) ~= 0, 2);
            if ~isempty(asd_vals), results{sim_mode}.asd_all(i_loop) = mean(asd_vals); end
            asa_vals = valid_lsp(valid_lsp(:, 3) ~= 0, 3);
            if ~isempty(asa_vals)
                results{sim_mode}.asa_all(i_loop) = mean(asa_vals);
            else
                results{sim_mode}.asa_all(i_loop) = results{sim_mode}.asd_all(i_loop);
            end
        end
        
        % ---------- 3.7 DOA/DOD 波束扫描 ----------
        H_snap = squeeze(mean(H_CTF(:, :, :, 1), 3));
        wl = curr_cm.sim_params.wavelength(1);
        
        % DOD
        pos_tx = curr_cm.tx_array.element_position_gcs;
        N_tx = size(pos_tx, 2);
        pas_tx_curr = zeros(num_scan_angles, 1);
        for a_idx = 1:num_scan_angles
            theta = scan_angles(a_idx);
            theta_rad = deg2rad(theta);
            k_vec = [sin(theta_rad); 0; cos(theta_rad)];
            a_tx = zeros(N_tx, 1);
            for n = 1:N_tx
                phase = 2 * pi / wl * (k_vec.' * pos_tx(:, n));
                a_tx(n) = exp(1j * phase);
            end
            power = 0;
            for rx_idx = 1:curr_cm.rx_array.no_elements
                h = H_snap(:, rx_idx);
                power = power + abs(a_tx' * h)^2;
            end
            pas_tx_curr(a_idx) = power / curr_cm.rx_array.no_elements;
        end
        results{sim_mode}.pas_tx_total = results{sim_mode}.pas_tx_total + pas_tx_curr;
        
        % DOA
        pos_rx = curr_cm.rx_array.element_position_gcs;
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
            for tx_idx = 1:curr_cm.tx_array.no_elements
                h = H_snap(tx_idx, :).';
                power = power + abs(a_rx' * h)^2;
            end
            pas_rx_curr(a_idx) = power / curr_cm.tx_array.no_elements;
        end
        results{sim_mode}.pas_rx_total = results{sim_mode}.pas_rx_total + pas_rx_curr;
        
        if mod(i_loop, 20) == 0
            disp(strcat(datestr(now,'HH:MM:ss'), ' 模式[', num2str(sim_mode), '/2] 循环: ', num2str(i_loop), '/', num2str(loop)));
        end
    end
end

%% ====================== 4. 【终极版】全维度对比可视化（全分开+SCCF） ======================
% 归一化
for sim_mode = 1:2
    results{sim_mode}.acf11 = results{sim_mode}.acf11 ./ max(1, results{sim_mode}.no_loop_eff);
    results{sim_mode}.acf12 = results{sim_mode}.acf12 ./ max(1, results{sim_mode}.no_loop_eff);
    results{sim_mode}.tccf11_12 = results{sim_mode}.tccf11_12 ./ max(1, results{sim_mode}.no_loop_eff);
    results{sim_mode}.pdp_avg = results{sim_mode}.pdp_avg / loop;
    results{sim_mode}.facf11_avg = results{sim_mode}.facf11_avg / loop;
    results{sim_mode}.fccf11_12 = results{sim_mode}.fccf11_12 / loop;
    results{sim_mode}.sacf_tx = results{sim_mode}.sacf_tx / loop;
    results{sim_mode}.sacf_rx = results{sim_mode}.sacf_rx / loop;
    results{sim_mode}.pas_tx_total = results{sim_mode}.pas_tx_total / max(results{sim_mode}.pas_tx_total);
    results{sim_mode}.pas_rx_total = results{sim_mode}.pas_rx_total / max(results{sim_mode}.pas_rx_total);
end

freq_axis = (0:freq_sample-1)/freq_sample*B/1e6;
tau_axis = (0:freq_sample-1)/B*1e9;

% =========================================================================
% 对比图 1：时域自相关函数 ACF（单独）
% =========================================================================
figure('Name','对比1：时域自相关 ACF','Color','w');
hold on; grid on;
for sim_mode = 1:2
    plot(deltaT, abs(results{sim_mode}.acf11)/max(abs(results{sim_mode}.acf11)), colors{sim_mode}, ...
         'linewidth',1.5,'DisplayName',mode_names{sim_mode});
end
title('时域自相关函数 ACF');
xlabel('时间 (s)'); ylabel('归一化相关'); legend;

% =========================================================================
% 对比图 2：时域互相关函数 CCF（单独）
% =========================================================================
figure('Name','对比2：时域互相关 CCF','Color','w');
hold on; grid on;
for sim_mode = 1:2
    plot(deltaT, abs(results{sim_mode}.tccf11_12)/max(abs(results{sim_mode}.tccf11_12)), colors{sim_mode}, ...
         'linewidth',1.5,'DisplayName',mode_names{sim_mode});
end
title('时域互相关函数 CCF (Rx1 ↔ Rx2)');
xlabel('时间 (s)'); ylabel('归一化相关'); legend;

% =========================================================================
% 对比图 3：电平通过率 LCR
% =========================================================================
figure('Name','对比3：电平通过率 LCR','Color','w');
hold on; grid on;
num_thresholds = 500;
max1 = max([results{1}.signal11(:); results{1}.signal12(:)]);
max2 = max([results{2}.signal11(:); results{2}.signal12(:)]);
max_signal = max(max1, max2);
threshold = linspace(0, max_signal, num_thresholds);

for sim_mode = 1:2
    sig11 = results{sim_mode}.signal11;
    L11 = zeros(loop, num_thresholds);
    T = max(deltaT); sample = length(deltaT)-1;
    for i=1:loop
        for j=1:length(threshold)
            th = threshold(j);
            L11(i,j) = sum((sig11(i,1:sample-1)>th) & (sig11(i,2:sample)<=th)) / T;
        end
    end
    plot(threshold, mean(L11,1), colors{sim_mode}, 'linewidth',1.5, 'DisplayName',mode_names{sim_mode});
end
title('电平通过率 LCR'); xlabel('幅度阈值'); ylabel('LCR (1/s)'); legend;

% =========================================================================
% 对比图 4：频域自相关 FACF（单独）
% =========================================================================
figure('Name','对比4：频域自相关 FACF','Color','w');
hold on; grid on;
for sim_mode = 1:2
    plot(freq_axis, abs(results{sim_mode}.facf11_avg), colors{sim_mode}, ...
         'LineWidth',1.5,'DisplayName',mode_names{sim_mode});
end
yline(0.5,'k--','LineWidth',1.2);
title('频域自相关 FACF'); xlabel('频率间隔 (MHz)'); ylabel('相关系数'); legend;

% =========================================================================
% 对比图 5：频域互相关 FCCF（单独）
% =========================================================================
figure('Name','对比5：频域互相关 FCCF','Color','w');
hold on; grid on;
for sim_mode = 1:2
    plot(freq_axis, abs(results{sim_mode}.fccf11_12), colors{sim_mode}, ...
         'LineWidth',1.5,'DisplayName',mode_names{sim_mode});
end
yline(0.5,'k--','LineWidth',1.2);
title('频域互相关 FCCF (Rx1 ↔ Rx2)'); xlabel('频率间隔 (MHz)'); ylabel('相关系数'); legend;

% =========================================================================
% 对比图 6：多普勒域 PSD + 扩展 CDF
% =========================================================================
figure('Name','对比6：多普勒域','Color','w');
subplot(2,1,1); hold on; grid on;
for sim_mode = 1:2
    [fDc, PSDc] = cp.get_DopplerPSD(deltaT, results{sim_mode}.acf11, fD);
    plot(fDc/1000, 10*log10(PSDc+eps), colors{sim_mode}, 'LineWidth',2, 'DisplayName',mode_names{sim_mode});
end
xlabel('多普勒 (kHz)'); ylabel('PSD (dB)'); title('多普勒功率谱'); legend;

subplot(2,1,2); hold on; grid on;
for sim_mode = 1:2
    [x,c] = mf.calc_cdf(results{sim_mode}.doppler_spread,100);
    plot(x,c, colors{sim_mode},'LineWidth',1.5,'DisplayName',mode_names{sim_mode});
end
xlabel('多普勒扩展 (Hz)'); ylabel('CDF'); title('多普勒扩展 CDF'); legend;

% =========================================================================
% 对比图 7：时延域 PDP + 时延扩展
% =========================================================================
figure('Name','对比7：时延域','Color','w');
subplot(2,1,1); hold on; grid on;
for sim_mode = 1:2
    plot(tau_axis, 10*log10(results{sim_mode}.pdp_avg/max(results{sim_mode}.pdp_avg)), ...
         colors{sim_mode},'LineWidth',1.5,'DisplayName',mode_names{sim_mode});
end
xlabel('时延 (ns)'); ylabel('功率 (dB)'); title('功率延迟谱 PDP'); legend;

subplot(2,1,2); hold on; grid on;
for sim_mode = 1:2
    vd = results{sim_mode}.ds_all; vd = vd(vd~=0);
    if ~isempty(vd)
        histogram(vd*1e9,15,'Normalization','pdf','FaceAlpha',0.5,'DisplayName',mode_names{sim_mode});
    end
end
xlabel('时延扩展 (ns)'); ylabel('PDF'); title('时延扩展分布'); legend;

% =========================================================================
% 对比图 8：空域 SCCF（Rx1 ↔ Rx2 互相关系数对比）
% =========================================================================
figure('Name','对比8：空域互相关 SCCF (Rx1-Rx2)','Color','w');
hold on; grid on;
sccf_values = [];
for sim_mode = 1:2
    val = abs(results{sim_mode}.sacf_rx(1,2));
    sccf_values = [sccf_values, val];
end
bar([1,2], sccf_values, 0.6, 'FaceColor', [0.3 0.7 1]);
set(gca,'XTickLabel',mode_names);
ylabel('空域互相关系数 SCCF');
title('接收端天线1 ↔ 天线2 空域互相关对比');
ylim([0, 1.05]);
text(1, sccf_values(1)+0.05, sprintf('%.3f',sccf_values(1)),'HorizontalAlignment','center','FontSize',12);
text(2, sccf_values(2)+0.05, sprintf('%.3f',sccf_values(2)),'HorizontalAlignment','center','FontSize',12);

% =========================================================================
% 对比图 9：空域相关矩阵 SACF（Tx + Rx）
% =========================================================================
figure('Name','对比9：空域相关矩阵 SACF','Color','w');
subplot(2,2,1); imagesc(abs(results{1}.sacf_tx)); colorbar; title('【有】Tx SACF'); axis square;
subplot(2,2,2); imagesc(abs(results{2}.sacf_tx)); colorbar; title('【无】Tx SACF'); axis square;
subplot(2,2,3); imagesc(abs(results{1}.sacf_rx)); colorbar; title('【有】Rx SACF'); axis square;
subplot(2,2,4); imagesc(abs(results{2}.sacf_rx)); colorbar; title('【无】Rx SACF'); axis square;

% =========================================================================
% 对比图 10：大尺度参数 ASD / ASA
% =========================================================================
figure('Name','对比10：大尺度角度参数','Color','w');
subplot(2,2,1); hold on; grid on;
for sim_mode = 1:2
    asd = results{sim_mode}.asd_all; asd=asd(asd~=0);
    if ~isempty(asd), histogram(asd,10,'Normalization','pdf','FaceAlpha',0.5,'DisplayName',mode_names{sim_mode}); end
end
title('ASD 分布'); xlabel('ASD (°)'); legend;

subplot(2,2,2); hold on; grid on;
for sim_mode = 1:2
    asa = results{sim_mode}.asa_all; asa=asa(asa~=0);
    if ~isempty(asa), histogram(asa,10,'Normalization','pdf','FaceAlpha',0.5,'DisplayName',mode_names{sim_mode}); end
end
title('ASA 分布'); xlabel('ASA (°)'); legend;

subplot(2,2,3:4); hold on; grid on;
for sim_mode = 1:2
    asd = results{sim_mode}.asd_all; asd=asd(asd~=0);
    if ~isempty(asd), [x,c]=sort(asd); plot(x,(1:length(x))/length(x),colors{sim_mode},'LineWidth',2); end
end
title('角度扩展 CDF'); xlabel('角度 (°)'); ylabel('CDF'); legend(mode_names);

% =========================================================================
% 对比图 11：DOA / DOD 角度谱
% =========================================================================
figure('Name','对比11：DOA/DOD 角度谱','Color','w');
subplot(1,2,1); hold on; grid on;
for sim_mode = 1:2
    plot(scan_angles,10*log10(results{sim_mode}.pas_tx_total+1e-3),colors{sim_mode},'LineWidth',1.5,'DisplayName',mode_names{sim_mode});
end
title('DOD 发射角度谱'); xlabel('角度 (°)'); xlim([-90 90]); legend;

subplot(1,2,2); hold on; grid on;
for sim_mode = 1:2
    plot(scan_angles,10*log10(results{sim_mode}.pas_rx_total+1e-3),colors{sim_mode},'LineWidth',1.5,'DisplayName',mode_names{sim_mode});
end
title('DOA 接收角度谱'); xlabel('角度 (°)'); xlim([-90 90]); legend;

% =========================================================================
% 最终结果输出
% =========================================================================
disp(' ');
disp('==================== 全维度对比完成 ====================');
for sim_mode = 1:2
    asd = results{sim_mode}.asd_all; asd = asd(asd~=0);
    asa = results{sim_mode}.asa_all; asa = asa(asa~=0);
    ds  = results{sim_mode}.ds_all;  ds  = ds(ds~=0);
    sccf = abs(results{sim_mode}.sacf_rx(1,2));
    fprintf('【%s】\n', mode_names{sim_mode});
    fprintf('  SCCF: %.3f | ASD: %.2f° | ASA: %.2f° | DS: %.2f ns\n',...
        sccf, mean(asd), mean(asa), mean(ds)*1e9);
end
disp('========================================================');

