# RESEARCH – Eigenes OptiFine-Shaderpack für Lunar Client 1.8.9 auf Apple Silicon

Stand: 2026-11-30 · Zielsystem: MacBook Pro, Apple M4 Max, macOS 26.x, Lunar Client 1.8.9

**Legende zur Sicherheit der Aussagen**

| Kennzeichen | Bedeutung |
|---|---|
| ✅ **verifiziert** | Auf deinem Rechner gemessen: Lunar-Log, OptiFine-Bytecode oder Apple-Treiber-Test |
| 📄 **dokumentiert** | Offizielle OptiFine-Doku (`sp614x/optifine`, `OptiFineDoc/doc/shaders.txt` + `shaders.properties`) |
| ⚠️ **unsicher** | Erfahrungswissen / Community, nicht selbst nachgeprüft – wird in Phase 3 getestet |

---

## 0. Kurzfazit

- Lunar lädt **OptiFine_1.8.9_HD_U_M6_pre2** (Build 20211101) ✅ – also die letzte OptiFine-Version für 1.8.9, nicht eine alte.
- Kontext: **OpenGL 2.1 Legacy, GLSL 1.20** („2.1 Metal – 90.5“, Apple M4 Max) ✅. `#version 130` und höher **scheitern** – das ist auch der Grund, warum Complementary Reimagined/Unbound, Amethyst und Teile von BSL bei dir nicht laufen (in deinen Logs belegt).
- Lunar 1.8.9 läuft **nativ auf arm64** (Azul Java 17 aarch64, `client-natives-macos-aarch64-v1_8`), **kein Rosetta** ✅.
- M6_pre2 ist erstaunlich vollständig: `deferred`/`deferred1–15`, `composite`/`composite1–15`, 8 Farbbuffer, Custom Uniforms, Profile, Slider, Unterseiten ✅. Es fehlen u. a. `colortex8–15`, `gbuffers_line`, `prepare`, `shadowcomp` (Compute), `dimension.properties`.
- Der Apple-Compiler ist **streng**; die wichtigsten Fallen habe ich mit einem eigenen Testprogramm reproduziert (Abschnitt 1.5).
- **Empfehlung:** hybrider Deferred-Renderer (opake Geometrie deferred, Wasser/Glas forward), Shadow Mapping mit Distortion, 5 Profile. Path Tracing und voxelbasiertes Raytracing sind unter GL 2.1 nicht sinnvoll machbar.

---

## 1. Technische Rahmenbedingungen

### 1.1 Lunar Client, Pfade und OptiFine-Version

| Punkt | Ergebnis | Quelle |
|---|---|---|
| OptiFine-Version | `OptiFine_1.8.9_HD_U_M6_pre2`, Build `20211101-204933` | ✅ Log + `Config.class` in `~/.lunarclient/offline/multiver/OptiFine_v1_8.jar` |
| Java | Azul Zulu 17.0.18, `Mac OS X (aarch64)` | ✅ Log |
| LWJGL | 2.9.4 | ✅ Log |
| Shaderpack-Ordner | `~/.lunarclient/profiles/1.8/shaders/` (dort liegen deine BSL/Sildur/Complementary-Zips) | ✅ |
| Shader-Einstellungen | `~/.lunarclient/profiles/1.8/optionsshaders.txt` (`shaderPack=…`) | ✅ |
| Spiel-Logs | `~/.lunarclient/profiles/1.8/logs/*.log.gz` (archiviert pro Session); laufende Session vermutlich `latest.log` im selben Ordner | ✅ / ⚠️ (latest.log beim ersten Test prüfen) |
| Launcher-Logs | `~/.lunarclient/logs/launcher/` – für Shader irrelevant | ✅ |

**Log-Lärm, den wir ignorieren müssen** ✅: Bei jedem Start meldet `[LC GameUI] Shader compilation failed … version '150' … 'ClipSize'`. Das ist Lunars eigene UI (Ultralight), **nicht** unser Shaderpack. Der Log-Parser in Phase 3 filtert das heraus.

### 1.2 Abweichungen Lunar-OptiFine vs. normales OptiFine

Ich habe Lunars Patches angesehen (`legacy-0.1.0-SNAPSHOT-all-nomappings.jar`, Paket `…legacy.optifine.mixin`, und `optifine-0.1.0-SNAPSHOT-all.jar`):

- `optifine-0.1.0-SNAPSHOT-all.jar` enthält nur Remapping-Tabellen (`optifine_b3_1.8.9.csrg`) und Binär-Patch-Bibliotheken – keine Shader-Logik ✅.
- Die Mixins berühren an Shader-Klassen nur: `Shaders.setEntityColor`, `ShadersTex/MultiTexID`, `Shaders.pushProgram/useProgram/ProgramBasic` (vermutlich zum Rendern von Lunar-Cosmetics/HUD mit dem passenden Programm) ✅.
- Es gibt eine Server-Regel **`DISABLE_SHADERS`** (`disabledShadersServerRule`) ✅ → manche Server können Shader in Lunar abschalten. Zum Testen also Singleplayer verwenden.
- **Die GLSL-Pipeline selbst (Präprozessor, Programme, Uniforms, Buffer) ist unverändert OptiFine M6_pre2** ⚠️ (aus den Mixin-Zielen abgeleitet, nicht durch Dekompilieren bewiesen).
- ⚠️ Lunar-Mods, die mit Shadern kollidieren können: Motion Blur (eigener Post-Effekt), Fullbright (verändert Lightmap/Gamma), Zoom, „Low Fire“, Hit Color (setzt `entityColor`). **Zum Testen ausschalten.**

