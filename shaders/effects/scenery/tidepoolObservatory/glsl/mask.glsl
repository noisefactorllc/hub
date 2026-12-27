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
uniform float revolve;
uniform float tide;
uniform float basalt;
uniform float rain;
uniform float patina;
uniform float ember;
uniform float storm;
uniform sampler2D reefTex;
out vec4 fragColor;

float tauTime() { return 6.28318530718*fract(time); }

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

float brassView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = tauTime();
    return vec3(1.671*(travel-0.5)+0.091*cos(2.0*t),0.641+0.417*altitude+0.037*sin(2.0*t),1.191*(approach-0.5));
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.85);
    // Pass to the seaward side of the instrument at low altitude.
    // Allow the lens to cross the rings only once it clears the finial.
    float rise = max(0.0,eye.y-3.71);
    eye.y = max(0.51,min(3.71,eye.y)+rise/(1.0+rise/15.0));
    float above = smoothstep(4.79,6.71,eye.y);
    float xRun = max(0.0,abs(eye.x)-0.99);
    float reach = mix(4.01,1.31+6.0*above,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(abs(eye.x),0.99)+xRun/(1.0+xRun/reach));
    float freeLane = max(above,1.0-smoothstep(-1.93,-0.73,eye.x));
    float zRun = max(0.0,abs(eye.z)-0.91);
    float channel = mix(7.09,4.09+7.0*freeLane,step(0.0,eye.z));
    eye.z = sign(eye.z)*(min(abs(eye.z),0.91)+zRun/(1.0+zRun/channel));
    return eye;
}

vec4 draw(vec2 pixel) {
    int groupId = int(pixel.x)/52;
    if (groupId>=14 && brassView()<=0.0) { return vec4(0.0); }
    vec2 q = floor(pixel)-vec2(52.0*float(groupId),0.0);
    vec2 lo = q/vec2(26.0,21.0)-vec2(1.0);
    vec2 hi = lo+vec2(1.0)/vec2(26.0,21.0);
    vec2 l = vec2(1.0)-abs(lo);
    vec2 h = vec2(1.0)-abs(hi);
    vec3 eye = camera();
    vec4 words = vec4(0.0);
    for (int i = 0; i<4; i++) {
        uint bits = 0u;
        for (int j = 0; j<20; j++) {
            int k = 80*groupId+20*i+j;
            vec3 p = texelFetch(reefTex,ivec2(k,0),0).xyz-eye;
            vec3 e = texelFetch(reefTex,ivec2(k,2),0).xyz;
            // Fold only the bound. The exact signed interval is tested
            // against the scene before solving a shell or blade intersection.
            p.z = abs(p.z);
            vec2 nearL = (p.xy+e.xy)*l-p.z*lo+abs(lo)*e.z;
            vec2 nearR = p.z*hi-(p.xy-e.xy)*h+abs(hi)*e.z;
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))>=-0.001) { bits=bits|(1u<<uint(j)); }
        }
        words[i]=float(bits);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
