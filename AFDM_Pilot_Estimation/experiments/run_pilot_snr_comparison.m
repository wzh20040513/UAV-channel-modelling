cfg = make_fig8_config(); rng(cfg.randomSeed);
% 图 8 图例和论文第四节参数。
% zeta=8 是图 7 在 30 dB 下的最优值，在 SNRp 增大时仍然适用。
snrDataDb = 10:2:18; pilotSnrDb = [30 35 40]; threshold = [8 8 8];
berIdeal = zeros(size(snrDataDb)); ber = zeros(numel(pilotSnrDb), numel(snrDataDb));
for s = 1:numel(snrDataDb)
    r = simulate_fig8_pilot_snrs(cfg, snrDataDb(s), pilotSnrDb, threshold);
    ber(:,s) = r.berEstimated;
    berIdeal(s) = r.berIdeal;
end
figure; semilogy(snrDataDb, berIdeal, 'k-^', 'LineWidth', 1.4); hold on;
semilogy(snrDataDb, ber(1,:), 'r--o', snrDataDb, ber(2,:), 'b-.s', snrDataDb, ber(3,:), 'm:d', 'LineWidth', 1.2);
grid on; xlabel('SNR_d (dB)'); ylabel('BER'); legend('Ideal CSI', 'SNR_p=30 dB', 'SNR_p=35 dB', 'SNR_p=40 dB', 'Location', 'southwest');
title('SPA AFDM: BER versus pilot SNR');
axis([10 18 5e-5 1e-2]); set(gca, 'XTick', 10:2:18, 'YTick', 10.^(-4:-2));
save_experiment_figure('fig8_pilot_snr_comparison.png');
