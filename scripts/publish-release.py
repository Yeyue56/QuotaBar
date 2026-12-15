#!/usr/bin/env python3
"""把标签上的应用包发布到 GitHub Release。

只接受 vX.Y.Z，且该提交已经在 main 上，版本号与 Info.plist 一致。
先建草稿，上传后重新下载核对 SHA-256，一致才公开。已公开的 Release 不覆盖。
发布说明不使用提交记录。删除失败草稿时不删除标签。
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

from release_assets import (
    asset_basename,
    assert_zip_members,
    checksum_line,
    release_notes,
    self_test,
    sha256,
    version_from_tag,
)

ROOT = Path(__file__).resolve().parents[1]
REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")


def plist_value(app: Path, key: str) -> str:
    return subprocess.check_output(
        ["plutil", "-extract", key, "raw", str(app / "Contents" / "Info.plist")],
        text=True,
    ).strip()


def gh(args: list[str], repo: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    result = subprocess.run(
        ["gh", *args, "--repo", repo],
        text=True,
        capture_output=True,
        check=False,
    )
    if check and result.returncode != 0:
        sys.stderr.write(result.stderr)
        raise SystemExit(f"gh {' '.join(args[:2])} failed")
    return result


def assert_checked_out_tag(tag: str) -> None:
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
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True, env=env).strip()
    tagged = subprocess.check_output(
        ["git", "rev-parse", f"{tag}^{{}}"], cwd=ROOT, text=True, env=env
    ).strip()
    if head != tagged:
        raise SystemExit(f"HEAD {head} is not {tag} ({tagged})")
    ancestor = subprocess.run(
        ["git", "merge-base", "--is-ancestor", tagged, "origin/main"],
        cwd=ROOT,
        env=env,
    )
    if ancestor.returncode != 0:
        raise SystemExit(f"{tag} is not contained in origin/main")


def existing_release(tag: str, repo: str) -> dict | None:
    view = gh(["release", "view", tag, "--json", "isDraft,tagName"], repo, check=False)
    if view.returncode != 0:
        return None
    return json.loads(view.stdout)


def delete_draft(tag: str, repo: str) -> None:
    gh(["release", "delete", tag, "--yes"], repo, check=False)


def publish(app: Path, tag: str, repo: str) -> None:
    version = version_from_tag(tag)
    subprocess.run([str(ROOT / "scripts" / "verify-app-bundle.sh"), str(app)], check=True)
    short = plist_value(app, "CFBundleShortVersionString")
    if short != version:
        raise SystemExit(f"tag {tag} does not match CFBundleShortVersionString {short}")
    assert_checked_out_tag(tag)
    current = existing_release(tag, repo)
    if current is not None and not current["isDraft"]:
        raise SystemExit(f"{tag} is already published")
    if current is not None:
        delete_draft(tag, repo)
    binary = app / "Contents" / "MacOS" / "QuotaBarApp"
    arch = subprocess.check_output(["lipo", "-archs", str(binary)], text=True).split()
    if arch not in (["arm64"], ["x86_64"]):
        raise SystemExit(f"expected one architecture, found {arch}")
    zip_name = asset_basename(version, arch[0])
    created = False
    try:
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            bundle = directory / zip_name
            subprocess.run(
                ["ditto", "-c", "-k", "--norsrc", "--keepParent", str(app), str(bundle)],
                check=True,
            )
            assert_zip_members(bundle)
            digest = sha256(bundle)
            checksum_path = directory / f"{zip_name}.sha256"
            checksum_path.write_text(checksum_line(digest, zip_name), encoding="utf-8", newline="\n")
            notes = directory / "notes.md"
            notes.write_text(
                release_notes(version, arch[0], digest, zip_name),
                encoding="utf-8",
                newline="\n",
            )
            gh(
                [
                    "release",
                    "create",
                    tag,
                    "--verify-tag",
                    "--draft",
                    "--title",
                    f"QuotaBar {tag}",
                    "--notes-file",
                    str(notes),
                ],
                repo,
            )
            created = True
            gh(["release", "upload", tag, str(bundle), str(checksum_path)], repo)
            downloaded = directory / "downloaded"
            downloaded.mkdir()
            gh(["release", "download", tag, "--dir", str(downloaded)], repo)
            names = sorted(path.name for path in downloaded.iterdir())
            expected = sorted([zip_name, f"{zip_name}.sha256"])
            if names != expected:
                raise SystemExit(f"unexpected release assets: {names}")
            if sha256(downloaded / zip_name) != digest:
                raise SystemExit("downloaded zip checksum does not match the upload")
            expected_line = checksum_line(digest, zip_name)
            if (downloaded / f"{zip_name}.sha256").read_text(encoding="utf-8") != expected_line:
                raise SystemExit("downloaded checksum file does not match the upload")
            gh(["release", "edit", tag, "--draft=false", "--latest"], repo)
    except BaseException:
        if created:
            delete_draft(tag, repo)
        raise
    print(f"published {tag} {zip_name}")


def resolve_tag() -> None:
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
    output = os.environ.get("GITHUB_OUTPUT")
    if output:
        with open(output, "a", encoding="utf-8") as handle:
            handle.write(f"name={tag}\n")
    else:
        print(tag)


def main() -> int:
    if "--self-test" in sys.argv:
        self_test()
        print("publish-release self-test passed")
        return 0
    if "--resolve-tag" in sys.argv:
        resolve_tag()
        return 0
    app = tag = repo = ""
    args = sys.argv[1:]
    index = 0
    while index < len(args):
        flag = args[index]
        if flag not in {"--app", "--tag", "--repo"} or index + 1 >= len(args):
            raise SystemExit("usage: publish-release.py --app APP --tag TAG --repo OWNER/NAME")
        value = args[index + 1]
        if flag == "--app":
            app = value
        elif flag == "--tag":
            tag = value
        else:
            repo = value
        index += 2
    if not app or not tag or not repo:
        raise SystemExit("publish requires --app, --tag, and --repo")
    if REPO_RE.fullmatch(repo) is None:
        raise SystemExit("repo must look like owner/name")
    if os.environ.get("GITHUB_ACTIONS") == "true" and repo != os.environ.get("GITHUB_REPOSITORY"):
        raise SystemExit("refusing to publish outside GITHUB_REPOSITORY")
    publish(Path(app), tag, repo)
    return 0


if __name__ == "__main__":
    sys.exit(main())
