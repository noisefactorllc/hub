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

// A continuous, perforated skin thickens around the advancing wave.
// Return the material coordinates with the distance for the thin-film layers.
vec4 shellField(vec3 pos, float t) {
    float arrival = 2.0 * t - 1.63 * pos.y + 1.27 * pos.x;
    float bend = 0.22 * sin(arrival) + 0.17 * cos(1.73 * pos.x - t);
    vec3 q = vec3(pos.x + 0.18 * sin(2.13 * pos.y + t), pos.y, pos.z - bend);
    vec3 u = q * vec3(3.63, 4.29, 3.27);
    u.y += 0.53 * cos(2.3 * q.x - t + q.z);
    float lace = dot(sin(u), cos(u.zxy));
    float aperture = 0.22 + 0.127 * cos(2.7 * q.x + 2.3 * q.y - t);
    float hull = abs(q.z + 0.24 * cos(1.84 * q.x + t)) - 0.82;
    float throat = 0.21 - length(vec2(q.x, 0.81 * q.y));
    float wall = max(0.53 * hull, 0.63 * throat);
    return vec4(max(0.095 * (abs(lace) - aperture), wall), u);
}

void main() {
    vec2 p = (2.0 * gl_FragCoord.xy - resolution) / (resolution.y * zoom);
    float t = TAU * fract(time + phase);
    vec3 eye = vec3(0.0, 0.0, -3.31);
    vec3 ray = normalize(vec3(p, 2.06));
    if (rigChanged()) {
        eye = rigOrigin(eye, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0), 3.31);
        ray = rigDirection(normalize(vec3(ray.xy * rigFov(), ray.z)), vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0));
    }
    vec3 hub = vec3(0.14 * sin(3.0 * t), 0.11 * sin(2.0 * t + 0.4), 0.24 * cos(t));
    float surround = smoothstep(0.37, 1.81, length(cross(eye - hub, ray)));
    vec3 col = drift(ray, t, 0.376) * (0.29 + 0.37 * surround);
    for (int j = 0; j < 14; j++) {
        float z = float(j) * 0.389 + 4.962;
        vec3 pos = eye + z * ray;
        pos.x += 0.49 * sin(t + z * 0.346);
        float a = 3.7 * pos.x + 0.45 * sin(2.31 * pos.y + t);
        float radial = 2.91 + sin(pos.x * 2.341 + t) * sin(7.84 * pos.y + z);
        float f = radial - 3.67 - 0.937 * cos(5.0 * a + t + z) - 0.476 * cos(8.0 * a + z);
        float filaments = 8.0 * a + 3.0 * f - t;
        float contrast = 1.0 - smoothstep(0.71, 2.81, fwidth(filaments));
        float wisp = mix(0.15625, crest(cos(filaments)), contrast);
        col += pigment(0.376 + 0.213 + 0.131 * sin(z)) * (0.031 + 0.17 * wisp) * (0.13 + 0.87 * surround) * bell(4.2 * f);
    }
    float swing = -0.46 + 0.36 * sin(t - 1.37);
    float beat = cos(2.0 * t + 0.83 * sin(t));
    vec3 o = turn(eye - hub, swing, 0.33 * sin(2.0 * t));
    vec3 d = turn(ray, swing, 0.33 * sin(2.0 * t));
    float roll = 0.25 * sin(t - 0.19);
    o = vec3(rot(o.xy, roll), o.z);
    d = vec3(rot(d.xy, roll), d.z);
    float pixel = max(0.00069, 1.73 / (resolution.y * zoom));
    if (rigChanged()) { pixel *= rigFov(); }
    float middle = -dot(o, d);
    float along = max(0.001, middle - 2.54);
    float halo = 0.0;
    vec4 hit = vec4(1.0);
    for (int i = 0; i < 58; i++) {
        hit = shellField(o + along * d, t);
        if (along > middle + 2.54 || hit.x < pixel * 0.63) { break; }
        float stepZ = 0.87 * hit.x;
        halo += stepZ * bell(49.2 * hit.x);
        along += stepZ;
    }
    col += pigment(0.58) * (0.43 + glow) * halo;
    if (along < middle + 2.54 && hit.x < 1.48 * pixel) {
        vec3 pos = o + along * d;
        vec2 e = vec2(1.0, -1.0) * max(pixel, 0.0017);
        vec3 grad = e.xyy * shellField(pos + e.xyy, t).x + e.yyx * shellField(pos + e.yyx, t).x
            + e.yxy * shellField(pos + e.yxy, t).x + e.xxx * shellField(pos + e.xxx, t).x;
        vec3 n = grad / max(0.000001, length(grad));
        vec3 q = hit.yzw;
        vec3 lamp = normalize(vec3(0.56 + 0.36 * beat, 0.68, -0.73));
        float exposure = smoothstep(0.0, 0.121, shellField(pos + n * 0.053 + 0.24 * lamp, t).x);
        float ao = smoothstep(0.0, 0.081, shellField(pos + n * 0.139, t).x);
        float facing = clamp(dot(n, -d), 0.0, 1.0);
        vec3 mirror = reflect(d, n);
        float strip = bell(12.3 * (mirror.y + 0.51 * mirror.x + 0.31 * sin(t + 2.46 * mirror.z)));
        float spark = crest(dot(mirror, lamp));
        float ink = 0.51 * sin(q.z - 1.79 * q.x) + 0.38 * sin(1.61 * q.y + q.z);
        float lamina = 6.71 * q.y + 2.19 * q.x + 0.94 * ink;
        float groove = bell(10.8 * cell(lamina)) * smoothstep(0.18, 0.72, facing);
        float interference = 0.19 * cos(7.39 * facing + 1.38 * ink + 1.67 * q.z - t);
        vec3 nacre = pigment(0.392 + interference + 0.069 * ink);
        vec3 thinFilm = pigment(0.653 + 0.26 * facing - 0.14 * ink);
        float diffuse = max(0.0, dot(n, lamp)) * exposure;
        vec3 coat = nacre * (0.113 + 0.68 * diffuse + 0.37 * groove);
        coat += thinFilm * (0.17 + 0.64 * (1.0 - facing) + 0.79 * strip);
        coat += vec3(0.77, 0.88, 1.0) * (0.72 * strip * strip + 1.88 * spark * spark) * (0.27 + 0.73 * exposure);
        coat *= (0.38 + 0.62 * ao) * (1.0 - 0.44 * smoothstep(-0.52, 0.72, pos.z));
        col = mix(col, coat + 0.083 * col, 1.0 - smoothstep(0.57, 1.48, hit.x / pixel));
    }
    fragColor = vec4(clamp(col, vec3(0.0), vec3(128.0)), 1.0);
}
