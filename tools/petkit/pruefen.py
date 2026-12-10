"""Prüft gebaute Pets vor dem Import in Roblox Studio.
Aufruf: python3 pruefen.py build2/schneehase.glb [weitere.glb ...] [--bilder ordner]
        python3 pruefen.py build2/leicht/*.glb --leicht [--voll build2] [--bilder ordner]

Geprüft wird pro Datei:
- genau 1 Mesh, 1 Primitive, 1 Textur (PNG eingebettet), unter 3'000 Dreiecken
- Nullpunkt unten in der Mitte (min Y = 0, X und Z zentriert)
- Grösse des Körpers (ohne Glitzer und Heiligenschein) gegen die drei Grenzen: Höhe kit.RARITY_SIZE,
  Breite kit.MAX_BREITE, Länge kit.MAX_LAENGE. Keine Grenze überschritten, mindestens eine genau erreicht.
  Die Körpermasse und der Skalierungsfaktor stehen in der Datei (extras.koerper, extras.faktor) und werden an der Box nachgemessen.
- Vorderseite nach +Z: die Augen (Texturspalten 0 und 1) liegen vorne
- UVs innerhalb der Textur
Mit --leicht gilt die Grenze der leichten Version (höchstens 600 Dreiecke, kit.TRIS_LEICHT). Die Box ist
dann der Körper (kein Glitzer) und muss zu den Körpermassen passen. Die leichte Version übernimmt nur
Skalierungsfaktor und Nullpunkt der vollen, ihre Geometrie bleibt unverändert (Entscheid Marco 10.12.2026). Weil
die Reduktion Spitzen leicht kappt, gilt für sie überall eine Toleranz von 0.05 Studs: bei den Grenzen, bei der
Unterkante (min Y) und bei der Körperhöhe. Sie wird mit der vollen Version im Ordner --voll verglichen
(Vorgabe: eine Ebene über der leichten Datei): gleiche Textur, gleicher Faktor, Körperhöhe gleich
(Toleranz 0.05), Box innerhalb der Box der vollen (Toleranz 0.05). Fehlt die volle Version, ist das ein Fehler.
Mit --bilder wird pro Pet eine Ansicht von vorne (+Z) und von der Seite gespeichert.
"""
import sys, json, struct, io, pathlib
import numpy as np

ROOT = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT))


