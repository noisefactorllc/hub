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
uniform float sunset;
uniform float lightning;
uniform float rain;
uniform float spines;
uniform float wind;
uniform float blossoms;
uniform float petals;
uniform float focus;
uniform sampler2D bedTex;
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

float sq(float a) { return a*a; }

float tau() { return 6.28318530718*fract(time); }

vec3 camera() {
    float t = tau();
    float x = 1.61*(travel-0.5)+0.067*sin(2.0*t);
    float z = 1.88*(approach-0.5)+0.118*cos(3.0*t);
    return vec3(x,0.653+1.52*altitude+0.027*sin(3.0*t),z);
}
// The camera can orbit a point in the valley. Keep the authored
// lens tilt and the roll of the rising shot in film space.
vec3 heading() {
    float angle = 0.19*(travel-0.5)-0.026*sin(tau());
    return vec3(-sin(angle),0.0,cos(angle));
}
vec3 steer(vec3 ray) {
    vec3 h = heading();
    return rigDirection(ray,vec3(h.z,0.0,-h.x),vec3(0.0,1.0,0.0),h);
}
vec3 station() {
    vec3 h = heading();
    return rigOrigin(camera(),vec3(h.z,0.0,-h.x),vec3(0.0,1.0,0.0),h,5.0);
}
// Widen the far end of the fan for panoramic lenses.
float fanSlope() {
    return 0.0042+0.00284*max(0.0,resolution.x/resolution.y*rigFov()-1.86);
}
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
// The bed is a logarithmic fan. Rotate its axes under the eye,
// but sample relief and moisture at their world positions.
vec2 terrainAxis() {
    vec3 f = steer(vec3(0.0,0.0,1.0));
    vec3 u = steer(vec3(0.0,1.0,0.0));
    vec2 h = f.xz-f.y*u.xz;
    if (dot(h,h)<0.000001) { return vec2(0.0,1.0); }
    return normalize(h);
}
float reach() {
    return 1.0+max(station().y-4.0,0.0)*0.125;
}
vec2 fanCenter() {
    float down = -steer(vec3(0.0,0.0,1.0)).y;
    float setback = smoothstep(0.46,0.92,down)*max(0.0,station().y)*1.22*rigFov()/reach();
    return camera().xz+vec2(0.0,setback);
}
vec2 inFan(vec2 v) {
    vec2 h = terrainAxis();
    return vec2(dot(v,vec2(h.y,-h.x)),dot(v,h));
}
vec2 fanPoint(vec2 p) {
    return fanCenter()+inFan(p-station().xz)/reach();
}
vec2 worldPoint(vec2 q) {
    vec2 h = terrainAxis();
    vec2 v = (q-fanCenter())*reach();
    return station().xz+v.x*vec2(h.y,-h.x)+v.y*h;
}
float valley(float z) {
    float u = abs(z+1.4);
    if (u<1.0) { return 0.5*(u*u+1.0)-1.4; }
    return u-1.4;
}