### 1.3 Was OptiFine M6_pre2 unterstützt (aus dem Bytecode extrahiert)

Ich habe die Konstantenpools von `net/optifine/shaders/**` ausgelesen und mit der aktuellen Doku abgeglichen. Was hier steht, ist **in deiner Version wirklich vorhanden** ✅.

**Programme** (jeweils `.vsh` + `.fsh`, optional `.gsh` – siehe 1.5):

```
shadow, shadow_solid, shadow_cutout
gbuffers_basic, gbuffers_textured, gbuffers_textured_lit
gbuffers_skybasic, gbuffers_skytextured, gbuffers_clouds
gbuffers_terrain, gbuffers_terrain_solid, gbuffers_terrain_cutout, gbuffers_terrain_cutout_mip
gbuffers_damagedblock, gbuffers_block, gbuffers_beaconbeam, gbuffers_item
gbuffers_entities, gbuffers_entities_glowing, gbuffers_armor_glint, gbuffers_spidereyes
gbuffers_hand, gbuffers_hand_water, gbuffers_weather, gbuffers_water
deferred_pre, deferred, deferred1 … deferred15        (16 Stück, bipush 16 im Bytecode)
composite_pre, composite, composite1 … composite15    (16 Stück)
final
```
Ordner `world-1/` (Nether) und `world1/` (End) für Dimensions-Overrides werden erkannt (Log: `[Shaders] Worlds: -1, 1`).

**Nicht vorhanden in M6_pre2** (gibt es nur in neueren Versionen) ✅: `gbuffers_line`, `gbuffers_lightning`, `prepare`, `shadowcomp`/Compute-Shader, `composite_a…z`, `dimension.properties`, `size.buffer.*`, `particles.ordering`, `shadowTerrain/shadowEntities/shadowBlockEntities`.

**Buffer / Sampler:**

| Sampler | Alias | Bemerkung |
|---|---|---|
| `colortex0…7` | `gcolor, gdepth, gnormal, composite, gaux1…4` | **max. 8**, `colortex8–15` fehlen ✅ |
| `depthtex0/1/2` | `gdepthtex` | 0 = alles, 1 = ohne Transluzente, 2 = ohne Hand |
| `shadowtex0/1` | `shadow`, `watershadow` | 1 = ohne Transluzente |
| `shadowcolor0/1` | `shadowcolor` | farbige Schatten |
| `noisetex` | – | eigene Noise-Textur per `texture.noise=` |
| `texture, lightmap, normals, specular` | – | `normals`/`specular` = PBR-Ressourcenpaket |

- Formate per `const int colortexNFormat = RGBA16F;` – verfügbar u. a. `RGBA8, RGBA16, RGBA16F, RGBA32F, R11F_G11F_B10F, RGB10_A2, RG16F, R32F, RGB9_E5` ✅.
- `colortexNClear`, `colortexNClearColor`, `colortexNMipmapEnabled` (für Bloom/Auto-Exposure über Mip-Level) ✅.
- `shadowHardwareFiltering[0/1]`, `shadowtex*Nearest`, `shadowcolor*Mipmap` ✅.
- ⚠️ Default-Format ist RGBA8, `gdepth` hat in alten Versionen RGBA32F – **wir setzen alle Formate explizit**.

**Vertex-Attribute** ✅: `mc_Entity` (Block-ID/Metadata), `mc_midTexCoord`, `at_tangent`.

**Uniforms** ✅ (Auswahl der wichtigen):
`gbufferModelView(Inverse)`, `gbufferProjection(Inverse)`, `gbufferPreviousModelView/Projection`, `shadowModelView(Inverse)`, `shadowProjection(Inverse)`, `cameraPosition`, `previousCameraPosition`, `sunPosition`, `moonPosition`, `shadowLightPosition`, `upPosition`, `sunAngle`, `shadowAngle`, `worldTime`, `worldDay`, `moonPhase`, `frameTimeCounter`, `frameTime`, `frameCounter`, `rainStrength`, `wetness`, `eyeBrightness(Smooth)`, `eyeAltitude`, `isEyeInWater`, `nightVision`, `blindness`, `screenBrightness`, `skyColor`, `fogColor`, `fogMode`, `fogDensity`, `near`, `far`, `viewWidth`, `viewHeight`, `aspectRatio`, `centerDepthSmooth`, `heldItemId(2)`, `heldBlockLightValue(2)`, `entityId`, `blockEntityId`, `entityColor`, `terrainTextureSize`, `atlasSize`, `hideGUI`.

