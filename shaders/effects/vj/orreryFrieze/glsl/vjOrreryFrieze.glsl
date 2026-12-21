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
    vec3 ray = normalize(vec3(p, 2.13));
    vec3 ro = vec3(0.26 + 0.113 * cos(t), 0.069 * sin(2.0 * t), -3.2);
    if (rigChanged()) {
        ro = rigOrigin(ro, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 3.2);
        ray = rigDirection(normalize(vec3(ray.xy * rigFov(), ray.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
    }
    vec3 col = drift(ray, t, 0.622) * 0.67;
    // The centres of the orbital planes exchange sheets of
    // luminous dust. Their changing inclinations shear each other's wakes.
    vec3 radiance = vec3(0.0);
    float density = 0.0;
    for (int i = 0; i < 5; i++) {
        float k = float(i) - 2.0;
        float wave = t - 1.14 * k + 0.62 * sin(2.0 * t - 1.71 * k);
        vec3 centre = vec3(k * 1.723, 0.348 * sin(wave), 0.713 * cos(wave));
        vec3 o = turn(ro - centre, 0.651 * sin(t + k), 0.517 * cos(wave));
        vec3 d = turn(ray, 0.651 * sin(t + k), 0.517 * cos(wave));
        float crossing = -dot(o, d);
        for (int j = 0; j < 3; j++) {
            float f = float(j);
            float a = wave + f * 2.09;
            float delay = 0.63 * sin(a) - 0.3 * f;
            float depth = crossing + delay;
            vec3 q = turn(o + depth * d, 0.617 * f + 0.28 * cos(a + 0.24), 0.823 * sin(a));
            vec2 field = vec2(q.x * 0.52, q.y + 0.21 * sin(3.7 * q.x + a));
            float r = length(field);
            float angle = atan(field.y, field.x + 0.00001);
            float pitch = 2.0 * angle + 5.41 * r + 0.83 * sin(3.0 * angle + t + 1.7 * q.z);
            float swell = 0.28 * sin(4.83 * r - 2.0 * a) + 0.31 * cos(pitch + a);
            float stream = r - 0.42 - 0.17 * f - swell + 0.26 * q.z;
            float focus = crest(cos(2.0 * a - 3.41 * stream + angle));
            float ring = bell(5.86 * stream);
            float tide = 5.81 * stream + 0.71 * sin(3.0 * angle + 1.23 * q.z - t);
            float fineness = 1.0 - smoothstep(0.24, 0.74, fwidth(tide));
            float fibre = mix(0.14, bell(16.2 * cell(tide)), fineness);
            float wake = crest(cos(pitch - a + 2.19 * q.z));
            float flare = crest(cos(23.0 * angle - t + 7.3 * stream));
            float gate = smoothstep(0.0, 0.26, depth) * smoothstep(0.013, 0.18, r) * bell(0.21 * depth);
            float weight = ring * gate * (0.13 + 0.79 * focus + 0.63 * wake) * (0.41 + 0.86 * ring);
            float diffuse = (0.073 + 0.048 * glow) * bell(2.83 * stream) * wake;
            vec3 dust = pigment(0.579 + 0.173 * k + 0.23 * swell + 0.058 * f);
            vec3 light = pigment(0.138 + 0.16 * f) + vec3(0.24, 0.18, 0.11);
            radiance += weight * (dust * (0.21 + 1.64 * fibre) + light * (0.91 * flare * wake + 0.65 * focus * fibre));
            radiance += dust * diffuse * gate + vec3(1.11, 0.89, 0.84) * weight * flare * focus * fibre * (1.03 + 1.61 * glow);
            density += weight * 0.27;
        }
    }
    col = col * exp(-density) + radiance;
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
