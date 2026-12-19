# UAV

无人机信道建模仿真平台（FastAPI + Vue + MATLAB Engine）。

## 项目结构

- `main.py`：后端入口，提供登录认证与仿真 API
- `matlab_engine/`：MATLAB 信道仿真脚本与 6GPCM 引擎
- `frontend/`：Vue 前端
- `Dockerfile` / `docker-compose.yml` / `nginx.conf`：容器化部署
- `DEPLOYMENT.md`：阿里云部署详细指南

## 环境配置说明

项目使用 `.env` 管理环境变量。以 `.env.example` 为模板创建 `.env`，生产环境建议通过容器环境变量或密钥管理服务注入，不要提交 `.env` 到版本库。

本地开发：

```bash
cp .env.example .env
```

### 环境变量说明

- `APP_ENV`：运行环境，`development` 或 `production`
- `DATABASE_URL`：数据库连接串，当前支持 SQLite（如 `sqlite:///users.db`），可切换 `mysql+pymysql://user:password@host:3306/uav_db`
- `SECRET_KEY`：JWT 签名密钥，生产环境必须替换为强随机值：
  ```bash
  python -c "import secrets; print(secrets.token_urlsafe(32))"
  ```
- `ALGORITHM`：JWT 算法，默认 `HS256`
- `ACCESS_TOKEN_EXPIRE_HOURS`：JWT 访问令牌过期时间（小时），默认 `24`
- `MATLAB_ENGINE_PATH`：MATLAB 脚本目录相对路径，默认 `matlab_engine`
- `MATLAB_INITIALIZATION_TIMEOUT`：MATLAB 引擎初始化超时（秒）
- `CORS_ORIGINS`：允许的前端来源，多个用逗号分隔
- `DEFAULT_FREQUENCY`：仿真默认载波频率（GHz），默认 `2.6`
- `DEFAULT_SCENARIO`：仿真默认场景，默认 `sub-6GHz_UMi_LOS`
- `SIMULATION_TIMEOUT`：单次仿真超时（秒），默认 `30`
- `LOG_LEVEL`：日志级别（可选）

## 本地启动

1. 安装 Python 依赖：
   ```bash
   pip install -r requirements.txt
   ```
2. 准备 MATLAB（R2021a 及以上）并安装 MATLAB Engine API for Python，或确认本机 `matlab` 命令可用
3. 启动后端：
   ```bash
   python main.py
   ```
   后端监听 `127.0.0.1:8000`，接口文档见 `http://127.0.0.1:8000/docs`
4. 启动前端：
   ```bash
   cd frontend
   npm install
   npm run dev
   ```
   前端开发服务器默认 `http://localhost:5173`

## Docker 部署

```bash
docker compose up -d --build
```

- 后端：`8000` 端口，数据库持久化在 `uav_data` 卷
- 前端：`80`/`443` 端口，Nginx 托管 `frontend/dist` 静态产物并反代 `/api`
- 生产密钥通过环境变量 `SECRET_KEY` 注入，切勿写进代码或配置文件

详细流程（含宝塔面板方案、SSL 证书、常见问题）见 `DEPLOYMENT.md`。

## 安全注意事项

- 不要提交 `.env` 文件
- 生产环境务必替换 `SECRET_KEY`，通过操作系统环境变量或 CI/CD 注入
- 不要重复使用 `SECRET_KEY`，`CORS_ORIGINS` 应仅包含实际域名

> AI生成
