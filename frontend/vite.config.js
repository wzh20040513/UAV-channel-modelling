import { fileURLToPath, URL } from 'node:url'
import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'
// 🌟 1. 新增引入 Cesium 插件
import cesium from 'vite-plugin-cesium' 

export default defineConfig({
  plugins: [
    vue(),
    cesium() // 🌟 2. 激活 Cesium 插件
  ],
  server: {
    proxy: {
      '/api': {
        target: process.env.VITE_API_PROXY_TARGET || 'http://127.0.0.1:8000',
        changeOrigin: true,
      },
    },
  },
  resolve: {
    alias: {
      // 原来的别名保留不动！
      '@': fileURLToPath(new URL('./src', import.meta.url))
    }
  }
})
