import os
import matlab.engine
import itertools
import numpy as np
import sqlite3 
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

# 初始化 FastAPI 应用
app = FastAPI()
# 配置跨域请求 (CORS)，允许前端 Vue 访问后端
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"], 
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ====== 🌟 新增模块：数据库初始化 ======
def init_db():
    # 连接到 SQLite 数据库（
    conn = sqlite3.connect('users.db')
    cursor = conn.cursor()
    # 创建用户表：id 
    cursor.execute('''
        CREATE TABLE IF NOT EXISTS users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            username TEXT UNIQUE NOT NULL,
            password TEXT NOT NULL
        )
    ''')
    conn.commit()
    conn.close()

# 执行建表操作！
init_db()
class AuthForm(BaseModel):
    username: str
    password: str

#新增接口：用户注册
@app.post("/api/register")
async def register(form: AuthForm):
    try:
        conn = sqlite3.connect('users.db')
        cursor = conn.cursor()
        # 执行插入操作：把前端传来的账号密码存入硬盘
        cursor.execute("INSERT INTO users (username, password) VALUES (?, ?)", 
                       (form.username, form.password))
        conn.commit()
        return {"status": "success", "message": "注册成功"}
    except sqlite3.IntegrityError:
        # UNIQUE 约束触发，说明这个用户名已经被别人注册过了
        return {"status": "error", "message": "用户名已存在，请换一个账号名"}
    except Exception as e:
        return {"status": "error", "message": f"注册失败: {str(e)}"}
    finally:
        conn.close()

# ====== 🌟 新增接口：用户登录 ======
@app.post("/api/login")
async def login(form: AuthForm):
    try:
        conn = sqlite3.connect('users.db')
        cursor = conn.cursor()
        # 结构化查询：去数据库里比对有没有这个账号和对应的密码
        cursor.execute("SELECT * FROM users WHERE username = ? AND password = ?", 
                       (form.username, form.password))
        user = cursor.fetchone() # 尝试抓取匹配的第一条记录
        
        if user:
            # 查到了，说明身份合法！
            return {"status": "success", "message": "登录成功"}
        # 没查到，说明要么账号错，要么密码错
        return {"status": "error", "message": "账号或密码错误"}
    except Exception as e:
        return {"status": "error", "message": f"登录异常: {str(e)}"}
    finally:
        conn.close()


# ====== 极其关键：启动并定位 MATLAB 引擎 ======
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
matlab_code_path = os.path.join(BASE_DIR, "matlab_engine")

print("正在后台唤醒 MATLAB ，大约需要5-10秒，请稍候...")
eng = matlab.engine.start_matlab()

# 让 MATLAB 引擎将工作目录切换到存放 .m 文件的位置
eng.cd(matlab_code_path)
print(" MATLAB 引擎准备就绪！工作目录已切换至:", matlab_code_path)

# 定义前端传过来的 JSON 数据结构 (契约)
class SimulationPayload(BaseModel):
    system: dict
    tracks: dict

# 架构师专属工具：安全展平 MATLAB 矩阵
def flatten_mat(mat_arr):
    if not mat_arr:
        return []
    try:
        return list(itertools.chain.from_iterable(mat_arr))
    except Exception:
        return list(mat_arr)

# ====== 核心接口：接收仿真请求 ======
@app.post("/api/run-simulation")
async def run_simulation(payload: dict): 
    try:
        # 1. 提取前端发来的 3 个核心参数
        freq = payload.get("system", {}).get("center_freq", 2.6)
        # 🛡️ 安全兜底：修改为一定能跑通的地面场景（防崩溃）
        scenario_name = payload.get("system", {}).get("scenario", "sub-6GHz_UMi_LOS") 
        
        rx_points = payload.get("tracks", {}).get("rx_points", [])
        speed = rx_points[0].get("velocity", 10.0) if len(rx_points) > 0 else 10.0
        
        print(f"🚀 启动仿真: 频率={freq}GHz, 速度={speed}m/s, 场景={scenario_name}")
        
        # 2. 调用 MATLAB：传入 3 个参数，接住 13 个返回值！(增加 nargout=13)
        res = eng.example_CIR(float(freq), float(speed), scenario_name, nargout=13)
        
        # 3. 按顺序解包这 13 个变量，把 rx_pos_history 接住
        (d3d, pl, t, tacf, fd, psd, ds_x, ds_y, lcr_x, lcr_y, aoa, power, rx_pos_history) = res

        # 4. 打包成前端需要的 JSON 格式发回去
        return {
            "status": "success",
            "message": "仿真计算完成",
            "dist_x": np.array(d3d).flatten().tolist(),
            "pl_y": np.array(pl).flatten().tolist(),
            "tacf_x": np.array(t).flatten().tolist(),
            "tacf_y": np.array(tacf).flatten().tolist(),
            "psd_x": np.array(fd).flatten().tolist(),
            "psd_y": np.array(psd).flatten().tolist(),
            "ds_x": np.array(ds_x).flatten().tolist(),
            "ds_y": np.array(ds_y).flatten().tolist(),
            "lcr_x": np.array(lcr_x).flatten().tolist(),
            "lcr_y": np.array(lcr_y).flatten().tolist(),
            
            # 雷达数据，包装在 aoa_data 里
            "aoa_data": {
                "angles": np.array(aoa).flatten().tolist(),
                "powers": np.array(power).flatten().tolist()
            },
            
            # 💎 绝杀数据：无人机 3D 飞行航迹历史坐标！
            # 注意：这是 N x 3 的矩阵，直接 tolist() 转成嵌套数组发给 Vue 的 Three.js 画图
            "rx_pos_history": np.array(rx_pos_history).tolist()
        }
    except Exception as e:
        import traceback
        traceback.print_exc() # 在终端打印详细错误，方便调试
        return {
            "status": "error",
            "message": f"仿真出错: {str(e)}"
        }

if __name__ == "__main__":
    import uvicorn
    # 启动后端服务，跑在本地的 8000 端口
    uvicorn.run(app, host="127.0.0.1", port=8000)