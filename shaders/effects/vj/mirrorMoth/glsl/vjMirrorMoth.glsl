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
    vec3 eye = vec3(0.0, 0.0, -3.31);
    vec3 ray = normalize(vec3(p, 2.31));
    if (rigChanged()) {
        eye = rigOrigin(eye, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 3.31);
        ray = rigDirection(normalize(vec3(ray.xy * rigFov(), ray.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
    }
    vec3 col = drift(ray, t, 0.728) * 0.58;
    for (int j = 0; j < 14; j++) {
        float z = float(j) * 0.389 + 4.962;
        vec3 pos = eye + z * ray;
        pos.x += 0.49 * sin(t + z * 0.346);
        float a = atan(pos.y, pos.x + 0.00001);
        float radial = length(pos.xy);
        float f = radial - 3.67 - 0.937 * cos(5.0 * a + t + z) - 0.476 * cos(8.0 * a + z);
        float wisp = crest(cos(39.0 * a + 11.0 * f - t));
        col += pigment(0.728 + 0.213 + 0.131 * sin(z)) * (0.097 + wisp * 0.438) * bell(4.2 * f);
    }
    float swing = 0.38 + 0.216 * sin(t + 1.3);
    float beat = sin(3.0 * t + 0.54 * 0.24);
    vec3 hub = vec3(0.19 * sin(t), 0.18 * sin(2.0 * t + 0.4), 0.16 + 0.08 * cos(3.0 * t));
    vec3 o = turn(eye - hub, swing, 0.33 * sin(2.0 * t));
    vec3 d = turn(ray, swing, 0.33 * sin(2.0 * t));
    float roll = 0.25 * sin(t - 0.19);
    o = vec3(rot(o.xy, roll), o.z);
    d = vec3(rot(d.xy, roll), d.z);
    // Opposed travelling folds refract the same spectrum. Their overlapping
    // fringe orders open and dissolve as the wave reaches the outer pleats.
    vec3 radiance = vec3(0.0);
    float transmission = 1.0;
    float start = max(0.001, -dot(o, d) - 1.39);
    for (int i = 0; i < 14; i++) {
        vec3 q = o + d * (start + float(i) * 0.207);
        float s = sqrt(q.x * q.x + 0.013);
        float arrival = 3.0 * t - 2.26 * s + 1.6 * q.z + 0.88 * sin(t - 1.32 * q.y);
        float flex = sin(arrival) * (1.0 - bell(2.9 * s));
        float throat = q.y + 0.15 * beat + 0.36 * flex + 0.1 * q.z;
        float arc = min(2.9, s) * (0.53 + 0.19 * cos(t + q.y));
        float lobe = sqrt(throat * throat + 0.07) - arc;
        float fold = 4.27 * lobe + 1.19 * cos(2.74 * s + 2.16 * q.y + 1.47 * q.z - t);
        float glancing = 0.77 * sin(fold + 2.26 * q.z) + 0.28 * sin(2.31 * fold - t);
        float path = q.z + 0.41 * glancing - 0.26 * flex;
        float rim = bell(14.3 * path);
        float soft = bell(4.89 * path);
        float streak = 1.76 * fold + 2.57 * glancing + 3.37 * path;
        float mask = bell(11.1 * cell(streak)) * (1.0 - smoothstep(0.22, 0.68, fwidth(streak)));
        float thickness = 10.17 * path + 2.37 * flex + 2.08 * lobe;
        float diffraction = 0.5 + 0.5 * cos(thickness + 1.18 * glancing);
        float fracture = crest(cos(11.4 * s - 5.28 * throat + 3.0 * t + fold));
        float falloff = bell(1.57 * lobe) * bell(0.84 * (s - 0.67));
        vec3 violet = pigment(0.728 + 0.14 * flex + 0.06 * glancing);
        vec3 gold = pigment(0.137 + 0.23 * diffraction) + vec3(0.182, 0.159, 0.13);
        vec3 sheen = mix(violet, gold, diffraction);
        float light = soft * (0.13 + 0.71 * mask) + rim * (0.42 + 1.18 * fracture);
        radiance += transmission * falloff * (sheen * light + vec3(0.78, 0.91, 1.0) * mask * rim * (0.41 + 1.62 * fracture));
        transmission *= 1.0 - 0.53 * falloff * soft;
    }
    col = transmission * col + radiance;
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
