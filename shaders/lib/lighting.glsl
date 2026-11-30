// Shared lighting model: used by the deferred pass (opaque) and by forward programs
// (water, weather), so both look identical. All colors are linear HDR.
// Requires: common.glsl, shadow.glsl.

uniform vec3 sunPosition;
uniform vec3 upPosition;
uniform vec3 shadowLightPosition;
uniform vec3 fogColor;
uniform float rainStrength;
uniform float far;
uniform vec3 cameraPosition;
uniform float frameTimeCounter;
uniform int heldBlockLightValue;        // light level of the item in the main hand (torch = 14)
uniform int moonPhase;                 // 0 full ... 4 new ... 7
uniform mat4 gbufferModelViewInverse;

// Direction helpers in player space. Guarded: in the Nether these vectors can be zero and
// normalize(0) is NaN, which shows up as black/white flicker after tonemapping.
vec3 safeNormalize(vec3 v, vec3 fallback) {
    float l = dot(v, v);
    return l > 1e-8 ? v * inversesqrt(l) : fallback;
}

vec3 sunDirPlayer() {
    return safeNormalize(mat3(gbufferModelViewInverse) * sunPosition, vec3(0.0, 1.0, 0.0));
}

// Must match the direction OptiFine renders the shadow map from (also in the End, where the
// celestial angle is frozen), otherwise light and shadows disagree.
vec3 lightDirPlayer() {
    return safeNormalize(mat3(gbufferModelViewInverse) * shadowLightPosition, vec3(0.0, 1.0, 0.0));
}

// Lit fraction of the moon disk for the current phase (1 full, 0 new).
float moonIllumination() {
    return 0.5 + 0.5 * cos(float(moonPhase) * 0.78539816);
}

float sunElevation() {
    return sunDirPlayer().y;
}

vec3 sunColorAt(float e) {
    float golden = 1.0 - smoothstep(0.02, 0.35, e);           // warm light low on the horizon
    return mix(vec3(1.00, 0.93, 0.84), vec3(1.00, 0.50, 0.20), golden);   // unit intensity
}

// Direct (sun/moon) and sky-ambient light colors for the current time and dimension.
void lightColors(out vec3 direct, out vec3 ambientSky) {
#if defined(DIM_NETHER)
    direct = vec3(0.0);
    ambientSky = vec3(0.0);
#elif defined(DIM_END)
    direct = vec3(0.62, 0.45, 0.95) * 0.85;
    ambientSky = vec3(0.055, 0.040, 0.095);
#else
    float e = sunElevation();
    float day = smoothstep(-0.06, 0.10, e);
    vec3 moon = vec3(0.32, 0.42, 0.70) * 0.08 * MOON_BRIGHTNESS * mix(0.25, 1.0, moonIllumination());
    // OptiFine swaps the shadow light between sun and moon at the horizon: fade through zero there.
    float swapFade = smoothstep(0.0, 0.07, abs(e));
    direct = mix(moon, sunColorAt(e) * SUN_BRIGHTNESS, day) * swapFade;
    ambientSky = mix(vec3(0.012, 0.016, 0.030), vec3(0.20, 0.29, 0.50), day) * AMBIENT_BRIGHTNESS;
    direct *= 1.0 - 0.85 * rainStrength;
    ambientSky *= 1.0 - 0.45 * rainStrength;
#endif
}

vec3 blockLightTint() {
#if BLOCKLIGHT_COLOR == 0
    return vec3(1.00, 0.62, 0.32);          // warm (torch/fire)
#elif BLOCKLIGHT_COLOR == 1
    return vec3(1.00, 0.80, 0.60);          // neutral
#else
    return vec3(0.80, 0.88, 1.00);          // cold (LED-like)
#endif
}

// Slow random torch flicker, the same for the whole scene (no per-light data in 1.8).
float blockLightFlicker() {
#ifdef BLOCKLIGHT_FLICKER
    float t = frameTimeCounter;
    return 1.0 + 0.05 * sin(t * 9.1) * sin(t * 4.3 + 1.7) + 0.03 * sin(t * 23.0);
#else
    return 1.0;
#endif
}

