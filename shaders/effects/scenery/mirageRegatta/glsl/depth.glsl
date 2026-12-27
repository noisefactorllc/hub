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
uniform float spray;
uniform float daylight;
uniform float caustics;
uniform float breakers;
uniform float cloudsHigh;
uniform float focus;
uniform sampler2D seaTex;
uniform sampler2D boundTex;
in vec2 v_texCoord;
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

float tau() { return fract(time)*6.28318530718; }
float bell(float x) { return exp(-x*x); }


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

float sailView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.241,max(0.29*displacement,max(direction,0.66*roll)+lens));
}

vec4 cayShape(int i) {
    if (i==0) { return vec4(-25.0,39.0,9.0,30.0); }
    if (i==1) { return vec4(-36.0,-8.0,6.7,15.9); }
    if (i==2) { return vec4(-12.0,-41.0,6.8,23.1); }
    if (i==3) { return vec4(25.0,-34.0,5.4,12.3); }
    return vec4(44.0,4.0,7.7,20.3);
}

float cayAngle(int i) {
    if (i==0) { return 0.20; }
    if (i==1) { return -0.38; }
    if (i==2) { return 1.39; }
    if (i==3) { return -0.72; }
    return 0.27;
}

vec3 sailClear(vec3 eye) {
    float floorY = eye.y;
    for (int i = 0; i<5; i++) {
        vec4 cay = cayShape(i);
        vec2 rel = eye.xz-cay.xy;
        float a = cayAngle(i);
        vec2 local = rel*cos(a)+vec2(rel.y,-rel.x)*sin(a);
        vec2 pad = max(abs(local)-vec2(5.17),vec2(0.0));
        float r = length(pad/cay.zw);
        float crown = 1.0-smoothstep(0.97,1.69,r);
        floorY = max(floorY,10.53*crown);
    }
    float reach = length(eye.xz-vec2(-9.40,15.71));
    float overhang = 1.0-smoothstep(4.41,9.37,reach);
    floorY = max(floorY,11.21*overhang);
    return vec3(eye.x,floorY,eye.z);
}

vec3 shotEye() {
    float t = tau();
    return vec3(1.917*(travel-0.5),0.711+0.517*altitude+0.117*sin(4.0*t),1.717*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0);
    float radius = length(eye.xz);
    if (radius>36.0) {
        float factor = (36.0+18.0*(radius-36.0)/(radius-18.0))/radius;
        eye = vec3(eye.x*factor,eye.y,eye.z*factor);
    }
    float crossing = (1.0-smoothstep(3.91,5.63,abs(eye.z-7.73)))*(1.0-smoothstep(4.37,6.91,abs(eye.x-1.69)));
    float freeboard = 0.511+0.56*crossing;
    if (eye.y<freeboard+0.08) { eye.y = freeboard+0.0064/(freeboard+0.16-eye.y); }
    if (eye.y>18.0) { eye.y = 18.0+8.0*(eye.y-18.0)/(eye.y-10.0); }
    return sailClear(eye);
}
vec3 viewRay(vec2 uv) {
    float t = tau();
    float tall = 1.0-smoothstep(0.61,1.4,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.11);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.021*sin(3.0*t)+0.015*sin(t));
    vec2 yz = turn(vec2(p.y,0.917-0.341*tall),0.009+0.013*sin(t)+0.009*sin(5.0*t)-0.142*tall);
    vec2 xz = turn(vec2(p.x,yz.y),0.111*(travel-0.5)+0.039*sin(t)-0.251*tall);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Clip the ray to each block. Within a cell the gap from the water
