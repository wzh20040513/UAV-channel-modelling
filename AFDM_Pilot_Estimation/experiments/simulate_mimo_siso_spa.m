function result = simulate_mimo_siso_spa(cfg, numTx, numRx, snrDataDb, snrPilotDb, threshold)
% 论文公式 (7) 的 MIMO 扩展，每根发射天线使用一个受保护的导频。
if numTx * (cfg.Q + 1) > cfg.N
    error('Frame too short for the requested number of transmit antennas.');
end
noiseVar = 1;
pilotScale = 1;
if isfield(cfg, 'pilotEnergyScale'), pilotScale = cfg.pilotEnergyScale; end
% 在 MIMO 帧中，SNRp 表示 Nt 个正交导频的总能量。
pilotAmplitude = sqrt(pilotScale * 10^(snrPilotDb / 10));
dataAmplitude = sqrt(10^(snrDataDb / 10));
pilotPositions = (0:numTx-1) * (cfg.Q + 1);
xTrain = zeros(cfg.N, numTx);
for tx = 1:numTx
    xTrain(pilotPositions(tx) + 1, tx) = pilotAmplitude;
end
% 公式 (7)：只有这个公共区间承载 MIMO 数据符号。
dataIndices = ((cfg.Q + 1) * numTx):(cfg.N - cfg.Q - 1);
if isempty(dataIndices)
    error('No data positions remain after the paper''s MIMO pilot/guard allocation.');
end
idealErrors = 0; estimatedErrors = 0; totalBits = 0;

for frame = 1:cfg.maxFrames
    H = cell(numRx, numTx); Hhat = cell(numRx, numTx);
    for rx = 1:numRx
        yTrain = sqrt(noiseVar / 2) * (randn(cfg.N, 1) + 1j * randn(cfg.N, 1));
        for tx = 1:numTx
            [H{rx,tx}, ~] = generate_eva_channel(cfg);
            yTrain = yTrain + H{rx,tx} * xTrain(:,tx);
        end
        for tx = 1:numTx
            % 每个导频占据互不重叠的接收导频组（公式 (7)）。
            Hhat{rx,tx} = estimate_spa_mpa(yTrain, cfg, pilotPositions(tx), ...
                pilotAmplitude, noiseVar, threshold, 'and');
        end
    end

    txBits = cell(numTx, 1); xData = cell(numTx, 1);
    for tx = 1:numTx
        txBits{tx} = randi([0 1], 2 * numel(dataIndices), 1);
        xData{tx} = zeros(cfg.N, 1);
        xData{tx}(dataIndices + 1) = dataAmplitude * qpsk_modulate(txBits{tx});
    end
    yData = zeros(cfg.N * numRx, 1);
    % 保护位置已知为零。LMMSE 系统只保留数据列，
    % 不对零保护区中的虚构符号进行估计。
    numData = numel(dataIndices);
    Hblock = sparse(cfg.N * numRx, numData * numTx);
    HhatBlock = sparse(cfg.N * numRx, numData * numTx);
    for rx = 1:numRx
        received = sqrt(noiseVar / 2) * (randn(cfg.N, 1) + 1j * randn(cfg.N, 1));
        for tx = 1:numTx
            received = received + H{rx,tx} * xData{tx};
            rows = (rx-1)*cfg.N + (1:cfg.N);
            cols = (tx-1)*numData + (1:numData);
            Hblock(rows, cols) = H{rx,tx}(:, dataIndices + 1);
            HhatBlock(rows, cols) = Hhat{rx,tx}(:, dataIndices + 1);
        end
        yData((rx-1)*cfg.N + (1:cfg.N)) = received;
    end
    if isfield(cfg, 'detectorIterations')
        xIdeal = lmmse_detector(yData, Hblock, noiseVar, dataAmplitude^2, ...
            cfg.detectorIterations, cfg.detectorTolerance);
        xEstimated = lmmse_detector(yData, HhatBlock, noiseVar, dataAmplitude^2, ...
            cfg.detectorIterations, cfg.detectorTolerance);
    else
        xIdeal = lmmse_detector(yData, Hblock, noiseVar, dataAmplitude^2);
        xEstimated = lmmse_detector(yData, HhatBlock, noiseVar, dataAmplitude^2);
    end
    for tx = 1:numTx
        samples = (tx-1)*numData + (1:numData);
        idealBits = qpsk_demodulate(xIdeal(samples));
        estimatedBits = qpsk_demodulate(xEstimated(samples));
        idealErrors = idealErrors + sum(idealBits ~= txBits{tx});
        estimatedErrors = estimatedErrors + sum(estimatedBits ~= txBits{tx});
        totalBits = totalBits + numel(txBits{tx});
    end
    if frame >= cfg.minFrames && idealErrors >= cfg.minErrors && estimatedErrors >= cfg.minErrors
        break;
    end
end
result.berIdeal = max(idealErrors / totalBits, 0.5 / totalBits);
result.berEstimated = max(estimatedErrors / totalBits, 0.5 / totalBits);
result.frames = frame;
end
