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
uniform float surf;
uniform float sheen;
uniform float twilight;
uniform float incandescence;
uniform float steam;
uniform float ejecta;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }

float wave() { return 6.28318530718*fract(time); }
float cp(float q) { return 6.28318530718*fract(q/24.0); }

float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor(l/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}
float weather(vec2 p, float size) {
    vec2 k = vec2(size);
    vec2 u = p*(size/24.0);
    return tile(u,k)*0.549+tile(u*2.0,k*2.0)*0.271+tile(u*4.0,k*4.0)*0.131+tile(u*8.0,k*8.0)*0.049;
}
float coastline(float z) {
    float a = cp(z);
    return 2.237+2.291*cos(2.0*a-4.189)+0.319*sin(7.0*a+1.73)+0.139*cos(a*19.0+0.71);
}

vec4 draw(vec2 pixel) {
    vec2 p = pixel/26.6666667;
    float t = wave();
    float z = cp(p.y);
    float x = p.x*0.261799388;
    float edge = p.x-coastline(p.y);
    float r = weather(p+vec2(0.571*cos(t),0.531*sin(t)),17.0);
    float a = 6.0*x+z+3.0*t+3.171*r+1.531*sin(z*3.0+2.0*t)+0.411*sin(x*5.0+z*13.0-t);
    float b = 11.0*x-z*4.0+t*4.0+0.47*cos(z*7.0+t*2.0);
    float c = 17.0*x+8.0*z+7.0*t;
    float swell = sq(0.5+0.5*sin(a))+0.43*sq(0.5+0.5*sin(b));
    float wake = (1.0-smoothstep(0.47,4.13,edge))*smoothstep(0.0,0.37,p.x)*(1.0-smoothstep(22.0,24.0,p.x));
    float chop = weather(p+vec2(0.531*sin(t*2.0+z),0.71*cos(t)),103.0);
    float y = (swell-0.479+0.177*cos(c)+0.47*(r-0.53)+0.271*(chop-0.541))*(0.084+0.241*surf+0.081*wake);
    float sharp = pow(sat(swell*0.831),3.0);
    y += (sharp-0.217)*(0.037+0.051*surf)*(0.36+0.81*wake);
    float bubbles = smoothstep(0.839,1.277,swell+0.471*(chop-0.491)+0.241*wake);
    return vec4(y,r,chop,bubbles);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