// is quadratic in distance, including at grazing angles.
float surface(vec3 eye, vec3 ray, float stepX) {
    if (ray.y>= -0.0013) { return 501.0; }
    float slope = -ray.y;
    float plane = eye.y/slope;
    float away = sailView();
    if (away>0.0) {
        plane = min(plane,499.0);
        if (plane>117.0) { return plane; }
    }
    if (slope<0.017) { return plane; }
    vec2 start = (eye.xz+vec2(stepX,0.0))*64.0;
    vec2 walk = ray.xz*64.0;
    vec2 dir = step(vec2(0.0),walk);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(walk),vec2(0.000001));
    float s = (eye.y-0.469)/slope;
    if (s*ray.z>4.31 || s*ray.x>0.79) { s = (eye.y-0.181)/slope; }
    vec2 origin = eye.xz-shotEye().xz;
    float nudge = 0.00029;
    if (away>0.0) {
        // The wave atlas repeats, but its breaking crest is a single feature.
        // Only descend from crest height if the ray can cross that patch.
        float early = max(0.0,(eye.y-0.533)/slope);
        float late = (eye.y+0.183)/slope;
        vec2 a0 = origin+early*ray.xz;
        vec2 a1 = origin+late*ray.xz;
        vec2 lo = min(a0,a1);
        vec2 hi = max(a0,a1);
        s = max(0.0,(eye.y-0.183)/slope);
        if (lo.x<5.85 && hi.x> -5.85 && lo.y<6.0 && hi.y> -0.97) { s = early; }
        nudge = 0.0021;
    }
    for (int stepIndex = 0; stepIndex<480; stepIndex++) {
        // The full height interval bounds travel even at a diagonal.
        if (away==0.0 && stepIndex>=68) { break; }
        if (eye.y-s*slope< -0.183) { break; }
        vec2 local = start+s*walk;
        vec2 base = floor((local+nudge*(dir-vec2(0.5)))/8.0);
        vec2 exitAt = ((base+dir)*8.0-start)*inv;
        float end = min(exitAt.x,exitAt.y);
        ivec2 cell = (ivec2(base)+ivec2(96,64)*32)%ivec2(96,64);
        vec2 caps = texelFetch(boundTex,cell,0).xy;
        bool nearWave = s*ray.z<6.0 && abs(s*ray.x)<5.69;
        if (away>0.0) {
            vec2 block = (base+vec2(0.5))*0.125-vec2(stepX,0.0)-shotEye().xz;
            nearWave = abs(block.x)<5.85 && block.y> -0.97 && block.y<6.0;
        }
        float cap = caps.x;
        if (nearWave) { cap = caps.y; }
        float t = max(s,(eye.y-cap)/slope);
        if (t<=end) {
            for (int j = 0; j<17; j++) {
                if (t>end) { break; }
                vec2 at = start+t*walk;
                vec2 tile = floor(at+max(0.00031,nudge)*(dir-vec2(0.5)));
                vec2 farP = (tile+dir-start)*inv;
                float hi = min(end,min(farP.x,farP.y));
                ivec2 loCell = (ivec2(tile)+ivec2(768,512)*32)%ivec2(768,512);
                ivec2 hiCell = (loCell+ivec2(1))%ivec2(768,512);
                vec4 a = texelFetch(seaTex,loCell,0);
                vec4 b = texelFetch(seaTex,ivec2(hiCell.x,loCell.y),0);
                vec4 c = texelFetch(seaTex,ivec2(loCell.x,hiCell.y),0);
                vec4 d = texelFetch(seaTex,hiCell,0);
                vec4 h = vec4(a.x,b.x,c.x,d.x);
                if (nearWave) { h += 0.271*vec4(a.w,b.w,c.w,d.w); }
                float height = eye.y-t*slope;
                if (eye.y-hi*slope<=max(max(h.x,h.y),max(h.z,h.w))) {
                    vec2 p = at-tile;
                    vec2 g = vec2(h.y,h.z)-vec2(h.x);
                    float crossTerm = h.x-h.y-h.z+h.w;
                    float cc = height-h.x-dot(g,p)-crossTerm*p.x*p.y;
                    float bb = -slope-dot(g,walk)-crossTerm*dot(p,walk.yx);
                    float aa = -crossTerm*walk.x*walk.y;
                    if (cc<=0.0) { return t; }
                    float disc = bb*bb-4.0*aa*cc;
                    if (disc>=0.0) {
                        float denom = sqrt(disc)-bb;
                        if (denom>0.0) {
                            float dt = 2.0*cc/denom;
                            if (dt<=hi-t+0.000002) { return t+dt; }
                        }
                    }
                }
                t = hi+0.000003;
            }
        }
        s = end+0.000005;
    }
    return plane;
}

vec4 draw(vec2 uv) {
    float d = surface(camera(),viewRay(uv),tau()*1.909859317);
    return vec4(d,0.0,0.0,1.0);
}

void main() { fragColor = draw(v_texCoord); }
