// deferred: lights all opaque geometry once per pixel (runs before translucents).

/*
Buffer formats (OptiFine reads these lines even inside a comment):
const int colortex0Format = RGBA16F;
const int colortex1Format = RGBA16F;
const int colortex2Format = RGBA8;
const vec4 colortex2ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const int colortex3Format = RGBA16F;
const vec4 colortex3ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex0ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
*/

#include "/lib/common.glsl"
#include "/lib/shadow.glsl"
#include "/lib/lighting.glsl"
#include "/lib/sky.glsl"

varying vec2 texcoord;

#ifdef VSH
void main() {
    gl_Position = ftransform();
    texcoord = gl_MultiTexCoord0.xy;
}
#endif

#ifdef FSH
uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex2;
uniform sampler2D depthtex0;
uniform mat4 gbufferProjectionInverse;

void main() {
    vec4 albedo = texture2D(colortex0, texcoord);
    vec4 data = texture2D(colortex2, texcoord);
    float depth = texture2D(depthtex0, texcoord).x;
    vec3 color = toLinear(albedo.rgb);
    vec4 viewPos = gbufferProjectionInverse * vec4(vec3(texcoord, depth) * 2.0 - 1.0, 1.0);
    viewPos /= viewPos.w;
    vec3 playerPos = (gbufferModelViewInverse * viewPos).xyz;

    if (depth >= 1.0) {
        // Sky. Vanilla sky geometry is discarded; only sky *textures* (moon, End sky) remain in
        // colortex0 (cleared to black), and are added on top of our procedural sky.
        vec3 dir = safeNormalize(playerPos, vec3(0.0, 1.0, 0.0));
#if defined(DIM_END)
        color = color * 0.08 + skyBase(dir);                   // vanilla End sky texture: faint
#else
        color = skyColor(dir, true) + color * 1.5;
#endif
    } else if (data.a > 0.5) {
        vec3 normal = normalize(texture2D(colortex1, texcoord).xyz * 2.0 - 1.0);
        float material = floor(data.b * 10.0 + 0.5);
        float dither = interleavedGradientNoise(gl_FragCoord.xy);

        vec3 albedoLin = color;
        color = shade(color, normal, data.rg, playerPos, material, dither);

  #ifdef EMISSIVE_BLOCKS
        // Light sources glow by themselves (and bloom). Torches/fire: only the bright part of the
        // texture (flame, not the stick). Lava: slow animated hot/cool patches.
        if (material == MAT_EMISSIVE || material == MAT_LAVA) {
            float luma = dot(albedo.rgb, vec3(0.3, 0.55, 0.15));
            float mask = material == MAT_LAVA ? 1.0 : smoothstep(0.35, 0.85, luma);
            float e = EMISSIVE_STRENGTH * mask;
            vec3 emitColor = albedoLin;
            if (material == MAT_LAVA) {
  #ifdef LAVA_PROCEDURAL
                // Molten mass instead of the pixel texture: domain-warped noise flowing slowly,
                // cooler dark crust drifting on bright orange-yellow melt. Side faces flow down.
                vec3 wpos = playerPos + cameraPosition;
                float tt = frameTimeCounter;
                vec2 pl = abs(normal.y) > 0.5 ? wpos.xz : vec2(wpos.x + wpos.z, wpos.y + tt * 0.6);
                float detail = 1.0 - smoothstep(16.0, 96.0, length(playerPos));
                float warp = fbm(pl * 0.45 + vec2(tt * 0.020, -tt * 0.015), detail);
                float h = fbm(pl * 0.9 + warp * 2.2 + vec2(-tt * 0.035, tt * 0.025), detail);
                float heat = smoothstep(0.36, 0.70, h);
                vec3 melt = mix(vec3(0.95, 0.16, 0.015), vec3(1.0, 0.36, 0.035), smoothstep(0.6, 1.0, heat));
                vec3 crust = vec3(0.10, 0.022, 0.010);
                emitColor = mix(vec3(0.35, 0.04, 0.005), melt, heat);
                e = EMISSIVE_STRENGTH * LAVA_BRIGHTNESS * (0.06 + 0.55 * heat * heat);
                color = shade(crust, normal, data.rg, playerPos, material, dither) * (1.0 - heat);
  #else
                // Dark crust, glowing veins: emission follows texture brightness steeply, the color
                // is saturated toward deep orange/red; slow animated hot patches on top.
                vec2 wp = (playerPos + cameraPosition).xz;
                float heat = noise2D(wp * 0.35 + frameTimeCounter * 0.04) * 0.6
                           + noise2D(wp * 1.1 - frameTimeCounter * 0.07) * 0.4;
                float veins = pow(luma, 3.0);
                emitColor = pow(albedoLin, vec3(1.6)) * vec3(1.0, 0.75, 0.55);
                e = EMISSIVE_STRENGTH * LAVA_BRIGHTNESS * (0.25 + 2.5 * veins) * (0.6 + 0.8 * heat);
                color = color * 0.3;                                  // crust: dark, not lit
  #endif
            }
            color += emitColor * e * blockLightFlicker();
        }
  #endif

  #ifdef BLOCKLIGHT_HAZE
        // Air around light sources glows faintly (cheap stand-in for volumetric block light): the
        // light at the surface, scattered over the visible distance, strongest in the dark.
        {
            float dist = length(playerPos);
            float blk = max(data.r, handLight(playerPos));
            float dark = 1.0 - smoothstep(0.2, 0.9, data.g) * float(DIM_IS_OVERWORLD);
            color += blockLightColor(blk) * (1.0 - exp(-dist * 0.06)) * 0.06 * BLOCKLIGHT_HAZE_STRENGTH * dark;
        }
  #endif
        if (material != MAT_HAND) color = applyFog(color, playerPos);

#if DEBUG_VIEW == 1
        color = vec3(data.rg, 0.0);
#elif DEBUG_VIEW == 3
        color = toLinear(normal * 0.5 + 0.5);
#elif DEBUG_VIEW == 4 || DEBUG_VIEW == 5
        vec3 L = lightDirPlayer();
        float NdotL = saturate(dot(normal, L));
        vec3 t = NdotL > 0.0 ? shadowLookup(playerPos, normal, NdotL, dither) : vec3(0.0);
  #if DEBUG_VIEW == 4
        color = vec3(dot(t, vec3(0.3333)));
  #else
        color = t;
  #endif
#endif
    } else {
        // Unlit geometry in front of the sky (lines, vanilla clouds if enabled): fog only.
        color = applyFog(color, playerPos);
    }
#if DEBUG_VIEW == 2
    color *= dimensionDebugColor();
#endif
    gl_FragData[0] = vec4(color, 1.0);
}
#endif
