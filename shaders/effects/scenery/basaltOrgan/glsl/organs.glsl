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

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x*71+4)*1597334677u) ^ (uint(p.y*83+3)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

const float HEX = 0.72;
const float ROW = 0.62353829;

float glide() { return fract(time)*PERIOD_Z; }

// Store the end faces of the colonnade in a staggered axial lattice.
// Compress the shelves toward the entrance without sliding the mouth.
vec4 draw(vec2 pixel) {
    vec2 id = floor(pixel)-vec2(42.0,36.0);
    vec2 key = vec2(id.x,wrapMod(id.y,12.0));
    float a = hash21(ivec2(key));
    float b = hash21(ivec2(key+vec2(7.0,3.0)));
    float c = hash21(ivec2(key+vec2(4.0,1.0)));
    vec2 center = id*vec2(0.5*HEX,ROW)-vec2(0.0,glide());
    float z = center.y;
    float x = abs(center.x-0.12*sin(key.y*TAU/12.0)+0.067);
    float reach = smoothstep(7.3,15.2,z);
    float throat = 2.68-0.73*reach+0.212*cos(key.y*TAU/6.0+0.96*center.x);
    // Far behind the shot the cave closes.
    float shut = 1.0-smoothstep(-10.7,-5.0,z);
    throat -= 3.1*shut;
    float terrace = x-throat+(a-0.5)*0.496;
    float low = -0.72+0.19*c;
    low += smoothstep(-0.64,0.31,terrace)*(0.58+0.57*a);
    low += smoothstep(-0.01,0.98,terrace)*(0.28+0.52*b);
    low += smoothstep(0.42,1.64,terrace)*(0.19+0.57*c);
    float span = 5.12-2.14*reach+0.24*cos(key.y*TAU/6.0);
    float vault = 5.19-0.88*reach+0.292*cos(key.y*TAU/4.0-0.61);
    span = max(0.05,span-5.3*shut);
    float rib = sq(sat(x/span));
    float high = 1.18+vault*sqrt(max(0.0,1.0-rib))-x*0.19;
    high -= 0.63*c+0.385*b-0.22;
    float wall = smoothstep(-0.21,0.17,x-(span-0.29+(b-0.5)*0.77));
    low = mix(low,max(low,high+0.17),wall);
    float surf = smoothstep(-0.77,-0.22,terrace);
    low = max(low,mix(-0.37,0.044+0.137*c,surf));
    return vec4(low,high,a,b);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
