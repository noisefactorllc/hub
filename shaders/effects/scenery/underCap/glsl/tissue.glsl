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

float sq(float a) { return a*a; }

float phase() { return 6.28318530718*fract(time); }

float curl(float a, float t) {
    float lobe = 0.261*sin(3.0*a+0.313*sin(t)+0.71)+0.213*cos(5.0*a+0.57);
    float wave = 0.111*sin(9.0*a-0.41)+0.083*cos(14.0*a+0.31*sin(2.0*t));
    return lobe+wave+0.037*sin(23.0*a)+0.019*cos(41.0*a);
}
float border(float a) {
    return 2.451+0.163*sin(3.0*a-0.971)+0.119*cos(7.0*a-1.31)+0.071*sin(13.0*a+1.0)+0.033*cos(21.0*a);
}

// Each parent sends two shorter ribs out along the moist underside.
// The fork emerges from its own parent, then thins to a vein.
vec4 draw(vec2 pixel) {
    float a = pixel.x*(6.28318530718/1536.0);
    float u = pixel.y/256.0;
    vec2 ring = vec2(cos(a),sin(a));
    float bend = noise2(4.37*ring+vec2(u*2.71,0.71*u));
    float warp = noise2(17.9*ring+vec2(4.31*u));
    float f = 6.52535267*a+0.797*bend+0.193*sin(13.0*a+u*3.11)+0.149*warp;
    float seed = noise2(6.9*ring+vec2(31.0));
    float branch = smoothstep(0.239,0.639,u+0.371*(bend-0.511)+0.151*(warp-0.47));
    float split = smoothstep(0.437,0.829,u+0.331*(seed-0.47));
    float major = abs(fract(f)-0.5);
    float minor = abs(fract(f+branch*(0.369+0.143*seed))-0.5);
    float twig = abs(fract(f-split*(0.237+0.061*warp))-0.5);
    float ridge = min(major,min(minor+0.121*(1.0-branch),twig+0.119*(1.0-split)));
    float gill = exp(-sq(ridge*(6.71+6.3*u)));
    float vein = pow(max(0.0,cos(37.69911*f+warp*4.71)),6.0);
    float fibre = smoothstep(0.121,0.431,u)*(1.0-smoothstep(0.691,0.963,u));
    float rib = fibre*(0.051*gill+0.0057*vein)*(0.391+0.911*fluting);
    return vec4(rib,gill,curl(a,phase()),border(a));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
