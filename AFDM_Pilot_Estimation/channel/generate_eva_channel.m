function [H, channel] = generate_eva_channel(cfg)
% 论文使用的整数时延、整数多普勒 EVA 信道。
delays = cfg.delaySamples;
dopplers = round(cfg.alphaMax * cos(-pi + 2 * pi * rand(1, cfg.numPaths)));
pathPower = 10.^(cfg.powerDb / 10);
if cfg.normalizePathPower
    pathPower = pathPower / sum(pathPower);
end
if isfield(cfg, 'pathFading') && strcmp(cfg.pathFading, 'random_phase')
    % 论文规定了 EVA 相对功率剖面，但没有规定瑞利幅度模型。
    % 保持每个抽头的功率不变，仅对相位进行随机化。
    gains = sqrt(pathPower) .* exp(1j * 2 * pi * rand(1, cfg.numPaths));
else
    gains = sqrt(pathPower) .* (randn(1, cfg.numPaths) + ...
        1j * randn(1, cfg.numPaths)) / sqrt(2);
end

H = effective_channel(cfg.N, cfg.c1, cfg.c2, delays, dopplers, gains);
channel.delays = delays;
channel.dopplers = dopplers;
channel.gains = gains;
end
