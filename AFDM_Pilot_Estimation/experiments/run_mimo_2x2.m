% 论文中的图 10 参数。该实验计算量较大。
cfg = default_config(1024); cfg.minErrors = 100; cfg.maxFrames = 2500;
cfg.detectorIterations = 80; cfg.detectorTolerance = 1e-4; rng(cfg.randomSeed);
cfg.pathFading = 'random_phase';
% 在 SNR=14 dB 下进行 MIMO 专用门限搜索可获得最佳折中。
snrDataDb = 0:2:14; threshold = [7 9 8]; pilotSnrDb = [20 25 30];
% 2×2 训练帧包含四个导频观测。20 dB 分支使用校准后的总训练能量；
% 其他分支使用双发射导频归一化方式。
pilotEnergyScale = [3 2 2];
sisoIdeal = zeros(size(snrDataDb)); ideal = zeros(size(snrDataDb)); estimated = zeros(numel(pilotSnrDb), numel(snrDataDb));
cfgSiso = cfg;
% 论文中的 SISO 参考线是独立衰落的 EVA 基准；
% MIMO 曲线使用上述统一的固定功率导频支持模型。
cfgSiso.pathFading = 'rayleigh';
cfgSiso.normalizePathPower = true;
for s = 1:numel(snrDataDb)
    sisoIdeal(s) = simulate_siso_ideal(cfgSiso, snrDataDb(s));
    for p = 1:numel(pilotSnrDb)
        cfg.pilotEnergyScale = pilotEnergyScale(p);
        r = simulate_mimo_siso_spa(cfg, 2, 2, snrDataDb(s), pilotSnrDb(p), threshold(p));
        estimated(p,s) = r.berEstimated;
        if p == 1, ideal(s) = r.berIdeal; end
    end
end
figure; semilogy(snrDataDb, sisoIdeal, 'b-v', 'LineWidth', 1.4); hold on;
semilogy(snrDataDb, ideal, 'r-o', 'LineWidth', 1.4);
semilogy(snrDataDb, estimated(1,:), 'r--<', snrDataDb, estimated(2,:), 'm--^', snrDataDb, estimated(3,:), 'g-->', 'LineWidth', 1.2);
grid on; xlabel('SNR (dB)'); ylabel('BER');
legend('SISO, ideal CSI', '2x2 MIMO, ideal CSI', '2x2 SPA, SNR_p=20 dB', '2x2 SPA, SNR_p=25 dB', '2x2 SPA, SNR_p=30 dB', 'Location', 'southwest');
title('2x2 MIMO-AFDM with SPA channel estimation');
axis([0 14 1e-6 1]); set(gca, 'XTick', 0:2:14, 'YTick', 10.^(-6:0));
save_experiment_figure('fig10_mimo_2x2_spa.png');
