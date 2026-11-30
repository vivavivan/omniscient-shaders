// Generic forward gbuffers program (minimal pipeline, step 1).
// Wrapper defines: VSH or FSH, a DIM_* macro, and optionally
//   GB_NO_TEXTURE   - geometry without texture (sky, lines)
//   GB_NO_LIGHTMAP  - unlit geometry (sky, clouds, glint, spider eyes)
//   GB_NO_FOG       - skip fog (sky)
//   GB_ENTITY_COLOR - apply entityColor (hurt/creeper flash)

#include "/lib/common.glsl"

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying float fogDist;

#ifdef VSH
void main() {
    gl_Position = ftransform();
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    glcolor  = gl_Color;
    fogDist  = length((gl_ModelViewMatrix * gl_Vertex).xyz);
}
#endif

#ifdef FSH
uniform sampler2D texture;
uniform sampler2D lightmap;
#ifdef GB_ENTITY_COLOR
uniform vec4 entityColor;
#endif

void main() {
    vec4 color = glcolor;
#ifndef GB_NO_TEXTURE
    color *= texture2D(texture, texcoord);
#endif
#ifdef GB_ENTITY_COLOR
    color.rgb = mix(color.rgb, entityColor.rgb, entityColor.a);
#endif
#ifndef GB_NO_LIGHTMAP
    color.rgb *= texture2D(lightmap, lmcoord).rgb;
#endif
    // OptiFine M6 has no alphaTestRef uniform: alpha test in the shader.
    if (color.a < 0.1) discard;

#if defined(VANILLA_FOG) && !defined(GB_NO_FOG)
    float fog = saturate((fogDist - gl_Fog.start) * gl_Fog.scale);
    color.rgb = mix(color.rgb, gl_Fog.color.rgb, fog);
#endif

#if DEBUG_VIEW == 1 && !defined(GB_NO_LIGHTMAP)
    color.rgb = vec3(lmcoord, 0.0);
#elif DEBUG_VIEW == 2
    color.rgb *= dimensionDebugColor();
#endif

/* DRAWBUFFERS:0 */
    gl_FragData[0] = color;
}
#endif
