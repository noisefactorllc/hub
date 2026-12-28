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

const float PI = 3.14159265359;
const float TAU = 6.28318530718;

vec2 rot(vec2 p, float angleRad) {
    return cos(angleRad) * p + sin(angleRad) * vec2(-p.y, p.x);
}

float px() {
    return 2.0 / (fullResolution.y * zoom);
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

float fbm(vec2 p) {
    vec2 q = p;
    float value = 0.0;
    float weight = 0.53333333;
    for (int i = 0; i < 4; i++) {
        value += weight * noise2(q);
        q = vec2(q.x * 1.79 - q.y * 1.13, q.x * 1.13 + q.y * 1.79) + vec2(8.4, 4.6);
        weight *= 0.5;
    }
    return value;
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
    vec2 v = rot(p, 0.32) * vec2(1.42, 1.76);
    float grit = fbm(v * 11.0);
    v += vec2(grit, noise2(1.86 * v)) * 0.088;
    float firstD = 8.0;
    float secondD = 9.0;
    float rnd = 0.0;
    vec2 localQ = vec2(0.0);
    for (int i = 0; i < 9; i++) {
        float n = float(i);
        vec2 id = floor(v) + vec2(floor(n / 3.0) - 1.0, n - 3.0 * floor(n / 3.0) - 1.0);
        float f = hash21(latticeCell(id));
        vec2 q = v - id - vec2(0.19) - 0.62 * vec2(f, hash21(latticeCell(id + vec2(8.0, 23.0))));
        q.x += 0.134 * drive * sin(t + 5.81 * f);
        float dist = dot(q, q);
        secondD = min(secondD, max(firstD, dist));
        if (dist < firstD) {
            firstD = dist;
            localQ = q;
            rnd = f;
        }
    }
    vec2 q = rot(localQ, 5.37 * rnd + 0.11 * drive * cos(t + 3.8 * rnd));
    float lath = q.y * (4.61 + shape * 11.4) + 0.181 * grit + abs(q.x) * (1.51 + 2.7 * rnd);
    lath += 0.381 * drive * sin(t + 4.37 * rnd + q.x * 2.81);
    float stack = abs(cell(lath));
    float twin = mix(0.251, abs(cell(4.31 * lath - 6.01 * q.x)), 1.0 - smoothstep(0.003, 0.013, px()));
    float lineWeight = bell((secondD - firstD) * 26.0);
    float h = 0.357 + 0.315 * rnd + (0.043 + 0.073 * rnd) * stack + 0.019 * twin - 0.116 * lineWeight + 0.051 * grit;
    return vec4(h, 0.336 + 0.158 * rnd + 0.307 * stack + 0.14 * twin - 0.169 * lineWeight, 0.12 + 0.82 * rnd, 0.36);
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
    float arrival = 2.73 * p.x + 1.79 * p.y;
    float localPhase = t - arrival - 0.58 * cos(t - arrival) + 0.19 * sin(2.0 * (t - arrival));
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
