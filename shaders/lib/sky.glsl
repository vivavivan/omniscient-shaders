// Procedural sky (overworld), clouds, stars, sun disk and fog. Linear HDR.
// Replaces the vanilla sky geometry entirely (its dome/void seam showed as a line at the horizon).
// Requires: common.glsl, lighting.glsl.

uniform sampler2D noisetex;
const int noiseTextureResolution = 256;

float noise2D(vec2 p) {                       // smooth value noise from OptiFine's random noise texture
    return texture2D(noisetex, p / float(noiseTextureResolution)).r;
}

// detail: 0..1, fewer high-frequency octaves when far away (prevents shimmering "grit").
float fbm(vec2 p, float detail) {
    float v = 0.0, a = 0.5, norm = 0.0;
    for (int i = 0; i < 4; i++) {
        float w = saturate(detail * 4.0 - float(i) + 1.0);   // fade out octave i as detail drops
        v += a * w * noise2D(p);
        norm += a * w;
        p = p * 2.03 + vec2(17.1, 9.7);
        a *= 0.5;
    }
    return v / max(norm, 1e-3);
}

// Henyey-Greenstein phase function (forward scattering around the sun).
float phaseHG(float cosTheta, float g) {
    float g2 = g * g;
    return (1.0 - g2) / (12.566371 * pow(max(1.0 + g2 - 2.0 * g * cosTheta, 1e-4), 1.5));
}

// Nether air: dark crimson (biome fog color), glowing orange toward the lava sea (y ~31).
vec3 netherFogColor(float worldY) {
    vec3 base = toLinear(fogColor) * 0.45 + vec3(0.025, 0.006, 0.004);
    float lavaGlow = 1.0 - smoothstep(26.0, 70.0, worldY);
    return base + vec3(0.30, 0.09, 0.02) * lavaGlow * NETHER_LAVA_GLOW;
}

// End: dark void with purple/teal nebulae, dense stars and a faint glow toward the light.
vec3 endSky(vec3 dir) {
    vec3 col = vec3(0.008, 0.005, 0.014);
    vec2 p = dir.xz / (1.0 + abs(dir.y)) * 3.0 + vec2(dir.y * 1.7, 0.0);
    float n1 = fbm(p * 2.0 + vec2(3.1, 7.7), 1.0);
    float n2 = fbm(p * 1.3 + vec2(11.0, 2.0), 1.0);
    col += vec3(0.11, 0.035, 0.20) * pow(n1, 3.0) * 2.2;
    col += vec3(0.015, 0.07, 0.09) * pow(n2, 4.0) * 2.5;
    vec3 q = floor(dir * 260.0);
    float h = fract(sin(dot(q, vec3(12.9898, 78.233, 45.164))) * 43758.5453);
    col += mix(vec3(0.8, 0.7, 1.0), vec3(0.7, 0.9, 1.0), fract(h * 7.0)) * smoothstep(0.9955, 1.0, h) * 0.8;
    col += vec3(0.25, 0.15, 0.40) * phaseHG(dot(dir, lightDirPlayer()), 0.7) * 0.15;
    return col;
}

// Sky radiance seen in player-space direction `dir` (normalized). Without sun disk / clouds.
vec3 skyBase(vec3 dir) {
#if defined(DIM_NETHER)
    return netherFogColor(cameraPosition.y + dir.y * 48.0);
#elif defined(DIM_END)
    return endSky(dir);
#else
    vec3 sunDir = sunDirPlayer();
    float e = sunDir.y;
    float day = smoothstep(-0.12, 0.12, e);
    float twilight = 1.0 - smoothstep(0.0, 0.30, abs(e + 0.03));   // sunrise/sunset strength

    vec3 zenith  = mix(vec3(0.0035, 0.0055, 0.014), vec3(0.075, 0.20, 0.58), day);
    vec3 horizon = mix(vec3(0.010, 0.014, 0.028), vec3(0.50, 0.66, 0.92), day);

    float cosSun = dot(dir, sunDir);
    float towardSun = saturate(cosSun * 0.5 + 0.5);
    // Twilight: orange/red band on the horizon, strongest toward the sun.
    vec3 dusk = mix(vec3(0.42, 0.20, 0.30), vec3(1.00, 0.42, 0.12), towardSun * towardSun);
    horizon = mix(horizon, dusk * (0.35 + 0.65 * towardSun), twilight * 0.85);
    zenith  = mix(zenith, vec3(0.08, 0.10, 0.22), twilight * 0.35);

    // Height gradient. max(dir.y,0) makes everything below the horizon equal to the horizon color,
    // then a smooth darkening -> continuous, no seam.
    float up = max(dir.y, 0.0);
    float t = pow(1.0 - up, 4.0);
    vec3 col = mix(zenith, horizon, t);
    col *= mix(1.0, 0.55, smoothstep(0.0, -0.4, dir.y));

    // Mie glow around the sun (also during the day: bright halo).
    vec3 sunCol = sunColorAt(e) * 3.0;
    col += sunCol * phaseHG(cosSun, 0.78) * 0.06 * (day * 0.6 + twilight) * smoothstep(-0.25, 0.0, e);

    // Rain: grey and darker.
    float grey = dot(col, vec3(0.3, 0.55, 0.15));
    col = mix(col, vec3(grey) * 0.7, rainStrength * 0.8);
    return col;
#endif
}

