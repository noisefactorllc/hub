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

float pulse(float x) {
    return 0.5 + 0.5 * cos(x);
}

float cycle() {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(time + phase);
}

// Height toward the detector, reflectance, material mix and grain.
vec4 specimen(vec2 p, float t, float drive) {
    vec2 q = rot(p, 0.38);
    q += 0.113 * vec2(sin(3.31 * q.y + 0.6 * drive * sin(t)), sin(3.17 * q.x + 0.52 * drive * cos(t)));
    float closest = 6.0;
    float adjacent = 9.0;
    float ringId = 0.0;
    float localTilt = 0.0;
    for (int i = 0; i < 13; i++) {
        float j = float(i);
        float a = j * 2.4;
        float spread = sqrt(0.58 * j);
        vec2 c = spread * vec2(cos(a), sin(a));
        vec2 v = q - c;
        float r = length(v * vec2(0.861, 1.13)) + 0.071 * sin(a);
        adjacent = min(adjacent, max(r, closest));
        if (r < closest) {
            closest = r;
            ringId = j;
            localTilt = atan(v.y, v.x + 0.00001);
        }
    }
    float f = noise2(9.12 * q);
    float tube = 0.112 + 0.067 * sin(ringId * 2.42);
    float a = closest * (6.47 + 8.74 * shape + 1.17 * cos(4.33 * ringId)) + 0.223 * sin(3.0 * localTilt) + 0.31 * f;
    a += 0.551 * drive * cos(t + 2.83 * closest + ringId);
    float shell = pulse(a * TAU);
    float organic = fbm(11.7 * q);
    float mortar = smoothstep(0.001, 0.127, adjacent - closest);
    float rim = smoothstep(tube * 0.63, tube + 0.08, closest);
    float reliefH = 0.397 + 0.146 * sin(ringId * 3.17 + 1.26) + 0.079 * shell - 0.077 * closest + 0.092 * organic;
    reliefH += 0.094 * cos(closest * 13.0 + 0.57 * sin(localTilt * 5.0)) + 0.082 * f;
    float raised = mix(0.143 + organic * 0.079, reliefH, rim);
    return vec4(mix(0.15 + f * 0.046, raised, mortar), 0.371 + 0.129 * shell * rim + 0.154 * mortar, 0.18 + rim * (0.57 + 0.16 * cos(ringId)), 0.56);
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
    float arrival = 1.68 * p.x + 1.41 * p.y;
    float localPhase = 2.0 * t - arrival + 0.55 * sin(t + 0.73 * arrival);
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
