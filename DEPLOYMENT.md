# 🚀 UAV 项目阿里云部署指南

## 📋 前置准备

### 阿里云基础设施
- **ECS 实例**：至少 2 核 4GB 内存（Ubuntu 20.04 LTS 或 CentOS 8+）
- **RDS 数据库**（可选）：若改用 MySQL，新建实例
- **负载均衡/CDN**（可选）：用于域名映射和加速

### 本地环境
- Docker 和 Docker Compose 已安装
- Git 已安装
- 一个强密钥：
  ```bash
  python -c "import secrets; print(secrets.token_urlsafe(32))"
  ```

---

## 🧩 宝塔面板部署方案

如果你打算直接用阿里云 ECS 上的宝塔页面部署，推荐按下面这条线走：前端交给 Nginx 静态站点，后端交给宝塔的 Python 项目管理器，`/api` 走反向代理。

### 1️⃣ 宝塔面板准备
- 在阿里云 ECS 上安装宝塔 Linux 面板。
- 在“软件商店”里安装 `Nginx`、`Python项目管理器`、`Supervisor`（可选）。
- 确认服务器安全组放行 `80`、`443`，如果后端单独暴露端口，临时测试时再放行 `8000`。

### 2️⃣ 上传项目代码
- 在宝塔“文件”里创建站点目录，例如 `/www/wwwroot/uav`。
- 将项目代码上传到该目录，至少包含 `main.py`、`requirements.txt`、`matlab_engine/`、`frontend/`。
- 在项目根目录放好 `.env`，可直接复制 `.env.example` 后修改。

### 3️⃣ 配置后端 Python 项目
- 打开“Python项目管理器”，新增项目。
- 项目路径选择你的后端根目录，例如 `/www/wwwroot/uav`。
- Python 版本选 `3.10+`。
- 安装依赖：`pip install -r requirements.txt`。
- 启动命令建议填写：
   ```bash
   uvicorn main:app --host 127.0.0.1 --port 8000
   ```
- 在项目环境变量里配置：
   ```env
   APP_ENV=production
   SECRET_KEY=你的强随机密钥
   DATABASE_URL=sqlite:////www/wwwroot/uav/users.db
   MATLAB_ENGINE_PATH=/www/wwwroot/uav/matlab_engine
   CORS_ORIGINS=https://你的域名
   ```

### 4️⃣ 配置前端站点
- 先在本地执行前端构建：
   ```bash
   cd frontend
   npm install
   npm run build
   ```
- 将 `frontend/dist/` 的内容上传到宝塔站点目录，例如 `/www/wwwroot/uav-web/`。
- 在宝塔“网站”里新建站点，域名指向这个目录。
- 若前端需要访问后端，确保前端里 `/api` 请求通过 Nginx 反向代理到 `127.0.0.1:8000`。

### 5️⃣ 配置 Nginx 反向代理
- 在宝塔“网站” -> “设置” -> “反向代理”里新增规则：
   - 代理名称：`api`
   - 目标 URL：`http://127.0.0.1:8000`
   - 代理目录：`/api/`
- 如果前后端同域部署，前端直接请求 `/api/...` 即可。

### 6️⃣ 测试顺序
- 先访问后端接口：`http://你的服务器IP:8000/docs` 或通过反代后的域名。
- 再访问前端首页，看是否能登录、拉取仿真结果。
- 如果 MATLAB 初始化失败，先确认服务器上能正常安装 `matlab.engine`，以及 `MATLAB_ENGINE_PATH` 是否存在。

### 7️⃣ 宝塔部署适合的场景
- 你想通过页面点选完成配置，不想先上 Docker。
- 你希望前端静态文件和 Python 后端分开管理。
- 你可以接受在宝塔里分别维护站点、反向代理和 Python 项目。

---

## 🔧 快速部署步骤

### 1️⃣ 在阿里云 ECS 上准备环境

```bash
# SSH 登录 ECS
ssh -i your-key.pem root@your-ecs-public-ip

# 更新系统
sudo yum update -y  # CentOS
# 或
sudo apt update && sudo apt upgrade -y  # Ubuntu

# 安装 Docker
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh
sudo usermod -aG docker $USER
newgrp docker

# 安装 Docker Compose
sudo curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
sudo chmod +x /usr/local/bin/docker-compose

# 验证
docker --version
docker-compose --version
```

### 2️⃣ 克隆项目到 ECS

```bash
cd /opt
git clone https://github.com/your-username/uav-project.git
cd uav-project
```

### 3️⃣ 配置环境变量

复制 `.env.example` 为 `.env` 并修改：

```bash
cp .env.example .env
nano .env
```

**关键配置项**：

```env
APP_ENV=production
SECRET_KEY=<your-strong-secret-from-step-0>
DATABASE_URL=sqlite:////data/users.db
CORS_ORIGINS=https://your-aliyun-domain.com,https://www.your-aliyun-domain.com
```

如果用**阿里云 RDS MySQL**，改为：
```env
DATABASE_URL=mysql+pymysql://uav_user:password@rds-host.aliyuncs.com:3306/uav_db
```

### 4️⃣ 构建前端（在本地或 ECS 上）

```bash
cd frontend
npm install
npm run build  # 生成 dist 文件夹
cd ..
```

### 5️⃣ 启动 Docker 容器

