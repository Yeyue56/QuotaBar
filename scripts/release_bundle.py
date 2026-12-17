#!/usr/bin/env python3
"""把下载下来的应用包整理成 QuotaBar.app。不访问网络。"""

from __future__ import annotations

import os
import stat
import tempfile
from pathlib import Path

APP_NAME = "QuotaBar.app"


def normalize_app(app: Path) -> Path:
    """补回被剥掉的 .app 目录名，并恢复可执行位。"""
    binary = app / "Contents" / "MacOS" / "QuotaBarApp"
    if not binary.is_file():
        raise SystemExit(f"built app executable not found in {app}")
    binary.chmod(binary.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    if app.name == APP_NAME:
        return app
    destination = app.with_name(APP_NAME)
    if destination.exists():
        raise SystemExit(f"refusing to replace {destination}")
    app.rename(destination)
    return destination


def self_test() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        flat = root / "release-app"
        binary = flat / "Contents" / "MacOS" / "QuotaBarApp"
        binary.parent.mkdir(parents=True)
        binary.write_bytes(b"x")
        binary.chmod(0o644)
        moved = normalize_app(flat)
        restored = moved / "Contents" / "MacOS" / "QuotaBarApp"
        if moved != root / APP_NAME or not os.access(restored, os.X_OK):
            raise SystemExit("normalize_app did not restore a flattened bundle")
        restored.chmod(0o644)
        kept = normalize_app(moved)
        if kept != moved or not os.access(restored, os.X_OK):
            raise SystemExit("normalize_app changed an already named bundle")


if __name__ == "__main__":
    self_test()
    print("release-bundle self-test passed")
