# -*- coding: utf-8 -*-
"""github.com 大包 push 被代理阻断时的补充通道：把 APK 作为 GitHub Release asset 上传。"""
import hashlib
import json
import subprocess
import sys
import urllib.request
import urllib.error
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PUB = ROOT / ".publish" / "XUE"
LABEL = sys.argv[1] if len(sys.argv) > 1 else "1.29.2"
CODE = sys.argv[2] if len(sys.argv) > 2 else "34"
# 第 3 个参数可选：更新公告正文或含公告的 txt 文件路径，写入 Release body 供客户端展示。
NOTES_ARG = sys.argv[3] if len(sys.argv) > 3 else ""
APK = ROOT / "Android/Share" / LABEL / f"NightWard-{LABEL}.apk"
REPO = "shaomwmw-cell/XUE"
TAG = "v" + LABEL


def cred():
    p = subprocess.run(["git", "credential", "fill"],
                       input="protocol=https\nhost=github.com\n\n", text=True,
                       capture_output=True, cwd=PUB, timeout=20)
    return dict(l.split("=", 1) for l in p.stdout.splitlines() if "=" in l)["password"]


TOKEN = None
HDR = None


def _ensure_auth():
    global TOKEN, HDR
    if TOKEN is None:
        TOKEN = cred()
        HDR = {"Authorization": "Bearer " + TOKEN, "Accept": "application/vnd.github+json",
               "User-Agent": "nw-publish", "X-GitHub-Api-Version": "2022-11-28"}


def api(method, path, body=None, timeout=120):
    _ensure_auth()
    req = urllib.request.Request("https://api.github.com" + path,
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers=HDR, method=method)
    if body is not None:
        req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def release_body(data: bytes) -> str:
    notes = NOTES_ARG.strip()
    if notes and Path(notes).is_file():
        notes = Path(notes).read_text(encoding="utf-8").strip()
    if not notes:
        notes = f"回魂夜 {LABEL} 内测包；蒲公英同步可下载。"
    return (f"## 更新内容\n\n{notes}\n\n---\n"
            f"{len(data)} bytes, SHA-256 {hashlib.sha256(data).hexdigest()}\n")


def main():
    data = APK.read_bytes()
    body = release_body(data)
    try:
        rel = api("GET", f"/repos/{REPO}/releases/tags/{TAG}")
        print("existing release", rel["id"], rel["html_url"])
        api("PATCH", f"/repos/{REPO}/releases/{rel['id']}", {"body": body})
        print("updated release notes")
    except urllib.error.HTTPError as e:
        if e.code != 404:
            raise
        rel = api("POST", f"/repos/{REPO}/releases", {
            "tag_name": TAG,
            "name": f"回魂夜 {LABEL}（code{CODE}）",
            "body": body,
        })
        print("created release", rel["id"], rel["html_url"])
    _ensure_auth()
    url = f"https://uploads.github.com/repos/{REPO}/releases/{rel['id']}/assets?name={APK.name}"
    req = urllib.request.Request(url, data=data, method="POST", headers={
        "Authorization": "Bearer " + TOKEN,
        "Accept": "application/vnd.github+json",
        "User-Agent": "nw-publish",
        "Content-Type": "application/vnd.android.package-archive",
        "Content-Length": str(len(data)),
    })
    import time
    for attempt in range(5):
        try:
            with urllib.request.urlopen(req, timeout=900) as r:
                out = json.load(r)
            break
        except (urllib.error.URLError, urllib.error.HTTPError) as exc:
            code = getattr(exc, "code", 0)
            if attempt == 4 or (code not in (0, 502, 503, 429)):
                raise
            print("asset upload retry", attempt + 1, "after", exc, flush=True)
            time.sleep(3)
    print("ASSET", out["name"], out["size"], out["browser_download_url"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