def read_glb(path):
    b = pathlib.Path(path).read_bytes()
    magic, ver, total = struct.unpack('<III', b[:12])
    assert magic == 0x46546C67 and ver == 2, 'keine glTF-2.0-GLB'
    jl = struct.unpack('<I', b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    st = 20 + jl + 8
    def view(i):
        v = j['bufferViews'][i]; return b[st + v['byteOffset']: st + v['byteOffset'] + v['byteLength']]
    def acc(i, dt, n):
        a = j['accessors'][i]; return np.frombuffer(view(a['bufferView']), dt).reshape(-1, n)[:a['count']]
    prim = j['meshes'][0]['primitives'][0]; at = prim['attributes']
    pos = acc(at['POSITION'], '<f4', 3); uv = acc(at['TEXCOORD_0'], '<f4', 2)
    idx = acc(prim['indices'], '<u2', 1).reshape(-1, 3)
    png = view(j['images'][0]['bufferView'])
    return j, pos, uv, idx, png


def extras(j): return j['nodes'][0].get('extras', {})


def check(path, leicht=False, voll=None):
    from wow import RARITY
    from kit import RARITY_SIZE, MAX_BREITE, MAX_LAENGE, TRIS_LEICHT, TW, SW
    j, pos, uv, idx, png = read_glb(path)
    slug = pathlib.Path(path).stem
    res = {'pet': slug}; ok = True
    def chk(name, cond, info):
        nonlocal ok
        res[name] = ('OK ' if cond else 'FEHLER ') + info; ok &= bool(cond)
    chk('aufbau', len(j['meshes']) == 1 and len(j['meshes'][0]['primitives']) == 1 and len(j['images']) == 1,
        f"{len(j['meshes'])} Mesh, {len(j['meshes'][0]['primitives'])} Primitive, {len(j['images'])} Textur")
    if leicht: chk('dreiecke', len(idx) <= TRIS_LEICHT, f'{len(idx)} (leicht, höchstens {TRIS_LEICHT})')
    else: chk('dreiecke', len(idx) < 3000, f'{len(idx)}')
    lo, hi = pos.min(0), pos.max(0); ext = hi - lo
    chk('nullpunkt', abs(lo[1]) < (.05 if leicht else 1e-3) and abs(lo[0] + hi[0]) < .5 and abs(lo[2] + hi[2]) < .5,
        '(Mitte = Körper ohne Glitzer, ganze Box darf leicht daneben liegen) ' + f'min Y {lo[1]:.3f}, Mitte X {(lo[0] + hi[0]) / 2:.3f}, Mitte Z {(lo[2] + hi[2]) / 2:.3f}')
    if slug in RARITY:
        # Die Box inklusive Glitzer kann über den Grenzen liegen, es zählt der Körper
        grenzen = np.array((MAX_BREITE, RARITY_SIZE[RARITY[slug]], MAX_LAENGE)); k = extras(j).get('koerper')
        info = f'Box {ext[0]:.2f} x {ext[1]:.2f} x {ext[2]:.2f} Studs, Grenzen Körper {grenzen[0]} x {grenzen[1]} x {grenzen[2]}'
        if not k: chk('groesse', False, info + ', Körpermasse fehlen in der Datei: neu bauen')
        else:
            k = np.array(k, float); ueber, unter = (.05, .06) if leicht else (.005, .01)   # leicht: Faktor der vollen Version
            # Die volle Version muss eine Grenze erreichen. Die leichte übernimmt den Faktor und kann knapp darunter liegen.
            passt = (k <= grenzen + ueber).all() and (leicht or (k >= grenzen - unter).any()) and (ext >= k - .01).all()
            if leicht: passt &= bool((np.abs(ext - k) < .01).all())   # ohne Glitzer ist die Box der Körper
            woran = ' und '.join(n for n, a, g in (('Breite', k[0], grenzen[0]), ('Länge', k[2], grenzen[2])) if a >= g - unter)
            klein = '' if k[1] >= grenzen[1] - unter else f', niedriger als {grenzen[1]}' + (f', weil {woran} begrenzt' if woran else '')
            chk('groesse', passt, info + f', Körper {k[0]:.3f} x {k[1]:.3f} x {k[2]:.3f}{klein}')
    eyes = uv[:, 0] < 2 * SW / TW
    ez = pos[eyes, 2].mean() if eyes.any() else float('nan')
    chk('vorne_plus_z', eyes.any() and ez > .3 * hi[2], f'Augen bei Z {ez:.2f} (vorderster Punkt {hi[2]:.2f})')
    chk('uv', (uv >= 0).all() and (uv <= 1).all(), f'U {uv[:, 0].min():.2f}..{uv[:, 0].max():.2f}, V {uv[:, 1].min():.2f}..{uv[:, 1].max():.2f}')
    from PIL import Image
    im = Image.open(io.BytesIO(png)); chk('textur', im.format == 'PNG', f'{im.format} {im.size[0]}x{im.size[1]}')
    if leicht:
        v = pathlib.Path(voll) / pathlib.Path(path).name if voll else pathlib.Path(path).resolve().parent.parent / pathlib.Path(path).name
        if v.exists():
            vj, vpos, _, vidx, vpng = read_glb(v)
            vlo, vhi = vpos.min(0), vpos.max(0); ke, ve = extras(j), extras(vj)
            kh, vh = ((e.get('koerper') or [0, float('nan'), 0])[1] for e in (ke, ve))
            fak = ke.get('faktor') is not None and ke.get('faktor') == ve.get('faktor')
            chk('wie_voll', png == vpng and fak and abs(kh - vh) <= .05 and (lo >= vlo - .05).all() and (hi <= vhi + .05).all(),
                f"Textur {'gleich' if png == vpng else 'ANDERS'}, Faktor {'gleich' if fak else 'ANDERS'}, Körperhöhe leicht {kh:.3f} / voll {vh:.3f}, "
                f"volle Box {vhi[0] - vlo[0]:.2f} x {vhi[1] - vlo[1]:.2f} x {vhi[2] - vlo[2]:.2f} Studs, {len(vidx)} Dreiecke")
        else: chk('wie_voll', False, f'volle Version fehlt: {v}')
    res['gesamt'] = 'OK' if ok else 'FEHLER'
    return res, (pos, uv, idx, im)


def bilder(path, data, out):
    import matplotlib; matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    from mpl_toolkits.mplot3d.art3d import Poly3DCollection
    pos, uv, idx, im = data
    tex = np.asarray(im.convert('RGB')) / 255.0
    h, w, _ = tex.shape
    c_uv = uv[idx].mean(1)
    col = tex[np.clip((c_uv[:, 1] * h).astype(int), 0, h - 1), np.clip((c_uv[:, 0] * w).astype(int), 0, w - 1)]
    fig = plt.figure(figsize=(8, 4.2))
    for k, (elev, azim, title) in enumerate([(0, -90, 'vorne (+Z)'), (0, 0, 'Seite (+X)')]):
        ax = fig.add_subplot(1, 2, k + 1, projection='3d')
        # Roblox: Y oben. Matplotlib: Z oben, darum (x, -z, y) zeigen, Blick von +Z
        P = np.stack([pos[:, 0], -pos[:, 2], pos[:, 1]], 1)
        ax.add_collection3d(Poly3DCollection(P[idx], facecolors=col, edgecolors='none'))
        m = np.abs(P).max(); ax.set_xlim(-m, m); ax.set_ylim(-m, m); ax.set_zlim(0, 2 * m)
        ax.view_init(elev=elev, azim=azim); ax.set_axis_off(); ax.set_title(title)
        ax.set_proj_type('ortho'); ax.set_box_aspect((1, 1, 1))
    fig.suptitle(pathlib.Path(path).stem); fig.tight_layout()
    out = pathlib.Path(out); out.mkdir(parents=True, exist_ok=True)
    fig.savefig(out / f'{pathlib.Path(path).stem}_ansicht.png', dpi=110); plt.close(fig)


if __name__ == '__main__':
    args = sys.argv[1:]; out = None; voll = None
    leicht = '--leicht' in args
    if leicht: args.remove('--leicht')
    if '--voll' in args:
        i = args.index('--voll'); voll = args[i + 1]; del args[i:i + 2]
    if '--bilder' in args:
        i = args.index('--bilder'); out = args[i + 1]; del args[i:i + 2]
    alle_ok = True
    for p in args:
        r, data = check(p, leicht, voll); alle_ok &= r['gesamt'] == 'OK'
        print(json.dumps(r, ensure_ascii=False, indent=1))
        if out: bilder(p, data, out)
    sys.exit(0 if alle_ok else 1)
