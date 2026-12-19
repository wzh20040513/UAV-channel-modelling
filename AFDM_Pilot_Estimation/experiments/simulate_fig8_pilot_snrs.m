function result = simulate_fig8_pilot_snrs(cfg, snrDataDb, pilotSnrDb, thresholds)
% 图 8 配对仿真：每条曲线使用相同的信道和数据帧。
% 对每个导频分支使用按相同方式缩放的复高斯训练噪声，
% 保持各分支所需的 CN(0,N0) 分布。
noiseVar = 1;
dataAmplitude = sqrt(10^(snrDataDb / 10));
numBranches = numel(pilotSnrDb);
pilotAmplitude = sqrt(10.^(pilotSnrDb / 10));
pilot = zeros(cfg.N, 1); pilot(1) = 1;
estimatedErrors = zeros(numBranches, 1);
idealErrors = 0;
totalBits = 0;

for frame = 1:cfg.maxFrames
    [H, ~] = generate_eva_channel(cfg);
    commonTrainNoise = sqrt(noiseVar / 2) * (randn(cfg.N,1) + 1j*randn(cfg.N,1));
    txBits = randi([0 1], 2 * cfg.N, 1);
    xData = dataAmplitude * qpsk_modulate(txBits);
    dataNoise = sqrt(noiseVar / 2) * (randn(cfg.N,1) + 1j*randn(cfg.N,1));
    yData = H*xData + dataNoise;

    idealBits = qpsk_demodulate(lmmse_detector(yData, H, noiseVar, dataAmplitude^2));
    idealErrors = idealErrors + sum(idealBits ~= txBits);
    for branch = 1:numBranches
        yTrain = pilotAmplitude(branch) * H * pilot + commonTrainNoise;
        Hhat = estimate_spa_mpa(yTrain, cfg, 0, pilotAmplitude(branch), ...
            noiseVar, thresholds(branch), 'and');
        bitsHat = qpsk_demodulate(lmmse_detector(yData, Hhat, noiseVar, dataAmplitude^2));
        estimatedErrors(branch) = estimatedErrors(branch) + sum(bitsHat ~= txBits);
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
