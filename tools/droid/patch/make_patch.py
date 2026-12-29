"""Generate an incremental .pck patch for the phone build.

Workflow (PC side, run once after every game change):
  1. Export a full .pck from android_game with Godot --export-pack.
  2. Diff it file-by-file against the baseline .pck that was baked into the APK.
  3. Write patches/patch_N.pck containing ONLY changed/added files, plus
     patches/manifest.json describing the version chain.
  4. Advance the baseline to the new full pack.

The phone only downloads the small patch pack(s) and mounts them with
ProjectSettings.load_resource_pack(path, true), which overrides res:// paths
from the APK. No APK reinstall needed.
"""
from pathlib import Path
import hashlib
import json
import shutil
import struct
import subprocess
import sys
import time

BASE = Path(__file__).resolve().parent
DROID = BASE.parent
PROJ = DROID / 'android_game'
ENGINE = DROID / 'engine' / 'Godot_v4.3-stable_win64_console.exe'
WORK = BASE / 'work'
PATCHES = BASE / 'patches'
STATE = BASE / 'state.json'
SRC_STATE = BASE / 'src_state.json'
FULL_NEW = WORK / 'full_new.pck'
BASELINE = BASE / 'baseline.pck'
SRC_SUFFIXES = {'.gd', '.tscn', '.gdshader', '.tres', '.import', '.jpg', '.png',
                '.hdr', '.ttf', '.glb', '.gltf', '.bin', '.res', '.cfg'}
# Setting files are read before packs are mounted; overriding them at runtime
# is unreliable and can break the boot scene. Scripts/scenes/textures are fine.
SKIP = {'res://project.binary'}
MAGIC = 0x43504447
FORMAT = 2


def read_pck(path: Path):
    d = path.read_bytes()
    if d[:4] != b'GDPC':
        raise SystemExit('not a Godot PCK: %s' % path)
    fmt, major, minor, patch, flags = struct.unpack_from('<5I', d, 4)
    base = struct.unpack_from('<Q', d, 24)[0]
    count = struct.unpack_from('<I', d, 96)[0]
    o = 100
    out = []
    for _ in range(count):
        L = struct.unpack_from('<I', d, o)[0]; o += 4
        p = d[o:o + L].rstrip(b'\x00').decode('utf8'); o += L
        off, size = struct.unpack_from('<QQ', d, o); o += 16
        md5 = d[o:o + 16]; o += 16
        fl = struct.unpack_from('<I', d, o)[0]; o += 4
        out.append(dict(path=p, off=off, size=size, md5=md5, flags=fl,
                        data=d[base + off:base + off + size]))
    return dict(ver=(major, minor, patch), flags=flags, base=base,
                table_end=o, entries=out, size=len(d))


def build_pck(items, ver=(4, 3, 0)) -> bytes:
    tbl = bytearray()
    data = bytearray()
    for it in items:
        p = it['path'].encode('utf8') + b'\x00'
        tbl += struct.pack('<I', len(p)) + p
        tbl += struct.pack('<QQ', len(data), len(it['data']))
        tbl += hashlib.md5(it['data']).digest()
        tbl += struct.pack('<I', it['flags'])
        data += it['data']
        data += b'\x00' * ((-len(data)) % 16)
    base = 100 + len(tbl)
    base += (-base) % 16
    head = struct.pack('<I', MAGIC) + struct.pack('<I', FORMAT)
    head += struct.pack('<3I', *ver) + struct.pack('<I', 0)
    head += struct.pack('<Q', base) + b'\x00' * 64
    head += struct.pack('<I', len(items))
    assert len(head) == 100
    return bytes(head) + bytes(tbl) + b'\x00' * (base - 100 - len(tbl)) + bytes(data)


def state() -> dict:
    if STATE.is_file():
        return json.loads(STATE.read_text(encoding='utf8'))
    return {'version': 0, 'patches': []}


def src_manifest() -> dict:
    """Hash of source files. Godot re-compiles .gdc on every export with
    different constant/UID layout, so packed-script bytes are not a reliable
    change signal; source hashes are."""
    out = {}
    for p in sorted(PROJ.rglob('*')):
        if not p.is_file():
            continue
        rel = p.relative_to(PROJ).as_posix()
        if rel.startswith('.godot/') or rel.startswith('work/'):
            continue
        if p.suffix not in SRC_SUFFIXES:
            continue
        if p.name in ('export_presets.cfg',):
            continue
        out[rel] = hashlib.sha256(p.read_bytes()).hexdigest()
    return out


