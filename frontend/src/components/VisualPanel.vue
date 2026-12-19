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
              <span class="label">地面基站节点:</span>
              <span class="value blue-value">{{ baseStationEntities.length }} 个 BS</span>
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
              <span class="label">实时空空链路数:</span>
              <span class="value green-value">{{ meshActiveCount }} 条</span>
            </div>
            <div class="grid-item">
              <span class="label">实时空地链路数:</span>
              <span class="value cyan-value">{{ uplinkActiveCount }} 条</span>
            </div>
            <div class="grid-item">
              <span class="label">平均信道质量:</span>
              <span class="value amber-value">{{ averageChannelQuality.toFixed(1) }}%</span>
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
import { onMounted, onBeforeUnmount, ref } from 'vue'
import * as Cesium from 'cesium'
import { useSimStore } from '../store/simulation' // 确认路径

const simStore = useSimStore()
let viewer = null
const droneEntities = ref([]) // 存储机群实体
const baseStationEntities = ref([]) // 存储基站实体
const meshLinkEntities = ref([]) // 存储空空链路
const uplinkEntities = ref([]) // 存储空地链路
const meshActiveCount = ref(0)
const uplinkActiveCount = ref(0)
const averageChannelQuality = ref(0)
let onTickHandler = null

const goBackToDataPage = () => { simStore.activeTab = 'results' }

// 📍 1. 定义九龙湖锚点与通信阈值
const ANCHOR = { lon: 118.8211, lat: 31.8878, alt: 5 }
const COMM_THRESHOLD_M = 300.0 // Mesh 通信阈值 (米)
const AIR_GROUND_RANGE_M = 1200.0

const toWgs84 = (x, y, z) => {
  const lon = ANCHOR.lon + (x / 95000.0)
  const lat = ANCHOR.lat + (y / 111000.0)
  const alt = Math.max(2, ANCHOR.alt + z)
  return Cesium.Cartesian3.fromDegrees(lon, lat, alt)
}

const toPercentQuality = (distance, maxRange, penalty = 0) => {
  const raw = 1 - distance / maxRange - penalty
  return Math.max(0, Math.min(1, raw)) * 100
}

const qualityColor = (quality) => {
  if (quality > 72) return Cesium.Color.LIME.withAlpha(0.85)
  if (quality > 45) return Cesium.Color.GOLD.withAlpha(0.8)
  if (quality > 20) return Cesium.Color.ORANGE.withAlpha(0.75)
  return Cesium.Color.RED.withAlpha(0.65)
}

const buildDefaultTrack = (count = 120) => {
  const path = []
  for (let i = 0; i < count; i += 1) {
    const t = (i / (count - 1)) * Math.PI * 2
    const x = 240 * Math.cos(t)
    const y = 180 * Math.sin(t * 1.6)
    const z = 80 + 22 * Math.sin(t * 2.3)
    path.push([x, y, z])
  }
  return path
}

const createBaseStations = () => {
  const stationConfigs = [
    { id: 'BS-North', x: 360, y: 180, z: 20 },
    { id: 'BS-South', x: -380, y: -220, z: 20 },
    { id: 'BS-East', x: 520, y: -120, z: 20 },
  ]

  stationConfigs.forEach((station) => {
    const position = toWgs84(station.x, station.y, station.z)
    const bsEntity = viewer.entities.add({
      id: station.id,
      position,
      point: {
        pixelSize: 15,
        color: Cesium.Color.fromCssColorString('#4ea7ff'),
        outlineColor: Cesium.Color.WHITE,
        outlineWidth: 2,
      },
      ellipse: {
        semiMinorAxis: 26,
        semiMajorAxis: 26,
        material: Cesium.Color.fromCssColorString('#4ea7ff').withAlpha(0.22),
        height: station.z,
      },
      label: {
        text: station.id,
        font: '12px monospace',
        fillColor: Cesium.Color.AQUA,
        pixelOffset: new Cesium.Cartesian2(0, -26),
        showBackground: true,
      },
    })
    baseStationEntities.value.push(bsEntity)
  })
}

