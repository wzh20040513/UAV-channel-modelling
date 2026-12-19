function [Hhat, estimate] = estimate_spa_mpa(yTrain, cfg, pilotPositions, pilotAmplitude, noiseVar, threshold, fusion)
% 门限/映射表估计器（表 I），推广到任意导频位置。
% 低门限使用 'and' 融合，高门限使用 'or' 融合。
if nargin < 8
    fusion = 'and';
end
numPilots = numel(pilotPositions);
candidateCount = (cfg.lMax + 1) * (2 * cfg.alphaMax + 1);
candidateGains = zeros(candidateCount, numPilots);
detected = false(candidateCount, numPilots);
delays = zeros(candidateCount, 1);
dopplers = zeros(candidateCount, 1);
twoNc1 = round(2 * cfg.N * cfg.c1);
index = 0;

for l = 0:cfg.lMax
    for alpha = -cfg.alphaMax:cfg.alphaMax
        index = index + 1;
        delays(index) = l;
        dopplers(index) = alpha;
        location = alpha + twoNc1 * l;
        for k = 1:numPilots
            q = pilotPositions(k);
            p = mod(q - location, cfg.N);
            phase = 2 * pi / cfg.N * (cfg.N * cfg.c1 * l^2 - q * l + ...
                cfg.N * cfg.c2 * (q^2 - p^2));
            candidateGains(index, k) = yTrain(p + 1) / (pilotAmplitude * exp(1j * phase));
            detected(index, k) = abs(yTrain(p + 1))^2 / noiseVar > threshold;
        end
    end
end

switch lower(fusion)
    case 'and'
        keep = all(detected, 2);
    case 'or'
        keep = any(detected, 2);
    otherwise
        error("fusion must be 'and' or 'or'.");
end

gains = zeros(sum(keep), 1);
kept = find(keep);
for k = 1:numel(kept)
    % MPA 只对通过检测的导频观测求平均；SPA 只有一个观测。
    observations = candidateGains(kept(k), detected(kept(k), :));
    gains(k) = mean(observations);
end
Hhat = effective_channel(cfg.N, cfg.c1, cfg.c2, delays(keep), dopplers(keep), gains);
estimate.delays = delays(keep);
estimate.dopplers = dopplers(keep);
estimate.gains = gains;
estimate.detectedMask = detected;
end
