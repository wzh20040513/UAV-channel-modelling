<template>
  <div class="results-panel-container">
    <div class="results-main">
      <div class="results-sidebar">
        <el-card shadow="never" class="sidebar-card">
          <div class="card-title">模型控制与仿真运行</div>
          
          <div class="control-section">
            <div style="margin-bottom: 15px;">
              <div class="param-label">仿真物理环境 (Scenario):</div>
              <el-select v-model="simStore.currentScenario" size="default" style="width: 100%;">
                <el-option label="无人机-城市微蜂窝 (UAV-UMi)" value="sub-6 GHz_UAV-UMi_LoS" />
                <el-option label="无人机-城市宏蜂窝 (UAV-UMa)" value="sub-6 GHz_UAV-UMa_LoS" />
                <el-option label="无人机-乡村环境 (UAV-RMa)" value="sub-6 GHz_UAV-RMa_LoS" />
                <el-option label="传统地面-城市宏蜂窝 (Ground-UMa)" value="sub-6 GHz_UMa_LoS" />
              </el-select>
            </div>

            <div style="margin-bottom: 15px;">
              <div class="param-label">底层信道算法 (Algorithm):</div>
              <el-radio-group v-model="simStore.currentAlgorithm" size="default" style="width: 100%; display: flex;">
                <el-radio-button value="6GPCM" style="flex: 1; text-align: center;">6GPCM</el-radio-button>
                <el-radio-button value="3GPP" style="flex: 1; text-align: center;">3GPP</el-radio-button>
              </el-radio-group>
            </div>

            <div style="margin-bottom: 15px;">
              <div class="param-label">载波频率 (GHz):</div>
              <el-input-number v-model="simStore.sysParams.center_freq" :min="0.1" :max="100" :step="0.1" style="width: 100%;" />
            </div>

            <div style="margin-bottom: 20px;">
              <div class="param-label">无人机接收端速度 (m/s):</div>
              <el-input-number v-model="simStore.rxWaypoints[0].velocity" :min="0" :max="300" :step="5" style="width: 100%;" />
            </div>

            <el-button 
              type="primary" 
              class="run-button" 
              :loading="simStore.isLoading" 
              @click="handleRunSimulation"
            >
              {{ simStore.isLoading ? '正在执行解算...' : '运行仿真 (Run)' }}
            </el-button>

            <el-button 
              v-if="simStore.hasResult"
              type="success" 
              plain
              class="run-button" 
              style="margin-top: 10px; margin-left: 0;"
              @click="goToVisualPage"
            >
              前往3D数字孪生演示
            </el-button>
          </div>

          <div class="save-params-section">
            <div class="sub-title">选择要保存的参数 (Save options)</div>
            <el-checkbox v-model="checkAll" :indeterminate="isIndeterminate" @change="handleCheckAllChange">
              <span style="font-weight: bold;">全部 (All)</span>
            </el-checkbox>
            <el-checkbox-group v-model="savedParams" @change="handleCheckedParamsChange" class="checkbox-list">
              <el-checkbox v-for="param in paramOptions" :key="param.value" :label="param.value">
                <span class="checkbox-text" :title="param.label">{{ param.label }}</span>
              </el-checkbox>
            </el-checkbox-group>
          </div>
        </el-card>
      </div>

      <div class="results-display-container">
        <div class="results-display">
          <el-empty 
            v-if="!simStore.hasResult" 
            description="系统已就绪，请配置左侧参数并运行仿真" 
            :image-size="200"
          />
          
          <div v-if="simStore.hasResult" class="chart-grid">
            <div ref="chartPL" class="chart-box"></div>
            <div ref="chartTACF" class="chart-box"></div>
            <div ref="chartPSD" class="chart-box"></div>
            <div ref="chartDS" class="chart-box"></div>
            <div ref="chartLCR" class="chart-box"></div>
            <div ref="chartAoA" class="chart-box"></div>
          </div>
        </div>

        <div class="bottom-action-bar" v-if="simStore.hasResult">
          <el-button type="primary" class="action-btn" @click="handleAction('display')">
            检查和显示所有参数配置<br><span class="btn-en">Display all parameters</span>
          </el-button>
          <el-button type="primary" class="action-btn" @click="handleAction('analyze')">
            信道统计特性分析<br><span class="btn-en">Analyze</span>
          </el-button>
          <el-button type="primary" class="action-btn" @click="handleAction('optimize')">
            信道模型参数优化 (试用)<br><span class="btn-en">Parameter optimization (trial)</span>
          </el-button>
        </div>
      </div>
    </div>
  </div>
