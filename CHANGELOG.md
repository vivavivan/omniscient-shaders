# Changelog – Omniscient Shaders

## [Unreleased]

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
| 4 | Ob Lunar mit voller Retina-Auflösung rendert, ist unklar | offen, beim ersten Ingame-Test prüfen |
