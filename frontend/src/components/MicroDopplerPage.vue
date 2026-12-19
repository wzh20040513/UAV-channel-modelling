<template>
  <div class="micro-page">
    <div class="micro-header">
      <div>
        <div class="micro-title">无人机微多普勒对比参数页</div>
        <div class="micro-subtitle">含微多普勒 / 不含微多普勒 信道建模结果对比</div>
      </div>
      <div class="micro-actions">
        <el-button type="primary" plain @click="goBack">返回仿真工作台</el-button>
      </div>
    </div>

    <el-empty
      v-if="!hasMicroData"
      description="暂无对比数据，请先在仿真结果页运行一次仿真。"
      :image-size="180"
    />

    <template v-else>
      <div class="metrics-grid">
        <el-card shadow="never" class="metric-card">
          <el-statistic title="含微多普勒峰值 (dB)" :value="metrics.peak_with_db" />
        </el-card>
        <el-card shadow="never" class="metric-card">
          <el-statistic title="无微多普勒峰值 (dB)" :value="metrics.peak_without_db" />
        </el-card>
        <el-card shadow="never" class="metric-card">
          <el-statistic title="峰值差 (dB)" :value="metrics.peak_delta_db" />
        </el-card>
        <el-card shadow="never" class="metric-card">
          <el-statistic title="能量比" :value="metrics.energy_ratio_linear" />
        </el-card>
      </div>

      <div class="charts-grid">
        <div ref="chartPsdCompare" class="chart-box"></div>
        <div ref="chartDelta" class="chart-box"></div>
        <div ref="chartMetricBars" class="chart-box"></div>
        <div ref="chartAlgoFiles" class="chart-box"></div>
      </div>
    </template>
  </div>
</template>

<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useSimulationStore } from '../store/simulation'
import * as echarts from 'echarts/core'
import { LineChart, BarChart } from 'echarts/charts'
import { GridComponent, TitleComponent, TooltipComponent, LegendComponent } from 'echarts/components'
import { CanvasRenderer } from 'echarts/renderers'

echarts.use([
  CanvasRenderer,
  GridComponent,
  TitleComponent,
  TooltipComponent,
  LegendComponent,
  LineChart,
  BarChart,
])

const router = useRouter()
const simStore = useSimulationStore()

const chartPsdCompare = ref(null)
const chartDelta = ref(null)
const chartMetricBars = ref(null)
const chartAlgoFiles = ref(null)
let chartInstances = []

const microCompare = computed(() => simStore.rawResult?.micro_doppler_compare || null)
const metrics = computed(() => {
  return (
    microCompare.value?.metrics || {
      peak_with_db: 0,
      peak_without_db: 0,
      peak_delta_db: 0,
      ripple_rms_db: 0,
      energy_ratio_linear: 1,
    }
  )
})
const algoFiles = computed(() => simStore.rawResult?.micro_doppler_algorithm_files || [])

const hasMicroData = computed(() => {
  const withMicro = microCompare.value?.with_micro
  return Array.isArray(withMicro?.fd) && withMicro.fd.length > 0
})

const goBack = () => {
  router.push('/dashboard')
}

const disposeCharts = () => {
  chartInstances.forEach((ins) => ins?.dispose())
  chartInstances = []
}

