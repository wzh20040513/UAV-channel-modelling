% 图 11 复现：2×2 理想 CSI 条件下的 AFDM 与 OTFS，每帧 1024 个符号。
% OTFS 使用论文规定的 M=64 个时延单元和 N=16 个多普勒单元。
cfg = default_config(1024); cfg.minErrors = 100; cfg.maxFrames = 1500; rng(cfg.randomSeed);
M = 64; Nd = 16; snrDb = 0:2:14; numTx = 2; numRx = 2;
berAf = zeros(size(snrDb)); berOtfs = zeros(size(snrDb));
for s = 1:numel(snrDb)
    [berAf(s), berOtfs(s)] = simulate_ideal_afdm_otfs(cfg, M, Nd, numTx, numRx, snrDb(s));
end
figure; semilogy(snrDb, berAf, 'r-o', snrDb, berOtfs, 'b-s', 'LineWidth', 1.2);
grid on; xlabel('SNR (dB)'); ylabel('BER');
legend('2x2 AFDM, ideal CSI', '2x2 OTFS, ideal CSI', 'Location', 'southwest');
title('2x2 AFDM and OTFS with ideal CSI (1024 symbols/frame)');
axis([0 14 1e-6 1]); set(gca, 'XTick', 0:2:14, 'YTick', 10.^(-6:0));
save_experiment_figure('fig11_afdm_otfs_ideal_csi.png');
