function xHat = lmmse_detector(y, H, noiseVar, symbolEnergy, maxIterations, tolerance)
% 线性 MMSE 检测器，假设 DAFT 域符号为独立同分布的 QPSK 符号。
if nargin < 4
    symbolEnergy = 1;
end
if issparse(H)
    identity = speye(size(H, 2));
else
    identity = eye(size(H, 2));
end
A = H' * H + (noiseVar / symbolEnergy) * identity;
b = H' * y;
if nargin >= 5 && ~isempty(maxIterations)
    if nargin < 6 || isempty(tolerance), tolerance = 1e-3; end
    [xHat, flag] = pcg(A, b, tolerance, maxIterations);
    if flag ~= 0
        xHat = A \ b;
    end
else
    xHat = A \ b;
end
end
