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
uniform float sunrise;
uniform float eruption;
uniform float wind;
uniform float steam;
uniform float frost;
uniform float clarity;
uniform float ripples;
uniform float flurries;
uniform float focus;
uniform sampler2D densityTex;
out vec4 fragColor;

ivec2 voxel(ivec2 p, int z) {
    return clamp(p,ivec2(0),ivec2(159,63))+ivec2(160*(z%8),64*(z/8));
}
vec2 transport(ivec2 p, int z) {
    vec3 cloud = texelFetch(densityTex,voxel(p,z),0).xyz;
    if (cloud.x <= 0.0) { return vec2(0.0); }
    float shadow = 0.0;
    for (int i = 1; i <= 6; i++) {
        if (z+i > 47) { break; }
        ivec2 stepSun = ivec2(round(vec2(-1.36,0.45+0.48*sunrise)*float(i)));
        shadow += texelFetch(densityTex,voxel(p+stepSun,z+i),0).x;
    }
    float light = (0.16+0.84*exp(-0.74*shadow))*(0.63+0.29*cloud.y+0.24*cloud.z);
    return vec2(cloud.x,cloud.x*light);
}
// Pack the next depth into the same texel as the current slice.
vec4 draw(vec2 px) {
    ivec2 tile = ivec2(px/vec2(160.0,64.0));
    int z = tile.x+tile.y*8;
    ivec2 p = ivec2(px)-tile*ivec2(160,64);
    return vec4(transport(p,z),transport(p,min(47,z+1)));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
