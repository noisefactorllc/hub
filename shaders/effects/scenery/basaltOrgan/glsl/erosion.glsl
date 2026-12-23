#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float swell;
uniform float sunlight;
uniform float mist;
uniform float motes;
uniform float focus;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 7.48245949;

float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x*71+4)*1597334677u) ^ (uint(p.y*83+3)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

const float HEX = 0.72;
const float ROW = 0.62353829;

float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    i.x = wrapMod(i.x,period);
    float x1 = wrapMod(i.x+1.0,period);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(ivec2(vec2(i.x,y0))),hash21(ivec2(vec2(x1,y0))),u.x),
               mix(hash21(ivec2(vec2(i.x,y1))),hash21(ivec2(vec2(x1,y1))),u.x),u.y);
}

// A wrapped corner atlas for the fine, oblique fracture planes.
float rock(vec2 p) {
    vec2 q = p/512.0;
    float a = mappedNoise(q*42.0,42.0);
    float b = mappedNoise(q*113.0,113.0);
    return 0.52*a+0.48*b;
}
vec4 draw(vec2 pixel) {
    vec2 q = floor(pixel);
    return vec4(rock(q),rock(q+vec2(1.0,0.0)),rock(q+vec2(0.0,1.0)),rock(q+vec2(1.0)));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
