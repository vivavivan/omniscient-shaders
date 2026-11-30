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
#include "/lib/water.glsl"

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
    // 1 = water, 2 = nether portal (glows), 0 = other translucents (stained glass, ice)
    isWater = (mc_Entity.x == 8.0 || mc_Entity.x == 9.0) ? 1.0 : (mc_Entity.x == 90.0 ? 2.0 : 0.0);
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

// Falling water: streaks stretched along the fall direction, scrolling down.
vec3 waterfallNormal(vec3 worldPos, vec3 flatNormal) {
    float t = frameTimeCounter * WATER_WAVE_SPEED;
    // Horizontal coordinate along the face, vertical coordinate scrolls downward.
    vec3 side = normalize(cross(flatNormal, vec3(0.0, 1.0, 0.0)) + 1e-5);
    float u = dot(worldPos, side);
    vec2 q = vec2(u * 1.3, worldPos.y * 0.35 + t * 1.6);   // coarse: finer streaks alias into speckles
    const float eps = 0.04;
    float h0 = smoothNoise(q);
    float hu = smoothNoise(q + vec2(eps * 1.3, 0.0));
    float hv = smoothNoise(q + vec2(0.0, eps * 0.35));
    float s = 0.6 * WATER_WAVE_STRENGTH;
    vec3 up = vec3(0.0, 1.0, 0.0);
    return normalize(flatNormal - side * (hu - h0) / eps * s * 0.25 - up * (hv - h0) / eps * s * 0.25);
}

vec3 waterNormal(vec3 worldPos, vec3 flatNormal, float dist) {
    if (flatNormal.y < 0.5) return waterfallNormal(worldPos, flatNormal);
    // Fewer small ripples far away: they would only alias into noise.
    float detail = 1.0 - smoothstep(8.0, 40.0, dist);
    // Calm by default: big waves break reflections into noise (reference: still river water).
    float strength = WATER_WAVE_STRENGTH * 0.55 * mix(0.45, 1.0, detail);
    vec2 p = worldPos.xz;
    // Flowing water: its top face is tilted toward downhill, so normal.xz is the flow direction.
    // Shift the wave pattern along it (and make it choppier) so the water visibly runs.
    vec2 slope = flatNormal.xz;
    float flowing = smoothstep(0.02, 0.10, length(slope));
    if (flowing > 0.0) {
        p -= normalize(slope) * frameTimeCounter * WATER_WAVE_SPEED * 1.6 * flowing;
        strength *= 1.0 + flowing;
    }
    const float eps = 0.05;
    float h0 = waterHeight(p, detail);
    float hx = waterHeight(p + vec2(eps, 0.0), detail);
    float hz = waterHeight(p + vec2(0.0, eps), detail);
    vec3 wn = normalize(vec3(-(hx - h0) / eps * strength, 1.0, -(hz - h0) / eps * strength));
    // keep the tilt of sloped (flowing) faces
    return normalize(wn + vec3(slope.x, 0.0, slope.y));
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

    if (isWater < 0.5 || isWater > 1.5) {
        // Stained glass, ice, portals...: plain forward shading.
        if (tex.a < 0.1) discard;
        vec3 lit = shade(toLinear(tex.rgb), n, lmcoord, playerPos, MAT_DEFAULT, dither);
  #ifdef EMISSIVE_BLOCKS
        if (isWater > 1.5) lit += toLinear(tex.rgb) * EMISSIVE_STRENGTH * 0.6;   // portal glow
  #endif
        // Portals arrive with (near) zero alpha here (vertex color), which made them invisible:
        // give them a fixed opacity.
        float alpha = isWater > 1.5 ? 0.8 : tex.a;
        gl_FragData[0] = vec4(applyFog(lit, playerPos), alpha);
        gl_FragData[1] = vec4(0.0);
        gl_FragData[2] = vec4(0.0);
        return;
    }

    vec3 worldPos = playerPos + cameraPosition;
    vec3 V = safeNormalize(playerPos, vec3(0.0, 0.0, 1.0));   // camera -> surface
    // Waves are computed on the upward orientation; seen from below Minecraft draws a separate
    // downward-facing face, so the normal is then flipped to face the camera.
    vec3 wn = waterNormal(worldPos, vec3(n.x, abs(n.y), n.z), length(playerPos));
    if (dot(wn, V) > 0.0) wn = -wn;

    float cosV = saturate(dot(-V, wn));
    float fresnel;
    if (isEyeInWater == 1) {
        // From below: total internal reflection at grazing angles. Physically it starts at 48.6 deg
        // (cos 0.66), which hides the world above almost entirely; stylized to grazing views only.
        // composite fills the reflected color with the underwater fog.
        fresnel = 1.0 - smoothstep(0.15, 0.35, cosV);
    } else {
        // Schlick (F0 water), lifted a bit and capped: stylized toward a clean, reflective river
        // look without turning into a chrome mirror at grazing angles.
        fresnel = min(0.05 + 0.98 * pow(1.0 - cosV, 5.0), 0.65);
    }

    // Sun/moon glint, shadowed (sparkles on the waves). Scalar; composite colors it.
    vec3 R = reflect(V, wn);
    vec3 L = lightDirPlayer();
    float NdotL = saturate(dot(n, L));
    vec3 transmit = directTransmittance(n, lmcoord, playerPos, MAT_DEFAULT, max(NdotL, 0.2), dither);
    float specPow = 900.0;
    float spec = pow(saturate(dot(R, L)), specPow) * (specPow + 8.0) / 25.0;
    spec *= dot(transmit, vec3(0.333)) * float(isEyeInWater == 0);

    // Light available for in-water scattering (the water color is applied in composite).
    vec3 direct, ambientSky;
    lightColors(direct, ambientSky);
    vec3 inLight = direct * NdotL * transmit + ambientSky * lmcoord.y + blockLightColor(lmcoord.x);
    float scatterLight = dot(inLight, vec3(0.3, 0.5, 0.2));

    // Sky visibility (no sky reflection in caves) and optional vanilla texture detail.
    float texVar = clamp(dot(texture2D(texture, texcoord).rgb, vec3(0.333)) * 1.7, 0.55, 1.35);
    float skyVis = lmcoord.y * lmcoord.y * mix(1.0, texVar, WATER_TEXTURE);

    // NOTE: OptiFine M6 ignores blend.<program>.<buffer>: every buffer is alpha-blended with its
    // OWN alpha. Data buffers must therefore write alpha = 1 (src*1 + dst*0 = exact value);
    // an alpha > 1 here multiplied the data (water turned white).
    vec3 viewNormal = normalize(mat3(gbufferModelView) * wn);
    // Cheap version of this water surface (body color + sky reflection) blended into the scene
    // image. composite only shades the *nearest* water surface, so water behind other water would
    // otherwise vanish; composite subtracts the nearest surface's own layer again (same formula).
    vec3 Rl = vec3(R.x, max(abs(R.y), 0.08), R.z);
    vec3 layerRefl = skyReflection(normalize(Rl)) * skyVis * 0.7 * waterReflTint();   // no sun glint: sparkles through water
    vec3 layer = mix(waterScatterColor() * scatterLight * 1.4, layerRefl, fresnel);
    gl_FragData[0] = vec4(layer, isEyeInWater == 1 ? 0.0 : WATER_LAYER_ALPHA);
    // fresnel doubles as the "is water" flag in composite (> 0): never exactly 0.
    gl_FragData[1] = vec4(encodeNormal(viewNormal), max(fresnel, 0.002), 1.0);
    gl_FragData[2] = vec4(spec, scatterLight, skyVis, 1.0);
}
#endif
