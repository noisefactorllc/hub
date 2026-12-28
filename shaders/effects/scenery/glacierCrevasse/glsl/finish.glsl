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
uniform float subsurface;
uniform float glaze;
uniform float spindrift;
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
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
vec2 turn(vec2 p, float a) { return p * cos(a) + vec2(-p.y, p.x) * sin(a); }

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
float caveCenterX(float pz) {
    float a = pz * (TAU / PERIOD_Z);
    return 1.19*sin(2.0*a-0.73)+0.671*cos(a+0.13)-2.91*exp(5.4*(cos(a-3.36)-1.0))+0.81*exp(9.4*(cos(a-4.61)-1.0));
}
vec3 camera(float t) {
    float bob = 0.033*sin(2.0*t+0.3);
    float z = 1.71+24.0*fract(time)+1.85*(approach-0.5);
    float x = caveCenterX(z)+0.83*(travel-0.5);
    return vec3(x,0.748+0.57*(altitude-0.5)+bob,z+24.0);
}

vec3 viewRay(vec2 uv, float t) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    float z = 1.71+24.0*fract(time)+1.85*(approach-0.5);
    float lift = 0.25+0.073*(altitude-0.5)+0.017*cos(2.0*t);
    float yaw = (caveCenterX(z+7.61)-caveCenterX(z))/7.61-0.087*(travel-0.5);
    vec2 yz = turn(vec2(film.y,0.791),-lift);
    vec2 xz = turn(vec2(film.x,yz.y),-yaw);
    return normalize(vec3(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station(float t) {
    vec3 eye = camera(t);
    if (rigChanged()) {
        mat3 axes = level(viewRay(vec2(0.5),t));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],1.75);
    }
    return eye;
}
vec3 gaze(vec2 uv, float t) {
    if (!rigChanged()) { return viewRay(uv,t); }
    mat3 axes = level(viewRay(vec2(0.5),t));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5),t),axes[0],axes[1],axes[2]);
}


vec3 expose(vec3 c) {
    vec3 light = max(c, vec3(0.0));
    float peak = max(light.r, max(light.g, light.b));
    float y = dot(light, vec3(0.24, 0.68, 0.08));
    float hot = smoothstep(1.35, 6.2, y);
    vec3 x = mix(light, vec3(y), 0.20 * hot);
    vec3 film = x * (x + vec3(0.036)) / (x * (x + vec3(0.25)) + vec3(0.32));
    vec3 colorGain = light * ((peak + 0.056) / (peak * (peak + 0.28) + 0.28));
    return sqrt(mix(film, colorGain, 0.24 - 0.17 * hot));
}

vec3 iceCrystals(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    if (abs(ray.z) < 0.00001) { return light; }
    float sAmp = 0.45 + 0.85 * spindrift;
    for (int k = 0; k < 6; k++) {
        float line = floor(eye.z/3.0)+sign(ray.z)*float(k);
        float fk = line-8.0*floor(line/8.0);
        float z = fk*3.0+1.87;
        float dist = (line*3.0+1.87-eye.z)/ray.z;
        if (dist <= 0.40 || dist >= depth) { continue; }
        vec2 p = eye.xy + ray.xy * dist;
        if (abs(p.x) > 4.6 || p.y < 0.05 || p.y > 6.2) { continue; }
        float span = 0.54 + 0.03 * z;
        vec2 flow = (p - vec2(0.55 * sin(t + z * 0.6), -0.45 * cos(t + z * 0.4))) / span + vec2(z * 11.0, fk * 5.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id, hashCell(ivec2(cell + vec2(7.0, 29.0))));
        vec2 delta = fract(flow) - vec2(0.5) - (shift - vec2(0.5)) * 0.53;
        delta += vec2(sin(t * 2.0 + id * 39.0), cos(t + id * 61.0)) * 0.08;
        float blur = 0.0044 * abs(dist - (1.8 + 12.0 * focus));
        float rad = (0.0020 + 0.0032 * id + 0.68 * blur + dist * 0.00080) / span;
        float r = dot(delta, delta) / sq(rad);
        float cellFade = 1.0-smoothstep(0.092,0.148,length(delta));
        float glint = sq(0.45 + 0.55 * sin(2.0 * t + id * 57.0));
        float fade = smoothstep(0.40, 1.6, dist) * smoothstep(0.0, 0.50, depth - dist)*(1.0-smoothstep(13.0,16.7,dist));
        fade *= smoothstep(0.05,0.31,p.y)*(1.0-smoothstep(5.7,6.2,p.y))*(1.0-smoothstep(4.15,4.6,abs(p.x)));
        vec3 col = mix(vec3(0.55, 0.88, 1.05), vec3(1.45, 1.75, 2.05), id) * sAmp;
        light += col * (exp(-r) + 0.09 * exp(-0.18 * r)) * cellFade * fade * glint / (1.0 + blur * 50.0);
    }
    return light * motes * 1.10;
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
    vec4 scene = texelFetch(worldTex, pixel, 0);
    float t = 6.28318530718 * fract(time);
    vec3 radiance = scene.rgb + sampleGlow(uv) * 0.22;
    radiance += iceCrystals(station(t), gaze(uv, t), scene.a, t);
    float grain = (hashCell(ivec2(vec2(pixel))) - 0.5) * 0.006;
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
