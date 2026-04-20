<template>
  <div id="app-root">
    <router-view></router-view>
  </div>
</template>

<script setup>
// App.vue 现在不需要任何逻辑了，只负责提供根容器
</script>

<style>
#app-root { 
  height: 100vh; 
  width: 100vw; 
  margin: 0; 
  padding: 0; 
  overflow: hidden; 
}
body { margin: 0; }
</style>