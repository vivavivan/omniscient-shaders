# Omniscient Shaders

OptiFine-Shaderpack für Minecraft 1.8.9 (Lunar Client, OptiFine HD U M6_pre2),
optimiert für macOS / Apple Silicon (OpenGL 2.1 Legacy, GLSL `#version 120`).

Status: **Phase 1 abgeschlossen, Phase 2 (Implementierung) beginnt**, siehe [RESEARCH.md](RESEARCH.md).

## Tools
- `tools/glprobe/glinfo.c` – fragt Limits/Extensions des Apple-GL-2.1-Legacy-Kontexts ab
  und testet typische GLSL-120-Fallen mit dem echten Treiber-Compiler:
  `clang -o tools/glprobe/glinfo tools/glprobe/glinfo.c -framework OpenGL && tools/glprobe/glinfo`
