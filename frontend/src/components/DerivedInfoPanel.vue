<template>
  <el-card shadow="always" class="derived-panel-box">
    <template #header>
      <div class="card-header">
        <span style="font-weight: bold; color: #409EFF;">📡 仿真概览与衍生参数</span>
        <el-tag type="info" size="small">实时计算</el-tag>
      </div>
    </template>

    <el-scrollbar max-height="400px">
      <div class="derived-stat-grid">
        <el-statistic title="总信号时长 (ms)" :value="derivedStats.duration">
          <template #prefix>⏱️</template>
        </el-statistic>
        <el-statistic title="单个子载波带宽 (kHz)" :value="derivedStats.subFreq">
          <template #prefix>📶</template>
        </el-statistic>
        <el-statistic title="最大可观测时延 (μs)" :value="derivedStats.maxDelay">
          <template #prefix>⏳</template>
        </el-statistic>
        <el-statistic title="场景多径簇数量" :value="derivedStats.clusterCount">
          <template #prefix>🧬</template>
        </el-statistic>
      </div>

      <div class="scenario-visual-section">
        <h4 class="section-title">信道传播场景概览 (Channel Scenario Overview)</h4>
        <div style="display: flex; align-items: flex-start; gap: 15px;">
          <div class="tech-details-text">
            <span style="color: #67C23A; font-weight: bold;">当前运行场景:</span> {{ derivedStats.scenario }} <br/>
            <span style="color: #999">多普勒频移核心公式:</span><br/>
            <code style="color: #E6A23C; background: #f4f4f5; padding: 2px 6px; border-radius: 4px;">f_d = (v_r / c) * f_c</code><br/>
            <span style="color: #999">理论快衰落点数:</span> 1024
          </div>
        </div>
      </div>

      <div class="history-section">
        <h4 class="section-title">近期仿真历史</h4>
        <el-table :data="(simStore.runHistory || []).slice(0, 3)" size="small" border stripe empty-text="暂无仿真记录 (No records)">
          <el-table-column prop="time" label="运行时间" width="140" />
          <el-table-column prop="freq" label="载频" width="70" />
          <el-table-column prop="scenario" label="场景" />
        </el-table>
      </div>
    </el-scrollbar>
  </el-card>
</template>

<script setup>
import { computed } from 'vue'
// 🌟 修复引用的 store 名称，与你的 SystemSettings 保持完全一致
import { useSimStore } from '../store/simulation'

const simStore = useSimStore()

// 🌟 精准对接你的 sysParams 对象，实时计算物理参数
const derivedStats = computed(() => {
  // 防御性编程：确保 sysParams 存在
  const params = simStore.sysParams || {}

  const fc = params.center_freq || 0
  const bandwidth = params.bandwidth || 0
  const samplingRate = params.sampling_rate || 0
  const snapshots = params.snapshots || 0
  const scenario = params.scenario || 'UMi'
  const subcarriers = params.subcarriers || 0

  return {
    scenario: scenario,
    // 时长(ms) = 快照数 / 采样率(MHz) / 1000
    duration: (samplingRate > 0) ? (snapshots / samplingRate / 1000).toFixed(4) : '--',
    // 子载波带宽(kHz) = 带宽(MHz) * 1000 / 子载波数
    subFreq: (subcarriers > 0) ? (bandwidth * 1000 / subcarriers).toFixed(1) : '--', 
    // 最大时延(μs) = 1 / 带宽(MHz) / 子载波数
    maxDelay: (subcarriers > 0 && bandwidth > 0) ? (1 / (bandwidth / subcarriers)).toFixed(2) : '--',
    clusterCount: scenario === 'UMi' ? 12 : scenario === 'UMa' ? 20 : 6,
  }
})
</script>

<style scoped>
/* 这里稍微调整了一下颜色，以适配你浅色的整体 UI 风格 */
.derived-panel-box { margin-top: 0px; border-radius: 8px; border: 1px solid #e4e7ed; box-shadow: 0 2px 12px 0 rgba(0,0,0,0.05); }
.card-header { display: flex; justify-content: space-between; align-items: center; }
.derived-stat-grid { display: grid; grid-template-columns: repeat(2, 1fr); gap: 15px; margin-bottom: 25px; padding: 10px; background-color: #f8f9fa; border-radius: 6px; }
.section-title { font-size: 14px; color: #333; margin: 15px 0 10px 0; border-left: 4px solid #409EFF; padding-left: 8px; font-weight: bold; }
.tech-details-text { font-size: 13px; line-height: 1.8; color: #666; }
:deep(.el-statistic__title) { color: #888; font-size: 12px; }
:deep(.el-statistic__value) { color: #409EFF; font-size: 18px; font-weight: bold; }
</style>