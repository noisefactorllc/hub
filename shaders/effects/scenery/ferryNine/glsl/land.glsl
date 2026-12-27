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
uniform float traffic;
uniform float wave;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}




// Tangent and position on the same closed crossing drive the boats
// and the wakes they leave in the shared wave field.
vec4 crossing(float k, float phase) {
    float shift = 0.84*(traffic-0.5);
    float a = phase*(1.0+step(0.5,k))+2.73*k-0.71+shift;
    vec2 radius = vec2(6.82+2.06*k,4.13);
    vec2 root = vec2(-1.2,18.75);
    if (k == 1.0) { root = vec2(-12.4,32.6); }
    if (k == 2.0) { root = vec2(6.1,43.4); }
    vec2 spot = root-radius*vec2(sin(a),cos(a));
    vec2 tangent = normalize(radius*vec2(-cos(a),sin(a)));
    return vec4(spot,tangent);
}

vec4 draw(vec2 px) {
    float t = 6.28318530718*fract(time);
    vec2 p = (px-vec2(448.0,48.0))*0.045;
    p.y += 2.14*max(p.y-18.0,0.0);
    vec2 flow = vec2(cos(t),sin(t));
    float windBand = noise2(p*vec2(0.37,0.95)-flow);
    float roll = fbm(p*vec2(0.91,1.47)+flow*0.71+vec2(windBand));
    float phase = 4.41*p.y+1.47*p.x-4.0*t+3.49*roll+2.28*windBand;
    float gust = sin(phase)+0.63*sin(7.94*p.x-5.91*p.y+6.0*t+3.97*roll);
    float swell = 0.21*(roll-0.5)+0.048*gust+0.024*sin(13.67*p.y-4.23*p.x-7.0*t+gust);
    swell += 0.069*(noise2(p*vec2(2.84,5.12)+vec2(2.1*roll)-flow*1.21)-0.5);
    float foam = 0.0;
    float wake = 0.0;
    for (int j = 0; j < 3; j++) {
        float k = float(j);
        vec4 boat = crossing(k,t);
        vec2 d = p-boat.xy;
        float x = dot(boat.zw,d);
        float y = dot(vec2(-boat.w,boat.z),d);
        float trail = max(-x,0.0);
        float behind = max(0.0,2.88-x);
        float major = 6.82+2.06*k;
        float invSpeed = length(boat.zw/vec2(major,4.13));
        float bend = 4.13*major*invSpeed*invSpeed*invSpeed;
        float side = y+0.5*bend*sq(trail)/(1.0+0.61*bend*trail);
        float arm = abs(side)-0.42-0.259*behind+0.21*(roll-0.5);
        float arms = exp(-abs(arm)*(3.1-0.086*min(behind,13.0)))*smoothstep(-2.95,-0.71,-x)*exp(-0.117*behind);
        float wash = exp(-sq(side/(0.8+0.19*behind)))*smoothstep(1.69,3.9,-x)*exp(-0.158*trail);
        float spray = exp(-sq(1.29*(x-2.79))-sq(y*0.72));
        foam = max(foam,2.61*arms+1.79*wash+2.01*spray);
        wake += 0.147*arms*cos(arm*8.22)+0.071*wash*gust+0.107*spray;
    }
    float quay = abs(p.x+0.819*p.y-1.25)*0.774;
    float burst = 0.42+0.41*cos(t*3.0+1.96*p.y)+0.27*roll;
    float front = 0.41+0.25*sin(2.7*p.y-3.0*t)+0.53*roll;
    float surge = exp(-sq((quay-front)*2.37))*burst;
    float breaker = exp(-sq((quay-front-0.29-0.28*windBand)*4.13))*burst;
    float height = 0.049+swell*(0.45+0.74*wave)+wake+0.154*surge+0.048*breaker;
    float farFade = (1.0-smoothstep(47.0,60.0,p.y))*(1.0-smoothstep(15.4,19.92,abs(p.x)));
    return vec4(mix(0.049,clamp(height,-0.215,0.36),farFade),(foam+0.83*surge+0.41*breaker)*farFade,roll,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
