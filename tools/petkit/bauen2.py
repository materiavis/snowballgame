"""python3 bauen2.py slug [--leicht]: baut Version 2 nach build2/slug.glb.
Mit --leicht entsteht die leichte Version für fremde Pets nach build2/leicht/slug.glb
(höchstens 600 Dreiecke, ohne Glitzersterne und Heiligenschein, gleiche Textur)."""
import sys, time, json, traceback
import pathlib as _pl; ROOT = _pl.Path(__file__).resolve().parent; sys.path.insert(0, str(ROOT))
from wow import build_pet
args = sys.argv[1:]; leicht = '--leicht' in args
if leicht: args.remove('--leicht')
out = ROOT / 'build2' / 'leicht' if leicht else ROOT / 'build2'
out.mkdir(parents=True, exist_ok=True)
name = args[0]; t = time.time()
try:
    info = build_pet(name).build(str(out / f'{name}.glb'), .022, leicht=leicht)
    print(json.dumps({'pet': name, 'version': 'leicht' if leicht else 'voll', **info, 's': round(time.time() - t)}))
except Exception as e:
    print(json.dumps({'pet': name, 'error': repr(e)[:300]})); traceback.print_exc(); sys.exit(1)
