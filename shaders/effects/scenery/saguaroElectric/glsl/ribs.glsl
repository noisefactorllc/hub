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

// Join the column and its upturned arms with overlapping capsules.
// Store the local arc length so the ribs wrap around the elbow.
vec3 elbow(float f, vec3 branch, vec3 side, vec3 up, float len, float rise) {
    float a = 1.5707963*min(1.0,f);
    return branch+side*len*sin(a)+up*(0.713*len*(1.0-cos(a))+rise*max(0.0,f-1.0));
}
vec4 plantPart(vec2 pixel, bool reverseSide) {
    int n = int(floor(pixel.y));
    int group = n/16;
    int j = n%16;
    float g = float(group);
    float r = hashCell(ivec2(vec2(g,8.0)));
    float s = hashCell(ivec2(vec2(g,9.0)));
    float c = hashCell(ivec2(vec2(g,21.0)));
    float signX = 1.0-4.0*fract(g*0.5);
    float z = 15.41+48.0*s;
    float x = signX*(0.081+0.94*r)*z;
    float height = 1.033+3.11*c;
    float thick = (0.031+0.022*r)*height;
    if (group == 0) { x = -4.041; z = 5.53; height = 5.785; thick = 0.311; }
    if (group == 1) { x = 5.51; z = 7.32; height = 4.099; thick = 0.219; }
    if (group == 2) { x = -5.676; z = 12.331; height = 4.106; thick = 0.193; }
    if (group > 2 && z < 14.0 && abs(x) < 2.68) { x += 4.0*signX; }
    vec2 foot = vec2(x,z);
    if (reverseSide) { foot = vec2(-x,-2.8-z); }
    float y = silt(foot).x-0.127;
    vec3 root = vec3(x,y,z);
    vec3 up = normalize(vec3((s-0.5)*0.139,1.0,(r-0.5)*0.095));
    vec3 a = root;
    vec3 b = a+height*up;
    float radius = thick;
    float lengthA = 0.0;
    if (j > 0) {
        float k = float((j-1)/5);
        float slot = float((j-1)%5);
        float id = hashCell(ivec2(vec2(g,k+35.0)));
        float f = hashCell(ivec2(vec2(g,k+58.0)));
        float theta = 0.313+2.553*k+2.17*s+0.33*id;
        if (group == 0) { theta = 2.922*k-0.163; }
        if (group == 1) { theta = 3.14159*k+0.328; }
        if (group == 2) { theta = 2.767*k-0.431; }
        if (k == 2.0 && group < 3) { theta = -1.192; }
        float level = 0.238+0.337*f;
        if (group == 0) { level = 0.412+0.109*k; }
        if (group == 1) { level = 0.267+0.096*k; }
        vec3 joint = root+height*level*up;
        vec3 side = vec3(cos(theta),0.0,sin(theta));
        float span = height*(0.128+0.122*id);
        float rise = height*(1.046-level)*(0.106+0.474*hashCell(ivec2(vec2(g,k+19.0))));
        float start = slot*0.25;
        float end = (slot+1.0)*0.25;
        if (slot == 4.0) { end = 2.0; }
        a = elbow(start,joint,side,up,span,rise);
        b = elbow(end,joint,side,up,span,rise);
        radius *= 0.631+0.128*f;
        lengthA = 1.331*start*span;
    }
    if (pixel.x < 1.0) { return vec4(a,radius); }
    return vec4(b,lengthA);
}
vec4 draw(vec2 pixel) {
    bool reverseSide = pixel.y>=576.0;
    vec2 index = pixel;
    if (reverseSide) {
        if (!rigChanged()) { return vec4(0.0); }
        index.y -= 576.0;
    }
    vec4 point = plantPart(index,reverseSide);
    if (reverseSide) { point = vec4(-point.x,point.y,-2.8-point.z,point.w); }
    return point;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
