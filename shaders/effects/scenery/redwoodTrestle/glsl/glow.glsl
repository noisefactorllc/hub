#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
uniform sampler2D worldTex;
uniform vec2 resolution;
uniform float sunbeams;
uniform float warmth;
in vec2 v_texCoord;
out vec4 fragColor;

vec3 softWorld(vec2 coord) {
    ivec2 size = ivec2(textureSize(worldTex,0));
    vec2 grid = clamp(coord*vec2(size)-vec2(0.5),vec2(0.0),vec2(size)-vec2(1.0));
    ivec2 p = ivec2(grid);
    ivec2 q = min(p+ivec2(1),size-ivec2(1));
    vec2 w = fract(grid);
    vec3 lo = mix(texelFetch(worldTex,p,0).rgb,texelFetch(worldTex,ivec2(q.x,p.y),0).rgb,w.x);
    vec3 hi = mix(texelFetch(worldTex,ivec2(p.x,q.y),0).rgb,texelFetch(worldTex,q,0).rgb,w.x);
    return mix(lo,hi,w.y);
}

vec3 softThresh(vec3 c, float th) {
    float l = max(c.r, max(c.g, c.b));
    return max(c - vec3(th * 0.74), vec3(0.0)) * smoothstep(th, th + 0.58, l);
}

void main() {
    vec2 uv = v_texCoord;
    vec2 px = 1.0 / max(resolution, vec2(1.0));
    float th = mix(1.06, 0.88, clamp(sunbeams, 0.0, 1.0));
    vec3 acc = vec3(0.0);
    float wSum = 0.0;
    for (int j = -2; j <= 2; j++) {
        for (int i = -2; i <= 2; i++) {
            vec2 off = vec2(float(i), float(j)) * px * 3.0;
            float w = exp(-0.22 * float(i * i + j * j));
            vec3 s = softWorld(clamp(uv + off, vec2(0.001), vec2(0.999)));
            acc += softThresh(s, th) * w;
            wSum += w;
        }
    }
    vec3 glow = acc / max(wSum, 0.0001);
    vec3 tint = mix(vec3(0.96, 1.02, 0.94), vec3(1.12, 0.98, 0.76), clamp(warmth, 0.0, 1.0) * 0.65);
    fragColor = vec4(glow * tint, 1.0);
}
