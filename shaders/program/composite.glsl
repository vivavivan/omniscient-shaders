// composite: screen-space reflections on water.
// The water pass already reflected the sky; here we replace that sky reflection with the
// actual scene wherever the reflected ray hits on-screen geometry.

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
uniform sampler2D colortex3;
uniform sampler2D depthtex0;
uniform sampler2D depthtex1;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform float near;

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

void main() {
    vec3 color = texture2D(colortex0, texcoord).rgb;

#if defined(WATER_REFLECTIONS)
    vec4 water = texture2D(colortex3, texcoord);
    if (water.z > 0.0) {
        float depth = texture2D(depthtex0, texcoord).x;
        vec3 viewPos = viewFromScreen(vec3(texcoord, depth));
        vec3 n = decodeNormal(water.xy);
        vec3 V = normalize(viewPos);
        vec3 R = reflect(V, n);
        float fresnel = water.z;
        float dither = interleavedGradientNoise(gl_FragCoord.xy);

        vec3 hit = traceSSR(viewPos, R, dither);
        if (hit.z > 0.5) {
            vec3 hitColor = texture2D(colortex0, hit.xy).rgb;
            vec3 Rp = mat3(gbufferModelViewInverse) * R;
            Rp.y = abs(Rp.y);
            vec3 skyRefl = skyColor(Rp, false) * water.w * water.w;
            // fade near the screen border to hide the missing off-screen data
            vec2 edge = smoothstep(vec2(0.0), vec2(0.08), hit.xy) * (1.0 - smoothstep(vec2(0.92), vec2(1.0), hit.xy));
            float fade = edge.x * edge.y;
            color += fresnel * (hitColor - skyRefl) * fade;
            color = max(color, vec3(0.0));
        }
    }
#endif

    gl_FragData[0] = vec4(color, 1.0);
}
#endif
