<template>
  <div class="visual-panel-container">
    <div id="cesiumContainer" class="cesium-fullscreen-box"></div>
    
    <div class="vis-control-overlay">
      <el-card shadow="always" class="professional-overlay-card">
        <div class="overlay-header">
          <div class="main-title">UAV Swarm Mesh 仿真平台</div>
          <div class="sub-title anchor-group">
            <span class="anchor-icon">📍</span>
            <span class="anchor-text">九龙湖沙盘 (31.88°N, 118.82°E)</span>
          </div>
        </div>
        
        <el-divider class="slim-divider"></el-divider>

        <div class="data-section">
          <div class="section-title">分布式集群工况</div>
          <div class="status-grid">
            <div class="grid-item">
              <span class="label">集群拓扑节点:</span>
              <span class="value cyan-value">{{ droneEntities.length }} 架 UAVs</span>
            </div>
            <div class="grid-item">
              <span class="label">仿真海拔基准:</span>
              <span class="value amber-value">MSL {{ ANCHOR.alt }} m</span>
            </div>
          </div>
        </div>

        <el-divider class="slim-divider"></el-divider>

        <div class="data-section">
          <div class="section-title">Mesh 通信网络状态</div>
          <div class="status-grid">
            <div class="grid-item">
              <span class="label">通信距离阈值:</span>
              <span class="value amber-value">{{ COMM_THRESHOLD_M.toFixed(1) }} m</span>
            </div>
            <div class="grid-item">
              <span class="label">实时网络链路数:</span>
              <span class="value green-value">{{ activeLinkCount }} 条</span>
            </div>
          </div>
        </div>

        <el-divider class="slim-divider-top"></el-divider>

        <div class="overlay-footer">
          <el-button 
            type="primary" 
            size="small" 
            plain 
            class="back-btn" 
            @click="goBackToDataPage"
          >
            返回数据设置
          </el-button>
        </div>
      </el-card>
    </div>
  </div>
</template>

<script setup>
import { onMounted, onBeforeUnmount, ref, computed } from 'vue'
import * as Cesium from 'cesium'
import { useSimStore } from '../store/simulation' // 确认路径

const simStore = useSimStore()
let viewer = null
const droneEntities = ref([]) // 存储机群实体
const linkEntities = ref([]) // 存储链路实体

const goBackToDataPage = () => { simStore.activeTab = 'results' }

// 📍 1. 定义九龙湖锚点与通信阈值
const ANCHOR = { lon: 118.8211, lat: 31.8878, alt: 5 }
const COMM_THRESHOLD_M = 300.0 // Mesh 通信阈值 (米)

// 计算当前激活的链路数量 (响应式数据)
const activeLinkCount = computed(() => {
    return linkEntities.value.filter(link => link.polyline.show.getValue()).length
})

