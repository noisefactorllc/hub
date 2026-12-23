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
uniform float twist;
uniform float lightning;
uniform float sunbreak;
uniform float wind;
uniform float focus;
uniform float motes;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sq(float a) { return a*a; }

// The wheel pair, crop buffers and the eroded clay all follow this meander.
float lane(vec2 p) {
    float z = p.y;
    return p.x+0.397*z+0.011+0.187*z*smoothstep(3.91,9.37,z)-0.21*z*smoothstep(9.1,14.57,z)+0.057*sin(z*1.357);
}
float rut(vec2 p) {
    return abs(abs(lane(p))-0.441);
}
float furrow(vec2 p) {
    if (p.y>17.9) { return 0.0; }
    float d = rut(p);
    float depth = 0.059+0.008*sin(p.y*6.21+1.6*sin(p.x*10.0));
    return -depth*(1.0-smoothstep(0.104,0.257,d))*(1.0-smoothstep(11.1,17.9,p.y));
}
float hill(vec2 p) {
    float x = p.x;
    float z = p.y;
    float base = 0.042*sin(0.71*x-0.41*z)-0.041*sin(1.26*z+0.76*x);
    float swell = exp(-sq(0.17*(x+6.73))-sq(0.31*(z-10.3)));
    base += 0.811*swell-0.431*smoothstep(3.7,12.6,z);
    float valley = 0.48*sin(0.31*x+0.39*z)+0.391*sin(0.147*x-0.295*z+1.7);
    valley += 0.119*sin(0.611*x+0.781*z+0.91*sin(x*0.36));
    valley += 1.53*(noise2(p*vec2(0.067,0.137))-0.51)+0.194*(fbm(p*0.17)-0.5);
    float loft = smoothstep(21.0,56.0,z);
    float h = mix(base,-2.34+valley+loft*1.226,smoothstep(7.69,15.51,z));
    float ridge = exp(-sq((z-19.7+0.31*(x-11.9))*0.237)-sq((x-13.1)*0.112));
    h = mix(h,-0.59+0.069*(x-11.6)+0.061*sin(x*0.53),smoothstep(0.0,0.934,ridge));
    return h+furrow(p)+0.012*noise2(p*2.27)-1.26*smoothstep(53.3,67.9,max(abs(x),z));
}
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(256.0,11.0))*vec2(0.25,0.19);
    float h = hill(p);
    float ax = (hill(p+vec2(0.086,0.0))-hill(p-vec2(0.086,0.0)))/0.172;
    float az = (hill(p+vec2(0.0,0.086))-hill(p-vec2(0.0,0.086)))/0.172;
    return vec4(h,ax,az,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