</template>

<script setup>
import { ref, nextTick, onBeforeUnmount, onMounted } from 'vue'
import { ElMessage } from 'element-plus'
import * as echarts from 'echarts/core'
import { LineChart, ScatterChart } from 'echarts/charts'
import { GridComponent, PolarComponent, TitleComponent, TooltipComponent } from 'echarts/components'
import { CanvasRenderer } from 'echarts/renderers'
import axios from 'axios'
import { useSimulationStore } from '../store/simulation'

echarts.use([
  CanvasRenderer,
  GridComponent,
  LineChart,
  PolarComponent,
  ScatterChart,
  TitleComponent,
  TooltipComponent,
])

const simStore = useSimulationStore()

// DOM Refs
const chartPL = ref(null)
const chartTACF = ref(null)
const chartPSD = ref(null)
const chartDS = ref(null)
const chartLCR = ref(null)
const chartAoA = ref(null)
let instances = []

// 🌟 状态控制：选择要保存的参数
const checkAll = ref(false)
const isIndeterminate = ref(false)
const savedParams = ref([])

// 参数配置列表
const paramOptions = [
  { label: '大尺度参数 (Large scale parameters)', value: 'large_scale' },
  { label: '发射端运动轨迹信息 (Tx track info)', value: 'tx_track' },
  { label: '接收端运动轨迹信息 (Rx track info)', value: 'rx_track' },
  { label: '小尺度衰落信道冲激响应矩阵 (CIR matrix)', value: 'cir_matrix' },
  { label: '小尺度衰落信道转移矩阵 (Transfer matrix)', value: 'transfer_matrix' },
  { label: '子径时延 (Sub-path delay)', value: 'sub_path_delay' },
  { label: '散射体位置信息 (Scatterers positions)', value: 'scatterers_pos' },
  { label: '波束域结果 (Beam domain results)', value: 'beam_domain' }
]

const handleCheckAllChange = (val) => {
  savedParams.value = val ? paramOptions.map(p => p.value) : []
  isIndeterminate.value = false
}

const handleCheckedParamsChange = (value) => {
  const checkedCount = value.length
  checkAll.value = checkedCount === paramOptions.length
  isIndeterminate.value = checkedCount > 0 && checkedCount < paramOptions.length
}

// 🌟 底部操作按钮占位函数
const handleAction = (type) => {
  if (type === 'display') {
    ElMessage.info('正在拉取系统底层参数清单...')
  } else if (type === 'analyze') {
    ElMessage.success('统计分析模块已唤醒，准备绘制拓展图表...')
  } else if (type === 'optimize') {
    ElMessage.warning('参数优化引擎 (试用版) 启动中...')
  }
}

const handleResize = () => {
  instances.forEach(i => i?.resize())
}
window.addEventListener('resize', handleResize)

onMounted(() => {
  if (simStore.hasResult) {
    nextTick(() => renderAllCharts(simStore.rawResult))
  }
})

onBeforeUnmount(() => {
  window.removeEventListener('resize', handleResize)
  instances.forEach(i => i?.dispose())
})

