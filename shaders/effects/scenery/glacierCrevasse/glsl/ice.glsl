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
uniform float subsurface;
uniform float glaze;
uniform float spindrift;
uniform float motes;
uniform float focus;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
vec2 turn(vec2 p, float a) { return p * cos(a) + vec2(-p.y, p.x) * sin(a); }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    float a = hashCell(ivec2(i));
    float b = hashCell(ivec2(i + vec2(1.0, 0.0)));
    float c = hashCell(ivec2(i + vec2(0.0, 1.0)));
    float d = hashCell(ivec2(i + vec2(1.0, 1.0)));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), f.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), f.x),
        f.y
    );
}

float fbm4(vec2 q) {
    vec2 p = q;
    float a = 0.50;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2(1.62 * p.x - 1.22 * p.y, 1.22 * p.x + 1.62 * p.y) + vec2(7.13, 4.29);
        a *= 0.50;
    }
    return v;
}

// Periodic Voronoi conchoidal meltwater scallop field: x = cup depth, y = sharp cusp ridge distance
vec2 scallopCellZ(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    float d1 = 4.0;
    float d2 = 4.0;
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            vec2 g = vec2(float(dx), float(dy));
            float cy = wrapMod(i.y + g.y, repY);
            vec2 id = vec2(i.x + g.x, cy);
            vec2 o = vec2(hashCell(ivec2(id)), hashCell(ivec2(id + vec2(17.0, 41.0))));
            vec2 r = g + vec2(0.16) + 0.68 * o - f;
            float d = dot(r, r);
            if (d < d1) {
                d2 = d1;
                d1 = d;
            } else {
                d2 = min(d2, d);
            }
        }
    }
    return vec2(sqrt(d1), sqrt(d2) - sqrt(d1));
}

float caveCenterX(float pz) {
    float a = pz * (TAU / PERIOD_Z);
    return 1.19*sin(2.0*a-0.73)+0.671*cos(a+0.13)-2.91*exp(5.4*(cos(a-3.36)-1.0))+0.81*exp(9.4*(cos(a-4.61)-1.0));
}
float bell(float x) { return exp(-x*x); }
// Coordinates across each wall run through the stratigraphy. Warping
// the layers before the melt cells keeps facets on the eroded surface.
float wall(float y, float z, float side, float arch) {
    float a = z*(TAU/PERIOD_Z);
    float swell = noise2Z(vec2(y*0.94+7.33*side,z*0.25),6.0);
    float fault = noise2Z(vec2(0.217*y-0.96*side,z*0.75+0.063*y),18.0);
    float slice = z-0.231*y+0.312*side*swell+0.17*sin(1.42*y+a);
    float u = y+0.79*(fault-0.5)+0.25*(swell-0.5)+0.43*cos(2.0*a-1.31*side+y*0.79)+0.36*sin(a+0.43*y);
    float driftRock = noise2Z(vec2(u*0.68+4.81*side,slice*0.625),15.0);
    float b = noise2Z(vec2(1.45*u+3.17*side,slice*0.75+0.29*u),18.0);
    float fold = u+0.37*driftRock+0.131*b;
    vec2 sc = scallopCellZ(vec2(fold*1.05+side*4.17+0.43*b,slice*1.625+0.23*u+0.48*driftRock),39.0);
    float scoop = (0.221*sq(sc.x)-0.052);
    float keel = abs(sin(2.616*fold+a*2.0+0.57*side))*0.073;
    float rib = 0.004*abs(sin(17.4*fold+a*3.0+2.81*b));
    float iceRun = 0.084*sin(12.41*u+3.0*a);
    float rumple = 0.017*noise2Z(vec2(13.0*u+side+iceRun,z*6.25),150.0);
    float shear = 0.093*sin(1.71*y+1.14*swell)+0.331*b;
    float flutes = noise2Z(vec2(0.455*y+side*14.0,slice*1.25+shear),30.0);
    float shatter = 0.249*sqrt(sq(2.0*flutes-1.0)+0.09)+0.071*swell*bell(3.62*sc.y);
    float ledges = smoothstep(0.32,0.59,flutes)*(0.41+0.59*swell);
    float ice = scoop+keel+rib+0.79*(driftRock-0.53)+0.24*(b-0.47)+rumple;
    ice += (0.43+0.57*smoothstep(0.46,1.69,y))*(0.74*shatter-0.17+0.41*ledges);
    float neck = smoothstep(0.83,3.16,y)*(1.0-smoothstep(3.07,5.78,y));
    float inlet = (1.0-smoothstep(0.0,1.91,y))*cos(a*3.0-1.21*side);
    float width = 3.14-0.34*arch+0.314*sin(a*2.0+side)+0.21*inlet;
    width -= (0.497-0.39*arch)*neck;
    width -= 0.208*bell((y-0.029)*3.51)*(0.66+0.69*b);
    width -= 0.35*side*sin(a*2.0+0.63*y-0.6);
    float room = mix(1.891,0.791,smoothstep(1.21,2.34,y));
    float cavity = width-ice-0.47*(fault-0.5)+0.369*bell((y-0.72)*0.99);
    return side*(0.5*(room+cavity)+0.5*sqrt(sq(room-cavity)+0.035));
}

// Pack wall positions in yz, vault soffit and snow cap in xz.
// The bore turns between vaults and cuts across the next sunlit rib.
vec4 draw(vec2 px) {
    float z = (px.y-0.5)*(24.0/768.0);
    float a = z*(TAU/PERIOD_Z);
    float y = (px.x-0.5)*(8.0/384.0);
    float x = (px.x-192.5)*(16.0/384.0);
    float dz = wrapMod(z-7.72+6.0,12.0)-6.0;
    float tight = 1.0-smoothstep(0.46,3.39,abs(dz));
    float mid = caveCenterX(z)+0.22*sin(2.0*a+y*1.02)*smoothstep(0.61,2.91,y);
    float left = mid+wall(y,z,-1.0,tight);
    float right = mid+wall(y,z,1.0,tight);
    float lx = x-caveCenterX(z);
    float fine = noise2Z(vec2(x*7.15,z*6.25),150.0);
    float ridge = noise2Z(vec2(x*1.31,z*0.875),21.0)+0.13*fine;
    float axis = lx+0.106*sin(3.0*a+0.79*lx);
    float chord = 1.0-sq(axis/2.52);
    float arc = 1.68*sqrt(0.5*(chord+sqrt(chord*chord+0.018)));
    float side = abs(dz+0.16*sin(2.24*x+a)+0.35*(ridge-0.53));
    float width = 1.03+0.17*abs(lx)+0.28*cos(a);
    float h = 0.61+0.05*sin(a*3.0)+arc+0.29*(ridge-0.51)+0.064*sin(3.9*lx-a);
    float throat = h+1.85*max(0.0,side-width);
    float crest = 3.31+0.18*lx+0.117*sin(a+3.62*x)+0.57*(ridge-0.49);
    crest += 1.946*smoothstep(1.04,5.21,abs(dz))+0.312*abs(lx);
    return vec4(left,right,throat,min(7.4,crest));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
