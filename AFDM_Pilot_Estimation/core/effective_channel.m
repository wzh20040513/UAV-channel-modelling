function H = effective_channel(N, c1, c2, delays, dopplers, gains)
% 根据论文公式 (4) 直接构造 H_eff。
% 每条路径包含 N 个非零元素；使用稀疏向量构造以避免 N^2 级计算量。
rows = zeros(N * numel(gains), 1);
cols = zeros(N * numel(gains), 1);
values = zeros(N * numel(gains), 1);
twoNc1 = round(2 * N * c1);
p = (0:N-1).';
for path = 1:numel(gains)
    l = delays(path);
    alpha = dopplers(path);
    location = alpha + twoNc1 * l;
    q = mod(p + location, N);
    slot = (path-1)*N + (1:N);
    phase = 2 * pi / N * (N * c1 * l^2 - q * l + N * c2 * (q.^2 - p.^2));
    rows(slot) = p + 1;
    cols(slot) = q + 1;
    values(slot) = gains(path) * exp(1j * phase);
end
H = sparse(rows, cols, values, N, N);
end