vec3 drawStars(vec3 dir) {
#ifdef STARS
  #if defined(DIM_OVERWORLD)
    float night = 1.0 - smoothstep(-0.20, 0.05, sunElevation());
    if (night <= 0.0 || dir.y <= 0.0) return vec3(0.0);
    vec3 p = floor(dir * 220.0);
    float h = fract(sin(dot(p, vec3(12.9898, 78.233, 45.164))) * 43758.5453);
    float star = smoothstep(0.9965, 1.0, h);
    // hidden behind the moon disk
    float rm = 0.020 * MOON_SIZE * 1.05;
    star *= step(dot(dir, -sunDirPlayer()), 1.0 - rm * rm * 0.5);
    return vec3(0.75, 0.85, 1.0) * star * 0.6 * night * (1.0 - rainStrength) * smoothstep(0.0, 0.15, dir.y);
  #endif
#endif
    return vec3(0.0);
}

vec3 drawSun(vec3 dir) {
#if defined(DIM_OVERWORLD)
    vec3 sunDir = sunDirPlayer();
    float cosSun = dot(dir, sunDir);
    // Angular distance in radians (acos approximation is fine this close to the sun).
    float ang = sqrt(max(2.0 - 2.0 * cosSun, 0.0));
    float radius = 0.0095 * SUN_SIZE;
    float x = ang / radius;
    float disk = 1.0 - smoothstep(0.85, 1.0, x);
    // Limb darkening (Neckel-Labs style 1 - u(1-mu)): edge of the disk darker and redder.
    float mu = sqrt(max(1.0 - x * x, 0.0));
    vec3 limb = vec3(0.40, 0.50, 0.60) + vec3(0.60, 0.50, 0.40) * mu;
    vec3 col = sunColorAt(sunDir.y);
    // Dimmer near the horizon (longer path through air) so its color survives tonemapping
    // instead of clipping to white: orange at sunrise/sunset, near-white at noon.
    float intensity = mix(5.0, 45.0, smoothstep(0.0, 0.45, sunDir.y));
    vec3 sun = col * limb * disk * intensity;
    // Corona / aureole: tight glow hugging the disk.
    sun += col * exp(-max(ang - radius, 0.0) * 90.0) * 6.0 * (1.0 - disk);
    float vis = (1.0 - rainStrength) * smoothstep(-0.05, 0.02, sunDir.y);
    return sun * vis;
#else
    return vec3(0.0);
#endif
}

// Procedural moon: sphere-shaded disk with phases (terminator), maria + craters from noise,
// faint earthshine on the dark side and a soft halo that scales with the lit fraction.
vec3 drawMoon(vec3 dir) {
#if defined(DIM_OVERWORLD)
    vec3 moonDir = -sunDirPlayer();
    float radius = 0.020 * MOON_SIZE;
    float cosM = dot(dir, moonDir);
    float ang = sqrt(max(2.0 - 2.0 * cosM, 0.0));
    float vis = (1.0 - rainStrength * 0.9) * smoothstep(-0.05, 0.03, moonDir.y);
    if (vis <= 0.0) return vec3(0.0);
    float illum = moonIllumination();
    vec3 halo = vec3(0.55, 0.65, 0.85) * exp(-max(ang - radius, 0.0) * 45.0) * 0.05 * (0.2 + 0.8 * illum);
    if (ang > radius * 1.05) return halo * vis;

    // Disk coordinates (-1..1): right = along the moon's path, up = perpendicular to it.
    vec3 right = normalize(cross(vec3(0.0, 0.0, 1.0), moonDir));
    vec3 up = cross(moonDir, right);
    vec2 uv = vec2(dot(dir, right), dot(dir, up)) / radius;
    float r2 = dot(uv, uv);
    float disk = 1.0 - smoothstep(0.92, 1.0, sqrt(r2));
    vec3 n = vec3(uv, sqrt(max(1.0 - r2, 0.0)));          // sphere normal, z toward the viewer

    // Surface: dark maria (low frequency) and small craters (high frequency), fixed to the sphere.
    vec2 st = n.xy / (1.0 + n.z) * 3.0 + 7.0;               // stereographic -> no stretching at the rim
    // Frequencies chosen so features span several pixels at default size (finer = pixel grain).
    float maria = smoothstep(0.48, 0.66, noise2D(st * 1.6) * 0.65 + noise2D(st * 3.7) * 0.35);
    float craters = noise2D(st * 9.0) * 0.6 + noise2D(st * 19.0) * 0.4;
    float albedo = mix(0.80, 0.36, maria) * mix(0.75, 1.12, craters);

    // Phase: sun direction relative to the viewer. moonPhase 0 = full (lit from the front),
    // 4 = new. Waxing/waning lights the opposite side.
    float phi = float(moonPhase) * 0.78539816;
    vec3 Ls = vec3(sin(phi), 0.0, cos(phi));
    float lit = smoothstep(-0.04, 0.10, dot(n, Ls));          // soft terminator
    float lambert = mix(1.0, saturate(dot(n, Ls)) * 0.7 + 0.3, 0.6);
    float earthshine = 0.03;

    vec3 col = vec3(1.0, 0.97, 0.92) * albedo * (lit * lambert + earthshine) * 0.75 * MOON_BRIGHTNESS;
    return (col * disk + halo) * vis;
#else
    return vec3(0.0);
#endif
}

