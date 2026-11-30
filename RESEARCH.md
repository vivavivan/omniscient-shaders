# RESEARCH – Omniscient Shaders (OptiFine shaderpack for Lunar Client 1.8.9 on Apple Silicon)

Date: 2026-11-30 · Target system: MacBook Pro, Apple M4 Max, macOS 26.x, Lunar Client 1.8.9

**Confidence legend**

| Mark | Meaning |
|---|---|
| ✅ **verified** | Measured on the target machine: Lunar log, OptiFine bytecode or Apple driver test |
| 📄 **documented** | Official OptiFine docs (`sp614x/optifine`, `OptiFineDoc/doc/shaders.txt` + `shaders.properties`) |
| ⚠️ **uncertain** | Experience / community knowledge, not verified here |

---

## 0. Summary

- Lunar loads **OptiFine_1.8.9_HD_U_M6_pre2** (build 20211101) ✅, i.e. the last OptiFine release for 1.8.9.
- Context: **OpenGL 2.1 legacy, GLSL 1.20** ("2.1 Metal – 91.7", Apple M4 Max) ✅. `#version 130` and higher **fail**. This is why Complementary Reimagined/Unbound, Amethyst and parts of BSL do not run on this Mac (visible in the logs).
- Lunar 1.8.9 runs **natively on arm64** (Azul Java 17 aarch64, `client-natives-macos-aarch64-v1_8`), **no Rosetta** ✅.
- M6_pre2 is surprisingly complete: `deferred`/`deferred1–15`, `composite`/`composite1–15`, 8 color buffers, custom uniforms, profiles, sliders, sub-screens ✅. Missing among others: `colortex8–15`, `gbuffers_line`, `prepare`, `shadowcomp` (compute), `dimension.properties`.
- Apple's compiler is **strict**; the main pitfalls were reproduced with a test program (section 1.6).
- **Two Apple/OptiFine traps found during implementation** ✅:
  1. The fixed-function **alpha test** makes Apple's GL-over-Metal fall back to its CPU renderer for every draw call with multiple outputs (~20 FPS instead of 150). Fix: `alphaTest.<program>=off` for all programs, alpha test in the shader via `discard`.
  2. **`blend.<program>.<buffer>` has no effect** in M6_pre2: every draw buffer is blended with its *own* alpha. Data buffers must therefore be written with alpha = 1 (or 0 to keep the old value).
- **Architecture:** hybrid deferred renderer (opaque geometry deferred, water/glass forward), shadow mapping with distortion, 5 profiles. Path tracing and voxel ray tracing are not reasonable under GL 2.1.

---

## 1. Technical constraints

### 1.1 Lunar Client, paths and OptiFine version

| Item | Result | Source |
|---|---|---|
| OptiFine version | `OptiFine_1.8.9_HD_U_M6_pre2`, build `20211101-204933` | ✅ log + `Config.class` in `~/.lunarclient/offline/multiver/OptiFine_v1_8.jar` |
| Java | Azul Zulu 17, `Mac OS X (aarch64)` | ✅ log |
| LWJGL | 2.9.4 | ✅ log |
| Shaderpack folder | **`~/Library/Application Support/minecraft/shaderpacks/`** (Lunar 1.8.9 uses the regular Minecraft directory). `~/.lunarclient/profiles/1.8/shaders/` is **not** read | ✅ |
| Shader settings | `~/Library/Application Support/minecraft/optionsshaders.txt` (`shaderPack=…`); pack options in `shaderpacks/<pack>.txt` | ✅ |
| Game log | `~/.lunarclient/profiles/1.8/logs/latest.log` | ✅ |

**Log noise to ignore** ✅: on every start `[LC GameUI] Shader compilation failed … version '150' … 'ClipSize'` appears. That is Lunar's own UI (Ultralight), **not** this shaderpack. `tools/lunarlog.py` filters it.

### 1.2 Lunar's OptiFine vs. regular OptiFine

Lunar's patches were inspected (`legacy-0.1.0-SNAPSHOT-all-nomappings.jar`, package `…legacy.optifine.mixin`, and `optifine-0.1.0-SNAPSHOT-all.jar`):

