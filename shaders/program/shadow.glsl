// Shadow pass: renders the scene from the sun/moon into shadowtex0/1 + shadowcolor0.
#define SHADOW_PASS
#include "/lib/common.glsl"
#include "/lib/shadow.glsl"

varying vec2 texcoord;
varying vec4 glcolor;
varying float isWater;

#ifdef VSH
attribute vec4 mc_Entity;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    glcolor = gl_Color;
    isWater = (mc_Entity.x == 8.0 || mc_Entity.x == 9.0) ? 1.0 : 0.0;
    vec4 pos = ftransform();                      // shadow matrices are active in this pass
    pos.xyz = distortShadow(pos.xyz);
    gl_Position = pos;
}
#endif

#ifdef FSH
uniform sampler2D texture;

void main() {
    // Water should not darken or tint the sea floor (caustics come later).
    if (isWater > 0.5) discard;
    vec4 color = texture2D(texture, texcoord) * glcolor;
    if (color.a < 0.1) discard;
    gl_FragData[0] = color;
}
#endif
