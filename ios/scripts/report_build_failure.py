#!/usr/bin/env python3
"""CI 构建失败时，把编译错误摘要写回仓库，便于通过 GitHub API 读取。

GitHub Actions 的 job 日志托管在 Azure blob 上；某些网络环境无法直接下载。
这个脚本改用 api.github.com 内的两个端点上报，保证诊断信息一定能取回：
  1. POST /repos/{repo}/commits/{sha}/comments —— commit comment
  2. PUT  /repos/{repo}/contents/.ci-debug/xcodebuild.log —— 仓库文件（主）

用法：
  GH_TOKEN=... GITHUB_REPOSITORY=owner/repo GITHUB_SHA=... \
    python3 ios/scripts/report_build_failure.py build/xcodebuild.log
"""

import base64
import json
import os
import re
import sys
import urllib.error
import urllib.request

REPO = os.environ.get("GITHUB_REPOSITORY", "")
SHA = os.environ.get("GITHUB_SHA", "")
TOKEN = os.environ.get("GH_TOKEN", "")
API = "https://api.github.com"
LOG_PATH = sys.argv[1] if len(sys.argv) > 1 else "build/xcodebuild.log"
OUT_PATH = ".ci-debug/xcodebuild.log"

HEADERS = {
    "Authorization": f"Bearer {TOKEN}",
    "Accept": "application/vnd.github+json",
    "User-Agent": "smoothbili-ci",
    "X-GitHub-Api-Version": "2022-11-28",
}
PAT = re.compile(
    r"error:|fatal error:|\*\* ARCHIVE FAILED|Undefined symbol|"
    r"No such module|cannot find|Code Signing|The following build commands failed|"
    r"no such file|duplicate|failed with exit code|iprofiler|actool|error: ",
    re.I,
)


def call(method, path, payload=None, timeout=30):
    data = json.dumps(payload).encode() if payload is not None else None
    h = dict(HEADERS)
    if data is not None:
        h["Content-Type"] = "application/json"
    req = urllib.request.Request(API + path, data=data, headers=h, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read()
            return resp.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as e:
        return e.code, {"message": e.read()[:300].decode("utf-8", "replace")}
    except Exception as e:
        return -1, {"message": str(e)}


def build_digest(text: str) -> str:
    lines = text.splitlines()
    marked = {i for i, l in enumerate(lines) if PAT.search(l)}
    picked = set()
    for i in marked:
        for j in range(max(0, i - 2), min(len(lines), i + 3)):
            picked.add(j)
    out = [
        f"来源: {LOG_PATH}",
        f"总行数: {len(lines)}  命中关键行: {len(marked)}",
        "",
        "=== 关键行（含上下文） ===",
    ]
    last = -2
    for i in sorted(picked):
        if i > last + 1:
            out.append("  ...")
        mark = ">>" if i in marked else "  "
        out.append(f"{mark} {i + 1}: {lines[i][:400]}")
        last = i
    out += ["", "=== 末尾 60 行 ==="]
    out += [f"  {l[:400]}" for l in lines[-60:]]
    return "\n".join(out)[:60_000]


def main():
    try:
        raw = open(LOG_PATH, "rb").read()
        text = raw.decode("utf-8", "replace")
    except Exception as e:
        print(f"无法读取 {LOG_PATH}: {e}", flush=True)
        return

    digest = build_digest(text)
    print(f"日志 {len(text.splitlines())} 行，摘要 {len(digest)} 字符", flush=True)
    print("\n--- 摘要预览 ---", flush=True)
    print("\n".join(digest.splitlines()[:60]), flush=True)

    if not (REPO and SHA and TOKEN):
        print("缺少 GH_TOKEN / GITHUB_REPOSITORY / GITHUB_SHA，跳过上报", flush=True)
        return

    # 1) commit comment（每次新建，无冲突）
    st, r = call("POST", f"/repos/{REPO}/commits/{SHA}/comments",
                 {"body": "### Archive 失败诊断\n\n```\n" + digest + "\n```"})
    print(f"commit comment: HTTP {st} {r.get('message', '') if st >= 400 else 'OK'}", flush=True)

    # 2) 仓库文件（主通道，支持重复运行）
    existing = None
    st0, r0 = call("GET", f"/repos/{REPO}/contents/{OUT_PATH}?ref=main")
    if st0 == 200 and isinstance(r0, dict):
        existing = r0.get("sha")

    payload = {
        "message": "ci: 上传 Archive 失败诊断日志",
        "content": base64.b64encode(digest.encode("utf-8")).decode("ascii"),
        "branch": "main",
    }
    if existing:
        payload["sha"] = existing
    st1, r1 = call("PUT", f"/repos/{REPO}/contents/{OUT_PATH}", payload)
    print(f"contents 上传: HTTP {st1} {r1.get('message', '') if st1 >= 400 else 'OK'}", flush=True)
    if st1 in (200, 201):
        print(f"读取地址: {API}/repos/{REPO}/contents/{OUT_PATH}?ref=main", flush=True)


if __name__ == "__main__":
    main()
