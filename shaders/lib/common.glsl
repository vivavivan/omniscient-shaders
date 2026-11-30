// Omniscient Shaders – shared helpers. GLSL 1.20, Apple-driver safe:
// no 1.30 builtins (round/trunc/inverse), no implicit scalar->vector, no precision qualifiers,
// every variable initialised (Metal does not zero them).

#include "/lib/settings.glsl"

#if !defined(DIM_OVERWORLD) && !defined(DIM_NETHER) && !defined(DIM_END)
  #define DIM_OVERWORLD
#endif

// Material ids written to colortex2.b (value = id / 10)
#ifdef DIM_OVERWORLD
  #define DIM_IS_OVERWORLD 1.0
#else
  #define DIM_IS_OVERWORLD 0.0
#endif
#define MAT_DEFAULT 0.0
#define MAT_FOLIAGE 1.0
#define MAT_HAND    2.0
#define MAT_EMISSIVE 3.0                 // glowstone, torches, lamps, fire ...
#define MAT_LAVA    4.0

float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec2  saturate(vec2 x)  { return clamp(x, vec2(0.0), vec2(1.0)); }
vec3  saturate(vec3 x)  { return clamp(x, vec3(0.0), vec3(1.0)); }

vec3 toLinear(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }
vec3 toGamma(vec3 c)  { return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)); }

// Vanilla lightmap coords run from 1/32 to 31/32 -> remap to 0..1.
vec2 remapLightmap(vec2 lm) { return saturate(vec2((lm.x - 0.03125) * 1.0667, (lm.y - 0.03125) * 1.0667)); }

// Interleaved gradient noise (Jimenez 2014, "Next Generation Post Processing in Call of Duty: AW").
float interleavedGradientNoise(vec2 p) {
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// Debug tint per dimension, so a screenshot shows which world folder is active.
vec3 dimensionDebugColor() {
#if defined(DIM_NETHER)
    return vec3(1.0, 0.25, 0.1);
#elif defined(DIM_END)
    return vec3(0.6, 0.3, 1.0);
#else
    return vec3(0.2, 1.0, 0.3);
#endif
}

// 1.8.9 numeric block ids (mc_Entity.x) for plants that should get "foliage" shading.
float foliageMaterial(float id) {
    if (id == 31.0 || id == 32.0 || id == 37.0 || id == 38.0 || id == 6.0 || id == 18.0 ||
        id == 161.0 || id == 175.0 || id == 59.0 || id == 106.0 || id == 83.0 || id == 141.0 ||
        id == 142.0 || id == 39.0 || id == 40.0 || id == 115.0) return MAT_FOLIAGE;
    return MAT_DEFAULT;
}

// Light-emitting blocks (1.8 numeric ids): glowstone, torch, redstone torch (lit), jack o'lantern,
// sea lantern, fire, redstone lamp (lit), furnace (lit), beacon, redstone ore (lit), end rod-like.
float terrainMaterial(float id) {
    if (id == 10.0 || id == 11.0) return MAT_LAVA;
    if (id == 89.0 || id == 50.0 || id == 76.0 || id == 91.0 || id == 169.0 || id == 51.0 ||
        id == 124.0 || id == 62.0 || id == 138.0 || id == 74.0) return MAT_EMISSIVE;
    return foliageMaterial(id);
}
