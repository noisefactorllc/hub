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

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.00001), 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

float smax(float a, float b, float k) {
    return -smin(-a, -b, k);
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
    vec2 q = rot(p * 0.76 + vec2(0.34, -0.16), -0.43);
    float n = fbm(p * 9.1);
    q.y *= 1.34;
    float r = length(q);
    float core = sqrt(max(0.0, 0.27 - r * r));
    float m = smoothstep(-0.012, 0.016, 0.52 - r + 0.063 * (n - 0.5));
    float pitting = bell(6.0 * (noise2(q * 18.0) - 0.54));
    float high = mix(0.06 + 0.21 * n, 0.366 + 0.457 * core + 0.051 * n - 0.037 * pitting, m);
    float dye = 0.15 + 0.47 * m;
    float albedo = 0.26 + 0.34 * m + 0.17 * n;
    for (int i = 0; i < 6; i++) {
        float k = float(i);
        float opening = 0.16 + 0.37 * shape + 0.19 * drive * sin(1.5 * k + t);
        vec2 u = rot(q, k * 2.39 + 0.47 * sin(k) - 0.36);
        float a = atan(u.y, u.x + 0.00001) + PI;
        float arclen = (a - 0.42) / (4.33 + 0.61 * cos(2.7 * k));
        if (arclen < -0.08 || arclen > 1.08) { continue; }
        float twist = 0.28 + 0.72 * pulse(11.53 * arclen + 1.369 * k - drive * sin(t));
        float breadth = 0.028 + 0.086 * twist + 0.078 * bell(9.0 * (arclen - 0.922));
        float v = r - (0.278 + opening * arclen + (0.76 + 0.33 * sin(k)) * arclen * arclen + 0.034 * cos(4.0 * a + k) + 0.041 * n);
        float axis = v / breadth;
        float ribs = pulse(109.0 * arclen + 0.91 * axis * axis + n);
        float stria = pulse(axis * 12.3 + 4.3 * n + twist);
        float tip = 1.0 - arclen - 0.068 * stria * smoothstep(0.83, 1.0, arclen);
        float side = smax(abs(v) - breadth * (0.88 + 0.13 * ribs), max(-arclen, -tip), 0.063);
        float bias = sin(6.0 * arclen + k + 0.45 * drive * cos(t));
        float h = 0.49 + 0.107 * bias + 0.055 * bell(15.0 * arclen) + clamp(v, -0.2, 0.2) * 0.81 * bias;
        h += 0.036 * bell(47.0 * (side + 0.019)) + 0.021 * stria + 0.11 * bell(axis) + 0.029 * ribs;
        float edge = smoothstep(-0.005 - 0.75 * px(), 0.014 + 0.88 * px(), -side);
        float take = edge * smoothstep(-0.022, 0.025, h - high);
        high = mix(high, h, take);
        albedo = mix(albedo, 0.35 + 0.108 * arclen + 0.098 * twist + 0.134 * n + 0.11 * ribs + 0.078 * stria, take);
        dye = mix(dye, 0.49 + 0.24 * bias, take);
    }
    return vec4(high, albedo, dye, n * 0.5 + 0.15);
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
    float arrival = 1.03 * p.y - 1.56 * p.x;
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
