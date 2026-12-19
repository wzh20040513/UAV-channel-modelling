function result = simulate_fig9_schemes(cfg, snrDataDb, snrPilotDb, threshold)
% 图 9 的 SPA/MPA 配对比较。
% SPA 和 MPA 使用相同的信道与数据实现，只有导频观测不同。
% 这样可以单独考察论文所述的双导频分集增益。
noiseVar = 1;
pilotAmplitude = sqrt(10^(snrPilotDb / 10));
dataAmplitude = sqrt(10^(snrDataDb / 10));
[xSpa, pSpa] = build_training_frame(cfg, 1, pilotAmplitude);
[xMpa, pMpa] = build_training_frame(cfg, 2, pilotAmplitude);
errorsSpa = 0; errorsMpa = 0; totalBits = 0;

for frame = 1:cfg.maxFrames
    [H, ~] = generate_eva_channel(cfg);
    % 两个训练帧使用相互独立的 AWGN，与分别发送导频的情况一致。
    ySpa = H*xSpa + sqrt(noiseVar/2)*(randn(cfg.N,1) + 1j*randn(cfg.N,1));
    yMpa = H*xMpa + sqrt(noiseVar/2)*(randn(cfg.N,1) + 1j*randn(cfg.N,1));
    Hspa = estimate_spa_mpa(ySpa, cfg, pSpa, pilotAmplitude, noiseVar, threshold, 'and');
    Hmpa = estimate_spa_mpa(yMpa, cfg, pMpa, pilotAmplitude, noiseVar, threshold, 'and');

    bits = randi([0 1], 2*cfg.N, 1);
    x = dataAmplitude*qpsk_modulate(bits);
    y = H*x + sqrt(noiseVar/2)*(randn(cfg.N,1) + 1j*randn(cfg.N,1));
    bitsSpa = qpsk_demodulate(lmmse_detector(y, Hspa, noiseVar, dataAmplitude^2));
    bitsMpa = qpsk_demodulate(lmmse_detector(y, Hmpa, noiseVar, dataAmplitude^2));
    errorsSpa = errorsSpa + sum(bitsSpa ~= bits);
    errorsMpa = errorsMpa + sum(bitsMpa ~= bits);
    totalBits = totalBits + numel(bits);
    if frame >= cfg.minFrames && errorsSpa >= cfg.minErrors && errorsMpa >= cfg.minErrors
        break;
    end
end
result.spa = max(errorsSpa/totalBits, 0.5/totalBits);
result.mpa = max(errorsMpa/totalBits, 0.5/totalBits);
result.frames = frame;
result.totalBits = totalBits;
end
