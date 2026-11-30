// composite: water (refraction, per-channel absorption, scattering, reflection incl. SSR)
// and underwater fog. Water data comes from gbuffers_water via colortex3/colortex4.

/*
const int colortex4Format = RGBA16F;
const vec4 colortex4ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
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
uniform sampler2D colortex3;
uniform sampler2D colortex4;
uniform int isEyeInWater;
uniform ivec2 eyeBrightnessSmooth;
uniform sampler2D depthtex0;
uniform sampler2D depthtex1;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform float near;
uniform float wetness;                  // rainStrength, smoothed over ~10 s by OptiFine
uniform mat4 gbufferModelView;

vec3 decodeNormal(vec2 enc) {
    vec2 f = enc * 4.0 - 2.0;
    float ff = dot(f, f);
    float g = sqrt(max(1.0 - ff / 4.0, 0.0));
    return normalize(vec3(f * g, 1.0 - ff / 2.0));
}

vec3 viewFromScreen(vec3 s) {
    vec4 v = gbufferProjectionInverse * vec4(s * 2.0 - 1.0, 1.0);
    return v.xyz / v.w;
}

vec3 screenFromView(vec3 v) {
    vec4 c = gbufferProjection * vec4(v, 1.0);
    return (c.xyz / c.w) * 0.5 + 0.5;
}

float linearize(float d) {
    return -viewFromScreen(vec3(0.5, 0.5, d)).z;
}

// Screen-space ray march against the opaque depth buffer. Returns (uv, hit 0/1).
vec3 traceSSR(vec3 viewPos, vec3 dir, float dither) {
    // Clip the ray at the near plane so its projection stays valid.
    float rayLen = (viewPos.z + dir.z * far > -near) ? (-near - viewPos.z) / dir.z : far;
    vec3 start = screenFromView(viewPos);
    vec3 end = screenFromView(viewPos + dir * rayLen);
    vec3 delta = end - start;

    // Shorten the ray to the screen border.
    vec2 maxT = mix((vec2(1.0) - start.xy) / max(delta.xy, vec2(1e-6)), -start.xy / min(delta.xy, vec2(-1e-6)), step(delta.xy, vec2(0.0)));
    float t = min(1.0, min(maxT.x, maxT.y));
    vec3 stepv = delta * t / float(SSR_STEPS);
    vec3 pos = start + stepv * (0.5 + dither);

    for (int i = 0; i < SSR_STEPS; i++) {
        float d = texture2D(depthtex1, pos.xy).x;
        if (pos.z > d && d < 1.0) {
            // thickness test in linear depth avoids hits "behind" thin objects
            float diff = linearize(pos.z) - linearize(d);
            float stepLin = abs(linearize(pos.z) - linearize(pos.z - stepv.z)) + 0.6;
            if (diff < stepLin * 2.0) {
                // binary refinement
                vec3 a = pos - stepv, b = pos;
                for (int j = 0; j < 4; j++) {
                    vec3 m = (a + b) * 0.5;
                    if (m.z > texture2D(depthtex1, m.xy).x) b = m; else a = m;
                }
                return vec3(b.xy, 1.0);
            }
        }
        pos += stepv;
        if (pos.x < 0.0 || pos.x > 1.0 || pos.y < 0.0 || pos.y > 1.0) break;
    }
    return vec3(0.0);
}

// Absorption per block of water (red goes first -> turquoise, darker with depth).
vec3 waterAbsorption() { return vec3(0.55, 0.16, 0.11) / WATER_CLARITY; }
// Single-scattering albedo toward the viewer: small. Most sunlight goes down into the water,
// so open water looks dark blue-green from above (at 4x this it looked pale cyan).
vec3 waterScatterColor() { return vec3(0.004, 0.022, 0.028); }

void main() {
    vec3 color = texture2D(colortex0, texcoord).rgb;
    vec4 water = texture2D(colortex3, texcoord);
    float depth0 = texture2D(depthtex0, texcoord).x;
    float dither = interleavedGradientNoise(gl_FragCoord.xy);

#ifdef RAIN_REFLECTIONS
  #if defined(DIM_OVERWORLD)
    // Wet ground: while it rains, sky-exposed upward faces darken and reflect; puddles (noise
    // mask in world space) become near mirrors. Same SSR as water.
    vec4 gdata = texture2D(colortex2, texcoord);
    if (water.z <= 0.0 && wetness > 0.01 && depth0 < 1.0 && gdata.a > 0.5) {
        vec3 nP = normalize(texture2D(colortex1, texcoord).xyz * 2.0 - 1.0);
        float material = floor(gdata.b * 10.0 + 0.5);
        float exposed = smoothstep(0.80, 0.95, gdata.g) * smoothstep(0.85, 0.98, nP.y);
        if (exposed > 0.0 && material != MAT_HAND && material != MAT_FOLIAGE) {
            vec3 viewPos = viewFromScreen(vec3(texcoord, depth0));
            vec3 playerPos = (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;
            vec2 wp = (playerPos + cameraPosition).xz;
            float puddle = smoothstep(0.55 - PUDDLE_AMOUNT * 0.35, 0.70 - PUDDLE_AMOUNT * 0.35,
                                      noise2D(wp * 0.9) * 0.7 + noise2D(wp * 3.1) * 0.3);
            float wet = wetness * exposed;
            vec3 vn = normalize(mat3(gbufferModelView) * nP);
            vec3 V = normalize(viewPos);
            float cosV = saturate(dot(-V, vn));
            float fresnel = 0.02 + 0.98 * pow(1.0 - cosV, 5.0);
            float reflAmount = wet * mix(fresnel * 0.35, mix(0.08, 0.85, fresnel), puddle);

            vec3 Rv = reflect(V, vn);
            vec3 Rp = mat3(gbufferModelViewInverse) * Rv;
            Rp.y = abs(Rp.y);
            vec3 refl = skyReflection(Rp) * gdata.g * gdata.g;
            vec3 hit = traceSSR(viewPos, Rv, dither);
            if (hit.z > 0.5) {
                vec2 edge = smoothstep(vec2(0.0), vec2(0.08), hit.xy) * (1.0 - smoothstep(vec2(0.92), vec2(1.0), hit.xy));
                refl = mix(refl, texture2D(colortex0, hit.xy).rgb, edge.x * edge.y);
            }
            color *= 1.0 - wet * mix(0.25, 0.5, puddle);             // wet surfaces are darker
            color = mix(color, refl, reflAmount);
        }
    }
  #endif
#endif

    if (water.z > 0.0) {
        vec3 viewPos = viewFromScreen(vec3(texcoord, depth0));
        vec3 n = decodeNormal(water.xy);
        float fresnel = water.z;
        vec4 waterData = texture2D(colortex4, texcoord);
        float surfaceDist = -viewPos.z;

        // Refraction: shift the lookup of the floor by the wave normal; only accept the shifted
        // sample if it is also behind the water surface (else objects in front would bleed in).
        vec2 offset = n.xy * 0.035 / (1.0 + surfaceDist * 0.05);
        vec2 refrUV = clamp(texcoord + offset, vec2(0.001), vec2(0.999));
        float floorDepth = texture2D(depthtex1, refrUV).x;
        if (floorDepth < depth0) { refrUV = texcoord; floorDepth = texture2D(depthtex1, texcoord).x; }
        vec3 floorColor = texture2D(colortex0, refrUV).rgb;

        float thickness = max(linearize(floorDepth) - surfaceDist, 0.0);
        if (floorDepth >= 1.0) thickness = 64.0;                 // looking into open water / sky
        if (isEyeInWater == 1) thickness = 0.0;                  // under water: fog handles it
        vec3 T = exp(-waterAbsorption() * thickness);
        vec3 under = floorColor * T + waterScatterColor() * waterData.a * (vec3(1.0) - T);

        vec3 refl = waterData.rgb;
  #ifdef WATER_REFLECTIONS
        vec3 R = reflect(normalize(viewPos), n);
        vec3 hit = traceSSR(viewPos, R, dither);
        if (hit.z > 0.5) {
            vec2 edge = smoothstep(vec2(0.0), vec2(0.08), hit.xy) * (1.0 - smoothstep(vec2(0.92), vec2(1.0), hit.xy));
            refl = mix(refl, texture2D(colortex0, hit.xy).rgb, edge.x * edge.y);
        }
  #endif
        color = mix(under, refl, fresnel);
  #if DEBUG_VIEW == 6
        color = floorColor;
  #elif DEBUG_VIEW == 9
        color = refl * 0.25;                       // HDR / 4
  #elif DEBUG_VIEW == 10
        color = under;
  #elif DEBUG_VIEW == 7
        color = vec3(thickness / 16.0, floorDepth >= 1.0 ? 1.0 : 0.0, water.z);
  #endif
        if (isEyeInWater == 0) {
            vec3 playerPos = (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;
            color = applyFog(color, playerPos);
        }
    }

    // Underwater: everything is seen through water.
    if (isEyeInWater == 1) {
        float dist = depth0 >= 1.0 ? 96.0 : linearize(depth0);
        vec3 T = exp(-waterAbsorption() * dist);
        float light = 0.05 + 1.2 * float(eyeBrightnessSmooth.y) / 240.0;
        color = color * T + waterScatterColor() * light * (vec3(1.0) - T);
    }

#if DEBUG_VIEW == 8
    color = vec3(water.xy, water.z * 4.0);           // raw colortex3: normal enc (rg), fresnel (b)
#endif
    gl_FragData[0] = vec4(color, 1.0);
}
#endif
