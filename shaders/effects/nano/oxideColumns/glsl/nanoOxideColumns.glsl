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

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.00001), 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

float bell(float x) {
    return exp(-x * x);
}

float cycle() {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(time + phase);
}

// Height toward the detector, reflectance, material mix and grain.
vec4 specimen(vec2 p, float t, float drive) {
    vec2 q = rot(p, 0.53) * vec2(1.96, 3.57);
    q += vec2(noise2(q * 0.78), noise2(q * 1.14)) * 0.219;
    float grit = fbm(q * 5.8);
    float h = 0.065 + 0.091 * grit;
    float a = 0.18;
    float dye = 0.13;
    for (int i = 0; i < 12; i++) {
        float j = float(i);
        float row = floor(q.y) + floor(j / 3.0) - 2.0;
        float b = fract(0.5 * row);
        float col = floor(q.x - b) + j - floor(j / 3.0) * 3.0 - 1.0;
        float rnd = hash21(latticeCell(vec2(col, row)));
        float lift = 0.65 + 0.296 * drive * sin(t - row * 0.69 + col * 0.59);
        float tall = 0.221 + (0.78 + 1.11 * shape) * lift * rnd;
        tall += 0.176 * cos(0.92 * col - 0.81 * row) + 0.079 * grit;
        tall = smin(tall, 1.365, 0.227);
        vec2 v = q - vec2(col + b, row + tall);
        float x = abs(v.x);
        float hex = max(x, 0.61 * x + 0.748 * abs(v.y));
        float d = max(x, 0.61 * x + 0.748 * max(v.y, -v.y - tall)) - 0.456;
        float top = 1.0 - smoothstep(0.435, 0.468, hex);
        float hollow = hex + 0.067 * (0.63 - lift) + 0.095 * (grit - 0.5);
        float crater = smoothstep(0.713, 0.94, rnd) * (1.0 - smoothstep(0.233, 0.305, hollow));
        float edge = bell(22.0 * (hex - 0.405));
        float z = 0.225 + 0.347 * tall + 0.126 * top + 0.161 * min(v.y, 0.0) + 0.04 * grit - 0.116 * crater + 0.021 * edge;
        float aa = max(0.013, 2.26 * px());
        float k = smoothstep(-aa, aa, -d) * smoothstep(-0.01, 0.01, z - h);
        h = mix(h, z, k);
        a = mix(a, 0.244 + 0.19 * rnd + 0.314 * top - 0.268 * crater + 0.092 * cos(39.0 * v.y) * (1.0 - top), k);
        dye = mix(dye, 0.22 + 0.48 * rnd + 0.17 * top, k);
    }
    return vec4(h, a, dye, 0.28 + 0.41 * grit);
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
    float arrival = 1.72 * p.y + 1.36 * p.x;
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
