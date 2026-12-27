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
uniform float mist;
uniform float foliage;
uniform float water;
uniform float warmth;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }

float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(ivec2(vec2(i.x, y0))), hash21(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hash21(ivec2(vec2(i.x, y1))), hash21(ivec2(vec2(i.x + 1.0, y1))), u.x),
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

// Gently meandering coastal redwood ravine creek centerline.
float creekCenterX(float pzLin) {
    float a = pzLin * (TAU / PERIOD_Z);
    return 0.72 * sin(a) - 0.28 * cos(2.0 * a + 0.6);
}

// Search neighbouring cells so leaning shoulders continue across the lattice.
vec2 outcrop(vec2 p, float rows, float grit) {
    float pitch = PERIOD_Z/rows;
    vec2 g = p/pitch;
    vec2 best = vec2(-2.0,0.0);
    for (int j = -1; j<=1; j++) {
        for (int i = -1; i<=1; i++) {
            vec2 id = floor(g)+vec2(float(i),float(j));
            vec2 key = vec2(id.x+rows,wrapMod(id.y,rows));
            float a = hash21(ivec2(key));
            float b = hash21(ivec2(key+vec2(31.0,172.0)));
            float c = hash21(ivec2(key+vec2(-128.0,49.0)));
            vec2 d = g-id-vec2(0.18)-0.64*vec2(b,c);
            d.x += (a-0.5)*d.y;
            vec2 q = d/vec2(0.23+a*0.34,0.30+b*0.38);
            float r = dot(q,q);
            float cap = min(1.0-r,max(0.0,0.72-abs(0.32+q.x)*0.56-q.y*0.19));
            float hh = (cap*(0.40+0.47*a)-0.13+grit*0.18)*pitch;
            if (r<1.0 && hh>best.x) { best = vec2(hh,c); }
        }
    }
    return best;
}

// Bed, moving free surface, clast tint and exposed relief.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(256.0,0.0))/32.0;
    float t = fract(time)*TAU;
    float fine = fbm3Z(p*6.5,156.0)-0.42;
    float clump = fbm3Z(p*1.25,30.0)-0.44;
    float coarse = noise2Z(p*0.5,12.0)-0.5;
    float x = abs(p.x-creekCenterX(p.y))+coarse*0.86+clump*0.36;
    float bank = smoothstep(1.94,6.37,x);
    float h = -0.185+smoothstep(0.51,2.11,x)*0.248+bank*2.12+smoothstep(5.1,8.0,x)*2.77;
    h += (0.075+0.31*bank)*fine+(0.12+0.79*bank)*clump+bank*coarse*0.85;
    vec2 pebbles = outcrop(p,152.0,fine);
    vec2 slabs = outcrop(p,49.0,fine);
    vec2 blocks = outcrop(p,17.0,clump+fine*0.45);
    float grit = max(0.0,pebbles.x);
    float stone = slabs.x*(0.44+0.41*smoothstep(0.2,1.8,x));
    float chunk = blocks.x*smoothstep(1.03,2.31,x)-0.20+fine*0.075;
    float dh = max(grit,max(stone,chunk));
    float tint = mix(pebbles.y,slabs.y,step(grit,stone));
    tint = mix(tint,blocks.y,step(max(grit,stone),chunk));
    float riffle = sin(13.0*TAU*p.y/PERIOD_Z+3.0*t+p.x*3.5+clump*2.6);
    float rip = noise2Z(vec2(p.x*5.5,p.y*7.0+1.3*sin(t)),168.0)-0.5;
    float chop = sin(48.0*TAU*p.y/PERIOD_Z+6.0*t+fine*1.9-6.8*p.x);
    float level = (0.0036*riffle+0.0058*rip+0.00165*chop)*(0.48+0.82*sat(water));
    return vec4(h+dh,level,tint,dh);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