// Block light level the player's held light source adds at a position (vanilla-like falloff:
// one level per block). 0 when nothing glowing is held.
float handLight(vec3 playerPos) {
#ifdef HANDHELD_LIGHT
    float level = float(heldBlockLightValue);
    if (level <= 0.0) return 0.0;
    return saturate((level - length(playerPos)) / 15.0);
#else
    return 0.0;
#endif
}

vec3 blockLightColor(float blockLm) {
    // Vanilla block light falls off linearly per block; a steeper curve keeps light local, the
    // bright core near the source gets an extra push ("hot spot") so lamps read as light sources.
    // Like a point light: dim far away, a bright hot core within ~2 blocks of the source
    // (lightmap 1.0 = at the source, -1/15 per block).
    float b = pow(blockLm, 3.0) * 1.3 + pow(blockLm, 12.0) * 1.8;
#if defined(DIM_NETHER)
    return vec3(1.00, 0.55, 0.28) * b * 1.2 * BLOCKLIGHT_BRIGHTNESS * blockLightFlicker();
#else
    return blockLightTint() * b * BLOCKLIGHT_BRIGHTNESS * blockLightFlicker();
#endif
}

// Light arriving from the sun/moon after shadows (rgb, includes glass tint), without NdotL.
vec3 directTransmittance(vec3 normal, vec2 lm, vec3 playerPos, float material, float NdotL, float dither) {
    vec3 transmit = vec3(1.0);
#if defined(DIM_NETHER)
    transmit = vec3(0.0);
#else
  #ifdef SHADOWS
    if (material != MAT_HAND && NdotL > 0.0) {
        vec3 biasNormal = material == MAT_FOLIAGE ? vec3(0.0, 1.0, 0.0) : normal;
        transmit = shadowLookup(playerPos, biasNormal, NdotL, dither);
    }
  #endif
  #if defined(DIM_OVERWORLD)
    // Skylight as a cave detector only where the shadow map cannot answer (beyond its range or
    // shadows off). Inside the range it would wrongly darken e.g. sunlit river beds: water
    // lowers the vanilla skylight value although sunlight reaches the floor.
    #ifdef SHADOWS
    float outside = shadowRangeFade(playerPos);
    #else
    float outside = 1.0;
    #endif
    transmit *= mix(1.0, smoothstep(0.0, 0.35, lm.y), outside);
  #endif
#endif
    return transmit;
}

// albedo: linear; normal: player space; lm: remapped 0..1 (block, sky); material: MAT_*.
vec3 shade(vec3 albedo, vec3 normal, vec2 lm, vec3 playerPos, float material, float dither) {
    vec3 direct, ambientSky;
    lightColors(direct, ambientSky);

    vec3 L = lightDirPlayer();
    float NdotL = saturate(dot(normal, L));
    if (material == MAT_FOLIAGE) NdotL = 0.35 + 0.65 * NdotL;   // thin plants: light passes through

    vec3 transmit = directTransmittance(normal, lm, playerPos, material, NdotL, dither);
    lm.x = max(lm.x, handLight(playerPos));

    vec3 ambient = ambientSky * lm.y * lm.y * (0.75 + 0.25 * normal.y);
#if defined(DIM_NETHER)
    // Warm, slightly brighter ambient; surfaces low near the lava sea get extra orange light.
    float lavaGlow = 1.0 - smoothstep(26.0, 60.0, playerPos.y + cameraPosition.y);
    ambient = toLinear(fogColor) * 0.45 + vec3(0.075, 0.035, 0.022) + vec3(0.18, 0.06, 0.015) * lavaGlow * NETHER_LAVA_GLOW;
#elif defined(DIM_END)
    ambient = ambientSky;
#endif
    ambient += blockLightColor(lm.x) + vec3(MIN_LIGHT);

    return albedo * (direct * NdotL * transmit + ambient);
}
