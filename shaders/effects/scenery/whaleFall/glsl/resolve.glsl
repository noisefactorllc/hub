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
uniform float erosion;
uniform float vents;
uniform float current;
uniform float plumes;
uniform float sunlight;
uniform float focus;
uniform float snow;
uniform sampler2D reliefTex;
in vec2 v_texCoord;
out vec4 fragColor;

// Reconstruct radiance in pixel centers without interpolating the depth
// used for individual snow flurries. Preserve small high-contrast flecks.
vec4 draw(vec2 uv) {
    ivec2 dims = ivec2(textureSize(reliefTex,0));
    vec2 p = clamp(uv*vec2(dims)-vec2(0.5),vec2(0.0),vec2(dims)-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 ll = texelFetch(reliefTex,a,0);
    vec4 lr = texelFetch(reliefTex,a+ivec2(1,0),0);
    vec4 ul = texelFetch(reliefTex,a+ivec2(0,1),0);
    vec4 ur = texelFetch(reliefTex,a+ivec2(1),0);
    float nearRow = mix(ll.w,lr.w,step(0.5,f.x));
    float farRow = mix(ul.w,ur.w,step(0.5,f.x));
    float depth = mix(nearRow,farRow,step(0.5,f.y));
    vec2 w = mix(f,f*f*(vec2(3.0)-2.0*f),0.37);
    vec3 color = mix(mix(ll.rgb,lr.rgb,w.x),mix(ul.rgb,ur.rgb,w.x),w.y);
    return vec4(color,depth);
}

void main() { fragColor = draw(v_texCoord); }
