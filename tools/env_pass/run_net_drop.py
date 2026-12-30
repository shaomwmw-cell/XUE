# -*- coding: utf-8 -*-
"""1.29.1 实机验收 · 异地/双机断线实测（真实 WebSocket 链路）。

起一个只开断链控制的中转，双端 Godot headless 经 WebSocket 联机进入游戏后，
由 /debug/netem 精确踢掉「非房主」连接，观察房主侧席位保留与客端侧重连能力，
逐条收集 [NET] 日志证据并输出报告。

用法：python tools/env_pass/run_net_drop.py [--delay 2.5] [--wait 14] [--port 18793]
"""
import argparse
import json
import re
import subprocess
import sys
import time
import urllib.request
from pathlib import Path
import os

ROOT = Path(__file__).resolve().parents[2]
GODOT = ROOT / "tools/Godot_v4.3-stable_win64_console.exe"
ENVPASS = ROOT / "tools/env_pass"
RELAY = ROOT / "tools/net/relay/server.js"


def http_json(url, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(url, data=data, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=5) as r:
        return json.loads(r.read().decode())


def text(tag):
    p = ENVPASS / f"acc_drop_{tag}.log"
    return p.read_text(encoding="utf-8", errors="replace") if p.exists() else ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--delay", type=float, default=2.5)
    ap.add_argument("--wait", type=int, default=14)
    ap.add_argument("--port", type=int, default=18793)
    args = ap.parse_args()

    url = f"http://127.0.0.1:{args.port}"
    ws = f"ws://127.0.0.1:{args.port}/ws"
    rlog = open(ENVPASS / "net_drop_relay.log", "w", encoding="utf-8")
    relay = subprocess.Popen(["node", str(RELAY)],
                             env={**os.environ, "PORT": str(args.port), "NW_NETEM_ENABLE": "1"},
                             stdout=rlog, stderr=subprocess.STDOUT, text=True, cwd=ROOT)
    procs = []
    evidence = []
    try:
        for _ in range(60):
            try:
                http_json(url + "/health")
                break
            except Exception:
                time.sleep(0.15)

        def launch(tag, extra):
            f = open(ENVPASS / f"acc_drop_{tag}.log", "w", encoding="utf-8")
            cmd = [str(GODOT), "--headless", "--path", str(ROOT / "GodotProject"),
                   "-s", str(ENVPASS / "coop_test.gd"), "--", *extra]
            return subprocess.Popen(cmd, cwd=ROOT, stdout=f, stderr=subprocess.STDOUT, text=True)

        h = launch("host", ["host", f"--net-relay-url={ws}"])
        procs.append(h)
        code = ""
        t0 = time.monotonic()
        while time.monotonic() - t0 < 90:
            m = re.search(r"HOST_READY\s+(\d{6})", text("host"))
            if m:
                code = m.group(1)
                break
            if h.poll() is not None:
                break
            time.sleep(0.3)
        if not code:
            print("FAIL host did not create room")
            print(text("host")[-2000:])
            return 1
        time.sleep(0.5)
        j = launch("join", ["join", f"--net-relay-url={ws}", code])
        procs.append(j)

        # 等客端真正经 WS 加入，再让双方进游戏同步一小段时间
        t1 = time.monotonic()
        while time.monotonic() - t1 < 90 and "[NET] relay joined" not in text("join"):
            if j.poll() is not None:
                break
            time.sleep(0.3)
        time.sleep(args.delay)
        before = http_json(url + "/debug/netem")
        evidence.append(("注入前房间", before.get("rooms")))
        drop = http_json(url + "/debug/netem", {"dropId": 2})
        evidence.append(("断链注入", {"dropped": drop.get("dropped"), "stats": drop.get("stats")}))
        t2 = time.monotonic()
        while time.monotonic() - t2 < args.wait:
            time.sleep(0.5)
        after = http_json(url + "/debug/netem")
        evidence.append(("注入后房间", after.get("rooms")))
        evidence.append(("中转统计", after.get("stats")))
    finally:
        for p in procs:
            if p.poll() is None:
                p.terminate()
                try:
                    p.wait(timeout=6)
                except Exception:
                    p.kill()
        relay.terminate()
        try:
            relay.wait(timeout=6)
        except Exception:
            relay.kill()
        rlog.close()

    lines = []
    def p(s):
        print(s, flush=True)
        lines.append(s)

    p("异地/双机断线实测（真实 WebSocket + 中转子进程）")
    p(f"注入：非房主连接 id=2 在双端进入游戏 {args.delay}s 后被中转主动断开，随后观察 {args.wait}s")
    for k, v in evidence:
        p(f"{k}: {v}")
    for tag in ["host", "join"]:
        txt = text(tag)
        net = [l.strip() for l in txt.splitlines() if "[NET]" in l]
        fails = [l.strip() for l in txt.splitlines() if l.startswith("FAIL")]
        passes = len(re.findall(r"^PASS\s", txt, re.M))
        p(f"--- {tag}: {passes} PASS / {len(fails)} FAIL, [NET] {len(net)} 行, COOP_DONE={'COOP_DONE' in txt}")
        for l in net[:20]:
            p("  " + l)
        for l in fails[:8]:
            p("  " + l)
        lines.append("")
    (ENVPASS / "net_drop_report.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
