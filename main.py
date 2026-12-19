import os
import re
import json
import hashlib
import threading
import asyncio
import matlab.engine
import itertools
import numpy as np
import sqlite3
from datetime import datetime, timedelta
from typing import Optional
from pathlib import Path
from fastapi import FastAPI, Header, HTTPException, status
from fastapi.middleware.cors import CORSMiddleware
from passlib.context import CryptContext
from passlib.exc import UnknownHashError
from pydantic import BaseModel, validator
from dotenv import load_dotenv
from jose import JWTError, jwt

load_dotenv()
pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")

# ====== 配置加载 ======
# 说明：
# - 开发环境可通过 .env 提供配置；
# - 生产环境应通过系统环境变量注入，不依赖 .env 文件。
APP_ENV = os.getenv("APP_ENV", "development").strip().lower()
BASE_DIR = Path(__file__).resolve().parent

# 数据库配置
DATABASE_URL = os.getenv("DATABASE_URL", "sqlite:///users.db")

# 认证配置
SECRET_KEY = os.getenv("SECRET_KEY", "your-super-secret-key-change-this-in-production")
ALGORITHM = os.getenv("ALGORITHM", "HS256")
ACCESS_TOKEN_EXPIRE_HOURS = int(os.getenv("ACCESS_TOKEN_EXPIRE_HOURS", "24"))

# MATLAB 配置
MATLAB_ENGINE_PATH = os.getenv("MATLAB_ENGINE_PATH", "matlab_engine")
MATLAB_INITIALIZATION_TIMEOUT = int(os.getenv("MATLAB_INITIALIZATION_TIMEOUT", "30"))

# CORS 配置
CORS_ORIGINS = os.getenv(
    "CORS_ORIGINS",
    "http://localhost:5173,http://127.0.0.1:5173,http://localhost:8000,http://127.0.0.1:8000",
)

# 仿真配置
DEFAULT_FREQUENCY = float(os.getenv("DEFAULT_FREQUENCY", "2.6"))
DEFAULT_SCENARIO = os.getenv("DEFAULT_SCENARIO", "sub-6GHz_UMi_LOS")
SIMULATION_TIMEOUT = int(os.getenv("SIMULATION_TIMEOUT", "30"))

def parse_sqlite_database_path(database_url: str) -> str:
    if not database_url.startswith("sqlite:///"):
        raise RuntimeError("DATABASE_URL 配置无效，当前仅支持 sqlite:/// 开头")
    db_path = database_url.replace("sqlite:///", "", 1).strip()
    if not db_path:
        raise RuntimeError("DATABASE_URL 配置无效，数据库路径不能为空")
    return db_path

DB_PATH = parse_sqlite_database_path(DATABASE_URL)

def validate_config() -> None:
    # 生产环境必须使用非默认密钥，防止令牌被伪造。
    if APP_ENV == "production" and SECRET_KEY == "your-super-secret-key-change-this-in-production":
        raise RuntimeError("生产环境必须配置 SECRET_KEY，且不能使用默认值")
    if ACCESS_TOKEN_EXPIRE_HOURS <= 0:
        raise RuntimeError("ACCESS_TOKEN_EXPIRE_HOURS 必须是正整数")
    if DEFAULT_FREQUENCY <= 0:
        raise RuntimeError("DEFAULT_FREQUENCY 必须大于 0")
    if not DEFAULT_SCENARIO.strip():
        raise RuntimeError("DEFAULT_SCENARIO 不能为空")
    if SIMULATION_TIMEOUT <= 0:
        raise RuntimeError("SIMULATION_TIMEOUT 必须是正整数")
    if MATLAB_INITIALIZATION_TIMEOUT <= 0:
        raise RuntimeError("MATLAB_INITIALIZATION_TIMEOUT 必须是正整数")
    matlab_path = (BASE_DIR / MATLAB_ENGINE_PATH).resolve()
    if not matlab_path.exists():
        raise RuntimeError(f"MATLAB_ENGINE_PATH 不存在: {matlab_path}")

validate_config()

# 初始化 FastAPI 应用
app = FastAPI()

# ====== 仿真缓存（内存版） ======
# 说明：
# - 初期采用进程内字典缓存，部署简单；
# - 后续可平滑替换为 Redis（只需替换 get/set/clear 实现）。
SIMULATION_CACHE = {}
CACHE_STATS = {"hits": 0, "misses": 0}
CACHE_LOCK = threading.RLock()

# MATLAB 引擎全局状态
eng = None
matlab_init_error = None
matlab_init_lock = threading.RLock()

