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
uniform float sag;
uniform float sunrise;
uniform float overgrowth;
uniform float haze;
uniform float enamel;
uniform float swing;
uniform sampler2D karstTex;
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
float wrap(float v, float per) { return per*fract(v/per+0.5)-0.5*per; }
float bell(float v) { return exp(-v*v); }
float taper(float y) { return 0.0171*(y+13.0); }
float bedJoint(float layer) {
    return max(0.0,0.107-0.671*abs(fract(layer)-0.5));
}
float bedding(vec3 p) { return 0.431*p.y+0.079*p.x; }
float cycle() { return 6.28318530718*fract(time); }
float lineHeight(float z) {
    float x = wrap(z-10.0,48.0)/24.0;
    return (x*x-1.0)*(1.171+0.511*sag);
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

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 shotEye() {
    float z = 48.0*fract(travel);
    float t = cycle();
    return vec3(-2.137+0.111*sin(3.0*t)+0.191*(approach-0.5),lineHeight(z)-3.041+(altitude-0.5)*1.1,z);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 place = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0);
    place.z = 48.0*fract(place.z/48.0);
    return place;
}
vec3 viewRay(vec2 uv) {
    float t = cycle();
    float tall = 1.0-smoothstep(0.69,1.59,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.157*resolution.x);
    p = turn(p,0.023*sin(3.0*t+0.431)+0.009*cos(t));
    vec2 yz = turn(vec2(p.y,1.073-0.307*tall),0.103+0.031*sin(2.0*t+0.171)+0.031*tall);
    vec2 xz = turn(vec2(p.x,yz.y),-0.057-0.121*(approach-0.5)-0.071*tall);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
vec3 sun() { return normalize(vec3(-0.311,0.049+0.043*sunrise,1.0)); }
// The summits, cliff gardens and way stations share these coordinates.
vec4 summit(int k) {
    if (k==0) { return vec4(-11.113,10.671,4.017,-1.937); }
    if (k==1) { return vec4(-11.31,18.79,2.317,-12.791); }
    if (k==2) { return vec4(-14.63,26.5,2.17,-13.7); }
    if (k==3) { return vec4(-17.8,39.2,3.35,-16.2); }
    if (k==4) { return vec4(12.731,17.2,2.57,-16.8); }
    if (k==5) { return vec4(10.91,39.97,3.171,-7.291); }
    if (k==6) { return vec4(9.8,43.2,2.55,-11.4); }
    if (k==7) { return vec4(3.41,6.8,1.93,-22.9); }
    if (k==8) { return vec4(-3.8,28.8,1.85,-18.2); }
    return vec4(0.0,34.0,3.85,-13.631);
}
vec4 field(vec2 p) {
    vec2 q = vec2(clamp(p.x*10.66666667+511.5,0.0,1022.99),p.y*10.66666667-0.5);
    vec2 f = fract(q);
    int k = int(q.x);
    int m = int(floor(q.y)) & 511;
    int n = (m+1) & 511;
    vec4 a = mix(texelFetch(karstTex,ivec2(k,m),0),texelFetch(karstTex,ivec2(k+1,m),0),f.x);
    vec4 b = mix(texelFetch(karstTex,ivec2(k,n),0),texelFetch(karstTex,ivec2(k+1,n),0),f.x);
    return mix(a,b,f.y);
}
float rock(vec3 p) {
    vec2 h = field(p.xz).xy;
    return max(h.x+taper(p.y)+bedJoint(bedding(p)),p.y-h.y);
}
// Root each trunk in the sampled relief. The last stands are tucked
// into the foreground cliff along its exposed wall.
vec4 draw(vec2 pixel) {
    int k = int(pixel.x);
    float id = float(k);
    float row = floor(pixel.y);
    vec4 spire = summit(k/18);
    float theta = 2.39996*id;
    float f = hashCell(ivec2(vec2(id,17.0)));
    float r = 0.241+0.617*hashCell(ivec2(vec2(id,97.0)));
    if (k>=162 && k<180) { r = 0.84+0.071*f; }
    float size = 0.671+1.911*f*f;
    vec2 root = spire.xy+spire.z*r*vec2(sin(theta),cos(theta));
    vec4 bed = field(root);
    float height = bed.y-0.21;
    if (k>=180) {
        spire = summit(0);
        height = min(field(vec2(spire.x,spire.y)).y-0.13,-1.531-0.79*float(k-180));
        float z = spire.y+0.61*spire.z*sin(id*7.31);
        float lo = spire.x;
        height = min(height,field(vec2(lo,z)).y-0.37);
        float hi = lo+spire.z+1.9;
        for (int i = 0; i<10; i++) {
            float x = 0.5*(lo+hi);
            if (rock(vec3(x,height,z))<0.0) { lo = x; } else { hi = x; }
        }
        root = vec2(lo-0.091,z);
        size = 1.417+0.931*f;
    }
    for (int i = 0; i<18; i++) {
        if (rock(vec3(root.x,height,root.y))< -0.01) { break; }
        root = mix(root,spire.xy,0.13);
        if (k<180) { height = field(root).y-0.21; }
    }
    // Leave a clear view of the truss deck and eastern relay.
    if ((k>=162 && k<180) || (k>=90 && k<108)) {
        float a = 0.34906585*float(k%18)+0.071;
        vec2 heading = vec2(sin(a),cos(a));
        if (k>=162) {
            size = 1.271+1.597*f;
            height = -14.117-0.77*f;
        } else {
            size *= 0.97;
            height = -8.37-0.17*f;
        }
        float lo = 0.7;
        float hi = spire.z+1.41;
        for (int j = 0; j<10; j++) {
            float r0 = 0.5*(lo+hi);
            vec2 test = spire.xy+heading*r0;
            if (rock(vec3(test.x,height,test.y))<0.0) { lo = r0; } else { hi = r0; }
        }
        root = spire.xy+heading*lo;
    }
    float dz = 48.0*fract((root.y-camera().z+4.0)/48.0)-4.0+48.0*row;
    return vec4(root.x,height,dz,size);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
