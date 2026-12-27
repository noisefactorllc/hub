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
uniform float wind;
uniform float spray;
uniform float daylight;
uniform float caustics;
uniform float breakers;
uniform float cloudsHigh;
uniform float focus;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Match the corner hashes in both axes of the repeating reef bed.
float periodic(vec2 p, float n) {
    vec2 period = vec2(n,floor(0.66666667*n+0.5));
    vec2 q = p*period/vec2(12.0,8.0);
    vec2 cell = floor(q);
    vec2 lo = cell-period*floor(cell/period);
    vec2 hi = lo+vec2(1.0);
    hi -= period*floor(hi/period);
    vec2 f = fract(q);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(lo)),hashCell(ivec2(vec2(hi.x,lo.y))),f.x),
               mix(hashCell(ivec2(vec2(lo.x,hi.y))),hashCell(ivec2(hi)),f.x),f.y);
}

vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(0.5))/72.0;
    float s = periodic(p,11.0);
    float rock = periodic(p+vec2(0.241*s),18.0);
    float b = periodic(p,47.0);
    float g = periodic(p+vec2(0.07*b),121.0);
    float sand = periodic(p,281.0);
    float coral = smoothstep(0.663,0.861,s*0.58+0.34*rock+0.194*b+0.119*g);
    float h = -1.047+0.114*s+0.019*b+0.006*g+0.001*sand;
    // Tiled colonies. Large heads set the envelope for narrow stalks.
    vec2 uv = p*3.0;
    vec2 id = floor(uv+vec2(0.5));
    vec2 q = uv-id;
    vec2 tag = id-vec2(36.0,24.0)*floor(id/vec2(36.0,24.0));
    float a = hashCell(ivec2(tag));
    float bulb = length(q+0.073*vec2(g,b)-vec2(0.031));
    float head = sqrt(max(0.0,0.211-bulb*bulb));
    float ridge = 0.5+0.5*cos(41.7*bulb+5.41*g);
    float k = atan(q.y,q.x+0.00001);
    float branch = cos(11.0*k+3.711*g)+0.67*cos(23.0*k);
    float finger = smoothstep(0.591,1.397,branch)*smoothstep(0.013,0.151,bulb)*smoothstep(0.0,0.121,head);
    float species = periodic(p,7.0);
    float rise = mix(head*(0.317+0.091*ridge),0.151*finger+head*0.13,smoothstep(0.43,0.69,species));
    vec2 limb = fract(uv*4.0+0.211*vec2(g,b))-vec2(0.5);
    float tips = sqrt(max(0.0,0.137-dot(limb,limb)));
    h += coral*(0.213+0.067*g+0.097*b+0.047*sand+rise+0.157*tips);
    return vec4(h,coral,0.417*b+0.391*g+0.311*ridge,0.817*species+0.183*a);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
