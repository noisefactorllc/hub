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
uniform float wind;
uniform float lamps;
uniform float wetness;
uniform float twilight;
uniform float focus;
uniform float motes;
uniform sampler2D worldTex;
uniform sampler2D auraTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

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

vec3 authoredEye() {
    float t = 6.28318531*fract(time);
    return vec3(0.16*(travel-0.5)+0.071*sin(2.0*t),1.46+0.33*(altitude-0.5)+0.038*sin(3.0*t),0.681*(approach-0.5)-0.521);
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),3.2);
}
vec3 viewRay(vec2 uv) {
    float t = 6.28318531*fract(time);
    vec2 plane = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.29);
    float focal = 0.892;
    if (rigChanged()) { focal /= rigFov(); }
    plane = turn(plane,0.016*cos(2.0*t));
    vec2 yz = turn(vec2(plane.y,focal),0.032-0.034*(altitude-0.5));
    vec2 xz = turn(vec2(plane.x,yz.y),-0.047+0.061*(travel-0.5)-0.043*sin(t));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// World-aligned sheets, each with its own wind phase and focus distance.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        float dist = (z-eye.z)/rigDivide(ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.56+0.04*z;
        vec2 flow = (p-(vec2(0.69*sin(t+z),0.39*cos(2.0*t-z))))/span+vec2(z*17.0);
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
        light += vec3(0.61,0.293,0.161)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes;
}

vec3 glare(vec2 uv) {
    vec2 p = uv*vec2(textureSize(auraTex,0))-vec2(0.5);
    ivec2 hi = ivec2(textureSize(auraTex,0))-ivec2(1);
    ivec2 i = max(ivec2(floor(p)),ivec2(0));
    ivec2 j = min(ivec2(floor(p))+ivec2(1),hi);
    vec2 u = fract(p);
    return mix(mix(texelFetch(auraTex,i,0),texelFetch(auraTex,ivec2(j.x,i.y),0),u.x),
               mix(texelFetch(auraTex,ivec2(i.x,j.y),0),texelFetch(auraTex,j,0),u.x),u.y).rgb;
}
vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    float grain = (hashCell(ivec2(vec2(pixel)))-0.5)*0.007;
    return vec4(clamp(expose(radiance*vec3(1.097,1.039,1.082)+glare(uv)*vec3(0.279,0.207,0.157))+vec3(grain),vec3(0.0),vec3(1.0)),1.0);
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