**Fehlende Uniforms** (laut Doku neuer) ✅: `alphaTestRef`, `renderStage`, `fogStart/fogEnd`, `cameraPositionInt/Fract`, `eyePosition`, `chunkOffset`, `modelViewMatrix` & Co. (Core-Profile-Varianten), `playerMood`, `bossBattle`, `darknessFactor`, `lightningBoltPosition`, `biome_category`, `biome_precipitation`.
→ Konsequenz: Alpha-Test selbst im Shader machen (fester Cutoff 0.1), Kamera-Präzision über `cameraPosition` + `fract()` selbst lösen.

**Custom Uniforms / Variablen** ✅: `uniform.<typ>.<name>=<expr>` und `variable.…` in shaders.properties. Funktionen u. a. `smooth()`, `if()`, `clamp`, `mix`-artige Ausdrücke, `sin/cos/pow/exp/frac/fmod/random/between`; Biome-Parameter `biome`, `temperature`, `rainfall`; Entity-Flags `is_sneaking`, `is_hurt`, `is_in_water` u. a.
Damit können z. B. `framemod8` (für TAA-Jitter) oder biomabhängiger Nebel ohne neue Uniforms gebaut werden.

**shaders.properties-Schlüssel** ✅: `profile.*`, `screen`, `screen.<NAME>`, `screen.<NAME>.columns`, `sliders`, `program.<name>.enabled=<expr>`, `blend.<prog>[.<buffer>]`, `alphaTest.<prog>`, `scale.<prog>` (Render-Scale pro Pass), `flip.<prog>.<buffer>`, `texture.<stage>.<buffer>`, `texture.noise`, `uniform.*`, `variable.*`, `clouds`, `moon`, `sun`, `vignette`, `oldLighting`, `oldHandLight`, `dynamicHandLight`, `underwaterOverlay`, `separateAo`, `shadowTranslucent`, `frustum.culling`, `rain.depth`, `beacon.beam.depth`, `backFace.*`, `version.1.8.9=<min. OptiFine>`.
Außerdem `block.properties`, `item.properties`, `entity.properties` (Block-Aliase für `mc_Entity`) ✅.

**Automatisch eingefügte Makros** ✅: `MC_VERSION` (=10809), `MC_GL_VERSION`, `MC_GLSL_VERSION`, `MC_OS_MAC`, `MC_GL_VENDOR_OTHER` / `MC_GL_RENDERER_OTHER` (Apple fällt in „OTHER“), `MC_RENDER_QUALITY`, `MC_SHADOW_QUALITY`, `MC_HAND_DEPTH`, `MC_NORMAL_MAP`, `MC_SPECULAR_MAP`, `MC_OLD_LIGHTING`, `MC_FXAA_LEVEL` **sowie für jede GL-Extension ein `MC_GL_<EXTENSION>`** (z. B. `MC_GL_ARB_shader_texture_lod`). Damit können wir sauber per `#ifdef` prüfen.

**Debug-Hilfe** ✅: JVM-Argument `-Dshaders.debug.save=true` lässt OptiFine die vorverarbeiteten Shader (mit allen eingefügten Zeilen) in einen `debug/`-Ordner schreiben. Lunar erlaubt eigene JVM-Argumente in den Launcher-Einstellungen ⚠️. Daraus bauen wir in Phase 3 den Stub-Header für glslangValidator 1:1 nach.

### 1.4 OpenGL-Kontext auf macOS

**Deine Annahme stimmt** ✅.

- Minecraft 1.8.9 / LWJGL 2 fordert **kein** Core-Profil an → macOS liefert den **Legacy-Kontext 2.1** (Log: `OpenGL: Apple M4 Max, version 2.1 Metal - 90.5`; OptiFine-Capabilities `2.0 2.1 - - -`).
- `GL_SHADING_LANGUAGE_VERSION = 1.20` (selbst gemessen mit `tools/glprobe/glinfo.c`, Treiber inzwischen 91.7).
- macOS bietet nur Legacy 2.1 **oder** Core 3.2–4.1, nie beides gleichzeitig. Der Core-Kontext ist für 1.8.9 keine Option, weil das Spiel Fixed-Function-GL nutzt.
- → **Alles in `#version 120`.** Fehlende 1.30-Features gibt es teilweise per Extension (s. u.).

### 1.5 Native vs. Rosetta

✅ **Nativ.** Log: `OS: Mac OS X (aarch64)`, Azul Zulu `…macosx_aarch64`, Natives `client-natives-macos-aarch64-v1_8.zip`.
Für Shader macht das keinen Unterschied, denn Treiber und GPU sind dieselben. Die CPU-Seite profitiert aber: Chunk-Updates und das Rendern des Shadow-Pass (die Geometrie wird für die Shadow Map ein zweites Mal gezeichnet) sind in 1.8.9 stark CPU-lastig.

