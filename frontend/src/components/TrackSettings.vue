<template>
  <div class="track-container">
    <el-card shadow="never" class="compact-card global-control-panel">
      <el-row :gutter="30" align="middle">
        <el-col :span="6">
          <div class="control-item">
            <span class="label">运动时长 (s):</span>
            <el-input-number v-model="globalSettings.duration" :step="0.1" :min="0" size="small" :controls="false" style="width: 80px;" />
          </div>
        </el-col>
        <el-col :span="6">
          <div class="control-item">
            <span class="label">当前采样率:</span>
            <span class="value highlight">{{ sysParams?.sampling_rate || '--' }} MHz</span>
          </div>
        </el-col>
        <el-col :span="7">
          <div class="control-item">
            <span class="label">预览模式:</span>
            <el-radio-group v-model="globalSettings.previewMode" size="small">
              <el-radio-button label="Rx">Rx</el-radio-button>
              <el-radio-button label="Tx">Tx</el-radio-button>
              <el-radio-button label="Both">Both</el-radio-button>
            </el-radio-group>
          </div>
        </el-col>
        <el-col :span="5">
          <div class="control-item" style="justify-content: flex-end;">
            <span class="label">满足抽样定理:</span>
            <el-switch v-model="globalSettings.samplingCheck" active-text="On" inactive-text="Off" inline-prompt />
          </div>
        </el-col>
      </el-row>
    </el-card>

    <el-tabs type="border-card" class="industrial-tabs">
      <el-tab-pane label="发射端 Tx 轨迹">
        <div class="toolbar">
          <el-button type="primary" size="small" @click="openDialog('Tx')">⚙️ 配置发射端 (Setting)</el-button>
          <div class="dist-selector">
            <span class="dist-label">分布类型:</span>
            <el-select v-model="txDistType" size="small" style="width: 120px;">
              <el-option label="点分布" value="point" />
              <el-option label="线分布" value="linear" />
            </el-select>
          </div>
        </div>
        <el-table :data="txList" border stripe size="small" class="professional-table">
          <el-table-column prop="id" label="ID" width="50" align="center" />
          <el-table-column prop="name" label="终端名称" width="100" />
          <el-table-column label="位置 [X, Y, Z]" min-width="150" align="center">
            <template #default="scope">
              <span class="array-text">[{{ scope.row.pos_x }}, {{ scope.row.pos_y }}, {{ scope.row.pos_z }}]</span>
            </template>
          </el-table-column>
          <el-table-column prop="antennaId" label="天线ID" width="80" align="center" />
          <el-table-column prop="trackType" label="类型" width="90" align="center" />
          <el-table-column prop="velocity" label="速度(m/s)" width="90" align="center" />
          <el-table-column label="操作" width="80" align="center">
            <template #default="scope">
              <el-button link type="primary" size="small" @click="openDialog('Tx', scope.row, scope.$index)">编辑</el-button>
            </template>
          </el-table-column>
        </el-table>
      </el-tab-pane>

      <el-tab-pane label="接收端 Rx 轨迹">
        <div class="toolbar">
          <el-button type="primary" size="small" @click="openDialog('Rx')">⚙️ 配置接收端 (Setting)</el-button>
        </div>
        <el-table :data="rxList" border stripe size="small" class="professional-table">
          <el-table-column prop="id" label="ID" width="50" align="center" />
          <el-table-column prop="name" label="终端名称" width="100" />
          <el-table-column label="位置 [X, Y, Z]" min-width="150" align="center">
            <template #default="scope">
              <span class="array-text">[{{ scope.row.pos_x }}, {{ scope.row.pos_y }}, {{ scope.row.pos_z }}]</span>
            </template>
          </el-table-column>
          <el-table-column prop="trackType" label="类型" width="90" align="center" />
          <el-table-column label="操作" width="80" align="center">
            <template #default="scope">
              <el-button link type="primary" size="small" @click="openDialog('Rx', scope.row, scope.$index)">编辑</el-button>
            </template>
          </el-table-column>
        </el-table>
      </el-tab-pane>
    </el-tabs>

    <el-card shadow="never" class="compact-card cluster-config-panel">
      <template #header><span class="panel-title">簇的运动轨迹 (Movement of clusters)</span></template>
      <el-row :gutter="40">
        <el-col :span="12">
          <div class="cluster-item">
            <span class="c-label">首跳簇速度:</span>
            <el-input-number v-model="clusterSettings.firstVel" :controls="false" size="small" style="width: 80px;" />
          </div>
          <div class="cluster-item">
            <span class="c-label">末跳簇速度:</span>
            <el-input-number v-model="clusterSettings.lastVel" :controls="false" size="small" style="width: 80px;" />
          </div>
        </el-col>
        <el-col :span="12">
          <div class="cluster-item">
            <span class="c-label">首跳方向:</span>
            <el-input v-model="clusterSettings.firstDir" size="small" style="width: 120px;" />
          </div>
          <div class="cluster-item">
            <span class="c-label">末跳方向:</span>
            <el-input v-model="clusterSettings.lastDir" size="small" style="width: 120px;" />
          </div>
        </el-col>
      </el-row>
    </el-card>

    <el-dialog 
      v-model="dialogVisible" 
      :title="editingType === 'Tx' ? '编辑发射端' : '编辑接收端'" 
      width="550px"
      destroy-on-close
    >
      <el-form :model="currentForm" label-position="top">
        <div class="form-group-box">
          <div class="group-title">初始位置坐标 (m)</div>
          <el-row :gutter="10">
            <el-col :span="8"><el-form-item label="X"><el-input-number v-model="currentForm.pos_x" :controls="false" style="width:100%"/></el-form-item></el-col>
            <el-col :span="8"><el-form-item label="Y"><el-input-number v-model="currentForm.pos_y" :controls="false" style="width:100%"/></el-form-item></el-col>
            <el-col :span="8"><el-form-item label="Z"><el-input-number v-model="currentForm.pos_z" :controls="false" style="width:100%"/></el-form-item></el-col>
          </el-row>
        </div>
        <el-row :gutter="20">
          <el-col :span="12">
            <el-form-item label="轨迹类型">
              <el-select v-model="currentForm.trackType" style="width: 100%">
                <el-option label="直线 (linear)" value="linear" />
                <el-option label="静止 (static)" value="static" />
              </el-select>
            </el-form-item>
          </el-col>
          <el-col :span="12">
            <el-form-item label="速度 (m/s)">
              <el-input-number v-model="currentForm.velocity" :controls="false" style="width: 100%" />
            </el-form-item>
          </el-col>
        </el-row>
      </el-form>
      <template #footer>
        <el-button @click="dialogVisible = false">取消</el-button>
        <el-button type="primary" @click="saveTrack">保存并关闭</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup>
