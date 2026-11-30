// Omniscient Shaders – user options.
// OptiFine builds the in-game menu from these lines:
//   "#define NAME value // [v1 v2 ...]"          -> value list
//   "#define NAME // comment" / "//#define NAME" -> on/off toggle
//   "const int/float name = v; // [v1 v2 ...]"   -> OptiFine engine constants
// Keep every option in this file so menu, profiles and tools/check.py stay in sync.

// ---- Shadows ------------------------------------------------------------------
#define SHADOWS                       // Sun/moon shadows
const int shadowMapResolution = 2048; // [1024 1536 2048 3072 4096 6144 8192]
const float shadowDistance = 128.0;   // [64.0 96.0 128.0 160.0 192.0 256.0 320.0]
// Only render chunks within shadowDistance into the shadow map. Default (-1) renders every chunk
// within the render distance, i.e. 32 chunks = ~512 blocks of extra CPU-bound geometry.
const float shadowDistanceRenderMul = 1.0;
const float sunPathRotation = -25.0;  // [-40.0 -30.0 -25.0 -20.0 -10.0 0.0 10.0 20.0 25.0 30.0 40.0]
#define SHADOW_SAMPLES 16             // [1 4 8 12 16 24 32]
#define SHADOW_SOFTNESS 1.0           // [0.5 0.75 1.0 1.5 2.0 3.0]
#define SHADOW_DISTORT 0.85           // [0.70 0.75 0.80 0.85 0.90 0.95]
#define COLORED_SHADOWS               // Light through stained glass takes its color
#define GLASS_TINT_STRENGTH 1.0       // [0.5 0.75 1.0 1.25 1.5]
#define SHADOW_BIAS 1.0               // [0.5 0.75 1.0 1.5 2.0 3.0]

// ---- Sky ----------------------------------------------------------------------
#define CLOUDS                        // Procedural 2D clouds (replace vanilla clouds)
#define CLOUD_COVERAGE 0.45           // [0.2 0.3 0.4 0.45 0.5 0.6 0.7 0.8]
#define CLOUD_HEIGHT 192.0            // [128.0 160.0 192.0 224.0 256.0]
#define STARS                         // Procedural stars
#define SUN_SIZE 1.5                  // [0.5 0.75 1.0 1.25 1.5 2.0 2.5 3.0]
#define MOON_SIZE 1.5                 // [0.75 1.0 1.25 1.5 2.0 2.5 3.0]
#define MOON_BRIGHTNESS 1.0           // [0.5 0.75 1.0 1.5 2.0]

// ---- Water --------------------------------------------------------------------
#define WATER_WAVE_STRENGTH 1.0       // [0.0 0.25 0.5 0.75 1.0 1.5 2.0]
#define WATER_WAVE_SPEED 1.0          // [0.25 0.5 0.75 1.0 1.5 2.0]
#define WATER_CLARITY 1.0             // [0.25 0.5 0.75 1.0 1.5 2.0 3.0]
#define WATER_SHADOW 0.5             // [0.0 0.25 0.5 0.75 1.0] How much water shades the ground below/behind it (needs Colored Shadows)
#define WATER_COLOR 0                 // [0 1 2] 0 blue, 1 turquoise, 2 green
#define WATER_OPACITY 0.35            // [0.0 0.15 0.25 0.35 0.5 0.65 0.8] Water body layer: higher = less see-through
#define WATER_TEXTURE 0.0             // [0.0 0.25 0.5 0.75 1.0] How much the vanilla water texture shows in reflections
#define UNDERWATER_FOG_DENSITY 1.0    // [0.25 0.5 0.75 1.0 1.5 2.0 3.0]
#define WATER_REFLECTIONS             // Screen-space reflections on water
#define SSR_STEPS 24                  // [8 12 16 24 32 48 64]
#define RAIN_REFLECTIONS              // Wet ground and puddles reflect the scene while it rains
#define PUDDLE_AMOUNT 0.5             // [0.0 0.25 0.5 0.75 1.0]