### 1.6 Apple-OpenGL-Treiber (GL über Metal): Eigenheiten

#### Gemessene Limits ✅ (`tools/glprobe/glinfo.c`, Legacy-Kontext über CGL)

| Limit | Wert | Bedeutung für uns |
|---|---|---|
| `MAX_TEXTURE_IMAGE_UNITS` (frag/vert/combined) | **16** | ⚠️ OptiFine kennt mehr als 16 Sampler → **pro Programm höchstens 16 Sampler deklarieren/benutzen** |
| `MAX_DRAW_BUFFERS` / `COLOR_ATTACHMENTS` | 8 | passt zu colortex0–7 |
| `MAX_VARYING_FLOATS` | 124 (≈ 31 vec4) | großzügig, trotzdem sparsam bleiben |
| `MAX_VERTEX_ATTRIBS` | 16 | |
| `MAX_*_UNIFORM_COMPONENTS` | 4096 | unkritisch |
| `MAX_TEXTURE_SIZE` | 16384 | Shadow Map 4096/8192 möglich |
| `MAX_SAMPLES` | 4 | |

Relevante Extensions ✅: `GL_ARB_shader_texture_lod`, `GL_EXT_gpu_shader4`, `GL_ARB_texture_float`, `GL_ARB_texture_rg`, `GL_EXT_packed_float`, `GL_ARB_shadow`, `GL_EXT_texture_array`, `GL_EXT_framebuffer_blit`, `GL_EXT_geometry_shader4`.
**Nicht vorhanden:** `GL_ARB_gpu_shader5`, `GL_ARB_geometry_shader4` (Apple bietet nur die EXT-Variante, OptiFine fragt aber nach ARB/NV, siehe unten).

#### Compiler-Verhalten: getestet mit dem echten Apple-Compiler ✅

| Konstrukt | Ergebnis | Regel für unser Pack |
|---|---|---|
| `#version 130` / `150` / `400` | ❌ „not supported“ | nur `#version 120` |
| `texture2DLod` im **Fragment**-Shader | ❌ ohne Extension | `#extension GL_ARB_shader_texture_lod : require` → dann ✅ (auch `texture2DGradARB`) |
| `texture2DLod` im Vertex-Shader | ✅ | |
| `#extension` nach Code (auch aus Include) | ❌ „must always be before any non-preprocessor tokens“ | Extensions **ganz oben**, vor jedem Include mit Code (genau daran scheitert BSL bei dir) |
| `int % int`, `int & int`, Shifts | ❌ in 1.20 | `mod()` mit float, oder `GL_EXT_gpu_shader4` (✅ getestet) |
| `uint`, `1u` | ❌ | vermeiden |
| `round()`, `trunc()`, `inverse()` | ❌ (erst 1.30/1.40) | `floor(x+0.5)`; Inverse-Matrizen kommen von OptiFine |
| `vec3 v = 1.0;` (implizite Skalar→Vektor-Zuweisung) | ❌ | immer `vec3(1.0)` |
| `highp`/`mediump` | ❌ reserviert | keine Präzisions-Qualifier |
| `float f = 1;`, `1.0f`, gemischter Ternary | ✅ | trotzdem vermeiden, da glslang/andere Treiber strenger sind |
| Array-Konstruktor `vec2[4](…)`, `vec2[4] name` | ✅ | ok (der Fehler „Array size must appear after variable name“ in deinen Logs kam von einem modernen Iris-Pack, nicht von uns) |
| Dynamischer Index in uniform-/const-Arrays | ✅ kompiliert | Performance später messen |
| Schleifen mit Uniform-Grenze, `while/break` | ✅ kompiliert | ⚠️ Laufzeitverhalten/Performance in Phase 3 messen |
| `gl_FragData[0..7]`, `sampler2DShadow`/`shadow2D` | ✅ | Hardware-PCF verfügbar |
| `dFdx/fwidth`, `transpose()`, `mat3(mat4)` | ✅ | |
| `#if A == 1 // Kommentar` | ✅ | |

#### Weitere bekannte Eigenheiten ⚠️ (Community-Erfahrung, in Phase 3 zu prüfen)

- **Nicht initialisierte Variablen** enthalten unter Metal echten Müll, nicht 0 → alles initialisieren.
- **NaN/Inf** (z. B. `normalize(vec3(0))`, `pow(negativ, x)`, `x/0`) breiten sich über Bloom/TAA als schwarze oder weiße Flecken aus → überall `max(…, 1e-6)` und Schutz-Clamps.
- **Tile-Based Deferred Rendering (TBDR):** Jeder Composite-Pass bedeutet ein komplettes Laden/Speichern des Framebuffers. Viele Vollbild-Passes und breite MRT-Formate (8 × RGBA16F) kosten Bandbreite. → Passes zusammenlegen, schmale Formate (`R11F_G11F_B10F`, RGBA8) und Render-Scale (`scale.compositeN=0.5`) für Bloom/VL/Wolken nutzen.
- **GL→Metal-Übersetzung:** Die Kompilierung beim Laden ist langsam (Sekunden bei vielen Programmen und Profilen). Shader-Reload dauert spürbar, ist aber unkritisch.
- **Shader-Links prüfen:** Varyings müssen in VS und FS exakt gleich deklariert sein (Typ und Name), sonst Link-Fehler.
- **Retina-Auflösung:** Unklar, ob LWJGL 2 in Lunar mit voller Retina-Auflösung (z. B. 3456×2234) rendert. Das hat großen Einfluss auf die Performance → beim ersten Test `viewWidth/viewHeight` per Debug-Overlay ablesen.
- Geometrie-Shader (`.gsh`): OptiFine M6 prüft `GL_ARB_geometry_shader4`/`GL_NV_geometry_shader4`, Apple meldet nur `GL_EXT_geometry_shader4` → **wahrscheinlich nicht nutzbar**, und wir brauchen sie auch nicht.

