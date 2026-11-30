// composite1: bloom (from colortex0 mipmaps), volumetric light (shadow-map ray march),
// screen-space god rays and lens flare -> colortex5 (all additive light).
// final: scene * (1 - BLOOM_STRENGTH) + colortex5 (energy conserving: no global haze).

/*
const bool colortex0MipmapEnabled = true;
const int colortex5Format = R11F_G11F_B10F;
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
uniform sampler2D depthtex0;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform int isEyeInWater;
uniform float viewWidth;
uniform float viewHeight;
uniform float aspectRatio;

// Blurred sample of mip level `lod`: 3x3 tent of bilinear taps one texel apart hides the blocky
// box filter of the mip chain (visible as dots around tiny, very bright sources like the sun).
// texture2D's bias argument selects the level, so no GL_ARB_shader_texture_lod is needed
// (full-screen pass: the base LOD is ~0).
vec3 blurLod(vec2 uv, float lod) {
    vec2 px = exp2(lod) / vec2(viewWidth, viewHeight);
    vec3 c = texture2D(colortex0, uv, lod).rgb * 4.0;
    c += (texture2D(colortex0, uv + vec2(px.x, 0.0), lod).rgb + texture2D(colortex0, uv - vec2(px.x, 0.0), lod).rgb
        + texture2D(colortex0, uv + vec2(0.0, px.y), lod).rgb + texture2D(colortex0, uv - vec2(0.0, px.y), lod).rgb) * 2.0;
    c += texture2D(colortex0, uv + px, lod).rgb + texture2D(colortex0, uv - px, lod).rgb
       + texture2D(colortex0, uv + vec2(px.x, -px.y), lod).rgb + texture2D(colortex0, uv + vec2(-px.x, px.y), lod).rgb;
    return c / 16.0;
}


// ---- Volumetric light ------------------------------------------------------------------------
// March from the camera to the visible surface (or into the sky) through the shadow map. Each
// step that sees the light adds in-scattered light; behind stained glass it is tinted -> colored
// light shafts in the air. The ray is linear in (undistorted) shadow clip space because the shadow
// projection is orthographic, so only the distortion is evaluated per step.
#ifdef VOLUMETRIC_LIGHT
#ifdef SHADOWS
vec3 shaftTransmittance(vec3 sp) {
    vec3 c = distortShadow(sp) * 0.5 + 0.5;
    if (c.x <= 0.0 || c.y <= 0.0 || c.x >= 1.0 || c.y >= 1.0) return vec3(1.0);
    float opaque = shadow2D(shadowtex1, c).x;
  #ifdef COLORED_SHADOWS
    float withGlass = shadow2D(shadowtex0, c).x;
    if (opaque - withGlass < 0.01) return vec3(opaque);
    // Light that passed through stained glass scatters VL_GLASS_BOOST times more: the colored
    // cone glows like tinted fog (BLISS-style), white daylight stays a subtle haze.
    return vec3(withGlass) + (opaque - withGlass) * glassTint(texture2D(shadowcolor0, c.xy)) * VL_GLASS_BOOST;
  #else
    return vec3(opaque);
  #endif
}

uniform ivec2 eyeBrightnessSmooth;

vec3 volumetricLight(vec3 playerPos, bool isSky, float dither) {
    float dist = length(playerPos);
    vec3 dir = playerPos / max(dist, 1e-4);
    float rayLen = isSky ? shadowDistance * 0.5 : min(dist, shadowDistance * 0.9);

    // Enclosed spaces (rooms, caves, dense forest): the air is dustier and rays are short, so
    // without a boost shafts through windows would be invisible. "Enclosed" = the space around the
    // camera is in shadow, tested in the shadow map (same for every pixel; a skylight-based test
    // failed for rooms with glass roofs, which let sky light in).
    float lit = 0.0;
    lit += dot(shaftTransmittance((shadowProjection * (shadowModelView * vec4( 3.0, 0.5,  0.0, 1.0))).xyz), vec3(0.333));
    lit += dot(shaftTransmittance((shadowProjection * (shadowModelView * vec4(-3.0, 0.5,  0.0, 1.0))).xyz), vec3(0.333));
    lit += dot(shaftTransmittance((shadowProjection * (shadowModelView * vec4( 0.0, 0.5,  3.0, 1.0))).xyz), vec3(0.333));
    lit += dot(shaftTransmittance((shadowProjection * (shadowModelView * vec4( 0.0, 0.5, -3.0, 1.0))).xyz), vec3(0.333));
    lit += dot(shaftTransmittance((shadowProjection * (shadowModelView * vec4( 0.0, 2.0,  0.0, 1.0))).xyz), vec3(0.333));
    lit += dot(shaftTransmittance((shadowProjection * (shadowModelView * vec4( 0.0, 0.0,  0.0, 1.0))).xyz), vec3(0.333));
    float indoor = 1.0 - smoothstep(0.35, 0.85, lit / (6.0 * VL_GLASS_BOOST * 0.35 + 6.0 * 0.65) * 1.0);
    indoor = max(indoor, 1.0 - smoothstep(0.25, 0.85, float(eyeBrightnessSmooth.y) / 240.0));
  #if defined(DIM_END)
    float sigma = 0.006;
  #else
    // Thicker air in the morning/evening and in rain, thin haze at noon.
    float e = abs(sunElevation());
    float sigma = mix(0.0040, 0.0010, smoothstep(0.05, 0.5, e)) + rainStrength * 0.003;
  #endif
    sigma = (sigma + indoor * 0.035) * VL_DENSITY;

    vec3 s0 = (shadowProjection * (shadowModelView * vec4(0.0, 0.0, 0.0, 1.0))).xyz;
    vec3 s1 = (shadowProjection * (shadowModelView * vec4(dir * rayLen, 1.0))).xyz;

    // In-scattering integral: each segment adds light * (1 - exp(-sigma ds)), attenuated by the
    // air between it and the camera. Segments get longer with distance (t^2 spacing).
    vec3 inscatter = vec3(0.0);
    float prev = 0.0;
    for (int i = 0; i < VL_SAMPLES; i++) {
        float t = (float(i) + dither) / float(VL_SAMPLES);
        float t2 = t * t;
        float d0 = prev * rayLen;
        float t1 = (float(i) + 1.0) / float(VL_SAMPLES);
        float ds = (t1 * t1 - prev) * rayLen;
        prev = t1 * t1;
        inscatter += shaftTransmittance(mix(s0, s1, t2)) * exp(-sigma * d0) * (1.0 - exp(-sigma * ds));
    }

    vec3 direct, ambientSky;
    lightColors(direct, ambientSky);
    float cosL = dot(dir, lightDirPlayer());
    float phase = 0.12 + phaseHG(cosL, 0.72) * 0.9;           // strong forward scattering
    // Outdoors scaled down: the procedural sky already contains the average haze; VL adds shafts.
    return direct * inscatter * phase * mix(0.3, 0.8, indoor) * VL_STRENGTH;
}
#endif
#endif


// ---- Lens flare ------------------------------------------------------------------------------
// Ghost reflections mirrored through the screen center, an optional halo ring and an anamorphic
// streak. Only when the sun disk itself is visible (sampled depth around the sun).
#ifdef LENS_FLARE
vec3 ghost(vec2 p, vec2 center, float radius, vec3 color) {
    float d = length((p - center) * vec2(aspectRatio, 1.0));
    float disk = 1.0 - smoothstep(radius * 0.75, radius, d);
    float rim = smoothstep(radius * 0.55, radius, d) * disk;       // brighter edge, like real ghosts
    return color * (disk * 0.6 + rim * 0.8);
}

vec3 lensFlare(vec2 uv, vec2 sunUV, float strength) {
    vec2 axis = vec2(0.5) - sunUV;                                  // sun -> screen center
    vec3 f = vec3(0.0);
    f += ghost(uv, sunUV + axis * 0.45, 0.030, vec3(0.30, 0.55, 1.00) * 0.25);
    f += ghost(uv, sunUV + axis * 0.80, 0.060, vec3(0.25, 0.90, 0.45) * 0.12);
    f += ghost(uv, sunUV + axis * 1.25, 0.020, vec3(1.00, 0.70, 0.30) * 0.35);
    f += ghost(uv, sunUV + axis * 1.55, 0.090, vec3(0.55, 0.35, 1.00) * 0.07);
    f += ghost(uv, sunUV + axis * 1.90, 0.045, vec3(1.00, 0.45, 0.25) * 0.15);
    f += ghost(uv, sunUV + axis * 2.30, 0.140, vec3(0.30, 0.60, 1.00) * 0.05);
  #if LENS_FLARE_STYLE >= 1
    // Halo: thin ring around the screen center, strongest on the side facing the sun.
    vec2 hv = (uv - 0.5) * vec2(aspectRatio, 1.0);
    float ring = exp(-abs(length(hv) - 0.42) * 60.0);
    vec2 sd = normalize(-axis * vec2(aspectRatio, 1.0) + 1e-5);
    float facing = saturate(dot(normalize(hv + 1e-5), sd));
    f += vec3(0.9, 0.75, 1.0) * ring * facing * facing * 0.10;
  #endif
  #if LENS_FLARE_STYLE >= 2
    vec2 sv = (uv - sunUV) * vec2(aspectRatio, 1.0);
    f += vec3(0.45, 0.65, 1.00) * exp(-abs(sv.y) * 260.0) * exp(-abs(sv.x) * 2.5) * 0.6;
  #endif
    return f * strength * LENS_FLARE_STRENGTH;
}
#endif

void main() {
    vec3 result = vec3(0.0);
    float dither = interleavedGradientNoise(gl_FragCoord.xy);

#ifdef BLOOM
    // Wide, energy-conserving bloom: average of increasingly blurred levels.
    vec3 bloom = blurLod(texcoord, 2.0) * 0.30
               + blurLod(texcoord, 3.0) * 0.25
               + blurLod(texcoord, 4.0) * 0.20
               + blurLod(texcoord, 5.0) * 0.15
               + blurLod(texcoord, 6.0) * 0.10;
    result += min(bloom, vec3(200.0)) * BLOOM_STRENGTH;
#endif

#ifdef GODRAYS
#if defined(DIM_OVERWORLD)
    // Sun position on screen.
    vec4 sunClip = gbufferProjection * vec4(sunPosition, 1.0);
    if (sunClip.w > 0.0) {
        vec2 sunUV = sunClip.xy / sunClip.w * 0.5 + 0.5;
        vec3 direct, ambientSky;
        lightColors(direct, ambientSky);
        float e = sunElevation();
        // Fade when the sun leaves the screen and at night/rain.
        vec2 off = abs(sunUV - 0.5);
        float onScreen = 1.0 - smoothstep(0.45, 0.85, max(off.x, off.y));
        float strength = onScreen * smoothstep(-0.02, 0.10, e) * (1.0 - rainStrength);
        if (strength > 0.0) {
            // March from the pixel toward the sun, counting unoccluded sky (depth == 1).
            vec2 delta = (sunUV - texcoord) / float(GODRAYS_SAMPLES);
            vec2 uv = texcoord + delta * dither;
            float sky = 0.0;
            for (int i = 0; i < GODRAYS_SAMPLES; i++) {
                vec2 c = clamp(uv, vec2(0.0), vec2(1.0));
                sky += step(1.0, texture2D(depthtex0, c).x);
                uv += delta;
            }
            sky /= float(GODRAYS_SAMPLES);
            // Falloff with screen distance to the sun (aspect corrected).
            vec2 d = (texcoord - sunUV) * vec2(aspectRatio, 1.0);
            float falloff = exp(-length(d) * 2.2);
            vec3 rayColor = sunColorAt(e) * 0.4;
            result += rayColor * sky * falloff * strength * GODRAYS_STRENGTH;
        }
    }
#endif
#endif

#ifdef VOLUMETRIC_LIGHT
#ifdef SHADOWS
#if !defined(DIM_NETHER)
    if (isEyeInWater == 0) {
        float depth = texture2D(depthtex0, texcoord).x;
        vec4 vp = gbufferProjectionInverse * vec4(vec3(texcoord, depth) * 2.0 - 1.0, 1.0);
        vec3 playerPos = (gbufferModelViewInverse * vec4(vp.xyz / vp.w, 1.0)).xyz;
        result += volumetricLight(playerPos, depth >= 1.0, dither);
    }
#endif
#endif
#endif

#ifdef LENS_FLARE
#if defined(DIM_OVERWORLD)
    {
        vec4 sc = gbufferProjection * vec4(sunPosition, 1.0);
        if (sc.w > 0.0) {
            vec2 sunUV = sc.xy / sc.w * 0.5 + 0.5;
            // Sun visibility: 3x3 depth taps around the sun position (0 when it is behind terrain).
            vec2 px = 6.0 / vec2(viewWidth, viewHeight);
            float vis = 0.0;
            for (int y = -1; y <= 1; y++)
                for (int x = -1; x <= 1; x++) {
                    vec2 c = sunUV + vec2(float(x), float(y)) * px;
                    float inside = step(0.0, c.x) * step(c.x, 1.0) * step(0.0, c.y) * step(c.y, 1.0);
                    vis += inside * step(1.0, texture2D(depthtex0, c).x);
                }
            vis /= 9.0;
            float e = sunElevation();
            float strength = vis * smoothstep(0.0, 0.12, e) * (1.0 - rainStrength) * float(isEyeInWater == 0);
            if (strength > 0.0) result += lensFlare(texcoord, sunUV, strength) * sunColorAt(e);
        }
    }
#endif
#endif

    gl_FragData[0] = vec4(result, 1.0);
}
#endif
