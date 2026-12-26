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
uniform highp sampler2D poseTex;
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

// Clip the hull, including the kernel fan, against the eye plane.
// A nearby stem can still lie entirely outside the film.
vec4 closeUp(vec3 a, vec3 b, vec3 c, float radius) {
    vec3 lo = min(a,min(b,c))-vec3(radius);
    vec3 hi = max(a,max(b,c))+vec3(radius);
    if (hi.z<0.0001) { return vec4(100.0,100.0,-100.0,-100.0); }
    float z = max(0.0001,lo.z);
    vec2 lower = min(lo.xy/z,lo.xy/hi.z);
    vec2 upper = max(hi.xy/z,hi.xy/hi.z);
    return vec4(lower-vec2(0.013),upper+vec2(0.013));
}

// Project the control hull into ray slope coordinates. All stems lean
// into the wind independently, so bounds follow their live endpoints.
vec4 draw(vec2 pixel) {
    int i = int(pixel.y);
    vec3 eye = camera();
    vec4 a = texelFetch(poseTex,ivec2(0,i),0);
    vec3 b = texelFetch(poseTex,ivec2(1,i),0).xyz-eye;
    vec3 c = texelFetch(poseTex,ivec2(2,i),0).xyz-eye;
    vec3 p = rigFrame(a.xyz-eye);
    b = rigFrame(b);
    c = rigFrame(c);
    float z = min(p.z,min(b.z,c.z));
    float r = 1.18*a.w;
    if (i%4==1) { r = 4.93*a.w; }
    if (rigChanged()) { r *= max(1.0,1.0/rigFov()); }
    if (z<0.11) { return closeUp(p,b,c,r); }
    vec2 l = min(min(p.xy/p.z,b.xy/b.z),c.xy/c.z);
    vec2 h = max(max(p.xy/p.z,b.xy/b.z),c.xy/c.z);
    float pad = a.w;
    if (rigChanged()) { pad *= max(1.0,1.0/rigFov()); }
    if (i%4==1) {
        // A sphere large enough for a whole foreground awn overfills
        // the tile set. Project its moving end points explicitly.
        int head = i/4;
        if (head>=240) { head -= 172; }
        if (i<273 || (i>=960 && i<1248)) {
            for (int j = 0; j<72; j++) {
                for (int k = 0; k<3; k++) {
                    if (k==2 && head>=12 && head<68) { continue; }
                    vec3 seed = texelFetch(grainsTex,ivec2(3*j+k,head),0).xyz-eye;
                    seed = rigFrame(seed);
                    if (seed.z<=0.11) { return closeUp(p,b,c,r); }
                    l = min(l,seed.xy/seed.z);
                    h = max(h,seed.xy/seed.z);
                    z = min(z,seed.z);
                }
            }
        } else if (rigChanged()) { pad *= 1.87; }
        else { pad *= 1.42; }
    }
    if (i%4>=2) { pad *= 1.17; }
    vec2 extra = vec2(0.0035)+(vec2(1.0)+max(abs(h),abs(l)))*(pad/max(0.0001,z-pad));
    if (rigChanged()) { extra += vec2(0.012); }
    return vec4(l-extra,h+extra);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
