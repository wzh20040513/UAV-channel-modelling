function [f_d_total, f_d_components] = test_get_microdoppler(drone, fc, t_slow)
% calcUAVMicroDoppler 计算无人机微多普勒频移
% 输入：
%   drone    - 无人机参数字构体（与你原代码一致）
%   fc       - 载波频率 (Hz)
%   t_slow   - 慢时间轴 (s)，即你原代码中的 t_pulse
% 输出：
%   f_d_total     - 总微多普勒频移序列 [1 x N_pulse]
%   f_d_components- 各分量结构体（主多普勒、旋翼、振动），便于调试

    c = 3e8;
    lambda = c / fc;

    % --- 2.1 主多普勒（整体运动）---
    r = sqrt(drone.pos(1)^2 + drone.pos(2)^2 + drone.pos(3)^2);
    v_r = (drone.pos(1)*drone.vel(1) + drone.pos(2)*drone.vel(2) + drone.pos(3)*drone.vel(3)) / r;
    f_d_main = 2 * v_r / lambda * ones(size(t_slow)); % 扩展为与时间轴等长

    % --- 2.2 旋翼微多普勒 ---
    f_d_rotor = zeros(drone.rotor_num, length(t_slow));
    for n = 1:drone.rotor_num
        theta = drone.rotor_speed * t_slow + drone.rotor_phase(n);
        v_rotor_r = drone.rotor_radius * drone.rotor_speed .* cos(theta);
        f_d_rotor(n,:) = 2 * v_rotor_r / lambda;
    end
    f_d_rotor_total = sum(f_d_rotor, 1);

    % --- 2.3 机身振动微多普勒 ---
    v_vib_r = 2*pi*drone.vibration_freq * drone.vibration_amp * cos(2*pi*drone.vibration_freq*t_slow);
    f_d_vib = 2 * v_vib_r / lambda;

    % --- 2.4 总多普勒 ---
    f_d_total = f_d_main + f_d_rotor_total + f_d_vib;

    % （可选）输出各分量用于调试
    if nargout > 1
        f_d_components.main = f_d_main;
        f_d_components.rotor = f_d_rotor_total;
        f_d_components.vib = f_d_vib;
    end
end