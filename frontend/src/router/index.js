import { createRouter, createWebHistory } from 'vue-router'

const Login = () => import('../components/login.vue')
const MainPanel = () => import('../components/MainPanel.vue')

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
    // 🌟 路由守卫：只有登录了（有令牌）才能进大屏
    beforeEnter: (to, from, next) => {
      if (localStorage.getItem('is_logged_in') === 'true') {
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
