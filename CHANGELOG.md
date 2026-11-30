# Changelog – Omniscient Shaders

## [Unreleased]

### 2026-11-30 – Schritt 5: Sonne, Bloom, Lichtstrahlen
- **Sonne:** größere Scheibe mit weichem Rand, Randverdunklung (Limb Darkening), Korona; Helligkeit abhängig von der Sonnenhöhe, damit sie bei Sonnenauf-/-untergang orange bleibt statt weiß zu clippen. Neue Option `Sonnengröße`.
- **Bloom** (`composite1`): aus den Mipmaps von colortex0 (LOD-Bias statt Extension), 3×3-Tent pro Stufe gegen Block-Artefakte, energieerhaltend (kein grauer Schleier).
- **Lichtstrahlen (God Rays):** Screen-Space vom Sonnenpunkt aus, mit Dither. Optionen für Stärke/Qualität; Profile: ab MEDIUM.
- Im Spiel geprüft: Morgen (Glow ohne Artefakte), Sonnenaufgang (warmes Licht, rosa-goldener Himmel).

### 2026-11-30 – Schritt 4: Ingame-Review mit Automatisierung
- **Testwerkzeug** `tools/mc.py`: Claude steuert das Spiel selbst (Chat-Befehle, F1/F3, F3+R-Shader-Reload, Fenster-Screenshots). Nur Tastatur, keine Mausklicks (ein verfehlter Klick würde in der Welt angreifen/abbauen). Befehle nur mit layout-sicheren Zeichen (deutsches Layout: `~`/`@` sind Dead Keys).
- **Belichtung:** Mittag war überbelichtet → Sonne 3.0 → 1.4, Himmelslicht gesenkt; Himmel/Wolken unabhängig vom Sonnen-Regler.
- **Fix:** On/Off-Optionen (`SHADOWS`, `CLOUDS`, `STARS`, `WATER_REFLECTIONS`) wurden von OptiFine M6 als „Invalid option“ verworfen, weil sie nur per `#if defined(...)` benutzt wurden. M6 erkennt nur `#ifdef`. Neue Lint-Regel in `tools/check.py`.
- **Wasser neu:** glatte analytische Wellen (keine „Alufolie“ mehr), Fresnel gedeckelt; Wasser schreibt Daten statt zu blenden, `composite` kombiniert Refraktion, Absorption pro Farbkanal (türkis, dunkler mit Tiefe), Streuung, Reflexion (SSR/Himmel) und Unterwasser-Nebel.
- **Fix:** Flussbett war schwarz: Skylight-Höhlenerkennung gilt nur noch außerhalb der Shadow Map.
- **Fix:** Legacy-Alpha-Test verwarf Wasser-Fragmente (`alphaTest.gbuffers_water=off`).
- **Regen:** helle, transparente Tropfen statt dunkler Striche.
- Debug-Ansichten 6–8 (Flussbett, Wassertiefe, Wasserpuffer).
- Hinweis aus dem Test: Spiel lief mit Smooth Lighting AUS (Ursache für „ein Schatten pro Block“) → auf Maximum gestellt.

### 2026-11-30 – Schritt 3: Himmel, Wasser, Fixes nach erstem Ingame-Test
- **Fix Nether-Flackern:** NaN durch `normalize(0)` der Lichtrichtung abgesichert, NaN-Schutz im `final`.
- **Fix Horizontlinie:** Vanilla-Himmel ersetzt durch prozeduralen Himmel (Gradient, Dämmerungsband, Mie-Glühen, Sonnenscheibe, Sterne, 2D-Wolken). Nebel nimmt die Himmelsfarbe am Horizont an.
- **Fix Schattenmuster pro Block (Shadow Acne):** Bias skaliert jetzt mit Filterradius; neue Option `Schatten-Bias`.
- **End:** eigenes Licht/Nebel; Lichtrichtung = Richtung der Shadow Map.
- **Wasser:** Wellen-Normalen, Fresnel, Himmels- und Sonnenspiegelung (mit Schatten), Absorption nach Wassertiefe.
- **Reflexionen:** Screen-Space-Reflections auf Wasser (composite), Profile MEDIUM–ULTRA.
- Tools: `tools/render_previews.py` rendert Shader-Funktionen offline mit dem Apple-Treiber (z. B. Himmel zu 5 Tageszeiten).

### 2026-11-30 – Schritt 1: minimale Pipeline
- Generisches Forward-gbuffers-Programm (Textur × Vertexfarbe × Lightmap, Alpha-Test im Shader, Distanznebel).
- `final` kopiert `colortex0` auf den Bildschirm.
- Eigene Wrapper für Overworld, Nether (`world-1`) und End (`world1`), generiert durch `tools/gen_wrappers.py`.
- Menü: Profil-Auswahl, Distanznebel, Debug-Ansicht (Lightmap / Dimensions-Färbung); Sprachen en_US und de_DE.
- Profile POTATO, LOW, MEDIUM, HIGH, ULTRA angelegt (noch Platzhalter).
- Tests: `tools/check.py` kompiliert und linkt alle Programme × Profile × Dimensionen mit dem echten Apple-Treiber und mit glslang. Status: 0 Fehler.

## Bekannte Probleme
| # | Problem | Status |
|---|---|---|
| 1 | Noch keine eigenen Effekte; das Bild sollte ungefähr wie Vanilla aussehen | gewollt (Schritt 1) |
| 2 | Ob der Shadow-Pass im End läuft, ist ungetestet | offen, kommt mit den Schatten |
| 3 | `blend.shadow` für mehrere Glasschichten ist ungetestet | offen |
| 4 | Ob Lunar mit voller Retina-Auflösung rendert, ist unklar | offen |
| 5 | End: Schatten ändern sich beim Drehen | vermutlich OptiFine `shadowClipFrustrum=true`, Test ausstehend |
| 6 | Wolken haben am Horizont kein Mipmapping → werden dort ausgeblendet | bewusst |
| 7 | Bloom + Lichtstrahlen da; Lens Flare und volumetrisches Licht (Shadow-Raymarch, farbig durch Glas) fehlen noch | geplant |
| 8 | Nur 17–25 FPS bei Sichtweite 32 + Profil High (Auflösung 1728×1084) | offen, Performance-Analyse folgt |
| 9 | `program.shadow.enabled=SHADOWS` wurde nicht geparst (Folge von „Invalid option“) | behoben, Log seit 17:03 fehlerfrei |
