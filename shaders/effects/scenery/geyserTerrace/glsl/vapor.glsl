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
uniform float altitude;
uniform float steam;
uniform float minerals;
uniform float turquoise;
uniform float sunlight;
uniform float warmth;
uniform sampler2D basinTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
const float TIER_SCALE = 3.08;
float wrapMod(float x, float m) { return x-m*floor(x/m); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hash21(ivec2(i)),hash21(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hash21(ivec2(i+vec2(0.0,1.0))),hash21(ivec2(i+vec2(1.0))),f.x),f.y);
}

float sat(float x) { return clamp(x,0.0,1.0); }
float sq(float x) { return x*x; }
float bell(float x) { return exp(-x*x); }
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

float fbm4(vec2 p) {
    float s = 0.0;
    float a = 0.5;
    vec2 q = p;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

float eddy(vec3 p, float rep) {
    vec3 b = floor(p);
    vec3 f = fract(p);
    f = f*f*(vec3(3.0)-2.0*f);
    vec2 uv = b.xy+vec2(39.0,91.0)*wrapMod(b.z,rep);
    float a = mix(hash21(ivec2(uv)),hash21(ivec2(uv+vec2(1.0,0.0))),f.x);
    float c = mix(hash21(ivec2(uv+vec2(0.0,1.0))),hash21(ivec2(uv+vec2(1.0))),f.x);
    uv = b.xy+vec2(39.0,91.0)*wrapMod(b.z+1.0,rep);
    float d = mix(hash21(ivec2(uv)),hash21(ivec2(uv+vec2(1.0,0.0))),f.x);
    float e = mix(hash21(ivec2(uv+vec2(0.0,1.0))),hash21(ivec2(uv+vec2(1.0))),f.x);
    return mix(mix(a,c,f.y),mix(d,e,f.y),f.z);
}

// Adjacent slices share a texel pair, including the end of the flight.
vec2 mist(vec2 xy, float z, float t) {
    float x = xy.x;
    float y = xy.y;
    vec3 st = vec3(0.71*x,1.04*y,z*0.75);
    vec3 driftUV = vec3(0.33*sin(t),0.513*cos(t),0.131*cos(2.0*t));
    float twist = eddy(st+driftUV,18.0);
    float fold = eddy(st*2.0+vec3(1.29*twist)-driftUV,36.0);
    float burn = 0.73*twist+0.36*fold;
    float rho = 0.0;
    float band = floor(z/3.0);
    for (int i = -1; i <= 1; i++) {
        float k = band+float(i);
        float id = wrapMod(k,8.0);
        float seed = hash21(ivec2(vec2(id,17.0)));
        float origin = -6.61+13.74*seed;
        if (id == 1.0) { origin = 2.29; }
        if (id == 2.0) { origin = -3.29; }
        if (id == 3.0) { origin = -5.31; }
        if (id == 4.0) { origin = 1.29; }
        if (id == 5.0) { origin = 6.81; }
        float dz = z-3.0*(k+0.5);
        // Anchor to the same submerged ledge or pool that the camera sees.
        ivec2 cell = ivec2(int(480.5+(origin-0.5*(min(origin+5.625,0.0)+max(origin-5.625,0.0)))*(1024.0/24.0)),int((id+0.5)*128.0));
        vec2 bed = texelFetch(basinTex,cell,0).xy;
        float base = max(bed.x,bed.y)-0.076;
        float rise = y-base+0.55*(twist-0.5);
        float spread = 0.371+0.24*max(0.0,rise);
        float u = x-origin-0.17*rise+2.83*(burn-0.514)+0.29*sin(t+rise+id);
        float taper = 1.0-smoothstep(0.724,2.76+1.16*seed,rise+1.16*(fold-0.47));
        float plume = exp(-sq(u/spread)-sq((dz+0.91*(twist-0.5))/(0.72*spread+0.42)));
        rho += plume*taper*smoothstep(-0.28,0.24,rise);
    }
    float fine = eddy(st*4.0+vec3(1.63*twist)+driftUV,72.0);
    rho *= smoothstep(0.427,0.761,burn*0.72+0.29*fine);
    rho += 0.017*bell(1.91*(y-1.24))*fold;
    rho *= 1.0-smoothstep(9.1,12.61,abs(x));
    float illum = sat(0.31+0.51*fine+0.46*twist-0.39*rho);
    return vec2(rho,illum*rho);
}
vec4 draw(vec2 px) {
    vec2 tile = floor(px/vec2(128.0,48.0));
    vec2 q = px-tile*vec2(128.0,48.0)-vec2(0.5);
    float z = (tile.x+tile.y*8.0)*0.375;
    vec2 xy = vec2((q.x-64.0)*0.2,q.y*0.135);
    float t = TAU*fract(time);
    return vec4(mist(xy,z,t),mist(xy,wrapMod(z+0.375,24.0),t));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
