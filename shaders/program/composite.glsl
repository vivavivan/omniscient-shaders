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
    vec3 ray = delta * t;
    vec3 pos = start;
    vec3 stepv = vec3(0.0);

    // Steps grow along the ray (t^1.7): fine near the surface, where reflections are sharp and
    // objects are close; coarse far away.
    for (int i = 0; i < SSR_STEPS; i++) {
        float f = pow((float(i) + dither) / float(SSR_STEPS), 1.7);
        vec3 next = start + ray * f;
        stepv = next - pos;
        pos = next;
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
        if (pos.x < 0.0 || pos.x > 1.0 || pos.y < 0.0 || pos.y > 1.0) break;
    }
    return vec3(0.0);
}

// Water color presets. Absorption per block (which colors die first with depth) and the color
// the water body scatters back toward the viewer.
#if WATER_COLOR == 0          // blue river/lake (reference: Sildur's Vibrant 1.51)
vec3 waterAbsorption()   { return vec3(0.70, 0.30, 0.17) / WATER_CLARITY; }
vec3 waterScatterColor() { return vec3(0.010, 0.045, 0.090); }
vec3 waterReflTint()     { return vec3(0.80, 0.92, 1.00); }
#elif WATER_COLOR == 1        // tropical turquoise
vec3 waterAbsorption()   { return vec3(0.55, 0.14, 0.12) / WATER_CLARITY; }
vec3 waterScatterColor() { return vec3(0.006, 0.050, 0.060); }
vec3 waterReflTint()     { return vec3(0.85, 1.00, 0.98); }
#else                         // green
vec3 waterAbsorption()   { return vec3(0.60, 0.22, 0.40) / WATER_CLARITY; }
vec3 waterScatterColor() { return vec3(0.015, 0.055, 0.030); }
vec3 waterReflTint()     { return vec3(0.88, 1.00, 0.88); }
#endif

// Light level inside water at the camera (sun/moon + sky, scaled by how much sky the eye sees).
float underwaterLight() {
    vec3 direct, ambientSky;
    lightColors(direct, ambientSky);
    float sky = float(eyeBrightnessSmooth.y) / 240.0;
    return 0.03 + (dot(direct, vec3(0.3, 0.5, 0.2)) * 0.35 + dot(ambientSky, vec3(0.3, 0.5, 0.2)) * 2.0) * sky;
}

vec3 underwaterFogColor() { return waterScatterColor() * 2.2 * underwaterLight(); }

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
        // Vertical faces (waterfalls): the view-space normal points sideways, so the same offset
        // would fetch random parts of the screen -> nearly no refraction there.
        bool verticalFace = abs((mat3(gbufferModelViewInverse) * n).y) < 0.6;
        vec2 offset = n.xy * (verticalFace ? 0.004 : 0.035) / (1.0 + surfaceDist * 0.05);
        vec2 refrUV = clamp(texcoord + offset, vec2(0.001), vec2(0.999));
        float floorDepth = texture2D(depthtex1, refrUV).x;
        if (floorDepth < depth0) { refrUV = texcoord; floorDepth = texture2D(depthtex1, texcoord).x; }
        vec3 floorColor = texture2D(colortex0, refrUV).rgb;

        float thickness = max(linearize(floorDepth) - surfaceDist, 0.0);
        // Vertical faces (waterfalls, sides of flowing water) are thin: whatever is behind them is
        // seen through ~1 block of water, not through the whole distance to it.
        vec3 nPlayer = mat3(gbufferModelViewInverse) * n;
        bool vertical = abs(nPlayer.y) < 0.6;
        if (floorDepth >= 1.0) thickness = vertical ? 1.0 : 64.0;   // sky behind: open water
        if (vertical) thickness = min(thickness, 1.0);
        vec3 T = exp(-waterAbsorption() * thickness);
        vec3 under = floorColor * T + waterScatterColor() * waterData.g * (vec3(1.0) - T);
        if (vertical && isEyeInWater == 0) {
            // Falling water is turbulent and full of air: mostly opaque, light blue-white foam.
            under = mix(under, vec3(0.55, 0.68, 0.78) * waterData.g * 0.22, 0.85);
        }

        // Reflection: sky (+ sun glint) unless SSR finds scene geometry.
        vec3 Rv = reflect(normalize(viewPos), n);
        vec3 Rp = mat3(gbufferModelViewInverse) * Rv;
        // Grazing reflections would show the almost white horizon; a rough surface averages over
        // a cone that reaches higher, bluer sky -> tilt the lookup up a little.
        Rp.y = max(abs(Rp.y), 0.08);
        vec3 direct, ambientSky;
        lightColors(direct, ambientSky);
        vec3 refl = (skyReflection(normalize(Rp)) * waterData.b * 0.7 + direct * waterData.r * 2.5) * waterReflTint();
  #ifdef WATER_REFLECTIONS
        // No SSR on falling water: sideways rays only hit random terrain and the turbulent surface
        // would not mirror it anyway.
        if (isEyeInWater == 0 && !vertical) {
            vec3 hit = traceSSR(viewPos, Rv, dither);
            if (hit.z > 0.5) {
                vec2 edge = smoothstep(vec2(0.0), vec2(0.08), hit.xy) * (1.0 - smoothstep(vec2(0.92), vec2(1.0), hit.xy));
                refl = mix(refl, texture2D(colortex0, hit.xy).rgb * waterReflTint(), edge.x * edge.y);
            }
        }
  #endif
        if (isEyeInWater == 1) {
            // Looking up at the surface: the world above, tinted; beyond the critical angle the
            // surface mirrors the water body (total internal reflection).
            under = floorColor * vec3(0.45, 0.72, 0.95);
            refl = underwaterFogColor();
        }
        color = mix(under, refl, vertical ? fresnel * 0.4 : fresnel);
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

    // Underwater: everything up to the surface (or the floor) is seen through water fog.
    if (isEyeInWater == 1) {
        float dist = depth0 >= 1.0 ? 96.0 : linearize(depth0);
        // Through the surface (world above): add a fixed amount, so it reads as seen from inside
        // the water rather than through a window.
        if (water.z > 0.0) dist += 6.0;
        vec3 ext = (waterAbsorption() * 0.6 + 0.10) * UNDERWATER_FOG_DENSITY;
        vec3 T = exp(-ext * dist);
        color = color * T + underwaterFogColor() * (vec3(1.0) - T);
    }

#if DEBUG_VIEW == 8
    color = vec3(water.xy, water.z * 4.0);           // raw colortex3: normal enc (rg), fresnel (b)
#endif
    gl_FragData[0] = vec4(color, 1.0);
}
#endif
