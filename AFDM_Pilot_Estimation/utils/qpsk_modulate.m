function symbols = qpsk_modulate(bits)
% 单位平均符号能量的 Gray 编码 QPSK。
bits = bits(:);
if mod(numel(bits), 2) ~= 0
    error('The bit vector length must be even.');
end
symbols = ((1 - 2 * bits(1:2:end)) + 1j * (1 - 2 * bits(2:2:end))) / sqrt(2);
end
