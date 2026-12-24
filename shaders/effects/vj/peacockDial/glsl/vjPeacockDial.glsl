#version 300 es
precision highp float;

uniform vec2 resolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float hue;
uniform float glow;
out vec4 fragColor;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}


const float TAU = 6.28318530718;

vec2 rot(vec2 v, float a) {
    return cos(a) * v + sin(a) * vec2(-v.y, v.x);
}

float bell(float x) {
    return 1.0 / (1.0 + x * x);
}

float cell(float x) {
    return fract(x + 0.5) - 0.5;
}

float crest(float x) {
    float u = clamp(x, 0.0, 1.0);
    float q = u * u * u;
    return q * q;
}

vec3 pigment(float tint) {
    vec3 dye = vec3(0.5) + 0.5 * cos(TAU * (vec3(hue + tint) + vec3(0.0, 0.67, 0.33)));
    return dye * dye + vec3(0.016, 0.008, 0.028);
}

// Continuous caustics in world space keep the reflected pattern attached.
float cascade(vec3 point, float t) {
    vec3 q = point;
    float f = 0.0;
    float a = 0.58;
    for (int i = 0; i < 4; i++) {
        q = q.yzx * 1.73 + sin(q.zxy + t) * 0.91 + vec3(0.81, 1.39, 2.62);
        f += a * dot(sin(q), cos(q.yzx)) * 0.47;
        a *= 0.56;
    }
    return f;
}

vec3 drift(vec3 d, float t, float tint) {
    vec3 v = 2.7 * d + vec3(0.19 * sin(2.0 * t + 1.56 * d.y), 0.28, 0.57 * sin(t - 1.83 * d.x));
    float a = cascade(v, t);
    float b = cascade(v * 1.86 + a, -t);
    float dust = bell(5.71 * (d.y + 0.53 * a - 0.27 * b));
    vec3 light = pigment(tint + 0.18 * b) * (0.17 + 0.14 * a + 0.48 * dust);
    light += pigment(tint + 0.41 + 0.13 * a) * (0.21 + 0.55 * dust) * (0.34 + b * b);
    for (int i = 0; i < 3; i++) {
        float k = float(i);
        vec2 grid = d.xy * (31.0 + 46.0 * k) + vec2(sin(k + t), cos(t - k)) * (1.21 + k * 0.81);
        vec2 id = floor(grid);
        float seed = fract(dot(id, vec2(0.43521, 0.7813)) + 0.076 * k);
        vec2 off = 0.5 + 0.33 * sin(vec2(131.0, 248.0) * seed);
        vec2 q = fract(grid) - off;
        float sparkle = crest(cos(41.0 * seed - t));
        light += (vec3(0.35) + pigment(tint + seed)) * (0.34 + 0.16) * sparkle * bell(28.0 * length(q));
    }
    return light;
}

vec3 turn(vec3 q, float yaw, float pitch) {
    vec2 v = rot(q.xz, yaw);
    return vec3(v.x, rot(vec2(q.y, v.y), pitch));
}

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 ray = normalize(vec3(p, 2.08));
    vec3 rayEye = vec3(0.0, 0.79, -3.27);
    if (rigChanged()) {
        rayEye = rigOrigin(rayEye, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 3.27);
        ray = rigDirection(normalize(vec3(ray.xy * rigFov(), ray.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
    }
    float yaw = 0.157 * sin(2.0 * t);
    float tilt = 0.28 + 0.18 * cos(t);
    vec3 o = turn(rayEye, yaw, tilt);
    vec3 d = turn(ray, yaw, tilt);
    vec3 col = drift(ray, t, 0.342) * 0.59;
    // Interference sweeps out from the pivot across overlapping fans. The
    // changing pitch of the aligned fibres separates gold from turquoise.
    for (int i = 0; i < 6; i++) {
        float z = -0.72 + 0.46 * float(i);
        if (d.z > 0.0) { z = 0.86 - z; }
        float depth = (z - o.z) * sign(d.z) / max(abs(d.z), 0.018);
        vec2 q = o.xy + d.xy * depth + vec2(0.117 * sin(2.0 * t + z), 0.38 + 0.28 * z);
        float r = length(q);
        float a = atan(q.x, q.y + 0.00001);
        float arrival = 2.0 * t - 2.41 * r + 1.47 * z + 0.67 * sin(4.0 * a - t);
        float sweep = a + 0.196 * sin(arrival) + 0.121 * sin(5.0 * a + z * 1.73 + t);
        float gap = 1.69 + 0.59 * z + 0.28 * cos(5.0 * sweep + z) + 0.18 * sin(arrival - 2.0 * sweep);
        float track = r - gap;
        float spoke = 39.0 * sweep + 3.96 * r + 0.63 * sin(15.0 * sweep - 1.41 * r) + 1.3 * z;
        float u = cell(spoke / TAU);
        float barb = 8.81 * track - 0.91 * abs(u) + 0.21 * sin(spoke - t);
        float silk = bell(18.0 * cell(barb)) * (1.0 - smoothstep(0.24, 0.64, fwidth(barb)));
        float quill = bell(14.0 * u) * (1.0 - smoothstep(1.46, 3.89, fwidth(spoke)));
        float flare = crest(cos(3.0 * sweep - arrival + track * 4.3));
        float ink = 0.5 + 0.5 * sin(7.0 * sweep + 6.4 * track - t + 0.86 * sin(spoke));
        float coat = (1.0 - smoothstep(-0.08, 0.41, track + 0.13 * abs(u))) * smoothstep(-1.18, -0.27, track);
        float feather = coat * (0.36 + 0.61 * ink) + 0.16 * bell(7.1 * track);
        float gate = smoothstep(0.03, 0.32, depth) * smoothstep(0.21, 0.49, r) * smoothstep(-0.31, 0.12, q.y);
        float border = bell(31.0 * (track + 0.087 * sin(spoke)));
        vec3 iridescence = pigment(0.43 + 0.26 * ink - 0.08 * z + 0.13 * cos(arrival));
        vec3 gold = pigment(0.77 + 0.058 * ink) + vec3(0.27, 0.19, 0.08);
        vec3 plumage = iridescence * (0.29 + 1.36 * silk + 0.77 * quill + 0.42 * ink);
        plumage += gold * (0.87 * quill + 1.1 * silk * flare + 0.62 * border);
        col = mix(col, plumage, gate * feather * 0.85);
        col += gate * (0.25 + 0.81 * flare) * (gold * border + vec3(1.2, 0.85, 0.61) * quill * feather);
    }
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
