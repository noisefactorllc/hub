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
uniform float shutter;
uniform float lamps;
uniform sampler2D worldTex;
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

bool moved;
float viewShift;
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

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
vec3 camera() {
    float t = 6.28318530718*fract(time);
    return vec3(0.373*(travel-0.5)-0.19,1.564+0.357*(altitude-0.5)+0.019*cos(4.0*t),0.811*(approach-0.5)-0.241);
}
vec3 station() {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.0);
}


vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.29);
    float t = 6.28318530718*fract(time);
    float tall = 1.0-smoothstep(0.61,1.42,resolution.x/resolution.y);
    if (moved) { film *= rigFov(); }
    film = turn(film,0.006*sin(2.0*t));
    vec2 yz = turn(vec2(film.y,0.929-0.052*tall),-0.152-0.021*cos(t+0.69)-0.09*(altitude-0.5));
    vec2 xz = turn(vec2(film.x,yz.y),-0.031-0.021*(travel-0.5)+0.143*tall);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 rainPlanes(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 9; k++) {
        float z = float(k)*1.72+1.193;
        float dz = z-eye.z;
        if (moved) { dz -= 15.48*floor((dz-0.2)/15.48); }
        float dist = dz/max(0.05,ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.286+0.026*z;
        vec2 flow = (p-(vec2(0.072*sin(t+z),-span*fract(time)*21.0)))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        cell.y = fract(cell.y/21.0)*21.0;
        cell.y = floor(cell.y+0.5);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.000154*abs(dist-6.0*focus-1.2);
        float rad = (0.00057+0.00061*id+blur+dist*0.00051)/span;
        delta.x += 0.193*delta.y;
        delta.y *= 0.043;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3(0.223,0.317,0.389)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes;
}
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    if (!moved) { return rainPlanes(eye,ray,depth,t); }
    float low = 1.0-smoothstep(0.80,0.95,abs(ray.y));
    vec3 rest = vec3(0.0);
    if (viewShift<1.0) { rest = rainPlanes(eye,ray,depth,t); }
    if (low==0.0) { return rest*(1.0-viewShift); }
    float sides = smoothstep(-0.21,0.21,abs(ray.x)-abs(ray.z));
    vec3 sum = vec3(0.0);
    if (sides<1.0) {
        vec3 frame = vec3(eye.xy,eye.z*sign(ray.z));
        sum = (1.0-sides)*rainPlanes(frame,vec3(ray.xy,abs(ray.z)),depth,t);
    }
    if (sides>0.0) {
        vec3 frame = vec3(eye.zy,eye.x*sign(ray.x));
        sum += sides*rainPlanes(frame,vec3(ray.zy,abs(ray.x)),depth,t);
    }
    return mix(rest,sum*low,viewShift);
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

vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = leaving();
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+scatter(station(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    float contact = 0.0;
    vec3 halo = vec3(0.0);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    for (int i = 0; i < 8; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.14*float(i*i))*resolution.y/720.0;
        vec4 tap = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),hi),0);
        vec3 spill = tap.rgb;
        float depth = (sampleColor.w-tap.w)/max(0.31,sampleColor.w);
        contact += smoothstep(0.009,0.047,depth)*(1.0-smoothstep(0.107,0.449,depth));
        halo += max(spill-vec3(0.54),vec3(0.0));
    }
    radiance *= exp(-0.119*contact);
    radiance += halo*0.021;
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
