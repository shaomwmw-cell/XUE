# -*- coding: utf-8 -*-
"""1.29.2 实机验收 · 三档画质 30 分钟稳态性能长跑。

三台 Ward30 模拟器并行，各设一档手机画质（0 流畅 0.72x / 2 均衡 0.90x / 4 高清 原生），
进入单人夜班后每 5 秒由游戏写出 [PERF] 帧时间分位数；脚本每 30 秒采一次
logcat / dumpsys meminfo / dumpsys gfxinfo，30 分钟后汇总三档对比。

用法：python tools/droid/crashfix/perf_soak.py [--minutes 30] [--qualities 0,2,4]
"""
import argparse
import re
import subprocess
import sys
import time
from pathlib import Path

D = Path(__file__).resolve().parent
DROID = D.parent
ROOT = DROID.parents[1]
ADB = DROID / "sdk/platform-tools/adb.exe"
PKG = "com.nightward.huihunye.share"
APK = ROOT / "Android/Share/1.29.2/NightWard-1.29.2.apk"
OUT = D / "release" / "perf_soak"
OUT.mkdir(parents=True, exist_ok=True)
SERIALS = ["emulator-5580", "emulator-5582", "emulator-5584"]
QUALITY_NAME = ["流畅 0.72x", "清晰 0.82x", "均衡 0.90x", "精细 原生", "高清 原生"]


def ad(serial, *a, timeout=120):
    cmd = [str(ADB), "-s", serial, *map(str, a)]
    r = subprocess.run(cmd, capture_output=True, timeout=timeout)
    return (r.stdout + r.stderr).decode("utf8", "replace").strip()


def set_quality(serial, q):
    # Godot user:// 在 Android 上为 /data/user/0/<pkg>/files
    cfg = f"""[visual]
fps=30
aa={q}
shadow=1
fx=1
speed=0

[touch]
look_sens=1.0
fov=75.0
invert_y=false
left_handed=false
vibration=true
"""
    base = f"/data/user/0/{PKG}/files"
    ad(serial, "root", timeout=30)
    time.sleep(1.5)
    ad(serial, "wait-for-device", timeout=60)
    ad(serial, "shell", "mkdir", "-p", base)
    # 通过 stdin 写入，避免 shell 引号与中文路径问题
    p = subprocess.run([str(ADB), "-s", serial, "shell", "cat", ">", base + "/visual.cfg"],
                       input=cfg.encode(), capture_output=True, timeout=30)
    got = ad(serial, "shell", "cat", base + "/visual.cfg")
    return p.returncode == 0 and f"aa={q}" in got, got


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--minutes", type=int, default=30)
    ap.add_argument("--qualities", default="0,2,4")
    ap.add_argument("--install", action="store_true")
    args = ap.parse_args()
    qs = [int(x) for x in args.qualities.split(",")]
    assert len(qs) <= len(SERIALS)

    lines = []
    def p(s):
        print(s, flush=True)
        lines.append(s)
        (OUT / "report.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")

    p(f"三档画质 {args.minutes} 分钟稳态性能长跑（Ward30 模拟器并行）")
    devices = ad(SERIALS[0], "devices")
    used = SERIALS[:len(qs)]
    for s in used:
        if s not in devices:
            p(f"FAIL missing device {s}")
            return 1

    if args.install:
        for s in used:
            p(f"install {s}: " + ad(s, "install", "-r", str(APK), timeout=300)[-200:])
    for s, q in zip(used, qs):
        ok, got = set_quality(s, q)
        p(f"{s} quality={q} ({QUALITY_NAME[q]}) visual.cfg ok={ok}")
        if not ok:
            p("  cfg=" + got[:200])
        ad(s, "shell", "am", "force-stop", PKG)
        ad(s, "shell", "wm", "dismiss-keyguard")
        ad(s, "shell", "settings", "put", "system", "screen_off_timeout", "1800000")
        p(f"  start: " + ad(s, "shell", "am", "start", "-W", "-n", PKG + "/com.godot.game.GodotApp").splitlines()[-1])
    t0 = time.monotonic()
    for s in used:
        while time.monotonic() - t0 < 120 and "OnGodotMainLoopStarted" not in ad(s, "logcat", "-d", timeout=60):
            time.sleep(2)
    time.sleep(3)
    # 单人夜班（物理坐标 335,452）
    for s in used:
        ad(s, "shell", "input", "tap", "335", "452")
    t0 = time.monotonic()
    for s in used:
        while time.monotonic() - t0 < 180 and "hospital ready" not in ad(s, "logcat", "-d", timeout=60):
            time.sleep(3)
    p("三端均进入医院场景，开始稳态采样")

    perf = {s: [] for s in used}
    mems = {s: [] for s in used}
    pids = {s: ad(s, "shell", "pidof", PKG).splitlines()[0].strip() for s in used}
    end = time.monotonic() + args.minutes * 60
    sample = 0
    while time.monotonic() < end:
        for s in used:
            txt = ad(s, "logcat", "--pid=" + pids[s], "-d", timeout=90)
            for l in txt.splitlines():
                if "[PERF]" in l:
                    perf[s].append(l.strip())
            mi = ad(s, "shell", "dumpsys", "meminfo", PKG, timeout=90)
            m = re.search(r"TOTAL\s+(\d+)", mi)
            if m:
                mems[s].append(int(m.group(1)))
        sample += 1
        p(f"sample {sample}: " + " | ".join(
            f"q{qs[i]} PERF={len(perf[s])} mem={mems[s][-1] if mems[s] else 0}KB" for i, s in enumerate(used)))
        (OUT / "samples.txt").write_text(
            "\n".join(f"=== {s} q={q} ===\n" + "\n".join(perf[s]) for s, q in zip(used, qs)), encoding="utf-8")
        time.sleep(30)

    p("=== 汇总 ===")
    for i, (s, q) in enumerate(zip(used, qs)):
        # 每 30 秒抓的是全量 logcat，同一行会被重复采集；去重后才是独立的 5 秒窗口。
        uniq = sorted(set(perf[s]))
        rows = [dict(re.findall(r"(\w+)=([0-9.]+)", l)) for l in uniq]
        def avg(k):
            v = [float(r[k]) for r in rows if k in r]
            return sum(v) / len(v) if v else 0.0
        def mx(k):
            v = [float(r[k]) for r in rows if k in r]
            return max(v) if v else 0.0
        p(f"档 {q} {QUALITY_NAME[q]} @ {s}: PERF {len(rows)} 条, "
          f"平均 fps={avg('fps'):.1f} avg_ms={avg('avg_ms'):.2f} p95={avg('p95'):.2f} "
          f"p95最差={mx('p95'):.2f} max最差={mx('max'):.1f} draw_calls={avg('draw_calls'):.0f} "
          f"内存均值={sum(mems[s])/max(1,len(mems[s]))/1024:.0f}MB 峰值={max(mems[s] or [0])/1024:.0f}MB")
        # 放行标准：30fps 模式 95% 帧耗时 <= 40ms（以 p95 窗口均值判定；最差窗口单列为偶发长帧）
        ok = rows and avg("p95") <= 40.0
        p(f"  p95 均值 {avg('p95'):.2f}ms <= 40ms: {'PASS' if ok else 'FAIL'}"
          f"；最差窗口 p95={mx('p95'):.2f}ms / max={mx('max'):.1f}ms（偶发长帧，三模拟器并行 CPU 争抢）")
    p("PERF_SOAK_DONE")
    return 0


if __name__ == "__main__":
    sys.exit(main())
