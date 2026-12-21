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

float cell(float x) {
    return fract(x + 0.5) - 0.5;
}

float bell(float x) {
    return 1.0 / (1.0 + x * x);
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

// Continuous strips wrap around the current. Store the unfolded position
// alongside the distance so every ridge travels with the moving fold.
vec4 ribbon(vec3 pos, float t) {
    float v = pos.y;
    float curl = 2.0 * t - 2.21 * v;
    vec2 q = pos.xz - vec2(0.21 * sin(2.68 * v - t), 3.12 + 0.11 * cos(curl));
    float twist = 1.89 * v + 0.48 * sin(t - 0.86 * v) + 0.29 * cos(curl);
    vec2 u = cos(twist) * q + sin(twist) * vec2(-q.y, q.x);
    float centre = 0.62 + 0.093 * cos(2.67 * v + t);
    float across = abs(u.x) - centre;
    float width = 0.343 + 0.083 * sin(2.37 * v + 3.0 * t);
    float arc = u.y + u.x * (0.26 * sin(curl) + across * (0.71 + 0.44 * cos(curl)));
    float reliefZ = 0.025 * cos(24.0 * across - 2.94 * v);
    float edge = abs(across) - width;
    float band = abs(arc + reliefZ) - 0.037;
    return vec4(max(edge, band), across, v, edge);
}

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 col = vec3(0.0);

    float x = abs(p.x) + 0.16 * sin(4.0 * p.y - 3.0 * t);
    float wave = cell(2.3 * x - 0.17 * cos(6.0 * x - 4.0 * p.y + 3.0 * t) + t / TAU);
    col = pigment(0.68) * (0.056 + 0.45 * bell(2.9 * (x - 0.87))) * (0.49 + 0.88 * bell(13.0 * wave));
    // The far vault refracts the central light through successive layers of vapour.
    float radial = length(p);
    float bearing = atan(p.y, p.x + 0.000001);
    float spiralFlow = 0.43 * radial + t + 0.238 * sin(3.0 * bearing - 2.0 * t);
    vec2 sootUV = 3.7 * (cos(spiralFlow) * p + sin(spiralFlow) * vec2(-p.y, p.x));
    float soot = relief(sootUV);
    float patina = relief(4.86 * sootUV + vec2(1.29 * soot));
    float fume = bell(13.5 * (soot + 0.26 * patina - 0.71));
    float beam = ridge(cos(7.0 * bearing - 3.0 * t + 2.3 * soot + 0.71 * patina));
    vec3 bronze = mix(pigment(0.688), vec3(1.0, 0.95, 0.66), 0.18);
    vec3 indigo = mix(pigment(0.123), vec3(0.86, 0.91, 1.0), 0.083);
    float descent = bell(1.79 * (radial - 1.123));
    vec3 vault = indigo * (0.073 + 0.312 * soot + 0.293 * fume * patina);
    vault += bronze * (0.17 * fume + 0.21 * beam) * (soot + patina * 0.39);
    col = (0.74 + 0.61 * patina) * col + vault * descent;
    vec3 rd = normalize(vec3(p,3.12));
    vec3 rayEye = vec3(0.0);
    if (rigChanged()) {
        rayEye = rigOrigin(rayEye, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 3.12);
        rd = rigDirection(normalize(vec3(rd.xy * rigFov(), rd.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
    }
    float pixel = max(0.00086, 1.81 / (resolution.y * zoom));
    if (rigChanged()) { pixel *= rigFov(); }
    vec3 aim = vec3(0.0, 0.0, 3.12) - rayEye;
    float midpoint = dot(aim, rd);
    float depth = max(0.002, midpoint - 2.41);
    float aura = 0.0;
    float speed = 0.61 / (1.0 + 2.21 * abs(rd.y));
    vec4 hit = vec4(1.0);
    for (int i = 0; i < 58; i++) {
        hit = ribbon(rayEye + depth * rd, t);
        if (hit.x < pixel || depth > midpoint + 2.41) { break; }
        float stride = speed * hit.x;
        aura += bell(27.4 * hit.x) * stride;
        depth += stride;
    }
    col += indigo * aura * (1.1 + 1.34 * glow);
    if (depth < midpoint + 2.41 && hit.x < 1.93 * pixel) {
        vec3 pos = rayEye + depth * rd;
        vec2 e = vec2(1.0, -1.0) * max(pixel, 0.0021);
        vec3 grad = e.xyy * ribbon(pos + e.xyy, t).x + e.yyx * ribbon(pos + e.yyx, t).x
            + e.yxy * ribbon(pos + e.yxy, t).x + e.xxx * ribbon(pos + e.xxx, t).x;
        vec3 n = grad / max(0.000001, length(grad));
        vec3 key = normalize(vec3(-0.48 + 0.44 * cos(2.0 * t), 0.75, -0.42));
        float light = 0.23 + 0.84 * max(0.0, dot(n, key));
        float rim = 1.0 - clamp(dot(n, -rd), 0.0, 1.0);
        vec3 reflected = reflect(rd, n);
        float flash = ridge(dot(reflected, key));
        float film = relief(6.31 * vec2(hit.y, hit.z) + 1.71 * vec2(hit.z, hit.y));
        float along = 10.3 * hit.z - 1.34 * hit.y + 0.36 * film;
        float slant = cell(9.27 * hit.y + 0.44 * cos(3.18 * hit.z));
        float serration = cell(along + 0.87 * slant * slant);
        float lap = bell(10.3 * serration) * (1.0 - smoothstep(0.35, 0.81, rim));
        float glint = ridge(cos(3.91 * hit.z - 2.0 * t + 1.32 * hit.y));
        float fringe = bell(77.4 * (hit.w + 0.018));
        float interference = 0.12 * cos(24.0 * hit.y + 2.83 * hit.z - t + 2.34 * rim + 1.7 * film);
        float gleam = bell(8.4 * (reflected.x + 0.38 * sin(4.2 * reflected.z + 2.1 * reflected.y - t)));
        vec3 coat = pigment(0.117 + interference - 0.139 * rim);
        vec3 foil = coat * (0.073 + 0.33 * light + 0.33 * glint) * (0.39 + film + 0.13 * sin(TAU * serration));
        foil += bronze * (0.21 + 0.92 * glint) * (fringe + 0.54 * lap + 0.79 * gleam);
        foil += vec3(0.84, 0.94, 1.0) * (0.93 * flash * flash + 0.24 * rim * rim + 0.62 * glint * fringe);
        foil += col * (0.119 + rim * 0.53);
        col = mix(col, foil, 1.0 - smoothstep(0.81, 1.93, hit.x / pixel));
    }
    // Carry linear light and coverage separately until the final resolve.
    col *= 0.86 + 0.26 * glow;
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
