#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float inclination;
uniform float bank;
uniform float eclipse;
uniform float shear;
uniform float ice;
uniform float debris;
uniform float focus;
uniform float corona;
uniform float halo;
out vec4 fragColor;

// A phase-conditioned initial flow on a periodic longitude/latitude grid.
// Alternate zonal winds. A row of compact counter-rotating vortices rides
// each shear boundary. The next passes evolve this field from scratch.
vec4 draw(vec2 pixel) {
    float ph = 6.28318530718*fract(time);
    vec2 uv = pixel/vec2(512.0,128.0);
    vec2 r = uv*6.28318530718;
    float jet = 5.0*r.y+0.18*sin(6.0*r.x+ph)+0.32*sin(2.0*r.y-ph);
    vec2 speed = vec2(1.65*sin(jet)+0.61*sin(2.0*jet+0.63),0.19*cos(12.0*r.x-ph));
    for (int i = 0; i<3; i++) {
        float k = float(i);
        vec2 count = vec2(10.0+6.0*k,5.0+3.0*k);
        vec2 drift = vec2(0.28*cos(ph+3.5*k),0.094*sin(2.0*ph-1.4*k));
        vec2 p = uv*count+drift+vec2(0.28*sin(r.y*3.0+ph),0.18*cos(r.x*4.0-ph));
        vec2 id = floor(p);
        id -= count*floor(id/count);
        float spin = sin(id.x*37.0+id.y*91.0+20.0*k);
        vec2 delta = fract(p)-vec2(0.5)+vec2(0.11*sin(id.y*72.0),0.09*spin);
        float tight = 19.0+5.0*cos(73.0*spin+ph);
        float boundary = max(abs(delta.x),abs(delta.y));
        vec2 turn = vec2(-delta.y,0.45*delta.x)*(1.0-smoothstep(0.25,0.39,boundary));
        speed += turn*exp(-tight*dot(delta,delta))*(29.0*spin/(1.0+0.45*k));
    }
    return vec4(speed*(0.45+0.93*shear),0.0,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
