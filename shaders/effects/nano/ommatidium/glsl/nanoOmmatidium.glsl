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

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.00001), 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

float smax(float a, float b, float k) {
    return -smin(-a, -b, k);
}

float seg(vec2 p, vec2 a, vec2 b) {
    vec2 d = b - a;
    return length(p - a - d * clamp(dot(p - a, d) / max(0.0000001, dot(d, d)), 0.0, 1.0));
}

float bell(float x) {
    return exp(-x * x);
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
    vec2 v = p - vec2(-0.41, 0.24);
    float r = length(v);
    float dome = sqrt(max(0.0, 1.0 - r * r * 0.294));
    vec2 u = rot(v, 0.24) * 3.86 / (0.545 + 0.47 * sqrt(0.063 + dome * dome));
    u += 0.137 * drive * vec2(cos(t), sin(2.0 * t - 0.59));
    vec2 grid = vec2(1.0, 1.73205);
    vec2 a = fract(u / grid + vec2(0.5)) * grid - grid * 0.5;
    vec2 b = fract(u / grid) * grid - grid * 0.5;
    vec2 w = a;
    if (length(b) < length(a)) { w = b; }
    float scale = hash21(latticeCell(floor(2.0 * (u - w) + vec2(0.07))));
    vec2 f = abs(w);
    float hex = smax(f.x, dot(f, vec2(0.5, 0.8660254)), 0.067);
    float lens = sqrt(max(0.0, 1.0 - 4.0 * hex * hex));
    float ring = bell((hex - 0.457) / min(0.065, 0.016 + px() * 1.6));
    float pores = mix(0.25, pulse(45.0 * w.y) * pulse(42.0 * w.x), smoothstep(0.07, 0.61, dome));
    float z = 0.203 + 0.266 * dome + (0.083 + 0.18 * shape + 0.067 * drive * sin(t)) * lens + 0.032 * ring + 0.025 * scale + 0.008 * pores;
    vec2 hair = a - vec2(0.0, 0.564);
    float bristle = seg(hair, vec2(0.0), vec2(0.191 + 0.044 * drive * sin(t + v.y), -0.429));
    float shaft = bell(bristle * (11.1 + 16.0 * abs(hair.y)));
    z = smax(z, 0.215 + (0.296 + 0.243 * dome) * shaft, 0.027);
    float mask = smoothstep(0.0, 0.22, dome);
    return vec4(mix(0.09 + 0.10 * noise2(p * 23.0), z, mask), 0.28 + mask * (0.082 + 0.227 * lens + 0.121 * ring + 0.139 * dome - 0.136 * w.y + 0.093 * shaft + 0.063 * scale), 0.19 + 0.48 * lens + 0.23 * scale, 0.74 - 0.56 * lens);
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
    float arrival = 3.68 * length(p - vec2(0.31, -0.17));
    float localPhase = t - arrival + 0.28 * sin(2.0 * t - 0.71 * arrival);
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
