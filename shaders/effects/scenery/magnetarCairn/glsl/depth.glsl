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
uniform float umbra;
uniform float storm;
uniform float corona;
uniform float current;
uniform float flux;
uniform float lift;
uniform float mercury;
uniform float roughness;
uniform float dustfall;
uniform float focus;
uniform sampler2D bedTex;
uniform sampler2D crestTex;
uniform sampler2D spanTex;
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
    for (int i = 0; i < 4; i++) {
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

float bell(float x) { return exp(-x*x); }
float clockPhase() { return 6.28318530718*fract(time); }

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
float magView() {
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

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

float atlasAngle() {
    // Once a ray can cross a pole, sample the entire circumference.
    return mix(2.431,6.28318530718,magView());
}

vec3 shotEye() {
    float t = clockPhase();
    float x = 2.18*(travel-0.5)+0.366*sin(2.0*t);
    float y = 1.614+0.761*(altitude-0.5)+0.053*sin(t*3.0);
    float z = 2.99*(approach-0.5);
    return vec3(x,y,z);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    // Follow the rising basalt beyond the river with a smooth lower bound.
    float radius = length(eye.xz);
    if (radius>20.0) {
        float scale = (20.0+10.0*(radius-20.0)/(radius-10.0))/radius;
        eye.x *= scale;
        eye.z *= scale;
    }
    float bank = abs(eye.x)+2.1;
    float clearance = 1.15+0.93*smoothstep(2.1,14.0,length(eye.xz))*smoothstep(2.21,11.71,bank)
        +2.78*smoothstep(3.1,19.0,bank)*smoothstep(7.71,27.17,abs(eye.z));
    if (eye.y<clearance+0.16) {
        float floorY = clearance+0.0256/(clearance+0.32-eye.y);
        eye.y = mix(eye.y,floorY,smoothstep(0.0,0.11,length(eye-shotEye())));
    }
    if (eye.y>7.0) { eye.y = 7.0+5.0*(eye.y-7.0)/(eye.y-2.0); }
    return eye;
}

vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float up = 1.0-smoothstep(0.62,1.55,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.188);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.032*sin(2.0*t+0.451));
    vec2 yz = turn(vec2(p.y,0.967-0.437*up-0.061*(approach-0.5)),-0.003+0.064*(altitude-0.5)+0.024*cos(t+0.17));
    vec2 xz = turn(vec2(p.x,yz.y),0.127*(travel-0.5)+0.079*up+0.056*sin(t));
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
float ridge(float d, float w) { return exp(-sq(d/w)); }

vec3 eclipseAxis(float t) {
    return normalize(vec3(0.342+0.026*cos(t),0.332+0.019*sin(t),1.0));
}

float distanceAt(float z) { return 0.191+z*(0.0131+0.000241*z); }
// Distribute the innermost samples down to the point beneath the eye.
// Outside this short interval the authored radial spacing is unchanged.
float bedRadius(float z) {
    float spread = magView();
    if (spread<=0.0) { return distanceAt(z); }
    if (z<=0.5) { return 0.0; }
    return distanceAt(z)-distanceAt(0.5)*spread*(1.0-smoothstep(0.5,31.5,z));
}

vec4 sampleBed(int ix, int iz, float u) {
    int x = (ix+1536)%1536;
    int z = clamp(iz,0,511);
    return mix(texelFetch(bedTex,ivec2(x,z),0),texelFetch(bedTex,ivec2((x+1)%1536,z),0),u);
}

// Angular bounds let empty slabs pass without touching the fine sections.
// Once a crossing is found, intersect the height chord in world space.
vec4 draw(vec2 uv) {
    vec3 rd = viewRay(uv);
    vec3 eye = camera();
    float flatLen = length(rd.xz);
    float slope = rd.y/max(flatLen,0.00001);
    float theta = 0.0;
    if (flatLen>0.0000001) { theta = atan(rd.x,rd.z); }
    float aperture = atlasAngle();
    float x = 1536.0*(theta/aperture+0.5)-0.5;
    if (aperture>=6.28318) {
        if (x<0.0) { x += 1536.0; }
        if (x>=1536.0) { x -= 1536.0; }
    } else {
        x = clamp(x,1.0,1533.999);
    }
    int ix = int(x);
    float u = fract(x);
    vec4 bound = texelFetch(spanTex,ivec2(ix,0),0);
    if (slope>bound.w) { return vec4(202.0,x,0.0,0.0); }
    int first = 0;
    if (slope>bound.x) { first = 8; }
    if (slope>bound.y) { first = 16; }
    if (slope>bound.z) { first = 24; }
    for (int j = first; j<32; j++) {
        vec4 high = max(texelFetch(crestTex,ivec2(ix,j),0),texelFetch(crestTex,ivec2((ix+1)%1536,j),0));
        if (slope>high.w) { continue; }
        for (int i = 0; i<16; i++) {
            if (slope>high[i/4]) { continue; }
            int z = j*16+i;
            if (z==0 && magView()>0.0) { continue; }
            vec4 p = sampleBed(ix,z,u);
            if (slope>p.x) { continue; }
            float r = bedRadius(float(z)+0.5);
            float r0 = bedRadius(float(z)-0.5);
            vec4 prev = sampleBed(ix,z-1,u);
            if (z==1 && r0==0.0) {
                // Intersect the radial chord parametrically. The vertical
                // ray reaches the common centre without a polar division.
                float fall = flatLen*(p.w-prev.w)/r-rd.y;
                float d = (eye.y-prev.w)/max(fall,0.000001);
                float u0 = sat(d*flatLen/r);
                return vec4(d,x,u0,mix(prev.y,p.y,u0));
            }
            float y0 = eye.y+slope*r0-prev.w;
            float y1 = eye.y+slope*r-p.w;
            float k = sat(y0/max(0.000001,y0-y1));
            return vec4(mix(r0,r,k)/max(flatLen,0.0000001),x,float(z)-1.0+k,mix(prev.y,p.y,k));
        }
    }
    return vec4(202.0,x,0.0,0.0);
}

void main() { fragColor = draw(v_texCoord); }
