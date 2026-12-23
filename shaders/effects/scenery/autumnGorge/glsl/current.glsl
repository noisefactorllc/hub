#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float rapids;
uniform float maple;
uniform float mist;
uniform float sunbeams;
uniform float leaves;
uniform float warmth;
uniform sampler2D bedTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 36.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}
float gorgeX(float z) {
    float a = z*TAU/PERIOD_Z;
    return 0.71*sin(a)-0.36*cos(2.0*a+0.35)+0.13*cos(4.0*a);
}

float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(ivec2(floor((vec2(i.x,y0))*vec2(71.0,83.0)+vec2(4.0,3.0)))),hash21(ivec2(floor((vec2(i.x+1.0,y0))*vec2(71.0,83.0)+vec2(4.0,3.0)))),u.x),
               mix(hash21(ivec2(floor((vec2(i.x,y1))*vec2(71.0,83.0)+vec2(4.0,3.0)))),hash21(ivec2(floor((vec2(i.x+1.0,y1))*vec2(71.0,83.0)+vec2(4.0,3.0)))),u.x),u.y);
}

ivec2 cellAt(vec2 p) {
    return ivec2(vec2(clamp(p.x*32.0+224.0,0.0,447.0),clamp(wrapMod(p.y/0.045,800.0),0.0,799.9999)));
}

float ledge(vec2 xz) {
    return smoothstep(-0.065,0.21,texelFetch(bedTex,cellAt(xz),0).x);
}

// Follow the channel upstream. A split around the obstacle leaves a pair
// of turbulent wakes. On the upstream side the flow piles into a pillow.
vec4 draw(vec2 pixel) {
    vec2 p = pixel*vec2(0.03125,0.045)-vec2(7.0,0.0);
    float rock = ledge(p);
    float x = p.x-gorgeX(p.y);
    float t = TAU*fract(time);
    vec2 u = vec2(x,p.y+18.0*fract(time));
    float bore = ledge(p-vec2(0.0,0.23));
    float spill = ledge(p+vec2(0.0,0.26));
    float left = ledge(p-vec2(0.18,0.0));
    float right = ledge(p+vec2(0.18,0.0));
    float tilt = 0.084*(right-left);
    u.x += tilt+0.078*sin(4.67*x+u.y*TAU/4.5);
    float turn = mappedNoise(vec2(3.26*u.x,1.50*u.y),27.0);
    float trail = 0.0;
    for (int j = 0; j<5; j++) {
        float z = 0.43+0.34*float(j);
        float s = x+gorgeX(p.y+z)+0.19*(turn-0.50);
        float l = ledge(vec2(s-0.23*z,p.y+z));
        float r = ledge(vec2(s+0.23*z,p.y+z));
        trail += (l+r)*(0.173-0.021*float(j));
    }
    float surge = sat(bore+0.45*(right+left)-rock*0.33);
    float turbulence = sat(0.38*(left+right)+spill+trail+0.43*abs(bore-rock));
    float rope = mappedNoise(vec2(9.3*u.x+turn*2.4,u.y*2.5),45.0);
    float silk = mappedNoise(vec2(18.4*u.x+2.1*rope+turn,u.y*4.0),72.0);
    float swell = sin(18.0*TAU*p.y/36.0+3.0*t+2.4*sin(x*2.7)+turn);
    float h = (0.007+0.005*rapids)*swell+0.023*(turn-0.48);
    h += (rapids*0.63+0.51)*(0.121*surge-0.054*spill+0.069*trail);
    h += (0.021+0.081*turbulence)*(rope*0.76+silk*0.24-0.45);
    float froth = 0.27*turbulence+0.32*trail+0.18*surge+0.047*rock;
    return vec4(h,froth,rope,silk);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
