function [t_pulse, amplitude, phase, s_total] = test_get_microdoppler(drone, fc, N_pulse, PRF)
% PRF 参数化（默认 100 Hz，兼容原信道快照率）；高 PRF 用于时频分析
% 输出归一化说明：s_total 归一化到单位平均功率，即 a_mu(t) 围绕 1 波动
    if nargin < 4 || isempty(PRF)
        PRF = 100; % 默认值，匹配信道快照率（原硬编码）
    end
    Seed = [];  % 可选，需要复现的话可以改这里
    
    if ~isempty(Seed)
        rng(Seed);
    end

    % --- 2. 系统参数初始化 ---
    c = 3e8;
    lambda = c / fc;
    PRT = 1 / PRF;
    t_pulse = 0:PRT:(N_pulse-1)*PRT;

    % --- 3. 旋翼在机体坐标系中的位置 ---
    rotor_pos_body = [
         drone.arm_length,  0, 0;
         0,  drone.arm_length, 0;
        -drone.arm_length,  0, 0;
         0, -drone.arm_length, 0
    ];

    % --- 4. 旋翼旋转微多普勒 ---
    s_rotor = zeros(1, N_pulse);
    los = drone.pos / norm(drone.pos);

    for n = 1:drone.rotor_num
        delta_R_n = dot(rotor_pos_body(n,:), los);
        r_scatter = linspace(0.01, drone.rotor_radius, drone.scatter_num_per_blade);
        theta_n = drone.rotor_speed * t_pulse + drone.rotor_phase(n); % 与 k 无关，提出内层循环
        phase_offset_n = 4 * pi * delta_R_n / lambda;
        
        for k = 1:drone.scatter_num_per_blade
            v_r_k = r_scatter(k) * drone.rotor_speed .* cos(theta_n);
            f_d_k = 2 * v_r_k / lambda;
            phase_micro = 2 * pi * cumtrapz(t_pulse, f_d_k);
            total_phase = phase_micro + phase_offset_n;
            s_rotor = s_rotor + exp(1j * total_phase);
        end
    end

    % --- 5. 机身振动微多普勒 ---
    v_vib = 2*pi*drone.vibration_freq * drone.vibration_amp * cos(2*pi*drone.vibration_freq*t_pulse);
    f_d_vib = 2 * v_vib / lambda;
    s_vib = exp(1j * 2 * pi * cumtrapz(t_pulse, f_d_vib));

    % --- 6. 姿态抖动 ---
    theta_att = zeros(1, N_pulse);
    phi_att = zeros(1, N_pulse);

    for m = 2:N_pulse
        theta_att(m) = drone.attitude_corr * theta_att(m-1) + ...
                        sqrt(1 - drone.attitude_corr^2) * drone.attitude_std * randn();
        phi_att(m) = drone.attitude_corr * phi_att(m-1) + ...
                      sqrt(1 - drone.attitude_corr^2) * drone.attitude_std * randn();
    end

    theta_off = sqrt(theta_att.^2 + phi_att.^2);
    G_max = 1;
    a_att = G_max * exp(-2 * log(2) * (theta_off / drone.antenna_3dB).^2);

    % --- 7. 总回波复信号 ---
    s_total = a_att .* s_rotor .* s_vib;
    % --- 8. 归一化：严格单位时间平均功率 ---
    % 物理意图：调制项是围绕 1 的单位功率扰动，不改变信道平均功率。
    % 注意：除以 sqrt(N_r*K) 假设旋翼散射点相位独立（E|s_rotor|^2 = N_r*K），
    % 但同一旋翼内 K 个散射点共享旋转角 Ωt+φ_n，相位强相关，实测平均功率
    % 约 14.5 倍于该假设。故改为按本实现的时间平均功率归一化：
    % E_t[|s|^2] = 1 严格成立，瞬时幅度闪烁的物理结构保持不变。
    s_total = s_total / sqrt(mean(abs(s_total).^2));
    
    % --- 9. 输出幅度和相位 ---
    amplitude = abs(s_total);
    phase = angle(s_total);
end