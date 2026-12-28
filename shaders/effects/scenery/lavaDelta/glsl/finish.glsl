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
uniform float surf;
uniform float sheen;
uniform float twilight;
uniform float incandescence;
uniform float steam;
uniform float ejecta;
uniform sampler2D worldTex;
uniform sampler2D sparksTex;
uniform sampler2D binsTex;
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

float wave() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float cycle(float s) { return 24.0*fract(s/24.0+0.5)-12.0; }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
vec3 camera() {
    float t = wave();
    float coast = fract(travel);
    return vec3(3.173+2.471*(approach-0.5)+0.237*cos(2.0*t),3.321+1.421*altitude,24.0*fract(coast+0.6041666667));
}
vec3 station() {
    if (!moved) { return camera(); }
    vec3 place = rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),8.0);
    place.z = 24.0*fract(place.z/24.0);
    return place;
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    float tall = 1.0-smoothstep(0.61,1.51,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.217*resolution.x);
    if (moved) { p *= rigFov(); }
    p = turn(p,0.0071*sin(t*2.0+1.61));
    vec2 yz = turn(vec2(p.y,1.031-0.207*tall),0.217+0.071*tall+0.073*(altitude-0.5)+0.019*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.137+0.071*tall+0.271*(approach-0.5)+0.071*sin(2.0*t));
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!moved) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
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

vec4 kernel(float f) {
    float g = 1.0-f;
    return vec4(-0.5*f*g*g, g*(1.0+f*(1.0-1.5*f)), f*(1.0+g*(1.0-1.5*g)), -0.5*g*f*f);
}
vec4 reconstruct(vec2 uv) {
    ivec2 size = ivec2(textureSize(worldTex,0));
    vec2 p = uv*vec2(size)-vec2(0.5);
    ivec2 base = ivec2(floor(p));
    vec4 wx = kernel(fract(p.x));
    vec4 wy = kernel(fract(p.y));
    vec3 v = vec3(0.0);
    vec3 hi = vec3(0.0);
    vec3 lo = vec3(100.0);
    for (int j = 0; j < 4; j++) {
        for (int i = 0; i < 4; i++) {
            ivec2 pos = clamp(base+ivec2(i-1,j-1),ivec2(0),size-ivec2(1));
            vec3 c = texelFetch(worldTex,pos,0).rgb;
            if (i > 0 && i < 3 && j > 0 && j < 3) {
                lo = min(lo,c);
                hi = max(hi,c);
            }
            v += c*wx[i]*wy[j];
        }
    }
    float z = texelFetch(worldTex,clamp(ivec2(p+vec2(0.5)),ivec2(0),size-ivec2(1)),0).a;
    return vec4(clamp(v,lo,hi),z);
}

// The bins and lookup share the rotating program frame.
vec3 binFrame(vec3 p) {
    if (!moved) { return p; }
    vec3 aligned = (viewMatrix*vec4(p.x,p.y,-p.z,0.0)).xyz;
    return vec3(aligned.x,aligned.y,-aligned.z);
}
vec3 sprinkle(vec3 ray, float depth) {
    if ((!moved && ray.y>0.001) || ejecta < 0.001 || depth<0.51 || ray.z <= 0.0) { return vec3(0.0); }
    vec2 q = ray.xy/(abs(ray.xy)+vec2(ray.z));
    ivec2 uv = clamp(ivec2(floor((q+vec2(1.0))*16.0)),ivec2(0),ivec2(31));
    vec3 light = vec3(0.0);
    for (int j = 0; j < 24; j++) {
        vec4 words = texelFetch(binsTex,uv+ivec2(j*32,0),0);
        if (dot(words,vec4(1.0)) < 0.5) { continue; }
        for (int lane = 0; lane < 4; lane++) {
            uint bits = uint(words[lane]);
            for (int k = 0; k < 20; k++) {
                if (bits == 0u) { break; }
                int id = j*80+lane*20+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 p = texelFetch(sparksTex,ivec2(id,0),0);
                float d = dot(ray,p.xyz);
                if (d >= depth || d < 0.17) { continue; }
                vec3 diff = p.xyz-ray*d;
                float a = hashCell(ivec2(vec2(float(id),17.0)));
                float size = 0.0029+0.0051*a+0.00041*d;
                float r = dot(diff,diff)/sq(size);
                vec3 ink = vec3(11.711,3.61,0.271);
                if (a < 0.47) { ink = vec3(1.17,1.37,1.91); }
                if (id>=640) {
                    float radius = 0.0051+0.0171*a*a+0.00061*d;
                    r = dot(diff,diff)/sq(radius);
                    ink = vec3(0.553,0.711,0.971)*(1.17-0.771*a);
                }
                light += ink*p.a*(exp(-r)+0.023*exp(-0.13*r))*smoothstep(0.0,0.11,depth-d);
            }
        }
    }
    return light*ejecta;
}

vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = leaving();
    vec4 scene = reconstruct(uv);
    if (scene.a<=0.0) { return vec4(expose(scene.rgb),1.0); }
    float grit = hashCell(ivec2(floor(uv*resolution)))-0.5;
    return vec4(clamp(expose(scene.rgb+sprinkle(binFrame(viewRay(uv)),scene.a))+vec3(0.013*grit),vec3(0.0),vec3(1.0)),1.0);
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
