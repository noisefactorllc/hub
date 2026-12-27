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
uniform float fill;
uniform float pressure;
uniform float lamps;
uniform float weather;
uniform float focus;
uniform float motes;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float tide() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float level() { return -0.291+0.761*fill+0.037*sin(2.0*tide()); }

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

vec3 authoredEye() {
    float t = tide();
    return vec3(-2.465+0.876*(travel-0.5)+0.171*cos(t),1.916+0.487*(altitude-0.5),0.43+1.549*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 p = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),7.0);
    // Follow the channel at water level, lifting over the steps, gates and parapets.
    if (abs(p.x)>16.0) { p.x = sign(p.x)*(16.0+23.0*(1.0-exp(-(abs(p.x)-16.0)/23.0))); }
    float along = p.z-6.0;
    if (abs(along)>18.0) { p.z = 6.0+sign(along)*(18.0+15.0*(1.0-exp(-(abs(along)-18.0)/15.0))); }
    float bank = smoothstep(2.88,4.08,abs(p.x));
    float quay = (1.0-smoothstep(-2.06,-1.47,p.x))*smoothstep(-12.5,-10.5,p.z)*(1.0-smoothstep(8.1,10.2,p.z));
    float corridor = smoothstep(-5.1,-2.95,p.z)*(1.0-smoothstep(13.8,17.1,p.z));
    float crest = smoothstep(2.97,3.91,abs(p.x))*corridor;
    float sill = 1.0-smoothstep(2.4,5.4,abs(p.z-12.0));
    float landing = 1.0-smoothstep(2.1,4.9,abs(p.z+12.0));
    float floorY = max(level()+0.57,(1.41+0.73*smoothstep(3.91,9.27,p.z))*quay);
    floorY = max(floorY,bank*(3.09+3.91*smoothstep(4.13,7.22,abs(p.x))));
    floorY = max(floorY,max(6.34*crest,6.23*sill));
    floorY = max(floorY,3.38*landing);
    float grove = (1.0-smoothstep(3.6,7.9,abs(p.z-12.0)))*smoothstep(3.3,5.7,abs(p.x));
    floorY = max(floorY,8.96*grove);
    p.y = max(p.y,floorY);
    return p;
}

float vistaMotion() {
    if (!rigChanged()) { return 0.0; }
    float shift = length(camera()-authoredEye());
    float pivot = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    return smoothstep(0.0,1.0,max(shift*0.87,pivot*1.37));
}

vec3 viewRay(vec2 uv) {
    float narrow = 1.0-smoothstep(0.69,1.31,resolution.x/resolution.y);
    vec2 screen = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.271);
    if (rigChanged()) { screen *= rigFov(); }
    vec2 yz = turn(vec2(screen.y,1.024-0.031*narrow),-0.004+0.031*sin(tide()));
    vec2 xz = turn(vec2(screen.x,yz.y),-0.216-0.059*narrow+0.091*(travel-0.5));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,max(0.01,xz.y))); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Logarithmic radial spacing preserves detail in the nearer glens.
float ridgeDistance(float row) { return 13.0*exp2(row/47.0); }
float skySpan() {
    if (!rigChanged()) { return 3.144; }
    float blend = max(vistaMotion(),smoothstep(1.05,1.35,rigFov()));
    return mix(3.144,6.28318530718,blend);
}
vec2 compass(float col) {
    float a = (col-895.5)*(skySpan()/1792.0);
    return vec2(sin(a),cos(a));
}
// Sample the glen in the ground plane. Sharp ridgelines alternate
// with saddles that descend toward the glow at the head of the lock.
vec4 draw(vec2 pixel) {
    vec3 eye = camera();
    float r = ridgeDistance(floor(pixel.y));
    vec2 p = eye.xz+r*compass(floor(pixel.x));
    float depth = length(p);
    if (rigChanged()) { depth = max(depth,0.001); }
    vec2 q = p*vec2(0.027,0.034)+vec2(57.31,19.79);
    float gran = 0.0;
    float detail = 0.0;
    float gain = 1.0;
    float amplitude = 0.56;
    for (int i = 0; i < 6; i++) {
        float a = noise2(q);
        float crest = 1.0-abs(2.0*a-1.0);
        gran += amplitude*gain*sq(crest);
        detail += amplitude*a;
        q = vec2(1.83*q.x+1.07*q.y,1.83*q.y-1.07*q.x)+vec2(12.41,3.731);
        gain = sat(1.38*crest);
        amplitude *= 0.493;
    }
    float motion = vistaMotion();
    float passDir = p.x/depth;
    float gap = bell((passDir-0.427+0.053*cos(p.y*0.187))*6.45);
    float highlands = smoothstep(22.0,151.0,depth);
    float slope = 0.16+0.079*highlands+0.091*gran+0.053*detail-0.076*gap;
    float knoll = 0.026*sin(0.187*p.y+0.081*p.x)+0.018*cos(0.29*p.y-0.067*p.x);
    float mass = slope+knoll+0.042*bell((passDir-0.119)*5.87);
    if (motion > 0.0) {
        // Keep the forward sunset saddle ahead of the lock, open a matching
        // rear glen, and calm periodic knoll terracing on flanking/rear peaks.
        float fwd = smoothstep(-0.25,0.35,p.y/depth);
        float authoredCone = smoothstep(0.15,0.65,p.y/depth)*(1.0-smoothstep(0.55,0.85,abs(passDir)));
        float smoothKnoll = knoll*(0.16+0.84*authoredCone);
        float backGlen = bell((passDir+0.06+0.045*sin(p.y*0.09))*5.2)*(1.0-fwd);
        float rearMass = 0.16+0.079*highlands+0.091*gran+0.053*detail-0.076*gap*fwd-0.055*backGlen+smoothKnoll+0.042*bell((passDir-0.119)*5.87)*fwd;
        mass = mix(mass,rearMass,motion);
    }
    float h = mass*depth;
    if (motion > 0.0) {
        // Lower the immediate canal trough and ease the near ring below a
        // moved camera so distant ridges rise cleanly behind the foreground moor.
        float inZ = smoothstep(-58.0,-34.0,p.y)*(1.0-smoothstep(42.0,68.0,p.y));
        float inX = 1.0-smoothstep(5.5,22.0,abs(p.x));
        float trough = inZ*inX;
        float floorH = 0.85+2.1*smoothstep(4.5,16.0,abs(p.x));
        float carved = mix(h,min(h,floorH),trough);
        float nearEase = smoothstep(13.0,42.0,r);
        float nearFloor = min(carved,min(eye.y-1.5,2.4));
        carved = mix(nearFloor,carved,nearEase);
        h = mix(h,carved,motion);
    }
    return vec4((h-eye.y)/r,h,highlands,detail);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
