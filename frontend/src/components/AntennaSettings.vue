<template>
  <div class="antenna-container">
    <div class="action-bar">
      <el-button type="primary" @click="openAddDialog">
        <template #icon>➕</template> 添加天线阵列 (Add antenna array)
      </el-button>
      <el-button type="danger" @click="deleteSelected" :disabled="selectedRows.length === 0" plain>
        <template #icon>🗑️</template> 删除选中 (Delete selected)
      </el-button>
    </div>

    <el-table :data="antennaList" border stripe style="width: 100%" @selection-change="handleSelectionChange">
      <el-table-column type="selection" width="55" align="center" />
      <el-table-column label="ID" width="60" align="center">
        <template #default="scope"><span>{{ scope.$index + 1 }}</span></template>
      </el-table-column>
      <el-table-column prop="name" label="天线名称 (Name)" min-width="120" />
      <el-table-column label="角色" width="90" align="center">
        <template #default="scope">
          <el-tag size="small" :type="(scope.row.role || 'Tx') === 'Tx' ? 'danger' : 'info'">
            {{ scope.row.role || 'Tx' }}
          </el-tag>
        </template>
      </el-table-column>
      <el-table-column label="阵列类型" width="120" align="center">
        <template #default="scope">
          <el-tag size="small" :type="scope.row.type === 'ULA' ? 'success' : 'warning'">{{ scope.row.type }}</el-tag>
        </template>
      </el-table-column>
      <el-table-column label="规模 (Row x Col)" min-width="140" align="center">
        <template #default="scope">{{ scope.row.elements_row }} × {{ scope.row.elements_col }}</template>
      </el-table-column>
      <el-table-column label="操作" width="120" align="center" fixed="right">
        <template #default="scope">
          <el-button size="small" type="primary" link @click="openEditDialog(scope.row, scope.$index)">
            ⚙️ 修改配置
          </el-button>
        </template>
      </el-table-column>
    </el-table>

    <el-dialog 
      v-model="dialogVisible" 
      :title="isEditing ? '天线阵列配置 (Edit Antenna array configuration)' : '天线阵列配置 (Antenna array configuration)'" 
      width="1000px" 
      class="professional-dialog"
      destroy-on-close
      :show-close="true"
    >
      <div class="dialog-body-layout">
        
        <div class="left-form-panel">
          <el-form :model="currentAntenna" label-position="top" size="default">
            
            <div class="form-group-box">
              <div class="group-title">链路角色</div>
              <el-form-item label="Role" style="margin-bottom: 0;">
                <el-radio-group v-model="currentAntenna.role">
                  <el-radio label="Tx">发射端 (Tx)</el-radio>
                  <el-radio label="Rx">接收端 (Rx)</el-radio>
                </el-radio-group>
              </el-form-item>
            </div>

            <div class="form-group-box">
              <div class="group-title">阵列类型</div>
              <el-radio-group v-model="currentAntenna.type" @change="handleTypeChange">
                <el-radio label="ULA">均匀线阵(ULA)</el-radio>
                <el-radio label="UPA">均匀面阵(UPA)</el-radio>
                <el-radio label="Cylindrical">圆柱阵列(Cylindrical)</el-radio>
              </el-radio-group>
            </div>

            <div class="form-group-box">
              <div class="group-title">天线阵元数量 (根)</div>
              <el-row :gutter="20">
                <el-col :span="12">
                  <el-form-item label="每行 per row">
                    <el-input-number v-model="currentAntenna.elements_row" :min="1" :disabled="currentAntenna.type === 'ULA'" :controls="false" style="width: 100%" />
                  </el-form-item>
                </el-col>
                <el-col :span="12">
                  <el-form-item label="每列 per column">
                    <el-input-number v-model="currentAntenna.elements_col" :min="1" :controls="false" style="width: 100%" />
                  </el-form-item>
                </el-col>
              </el-row>
            </div>

            <div class="form-group-box">
              <div class="group-title">天线阵元间距 (波长倍数)</div>
              <el-row :gutter="20">
                <el-col :span="12">
                  <el-form-item label="每行 per row">
                    <el-input-number v-model="currentAntenna.spacing_row" :step="0.1" :min="0.1" :controls="false" style="width: 100%" />
                  </el-form-item>
                </el-col>
                <el-col :span="12">
                  <el-form-item label="每列 per column">
                    <el-input-number v-model="currentAntenna.spacing_col" :step="0.1" :min="0.1" :controls="false" style="width: 100%" />
                  </el-form-item>
                </el-col>
              </el-row>
            </div>

            <div class="form-group-box no-border">
              <el-form-item label="极化方式 (Polarization mode)" style="margin-bottom: 0;">
                <el-select v-model="currentAntenna.polarization" style="width: 100%">
                  <el-option label="理想点源 (Ideal point source)" value="ideal" />
                  <el-option label="垂直极化 (Vertical)" value="vertical" />
                  <el-option label="交叉极化 (Cross)" value="cross" />
                </el-select>
              </el-form-item>
            </div>

            <div class="form-group-box no-border">
              <el-form-item label="方向图文件 Directory of antenna pattern" style="margin-bottom: 0;">
                <div style="display: flex; width: 100%; gap: 10px;">
                  <el-input v-model="currentAntenna.pattern_file" placeholder="未选择文件" disabled style="flex: 1" />
                  <el-button plain>导入(Import)</el-button>
                </div>
              </el-form-item>
            </div>

            <div class="form-group-box no-border">
              <div class="group-title" style="margin-bottom: 5px;">旋转角 (°)</div>
              <el-row :gutter="10">
                <el-col :span="8">
                  <el-form-item label="z轴">
                    <el-input-number v-model="currentAntenna.rot_z" :controls="false" style="width: 100%" />
                  </el-form-item>
                </el-col>
                <el-col :span="8">
                  <el-form-item label="y轴">
                    <el-input-number v-model="currentAntenna.rot_y" :controls="false" style="width: 100%" />
                  </el-form-item>
                </el-col>
                <el-col :span="8">
                  <el-form-item label="x轴">
                    <el-input-number v-model="currentAntenna.rot_x" :controls="false" style="width: 100%" />
                  </el-form-item>
                </el-col>
              </el-row>
            </div>

            <div class="form-group-box no-border" style="margin-bottom: 0;">
              <el-form-item label="天线名称 Antenna Name">
                <el-input v-model="currentAntenna.name" />
              </el-form-item>
              
              <div style="display: flex; justify-content: flex-end; margin-top: 15px;">
                <el-button type="primary" @click="saveAntenna">保存并关闭(Save and Close)</el-button>
              </div>
            </div>

          </el-form>
        </div>

        <div class="right-preview-panel">
          <div class="preview-tag-top">Tx</div>
          
          <div class="preview-canvas">
            <div class="axis-x"></div>
            <div class="axis-y"></div>
            
            <template v-for="r in currentAntenna.elements_row" :key="'r'+r">
              <div 
                v-for="c in currentAntenna.elements_col" 
                :key="'c'+c"
                class="antenna-element"
                :style="getDotStyle(r, c)"
              ></div>
            </template>
          </div>

          <div class="preview-tag-bottom">预览 (Preview)</div>
        </div>

      </div>
    </el-dialog>
  </div>
