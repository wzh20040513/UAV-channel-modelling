function cfg = make_fig9_config()
% 图 9：N=512、QPSK、SNRp=20 dB、双导频 MPA。
cfg = default_config(512);
cfg.pathFading = 'random_phase';
cfg.minErrors = 300;
cfg.maxFrames = 12000;
cfg.minFrames = 200;
end