const handleRunSimulation = async () => {
  if (simStore.isLoading) return
  simStore.startLoading()

  try {
    let finalScenarioName = simStore.currentScenario
    if (simStore.currentAlgorithm === '3GPP') {
      finalScenarioName += '_3GPP'
    }

    const payload = simStore.getAllParamsForPython()
    payload.system.scenario = finalScenarioName
    
    // 🌟 可以在此把保存参数的勾选传给后端：
    // payload.exportOptions = savedParams.value

    const response = await axios.post('http://127.0.0.1:8000/api/run-simulation', payload)
    const data = response.data

    if (data.status === 'success') {
      simStore.setResult(data)
      ElMessage.success('计算完毕，物理特性已同步。')
      nextTick(() => renderAllCharts(data))
    } else {
      simStore.isLoading = false
      ElMessage.error(data.message)
    }
  } catch (error) {
    simStore.isLoading = false
    ElMessage.error('计算服务未响应，请检查后端状态。')
  }
}

const goToVisualPage = () => {
  simStore.activeTab = 'visual'
}

// 统一的学术风图表基础配置 (保持硬核学术风格不变)
const getAcademicOption = (title, xName, yName, xData, yData, color) => ({
  backgroundColor: '#FFFFFF',
  title: { text: title, left: 'center', textStyle: { fontSize: 13, fontWeight: 'bold', color: '#333' } },
  tooltip: { trigger: 'axis', backgroundColor: 'rgba(255, 255, 255, 0.9)', textStyle: { color: '#000' }, borderWidth: 1, borderColor: '#ccc' },
  grid: { left: '12%', right: '8%', bottom: '15%', top: '20%' },
  xAxis: {
    type: 'category', name: xName, nameLocation: 'middle', nameGap: 25,
    data: xData.map(v => Number(v).toFixed(2)),
    axisLine: { lineStyle: { color: '#333', width: 1.5 } }, axisTick: { show: true, lineStyle: { color: '#333' } },
    axisLabel: { color: '#333', fontSize: 11 }, splitLine: { show: false }
  },
  yAxis: {
    type: 'value', name: yName, scale: true,
    axisLine: { show: true, lineStyle: { color: '#333', width: 1.5 } }, axisTick: { show: true },
    axisLabel: { color: '#333', fontSize: 11 }, splitLine: { show: true, lineStyle: { type: 'dashed', color: '#E0E0E0' } }
  },
  series: [{ type: 'line', data: yData, symbol: 'none', lineStyle: { width: 1.8, color: color }, areaStyle: null }]
})

const renderAllCharts = (data) => {
  instances.forEach(i => i?.dispose())
  instances = []

  const initLine = (dom, title, xName, yName, x, y, color) => {
    if (!dom) return
    const inst = echarts.init(dom)
    inst.setOption(getAcademicOption(title, xName, yName, x, y, color))
    instances.push(inst)
  }

  initLine(chartPL.value, 'Path Loss (大尺度路径损耗)', 'Distance (m)', 'Loss (dB)', data.dist_x, data.pl_y, '#0072BD')
  initLine(chartTACF.value, 'TACF (时间自相关函数)', 'Lag (s)', 'Normalized Amp', data.tacf_x, data.tacf_y, '#2E7D32')
  initLine(chartPSD.value, 'Doppler PSD (多普勒功率谱密度)', 'Freq (Hz)', 'Power (dB)', data.psd_x, data.psd_y, '#C62828')
  initLine(chartDS.value, 'Spread CDF (多普勒扩展累积分布)', 'Spread Value', 'CDF', data.ds_x, data.ds_y, '#FF8F00')
  initLine(chartLCR.value, 'LCR (电平穿透率统计)', 'Threshold', 'Crossing Rate', data.lcr_x, data.lcr_y, '#37474F')

  if (chartAoA.value && data.aoa_data) {
    const inst = echarts.init(chartAoA.value)
    const polarData = data.aoa_data.angles.map((angle, idx) => [data.aoa_data.powers[idx], angle])
    inst.setOption({
      backgroundColor: '#FFF',
      title: { text: 'AoA Radar (空间多径扫描图)', left: 'center', textStyle: { fontSize: 13, color: '#333' } },
      polar: { center: ['50%', '55%'] },
      angleAxis: { type: 'value', startAngle: 0, axisLine: { lineStyle: { color: '#333' } } },
      radiusAxis: { min: 0, axisLabel: { fontSize: 9 }, splitLine: { lineStyle: { type: 'dashed' } } },
      series: [{ coordinateSystem: 'polar', type: 'scatter', symbolSize: 4, data: polarData, itemStyle: { color: '#6A1B9A' } }]
    })
    instances.push(inst)
  }
}
</script>

