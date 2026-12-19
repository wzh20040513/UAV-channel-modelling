function [berAf, berOtfs] = simulate_ideal_afdm_otfs(cfg, M, Nd, numTx, numRx, snrDb)
% AFDM 和 OTFS 使用相同的物理路径；两个检测器都已知 CSI。
noiseVar = 1; amplitude = sqrt(10^(snrDb / 10));
errAf = 0; errOtfs = 0; totalBits = 0;
for frame = 1:cfg.maxFrames
    Haf = cell(numRx, numTx); Hotfs = cell(numRx, numTx);
    for rx = 1:numRx
        for tx = 1:numTx
            [Haf{rx,tx}, channel] = generate_eva_channel(cfg);
            Hotfs{rx,tx} = otfs_effective_channel(M, Nd, channel.delays, ...
                channel.dopplers, channel.gains);
        end
    end
    [HafBlock, HotfsBlock] = make_mimo_blocks(Haf, Hotfs, cfg.N, numRx, numTx);
    bits = randi([0 1], 2*cfg.N*numTx, 1); x = amplitude*qpsk_modulate(bits);
    noiseAf = sqrt(noiseVar/2) * (randn(cfg.N*numRx,1) + 1j*randn(cfg.N*numRx,1));
    noiseOtfs = sqrt(noiseVar/2) * (randn(cfg.N*numRx,1) + 1j*randn(cfg.N*numRx,1));
    bitsAf = qpsk_demodulate(lmmse_detector(HafBlock*x + noiseAf, HafBlock, noiseVar, amplitude^2));
    bitsOtfs = qpsk_demodulate(lmmse_detector(HotfsBlock*x + noiseOtfs, HotfsBlock, noiseVar, amplitude^2));
    errAf = errAf + sum(bitsAf ~= bits); errOtfs = errOtfs + sum(bitsOtfs ~= bits);
    totalBits = totalBits + numel(bits);
    if frame >= cfg.minFrames && errAf >= cfg.minErrors && errOtfs >= cfg.minErrors, break; end
end
berAf = max(errAf/totalBits, 0.5/totalBits);
berOtfs = max(errOtfs/totalBits, 0.5/totalBits);
end

function [A, O] = make_mimo_blocks(Haf, Hotfs, N, numRx, numTx)
A = sparse(N*numRx, N*numTx); O = sparse(N*numRx, N*numTx);
for rx = 1:numRx
    for tx = 1:numTx
        rows = (rx-1)*N + (1:N); cols = (tx-1)*N + (1:N);
        A(rows,cols) = Haf{rx,tx}; O(rows,cols) = Hotfs{rx,tx};
    end
end
end
