"""Build-only copy: cap textures in Godot's importer, retain the full-quality source artwork."""
from pathlib import Path
import shutil,re,sys
base=Path(__file__).resolve().parent
src=base.parents[1]/'GodotProject'
work=base/'android_game'
work.mkdir(exist_ok=True)
folders=['scripts','scenes']
if 'sync' not in sys.argv:folders+=['assets']
for folder in folders:
 for p in (src/folder).rglob('*'):
  if not p.is_file():continue
  rel=p.relative_to(src)
  if any(q in rel.as_posix() for q in ('/Plaster007/','/ai/white_lantern','/ai/hy_lobby','/night_grip.res')):continue
  if p.suffix not in ['.import','.gd','.tscn','.gdshader','.res','.jpg','.png','.hdr','.ttf','.glb','.gltf','.bin','.fbx']:continue
  q=work/rel
  q.parent.mkdir(exist_ok=True,parents=True)
  if p.name.endswith(('.jpg.import','.hdr.import')):
   text=p.read_text(encoding='utf-8-sig')
   limit=1600 if '/scare/' in p.as_posix() else (2048 if ('8K' in p.as_posix() and '_Color' in p.name) else 1024)
   if '/Tiles133D_8K/' in p.as_posix():limit=1024 if '_Color' in p.name else 512
   if '.hdr.' in p.name:limit=512
   text=re.sub(r'process/size_limit=\d+',f'process/size_limit={limit}',text)
   text=text.replace('mipmaps/generate=false','mipmaps/generate=true')
   if p.name.endswith('.jpg.import'):
    mode=0 if '/scare/' in p.as_posix() else 1
    text=re.sub(r'compress/mode=\d+','compress/mode=%d'%mode,text)
    text=re.sub(r'detect_3d/compress_to=\d+','detect_3d/compress_to=0',text)
    if '/models/' in p.as_posix() and any(k in p.name.lower() for k in ('rough','arm_','nor_','normal','metal','_ao_')):
     text=re.sub(r'process/size_limit=\d+','process/size_limit=512',text)
   q.write_text(text,encoding='utf8')
  else:shutil.copy2(p,q)
# Mobile material budget. Source photos and the desktop import settings stay intact.
# Also apply on a script-only sync so the release profile is reproducible.
for p in (work/'assets/pbr').rglob('*.jpg.import'):
 name=p.name.lower()
 limit=1024 if '_color.' in name else (512 if '_normal' in name else 256)
 text=p.read_text('utf-8-sig')
 updated=re.sub(r'process/size_limit=\d+',f'process/size_limit={limit}',text)
 if updated!=text:
  p.write_bytes(updated.encode('utf8'))
  # Invalidate only the import hashes for resized maps, never source art.
  m=re.search(r'^path="res://\.godot/imported/([^"/]+)\.ctex"',text,re.M)
  if m:(work/'.godot/imported'/(m[1]+'.md5')).unlink(missing_ok=True)
shutil.copy2(src/'default_bus_layout.tres',work/'default_bus_layout.tres')
s=(src/'project.godot').read_text(encoding='utf-8-sig')
s=s.replace('"Forward Plus"','"Mobile"').replace('renderer/rendering_method="forward_plus"','renderer/rendering_method="mobile"')
s=s.replace('anti_aliasing/quality/msaa_3d=2','anti_aliasing/quality/msaa_3d=0').replace('anti_aliasing/quality/screen_space_aa=1','anti_aliasing/quality/screen_space_aa=0')
s=s.replace('window/stretch/aspect="keep"','window/stretch/aspect="expand"')
s=s.replace('run/main_scene="res://scenes/menu.tscn"','run/main_scene="res://scenes/boot.tscn"')
s=s.replace('[application]','[application]\nconfig/quit_on_go_back=false\nrun/max_fps=30')
s=s.replace('soft_shadow_filter_quality=3','soft_shadow_filter_quality=0')
s=s.replace('textures/default_filters/anisotropic_filtering_level=3','textures/default_filters/anisotropic_filtering_level=1')
s=s.replace('[rendering]','[rendering]\nlights_and_shadows/positional_shadow/atlas_size=1024\ntextures/vram_compression/import_s3tc_bptc=false')
(work/'project.godot').write_text(s,encoding='utf8')
print('Staged',work,sum(1 for k in work.rglob('*') if k.is_file()),'files')


