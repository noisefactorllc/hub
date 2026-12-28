#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float orbit;
uniform float track;
uniform float altitude;
uniform float starlight;
uniform float lamps;
uniform float brass;
uniform float polish;
uniform float motes;
uniform sampler2D worldTex;
uniform sampler2D glowTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

vec3 acesFilm(vec3 x) {
    return clamp((x * (2.51 * x + vec3(0.03))) / (x * (2.43 * x + vec3(0.59)) + vec3(0.14)), vec3(0.0), vec3(1.0));
}

vec4 draw(vec2 uv) {
    ivec2 size = ivec2(textureSize(glowTex,0));
    vec3 col = texelFetch(worldTex,ivec2(uv*resolution),0).rgb;
    vec3 spread = vec3(0.0);
    for (int i = 0; i<12; i++) {
        float a = float(i)*2.399963;
        float r = (0.71+float(i*i)*0.061)*resolution.y/720.0;
        ivec2 px = clamp(ivec2(uv*vec2(size)+vec2(cos(a),sin(a))*r),ivec2(0),size-ivec2(1));
        spread += texelFetch(glowTex,px,0).rgb;
    }
    col += spread*(0.006+0.011*lamps);
    col = pow(acesFilm(col*1.08),vec3(0.454545));
    float luma = dot(col,vec3(0.2126,0.7152,0.0722));
    vec3 tint = mix(vec3(0.95,0.97,1.04),vec3(1.04,0.99,0.92),smoothstep(0.20,0.80,luma));
    return vec4(clamp(col*mix(vec3(1.0),tint,0.5+0.35*starlight),vec3(0.0),vec3(1.0)),1.0);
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
