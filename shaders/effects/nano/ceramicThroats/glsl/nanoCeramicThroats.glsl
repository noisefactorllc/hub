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
    vec2 q = rot(p, -0.3);
    float strain = noise2(q * 2.1);
    q += vec2(0.24 * strain, 0.18 * sin(2.2 * q.x + 0.54 * strain + 0.38 * drive * sin(t)));
    q *= 2.95;
    vec2 baseId = floor(q);
    float h = 0.0;
    float dust = fbm(q * 1.92);
    float wall = 1.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 id = baseId + vec2(float(i), float(j));
            float n = hash21(latticeCell(id));
            vec2 a = q - id - vec2(0.27 + 0.46 * fract(id.y * 0.5), 0.5) - vec2(0.12 * n, 0.1 * sin(n * 14.0));
            a.x += 0.11 * drive * sin(t + id.y * 0.5);
            float d = length(a) - 0.19 - 0.19 * shape - 0.079 * n - 0.063 * drive * sin(t + TAU * n);
            wall = smin(wall, d, 0.045);
        }
    }
    float plug = 0.16 * smoothstep(0.63, 0.86, dust) * bell((wall + 0.31) * 11.2);
    float cuff = bell((wall - 0.065) * 14.5);
    float stepZ = smoothstep(-0.145, 0.048, wall);
    h = 0.08 + plug + 0.52 * stepZ + 0.115 * cuff + 0.088 * dust;
    h += 0.17 * sin(1.7 * q.x + strain) + 0.014 * pulse(wall * 79.0) * stepZ;
    return vec4(h, 0.21 + 0.37 * stepZ + 0.14 * cuff, 0.22 + 0.6 * strain, 0.81);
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
    float arrival = 3.3 * length(p - vec2(0.34, 0.11));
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
