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
uniform float turquoise;
uniform float sunlight;
uniform float focus;
uniform float motes;
uniform sampler2D rigTex;
out vec4 fragColor;

float phase() { return fract(time)*6.28318530718; }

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

float goldView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotEye() {
    float t = phase();
    return vec3(-1.111+0.779*(travel-0.5),1.277+0.319*(altitude-0.5),1.017*(approach-0.5)-0.371+0.111*sin(t*2.0));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0);
    // Walk along the pool between the inner walls. Give the piers and
    // their stepped capitals room where the camera crosses the landing.
    if (eye.z>11.0) { eye.z = 11.0+4.0*(eye.z-11.0)/(eye.z-7.0); }
    if (eye.z< -4.0) { eye.z = -4.0+3.0*(eye.z+4.0)/(-1.0-eye.z); }
    float leftPier = 1.0-smoothstep(0.53,1.8,abs(eye.z-3.127));
    float rightPier = 1.0-smoothstep(0.65,2.2,abs(eye.z-4.931));
    float upper = smoothstep(2.41,3.03,eye.y);
    float limitX = 3.88;
    if (eye.x<0.0) { limitX -= (0.62+0.64*upper)*leftPier; }
    else { limitX -= (2.39+0.57*upper)*rightPier; }
    float overX = max(0.0,abs(eye.x)-limitX+0.61);
    eye.x = sign(eye.x)*(min(abs(eye.x),limitX-0.61)+0.61*overX/(0.61+overX));
    float landing = (1.0-smoothstep(1.68,2.59,abs(eye.z-2.941)))*(1.0-smoothstep(0.85,1.36,eye.x));
    float plinth = (1.0-smoothstep(0.751,1.56,abs(eye.z-4.931)))*smoothstep(1.03,1.61,eye.x);
    float floorY = 0.213+1.21*max(landing,plinth);
    if (eye.y<floorY+0.19) { eye.y = floorY+0.0361/(floorY+0.38-eye.y); }
    if (eye.y>9.0) { eye.y = 9.0+5.0*(eye.y-9.0)/(eye.y-4.0); }
    return eye;
}

vec4 draw(vec2 pixel) {
    int tree = int(pixel.x)/56;
    vec2 intervals = vec2(28.0,23.0);
    float reflected = floor(pixel.y/46.0);
    vec3 eye = camera();
    eye.y *= 1.0-2.0*reflected;
    vec2 tile = floor(pixel)-vec2(56.0*float(tree),46.0*reflected);
    vec2 lo = tile/intervals-vec2(1.0);
    vec2 hi = lo+vec2(1.0)/intervals;
    vec2 low = vec2(1.0)-abs(lo);
    vec2 high = vec2(1.0)-abs(hi);
    int face = 0;
    if (rigChanged()) {
        // Cube faces keep the side walls and the vertical rays finite.
        // The reflected eye occupies the same layout in the lower bank.
        vec2 size = vec2(18.0,23.0);
        vec2 panel = floor(tile/size);
        if (panel.x>=3.0) { return vec4(0.0); }
        face = int(panel.x)+3*int(panel.y);
        lo = 2.0*(tile-panel*size)/size-vec2(1.0);
        hi = lo+vec2(2.0)/size;
        low = vec2(1.0);
        high = vec2(1.0);
    }
    vec2 h = sqrt(high*high+hi*hi);
    vec2 l = sqrt(low*low+lo*lo);
    vec4 words = vec4(0.0);
    for (int lane = 0; lane < 4; lane++) {
        uint mask = 0u;
        for (int j = 0; j < 20; j++) {
            int k = 20*lane+j;
            vec4 a = texelFetch(rigTex,ivec2(k,2*tree),0);
            vec4 b = texelFetch(rigTex,ivec2(k,2*tree+1),0);
            a -= vec4(eye,0.0);
            b -= vec4(eye,0.0);
            if (rigChanged()) {
                if (face>=4) { a = a.xzyw; b = b.xzyw; }
                else if (face>=2) { a = a.zyxw; b = b.zyxw; }
                if (face%2==1) { a.z = -a.z; b.z = -b.z; }
            }
            if (max(a.z+a.w,b.z+b.w)<0.0 || min(a.z-a.w,b.z-b.w)>91.0) { continue; }
            vec2 nearL = max(a.xy*low-a.z*lo+l*a.w,b.xy*low-b.z*lo+l*b.w);
            vec2 nearR = max(a.z*hi-a.xy*high+h*a.w,b.z*hi-b.xy*high+h*b.w);
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))> -0.021) {
                mask = mask | (1u<<uint(j));
            }
        }
        words[lane] = float(mask);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