import { ref, onMounted } from 'vue'
import { useSimStore } from '../store/simulation' 
import { storeToRefs } from 'pinia'

const store = useSimStore()
const { sysParams } = storeToRefs(store)

const globalSettings = ref({ duration: 0.01, previewMode: 'Both', samplingCheck: true })
const clusterSettings = ref({ firstVel: 0, lastVel: 0, firstDir: '[1, 1, 0]', lastDir: '[1, 1, 0]' })
const txDistType = ref('point')
const rxDistType = ref('point')

const txList = ref([{ id: 1, name: 'Tx_point_1', pos_x: 0, pos_y: 0, pos_z: 20, antennaId: 1, trackType: 'linear', velocity: 5, acceleration: 1, dir_x: 1, dir_y: 1, dir_z: 0 }])
const rxList = ref([{ id: 1, name: 'Rx_point_1', pos_x: 20, pos_y: 10, pos_z: 0, antennaId: 1, trackType: 'static', velocity: 0, acceleration: 0, dir_x: 0, dir_y: 0, dir_z: 0 }])

const dialogVisible = ref(false)
const editingType = ref('Tx')
const editIndex = ref(-1)
const currentForm = ref({ pos_x: 0, pos_y: 0, pos_z: 0 })

const openDialog = (type, row = null, index = -1) => {
  editingType.value = type
  editIndex.value = index
  currentForm.value = row ? JSON.parse(JSON.stringify(row)) : { id: 1, name: '', pos_x: 0, pos_y: 0, pos_z: 0, antennaId: 1, trackType: 'linear', velocity: 0, acceleration: 0, dir_x: 1, dir_y: 0, dir_z: 0 }
  dialogVisible.value = true
}

const saveTrack = () => {
  const list = editingType.value === 'Tx' ? txList : rxList
  if (editIndex.value >= 0) list.value[editIndex.value] = { ...currentForm.value }
  else list.value.push({ ...currentForm.value })
  dialogVisible.value = false
}
</script>

<style scoped>
.track-container { padding: 15px; background-color: #f0f2f5; min-height: calc(100vh - 100px); display: flex; flex-direction: column; gap: 15px; }
.compact-card { border: 1px solid #dcdfe6; }
.control-item { display: flex; align-items: center; gap: 10px; font-size: 13px; }
.value.highlight { color: #409eff; font-weight: bold; font-family: monospace; }
.industrial-tabs { border: 1px solid #dcdfe6; }
:deep(.el-tabs__content) { background: #fff; padding: 15px; }
.toolbar { display: flex; justify-content: space-between; margin-bottom: 10px; }
.array-text { font-family: monospace; color: #409eff; }
.form-group-box { border: 1px solid #ebeef5; padding: 15px; margin-bottom: 15px; background: #fafafa; border-radius: 4px; }
.group-title { font-weight: bold; margin-bottom: 10px; color: #409eff; border-left: 3px solid #409eff; padding-left: 8px; }
</style>