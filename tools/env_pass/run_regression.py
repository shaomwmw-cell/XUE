# -*- coding: utf-8 -*-
"""1.35 全量回归：串行跑 22 个单进程 GDScript 测试并汇总。"""
import argparse
import re
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT = ROOT / "tools/Godot_v4.3-stable_win64_console.exe"
ENVPASS = ROOT / "tools/env_pass"

TESTS = [
    ("roster", "roster_test.gd", []),
    ("clear", "clear_test.gd", []),
    ("night_calls", "night_calls_test.gd", []),
    ("shift", "shift_test.gd", []),
    ("reconnect", "reconnect_test.gd", []),
    ("breaker", "breaker_test.gd", []),
    ("haunt", "haunt_test.gd", []),
    ("save", "save_test.gd", []),
    ("continue", "continue_test.gd", []),
    ("settlement2", "settlement_test.gd", ["--", "2"]),
    ("settlement4", "settlement_test.gd", ["--", "4"]),
    ("reconnect_states", "reconnect_states_test.gd", []),
    ("lobby_config", "lobby_config_test.gd", []),
    ("remote_pose", "remote_pose_test.gd", []),
    ("hunter_spawn", "hunter_spawn_test.gd", []),
    ("fp_fit", "fp_fit_test.gd", []),
    ("c2_expand", "chapter2_expand_test.gd", []),
    ("p2_case", "p2_case_test.gd", []),
    ("scare_pool", "scare_pool_test.gd", []),
    ("menu_ambience", "menu_ambience_test.gd", []),
    ("update_checker", "update_checker_test.gd", []),
    ("room_puzzles", "room_puzzles_test.gd", []),
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--report-only", action="store_true")
    a = ap.parse_args()
    lines = []
    def p(s):
        print(s, flush=True)
        lines.append(s)
    total_pass = total_fail = 0
    ok = True
    for tag, script, extra in TESTS:
        logp = ENVPASS / f"reg_{tag}.log"
        if not a.report_only:
            f = open(logp, "w", encoding="utf-8")
            cmd = [str(GODOT), "--headless", "--path", str(ROOT / "GodotProject"),
                   "-s", str(ENVPASS / script), *extra]
            proc = subprocess.Popen(cmd, cwd=ROOT, stdout=f, stderr=subprocess.STDOUT, text=True)
            t0 = time.monotonic()
            while time.monotonic() - t0 < 240 and proc.poll() is None:
                time.sleep(0.4)
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=8)
                except Exception:
                    proc.kill()
            f.close()
            rc = proc.returncode
        else:
            rc = 0
        txt = logp.read_text(encoding="utf-8", errors="replace")
        npass = len(re.findall(r"^PASS\s", txt, re.M))
        # 注意 "FAILURES=0" 是正常结束标记，不是失败行。
        bad = [l.strip() for l in txt.splitlines() if re.match(r"^FAIL(\s|$)", l)]
        nonzero = [int(x) for x in re.findall(r"FAILURES=(\d+)", txt) if int(x) > 0]
        parse = [l for l in txt.splitlines() if "Parse Error" in l or "SCRIPT ERROR" in l]
        total_pass += npass
        total_fail += len(bad) + len(parse)
        done = "DONE" in txt or "FAILURES=0" in txt
        good = not bad and not nonzero and not parse and done
        if not good:
            ok = False
        p(f"{tag}: {npass} PASS, {len(bad)} FAIL, DONE={done}, rc={rc}"
          + (f", nonzero={nonzero}" if nonzero else "")
          + (f", parse={len(parse)}" if parse else ""))
        for l in bad[:5]:
            p("   " + l)
    p(f"TOTAL {total_pass} PASS / {total_fail} FAIL")
    p("REGRESSION_RESULT " + ("PASS" if ok else "FAIL"))
    (ENVPASS / "regression_135.log").write_text("\n".join(lines) + "\n", encoding="utf-8")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
