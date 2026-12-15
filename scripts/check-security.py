#!/usr/bin/env python3
"""扫描已跟踪文本，拒绝凭据、应用源码中的日志调用，以及非回环明文 HTTP。"""

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

TEXT_SUFFIXES = {
    ".swift",
    ".md",
    ".plist",
    ".sh",
    ".py",
    ".yml",
    ".yaml",
    ".json",
    ".txt",
    ".html",
}

BANNED_NAMES = {".env", "credentials.json", "id_rsa", "id_ed25519"}

SECRET_PATTERNS = (
    ("google_oauth_secret", re.compile(r"GOCSPX-[A-Za-z0-9_-]{8,}")),
    ("google_client_id", re.compile(r"\d{8,}-[A-Za-z0-9_-]{16,}\.apps\.googleusercontent\.com")),
    ("private_key", re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----")),
    ("github_pat", re.compile(r"github_pat_[A-Za-z0-9_]{20,}")),
    ("github_token", re.compile(r"ghp_[A-Za-z0-9]{20,}")),
    ("slack_token", re.compile(r"xox[baprs]-[A-Za-z0-9-]{10,}")),
    ("aws_access_key", re.compile(r"AKIA[0-9A-Z]{16}")),
    ("anthropic_key", re.compile(r"sk-ant-[A-Za-z0-9_-]{10,}")),
    ("openai_key", re.compile(r"sk-proj-[A-Za-z0-9_-]{10,}")),
    ("jwt", re.compile(r"eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{8,}")),
)

LOG_CALL = re.compile(r"\b(print|NSLog|debugPrint|dump)\s*\(")
ARBITRARY_LOADS = re.compile(r"<key>NSAllowsArbitraryLoads</key>\s*<true\s*/>")


def tracked_files():
    output = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT)
    for raw in output.split(b"\0"):
        if raw:
            yield Path(raw.decode())


def main() -> int:
    failures = []
    scanned = 0
    for relative in tracked_files():
        path = ROOT / relative
        if not path.is_file():
            continue
        if path.name in BANNED_NAMES or path.suffix == ".pem":
            failures.append(f"{relative}: tracked credential file")
            continue
        if path.suffix.lower() not in TEXT_SUFFIXES and path.name not in {"LICENSE", "CODEOWNERS"}:
            continue
        data = path.read_bytes()
        if b"\0" in data:
            continue
        scanned += 1
        text = data.decode("utf-8")
        for name, pattern in SECRET_PATTERNS:
            for match in pattern.finditer(text):
                line = text.count("\n", 0, match.start()) + 1
                failures.append(f"{relative}:{line}: {name}")
        if path.suffix == ".plist" and ARBITRARY_LOADS.search(text):
            failures.append(f"{relative}: NSAllowsArbitraryLoads")
        if path.suffix == ".swift" and relative.parts and relative.parts[0] == "Sources":
            for line_number, line in enumerate(text.splitlines(), 1):
                if LOG_CALL.search(line):
                    failures.append(f"{relative}:{line_number}: logging call")
                if "http://" in line and "127.0.0.1" not in line and "localhost" not in line:
                    failures.append(f"{relative}:{line_number}: non-loopback http")
    if failures:
        print("security check failed:")
        print("\n".join(failures))
        return 1
    print(f"security check passed ({scanned} text files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
