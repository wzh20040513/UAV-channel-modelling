function [h_CIR, H_CTF, H_micro, delay, s_mod_out] = test_get_cir_microdoppler(cm, freq_sample, B, drone, rho)
% rho: 调制强度因子，默认 1（完全调制）。s_mod = (1-rho) + rho*s_total，
% rho=0 时调制退化为常数 1，信道回到 6GPCM 基线（用于退化一致性验证）。
% s_mod_out: 本次使用的调制序列（长度 = 信道快拍数），供理论分解验证
% R'(Δt)=R_s(Δt)·R_H(Δt) 使用；4 输出调用不受影响。
    if nargin < 5 || isempty(rho)
        rho = 1;
    end
 % --- 1. 生成原始6GPCM信道 ---
    [ result, delay, ~, ~] = cm.get_CIR([]);
    [H, delay] = mf.result2H(result, delay); 
    no_snap = size(H, 3); % 信道快照数
    
    % --- 2. 自动从cm提取参数 ---
    fc = cm.sim_params.carrier_frequency;
    PRF = cm.rx_track.samp_rate;
    
    % --- 3. 调用微多普勒函数，强制N_pulse=no_snap，PRF 显式取信道快照率 ---
    PRF = cm.rx_track.samp_rate; % 显式传递，避免依赖函数内部默认值的巧合一致
    [~, amplitude, phase, s_total] = test_get_microdoppler(drone, fc, no_snap, PRF);
    
    % --- 3.5 调制强度插值（退化验证用，默认 rho=1 时保持原行为）---
    s_mod = (1 - rho) + rho * s_total;
    amplitude = abs(s_mod);
    phase = angle(s_mod);
    
    % --- 4. 【关键修复】强制维度对齐 + 自动reshape ---
    % 确保 amplitude 和 phase 的长度正好是 no_snap
    if length(amplitude) > no_snap
        amplitude = amplitude(1:no_snap);
        phase = phase(1:no_snap);
    elseif length(amplitude) < no_snap
        error('微多普勒长度 %d < 信道快照数 %d，请检查！', length(amplitude), no_snap);
    end
    
    % 自动 reshape，避免手动指定维度出错
    amplitude_4d = reshape(amplitude, 1, 1, [], 1); % [] 自动计算
    phase_4d = reshape(phase, 1, 1, [], 1);
    
    % --- 5. 施加微多普勒 ---
    H_micro = amplitude_4d .* exp(1j * phase_4d) .* H;
    s_mod_out = s_mod;
    
    % --- 6. 后续流程 ---
    H_CTF = mf.H2ctf(H_micro, freq_sample, B, delay);
    h_CIR = ifft(H_CTF, [], 4);
end