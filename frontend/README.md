# 前端联调与测试依赖

## 1. 前端运行依赖

- Node.js 18+（建议 20 LTS）
- npm 9+

安装：

```bash
cd frontend
npm install
```

## 2. 前后端联调依赖

- Python 3.10+
- 后端依赖：`pip install -r requirements.txt`
- 启动后端：`python main.py`（默认 `http://127.0.0.1:8000`）

> 说明：`/api/run-simulation` 依赖 MATLAB Engine；仅验证登录/注册链路不需要实际跑 MATLAB 仿真结果。

## 3. 前端接口环境变量

在 `frontend` 下创建 `.env`（可复制 `.env.example`）：

```env
VITE_API_BASE_URL=
VITE_API_PROXY_TARGET=http://127.0.0.1:8000
```

- 开发模式推荐：`VITE_API_BASE_URL` 留空，走 Vite `/api` 代理
- 若前后端分离部署：设置 `VITE_API_BASE_URL=http://你的后端地址`

## 4. 运行与测试

```bash
cd frontend
npm run dev
npm run build
```

## 5. Copilot CLI 在当前环境执行测试的额外依赖

若需要我直接在该终端环境运行命令，还需安装 **PowerShell 7+ (`pwsh`)**。

## 6. 天线阵列参数联动说明

前端天线页的每个阵列会带上以下字段进入 `/api/run-simulation`：

- `role`: `Tx` / `Rx`
- `type`: `ULA` / `UPA` / `Cylindrical`
- `elements_row`, `elements_col`
- `spacing_row`, `spacing_col`
- `rot_x`, `rot_y`, `rot_z`
- `polarization`: `ideal` / `vertical` / `cross`

后端会规范化参数并传给 MATLAB，MATLAB 会把天线参数带入公式：

`G_array(dB) = 10*log10(Ntx*Nrx) - P_pol - P_pointing`

并将天线增益影响注入路径损耗和 AoA 功率结果。
