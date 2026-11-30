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
uniform sampler2D colortex5;            // bloom + god rays (composite1)

// ACES filmic curve, fitted approximation by Krzysztof Narkowicz (2015).
vec3 tonemapACES(vec3 x) {
    return saturate((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14));
}

void main() {
    vec3 hdr = texture2D(colortex0, texcoord).rgb;
#if defined(BLOOM) || defined(GODRAYS)
    #if DEBUG_VIEW == 0
      #ifdef BLOOM
    hdr *= 1.0 - BLOOM_STRENGTH;                       // bloom replaces, not adds
      #endif
    hdr += texture2D(colortex5, texcoord).rgb;
    #endif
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
