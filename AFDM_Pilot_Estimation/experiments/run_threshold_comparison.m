cfg = make_fig6_config(); rng(cfg.randomSeed);
snrDataDb = 10:2:18; snrPilotDb = 30; thresholds = [4 8 15];
berIdeal = zeros(size(snrDataDb)); ber = zeros(numel(thresholds), numel(snrDataDb));
for s = 1:numel(snrDataDb)
    r = simulate_fig6_thresholds(cfg, snrDataDb(s), snrPilotDb, thresholds);
    ber(:, s) = r.berEstimated;
    berIdeal(s) = r.berIdeal;
end
figure; semilogy(snrDataDb, berIdeal, 'k-^', 'LineWidth', 1.4); hold on;
styles = {'r--o', 'b-.s', 'm:d'};
for t = 1:numel(thresholds), semilogy(snrDataDb, ber(t,:), styles{t}, 'LineWidth', 1.2); end
grid on; xlabel('SNR_d (dB)'); ylabel('BER');
legend('Ideal CSI', '\zeta=4', '\zeta=8', '\zeta=15', 'Location', 'southwest');
title('SPA AFDM: BER versus SNR_d (N=256, SNR_p=30 dB)');
axis([10 18 5e-5 1e-2]); set(gca, 'XTick', 10:2:18, 'YTick', 10.^(-4:-2));
save_experiment_figure('fig6_threshold_comparison.png');
