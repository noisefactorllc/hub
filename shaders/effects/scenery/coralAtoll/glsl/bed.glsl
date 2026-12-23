#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float wrapMod(float x, float m) { return x-m*floor(x/m); }

float bend(float z) {
    float p = z*0.3490658504;
    return 0.303*sin(p)+0.188*cos(2.0*p+1.34)+0.043*sin(5.0*p);
}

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

// The highest of the overlapping outcrops defines the bed, including each
// clast's crown. The shell seed and relative rise control albedo and pores.
vec3 outcrop(vec2 p, float count) {
    vec2 u = p*(count/18.0);
    float h = 0.0;
    float tone = 0.0;
    float crown = 0.0;
    for (int i = 0; i<9; i++) {
        vec2 g = floor(u)+vec2(float(i%3),float(i/3))-vec2(1.0);
        vec2 st = vec2(g.x,wrapMod(g.y,count));
        float a = hashCell(ivec2(st+vec2(7.0)));
        vec2 v = u-g-vec2(hashCell(ivec2(st+vec2(12.0))),hashCell(ivec2(st+vec2(43.0))));
        v = turn(v,6.28*a);
        v.y *= 0.71+0.7*hashCell(ivec2(st+vec2(109.0)));
        float r = 0.227+0.417*hashCell(ivec2(st));
        float cap = sqrt(max(0.0,r*r-dot(v,v)));
        float high = (cap-0.125*r)*(0.58+0.62*a);
        if (high>h) {
            h = high;
            tone = a;
            crown = cap/r;
        }
    }
    return vec3(h*18.0/count,tone,crown);
}
vec4 draw(vec2 pixel) {
    vec2 p = vec2(pixel.x-288.0,pixel.y-1.0)/60.0;
    float x = abs(p.x-bend(p.y));
    float grains = noise2Z(p*29.0,522.0);
    float f = fbm3Z(p*(16.0/18.0),16.0);
    float surf = 0.011*sin(p.x*17.0+2.443461*p.y+f*6.2)+0.004*grains;
    float edge = x+1.11*(f-0.49);
    float ledge = smoothstep(0.91,3.21,edge);
    vec3 b = outcrop(p,29.0);
    vec3 c = outcrop(p,83.0);
    vec3 d = outcrop(p,107.0);
    float mixin = smoothstep(0.61,1.44,edge+0.31*(b.y-0.5));
    float reef = 1.611*ledge+(0.09+0.46*ledge)*(fbm3Z(p*2.0,36.0)-0.44);
    float g = b.x*(0.67+0.66*mixin)+c.x*0.97+d.x*0.93;
    float shell = (g-0.026+0.046*(grains-0.37))*mixin+max(0.0,c.x-0.032)*0.51+0.59*max(0.0,d.x-0.046);
    // Small corallites thicken the shallow flanks. Corrugated folds
    // emerge only at the crowns of larger boulder corals.
    float tissue = smoothstep(0.21,0.81,b.y+0.48*c.y-0.13)*smoothstep(0.07,0.62,b.z)*mixin;
    float flute = sq(cos(fbm3Z(p*7.0,126.0)*14.0+p.x*17.0));
    float relief = (0.019+0.043*flute+0.101*b.z)*tissue;
    return vec4(reef+surf*(1.0-ledge)+shell+relief, max(mixin,0.43*smoothstep(0.052,0.11,c.x)), tissue, mix(mix(c.z,b.z,0.41),flute,tissue));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
