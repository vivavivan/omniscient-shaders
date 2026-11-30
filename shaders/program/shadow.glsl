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
    // Water: light blue filter, alpha 1.0 marks it as water for the lookups (stained glass alpha
    // is always < 1). Its depth goes into shadowtex0 like other translucents.
    if (isWater > 0.5) { gl_FragData[0] = vec4(0.6, 0.8, 0.9, 1.0); return; }
    vec4 color = texture2D(texture, texcoord) * glcolor;
    if (color.a < 0.1) discard;
    color.a = min(color.a, 0.98);
    gl_FragData[0] = color;
}
#endif
