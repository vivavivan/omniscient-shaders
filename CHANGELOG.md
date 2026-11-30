# Changelog – Omniscient Shaders

## [Unreleased]

### 2026-11-30 – Step 10: water behind water (proper fix), water shadows, molten lava
- **Water behind water:** every water surface blends a cheap version of itself (body color + sky reflection, no sun glint) into the scene image; composite removes the nearest surface's own layer again before shading it, so farther water stays visible without double-counting.
- **Water shadows:** water is written into the shadow map with a marker; ground below and behind water gets a light blue-tinted shade (`Water Shadows`, needs Colored Shadows). Volumetric light treats it as plain light (no tinted fog).
- **Molten lava** (`Molten Lava`, on by default): the pixel texture is replaced by slowly flowing, domain-warped noise – glowing orange melt with drifting dark crust; side faces flow downward.

### 2026-11-30 – Step 9: water behind water, opacity
- First attempt at water seen through other water (thin body-color layer); replaced in step 10.
- Water is a bit less see-through by default; new option `Water Opacity`. Water color presets moved to `lib/water.glsl`.
- Not implemented on purpose: making invisible players visible (e.g. as a refraction silhouette). 1.8 does not render them at all, and on servers like Hypixel this would be an unfair (ESP-like) advantage.

### 2026-11-30 – Step 8: fog flicker and waterfall fixes
- **Fog flicker fixed:** the volumetric light's "enclosed space" test sampled the shadow map around the camera, so the air density jumped whenever the camera passed trees or edges. It now uses only the time-smoothed eye brightness, with a much weaker boost.
- **Less haze:** white daylight haze reduced; light through stained glass now has its own denser medium (colored cones stay visible without fogging the scene). Slight blur of the volumetric light buffer against dither shimmer while moving.
- **Waterfalls:** no screen-space reflections and almost no refraction on vertical water faces (they fetched random screen parts → chrome-like fragments), mostly opaque light-blue foam, coarser streaks (no speckles).

### 2026-11-30 – Step 7: water rework, light sources, Nether/End, English
- **Water (reference: Sildur's Vibrant 1.51 Extreme, judged in game):**
  - Root cause of the long-standing "pale/white water": OptiFine M6 ignores `blend.<program>.<buffer>`, so the water data buffers were alpha-blended with their own alpha (> 1) and multiplied. Data buffers now always write alpha 1; the sky reflection is computed in `composite`.
  - Blue, clean, reflective river look: stronger absorption, blue body color, blue-tinted reflections, calmer waves. Color presets (blue / turquoise / green), optional vanilla texture detail.
  - Waterfalls and the sides of flowing water are treated as thin (glassy instead of an opaque dark block) and get downward-scrolling streaks; flowing water surfaces drift downhill.
  - Underwater: dense blue fog (adjustable), the world above is visible through the surface (blue-tinted), total internal reflection only at grazing angles, vanilla overlay off. Fixed: the surface seen from below used the wrong normal orientation (looked like a solid wall).
  - SSR with non-linear step distribution (sharper close reflections).
- **Light sources:** emissive blocks (glowstone, torches, lamps, sea lanterns, fire, …) glow and bloom; lava has a dark crust with glowing, slowly animated veins; block light with a bright core near the source, color temperature (warm/neutral/cold), subtle flicker; handheld light (torch/glowstone in hand); faint light haze around light sources in the dark. All options can be toggled/tuned.
- **Volumetric light:** "colored air" boost for light through stained glass (`VL_GLASS_BOOST`); enclosed-space detection now uses the shadow map around the camera (the sky-light test failed for rooms with glass roofs).
- **Nether:** fog with an orange glow toward the lava sea, warmer and brighter ambient light, adjustable fog density and lava glow.
- **End:** procedural void sky with purple/teal nebulae and stars, darker light and violet fog.
- **Portals:** nether portals glow; fixed portals being invisible (zero vertex alpha).
- Docs and changelog translated to English; screenshots in `docs/screenshots/`.
- Tools: `mc.py place` (only places blocks into air), `hold` (walk), hotbar keys; `bench.py NAME OPT=VAL` for screenshots/FPS with temporary options.

### 2026-11-30 – Step 6: performance, volumetric light, lens flare, moon, rain reflections
- **Performance 20 → 150 FPS (frame cap):** Apple's GL-over-Metal has no fixed-function alpha test for shaders with multiple outputs and falls back to its CPU renderer for every such draw call. Fix: `alphaTest.<program>=off` for all programs (alpha test in the shader via `discard`). Measured at render distance 32, 1728×1084: HIGH 150, ULTRA 149–150 (vs. Sildur's Vibrant 1.51 Extreme-VL: 17–19 in the same scene).
- `shadowDistanceRenderMul=1.0`: only chunks within the shadow distance go into the shadow map.
- **Volumetric light:** shadow-map ray march with in-scattering integral, Henyey–Greenstein phase, thicker air at sunrise/sunset and in rain, colored by stained glass.
- **Lens flare:** ghosts along the sun–center axis, optional halo and anamorphic streak; only when the sun disk is visible.
- **Sun** 1.5× bigger by default; **moon** procedural with phases, maria/craters, earthshine and halo; moonlight follows the phase.
- **Rain reflections:** wet, darker ground and puddles with screen-space reflections.

### 2026-11-30 – Step 5: sun, bloom, god rays
- Sun disk with limb darkening and corona; bloom from the mip chain (energy conserving); screen-space god rays.

### 2026-11-30 – Step 4: in-game review with automation
- `tools/mc.py` drives the game (chat commands, F1/F3, F3+R reload, screenshots).
- Exposure fixes; on/off options fixed for OptiFine M6 (`#ifdef` only), lint rule in `tools/check.py`.
- Water writes data instead of blending; `composite` combines refraction, absorption, scattering, reflection and underwater fog.
- Rain drawn as bright translucent streaks.

### 2026-11-30 – Step 3: sky, water, fixes after the first in-game test
- Nether flicker (NaN from `normalize(0)`) fixed; procedural sky replaces the vanilla sky (no horizon seam); shadow acne bias; End lighting uses the shadow-map light direction; first water and SSR.

### 2026-11-30 – Steps 1–2: pipeline and shadows
- Generic gbuffers program, per-dimension wrappers (`tools/gen_wrappers.py`), menu and profiles POTATO–ULTRA, English and German language files.
- Deferred lighting, shadow mapping with distortion and Vogel-disk PCF, colored shadows.
- `tools/check.py` compiles and links every program × profile × dimension with the real Apple driver and with glslang.

## Known issues
| # | Issue | Status |
|---|---|---|
| 1 | End: shadows may change while turning on the spot | suspected OptiFine `shadowClipFrustrum`; not yet confirmed |
| 2 | Clouds have no mipmapping at the horizon and are faded out there | by design |
| 3 | Volumetric light shows a slight noise pattern (no temporal filter) | higher quality setting reduces it |
| 4 | Lens flare ignores clouds in front of the sun | open |
| 5 | Screen-space reflections cannot show objects outside the screen (falls back to sky) | inherent to SSR |
| 6 | Block light has no direction/shadows (1.8 only provides a light level) | inherent; approximated by hot core, haze and emissive glow |
| 7 | Several stained-glass layers: only the layer nearest to the sun colors the light | open |
