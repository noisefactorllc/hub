#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float sway;
uniform float altitude;
uniform float lanterns;
uniform float sunbeams;
uniform float brass;
uniform float incense;
uniform float glaze;
out vec4 fragColor;

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}
float localNoise(vec2 q, float count) {
    vec2 p = fract(q)*count;
    vec2 lo = floor(p);
    vec2 hi = lo+vec2(1.0);
    if (hi.x>=count) { hi.x = 0.0; }
    if (hi.y>=count) { hi.y = 0.0; }
    vec2 uv = fract(p);
    uv = uv*uv*(vec2(3.0)-2.0*uv);
    return mix(mix(hash21(ivec2(lo)),hash21(ivec2(vec2(hi.x,lo.y))),uv.x),mix(hash21(ivec2(vec2(lo.x,hi.y))),hash21(ivec2(hi)),uv.x),uv.y);
}
vec4 draw(vec2 pixel) {
    vec2 u = pixel/512.0;
    float rise = localNoise(u,7.0);
    float breakage = localNoise(u.yx+vec2(rise*0.0371),16.0);
    float clay = localNoise(u+vec2(0.0171*breakage),31.0);
    float stone = localNoise(u+vec2(0.0067*breakage),83.0);
    float grit = localNoise(u,191.0);
    float dust = hash21(ivec2(pixel));
    float fault = abs(0.52*breakage+0.31*clay+0.111*stone+0.059*grit-0.471);
    float vein = (1.0-smoothstep(0.003,0.019,fault))*smoothstep(0.47,0.79,rise);
    float dry = 0.36*rise+0.273*breakage+0.194*clay+0.11*stone+0.063*grit;
    float hole = smoothstep(0.619,0.681,dry+0.041*dust);
    float relief = 0.27*clay+0.13*stone+0.117*grit+0.091*dust+0.24*hole+0.184*vein;
    return vec4(relief,0.71*hole+0.29*vein,0.62*grit+0.38*dust,dry);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
