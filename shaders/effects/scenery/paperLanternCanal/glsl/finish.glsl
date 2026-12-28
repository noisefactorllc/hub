#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float sway;
uniform float altitude;
uniform float lanterns;
uniform float twilight;
uniform float ripples;
uniform float mist;
uniform float windows;
uniform sampler2D worldTex;
uniform sampler2D glowTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

vec4 draw(vec2 uv) {
    vec4 rgb = texelFetch(worldTex,ivec2(uv*vec2(textureSize(worldTex,0))),0);
    vec2 size = vec2(textureSize(glowTex,0));
    vec2 xy = clamp(uv*size-vec2(0.5),vec2(0.0),size-vec2(1.001));
    ivec2 k = ivec2(xy);
    vec2 f = fract(xy);
    vec3 a = mix(texelFetch(glowTex,k,0).rgb,texelFetch(glowTex,k+ivec2(1,0),0).rgb,f.x);
    vec3 b = mix(texelFetch(glowTex,k+ivec2(0,1),0).rgb,texelFetch(glowTex,k+ivec2(1),0).rgb,f.x);
    vec3 x = rgb.rgb+mix(a,b,f.y)*(0.131+0.232*lanterns);
    float y = dot(x,vec3(0.231,0.677,0.092));
    x = mix(x,vec3(y),0.16*smoothstep(1.01,6.1,y));
    vec3 film = x*(2.51*x+vec3(0.03))/(x*(2.43*x+vec3(0.59))+vec3(0.14));
    vec3 filmic = pow(clamp(film,vec3(0.0),vec3(1.0)),vec3(0.459));
    return vec4(filmic,1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(v_texCoord)); }
