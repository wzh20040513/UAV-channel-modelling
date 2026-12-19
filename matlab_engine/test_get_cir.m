function [h_CIR, H_CTF, H, delay] = test_get_cir(cm, freq_sample, B)    
    %计算小尺度衰落矩阵
    [ result, delay, ~, ~ ] = cm.get_CIR([]);
    [H, delay] = mf.result2H(result, delay); % B5G中的H no_txAntenna * no_rxAntenna * snaps * m*n
    H_CTF = mf.H2ctf(H, freq_sample, B, delay); % H, freq_sample, B, delay, 第一对用户
    h_CIR = ifft(H_CTF, [], 4);
end

% function [h_CIR, H_CTF, H, delay] = test_get_cir(cm, freq_sample, B)    
%     % --- 1. 原有逻辑 ---
%     [result, delay, ~, ~] = cm.get_CIR([]);
%     [H, delay] = mf.result2H(result, delay);
% 
%     % --- 2. 【修改 2/3】双端微多普勒调制 ---
%     if ~isempty(cm.drone_tx) && ~isempty(cm.drone_rx)
%     drone_tx = cm.drone_tx;
%     drone_rx = cm.drone_rx;
% 
%         % 提取公共参数
%         fc = cm.sim_params.carrier_frequency(1);
%         c = 3e8;
%         lambda = c / fc;
% 
%         % 构造时间轴
%         n_snaps = size(H, 3);
%         if isfield(cm.rx_track, 'time_scale')
%             t_slow = cm.rx_track.time_scale;
%         else
%             t_slow = linspace(0, 1, n_snaps);
%         end
%         if length(t_slow) ~= n_snaps
%             t_slow = linspace(t_slow(1), t_slow(end), n_snaps);
%         end
% 
%         % 【核心修改】分别计算 Tx 和 Rx 的微多普勒
%         % 注意：通信场景下，总多普勒 = Tx端多普勒 + Rx端多普勒
%         [f_d_tx, ~] = test_get_microdoppler(drone_tx, fc, t_slow);
%         [f_d_rx, ~] = test_get_microdoppler(drone_rx, fc, t_slow);
% 
%         % 总频移叠加
%         f_d_total = f_d_tx + f_d_rx;
% 
%         % 计算总相位并调制
%         dt = t_slow(2) - t_slow(1);
%         phi_micro = 2 * pi * cumsum(f_d_total) * dt;
%         phase_term = reshape(exp(1j * phi_micro), [1, 1, length(phi_micro), 1]);
% 
%         H = H .* phase_term;
%     end
% 
%     % --- 3. 原有逻辑 ---
%     H_CTF = mf.H2ctf(H, freq_sample, B, delay); 
%     h_CIR = ifft(H_CTF, [], 4);
% end