- `optifine-0.1.0-SNAPSHOT-all.jar` only contains remapping tables and binary patch libraries, no shader logic ✅.
- The mixins only touch `Shaders.setEntityColor`, `ShadersTex/MultiTexID`, `Shaders.pushProgram/useProgram/ProgramBasic` (probably for rendering Lunar cosmetics/HUD with the right program) ✅.
- There is a server rule **`DISABLE_SHADERS`** ✅, so some servers can turn shaders off in Lunar.
- **The GLSL pipeline itself (preprocessor, programs, uniforms, buffers) is unchanged OptiFine M6_pre2** ⚠️ (derived from the mixin targets).
- ⚠️ Lunar mods that can conflict with shaders: Motion Blur, Fullbright (changes lightmap/gamma), Zoom, Low Fire, Hit Color (sets `entityColor`). **Turn them off while testing.**

### 1.3 What OptiFine M6_pre2 supports (extracted from the bytecode)

The constant pools of `net/optifine/shaders/**` were read and compared with the current docs ✅.

**Programs** (`.vsh` + `.fsh`):

```
shadow, shadow_solid, shadow_cutout
gbuffers_basic, gbuffers_textured, gbuffers_textured_lit
gbuffers_skybasic, gbuffers_skytextured, gbuffers_clouds
gbuffers_terrain, gbuffers_terrain_solid, gbuffers_terrain_cutout, gbuffers_terrain_cutout_mip
gbuffers_damagedblock, gbuffers_block, gbuffers_beaconbeam, gbuffers_item
gbuffers_entities, gbuffers_entities_glowing, gbuffers_armor_glint, gbuffers_spidereyes
gbuffers_hand, gbuffers_hand_water, gbuffers_weather, gbuffers_water
deferred_pre, deferred, deferred1 … deferred15
composite_pre, composite, composite1 … composite15
final
```
Folders `world-1/` (Nether) and `world1/` (End) for dimension overrides are recognized.

**Not available in M6_pre2** ✅: `gbuffers_line`, `gbuffers_lightning`, `prepare`, `shadowcomp`/compute, `composite_a…z`, `dimension.properties`, `size.buffer.*`, `particles.ordering`, `shadowTerrain/shadowEntities/shadowBlockEntities`.

**Buffers / samplers:**

| Sampler | Alias | Note |
|---|---|---|
| `colortex0…7` | `gcolor, gdepth, gnormal, composite, gaux1…4` | **max. 8**, no `colortex8–15` ✅ |
| `depthtex0/1/2` | `gdepthtex` | 0 = everything, 1 = without translucents, 2 = without hand |
| `shadowtex0/1` | `shadow`, `watershadow` | 1 = without translucents |
| `shadowcolor0/1` | `shadowcolor` | colored shadows |
| `noisetex` | – | |
| `texture, lightmap, normals, specular` | – | `normals`/`specular` = PBR resource pack |

- Formats via `const int colortexNFormat = RGBA16F;` – e.g. `RGBA8, RGBA16, RGBA16F, RGBA32F, R11F_G11F_B10F, RGB10_A2, RG16F, R32F` ✅. OptiFine reads these lines even inside comments.
- `colortexNClear`, `colortexNClearColor`, `colortexNMipmapEnabled` ✅.
- `shadowHardwareFiltering`, `shadowtex*Nearest`, `shadowcolor*Mipmap` ✅.

**Vertex attributes** ✅: `mc_Entity` (block id/metadata, legacy numeric ids), `mc_midTexCoord`, `at_tangent`.

**Uniforms** ✅ (selection):
`gbufferModelView(Inverse)`, `gbufferProjection(Inverse)`, `gbufferPreviousModelView/Projection`, `shadowModelView(Inverse)`, `shadowProjection(Inverse)`, `cameraPosition`, `previousCameraPosition`, `sunPosition`, `moonPosition`, `shadowLightPosition`, `upPosition`, `sunAngle`, `shadowAngle`, `worldTime`, `worldDay`, `moonPhase`, `frameTimeCounter`, `frameTime`, `frameCounter`, `rainStrength`, `wetness`, `eyeBrightness(Smooth)`, `eyeAltitude`, `isEyeInWater`, `nightVision`, `blindness`, `screenBrightness`, `skyColor`, `fogColor`, `fogMode`, `fogDensity`, `near`, `far`, `viewWidth`, `viewHeight`, `aspectRatio`, `centerDepthSmooth`, `heldItemId(2)`, `heldBlockLightValue(2)`, `entityId`, `blockEntityId`, `entityColor`, `terrainTextureSize`, `atlasSize`, `hideGUI`.

**Missing uniforms** ✅: `alphaTestRef`, `renderStage`, `fogStart/fogEnd`, `cameraPositionInt/Fract`, `eyePosition`, `chunkOffset`, core-profile matrices, `playerMood`, `bossBattle`, `darknessFactor`, `lightningBoltPosition`, `biome_category`, `biome_precipitation`.

