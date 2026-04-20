<template>
  <div class="settings-container">
    
    <div class="sidebar-actions">
      <el-button type="primary" plain class="action-btn">载入默认 (Load Default)</el-button>
      <el-button type="primary" plain class="action-btn">保存设置 (Save Settings)</el-button>
      <el-button type="success" class="action-btn" style="margin-top: 20px;">生成配置文件</el-button>
    </div>

    <div class="main-form">
      <el-form label-position="top" :model="sysParams">
        <el-card shadow="never" class="setting-card">
          <template #header><span class="card-title">频段设置 (Band settings)</span></template>
          <el-row :gutter="40">
            <el-col :span="8">
              <el-form-item label="中心频率 (Central frequency) GHz">
                <el-input-number v-model="sysParams.center_freq" :step="0.1" style="width: 100%" :controls="false" />
              </el-form-item>
            </el-col>
            <el-col :span="8">
              <el-form-item label="系统带宽 (Bandwidth) MHz">
                <el-input-number v-model="sysParams.bandwidth" :step="10" style="width: 100%" :controls="false" />
              </el-form-item>
            </el-col>
            <el-col :span="8">
              <el-form-item label="子载波数量 (Number of subcarriers)">
                <el-input-number v-model="sysParams.subcarriers" :step="64" style="width: 100%" :controls="false" />
              </el-form-item>
            </el-col>
          </el-row>
        </el-card>

        <el-card shadow="never" class="setting-card">
          <template #header><span class="card-title">场景设置 (Scenario settings)</span></template>
          <el-radio-group v-model="sysParams.scenario">
            <el-radio label="UMi">UMi (城市微小区)</el-radio>
            <el-radio label="UMa">UMa (城市宏小区)</el-radio>
            <el-radio label="RMa">RMa (郊区)</el-radio>
            <el-radio label="InH">InH (室内)</el-radio>
          </el-radio-group>
        </el-card>

        <el-card shadow="never" class="setting-card">
          <template #header><span class="card-title">系统采样与时延设置 (Sampling & Delay)</span></template>
          <el-row :gutter="40">
            <el-col :span="8">
              <el-form-item label="采样率 (Sampling rate) MHz">
                <el-input-number v-model="sysParams.sampling_rate" style="width: 100%" :controls="false" />
              </el-form-item>
            </el-col>
            <el-col :span="8">
              <el-form-item label="最大多普勒频移 (Max doppler) Hz">
                <el-input-number v-model="sysParams.max_doppler" style="width: 100%" :controls="false" />
              </el-form-item>
            </el-col>
            <el-col :span="8">
              <el-form-item label="快照数 (Snapshots)">
                <el-input-number v-model="sysParams.snapshots" style="width: 100%" :controls="false" />
              </el-form-item>
            </el-col>
          </el-row>
        </el-card>
      </el-form>
    </div>

    <div class="right-panel">
      <el-card shadow="never" class="derived-panel-box">
        <template #header>
          <div class="card-header">
            <span class="panel-title">仿真物理参数概览</span>
            <el-tag type="info" size="small" effect="plain" style="border-radius: 2px;">实时解算</el-tag>
          </div>
        </template>

        <el-scrollbar max-height="650px">
          <div class="derived-stat-grid">
            <el-statistic title="总信号时长 (ms)" :value="derivedStats.duration" />
            <el-statistic title="子载波间隔 (kHz)" :value="derivedStats.subFreq" />
            <el-statistic title="最大可观测时延 (μs)" :value="derivedStats.maxDelay" />
            <el-statistic title="多径簇理论数量" :value="derivedStats.clusterCount" />
          </div>

          <div class="scenario-visual-section">
            <h4 class="section-title">三维 GBSM 空间几何信道模型</h4>
            <div class="image-wrapper">
              <el-image 
                src="/GBSM.png" 
                alt="3D GBSM Model"
                fit="contain"
                class="theory-image"
              >
                <template #error>
                  <div class="image-error">
                    <span>[等待加载 /GBSM.png]</span><br/>请确保图片已放入 public 根目录
                  </div>
                </template>
              </el-image>
            </div>

            <div class="tech-details-text">
              <div class="detail-item">
                <span class="label">当前运行场景:</span> 
                <span class="value">{{ sysParams.scenario }}</span>
              </div>
              <div class="detail-item">
                <span class="label">最大多普勒公式:</span> 
                <code class="academic-code">f_max = (v / c) × f_c</code>
              </div>
              <div class="detail-item">
                <span class="label">瞬时多普勒计算:</span> 
                <code class="academic-code">f_d = f_max × cos(θ)</code>
              </div>
            </div>
          </div>
        </el-scrollbar>
      </el-card>
    </div>

  </div>
