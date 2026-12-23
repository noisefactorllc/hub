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
uniform float curl;
uniform float pulse;
uniform sampler2D poseTex;
out vec4 fragColor;

float sat(float a) { return clamp(a,0.0,1.0); }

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

mat3 vaultAxes() {
    float t = 6.28318530718*fract(time);
    float pitch = -0.117+0.037*(approach-0.5);
    float yaw = 0.121+0.081*sin(t+0.352);
    float roll = 0.021*cos(2.0*t+0.21);
    vec3 forward = vec3(-sin(yaw)*cos(pitch),-sin(pitch),cos(yaw)*cos(pitch));
    vec3 right = vec3(cos(yaw),0.0,sin(yaw));
    vec3 up = cross(forward,right);
    return mat3(cos(roll)*right+sin(roll)*up,cos(roll)*up-sin(roll)*right,forward);
}

vec3 camera() {
    float t = 6.28318530718*fract(time);
    vec3 eye = vec3(0.721*(travel-0.5)+0.13*cos(t),0.626+0.610*altitude+0.097*sin(2.0*t),1.71*(approach-0.5));
    if (rigChanged()) {
        mat3 axes = vaultAxes();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],1.85);
    }
    return eye;
}

// Intersect a scan plane with the articulated fibers. The bottom half
// is viewed from the reflected eye. Store the tangent for subrow coverage.
// Compress grazing angles into the same rows used by the moving lamp grid.
float slopeOf(float row) {
    if (!rigChanged()) { return row/128.0-0.5; }
    float s = row/128.0-1.0;
    return s/(1.0-abs(s));
}
float rowOf(float slope) {
    if (!rigChanged()) { return (slope+0.5)*128.0; }
    return (slope/(1.0+abs(slope))+1.0)*128.0;
}
vec2 lampAxis(vec3 eye) {
    if (!rigChanged() || eye.z<4.5) { return vec2(0.0,1.0); }
    mat3 a = vaultAxes();
    return normalize(rigDirection(a[2],a[0],a[1],a[2]).xz+vec2(0.0,0.00001));
}
vec3 lampFrame(vec3 p, vec2 axis) {
    return vec3(p.x*axis.y-p.z*axis.x,p.y,p.x*axis.x+p.z*axis.y);
}

vec4 draw(vec2 pixel) {
    int strand = int(pixel.x);
    vec3 eye = camera();
    float row = pixel.y;
    if (row>=256.0) { row -= 256.0; eye.y = -eye.y; }
    float y = slopeOf(row);
    vec2 axis = lampAxis(eye);
    vec3 a = lampFrame(texelFetch(poseTex,ivec2(0,strand),0).xyz-eye,axis);
    vec3 tip = lampFrame(texelFetch(poseTex,ivec2(64,strand),0).xyz-eye,axis);
    vec3 b = tip;
    float dy = y-tip.y/tip.z;
    if (dy< -0.061*max(1.0,3.5/tip.z) || y>a.y/a.z+0.018) { return vec4(99.0,0.0,0.0,0.0); }
    int i = 0;
    for (int j = 32; j>=1; j = j/2) {
        vec3 p = lampFrame(texelFetch(poseTex,ivec2(i+j,strand),0).xyz-eye,axis);
        if (p.y>p.z*y) { a = p; i += j; }
        else { b = p; }
    }
    vec2 high = a.xy/a.z;
    vec2 low = b.xy/b.z;
    float inv = 1.0/max(0.00001,high.y-low.y);
    float tangent = (high.x-low.x)*inv;
    float f = sat((y-low.y)*inv);
    float z = 1.0/mix(1.0/b.z,1.0/a.z,f);
    float x = low.x+(y-low.y)*tangent;
    if (dy<0.0) { x = low.x; tangent = 0.0; }
    return vec4(x,tangent,z,dy);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
