# 🚀 快速部署参考

## Windows 本地快速测试

```powershell
# 1. 复制环境配置
Copy-Item .env.example .env

# 2. 修改 .env（至少改 SECRET_KEY）
notepad .env

# 3. 启动服务
.\deploy.ps1 -Command start

# 查看日志
.\deploy.ps1 -Command logs

# 停止服务
.\deploy.ps1 -Command stop
```

## Linux/Mac 快速测试

```bash
# 1. 复制环境配置
cp .env.example .env

# 2. 修改 .env（至少改 SECRET_KEY）
nano .env

# 3. 启动服务
chmod +x deploy.sh
./deploy.sh start

# 查看日志
./deploy.sh logs

# 停止服务
./deploy.sh stop
```

## 阿里云 ECS 部署

### 前置条件
- ECS 实例（2核 4GB，Ubuntu 20.04+）
- 已安装 Docker 和 Docker Compose

### 部署步骤

```bash
# SSH 登录 ECS
ssh -i key.pem root@your-ecs-ip

# 克隆项目
cd /opt
git clone <your-repo> uav-project
cd uav-project

# 配置环境
cp .env.example .env
# 编辑 .env：
# - APP_ENV=production
# - SECRET_KEY=<strong-random-key>
# - CORS_ORIGINS=https://your-domain.com
nano .env

# 构建和启动
./deploy.sh start

# 验证
curl http://localhost:8000/docs
curl http://localhost/
```

## 配置查清单

### 最关键的 3 项

1. **SECRET_KEY**（必改！）
   ```bash
   python -c "import secrets; print(secrets.token_urlsafe(32))"
   ```
   粘贴到 `.env`

2. **CORS_ORIGINS**（部署时改）
   ```env
   CORS_ORIGINS=https://your-aliyun-domain.com
   ```

3. **DATABASE_URL**（可选，默认 SQLite）
   ```env
   # SQLite（推荐小规模）
   DATABASE_URL=sqlite:////data/users.db
   
   # MySQL（生产推荐）
   DATABASE_URL=mysql+pymysql://user:pwd@host:3306/uav_db
   ```

## 常见端口

| 服务 | 端口 | 说明 |
|------|------|------|
| 前端 | 80 | Nginx 静态服务 |
| 后端 | 8000 | FastAPI |
| 数据库 | - | SQLite（本地）或 RDS |

## 故障排查

### 后端启动失败
```bash
docker-compose logs backend --tail=50
```

### 前端无法连接后端
```bash
# 检查 CORS_ORIGINS 配置
grep CORS_ORIGINS .env

# 检查代理配置
# nginx.conf 中 /api 代理是否正确
```

### MATLAB 初始化失败
```bash
# 需要在 ECS 上装 MATLAB Engine
pip install matlabengine

# 或使用 Docker 自定义镜像
# Dockerfile 中添加 RUN pip install matlabengine
```

## 📚 更详细的文档

参考 [DEPLOYMENT.md](DEPLOYMENT.md) 获取完整的部署指南。

## 监控

```bash
# 查看容器状态
docker-compose ps

# 实时日志
docker-compose logs -f

# 进入后端容器
docker-compose exec backend bash

# 进入前端容器
docker-compose exec frontend sh
```

## 更新部署

```bash
# 拉取最新代码
git pull origin main

# 重新构建和启动
./deploy.sh restart
```

---

**部署问题？** 查看 DEPLOYMENT.md 的 🆘 常见问题排查 部分