onMounted(async () => {
  // 2. 初始化带地形的局部沙盘模式 (无需私有 Token)
  viewer = new Cesium.Viewer('cesiumContainer', {
    terrainProvider: await Cesium.createWorldTerrainAsync(),
    animation: true,
    timeline: true,
    baseLayerPicker: false,
    geocoder: false,
    homeButton: false,
    infoBox: false,
    sceneModePicker: false,
    navigationHelpButton: false,
    skyBox: false, skyAtmosphere: false, fog: false // 纯净工程背景
  })

  // 隐藏底部的 Cesium Logo
  viewer.cesiumWidget.creditContainer.style.display = 'none'
  viewer.scene.backgroundColor = Cesium.Color.fromCssColorString('#0b1426') // 工程深蓝背景

  // 3. 加载 3D 城市建筑白模 (为了体现遮挡)
  try {
    const buildings = await Cesium.createOsmBuildingsAsync()
    viewer.scene.primitives.add(buildings)
  } catch (e) { console.error(e) }

  // ----------------------------------------------------
  // 🛰️ 4. 🌟 核心视觉层：生成无人机群 (Drone Swarm)
  // ----------------------------------------------------
  const start = Cesium.JulianDate.fromDate(new Date())
  const flightDuration = 20
  const stop = Cesium.JulianDate.addSeconds(start, flightDuration, new Cesium.JulianDate())

  // 定义多机运动模式 (这里为了演示手写一个简单的偏置)
  const droneConfigs = [
    { id: 'leader',   offset: [0, 0, 0],     color: Cesium.Color.CYAN, minimumPixelSize: 64 },
    { id: 'wingman_1', offset: [80, 50, 10], color: Cesium.Color.DODGERBLUE, minimumPixelSize: 48 },
    { id: 'wingman_2', offset: [-80, -50, -10], color: Cesium.Color.DODGERBLUE, minimumPixelSize: 48 },
    { id: 'scout_1',   offset: [150, 0, 30], color: Cesium.Color.LIME, minimumPixelSize: 32 },
    { id: 'scout_2',   offset: [-150, 120, -20], color: Cesium.Color.LIME, minimumPixelSize: 32 },
  ]

  droneConfigs.forEach((config) => {
    // 为每架飞机创建独立的位置采样属性
    const positionProperty = new Cesium.SampledPositionProperty()
    
    // 🌟 这里是关键：将 MATLAB 的单机轨迹作为基础，加上每架飞机的偏置 (offset)
    const points = []
    const totalSnapshots = simStore.rxPosHistory.length || 1
    
    // 如果没有真实数据，生成一个默认轨迹
    const baseTrack = (simStore.hasResult && simStore.rxPosHistory.length > 0) ? simStore.rxPosHistory : [[0,0,50],[100,100,60],[0,200,50]];

    baseTrack.forEach((pos, index) => {
        // 加上分布式偏置
        const localX = pos[0] + config.offset[0]
        const localY = pos[1] + config.offset[1]
        const localZ = pos[2] + config.offset[2]

        // 经纬度换算
        const lon = ANCHOR.lon + (localX / 95000.0)
        const lat = ANCHOR.lat + (localY / 111000.0)
        const alt = Math.max(1, ANCHOR.alt + localZ) // 防止飞入地底

        const time = Cesium.JulianDate.addSeconds(start, (index / totalSnapshots) * flightDuration, new Cesium.JulianDate())
        const position = Cesium.Cartesian3.fromDegrees(lon, lat, alt)
        
        positionProperty.addSample(time, position)
        points.push(position)
    })

    // 创建无人机实体
    const entity = viewer.entities.add({
        id: config.id,
        position: positionProperty,
        orientation: new Cesium.VelocityOrientationProperty(positionProperty),
        model: { uri: '/my_drone.glb', minimumPixelSize: config.minimumPixelSize, maximumScale: 100 },
        // 挂载一个数据标签
        label: {
            text: `UAV-${config.id.toUpperCase()}`,
            font: '12px monospace',
            fillColor: config.color,
            pixelOffset: new Cesium.Cartesian2(0, -50),
            showBackground: true
        }
    })
    droneEntities.value.push(entity)
  })

  // ----------------------------------------------------
  // ⚡ 5. 🌟 绝杀视觉层：动态 Mesh 链路 (Dynamic Mesh Links)
  // ----------------------------------------------------
  // 两两配对生成潜在链路
  for (let i = 0; i < droneEntities.value.length; i++) {
    for (let j = i + 1; j < droneEntities.value.length; j++) {
        const uav1 = droneEntities.value[i]
        const uav2 = droneEntities.value[j]

        viewer.entities.add({
            name: `Mesh_Link_${uav1.id}_${uav2.id}`,
            polyline: {
                positions: new Cesium.CallbackProperty(() => {
                    const now = viewer.clock.currentTime
                    const p1 = uav1.position.getValue(now)
                    const p2 = uav2.position.getValue(now)
                    if (!p1 || !p2) return []
                    return [p1, p2]
                }, false),
                width: new Cesium.CallbackProperty(() => {
                    const now = viewer.clock.currentTime
                    const p1 = uav1.position.getValue(now)
                    const p2 = uav2.position.getValue(now)
                    if (!p1 || !p2) return 0
                    // 🌟 动态线宽：距离越远线越细
                    const dist = Cesium.Cartesian3.distance(p1, p2)
                    return dist > COMM_THRESHOLD_M ? 0 : 3
                }, false),
                material: new Cesium.PolylineGlowMaterialProperty({
                    glowPower: 0.2,
                    color: new Cesium.CallbackProperty(() => {
                        const now = viewer.clock.currentTime
                        const p1 = uav1.position.getValue(now)
                        const p2 = uav2.position.getValue(now)
                        if (!p1 || !p2) return Cesium.Color.TRANSPARENT
                        
                        // 🌟 核心解算：计算距离与建筑遮挡（这需要底层算法支持，这里做个视觉演示）
                        const dist = Cesium.Cartesian3.distance(p1, p2)
                        
                        // 1. 距离判断
                        if (dist > COMM_THRESHOLD_M) return Cesium.Color.TRANSPARENT; 
                        
                        // 2. 模拟遮挡：如果 z 坐标低于 30米，且距离较远，假设被建筑挡住
                        if ((p1.z + p2.z)/2 < 30 && dist > 150) return Cesium.Color.RED.withAlpha(0.3); // 遮挡变红
                        
                        return Cesium.Color.LIME.withAlpha(0.6 + (1 - dist/COMM_THRESHOLD_M) * 0.4); // 信号强变绿
                    }, false)
                })
            }
        })
        linkEntities.value.push(viewer.entities.getById(`Mesh_Link_${uav1.id}_${uav2.id}`))
    }
  }

  // 配置时间轴范围
  viewer.clock.startTime = start.clone()
  viewer.clock.stopTime = stop.clone()
  viewer.clock.currentTime = start.clone()
  viewer.clock.clockRange = Cesium.ClockRange.LOOP_STOP 

  // 6. 镜头聚焦九龙湖场景，并追踪长机 (Leader)
  viewer.camera.flyTo({
    destination: Cesium.Cartesian3.fromDegrees(ANCHOR.lon, ANCHOR.lat - 0.003, ANCHOR.alt + 300),
    orientation: {
      heading: Cesium.Math.toRadians(0),
      pitch: Cesium.Math.toRadians(-40), // 40度俯视
      roll: 0.0
    },
    duration: 3,
    complete: () => {
      viewer.trackedEntity = droneEntities.value[0] // 锁定长机
    }
  })
})