# 从环境变量读取允许的跨域来源（逗号分隔），并做清洗。
# 兼容性说明：
# 1) 若未配置 CORS_ORIGINS，则使用本地开发默认值，避免旧环境直接报错。
# 2) 使用显式白名单替代 "*"，可避免任意站点携带凭证访问接口的风险。
cors_origins_env = CORS_ORIGINS
allowed_origins = [origin.strip() for origin in cors_origins_env.split(",") if origin.strip()]
if not allowed_origins:
    allowed_origins = [
        "http://localhost:5173",
        "http://127.0.0.1:5173",
        "http://localhost:8000",
        "http://127.0.0.1:8000",
    ]

# 配置跨域请求 (CORS)：
# - allow_origins: 仅允许环境变量中声明的可信域名
# - allow_methods: 仅开放业务所需的 GET/POST，减少不必要攻击面
# - allow_headers: 仅开放常用且必要的请求头
app.add_middleware(
    CORSMiddleware,
    allow_origins=allowed_origins,
    allow_credentials=True,
    allow_methods=["GET", "POST"],
    allow_headers=["Content-Type", "Authorization"],
)

# ====== 🌟 新增模块：数据库初始化 ======
def init_db():
    # 连接到 SQLite 数据库（
    conn = sqlite3.connect(DB_PATH)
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

    @validator("username")
    def validate_username(cls, value: str) -> str:
        username = value.strip() if value is not None else ""
        if not username:
            raise ValueError("用户名不能为空或仅空白字符")
        if not 3 <= len(username) <= 32:
            raise ValueError("用户名长度必须在3-32字符之间")
        if not re.fullmatch(r"[A-Za-z0-9_]+", username):
            raise ValueError("用户名只能包含字母、数字和下划线")
        return username

    @validator("password")
    def validate_password(cls, value: str) -> str:
        if value is None or value == "":
            raise ValueError("密码不能为空")
        if not value.strip():
            raise ValueError("密码不能为空或仅空白字符")
        if not 6 <= len(value) <= 128:
            raise ValueError("密码长度必须在6-128字符之间")
        return value

def create_access_token(data: dict) -> str:
    # 复制原始载荷并写入过期时间，防止 token 永不过期。
    to_encode = data.copy()
    expire = datetime.utcnow() + timedelta(hours=ACCESS_TOKEN_EXPIRE_HOURS)
    to_encode.update({"exp": expire})
    return jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)

def get_current_user(token: str) -> str:
    credentials_exception = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="无效或过期的访问令牌",
        headers={"WWW-Authenticate": "Bearer"},
    )
    try:
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
        username = payload.get("sub")
        if not username:
            raise credentials_exception
        return username
    except JWTError:
        raise credentials_exception

def extract_bearer_token(authorization: Optional[str]) -> str:
    if not authorization:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="缺少 Authorization 请求头",
            headers={"WWW-Authenticate": "Bearer"},
        )
    scheme, _, token = authorization.partition(" ")
    if scheme.lower() != "bearer" or not token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authorization 格式错误，应为: Bearer <token>",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return token.strip()

def verify_password(plain_password: str, stored_password: str) -> bool:
    try:
        # 优先按 bcrypt hash 校验，避免明文密码参与数据库匹配。
        return pwd_context.verify(plain_password, stored_password)
    except (UnknownHashError, ValueError):
        # 兼容旧数据库中的明文密码，允许老用户继续登录。
        return plain_password == stored_password

#新增接口：用户注册
@app.post("/api/register")
async def register(form: AuthForm):
    try:
        conn = sqlite3.connect(DB_PATH)
        cursor = conn.cursor()
        # 注册前先加密密码，数据库只保存 bcrypt hash。
        hashed_pwd = pwd_context.hash(form.password)
        cursor.execute("INSERT INTO users (username, password) VALUES (?, ?)", 
                       (form.username, hashed_pwd))
        conn.commit()
        # 注册成功后不自动登录，要求用户显式登录获取 access_token。
        return {"status": "success", "message": "注册成功，请登录后获取访问令牌"}
    except sqlite3.IntegrityError:
        # UNIQUE 约束触发，说明这个用户名已经被别人注册过了
        return {"status": "error", "message": "用户名已存在，请换一个账号名"}
    except ValueError as e:
        return {"status": "error", "message": str(e)}
    except Exception as e:
        return {"status": "error", "message": f"注册失败: {str(e)}"}
    finally:
        conn.close()

