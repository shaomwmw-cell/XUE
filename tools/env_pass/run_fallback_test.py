# -*- coding: utf-8 -*-
"""1.29.2 主备回退实测：--net-relay-url= 可重复指定，主地址不可达时自动回退到备用中转。"""
import os
import re
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT = ROOT / "tools/Godot_v4.3-stable_win64_console.exe"
ENVPASS = ROOT / "tools/env_pass"
RELAY = ROOT / "tools/net/relay/server.js"
PORT = 18798
DEAD = "ws://127.0.0.1:18797/ws"
GOOD = f"ws://127.0.0.1:{PORT}/ws"
LOG = ENVPASS / "acc_fallback.log"


def main():
    rl = open(ENVPASS / "net_fallback_relay.log", "w", encoding="utf-8")
    relay = subprocess.Popen(["node", str(RELAY)],
                             env={**os.environ, "PORT": str(PORT)},
                             stdout=rl, stderr=subprocess.STDOUT, text=True, cwd=ROOT)
    f = open(LOG, "w", encoding="utf-8")
    proc = subprocess.Popen(
        [str(GODOT), "--headless", "--path", str(ROOT / "GodotProject"),
         "-s", str(ENVPASS / "coop_test.gd"), "--", "host",
         f"--net-relay-url={DEAD}", f"--net-relay-url={GOOD}"],
        cwd=ROOT, stdout=f, stderr=subprocess.STDOUT, text=True)
    try:
        t0 = time.monotonic()
        txt = ""
        while time.monotonic() - t0 < 70:
            txt = LOG.read_text(encoding="utf-8", errors="replace")
            if "[NET] relay room created" in txt or proc.poll() is not None:
                break
            time.sleep(0.4)
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=6)
            except Exception:
                proc.kill()
        relay.terminate()
        try:
            relay.wait(timeout=6)
        except Exception:
            relay.kill()
        f.close()
        rl.close()
    net = [l.strip() for l in txt.splitlines() if "[NET]" in l]
    lines = ["主备回退实测（主地址不可达 -> 备用中转）", f"主: {DEAD}", f"备: {GOOD}", "--- [NET] 日志 ---"]
    lines += ["  " + l for l in net]
    ok = any("relay fallback" in l for l in net) and any("relay room created" in l for l in net)
    lines.append("FALLBACK_RESULT " + ("PASS" if ok else "FAIL"))
    print("\n".join(lines), flush=True)
    (ENVPASS / "fallback_report.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
