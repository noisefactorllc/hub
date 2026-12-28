#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float fan;
uniform float sunrise;
uniform float luster;
uniform float chop;
uniform float salinity;
uniform float motes;
uniform float focus;
uniform sampler2D worldTex;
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

float seleniteView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float phase = 6.28318530718*fract(time);
    return vec3(2.32*(travel-0.5)+0.62*sin(phase*2.0),0.54+0.88*altitude+0.32*sq(sin(phase)),4.22*(approach-0.5));

}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0);
    // Move through the clear water between the fan roots. Preserve the
    // original tracking path and ease toward the banks on longer moves.
    float xLimit = mix(0.53,1.46,step(0.0,eye.x));
    float zLimit = mix(0.99,0.39,step(0.0,eye.z));
    float lateral = max(0.0,abs(eye.x)-1.78);
    float advance = max(0.0,abs(eye.z)-2.11);
    eye.x = sign(eye.x)*(min(1.78,abs(eye.x))+lateral/(1.0+lateral/xLimit));
    eye.z = sign(eye.z)*(min(2.11,abs(eye.z))+advance/(1.0+advance/zLimit));
    eye.y = max(0.41,eye.y);
    return eye;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.036*sin(2.0*phase+0.41));
    vec2 yz = turn(vec2(film.y,0.88),-(0.013+0.062*fan));
    vec2 xz = turn(vec2(film.x,yz.y),-(-0.47*(travel-0.5)+0.107*sin(phase)));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// World-aligned sheets, each with its own wind phase and focus distance.
vec3 forwardScatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        float dist = (z-eye.z)/max(0.05,ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.56+0.04*z;
        vec2 flow = (p-(vec2(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2(z*17.0);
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
        light += vec3(2.7,1.58,0.61)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes*0.33;
}

// Follow windblown salt through the air on either side of the fans.
// The closest approach of the ray determines focus and occlusion.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    float motion = seleniteView();
    vec3 light = vec3(0.0);
    if (motion<1.0) { light = forwardScatter(eye,ray,depth,t); }
    if (motion<=0.0 || motes<=0.0) { return light; }
    vec3 drift = vec3(0.81*sin(t),0.32*cos(2.0*t),0.41*cos(t));
    vec3 pos = eye-drift;
    vec3 cell = floor(pos);
    vec3 forward = step(vec3(0.0),ray);
    vec3 stride = forward*2.0-vec3(1.0);
    vec3 scale = vec3(1.0)/max(abs(ray),vec3(0.0000001));
    vec3 edge = abs(cell+forward-pos)*scale;
    vec3 dust = vec3(0.0);
    float stop = min(depth,15.0);
    for (int j = 0; j<30; j++) {
        vec2 grid = cell.xy+cell.z*vec2(73.0,191.0);
        float seed = hashCell(ivec2(grid));
        vec3 offset = vec3(hashCell(ivec2(grid+vec2(13.0,41.0))),hashCell(ivec2(grid+vec2(52.0,97.0))),seed);
        float phase = 6.28318530718*seed;
        vec3 pulse = vec3(cos(t+phase),sin(2.0*t+phase),sin(t+phase));
        vec3 rel = cell+vec3(0.25)+0.5*offset+0.077*pulse-pos;
        float d = dot(rel,ray);
        if (d>0.14 && d<stop && eye.y+rel.y>0.0) {
            float blur = 0.0021*abs(d-6.0*focus-1.2);
            float radius = 0.0031+0.003*seed+blur+0.00061*d;
            vec3 local = (rel-ray*d)/radius;
            float r = dot(local,local);
            if (r<54.0) {
                float glint = sq(sq(0.5+0.5*sin(3.0*t+phase*7.0)));
                float weight = smoothstep(0.14,1.1,d)*smoothstep(0.0,0.44,stop-d);
                weight *= smoothstep(0.0,0.13,eye.y+rel.y)*(1.0-smoothstep(10.1,15.0,d));
                vec3 hue = mix(vec3(2.7,1.58,0.61),vec3(1.23,1.46,2.6),offset.y);
                dust += hue*(exp(-r)+0.048*exp(-0.18*r))*glint*weight/(1.0+blur*82.0);
            }
        }
        float nearD = min(edge.x,min(edge.y,edge.z));
        if (nearD>stop) { break; }
        vec3 passAxis = step(edge,vec3(nearD));
        cell += stride*passAxis;
        edge += scale*passAxis;
    }
    return mix(light,dust*motes*0.33,motion);
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    vec3 halo = vec3(0.0);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    for (int i = 0; i < 8; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.14*float(i*i))*resolution.y/720.0;
        vec3 spill = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),hi),0).rgb;
        halo += max(spill-vec3(0.54),vec3(0.0));
    }
    radiance += halo*0.017;
    float grain = (hashCell(ivec2(vec2(pixel)))-0.5)*0.007;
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
