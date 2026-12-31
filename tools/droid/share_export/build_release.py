"""Build a new share APK from the current tools/droid/android_game snapshot.

Usage:
    python tools/droid/share_export/build_release.py [code] [label]

code  = Android versionCode (default 6)
label = share folder / file suffix, e.g. 1.3 -> Android/Share/1.3/NightWard-1.3.apk

Prerequisites:
    python tools/droid/stage.py   (sync GodotProject -> android_game, Mobile renderer)
    new assets under mobile-specific paths (foley .res, optimized glb) already copied.

This script does NOT depend on the old hot-update patch manifest (patch/patches/manifest.json);
it exports whatever is currently staged in android_game, applies the share-build rewrites
in a temporary copy, signs with the local debug key, verifies the APK, and runs two
headless checks against resources extracted from the signed APK itself.
"""
import difflib
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

HERE = Path(__file__).resolve().parent
DROID = HERE.parent
ROOT = DROID.parents[1]
sys.path.insert(0, str(DROID / "patch"))
import make_patch as patch

SRC = DROID / "android_game"
ANDROID = ROOT / "Android"
# 1.29 P0-05：工具路径 / 包名 / 签名来源参数化（私钥与密码留在仓库外，默认沿用本机开发配置）。
def env_path(name: str, default: Path) -> Path:
	return Path(os.environ.get(name, str(default)))

TOOLS = env_path("NW_BUILD_TOOLS", DROID / "sdk/build-tools/35.0.0")
KEY = env_path("NW_BUILD_KEY", DROID / "engine/editor_data/keystores/debug.keystore")
TEMPLATE = env_path("NW_BUILD_TEMPLATE", DROID / "android_release.apk")
CONFIG = env_path("NW_BUILD_CONFIG", DROID / "engine/editor_data/editor_settings-4.3.tres")
SIGNER = TOOLS / "lib/apksigner.jar"
OPTIMIZED = env_path("NW_BUILD_OPTIMIZED", DROID / "crashfix/optimized")
DESKTOP = ROOT / "GodotProject"
PACKAGE = os.environ.get("NW_BUILD_PACKAGE", "com.nightward.huihunye.share")
KEY_ALIAS = os.environ.get("NW_BUILD_KEY_ALIAS", "androiddebugkey")
KEY_PASS = os.environ.get("NW_DEBUG_PASS", "android")
MOBILE_PBR = ["OfficeCeiling001_8K", "Tiles133D_8K", "Terrazzo019L_8K",
              "worn_tile_floor_8K", "painted_plaster_wall_8K"]

SCRIPT_FILES = [
    "main", "net_session", "loading_screen", "touch_deck", "player",
    "chapter1_world", "chapter2_world", "night_access", "night_rounds",
    "audio_gen", "patrol_hud", "visual_settings", "narration", "horror_fx",
    "anomaly_fx", "character_roster", "character_actor", "character_select",
    "static_rig", "head_look", "night_calls", "night_shift", "duty_stage",
    "haunt_director", "shift_console", "ward_equipment", "ward_hunter",
    "night_case", "scare_pool", "menu_ambience", "update_checker", "room_puzzles",
]


