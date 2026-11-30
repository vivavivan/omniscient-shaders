// Shared lighting model: used by the deferred pass (opaque) and by forward programs
// (water, weather), so both look identical. All colors are linear HDR.
// Requires: common.glsl, shadow.glsl.

uniform vec3 sunPosition;
uniform vec3 upPosition;
uniform vec3 shadowLightPosition;
uniform vec3 fogColor;
uniform float rainStrength;
uniform float far;
uniform mat4 gbufferModelViewInverse;

float sunElevation() {
    return dot(normalize(sunPosition), normalize(upPosition));
}

vec3 lightDirPlayer() {
    return normalize(mat3(gbufferModelViewInverse) * shadowLightPosition);
}

// Direct (sun/moon) and sky-ambient light colors for the current time and dimension.
void lightColors(out vec3 direct, out vec3 ambientSky) {
#if defined(DIM_NETHER)
    direct = vec3(0.0);
    ambientSky = vec3(0.0);
#elif defined(DIM_END)
    direct = vec3(0.55, 0.45, 0.80) * 0.9;
    ambientSky = vec3(0.10, 0.08, 0.16);
#else
    float e = sunElevation();
    float day = smoothstep(-0.06, 0.10, e);
    float golden = 1.0 - smoothstep(0.02, 0.35, e);            // warm light low on the horizon
    vec3 sun  = mix(vec3(1.00, 0.93, 0.84), vec3(1.00, 0.52, 0.22), golden) * SUN_BRIGHTNESS;
    vec3 moon = vec3(0.32, 0.42, 0.70) * 0.12;
    // OptiFine swaps the shadow light between sun and moon at the horizon: fade through zero there.
    float swapFade = smoothstep(0.0, 0.07, abs(e));
    direct = mix(moon, sun, day) * swapFade;
    ambientSky = mix(vec3(0.018, 0.024, 0.045), vec3(0.32, 0.46, 0.78), day) * AMBIENT_BRIGHTNESS;
    direct *= 1.0 - 0.85 * rainStrength;
    ambientSky *= 1.0 - 0.45 * rainStrength;
#endif
}

vec3 blockLightColor(float blockLm) {
    // Vanilla block light falls off linearly per block; a steeper curve keeps torches local.
    float b = blockLm * blockLm * (0.4 + 0.6 * blockLm);
#if defined(DIM_NETHER)
    return vec3(1.00, 0.55, 0.28) * b * 2.2 * BLOCKLIGHT_BRIGHTNESS;
#else
    return vec3(1.00, 0.62, 0.32) * b * 2.0 * BLOCKLIGHT_BRIGHTNESS;
#endif
}

// albedo: linear; normal: player space; lm: remapped 0..1 (block, sky); material: MAT_*.
vec3 shade(vec3 albedo, vec3 normal, vec2 lm, vec3 playerPos, float material, float dither) {
    vec3 direct, ambientSky;
    lightColors(direct, ambientSky);

    vec3 L = lightDirPlayer();
    float NdotL = saturate(dot(normal, L));
    if (material == MAT_FOLIAGE) NdotL = 0.35 + 0.65 * NdotL;   // thin plants: light passes through

    vec3 transmit = vec3(0.0);
#if !defined(DIM_NETHER)
    if (NdotL > 0.0 && dot(direct, direct) > 0.0) {
  #if defined(SHADOWS)
        if (material == MAT_HAND) {
            transmit = vec3(1.0);                                // hand depth is not world depth
        } else {
            vec3 biasNormal = material == MAT_FOLIAGE ? vec3(0.0, 1.0, 0.0) : normal;
            transmit = shadowLookup(playerPos, biasNormal, NdotL, dither);
        }
  #else
        transmit = vec3(1.0);
  #endif
    }
  #if defined(DIM_OVERWORLD)
    // No direct sunlight deep inside caves, also beyond the shadow map range.
    transmit *= smoothstep(0.0, 0.35, lm.y);
  #endif
#endif

    vec3 ambient = ambientSky * lm.y * lm.y * (0.75 + 0.25 * normal.y);
#if defined(DIM_NETHER)
    ambient = toLinear(fogColor) * 0.35 + vec3(0.06, 0.03, 0.02);
#elif defined(DIM_END)
    ambient = ambientSky;
#endif
    ambient += blockLightColor(lm.x) + vec3(MIN_LIGHT);

    return albedo * (direct * NdotL * transmit + ambient);
}

vec3 applyFog(vec3 color, vec3 playerPos) {
#ifdef FOG
    float dist = length(playerPos);
  #if defined(DIM_NETHER)
    float fog = 1.0 - exp(-dist * 0.018);
  #else
    float fog = smoothstep(far * FOG_START, far, dist);
    fog = max(fog, rainStrength * (1.0 - exp(-dist * 0.012)));
  #endif
    vec3 fc = toLinear(fogColor);
  #if defined(DIM_OVERWORLD)
    float e = sunElevation();
    fc *= 0.25 + 0.75 * smoothstep(-0.15, 0.15, e);              // darker fog at night
  #endif
    return mix(color, fc, saturate(fog));
#else
    return color;
#endif
}
