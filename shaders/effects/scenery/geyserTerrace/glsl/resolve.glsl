#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float steam;
uniform float minerals;
uniform float turquoise;
uniform float sunlight;
uniform float warmth;
uniform sampler2D landTex;
uniform sampler2D hazeTex;
in vec2 v_texCoord;
out vec4 fragColor;

// Integrate radiance and transmittance separately from the crisp
// geometry. Use the sampled depths to reject taps across a raised rim.
vec4 draw(vec2 uv) {
    ivec2 size = ivec2(textureSize(landTex,0));
    ivec2 low = ivec2(textureSize(hazeTex,0));
    ivec2 idx = clamp(ivec2(uv*vec2(size)),ivec2(0),size-ivec2(1));
    vec4 surface = texelFetch(landTex,idx,0);
    if (surface.a <= 3.4) { return surface; }
    vec2 q = uv*vec2(low)-vec2(0.5);
    vec2 f = fract(q);
    float depth = min(surface.a,28.1);
    vec4 sum = vec4(0.0);
    float weight = 0.0;
    for (int j = 0; j < 2; j++) {
        for (int i = 0; i < 2; i++) {
            ivec2 at = clamp(ivec2(floor(q))+ivec2(i,j),ivec2(0),low-ivec2(1));
            vec2 src = (vec2(at)+vec2(0.5))*vec2(size)/vec2(low);
            ivec2 id = min(ivec2(src+vec2(0.0008)),size-ivec2(1));
            float z = min(texelFetch(landTex,id,0).a,28.1);
            float s = (depth-z)/max(0.24,depth*0.13);
            vec2 k = vec2(1.0)-abs(vec2(float(i),float(j))-f);
            float w = k.x*k.y/(1.0+s*s);
            sum += texelFetch(hazeTex,at,0)*w;
            weight += w;
        }
    }
    vec4 veil = sum/max(0.000001,weight);
    float coverage = smoothstep(0.002,0.043,weight);
    vec3 result = mix(surface.rgb,veil.rgb+veil.a*surface.rgb,coverage);
    return vec4(result,surface.a);
}

void main() { fragColor = draw(v_texCoord); }
