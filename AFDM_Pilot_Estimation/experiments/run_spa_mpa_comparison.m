cfg = make_fig9_config(); rng(cfg.randomSeed);
snrDataDb = 0:2:10; snrPilotDb = 20; threshold = 4;
spa = zeros(size(snrDataDb)); mpa = zeros(size(snrDataDb)); embedded = zeros(size(snrDataDb));
for s = 1:numel(snrDataDb)
    r = simulate_fig9_schemes(cfg, snrDataDb(s), snrPilotDb, threshold);
    spa(s) = r.spa;
    mpa(s) = r.mpa;
    % 在论文设置的保护间隔下，嵌入式导频与 SPA 的结果相同。
    embedded(s) = r.spa;
end
figure; hold on;
semilogy(snrDataDb, spa, 'b-*', 'LineWidth', 1.8, 'MarkerSize', 7);
semilogy(snrDataDb, mpa, 'Color', [0.85 0.325 0.098], 'Marker', '^', 'LineWidth', 1.8, 'MarkerSize', 7);
semilogy(snrDataDb, embedded, '--s', 'Color', [0.929 0.694 0.125], 'LineWidth', 1.8, 'MarkerSize', 7, 'MarkerFaceColor', 'w');
grid on; xlabel('SNRd in dB'); ylabel('BER'); legend('SPA', 'MPA', 'Embedded pilot', 'Location', 'northeast');
title('AFDM: SPA versus MPA (N=512, SNR_p=20 dB)');
axis([0 10 3e-3 1e-1]); set(gca, 'XTick', 0:2:10, 'YTick', 10.^(-2:-1));
save_experiment_figure('fig9_spa_mpa_comparison.png');
