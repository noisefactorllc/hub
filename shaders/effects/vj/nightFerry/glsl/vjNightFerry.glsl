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

float wave(vec2 q, float t) {
    float a = sin(2.6 * q.x + 4.8 * q.y - 3.0 * t + sin(2.36 * q.x + t));
    float b = cos(1.4 * q.y - 1.3 * q.x + t + 0.4 * sin(4.1 * q.y + t));
    return (0.13 + 0.11 * 0.18) * b + 0.062 * a + 0.019 * sin(16.0 * q.y + 4.3 * q.x - 6.0 * t + a);
}

// Trace both the view and the reflected ray through the same standing waves.
// Adjacent columns share the crest, with delayed light trailing into the spray.
vec3 wake(vec3 source, vec3 ray, float limit, float t, vec3 under) {
    vec3 radiance = under;
    if (abs(ray.z) < 0.004) { return radiance; }
    for (int i = 0; i < 7; i++) {
        float k = float(i) / 6.0;
        if (ray.z < 0.0) { k = 1.0 - k; }
        float z = 5.6 - k * 6.21;
        float along = (z - source.z) / ray.z;
        if (along <= 0.0 || along >= limit) { continue; }
        vec3 pos = source + ray * along;
        if (pos.y < -0.27 || pos.y > 4.7) { continue; }
        float x = pos.x + 0.39 * sin(z * 0.82 + t);
        float front = 1.41 * x - 2.0 * t + 0.94 * sin(x - t + z * 0.82) + 0.46 * z;
        float wind = 0.77 * sin(front) + 0.41 * cos(3.07 * x + 1.86 * z - t);
        float h = pos.y - wave(pos.xz, t);
        float rise = 0.61 + 1.91 * crest(0.5 + 0.5 * sin(front)) + 0.42 * wind;
        float swell = h / max(0.18, rise);
        float u = x - 0.31 * swell * wind + 0.12 * sin(3.0 * h - front + 0.7 * z);
        float line = u * (5.7 + k * 3.4) + 0.127 * cos(3.43 * x - 1.76 * h + t);
        float beam = bell(9.8 * cell(line));
        float localHeight = swell + 0.124 * sin(2.83 * line + t) + 0.13 * cos(0.91 * line - front);
        float rim = bell(21.0 * (localHeight - 0.9));
        float flame = crest(cos(1.43 * line - front + 5.0 * swell - 3.0 * t));
        float veil = smoothstep(-0.05, 0.24, h) * (1.0 - smoothstep(0.59, 1.32, localHeight));
        float span = bell(0.24 * x) * (0.26 + 0.54 * k) * smoothstep(0.0, 0.56, along);
        float shimmer = (0.31 + 0.69 * flame) * (0.13 + beam) * veil;
        vec3 light = pigment(0.39 - 0.32 * k + 0.08 * wind);
        vec3 sparks = pigment(0.048 + 0.06 * wind) + vec3(0.49, 0.38, 0.32);
        float foam = bell(12.7 * (h - 0.093)) * (0.16 + 0.84 * beam);
        radiance *= 1.0 - span * 0.36 * veil;
        radiance += span * (light * (0.081 * veil + 1.87 * shimmer + 0.46 * rim) + sparks * (1.51 * shimmer * rim + 0.91 * foam));
    }
    return radiance;
}

vec3 glint(vec3 d, float t) {
    float r = abs(d.y + 0.094 * sin(7.0 * d.x - 3.0 * d.z + t));
    float f = cascade(vec3(4.0, 1.31, 3.7) * d, t);
    float bars = crest(sin(37.0 * d.x + 15.0 * d.z + 2.97 * f + t));
    float tide = cos(7.0 * d.x - 8.0 * d.z + t);
    return (pigment(0.155 + 0.127 * f) * (0.21 + 1.48 * bars) + pigment(0.031) * (0.49 + 0.42 * tide)) * bell((3.1 + 1.38 * tide) * r);
}

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 ro = vec3(0.198 * sin(t), 1.17 + 0.16 * cos(2.0 * t), -3.8);
    vec3 rd = normalize(vec3(p.x + 0.18 + 0.05 * cos(2.0 * t), p.y - 0.227, 1.61));
    if (rigChanged()) {
        ro = rigOrigin(ro, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 3.8);
        rd = rigDirection(normalize(vec3(rd.xy * rigFov(), rd.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
    }
    vec3 col = vec3(0.0);
    if (rd.y > -0.13) { col = 0.39 * drift(rd, t, 0.268) + glint(rd, t); }
    float limit = 200.0;
    vec3 contact = ro;
    vec3 bounceRay = rd;
    if (rd.y < -0.005) {
        limit = -ro.y / rd.y;
        float a = limit;
        for (int i = 0; i < 5; i++) {
            vec2 q = ro.xz + a * rd.xz;
            a = mix(a, (wave(q, t) - ro.y) / rd.y, 0.32);
        }
        vec2 q = ro.xz + a * rd.xz;
        float eps = 0.006 + 0.002 * a;
        vec2 e = vec2(eps, 0.0);
        vec3 n = normalize(vec3(wave(q - e, t) - wave(q + e, t), 2.0 * eps, wave(q - e.yx, t) - wave(q + e.yx, t)));
        contact = ro + a * rd;
        bounceRay = reflect(rd, normalize(mix(vec3(0.0, 1.0, 0.0), n, 0.23)));
        vec3 refl = reflect(rd, n);
        vec3 deep = glint(refl, t) + 0.36 * drift(refl, t, 0.156);
        deep += pigment(0.488) * crest(cos(17.4 * q.x + 4.31 * q.y + 5.83 * n.z - t)) * (0.31 + 0.16);
        col = mix(col, deep, smoothstep(0.0, 0.13, -rd.y));
        limit = a;
    }
    if (limit < 13.0 && bounceRay.y > 0.0) {
        float fresnel = 0.51 + 0.42 * crest(1.0 + rd.y);
        float fade = 1.0 - smoothstep(8.0, 13.0, limit);
        col = mix(col, wake(contact, bounceRay, 24.0, t, col), fresnel * fade);
    }
    col = wake(ro, rd, limit, t, col);
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