**Custom uniforms / variables** ✅: `uniform.<type>.<name>=<expr>` and `variable.…` in shaders.properties.

**shaders.properties keys** ✅: `profile.*`, `screen`, `screen.<NAME>`, `sliders`, `program.<name>.enabled=<expr>`, `blend.<prog>` (per-buffer form parses but has no effect, see summary), `alphaTest.<prog>`, `scale.<prog>`, `texture.noise`, `uniform.*`, `variable.*`, `clouds`, `moon`, `sun`, `vignette`, `oldLighting`, `underwaterOverlay`, `shadowTranslucent`, `frustum.culling`, plus `block.properties`, `item.properties`, `entity.properties`.

**Option recognition quirk** ✅: an on/off option is only recognized if it is used as `#ifdef NAME` / `#ifndef NAME` somewhere; `#if defined(NAME)` alone makes OptiFine reject it as "Invalid option". `tools/check.py` lints this.

**Injected macros** ✅: `MC_VERSION` (=10809), `MC_GL_VERSION`, `MC_GLSL_VERSION`, `MC_OS_MAC`, `MC_RENDER_QUALITY`, `MC_SHADOW_QUALITY`, … and one `MC_GL_<EXTENSION>` per GL extension.

### 1.4 OpenGL context on macOS ✅

- Minecraft 1.8.9 / LWJGL 2 does **not** request a core profile, so macOS provides the **legacy 2.1 context**.
- `GL_SHADING_LANGUAGE_VERSION = 1.20` (measured with `tools/glprobe/glinfo.c`).
- macOS offers either legacy 2.1 or core 3.2–4.1, never both. Core is not an option for 1.8.9 (fixed-function GL).
- → **Everything is `#version 120`.**

### 1.5 Native vs. Rosetta ✅

Native arm64. For shaders this makes no difference (same driver and GPU), but the CPU side benefits: chunk updates and the shadow pass geometry are CPU-heavy in 1.8.9.

### 1.6 Apple OpenGL driver (GL over Metal)

#### Measured limits ✅

| Limit | Value | Consequence |
|---|---|---|
| `MAX_TEXTURE_IMAGE_UNITS` | **16** | at most 16 samplers per program (checked by `tools/gltest`) |
| `MAX_DRAW_BUFFERS` | 8 | matches colortex0–7 |
| `MAX_VARYING_FLOATS` | 124 | |
| `MAX_TEXTURE_SIZE` | 16384 | shadow maps up to 8192 possible |

Relevant extensions ✅: `GL_ARB_shader_texture_lod`, `GL_EXT_gpu_shader4`, `GL_ARB_texture_float`, `GL_EXT_packed_float`, `GL_ARB_shadow`, `GL_EXT_texture_array`, `GL_EXT_geometry_shader4`. Not available: `GL_ARB_gpu_shader5`, `GL_ARB_geometry_shader4`.

#### Compiler behaviour, tested with the real Apple compiler ✅

| Construct | Result | Rule |
|---|---|---|
| `#version 130` and higher | ❌ | only `#version 120` |
| `texture2DLod` in a **fragment** shader | ❌ without extension | use the `texture2D(s, uv, bias)` overload, or `GL_ARB_shader_texture_lod` |
| `#extension` after code | ❌ | extensions at the very top |
| `int % int`, `&`, shifts | ❌ | float `mod()` or `EXT_gpu_shader4` |
| `uint`, `round()`, `trunc()`, `inverse()` | ❌ | avoid |
| `vec3 v = 1.0;` | ❌ | always `vec3(1.0)` |
| `highp`/`mediump` | ❌ reserved | no precision qualifiers |
| `gl_FragData[0..7]`, `sampler2DShadow`/`shadow2D` | ✅ | hardware PCF available |

Further notes: uninitialized variables contain garbage (initialize everything); NaN/Inf spread through bloom as black/white flicker (guard `normalize`, divisions; `final` scrubs NaN); tile-based GPU, so fewer full-screen passes and narrow formats are cheaper.

---

## 2. Effects and feasibility under GLSL 120 on the Mac

