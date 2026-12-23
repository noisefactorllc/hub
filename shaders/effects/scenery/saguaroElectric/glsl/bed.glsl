#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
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

float sq(float a) { return a*a; }

float bell(float x) { return exp(-x*x); }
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

float wash(float z) {
    return 0.73+0.159*z+(0.21+0.043*z)*sin(1.23*z-0.11)+0.291*sin(0.614*z+0.71)+0.084*sin(3.23*z+0.27);
}
// Match each octave to the local spacing of the bed. Blend
// adjacent levels as the camera sweeps through the valley.
float mineral(vec2 p, float frequency, float cell) {
    float level = max(0.0,log2(max(1.0,3.2*cell*frequency)));
    vec2 q = (p*frequency)*exp2(-floor(level));
    if (level<=0.0) { return noise2(q); }
    return mix(noise2(q),noise2(0.5*q),fract(level));
}
float flakes(vec2 p, float cell) {
    float amp = 0.51;
    float band = 3.18*cell;
    float value = 0.50203125;
    vec2 q = p;
    for (int i = 0; i<6; i++) {
        if (band>=0.50) { break; }
        value += amp*(1.0-smoothstep(0.20,0.50,band))*(noise2(q)-0.50);
        q = vec2(1.63*q.x-1.25*q.y,1.25*q.x+1.63*q.y)+vec2(8.31,3.17);
        amp *= 0.50;
        band *= 2.054;
    }
    return value;
}

float groundLevel(vec2 p, float cell) {
    float along = p.y;
    if (rigChanged()) { along = valley(p.y); }
    float bank = 1.0-bell((p.x-wash(along))/(0.48+0.039*along));
    float ridge = smoothstep(0.2,14.21,along);
    float farH = 0.487*fbm(0.142*p)+0.561*noise2(0.223*p+vec2(8.187));
    float h = -0.152*along+0.112*sin(0.772*p.y+2.19*p.x);
    h += 0.076*mineral(p,3.53,cell)+0.158*mineral(p,1.41,cell);
    h += (0.191+0.431*ridge)*bank-0.327;
    h += 0.144*abs(p.x)*(0.781+farH*0.36);
    h += ridge*(0.987+0.069*along)*(farH-0.47);
    return h;
}

vec4 draw(vec2 pixel) {
    float z = 2.0*exp(pixel.y*0.005936)-3.5;
    float x = (pixel.x-320.0)*(0.01572+fanSlope()*z);
    vec2 p = vec2(x,z);
    float cell = 0.0;
    if (rigChanged()) {
        cell = (0.01572+fanSlope()*z)*reach()*leaving();
        p = worldPoint(p);
        x = p.x;
        z = valley(p.y);
    }
    float h = groundLevel(p,cell);
    float grit = mineral(p,31.6,cell);
    float across = abs(x-wash(z));
    float width = max(0.081,0.053+z*0.011+0.091*grit+0.079*sin(z*3.1)+0.051*mineral(p,2.7,cell));
    float wet = across/width;
    float seep = smoothstep(1.49,3.77,z)*(1.0-smoothstep(0.81,1.073,wet));
    float stone = mineral(p,7.589,cell);
    vec2 layer = vec2(x-0.61*p.y,p.y+0.31*x)*3.18;
    float strata = 0.0;
    if (cell>0.0) { strata = flakes(layer,cell); }
    else { strata = fbm(layer); }
    float outcrop = smoothstep(0.46,0.77,strata)*smoothstep(0.61,1.39,wet);
    h += (1.0-seep)*(0.046*grit+0.079*sq(stone)+0.16*outcrop);
    float stream = -0.104*z-0.095+0.041*sin(z*1.641);
    float edge = smoothstep(0.77,1.83,wet);
    float bank = stream+edge*(0.083*stone+0.037*grit+0.021);
    float path = 1.0-smoothstep(1.17,3.77,wet);
    h = mix(h,mix(bank,max(h,bank),edge),path*smoothstep(0.73,2.41,z));
    float cobble = smoothstep(0.501,0.761,noise2(vec2(4.71*x,4.11*p.y))+0.111*grit)*path*smoothstep(1.0,2.37,z);
    h += 0.113*cobble;
    seep *= 1.0-smoothstep(0.071,0.37,cobble);
    return vec4(h/reach(),seep,stone,grit);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