</template>

<script setup>
import { ref } from 'vue'
import { useSimStore } from '../store/simulation'
import { storeToRefs } from 'pinia'
import { ElMessage } from 'element-plus'

const store = useSimStore()
const { antennaList } = storeToRefs(store)

const selectedRows = ref([])
const dialogVisible = ref(false)
const isEditing = ref(false)
const editIndex = ref(-1)

// 当前正在编辑的数据结构
const currentAntenna = ref({
  name: '', role: 'Tx', type: 'ULA', 
  elements_row: 1, elements_col: 2,
  spacing_row: 0.5, spacing_col: 0.5, 
  polarization: 'ideal', pattern_file: '',
  rot_x: 0, rot_y: 0, rot_z: 0
})

const handleSelectionChange = (selection) => { selectedRows.value = selection }

const deleteSelected = () => {
  antennaList.value = antennaList.value.filter(item => !selectedRows.value.includes(item))
  selectedRows.value = []
  ElMessage.success('已删除选中天线')
}

const openAddDialog = () => {
  isEditing.value = false
  const hasTx = antennaList.value.some(item => (item.role || 'Tx') === 'Tx')
  const suggestedRole = hasTx ? 'Rx' : 'Tx'
  currentAntenna.value = {
    name: `Antenna_${antennaList.value.length + 1}`,
    role: suggestedRole,
    type: 'ULA', elements_row: 1, elements_col: 2,
    spacing_row: 0.5, spacing_col: 0.5, polarization: 'vertical',
    pattern_file: '', rot_x: 0, rot_y: 0, rot_z: 0
  }
  dialogVisible.value = true
}

const openEditDialog = (row, index) => {
  isEditing.value = true
  editIndex.value = index
  currentAntenna.value = {
    role: 'Tx',
    type: 'ULA',
    elements_row: 1,
    elements_col: 2,
    spacing_row: 0.5,
    spacing_col: 0.5,
    polarization: 'vertical',
    pattern_file: '',
    rot_x: 0,
    rot_y: 0,
    rot_z: 0,
    ...JSON.parse(JSON.stringify(row)),
  }
  dialogVisible.value = true
}