// ---- Lighting -----------------------------------------------------------------
#define SUN_BRIGHTNESS 1.4            // [0.8 1.0 1.2 1.4 1.6 1.8 2.0 2.5 3.0]
#define AMBIENT_BRIGHTNESS 1.0        // [0.5 0.75 1.0 1.25 1.5 2.0]
#define BLOCKLIGHT_BRIGHTNESS 1.0     // [0.5 0.75 1.0 1.25 1.5 2.0]
#define BLOCKLIGHT_COLOR 0            // [0 1 2] 0 warm, 1 neutral, 2 cold
#define BLOCKLIGHT_FLICKER            // Torch light flickers slightly
#define HANDHELD_LIGHT                // Held torches, glowstone, lava buckets... light up the surroundings
#define EMISSIVE_BLOCKS               // Light sources (glowstone, torches, lava, lamps) glow and bloom
#define EMISSIVE_STRENGTH 3.0         // [1.0 2.0 3.0 4.0 6.0 8.0]
#define LAVA_PROCEDURAL               // Lava as a flowing molten mass instead of the vanilla texture
#define LAVA_BRIGHTNESS 1.0           // [0.5 0.75 1.0 1.5 2.0 3.0]
#define BLOCKLIGHT_HAZE               // The air around light sources glows faintly in the dark
#define BLOCKLIGHT_HAZE_STRENGTH 1.0  // [0.5 1.0 1.5 2.0 3.0]
#define MIN_LIGHT 0.015               // [0.0 0.005 0.01 0.015 0.02 0.03 0.05]

// ---- Atmosphere ---------------------------------------------------------------
#define FOG                           // Distance fog
#define FOG_START 0.65                // [0.3 0.4 0.5 0.6 0.65 0.7 0.8 0.9]
#define NETHER_FOG_DENSITY 1.0        // [0.25 0.5 0.75 1.0 1.5 2.0 3.0]
#define NETHER_LAVA_GLOW 1.0          // [0.0 0.5 1.0 1.5 2.0] Orange glow of the air near the lava sea
#define END_FOG_DENSITY 1.0           // [0.25 0.5 0.75 1.0 1.5 2.0 3.0]
#define VOLUMETRIC_LIGHT              // Light shafts through the air (shadow-map ray march, colored by glass)
#define VL_SAMPLES 12                 // [6 8 12 16 24 32]
#define VL_DENSITY 1.0                // [0.25 0.5 0.75 1.0 1.5 2.0 3.0]
#define VL_STRENGTH 1.0               // [0.25 0.5 0.75 1.0 1.5 2.0 3.0]
#define VL_GLASS_BOOST 3.0            // [1.0 2.0 3.0 4.0 6.0 8.0] How strongly light through stained glass colors the air

// ---- Post ---------------------------------------------------------------------
#define EXPOSURE 1.0                  // [0.5 0.6 0.7 0.8 0.9 1.0 1.1 1.2 1.4 1.6 2.0]
#define BLOOM                         // Glow around bright light sources (sun, lava, glowstone)
#define BLOOM_STRENGTH 0.08           // [0.02 0.04 0.06 0.08 0.10 0.12 0.15 0.20]
#define GODRAYS                       // Light rays from the sun (screen space)
#define GODRAYS_STRENGTH 1.0          // [0.25 0.5 0.75 1.0 1.25 1.5 2.0]
#define GODRAYS_SAMPLES 24            // [12 16 24 32 48]
#define LENS_FLARE                    // Ghosts and glare when looking toward the sun
#define LENS_FLARE_STRENGTH 1.0       // [0.25 0.5 0.75 1.0 1.5 2.0]
#define LENS_FLARE_STYLE 1            // [0 1 2] 0 ghosts, 1 ghosts + halo, 2 ghosts + halo + anamorphic streak

// ---- Debug --------------------------------------------------------------------
#define DEBUG_VIEW 0                  // [0 1 2 3 4 5 6 7 8 9 10] 0 off, 1 lightmap, 2 dimension, 3 normals, 4 shadows, 5 shadow color, 6 water floor, 7 water depth, 8 water buffer, 9 water reflection, 10 water body
