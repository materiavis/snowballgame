# petkit – Materiavis Pet-Generator

Erzeugt die Snow-Rush-Pets (Pets.zip, Version 2) als `.glb`: ein Mesh, eine eingebettete Textur (256 × 128), unter 3'000 Dreiecken.
Entstanden im November 2026 in Claude-Chats im Projekt «Materiavis»; die Originaldateien liegen dort unter `spiele/snow-rush-pets/`.

## Voraussetzungen

Python 3.10+ mit `numpy`, `scipy`, `scikit-image`, `Pillow` (für Ansichten zusätzlich `matplotlib`).

```
pip install numpy scipy scikit-image pillow matplotlib
```

## Benutzen

```
python3 bauen2.py schneehase                  # baut build2/schneehase.glb (volle Version)
python3 bauen2.py schneehase --leicht         # baut build2/leicht/schneehase.glb (leichte Version, braucht die volle)
python3 varianten.py build2 build2/tex        # Textur + Gold, Regenbogen, Frostig als PNG
python3 pruefen.py build2/*.glb --bilder build2/ansichten   # Prüfung vor dem Studio-Import
python3 pruefen.py build2/leicht/*.glb --leicht --bilder build2/ansichten/leicht
```

Ein Bau dauert je nach Rechner 20 s bis 2 min pro Pet.

### Volle und leichte Version

Jedes Pet gibt es in zwei Versionen (#134): Das eigene Pet zeigt die volle, fremde Pets zeigen die leichte.

| | voll | leicht (`--leicht`) |
|---|---|---|
| Dreiecke | 2'950 (`kit.TRIS_VOLL`) | höchstens 600 (`kit.TRIS_LEICHT`) |
| Glitzersterne, Heiligenschein | ja | nein |
| Nullpunkt, Vorderseite | gleich | gleich |
| Körpergrösse | nach den drei Grenzen | gleicher Skalierungsfaktor wie die volle Version; Körperhöhe weicht höchstens 0.05 Studs ab |
| Textur | gleich | gleich (auch Gold, Regenbogen, Frostig) |

Die Farben von Glitzer und Heiligenschein bleiben in der Textur der leichten Version, damit beide Versionen dieselbe Datei nutzen. `pruefen.py --leicht` vergleicht die leichte mit der vollen Version (Textur gleich, Faktor exakt gleich, Körperhöhe gleich mit Toleranz 0.05, Box innerhalb der vollen Box). Im Code: `Pet.build(out, leicht=True, voll=kit.voll_aus_glb(pfad_voll))`.

Die Slugs aller 51 Pets stehen in `pets_meta.py`. Ablauf: Pet ändern → bauen → prüfen → Ansichten anschauen.

## Dateien

| Datei | Inhalt |
|---|---|
| `petkit.py` | Grundwerkzeug: Formfelder (SDF), Marching Cubes, Reduktion mit Farbgrenzen, Baked AO, GLB-Export |
| `kit.py` | Baukasten: `Pet`-Klasse, Augen, Ohren, Vorlagen (sitter, stander, birdy, penguin, whale, yeti, dragon), `RARITY_SIZE` |
| `katalog_1.py` … `katalog_3.py` | Formen von 48 Pets |
| `modelle/schneehase.py`, `bergdohle.py`, `murmeltier.py` | Formen der ersten drei Pets (Version 1) |
| `alt3.py` | holt die ersten drei Pets in den Baukasten |
| `wow.py` | Version 2: Farben, Iris, Wangen, Glitzer, Heiligenschein, Zielgrösse pro Pet |
| `pets_meta.py` | Anzeigename → Slug und Designnotizen |
| `bauen.py` / `bauen2.py` | baut ein Pet (Version 1 nach `build/`, Version 2 nach `build2/`, mit `--leicht` nach `build2/leicht/`) |
| `varianten.py` | Varianten-Texturen aus einer GLB |
| `pruefen.py` | Prüfung: Aufbau, Dreiecke, Nullpunkt, Grösse (Höhe, Breite, Länge des Körpers), Vorderseite +Z, UV, Textur; mit `--leicht` für die leichte Version |
| `build_page.py`, `build_standalone.py`, `template.html`, `viewer.js` | Sammelbuch-Seite |
| `LIESMICH-paket.md`, `snow-rush-pets-3d.md` | Doku zum Pet-Paket und Stilregeln |

## Konventionen

- 1 Einheit = 1 Stud, Y oben, Vorderseite +Z, Nullpunkt unten in der Mitte des Körpers (Glitzer zählt nicht zur Mitte)
- Grösse bei allen Seltenheiten: Körper höchstens 2.25 Studs hoch, 2.5 breit (X) und 4.0 lang (Z) (Entscheide Marco 09.12. und 10.12.2026; `kit.RARITY_SIZE`, `MAX_BREITE`, `MAX_LAENGE`). Jedes Pet wird so gross gebaut, wie es in diese drei Grenzen passt: Ist es zu breit oder zu lang, wird es gleichmässig verkleinert und ist dann weniger als 2.25 hoch. Gemessen wird der Körper ohne Glitzersterne und Heiligenschein; eigene Deko eines Pets (Krone, Lichtring, Zepter) gehört zum Körper und bleibt auch in der leichten Version.
- Die Körpermasse und der Skalierungsfaktor stehen in jeder `.glb` unter `nodes[0].extras` (`koerper`: Breite, Höhe, Länge; `faktor`; `box` und `kern`: Boxen vor dem Skalieren); `pruefen.py` liest sie von dort.
- Die leichte Version wird nicht selbst ausgerichtet: Sie übernimmt Skalierungsfaktor und Nullpunkt der vollen Version, ihre Geometrie bleibt unverändert (Entscheide Marco 10.12.2026). Darum zuerst die volle Version bauen, dann die leichte. Weil die Reduktion auf 600 Dreiecke Spitzen (Ohren, Hörner) leicht verändert, kann die Körperhöhe der leichten Version wenige Hundertstel von der vollen abweichen; erlaubt sind 0.05 Studs.
- Varianten tauschen nur die Textur, das Mesh bleibt gleich

## Import in Roblox Studio

Getestet am 18.11.2026 auf einer lokalen Baseplate: Schneehase und Rotfuchs mit dem 3D Importer.

1. **Grösse:** stimmt mit `pets.json` überein (damals nach alter Regel: Rotfuchs 4.23 × 3.74 × 3.39, Schneehase 1.74 × 2.70 × 1.69 Studs). Keine Einheit anpassen. Die aktuellen Masse nach dem Neubau vom 10.12.2026 stehen in PR #173.
2. **Ausrichtung:** automatisch korrekt, keine Drehung nötig.
3. **Textur:** die eingebettete Textur ist sichtbar.
4. **Variante:** `TextureID` auf `*_gold.png` getauscht, das Pet wird golden.

Upload unter der Gruppe Materiavis (siehe Notion «Asset-Berechtigungen»). Asset-IDs nie von Hand eintippen.

## Offen

- Leichte Version: am 10.12.2026 für alle 51 Pets gebaut (#134). Frost-Einhorn (+0.06) und Polarlicht-Schlange (−0.06) liegen bei der Körperhöhe knapp über der Toleranz von 0.05 und bestehen `pruefen.py --leicht` nicht. Offen sind ausserdem der Einsatz im Spiel und der Handy-Check
- Studio-Import der neuen Grösse (2.25) ist noch nicht getestet (#172)
- Erweiterung zum Welt-Baukasten (Bäume, Felsen, Zäune, Stationen) nach der Welt-1-Look-Referenz