| Effect | How it works | Feasible? | Cost |
|---|---|---|---|
| Shadow mapping + distortion + PCF | scene from the sun into `shadowtex*`, radial distortion, Vogel-disk PCF | ✅ | geometry rendered twice (CPU) |
| Colored shadows through glass | `shadowtex0` vs. `shadowtex1` + `shadowcolor0` | ✅ | low |
| Water: waves, Fresnel, refraction, absorption, underwater fog | procedural normals, Schlick, screen-space offset, Beer–Lambert | ✅ | low |
| Screen-space reflections | depth-buffer ray march, sky fallback | ✅ | medium |
| Voxel ray tracing / path tracing | voxelization in the shadow pass + DDA / denoiser | ❌ not practical without compute, image load/store, integer textures | very high |
| Procedural sky, 2D clouds | analytic gradients, fbm noise plane | ✅ | low |
| Volumetric light | ray march through the shadow map | ✅ | medium (samples) |
| Bloom | mip chain of the scene buffer | ✅ | low |
| Tonemapping | ACES fit (Narkowicz) | ✅ | ~0 |
| SSAO, TAA, DOF, volumetric clouds, LabPBR | | ✅ in principle | medium–high (future) |

---

## 3. Inspiration from other packs

**Licensing:** no code is taken from other packs, only general ideas. Most packs forbid redistribution and modification. General algorithms from literature (Schlick Fresnel, Vogel disk, interleaved gradient noise by Jimenez, ACES fit, Henyey–Greenstein phase) are common knowledge and implemented from the formula. Anything taken under a free license would be listed with source and license; currently nothing is.

- **Sildur's Vibrant 1.51 (All Rights Reserved → ideas only):** sky computed per pixel in composite; water from several noise layers with finite-difference normals and a sky fallback that includes the sun; screen-space reflections clipped to the screen; volumetric light at reduced resolution with dither; lens flare in composite/final. Used as the **visual reference for water** (judged in game, not from code).
- **shaderLABS Shadow-Tutorial** (Unlicense / public domain): distortion, normal-offset bias against acne, colored shadows. Ideas used, implemented independently.
- **BSL:** profile inheritance and well-grouped sub-screens (idea).
- **Chocapic13, KUDA, SEUS:** historical 1.8 packs; SEUS PTGI confirms that path tracing does not run on 1.8.9 on the Mac.

**What makes a pack Mac-compatible:** strict `#version 120`, extensions first, no 1.30 builtins, ≤ 16 samplers, everything initialized and NaN-safe, alpha test in the shader.

---

## 4. Feature plan

### 4.1 Architecture: hybrid deferred

- Opaque `gbuffers_*` write albedo (colortex0), player-space normal (colortex1), lightmap/material/lit flag (colortex2).
- `deferred` lights all opaque pixels once (sun/moon, shadows, sky light, block light, emissive blocks) and draws the procedural sky.
- `gbuffers_water` lights glass forward and writes water data (normal, Fresnel, glint, scatter light) to colortex3/4.
- `composite`: water (refraction, absorption, scattering, SSR), underwater fog, rain reflections.
- `composite1`: bloom, volumetric light, god rays, lens flare → colortex5.
- `final`: energy-conserving bloom, exposure, ACES, gamma.
- Dimensions: thin wrappers in `world-1/` and `world1/` include the same `program/*.glsl` with `DIM_NETHER` / `DIM_END`.

### 4.2 Colored light through glass (BLISS-like)

1. Shadow pass: opaque depth in `shadowtex1`, glass additionally in `shadowtex0` with its color in `shadowcolor0`.
2. Ground: blocked by `shadowtex1` → shadow; only behind glass → light × glass color; otherwise full light.
3. Air: volumetric light samples the same three cases along the view ray; light behind glass scatters stronger (`VL_GLASS_BOOST`), so colored cones glow like tinted fog.

**Not possible under OptiFine 1.8.9:** BLISS's flood-fill colored block light needs 3D images and compute shaders. Approximations used instead: emissive blocks, block-light color temperature, handheld light, light haze.

### 4.3 Deliberately not included

Path tracing / voxel ray tracing (no compute, image load/store or usable geometry shaders), parallax occlusion mapping (needs PBR packs).

### 4.4 How visual quality is checked

1. Compile + link of every program × profile × dimension with the real Apple driver and glslang (`tools/check.py`).
2. Offline renders of single passes (`tools/render_previews.py`).
3. In-game debug views (`DEBUG_VIEW`).
4. Fixed test scenes driven by `tools/mc.py` (chat commands, screenshots, FPS via F3), reference comparisons against other packs in the same scene.

---

## 5. Decisions (2026-11-30)

1. Architecture: hybrid deferred ✔︎
2. Volumetric light moved into v1 because of colored light in the air ✔︎
3. Nether/End from the start ✔︎
4. Name: **Omniscient Shaders**, repo `vivavivan/omniscient-shaders` ✔︎
5. Water reference: Sildur's Vibrant 1.51 Extreme (look only) ✔︎
