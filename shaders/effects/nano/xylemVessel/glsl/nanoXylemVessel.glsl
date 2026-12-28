#version 300 es
precision highp float;
precision highp int;

uniform vec2 fullResolution;
uniform float time;
uniform float zoom;
uniform float rotation;
uniform float phase;
uniform float shape;
uniform float motion;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PI = 3.14159265359;

vec2 rot(vec2 p, float angleRad) {
    return cos(angleRad) * p + sin(angleRad) * vec2(-p.y, p.x);
}

float hash21(ivec2 id) {
    uint x = uint(id.x) * 1597334677u + uint(id.y) * 3812015801u;
    x = (x ^ (x >> 16u)) * 2246822519u;
    x = (x ^ (x >> 13u)) * 3266489917u;
    return float((x ^ (x >> 16u)) & 16777215u) / 16777216.0;
}

ivec2 latticeCell(vec2 p) {
    return ivec2(floor(p));
}

float noise2(vec2 p) {
    vec2 a = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float b = mix(hash21(latticeCell(a)), hash21(latticeCell(a + vec2(1.0, 0.0))), u.x);
    float c = mix(hash21(latticeCell(a + vec2(0.0, 1.0))), hash21(latticeCell(a + vec2(1.0))), u.x);
    return mix(b, c, u.y);
}

float bell(float x) {
    return exp(-x * x);
}

float cell(float x) {
    return fract(x + 0.5) - 0.5;
}

float cycle() {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(time + phase);
}

// Height toward the detector, reflectance, material mix and grain.
vec4 specimen(vec2 p, float t, float drive) {
    vec2 q = rot(p, 0.63);
    float sway = 0.22 * drive * sin(t + q.y);
    q.x += 0.14 * sin(1.67 * q.y + sway) + sway;
    float vessel = q.x / 1.25;
    float v = cell(vessel);
    float flute = sqrt(max(0.0, 1.0 - 4.0 * v * v));
    float band = floor(vessel + 0.5);
    float grain = noise2(vec2(q.x * 51.0, q.y * 1.77));
    float shift = 1.43 * hash21(latticeCell(vec2(band, 8.0)));
    float row = (1.764 + 0.161 * sin(band * 1.361)) * q.y + shift + 0.332 * v;
    float indexF = floor(row + 0.5);
    float cambium = noise2(q * vec2(3.76, 8.67));
    vec2 uv = vec2((v + 0.075 * cos(PI * indexF)) * 1.4, cell(row));
    uv.x += 0.057 * (cambium - 0.5);
    float r = length(uv);
    float swell = 0.352 + 0.032 * cos(indexF * 4.27 + band + drive * sin(t));
    float theta = 0.66 * cos(band + indexF) + 0.331 * drive * cos(t + indexF * 0.475);
    vec2 hole = rot(uv, theta);
    hole.y += 0.063 * cos(13.47 * hole.x) * sin(4.16 * indexF);
    float pit = length(hole * vec2(1.0, 2.16)) - (0.118 + 0.134 * shape);
    float cap = 1.0 - smoothstep(swell - 0.124, swell, r);
    float rim = bell((r - swell) * 19.5);
    float dark = 1.0 - smoothstep(-0.062, 0.022, pit);
    float h = 0.291 + 0.206 * flute + 0.034 * grain * (1.0 - 0.89 * cap) + 0.191 * cap + 0.093 * rim - 0.299 * dark;
    h += 0.016 * cos(84.0 * r) * cap + 0.047 * cos(band * 2.36);
    return vec4(h, 0.456 + 0.154 * grain + 0.078 * cambium + 0.143 * cap - 0.38 * dark, 0.182 + 0.48 * cap + 0.23 * rim, 0.57);
}

bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

vec3 projectPlane(vec2 plane) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 eye = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 localRay = vec3(2.0 * plane * viewTanHalfFov, -1.0);
    vec3 ray = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    float side = 2.0 * step(0.0, eye.z) - 1.0;
    float facing = -side * ray.z;
    float distanceToPlane = max(0.075, abs(eye.z)) / max(0.045, facing);
    vec2 hit = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    return vec3(hit, smoothstep(0.045, 0.18, facing));
}

vec4 renderAt(vec2 coord, float lensK) {
    float t = cycle();
    // At rest the phase slider selects an exact frame of the default loop.
    float drive = motion;
    if (motion == 0.0) { drive = 0.75; }
    vec2 uv = (2.0 * coord - fullResolution) / fullResolution.y;
    vec2 q = uv + uv * (lensK * dot(uv, uv));
    vec2 p = rot(q, -rotation * PI / 180.0) / zoom;
    float arrival = 2.81 * p.y + 0.45 * p.x;
    float localPhase = t - arrival;
    vec4 surface = specimen(p, localPhase, drive);
    float grain = noise2(p * 87.0) - 0.5;
    float grain2 = noise2(p * 187.0) - 0.5;
    float rough = surface.w * (grain + 0.52 * grain2);
    surface.x += 0.007 * rough;
    surface.y *= 1.0 + 0.27 * rough;
    return clamp(surface, vec4(0.0), vec4(1.0));
}

void main() {
    vec2 coord = gl_FragCoord.xy;
    float lensK = 0.012;
    if (rigChanged()) {
        vec2 uv = (2.0 * coord - fullResolution) / fullResolution.y;
        vec2 lens = uv + uv * (0.012 * dot(uv, uv));
        coord = projectPlane(0.5 * lens).xy * fullResolution.y + 0.5 * fullResolution;
        lensK = 0.0;
    }
    fragColor = renderAt(coord, lensK);
}
