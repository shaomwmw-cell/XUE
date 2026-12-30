# -*- coding: utf-8 -*-
"""1.29.1 实机验收 · 四人 150ms / 3% 丢包压测。

起一个带弱网注入的本地中转（tools/net/relay/server.js），四个 Godot headless 端
经真实 WebSocket 连入，跑 squad_test.gd 全链（大厅→开局→双路合闸→救援→鬼怪同步
→可选 60 秒 soak），最后汇总中转统计与四端断言。

用法：python tools/env_pass/run_net_stress.py [--latency 150] [--jitter 30]
       [--loss 3] [--mode drop|retransmit] [--soak] [--port 18791]
"""
import argparse
import json
import re
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT = ROOT / "tools/Godot_v4.3-stable_win64_console.exe"
ENVPASS = ROOT / "tools/env_pass"
RELAY = ROOT / "tools/net/relay/server.js"


def http_json(url, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(url, data=data, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=5) as r:
        return json.loads(r.read().decode())


def log_text(tag):
    p = ENVPASS / f"acc_stress_{tag}.log"
    return p.read_text(encoding="utf-8", errors="replace") if p.exists() else ""


def wait_marker(tag, marker, limit, procs=None):
    t0 = time.monotonic()
    while time.monotonic() - t0 < limit:
        txt = log_text(tag)
        if marker in txt:
            return txt
        if procs and procs.poll() is not None:
            return txt
        time.sleep(0.35)
    return log_text(tag)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--latency", type=int, default=150)
    ap.add_argument("--jitter", type=int, default=30)
    ap.add_argument("--loss", type=float, default=3.0)
    ap.add_argument("--mode", default="drop", choices=["drop", "retransmit"])
    ap.add_argument("--soak", action="store_true")
    ap.add_argument("--port", type=int, default=18791)
    ap.add_argument("--limit", type=int, default=260)
    args = ap.parse_args()

    url = f"http://127.0.0.1:{args.port}"
    ws_url = f"ws://127.0.0.1:{args.port}/ws"
    relay_log = open(ENVPASS / "net_stress_relay.log", "w", encoding="utf-8")
    relay = subprocess.Popen(
        [ "node", str(RELAY) ],
        env={**__import__("os").environ,
             "PORT": str(args.port), "NW_NETEM_ENABLE": "1",
             "NW_LATENCY_MS": str(args.latency), "NW_JITTER_MS": str(args.jitter),
             "NW_LOSS_PCT": str(args.loss), "NW_LOSS_MODE": args.mode},
        stdout=relay_log, stderr=subprocess.STDOUT, text=True, cwd=ROOT)

    procs = []
    try:
        health = None
        for _ in range(60):
            try:
                health = http_json(url + "/health")
                break
            except Exception:
                time.sleep(0.15)
        if not health:
            print("FAIL relay not healthy")
            return 1
        print(f"relay up: netem={health.get('netem')}", flush=True)

        def launch(slot, code=""):
            a = ["--", str(slot), f"--net-relay-url={ws_url}"]
            if args.soak:
                a.append("--soak")
            # squad_test.gd 取 args[-1] 作为房间码，房间码必须放最后。
            if slot > 0:
                a.append(code)
            f = open(ENVPASS / f"acc_stress_{slot}.log", "w", encoding="utf-8")
            cmd = [str(GODOT), "--headless", "--path", str(ROOT / "GodotProject"),
                   "-s", str(ENVPASS / "squad_test.gd"), *a]
            return subprocess.Popen(cmd, cwd=ROOT, stdout=f, stderr=subprocess.STDOUT, text=True)

        h = launch(0)
        procs.append(h)
        txt = wait_marker(0, "HOST_READY", 90, h)
        m = re.search(r"HOST_READY\s+(\d{6})", txt)
        if not m:
            print("FAIL host did not create relay room", flush=True)
            print(txt[-2500:])
            return 1
        code = m.group(1)
        print(f"host created room {code}", flush=True)
        for slot in range(1, 4):
            procs.append(launch(slot, code))
            time.sleep(0.6)

        t0 = time.monotonic()
        done = [False] * 4
        while time.monotonic() - t0 < args.limit and not all(done):
            for i in range(4):
                if not done[i] and "SQUAD_DONE" in log_text(i):
                    done[i] = True
            time.sleep(0.5)
        stats = http_json(url + "/health").get("netem", {}).get("stats", {})
        dbg = http_json(url + "/debug/netem")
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
        relay_log.close()

    lines = []
    def p(s):
        print(s, flush=True)
        lines.append(s)

    p("四人弱网压测（本地中转 + 真实 WebSocket）")
    p(f"参数：单程 {args.latency}ms + 抖动 {args.jitter}ms，丢包 {args.loss}%，模式 {args.mode}，soak={args.soak}")
    p(f"中转统计：sent={stats.get('sent')} dropped={stats.get('dropped')} "
      f"delayed={stats.get('delayed')} retransmitted={stats.get('retransmitted')} "
      f"bytes={stats.get('bytes')}")
    if stats.get("sent"):
        p(f"实测丢包率：{100.0 * stats.get('dropped', 0) / stats['sent']:.2f}%（目标 {args.loss}%）"
          f"；平均每帧 {stats.get('bytes', 0) / stats['sent']:.0f} 字节")
    p(f"中转房间/成员概览：{dbg.get('rooms')}")
    total_pass = total_fail = 0
    ok = True
    for i in range(4):
        txt = log_text(i)
        npass = len(re.findall(r"^PASS\s", txt, re.M))
        nfail = len(re.findall(r"^FAIL\s", txt, re.M))
        total_pass += npass
        total_fail += nfail
        done = "SQUAD_DONE" in txt
        relay_lines = [l for l in txt.splitlines() if "[NET]" in l]
        p(f"端 {i}: {npass} PASS / {nfail} FAIL, done={done}, [NET]={len(relay_lines)} 行"
          + (" | " + " ; ".join(relay_lines[:3]) if relay_lines else ""))
        if not done or nfail or "FAIL timeout" in txt:
            ok = False
            for l in [l for l in txt.splitlines() if l.startswith("FAIL")][:6]:
                p("   " + l)
    p(f"合计 {total_pass} PASS / {total_fail} FAIL")
    p("STRESS_RESULT " + ("PASS" if ok else "FAIL"))
    (ENVPASS / "net_stress_report.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
