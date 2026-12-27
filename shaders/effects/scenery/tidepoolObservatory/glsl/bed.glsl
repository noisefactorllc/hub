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
uniform float revolve;
uniform float tide;
uniform float basalt;
uniform float rain;
uniform float patina;
uniform float ember;
uniform float storm;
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
// The tide scours the lower joints more deeply than the exposed crowns.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(0.0,640.0))/768.0*vec2(14.0,15.0)-vec2(7.0,1.0);
    float crust = fbm(p*3.31);
    float grit = noise2(p*57.0);
    vec2 warp = vec2(crust-0.5,noise2(p*3.71)-0.5);
    float scale = 0.67+0.39*smoothstep(3.0,7.11,p.y);
    vec2 q = vec2(1.13*p.x+0.217*p.y,1.39*p.y-0.317*p.x)*scale+warp*0.119;
    q += 0.091*vec2(sin(2.37*p.y+1.73*p.x),sin(1.73*p.x));
    vec2 id = floor(q);
    float best = 100.0;
    float second = 100.0;
    vec2 key = vec2(0.0);
    for (int i = 0; i<9; i++) {
        vec2 cell = id+vec2(float(i%3),float(i/3))-vec2(1.0);
        vec2 h = vec2(hashCell(ivec2(cell)),hashCell(ivec2(cell+vec2(3.0,127.0))));
        vec2 delta = q-cell-vec2(0.251)-h*0.497;
        float d = dot(delta,delta);
        second = min(second,max(best,d));
        if (d<best) { best = d; key = cell; }
    }
    float a = hashCell(ivec2(key+vec2(23.0,19.0)));
    float b = hashCell(ivec2(key+vec2(117.0,31.0)));
    float rim = sqrt(second)-sqrt(best);
    float crack = 1.0-smoothstep(0.019,0.097,rim);
    float edge = 1.0-smoothstep(0.011,0.27,rim);
    float beach = 0.041+0.191*a+0.031*basalt-0.071*smoothstep(0.53,0.93,b);
    float inlet = 1.0-smoothstep(0.649,0.917,abs(p.x-0.551-0.179*p.y-0.137*sin(2.37*p.y)+0.071*warp.x));
    float shelf = beach+0.017*(crust-0.5)-0.019*edge-0.091*crack;
    shelf += 0.003*grit-0.317*inlet-0.021*sq(sin(3.119*p.y));
    shelf -= smoothstep(7.31,12.31,p.y)*0.511+smoothstep(3.91,5.71,-p.x)*0.41;
    if (p.y< -1.0 || p.x>7.0) {
        // Deep joints divide the lee shore into a second pool and a tidal cut.
        float back = smoothstep(1.01,2.31,-p.y);
        float lee = noise2(p*0.67+vec2(7.41,9.23))-0.5;
        shelf -= 0.47*smoothstep(7.23,10.73,p.x+back*(0.61*sin(p.y*1.21)+0.31*lee));
        shelf -= 0.49*smoothstep(9.19,12.53,-p.y+0.61*sin(0.83*p.x)+0.43*lee);
        float cut = abs(p.y+5.53+0.83*sin(0.931*p.x)-0.34*cos(1.77*p.x)+0.39*lee);
        float pool = length(vec2((p.x+2.63)*0.77,p.y+3.91))+0.31*lee;
        shelf -= back*(0.292*(1.0-smoothstep(0.21,0.79,cut))*smoothstep(1.31,4.21,p.x)+0.209*(1.0-smoothstep(0.51,1.19,pool)));
        shelf -= 0.231*smoothstep(7.031,7.911,p.x)*(1.0-smoothstep(0.29,1.13,abs(p.y-1.97-0.79*sin(p.x*1.197)+0.47*lee)));
    }
    return vec4(shelf,crust,b,edge);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
