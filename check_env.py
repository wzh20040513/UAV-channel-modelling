from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable


DEFAULT_EXCLUDE_DIRS = {
    ".git",
    ".hg",
    ".svn",
    ".venv",
    "venv",
    "node_modules",
    "__pycache__",
    "dist",
    "build",
    ".idea",
    ".vscode",
}

DEFAULT_EXCLUDE_SUFFIXES = {
    ".png",
    ".jpg",
    ".jpeg",
    ".gif",
    ".webp",
    ".bmp",
    ".ico",
    ".pdf",
    ".zip",
    ".rar",
    ".7z",
    ".gz",
    ".tar",
    ".mat",
    ".p",
    ".dll",
    ".so",
    ".dylib",
    ".exe",
    ".glb",
}

MAX_FILE_SIZE_BYTES = 2 * 1024 * 1024

STRING_LITERAL_PATTERN = re.compile(r"(['\"])(.*?)(?<!\\)\1")
WINDOWS_DRIVE_PATTERN = re.compile(r"^[A-Za-z]:[\\/]")
WINDOWS_UNC_PATTERN = re.compile(r"^\\\\[^\\/]+[\\/][^\\/]+")
LIKELY_URL_PATTERN = re.compile(r"^[a-zA-Z][a-zA-Z0-9+.-]*://")
LIKELY_ENV_REF_PATTERN = re.compile(r"^(\$\{|%)[A-Za-z_][A-Za-z0-9_]*(\}|%)")
PATH_TOKEN_PATTERN = re.compile(r"^[A-Za-z0-9_@.\-+/\\]+$")
PATH_EXT_PATTERN = re.compile(r"\.[A-Za-z0-9]{1,8}(?:$|[?#])")


@dataclass
class Finding:
    file_path: Path
    line_no: int
    risk_type: str
    value: str
    message: str


def is_text_file(path: Path) -> bool:
    if path.suffix.lower() in DEFAULT_EXCLUDE_SUFFIXES:
        return False
    try:
        if path.stat().st_size > MAX_FILE_SIZE_BYTES:
            return False
    except OSError:
        return False
    return True


def should_skip(path: Path, root: Path) -> bool:
    rel = path.relative_to(root)
    for part in rel.parts:
        if part in DEFAULT_EXCLUDE_DIRS:
            return True
    return False


def iter_files(root: Path) -> Iterable[Path]:
    for p in root.rglob("*"):
        if not p.is_file():
            continue
        if should_skip(p, root):
            continue
        if not is_text_file(p):
            continue
        yield p


def is_probably_path_literal(text: str) -> bool:
    if not text:
        return False
    if LIKELY_URL_PATTERN.match(text):
        return False
    if LIKELY_ENV_REF_PATTERN.match(text):
        return False

    if WINDOWS_DRIVE_PATTERN.match(text) or WINDOWS_UNC_PATTERN.match(text):
        return True

    if not (
        "/" in text
        or "\\" in text
        or text.startswith("./")
        or text.startswith("../")
        or text.startswith("/")
    ):
        return False

    if not PATH_TOKEN_PATTERN.match(text):
        return False

    return True


def classify_literal(value: str, line: str) -> tuple[str, str] | None:
    text = value.strip()
    if not is_probably_path_literal(text):
        return None

    if text in {"\\n", "\\r", "\\t", "/"}:
        return None

    if WINDOWS_DRIVE_PATTERN.match(text):
        return "HIGH", "Windows absolute path (drive letter), likely invalid on Linux"

    if WINDOWS_UNC_PATTERN.match(text):
        return "HIGH", "Windows UNC path, likely invalid on Linux"

    if text.startswith("/api/"):
        return None

    line_lower = line.lower()
    if text.startswith("/") and any(token in line_lower for token in ["app.get", "app.post", "router", "fetch("]):
        if not PATH_EXT_PATTERN.search(text):
            return None

    if "\\" in text and not text.startswith("\\\\"):
        if text.endswith("\\n") and set(text[:-2]) <= {"-", "=", "_"}:
            return None
        return "MEDIUM", "Backslash path separator found; use pathlib/os.path for portability"

    if text.startswith("/"):
        if not PATH_EXT_PATTERN.search(text):
            return None
        return "MEDIUM", "Hard-coded Unix absolute path may be environment-specific"

    return "LOW", "Relative path literal detected; verify runtime base directory"


def scan_file(path: Path, root: Path) -> list[Finding]:
    findings: list[Finding] = []
    try:
        content = path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return findings

    for line_no, line in enumerate(content.splitlines(), start=1):
        for m in STRING_LITERAL_PATTERN.finditer(line):
            literal = m.group(2)
            result = classify_literal(literal, line)
            if not result:
                continue
            risk, message = result
            findings.append(
                Finding(
                    file_path=path.relative_to(root),
                    line_no=line_no,
                    risk_type=risk,
                    value=literal,
                    message=message,
                )
            )
    return findings


def print_report(
    root: Path,
    findings: list[Finding],
    scanned_file_count: int,
    min_severity: str,
) -> int:
    print(f"Scan root: {root}")
    print(f"Files scanned: {scanned_file_count}")
    print(f"Findings: {len(findings)}")
    print("-" * 80)

    if not findings:
        print("No obvious cross-platform path risks detected.")
        return 0

    severity_order = {"HIGH": 0, "MEDIUM": 1, "LOW": 2}
    findings.sort(key=lambda f: (severity_order.get(f.risk_type, 99), str(f.file_path), f.line_no))

    high = sum(1 for f in findings if f.risk_type == "HIGH")
    medium = sum(1 for f in findings if f.risk_type == "MEDIUM")
    low = sum(1 for f in findings if f.risk_type == "LOW")
    print(f"Severity summary: HIGH={high}, MEDIUM={medium}, LOW={low}")
    print("-" * 80)

    min_rank = severity_order[min_severity]
    shown = 0
    for item in findings:
        if severity_order.get(item.risk_type, 99) > min_rank:
            continue
        shown += 1
        print(
            f"[{item.risk_type}] {item.file_path}:{item.line_no} | "
            f"{item.message} | value={item.value!r}"
        )

    print("-" * 80)
    print(f"Displayed findings: {shown} (min severity: {min_severity})")
    print("建议: 优先处理 HIGH 和 MEDIUM 风险，统一用 pathlib.Path / os.path 构建路径。")
    return 1 if high > 0 else 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Check cross-platform path risks in workspace files.")
    parser.add_argument(
        "--root",
        default=".",
        help="Project root directory to scan (default: current directory)",
    )
    parser.add_argument(
        "--min-severity",
        choices=["HIGH", "MEDIUM", "LOW"],
        default="LOW",
        help="Only display findings at or above this severity (default: LOW)",
    )
    args = parser.parse_args()

    root = Path(args.root).resolve()
    if not root.exists() or not root.is_dir():
        print(f"Invalid root directory: {root}", file=sys.stderr)
        return 2

    findings: list[Finding] = []
    scanned_files = 0
    for p in iter_files(root):
        scanned_files += 1
        findings.extend(scan_file(p, root))

    return print_report(root, findings, scanned_files, args.min_severity)


if __name__ == "__main__":
    raise SystemExit(main())
