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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float heave;
uniform float wash;
uniform sampler2D arcTex;
out vec4 fragColor;

float phaseAngle() { return fract(time)*6.28318530718; }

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

float almanacView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = phaseAngle();
    return vec3(1.61*(travel-0.05)+0.107*sin(t),2.271+0.681*(altitude-0.37)+0.051*sin(3.0*t),2.371*(approach-0.5));
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0);
    // Limit the dolly to the mapped inlet, easing out toward its margins.
    float xRun = max(0.0,abs(eye.x)-1.71);
    float zRun = max(0.0,abs(eye.z)-1.37);
    float xLimit = mix(9.29,10.29,step(0.0,eye.x));
    float zLimit = mix(14.63,11.63,step(0.0,eye.z));
    eye.x = sign(eye.x)*(min(1.71,abs(eye.x))+xRun/(1.0+xRun/xLimit));
    eye.z = sign(eye.z)*(min(1.37,abs(eye.z))+zRun/(1.0+zRun/zLimit));
    float lift = max(0.0,eye.y-4.1);
    float tide = 1.61+0.85*smoothstep(2.0,4.0,abs(eye.z));
    float inland = max(0.0,-eye.x-0.36);
    float shelf = 1.71+0.61*inland+2.43*smoothstep(0.21,3.31,inland)+min(2.93,0.59*max(0.0,inland-1.4));
    float reef = 4.7*smoothstep(3.71,6.13,eye.x)*smoothstep(5.3,8.7,-eye.z);
    float ridge = max(shelf,reef);
    ridge = max(ridge,14.0*smoothstep(7.31,9.0,-eye.x)*smoothstep(9.31,11.5,eye.z));
    eye.y = max(max(tide,ridge),min(eye.y,4.1)+lift/(1.0+lift/27.9));
    return eye;
}


// Group the signed directions into cube faces. A bead touching a face
// boundary contributes to both bounds, including its defocused halo.
vec4 draw(vec2 pixel) {
    int j = int(pixel.x);
    int face = int(pixel.y);
    vec3 eye = camera();
    vec2 lo = vec2(3.0);
    vec2 hi = vec2(-3.0);
    float pixelSize = 0.691/min(resolution.y,resolution.x*1.19);
    float focal = 7.0*focus+1.811;
    for (int i = 0; i<32; i++) {
        vec4 drop = texelFetch(arcTex,ivec2(i,j),0);
        if (drop.w<=0.00001) { continue; }
        vec3 rel = drop.xyz-eye;
        float reach = length(rel);
        float blur = 0.0021*max(focal,abs(reach-focal));
        float pad = drop.w+blur+pixelSize*reach+0.00001;
        vec3 p = rel;
        if (face%3==1) { p=rel.yzx; }
        if (face%3==2) { p=rel.zxy; }
        if (face>=3) { p.z=-p.z; }
        if (p.z+pad<=0.0 || max(abs(p.x),abs(p.y))>p.z+2.0*pad) { continue; }
        if (p.z<=pad) { return vec4(-1.0,-1.0,1.0,1.0); }
        vec2 centre = p.xy/p.z;
        vec2 size = (vec2(1.0)+abs(centre))*pad/(p.z-pad)+vec2(0.0001);
        lo = min(lo,max(vec2(-1.0),centre-size));
        hi = max(hi,min(vec2(1.0),centre+size));
    }
    return vec4(lo,hi);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
