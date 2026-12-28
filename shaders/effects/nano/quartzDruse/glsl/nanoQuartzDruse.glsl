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

float pulse(float x) {
    return 0.5 + 0.5 * cos(x);
}

float cycle() {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(time + phase);
}

// Height toward the detector, reflectance, material mix and grain.
vec4 specimen(vec2 p, float t, float drive) {
    vec2 v = rot(p, -0.26);
    float fines = fbm(v * 13.0);
    float h = 0.063 + 0.14 * fines;
    float a = 0.19 + 0.152 * fines;
    float dye = 0.11;
    for (int i = 0; i < 21; i++) {
        float j = float(i);
        float s = fract(j * 0.754877 + 0.13);
        float f = j / 21.0;
        float wave = drive * cos(5.4 * s + t);
        float growth = 1.19 - 1.9 * f + 0.81 * s + 0.199 * wave;
        vec2 q = rot(v - vec2(3.96 * (fract(j * 0.38 + 0.08) - 0.5), growth), 0.826 * (s - 0.5) + 0.119 * wave);
        float width = 0.082 + 0.156 * s + f * 0.166;
        q /= width;
        float taper = 0.66 + 1.49 * shape;
        float x = abs(q.x);
        float d = max(x - 1.0, q.y / taper - 1.0 + 0.8 * x);
        float facet = min(1.0 - max(x - 0.37, 0.0), 1.0 - q.y / taper - 0.39 * x);
        float bands = (14.2 + 5.94 * s) * q.y + 10.6 * x + 3.83 * fines;
        float band = mix(fines, pulse(bands + 2.431 * wave), smoothstep(0.043, 0.156, width));
        float veil = pulse(5.17 * q.y + 3.18 * x + 2.041 * fines);
        float shoulder = smoothstep(0.324, 0.386, x);
        float sideTone = sign(q.x) * shoulder;
        float aa = max(0.014, 0.936 * px() / width);
        float k = smoothstep(-aa, aa, -d);
        float z = 0.23 + 0.53 * f + 0.06 * s + 0.198 * facet + 0.004 * band - 0.024 * shoulder + 0.014 * max(-4.0, q.y);
        h = mix(h, z, k);
        a = mix(a, 0.292 + 0.154 * s + 0.261 * facet + 0.047 * band + 0.113 * sideTone + 0.093 * veil, k);
        dye = mix(dye, 0.23 + 0.38 * s + 0.29 * smoothstep(-1.8, 0.64, q.y), k);
    }
    return vec4(h, a, dye, 0.24);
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
    float arrival = 1.33 * p.y - 2.72 * p.x;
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
