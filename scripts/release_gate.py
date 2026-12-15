#!/usr/bin/env python3
"""确认标签指向的提交已经在 main 上。此脚本不创建 Release。"""

from __future__ import annotations

import os
import re
import subprocess
import sys
from pathlib import Path

from release_assets import version_from_tag

ROOT = Path(__file__).resolve().parents[1]
SHA_RE = re.compile(r"^[0-9a-f]{40}$")


def fetch_tag_commit(tag: str) -> str:
    version_from_tag(tag)
    env = {**os.environ, "GIT_TERMINAL_PROMPT": "0"}
    subprocess.run(
        [
            "git",
            "fetch",
            "origin",
            f"+refs/tags/{tag}:refs/tags/{tag}",
            "+refs/heads/main:refs/remotes/origin/main",
        ],
        cwd=ROOT,
        check=True,
        env=env,
    )
    tagged = subprocess.check_output(
        ["git", "rev-parse", f"{tag}^{{}}"], cwd=ROOT, text=True, env=env
    ).strip()
    if SHA_RE.fullmatch(tagged) is None:
        raise SystemExit("tag did not resolve to a commit")
    ancestor = subprocess.run(
        ["git", "merge-base", "--is-ancestor", tagged, "origin/main"],
        cwd=ROOT,
        env=env,
    )
    if ancestor.returncode != 0:
        raise SystemExit(f"{tag} is not contained in origin/main")
    expected = os.environ.get("RELEASE_SHA", "")
    if expected and expected != tagged:
        raise SystemExit(f"{tag} does not match the reviewed commit")
    return tagged


def resolved_tag() -> str:
    event = os.environ.get("EVENT_NAME", "")
    if event == "push":
        if os.environ.get("REF_TYPE") != "tag":
            raise SystemExit("refusing a push that is not a tag")
        tag = os.environ.get("REF_NAME", "")
    elif event == "workflow_dispatch":
        tag = os.environ.get("INPUT_TAG", "")
    else:
        raise SystemExit(f"unsupported event {event!r}")
    version_from_tag(tag)
    return tag


def main() -> int:
    tag = resolved_tag()
    sha = fetch_tag_commit(tag)
    line = f"name={tag}\nsha={sha}\n"
    output = os.environ.get("GITHUB_OUTPUT")
    if output:
        with open(output, "a", encoding="utf-8") as handle:
            handle.write(line)
    else:
        sys.stdout.write(line)
    return 0


if __name__ == "__main__":
    sys.exit(main())
