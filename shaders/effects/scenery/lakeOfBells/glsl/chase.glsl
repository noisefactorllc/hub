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
uniform float dawn;
uniform float patina;
uniform float mist;
uniform float rings;
uniform float ripples;
uniform float petals;
uniform float motes;
uniform float focus;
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
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

// One quadrant of the mould. Leave a sample on either side of its
// periodic seam so bilinear taps never borrow an unrelated texel.
float tendril(vec2 p, float phase, float size) {
    float r = length(p)/size;
    float a = atan(p.y,p.x);
    float u = fract(1.29*r+a*0.159154943+phase);
    float coil = ridge(u-0.5,0.129)+0.52*ridge(u-0.23,0.083);
    return (coil+ridge(r,0.129))*(1.0-smoothstep(0.84,1.08,r));
}

vec4 draw(vec2 pixel) {
    float a = (pixel.x-1.0)/3072.0;
    float y = (pixel.y-0.5)/480.0;
    float h = 0.0;
    float chisel = 0.0;
    float bead = 0.0;
    if (y<0.484) {
        float x = 2.0*abs(fract(a*20.0+0.487)-0.5);
        float s = sat((y-0.086)/0.351);
        float w = 0.919+0.131*sin(4.71*s)-0.163*sq(s)-0.611*pow(s,4.3);
        float d = w-x;
        float rim = ridge(d,0.032)+0.421*ridge(d-0.087,0.029);
        float midrib = ridge(x,0.024)*smoothstep(0.14,0.81,s);
        float line = ridge(sin(10.91*x+2.1*s+1.77*x*s),0.177);
        float cup = sqrt(sat(d))*(1.0+0.089*cos(10.491*x+0.79*s));
        float second = 1.0-x;
        float lip = second+0.57*abs(s-0.772)-0.22;
        float small = ridge(lip,0.037)+0.47*ridge(lip+0.12,0.029);
        float root = smoothstep(0.0,0.067,s)*(1.0-smoothstep(0.931,1.0,s));
        h = 0.026*cup+0.0033*midrib+0.00132*line*smoothstep(0.0,0.1,d);
        chisel = root*(0.86*rim+0.37*line*sat(d)+0.27*midrib+0.69*small*sat(-d*3.1));
        h = root*h+0.007*chisel+0.007*ridge(y-0.097,0.0038);
        h += 0.005*ridge(y-0.436,0.0047);
        bead = root*ridge(d+0.079,0.089);
    }
    if ((y>0.461 && y<0.657) || (y>1.017 && y<1.193)) {
        vec2 u = vec2(fract(a*16.0)-0.5,(y-0.561)*3.29);
        if (y>1.0) { u = vec2(fract(a*20.0)-0.5,(y-1.106)*4.9); }
        float z = abs(u.y);
        float x = abs(u.x);
        float r = length(u);
        float angle = atan(u.y,u.x);
        float petalsRay = cos(8.0*angle+1.71*r);
        float flower = r-0.152-0.047*petalsRay;
        float fold = ridge(flower,0.021)+0.62*ridge(flower+0.047,0.019);
        float center = ridge(r-0.051,0.011)+0.961*ridge(r,0.031);
        float veins = 0.41*ridge(sin(4.0*angle+0.86*r),0.174)*smoothstep(0.042,0.089,r);
        float rosace = fold+center+veins*(1.0-smoothstep(0.061,0.164,r));
        vec2 hook = vec2(x-0.349,z-0.111);
        float coils = tendril(hook,0.18,0.121);
        vec2 opposite = vec2(x-0.219,0.176-z);
        coils += 0.67*tendril(opposite,0.09,0.074);
        float arc = ridge(z-0.079-0.076*cos(x*21.0+0.69),0.015)*smoothstep(0.209,0.26,x);
        float line = ridge(0.273-z,0.017)+0.39*ridge(0.235-z,0.009);
        chisel += 0.96*rosace+0.746*coils+0.64*arc+line;
        h += 0.0069*chisel+0.005*smoothstep(0.0,0.117,-flower);
        bead = ridge(z-0.251,0.127);
        if (y>1.0) { h *= 0.61; chisel *= 0.79; }
    }
    if (y>1.17) {
        float flutes = cos(150.79645*a+28.0*y);
        h += 0.005*ridge(y-1.201,0.008)+0.008*ridge(y-1.264,0.009);
        h += (0.003+0.003*flutes)*smoothstep(1.292,1.314,y);
    }
    return vec4(h,chisel,bead,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
