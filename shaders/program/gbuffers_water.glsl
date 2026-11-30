// gbuffers_water: translucent terrain (water, stained glass, ice), lit forward.
// Water gets procedural wave normals, Fresnel, sky + sun reflection and depth-based absorption.
// Water does NOT blend into colortex0: alpha blending can only darken the floor uniformly, it
// cannot absorb per color channel. Instead it writes its data and composite combines
// refraction + per-channel absorption + scattering + reflection:
//   colortex3 = (encoded view normal, fresnel, sky light)    [water only, else 0]
//   colortex4 = (sky reflection + sun specular, scatter light)
// Stained glass / ice still blend into colortex0 as usual.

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
uniform mat4 gbufferModelView;
uniform int isEyeInWater;

// Smooth value noise: 4 taps with cubic weights. Plain bilinear noise has creases in its
// derivative, which showed up as sharp "crumpled foil" lines in the reflections.
float smoothNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float res = float(noiseTextureResolution);
    float a = texture2D(noisetex, (i + vec2(0.5, 0.5)) / res).r;
    float b = texture2D(noisetex, (i + vec2(1.5, 0.5)) / res).r;
    float c = texture2D(noisetex, (i + vec2(0.5, 1.5)) / res).r;
    float d = texture2D(noisetex, (i + vec2(1.5, 1.5)) / res).r;
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Height field in blocks: a few directional swells (smooth, analytic) + gentle noise breakup.
float waterHeight(vec2 p, float detail) {
    float t = frameTimeCounter * WATER_WAVE_SPEED;
    float h = 0.0;
    h += 0.050 * sin(dot(p, vec2( 0.80,  0.60)) * 0.90 + t * 1.10);
    h += 0.035 * sin(dot(p, vec2(-0.45,  0.89)) * 1.40 + t * 1.45);
    h += 0.022 * sin(dot(p, vec2( 0.97, -0.24)) * 2.30 + t * 1.90);
    h += 0.045 * (smoothNoise(p * 0.45 + vec2(t * 0.20, t * 0.13)) - 0.5);
    h += 0.020 * detail * (smoothNoise(p * 1.30 + vec2(-t * 0.35, t * 0.28)) - 0.5);
    return h;
}

vec3 waterNormal(vec3 worldPos, vec3 flatNormal, float dist) {
    if (flatNormal.y < 0.5) return flatNormal;            // waterfalls / sides: keep flat
    // Fewer small ripples far away: they would only alias into noise.
    float detail = 1.0 - smoothstep(8.0, 40.0, dist);
    float strength = WATER_WAVE_STRENGTH * mix(0.45, 1.0, detail);
    const float eps = 0.05;
    vec2 p = worldPos.xz;
    float h0 = waterHeight(p, detail);
    float hx = waterHeight(p + vec2(eps, 0.0), detail);
    float hz = waterHeight(p + vec2(0.0, eps), detail);
    return normalize(vec3(-(hx - h0) / eps * strength, 1.0, -(hz - h0) / eps * strength));
}

// Spheremap normal encoding (Lambert azimuthal; view-space normals)
vec2 encodeNormal(vec3 n) {
    float p = sqrt(max(n.z * 8.0 + 8.0, 1e-5));
    return n.xy / p + 0.5;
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
        gl_FragData[2] = vec4(0.0);
        return;
    }

    vec3 worldPos = playerPos + cameraPosition;
    vec3 wn = waterNormal(worldPos, n, length(playerPos));
    vec3 V = safeNormalize(playerPos, vec3(0.0, 0.0, 1.0));   // camera -> surface
    if (isEyeInWater == 1) wn = -wn;                          // looking up from below

    float cosV = saturate(dot(-V, wn));
    // Schlick with F0 of water, capped: a perfect mirror at grazing angles hides the water body
    // completely and makes every small wave look like chrome.
    // Cap 0.5: standing at the shore the view is grazing (fresnel 0.4-0.8), and reflecting the
    // bright sky that strongly made the water read as white ice.
    float fresnel = min(0.02 + 0.98 * pow(1.0 - cosV, 5.0), 0.4);
    if (isEyeInWater == 1) fresnel *= 0.3;

    // Sky reflection (SSR in composite replaces it where scene geometry is hit).
    vec3 R = reflect(V, wn);
    // Grazing reflections would show the almost white horizon; a rough surface averages over a
    // cone that reaches higher, bluer sky -> tilt the lookup up a little.
    R.y = max(abs(R.y), 0.08);
    R = normalize(R);
    float skyVis = lmcoord.y * lmcoord.y;
    // Ripples blur the reflection and absorb some light: not a perfect mirror. Stylized darker
    // than physical, otherwise shore views (grazing, ~40 % sky) read as pale ice. The vanilla
    // water texture modulates it so the surface keeps visible structure.
    float texVar = clamp(dot(texture2D(texture, texcoord).rgb, vec3(0.333)) * 1.7, 0.55, 1.35);
    vec3 refl = skyReflection(R) * skyVis * 0.55 * texVar;

    // Sun/moon specular highlight, shadowed (sparkles on the waves).
    vec3 direct, ambientSky;
    lightColors(direct, ambientSky);
    vec3 L = lightDirPlayer();
    float NdotL = saturate(dot(n, L));
    vec3 transmit = directTransmittance(n, lmcoord, playerPos, MAT_DEFAULT, max(NdotL, 0.2), dither);
    float specPow = 900.0;
    float spec = pow(saturate(dot(R, L)), specPow) * (specPow + 8.0) / 25.0;
    refl += direct * transmit * spec * 2.5;

    // Light available for in-water scattering (scalar; the water color is applied in composite).
    vec3 inLight = direct * NdotL * transmit + ambientSky * lmcoord.y + blockLightColor(lmcoord.x);
    float scatterLight = dot(inLight, vec3(0.3, 0.5, 0.2));

    vec3 viewNormal = normalize(mat3(gbufferModelView) * wn);
    gl_FragData[0] = vec4(0.0);                                // alpha 0: leaves the scene untouched
    gl_FragData[1] = vec4(encodeNormal(viewNormal), fresnel, max(lmcoord.y, 0.01));
    gl_FragData[2] = vec4(refl, scatterLight);
}
#endif
