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
    vec2 v = rot(p, 0.53);
    vec2 w = v + 0.21 * vec2(sin(3.8 * v.y), cos(3.8 * v.x));
    float bed = noise2(w * 3.4);
    float lip = bell(6.5 * (bed - 0.52));
    float high = 0.21 + 0.072 * lip + 0.087 * bed + 0.057 * fbm(w * 16.2);
    float dye = 0.18 + 0.23 * bed;
    float albedo = 0.43 + 0.06 * lip;
    for (int i = 0; i < 5; i++) {
        float k = float(i);
        float rnd = hash21(latticeCell(vec2(k, 33.0)));
        vec2 offset = vec2(0.93 * (k - 2.0), 0.49 * sin(2.75 * k + 1.7));
        vec2 q = rot(v - offset, 1.33 + (rnd - 0.5) * 1.9);
        float x = q.x / (0.55 + 0.34 * rnd);
        float bow = 1.0 - x * x;
        float width = 0.053 + 0.109 * shape + drive * 0.046 * sin(k + t);
        float delta = abs(q.y + 0.11 * x * x) - (0.118 + width) * bow;
        float guard = 0.13 * 0.13 * bow - delta * delta;
        float bedding = bell(4.46 * abs(q.y)) * bell(1.02 * x);
        high += 0.101 * bedding;
        float z = sqrt(max(0.0, guard));
        float gap = smax(abs(q.y + 0.11 * x * x) - width * bow, abs(x) - 0.96, 0.071);
        float flanks = bell(11.8 * (gap - 0.306));
        high += 0.039 * flanks;
        float rim = bell(67.0 * (gap - 0.046));
        float trench = 1.0 - smoothstep(-0.043, 0.011, gap);
        float bars = pulse(x * 56.0 + 3.9 * sin(2.4 * x + delta * 4.0));
        float form = 0.352 + 2.408 * z + 0.069 * rim - 0.141 * trench + 0.017 * bars * smoothstep(0.0, 0.082, z) + 0.068 * q.y;
        float mask = max(smoothstep(-0.015, 0.002, guard), trench);
        high = mix(high, form, mask);
        dye = mix(dye, 0.44 + 0.31 * rnd + 0.2 * rim, mask);
        albedo = mix(albedo, 0.481 + 1.614 * z + 0.098 * rim - 0.24 * trench + 0.098 * bedding, mask);
    }
    return vec4(high, albedo, dye, 0.28 + 0.33 * bed);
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
    float arrival = 3.28 * length(p - vec2(0.41, -0.35));
    float localPhase = t - arrival + 0.63 * sin(t - arrival + 0.9);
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
