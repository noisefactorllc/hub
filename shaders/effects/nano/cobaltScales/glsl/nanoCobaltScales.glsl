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

float cycle() {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(time + phase);
}

// Height toward the detector, reflectance, material mix and grain.
vec4 specimen(vec2 p, float t, float drive) {
    vec2 v = rot(p, -0.47);
    v.y += 0.07 * sin(3.7 * v.x) + 0.066 * drive * cos(3.5 * v.x + t);
    vec2 st = v * vec2(1.62, 2.65);
    float grit = fbm(v * 13.0);
    float h = 0.091 + 0.16 * grit;
    float a = 0.23;
    float dye = 0.11;
    for (int i = 0; i < 9; i++) {
        float j = float(i);
        float row = floor(j / 3.0) + floor(st.y) - 1.0;
        float shiftX = fract(row * 0.5);
        float col = floor(st.x - shiftX) + j - floor(j / 3.0) * 3.0 - 1.0;
        float rnd = hash21(latticeCell(vec2(col, row)));
        vec2 q = st - vec2(col + shiftX + 0.5, row + 0.431);
        q.x += 0.164 * sin(row + 3.6 * rnd);
        q = rot(q, 0.459 * (rnd - 0.5) + 0.076 * drive * sin(t + col));
        float r = length(q * vec2(1.344 + 0.21 * rnd, 0.837 + 0.426 * (1.0 - shape))) + grit * 0.044;
        float lift = drive * sin(t + row + 0.79 * rnd);
        float ridges = fract((5.9 + 3.8 * rnd) * r + 0.084 * grit + 0.483 * lift);
        ridges -= smoothstep(1.0 - clamp(px() * 21.0, 0.076, 0.326), 1.0, ridges);
        float d = r - 0.88 - 0.083 * lift - 0.081 * rnd;
        float z = 0.37 + 0.231 * rnd + 0.097 * (1.0 - r * r) + 0.023 * ridges + q.y * (0.18 + 0.092 * lift);
        float k = smoothstep(-0.015, 0.015, -d) * smoothstep(-0.013, 0.013, z - h);
        h = mix(h, z, k);
        a = mix(a, 0.446 + 0.192 * q.y + 0.167 * ridges + 0.114 * rnd, k);
        dye = mix(dye, 0.14 + 0.78 * rnd, k);
    }
    return vec4(h, a, dye, 0.58);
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
    float arrival = 3.7 * p.y + 0.43 * p.x;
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
