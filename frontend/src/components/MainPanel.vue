<template>
  <div class="simulation-dashboard">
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

      <el-button type="danger" plain size="small" style="position: absolute; right: 15px; top: 5px; z-index: 10;" @click="handleLogout">
        退出系统
      </el-button>
    </el-tabs>
  </div>
</template>

<script setup>
import { defineAsyncComponent } from 'vue'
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

// 退出登录：撕毁令牌，跳回登录路由
const handleLogout = () => {
  localStorage.removeItem('is_logged_in')
  localStorage.removeItem('currentUser')
  simStore.activeTab = 'system' 
  router.push('/login') // 🌟 关键：路由跳转回登录页
}
</script>

<style scoped>
.simulation-dashboard { height: 100vh; padding: 10px; background-color: #d5d5d5; box-sizing: border-box; position: relative; }
:deep(.el-tabs--border-card) { height: 100%; display: flex; flex-direction: column; }
:deep(.el-tabs__content) { flex: 1; padding: 0; overflow: hidden; }
:deep(.el-tab-pane) { height: 100%; }
</style>
