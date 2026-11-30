// Shadow map distortion + filtered (optionally colored) lookup.
// Used by the shadow pass (distortion) and by all lighting code (lookup).
//
// Layout (OptiFine): shadowtex1 = opaque depth only, shadowtex0 = opaque + translucent depth,
// shadowcolor0 = color of whatever is nearest to the light (glass color where glass is in front).

const bool shadowHardwareFiltering = true;   // shadow2D() returns bilinear 2x2 PCF for free

// Radial distortion: more resolution near the player, less far away.
float shadowDistortFactor(vec2 p) {
    return length(p) * SHADOW_DISTORT + (1.0 - SHADOW_DISTORT);
}

vec3 distortShadow(vec3 p) {
    // z is compressed so the depth range covers tall scenes; must match in pass and lookup.
    return vec3(p.xy / shadowDistortFactor(p.xy), p.z * 0.25);
}

#ifndef SHADOW_PASS
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;
uniform sampler2DShadow shadowtex0;
uniform sampler2DShadow shadowtex1;
#ifdef COLORED_SHADOWS
uniform sampler2D shadowcolor0;
#endif

// Light filter of the translucent block nearest to the sun (shadowcolor0). Stained glass textures
// are mostly see-through, so the raw color is weak: alpha boosted and color saturated.
vec3 glassTint(vec4 sc) {
    if (sc.a > 0.99) return mix(vec3(1.0), vec3(0.5, 0.68, 0.8), WATER_SHADOW);    // water
    vec3 c = pow(toLinear(sc.rgb), vec3(1.3));
    c /= max(max(c.r, max(c.g, c.b)), 1e-3);                // keep the hue, not the darkness
    return mix(vec3(1.0), c, saturate(sc.a * 2.5 * GLASS_TINT_STRENGTH));
}

// 0 inside the shadow map, 1 outside (smooth border). Inside, the shadow map is the only
// authority on occlusion; outside, callers fall back to the skylight heuristic.
float shadowRangeFade(vec3 playerPos) {
    vec3 sp = (shadowProjection * (shadowModelView * vec4(playerPos, 1.0))).xyz;
    return smoothstep(0.85, 0.98, max(abs(sp.x), abs(sp.y)));
}

// Returns light transmittance (rgb) for a player-space position.
vec3 shadowLookup(vec3 playerPos, vec3 normal, float NdotL, float dither) {
    // World size of one shadow texel at the map center, before distortion.
    float texelWorld = 2.0 * shadowDistance / float(shadowMapResolution);

    vec3 sp = (shadowProjection * (shadowModelView * vec4(playerPos, 1.0))).xyz;
    float f = shadowDistortFactor(sp.xy);

    // Normal-offset bias (see shaderLABS Shadow-Tutorial, Unlicense): scales with the local texel
    // size, the filter radius (wide PCF kernels otherwise self-shadow -> "acne" stripes on every
    // block face) and grazing light angles.
#if SHADOW_SAMPLES == 1
    float kernelTexels = 1.0;
#else
    float kernelTexels = 1.0 + SHADOW_SOFTNESS * 1.5;
#endif
    float bias = texelWorld * f * SHADOW_BIAS * (1.0 + kernelTexels) * (1.0 + 2.0 * (1.0 - NdotL));
    sp = (shadowProjection * (shadowModelView * vec4(playerPos + normal * bias, 1.0))).xyz;

    // Fade out at the shadow map border instead of a hard cut.
    float edge = max(abs(sp.x), abs(sp.y));
    float fade = smoothstep(0.85, 0.98, edge);
    if (fade >= 1.0) return vec3(1.0);

    vec3 coord = distortShadow(sp) * 0.5 + 0.5;
    coord.z -= 0.00005;

    vec3 light = vec3(0.0);
#if SHADOW_SAMPLES == 1
    float opaque = shadow2D(shadowtex1, coord).x;
  #ifdef COLORED_SHADOWS
    float withGlass = shadow2D(shadowtex0, coord).x;
    vec3 tint = glassTint(texture2D(shadowcolor0, coord.xy));
    light = vec3(withGlass) + (opaque - withGlass) * tint;
  #else
    light = vec3(opaque);
  #endif
#else
    // Vogel disk, rotated per pixel by noise -> smooth penumbra with few samples.
    float radius = SHADOW_SOFTNESS * 1.5 / float(shadowMapResolution);
    float angle = dither * 6.2831853;
    for (int i = 0; i < SHADOW_SAMPLES; i++) {
        float r = sqrt((float(i) + 0.5) / float(SHADOW_SAMPLES));
        float theta = float(i) * 2.3999632 + angle;
        vec3 c = vec3(coord.xy + vec2(cos(theta), sin(theta)) * r * radius, coord.z);
        float opaque = shadow2D(shadowtex1, c).x;
  #ifdef COLORED_SHADOWS
        float withGlass = shadow2D(shadowtex0, c).x;
        vec3 tint = glassTint(texture2D(shadowcolor0, c.xy));
        light += vec3(withGlass) + (opaque - withGlass) * tint;
  #else
        light += vec3(opaque);
  #endif
    }
    light /= float(SHADOW_SAMPLES);
#endif
    return mix(light, vec3(1.0), fade);
}
#endif
