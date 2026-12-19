function result = simulate_siso(cfg, snrDataDb, snrPilotDb, threshold, numPilots, fusion)
% 从受保护的导频帧估计 H，然后检测完整数据帧。
if nargin < 6
    fusion = 'and';
end
noiseVar = 1;
pilotAmplitude = sqrt(10^(snrPilotDb / 10) * noiseVar);
dataAmplitude = sqrt(10^(snrDataDb / 10) * noiseVar);
[xTrain, pilotPositions] = build_training_frame(cfg, numPilots, pilotAmplitude);
idealErrors = 0; estimatedErrors = 0; totalBits = 0;
pathCount = zeros(cfg.maxFrames, 1);

for frame = 1:cfg.maxFrames
    [H, ~] = generate_eva_channel(cfg);
    trainNoise = sqrt(noiseVar / 2) * (randn(cfg.N, 1) + 1j * randn(cfg.N, 1));
    yTrain = H * xTrain + trainNoise;
    [Hhat, estimate] = estimate_spa_mpa(yTrain, cfg, pilotPositions, ...
        pilotAmplitude, noiseVar, threshold, fusion);
    pathCount(frame) = numel(estimate.gains);

    txBits = randi([0 1], 2 * cfg.N, 1);
    xData = dataAmplitude * qpsk_modulate(txBits);
    dataNoise = sqrt(noiseVar / 2) * (randn(cfg.N, 1) + 1j * randn(cfg.N, 1));
    yData = H * xData + dataNoise;
    idealBits = qpsk_demodulate(lmmse_detector(yData, H, noiseVar, dataAmplitude^2));
    estimatedBits = qpsk_demodulate(lmmse_detector(yData, Hhat, noiseVar, dataAmplitude^2));
    idealErrors = idealErrors + sum(idealBits ~= txBits);
    estimatedErrors = estimatedErrors + sum(estimatedBits ~= txBits);
    totalBits = totalBits + numel(txBits);
    if frame >= cfg.minFrames && idealErrors >= cfg.minErrors && estimatedErrors >= cfg.minErrors
        break;
    end
end
% 不要在对数坐标轴上绘制零 BER：报告单次观测对应的下界。
result.berIdeal = max(idealErrors / totalBits, 0.5 / totalBits);
result.berEstimated = max(estimatedErrors / totalBits, 0.5 / totalBits);
result.meanDetectedPaths = mean(pathCount(1:frame));
result.frames = frame;
result.totalBits = totalBits;
end
