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
uniform float wind;
uniform float lamps;
uniform float wetness;
uniform float twilight;
uniform float focus;
uniform float motes;
uniform highp sampler2D worldTex;
out vec4 fragColor;

// Isolate incandescent glass and its strongest reflections before exposure.
vec3 selectLight(ivec2 p) {
    ivec2 end = ivec2(textureSize(worldTex,0))-ivec2(1);
    vec3 c = texelFetch(worldTex,min(p,end),0).rgb;
    float x = max(c.r,max(c.g,c.b));
    return c*smoothstep(0.643,1.91,x);
}
vec4 draw(vec2 pixel) {
    ivec2 pos = ivec2(pixel)*4;
    vec3 light = vec3(0.0);
    for (int y = 0; y<4; y++) {
        for (int x = 0; x<4; x++) {
            light += selectLight(pos+ivec2(x,y));
        }
    }
    return vec4(light*0.0625,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
