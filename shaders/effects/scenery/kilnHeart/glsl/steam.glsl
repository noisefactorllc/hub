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
uniform float incline;
uniform float lift;
uniform sampler2D landTex;
uniform sampler2D worldTex;
uniform sampler2D solarTex;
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

float turnTime() { return fract(time)*6.28318530718; }
float bell(float a) { return exp(-a*a); }
float sideOf(float x) { return 2.0*step(0.0,x)-1.0; }
float reciprocal(float x) { return sideOf(x)/max(0.00000001,abs(x)); }
vec3 inverseRay(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.00000001));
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

vec3 shotEye() {
    return vec3(2.717*(travel-0.5),2.719+0.93*(altitude-0.5),2.19*(approach-0.5));
}
vec3 camera() {
    vec3 origin = shotEye();
    if (!rigChanged()) { return origin; }
    vec3 shift = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.7);
    vec3 span = vec3(2.22,4.13,7.3)-origin;
    if (shift.x<0.0) { span.x = origin.x+2.22; }
    if (shift.y<0.0) { span.y = origin.y-1.45; }
    if (shift.z<0.0) { span.z = origin.z+9.3; }
    vec3 scaled = shift/span;
    return origin+shift/sqrt(vec3(1.0)+scaled*scaled);
}
vec3 sun() { return vec3(-0.213,1.0,0.171); }
vec2 projectSun(vec3 p) {
    return (p.xz-p.y*sun().xz-vec2(0.0,14.31))/12.0;
}
vec3 viewRay(vec2 uv) {
    vec3 eye = shotEye();
    float t = turnTime();
    float aspect = resolution.x/resolution.y;
    float narrow = 1.0-smoothstep(0.69,1.41,aspect);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.191);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.019*sin(t*2.0));
    float pitch = 0.233+0.021*eye.z-0.047*(eye.y-2.719)+0.013*cos(t);
    vec2 yz = turn(vec2(film.y,1.141-0.311*narrow),-pitch);
    vec2 xz = turn(vec2(film.x,yz.y),0.069*eye.x-0.013*sin(t));
    vec3 axis = normalize(vec3(xz.x,yz.x,max(0.001,xz.y)));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec4 ironAt(vec2 p) {
    vec2 q = abs(fract(p/9.0)*2.0-vec2(1.0))*766.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0),texelFetch(landTex,i+ivec2(1,1),0),f.x),f.y);
}
float transmission(vec3 p) {
    vec2 uv = projectSun(p);
    vec2 q = clamp((uv+vec2(1.0))*192.0-vec2(0.5),vec2(0.0),vec2(382.999));
    ivec2 base = ivec2(q);
    vec2 f = fract(q);
    vec4 z = vec4(texelFetch(solarTex,base,0).x,texelFetch(solarTex,base+ivec2(1,0),0).x,
                  texelFetch(solarTex,base+ivec2(0,1),0).x,texelFetch(solarTex,base+ivec2(1,1),0).x);
    vec4 amount = smoothstep(vec4(-0.087),vec4(0.137),vec4(p.y)-z+vec4(0.13));
    float light = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    return mix(light,1.0,smoothstep(0.89,0.999,max(abs(uv.x),abs(uv.y))));
}
// Stratify slanted light shafts through drifting steam and incandescent
// spray. Each ray terminates at the nearest opaque piece of machinery.
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float t = turnTime();
    // Project the half-size steam texel onto the nearest depth texel.
    // On an even axis the center is a tie. Choose the upper index.
    ivec2 span = textureSize(worldTex,0);
    ivec2 steamSize = max(span/2,ivec2(1));
    ivec2 cell = ivec2(uv*vec2(steamSize));
    ivec2 pixel = min(cell*2+ivec2(1),span-ivec2(1));
    float startT = 4.7;
    float farT = 24.1;
    if (rigChanged()) {
        // Include steam close to the catwalk and still reach the pool
        // when seen from the rear, at the authored sampling density.
        vec3 shift = eye-shotEye();
        float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
        startT *= 1.0-smoothstep(0.0,3.91,length(shift)+4.7*tilt);
        farT += max(-shift.z,0.0)*max(ray.z,0.0);
    }
    float stopT = min(farT,texelFetch(worldTex,pixel,0).w);
    if (stopT<=startT) { return vec4(0.0,0.0,0.0,1.0); }
    float stepT = max(0.0,stopT-startT)/29.0;
    int count = 29;
    if (rigChanged() && stepT>0.67) {
        stepT = 0.67;
        count = int(ceil((stopT-startT)/stepT));
    }
    float offset = 0.341+0.311*hashCell(ivec2(floor(uv*resolution*0.5)));
    float tr = 1.0;
    vec3 air = vec3(0.0);
    for (int i = 0; i<count; i++) {
        float ds = stepT;
        float dist = startT+(float(i)+offset)*stepT;
        if (count>29 && i==count-1) {
            float nearT = startT+float(i)*stepT;
            ds = max(0.0,stopT-nearT);
            dist = nearT+offset*ds;
        }
        vec3 p = eye+ray*dist;
        vec2 rel = p.xz-vec2(0.0,14.31);
        float r = length(rel);
        float h = p.y-2.11;
        float pulse = 0.137*sin(3.0*t+0.77*p.z);
        vec2 lens = vec2(0.217*p.x+0.117*p.z+pulse,0.191*h+0.091*p.z-9.0*fract(time));
        vec4 curl = ironAt(lens+vec2(0.131*cos(3.0*t+0.31*h),0.0));
        vec2 drift = vec2(curl.x-0.491,0.491-curl.y);
        vec4 mid = ironAt(lens*1.0+0.417*drift+vec2(p.z*0.091,0.0));
        vec4 tail = ironAt(lens*3.0+0.691*drift+vec2(p.z*0.311,0.0)+0.191*(mid.xy-vec2(0.5)));
        float density = smoothstep(0.511,0.841,0.691*mid.x+0.411*tail.x+0.31*curl.x-0.117*tail.y);
        float pool = bell(0.291*r)*bell(1.77*h);
        float lowGlow = bell(0.717*(r-4.17))*bell(0.69*(h-0.137));
        float jets = bell(0.591*(abs(rel.x)-3.711))*bell(0.731*rel.y)*bell(0.511*(h-1.71));
        float ceiling = bell(0.571*(r-4.61))*bell(0.691*(p.y-9.31));
        float high = smoothstep(5.91,11.91,p.y)*bell(0.57*(abs(rel.x)-5.91));
        float shadow = transmission(p);
        float steamVent = bell(1.31*(p.x+2.731-0.31*sin(t*3.0+h)))*bell(rel.y*0.591)*bell(0.671*(h-1.371));
        float fountain = bell(1.71*(rel.x-1.171))*bell(1.31*(rel.y+1.611))*bell(2.1*(h-0.231));
        float clouds = 0.043*lowGlow+0.97*jets+0.317*ceiling+0.17*high;
        float volume = (0.00071+0.039*pool+(0.006+clouds+1.117*steamVent+1.57*fountain)*density)*(0.37+veil);
        float alpha = 1.0-exp(-ds*volume);
        vec3 cool = vec3(0.117,0.139,0.163)*(0.31+0.79*density);
        vec3 warm = vec3(1.571,0.371,0.031)*(0.211+1.11*mid.y);
        vec3 fog = mix(cool,warm,sat(0.051+lowGlow+0.811*ceiling+0.671*jets));
        vec2 lightPlane = p.xz-p.y*sun().xz;
        float shafts = bell(3.17*(fract(lightPlane.x*0.53)-0.5))*bell(0.817*(abs(lightPlane.x)-5.311));
        float aperture = bell(1.31*(abs(lightPlane.x)-3.11))*bell(0.53*rel.y);
        float shaft = shafts*(0.13+0.39*mid.y)+0.047+aperture*(0.59+0.17*cos(lightPlane.x*19.31));
        fog += vec3(2.31,2.11,1.73)*shadow*shaft;
        fog += vec3(9.11,1.571,0.093)*pool*(0.137+1.91*density);
        fog += vec3(1.911,0.413,0.039)*lowGlow*bell(1.71*h);
        fog += vec3(4.17,0.911,0.057)*ceiling*sq(mid.y);
        fog += vec3(2.71,0.791,0.171)*steamVent*sq(mid.x+0.119);
        fog += vec3(13.71,4.11,0.51)*fountain*mid.x;
        float apron = bell(1.371*(abs(p.x)-4.071))*bell(0.731*(rel.y+3.911))*bell(0.97*h);
        fog += vec3(2.117,0.517,0.071)*apron*(0.417+0.671*mid.y);
        air += tr*alpha*fog;
        tr *= 1.0-alpha;
    }
    return vec4(air,tr);
}

void main() { fragColor = draw(v_texCoord); }
