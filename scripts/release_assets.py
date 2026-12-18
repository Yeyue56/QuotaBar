#!/usr/bin/env python3
"""发布附件的文件名、说明和压缩包路径规则。不访问网络。"""

from __future__ import annotations

import hashlib
import re
import sys
import tempfile
import zipfile
from pathlib import Path

TAG_RE = re.compile(r"^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$")
APP_NAME = "QuotaBar.app"


def version_from_tag(tag: str) -> str:
    match = TAG_RE.fullmatch(tag)
    if match is None:
        raise SystemExit(f"tag must look like v1.2.3, got {tag!r}")
    return ".".join(match.groups())


def version_key(tag: str) -> tuple[int, int, int]:
    return tuple(int(part) for part in version_from_tag(tag).split("."))


def asset_basename(version: str, arch: str) -> str:
    if arch not in {"arm64", "x86_64"}:
        raise SystemExit(f"unsupported architecture {arch}")
    return f"QuotaBar-{version}-{arch}.zip"


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def checksum_line(digest: str, name: str) -> str:
    return f"{digest}  {name}\n"


def release_notes(version: str, arch: str, digest: str, zip_name: str) -> str:
    machine = "Apple 芯片" if arch == "arm64" else "Intel"
    machine_en = "Apple silicon" if arch == "arm64" else "Intel"
    return (
        "维护者目前没有开通 GPT 与 Claude 的套餐，这两处适配还没有用真实订阅验证。"
        "欢迎持有这两项订阅的开发者参与修改，把对应功能补完整。"
        "GPT 包括 Codex 官方用量和 CC Switch 里的 Codex 供应商。"
        "Claude 在 Antigravity 的 Claude 与 GPT。\n\n"
        "The maintainer does not currently have a GPT or Claude subscription, "
        "so those two adaptations have not been checked against a live plan. "
        "Developers who have either subscription are welcome to help make that behavior more complete. "
        "GPT covers official Codex usage and a Codex provider in CC Switch. "
        "Claude is Claude & GPT in Antigravity.\n\n"
        f"macOS 14 及以上，{machine}（{arch}）。\n\n"
        f"下载 `{zip_name}` 后解压得到 `QuotaBar.app`。"
        "这个包由 GitHub Actions 在标签对应的提交上构建，"
        "没有 Developer ID 签名，也没有 Apple 公证。"
        "首次打开时，在 Finder 里按住 Control 点按应用，再选择“打开”。\n\n"
        f"SHA-256（`{zip_name}`）：\n\n```\n{digest}\n```\n\n"
        f"在与 zip 同一目录执行：`shasum -a 256 -c {zip_name}.sha256`\n\n"
        f"macOS 14 or later, {machine_en} ({arch}).\n\n"
        f"Unzip `{zip_name}` to get `QuotaBar.app`. "
        "GitHub Actions built it from the tagged commit. "
        "It has no Developer ID signature and is not notarized. "
        "On first launch, Control-click the app in Finder and choose Open.\n\n"
        f"SHA-256 (`{zip_name}`):\n\n```\n{digest}\n```\n\n"
        f"From the directory that contains the zip: `shasum -a 256 -c {zip_name}.sha256`\n"
    )


def assert_zip_members(path: Path) -> None:
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        if not names:
            raise SystemExit("zip is empty")
        for name in names:
            parts = Path(name).parts
            outside = name != APP_NAME and not name.startswith(f"{APP_NAME}/")
            if name.startswith("/") or ".." in parts or outside:
                raise SystemExit(f"unexpected zip path: {name}")


def self_test() -> None:
    if version_from_tag("v0.2.1") != "0.2.1":
        raise SystemExit("version parse failed")
    if version_from_tag("v10.0.0") != "10.0.0":
        raise SystemExit("version parse failed")
    if not (version_key("v0.2.1") > version_key("v0.2.0") and version_key("v0.10.0") > version_key("v0.2.1")):
        raise SystemExit("version order failed")
    for bad in ("v0.2", "v0.2.1-beta", "v01.2.3", "0.2.1", "refs/tags/v0.2.1"):
        try:
            version_from_tag(bad)
        except SystemExit:
            continue
        raise SystemExit(f"accepted bad tag {bad!r}")
    name = asset_basename("0.2.1", "arm64")
    notes = release_notes("0.2.1", "arm64", "abc123", name)
    for required in (
        "还没有用真实订阅验证",
        "have not been checked against a live plan",
        "没有 Developer ID 签名",
        "没有 Apple 公证",
        "abc123",
        name,
        "not notarized",
    ):
        if required not in notes:
            raise SystemExit(f"notes missing {required}")
    for banned in ("GITHUB_TOKEN", "GOCSPX-", "ghp_", "BEGIN PRIVATE"):
        if banned in notes:
            raise SystemExit(f"notes contain {banned}")
    if "Intel" in release_notes("0.2.1", "arm64", "abc", name):
        raise SystemExit("arm64 notes name the wrong architecture")
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        good = root / "good.zip"
        with zipfile.ZipFile(good, "w") as archive:
            archive.writestr("QuotaBar.app/Contents/Info.plist", "x")
        assert_zip_members(good)
        bad_zip = root / "bad.zip"
        with zipfile.ZipFile(bad_zip, "w") as archive:
            archive.writestr("QuotaBar.app/../../secret", "x")
        try:
            assert_zip_members(bad_zip)
        except SystemExit:
            return
        raise SystemExit("accepted unsafe zip path")
    raise SystemExit("self-test did not finish")


if __name__ == "__main__":
    if "--self-test" in sys.argv:
        self_test()
        print("release asset self-test passed")
    else:
        raise SystemExit("usage: release_assets.py --self-test")
