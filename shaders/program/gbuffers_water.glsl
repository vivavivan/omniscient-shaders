// gbuffers_water: translucent terrain (water, stained glass, ice), lit forward.
// Water gets procedural wave normals, Fresnel, sky + sun reflection and depth-based absorption.
// colortex3 = (encoded view normal, fresnel, sky light) for water, 0 otherwise (used by SSR).

#include "/lib/common.glsl"
#include "/lib/shadow.glsl"
#include "/lib/lighting.glsl"
#include "/lib/sky.glsl"

varying vec2 texcoord;
varying vec2 lmcoord;
varying vec4 glcolor;
varying vec3 normalPlayer;
varying vec3 playerPos;
varying float isWater;

#ifdef VSH
attribute vec4 mc_Entity;

void main() {
    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    gl_Position = gl_ProjectionMatrix * viewPos;
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord  = remapLightmap((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy);
    glcolor  = gl_Color;
    playerPos = (gbufferModelViewInverse * viewPos).xyz;
    normalPlayer = normalize(mat3(gbufferModelViewInverse) * (gl_NormalMatrix * gl_Normal));
    isWater = (mc_Entity.x == 8.0 || mc_Entity.x == 9.0) ? 1.0 : 0.0;
}
#endif

#ifdef FSH
uniform sampler2D texture;
uniform sampler2D depthtex1;
uniform mat4 gbufferModelView;
uniform mat4 gbufferProjectionInverse;
uniform float viewWidth;
uniform float viewHeight;
uniform int isEyeInWater;

float waterHeight(vec2 p) {
    float t = frameTimeCounter * WATER_WAVE_SPEED;
    float h = noise2D(p * 0.55 + vec2(t * 0.35, t * 0.22)) * 0.55;
    h += noise2D(p * 1.30 + vec2(-t * 0.55, t * 0.40)) * 0.30;
    h += noise2D(p * 3.10 + vec2(t * 0.90, -t * 0.70)) * 0.15;
    return h;
}

vec3 waterNormal(vec3 worldPos, vec3 flatNormal) {
    if (flatNormal.y < 0.5) return flatNormal;            // waterfalls / sides: keep flat
    const float eps = 0.08;
    vec2 p = worldPos.xz;
    float h0 = waterHeight(p);
    float hx = waterHeight(p + vec2(eps, 0.0));
    float hz = waterHeight(p + vec2(0.0, eps));
    float s = 0.35 * WATER_WAVE_STRENGTH;
    return normalize(vec3(-(hx - h0) / eps * s, 1.0, -(hz - h0) / eps * s));
}

// Spheremap normal encoding (Lambert azimuthal; view-space normals)
vec2 encodeNormal(vec3 n) {
    float p = sqrt(max(n.z * 8.0 + 8.0, 1e-5));
    return n.xy / p + 0.5;
}

float linearDepth(float d) {
    vec4 v = gbufferProjectionInverse * vec4(0.0, 0.0, d * 2.0 - 1.0, 1.0);
    return -v.z / v.w;
}

void main() {
    vec4 tex = texture2D(texture, texcoord) * glcolor;
    float dither = interleavedGradientNoise(gl_FragCoord.xy);
    vec3 n = normalize(normalPlayer);

    if (isWater < 0.5) {
        // Stained glass, ice, ...: plain forward shading.
        if (tex.a < 0.1) discard;
        vec3 lit = shade(toLinear(tex.rgb), n, lmcoord, playerPos, MAT_DEFAULT, dither);
        gl_FragData[0] = vec4(applyFog(lit, playerPos), tex.a);
        gl_FragData[1] = vec4(0.0);
        return;
    }

    vec3 worldPos = playerPos + cameraPosition;
    vec3 wn = waterNormal(worldPos, n);
    vec3 V = safeNormalize(playerPos, vec3(0.0, 0.0, 1.0));   // camera -> surface
    if (isEyeInWater == 1) wn = -wn;                          // looking up from below

    float cosV = saturate(dot(-V, wn));
    float fresnel = 0.02 + 0.98 * pow(1.0 - cosV, 5.0);       // Schlick, F0 of water
    if (isEyeInWater == 1) fresnel *= 0.3;

    // Reflection of the sky (scene reflections are added later by SSR in composite).
    vec3 R = reflect(V, wn);
    R.y = abs(R.y);
    float skyVis = lmcoord.y * lmcoord.y;
    vec3 refl = skyColor(R, false) * skyVis;

    // Sun/moon specular highlight, shadowed (sparkles on the waves).
    vec3 direct, ambientSky;
    lightColors(direct, ambientSky);
    vec3 L = lightDirPlayer();
    float NdotL = saturate(dot(n, L));
    vec3 transmit = directTransmittance(n, lmcoord, playerPos, MAT_DEFAULT, max(NdotL, 0.2), dither);
    float specPow = 900.0;
    float spec = pow(saturate(dot(R, L)), specPow) * (specPow + 8.0) / 25.0;
    vec3 sunSpec = direct * transmit * spec * fresnel * 2.5;

    // Water body: vanilla tint, lit; absorption by thickness (opaque depth behind - surface depth).
    vec2 screenUV = gl_FragCoord.xy / vec2(viewWidth, viewHeight);
    float thickness = max(linearDepth(texture2D(depthtex1, screenUV).x) - linearDepth(gl_FragCoord.z), 0.0);
    float bodyAlpha = 1.0 - exp(-thickness * 0.18 / WATER_CLARITY);
    bodyAlpha = clamp(bodyAlpha, 0.12, 0.92);
    if (isEyeInWater == 1) bodyAlpha = 0.35;
    vec3 body = shade(toLinear(glcolor.rgb) * vec3(0.55, 0.85, 1.0), n, lmcoord, playerPos, MAT_DEFAULT, dither) * 0.5;

    // Exact blend: out = refl*F + (1-F)*(body*a + dst*(1-a)) with src-alpha blending.
    float A = fresnel + (1.0 - fresnel) * bodyAlpha;
    vec3 src = (refl * fresnel + (1.0 - fresnel) * bodyAlpha * body + sunSpec) / max(A, 1e-3);
    src = applyFog(src, playerPos);

    vec3 viewNormal = normalize(mat3(gbufferModelView) * wn);
    gl_FragData[0] = vec4(src, A);
    gl_FragData[1] = vec4(encodeNormal(viewNormal), fresnel, max(lmcoord.y, 0.01));
}
#endif
