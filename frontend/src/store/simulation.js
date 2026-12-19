import { defineStore } from 'pinia'
import { ref, computed } from 'vue'

export const useSimulationStore = defineStore('simulation', () => {
  
  // ====================================================
  // 🔽 你的原版心血：系统配置与输入参数状态
  // ====================================================
  const sysParams = ref({
    center_freq: 4.85,
    bandwidth: 100,
    subcarriers: 256,
    scenario: 'UMi', 
    sampling_rate: 122.88,
    max_doppler: 1,
    snapshots: 1000
  })

  const antennaList = ref([
    {
      name: 'UAV_Tx_Array',
      role: 'Tx',
      type: 'UPA',
      elements_row: 4,
      elements_col: 4,
      spacing_row: 0.5,
      spacing_col: 0.5,
      polarization: 'vertical',
      pattern_file: '',
      rot_x: 0,
      rot_y: 0,
      rot_z: 45,
    },
    {
      name: 'UAV_Rx_Array',
      role: 'Rx',
      type: 'ULA',
      elements_row: 1,
      elements_col: 2,
      spacing_row: 0.5,
      spacing_col: 0.5,
      polarization: 'vertical',
      pattern_file: '',
      rot_x: 0,
      rot_y: 0,
      rot_z: 30,
    },
  ])

  const globalTrack = ref({ duration: 10, sampling_rate: 1000 })
  const txTrackType = ref('linear')
  const txWaypoints = ref([{ time: 0, x: 0, y: 0, z: 100, velocity: 20 }])
  const rxTrackType = ref('stationary')
  const rxWaypoints = ref([{ x: 1000, y: 0, z: 1.5, velocity: 0 }])

  // ====================================================
  // 🔽 🌟 交互界面控制与结果状态
  // ====================================================
  
  // 🎯 核心遥控器：控制 App.vue 当前显示哪个 Tab
  const activeTab = ref('system') // 默认停留在“系统设置”页

  const currentScenario = ref('sub-6 GHz_UMa_LoS')
  const currentAlgorithm = ref('6GPCM')

  // 核心结果存储
  const rawResult = ref(null) 
  const isLoading = ref(false) 

  // ====================================================
  // 🔽 🌟 Getters (计算属性)
  // ====================================================
  const hasResult = computed(() => rawResult.value !== null)
  const rxPosHistory = computed(() => rawResult.value?.rx_pos_history || [])
  const aoaPropagation = computed(() => rawResult.value?.aoa_data || null)

  // ====================================================
  // 🔽 Actions (操作数据的方法)
  // ====================================================

  const getAllParamsForPython = () => {
    return {
      system: sysParams.value,
      antennas: antennaList.value,
      tracks: {
        global: globalTrack.value,
        tx_type: txTrackType.value,
        tx_points: txWaypoints.value,
        rx_type: rxTrackType.value,
        rx_points: rxWaypoints.value
      }
    }
  }

  const setResult = (data) => {
    rawResult.value = data
    isLoading.value = false
  }

  const startLoading = () => {
    rawResult.value = null
    isLoading.value = true
  }

  // ====================================================
  // 🔽 暴露给 Vue 组件
  // ====================================================
  return { 
    sysParams, antennaList, globalTrack, txTrackType, txWaypoints, rxTrackType, rxWaypoints, 
    getAllParamsForPython,
    
    // 把 activeTab 和其他新状态暴露出去
    activeTab, currentScenario, currentAlgorithm, rawResult, isLoading,
    
    hasResult, rxPosHistory, aoaPropagation, setResult, startLoading
  }
}) // <--- 就是这里，刚才可能不小心把这个闭合括号给搞丢了！

// 👇 终极兼容补丁：兼容你以前写的老页面 (SystemSettings 等)
export const useSimStore = useSimulationStore
