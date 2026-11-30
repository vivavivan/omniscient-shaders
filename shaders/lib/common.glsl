// Omniscient Shaders – shared helpers. GLSL 1.20, Apple-driver safe:
// no 1.30 builtins (round/trunc/inverse), no implicit scalar->vector, no precision qualifiers.

#include "/lib/settings.glsl"

#if !defined(DIM_OVERWORLD) && !defined(DIM_NETHER) && !defined(DIM_END)
  #define DIM_OVERWORLD
#endif

float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec3  saturate(vec3 x)  { return clamp(x, vec3(0.0), vec3(1.0)); }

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
