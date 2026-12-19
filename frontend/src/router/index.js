import { createRouter, createWebHistory } from 'vue-router'

const Login = () => import('../components/login.vue')
const MainPanel = () => import('../components/MainPanel.vue')
const MicroDopplerPage = () => import('../components/MicroDopplerPage.vue')

const routes = [
  { 
    path: '/', 
    redirect: '/login' 
  },
  { 
    path: '/login', 
    name: 'Login', 
    component: Login 
  },
  { 
    path: '/dashboard', 
    name: 'Dashboard', 
    component: MainPanel,
    // 路由守卫：存在 access_token 才允许进入受保护页面。
    beforeEnter: (to, from, next) => {
      const token = localStorage.getItem('access_token')
      if (token) {
        next()
      } else {
        next('/login')
      }
    }
  },
  {
    path: '/micro-doppler',
    name: 'MicroDoppler',
    component: MicroDopplerPage,
    beforeEnter: (to, from, next) => {
      const token = localStorage.getItem('access_token')
      if (token) {
        next()
      } else {
        next('/login')
      }
    }
  }
]

const router = createRouter({
  history: createWebHistory(),
  routes
})

export default router
