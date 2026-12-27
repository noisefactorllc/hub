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
uniform float sunlight;
uniform float flowers;
uniform float wind;
uniform float clouds;
uniform float chop;
uniform sampler2D townTex;
out vec4 fragColor;

float wave() { return 6.28318530718*fract(time); }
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

float aegeanView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = wave();
    return vec3(0.791*(travel-0.5)+0.121*sin(2.0*t),1.761+0.41*(altitude-0.5)-0.17*(approach-0.5),1.57*(approach-0.5)-0.621);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.5);
    // Follow the staircase below roof height. Above the ridge the
    // view can move freely out over the harbour and across the roofs.
    float highView = smoothstep(9.41,13.37,eye.y);
    float run = max(0.0,abs(eye.z)-1.41);
    float lengthLimit = mix(9.59,5.69,step(0.0,eye.z))+12.31*highView;
    eye.z = sign(eye.z)*(min(1.41,abs(eye.z))+run/(1.0+run/lengthLimit));
    float sideRun = max(0.0,abs(eye.x)-0.52);
    float halfLane = mix(0.16,0.18,step(0.0,eye.x))+15.32*highView;
    eye.x = sign(eye.x)*(min(0.52,abs(eye.x))+sideRun/(1.0+sideRun/halfLane));
    float rise = 0.146*max(0.0,-2.38-eye.z);
    eye.y = max(1.06+rise,eye.y);
    return eye;
}
vec3 sunshine() { return normalize(vec3(-0.871,0.713,-0.239)); }

// Project the bounding boxes along sunlight. The wall, staircase and
// lower village share the same caster list in this orthographic frame.
vec4 draw(vec2 pixel) {
    int page = int(pixel.x)/96;
    vec2 q = floor(pixel)-vec2(96.0*float(page),0.0);
    vec2 lo = q*vec2(0.25,0.5)-vec2(14.0,7.0);
    vec2 hi = lo+vec2(0.25,0.5);
    if (page>=4) {
        lo = q*vec2(0.5,0.75)-vec2(24.0,48.0);
        hi = lo+vec2(0.5,0.75);
    }
    vec2 l = sunshine().yz/sunshine().x;
    vec4 words = vec4(0.0);
    for (int i = 0; i<4; i++) {
        uint bits = 0u;
        for (int j = 0; j<20; j++) {
            int k = 80*page+20*i+j;
            vec3 p = texelFetch(townTex,ivec2(k,0),0).xyz+camera();
            vec3 e = texelFetch(townTex,ivec2(k,1),0).xyz;
            vec2 mid = p.yz-p.x*l;
            vec2 radius = e.yz+e.x*abs(l)+vec2(0.011);
            vec2 dist = min(mid+radius-lo,hi-mid+radius);
            if (min(dist.x,dist.y)>0.0) { bits=bits|(1u<<uint(j)); }
        }
        words[i] = float(bits);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
