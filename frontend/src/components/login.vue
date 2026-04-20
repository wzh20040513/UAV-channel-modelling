<template>
  <div class="login-container" :style="{ backgroundImage: `url(${bgImage})` }">
    
    <el-card class="login-box" shadow="always">
      <div class="header-section">
        <h2 class="main-title">无人机信道仿真器 v3.0</h2>
        <p class="sub-title">东南大学 - 联合仿真数字孪生平台</p>
      </div>

      <el-tabs v-model="activeName" class="auth-tabs">
        
        <el-tab-pane label="登录 (Login)" name="login">
          <el-form :model="loginForm" :rules="rules" ref="loginFormRef" size="large">
            <el-form-item prop="username">
              <el-input v-model="loginForm.username" placeholder="账号">
                <template #prefix>
                  <el-icon><User /></el-icon>
                </template>
              </el-input>
            </el-form-item>
            
            <el-form-item prop="password">
              <el-input v-model="loginForm.password" type="password" placeholder="密码" show-password>
                <template #prefix>
                  <el-icon><Lock /></el-icon>
                </template>
              </el-input>
            </el-form-item>

            <el-form-item>
              <el-button type="primary" class="submit-btn" @click="handleLogin">登 录</el-button>
            </el-form-item>
          </el-form>
        </el-tab-pane>

        <el-tab-pane label="注册 (Register)" name="register">
          <el-form :model="registerForm" :rules="rules" ref="registerFormRef" size="large">
            <el-form-item prop="username">
              <el-input v-model="registerForm.username" placeholder="设置账号">
                <template #prefix>
                  <el-icon><User /></el-icon>
                </template>
              </el-input>
            </el-form-item>
            
            <el-form-item prop="password">
              <el-input v-model="registerForm.password" type="password" placeholder="设置密码" show-password>
                <template #prefix>
                  <el-icon><Lock /></el-icon>
                </template>
              </el-input>
            </el-form-item>

            <el-form-item prop="confirmPassword">
              <el-input v-model="registerForm.confirmPassword" type="password" placeholder="确认密码" show-password>
                <template #prefix>
                  <el-icon><Lock /></el-icon>
                </template>
              </el-input>
            </el-form-item>

            <el-form-item>
              <el-button type="success" class="submit-btn" @click="handleRegister">立即注册</el-button>
            </el-form-item>
          </el-form>
        </el-tab-pane>
      </el-tabs>
    </el-card>

  </div>
</template>

<script setup>
import { ref, reactive, onMounted } from 'vue'
import { User, Lock } from '@element-plus/icons-vue'
import { ElMessage } from 'element-plus'
import axios from 'axios'
import { useRouter } from 'vue-router' // 🌟 引入路由工具

import bgImage from '../assets/2.png'

const router = useRouter() // 🌟 初始化路由实例

const activeName = ref('login')

const loginForm = reactive({ username: '', password: '' })
const registerForm = reactive({ username: '', password: '', confirmPassword: '' })

const rules = {
  username: [{ required: true, message: '请输入账号', trigger: 'blur' }],
  password: [{ required: true, message: '请输入密码', trigger: 'blur' }],
  confirmPassword: [{ required: true, message: '请确认密码', trigger: 'blur' }]
}

onMounted(() => {
  console.log('背景图路径已解析为:', bgImage)
})

// 🌟 对接后端的登录逻辑 + 路由跳转
const handleLogin = async () => {
  if (!loginForm.username || !loginForm.password) {
    return ElMessage.warning('请填写完整的账号和密码')
  }
  
  try {
    const res = await axios.post('http://127.0.0.1:8000/api/login', {
      username: loginForm.username,
      password: loginForm.password
    })

    if (res.data.status === 'success') {
      ElMessage.success('登录成功，正在进入系统...')
      
      // 🌟 存入账号信息和路条通行证
      localStorage.setItem('currentUser', loginForm.username)
      localStorage.setItem('is_logged_in', 'true') 
      
      setTimeout(() => {
        router.push('/dashboard') // 🌟 核心：命令浏览器飞向大屏！
      }, 1000)
    } else {
      ElMessage.error(res.data.message)
    }
  } catch (error) {
    console.error(error)
    ElMessage.error('无法连接后端数据库，请检查 main.py 是否运行')
  }
}

// 注册逻辑保持不变
const handleRegister = async () => {
  if (registerForm.password !== registerForm.confirmPassword) {
    return ElMessage.error('两次输入的密码不一致！')
  }
  if (!registerForm.username || !registerForm.password) {
    return ElMessage.warning('请填写完整的账号和密码')
  }

  try {
    const res = await axios.post('http://127.0.0.1:8000/api/register', {
      username: registerForm.username,
      password: registerForm.password
    })

    if (res.data.status === 'success') {
      ElMessage.success('注册成功，请登录')
      activeName.value = 'login' 
      
      loginForm.username = registerForm.username
      loginForm.password = '' 
    } else {
      ElMessage.error(res.data.message) 
    }
  } catch (error) {
    console.error(error)
    ElMessage.error('无法连接后端数据库，请检查 main.py 是否运行')
  }
}
</script>

<style scoped>
/* 样式与原来完全一致，保持精美 UI */
.login-container {
  width: 100vw;
  height: 100vh;
  display: flex;
  justify-content: center;
  align-items: center;
  background-size: cover;
  background-position: center;
  background-repeat: no-repeat;
  background-color: #f0f2f5;
}

.login-box {
  width: 440px;
  border-radius: 16px;
  border: 1px solid rgba(255, 255, 255, 0.3);
  background: rgba(255, 255, 255, 0.85); 
  backdrop-filter: blur(12px);
  padding: 15px;
  box-shadow: 0 8px 32px 0 rgba(31, 38, 135, 0.2);
}

.header-section {
  text-align: center;
  margin-bottom: 25px;
}

.main-title {
  color: #409EFF; 
  margin: 0 0 8px 0;
  font-size: 28px;
  font-weight: 800;
  letter-spacing: 1px;
}

.sub-title {
  color: #606266;
  margin: 0;
  font-size: 14px;
  font-weight: 500;
}

.auth-tabs {
  margin-top: 5px;
}

:deep(.el-tabs__item) {
  font-size: 16px;
  font-weight: 600;
  height: 50px;
}

:deep(.el-input__wrapper) {
  background-color: rgba(255, 255, 255, 0.6);
}

.submit-btn {
  width: 100%;
  height: 45px;
  font-size: 16px;
  font-weight: bold;
  letter-spacing: 4px;
  margin-top: 10px;
  border-radius: 8px;
}
</style>