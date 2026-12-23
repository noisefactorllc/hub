#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float drift;
uniform float altitude;
uniform float sunbeam;
uniform float clarity;
uniform float caustics;
uniform float ripples;
uniform float foliage;
uniform float mist;
uniform sampler2D rimTex;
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
    for (int i = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
vec2 sunSlope() { return vec2(0.419,0.604); }
vec3 airSun() { return normalize(vec3(sunSlope().x,1.0,sunSlope().y)); }
vec3 underwaterSun() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75019); }
vec3 camera() {
    float t = tau();
    return vec3((drift-0.5)*3.19+0.19*sin(t),1.41+1.07*(altitude-0.5)+0.069*cos(t),-8.217+0.491*sin(t-0.51));
}
vec3 sight(vec2 uv) {
    vec3 eye = camera();
    vec3 fwd = normalize(vec3(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.257);
    return normalize(fwd*0.859+p.x*right+p.y*up);
}
float smin(float a, float b, float k) {
    float h = sat(0.5+0.5*(b-a)/k);
    return mix(b,a,h)-k*h*(1.0-h);
}
float aperture(vec2 p) {
    vec2 v = (p-vec2(0.391,3.271))*vec2(0.893,0.899);
    float u = v.x/max(0.00001,abs(v.x)+abs(v.y));
    float j = 1024.0*(1.0+u);
    if (v.y<0.0) { j = 1024.0*(3.0-u); }
    vec2 span = texelFetch(rimTex,ivec2(int(j)%4096,0),0).xy;
    return mix(span.x,span.y,fract(j))-length(v);
}
// Follow the fractured boundary upward. Bundles converge in forks at
// the lip, then splinter into independently swaying strands below it.
vec4 draw(vec2 pixel) {
    int stem = int(pixel.x);
    float k = float(stem);
    float bundle = float(stem/8);
    float y = pixel.y/32.0;
    float seed = hashCell(ivec2(vec2(k,7.0)));
    float seed2 = hashCell(ivec2(vec2(k,41.0)));
    float side = 1.0-2.0*float(int(bundle)%2);
    float angle = -0.631+0.791*floor(bundle*0.5)+0.517*(seed2-0.5)+0.239*side;
    vec2 dir = vec2(cos(angle)*side,sin(angle));
    vec2 origin = vec2(0.391,3.271);
    float radius = 3.1+aperture(origin+dir*vec2(3.1/0.893,3.1/0.899));
    vec2 anchor = origin+dir*vec2(1.0/0.893,1.0/0.899)*radius;
    float t = tau();
    float lengthY = 6.317-y;
    float flare = smoothstep(-0.19,1.471,lengthY);
    float fall = sat(lengthY*0.213);
    float sway = 0.053*cos(t+0.61*k-1.719*y)+0.031*sin(t*2.0+1.271*k+1.417*y);
    vec2 wiggle = vec2(0.139*sin(1.13*y+k)+0.027*cos(4.7*y+k*1.13),0.189*cos(y*1.37+2.13*k));
    vec2 pos = anchor+dir*(0.531-(0.671+0.479*seed)*flare);
    pos += wiggle*flare+fall*vec2(sway,0.71*sway);
    float endY = 6.291*seed2;
    if (stem%5==2 || (side>0.0 && stem%3==1)) { endY = -0.111; }
    float thick = (0.009+0.032*sq(seed))*(0.67+0.037*y+0.61*(1.0-flare));
    thick *= smoothstep(endY-0.161,endY+0.711,y);
    return vec4(pos,thick,seed);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
