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

float smax(float a, float b, float k) {
    return -smin(-a, -b, k);
}

float cycle() {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(time + phase);
}

// Height toward the detector, reflectance, material mix and grain.
vec4 specimen(vec2 p, float t, float drive) {
    vec2 q = rot((p + vec2(0.34, 0.03)) * 0.78, 0.18);
    float dust = fbm(q * 17.0);
    float h = 0.13 + dust * 0.19;
    float a = 0.13 + 0.34 * dust;
    float dye = 0.13;
    float grain = 0.78;
    for (int i = 0; i < 30; i++) {
        float n = float(i);
        float r = fract(n * 0.618034);
        float phaseN = n * 5.278;
        float f = n / 30.0;
        float sway = drive * sin(t + n * 4.04);
        float turn = 2.4 * n + 0.594 * cos(phaseN);
        vec2 v = rot(q, turn + 0.15 * sway);
        v += vec2(0.194 - 0.41 * r, 0.311 * cos(n * 2.805) + 0.041 * sway);
        float reach = max(0.21, (2.47 - f * 1.56) * (0.548 + 0.54 * r + 0.156 * sway));
        float width = max(0.046, (0.091 + shape * 0.159 + 0.039 * drive * sin(t + 3.9 * r)) * (0.72 + 0.572 * r));
        if (abs(v.y) > width * 1.17 || v.x > reach * 1.13) { continue; }
        // Stepped prisms grow in bundles with interlocking cleavage faces.
        float bundle = v.y / width;
        float facets = bundle * 2.5 + 0.29 * dust;
        float key = floor(facets + 0.5);
        float rib = abs(facets - key) * 2.0;
        float offsetZ = cos(2.09 * key + n);
        float x = v.x / reach + 0.139 * abs(key) + 0.081 * offsetZ;
        float heel = smoothstep(-0.39, 0.26, x);
        float tip = min(1.0, (1.0 - x) * (7.6 + 2.66 * r));
        float d = smax(max(rib - tip, abs(key) - 2.7) * width * 0.19, -v.x - 0.362 + 0.43 * r, 0.005);
        float cap = min(tip, 1.0 - 0.94 * rib);
        float striation = fract(13.0 * x + 0.29 * rib + 0.12 * dust);
        float z = 0.15 + 0.091 * heel + 0.389 * f + 0.066 * r + 0.058 * cap + 0.045 * offsetZ;
        z += x * (0.126 + 0.051 * sway) + 0.021 * dust + 0.013 * striation;
        float aa = max(0.003, 0.68 * px());
        float k = smoothstep(-aa, aa, -d) * smoothstep(-0.007, 0.009, z - h);
        h = mix(h, z, k);
        a = mix(a, 0.386 + 0.19 * r + 0.133 * cap + 0.13 * bundle + 0.128 * striation, k);
        dye = mix(dye, 0.107 + 0.541 * f + 0.221 * offsetZ, k);
        grain = mix(grain, 0.25 + 0.55 * r, k);
    }
    return vec4(h, a, dye, grain);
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
    float arrival = 1.92 * length(p + vec2(0.13, 0.0));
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
