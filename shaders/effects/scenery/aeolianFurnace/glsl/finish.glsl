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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float pitch;
uniform float heat;
uniform sampler2D worldTex;
uniform sampler2D landTex;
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

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

vec3 expose(vec3 c) {
    vec3 light = max(c,vec3(0.0));
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,vec3(0.24,0.68,0.08));
    float hot = smoothstep(1.2,6.0,y);
    vec3 x = mix(light,vec3(y),0.26*hot);
    vec3 film = x*(x+vec3(0.046))/(x*(x+vec3(0.25))+vec3(0.32));
    vec3 colorGain = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}


vec4 landSample(vec2 p) {
    // Invert the ground grid analytically, including the curved far span.
    float z = max(0.0, p.y - 16.0);
    float u = p.x / (1.0 + 0.063 * max(0.0, p.y - 9.0));
    float v = min(16.0, p.y) + 2.0 * z / (1.0 + sqrt(1.0 + 1.28 * z));
    float behind = max(0.0,-p.y-3.0);
    float lateral = max(0.0,abs(u)-13.0);
    if (behind>0.0) { v = -3.0-2.0*behind/(1.0+sqrt(1.0+4.16*behind)); }
    if (lateral>0.0) { u = sign(u)*(13.0+2.0*lateral/(1.0+sqrt(1.0+3.84*lateral))); }
    vec2 pixel = vec2(u, v) / 0.076 + vec2(319.5, 61.5);
    vec2 clamped = clamp(pixel, vec2(0.0,-128.0), vec2(638.999, 510.999));
    ivec2 i = ivec2(floor(clamped))+ivec2(0,128);
    vec2 f = fract(clamped);
    vec4 s00 = texelFetch(landTex, i, 0);
    vec4 s10 = texelFetch(landTex, i + ivec2(1, 0), 0);
    vec4 s01 = texelFetch(landTex, i + ivec2(0, 1), 0);
    vec4 s11 = texelFetch(landTex, i + ivec2(1, 1), 0);
    vec4 texVal = mix(mix(s00, s10, f.x), mix(s01, s11, f.x), f.y);

    return texVal;
}

float floorAt(vec2 p) {
    return landSample(p).r;
}

vec3 camera() {
    float phase = 6.28318530718*fract(time);
    return vec3(2.31*(travel-0.5),1.59+0.49*altitude+0.39*sq(sin(phase)),2.88*(approach-0.5));

}

vec3 lensVector(vec3 lens) {
    vec2 film = lens.xy;
    float phase = 6.28318530718*fract(time);
    film = turn(film,-0.069*cos(phase));
    vec2 yz = turn(vec2(film.y,lens.z),-(0.089+0.021*sin(phase*2.0)));
    vec2 xz = turn(vec2(film.x,yz.y),-(-0.085*cos(phase+0.6)));
    return vec3(xz.x,yz.x,xz.y);
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) {
        vec3 dir = lensVector(vec3(film*rigFov(),0.81));
        return normalize(rigDirection(dir,lensVector(vec3(1.0,0.0,0.0)),lensVector(vec3(0.0,1.0,0.0)),lensVector(vec3(0.0,0.0,1.0))));
    }
    return normalize(lensVector(vec3(film,0.81)));
}


// World-aligned sheets, each with its own wind phase and focus distance.
vec3 emberSheet(vec3 eye, vec3 ray, float depth, float t, vec3 axis) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        float along = dot(ray,axis);
        float base = dot(eye,axis);
        if (along<0.0) { z = -z; }
        float dist = (z-base)/along;
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float height = p.y;
        if (axis.x>0.5) { p.x = eye.z+ray.z*dist; }
        if (axis.y>0.5) { p.y = eye.z+ray.z*dist; }
        float span = 0.56+0.04*abs(z);
        vec2 flow = (p-(vec2(0.78*sin(t+z),0.67*sin(z+t*2.0))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.0024*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += (1.0-smoothstep(0.75,3.9,height))*vec3(4.0,0.83137,0.06275)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes*0.42;
}

vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    // Use the authored ember field in the forward cone. Cross-fade
    // orthogonal sheets at grazing angles so individual flecks stay round.
    vec3 lobe = smoothstep(vec3(0.19),vec3(0.52),abs(ray));
    lobe.x *= 1.0-lobe.z;
    lobe.y *= 1.0-lobe.z;
    vec3 embers = vec3(0.0);
    if (lobe.z>0.0) { embers += lobe.z*emberSheet(eye,ray,depth,t,vec3(0.0,0.0,1.0)); }
    if (lobe.x>0.0) { embers += lobe.x*emberSheet(eye,ray,depth,t,vec3(1.0,0.0,0.0)); }
    if (lobe.y>0.0) { embers += lobe.y*emberSheet(eye,ray,depth,t,vec3(0.0,1.0,0.0)); }
    return embers/(lobe.x+lobe.y+lobe.z);
}

vec4 draw(vec2 uv) {
    // Reconstruct HDR radiance before bloom. Keep focus and particles at display resolution.
    ivec2 size = ivec2(textureSize(worldTex,0));
    vec2 exact = uv*vec2(size)-vec2(0.5);
    ivec2 pixel = min(ivec2(uv*vec2(size)),size-ivec2(1));
    ivec2 lo = max(ivec2(floor(exact)),ivec2(0));
    ivec2 hi = min(ivec2(floor(exact))+ivec2(1),size-ivec2(1));
    vec2 f = fract(exact);
    vec4 a0 = texelFetch(worldTex,lo,0);
    vec4 a1 = texelFetch(worldTex,ivec2(hi.x,lo.y),0);
    vec4 b0 = texelFetch(worldTex,ivec2(lo.x,hi.y),0);
    vec4 b1 = texelFetch(worldTex,hi,0);
    vec4 sampleColor = mix(mix(a0,a1,f.x),mix(b0,b1,f.x),f.y);
    vec3 eye = camera();
    if (rigChanged()) {
        eye = rigOrigin(eye,lensVector(vec3(1.0,0.0,0.0)),lensVector(vec3(0.0,1.0,0.0)),lensVector(vec3(0.0,0.0,1.0)),4.2);
        if (eye.y<floorAt(eye.xz)) { return vec4(0.012,0.003,0.002,1.0); }
    }
    vec3 radiance = sampleColor.rgb+scatter(eye,viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    vec3 halo = vec3(0.0);

    for (int i = 0; i < 8; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.14*float(i*i))*float(size.y)/720.0;
        vec3 spill = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),size-ivec2(1)),0).rgb;
        halo += max(spill-vec3(0.54),vec3(0.0));
    }
    radiance += halo*0.051;
    float grain = (hashCell(ivec2(floor(uv*resolution)))-0.5)*0.007;
    return vec4(clamp(expose(radiance)+vec3(grain),vec3(0.0),vec3(1.0)),1.0);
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
