# -*- coding: utf-8 -*-
"""1.29.2 异地断线实测驱动：双端真实 WebSocket + 中转定向断链 + 逐端状态断言。"""
import json
import os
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
PORT = 18795
URL = f"http://127.0.0.1:{PORT}"
WS = f"ws://127.0.0.1:{PORT}/ws"


def http_json(url, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(url, data=data, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=5) as r:
        return json.loads(r.read().decode())


def text(tag):
    p = ENVPASS / f"acc_rejoin_{tag}.log"
    return p.read_text(encoding="utf-8", errors="replace") if p.exists() else ""


def main():
    rlog = open(ENVPASS / "net_rejoin_relay.log", "w", encoding="utf-8")
    relay = subprocess.Popen(["node", str(RELAY)],
                             env={**os.environ, "PORT": str(PORT), "NW_NETEM_ENABLE": "1"},
                             stdout=rlog, stderr=subprocess.STDOUT, text=True, cwd=ROOT)
    procs = []
    lines = []
    def p(s):
        print(s, flush=True)
        lines.append(s)
    try:
        for _ in range(60):
            try:
                http_json(URL + "/health")
                break
            except Exception:
                time.sleep(0.15)

        def launch(tag, extra):
            f = open(ENVPASS / f"acc_rejoin_{tag}.log", "w", encoding="utf-8")
            return subprocess.Popen(
                [str(GODOT), "--headless", "--path", str(ROOT / "GodotProject"),
                 "-s", str(ENVPASS / "relay_rejoin_test.gd"), "--", *extra],
                cwd=ROOT, stdout=f, stderr=subprocess.STDOUT, text=True)

        h = launch("host", ["host", f"--net-relay-url={WS}"])
        procs.append(h)
        code = ""
        t0 = time.monotonic()
        while time.monotonic() - t0 < 90:
            m = re.search(r"HOST_READY\s+(\d{6})", text("host"))
            if m:
                code = m.group(1)
                break
            time.sleep(0.3)
        if not code:
            p("FAIL host did not create room")
            p(text("host")[-1500:])
            return 1
        time.sleep(0.4)
        j = launch("join", ["join", f"--net-relay-url={WS}", code])
        procs.append(j)
        t0 = time.monotonic()
        while time.monotonic() - t0 < 90:
            if "READY_FOR_DROP" in text("host") and "READY_FOR_DROP" in text("join"):
                break
            time.sleep(0.3)
        p("room " + code + " | before: " + str(http_json(URL + "/debug/netem").get("rooms")))
        drop = http_json(URL + "/debug/netem", {"dropId": 2})
        p("dropId=2 -> " + str(drop.get("dropped")))
        t0 = time.monotonic()
        while time.monotonic() - t0 < 40:
            if "REJOIN_DONE" in text("host") and "REJOIN_DONE" in text("join"):
                break
            time.sleep(0.4)
        p("after: " + str(http_json(URL + "/debug/netem").get("rooms")))
        p("relay stats: " + str(http_json(URL + "/debug/netem").get("stats")))
    finally:
        for q in procs:
            if q.poll() is None:
                q.terminate()
                try:
                    q.wait(timeout=6)
                except Exception:
                    q.kill()
        relay.terminate()
        try:
            relay.wait(timeout=6)
        except Exception:
            relay.kill()
        rlog.close()

    ok = True
    p("=== 逐端断言 ===")
    for tag in ["host", "join"]:
        txt = text(tag)
        npass = len(re.findall(r"^PASS\s", txt, re.M))
        fails = [l.strip() for l in txt.splitlines() if l.startswith("FAIL")]
        net = [l.strip() for l in txt.splitlines() if "[NET]" in l]
        done = "REJOIN_DONE" in txt
        p(f"{tag}: {npass} PASS / {len(fails)} FAIL, done={done}, [NET] {len(net)} 行")
        for l in net[:14]:
            p("  " + l)
        for l in fails[:8]:
            p("  " + l)
        for l in [x.strip() for x in txt.splitlines() if x.startswith(("STATE_BEFORE", "HOST_SAW_LEFT", "REJOIN_DONE"))]:
            p("  " + l)
        if not done or fails:
            ok = False
    p("REJOIN_RESULT " + ("PASS" if ok else "FAIL"))
    (ENVPASS / "rejoin_report.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
