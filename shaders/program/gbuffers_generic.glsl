// Generic gbuffers program.
// Wrapper defines: VSH or FSH, a DIM_* macro, and optionally
//   GB_NO_TEXTURE   - geometry without texture (sky, lines)
//   GB_UNLIT        - not lit by the deferred pass (sky, clouds); written as plain color
//   GB_OVERLAY      - only adds color on top of lit geometry (glint, spider eyes): colortex0 only
//   GB_FORWARD      - runs after the deferred pass (translucents, weather): lit right here
//   GB_ENTITY_COLOR - apply entityColor (hurt/creeper flash)
//   GB_TERRAIN      - has mc_Entity block ids
//   GB_HAND         - first-person hand
//   GB_WEATHER      - rain/snow: bright, translucent streaks
//   GB_DISCARD      - draw nothing (vanilla sky dome/stars; see lib/sky.glsl)
//
// Deferred programs write: colortex0 = albedo (gamma), colortex1 = player-space normal,
// colortex2 = (block light, sky light, material/10, lit flag).
// Forward programs write linear lit color to colortex0.
// The DRAWBUFFERS comment is emitted per program by tools/gen_wrappers.py (OptiFine reads it as
// plain text, independent of #if branches, so it must not live in shared code).

#include "/lib/common.glsl"
#ifdef GB_FORWARD
  #include "/lib/shadow.glsl"
  #include "/lib/lighting.glsl"
  #include "/lib/sky.glsl"
#endif

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying vec3 normalPlayer;
varying vec3 playerPos;
varying float material;

#ifdef VSH
#ifdef GB_TERRAIN
attribute vec4 mc_Entity;
#endif
#ifndef GB_FORWARD
uniform mat4 gbufferModelViewInverse;
#endif

void main() {
    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    gl_Position = gl_ProjectionMatrix * viewPos;
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = remapLightmap((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy);
    glcolor  = gl_Color;
    playerPos = (gbufferModelViewInverse * viewPos).xyz;
    normalPlayer = normalize(mat3(gbufferModelViewInverse) * (gl_NormalMatrix * gl_Normal));
    material = MAT_DEFAULT;
#ifdef GB_TERRAIN
    material = foliageMaterial(mc_Entity.x);
#endif
#ifdef GB_HAND
    material = MAT_HAND;
#endif
}
#endif

#ifdef FSH
uniform sampler2D texture;
#ifdef GB_ENTITY_COLOR
uniform vec4 entityColor;
#endif

void main() {
#ifdef GB_DISCARD
    discard;                                // vanilla sky geometry: replaced by the procedural sky
#endif
    vec4 color = glcolor;
#ifndef GB_NO_TEXTURE
    color *= texture2D(texture, texcoord);
#endif
#ifdef GB_ENTITY_COLOR
    color.rgb = mix(color.rgb, entityColor.rgb, entityColor.a);
#endif
    // OptiFine M6 has no alphaTestRef uniform: alpha test in the shader.
    if (color.a < 0.1) discard;

    vec3 n = normalPlayer;
    if (dot(n, n) < 0.01) n = vec3(0.0, 1.0, 0.0);              // particles etc. without normals
    n = normalize(n);

#if defined(GB_FORWARD)
    float dither = interleavedGradientNoise(gl_FragCoord.xy);
  #ifdef GB_WEATHER
    // Rain/snow: thin, bright streaks lit by the sky, not dark lit surfaces.
    vec3 direct, ambientSky;
    lightColors(direct, ambientSky);
    vec3 lit = toLinear(color.rgb) * (ambientSky * 2.5 + direct * 0.3 + vec3(0.03)) * (0.3 + 0.7 * lmcoord.y);
    color.a *= 0.45;
  #else
    vec3 lit = shade(toLinear(color.rgb), n, lmcoord, playerPos, material, dither);
  #endif
    lit = applyFog(lit, playerPos);
  #if DEBUG_VIEW == 2
    lit *= dimensionDebugColor();
  #endif
    gl_FragData[0] = vec4(lit, color.a);

#elif defined(GB_OVERLAY)
    gl_FragData[0] = color;

#else
    gl_FragData[0] = color;
    gl_FragData[1] = vec4(n * 0.5 + 0.5, 1.0);
  #ifdef GB_UNLIT
    gl_FragData[2] = vec4(0.0, 0.0, 0.0, 0.0);
  #else
    gl_FragData[2] = vec4(lmcoord, material * 0.1, 1.0);
  #endif
#endif
}
#endif