---

## 2. Effekte – wie sie funktionieren und was unter GLSL 120 auf dem Mac geht

Performance-Angaben sind relative Schätzungen für den M4 Max bei ~1440p-Renderauflösung (⚠️ bis zur Messung). **Machbar** bezieht sich auf GLSL 120 + Apple-Treiber + OptiFine M6_pre2.

| Effekt | Funktionsweise (kurz) | Machbar? | Kosten |
|---|---|---|---|
| **Shadow Mapping** | Szene aus Sonnensicht in `shadowtex0` rendern; im Hauptpass Pixel in Lichtraum transformieren und Tiefe vergleichen | ✅ | mittel: Geometrie wird 2× gerendert (CPU!) |
| – Shadow Distortion | Lichtraum-Koordinaten radial verzerren (`xy / (|xy|·k + (1-k))`), damit nahe Schatten mehr Auflösung bekommen | ✅ | ~0 |
| – Hardware-PCF | `sampler2DShadow` + `shadowHardwareFiltering=true` → bilinearer 2×2-Vergleich gratis | ✅ (getestet: `shadow2D` kompiliert) | gering |
| – PCF (weich) | N Samples (Vogel-Disk, pro Pixel per Noise rotiert) | ✅ | gering bis mittel (8–32 Samples) |
| – PCSS | Blocker-Suche → Penumbra-Breite → variabler PCF-Radius | ✅ | mittel bis hoch |
| – farbige Schatten durch Glas | `shadowtex0` (mit Transluzenten) vs. `shadowtex1` (ohne) + Farbe aus `shadowcolor0` | ✅ | gering |
| **Wasser – Wellen (Vertex)** | Vertices von Wasserblöcken (`mc_Entity`) per Sinus/Noise verschieben | ✅ | ~0 |
| – Normalen | Prozedurale Wellen-Normalen (Noise-Textur, mehrere Oktaven), Parallax optional | ✅ | gering |
| – Fresnel | Schlick-Approximation steuert Reflexion vs. Transmission | ✅ | ~0 |
| – Refraktion | Screen-Space-Offset beim Lesen der Szene hinter dem Wasser (Szenenkopie in Composite) | ✅ | gering |
| – Unterwasser | `isEyeInWater`: Absorption (Beer-Lambert), Nebel, Kaustiken (Noise auf projizierten Schatten), leichte Verzerrung | ✅ | gering bis mittel |
| **Screen Space Reflections** | Raymarch im Tiefenpuffer entlang der Reflexionsrichtung; Fallback auf Himmel | ✅ (Schleifen ok, `texture2DLod` mit Extension) | mittel bis hoch (Schrittzahl) |
| **Raytracing – SSR** | s. o. – der „Raytracing-Look“ in fast allen 1.8.9-Packs | ✅ | mittel |
| **Raytracing – voxelbasiert über Shadow-Pass** | Shadow-Pass schreibt Blockdaten in eine 2D-„Voxeltextur“ (shadowcolor), Composite-Pass traversiert Voxel per DDA | ⚠️ theoretisch; in GLSL 120 ohne Integer-Ops/`texelFetch` (nur via `EXT_gpu_shader4`) und ohne Geometry-Shader extrem umständlich, dazu viele 1.8-Sonderfälle | sehr hoch |
| **Raytracing – Path Tracing** | Mehrere Strahlen/Pixel über Voxel-Struktur + Denoiser (Temporal Accumulation) | ❌ praktisch nicht (Voxelisierung wie oben + Denoiser über 8 Buffer) | extrem |
| **Himmel / Atmosphäre** | Analytisch (Gradienten, Preetham/Hosek-ähnlich) oder Single-Scattering-Raymarch (Rayleigh + Mie) pro Pixel | ✅ beides | analytisch ~0; Raymarch gering (low-res) |
| **Wolken – 2D** | Noise-Ebene in fester Höhe, Schnitt Blickstrahl/Ebene, fbm | ✅ | gering |
| **Wolken – volumetrisch** | Raymarch durch Wolkenschicht, 3D-Noise aus 2D-Noise-Textur, Licht-Marsch Richtung Sonne | ✅ (Schleifen) | hoch → halbe/viertel Auflösung via `scale.` + Upsampling |
| **Volumetrisches Licht / God Rays** | (a) Screen-Space radialer Blur von der Sonne aus; (b) Raymarch in Shadow Map entlang des Blickstrahls (echte Lichtschächte) | ✅ beides | (a) gering, (b) mittel (8–32 Schritte, halbe Auflösung + Dither) |
| **Bloom** | Helle Anteile → Mip-Kette (`colortexNMipmapEnabled`) oder mehrere Downsample-Passes → zurück addieren | ✅ | gering bis mittel |
| **Tonemapping** | HDR→LDR: ACES (Fit), Hable/Uncharted 2, Reinhard, Lottes; Auto-Exposure über kleinstes Mip-Level oder `eyeBrightnessSmooth` | ✅ | ~0 |
| **SSAO** | Tiefen-/Normalen-Samples in Halbkugel, Verdeckung schätzen (oder GTAO-artig) | ✅ | mittel (Samplezahl) |
| **Wehende Pflanzen** | `mc_Entity` → Blattwerk/Gras/Blumen im Vertex-Shader verschieben (oben stärker, über `mc_midTexCoord`) | ✅ | ~0 |
| **Nebel** | Distanz- und Höhennebel, Regen verstärkt, Unterwasser/Lava eigene Farbe; Fade an `far` gegen Chunk-Kanten | ✅ | ~0 |
| **Depth of Field** | Fokus = `centerDepthSmooth`; CoC pro Pixel, Bokeh-Blur (Scatter-as-Gather) | ✅ | mittel bis hoch |
| **Motion Blur** | Reprojektion über `gbufferPreviousModelView/Projection` → Geschwindigkeit → Blur | ✅ (nur Kamerabewegung) | gering; Lunar hat ohnehin einen eigenen |
| **FXAA** | Kantenerkennung über Luminanz, Blur entlang der Kante | ✅ | gering |
| **TAA** | Sub-Pixel-Jitter (Halton) + History-Buffer (`colortexNClear=false`) + Reprojektion + Neighborhood Clamping | ✅ mit Abstrichen: Entities ohne Velocity ziehen Schlieren, Jitter muss über die Projektion in jedem gbuffers-VS laufen | mittel |
| **PBR / Specular-Maps** | `normals` + `specular` aus Ressourcenpaketen (LabPBR-Format), GGX-Specular, Normal-Mapping über `at_tangent`, optional POM | ✅ | mittel (POM hoch) |

