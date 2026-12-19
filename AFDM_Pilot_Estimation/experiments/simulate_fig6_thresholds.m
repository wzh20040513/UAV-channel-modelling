function result = simulate_fig6_thresholds(cfg, snrDataDb, snrPilotDb, thresholds)
% 图 6 联合实验：所有门限曲线使用完全相同的随机实现。
% 这是配对 Monte Carlo 比较，可减少曲线的随机交叉。
noiseVar = 1;
pilotAmplitude = sqrt(10^(snrPilotDb / 10));
dataAmplitude = sqrt(10^(snrDataDb / 10));
[xTrain, pilotPositions] = build_training_frame(cfg, 1, pilotAmplitude);
numThresholds = numel(thresholds);
estimatedErrors = zeros(numThresholds, 1);
idealErrors = 0;
totalBits = 0;

for frame = 1:cfg.maxFrames
    [H, ~] = generate_eva_channel(cfg);
    trainNoise = sqrt(noiseVar / 2) * (randn(cfg.N, 1) + 1j * randn(cfg.N, 1));
    yTrain = H * xTrain + trainNoise;

    txBits = randi([0 1], 2 * cfg.N, 1);
    xData = dataAmplitude * qpsk_modulate(txBits);
    dataNoise = sqrt(noiseVar / 2) * (randn(cfg.N, 1) + 1j * randn(cfg.N, 1));
    yData = H * xData + dataNoise;
    idealBits = qpsk_demodulate(lmmse_detector(yData, H, noiseVar, dataAmplitude^2));
    idealErrors = idealErrors + sum(idealBits ~= txBits);

    for t = 1:numThresholds
        Hhat = estimate_spa_mpa(yTrain, cfg, pilotPositions, pilotAmplitude, ...
            noiseVar, thresholds(t), 'and');
        estimatedBits = qpsk_demodulate(lmmse_detector(yData, Hhat, noiseVar, dataAmplitude^2));
        estimatedErrors(t) = estimatedErrors(t) + sum(estimatedBits ~= txBits);
    end
    totalBits = totalBits + numel(txBits);
    if frame >= cfg.minFrames && idealErrors >= cfg.minErrors && all(estimatedErrors >= cfg.minErrors)
        break;
    end
end

result.berIdeal = max(idealErrors / totalBits, 0.5 / totalBits);
result.berEstimated = max(estimatedErrors / totalBits, 0.5 / totalBits);
result.frames = frame;
result.totalBits = totalBits;
end
