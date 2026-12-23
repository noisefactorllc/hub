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
uniform float sunbeam;
uniform float bounce;
uniform float strata;
uniform float dust;
uniform float shadows;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
float wrapMod(float x, float m) { return x-m*floor(x/m); }
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2Z(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hashCell(ivec2(vec2(i.x,y0))),hashCell(ivec2(vec2(i.x+1.0,y0))),u.x),
               mix(hashCell(ivec2(vec2(i.x,y1))),hashCell(ivec2(vec2(i.x+1.0,y1))),u.x),u.y);
}


float fbm3Z(vec2 p, float repY) {
    vec2 s = vec2(7.13,0.0);
    return 0.571*noise2Z(p,repY)+0.286*noise2Z(p*2.0+s,repY*2.0)+0.143*noise2Z(p*4.0+s*3.0,repY*4.0);
}
float slotCenterX(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 1.313*sin(a)+0.347*cos(2.0*a+0.65)-0.483*sin(3.0*a-0.41)+0.169*cos(5.0*a+0.441);
}

// Pebbles, wind ripples and the washed-out tread share a height field.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(256.0,1.0))/40.0;
    float a = p.y*(TAU/PERIOD_Z);
    float x = p.x-slotCenterX(p.y);
    float fan = fbm3Z(p*vec2(0.821,0.5),12.0);
    float grit = noise2Z(p*vec2(17.0,16.0),384.0);
    float stones = noise2Z(p*vec2(7.43,7.0),168.0);
    float rim = smoothstep(0.37,1.931,abs(x+0.113*sin(4.0*a)));
    float ripple = sin(a*97.0+2.631*sin(2.1*p.x)+9.11*fan+1.27*stones);
    float dune = 0.043*sin(3.0*a+1.61*p.x)+0.021*cos(5.0*a-2.471*p.x);
    float height = dune+0.011*(grit-0.47)+0.141*(fan-0.5)+0.0071*ripple;
    float pebble = smoothstep(0.711,0.95,stones+0.143*(grit-0.5));
    height += rim*(0.11+0.13*fan)+pebble*(0.017+0.021*rim)*strata;
    return vec4(height,fan,pebble,ripple);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
