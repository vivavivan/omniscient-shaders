// final: exposure + tonemapping + gamma.

#include "/lib/common.glsl"

varying vec2 texcoord;

#ifdef VSH
void main() {
    gl_Position = ftransform();
    texcoord = gl_MultiTexCoord0.xy;
}
#endif

#ifdef FSH
uniform sampler2D colortex0;
uniform float viewWidth;
uniform float viewHeight;
uniform sampler2D colortex5;            // additive light from composite1

// ACES filmic curve, fitted approximation by Krzysztof Narkowicz (2015).
vec3 tonemapACES(vec3 x) {
    return saturate((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14));
}

void main() {
    vec3 hdr = texture2D(colortex0, texcoord).rgb;
#if DEBUG_VIEW == 0
  #ifdef BLOOM
    hdr *= 1.0 - BLOOM_STRENGTH;                       // bloom replaces, not adds
  #endif
    // bloom, volumetric light, god rays, flare. Small 5-tap blur: hides the per-pixel dither noise
    // of the volumetric light (shimmered while moving); bloom/rays are smooth anyway.
    vec2 px = 1.5 / vec2(viewWidth, viewHeight);
    vec3 add = texture2D(colortex5, texcoord).rgb * 0.4
             + (texture2D(colortex5, texcoord + vec2(px.x, px.y)).rgb + texture2D(colortex5, texcoord - vec2(px.x, px.y)).rgb
              + texture2D(colortex5, texcoord + vec2(px.x, -px.y)).rgb + texture2D(colortex5, texcoord - vec2(px.x, -px.y)).rgb) * 0.15;
    hdr += add;
#endif
    hdr *= EXPOSURE;
    // Safety net: Metal's min/max return the non-NaN operand, so this also scrubs NaN/Inf that
    // would otherwise flicker black/white. Root causes are guarded where they arise.
    hdr = min(max(hdr, vec3(0.0)), vec3(65000.0));
#if DEBUG_VIEW == 0
    vec3 ldr = tonemapACES(hdr);
#else
    vec3 ldr = saturate(hdr);
#endif
    gl_FragColor = vec4(toGamma(ldr), 1.0);
}
#endif