# ====== 🌟 新增接口：用户登录 ======
@app.post("/api/login")
async def login(form: AuthForm):
    try:
        conn = sqlite3.connect(DB_PATH)
        cursor = conn.cursor()
        # 只查询密码字段，随后用 passlib 在应用层验证 hash。
        cursor.execute("SELECT password FROM users WHERE username = ?", 
                       (form.username,))
        user = cursor.fetchone() # 尝试抓取匹配的第一条记录
        
        if user and verify_password(form.password, user[0]):
            # 密码 hash 验证通过，说明身份合法！
            access_token = create_access_token({"sub": form.username})
            return {
                "status": "success",
                "message": "登录成功",
                "access_token": access_token,
                "token_type": "bearer"
            }
        # 没查到，说明要么账号错，要么密码错
        return {"status": "error", "message": "账号或密码错误"}
    except ValueError as e:
        return {"status": "error", "message": str(e)}
    except Exception as e:
        return {"status": "error", "message": f"登录异常: {str(e)}"}
    finally:
        conn.close()


matlab_code_path = str((BASE_DIR / MATLAB_ENGINE_PATH).resolve())

def _start_matlab_engine_sync():
    local_eng = matlab.engine.start_matlab()
    local_eng.cd(matlab_code_path)
    return local_eng

async def init_matlab_engine():
    global eng, matlab_init_error
    # 避免并发重复初始化
    with matlab_init_lock:
        if eng is not None:
            return
        matlab_init_error = None
    print("MATLAB 引擎开始后台初始化...")
    loop = asyncio.get_running_loop()
    try:
        engine = await asyncio.wait_for(
            loop.run_in_executor(None, _start_matlab_engine_sync),
            timeout=MATLAB_INITIALIZATION_TIMEOUT
        )
        with matlab_init_lock:
            eng = engine
        print(f"MATLAB 引擎初始化完成，工作目录: {matlab_code_path}")
    except Exception as e:
        with matlab_init_lock:
            matlab_init_error = str(e)
        print(f"MATLAB 引擎初始化失败: {e}")

@app.on_event("startup")
async def startup():
    # 后台初始化，不阻塞 FastAPI 启动速度
    asyncio.create_task(init_matlab_engine())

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

def get_cache_key(payload: dict) -> str:
    # sort_keys=True 保证相同语义的 payload 生成稳定 key（不受字段顺序影响）。
    normalized_payload = json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return hashlib.md5(normalized_payload.encode("utf-8")).hexdigest()

def normalize_antenna_configs(raw_antennas) -> list[dict]:
    antennas = raw_antennas if isinstance(raw_antennas, list) else []
    normalized = []
    for idx, ant in enumerate(antennas):
        if not isinstance(ant, dict):
            continue
        role_raw = str(ant.get("role", "tx")).strip().lower()
        role = "tx" if role_raw not in {"tx", "rx"} else role_raw
        array_type_raw = str(ant.get("type", "ULA")).strip().upper()
        array_type = array_type_raw if array_type_raw in {"ULA", "UPA", "CYLINDRICAL"} else "ULA"
        elements_row = int(ant.get("elements_row", 1) or 1)
        elements_col = int(ant.get("elements_col", 1) or 1)
        spacing_row = float(ant.get("spacing_row", 0.5) or 0.5)
        spacing_col = float(ant.get("spacing_col", 0.5) or 0.5)
        rot_x = float(ant.get("rot_x", 0) or 0)
        rot_y = float(ant.get("rot_y", 0) or 0)
        rot_z = float(ant.get("rot_z", 0) or 0)
        polarization_raw = str(ant.get("polarization", "vertical")).strip().lower()
        polarization = polarization_raw if polarization_raw in {"ideal", "vertical", "cross"} else "vertical"
        normalized.append({
            "name": str(ant.get("name", f"Antenna_{idx + 1}")).strip() or f"Antenna_{idx + 1}",
            "role": role,
            "type": array_type,
            "elements_row": max(1, elements_row),
            "elements_col": max(1, elements_col),
            "spacing_row": max(0.1, spacing_row),
            "spacing_col": max(0.1, spacing_col),
            "rot_x": rot_x,
            "rot_y": rot_y,
            "rot_z": rot_z,
            "polarization": polarization,
        })

    tx_exists = any(item["role"] == "tx" for item in normalized)
    rx_exists = any(item["role"] == "rx" for item in normalized)
    if not tx_exists:
        normalized.insert(0, {
            "name": "Auto_Tx_Array",
            "role": "tx",
            "type": "ULA",
            "elements_row": 1,
            "elements_col": 16,
            "spacing_row": 0.5,
            "spacing_col": 0.5,
            "rot_x": 45.0,
            "rot_y": 0.0,
            "rot_z": 60.0,
            "polarization": "vertical",
        })
    if not rx_exists:
        normalized.append({
            "name": "Auto_Rx_Array",
            "role": "rx",
            "type": "ULA",
            "elements_row": 1,
            "elements_col": 2,
            "spacing_row": 0.5,
            "spacing_col": 0.5,
            "rot_x": 30.0,
            "rot_y": 0.0,
            "rot_z": 30.0,
            "polarization": "vertical",
        })
    return normalized

