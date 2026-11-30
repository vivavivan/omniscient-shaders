<div align="center">

# Omniscient Shaders

**Next-gen visuals for Minecraft 1.8.9 · fully Mac compatible · built for PvP-level FPS**

Volumetric light · colored light through stained glass · reflective rivers · molten lava · lens flare

![River](docs/screenshots/river_day.jpg)

</div>

Most big shaderpacks either don't run on 1.8.9 or break on macOS. Omniscient Shaders is built for exactly
that setup: Lunar Client / OptiFine 1.8.9, Apple Silicon, and servers like Hypixel. It runs at the
**150 FPS cap on ULTRA** on an M4 Max (render distance 32). In the same scene, Sildur's Vibrant 1.51
Extreme-VL ran at 17–19 FPS.

| | |
|---|---|
| ![Colored light through stained glass](docs/screenshots/colored_light.jpg) | ![River at sunset](docs/screenshots/river_sunset.jpg) |
| ![Underwater](docs/screenshots/underwater.jpg) | ![Waterfall and reflections](docs/screenshots/waterfall.jpg) |
| ![Nether](docs/screenshots/nether.jpg) | ![End](docs/screenshots/end.jpg) |

## Features
- **Shadows:** soft shadows; **stained glass colors the light** on the ground and in the air.
- **Volumetric light:** real light shafts through the shadow map, tinted fog in colored light cones.
- **Water:** blue reflective rivers with screen-space reflections, refraction, depth absorption, water shadows, waterfalls and underwater fog. Color presets.
- **Lava:** a flowing, glowing molten mass instead of the pixel texture.
- **Sky:** procedural sky and clouds, big sun with corona, god rays, lens flare, moon with phases, stars.
- **Light sources:** glowing blocks with bloom, warm block light, flicker, handheld light, light haze.
- **Rain:** wet ground and puddle reflections.
- **Nether and End:** lava-glow haze in the Nether, nebula sky in the End.
- **Five profiles** (POTATO → ULTRA); every effect can be toggled and tuned in the menu (English / German).

## Compatibility
| | Status |
|---|---|
| Minecraft **1.8.9** + OptiFine (Lunar Client, vanilla OptiFine) | ✅ Supported (tested on OptiFine HD U M6_pre2) |
| **macOS**, Apple Silicon (M1–M4) | ✅ Fully supported, developed and tested on an M4 Max |
| macOS, Intel Macs | ⚠️ Should work; use LOW / MEDIUM |
| Windows / Linux, NVIDIA or AMD | ⚠️ Expected to work (plain GLSL 1.20), not tested yet |
| Intel integrated graphics | ⚠️ Expected to work; use LOW / POTATO |
| Minecraft 1.9–1.12 | ⚠️ Untested |
| Minecraft 1.13+ (OptiFine / Iris) | ❌ Not yet: water, lava and plants are not recognized |
| Bedrock / consoles / mobile | ❌ Different shader system |

Shaders are allowed on Hypixel. The pack never shows anything vanilla hides (e.g. invisible players).

## Install
1. Download this repository as a ZIP (or clone it).
2. Put it into `~/Library/Application Support/minecraft/shaderpacks/` (Windows: `%appdata%\.minecraft\shaderpacks\`).
3. In game: *Options → Video Settings → Shaders → Omniscient Shaders*.
4. Turn off client mods that change the image, such as Lunar's Fullbright and Motion Blur.

## To be improved
- **Water:** more natural waves and flow direction, caustics on the sea floor, better reflections of off-screen objects.
- **Lava:** heat shimmer above lava, flow direction on slopes, better daylight look.
- Several stained-glass layers mixing their colors.
- Clouds blocking the lens flare; volumetric clouds.
- Support for Minecraft 1.13+ (block ID mapping) and testing on Windows.

## Development
- `tools/check.py` compiles and links every program × profile × dimension with the real Apple GL driver and with glslang.
- `tools/mc.py` and `tools/bench.py` drive a running game for screenshots and FPS measurements.
- [RESEARCH.md](RESEARCH.md) holds the platform notes; [CHANGELOG.md](CHANGELOG.md) has the history and known issues.

Developed with AI assistance (Claude).

## License
No code from other shaderpacks is used; see RESEARCH.md section 3.
