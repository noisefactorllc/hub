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

float cell(float x) {
    return fract(x + 0.5) - 0.5;
}

float cycle() {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(time + phase);
}

// Height toward the detector, reflectance, material mix and grain.
vec4 specimen(vec2 p, float t, float drive) {
    vec2 u = rot(p, 0.57);
    float veins = bell(8.0 * cell(u.x * 2.4 + 0.19 * sin(u.y * 4.5)));
    float fine = fbm(13.0 * p);
    float high = 0.09 + 0.08 * veins + 0.19 * fine;
    float dye = 0.19 + 0.1 * veins;
    float albedo = 0.29 + 0.21 * fine;
    for (int i = 0; i < 8; i++) {
        float layer = floor(float(i) / 4.0);
        float k = float(i) - 4.0 * layer;
        vec2 c = vec2(-1.39 + 1.05 * k, sin(k * 3.7 + 1.45) * 0.58);
        vec2 q = p * (0.89 - 0.22 * layer) - c;
        if (i < 4) { q = rot(q + vec2(0.43, -1.27 * c.y), 1.9); }
        q.y *= 1.108 + 0.194 * cos(k);
        float r = length(q);
        if (r > 1.45) { continue; }
        float arms = 4.0 + k + 2.0 * (1.0 - layer);
        float a = atan(q.y, q.x + 0.00001) + 0.45 * k;
        float torsion = 0.36 * sin(2.3 * r + k + 0.56 * drive * sin(t)) + 0.13 * sin(2.0 * a - k) + 0.091 * sin(3.0 * a + k);
        float ray = cell((a + torsion) * arms / TAU) * TAU / arms;
        float b = a + torsion - ray;
        float span = 0.83 + 0.251 * sin(3.0 * b + k) + 0.209 * sin(2.0 * b - k) + 0.104 * drive * cos(2.0 * b + t);
        float x = r / max(0.24, span);
        float v = r * ray + 0.039 * r * sin(6.1 * r + b + 0.57 * drive * sin(t));
        float taper = 1.0 - smoothstep(0.0, 1.0, x);
        float width = 0.0036 + (0.013 + 0.03 * shape) * taper;
        // Lateral barbs lean away from the rachis and divide as they approach the tip.
        float wing = min(0.86 * r * PI / arms, 0.019 + (0.21 + 0.17 * shape) * taper);
        float side = abs(v) / max(0.004, wing);
        float barb = r * (11.6 + 2.7 * sin(b)) - 1.51 * side - 0.93 * side * side;
        barb += 0.37 * sin(5.0 * b + 2.0 * r) + 0.23 * smoothstep(-0.012, 0.01, v);
        float spine = abs(cell(barb)) * 0.083 - 0.0114 * (1.0 - 0.56 * side);
        float tine = abs(cell(3.0 * barb + 2.6 * side)) * 0.029 - 0.0045;
        float tuft = smin(spine, max(tine, spine - 0.013), 0.003);
        float edge = abs(v) - wing * (0.83 + 0.17 * sin(15.5 * r + k));
        float d = smin(abs(v) - width, max(tuft, edge), 0.01);
        d = smin(max(d, r - span), r - 0.079, 0.037);
        float bed = bell(8.8 * r);
        float chord = bell(v / width);
        float barbTip = 1.0 - smoothstep(0.08, 1.03, side);
        float z = 0.278 + 0.258 * layer + 0.04 * k + 0.079 * sin(3.2 * r - k) + 0.018 * fine + 0.129 * bed;
        z += (0.081 * chord + 0.036 * barbTip + 0.057 * cos(2.0 * b) - 0.04 * x) * (1.0 - bed);
        float mask = smoothstep(-0.82 * px(), 0.82 * px(), -d) * smoothstep(-0.008, 0.023, z - high);
        high = mix(high, z, mask);
        dye = mix(dye, 0.77 + 0.16 * bed - 0.075 * k - 0.17 * barbTip, mask);
        albedo = mix(albedo, 0.21 + 0.16 * layer + 0.12 * fine + 0.23 * chord + 0.077 * barbTip + 0.11 * bed, mask);
    }
    return vec4(high, albedo, dye, 0.42 + 0.33 * fine);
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
    float arrival = 1.38 * p.x - 2.67 * p.y;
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
