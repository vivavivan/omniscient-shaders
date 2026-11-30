// Shared water colors (gbuffers_water + composite).
// Requires: settings (WATER_COLOR, WATER_CLARITY).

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


// Coverage of the cheap water layer every water surface writes into the scene image (see
// gbuffers_water / composite). composite removes the nearest surface's own layer again.
const float WATER_LAYER_ALPHA = 0.5;
