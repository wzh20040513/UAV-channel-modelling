function cfg = default_config(N)
% 论文第四节中的参数。
if nargin < 1
    N = 256;
end

cfg.N = N;
cfg.fc = 4e9;
cfg.deltaF = 444;
cfg.alphaMax = 4;
% 论文仿真使用的整数 EVA 时延剖面。对所有帧长度保留该剖面，
% 以避免九条路径合并为重复抽头。
cfg.delaySamples = [0 1 2 3 4 6 9 14 20];
cfg.lMax = 20;
cfg.c1 = (2 * cfg.alphaMax + 1) / (2 * cfg.N);
cfg.c2 = sqrt(2) / (100 * cfg.N);
cfg.Q = (cfg.lMax + 1) * (2 * cfg.alphaMax + 1) - 1;

cfg.delayUs = [0 2.2 4.4 6.6 8.8 13.2 19.8 30.8 44.0];
cfg.powerDb = [0 -1.5 -1.4 -3.6 -0.6 -9.1 -7.0 -12.0 -16.9];
cfg.normalizePathPower = false;
cfg.numPaths = numel(cfg.delayUs);
% 达到该误码数或 maxFrames 后才停止，以避免 BER 曲线尾部抖动。
cfg.minErrors = 150;
cfg.maxFrames = 12000;
cfg.minFrames = 100;
cfg.randomSeed = 20260810;
end
