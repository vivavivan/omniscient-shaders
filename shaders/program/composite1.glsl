// composite1: bloom (from colortex0 mipmaps) + screen-space god rays -> colortex5.
// final: scene * (1 - BLOOM_STRENGTH) + colortex5 (energy conserving: no global haze).

/*
const bool colortex0MipmapEnabled = true;
const int colortex5Format = R11F_G11F_B10F;
*/

#include "/lib/common.glsl"
#include "/lib/shadow.glsl"
#include "/lib/lighting.glsl"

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

void main() {
    vec3 result = vec3(0.0);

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
            float dither = interleavedGradientNoise(gl_FragCoord.xy);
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

    gl_FragData[0] = vec4(result, 1.0);
}
#endif
