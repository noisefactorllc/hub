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

float pulse(float x) {
    return 0.5 + 0.5 * cos(x);
}

float cycle() {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(time + phase);
}

// Height toward the detector, reflectance, material mix and grain.
vec4 specimen(vec2 p, float t, float drive) {
    vec2 q = rot(p, 0.88);
    float n = fbm(q * 3.8);
    float dust = fbm(q * 32.0);
    float h = 0.14 + 0.22 * n;
    float dye = 0.13;
    float a = 0.26 + 0.14 * dust;
    float jag = noise2(vec2(11.5 * q.y, 22.5 * q.x)) - 0.5;
    float grit = (dust - 0.5) * 0.08;
    float ridge = 0.193 * sin(2.1 * q.y + 0.31 * drive * sin(t)) + 0.46 * (n - 0.5);
    // Each peeling lamina exposes a rolled lip, compressed strata and a shadow beneath.
    for (int i = 0; i < 7; i++) {
        float k = float(i);
        float v = q.y + 0.45 * k;
        float bending = sin(t - 1.73 * k + 2.5 * v);
        float tear = sin(5.6 * v + k) + 0.33 * sin(13.7 * v - 3.21 * k) + 0.31 * jag;
        float split = smoothstep(0.38, 1.31, tear);
        float edge = 0.49 * k - 1.94 + 0.119 * sin(3.82 * k) + ridge + 0.22 * split;
        float x = q.x - edge + 0.138 * drive * bending + 0.086 * jag + grit;
        float radius = 0.067 + 0.11 * shape + 0.034 * cos(4.2 * v + k - 0.74 * drive * bending);
        float roll = max(0.016, radius * (1.0 - 0.73 * split));
        float u = x / roll;
        float curl = sqrt(max(0.0, 1.0 - (u - 1.0) * (u - 1.0)));
        float profile = 1.0 - smoothstep(0.0, 1.6, u);
        float layers = pulse(52.0 * x + 9.4 * profile + 0.61 * sin(18.0 * v) + 1.75 * jag);
        float deep = 1.0 - smoothstep(-0.23, 0.18, u);
        float strata = 0.033 * layers + 0.017 * pulse(125.0 * v + 7.0 * dust);
        float z = 0.324 + 0.068 * k + (0.064 + 0.85 * roll) * curl + 0.033 * tear + strata + grit;
        float w = smoothstep(-0.018, 0.008, x + 0.029 * layers) * smoothstep(-0.026, 0.035, z - h);
        float edgeShadow = 1.0 - smoothstep(0.0, 0.127, abs(x));
        a *= 1.0 - 0.46 * edgeShadow;
        h = mix(h, z, w);
        dye = mix(dye, 0.71 - 0.42 * profile - 0.11 * layers + 0.06 * sin(k), w);
        a = mix(a, 0.33 + 0.27 * dust + 0.16 * layers + 0.13 * curl - 0.22 * deep, w);
    }
    return vec4(h, a, dye, 0.53);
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
    float arrival = 0.94 * p.y + 0.74 * p.x;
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
