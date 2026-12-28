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
uniform float rain;
uniform float lanterns;
uniform float humidity;
uniform float motes;
uniform float focus;
uniform sampler2D worldTex;
uniform sampler2D glowTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x) * 1597334677u) ^ (uint(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
vec2 turn(vec2 p, float a) { return p * cos(a) + vec2(-p.y, p.x) * sin(a); }

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

float rigDivide(float d) {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

vec3 authoredEye(float t) {
    float stepBob = 0.028 * sin(4.0 * t);
    return vec3(0.48 * (travel - 0.5), 1.56 + 0.38 * (altitude - 0.5) + stepBob, 1.6 * (approach - 0.5) - 0.231 + 9.6 * fract(time));
}
vec3 aisleOffset() {
    return rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.8);
}

float vistaMotion() {
    if (!rigChanged()) { return 0.0; }
    float pan = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.89*length(aisleOffset())+2.1*max(pan,roll)+abs(rigFov()-1.0));
}

// The walk follows the paved aisle between the planter walls. Ease
// into the gallery overhead and keep the eye inside the glass vault.
vec3 camera(float t) {
    vec3 eye = authoredEye(t);
    if (!rigChanged()) { return eye; }
    vec3 drift = aisleOffset();
    float x = drift.x/sqrt(1.0+drift.x*drift.x/0.9025);
    float down = min(0.0,drift.y);
    float up = max(0.0,drift.y);
    float span = max(0.0,abs(drift.z)-9.6);
    float z = sign(drift.z)*(min(abs(drift.z),9.6)+span/(1.0+span/4.4));
    float lift = up/sqrt(1.0+up*up/33.64)+down/(1.0-down/(eye.y-0.32));
    return eye+vec3(x,lift,z);
}

vec3 viewRay(vec2 uv, float t) {
    vec2 film = (uv - vec2(0.5)) * resolution / min(resolution.y, resolution.x * 1.24);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y, 0.914), -(0.109 - 0.03 * (altitude - 0.5)));
    vec2 xz = turn(vec2(film.x, yz.y), -0.06 * (travel - 0.5));
    if (!rigChanged()) { return normalize(vec3(xz.x, yz.x, xz.y)); }
    return rigDirection(normalize(vec3(xz.x, yz.x, xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 expose(vec3 c) {
    vec3 light = max(c, vec3(0.0));
    float peak = max(light.r, max(light.g, light.b));
    float y = dot(light, vec3(0.24, 0.68, 0.08));
    float hot = smoothstep(1.35, 6.2, y);
    vec3 x = mix(light, vec3(y), 0.22 * hot);
    vec3 film = x * (x + vec3(0.038)) / (x * (x + vec3(0.24)) + vec3(0.32));
    vec3 colorGain = light * ((peak + 0.056) / (peak * (peak + 0.27) + 0.28));
    return sqrt(mix(film, colorGain, 0.24 - 0.17 * hot));
}

// Humid drifting greenhouse pollen & fine mist motes catching warm amber lantern glow.
vec3 authoredMistMotes(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    float lBoost = 0.35 + 0.85 * lanterns;
    for (int k = 0; k < 6; k++) {
        float section = floor(eye.z/3.2)+float(k)*sign(ray.z);
        float fk = section-3.0*floor(section/3.0);
        float z = fk*3.2+1.7;
        float dist = (section*3.2+1.7-eye.z)/rigDivide(ray.z);
        if (dist <= 0.45 || dist >= depth) { continue; }
        vec2 p = eye.xy + ray.xy * dist;
        if (abs(p.x) > 4.8 || p.y < 0.05 || p.y > 4.2) { continue; }
        float span = 0.60 + 0.04 * z;
        vec2 flow = (p - vec2(0.32 * sin(t + z * 0.6), 0.24 * cos(2.0 * t + z * 0.4))) / span + vec2(z * 11.0, fk * 5.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id, hashCell(ivec2(cell + vec2(7.0, 29.0))));
        vec2 delta = fract(flow) - vec2(0.5) - (shift - vec2(0.5)) * 0.53;
        delta += vec2(sin(t * 2.0 + id * 39.0), cos(t + id * 61.0)) * 0.075;
        float blur = min(0.022, 0.0038 * abs(dist - (2.2 + 12.5 * focus)));
        float rad = (0.0020 + 0.0028 * id + 0.44 * blur + dist * 0.00072) / span;
        float r = dot(delta, delta) / sq(rad);
        float glint = sq(0.45 + 0.55 * sin(2.0 * t + id * 57.0));
        float fade = smoothstep(0.45, 1.8, dist) * smoothstep(0.0, 0.55, depth - dist);
        fade *= (1.0-smoothstep(13.0,17.5,dist))*(1.0-smoothstep(0.092,0.148,length(delta)));
        fade *= (1.0-smoothstep(4.35,4.8,abs(p.x)))*smoothstep(0.05,0.21,p.y)*(1.0-smoothstep(3.37,4.2,p.y));
        float warmZone = (1.0 - smoothstep(0.4, 3.0, length(vec2(abs(p.x) - 2.68, p.y - 3.16))));
        vec3 col = mix(vec3(0.32, 0.62, 0.85), vec3(2.85, 1.72, 0.54) * lBoost, warmZone);
        light += col * (exp(-r) + 0.09 * exp(-0.18 * r)) * fade * glint / (1.0 + blur * 50.0);
    }
    return light * motes * 1.10;
}

// Follow the ray through a drifting lattice. Particle centers and their soft
// edges stay inside their cells, so a grazing ray never loses a neighbor.
vec3 airborneMotes(vec3 eye, vec3 ray, float depth, float t) {
    float limit = min(17.5,depth);
    if (limit <= 0.45 || motes <= 0.0) { return vec3(0.0); }
    vec3 light = vec3(0.0);
    float lBoost = 0.35 + 0.85 * lanterns;
    vec3 pitch = vec3(1.16,1.16,1.6);
    vec3 wind = vec3(0.32*sin(t),0.24*cos(2.0*t),0.27*sin(2.0*t+0.43));
    vec3 grid = (eye-wind)/pitch;
    vec3 cell = floor(grid);
    vec3 sense = 2.0*step(vec3(0.0),ray)-vec3(1.0);
    vec3 spacing = pitch/max(abs(ray),vec3(0.0000001));
    vec3 nextT = (vec3(0.5)+sense*(vec3(0.5)-fract(grid)))*spacing;
    for (int k = 0; k < 30; k++) {
        // Wrap the identity over the same walk as the ribs and lamps.
        float ring = cell.z-6.0*floor(cell.z/6.0);
        vec2 key = cell.xy + ring*vec2(41.0,83.0);
        float id = hashCell(ivec2(key));
        vec3 shift = vec3(id,hashCell(ivec2(key+vec2(7.0,29.0))),hashCell(ivec2(key+vec2(13.0,61.0))));
        vec3 flutter = vec3(sin(t*2.0+id*39.0),cos(t+id*61.0),sin(t+id*31.0));
        vec3 rel = (cell-grid+vec3(0.5)+(shift-vec3(0.5))*0.53-flutter*0.075)*pitch;
        float dist = dot(rel,ray);
        vec3 radial = rel-dist*ray;
        float d2 = dot(radial,radial);
        if (dist > 0.45 && dist < limit && d2 < sq(0.148)) {
            vec3 p = eye+rel;
            float blur = min(0.022, 0.0038 * abs(dist - (2.2 + 12.5 * focus)));
            float rad = 0.0020 + 0.0028 * id + 0.44 * blur + dist * 0.00072;
            float r = d2 / sq(rad);
            float glint = sq(0.45 + 0.55 * sin(2.0 * t + id * 57.0));
            float fade = smoothstep(0.45, 1.8, dist) * smoothstep(0.0, 0.55, depth-dist);
            fade *= (1.0-smoothstep(13.0,17.5,dist))*(1.0-smoothstep(0.092,0.148,sqrt(d2)));
            float shell = length(vec2(p.x,max(0.0,p.y-4.1)));
            fade *= (1.0-smoothstep(4.35,4.8,shell))*smoothstep(0.05,0.21,p.y);
            fade *= 1.0-0.53*smoothstep(3.37,5.6,p.y);
            float dz = (fract(p.z/3.2)-0.5)*3.2;
            float warmZone = 1.0-smoothstep(0.4,3.0,length(vec3(abs(p.x)-2.68,p.y-3.16,dz)));
            vec3 col = mix(vec3(0.32, 0.62, 0.85), vec3(2.85, 1.72, 0.54) * lBoost, warmZone);
            light += col * (exp(-r) + 0.09 * exp(-0.18 * r)) * fade * glint / (1.0 + blur * 50.0);
        }
        float crossing = min(nextT.x,min(nextT.y,nextT.z));
        if (crossing >= limit) { break; }
        vec3 advance = step(nextT,vec3(crossing));
        cell += advance*sense;
        nextT += advance*spacing;
    }
    return light * motes * 1.10;
}

vec3 mistMotes(vec3 eye, vec3 ray, float depth, float t) {
    float amount = vistaMotion();
    if (amount <= 0.0) { return authoredMistMotes(eye,ray,depth,t); }
    vec3 c = airborneMotes(eye,ray,depth,t);
    if (amount >= 1.0) { return c; }
    return mix(authoredMistMotes(eye,ray,depth,t),c,amount);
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
    vec3 radiance = scene.rgb + sampleGlow(uv) * 0.28;
    radiance += mistMotes(camera(t), viewRay(uv, t), scene.a, t);
    radiance *= 1.04;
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