const renderCharts = () => {
  if (!hasMicroData.value) {
    disposeCharts()
    return
  }

  disposeCharts()

  const withMicro = microCompare.value.with_micro
  const withoutMicro = microCompare.value.without_micro
  const delta = microCompare.value.delta

  if (chartPsdCompare.value) {
    const ins = echarts.init(chartPsdCompare.value)
    ins.setOption({
      title: { text: '多普勒 PSD 对比', left: 'center', textStyle: { fontSize: 14 } },
      tooltip: { trigger: 'axis' },
      legend: { top: 24, data: ['含微多普勒', '不含微多普勒'] },
      grid: { left: '10%', right: '6%', top: 60, bottom: 48 },
      xAxis: { type: 'category', name: '频率 (Hz)', data: withMicro.fd.map((v) => Number(v).toFixed(2)) },
      yAxis: { type: 'value', name: 'PSD (dB)' },
      series: [
        {
          type: 'line',
          name: '含微多普勒',
          data: withMicro.psd,
          symbol: 'none',
          lineStyle: { width: 2, color: '#0f4c81' },
        },
        {
          type: 'line',
          name: '不含微多普勒',
          data: withoutMicro.psd,
          symbol: 'none',
          lineStyle: { width: 2, type: 'dashed', color: '#d1495b' },
        },
      ],
    })
    chartInstances.push(ins)
  }

  if (chartDelta.value) {
    const ins = echarts.init(chartDelta.value)
    ins.setOption({
      title: { text: '差值曲线 (含 - 无)', left: 'center', textStyle: { fontSize: 14 } },
      tooltip: { trigger: 'axis' },
      grid: { left: '10%', right: '6%', top: 44, bottom: 48 },
      xAxis: { type: 'category', name: '频率 (Hz)', data: delta.fd.map((v) => Number(v).toFixed(2)) },
      yAxis: { type: 'value', name: '差值 (dB)' },
      series: [
        {
          type: 'line',
          data: delta.psd,
          symbol: 'none',
          lineStyle: { width: 2, color: '#2a9d8f' },
          areaStyle: { color: 'rgba(42, 157, 143, 0.18)' },
        },
      ],
    })
    chartInstances.push(ins)
  }

  if (chartMetricBars.value) {
    const ins = echarts.init(chartMetricBars.value)
    ins.setOption({
      title: { text: '关键指标', left: 'center', textStyle: { fontSize: 14 } },
      tooltip: { trigger: 'axis' },
      grid: { left: '12%', right: '8%', top: 44, bottom: 40 },
      xAxis: {
        type: 'category',
        data: ['峰值差', '起伏均方根', '能量比'],
      },
      yAxis: { type: 'value' },
      series: [
        {
          type: 'bar',
          data: [
            Number(metrics.value.peak_delta_db || 0),
            Number(metrics.value.ripple_rms_db || 0),
            Number(metrics.value.energy_ratio_linear || 0),
          ],
          itemStyle: {
            color: '#f4a261',
          },
          barMaxWidth: 46,
        },
      ],
    })
    chartInstances.push(ins)
  }

  if (chartAlgoFiles.value) {
    const ins = echarts.init(chartAlgoFiles.value)
    const files = algoFiles.value.length > 0 ? algoFiles.value : ['未检索到算法文件']
    ins.setOption({
      title: { text: '已纳入对比的算法文件', left: 'center', textStyle: { fontSize: 14 } },
      tooltip: { trigger: 'item' },
      grid: { left: '2%', right: '2%', top: 50, bottom: 8, containLabel: true },
      xAxis: { type: 'value', show: false },
      yAxis: {
        type: 'category',
        data: files,
        axisLabel: {
          interval: 0,
          fontSize: 11,
        },
      },
      series: [
        {
          type: 'bar',
          data: files.map(() => 1),
          barMaxWidth: 22,
          itemStyle: { color: '#7b8f36' },
          label: { show: false },
        },
      ],
    })
    chartInstances.push(ins)
  }
}

const handleResize = () => {
  chartInstances.forEach((ins) => ins?.resize())
}

watch(
  () => simStore.rawResult,
  () => {
    nextTick(() => renderCharts())
  },
  { deep: true }
)

onMounted(() => {
  window.addEventListener('resize', handleResize)
  nextTick(() => renderCharts())
})

onBeforeUnmount(() => {
  window.removeEventListener('resize', handleResize)
  disposeCharts()
})
</script>

<style scoped>
.micro-page {
  min-height: 100vh;
  padding: 14px;
  box-sizing: border-box;
  background: linear-gradient(135deg, #edf4fb 0%, #f8fcff 60%, #e9f2fb 100%);
}

.micro-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin-bottom: 12px;
  padding: 14px 16px;
  border: 1px solid #d7e2ef;
  border-radius: 12px;
  background: rgba(255, 255, 255, 0.9);
}

.micro-title {
  font-size: 18px;
  font-weight: 700;
  color: #1f3042;
}

.micro-subtitle {
  margin-top: 2px;
  font-size: 12px;
  color: #667b94;
}

.metrics-grid {
  display: grid;
  grid-template-columns: repeat(4, minmax(160px, 1fr));
  gap: 10px;
  margin-bottom: 12px;
}

.metric-card {
  border: 1px solid #d9e4f2;
  border-radius: 10px;
}

.charts-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(280px, 1fr));
  gap: 12px;
}

.chart-box {
  height: 340px;
  border: 1px solid #d9e4f2;
  border-radius: 10px;
  background: #fff;
}

@media (max-width: 980px) {
  .metrics-grid {
    grid-template-columns: repeat(2, minmax(140px, 1fr));
  }

  .charts-grid {
    grid-template-columns: 1fr;
  }
}
</style>
