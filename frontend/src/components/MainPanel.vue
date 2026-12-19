<template>
  <div class="simulation-dashboard">
    <div class="dashboard-topbar">
      <div>
        <div class="topbar-title">无人机信道建模</div>
        <div class="topbar-subtitle">可视化建模 · 参数配置 · 仿真分析</div>
      </div>
      <div class="topbar-actions">
        <el-tag effect="plain" type="info">当前用户：{{ currentUser }}</el-tag>
        <el-button type="warning" plain size="small" @click="goMicroDopplerPage">
          微多普勒对比页
        </el-button>
        <el-button type="danger" plain size="small" @click="handleLogout">
          退出系统
        </el-button>
      </div>
    </div>

    <el-tabs v-model="activeTab" class="main-tabs" type="border-card">
      
      <el-tab-pane label="系统设置 (System settings)" name="system">
        <SystemSettings /> 
      </el-tab-pane>

      <el-tab-pane label="天线配置 (Antenna settings)" name="antenna" lazy>
        <AddAntenna /> 
      </el-tab-pane>

      <el-tab-pane label="运动轨迹 (Track)" name="track" lazy>
        <TrackSettings /> 
      </el-tab-pane>

      <el-tab-pane label="仿真结果 (Results)" name="results" lazy>
        <ResultsPanel /> 
      </el-tab-pane>

      <el-tab-pane label="3D 数字孪生演示 (3D Visual)" name="visual" lazy>
        <VisualPanel /> 
      </el-tab-pane>

      <el-tab-pane label="许可协议 (Copyright)" name="copyright" lazy>
        <CopyrightPanel /> 
      </el-tab-pane>

    </el-tabs>
  </div>
</template>

<script setup>
import { defineAsyncComponent, ref } from 'vue'
import { storeToRefs } from 'pinia'
import { useRouter } from 'vue-router'
import { useSimulationStore } from '../store/simulation'

const SystemSettings = defineAsyncComponent(() => import('./SystemSettings.vue'))
const AddAntenna = defineAsyncComponent(() => import('./AntennaSettings.vue'))
const TrackSettings = defineAsyncComponent(() => import('./TrackSettings.vue'))
const ResultsPanel = defineAsyncComponent(() => import('./ResultsPanel.vue'))
const VisualPanel = defineAsyncComponent(() => import('./VisualPanel.vue'))
const CopyrightPanel = defineAsyncComponent(() => import('./Copyright.vue'))

const router = useRouter()
const simStore = useSimulationStore()
const { activeTab } = storeToRefs(simStore)
const currentUser = ref(localStorage.getItem('currentUser') || '未登录用户')

// 退出登录：撕毁令牌，跳回登录路由
const handleLogout = () => {
  localStorage.removeItem('access_token')
  localStorage.removeItem('currentUser')
  simStore.activeTab = 'system' 
  router.push('/login') // 🌟 关键：路由跳转回登录页
}

const goMicroDopplerPage = () => {
  router.push('/micro-doppler')
}
</script>

<style scoped>
:deep(.el-tabs--border-card) { height: 100%; display: flex; flex-direction: column; border-radius: 14px; border: 1px solid #dce5f4; overflow: hidden; }
:deep(.el-tabs__content) { flex: 1; padding: 0; overflow: hidden; }
:deep(.el-tab-pane) { height: 100%; }
:deep(.el-tabs__header) { background: #f8fbff; border-bottom-color: #e3ebf7; margin: 0; }
:deep(.el-tabs__item) { font-weight: 600; }

.simulation-dashboard {
  height: 100vh;
  padding: 14px;
  background: linear-gradient(145deg, #eef3fb 0%, #f9fbff 55%, #edf2ff 100%);
  box-sizing: border-box;
  display: flex;
  flex-direction: column;
  gap: 12px;
}

.dashboard-topbar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 14px 18px;
  border-radius: 14px;
  border: 1px solid #dce5f4;
  background: rgba(255, 255, 255, 0.86);
  backdrop-filter: blur(6px);
}

.topbar-title {
  font-size: 18px;
  font-weight: 700;
  color: #1e2a3c;
}

.topbar-subtitle {
  margin-top: 3px;
  font-size: 12px;
  color: #6a7890;
}

.topbar-actions {
  display: flex;
  align-items: center;
  gap: 10px;
}
</style>
