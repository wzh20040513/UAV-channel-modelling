cfg = default_config(256); cfg.maxFrames = 5; cfg.minFrames = 5; cfg.minErrors = inf; rng(cfg.randomSeed);
r = simulate_siso(cfg, 18, 30, 8, 1, 'and');
fprintf('Smoke test complete: ideal BER = %.3g, estimated BER = %.3g, detected paths = %.2f\n', ...
    r.berIdeal, r.berEstimated, r.meanDetectedPaths);
