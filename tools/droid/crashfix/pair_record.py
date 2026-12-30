# -*- coding: utf-8 -*-
"""1.29.1 实机验收 · 双机同屏对照录像。

两台 Ward30 模拟器各装 1.29.1，经线上中转（异地房间号）联机，
双端 screenrecord 录屏 + 定时截帧，输出对照帧与状态报告。
"""
import argparse
import subprocess
import sys
import time
from pathlib import Path

D = Path(__file__).resolve().parent
DROID = D.parent
ROOT = DROID.parents[1]
ADB = DROID / "sdk/platform-tools/adb.exe"
PKG = "com.nightward.huihunye.share"
APK = ROOT / "Android/Share/1.29.1/NightWard-1.29.1.apk"
OUT = D / "release" / "pair"
OUT.mkdir(parents=True, exist_ok=True)
SERIALS = ["emulator-5580", "emulator-5582"]
trace = (OUT / "pair.log").open("w", encoding="utf8")


def log(s):
    print(s, flush=True)
    trace.write(s + "\n")
    trace.flush()


def ad(serial, *a, timeout=120):
    cmd = [str(ADB), "-s", serial, *map(str, a)]
    r = subprocess.run(cmd, capture_output=True, timeout=timeout)
    out = (r.stdout + r.stderr).decode("utf8", "replace").strip()
    trace.write(f"$ [{serial}] " + " ".join(map(str, a)) + f"\nexit={r.returncode}\n{out}\n")
    trace.flush()
    return out


def shot(serial, name):
    ad(serial, "shell", "screencap", "-p", "/data/local/tmp/nw.png")
    ad(serial, "pull", "/data/local/tmp/nw.png", str(OUT / (name + ".png")))


def tap(serial, p):
    ad(serial, "shell", "input", "tap", str(p[0]), str(p[1]))


def pid(serial):
    return ad(serial, "shell", "pidof", PKG).splitlines()[0].strip()


def logs(serial):
    return ad(serial, "logcat", "--pid=" + pid(serial), "-d", timeout=60)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--label", default="1.29.1")
    ap.add_argument("--install", action="store_true")
    ap.add_argument("--seconds", type=int, default=90)
    ap.add_argument("--stage", default="full", choices=["boot", "full"])
    args = ap.parse_args()

    devices = ad(SERIALS[0], "devices")
    for s in SERIALS:
        if s not in devices:
            log(f"FAIL device missing {s}")
            return 1
    log("devices: " + devices.replace("\n", " | "))

    if args.install:
        for s in SERIALS:
            log(f"install {s}: " + ad(s, "install", "-r", str(APK), timeout=300)[-300:])
    for s in SERIALS:
        ad(s, "shell", "am", "force-stop", PKG)
        ad(s, "shell", "wm", "dismiss-keyguard")
        ad(s, "shell", "settings", "put", "system", "screen_off_timeout", "1800000")
        log(f"start {s}: " + ad(s, "shell", "am", "start", "-W", "-n", PKG + "/com.godot.game.GodotApp").splitlines()[-1])
    t0 = time.monotonic()
    for s in SERIALS:
        while time.monotonic() - t0 < 120 and "OnGodotMainLoopStarted" not in logs(s):
            time.sleep(2)
    for i, s in enumerate(SERIALS):
        shot(s, f"a{i}_menu")
    if args.stage == "boot":
        log("BOOT_SHOTS_OK")
        return 0

    # 主菜单「多人联机」→ 房主建异地房间 / 客端输码加入
    TAP_MULTI = (315, 536)
    TAP_HOST_CREATE = (280, 300)      # 由截图校准
    TAP_ROOM_INPUT = (175, 242)
    TAP_JOIN = (422, 242)
    for s in SERIALS:
        tap(s, TAP_MULTI)
        time.sleep(1.2)
    for i, s in enumerate(SERIALS):
        shot(s, f"b{i}_multi")
    tap(SERIALS[0], TAP_HOST_CREATE)
    time.sleep(3)
    shot(SERIALS[0], "c0_created")
    host_log = logs(SERIALS[0])
    import re
    m = re.search(r"\[NET\] relay room created (\d{6})", host_log)
    if not m:
        log("FAIL host did not create relay room; log tail: " + host_log[-1200:])
        return 1
    code = m.group(1)
    log("room code " + code)
    tap(SERIALS[1], TAP_ROOM_INPUT)
    ad(SERIALS[1], "shell", "input", "text", code)
    tap(SERIALS[1], TAP_JOIN)
    time.sleep(4)
    for i, s in enumerate(SERIALS):
        shot(s, f"c{i}_lobby")

    # 双端并行录屏（screenrecord 前台阻塞，用 Popen 起两端），期间定时截帧对照
    recs = []
    for s in SERIALS:
        recs.append(subprocess.Popen(
            [str(ADB), "-s", s, "shell", "screenrecord", "--time-limit", str(args.seconds),
             "--size", "780x360", "/data/local/tmp/nw_pair.mp4"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
    frames = 0
    t = time.monotonic()
    while time.monotonic() - t < args.seconds + 4:
        for i, s in enumerate(SERIALS):
            shot(s, f"f{frames:02d}_{i}")
        frames += 1
        time.sleep(8)
    for r in recs:
        try:
            r.wait(timeout=30)
        except Exception:
            r.kill()
    for i, s in enumerate(SERIALS):
        ad(s, "pull", "/data/local/tmp/nw_pair.mp4", str(OUT / f"pair_{i}.mp4"), timeout=180)
        ad(s, "shell", "rm", "/data/local/tmp/nw_pair.mp4")
    log(f"frames={frames} room={code} videos=pair_0.mp4,pair_1.mp4")
    # 对照证据：双端 logcat 中的中转房间、成员与序号
    for i, s in enumerate(SERIALS):
        txt = logs(s)
        net = [l.strip() for l in txt.splitlines() if "[NET]" in l]
        perf = [l.strip() for l in txt.splitlines() if "PERF" in l]
        log(f"端 {i}: [NET] {len(net)} 行, PERF {len(perf)} 行")
        for l in net[:12]:
            log("  " + l)
    log("PAIR_RECORD_DONE")
    return 0


if __name__ == "__main__":
    sys.exit(main())
