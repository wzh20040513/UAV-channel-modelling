<template>
  <div class="copyright-container">
    <el-card shadow="never" class="license-card">
      <template #header>
        <div class="card-header">
          <h2>软件使用许可协议 (Software License Agreement)</h2>
          <span class="version-tag">Version 1.0</span>
        </div>
      </template>
      
      <div class="license-content">
        <h3>欢迎使用 6GPCM 无人机信道仿真平台</h3>
        <p>
         在使用本软件之前，请务必仔细阅读并理解本许可协议的所有条款。
        </p>
        
        <h4>1. 知识产权声明 (Intellectual Property)</h4>
        <p>
          本平台的核心信道模型理论基于紫金山实验室的 6GPCM 架构。前端交互界面及 Python 后端引擎的知识产权归属于本开发团队所有。
        </p>

        <h4>2. 使用限制 (Usage Restrictions)</h4>
        <p>
          本软件目前仅供学术研究、中期检查展示及内部交流使用。未经团队书面授权，任何个人或组织不得将本系统用于商业盈利目的。
        </p>

        <h4>3. 免责声明 (Disclaimer)</h4>
        <p>
          仿真结果受多种客观条件影响，本团队不对由于软件计算偏差导致的任何直接或间接损失承担法律责任。
        </p>
        
        <br><br><br><br><br><br>
        <p style="text-align: center; color: #999;">（向下滚动加载完毕）</p>
      </div>
    </el-card>
  </div>
</template>

<script setup>
// 纯静态展示页面，不需要任何 JS 逻辑！最省心的一个页面。
</script>

<style scoped>
.copyright-container {
  padding: 20px;
  height: 100%;
  box-sizing: border-box;
  background-color: #f5f7fa;
}

.license-card {
  height: 100%;
  display: flex;
  flex-direction: column;
}

/* 优雅的头部排版 */
.card-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
}

.card-header h2 {
  margin: 0;
  font-size: 18px;
  color: #303133;
}

.version-tag {
  background-color: #ecf5ff;
  color: #409eff;
  padding: 4px 10px;
  border-radius: 4px;
  font-size: 13px;
  font-weight: bold;
}

/* 核心：让卡片内容区独立滚动，不影响外部外壳 */
:deep(.el-card__body) {
  flex: 1;
  overflow-y: auto;
  padding: 30px 40px;
}

.license-content h3 { color: #303133; margin-top: 0; }
.license-content h4 { color: #409eff; margin-top: 25px; margin-bottom: 10px; }
.license-content p {
  line-height: 1.8;
  color: #606266;
  font-size: 14px;
  margin-bottom: 15px;
  text-align: justify;
}
</style>