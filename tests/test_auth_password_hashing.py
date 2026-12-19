import asyncio
import importlib
import os
import sqlite3
import sys
import tempfile
import types
import unittest
from datetime import datetime, timedelta
from pathlib import Path
from pydantic import ValidationError


sys.dont_write_bytecode = True
ROOT_DIR = Path(__file__).resolve().parents[1]


class FakeMatlabEngine:
    def __init__(self):
        self.call_count = 0

    def cd(self, path):
        self.path = path

    def example_CIR(self, freq, speed, scenario_name, nargout=13):
        self.call_count += 1
        # 返回与 main.py 中解包顺序一致的 13 个结果，供接口测试使用。
        return (
            [[1.0, 2.0]],
            [[80.0, 81.0]],
            [[0.0, 1.0]],
            [[1.0, 0.8]],
            [[-10.0, 10.0]],
            [[0.3, 0.7]],
            [[0.1, 0.2]],
            [[0.4, 0.9]],
            [[-100.0, -90.0]],
            [[2.0, 3.0]],
            [[15.0, 35.0]],
            [[0.5, 0.6]],
            [[0.0, 0.0, 10.0]],
        )


class PasswordHashingTests(unittest.TestCase):
    def setUp(self):
        self.temp_dir = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.old_cwd = os.getcwd()
        os.chdir(self.temp_dir.name)

        sys.path.insert(0, str(ROOT_DIR))
        sys.modules.pop("main", None)

        matlab_module = types.ModuleType("matlab")
        engine_module = types.ModuleType("matlab.engine")
        engine_module.start_matlab = lambda: FakeMatlabEngine()
        matlab_module.engine = engine_module
        sys.modules["matlab"] = matlab_module
        sys.modules["matlab.engine"] = engine_module

        self.main = importlib.import_module("main")
        # 生产代码改为异步后台初始化 MATLAB，这里注入测试替身避免依赖真实启动流程。
        self.main.eng = FakeMatlabEngine()
        self.main.matlab_init_error = None

    def tearDown(self):
        sys.modules.pop("main", None)
        sys.modules.pop("matlab.engine", None)
        sys.modules.pop("matlab", None)
        try:
            sys.path.remove(str(ROOT_DIR))
        except ValueError:
            pass
        os.chdir(self.old_cwd)
        self.temp_dir.cleanup()

    def test_register_stores_bcrypt_hash(self):
        form = self.main.AuthForm(username="alice", password="secret123")

        result = asyncio.run(self.main.register(form))

        self.assertEqual(result["status"], "success")
        with sqlite3.connect("users.db") as conn:
            stored_password = conn.execute(
                "SELECT password FROM users WHERE username = ?",
                ("alice",),
            ).fetchone()[0]

        self.assertNotEqual(stored_password, "secret123")
        self.assertTrue(stored_password.startswith("$2b$"))
        self.assertTrue(self.main.pwd_context.verify("secret123", stored_password))

    def test_login_verifies_hashed_password(self):
        hashed_pwd = self.main.pwd_context.hash("secret123")
        with sqlite3.connect("users.db") as conn:
            conn.execute(
                "INSERT INTO users (username, password) VALUES (?, ?)",
                ("bob", hashed_pwd),
            )
            conn.commit()

        ok = asyncio.run(
            self.main.login(self.main.AuthForm(username="bob", password="secret123"))
        )
        bad = asyncio.run(
            self.main.login(self.main.AuthForm(username="bob", password="wrong123"))
        )

        self.assertEqual(ok["status"], "success")
        self.assertIn("access_token", ok)
        self.assertEqual(ok["token_type"], "bearer")
        self.assertEqual(bad["status"], "error")

    def test_login_accepts_legacy_plaintext_password(self):
        with sqlite3.connect("users.db") as conn:
            conn.execute(
                "INSERT INTO users (username, password) VALUES (?, ?)",
                ("legacy", "old-secret"),
            )
            conn.commit()

        result = asyncio.run(
            self.main.login(self.main.AuthForm(username="legacy", password="old-secret"))
        )

        self.assertEqual(result["status"], "success")

    def test_access_token_can_be_parsed(self):
        token = self.main.create_access_token({"sub": "token-user"})
        username = self.main.get_current_user(token)
        self.assertEqual(username, "token-user")

    def test_expired_token_is_rejected(self):
        expired_token = self.main.jwt.encode(
            {"sub": "token-user", "exp": datetime.utcnow() - timedelta(seconds=1)},
            self.main.SECRET_KEY,
            algorithm=self.main.ALGORITHM,
        )
        with self.assertRaises(self.main.HTTPException):
            self.main.get_current_user(expired_token)

    def test_invalid_token_is_rejected(self):
        with self.assertRaises(self.main.HTTPException):
            self.main.get_current_user("this.is.not.a.valid.jwt")

    def test_run_simulation_requires_valid_token(self):
        payload = {
            "system": {"center_freq": 2.6, "scenario": "sub-6GHz_UMi_LOS"},
            "tracks": {"rx_points": [{"velocity": 10.0}]},
        }

        with self.assertRaises(self.main.HTTPException):
            asyncio.run(self.main.run_simulation(payload, authorization=None))

        token = self.main.create_access_token({"sub": "alice"})
        result = asyncio.run(
            self.main.run_simulation(payload, authorization=f"Bearer {token}")
        )
        self.assertEqual(result["status"], "success")

    def test_run_simulation_returns_503_when_matlab_is_initializing(self):
        payload = {
            "system": {"center_freq": 2.6, "scenario": "sub-6GHz_UMi_LOS"},
            "tracks": {"rx_points": [{"velocity": 10.0}]},
        }
        token = self.main.create_access_token({"sub": "alice"})
        authorization = f"Bearer {token}"
        self.main.eng = None
        self.main.matlab_init_error = None

        with self.assertRaises(self.main.HTTPException) as ctx:
            asyncio.run(self.main.run_simulation(payload, authorization=authorization))
        self.assertEqual(ctx.exception.status_code, 503)
        self.assertIn("MATLAB 还在初始化中", str(ctx.exception.detail))

    def test_simulation_cache_hit(self):
        payload = {
            "system": {"center_freq": 2.6, "scenario": "sub-6GHz_UMi_LOS"},
            "tracks": {"rx_points": [{"velocity": 10.0}]},
        }
        token = self.main.create_access_token({"sub": "alice"})
        authorization = f"Bearer {token}"

        first = asyncio.run(self.main.run_simulation(payload, authorization=authorization))
        second = asyncio.run(self.main.run_simulation(payload, authorization=authorization))

        self.assertEqual(first["status"], "success")
        self.assertEqual(second["status"], "success")
        self.assertEqual(self.main.eng.call_count, 1)

    def test_simulation_cache_miss_with_different_payload(self):
        payload_a = {
            "system": {"center_freq": 2.6, "scenario": "sub-6GHz_UMi_LOS"},
            "tracks": {"rx_points": [{"velocity": 10.0}]},
        }
        payload_b = {
            "system": {"center_freq": 3.5, "scenario": "sub-6GHz_UMi_LOS"},
            "tracks": {"rx_points": [{"velocity": 10.0}]},
        }
        token = self.main.create_access_token({"sub": "alice"})
        authorization = f"Bearer {token}"

        asyncio.run(self.main.run_simulation(payload_a, authorization=authorization))
        asyncio.run(self.main.run_simulation(payload_b, authorization=authorization))

        self.assertEqual(self.main.eng.call_count, 2)

    def test_cache_management_endpoints(self):
        payload = {
            "system": {"center_freq": 2.6, "scenario": "sub-6GHz_UMi_LOS"},
            "tracks": {"rx_points": [{"velocity": 10.0}]},
        }
        token = self.main.create_access_token({"sub": "alice"})
        authorization = f"Bearer {token}"

        asyncio.run(self.main.run_simulation(payload, authorization=authorization))
        stats_before = asyncio.run(self.main.cache_stats(authorization=authorization))
        self.assertEqual(stats_before["status"], "success")
        self.assertEqual(stats_before["cache_size"], 1)

        clear_result = asyncio.run(self.main.clear_cache(authorization=authorization))
        self.assertEqual(clear_result["status"], "success")
        stats_after = asyncio.run(self.main.cache_stats(authorization=authorization))
        self.assertEqual(stats_after["cache_size"], 0)

    def test_username_length_validation(self):
        with self.assertRaises(ValidationError) as short_err:
            self.main.AuthForm(username="ab", password="secret123")
        self.assertIn("用户名长度必须在3-32字符之间", str(short_err.exception))

        with self.assertRaises(ValidationError) as long_err:
            self.main.AuthForm(username="a" * 33, password="secret123")
        self.assertIn("用户名长度必须在3-32字符之间", str(long_err.exception))

    def test_username_format_validation(self):
        with self.assertRaises(ValidationError) as fmt_err:
            self.main.AuthForm(username="alice-01", password="secret123")
        self.assertIn("用户名只能包含字母、数字和下划线", str(fmt_err.exception))

        with self.assertRaises(ValidationError) as blank_err:
            self.main.AuthForm(username="   ", password="secret123")
        self.assertIn("用户名不能为空或仅空白字符", str(blank_err.exception))

    def test_password_validation(self):
        with self.assertRaises(ValidationError) as short_err:
            self.main.AuthForm(username="alice_01", password="12345")
        self.assertIn("密码长度必须在6-128字符之间", str(short_err.exception))

        with self.assertRaises(ValidationError) as long_err:
            self.main.AuthForm(username="alice_01", password="a" * 129)
        self.assertIn("密码长度必须在6-128字符之间", str(long_err.exception))

        with self.assertRaises(ValidationError) as blank_err:
            self.main.AuthForm(username="alice_01", password="      ")
        self.assertIn("密码不能为空或仅空白字符", str(blank_err.exception))

        with self.assertRaises(ValidationError) as empty_err:
            self.main.AuthForm(username="alice_01", password="")
        self.assertIn("密码不能为空", str(empty_err.exception))

    def test_username_is_trimmed_after_validation(self):
        form = self.main.AuthForm(username="  alice_01  ", password="secret123")
        self.assertEqual(form.username, "alice_01")


if __name__ == "__main__":
    unittest.main()