const createDroneSwarm = (start, flightDuration) => {
  const droneConfigs = [
    { id: 'leader', offset: [0, 0, 0], color: Cesium.Color.CYAN, minimumPixelSize: 62 },
    { id: 'wingman_1', offset: [70, 48, 9], color: Cesium.Color.DODGERBLUE, minimumPixelSize: 48 },
    { id: 'wingman_2', offset: [-70, -42, -8], color: Cesium.Color.DODGERBLUE, minimumPixelSize: 48 },
    { id: 'relay', offset: [148, 0, 20], color: Cesium.Color.LIME, minimumPixelSize: 38 },
    { id: 'scout', offset: [-160, 120, -10], color: Cesium.Color.YELLOW, minimumPixelSize: 36 },
  ]

  const baseTrack = (simStore.hasResult && simStore.rxPosHistory.length > 4)
    ? simStore.rxPosHistory
    : buildDefaultTrack(120)
  const totalSnapshots = Math.max(2, baseTrack.length - 1)

  droneConfigs.forEach((config) => {
    const positionProperty = new Cesium.SampledPositionProperty()

    baseTrack.forEach((pos, index) => {
      const localX = (pos[0] || 0) + config.offset[0]
      const localY = (pos[1] || 0) + config.offset[1]
      const localZ = (pos[2] || 0) + config.offset[2]
      const time = Cesium.JulianDate.addSeconds(
        start,
        (index / totalSnapshots) * flightDuration,
        new Cesium.JulianDate()
      )
      const position = toWgs84(localX, localY, localZ)
      positionProperty.addSample(time, position)
    })

    positionProperty.setInterpolationOptions({
      interpolationDegree: 2,
      interpolationAlgorithm: Cesium.HermitePolynomialApproximation,
    })

    const entity = viewer.entities.add({
      id: config.id,
      position: positionProperty,
      orientation: new Cesium.VelocityOrientationProperty(positionProperty),
      model: { uri: '/my_drone.glb', minimumPixelSize: config.minimumPixelSize, maximumScale: 110 },
      path: {
        leadTime: 0,
        trailTime: 20,
        width: 2.5,
        material: config.color.withAlpha(0.75),
      },
      label: {
        text: `UAV-${config.id.toUpperCase()}`,
        font: '12px monospace',
        fillColor: config.color,
        pixelOffset: new Cesium.Cartesian2(0, -48),
        showBackground: true,
      },
    })
    droneEntities.value.push(entity)
  })
}

const createMeshLinks = () => {
  for (let i = 0; i < droneEntities.value.length; i += 1) {
    for (let j = i + 1; j < droneEntities.value.length; j += 1) {
      const uav1 = droneEntities.value[i]
      const uav2 = droneEntities.value[j]
      const linkEntity = viewer.entities.add({
        id: `mesh_${uav1.id}_${uav2.id}`,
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
            const dist = Cesium.Cartesian3.distance(p1, p2)
            return dist > COMM_THRESHOLD_M * 1.1 ? 0 : 2.8
          }, false),
          material: new Cesium.PolylineGlowMaterialProperty({
            glowPower: 0.2,
            color: new Cesium.CallbackProperty(() => {
              const now = viewer.clock.currentTime
              const p1 = uav1.position.getValue(now)
              const p2 = uav2.position.getValue(now)
              if (!p1 || !p2) return Cesium.Color.TRANSPARENT
              const dist = Cesium.Cartesian3.distance(p1, p2)
              if (dist > COMM_THRESHOLD_M * 1.1) return Cesium.Color.TRANSPARENT

              const avgAlt = (Cesium.Cartographic.fromCartesian(p1).height + Cesium.Cartographic.fromCartesian(p2).height) / 2
              const obstaclePenalty = avgAlt < 55 && dist > 180 ? 0.22 : 0
              const quality = toPercentQuality(dist, COMM_THRESHOLD_M * 1.1, obstaclePenalty)
              return qualityColor(quality)
            }, false),
          }),
        },
      })
      meshLinkEntities.value.push(linkEntity)
    }
  }
}

const createAirGroundLinks = () => {
  droneEntities.value.forEach((drone) => {
    const linkEntity = viewer.entities.add({
      id: `uplink_${drone.id}`,
      polyline: {
        positions: new Cesium.CallbackProperty(() => {
          if (!viewer || baseStationEntities.value.length === 0) return []
          const now = viewer.clock.currentTime
          const dronePos = drone.position.getValue(now)
          if (!dronePos) return []

          let nearest = null
          let minDist = Number.POSITIVE_INFINITY
          baseStationEntities.value.forEach((bs) => {
            const bsPos = bs.position.getValue(now)
            const dist = Cesium.Cartesian3.distance(dronePos, bsPos)
            if (dist < minDist) {
              minDist = dist
              nearest = bsPos
            }
          })
          if (!nearest || minDist > AIR_GROUND_RANGE_M * 1.15) return []
          return [dronePos, nearest]
        }, false),
        width: new Cesium.CallbackProperty(() => {
          if (!viewer || baseStationEntities.value.length === 0) return 0
          const now = viewer.clock.currentTime
          const dronePos = drone.position.getValue(now)
          if (!dronePos) return 0
          let minDist = Number.POSITIVE_INFINITY
          baseStationEntities.value.forEach((bs) => {
            const bsPos = bs.position.getValue(now)
            minDist = Math.min(minDist, Cesium.Cartesian3.distance(dronePos, bsPos))
          })
          return minDist > AIR_GROUND_RANGE_M * 1.15 ? 0 : 3.2
        }, false),
        material: new Cesium.PolylineDashMaterialProperty({
          color: new Cesium.CallbackProperty(() => {
            if (!viewer || baseStationEntities.value.length === 0) return Cesium.Color.TRANSPARENT
            const now = viewer.clock.currentTime
            const dronePos = drone.position.getValue(now)
            if (!dronePos) return Cesium.Color.TRANSPARENT

            let minDist = Number.POSITIVE_INFINITY
            let nearestAlt = 0
            baseStationEntities.value.forEach((bs) => {
              const bsPos = bs.position.getValue(now)
              const dist = Cesium.Cartesian3.distance(dronePos, bsPos)
              if (dist < minDist) {
                minDist = dist
                nearestAlt = Cesium.Cartographic.fromCartesian(bsPos).height
              }
            })
            if (minDist > AIR_GROUND_RANGE_M * 1.15) return Cesium.Color.TRANSPARENT
            const droneAlt = Cesium.Cartographic.fromCartesian(dronePos).height
            const obstructionPenalty = droneAlt - nearestAlt < 35 && minDist > 450 ? 0.18 : 0
            const quality = toPercentQuality(minDist, AIR_GROUND_RANGE_M * 1.15, obstructionPenalty)
            return qualityColor(quality)
          }, false),
          dashLength: 14,
        }),
      },
    })
    uplinkEntities.value.push(linkEntity)
  })
}

