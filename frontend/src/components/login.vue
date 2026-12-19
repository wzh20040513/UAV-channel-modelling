<template>
  <div class="login-container" :style="{ backgroundImage: `url(${bgImage})` }">
    <el-card class="login-box" shadow="always">
      <div class="header-section">
        <p class="brand-tag">UAV Channel Platform</p>
        <h2 class="main-title">无人机信道仿真器 v3.0</h2>
        <p class="sub-title">东南大学 · 联合仿真数字孪生平台</p>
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
import { ref, reactive } from 'vue'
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

const normalizeMessage = (value, fallback = '请求失败，请稍后重试。') => {
  if (typeof value === 'string' && value.trim()) return value
  if (Array.isArray(value) && value.length > 0) {
    const first = value[0]
    const msg = first?.msg || first?.message
    if (typeof msg === 'string' && msg.trim()) return msg
    return fallback
  }
  if (value && typeof value === 'object') {
    const msg = value?.msg || value?.message || value?.detail
    if (typeof msg === 'string' && msg.trim()) return msg
  }
  return fallback
}

const validateCredentials = (username, password, withPasswordRules = true) => {
  const u = (username || '').trim()
  if (!u) {
    return '用户名不能为空或仅空白字符'
  }
  if (u.length < 3 || u.length > 32) {
    return '用户名长度必须在 3-32 个字符之间'
  }
  if (!/^[A-Za-z0-9_]+$/.test(u)) {
    return '用户名只能包含字母、数字和下划线'
  }
  if (!withPasswordRules) {
    return ''
  }
  if (!password) {
    return '密码不能为空'
  }
  if (!String(password).trim()) {
    return '密码不能为空或仅空白字符'
  }
  if (String(password).length < 6 || String(password).length > 128) {
    return '密码长度必须在 6-128 个字符之间'
  }
  return ''
}

const getApiErrorMessage = (error, fallbackMessage) => {
  const status = error?.response?.status
  const data = error?.response?.data
  const detail = data?.detail
  const backendMsg = data?.message

  if (typeof backendMsg === 'string' && backendMsg.trim()) return backendMsg
  if (typeof detail === 'string' && detail.trim()) return detail
  if (Array.isArray(detail) && detail.length > 0) {
    const first = detail[0]
    const msg = first?.msg || first?.message
    if (typeof msg === 'string' && msg.trim()) return `请求参数不合法：${msg}`
    return '请求参数不合法，请检查输入格式。'
  }
  if (detail && typeof detail === 'object') {
    const msg = detail?.msg || detail?.message
    if (typeof msg === 'string' && msg.trim()) return msg
  }

  if (status === 422) return '请求参数不合法，请检查账号和密码格式。'
  if (status === 401) return '认证失败，请检查账号密码后重试。'
  if (status === 404) return '接口不存在，请检查后端服务地址配置。'
  if (status === 500) return '后端服务异常，请查看后端日志。'
  if (error?.request) return '无法连接后端服务，请确认后端已启动且 /api 代理配置正确。'
  return fallbackMessage
}

// 🌟 对接后端的登录逻辑 + 路由跳转
const handleLogin = async () => {
  if (!loginForm.username || !loginForm.password) {
    return ElMessage.warning('请填写完整的账号和密码')
  }
  const credentialErr = validateCredentials(loginForm.username, loginForm.password, true)
  if (credentialErr) {
    ElMessage.warning(credentialErr)
    return
  }
  
  try {
    const res = await axios.post('/api/login', {
      username: loginForm.username,
      password: loginForm.password
    })

    if (res.data.status === 'success') {
      const token = res.data.access_token
      if (!token) {
        ElMessage.error('登录响应缺少访问令牌，请检查后端配置')
        return
      }
      ElMessage.success('登录成功，正在进入系统...')
      
      // 保存用户信息和 JWT 令牌，后续请求由 axios 拦截器自动附带。
      localStorage.setItem('currentUser', loginForm.username)
      localStorage.setItem('access_token', token)
      
      setTimeout(() => {
        router.push('/dashboard') // 🌟 核心：命令浏览器飞向大屏！
      }, 1000)
    } else {
      ElMessage.error(normalizeMessage(res.data?.message, '登录失败，请稍后重试。'))
    }
  } catch (error) {
    console.error(error)
    ElMessage.error(getApiErrorMessage(error, '登录失败，请稍后重试。'))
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
  const credentialErr = validateCredentials(registerForm.username, registerForm.password, true)
  if (credentialErr) {
    ElMessage.warning(credentialErr)
    return
  }

  try {
    const res = await axios.post('/api/register', {
      username: registerForm.username,
      password: registerForm.password
    })

    if (res.data.status === 'success') {
      ElMessage.success('注册成功，请登录')
      activeName.value = 'login' 
      
      loginForm.username = registerForm.username
      loginForm.password = '' 
    } else {
      ElMessage.error(normalizeMessage(res.data?.message, '注册失败，请稍后重试。'))
    }
  } catch (error) {
    console.error(error)
    ElMessage.error(getApiErrorMessage(error, '注册失败，请稍后重试。'))
  }
}
</script>

<style scoped>
.login-container {
  position: relative;
  width: 100vw;
  height: 100vh;
  display: flex;
  justify-content: center;
  align-items: center;
  background-size: cover;
  background-position: center;
  background-repeat: no-repeat;
  background-color: #101f38;
}

.login-container::before {
  content: '';
  position: absolute;
  inset: 0;
  background: linear-gradient(135deg, rgba(9, 23, 49, 0.75) 0%, rgba(28, 72, 145, 0.35) 45%, rgba(10, 21, 43, 0.72) 100%);
}

.login-container :deep(.el-card) {
  position: relative;
  z-index: 1;
}

.login-box {
  width: 460px;
  border-radius: 18px;
  border: 1px solid rgba(255, 255, 255, 0.28);
  background: rgba(255, 255, 255, 0.9);
  backdrop-filter: blur(14px);
  padding: 18px;
  box-shadow: 0 12px 40px rgba(7, 20, 45, 0.3);
}

.header-section {
  text-align: center;
  margin-bottom: 22px;
}

.brand-tag {
  display: inline-block;
  padding: 3px 10px;
  margin: 0 0 10px 0;
  border-radius: 999px;
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 0.7px;
  color: #285ba8;
  background: #e9f2ff;
}

.main-title {
  color: #2e5ca9;
  margin: 0 0 8px 0;
  font-size: 26px;
  font-weight: 800;
  letter-spacing: 0.5px;
}

.sub-title {
  color: #55627a;
  margin: 0;
  font-size: 13px;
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
  background-color: rgba(255, 255, 255, 0.8);
  box-shadow: 0 0 0 1px #dce5f4 inset;
}

.submit-btn {
  width: 100%;
  height: 44px;
  font-size: 16px;
  font-weight: 700;
  letter-spacing: 2px;
  margin-top: 8px;
  border-radius: 8px;
}
</style>