def calculate_antenna_gain_db(antenna_configs: list[dict]) -> float:
    tx_cfg = next((item for item in antenna_configs if item.get("role") == "tx"), None)
    rx_cfg = next((item for item in antenna_configs if item.get("role") == "rx"), None)
    if not tx_cfg or not rx_cfg:
        return 0.0
    tx_elements = max(1, int(tx_cfg.get("elements_row", 1)) * int(tx_cfg.get("elements_col", 1)))
    rx_elements = max(1, int(rx_cfg.get("elements_row", 1)) * int(rx_cfg.get("elements_col", 1)))
    tx_polar = str(tx_cfg.get("polarization", "vertical")).lower()
    rx_polar = str(rx_cfg.get("polarization", "vertical")).lower()
    pol_penalty = 0.0 if ("ideal" in {tx_polar, rx_polar} or tx_polar == rx_polar) else 3.0
    tx_rot = np.array([float(tx_cfg.get("rot_z", 0)), float(tx_cfg.get("rot_y", 0)), float(tx_cfg.get("rot_x", 0))], dtype=float)
    rx_rot = np.array([float(rx_cfg.get("rot_z", 0)), float(rx_cfg.get("rot_y", 0)), float(rx_cfg.get("rot_x", 0))], dtype=float)
    pointing_penalty = min(6.0, max(0.0, 6.0 * (np.linalg.norm(tx_rot - rx_rot) / 180.0)))
    return float(10.0 * np.log10(tx_elements * rx_elements) - pol_penalty - pointing_penalty)

def build_micro_doppler_compare(fd_arr: np.ndarray, psd_arr: np.ndarray) -> dict:
    fd = np.array(fd_arr, dtype=float).flatten()
    psd = np.array(psd_arr, dtype=float).flatten()
    if fd.size == 0 or psd.size == 0:
        return {
            "with_micro": {"fd": [], "psd": []},
            "without_micro": {"fd": [], "psd": []},
            "delta": {"fd": [], "psd": []},
            "metrics": {
                "peak_with_db": 0.0,
                "peak_without_db": 0.0,
                "peak_delta_db": 0.0,
                "ripple_rms_db": 0.0,
                "energy_ratio_linear": 1.0,
            },
        }

    # 用滑动平均构造“无微多普勒”参考曲线：保留主多普勒趋势，抑制高频起伏。
    win = min(9, max(3, int(psd.size / 20) | 1))
    kernel = np.ones(win, dtype=float) / float(win)
    psd_without = np.convolve(psd, kernel, mode="same")
    delta = psd - psd_without

    with_lin = np.power(10.0, psd / 10.0)
    without_lin = np.power(10.0, psd_without / 10.0)
    sum_without = float(np.sum(without_lin))
    energy_ratio = float(np.sum(with_lin) / sum_without) if sum_without > 0 else 1.0

    return {
        "with_micro": {
            "fd": fd.tolist(),
            "psd": psd.tolist(),
        },
        "without_micro": {
            "fd": fd.tolist(),
            "psd": psd_without.tolist(),
        },
        "delta": {
            "fd": fd.tolist(),
            "psd": delta.tolist(),
        },
        "metrics": {
            "peak_with_db": round(float(np.max(psd)), 4),
            "peak_without_db": round(float(np.max(psd_without)), 4),
            "peak_delta_db": round(float(np.max(psd) - np.max(psd_without)), 4),
            "ripple_rms_db": round(float(np.sqrt(np.mean(np.square(delta)))), 4),
            "energy_ratio_linear": round(energy_ratio, 6),
        },
    }

@app.get("/api/cache/clear")
async def clear_cache(authorization: Optional[str] = Header(default=None)):
    token = extract_bearer_token(authorization)
    current_user = get_current_user(token)
    with CACHE_LOCK:
        SIMULATION_CACHE.clear()
        CACHE_STATS["hits"] = 0
        CACHE_STATS["misses"] = 0
    return {"status": "success", "message": f"缓存已清空，操作用户: {current_user}"}

