cfg = default_config(256); cfg.minErrors = 250; cfg.maxFrames = 18000; rng(cfg.randomSeed);
thresholds = 1:11; pilotSnrDb = [20 30]; snrDataDb = 18;
ber = zeros(numel(pilotSnrDb), numel(thresholds));
for p = 1:numel(pilotSnrDb)
    for t = 1:numel(thresholds)
        r = simulate_siso(cfg, snrDataDb, pilotSnrDb(p), thresholds(t), 1, 'and');
        ber(p,t) = r.berEstimated;
    end
end
figure; semilogy(thresholds, ber(1,:), 'r-o', thresholds, ber(2,:), 'b-s', 'LineWidth', 1.2);
grid on; xlabel('Threshold \zeta'); ylabel('BER'); legend('SNR_p=20 dB', 'SNR_p=30 dB');
title('SPA AFDM: threshold selection (SNR_d=18 dB)');
axis([1 11 1e-4 1]); set(gca, 'XTick', 1:11, 'YTick', 10.^(-4:0));
save_experiment_figure('fig7_threshold_sweep.png');