onBeforeUnmount(() => { if (viewer) viewer.destroy() })
</script>

<style scoped>
/* 全局样式保持不变 */
.visual-panel-container { width: 100%; height: 100%; background: #000; position: relative; }
.cesium-fullscreen-box { width: 100%; height: 100%; }

/* 🌟 重新设计的悬浮面板样式 */
.vis-control-overlay { position: absolute; top: 20px; left: 20px; z-index: 10; width: 320px; }

.professional-overlay-card { 
  background: rgba(8, 15, 30, 0.88) !important; 
  color: #f0f2f5 !important; 
  border: 1px solid rgba(64, 158, 255, 0.5) !important; 
  backdrop-filter: blur(12px); 
  border-radius: 12px;
  box-shadow: 0 4px 20px rgba(0,0,0,0.3) !important;
}

/* 头部样式 */
.overlay-header { text-align: left; }
.main-title { font-weight: 900; color: #409eff; font-size: 16px; letter-spacing: 0.5px; }
.sub-title { font-size: 11px; color: #909399; margin-top: 5px; font-family: monospace; font-weight: bold;}
.anchor-icon { color: #E6A23C; margin-right: 4px;}

/* 版块样式 */
.data-section { padding: 5px 0; }
.section-title { font-size: 11px; color: rgba(255,255,255,0.7); font-weight: bold; margin-bottom: 12px; letter-spacing: 1px; }

/* 网格排版 */
.status-grid { display: flex; flex-direction: column; gap: 10px; }
.grid-item { display: flex; justify-content: space-between; align-items: center; font-size: 13px; font-family: 'Consolas', monospace; }

/* 文字样式 */
.label { color: rgba(255,255,255,0.5); }
.value { font-weight: 900; letter-spacing: -0.2px; }

/* 状态色 */
.cyan-value { color: #00ffff;}
.amber-value { color: #E6A23C;}
.green-value { color: #67C23A; text-shadow: 0 0 5px rgba(103,194,58,0.5);}

/* 分割线样式 */
.slim-divider { margin: 15px 0 !important; border-top: 1px solid rgba(255,255,255,0.1) !important; }
.slim-divider-top { margin: 10px 0 !important; border-top: 1px solid rgba(255,255,255,0.05) !important; }

/* 底部操作 */
.overlay-footer { text-align: center; margin-top: 10px;}
.back-btn { width: 100%; border-radius: 6px;}
</style>
