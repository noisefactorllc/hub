#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float swell;
uniform float sunlight;
uniform float mist;
uniform float motes;
uniform float focus;
uniform sampler2D worldTex;
uniform sampler2D glowTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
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

float hashCell(ivec2 p) {
    uint h = (uint(p.x) * 1597334677u) ^ (uint(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float x) { return x * x; }
vec2 turn(vec2 p, float a) { return p * cos(a) + vec2(-p.y, p.x) * sin(a); }

vec3 camera() {
    float t = 6.28318530718 * fract(time);
    float bob = 0.09 * swell * sin(2.0 * t + 0.5);
    return vec3(1.05 * (travel - 0.5), 1.56 + 0.36 * (altitude - 0.5) + bob, 2.2 * (approach - 0.5));
}

vec3 viewRay(vec2 uv) {
    float t = 6.28318530718 * fract(time);
    vec2 film = (uv - vec2(0.5)) * resolution / min(resolution.y, resolution.x * 1.24);
    film = turn(film, 0.018 * swell * cos(t + 0.3));
    vec2 yz = turn(vec2(film.y, 0.827), -(0.084 - 0.03 * (altitude - 0.5)));
    vec2 xz = turn(vec2(film.x, yz.y), -0.09 * (travel - 0.5));
    return normalize(vec3(xz.x, yz.x, xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = camera();
    if (rigChanged()) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!rigChanged()) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}

vec3 expose(vec3 c) {
    vec3 light = max(c, vec3(0.0));
    float peak = max(light.r, max(light.g, light.b));
    float y = dot(light, vec3(0.24, 0.68, 0.08));
    float hot = smoothstep(1.4, 6.4, y);
    vec3 x = mix(light, vec3(y), 0.22 * hot);
    vec3 film = x * (x + vec3(0.036)) / (x * (x + vec3(0.24)) + vec3(0.32));
    vec3 colorGain = light * ((peak + 0.056) / (peak * (peak + 0.27) + 0.28));
    return sqrt(mix(film, colorGain, 0.24 - 0.17 * hot));
}

// One standing sheet of droplets, z along the cave, fk its number, x across.
vec3 spraySheet(vec2 p, float x, float z, float fk, float dist, float depth, float t) {
    float span = 0.62 + 0.04 * abs(z);
    vec2 flow = (p - vec2(0.45 * sin(t + z * 0.7), 0.28 * cos(2.0 * t + z))) / span + vec2(z * 11.0, 3.7 * fk);
    vec2 cell = floor(flow);
    float id = hashCell(ivec2(cell));
    vec2 shift = vec2(id, hashCell(ivec2(cell + vec2(7.0, 23.0))));
    vec2 delta = fract(flow) - vec2(0.5) - (shift - vec2(0.5)) * 0.64;
    delta += vec2(sin(t * 2.0 + id * 39.0), cos(t + id * 61.0)) * 0.075;
    float blur = 0.0023 * abs(dist - (2.0 + 13.0 * focus));
    float rad = (0.0022 + 0.0034 * id + 0.65 * blur + dist * 0.00085) / span;
    float r = dot(delta, delta) / sq(rad);
    float glint = sq(0.45 + 0.55 * sin(2.0 * t + id * 57.0));
    float fade = smoothstep(0.45, 1.8, dist) * smoothstep(0.0, 0.55, depth - dist);
    float archLit = (1.0 - smoothstep(0.4, 3.4, abs(x - 0.5))) * smoothstep(0.0, 14.0, z);
    float sunScale = 0.45 + 0.85 * sunlight;
    vec3 col = mix(vec3(0.38, 0.84, 0.80), vec3(2.85, 2.00, 0.92) * sunScale, archLit);
    return col * (exp(-r) + 0.10 * exp(-0.18 * r)) * fade * glint / (1.0 + blur * 52.0);
}

// Sunlit coastal sea-spray droplets drifting smoothly along the cavern air current.
vec3 sprayMotes(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    float sense = 1.0;
    float start = 0.0;
    float weight = 1.0;
    if (rigChanged()) {
        // The sheets stay in the cave, on both sides of a turned eye.
        float at = clamp(eye.z, -9.0, 21.0) - 2.2;
        start = ceil((at + 0.45) / 3.1);
        if (ray.z < 0.0) { sense = -1.0; start = floor((at - 0.45) / 3.1); }
        weight = smoothstep(0.1, 0.3, abs(ray.z));
    }
    if (weight > 0.0) {
        for (int k = 0; k < 6; k++) {
            float fk = start + sense * float(k);
            float z = fk * 3.1 + 2.2;
            float dist = sense * (z - eye.z) / max(0.08, abs(ray.z));
            if (dist <= 0.45 || dist >= depth) { continue; }
            vec2 p = eye.xy + ray.xy * dist;
            if (abs(p.x) > 4.2 || p.y < -0.1 || p.y > 5.2 || z < -9.0 || z > 21.0) { continue; }
            light += spraySheet(p, p.x, z, fk, dist, depth, t) * weight;
        }
    }
    if (weight < 1.0) {
        // Straight across the cave a second set runs along it.
        for (int k = 0; k < 4; k++) {
            float x = float(k) * 2.1 - 3.15;
            float dist = (x - eye.x) * (2.0 * step(0.0, ray.x) - 1.0) / max(0.08, abs(ray.x));
            if (dist <= 0.45 || dist >= depth) { continue; }
            vec2 p = eye.zy + ray.zy * dist;
            if (p.x < -9.0 || p.x > 21.0 || p.y < -0.1 || p.y > 5.2) { continue; }
            light += spraySheet(p, x, 4.0 + x, float(k) + 40.0, dist, depth, t) * (1.0 - weight);
        }
    }
    return light * motes * 0.79;
}

vec3 sampleGlow(vec2 uv) {
    vec2 dims = vec2(textureSize(glowTex, 0));
    vec2 xy = clamp(uv * dims - vec2(0.5), vec2(0.0), dims - vec2(1.001));
    ivec2 i = ivec2(floor(xy));
    vec2 f = fract(xy);
    vec3 c00 = texelFetch(glowTex, i, 0).rgb;
    vec3 c10 = texelFetch(glowTex, i + ivec2(1, 0), 0).rgb;
    vec3 c01 = texelFetch(glowTex, i + ivec2(0, 1), 0).rgb;
    vec3 c11 = texelFetch(glowTex, i + ivec2(1, 1), 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

vec4 draw(vec2 uv) {
    ivec2 dims = ivec2(textureSize(worldTex, 0));
    ivec2 pixel = clamp(ivec2(uv * vec2(dims)), ivec2(0), dims - ivec2(1));
    vec2 q = clamp(uv*vec2(dims)-vec2(0.5),vec2(0.0),vec2(dims)-vec2(1.001));
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    vec4 lo = mix(texelFetch(worldTex,i,0),texelFetch(worldTex,i+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(worldTex,i+ivec2(0,1),0),texelFetch(worldTex,i+ivec2(1),0),f.x);
    vec4 scene = mix(lo,hi,f.y);
    scene.a = texelFetch(worldTex,pixel,0).a;
    float t = 6.28318530718 * fract(time);
    vec3 radiance = scene.rgb + sampleGlow(uv) * 0.20;
    radiance += sprayMotes(station(), gaze(uv), scene.a, t);
    radiance *= 1.02;
    float grain = (hashCell(ivec2(vec2(pixel))) - 0.5) * 0.0065;
    return vec4(clamp(expose(radiance) + vec3(grain), vec3(0.0), vec3(1.0)), 1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(v_texCoord)); }
