function H = otfs_effective_channel(M, N, delays, dopplers, gains)
% M×N 网格上的整数时延-多普勒 OTFS 信道（理想 CSI 情况）。
% 使用按列排列的向量化方式：时延索引优先变化。
MN = M * N;
rows = repmat((1:MN).', numel(gains), 1);
cols = zeros(MN*numel(gains), 1);
values = zeros(MN*numel(gains), 1);
out = (0:MN-1).';
outDelay = mod(out, M);
outDoppler = floor(out / M);
for tap = 1:numel(gains)
    inDelay = mod(outDelay - delays(tap), M);
    inDoppler = mod(outDoppler - dopplers(tap), N);
    slot = (tap-1)*MN + (1:MN);
    cols(slot) = inDelay + M*inDoppler + 1;
    values(slot) = gains(tap) * exp(1j * 2*pi * dopplers(tap) * inDelay / MN);
end
H = sparse(rows, cols, values, MN, MN);
end