```bash
# 后台启动
docker-compose up -d

# 查看日志
docker-compose logs -f backend

# 查看容器状态
docker-compose ps
```

### 6️⃣ 验证部署

```bash
# 后端 API 健康检查
curl http://localhost:8000/docs

# 前端页面
curl http://localhost/

# 缓存统计（需要登录）
curl -H "Authorization: Bearer YOUR_TOKEN" http://localhost:8000/api/cache/stats
```

---

## 🔐 安全建议

### ✅ 必做清单

1. **修改 SECRET_KEY**
   - 绝不使用默认值
   - 定期轮换（每 3 个月）

2. **HTTPS 配置**
   - 使用 Let's Encrypt 免费证书：
   ```bash
   sudo apt install certbot python3-certbot-nginx -y
   sudo certbot certonly --standalone -d your-aliyun-domain.com
   ```
   - 在 nginx.conf 添加 SSL 指令（见下）

3. **数据库备份**
   ```bash
   # SQLite 定期备份
   docker exec uav-backend cp /data/users.db /data/users.db.backup
   # 上传到阿里云 OSS
   ```

4. **防火墙规则**
   - 只开放 80、443 端口
   - 关闭 SSH 默认端口或改为非标准端口
   - 阿里云安全组配置参考：
     - HTTP: 0.0.0.0/0 → 80
     - HTTPS: 0.0.0.0/0 → 443
     - SSH: 仅你的 IP → 22

5. **监控和告警**
   - 使用阿里云 CloudMonitor
   - 设置 CPU/内存/磁盘 告警

---

## 📝 HTTPS 配置示例（nginx.conf）

如果已有 Let's Encrypt 证书：

```nginx
server {
    listen 443 ssl http2;
    server_name your-aliyun-domain.com;

    ssl_certificate /etc/letsencrypt/live/your-aliyun-domain.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/your-aliyun-domain.com/privkey.pem;
    
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers HIGH:!aNULL:!MD5;
    ssl_prefer_server_ciphers on;

    # ... 其他配置同上
}

# HTTP 重定向到 HTTPS
server {
    listen 80;
    server_name your-aliyun-domain.com;
    return 301 https://$server_name$request_uri;
}
```

---

## 🆘 常见问题排查

### 问题 1: MATLAB 初始化失败
```
ERROR: MATLAB 初始化失败: No module named 'matlab'
```
**解决**：
```bash
# ECS 上需要手动安装 MATLAB Engine for Python
# 需要 MATLAB 许可证
pip install matlabengine
```

### 问题 2: 数据库权限错误
```
ERROR: /data/users.db: Permission denied
```
**解决**：
```bash
docker-compose exec backend chmod 777 /data
```

### 问题 3: 前端 API 跨域失败
```
CORS Error: Origin not allowed
```
**解决**：检查 `.env` 的 CORS_ORIGINS 是否包含你的前端域名：
```bash
# 如果用 http://localhost:3000
CORS_ORIGINS=http://localhost:3000,http://localhost:8000

# 改成对应云域名
CORS_ORIGINS=https://your-domain.com,https://api.your-domain.com
```

### 问题 4: 容器崩溃
```bash
# 查看详细日志
docker-compose logs backend --tail=100

# 进入容器调试
docker-compose exec backend bash
```

---

## 📊 监控和维护

### 日志查看
```bash
# 后端日志
docker-compose logs -f backend

# Nginx 日志
docker-compose logs -f frontend

# 所有容器日志
docker-compose logs -f
```

### 定期备份
```bash
# 备份脚本
#!/bin/bash
BACKUP_DIR="/opt/uav-backups"
mkdir -p $BACKUP_DIR
docker exec uav-backend cp /data/users.db $BACKUP_DIR/users.db.$(date +%Y%m%d)
```

### 更新部署
```bash
# 拉取最新代码
git pull origin main

# 重新构建并启动
docker-compose down
docker-compose up -d --build
```

---

## 🎯 性能优化（可选）

### 增加缓存 TTL
```env
# 在 .env 中添加（需改 main.py 代码支持）
CACHE_TTL_SECONDS=3600
```

### 数据库迁移到 RDS
```env
DATABASE_URL=mysql+pymysql://uav_user:strong-pwd@uav-rds.c.aliyun.com:3306/uav_db
```

### 使用 CDN 加速静态资源
- 配置阿里云 CDN
- 修改 nginx.conf：
```nginx
location ~* \.(js|css|png|jpg|jpeg|gif|svg)$ {
    add_header Access-Control-Allow-Origin "*";
}
```

---

## ✨ 完成检查清单

- [ ] ECS 实例已创建并能 SSH 登录
- [ ] Docker/Docker Compose 已安装
- [ ] 项目代码已上传到 ECS
- [ ] `.env` 文件已配置（SECRET_KEY 已改强密钥）
- [ ] 前端已构建（`npm run build`）
- [ ] Docker 容器已启动（`docker-compose up -d`）
- [ ] 后端 API 能正常访问
- [ ] 前端能正常访问
- [ ] MATLAB 集成已测试（可选）
- [ ] HTTPS 证书已配置
- [ ] 备份脚本已设置
- [ ] 监控告警已配置

---

祝部署顺利！有任何问题可以查看容器日志或联系技术支持。