def saved_src() -> dict:
    if SRC_STATE.is_file():
        return json.loads(SRC_STATE.read_text(encoding='utf8'))
    return {}


def export_full() -> None:
    WORK.mkdir(parents=True, exist_ok=True)
    if FULL_NEW.exists():
        FULL_NEW.unlink()
    cmd = [str(ENGINE), '--headless', '--path', str(PROJ),
           '--export-pack', 'Android', str(FULL_NEW)]
    print('export:', ' '.join(cmd), flush=True)
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=900)
    tail = (r.stdout or '') + (r.stderr or '')
    print(tail[-3000:], flush=True)
    if not FULL_NEW.is_file() or FULL_NEW.stat().st_size < 100000:
        raise SystemExit('full pck export failed')
    print('full pck:', FULL_NEW.stat().st_size, 'bytes', flush=True)


def main() -> None:
    note = ' '.join(a for a in sys.argv[1:] if not a.startswith('--'))
    init = '--init' in sys.argv
    PATCHES.mkdir(parents=True, exist_ok=True)
    st = state()
    if init or not BASELINE.is_file():
        export_full()
        shutil.copy2(FULL_NEW, BASELINE)
        st = {'version': 0, 'patches': []}
        STATE.write_text(json.dumps(st, ensure_ascii=False, indent=2), encoding='utf8')
        SRC_STATE.write_text(json.dumps(src_manifest(), ensure_ascii=False, indent=2), encoding='utf8')
        (PATCHES / 'manifest.json').write_text(
            json.dumps({'version': 0, 'patches': [], 'note': 'baseline'},
                       ensure_ascii=False, indent=2), encoding='utf8')
        print('baseline set, version 0, no patch needed', flush=True)
        return
    export_full()
    new = read_pck(FULL_NEW)
    old = read_pck(BASELINE)
    oldmap = {e['path']: e for e in old['entries']}
    diff = []
    cache_noise = 0
    for e in new['entries']:
        if e['path'] in SKIP:
            continue
        # 已存在的 .godot 导入缓存条目，内容变化只是重新导入的字节噪声
        # （uid_cache.bin / .scn / .ctex）；新增条目仍需下发，故只跳过已存在的。
        if e['path'].startswith('res://.godot/') and e['path'] in oldmap:
            cache_noise += 1
            continue
        o = oldmap.get(e['path'])
        if o is None or o['data'] != e['data'] or o['flags'] != e['flags']:
            diff.append(e)
    src = src_manifest()
    src_changed = src != saved_src()
    # .gdc is regenerated with different byte layout on every export;
    # treat a gdc-only diff as noise unless a source file really changed.
    noise_only = all(e['path'].endswith('.gdc') for e in diff)
    if cache_noise:
        print('ignored %d re-imported .godot cache entries' % cache_noise, flush=True)
    if not diff or (noise_only and not src_changed):
        print('no real change (gdc-only noise)' if noise_only else 'no resource change',
              '; still at version', st['version'], flush=True)
        if src_changed:
            SRC_STATE.write_text(json.dumps(src, ensure_ascii=False, indent=2), encoding='utf8')
        shutil.copy2(FULL_NEW, BASELINE)
        return
    v = st['version'] + 1
    blob = build_pck(diff, new['ver'])
    fn = 'patch_%d.pck' % v
    (PATCHES / fn).write_bytes(blob)
    rec = {'v': v, 'file': fn, 'size': len(blob),
           'sha256': hashlib.sha256(blob).hexdigest(),
           'files': len(diff), 'note': note or '', 'time': time.strftime('%Y-%m-%d %H:%M:%S')}
    st['patches'].append(rec)
    st['version'] = v
    STATE.write_text(json.dumps(st, ensure_ascii=False, indent=2), encoding='utf8')
    SRC_STATE.write_text(json.dumps(src, ensure_ascii=False, indent=2), encoding='utf8')
    (PATCHES / 'manifest.json').write_text(
        json.dumps({'version': v, 'patches': st['patches'], 'server': 'lan'},
                   ensure_ascii=False, indent=2), encoding='utf8')
    shutil.copy2(FULL_NEW, BASELINE)
    print('PATCH v%d: %d files, %d bytes (full %d bytes, %.1f%%)' %
          (v, len(diff), len(blob), FULL_NEW.stat().st_size,
           100.0 * len(blob) / FULL_NEW.stat().st_size), flush=True)
    for e in diff[:40]:
        print('  ', e['path'], e['size'], flush=True)
    if len(diff) > 40:
        print('   ... %d more' % (len(diff) - 40), flush=True)


if __name__ == '__main__':
    main()
