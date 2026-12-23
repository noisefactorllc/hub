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
uniform float rift;
uniform float sunHeight;
uniform float dust;
uniform float wind;
uniform float ash;
uniform float unfold;
uniform float upheaval;
uniform float particles;
uniform float focus;
uniform float aperture;
uniform sampler2D sceneTex;
in vec2 v_texCoord;
out vec4 fragColor;

// Only transmitted light reaches the lens. Prefilter it before diffusion.
vec4 draw(vec2 uv) {
    ivec2 dims = ivec2(textureSize(sceneTex,0));
    vec2 pos = uv*vec2(dims);
    vec3 sum = vec3(0.0);
    for (int j = -4; j <= 3; j++) {
        for (int i = -4; i <= 3; i++) {
            vec2 q = pos+vec2(0.5)+vec2(float(i),float(j));
            vec3 c = texelFetch(sceneTex,clamp(ivec2(q),ivec2(0),dims-ivec2(1)),0).rgb;
            float energy = dot(c,vec3(0.33,0.52,0.15));
            sum += c*smoothstep(0.48,3.5,energy);
        }
    }
    return vec4(sum/64.0,1.0);
}

void main() { fragColor = draw(v_texCoord); }