const updateNetworkMetrics = () => {
  if (!viewer) return
  const now = viewer.clock.currentTime

  let activeMesh = 0
  let activeUplink = 0
  let qualitySum = 0
  let qualityCount = 0

  meshLinkEntities.value.forEach((linkEntity) => {
    const positions = linkEntity.polyline.positions.getValue(now)
    if (!positions || positions.length < 2) return
    const dist = Cesium.Cartesian3.distance(positions[0], positions[1])
    if (dist > COMM_THRESHOLD_M * 1.1) return
    activeMesh += 1
    const avgAlt = (Cesium.Cartographic.fromCartesian(positions[0]).height + Cesium.Cartographic.fromCartesian(positions[1]).height) / 2
    const obstaclePenalty = avgAlt < 55 && dist > 180 ? 0.22 : 0
    qualitySum += toPercentQuality(dist, COMM_THRESHOLD_M * 1.1, obstaclePenalty)
    qualityCount += 1
  })

  uplinkEntities.value.forEach((linkEntity) => {
    const positions = linkEntity.polyline.positions.getValue(now)
    if (!positions || positions.length < 2) return
    const dist = Cesium.Cartesian3.distance(positions[0], positions[1])
    if (dist > AIR_GROUND_RANGE_M * 1.15) return
    activeUplink += 1
    const droneAlt = Cesium.Cartographic.fromCartesian(positions[0]).height
    const groundAlt = Cesium.Cartographic.fromCartesian(positions[1]).height
    const obstructionPenalty = droneAlt - groundAlt < 35 && dist > 450 ? 0.18 : 0
    qualitySum += toPercentQuality(dist, AIR_GROUND_RANGE_M * 1.15, obstructionPenalty)
    qualityCount += 1
  })

  meshActiveCount.value = activeMesh
  uplinkActiveCount.value = activeUplink
  averageChannelQuality.value = qualityCount > 0 ? qualitySum / qualityCount : 0
}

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
  const flightDuration = 60
  const stop = Cesium.JulianDate.addSeconds(start, flightDuration, new Cesium.JulianDate())
  createBaseStations()
  createDroneSwarm(start, flightDuration)

  // ----------------------------------------------------
  // ⚡ 5. 🌟 绝杀视觉层：动态 Mesh 链路 (Dynamic Mesh Links)
  // ----------------------------------------------------
  createMeshLinks()
  createAirGroundLinks()

  // 配置时间轴范围
  viewer.clock.startTime = start.clone()
  viewer.clock.stopTime = stop.clone()
  viewer.clock.currentTime = start.clone()
  viewer.clock.clockRange = Cesium.ClockRange.LOOP_STOP
  viewer.clock.multiplier = 1.6
  viewer.clock.shouldAnimate = true
  onTickHandler = () => updateNetworkMetrics()
  viewer.clock.onTick.addEventListener(onTickHandler)
  updateNetworkMetrics()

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

onBeforeUnmount(() => {
  if (viewer && onTickHandler) {
    viewer.clock.onTick.removeEventListener(onTickHandler)
  }
  if (viewer) {
    viewer.destroy()
    viewer = null
  }
})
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
.blue-value { color: #4ea7ff; }
.amber-value { color: #E6A23C;}
.green-value { color: #67C23A; text-shadow: 0 0 5px rgba(103,194,58,0.5);}

/* 分割线样式 */
.slim-divider { margin: 15px 0 !important; border-top: 1px solid rgba(255,255,255,0.1) !important; }
.slim-divider-top { margin: 10px 0 !important; border-top: 1px solid rgba(255,255,255,0.05) !important; }

/* 底部操作 */
.overlay-footer { text-align: center; margin-top: 10px;}
.back-btn { width: 100%; border-radius: 6px;}
</style>
