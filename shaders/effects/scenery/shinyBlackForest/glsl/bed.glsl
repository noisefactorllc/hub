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
uniform float bloom;
uniform float fracture;
uniform float fissure;
uniform float power;
uniform float current;
uniform float spores;
uniform float focus;
uniform float hue;
uniform float gloss;
uniform float halo;
uniform float trailIntensity;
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
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

vec2 bedOrigin(vec3 eye) {
    // Move the relief cache by whole texels so the bed, glass and
    // scattered light sample the same world positions as the view turns.
    vec2 base = eye.xz;
    if (rigChanged()) {
        vec3 heading = rigDirection(vec3(0.0,0.0,1.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
        // Extend coverage beneath the lens before the near plates enter view.
        float rail = 2.1+4.8*altitude;
        float lead = smoothstep(0.83,min(3.4,rail),eye.y);
        base += mix(vec2(0.0,-256.0/12.0),vec2(8.0*heading.x,20.0*(heading.z-1.0)),lead);
    }
    return floor(base*12.0)/12.0;
}

vec3 camera(float phase) {
    vec3 eye = vec3(44.0*(travel-0.5),2.1+4.8*altitude,8.0*(approach-0.5));
    if (rigChanged()) { eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0); }
    return eye;
}

// The two nearest nuclei define a bisector. Each plate has its own tilted
// mirror normal, with a bevel and a pulsing light source below the gap.
vec4 floorCell(vec2 p, float phase) {
    vec2 q = p*0.43;
    vec2 cell = floor(q);
    float first = 100.0;
    float second = 100.0;
    vec2 a = vec2(0.0);
    vec2 b = vec2(0.0);
    float id = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 key = cell+vec2(float(i),float(j));
            float seed = hashCell(ivec2(key));
            vec2 d = key+vec2(0.5)+0.34*vec2(cos(seed*6.28+0.23*sin(phase)),sin(seed*6.28+0.23*sin(phase)))-q;
            float ds = dot(d,d);
            if (ds < first) { second = first; b = a; first = ds; a = d; id = seed; }
            else if (ds < second) { second = ds; b = d; }
        }
    }
    float edge = (second-first)/max(0.01,2.0*length(a-b));
    return vec4(normalize(b-a),edge,id);
}

float swell(vec2 p, float phase) {
    return 0.26*sin(0.61*p.x+0.31*p.y-2.0*phase)+0.18*sin(0.43*p.y+phase);
}

// Snap the moving window to world texels. The surface remains stationary
// under camera translation, while its plates rise independently.
vec4 draw(vec2 pixel) {
    float phase = 6.28318530718*fract(time);
    vec2 origin = bedOrigin(camera(phase));
    vec2 p = origin+(pixel-vec2(256.0,0.0))/12.0;
    vec4 cell = floorCell(p,phase);
    float lift = 0.5+0.5*sin(phase*2.0+cell.w*19.0);
    float h = swell(p,phase)+min(cell.z*(0.36+1.8*lift),0.13+0.23*lift);
    float wave = 0.5+0.5*sin(0.82*p.x+0.41*p.y-3.0*phase+1.3*sin(p.y*0.45+phase));
    float emission = exp(-cell.z*13.0)*wave*wave;
    // Store a warped light column and its drift with the emitting fracture.
    float shear = 0.51*sin(2.18*p.x+1.17*p.y+phase)+0.23*sin(5.2*p.y-3.0*phase);
    float streak = 0.5+0.5*sin(13.6*p.x-6.3*p.y+shear*4.2+3.0*phase);
    float shaft = wave*exp(-cell.z*4.7)*streak*streak;
    return vec4(h,emission,shaft,shear);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
