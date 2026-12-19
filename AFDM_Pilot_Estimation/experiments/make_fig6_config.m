function cfg = make_fig6_config()
% 图 6 参数。论文中的 SPA 估计器搜索配置的时延-多普勒范围
% l_max=20、alpha_max=4，Q=188。
% 不要通过二次物理量化缩小搜索范围，否则会消除图 6 评估的
% 虚警和漏检现象。
cfg = default_config(256);
cfg.minErrors = 300;
cfg.maxFrames = 20000;
cfg.minFrames = 200;
end
