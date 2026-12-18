# Welt-1-Baukasten: Plan

Stand 15.12.2026 · Refs #29 · Status: **F2–F19 entschieden (Abschnitt 10), offen nur F1 (Terrain)**.
Seit F17 (14.12.) werden die Teile **aller** Zonen an der Spielfigur gemessen (Ansatz von F14).
F5 und F8 gelten für keine Zone mehr; die Formeln `K(z)` und `H(z)` in den Abschnitten 3 und 4.1
sind nur noch Verlauf. Die Grössen der Zonen 2–10 legt das Look Review der jeweiligen Zone fest.

Plan für den ganzen Welt-1-Baukasten (Alpen, Zonen 1–10), damit `asset-builder` und
`world-builder` an der ganzen Welt getestet werden statt Teil für Teil. Dieses Dokument
entscheidet kein Game Design: Teile, Stil und Zonen-Themen stammen aus Notion. Wo eine Zahl
fehlt, steht ein **Vorschlag** mit Formel und eine offene Frage an die Owner.

Quellen:
- Notion «02 - Snow Rush», Kapitel 6.1, 6.2, 7.3, 7.4, 7.6, 11
- Notion «Welt-1-Look-Referenz (Alpen)»: Baukasten, Technik-Budget, Massstab, offene Fragen
  (Entwurf, Abnahme durch Yowaldy ausstehend)
- `docs/adr/0009-map-contract.md` (Tags), `src/shared/Config/Ball.luau`
  (`KnockOverSizeRatio = 3`, `KnockOverSize` in Studs gegen den sichtbaren Balldurchmesser)
- `.claude/agents/asset-builder.md` (Regel 6), `tools/kit/KitContract.luau`,
  `tools/world/README.md`, `src/shared/Config/WorldRules.luau`

## 1. Vorbedingungen

