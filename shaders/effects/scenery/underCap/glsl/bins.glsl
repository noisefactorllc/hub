#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float filaments;
uniform float fluting;
uniform float spread;
uniform float undulation;
uniform float transmission;
uniform float dew;
uniform float veil;
uniform float focus;
uniform float aperture;
uniform float drift;
uniform sampler2D beadsTex;
out vec4 fragColor;

float phase() { return 6.28318530718*fract(time); }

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

float sporeView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = phase();
    float z = (approach-0.5)*1.131;
    return vec3(-0.133+0.761*(travel-0.5)+0.117*sin(2.0*t),0.611+0.381*altitude-0.091*cos(t),z);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    eye = clamp(eye,vec3(-4.0,0.3,-9.0),vec3(4.0,9.0,9.0));
    // Follow the stream banks and the moss cushion around the main stalk.
    float z = eye.z;
    float channel = -0.67+0.331*sin(z*1.471-2.311)+0.159*cos(z*3.319+0.197)+0.151*sin(z*0.473);
    float bank = abs(eye.x-channel)-0.093-0.077*sin(3.137*z)-0.091*cos(1.731*z);
    vec2 mound = (eye.xz-vec2(1.61,4.43))*vec2(1.091,1.37);
    float floorY = 0.66+0.481*smoothstep(-0.26,1.211,bank)
        +0.147*sin(1.317*z)*smoothstep(-0.131,1.711,bank)
        +0.19*exp(-dot(mound,mound))
        -0.471*(1.0-smoothstep(0.93,2.47,z)-smoothstep(1.071,2.84,-z));
    eye.y = mix(eye.y,max(eye.y,floorY),sporeView());
    return eye;
}

// A signed cube chart bounds each projected sphere against the tiles
// on every face it touches. Each word retains the original bead order.
vec4 draw(vec2 pixel) {
    int group = int(pixel.x)/72;
    if (group>=3 && sporeView()<=0.0) { return vec4(0.0); }
    int face = (int(pixel.x)/24)%3;
    vec2 tile = (pixel-vec2(24.0*floor(pixel.x/24.0),24.0*floor(pixel.y/24.0)))/12.0-vec2(1.0);
    vec3 eye = camera();
    vec4 packedWords = vec4(0.0);
    for (int c = 0; c < 4; c++) {
        uint bits = 0u;
        for (int j = 0; j < 14; j++) {
            int i = 56*group+14*c+j;
            vec4 bead = texelFetch(beadsTex,ivec2(i,0),0);
            vec3 v = bead.xyz-eye;
            if (face==1) { v=v.yzx; }
            if (face==2) { v=v.zxy; }
            if (pixel.y>=24.0) { v.z=-v.z; }
            if (v.z+bead.w<=0.0) { continue; }
            vec2 delta = abs(v.xy-v.z*tile);
            if (max(delta.x,delta.y)<=abs(v.z)/24.0+2.001*bead.w+0.00001) {
                bits = bits | (1u<<uint(j));
            }
        }
        packedWords[c] = float(bits);
    }
    return packedWords;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
