#version 120
// Offline preview of lib/sky.glsl: x = azimuth 0..360 deg, y = elevation -25..90 deg.
// Rendered by tools/render_previews.py through gltest --render (identity matrices).
#define FSH
#define DIM_OVERWORLD
#include "/lib/common.glsl"
#include "/lib/shadow.glsl"
#include "/lib/lighting.glsl"
#include "/lib/sky.glsl"
varying vec2 texcoord;

vec3 tonemapACES(vec3 x) { return saturate((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14)); }

void main() {
    float az = texcoord.x * 6.2831853;
    float el = mix(-0.436, 1.5707963, texcoord.y);
    vec3 dir = vec3(cos(el) * sin(az), sin(el), cos(el) * cos(az));
    vec3 c = skyColor(dir, true);
    // horizon fog band like terrain far away would get, lower 10% of image
    c = min(max(c, vec3(0.0)), vec3(65000.0));
    gl_FragColor = vec4(toGamma(tonemapACES(c * EXPOSURE)), 1.0);
}
