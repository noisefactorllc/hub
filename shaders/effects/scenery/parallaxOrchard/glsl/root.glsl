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
uniform float storm;
uniform float curl;
uniform float ferrous;
uniform float sway;
uniform float charge;
uniform float buoyancy;
uniform sampler2D sandTex;
uniform sampler2D seedTex;
out vec4 fragColor;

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

vec4 relief(vec2 p) {
    vec2 q = fract(p/42.0+vec2(0.5,0.0))*768.0-vec2(0.5);
    vec2 f = fract(q);
    ivec2 a = (ivec2(floor(q))+ivec2(768))%ivec2(768);
    ivec2 b = (a+ivec2(1))%ivec2(768);
    return mix(mix(texelFetch(sandTex,a,0),texelFetch(sandTex,ivec2(b.x,a.y),0),f.x),
               mix(texelFetch(sandTex,ivec2(a.x,b.y),0),texelFetch(sandTex,b,0),f.x),f.y);
}

// Connect the tips to actual points of the moving sand surface.
// Every segment is expressed relative to the camera.
vec4 draw(vec2 pixel) {
    int id = (int(pixel.y)/2)%8;
    int j = int(pixel.x);
    int tree = int(pixel.y)/2;
    int seedId = id+80*(tree/16);
    vec4 center = texelFetch(seedTex,ivec2(seedId,0),0);
    vec4 prop = texelFetch(seedTex,ivec2(seedId,1),0);
    float away = podView();
    // The upper stem is shared by both bundles. Its unused second
    // slot carries the bundle's signed extent and visibility to bins.
    if (j>=72 && tree%16>=8) {
        float reach = 2.61*center.w+0.17+0.013*length(center.xyz);
        return vec4(center.z,reach,prop.x,away);
    }
    if (prop.x<0.001 || (tree>=16 && away<=0.0)) { return vec4(0.0); }
    float t = sweep();
    // Pull both copies of each wrapped seed from the same wind phase.
    float k = float(j/12)+float((tree%16)/8)*6.0;
    float u = (float(j%12)+float(int(pixel.y)%2))/12.0;
    if (j>=72) { u = (float(j%8)+float(int(pixel.y)%2))*0.125; }
    float a = hashCell(ivec2(vec2(k,float(id))));
    float b = hashCell(ivec2(vec2(k,float(id)+51.0)));
    float phase = a*6.28318531+2.0*t;
    float az = k*2.397+0.53*sin(phase)+prop.w;
    vec2 axis = vec2(cos(az),sin(az));
    float scale = mix(max(0.011,center.w),center.w,away);
    float amp = 0.431+0.57*b;
    if (j>=72) {
        float x = (0.331+0.331*curl)-0.131;
        vec3 stem = vec3(x-0.063+u*(0.499+0.391*curl),1.023+0.091*u+0.117*sin(2.71*u)-0.19*sq(u),0.19+0.061*u);
        return vec4(center.xyz+vec3(turn(stem.xy,-prop.z),stem.z)*scale,(0.081*sq(1.0-u)+0.0041)*scale);
    }
    vec3 eye = camera();
    vec3 foot = center.xyz+vec3(turn(vec2(0.21*axis.x,-0.829),-prop.z),0.21*axis.y)*scale;
    vec2 drift = scale*((amp+0.57)*axis+vec2(0.31+0.91*b,-0.311+0.471*a));
    vec2 curve = sin(3.14159265*u)*vec2(0.14*sin(phase+u*3.19)+axis.x*0.11-0.211,0.179*cos(phase*2.0+u*2.71));
    vec2 endXZ = foot.xz+drift;
    float level = relief(eye.xz+endXZ).x-eye.y;
    float drop = min(2.911*scale,max(0.11,foot.y-level+0.019));
    // Let the tail reach its sampled patch of sand on high floating pods.
    drop = mix(drop,max(0.11,foot.y-level+0.019),away);
    vec2 xz = foot.xz+drift*u*u*(1.33-0.33*u)+curve*scale;
    float y = foot.y-drop*u+0.021*scale*sin(u*6.28318531)*sin(phase);
    float size = (0.0039+0.0091*a)*(1.0-0.69*u);
    return vec4(xz.x,y,xz.y,scale*size);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