| Prüfung | Ergebnis |
|---|---|
| asset-builder und world-builder auf `main` (PR #138) | PASS: gemergt am 24.11.2026 |
| petkit unter `tools/petkit/` auf `main` (PR #133) | PASS: gemergt am 18.11.2026 |
| MCP-Server `materiavis-files-agent` | FAIL: `uvx` nicht im PATH, Server startet nicht. Erneut geprüft am 24.11. nach der Meldung «uv installiert, Passwort gesetzt»: in der Umgebung des Development Managers weiterhin kein `uvx` und kein `NC_AGENT_APP_PASSWORD` (Protokoll, Abschnitt 11) |

## 2. Blocker

1. **Files-Server fehlt.** Der asset-builder legt `.glb`, Vorschauen und die Galerie in
   `AI-Output/kits/<kit>/` ab und stoppt ohne Server (Regel 10). Ohne `uvx` kann Batch 1 nicht
   starten. Lösung (Mensch): `uv` installieren, damit `uvx` im PATH liegt, und
   `NC_AGENT_APP_PASSWORD` setzen.
2. **Die Welt-Regeln prüfen noch keine Tags.** `TagKinds` und `PositiveAttributes` in
   `WorldRules.luau` sind leer (Owner-Entscheid Marco, 24.11.). Darum prüft der Kit-Check heute
   weder, ob `Obstacle` auf einem BasePart sitzt, noch ob `KnockOverSize` positiv ist. Der
   asset-builder darf die Welt-Regeln nicht ändern (Regel 13). **Entschieden (F12, Marco,
   26.11.):** Vor Runde 2 von Batch 1 trägt ein kleiner `chore` die Tags aus ADR 0009 ein.
   **Erledigt 29.11.:** #149 ist mit PR #157 gemergt. `TagKinds` enthält die ADR-0009-Tags,
   `PositiveAttributes` verlangt ein positives `KnockOverSize` auf `Obstacle`; der Kit-Check
   prüft beides.
3. **Mesh-Boden passt nicht zum Kit-Check.** Schneehügel, Wechte, Eisrand und Gletscherspalte
   brauchen als Mesh eine Kollision auf dem Mesh (Hull oder Precise), weil eine Box keinen Hang
   abbildet. Der Kit-Check verlangt aber `CanCollide` aus auf jedem MeshPart. Erst wenn der
   Terrain-Test entschieden hat (F1), wird festgelegt, ob Kit-Check und asset-builder dafür eine
   Ausnahme bekommen. Bis dahin sind diese Teile blockiert (Batch 6).
4. **Nicht blockierend, aber vor dem ersten World task zu klären:** Laut Review von #138 bricht
   der world-builder den Bau der ganzen Welt ab, sobald eine Zone von Hand geändert wurde. Das
   wird relevant, sobald jemand eine gebaute Zone in Studio nachbessert.

## 3. Grössen aus 7.3 und 7.4

> **Überholt durch F17 (Marco für die Owner, 14.12.2026):** Die Grössen `K(z)` (kleine Hindernisse)
> und `H(z)` (grosse Hindernisse) aus diesem Abschnitt gelten für keine Zone mehr. Alle Zonen
> messen ihre Teile an der Spielfigur (`C = 5` Studs), wie Zone 1 in Abschnitt 4.1a. Die genaue
> Grösse pro Teil und welche Teile umrollbar sind, legt das Look Review der Zone fest (Gate 1).
> Weiter gültig aus diesem Abschnitt: `D(z)` und die Umroll-Regel aus 7.3/7.4 (der Ball rollt ein
> Teil um, wenn sein Durchmesser mindestens `3 × KnockOverSize` ist), die ASCII-Regel für
> Template-Namen und `ScaleMin = 1`/`ScaleMax = 1.3` für feste Teile mit Spanne (F13, D1).
> Der Rest steht als Verlauf da.

- Sichtbarer Balldurchmesser am Zonenmaximum (7.3): `D(z) = 4 + 0.94 × (z − 1)` Studs.
  Innerhalb einer Zone wächst er von 40 % auf 100 % von `D(z)`.
- Umrollen (7.4, `Config.Ball.KnockOverSizeRatio = 3`): Der Ball rollt ein kleines Hindernis
  um, wenn sein Durchmesser mindestens `3 × KnockOverSize` ist.
- Damit der Hook «eben noch hängen geblieben, jetzt umgerollt» (5.1) in jeder Zone wirkt, muss
  die Schwelle innerhalb der Zone liegen: `0.4 × D(z) < 3 × K(z) ≤ D(z)`.
- **Vorschlag:** `K(z) = f × D(z) / 3` mit **f = 0.7**. Der Ball rollt also ab 70 % des
  Zonenmaximums um. Den Wert von f bestimmt das Spielgefühl, deshalb entscheiden ihn die Owner
  (F4).

| Zone | D(z) Studs | Ball beim Start (40 %) | K bei f = 0.5 | **K bei f = 0.7** | K bei f = 0.9 | K-Obergrenze (f = 1) |
|---|---|---|---|---|---|---|
| 1 | 4.00 | 1.60 | 0.67 | **0.93** | 1.20 | 1.33 |
| 2 | 4.94 | 1.98 | 0.82 | **1.15** | 1.48 | 1.65 |
| 3 | 5.88 | 2.35 | 0.98 | **1.37** | 1.76 | 1.96 |
| 4 | 6.82 | 2.73 | 1.14 | **1.59** | 2.05 | 2.27 |
| 5 | 7.76 | 3.10 | 1.29 | **1.81** | 2.33 | 2.59 |
| 6 | 8.70 | 3.48 | 1.45 | **2.03** | 2.61 | 2.90 |
| 7 | 9.64 | 3.86 | 1.61 | **2.25** | 2.89 | 3.21 |
| 8 | 10.58 | 4.23 | 1.76 | **2.47** | 3.17 | 3.53 |
| 9 | 11.52 | 4.61 | 1.92 | **2.69** | 3.46 | 3.84 |
| 10 | 12.46 | 4.98 | 2.08 | **2.91** | 3.74 | 4.15 |

Folge (F5): Ein kleines Hindernis in Zone 1 ist höchstens 1.33 Studs gross, bei f = 0.7 etwa
0.93 Studs. Die Figur ist etwa 5 Studs gross, das Hindernis geht ihr also bis ans Knie. Das passt
zu `Config.Ball` («small obstacle the character steps over»). **Entschieden (F5, Marco, 26.11.):**
So gewollt. Kleine Hindernisse sind kniehoch und wachsen Zone für Zone.

**Grössen-Vorlagen (Regel 6):** Jedes Teil gehört zu genau einer Zone (F6, Abschnitt 6). Ein
umrollbares Teil hat darum genau eine Grössen-Stufe: Vorlage `<Teil>_Z<NN>_<Variante>`, zum
Beispiel `Taennchen_Z01_1`, mit `KnockOverSize = K(z)` und einer Kollisionsbox, die `K(z)` hoch
ist. `ScaleMin`/`ScaleMax` hat sie nicht. Für Template-Namen gilt ASCII (ä → ae).

**Grosse Hindernisse (Entschieden, F8, Marco, 26.11.):** `H(z) = 1.5 × D(z)` hoch, also das
Anderthalbfache des grössten Balls der Zone. Sie haben kein `KnockOverSize`. Jedes grosse Teil
wird für seine Zone gebaut (Höhe `H(z)` bei Skalierung 1) und bekommt **`ScaleMin = 1`,
`ScaleMax = 1.3`** (F13), damit gleiche Teile nicht gleich gross wirken.

| Zone | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
|---|---|---|---|---|---|---|---|---|---|---|
| `H(z)` Studs | 6.00 | 7.41 | 8.82 | 10.23 | 11.64 | 13.05 | 14.46 | 15.87 | 17.28 | 18.69 |

Übergang (F13): Ein grosses Teil darf in der direkt folgenden Zone höchstens zweimal
stehen, skaliert auf mindestens `H(z+1)`. Das Verhältnis `H(z+1) / H(z)` ist höchstens 1.24
(Zone 1 → 2), passt also in `ScaleMax = 1.3`. Kleine Teile wechseln die Zone nie, weil sie dort
eine zweite Grössen-Stufe bräuchten.

## 4. Teile

Kollision: Jedes Hindernis bekommt unsichtbare Box-Parts mit `Obstacle` (ADR 0009: «box-shaped
contact test»), das Mesh selbst kollidiert nicht. Die Look-Referenz nennt «Box oder Hull». Hull
fällt weg, weil das Mesh nur das Aussehen trägt. Gruppen (Tannengruppe, Felsgruppe) bekommen
mehrere Boxen in einem Model. Die Dreiecks-Budgets stammen aus der Look-Referenz.

### 4.1 Hindernisse pro Zone (entschieden, F13)

> **Seit F17 (14.12.2026):** Die Teileliste pro Zone (F6, F13) gilt weiter. Nicht mehr gültig sind
> die Spalten `K(z)` und `H(z)`, die festen Grössen im Absatz «Gemeinsam für alle» und die
> Einteilung «klein = umrollbar, gross = fest»: Grösse und Rolle jedes Teils legt das Look Review
> der Zone fest. Bis dahin gelten die Startwerte aus D2 (Abschnitt 10).

Jede Zone bekommt ein eigenes Set aus 3 kleinen und 2 grossen Teilen (F6). Kein Teil kommt aus
einer früheren Zone (Ausnahme: Übergang grosser Teile, Abschnitt 3). Die Teile folgen den
Zonen-Themen aus 7.6 und der Look-Referenz. Die Liste hat Marco am 26.11. freigegeben (F13),
Formen und Stil gibt das Look Review frei.

Gemeinsam für alle: klein = 400 Dreiecke, 1 Box (flach und breit bei Zaun, Ast, Tafel),
`Obstacle` + `KnockOverSize = K(z)`, 2 Seeds. Gross = 1'200 Dreiecke, 1–3 Boxen, `Obstacle`,
Höhe `H(z)` bei Skalierung 1, `ScaleMin = 1`, `ScaleMax = 1.3`, 2 Seeds.

| Zone (7.6) | K(z) | H(z) | Klein (umrollbar) | Gross (fest) |
|---|---|---|---|---|
| 1 Schneegrenze | 0.93 | 6.00 | Tännchen, Kleiner Fels, Wegweiser | Grosse Tanne, Felsblock |
| 2 Tannenwald | 1.15 | 7.41 | Baumstumpf, Liegender Ast, Latschenbusch | Tannengruppe, Hochstand |
| 3 Alphütte | 1.37 | 8.82 | Zaunstück, Holzstapel, Heuballen mit Schneekappe | Heustadel, Grosser Holzstoss |
| 4 Bergsee | 1.59 | 10.23 | Schilfbüschel, Eisbrocken, Ufersteine | Lärche, Aufgestellte Eisscholle |
| 5 Felsgrat | 1.81 | 11.64 | Geröllhaufen, Felszacken, Edelweissbüschel | Felsgruppe, Felsnadel |
| 6 Skipiste | 2.03 | 13.05 | Pistenstange (F7), Schneehaufen, Ski im Schnee | Schneekanone, Pistenraupe |
| 7 Lawinenhang | 2.25 | 14.46 | Lawinenschneeball, Lawinen-Warntafel, Geknickte Jungtanne | Lawinenverbau, Lawinenkegel |
| 8 Gletscherzunge | 2.47 | 15.87 | Eissplitter, Moränenstein, Messstange | Eisblock, Findling |
| 9 Gletscher | 2.69 | 17.28 | Routenfahne, Eiskegel, Eisknolle | Sérac (Eisturm), Gletschertisch |
| 10 Gipfel | 2.91 | 18.69 | Steinmann, Raureif-Fels, Gipfelbuch-Kasten | Gipfelfelsen, Raureif-Felsturm |

Summe: 30 kleine und 20 grosse Teile, 100 Meshes (je 2 Seeds), 100 Uploads. Vorher waren es
12 Teile mit 28 Meshes, die über mehrere Zonen geteilt wurden.

### 4.1a Zone 1 nach dem Look Review (F14, F15, 02.12.2026)

Die Zeile «1 Schneegrenze» oben ist durch diese Tabelle ersetzt. Grössen relativ zur Spielfigur
`C = 5` Studs (Galerie-Referenz in #142). Feste Teile mit Spanne: kleinstes Teil bei
Skalierung 1, grösstes bei `ScaleMax = 1.3` (F13) an der Obergrenze. Die Abbildung auf Vorlagen,
Skalierung, Budgets und Namen hat der Development Manager festgelegt (Zeile D1 in Abschnitt 10).

| Teil | Rolle | Höhe bei Skalierung 1 | Skalierung | Ergibt (Owner-Vorgabe) | Dreiecke | Vorlage |
|---|---|---|---|---|---|---|
| Taennchen | fest | 4.00 | 1–1.3 | 4.00–5.20 (kleinste Tanne 0.8 C) | 400 | `Taennchen_<v>` |
| LargeFir | fest | 7.69 | 1–1.3 | 7.69–10.00 (grösste Tanne max. 2 C) | 1'200 | `LargeFir_<v>` |
| SmallRock | fest | 2.00 | 1–1.3 | 2.00–2.60 (kleinster Stein 0.4 C) | 400 | `SmallRock_<v>` |
| RockBlock | fest | 5.76 | 1–1.3 | 5.76–7.49 (grösster Stein max. 1.5 C) | 1'200 | `RockBlock_<v>` |
| Signpost | fest | 4.00 | keine | Pfosten 0–2.50, Schildteil 2.50–4.00, eine Schildgrösse (0.8 C) | 400 | `Signpost_<v>` |
| Pebble | umrollbar | 0.93 | keine | `KnockOverSize = 0.93` (≤ 0.2 C), Ball ab 2.8 | 200 | `Pebble_Z01_<v>` |
| PineCone | umrollbar | 0.50 | keine | `KnockOverSize = 0.50` (≤ 0.1 C), Ball ab 1.5, also von Anfang an | 200 | `PineCone_Z01_<v>` |

Alle mit `Obstacle`; feste Teile 1–3 Boxen, umrollbare eine Box so hoch wie `KnockOverSize`.
2 Seeds pro Teil (F13). Übergang in Zone 2 (mindestens 7.41): LargeFir ab Skalierung 1, RockBlock
mit 1.29. Das Eis aus dem Look Review ist nicht in #142 (F15).

### 4.2 Boden und Deko

Deko darf im Laufweg stehen (F7, Marco, 26.11.). Deko mit Kollision ohne Tag blockiert den Ball,
ohne dass er schrumpft.

| Teil | Budget | Kollision | Tags | Seeds | Zonen | Status |
|---|---|---|---|---|---|---|
| Schneehügel | 1'200 | Mesh-Kollision nötig | `Snow` | 3 | alle | **BLOCKED** (F1, Blocker 3) |
| Schneewechte | 1'200 | Mesh-Kollision nötig | `Snow` | 2 | 6, 7 | **BLOCKED** (F1) |
| Rand der Eisfläche (Bergsee) | 1'200 | Mesh-Kollision nötig | `Ice` (Fläche), Rand `Snow` | 2 | 4 | **BLOCKED** (F1) |
| Gletscherspalte | 1'200 | Mesh-Kollision nötig | — (Loch, Grenzfall 6.5) | 2 | 8, 9 | **BLOCKED** (F1) |
| Liftmast | 1'200 | 1 Box ohne Tag | — | 1 | 6 | am Rand, Kollision ohne Grössenverlust (F7) |
| Alphütte | 3'000 | 1–2 Boxen ohne Tag | — | 1 | 3 | — |
| Gipfelkreuz | 1'200 | 1 Box ohne Tag | — | 1 | 10 | — |
| Platzboden (rund, Mesh 100 × 0.2, Skalierung 0.74–1; Zone 1 mit 0.74 = 74 × 0.148, endet an den äusseren Ecken der Waage) | 1'200 | keine (`Foot` ohne Kollision, der Ball rollt auf dem Schneeboden darunter) | — | 1 | 1 (Dorfplatz) | #193, F19, #245 |

Die Tiefschnee-Felder (6.2: 2–3 pro Zone) und der normale Schneeboden entstehen als Boden-Blöcke
des world-builders mit `DeepSnow`/`Snow`. Für sie braucht es keine Kit-Teile, solange F1 offen ist.

### 4.3 Stationshüllen und Marker

Stationen sind laut ADR 0009 Models mit dem Tag auf dem Model, `PrimaryPart`,
`ModelStreamingMode = Atomic` und optional einem `LabelAnchor`. Konzept 11: Signatur-Assets,
selbst gebaut. Stationen fallen nicht unter F6: Spieler sollen Waage, Upgrade-Stand und
Ei-Station in jeder Zone wiedererkennen.

| Teil | Budget | Kollision | Tags | Seeds | Zonen |
|---|---|---|---|---|---|
| Waage | 3'000 | Boxen | `ScaleAnchor` (Attachment), `ScalePlate` (unsichtbarer, nicht kollidierender Part) | 1 | 1–10 |
| Upgrade-Stand | 3'000 | Boxen | `UpgradeStand` (Station) | 1 | 1–10 |
| Ei-Station | 3'000 | Boxen | `EggStation` (Station) | 1 | 1, 5 |
| Barriere | 3'000 | unsichtbare Sperr-Parts im Model | `Barrier` (Station) | 1 | 1–9 |
| Welten-Tor | 3'000 | unsichtbare Sperr-Parts im Model | `WorldGate` (Station) | 1 | 10 |
| Fundpunkt-Marker | 0 (kein Mesh) | keine | `FindPoint` (Attachment im unsichtbaren Fuss) | — | 1–10, je 8–12 |

Barriere und Welten-Tor sind «halb durchsichtig, leuchtend» (7.6). Den Leuchteffekt trägt das
Mesh. Die Sperr-Parts sind unsichtbar, wie es der Kit-Check verlangt. Der world-builder setzt nur
Vorlagen, darum braucht der Fundpunkt eine Marker-Vorlage. Die Ranglisten-Tafel am Weltstart
gehört zu #44 und nicht zu diesem Baukasten.

**Wo die Stationen stehen (F18, 15.12.):** Waage, Upgrade-Stand und Ei-Station stehen auf einem
Dorfplatz in der Mitte der Zone, nicht mehr vor der Barriere. Das ersetzt «Am Ende Waage» aus
Konzept 6.2 und ist das Muster für die Zonen 2–10. Die Barriere bleibt am Ende der Zone. Masse und
Positionen in Zone 1: D3 (Abschnitt 10).

## 5. Dreiecks-Budget pro Zone

Annahmen: Maximalfall mit 25 Hindernissen (13 klein, 12 gross), 6 Deko-Teile à 1'200 (Vorschlag,
die Look-Referenz nennt keine Zahl), Stationen à 3'000, Boden-Blöcke 12 Dreiecke (vernachlässigt).
In Zone 3 ersetzt die Alphütte (3'000) ein Deko-Teil. Minimalfall: 15 Hindernisse (8 klein,
7 gross), 3 Deko. Grenze laut Look-Referenz: etwa 40'000 pro Zone.

| Zone | Stationen | Minimum | Maximum | Maximum mit 8 Deko | Maximum mit 3 Mesh-Hügeln | Status |
|---|---|---|---|---|---|---|
| 1 | 4 (mit Ei) | 27'200 | 38'800 | **41'200** | **42'400** | knapp: höchstens 6 Deko |
| 2 | 3 | 24'200 | 35'800 | 38'200 | 39'400 | PASS |
| 3 | 3 + Hütte | 26'000 | 37'600 | **40'000** | **41'200** | knapp: höchstens 6 Deko inkl. Hütte |
| 4 | 3 | 24'200 | 35'800 | 38'200 | 39'400 | PASS |
| 5 | 4 (mit Ei) | 27'200 | 38'800 | **41'200** | **42'400** | knapp: höchstens 6 Deko |
| 6–9 | 3 | 24'200 | 35'800 | 38'200 | 39'400 | PASS |
| 10 | 3 (Tor statt Barriere) | 24'200 | 35'800 | 38'200 | 39'400 | PASS |

Befund:
- Im Maximalfall bleibt keine Zone über 40'000. Die Zonen 1 und 5 liegen aber bei 97 %, weil
  sie die Ei-Station haben.
- Mit 8 Deko-Teilen überschreiten die Zonen 1 und 5 die Grenze, Zone 3 erreicht sie genau.
- Kommt Boden aus Mesh dazu (F1), überschreiten die Zonen 1, 3 und 5 die Grenze schon mit
  3 Hügeln.
- **Regel für die World tasks:** in den Zonen 1 und 5 höchstens 6 Deko-Teile, in Zone 3
  höchstens 5 neben der Hütte. Mesh-Boden zählt mit. Alternativ bleiben die Stationen unter
  2'500 Dreiecken.
- **Zone 1 nach F18 (15.12., #192), mit den echten Meshes gezählt:** Stationen 9'344, 14 feste
  Hindernisse 6'816, 11 umrollbare 1'992, zusammen 18'152. Bis zur Grenze von 40'000 bleiben rund
  21'800. Die Regel «höchstens 6 Deko-Teile» (F10) stammt aus den Budget-Annahmen oben; für Zone 1
  wird sie im World task der Deko mit den echten Zahlen neu entschieden. Deko-Vorlagen: #193.
- Nicht eingerechnet: Fundstücke (#40), die Bälle und Pets (Look-Referenz: deshalb die Grenze)
  und die nächste Zone hinter der Barriere, die bei Streaming sichtbar sein kann. Den Ausschlag
  gibt der Mobile-Check (#102).

## 6. Abwechslung pro Zone

Massstab, damit eine Zone «nicht kopiert» wirkt: mindestens 3 verschiedene kleine und 2 grosse
Teile, je 2 Seeds. Der Abschnitt `Spielraum` des World task erlaubt dazu Drehung und Skalierung
(nur bei den grossen Teilen).

Der erste Plan teilte rund 12 Teile über alle Zonen. Die Zonen 4 und 7–9 hatten damit kein eigenes
Teil, die Zonen 2, 5 und 10 zu wenige. **Entschieden (F6, Marco, 26.11.):** Keine Teile aus
früheren Zonen wiederverwenden, jede Zone bekommt ein eigenes Set neuer Teile (Tabelle in 4.1).
Damit erfüllt jede Zone den Massstab mit eigenen Teilen (3 klein, 2 gross).

Folgen:
- 100 statt 28 Hindernis-Meshes, entsprechend mehr Upload-Arbeit für die Menschen.
- Das Dreiecks-Budget pro Zone (Abschnitt 5) ändert sich nicht, es zählt platzierte Teile.
- Die Look-Referenz in Notion nennt rund 20 Teile. Die neue Liste muss dort nachgeführt werden
  (Creative/Product).

## 7. Batches (Asset tasks)

Neu geschnitten nach F6 und F13: ein Asset task pro Zone, dazu einer für die Stationen. Die Issues
#142–#146 wurden am 26.11. umgeschrieben, #150–#155 sind neu.

| Batch | Inhalt | Meshes (Seeds) | Warum an dieser Stelle |
|---|---|---|---|
| **1** (#142) | Zone 1 komplett: Tännchen, kleiner Fels, Wegweiser, grosse Tanne, Felsblock | 10 | Vorgabe: Look Review früh (Gate 1). Eine ganze Zone zeigt den Stil für kleine und grosse Teile. Runde 2 klärt nebenbei den Studio-Test des von Lune geschriebenen MeshPart (`InitialSize`). |
| **2** (#143) | Zone 2 komplett | 10 | Danach kann der erste World task (Zonen 1–2) den Workflow testen, auch ohne Stationen (der Zonen-Check verlangt sie nicht). |
| **3** (#144) | Waage, Upgrade-Stand, Ei-Station, Barriere, Fundpunkt-Marker | 4 | Ohne Stationen sind die Zonen nicht spielbar (Ziel G2/G3 des Vertical Slice). Sie kommen nach dem Look Review von Batch 1, damit der Stil feststeht. |
| **4** (#145, #150, #151) | Zonen 3, 4 und 5, dazu die Alphütte in Zone 3 | 31 | Schliesst den Vertical Slice (Zonen 1–5) ab. Ein Issue pro Zone, damit eine Runde des asset-builders klein bleibt. |
| **5** (#146, #152–#155) | Zonen 6–10, dazu Liftmast (6), Gipfelkreuz und Welten-Tor (10) | 53 | Gehört zum Launch (#104, #105), nicht zum Vertical Slice, darum zuletzt. |
| **6** (kein Issue, BLOCKED) | Schneehügel, Schneewechte, Eisrand, Gletscherspalte | 9 | **BLOCKED** bis F1 entschieden ist. Bis dahin entsteht der Boden aus Blöcken des world-builders. |

## 8. World tasks und benötigte Batches

| World task | Zonen | Braucht | Meilenstein |
|---|---|---|---|
| WT-1 | 1–2 (Schneegrenze, Tannenwald) | Batch 1, 2 (Workflow-Test), danach 3 für die Spielbarkeit | Vertical Slice (#29) |
| WT-2 | 3–5 (Alphütte, Bergsee, Felsgrat) | Batch 3, 4 | Vertical Slice (#29) |
| WT-3 | 6–10 (Skipiste bis Gipfel) | Batch 3, 5 | Launch (#104, #105) |
| später | Hügel, Wechten, Eisrand, Spalten nachrüsten | Batch 6 | nach F1 |

Jeder World task trägt die Grenzen aus Abschnitt 5 (Deko pro Zone) und aus 6.2 (15–25 Hindernisse,
davon etwa die Hälfte umrollbar, 2–3 Tiefschnee-Felder, 8–12 Fundpunkte) als Limits für den
Zonen-Check ein.

## 9. Offene Fragen an die Owner

| # | Frage | Warum es zählt |
|---|---|---|
| F1 | Boden aus Roblox-Terrain oder aus Mesh-Teilen? (Test auf Jans Handy) | Batch 6 ist blockiert. Mesh-Boden braucht eine Ausnahme im Kit-Check (Blocker 3) und frisst Budget (Abschnitt 5). |
| F2 | Abnahme der Look-Referenz durch Yowaldy | Batch 1 baut nach ihr. Sie ist bisher ein Entwurf. |
| F3 | Lighting, Atmosphere und Sky von Welt 1: eigenes Issue anlegen? | Gehört nicht zum asset-builder (Entscheid 24.11.). |
| F4 | Wo in der Zone wird ein kleines Hindernis umrollbar? (Vorschlag f = 0.7, also ab 70 % des Zonenmaximums) | Legt alle Werte für `KnockOverSize` fest. Spielgefühl. |
| F5 | Ist ein kleines Hindernis in Zone 1 mit höchstens 1.33 Studs (kniehoch) gewollt? | Folgt aus 7.3 und 7.4. Ein grösseres Hindernis wäre in Zone 1 nie umrollbar. **Entschieden 26.11.**, **überholt durch F17 (14.12.)** |
| F6 | Welche zusätzlichen kleinen Teile bekommen die Zonen 4, 7, 8 und 9 (und 2, 5, 10)? | Ohne sie wirken diese Zonen kopiert (Abschnitt 6). **Entschieden 26.11.** |
| F7 | Pistenstange und Liftmast: Deko ohne Kollision oder Hindernis? Steht Deko im Laufweg? | Die Look-Referenz sagt «nie im Laufweg», auf einer Skipiste stehen Stangen aber mitten im Weg. **Entschieden 26.11.** |
| F8 | Grosse Hindernisse mindestens 2 × Balldurchmesser hoch? | «Deutlich höher» (Look-Referenz) braucht eine Zahl für das Asset-Issue. **Entschieden 26.11.**, **überholt durch F17 (14.12.)** |
| F9 | Konzept 11 erlaubt für den Baukasten Creator-Store-Modelle (nach Model-Audit). Bauen wir alles selbst? | Dieser Plan nimmt an: alles selbst gebaut. |
| F10 | Höchstens 6 Deko-Teile in den Zonen 1, 3 und 5 (Budget)? | Sonst über 40'000 Dreiecke. |
| F11 | Wie viele Seeds pro Teil? (Vorschlag: klein 3 bzw. 2, gross 2, Deko und Stationen 1) | Bestimmt den Upload-Aufwand: 36 Meshes ohne Batch 6, 45 mit. |
| F12 | `TagKinds`/`PositiveAttributes` (ADR 0009) vor Batch 1 in `WorldRules.luau` eintragen? | Sonst prüft der Kit-Check die Tags nicht (Blocker 2). Ändert den Entscheid «leer bis ein World task fragt». **Entschieden 26.11.** |
| F13 | Teileliste pro Zone (Abschnitt 4.1) freigeben? Dazu: grosse Teile `ScaleMax = 1.3`, Übergang grosser Teile in die nächste Zone (höchstens 2×), Stationen bleiben in allen Zonen gleich, 2 Seeds pro Hindernis. | Folgt aus F6. Ohne Liste können die Asset tasks #142–#146 nicht angepasst werden, Runde 2 von Batch 1 stoppt. **Entschieden 26.11.** |

## 10. Entscheide (24.11.2026)

| # | Entscheid | Von | Umsetzung |
|---|---|---|---|
| F2 | **Gate 1:** Die Galerie von Batch 1 gilt als Abnahme der Look-Referenz. Die Batches 2–5 starten erst danach. | Yowaldy | AC in #142 |
| F3 | Lighting, Atmosphere und Sky bekommen ein eigenes Issue, nicht den asset-builder. | Yowaldy | #141 |
| F4 | `KnockOverShare = 0.7` gilt provisorisch und ist als **PLAYTEST TUNING** markiert. Endgültig wird der Wert erst nach einem Playtest. | Development Manager (technisch, Auftrag Yowaldy) | `src/shared/Config/WorldRules.luau`, Test in `tests/shared/WorldRules.spec.luau` (0.4 < Wert ≤ 1) |
| F9 | Alles wird selbst gebaut. Teile aus dem Creator Store kommen nur nach einem Model Audit dazu (Look-Referenz, CLAUDE.md Abschnitt 10). | Development Manager | Abschnitt `Fix` in jedem Asset task |
| F10 | In den Zonen 1 und 5 höchstens 6 Deko-Teile, in Zone 3 höchstens 5 neben der Alphütte. Mesh-Boden zählt mit. **Zone 1 (16.12., #243):** Platzboden plus 6 Deko-Teile, also 7 statt «höchstens 6, Boden eingeschlossen». Frage: Gilt F10 für Zone 1 mit den echten Meshes weiter? Grund: Die Regel stammt aus Budget-Schätzungen; mit den echten Meshes hat Zone 1 18'152 Dreiecke (Abschnitt 5), dazu der Boden mit 1'200 und die sechs Kopien mit 2'288, zusammen rund 21'640 von 40'000. Verworfen: ein Deko-Teil weglassen (der Owner wünscht die sechs); den Boden getrennt zählen, ohne F10 zu ändern (unklare Regel). | Development Manager | Limits im World task, Hinweis in #145; Zone 1: #243, #193 |
| F11 | Seeds: kleine Hindernisse 3 (Tännchen, Fels, Latschen) bzw. 2 (übrige), grosse 2, Deko und Stationen 1. Das ergibt 36 Meshes ohne Batch 6. **Überholt durch F13:** 2 Seeds pro Hindernis, 108 Meshes ohne Batch 6. | Development Manager | Asset tasks #142–#146 |
| F5 | Kleine Hindernisse in Zone 1 sind kniehoch (höchstens 1.33 Studs, bei f = 0.7 0.93 Studs) und wachsen Zone für Zone. **Überholt durch F17:** gilt für keine Zone mehr. | Marco (26.11.) | Abschnitt 3 |
| F6 | Keine Teile aus früheren Zonen wiederverwenden: jede Zone bekommt ein eigenes Set neuer Teile. | Marco (26.11.) | Abschnitte 4.1, 6, 7 |
| F7 | Deko darf im Laufweg stehen. Pistenstange = kleines umrollbares Hindernis (Zone 6), Liftmast = Deko am Rand mit Kollision ohne Grössenverlust. | Marco (26.11.) | Abschnitte 4.1, 4.2 |
| F8 | Grosse Hindernisse sind `1.5 × D(z)` hoch (6 Studs in Zone 1, 18.69 in Zone 10). **Überholt durch F17:** gilt für keine Zone mehr. | Marco (26.11.) | Abschnitt 3 |
| F12 | Ein `chore` trägt vor Runde 2 von Batch 1 die ADR-0009-Tags in `TagKinds`/`PositiveAttributes` ein, ohne Limits. | Marco (26.11.) | #149 |
| F13 | Teileliste pro Zone (4.1) freigegeben, dazu: grosse Teile `ScaleMax = 1.3`, Übergang grosser Teile höchstens 2× in die nächste Zone, Stationen in allen Zonen gleich, 2 Seeds pro Hindernis. | Marco (26.11.) | Asset tasks #142–#146, #150–#155 |
| F14 | **Look review: FAIL** (Gate 1, Runde 1 von 3) für #142 / PR #160. Grössen relativ zur Figur: Tannen 0.8–2 C, Wegweiser 0.8 C (Pfosten 0–0.5 C, Schilder 0.5–0.8 C, eine Schildgrösse), Steine 0.4–1.5 C. Tännchen, kleiner Fels und Wegweiser werden **feste** Hindernisse. Neu umrollbar: kleine Steine (≤ 0.2 C), Tannenzapfen (≤ 0.1 C), Eis aus dem Boden, das zerbricht, wenn eine Figur hindurchläuft. `KnockOverSize` = echte Grösse des Teils (Steine 0.93, Zapfen 0.5). **Ändert F5 und F8 für Zone 1.** Frage: Wie gross sind die Zone-1-Teile und welche sind umrollbar? Grund: Look Review der Galerie. Verworfen: F5/F8-Grössen (kniehoch, 1.5 × D); einheitlich `KnockOverSize = 0.93` für alle umrollbaren Teile. | Marco (02.12.) | Abschnitt 4.1a, #142 |
| F15 | Das Eis kommt aus #142 heraus in ein eigenes Issue, bis sein Verhalten gegenüber dem Ball festgelegt ist. Höhe 0.93 (wie die Steine). Verworfen: Eis wie kleine Steine in #142; Ball und Figur zerbrechen es beide. | Marco (02.12.) | #162 |
| D1 | Abbildung von F14 auf Vorlagen: Figur `C = 5` Studs; feste Teile mit Spanne bekommen `ScaleMin = 1`/`ScaleMax = 1.3` (F13), kleinstes Teil bei Skalierung 1, grösstes bei 1.3 an der Obergrenze; Wegweiser ohne Skalierung (Masse fest vorgegeben); feste Teile ohne `KnockOverSize` heissen `<Teil>_<v>`, umrollbare `<Teil>_Z01_<v>`; Budgets 400/1'200 wie bisher, Kiesel und Zapfen 200 (winzig, schont das Zonenbudget aus Abschnitt 5). Grund: hält die Owner-Spannen ein und braucht keine neue Regel im Kit-Format. Verworfen: Tännchen und kleiner Fels ohne Skalierung (weniger Abwechslung); 1'200 für alle festen Teile (Zone 1 läge über 40'000). | Development Manager (02.12.) | Abschnitt 4.1a, #142 |
| F16 | Grössen der Stationen (Breite × Tiefe × Höhe, Studs): Waage 16 × 16 × 10 mit `ScalePlate` 14 × 4 × 14 auf einem niedrigen Boden, Upgrade-Stand 10 × 6 × 10, Ei-Station 10 × 10 × 12, Barriere 150 × 2 × 20. Die Waage bekommt zusätzlich ein hohes Erkennungszeichen (Mast oder Bogen, etwa 20 Studs = 4 C), damit man sie vom Zonenanfang (300 Studs) ohne Beschriftung sieht. Frage: Wie gross sind die Stationen? Grund: Lesbarkeit vom Zonenanfang, die Waage als wichtigste Station ohne Beschriftung. Verworfen: nur die vorgeschlagenen Grössen, Erkennung allein über die Beschriftung. **Geändert am 12.12. durch Look review: FAIL (Gate 1, Runde 1 von 3) für #144 / PR #168**, Grund: Die Stationen sehen zu langweilig und zu standardmässig aus. Neue Grössen (Figur `C = 5`): **Waage** als Küchenwaage auf kurzen Füssen (nur Optik, Trittkante höchstens 0.5 Studs), Grundfläche 16 × 16 und `ScalePlate` 14 × 4 × 14 bleiben; an den 4 Ecken Zuckerstangen von etwa 10 Studs (2 C). **Es gibt kein Erkennungszeichen von 20 Studs mehr** (Entscheid 09.12.): Die Waage ist inklusive Zuckerstangen etwa 10 Studs hoch. **Upgrade-Stand** bleibt 10 × 6 × 10. **Ei-Station** neu 4 × 4 × 2.5 (Sockel 1.5 = 0.3 C, Nest 1 = 0.2 C), **ohne Ei im Mesh**: Das Ei (3.5 Studs = 0.7 C) ist die Vorlage aus dem Kit `eggs` (#174, Ei 1 in Zone 1, Ei 2 in Zone 5) und steht auf dem Attachment `EggSeat`; später bis zu 5 Einheiten nebeneinander. **Barriere** bleibt 150 × 2 × 20. Galerie: Vergleichs-Pet 2.25 Studs (statt 2.7 und 3.9). Budget bleibt 3'000 Dreiecke pro Station; passt das Detail nicht, hält der asset-builder an und meldet den Bedarf. Verworfen: Ei im Stations-Mesh nachgebaut (weicht von Jans Modell ab), Platzhalter-Ei im Mesh (neuer Upload nötig), 2 bis 5 Eier in Seltenheitsfarben, Bogen oder Zuckerstangen von 20 Studs. Look im Detail: Kommentar in #144 vom 12.12. | Marco (08.12., 09.12., 12.12.) | #144, PR #168 |
| F17 | Für die Zonen 2–10 werden die Teile wie in Zone 1 an der Spielfigur gemessen (Ansatz von F14), damit Tannen, Steine usw. überall realistisch gross aussehen. Die genauen Grössen pro Teil und welche Teile umrollbar sind, legen die Owner beim Look Review der jeweiligen Zone fest. **F5 und F8 gelten damit für keine Zone mehr.** Frage: Welche Grössenregel gilt für die Zonen 2–10 (F14 galt nur für Zone 1)? Grund: Die Teile sollen in jeder Zone realistisch gross aussehen. Verworfen: F5 und F8 für die Zonen 2–10 behalten (kleine Teile `K(z)` hoch, grosse `1.5 × D(z)`). | Marco für die Owner (14.12.) | Abschnitte 3, 4.1; Asset tasks #143, #145, #146, #150–#155 |
| D2 | Startwerte für Runde 1 einer Zone, bis ihr Look Review entscheidet: Der Development Manager trägt im Asset task pro Teil eine Startgrösse relativ zur Figur (`C = 5` Studs) und eine Start-Rolle (fest oder umrollbar) als **Vorschlag** ein. Für umrollbare Teile gilt wie in F14 `KnockOverSize` = echte Höhe des Teils. Abbildung auf Vorlagen wie D1 (feste Teile `<Teil>_<v>`, umrollbare `<Teil>_Z<NN>_<v>`, feste Teile mit Spanne `ScaleMin = 1`/`ScaleMax = 1.3`). Die Mindesthöhe `H(z+1)` für den Übergang grosser Teile (F13) entfällt, weil es `H(z)` nicht mehr gibt; «höchstens zweimal in der Folgezone» bleibt. Frage: Was baut der asset-builder in Runde 1, wenn die Grössen erst das Look Review festlegt? Grund: Das Look Review braucht eine Galerie; ohne Startwerte gäbe es keine. Verworfen: `K(z)`/`H(z)` als Startwerte (widerspricht F17); Runde 1 erst nach einer Grössenliste der Owner starten (das Look Review ist der vereinbarte Ort dafür). | Development Manager (14.12.) | Asset tasks #143, #145, #146, #150–#155 |
| F18 | Look-Feedback zu Zone 1 nach dem Merge von PR #185: (1) Waage, Upgrade-Stand und Ei-Station stehen zu nah an der Barriere. Sie kommen in die Mitte der Zone und stehen im Kreis wie auf einem Dorfplatz; die Barriere bleibt am Ende. (2) Mehr Bäume und Steine: Hindernisse bis zum Limit von 25 (Anteil umrollbar weiter 40–60 %), alles darüber als Deko am Rand und um den Platz. (3) Der Wegweiser wird um 90° gedreht und schaut zum Weg. **Ändert «Am Ende Waage» aus Konzept 6.2**, auch als Muster für die Zonen 2–10. Dazu am 15.12. bestätigt: Der Wegweiser steht mit Drehung 0 (Tafel schaut zum Start); die Deko nutzt die vorhandenen Tannen und Felsen als Varianten, ohne neue Meshes. Ob die Deko-Tannen Lichterketten (#170) bekommen, entscheidet der Owner, wenn die Deko im Spiel zu sehen ist. Frage: Was muss sich an der gebauten Zone 1 ändern? Grund: Sicht auf die fertige Zone im Spiel. Verworfen: Stationen am Ende vor der Barriere (Stand #184). | Marco (15.12.) | Abschnitte 4.3, 5; #192 (Platz, Hindernisse, Wegweiser), #193 (Deko-Vorlagen) |
| D3 | Dorfplatz in Zone 1: Mitte (−1300, 0). Die drei Stationen stehen auf einem Kreis von etwa 28 Studs, jede mit der Front zur Mitte: `Scale_1` (−1300, −28) Drehung 0, `UpgradeStand_1` (−1324, 14) Drehung 120, `EggStation_1` (−1276, 14) Drehung 240. Im Umkreis von 50 Studs (zuerst 40; Owner, 16.12., #193/#211) steht sonst nichts. Zwei Wege, je 30 Studs breit und ohne feste Hindernisse: vom Start zum Platz und vom Platz zur Barriere. 14 feste und 11 umrollbare Hindernisse (Anteil 0.44). `DeepSnow2` rückt auf z −70, damit es ausserhalb des Platzes liegt. Frage: Wo genau stehen Platz, Stationen und Wege? Grund: Die Waage steht in der Achse des Wegs; wer vom Start geradeaus läuft, schiebt den Ball darauf, und nichts Festes verdeckt sie vom Start aus. Verworfen: Waage in der Mitte des Kreises (versperrt den Platz und verdeckt die Stationen dahinter); Stationen in einer Reihe quer zur Zone (kein Platz); Platz bei z −75 (nicht die Mitte der Zone). Folge: Die Waage ist etwa 160 statt 247 Studs vom Start entfernt; ein direkt dorthin geschobener Ball hat erst rund ein Viertel seines Wachstums. | Development Manager (15.12.) | #192, `tools/world/world1/Zone01.plan.json` |
| F19 | Look-Feedback zu Zone 1 nach dem Agent-Playtest von PR #194: (1) Die Waage ist vom Start aus zu sehen, der Dorfplatz gefällt viel besser. (2) Alle drei Stationen schauen mit ihrer Öffnung zur Mitte des Kreises, die Waage mit der Gewichtsanzeige (Fehler im Playtest: Waage und Upgrade-Stand zeigten die Rückseite, D4). (3) Neu: Unter dem Platz liegt ein runder Boden, auf dem die drei Stationen stehen. (4) Die Zone wirkt kalt und leer: mehr grosse Tannen als Deko, und die grossen Deko-Tannen bekommen Lichterketten (#170), Entscheid: ja. Boden und Deko kommen nach dem Merge von #194 in einem gemeinsamen World task. Konzept 6.2 und 7.5 und die Look-Referenz sind in Notion auf den Dorfplatz angepasst. Frage: Was fehlt der Zone 1 nach dem Umbau? Grund: Sicht auf die Zone in Studio. Verworfen: Deko-Tannen ohne Lichter. | Marco (15.12.) | #192 (Ausrichtung), #193 (Boden, Deko-Vorlagen), #141 (Licht) |
| D4 | Die Meshes aller Vorlagen von Welt 1 werden im Kit um 180° um Y gedreht. Frage: Warum zeigen Waage und Upgrade-Stand im Spiel ihre Rückseite, obwohl ihre Boxen richtig stehen, und wie wird das ohne neuen Upload behoben? Grund: Die Generatoren bauen mit Vorderseite +Z, der Mesh-Import von Roblox dreht das Mesh um 180° (Vorderseite −Z). `tools/kit/world1/KitSets.luau` dreht jedes `Mesh` um seine Mitte zurück; Boxen und Attachments bleiben. Ein Test in `tests/kit/KitSets.spec.luau` hält die Drehung fest. Verworfen: Stationen im Plan um 180° drehen (dann stehen die Boxen falsch, z. B. die `Dial`-Box der Waage vorne im Weg); Meshes neu exportieren und hochladen (Upload ohne Not, Owner-Wunsch 15.12.); nur die Stationen drehen (alle Sets gehen durch denselben Import, z. B. die `Side`-Box von `RockBlock_1`). Folge: Seit #203 drehen die Kits `eggs` und `finds` ihre Meshes gleich um 180° um Y; ein Test in `tests/kit/` hält das fest. | Development Manager (15.12.) | #192, PR #194 |
| D5 | Layout der Zonen 7–10: das Layout von Zone 1 (D3) um `−300·(n−1)` entlang z verschoben. Platzmitte (−1300, −300·(n−1)); `Scale_1` und `UpgradeStand_1` auf ihren Plätzen aus Zone 1 (keine Ei-Station, die gibt es nur in Zone 1 und 5); am Ende der Zone `Barrier_1` (Zonen 7–9) bzw. `WorldGate_1` (Zone 10) an der Stelle der Barriere; gleiche Wege, Tiefschnee-Felder, Start und Grenzen; 14 feste und 11 umrollbare Hindernisse aus dem Set der Zone. Frage: Wo stehen Stationen, Wege, Start und Tiefschnee in den Zonen 7–10? Grund: Spieler erkennen in jeder Zone denselben Platz (F18 als Muster für die Zonen 2–10), und die geprüften Box-Checks von Zone 1 gelten weiter. Verworfen: Upgrade-Stand auf den Platz der Ei-Station oder in die Achse (neues Layout ohne Test); ein eigenes Layout pro Zone (kein Gewinn für den Launch). | Development Manager (16.12.) | #220–#223 |
| D5a | Der Start der Zonen 2–10 liegt 30 Studs hinter dem +Z-Rand der Zone (`150 − 300·(n−1) − 30`), nicht mehr 10; um den Start bleiben 8 Studs frei. Sonst gilt D5 unverändert. Frage: Warum steht die Kamera beim Ankommen in einer Zone in der Barriere der vorherigen Zone? Grund: Beim Start 10 Studs hinter dem Rand stand die Standardkamera (etwa 12.5 Studs hinter der Figur) in oder hinter der Barriere der Vorzone, 12 Studs hinter dem Start; man sah durch Eisschleier und Schloss (Playtest Zone 9, PR #226, AC5 FAIL). Mit 30 Studs bleibt die Kamera rund 20 Studs davor. Verworfen: Barriere für Spieler ausblenden, die die nächste Zone freigeschaltet haben (Code, Spiel-Look); die Barriere der Nachbarzone nicht als Objekt zählen (sie verdeckt sichtbar die Sicht). | Development Manager (16.12.) | #222, #223, #229 |
| D5b | Zone 2 (Tannenwald) nutzt das Layout D5 / D5a der Zonen 7–10: Platzmitte (−1300, −300), Start 30 Studs hinter dem +Z-Rand (−1300, −180), keine Ei-Station, `Barrier_1` an der Stelle der Barriere (z −448); 14 feste (`FirGroup` 5, `Latschenbusch` 5, `HuntingStand` 4) und 11 umrollbare Hindernisse (`FallenBranch_Z02` 6, `TreeStump_Z02` 5) aus dem Set `zone02`. Frage: Nutzt Zone 2 das Zonen-Layout D5 / D5a der Zonen 7–10? Grund: D5 nennt F18 bereits als Muster für die Zonen 2–10, und die in Zone 1 und 7–10 geprüften Box-Checks gelten weiter. Verworfen: ein eigenes Layout für Zone 2 (kein Gewinn für den Vertical Slice); Teile aus Zone 1 als Übergang (bisher in keiner Zone genutzt). | Development Manager (16.12.) | #253 |
| D5c | Zone 3 (Alphütte) nutzt das Layout D5 / D5a / D5b: Platzmitte (−1300, −600), Start 30 Studs hinter dem +Z-Rand (−1300, −480), keine Ei-Station, `Barrier_1` an der Stelle der Barriere (z −748); 14 feste (`HayBarn` 4, `LargeWoodStack` 5, `FencePiece` 5) und 11 umrollbare Hindernisse (`HayBale_Z03` 6, `WoodPile_Z03` 5) aus dem Set `zone03`; die Deko des Sets `AlpineHut_1` einmal, neben den Wegen; `bounds.open` `["north", "south"]`; die Zonen 3–6 gehen in Zonen-Reihenfolge (2 → 3 → 4 → 5 → 6) nach `main`. Frage: Nutzt Zone 3 das Zonen-Layout D5 / D5a / D5b, und mit welchen Teilen? Grund: D5 nennt F18 bereits als Muster für die Zonen 2–10, und die in Zone 1, 2 und 7–10 geprüften Box-Checks gelten weiter; die Hütte gibt der Zone ihren Namen (Abschnitt 4.1, 4.2) und ist im Set mit Look review PASS. Verworfen: ein eigenes Layout für Zone 3 (kein Gewinn für den Vertical Slice); Teile aus Zone 2 als Übergang (bisher in keiner Zone genutzt); die Hütte erst in einer späteren Deko-Aufgabe wie bei Zone 1 (#243) (die Zone läse sich in AC10 nicht als «Alphütte»); Norden öffnen, bevor Zone 2 im Branch ist (der Build verweigert es). | Development Manager (18.12.) | #268 |
| D6 | Plan-Feld `bounds.open`: Liste der Seiten ohne unsichtbare Wand (`"north"` +Z, `"south"` −Z, `"east"` +X, `"west"` −X); ohne das Feld baut der Builder alle vier Wände wie bisher (byte-gleich). Die Zonenprüfung lehnt eine unbekannte Seite und eine Zone ohne Wand ab und lässt eine offene Seite nur zu, wo eine Barriere oder ein Welten-Tor (in den Welt-Regeln ein Tag der Art `Group`) mit kollidierenden Teilen über die volle Breite der Kante und höchstens 4 Studs von ihr entfernt steht, in dieser oder der Nachbarzone desselben Welt-Ordners. Offen in Welt 1: Zone 1 Süd, Zone 7 Süd, Zonen 8 und 9 Nord und Süd, Zone 10 Nord. Frage: Wie kommt ein Spieler von einer Zone in die nächste, wenn der Builder jede Zone auf allen vier Seiten ummauert? Grund: Die Barriere blockiert pro Spieler, solange sie zu ist (20 hoch, volle Breite); die Wände an dieser Kante blockieren nur eine offene Barriere. Ein Plan-Feld hält den Builder allgemein für jedes Spiel. Verworfen: Der Builder lässt Nord- und Südwand jeder Zone weg (öffnet Zone 7 zur fehlenden Zone 6); die Wände in die offene Kollisionsgruppe der Barriere legen (Laufzeit-Code für ein Bauproblem); eine breite Zonendatei pro Welt (bricht «eine Zone = eine Datei»). | Development Manager (16.12.) | #252, `tools/world/README.md` |
| D7 | Optionaler Faktor pro Vorlage beim Bau des Kits: eine Datei `factor.json` im Set-Ordner (`{ "<Vorlage>": { "factor": <Zahl>, "source": "<Entscheid>" } }`). `KitSets.luau` skaliert damit beim Bau Mesh-Grösse und -Mitte, jede Box (Grösse, Position), jedes Attachment und die grössenabhängigen Attribute der Box (die `PositiveAttributes` der Welt-Regeln zu ihren Tags, z. B. `KnockOverSize`) um den Ursprung der Vorlage (Fuss bleibt am Boden), gerundet auf 4 Stellen. Ohne Datei oder ohne Eintrag bleibt alles byte-gleich (geprüft: die bestehenden Sets bauen mit und ohne den neuen Code dieselbe Datei wie `main`). Ein Eintrag für eine Vorlage, die nicht im eigenen Set steht, ein Faktor ≤ 0 oder ein unbekanntes Feld lassen `buildkit` scheitern. Frage: Wie bekommt ein schon hochgeladenes Mesh eine neue Grösse, ohne neuen Upload? Grund: `parts.json` schreibt der Generator, ein Feld dort ginge beim nächsten Generator-Lauf verloren, und der Generator darf nach Look review PASS nicht geändert werden; eine eigene Datei pro Set hält den Wert im Set wie die Upload-Liste. Verworfen: Feld in `parts.json` (wird überschrieben); Faktor im Generator (ändert Generator nach PASS, neue `.glb`); Liste in `KitSets.luau` (der Bau-Code kennt keine Teile); `ScaleMin`/`ScaleMax` (der world-builder skaliert keine Attribute, `KnockOverSize` stimmte dann nicht). Erste Anwendung (Owner Marco, 16.12.: Schilf umrollbar ab Ballgrösse 5.0, Felszacke ab 5.5; Korrektur des Development Managers zu AC3 von #265, 18.12.): Das Spiel wirft ein Hindernis um, wenn der sichtbare Balldurchmesser mindestens `KnockOverSizeRatio` (3) × `KnockOverSize` ist, und `KnockOverSize` = echte Höhe (F14, D2). Darum Höhe = `KnockOverSize` = 5.0/3 = 1.6667 für `ReedTuft_Z04_1/2` (Faktor 0.83335, vorher 2.0) und 5.5/3 = 1.8333 für `RockSpike_Z05_1/2` (Faktor 0.73332, vorher 2.5), in `zone04/factor.json` und `zone05/factor.json`. Verworfen: Höhe = `KnockOverSize` = 5.0/5.5 (Wortlaut von AC3; umrollbar erst ab Ball 15/16.5, in Zone 4 und 5 nie). | asset-builder (18.12.), Entscheid: Development Manager (18.12.) | #265, `tools/kit/README.md` |

Noch offen:
- ~~Konzept 6.2 in Notion («Am Ende Waage») muss F18 übernehmen (Creative/Product).~~ Erledigt: Konzept 6.2 und 7.5 und die Look-Referenz sind angepasst (Marco, 15.12.).
- F1 (Terrain) bleibt beim Test auf Jans Handy, Batch 6 ist BLOCKED.
- Die Look-Referenz in Notion muss die Teileliste aus 4.1 und F7 (Deko im Laufweg) übernehmen (Creative/Product).
- ~~Vor Runde 2 von Batch 1 muss der F12-chore #149 gemergt sein, sonst stoppt Runde 2.~~ Erledigt: #149 mit PR #157 gemergt (29.11.).
- Offene Grössen (Alphütte, Liftmast, Gipfelkreuz, Welten-Tor) stehen als OPEN in den Asset tasks. Stationen: F16.
- Folgen von F17, noch nicht umgesetzt:
  - Die Asset tasks #143, #145, #146 und #150–#155 nennen noch `K(z)` und `H(z)`. Ihr Abschnitt `Parts` wird vor dem Start der jeweiligen Zone nach D2 neu geschrieben; bis dahin ist Runde 1 dieser Zone `Not ready`.
  - `WorldRules.KnockOverShare` (F4) bestimmt keine Kit-Grösse mehr. Ob der Wert bleibt, entscheidet ein eigenes Issue; dieser Plan ändert keinen Code.
  - Das Dreiecks-Budget (Abschnitt 5) zählt platzierte Teile und ändert sich nicht. Die Aufteilung «13 klein, 12 gross» ist nur noch eine Annahme für den Maximalfall.
  - Die Look-Referenz in Notion nennt für die Zonen 2–10 noch keine Grössen relativ zur Figur (Creative/Product, nach dem Look Review jeder Zone).

## 11. Protokoll: ungeplante Eingriffe von Menschen

| Wann | Wer | Eingriff | Folge |
|---|---|---|---|
| 24.11.2026 | Marco | Commit `bce7ae9` auf PR #138, während der Development Manager den asset-builder auf denselben Branch brachte: `TagKinds` und `PositiveAttributes` werden leer. | Regel 4 des asset-builders und die Vorlage «Asset task» angepasst (Tag-Art kommt aus dem Issue). Der Kit-Check prüft die Tags erst, wenn sie eingetragen sind (Blocker 2, F12). |
| 24.11.2026 | Yowaldy | Meldung: `uv` installiert und `NC_AGENT_APP_PASSWORD` gesetzt. | In der Umgebung des Development Managers ist beides nicht sichtbar: kein `uvx` im PATH, Variable leer (auch in einer Login-Shell). Vermutlich auf einem anderen Rechner oder nach dem Start dieser Session gesetzt. Batch 1 startet nicht. |

## 12. Baukasten pro Zone: Entscheide des Development Managers (14.12.2026, #182)

Seit #182 hat jedes Set des Baukastens einen eigenen Ordner unter `tools/kit/world1/` (`zone01`,
später `zone02` …, `stations`) mit eigenem Generator, eigener `parts.json` und eigener
`upload-list.json`. Gemeinsamer Code liegt in `tools/kit/world1/shared/`. `buildkit` fügt alle
Sets zu `world/kits/world1.rbxmx` zusammen: zuerst die Sets `zone<NN>` nach Zonennummer, dann
alle anderen nach Namen, innerhalb eines Sets in der Reihenfolge der `parts.json`. Eine neue
Zone ist ein neuer Ordner. Layout und Ablauf: `tools/kit/README.md`. Kein Mesh und keine
Asset-ID hat sich dabei geändert.

| # | Frage | Entscheid | Grund | Verworfen | Quelle |
|---|---|---|---|---|---|
| 12.1 | Wie verhindern wir Merge-Konflikte in `world/kits/world1.rbxmx`, wenn zwei Personen gleichzeitig je ein Set bauen? | Die Kit-Datei bleibt in Git. Sie wird nur von `buildkit` geschrieben und nie von Hand bearbeitet oder gemergt. Nach jedem Merge von `main` in einen Branch wird sie neu geschrieben. Bei einem Git-Konflikt in der Datei: eine Seite nehmen, `buildkit` ausführen, das Ergebnis committen. Ein Test in `lune run tests` (`tests/kit/KitSets.spec.luau`) schlägt fehl, wenn die Datei im Repo nicht dem entspricht, was `buildkit` aus den Sets baut, und nennt den Befehl. | Der world-builder und die Vorbedingung «Kit auf `main` gemergt» lesen die Datei aus dem Repository. Der Test hält sie aktuell, ohne dass jemand daran denken muss. | Kit-Datei nicht versionieren und in CI bauen (world-builder und Vorbedingung lesen sie aus dem Repo); Git-Merge-Driver (GitHub führt ihn nicht aus). | #182 |
| 12.2 | Wohin schreibt der world-builder die Fingerabdrücke der Zonen-Dateien, damit zwei Zonen-Aufgaben nicht dieselbe Datei ändern? | Eine Datei pro Zone neben ihrem Plan: `tools/world/<world>/ZoneNN.fingerprint` mit einer Zeile (SHA-256 der Zonen-Datei). Ein Bau schreibt nur die Dateien der gebauten Zonen. Der Schutz «von Hand geändert» gilt wie bisher; eine Zonen-Datei ohne Fingerabdruck-Datei gilt als nicht vom Builder gebaut. | Zwei Zonen-PRs berühren so nie dieselbe Datei. Noch keine Welt hat eine Fingerabdruck-Datei, darum wird nichts migriert. | Eine gemeinsame `fingerprints.json` (zwei Zonen-PRs fügen benachbarte Zeilen ein und kollidieren). | #182 |
| 12.3 | Wer trägt die Limits für den Zonen-Check von Welt 1 ein, und welche? | Einmal für alle Zonen in `WorldRules.Worlds.world1`, jede Zeile mit Quelle als Kommentar. Kein World task ändert `WorldRules.luau` mehr für Limits. Pro Zone: `Obstacle` 15–25; Anteil der `Obstacle`-Objekte mit `KnockOverSize` 0.4–0.6 («etwa die Hälfte umrollbar», die Spanne ist ein Startwert); `DeepSnow` 2–3; `FindPoint` 8–12; `ScaleAnchor`, `ScalePlate` und `UpgradeStand` je genau 1; `EggStation`, `Barrier` und `WorldGate` je höchstens 1 (sie unterscheiden sich pro Zone, der World task sagt, welche Zone sie hat). | Die Zahlen stammen aus Konzept 6.2 (#29, Abschnitt Fix) und Abschnitt 4.3 und gelten für jede Zone. Stehen sie einmal im Repo, ändern parallele World tasks die Datei nicht mehr. | Limits in jedem World task eintragen (Abschnitt 8, letzter Absatz: jeder World task ändert dieselbe Datei). Das Regel-Format um Limits pro Zone erweitern: Die Deko-Limits (F10) unterscheiden sich pro Zone, die Regeln kennen nur Limits pro Welt; sie bleiben ein Review-Punkt des World task. | #182 |

Folgen für die World tasks:
- Der letzte Absatz von Abschnitt 8 («Jeder World task trägt die Grenzen … als Limits für den
  Zonen-Check ein») gilt für die Limits aus 6.2 nicht mehr: Sie stehen bereits in den
  Welt-Regeln. Die Deko-Grenzen aus Abschnitt 5 (F10) prüft der World task weiterhin selbst und
  listet sie im PR.
- Der Zonen-Check zählt pro Objekt. Ein Tiefschnee-Feld ist darum genau ein Boden-Block mit
  `DeepSnow`; ein Feld aus mehreren Blöcken würde mehrfach zählen.
- Die Limits gelten für jede Zone unter `world/world1/`. Eine Zone ohne Waage und
  Upgrade-Stand besteht den Zonen-Check nicht mehr. Der «Workflow-Test ohne Stationen» aus
  Abschnitt 7 (Batch 2) und Abschnitt 8 (WT-1) ist damit nur noch mit Stationen möglich; die
  Stationen sind seit PR #168 im Baukasten.
