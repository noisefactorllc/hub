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
uniform float incline;
uniform float lift;
uniform sampler2D poseTex;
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

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 shotEye() {
    return vec3(2.717*(travel-0.5),2.719+0.93*(altitude-0.5),2.19*(approach-0.5));
}
vec3 camera() {
    vec3 origin = shotEye();
    if (!rigChanged()) { return origin; }
    vec3 shift = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.7);
    vec3 span = vec3(2.22,4.13,7.3)-origin;
    if (shift.x<0.0) { span.x = origin.x+2.22; }
    if (shift.y<0.0) { span.y = origin.y-1.45; }
    if (shift.z<0.0) { span.z = origin.z+9.3; }
    vec3 scaled = shift/span;
    return origin+shift/sqrt(vec3(1.0)+scaled*scaled);
}
vec3 sun() { return vec3(-0.213,1.0,0.171); }
vec2 projectSun(vec3 p) {
    return (p.xz-p.y*sun().xz-vec2(0.0,14.31))/12.0;
}
// Tight projected hull rectangles for both direct and shadow rays.
vec4 draw(vec2 pixel) {
    int i = int(pixel.y);
    vec3 p = texelFetch(poseTex,ivec2(0,i),0).xyz;
    vec4 a = texelFetch(poseTex,ivec2(1,i),0);
    vec4 b = texelFetch(poseTex,ivec2(2,i),0);
    vec4 c = texelFetch(poseTex,ivec2(3,i),0);
    vec2 lo = vec2(71.0);
    vec2 hi = vec2(-71.0);
    if (pixel.x<1.0 && rigChanged()) {
        // A box crossing the eye plane can span the entire folded projection.
        if (abs(p.z-camera().z)<=abs(a.z)*a.w+abs(b.z)*b.w+abs(c.z)*c.w) {
            return vec4(-1.0,-1.0,1.0,1.0);
        }
    }
    for (int j = 0; j<8; j++) {
        vec3 signCorner = vec3(float(j%2),float((j/2)%2),float(j/4))*2.0-vec3(1.0);
        vec3 world = p+signCorner.x*a.xyz*a.w+signCorner.y*b.xyz*b.w+signCorner.z*c.xyz*c.w;
        vec3 q = world-camera();
        vec2 s = q.xy/(abs(q.xy)+vec2(max(0.001,abs(q.z))));
        if (pixel.x>1.0) { s = projectSun(world); }
        lo = min(s,lo);
        hi = max(s,hi);
    }
    return vec4(lo-vec2(0.00031),hi+vec2(0.00031));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
