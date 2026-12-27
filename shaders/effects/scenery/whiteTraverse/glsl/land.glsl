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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float arc;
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

// Melt hollows overlap like imbricated scales. The long axis follows
// the curl of the ice. Cache depth, the lip and the exposed flank.
vec3 melt(vec2 q) {
    float bend = 0.217*sin(q.x*1.71+q.y*0.811)+0.211*noise2(q*1.131);
    vec2 uv = vec2(q.x*0.847+bend,(q.y+q.x*0.34)*1.581+0.317*bend);
    float best = 2.0;
    float other = 2.0;
    float side = 0.0;
    for (int j = 0; j < 3; j++) {
        float row = floor(uv.y)+float(j)-1.0;
        float w = uv.x+row*0.5;
        for (int i = 0; i < 3; i++) {
            float x = floor(w)-1.0+float(i);
            vec2 id = vec2(x,row);
            float h = hashCell(ivec2(id));
            float k = hashCell(ivec2(id+vec2(37.0,17.0)));
            vec2 c = vec2(w-x,uv.y-row)-vec2(0.5)-0.417*(vec2(h,k)-vec2(0.5));
            c.y += 0.317*sq(c.x);
            float d = dot(c,c);
            if (d<best) { other=best; best=d; side=c.y; }
            else { other=min(other,d); }
        }
    }
    float ridge = sqrt(other)-sqrt(best);
    float gouge = smoothstep(0.0,0.419,ridge);
    float d = 0.139*(gouge-0.571)+0.077*(noise2(uv*3.171)-0.5);
    return vec3(d,exp(-19.0*ridge),side*gouge);
}

float heightAt(vec2 p, float t) {

    vec2 uv = p*vec2(0.56,1.11);
    float plate = abs(fbm(uv)-0.47);
    return 0.157+0.317*plate+0.039*noise2(uv*6.0)+0.281*smoothstep(1.4,6.0,abs(p.x));
}

// The wind scours the lee faces into shallow flutes and intermittent fissures.
vec3 snowFlute(vec2 p) {
    float along = p.y+0.39*p.x;
    float bend = 0.511*sin(0.417*p.x)+0.321*sin(0.91*along+0.17*p.x);
    float scallop = noise2(vec2(0.311*p.x,along*0.793)+vec2(3.17,1.73));
    float reach = max(abs(p.x)-26.88,max(-7.224-p.y,p.y-35.784));
    float ridge = smoothstep(0.0,3.11,reach);
    float seam = abs(sin(0.871*along+0.43*bend+0.19*scallop));
    float cut = (1.0-smoothstep(0.009,0.21,seam))*smoothstep(0.271,0.731,scallop);
    float gust = 0.5+0.5*sin(4.17*along+1.731*bend+2.317*scallop);
    return vec3(ridge,cut,gust);
}
vec4 draw(vec2 pixel) {
    // Keep the melt chart uniform. Only the outer snow cells grow with distance.
    vec2 logical = pixel-vec2(192.0,576.0);
    vec2 base = logical-vec2(0.5);
    vec2 span = base-clamp(base,vec2(-32.0,-416.0),vec2(671.0,543.0));
    vec2 p = (logical-vec2(320.0,86.0)+0.081*span*abs(span))*0.084;
    float t = fract(time)*6.28318530718;
    float h = heightAt(p,t);
    if (abs(p.x)>26.88 || p.y< -7.224 || p.y>35.784) {
        vec3 flute = snowFlute(p);
        float outer = smoothstep(24.0,45.0,max(abs(p.x),abs(p.y)));
        float wind = noise2(vec2(p.x*0.139,(p.y+0.39*p.x)*0.273));
        float swell = 1.481*sq(wind)+0.317*flute.z;
        float gouge = (0.239+0.77*outer)*flute.y;
        h += flute.x*(0.059*sq(flute.z)-gouge+outer*swell);
    }
    return vec4(h,melt(logical/32.0-vec2(6.0,4.0)));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
