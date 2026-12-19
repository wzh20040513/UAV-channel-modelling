# AFDM 导频辅助信道估计复现

本 MATLAB 项目实现了论文《Pilot Aided Channel Estimation for AFDM in
Doubly Dispersive Channels》（Yin 和 Tang，ICCC 2022）提出的单导频
方案（SPA）和多导频方案（MPA）信道估计器。

在 MATLAB 中运行 `run_all.m` 即可选择并执行实验。各实验生成的图像
保存在 `results/` 目录中。

## 项目结构

* `config/`：仿真参数和 EVA 信道参数配置。
* `core/`：构造 DAFT/IDAFT 矩阵及 AFDM 等效信道。
* `channel/`：生成离散 EVA 双弥散信道。
* `estimation/`：完成导频帧配置以及 SPA/MPA 门限信道估计。
* `detection/`：实现 LMMSE 检测器。
* `experiments/`：复现论文图 6 至图 11 所对应的仿真实验。
* `utils/`：QPSK 调制与解调等通用辅助函数。
* `results/`：保存实验生成的结果图。

## 仿真设计说明

代码对论文中的训练帧进行了显式建模：导频未占用的位置设为零保护区。
完成信道估计后，再生成一个统计独立的全数据 AFDM 帧，并使其通过同一
信道以统计误码率（BER）。这种设计能够避免数据与导频之间的干扰，使
BER 差异主要反映论文导频估计器的信道估计精度。

BER 实验采用 `config/default_config.m` 中由 `minErrors` 和
`maxFrames` 共同控制的自适应停止规则：达到最小误码数，或运行至最大
帧数时停止。该规则有助于减少低于 `1e-3` 的低误码率区间中的曲线抖动。
