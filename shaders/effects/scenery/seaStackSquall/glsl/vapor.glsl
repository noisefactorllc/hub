#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float swell;
uniform float squall;
uniform float horizonBreak;
uniform float spray;
uniform float basalt;
uniform float drift;
uniform float exposure;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// In each tile RG hold adjacent density slices. BA hold their
// vertical slopes for shading the underside of a rising curl.
vec2 layer(vec2 a, vec2 b, vec2 u, float z) {
    vec2 shift = vec2(193.0*z,73.0*z);
    float x = mix(hashCell(ivec2(a+shift)),hashCell(ivec2(vec2(b.x,a.y)+shift)),u.x);
    float y = mix(hashCell(ivec2(vec2(a.x,b.y)+shift)),hashCell(ivec2(b+shift)),u.x);
    return vec2(mix(x,y,u.y),y-x);
}

vec2 rolling(vec3 p, float rate) {
    vec3 q = fract(p)*rate;
    vec3 a = floor(q);
    vec3 b = a+vec3(1.0);
    b -= rate*floor(b/rate);
    vec3 f = fract(q);
    vec3 v = f*f*(vec3(3.0)-2.0*f);
    vec2 bits = mix(layer(a.xy,b.xy,v.xy,a.z),layer(a.xy,b.xy,v.xy,b.z),v.z);
    return vec2(bits.x,bits.y*f.y*(1.0-f.y)*6.0*rate);
}

// Round the low lobes of the thunderhead. The duplicated slice at
// each atlas edge keeps density and vertical shading continuous.
vec2 cauli(vec3 p) {
    vec3 g = 5.0*fract(p);
    vec3 cell = floor(g);
    vec3 f = fract(g);
    float sum = 0.0;
    float slope = 0.0;
    for (int i = 0; i < 27; i++) {
        vec3 off = vec3(float(i%3),float((i/3)%3),float(i/9))-vec3(1.0);
        vec3 seed = cell+off;
        seed -= 5.0*floor(seed/5.0);
        vec2 id = seed.xy+vec2(5.0*seed.z,0.0);
        vec3 shift = vec3(hashCell(ivec2(id)),hashCell(ivec2(id+vec2(0.0,17.0))),hashCell(ivec2(id+vec2(0.0,31.0))));
        vec3 d = f-off-vec3(0.5)-(shift-vec3(0.5))*0.77;
        float r = max(0.0,1.0-dot(d,d)*1.63);
        sum += r*r;
        slope -= 32.6*r*d.y;
    }
    return vec2(sum,slope);
}

vec2 sampleField(vec3 p) {
    vec2 base = rolling(p,4.0);
    vec2 mid = rolling(p+vec3(0.311,0.741,0.157),8.0);
    vec2 fine = rolling(p+vec3(0.112,0.471,0.719),16.0);
    vec2 ridge = rolling(p+vec3(0.217,0.357,0.633),32.0);
    vec2 lobes = cauli(p);
    return lobes*0.57+base*0.241+mid*0.107+fine*0.061+ridge*0.041;
}

vec4 draw(vec2 pixel) {
    vec2 tile = floor(pixel/65.0);
    vec3 p = vec3(floor(pixel)-tile*65.0,tile.x+8.0*tile.y)/64.0;
    vec2 a = sampleField(p);
    vec2 b = sampleField(p+vec3(0.0,0.0,1.0/64.0));
    return vec4(a.x,b.x,a.y,b.y);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
