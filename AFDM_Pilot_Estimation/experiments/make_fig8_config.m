function cfg = make_fig8_config()
% 图 8 使用第四节的 SISO 设置：N=256、QPSK、alpha_max=4。
% 估计器搜索范围为 l_max=20、Q=188，与论文的 SPA 设置一致。
cfg = default_config(256);
cfg.minErrors = 300;
cfg.maxFrames = 20000;
cfg.minFrames = 200;
end
