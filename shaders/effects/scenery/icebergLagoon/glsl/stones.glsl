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
uniform float icebergs;
uniform float glacierBlue;
uniform float ripples;
uniform float twilight;
uniform float warmth;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float wrapMod(float x, float m) { return x-m*floor(x/m); }

float shore(float x) {
    float t = x*0.2617993878;
    return 2.411+0.191*sin(t)+0.139*sin(3.0*t+0.36)+0.085*sin(8.0*t+2.17);
}
float sandLevel(vec2 p) {
    float dist = shore(p.x)-p.y;
    return 0.091*dist+0.007*sin(3.14159265*p.x+3.77*p.y)+0.009*cos(5.7595865*p.x-2.71*p.y);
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

// A patch of cobbles stores upper envelopes, not just color. Sample across
// cell boundaries and wrap the stone identity at the end of the track.
vec3 pebble(vec2 p, float count) {
    vec2 u = p*(count/24.0);
    float h = 0.0;
    float tone = 0.0;
    float slope = 0.0;
    // Every radius is below half a cell. Only the four cells
    // meeting at the nearest lattice vertex can cover this point.
    vec2 low = floor(u-vec2(0.5));
    for (int k = 0; k<4; k++) {
        vec2 cell = low+vec2(float(k%2),float(k/2));
        vec2 id = vec2(wrapMod(cell.x,count),cell.y);
        float s = hashCell(ivec2(id));
        vec2 center = vec2(hashCell(ivec2(id+vec2(78.0))),hashCell(ivec2(id+vec2(19.0))));
        vec2 delta = turn(u-cell-center,6.28*s);
        float width = 0.117+0.321*hashCell(ivec2(id+vec2(96.0)));
        vec2 q = delta*vec2(1.0,1.0+0.84*s);
        float rock = sqrt(max(0.0,width*width-dot(q,q)));
        float high = rock*(0.73+0.31*s)-0.179*width;
        if (high>h) {
            h = high;
            tone = s;
            slope = rock/width;
        }
    }
    return vec3(24.0*h/count,tone,slope);
}
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(0.0,32.0))/64.0;
    float d = shore(p.x)-p.y;
    float grit = noise2Z(p.yx*37.0,888.0);
    vec3 boulder = pebble(p,107.0);
    vec3 scree = pebble(p,272.0);
    float cover = smoothstep(0.347,0.709,fbm3Z(p.yx*1.25,30.0)+0.059*d);
    float island = smoothstep(0.31,0.82,cover+0.42*(boulder.y-0.16));
    boulder.x *= island*(0.51+0.639*smoothstep(0.11,0.782,d));
    boulder.z *= island;
    scree.x *= 0.124+0.641*cover;
    scree.z *= cover;
    vec3 stone = boulder;
    if (scree.x>boulder.x) { stone = scree; }
    float level = sandLevel(p)+(0.0027+0.0015*ripples)*(grit-0.5);
    return vec4(level+stone.x,stone.y,stone.z,grit);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
