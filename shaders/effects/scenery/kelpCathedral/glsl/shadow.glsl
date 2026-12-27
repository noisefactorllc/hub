#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float surge;
uniform float altitude;
uniform float sunrays;
uniform float kelpGlow;
uniform float clarity;
uniform float school;
uniform float plankton;
uniform sampler2D selectTex;
uniform sampler2D maskTex;
uniform sampler2D branchTex;
out vec4 fragColor;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }
int firstBit(uint mask) {
    return int(floatBitsToUint(float(mask&(~mask+1u)))>>23u)-127;
}
// Accumulate optical depth at successive heights. Filter the projected
// width in world units to represent the finite incoming cone of light.
vec4 shadeHalf(vec2 q, vec2 axis, float a, float b, float width) {
    float u = sat(dot(axis,q)/max(0.000001,dot(axis,axis)));
    vec2 v = (q-axis*u)/width;
    float density = sq(sat(1.0-dot(v,v)));
    float h = mix(a,b,u);
    return density*clamp(vec4(0.411*h+0.17)-vec4(0.0,1.0,2.0,3.0),vec4(0.0),vec4(1.0));
}
vec4 draw(vec2 pixel) {
    vec2 center = vec2(pixel.x,pixel.y-1.0)/16.0;
    center.y = wrapMod(center.y,24.0);
    ivec2 tile = ivec2(min(vec2(95.0,71.0),floor(center*vec2(5.333333333,3.0))))+ivec2(0,72);
    vec2 p = center-vec2(9.0,0.0);
    vec4 groups = texelFetch(selectTex,tile,0);
    vec4 optical = vec4(0.0);
    for (int k = 0; k<4; k++) {
        uint pages = uint(groups[k]);
        for (int i = 0; i<24; i++) {
            if (pages==0u) { break; }
            int page = firstBit(pages);
            pages = pages&(pages-1u);
            uint word = uint(texelFetch(maskTex,tile+ivec2(96*page,0),0)[k]);
            for (int j = 0; j<24; j++) {
                if (word==0u) { break; }
                int id = page*96+k*24+firstBit(word);
                word = word&(word-1u);
                vec4 a = texelFetch(branchTex,ivec2(id,2),0);
                vec4 b = texelFetch(branchTex,ivec2(id,3),0);
                vec4 h = texelFetch(branchTex,ivec2(id,4),0);
                vec2 d = p-a.xy;
                d.y = wrapMod(d.y+12.0,24.0)-12.0;
                vec4 front = shadeHalf(d,a.zw,h.x,h.y,b.z);
                vec4 back = shadeHalf(d-a.zw,b.xy-a.zw,h.y,h.z,b.z*0.81);
                optical += b.w*max(front,back);
            }
        }
    }
    return optical;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
