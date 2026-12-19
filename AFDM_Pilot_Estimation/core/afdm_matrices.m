function [A, AH] = afdm_matrices(N, c1, c2)
% A 将时域采样映射到 DAFT 域；AH 是 IDAFT 矩阵。
n = (0:N-1).';
F = exp(-1j * 2 * pi / N * (n * n.')) / sqrt(N);
Lambda1 = diag(exp(-1j * 2 * pi * c1 * n.^2));
Lambda2 = diag(exp(-1j * 2 * pi * c2 * n.^2));
A = Lambda2 * F * Lambda1;
AH = A';
end
