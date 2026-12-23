#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float surf;
uniform float foam;
uniform float basalt;
uniform float horizonGlow;
uniform float mist;
uniform float exposure;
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

float wrapMod(float x, float m) { return x-m*floor(x/m); }

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

float fbm3Z(vec2 p, float repY) {
    float v = 0.0;
    float a = 0.52;
    vec2 q = p;
    float r = repY;
    for (int i = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

// Sweeping black-sand beach centerline curving gently along the sea-cave arcade
float coveCenterX(float pzLin) {
    float a = pzLin * (6.28318530718 / 24.0);
    return 0.72 * sin(a) - 0.24 * cos(2.0 * a + 0.4);
}

// The columns live on a staggered triangular lattice. Each vertical prism
// carries a broken ceiling interval, a separate ledge and a material key.
vec4 draw(vec2 pixel) {
    vec2 id = floor(pixel);
    float z = id.y*0.5;
    float x = (id.x-24.0+fract(0.5*id.y))*0.577350269;
    float h = hashCell(ivec2(id));
    float r = hashCell(ivec2(id+vec2(71.0)));
    float f = hashCell(ivec2(id+vec2(37.0)));
    float a = z*0.13089969;
    float cx = coveCenterX(z);
    float dx = x-cx;
    float bz = wrapMod(z+20.97,48.0)-24.0;
    float fold = fbm3Z(vec2(1.117*x,z*0.291666667),14.0)-0.451;
    float scar = (h-0.5)*(0.49+0.471*basalt);
    float left = -4.28+0.39*sin(4.0*a+0.79)-1.17*sin(2.0*a)+2.74*fold+scar;
    float slope = 1.831*max(0.0,left-dx);
    float crown = 3.517+slope+1.31*sin(2.0*a+0.731)-0.53*cos(5.0*a)+1.43*fold;
    float high = -3.0;
    float low = -4.0;
    float toe = -4.0;
    if (dx<left) {
        high = min(crown,11.23)+1.71*scar;
    }
    float u = (dx-0.071-0.089*bz)/3.49;
    float radius = abs(u);
    float flank = smoothstep(2.411,7.011,dx);
    float taper = abs(bz+0.351*dx-0.491+0.631*fold);
    float deep = 4.29+0.917*cos(1.91*u)-1.071*flank+0.511*scar;
    float tip = 6.91-0.193*taper*taper+0.71*fold+0.911*scar;
    float dome = 6.317-0.377*max(0.0,dx)-1.31*flank-0.391*abs(bz)+scar+1.151*fold;
    float floorY = 0.543+3.179*sqrt(max(0.0,1.0-u*u))+0.21*sin(dx*2.17)+0.78*scar+1.14*fold;
    if (taper<deep+0.331*scar && dx<tip && dx> -6.7) {
        if (radius>=0.98 || high>0.0) { floorY = -3.0; }
        low = floorY;
        high = max(high,max(floorY+0.49+0.711*r,dome-0.731*max(dx-4.91,0.0)));
    }

    float buttress = (left+1.36+0.48*sin(2.91*x+0.26179939*z)-dx)*(0.682+0.81*r)+1.51*fold;
    float spit = length(vec2((dx-4.847)*0.731,bz*0.471));
    float pillar = 1.461-spit+0.531*scar;
    toe = max(buttress-0.471,pillar*2.01-0.187+0.67*scar);
    if (f>0.59 && toe<0.5) { toe += 0.31*r; }
    float rubble = 0.629-length(vec2((dx+3.604-0.231*sin(4.0*a))*1.21,(z-3.71)*0.53));
    if (rubble> -0.25) { toe = max(toe,0.39*rubble+0.59*scar); }
    if (dx> -1.892 && dx<2.047) { toe = min(toe,-0.511); }
    // In the open bay the apron of rubble hugs the cliff foot.
    float bank = smoothstep(3.74,6.89,abs(bz));
    if (dx<0.0) { toe = min(toe,mix(4.0,-0.73*(dx+3.261),bank)); }
    return vec4(low,high,toe,h);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