</template>

<script setup>
import { computed } from 'vue'
import { useSimStore } from '../store/simulation' // 请确保路径正确
import { storeToRefs } from 'pinia'

// 接入中央金库
const store = useSimStore()
const { sysParams } = storeToRefs(store)

// 🌟 实时计算物理参数
const derivedStats = computed(() => {
  const fc = sysParams.value.center_freq || 0
  const bandwidth = sysParams.value.bandwidth || 0
  const samplingRate = sysParams.value.sampling_rate || 0
  const snapshots = sysParams.value.snapshots || 0
  const scenario = sysParams.value.scenario || 'UMi'
  const subcarriers = sysParams.value.subcarriers || 0

  return {
    // 时长(ms) = 快照数 / 采样率(MHz) / 1000
    duration: (samplingRate > 0) ? (snapshots / samplingRate / 1000).toFixed(4) : '--',
    // 子载波间隔(kHz) = 带宽(MHz) * 1000 / 子载波数
    subFreq: (subcarriers > 0) ? (bandwidth * 1000 / subcarriers).toFixed(1) : '--', 
    // 最大时延(μs) = 1 / 子载波带宽(MHz)
    maxDelay: (subcarriers > 0 && bandwidth > 0) ? (1000 / (bandwidth * 1000 / subcarriers)).toFixed(2) : '--',
    // 理论簇数量
    clusterCount: scenario === 'UMi' ? 12 : scenario === 'UMa' ? 20 : 6,
  }
})
</script>

<style scoped>
/* 整体布局 */
.settings-container { display: flex; gap: 20px; padding: 10px; background-color: #f5f7fa; min-height: calc(100vh - 80px); }
.sidebar-actions { width: 160px; display: flex; flex-direction: column; gap: 10px; }
.action-btn { margin-left: 0 !important; border-radius: 2px;}
.main-form { flex: 2; min-width: 550px; }
.right-panel { flex: 1.2; min-width: 380px; }

/* 左侧表单卡片 */
.setting-card { margin-bottom: 20px; border: none; box-shadow: 0 1px 3px rgba(0,0,0,0.05); border-radius: 4px; }
.card-title { color: #303133; font-weight: 600; font-size: 14px; border-left: 3px solid #409eff; padding-left: 8px;}
:deep(.el-form-item__label) { color: #606266; font-size: 13px; padding-bottom: 4px; }
:deep(.el-input__inner) { text-align: left; font-family: 'Consolas', monospace; color: #409EFF; font-weight: bold;}

/* 右侧衍生面板 */
.derived-panel-box { border: none; box-shadow: 0 1px 3px rgba(0,0,0,0.05); border-radius: 4px; height: 100%; background-color: #fff;}
.card-header { display: flex; justify-content: space-between; align-items: center; }
.panel-title { font-weight: 600; color: #303133; font-size: 14px; border-left: 3px solid #67C23A; padding-left: 8px;}

/* A. 纯净数据网格 */
.derived-stat-grid { display: grid; grid-template-columns: repeat(2, 1fr); gap: 20px; padding: 15px 5px 25px 5px; border-bottom: 1px solid #ebeef5; margin-bottom: 20px;}
:deep(.el-statistic__title) { color: #909399; font-size: 12px; margin-bottom: 6px; }
:deep(.el-statistic__value) { color: #303133; font-size: 22px; font-weight: 600; font-family: 'Consolas', monospace; }

/* B. 原理图区域 */
.section-title { font-size: 13px; color: #303133; margin: 0 0 15px 0; font-weight: 600; }
.image-wrapper { width: 100%; height: 240px; background-color: #fafafa; border: 1px solid #ebeef5; display: flex; justify-content: center; align-items: center; padding: 10px; box-sizing: border-box;}
.theory-image { width: 100%; height: 100%; mix-blend-mode: multiply; }
.image-error { color: #909399; font-size: 12px; text-align: center; line-height: 1.8; }

/* C. 底部学术细节 */
.tech-details-text { margin-top: 20px; font-size: 12px; line-height: 2; }
.detail-item { display: flex; justify-content: space-between; align-items: center; border-bottom: 1px dashed #ebeef5; padding-bottom: 8px; margin-bottom: 8px;}
.label { color: #909399; }
.value { color: #303133; font-weight: 500; }
.academic-code { font-family: 'Consolas', 'Courier New', monospace; color: #e6a23c; background-color: #fdf6ec; padding: 2px 6px; border-radius: 2px; font-size: 12px; letter-spacing: 0.5px;}
</style>