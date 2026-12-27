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
uniform float storm;
uniform float curl;
uniform float ferrous;
uniform float sway;
uniform float charge;
uniform float buoyancy;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }

float sweep() { return 6.28318530718*fract(time); }
float origin() { return 42.0*fract(travel); }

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

float podView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotEye() {
    float t = sweep();
    return vec3(1.471*(approach-0.5)+0.419*cos(t),0.917+1.171*altitude+0.117*sin(2.0*t),origin());
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 place = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0);
    place.z = 42.0*fract(place.z/42.0);
    // Let the rig approach the tips without crossing the magnetic sand.
    float freeY = max(0.0,shotEye().y-place.y);
    float clearance = max(podView(),smoothstep(0.0,0.41,freeY));
    if (place.y<1.69) { place.y = mix(place.y,1.54+0.0225/(1.84-place.y),clearance); }
    if (place.y>24.0) { place.y = 38.0-196.0/(place.y-10.0); }
    return place;
}

// Groups at different distances share one period. The far group drifts
// across the mountains, while the camera can pass underneath the others.
vec4 draw(vec2 pixel) {
    float key = floor(pixel.x);
    bool rear = key>=80.0;
    if (rear) { key -= 80.0; }
    float t = sweep();
    float id = key;
    float side = 1.0-4.0*fract((key+1.0)*0.5);
    float h = hashCell(ivec2(vec2(key,19.0)));
    float a = hashCell(ivec2(vec2(key,11.0)));
    float b = hashCell(ivec2(vec2(key,73.0)));
    float cloud = floor(key/16.0);
    float z = 5.611+id*2.631+0.891*(h-0.51);
    float size = 0.331+0.471*a;
    float x = side*(4.171+5.631*b+0.31*cloud);
    float y = 1.611+0.71*a+2.471*h;
    if (key<8.0) {
        size = 0.79+0.671*h;
        z = 6.09+5.25*key;
        x = side*(3.37+2.371*b);
        y = 2.471+a*2.531;
    } else if (key>15.5) {
        x = side*(4.311+b*14.131);
        size *= 0.611+0.371*h;
        y += 6.71*sq(a);
    }
    float f = t+(11.7*key+0.29);
    x += sway*(0.49*cos(f)+0.31*sin(t*2.0+17.3*key));
    z += sway*0.71*sin(f);
    y += buoyancy*(0.731*cos(t*2.0+31.0*a)+0.211*sin(t*3.0+key));
    vec3 eye = camera();
    float dz = 42.0*fract((z-eye.z+3.97)/42.0)-3.97;
    if (key>=40.0) { dz += 29.71; }
    // Adjacent wind cycles meet at the same animated pod behind the eye.
    // The mountain layer has its own masked interval on the far side.
    if (rear) {
        if (key<40.0) { dz -= 42.0; }
        else { dz -= 42.0*floor((dz+67.74)/42.0); }
    }
    if (key==0.0) {
        x = -2.791+0.271*sway*cos(t);
        y = 2.571+0.371*buoyancy*cos(2.0*t);
        size = 1.679;
    }
    float spin = 2.0*t*(1.0+floor(1.71*a))+a*11.73;
    float reach = abs(dz);
    float fade = 1.0-smoothstep(28.0,37.0,reach);
    if (key>=40.0) { fade = smoothstep(26.0,39.7,reach)*(1.0-smoothstep(56.11,66.0,reach)); }
    if (key>=17.0 && key<40.0 && b<0.387) { fade = 0.0; }
    if (key>=40.0) { size *= 0.883; }
    // Collapse distant silhouettes below a pixel before recycling.
    // Keeping shells opaque preserves depth ordering at overlaps.
    size *= max(fade,0.0001);
    if (pixel.y<1.0) { return vec4(x-eye.x,max(size+0.711,y)-eye.y,dz,size); }
    return vec4(fade,spin,0.113*sin(f)-0.097*side,b);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
