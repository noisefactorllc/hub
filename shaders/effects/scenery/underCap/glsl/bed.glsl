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
uniform float filaments;
uniform float fluting;
uniform float spread;
uniform float undulation;
uniform float transmission;
uniform float dew;
uniform float veil;
uniform float focus;
uniform float aperture;
uniform float drift;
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

float bell(float x) { return exp(-x*x); }
float runnel(float z) {
    return -0.67+0.331*sin(z*1.471-2.311)+0.159*cos(z*3.319+0.197)+0.151*sin(z*0.473);
}
float brook(vec2 p) {
    float side = abs(p.x-runnel(p.y));
    return side-0.093-0.077*sin(3.137*p.y)-0.091*cos(1.731*p.y);
}
// Variable-radius moss hummocks. Model each dome before adding the
// shorter pile so that their rims step in front of one another.
vec2 cushion(vec2 q) {
    vec2 c = floor(q);
    float high = 0.0;
    float age = 0.0;
    for (int j = 0; j<9; j++) {
        vec2 k = c+vec2(float(j%3),float(j/3))-vec2(1.0);
        float v = hashCell(ivec2(k));
        float u = hashCell(ivec2(k+vec2(17.0,11.0)));
        float w = hashCell(ivec2(k+vec2(31.0,19.0)));
        vec2 x = q-k-vec2(0.211)-0.57*vec2(v,u);
        x.y *= 0.711+0.591*u;
        float r = 0.331+0.437*w;
        float d = (r*r-dot(x,x))*(0.491+0.811*v);
        if (d>high) { high=d; age=w; }
    }
    return vec2(sqrt(high),age);
}
vec4 draw(vec2 pixel) {
    // Preserve the original samples and coarsen only the outer banks.
    vec2 indexXZ = pixel-vec2(128.0,768.0);
    float side = max(0.0,abs(indexXZ.x-448.0)-447.5);
    float dx = 0.137*sign(indexXZ.x-448.0)*side*side;
    float dz = 0.577*sq(max(0.0,indexXZ.y-719.5))-0.019*sq(max(0.0,-511.5-indexXZ.y));
    vec2 p = vec2((indexXZ.x+dx-448.0)*0.0167,(indexXZ.y+dz)*0.0247-1.07);
    float rear = smoothstep(1.071,2.84,-p.y);
    float fine = fbm(p*7.83);
    float patchy = fbm(p*vec2(1.97,1.317));
    float chips = noise2(39.11*p);
    vec2 warp = vec2(patchy-0.471,fine-0.431);
    float channel = brook(p)+warp.x*0.211+0.071*warp.y;
    channel -= rear*(0.069+0.063*sin(1.23*p.y));
    float bank = smoothstep(-0.17,0.81,channel);
    float rise = smoothstep(-0.131,1.711,channel);
    vec2 m = cushion(vec2(2.491*p.x+0.731*p.y,2.197*p.y-0.491*p.x)+0.371*warp);
    float hollow = bell((p.x-1.61)*1.091)*bell((p.y-4.43)*1.37);
    float rock = (0.191+0.211*patchy)*m.x+0.139*(fine-0.477)+0.037*(chips-0.5);
    float h = 0.023+0.311*rise+0.187*bank;
    h += (0.147*sin(p.y*1.317)+0.379*(patchy-0.517))*rise;
    h += rock*(0.341+0.659*bank);
    h += 0.079*bank*sq(sin(p.y*2.13+p.x));
    h += 0.107*bell((p.x-0.73)*2.17)*bell((p.y-3.47)*1.631);
    h += 0.19*hollow;
    h -= 0.471*(1.0-smoothstep(0.93,2.47,p.y));
    h -= 0.059*bell((p.x+0.597)*1.17)*bell((p.y-2.97)*1.37);
    h += 0.471*rear;
    return vec4(h,patchy,m.x,bank);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