vec4 bedSample(vec2 p) {
    vec2 g = vec2(319.5+p.x/(0.01572+fanSlope()*p.y),log2(max(0.001,0.5*(p.y+3.5)))*(0.69314718056/0.005936)-0.5);
    g = clamp(g,vec2(0.0),vec2(638.99,638.99));
    ivec2 a = ivec2(floor(g));
    vec2 f = fract(g);
    vec4 lo = mix(texelFetch(bedTex,a,0),texelFetch(bedTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(bedTex,a+ivec2(0,1),0),texelFetch(bedTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}
vec4 silt(vec2 p) {
    if (!rigChanged()) { return bedSample(p); }
    vec2 q = fanPoint(p);
    q.y = max(-1.5,q.y);
    vec4 field = bedSample(q);
    field.x *= reach();
    return field;
}

vec2 plantSite(vec2 p, bool reverseSide) {
    if (reverseSide) { return vec2(-p.x,-2.8-p.y); }
    return p;
}
vec4 plantPart(vec2 pixel, bool reverseSide) {
    float t = tau();
    float i = floor(pixel.y);
    float a = hashCell(ivec2(vec2(i,9.0)));
    float b = hashCell(ivec2(vec2(i,17.0)));
    float c = hashCell(ivec2(vec2(i,32.0)));
    float s = 1.0-4.0*fract(0.5*i);
    float z = 1.483+5.73*sq(a);
    float x = s*(0.497+0.635*z*b);
    float r = 0.037+0.101*sq(c);
    if (s > 0.0 && i < 108.0) { r *= 0.68; }
    float h = 0.27+0.258*b;
    if (i >= 138.0) {
        float j = i-138.0;
        float level = floor(j/18.0);
        float index = j-level*18.0;
        float f = floor(index/6.0);
        float lane = index-f*6.0;
        float side = (lane-2.5)/2.5;
        float px = 3.041;
        float pz = 4.61;
        if (f > 0.5) { px = -3.811; pz = 7.862; }
        if (f > 1.5) { px = -2.027; pz = 4.26; }
        float bend = (side*0.68+0.61*(a-0.5))*(1.0+abs(side)*0.11);
        float jr = hashCell(ivec2(vec2(index,55.0)));
        float sep = 0.28+0.095*jr;
        vec2 base = vec2(px+0.417*side,pz+(jr-0.5)*0.556);
        vec3 foot = vec3(base.x,silt(plantSite(base,reverseSide)).x-0.071,base.y);
        vec3 center = foot+vec3(side*0.227,sep*(1.0-0.34*abs(side)),(jr-0.5)*0.19)*(level+0.601);
        vec3 axis = normalize(vec3(bend,0.97,0.269*(b-0.5)));
        if (pixel.x < 1.0) { return vec4(center,0.192+0.075*c); }
        if (pixel.x < 2.0) { return vec4(axis,level); }
        return vec4(center,b);
    }
    bool purple = i >= 108.0;
    if (purple) { r *= 0.513; h += 0.217; }
    if (i == 0.0) { x = -0.581; z = 1.091; r = 0.196; h = 0.381; }
    if (i == 1.0) { x = -1.071; z = 1.394; r = 0.184; h = 0.48; }
    if (i == 2.0) { x = -1.47; z = 3.211; r = 0.204; h = 0.711; }
    if (i == 108.0) { x = -0.859; z = 1.812; r = 0.101; h = 0.927; }
    if (i == 109.0) { x = -0.141; z = 2.321; r = 0.11; h = 0.617; }
    if (i>2.5 && i<107.5 && s>0.0 && x < 1.09+0.239*z) { x = -x; }
    if (i == 110.0) { x = -0.581; z = 3.43; r = 0.119; h = 0.993; }
    if (i == 111.0) { x = -1.57; z = 4.611; r = 0.147; h = 1.114; }
    if (i == 3.0) { x = -1.131; z = 3.715; r = 0.151; h = 0.671; }
    if (i == 4.0) { x = -1.827; z = 4.106; r = 0.171; h = 0.694; }
    vec3 root = vec3(x,silt(plantSite(vec2(x,z),reverseSide)).x-0.034,z);
    float gust = wind*(0.143*sin(t*2.0+0.78*x+1.65*z)+0.048*cos(t*3.0+5.49*c));
    vec3 axis = normalize(vec3(0.31*(b-0.45)+gust,0.811,-0.383+0.304*a));
    vec3 joint = root+vec3(gust*0.354,0.454*h,0.031*cos(t+4.21*c));
    vec3 tip = root+vec3(gust*h,0.999*h-0.54*gust*gust,0.046*sin(2.0*t+i));
    if (pixel.x < 1.0) { return vec4(tip,r); }
    if (pixel.x < 2.0) { return vec4(axis,b); }
    if (pixel.x < 3.0) { return vec4(joint,c); }
    return vec4(root,a);
}
vec4 draw(vec2 pixel) {
    bool reverseSide = pixel.y>=192.0;
    vec2 index = pixel;
    if (reverseSide) {
        if (!rigChanged()) { return vec4(0.0); }
        index.y -= 192.0;
    }
    vec4 point = plantPart(index,reverseSide);
    if (reverseSide) {
        float shift = -2.8;
        if (pixel.x>=1.0 && pixel.x<2.0) { shift = 0.0; }
        point = vec4(-point.x,point.y,shift-point.z,point.w);
    }
    return point;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
