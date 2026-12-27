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
uniform sampler2D poseTex;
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

// Tile lists for the real and reflected camera. Orthogonal box extents
// project onto each of the four tile planes separately.
vec4 draw(vec2 pixel) {
    int tree = int(pixel.x)/80;
    vec2 intervals = vec2(40.0,32.0);
    float reflected = floor(pixel.y/64.0);
    vec3 eye = camera();
    eye.y *= 1.0-2.0*reflected;
    vec2 tile = floor(pixel)-vec2(80.0*float(tree),64.0*reflected);
    vec2 lo = tile/intervals-vec2(1.0);
    vec2 hi = lo+vec2(1.0)/intervals;
    vec2 low = vec2(1.0)-abs(lo);
    vec2 high = vec2(1.0)-abs(hi);
    vec4 words = vec4(0.0);
    for (int lane = 0; lane < 4; lane++) {
        uint mask = 0u;
        for (int j = 0; j < 20; j++) {
            int k = 80*tree+20*lane+j;
            vec3 o = texelFetch(poseTex,ivec2(0,k),0).xyz-eye;
            vec4 u = texelFetch(poseTex,ivec2(1,k),0);
            vec4 v = texelFetch(poseTex,ivec2(2,k),0);
            vec4 w = texelFetch(poseTex,ivec2(3,k),0);
            vec3 r = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w;
            if (rigChanged()) {
                // Fold the full depth interval about the eye plane, even
                // when a beam extends into both ray hemispheres.
                float upper = abs(o.z)+r.z;
                float lower = max(0.0,abs(o.z)-r.z);
                o.z = (upper+lower)*0.5;
                r.z = (upper-lower)*0.5;
            }
            vec2 nearL = o.xy*low-o.z*lo+low*r.xy+abs(lo)*r.z;
            vec2 nearR = o.z*hi-o.xy*high+high*r.xy+abs(hi)*r.z;
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))> -0.011) {
                mask = mask | (1u<<uint(j));
            }
        }
        words[lane] = float(mask);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
