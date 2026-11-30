# Omniscient Shaders

An OptiFine shaderpack for **Minecraft 1.8.9** (Lunar Client / OptiFine HD U M6_pre2), built for
**macOS on Apple Silicon** (OpenGL 2.1 legacy, GLSL `#version 120`). It runs at the 150 FPS cap on an
M4 Max at render distance 32, also on the ULTRA profile.

![River at sunset](docs/screenshots/river_sunset.jpg)

| | |
|---|---|
| ![Colored light through stained glass](docs/screenshots/colored_light.jpg) | ![River](docs/screenshots/river_day.jpg) |
| ![Underwater](docs/screenshots/underwater.jpg) | ![Waterfall and reflections](docs/screenshots/waterfall.jpg) |
| ![Nether](docs/screenshots/nether.jpg) | ![End](docs/screenshots/end.jpg) |

## Features
- **Shadows:** soft shadows with distortion and PCF, **colored light through stained glass** on the ground and in the air.
- **Volumetric light:** light shafts traced through the shadow map; stained glass tints the air like colored fog.
- **Water:** blue reflective rivers with screen-space reflections, refraction, depth-based absorption, flowing water and waterfalls, underwater fog with a view through the surface. Color presets.
- **Sky:** procedural sky and clouds, sun with corona, god rays and lens flare, moon with phases, stars.
- **Light sources:** glowing emissive blocks with bloom, lava with glowing veins, warm block light with a bright core, flicker, handheld light, light haze.
- **Rain:** wet ground and puddle reflections.
- **Nether and End:** lava-glow fog in the Nether, nebula sky in the End.
- Profiles **POTATO, LOW, MEDIUM, HIGH, ULTRA**; every effect can be toggled and tuned in the menu (English and German).

## Install
1. Download or clone this repository.
2. Put the folder (or a zip of it) into `~/Library/Application Support/minecraft/shaderpacks/`.
3. In game: *Options → Video Settings → Shaders → Omniscient Shaders*.
4. Turn off Lunar mods that change the image (Fullbright, Motion Blur).

## Development
- `tools/check.py` – expands the shaders like OptiFine and compiles/links every program × profile × dimension with the real Apple GL driver (`tools/gltest`) and glslang.
- `tools/gen_wrappers.py` – generates the per-dimension `.vsh/.fsh` wrappers.
- `tools/mc.py`, `tools/bench.py` – drive a running game for screenshots and FPS measurements.
- [RESEARCH.md](RESEARCH.md) – platform constraints and design notes, [CHANGELOG.md](CHANGELOG.md) – history and known issues.

Developed with AI assistance (Claude).

## License
No code from other shaderpacks is used; see RESEARCH.md section 3.
