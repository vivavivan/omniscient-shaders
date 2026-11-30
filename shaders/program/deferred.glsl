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
        color = color * 0.9 + skyBase(dir);
#else
        color = skyColor(dir, true) + color * 1.5;
#endif
    } else if (data.a > 0.5) {
        vec3 normal = normalize(texture2D(colortex1, texcoord).xyz * 2.0 - 1.0);
        float material = floor(data.b * 10.0 + 0.5);
        float dither = interleavedGradientNoise(gl_FragCoord.xy);

        color = shade(color, normal, data.rg, playerPos, material, dither);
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
