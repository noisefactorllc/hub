#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform sampler2D worldTex;
uniform sampler2D glowTex;
uniform vec2 resolution;
uniform float lanterns;
uniform float cobalt;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

vec3 acesFilm(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}


// Opposing depth slopes cancel on a flat facade and accumulate in
// reveals, under tiled eaves and where pottery meets stone.
float obscurance(vec2 uv, float depth) {
    float sum = 0.0;
    float r = clamp(0.079*min(resolution.x*1.32,resolution.y)/max(0.21,depth),2.0,22.0);
    vec2 spoke = vec2(0.942,0.335);
    for (int j = 0; j<8; j++) {
        float pixels = 1.0+r*(0.089+0.11*float(j));
        vec2 span = floor(spoke*pixels+vec2(0.5));
        vec2 shift = span/resolution;
        float a = textureLod(worldTex,uv-shift,0.0).a;
        float b = textureLod(worldTex,uv+shift,0.0).a;
        vec2 delta = vec2(depth)-vec2(a,b);
        float len = depth*length(span)/min(resolution.x*1.32,resolution.y);
        vec2 slope = delta*inversesqrt(delta*delta+vec2(1.31*len*len+0.000003));
        vec2 weight = vec2(1.0)-smoothstep(vec2(0.097),vec2(0.49),abs(delta));
        float factor = slope.x*weight.x+slope.y*weight.y;
        sum += clamp(factor-0.11,0.0,1.71);
        spoke = vec2(0.36236*spoke.x-0.93204*spoke.y,0.93204*spoke.x+0.36236*spoke.y);
    }
    return exp(-sum*0.094);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() {
    vec2 uv = v_texCoord;
    vec2 px = 1.0 / max(resolution * 0.5, vec2(1.0));
    vec4 surface = texture(worldTex, uv);
    vec3 col = surface.rgb*obscurance(uv,surface.a);
    vec3 g0 = texture(glowTex, uv).rgb;
    vec3 g1 = 0.25 * (
        texture(glowTex, clamp(uv + vec2(px.x * 2.4, 0.0), vec2(0.001), vec2(0.999))).rgb +
        texture(glowTex, clamp(uv - vec2(px.x * 2.4, 0.0), vec2(0.001), vec2(0.999))).rgb +
        texture(glowTex, clamp(uv + vec2(0.0, px.y * 2.4), vec2(0.001), vec2(0.999))).rgb +
        texture(glowTex, clamp(uv - vec2(0.0, px.y * 2.4), vec2(0.001), vec2(0.999))).rgb
    );
    col += (0.55 * g0 + 0.45 * g1) * mix(0.24, 0.44, clamp(lanterns, 0.0, 1.0));
    col = acesFilm(col * 1.08);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
    float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    vec3 tint = mix(vec3(0.93, 0.96, 1.06), vec3(1.05, 0.99, 0.90), smoothstep(0.18, 0.80, luma));
    col = clamp(col * mix(vec3(1.0), tint, 0.42 + 0.32 * clamp(cobalt, 0.0, 1.0)), 0.0, 1.0);
    fragColor = nmCompositeAlpha(vec4(col, 1.0));
}