// Returns rgb = cloud color, a = coverage (0..1) for a sky direction.
vec4 drawClouds(vec3 dir) {
#ifdef CLOUDS
  #if defined(DIM_OVERWORLD)
    if (dir.y <= 0.01) return vec4(0.0);
    float camY = cameraPosition.y;
    if (camY > CLOUD_HEIGHT) return vec4(0.0);
    float dist = (CLOUD_HEIGHT - camY) / dir.y;
    vec2 p = (cameraPosition.xz + dir.xz * dist) * 0.012 + vec2(frameTimeCounter * 0.02, 0.0);
    // fewer octaves toward the horizon, where one pixel covers a huge cloud area
    float detail = saturate(dir.y * 6.0);
    float n = fbm(p, detail);
    float coverage = CLOUD_COVERAGE + rainStrength * 0.3;
    float d = smoothstep(1.0 - coverage, 1.0 - coverage + 0.25, n);
    // fade toward the horizon (noisetex has no mipmaps: far samples would alias into grit)
    d *= smoothstep(0.05, 0.22, dir.y);

    vec3 direct, ambient;
    lightColors(direct, ambient);
    direct *= 3.0 / SUN_BRIGHTNESS;                          // clouds keep their look when the slider moves
    ambient *= 1.6 / AMBIENT_BRIGHTNESS;
    float cosSun = dot(dir, lightDirPlayer());
    // Thicker parts are darker underneath; silver lining toward the sun.
    float thickness = smoothstep(1.0 - coverage, 1.0, n);
    vec3 col = ambient * 1.4 + direct * (0.45 - 0.3 * thickness) + direct * phaseHG(cosSun, 0.6) * 0.6;
    col = mix(col, skyBase(dir), 0.25);                     // a bit of aerial perspective
    col = mix(col, vec3(dot(col, vec3(0.33))) * 0.6, rainStrength * 0.7);
    return vec4(col, d * 0.92);
  #endif
#endif
    return vec4(0.0);
}

// Full sky for a direction. includeSun: false for reflections that add their own specular.
vec3 skyColor(vec3 dir, bool includeSun) {
    vec3 col = skyBase(dir) + drawStars(dir);
    if (includeSun) col += drawSun(dir) + drawMoon(dir);
    vec4 clouds = drawClouds(dir);
    return mix(col, clouds.rgb, clouds.a);
}

// Sky as seen in rough reflections (water, puddles). Grazing reflections look at the horizon,
// where perspective packs the cloud layer into an almost closed, bright (HDR ~2) ceiling; on
// rippled water that reads as white ice. Ripples blur and thin it out: weaker, darker clouds.
vec3 skyReflection(vec3 dir) {
    vec3 col = skyBase(dir) + drawStars(dir);
    vec4 clouds = drawClouds(dir);
    return mix(col, clouds.rgb * 0.6, clouds.a * 0.45);
}

vec3 applyFog(vec3 color, vec3 playerPos) {
#ifdef FOG
    float dist = length(playerPos);
  #if defined(DIM_NETHER)
    float fog = 1.0 - exp(-dist * 0.011 * NETHER_FOG_DENSITY);
    vec3 fc = netherFogColor(cameraPosition.y + playerPos.y * 0.5);
  #elif defined(DIM_END)
    float fog = max(1.0 - exp(-dist * 0.005 * END_FOG_DENSITY), smoothstep(far * FOG_START, far, dist));
    vec3 fc = vec3(0.045, 0.028, 0.075);
  #else
    float fog = smoothstep(far * FOG_START, far, dist);
    fog = max(fog, rainStrength * (1.0 - exp(-dist * 0.012)));
    // Fog takes the color of the sky behind it -> terrain fades seamlessly into the horizon.
    vec3 fc = skyBase(safeNormalize(playerPos, vec3(0.0, 1.0, 0.0)));
  #endif
    return mix(color, fc, saturate(fog));
#else
    return color;
#endif
}