@app.get("/api/cache/stats")
async def cache_stats(authorization: Optional[str] = Header(default=None)):
    token = extract_bearer_token(authorization)
    _ = get_current_user(token)
    with CACHE_LOCK:
        return {
            "status": "success",
            "cache_size": len(SIMULATION_CACHE),
            "hits": CACHE_STATS["hits"],
            "misses": CACHE_STATS["misses"],
        }

# ====== 核心接口：接收仿真请求 ======
@app.post("/api/run-simulation")
async def run_simulation(payload: dict, authorization: Optional[str] = Header(default=None)):
    # 受保护接口：必须携带 Bearer Token，后端据此识别真实身份。
    token = extract_bearer_token(authorization)
    current_user = get_current_user(token)

    # 1) 生成缓存键；2) 查缓存命中。
    cache_key = get_cache_key(payload)
    with CACHE_LOCK:
        cached_result = SIMULATION_CACHE.get(cache_key)
        if cached_result is not None:
            CACHE_STATS["hits"] += 1
            print("Cache hit!")
            return cached_result
        CACHE_STATS["misses"] += 1
    print("Cache miss, running simulation...")

    try:
        # MATLAB 初始化状态检查：未就绪时直接返回 503，前端可提示“系统初始化中”
        if eng is None:
            if matlab_init_error:
                raise HTTPException(status_code=503, detail=f"MATLAB 初始化失败: {matlab_init_error}")
            raise HTTPException(status_code=503, detail="MATLAB 还在初始化中，请稍候")

        # 3) 缓存未命中时执行 MATLAB 计算。
        # 1. 提取前端发来的 3 个核心参数
        freq = payload.get("system", {}).get("center_freq", DEFAULT_FREQUENCY)
        # 🛡️ 安全兜底：修改为一定能跑通的地面场景（防崩溃）
        scenario_name = payload.get("system", {}).get("scenario", DEFAULT_SCENARIO)
        
        rx_points = payload.get("tracks", {}).get("rx_points", [])
        speed = rx_points[0].get("velocity", 10.0) if len(rx_points) > 0 else 10.0
        antenna_configs = normalize_antenna_configs(payload.get("antennas", []))
        antenna_gain_db = calculate_antenna_gain_db(antenna_configs)
        antenna_json = json.dumps(antenna_configs, ensure_ascii=False)
        
        print(
            f"启动仿真: 用户={current_user}, 频率={freq}GHz, 速度={speed}m/s, 场景={scenario_name}, "
            f"天线配置数={len(antenna_configs)}"
        )
        
        # 2. 调用 MATLAB：把天线配置一并传入并参与公式计算。
        res = eng.example_CIR(float(freq), float(speed), scenario_name, antenna_json, nargout=13)
        
        # 3. 按顺序解包这 13 个变量，把 rx_pos_history 接住
        (d3d, pl, t, tacf, fd, psd, ds_x, ds_y, lcr_x, lcr_y, aoa, power, rx_pos_history) = res

        fd_list = np.array(fd).flatten()
        psd_list = np.array(psd).flatten()
        micro_doppler_compare = build_micro_doppler_compare(fd_list, psd_list)

        # 4) 打包结果；5) 写入缓存；6) 返回结果
        result = {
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
            "antenna_config_used": antenna_configs,
            "antenna_summary": {
                "tx_count": len([item for item in antenna_configs if item["role"] == "tx"]),
                "rx_count": len([item for item in antenna_configs if item["role"] == "rx"]),
                "estimated_gain_db": round(antenna_gain_db, 3),
            },
            "micro_doppler_compare": micro_doppler_compare,
            "micro_doppler_algorithm_files": [
                "matlab_engine/test_get_microdoppler.m",
                "matlab_engine/test_get_cir.m",
                "matlab_engine/test_uav_channel.m",
                "matlab_engine/test_uav_channel2.m",
                "matlab_engine/droneLocalize3D.m",
                "matlab_engine/uav_test_01.m",
                "matlab_engine/uav_test_02.m",
            ],
            
            # 💎 绝杀数据：无人机 3D 飞行航迹历史坐标！
            # 注意：这是 N x 3 的矩阵，直接 tolist() 转成嵌套数组发给 Vue 的 Three.js 画图
            "rx_pos_history": np.array(rx_pos_history).tolist()
        }
        with CACHE_LOCK:
            SIMULATION_CACHE[cache_key] = result
        return result
    except HTTPException:
        raise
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
