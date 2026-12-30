# -*- coding: utf-8 -*-
"""github.com 大包 push 被代理阻断时的补充通道：把 APK 作为 GitHub Release asset 上传。"""
import json
import subprocess
import sys
import urllib.request
import urllib.error
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PUB = ROOT / ".publish" / "XUE"
APK = ROOT / "Android/Share/1.29.2/NightWard-1.29.2.apk"
REPO = "shaomwmw-cell/XUE"
TAG = "v1.29.2"


def cred():
    p = subprocess.run(["git", "credential", "fill"],
                       input="protocol=https\nhost=github.com\n\n", text=True,
                       capture_output=True, cwd=PUB, timeout=20)
    return dict(l.split("=", 1) for l in p.stdout.splitlines() if "=" in l)["password"]


TOKEN = cred()
HDR = {"Authorization": "Bearer " + TOKEN, "Accept": "application/vnd.github+json",
       "User-Agent": "nw-publish", "X-GitHub-Api-Version": "2022-11-28"}


def api(method, path, body=None, timeout=120):
    req = urllib.request.Request("https://api.github.com" + path,
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers=HDR, method=method)
    if body is not None:
        req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def main():
    try:
        rel = api("GET", f"/repos/{REPO}/releases/tags/{TAG}")
        print("existing release", rel["id"], rel["html_url"])
    except urllib.error.HTTPError as e:
        if e.code != 404:
            raise
        rel = api("POST", f"/repos/{REPO}/releases", {
            "tag_name": TAG,
            "name": "回魂夜 1.29.2（code34）",
            "body": "中转断线自动重连与席位恢复修订包；蒲公英 Build 8 同步可下载。\n"
                    "93,425,677 bytes, SHA-256 ef3bdf351f9b8e90d6074d1dd8d9759ccefdc479b9fe8c4dfc4fb9a1f5f7e2a2",
        })
        print("created release", rel["id"], rel["html_url"])
    data = APK.read_bytes()
    url = f"https://uploads.github.com/repos/{REPO}/releases/{rel['id']}/assets?name={APK.name}"
    req = urllib.request.Request(url, data=data, method="POST", headers={
        "Authorization": "Bearer " + TOKEN,
        "Accept": "application/vnd.github+json",
        "User-Agent": "nw-publish",
        "Content-Type": "application/vnd.android.package-archive",
        "Content-Length": str(len(data)),
    })
    with urllib.request.urlopen(req, timeout=900) as r:
        out = json.load(r)
    print("ASSET", out["name"], out["size"], out["browser_download_url"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
