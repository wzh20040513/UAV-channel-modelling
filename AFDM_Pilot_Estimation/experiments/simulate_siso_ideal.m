function ber = simulate_siso_ideal(cfg, snrDataDb)
% 图 10 使用的 SISO 理想 CSI 参考线。
noiseVar = 1; amplitude = sqrt(10^(snrDataDb / 10));
errors = 0; totalBits = 0;
for frame = 1:cfg.maxFrames
    [H, ~] = generate_eva_channel(cfg);
    bits = randi([0 1], 2*cfg.N, 1);
    x = amplitude*qpsk_modulate(bits);
    noise = sqrt(noiseVar/2) * (randn(cfg.N,1) + 1j*randn(cfg.N,1));
    bitsHat = qpsk_demodulate(lmmse_detector(H*x + noise, H, noiseVar, amplitude^2));
    errors = errors + sum(bitsHat ~= bits); totalBits = totalBits + numel(bits);
    if frame >= cfg.minFrames && errors >= cfg.minErrors, break; end
end
ber = max(errors/totalBits, 0.5/totalBits);
end