---

## 3. Inspiration: wie bekannte Packs es lösen

**Lizenzlage:** Ich übernehme **keinen Code** aus diesen Packs, nur allgemeine Ideen. Die meisten verbieten Weitergabe und Modifikation (Complementary License 1.5/1.6 ✅ gelesen; BSL, Sildur's, SEUS, KUDA haben eigene, restriktive Bedingungen ⚠️). Allgemeine Algorithmen aus Fachliteratur (Schlick-Fresnel, GGX, Vogel-Disk, Interleaved Gradient Noise nach Jimenez, ACES-Fit, Hable-Tonemapping, Halton-Folge, Bayer-Dither, Rayleigh/Mie-Phasenfunktionen) sind allgemeines Wissen. Ich implementiere sie selbst aus der Formel und nenne die Quelle im Code-Kommentar. **Falls ich doch einmal fremden Code unter freier Lizenz übernehme, trage ich ihn in `THIRD_PARTY.md` mit Quelle und Lizenz ein.** Geplant ist das aktuell nicht.

### 3.1 Beobachtungen aus deinen installierten Packs ✅ (Struktur/Header angesehen, kein Code übernommen)

| Pack | GLSL-Version | Läuft auf deinem Mac 1.8.9? | Beobachtung |
|---|---|---|---|
| Sildur's Vibrant 1.56 Extreme | `120` + `GL_EXT_gpu_shader4` | ✅ (lief bei dir) | klassisch: gbuffers + `composite…composite2` + `final`, viele Menü-Unterseiten (`screen=[AA_SCREEN] [BLOOM_SCREEN] …`), viele Slider |
| Sildur's Vibrant 2.01 | `120` | ❌ Log: `texture2DLod` im Fragment ohne Extension | genau die Falle aus 1.6 |
| BSL 10.1.3 | teils `120`, Overworld `130` | ❌ Log: `version '130'`, `#extension` zu spät | Profile `MINIMUM…ULTRA` per Vererbung (`profile.LOW=profile.MINIMUM SHADOW …`) – **gute Idee für uns** |
| Complementary Reimagined/Unbound r5.8.1 | `130` | ❌ | modern, Iris-orientiert |
| Amethyst 2.4 | `130` | ❌ | modern |

### 3.2 Bekannte Packs, vor allem solche mit 1.8.9- und Mac-Fokus ⚠️ (aus Erfahrungswissen, nicht im Detail nachgeprüft)

- **Sildur's Vibrant (1.x) / Sildur's Enhanced Default:** Die Varianten Lite/Medium/High/Extreme werden als **getrennte Packs** ausgeliefert statt als Profile. Volumetrisches Licht als eigene „-VL“-Variante. Gilt als Mac-tauglich, weil konsequent GLSL 120 und viele Fallbacks. Enhanced Default ist sehr leicht (kaum Composite-Passes) und gut für schwache Hardware.
- **Chocapic13 (v6–v9):** Historisch die „Basis“ vieler 1.8-Packs. Bekannt für effiziente Shadow-Distortion, günstige Godrays (Screen-Space), Low/Medium/High/Extreme-Varianten, einfache Wasserwellen. Auf alten Macs verbreitet. Die Lizenz erlaubte nach meinem Kenntnisstand Edits mit Credit, ist aber nicht frei ⚠️.
- **KUDA (v5/v6):** Starke Post-Effekte (DOF, Lens Flare, Godrays, Bloom), eher „filmisch“. Entwicklung eingestellt, Mac-Probleme mit späteren Treibern bekannt ⚠️.
- **SEUS (v10.x/v11, später Renewed/PTGI):** Hochwertige Schatten (PCSS-artig), Atmosphäre und SSR. SEUS PTGI (Path Tracing über Voxelisierung im Shadow-Pass) braucht neuere OptiFine/GL-Features und läuft **nicht** unter 1.8.9 auf dem Mac – bestätigt die Einschätzung aus Abschnitt 2.
- **BSL (v7.x hatte 1.8.9-Support):** Gutes Beispiel für Profile per Vererbung und sauber gruppierte Unterseiten (Lighting/Material/Environment/Camera/Color/AA). Deferred-Beleuchtung, TAA, farbige Schatten, Wolken als 2D-Noise. Ältere Versionen liefen auf Macs, neuere nicht (s. o.).
- **Complementary (v4 „Legacy“):** Ältere Versionen unterstützten 1.8.9 ⚠️; Reimagined r5 nicht (bei dir belegt).
- **Leichte Packs (MakeUp Ultra Fast, Vanilla-Plus-artige):** Zeigen, dass wenige gut gewählte Effekte (weiche Beleuchtung, Nebel, leichte Schatten) viel bringen. MakeUp hat ⚠️ möglicherweise eine freiere Lizenz – nicht geprüft, wird nicht benötigt.

**Was Mac-Kompatibilität ausmacht** (Synthese):
1. Strikt `#version 120`.
2. Extensions zuerst und nur mit `#ifdef MC_GL_…`-Fallback.
3. Keine 1.30-Builtins.
4. ≤ 16 Sampler pro Programm.
5. Alles initialisiert und NaN-sicher.
6. Teure Effekte in reduzierter Auflösung.

---

## 4. Vorschlag: Feature-Plan

### 4.1 Architektur

**Hybrid Deferred** (Empfehlung):
- `gbuffers_*` (opak) schreiben Albedo, Normale, Lightmap und Material-ID.
- `deferred` berechnet Beleuchtung, Schatten und SSAO einmal pro Pixel (OptiFine führt `deferred` nach opaker und **vor** transluzenter Geometrie aus).
- `gbuffers_water`/transluzente Objekte werden **forward** mit derselben Licht-Include-Datei beleuchtet.
- `composite*` übernimmt Reflexionen, VL, Nebel, Wolken und Bloom, `final` Tonemapping und AA.

**Buffer-Belegung** (max. 8 – passt):

| Buffer | Format | Inhalt |
|---|---|---|
| colortex0 | RGBA16F | Szenenfarbe (HDR) |
| colortex1 | RGBA16 | Normale (Oct-Encoding) + Material-ID + Specular |
| colortex2 | RGBA8 | Lightmap (Block/Sky), AO, Flags |
| colortex3 | RGBA16F | Transluzenz-Daten (Wasser-Normale/Maske) |
| colortex4 | R11F_G11F_B10F | Bloom-Kette (Mipmaps) |
| colortex5 | RGBA16F | TAA-History (`Clear=false`) |
| colortex6 | RGBA16F | VL/Wolken in halber Auflösung |
| colortex7 | – | Reserve |

**Ordner:** `shaders/` + `shaders/lib/*.glsl` (Common, Uniforms, Shadow, Sky, Water, Lighting, Noise, Tonemap, Settings) + `shaders/program/*.glsl` (VS/FS-Körper per `#ifdef VSH/FSH`) + dünne `*.vsh/*.fsh`-Wrapper.

Nether/End: zuerst Fallback über die Overworld-Programme mit Dimension-Makros, später eigene `world-1/` bzw. `world1/`.

### 4.2 Features und Profile

| Feature | POTATO | LOW | MEDIUM | HIGH | ULTRA | Status |
|---|---|---|---|---|---|---|
| Lightmap-Beleuchtung, Sonnen/Mond-Licht, Ambient | ✅ | ✅ | ✅ | ✅ | ✅ | **v1** |
| Tonemapping (ACES/Hable/Reinhard wählbar) + Exposure | ✅ | ✅ | ✅ | ✅ | ✅ | **v1** |
| Distanz-/Höhen-/Regennebel | ✅ | ✅ | ✅ | ✅ | ✅ | **v1** |
| Wehende Pflanzen/Blätter | – | ✅ | ✅ | ✅ | ✅ | **v1** |
| Shadow Mapping + Distortion | – | 1024 / 64 Blöcke, Hardware-PCF | 2048 / 128, PCF 8 | 3072 / 192, PCF 16 | 4096 / 256, **PCSS** | **v1** |
| Farbige Schatten durch Glas | – | – | ✅ | ✅ | ✅ | **v1** |
| Analytischer Himmel, Sonne/Mond, Sterne | einfach | ✅ | ✅ | ✅ | ✅ | **v1** |
| Wasser: Wellen, Normalen, Fresnel, Himmelsreflexion | einfach | ✅ | ✅ | ✅ | ✅ | **v1** |
| Wasser: Refraktion, Absorption, Unterwasser-Nebel | – | ✅ | ✅ | ✅ | ✅ | **v1** |
| SSR (Wasser/Glas) | – | – | 16 Schritte | 32 | 48 + Refine | **v1** |
| 2D-Wolken | – | ✅ | ✅ | ✅ | ✅ | **v1** |
| Bloom | – | ✅ | ✅ | ✅ | ✅ | **v1** |
| FXAA | – | ✅ | ✅ | – (TAA) | – (TAA) | **v1** |
| SSAO | – | – | 8 Samples | 12 | 16 | **v1** |
| God Rays: Screen-Space | – | ✅ | ✅ | – | – | **v1** |
| Volumetrisches Licht (Shadow-Raymarch, halbe Auflösung) | – | – | – | 12 Schritte | 24 Schritte | **v2** |
| TAA | – | – | – | ✅ | ✅ | **v2** |
| Kaustiken unter Wasser | – | – | – | ✅ | ✅ | **v2** |
| Volumetrische Wolken (¼/½ Auflösung) | – | – | – | – | ✅ | **v2** |
| LabPBR (Normal/Specular aus Ressourcenpaket) | – | aus | optional | optional | optional | **v2** |
| DOF, Motion Blur | Option, standardmäßig aus | | | | | **v2** |

„v1“ = erste Ausbaustufe in Phase 2. „v2“ = danach, nach deinem Feedback zur Performance.

### 4.3 Bewusst **nicht** enthalten – und warum

- **Path Tracing / voxelbasiertes Raytracing:** In GL 2.1/GLSL 120 fehlen Compute (`shadowcomp`), Image-Load/Store, SSBOs, Integer-Texturen ohne Umweg und nutzbare Geometry-Shader. Das ließe sich nur mit `EXT_gpu_shader4`-Hacks bauen, wäre langsam und fehleranfällig. Unverhältnismäßig.
- **Geometry-Shader-Tricks:** wahrscheinlich nicht aktivierbar (ARB vs. EXT, s. 1.6).
- **Parallax Occlusion Mapping:** teuer und nur mit PBR-Paketen sinnvoll → später optional.
- **Lens Flares, Chromatic Aberration, Film Grain:** Geschmackssache, kann man später ergänzen.

### 4.4 Test-Infrastruktur (Vorschau Phase 3)

- `tools/glprobe/glinfo.c` existiert schon. Daraus wird ein **Compile+Link-Tester**: Er sammelt alle Programme × Profile, baut den Quelltext wie OptiFine zusammen (`#version`, injizierte `#define`s, aufgelöste `#include`s, Optionswerte aus `profile.*`) und kompiliert/linkt mit dem echten Apple-Compiler in einem 2.1-Legacy-Kontext. Ich nehme dafür **C (CGL) statt Python+glfw**: keine Zusatzpakete, kein Fenster nötig, exakt derselbe Kontext-Typ wie LWJGL 2.
- glslangValidator (`brew install glslang`) mit einem Stub-Header aus dem `shaders.debug.save`-Output.
- Symlink `~/.lunarclient/profiles/1.8/shaders/<Pack>` → `shaders/`-Ordner dieses Repos.
- Log-Auswertung mit Filter für Lunar-UI-Lärm. Screenshots per `screencapture` (benötigt die Freigabe „Bildschirmaufnahme“ für dein Terminal).

---

## 5. Entscheidungen, die ich von dir brauche

1. **Architektur:** Hybrid Deferred wie vorgeschlagen? Die Alternative wäre reines Forward Rendering: einfacher, aber SSAO und Beleuchtung pro Pixel teurer, und Reflexionen sind schwerer sauber zu machen.
2. **Feature-Plan 4.2:** passt die v1/v2-Aufteilung? Willst du etwas hoch- oder herunterstufen (z. B. TAA oder volumetrisches Licht schon in v1)?
3. **Nether/End** in v1, oder erst die Overworld fertig machen?
4. **Name des Packs.** Arbeitstitel ist `lunar189-shaders` (so heißt auch das Repo).
