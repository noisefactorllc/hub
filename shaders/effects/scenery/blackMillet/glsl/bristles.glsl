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
uniform float wind;
uniform float ember;
uniform highp sampler2D grainsTex;
out vec4 fragColor;

float sq(float a) { return a*a; }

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
    if (!rigChanged()) { return 1.0; }
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigFrame(vec3 p) {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3(1.0/rigFov(),1.0/rigFov(),-1.0);
}

vec3 authoredEye() {
    float phase = 6.28318530718*fract(time);
    return vec3(0.823*(travel-0.5)+0.127*sin(phase),0.933+0.274*altitude+0.21*sq(approach),1.071*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.5);
}


// Bound each kernel and its wind-driven awn in camera slope space.
// The projected convex hull includes the tip even when the rachis folds.
vec4 draw(vec2 pixel) {
    int j = int(pixel.x)*3;
    int head = int(pixel.y);
    vec3 eye = camera();
    vec4 root = texelFetch(grainsTex,ivec2(j,head),0);
    vec3 a = rigFrame(root.xyz-eye);
    vec3 b = texelFetch(grainsTex,ivec2(j+1,head),0).xyz-eye;
    vec3 c = b;
    if (head<12 || head>=68) { c = texelFetch(grainsTex,ivec2(j+2,head),0).xyz-eye; }
    b = rigFrame(b);
    c = rigFrame(c);
    float z = min(a.z,min(b.z,c.z));
    float pad = max(0.00076,root.w);
    if (rigChanged()) { pad *= max(1.0,1.0/rigFov()); }
    if (z<pad+0.004) { return vec4(-100.0,-100.0,100.0,100.0); }
    vec2 lo = min(a.xy/a.z,min(b.xy/b.z,c.xy/c.z));
    vec2 hi = max(a.xy/a.z,max(b.xy/b.z,c.xy/c.z));
    vec2 diff = (vec2(1.0)+max(abs(lo),abs(hi)))*(0.0042+pad/(z-pad));
    if (rigChanged()) { diff += vec2(0.012); }
    return vec4(lo-diff,hi+diff);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
