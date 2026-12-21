#version 300 es
precision highp float;

uniform vec2 resolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float hue;
uniform float glow;
out vec4 fragColor;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}


const float TAU = 6.28318530718;

float angleOf(vec2 v) {
    return atan(v.y, v.x + 0.000001);
}

float cell(float x) {
    return fract(x + 0.5) - 0.5;
}

float bell(float x) {
    return 1.0 / (1.0 + x * x);
}

float pulse(float t) {
    return 0.5 + 0.5 * cos(t);
}

float ridge(float x) {
    float v = max(0.0, x);
    float v2 = v * v;
    return v2 * v2 * v2;
}

vec3 pigment(float tint) {
    vec3 dye = vec3(0.5) + 0.5 * cos(TAU * (vec3(hue + tint) + vec3(0.0, 0.67, 0.33)));
    return dye * dye + vec3(0.016, 0.008, 0.028);
}

// Smooth lattice field. Integer corner products stay inside exact float range.
float grit(vec2 p) {
    vec2 base = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    vec4 u = vec4(base.x) + vec4(0.0, 1.0, 0.0, 1.0);
    vec4 v = vec4(base.y) + vec4(0.0, 0.0, 1.0, 1.0);
    u -= 251.0 * floor(u / 251.0);
    v -= 241.0 * floor(v / 241.0);
    vec4 z = (u + vec4(57.0)) * (v + vec4(83.0)) + u * u + v * v;
    z -= 257.0 * floor(z / 257.0);
    z = fract(z * z / 263.0);
    return mix(mix(z.x, z.y, f.x), mix(z.z, z.w, f.x), f.y);
}

float relief(vec2 p) {
    vec2 q = vec2(1.69 * p.x - 1.34 * p.y, 1.34 * p.x + 1.69 * p.y);
    return 0.56 * grit(p) + 0.29 * grit(q) + 0.15 * grit(5.17 * p);
}

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 col = vec3(0.0);

    float theta = angleOf(p);
    float sun = length(p);
    float dark = ridge(cos(11.0 * sun - 6.0 * theta - 8.0 * t));
    col = pigment(0.872) * (0.186 + 0.49 * dark) * bell(2.21 * (sun - 1.07));
    // The far vault refracts the central light through successive layers of vapour.
    float radial = length(p);
    float bearing = angleOf(p);
    float spiralFlow = -2.49 * radial + t + 0.238 * sin(3.0 * bearing - 2.0 * t);
    vec2 sootUV = 3.7 * (cos(spiralFlow) * p + sin(spiralFlow) * vec2(-p.y, p.x));
    float soot = relief(sootUV);
    float patina = relief(4.86 * sootUV + vec2(1.29 * soot));
    float fume = bell(13.5 * (soot + 0.26 * patina - 0.71));
    float beam = ridge(cos(3.0 * bearing - 3.0 * t + 2.3 * soot + 0.71 * patina));
    vec3 bronze = mix(pigment(0.183), vec3(1.0, 0.95, 0.66), 0.18);
    vec3 indigo = mix(pigment(0.681), vec3(0.86, 0.91, 1.0), 0.083);
    float descent = bell(1.79 * (radial - 1.123));
    vec3 vault = indigo * (0.073 + 0.312 * soot + 0.293 * fume * patina);
    vault += bronze * (0.17 * fume + 0.35 * beam) * (soot + patina * 0.39);
    col = (0.74 + 0.61 * patina) * col + vault * descent;
    // Feathered eddies and a train of down mark the wake of each orbit.
    float gyre = 3.0 * (theta + t) - 3.76 * radial + 0.27 * sin(6.0 * theta + 3.0 * t);
    float vane = ridge(cos(gyre));
    float spray = cell(8.0 * radial + 0.54 * sin(gyre + 0.871 * soot) - 6.0 * t / TAU);
    float wake = smoothstep(0.53, 1.39, sun);
    col *= 1.0 - 0.57 * wake;
    col += indigo * (vane + 0.17) * (0.137 + 0.86 * bell(11.7 * spray)) * wake * (0.41 + patina);
    float divide = pulse(3.0*t+2.67);
    col += pigment(0.137)*(0.36+1.89*divide)*bell(4.17*sun);
    vec3 rd = normalize(vec3(p,3.06));
    vec3 rayEye = vec3(0.0);
    if (rigChanged()) {
        rayEye = rigOrigin(rayEye, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 3.06);
        rd = rigDirection(normalize(vec3(rd.xy * rigFov(), rd.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
    }
    // Three pressure fronts converge through a stratified luminous cloud.
    // Integrate extinction toward the core and let gas in front veil the rear arms.
    vec3 mist = vec3(0.0);
    float transmittance = 1.0;
    float entry = max(0.01, dot(vec3(0.0, 0.0, 3.08) - rayEye, rd) - 1.28);
    for (int i = 0; i < 17; i++) {
        float z = entry + float(i) * 0.16;
        vec3 q = rayEye + z * rd - vec3(0.0, 0.0, 3.08);
        float r = length(q.xy);
        float angle = angleOf(q.xy);
        float expansion = t - 3.47 * r + 0.87 * q.z + 0.47 * sin(2.0 * angle - t);
        float curl = 3.0 * angle - 4.16 * r - 1.76 * q.z + 0.89 * sin(expansion) - 1.43 * sin(t);
        float altitude = q.z + 0.19 * sin(curl - expansion) + 0.34 * q.x - 0.21 * q.y;
        float cluster = grit(q.xy * (6.23 + 0.61 * divide) + vec2(q.z + sin(expansion), 0.57 * cos(curl)));
        float sediment = 0.36 * sin(9.27 * r - 2.0 * t + 2.13 * cluster);
        float spiral = curl + sediment + 1.78 * (cluster - 0.5);
        float plume = ridge(cos(spiral));
        float disc = bell(4.37 * altitude) * bell(2.31 * (r - 0.57));
        float lobe = 0.59 + 0.41 * sin(2.0 * expansion + curl + 1.37 * q.z);
        float ridgeGlow = bell(8.32 * sin(2.0 * spiral + 3.28 * cluster));
        float ring = 10.34 * r + 1.73 * cluster - 3.0 * t / TAU;
        float dust = bell(13.4 * cell(ring)) * (1.0 - smoothstep(0.24, 0.67, fwidth(ring)));
        float knot = smoothstep(0.63, 0.93, cluster) * (0.41 + 0.59 * pulse(1.36 * q.x + 3.0 * t));
        vec3 ions = mix(indigo, bronze, lobe);
        float energy = disc * (0.13 + 0.86 * cluster) * (0.08 + 0.52 * plume + 0.27 * ridgeGlow);
        vec3 flare = vec3(1.04, 0.73, 0.57) * (2.41 * knot + 1.63 * dust + ridgeGlow * plume);
        mist += transmittance * energy * (ions * (0.59 + 1.27 * lobe) + flare);
        transmittance *= 1.0 - 0.38 * energy;
    }
    col = col * transmittance + mist;

    // Carry linear light and coverage separately until the final resolve.
    col *= 0.86 + 0.26 * glow;
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
