function [xTrain, pilotPositions] = build_training_frame(cfg, numPilots, pilotAmplitude)
% 论文公式 (6)：导频占据位置 0、Q+1、2(Q+1) …… 。
if numPilots * (cfg.Q + 1) > cfg.N
    error('Too many pilots: Np*(Q+1) must not exceed N.');
end
pilotPositions = (0:numPilots-1) * (cfg.Q + 1);
xTrain = zeros(cfg.N, 1);
xTrain(pilotPositions + 1) = pilotAmplitude;
end