const handleTypeChange = (val) => {
  if (val === 'ULA') { currentAntenna.value.elements_row = 1 }
}

const saveAntenna = () => {
  if (!currentAntenna.value.name) return ElMessage.warning('天线名称不能为空')
  
  if (isEditing.value) {
    antennaList.value[editIndex.value] = { ...currentAntenna.value }
  } else {
    antennaList.value.push({ ...currentAntenna.value })
  }
  ElMessage.success('保存成功')
  dialogVisible.value = false
}

// 🌟 核心几何算法：基于中心原点计算每个阵元的物理偏移绝对位置
const getDotStyle = (row, col) => {
  const totalRows = currentAntenna.value.elements_row || 1
  const totalCols = currentAntenna.value.elements_col || 1
  const spaceRow = currentAntenna.value.spacing_row || 0.5
  const spaceCol = currentAntenna.value.spacing_col || 0.5
  
  // 缩放比例：1倍波长在屏幕上显示为 60 像素
  const scale = 60 
  
  // 计算相对于中心点(0,0)的偏移量
  // 逻辑：(当前索引 - 1 - (总数 - 1) / 2) * 间距
  const offsetX = (col - 1 - (totalCols - 1) / 2) * spaceCol * scale
  const offsetY = (row - 1 - (totalRows - 1) / 2) * spaceRow * scale

  return {
    transform: `translate(calc(-50% + ${offsetX}px), calc(-50% + ${offsetY}px))`
  }
}
</script>

<style scoped>
.antenna-container { padding: 20px; background-color: #fff; border-radius: 8px; box-shadow: 0 2px 12px 0 rgba(0, 0, 0, 0.05); }
.action-bar { margin-bottom: 20px; display: flex; gap: 15px; }

/* 深度重写 Dialog 的样式以适配左右分栏 */
:deep(.el-dialog__body) { padding: 0 !important; }
:deep(.professional-dialog) { border-radius: 8px; overflow: hidden; }

.dialog-body-layout { display: flex; height: 750px; background-color: #f9f9f9; }

/* ================= 左侧表单区域 ================= */
.left-form-panel { 
  flex: 0 0 55%; 
  background-color: #fff; 
  padding: 20px 30px; 
  overflow-y: auto; 
  border-right: 1px solid #e0e0e0;
}

/* 模块化带边框的输入框组 */
.form-group-box {
  border: 1px solid #ebeef5;
  border-radius: 4px;
  padding: 15px;
  margin-bottom: 20px;
  position: relative;
  background-color: #fafafa;
}
.form-group-box.no-border { border: none; padding: 0; background-color: transparent; }
.group-title {
  font-size: 13px; color: #606266; font-weight: bold; margin-bottom: 12px;
}

/* 隐藏 input-number 的上下箭头，使其更像普通输入框 */
:deep(.el-input__inner) { text-align: left; }
:deep(.el-form-item__label) { font-size: 12px; color: #909399; padding-bottom: 4px; line-height: 1.2; }

/* ================= 右侧预览区域 ================= */
.right-preview-panel {
  flex: 1;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  position: relative;
  background-color: #fcfcfc;
  padding: 20px;
}

.preview-tag-top { position: absolute; top: 15px; right: 20px; color: #999; font-size: 14px; }
.preview-tag-bottom { position: absolute; bottom: 15px; right: 20px; color: #999; font-size: 13px; background: #eee; padding: 4px 10px; border-radius: 4px;}

/* 核心画板：带网格背景 */
.preview-canvas {
  width: 90%;
  aspect-ratio: 1 / 1;
  background-color: #fff;
  border: 1px solid #ccc;
  position: relative;
  /* 绘制浅灰色的方格背景 */
  background-image: 
    linear-gradient(#f0f0f0 1px, transparent 1px), 
    linear-gradient(90deg, #f0f0f0 1px, transparent 1px);
  background-size: 30px 30px; /* 每一格 30px */
  background-position: center center;
}

/* 绝对居中的黑色十字坐标轴 */
.axis-x { position: absolute; width: 100%; height: 2px; background-color: #333; top: 50%; transform: translateY(-50%); z-index: 5; }
.axis-y { position: absolute; height: 100%; width: 2px; background-color: #333; left: 50%; transform: translateX(-50%); z-index: 5; }

/* 蓝色的天线圆点，绝对定位于中心，通过 JS 计算的 transform 进行偏移 */
.antenna-element {
  position: absolute;
  top: 50%;
  left: 50%;
  width: 14px;
  height: 14px;
  background-color: #409EFF;
  border-radius: 50%;
  border: 2px solid white;
  box-shadow: 0 0 6px rgba(64, 158, 255, 0.8);
  z-index: 10;
  transition: transform 0.3s ease; /* 参数改变时，会有丝滑的移动动画！ */
}
</style>