def check(ok, message):
    if not ok:
        raise RuntimeError(message)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def verify_mobile_assets(src: Path, logdir: Path, code: int, label: str):
	"""导出前检查移动纹理与导入映射，并输出可核验资源清单（不依赖旧 APK）。"""
	import json
	logdir.mkdir(exist_ok=True, parents=True)
	manifest = {"versionCode": code, "label": label, "package": PACKAGE,
		"pbr_mobile": {}, "foley": {}, "voice": {}, "scripts": {}}
	# 源图保留全质量（945MB），移动端压缩由 .import 的 size_limit 决定；这里核验映射存在且上限合规。
	for name in MOBILE_PBR:
		folder = src / "assets/pbr" / name
		check(folder.is_dir(), "Missing mobile PBR dir: " + name)
		jpgs = sorted(folder.glob("*.jpg"))
		check(jpgs and all((Path(str(j) + ".import")).is_file() for j in jpgs),
			"Missing mobile texture import mapping: " + name)
		entry = {}
		for j in jpgs:
			imp = Path(str(j) + ".import")
			txt = imp.read_text("utf8")
			m = re.search(r"process/size_limit=(\d+)", txt)
			check(m is not None, "No size_limit in import: " + str(imp))
			limit = int(m[1])
			cap = 1024 if "_color." in j.name.lower() else (512 if "_normal" in j.name.lower() or "_nor_" in j.name.lower() else 256)
			check(limit <= cap, "Import size_limit too high (%d>%d): %s" % (limit, cap, imp.name))
			entry[imp.name] = {"size_limit": limit, "sha256": sha(imp)}
		manifest["pbr_mobile"][name] = entry
	sc = sorted((src / "assets/foley").glob("sc_*.res")) + sorted((src / "assets/foley").glob("m_musicbox.res"))
	check(len(sc) >= 21, "Missing lostwave horror SFX .res (need >=21, got %d)" % len(sc))
	check((src / "assets/foley/extra_heartbeat.res").is_file(), "Missing heartbeat .res")
	manifest["foley"] = {p.name: sha(p) for p in sc}
	voices = sorted((src / "assets/voice").glob("*.res"))
	check(len(voices) >= 19, "Missing narration .res (need >=19, got %d)" % len(voices))
	manifest["voice"] = {p.name: sha(p) for p in voices}
	for name in SCRIPT_FILES:
		q = src / "scripts" / (name + ".gd")
		check(q.is_file(), "Missing script: " + name)
		manifest["scripts"][name + ".gd"] = sha(q)
	(logdir / "asset_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=1), "utf8")
	print("asset manifest:", len(manifest["pbr_mobile"]), "PBR dirs,", len(manifest["foley"]),
		"sfx,", len(manifest["voice"]), "voices,", len(manifest["scripts"]), "scripts", flush=True)


def verify_sync():
    """android_game scripts/scenes must match GodotProject before building."""
    stale = []
    for folder in ("scripts", "scenes"):
        for p in (DESKTOP / folder).rglob("*"):
            if not p.is_file():
                continue
            rel = p.relative_to(DESKTOP)
            q = SRC / rel
            if not q.is_file() or sha(q) != sha(p):
                stale.append(rel.as_posix())
    for icon in ("icon_192.png", "icon_512.png", "icon_fg_432.png", "icon_bg_432.png"):
        rel = Path("assets/icon") / icon
        if not (SRC / rel).is_file() or sha(SRC / rel) != sha(DESKTOP / rel):
            stale.append(rel.as_posix())
    if stale:
        raise RuntimeError("android_game is stale; run stage.py first: " + ", ".join(stale[:10]))


def build(code: int, label: str, version_name: str):
    verify_sync()
    check(KEY.is_file() and TEMPLATE.is_file(), "Missing local Godot signing key or APK template")
    java = Path(re.search(r'export/android/java_sdk_path = "([^"]+)"',
                          CONFIG.read_text("utf8"))[1]) / "bin/java.exe"
    target = ANDROID / "Share" / label / f"NightWard-{label}.apk"
    check(not target.exists(), "Share APK already exists; will not overwrite: " + str(target))
    logdir = HERE / f"v{code}"
    logdir.mkdir(exist_ok=True)
    originals = {p: sha(p) for p in (SRC / "project.godot", SRC / "export_presets.cfg",
                 SRC / "scripts/net_session.gd")}

    def run(name, *args, env=None, cwd=HERE):
        cmd = [str(s) for s in args]
        result = subprocess.run(cmd, cwd=str(cwd), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                timeout=900, env=env)
        (logdir / (name + ".log")).write_bytes((subprocess.list2cmdline(cmd) +
            f"\nexit={result.returncode}\n").encode("utf8") + result.stdout)
        print(name, "exit", result.returncode, flush=True)
        check(result.returncode == 0, f"See {logdir / (name + '.log')}")
        return result.stdout

    # Stage in the OS temp dir so a failed/interrupted build never leaves >1GB inside the project.
    tmp = Path(tempfile.mkdtemp(prefix=f"nw_share_v{code}_")).resolve()
    print("staging", tmp, flush=True)
    try:
        src = tmp / "game"
        shutil.copytree(SRC, src)
        diff = []

        def edit(file, changes):
            p = src / file
            before = after = p.read_text("utf8")
            for old, new in changes:
                check(after.count(old) == 1, "Unexpected staged format: " + file)
                after = after.replace(old, new)
            diff.extend(difflib.unified_diff(before.splitlines(True), after.splitlines(True),
                                              "original/" + file, "share/" + file))
            p.write_bytes(after.encode("utf8"))

        # Share build boots straight into the menu: no hot-update bootstrap, no dev PC URL.
        edit("project.godot", [('run/main_scene="res://scenes/boot.tscn"',
                                'run/main_scene="res://scenes/menu.tscn"')])
        edit("export_presets.cfg", [
            ('package/unique_name="com.nightward.huihunye"',
             'package/unique_name="' + PACKAGE + '"'),
            ('version/code=1\n', f'version/code={code}\n'),
            ('version/name="0.1.0"', f'version/name="{version_name}"'),
            ('exclude_filter="', 'exclude_filter="scripts/boot.gd,scenes/boot.tscn,patch_server.cfg,'),
        ])
        net = (src / "scripts/net_session.gd").read_text("utf8")
        start = net.index("func _local_version() -> int:")
        stop = net.index("\n\nfunc _msg(", start)
        edit("scripts/net_session.gd", [(net[start:stop],
             f"func _local_version() -> int:\n\treturn {code}\n")])
        (logdir / "share.diff").write_text("".join(diff), "utf8")

        verify_mobile_assets(src, logdir, code, label)

        # Mobile-only: shrink the two AI character models (shared with the 1.2 share build).
        for name in ("shroud_figure.glb", "paper_doll_mobile.glb"):
            lightweight = OPTIMIZED / name
            check(lightweight.exists(), "Missing optimized model: " + name)
            shutil.copyfile(lightweight, src / "assets/models/ai" / name)

        run("import", patch.ENGINE, "--headless", "--path", src, "--import")
        unsigned, aligned, apk = (tmp / f"{i}.apk" for i in ("unsigned", "aligned", "share"))
        export = run("export", patch.ENGINE, "--headless", "--path", src,
                     "--export-release", "Android", unsigned)
        check(b"SCRIPT ERROR:" not in export and unsigned.is_file(), "Failed export")

        run("align", TOOLS / "zipalign.exe", "-P", 16, 4, unsigned, aligned)
        run("sign", java, "-jar", SIGNER, "sign", "--ks", KEY, "--ks-key-alias", KEY_ALIAS,
            "--ks-pass", "env:NW_DEBUG_PASS", "--key-pass", "env:NW_DEBUG_PASS",
            "--v4-signing-enabled", "false", "--out", apk, aligned,
            env={**os.environ, "NW_DEBUG_PASS": KEY_PASS})
        run("verify", java, "-jar", SIGNER, "verify", "--verbose", "--print-certs", apk)
        run("alignment", TOOLS / "zipalign.exe", "-c", "-P", 16, 4, apk)
        # aapt on Windows rejects non-ASCII absolute archive paths; run it from the ASCII temp dir.
        xml = run("manifest", TOOLS / "aapt.exe", "dump", "xmltree", apk.relative_to(tmp),
                  "AndroidManifest.xml", cwd=tmp)
        check(b'package="' + PACKAGE.encode() + b'"' in xml, "Wrong Android package")

        if code >= 12:
            app_name = re.search(r'^config/name="([^"]+)"', (src / "project.godot").read_text("utf8"), re.M)[1]
            badging = run("badging", TOOLS / "aapt2.exe", "dump", "badging", apk.name, cwd=tmp).decode("utf8")
            check(f"application-label:'{app_name}'" in badging and
                  f"label='{app_name}'" in next((v for v in badging.splitlines() if v.startswith("launchable-activity:")), ""),
                  "Launcher name mismatch")
            check(f"versionCode='{code}'" in badging and f"versionName='{version_name}'" in badging,
                  "Version mismatch")

        with zipfile.ZipFile(apk) as z:
            check(z.testzip() is None, "APK CRC failed")
            files = set(z.namelist())
            for name in ("shroud_figure.glb", "paper_doll_mobile.glb"):
                scene = next(k for k in files if "/" + name + "-" in k and k.endswith(".scn"))
                check(0 < z.getinfo(scene).file_size < 6000000, "Model was not reimported: " + name)
            check(all("assets/scripts/" + name + ".gdc" in files for name in SCRIPT_FILES),
                  "Incomplete scripts")
            check("lib/arm64-v8a/libgodot_android.so" in files, "Missing ARM64 library")
            check(not any(i.endswith((".keystore", ".p12", "boot.gdc", "patch_server.cfg"))
                          for i in files), "Unexpected packaged file")
            entries = [dict(path="res://" + i[7:], data=z.read(i), flags=0)
                       for i in sorted(files) if i.startswith("assets/") and not i.endswith("/")]

        pack = tmp / "verify.pck"
        pack.write_bytes(patch.build_pck(entries))
        for name, test, marker in [
            ("startup", DROID / "crashfix/check.gd", f"SHARE_OK v{code}".encode()),
            ("clear", DROID.parent / "env_pass/clear_test.gd", b"FAILURES=0"),
        ]:
            output = run(name, patch.ENGINE, "--headless", "--main-pack", pack, "--script", test)
            check(marker in output and b"SCRIPT ERROR:" not in output and b"\nFAIL " not in output,
                  f"Failed: {name}")

        check(all(sha(p) == h for p, h in originals.items()), "Source changed during build")
        target.parent.mkdir(parents=True, exist_ok=True)
        with target.open("xb") as out, apk.open("rb") as inp:
            shutil.copyfileobj(inp, out)
        check(sha(target) == sha(apk), "Final copy mismatch")
        result = f"{sha(target)}  {target.name}\n"
        (logdir / "share.sha256").write_text(result, "utf8")
        print(result, target.stat().st_size, "bytes", target)
    finally:
        # Best-effort cleanup; the OS temp cleaner removes leftovers if this is blocked.
        if tmp.name.startswith(f"nw_share_v{code}_") and tmp.is_dir():
            try:
                shutil.rmtree(tmp)
            except Exception as exc:
                print("cleanup skipped:", exc, flush=True)


if __name__ == "__main__":
    code = int(sys.argv[1]) if len(sys.argv) > 1 else 6
    label = sys.argv[2] if len(sys.argv) > 2 else "1.3"
    version_name = sys.argv[3] if len(sys.argv) > 3 else (label if code >= 12 else "0.1.2-share.6")
    build(code, label, version_name)
