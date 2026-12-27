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
uniform float wind;
uniform float bloom;
uniform float sunset;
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

float bell(float x) { return exp(-x*x); }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor(l/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

float flank(float v) { return step(0.0,v)*2.0-1.0; }
float pathX(float z) {
    float k = 0.628318531*z;
    return 0.274*sin(k)+0.084*sin(2.0*k-0.79);
}
float soilAt(float x) { return 0.061*x+0.041*abs(x); }
// Precompute the height, broken colour and individual lean of every
// stand in the repeating meadow. An irregular edge follows the track.
vec4 draw(vec2 pixel) {
    vec2 id = floor(pixel);
    float x = (pixel.x-512.0)/32.0;
    // The outlying columns also supply the transverse runs, whose
    // path margin is evaluated at their own world-space roots.
    float rowSeed = hashCell(ivec2(vec2(71.0,id.y)));
    float z = (id.y+0.37+0.251*rowSeed)/6.0;
    float a = hashCell(ivec2(id));
    float b = hashCell(ivec2(id+vec2(39.0,91.0)));
    float s = hashCell(ivec2(id+vec2(61.0,33.0)));
    vec2 uv = vec2(x,z)*0.1;
    float shrub = tile(uv*13.0,vec2(13.0));
    float herb = tile(uv*37.0,vec2(37.0));
    float margin = abs(x-pathX(z))+0.083*(herb-0.5)+0.079*(shrub-0.5);
    float h = (0.073+0.299*a+0.357*shrub+0.169*b*b)*smoothstep(0.071,0.527,margin);
    float bend = 0.067*(s-0.5)+0.021*(b-0.5);
    float shade = 0.073+0.63*sq(b)+0.47*sq(herb)+0.49*sq(shrub);
    return vec4(h,bend,shade,s);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
