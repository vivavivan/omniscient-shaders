# Changelog – Omniscient Shaders

## [Unreleased]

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
| 7 | Noch keine Refraktion unter der Wasseroberfläche, kein Bloom/Lens Flare beim Blick in die Sonne | geplant |