<style scoped>
.results-panel-container { 
  display: flex; flex-direction: column; height: 100%; padding: 15px; background-color: #f0f2f5; box-sizing: border-box; 
}
.results-main { display: flex; flex: 1; gap: 15px; min-height: 0; }

/* 侧边栏整体样式 */
.results-sidebar { width: 320px; display: flex; flex-direction: column; }
.sidebar-card { 
  border: 1px solid #dcdfe6; border-radius: 4px; display: flex; flex-direction: column; height: 100%;
}
:deep(.el-card__body) { 
  display: flex; flex-direction: column; height: 100%; padding: 15px; box-sizing: border-box; 
}

/* 控制区域 */
.control-section { flex-shrink: 0; border-bottom: 1px dashed #ebeef5; padding-bottom: 15px; margin-bottom: 15px; }
.param-label { font-size: 13px; font-weight: bold; color: #333; margin-bottom: 8px; }
.card-title { color: #000; font-size: 15px; font-weight: bold; margin-bottom: 15px; padding-bottom: 10px; border-bottom: 2px solid #409EFF; }
.run-button { width: 100%; height: 38px; font-weight: bold; border-radius: 4px; }

/* 参数保存勾选区域（带滚动条） */
.save-params-section { flex: 1; overflow-y: auto; padding-right: 5px; }
.sub-title { font-size: 13px; font-weight: bold; color: #fff; background-color: #409EFF; padding: 6px 10px; border-radius: 4px; margin-bottom: 10px; }
.checkbox-list { display: flex; flex-direction: column; gap: 4px; margin-left: 10px; margin-top: 5px; }
.checkbox-text { font-size: 12px; color: #606266; white-space: normal; line-height: 1.4; display: inline-block; vertical-align: middle; width: 220px;}
:deep(.el-checkbox) { height: auto; display: flex; align-items: flex-start; margin-bottom: 6px; }
:deep(.el-checkbox__input) { margin-top: 3px; }

/* 图表与底部操作区容器 */
.results-display-container { flex: 1; display: flex; flex-direction: column; gap: 10px; min-width: 0; }
.results-display { flex: 1; background-color: white; border: 1px solid #dcdfe6; border-radius: 4px; padding: 15px; overflow-y: auto; }

/* 图表网格 */
.chart-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 15px; }
.chart-box { width: 100%; height: 260px; border: 1px solid #e0e0e0; padding: 10px; box-sizing: border-box; background-color: #fff; }

/* 底部功能按钮横条 */
.bottom-action-bar {
  display: flex; gap: 15px; height: 50px; flex-shrink: 0;
}
.action-btn {
  flex: 1; height: 100%; border-radius: 4px; font-size: 14px; font-weight: bold; display: flex; flex-direction: column; justify-content: center; line-height: 1.2;
}
.btn-en { font-size: 11px; font-weight: normal; opacity: 0.8; margin-top: 2px; }

/* 定制滚动条外观，显得更精致 */
::-webkit-scrollbar { width: 6px; }
::-webkit-scrollbar-thumb { background-color: #c0c4cc; border-radius: 3px; }
::-webkit-scrollbar-track { background-color: #f0f2f5; }
</style>
