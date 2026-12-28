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

float bell(float x) {
    return exp(-x * x);
}

float pulse(float x) {
    return 0.5 + 0.5 * cos(x);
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
    vec2 u = rot(p * 0.773, -0.373);
    float ground = fbm(u * vec2(13.0, 3.2));
    float grain = noise2(26.0 * u);
    // The small stalks behind the calyx follow the same wind at a lower height.
    vec2 tufts = vec2(8.2 * u.x + 0.62 * sin(4.1 * u.y + drive * sin(t - u.x)), 1.7 * u.y);
    float spire = cell(tufts.x);
    float tuftTip = tufts.y + 1.03 - hash21(latticeCell(vec2(tufts.x + 0.5, 17.0)));
    float velvet = bell(6.6 * spire) * (1.0 - smoothstep(-0.18, 0.09, tuftTip));
    float high = 0.075 + 0.19 * ground + 0.12 * velvet;
    float dye = 0.12 + ground * 0.19;
    float albedo = 0.24 + 0.21 * ground + 0.16 * velvet;
    for (int i = 0; i < 17; i++) {
        float k = float(i);
        float rng = hash21(latticeCell(vec2(k, 31.0)));
        float root = cell(k * 0.618034 + 0.32) * 4.9;
        float crown = 0.91 - 1.6 * rng;
        float size = max(0.051, 0.062 + 0.0094 * k + 0.123 * shape + 0.029 * drive * sin(t - k + 2.1 * rng));
        float slope = 0.153 + 0.197 * drive * sin(t + 2.0 * rng + k) - 0.38 * sin(2.12 * k);
        float y = clamp((u.y + 1.6) / (1.6 + crown), 0.0, 1.0);
        float x = u.x - root - slope * y * y - 0.072 * sin(y * 5.0 + k);
        float qy = (u.y - crown) / size;
        float qx = x / size - clamp(qy, -1.1, 1.5) * (0.29 * sin(k) + 0.15 * drive * sin(t + k));
        if (abs(qx) > 1.7 || qy > 1.65) { continue; }
        // The fluted neck opens into a folded cup. Ridges continue around its rim.
        float throat = smoothstep(-1.36, 0.53, qy);
        float aperture = 0.76 + 0.32 * rng + 0.18 * drive * sin(t - k + qy);
        float width = 0.134 + 0.11 * (1.0 - y) + aperture * throat * throat;
        float s = qx / max(0.08, width);
        float ribs = pulse(16.4 * s + 2.3 * rng + 0.77 * sin(6.5 * s - qy));
        float lip = 0.56 + 0.22 * s * s + 0.16 * sin(4.4 * s + 7.1 * k) + 0.18 * ribs + 0.11 * (grain - 0.5);
        float rimDist = qy - lip;
        float d = smax(abs(qx) - width * (0.91 + 0.07 * ribs), rimDist, 0.14);
        float roll = sqrt(max(0.0, 1.0 - s * s));
        float rim = bell(5.9 * (rimDist + 0.115));
        float throatShade = bell(2.9 * (rimDist + 0.32)) * roll;
        float relief = roll * (0.049 + 0.066 * throat) + 0.025 * ribs * throat + 0.047 * rim - 0.056 * throatShade;
        float z = 0.213 + 0.028 * k + 0.035 * y + relief + 0.019 * grain + 0.013 * bell(12.0 * cell(y * 6.0));
        float mask = smoothstep(-0.66 * px(), 0.66 * px(), -size * d) * smoothstep(-0.015, 0.018, z - high);
        high = mix(high, z, mask);
        albedo = mix(albedo, 0.36 + 0.17 * roll + 0.19 * rim + 0.09 * grain + 0.14 * throat * ribs - 0.19 * throatShade, mask);
        dye = mix(dye, 0.27 + 0.63 * throat - 0.058 * ribs + 0.08 * rng, mask);
    }
    return vec4(high, albedo, dye, 0.66 - 0.46 * dye);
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
    float arrival = 1.84 * p.y + 0.48 * sin(2.7 * p.x);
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
