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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float breath;
uniform float curl;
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

// The narrow walls between irregular cavities form the trabecular
// lattice. Keep broad channels, small pits and fine grain separate.
// A second octave erodes the walls of the larger marrow spaces.
float trabecularWebCavity(vec2 uv, float field, float grit) {
  float cav = 0.0;
  for (int oct = 0; oct < 2; oct++) {
    float fOct = float(oct);
    float sc = mix(11.93, 29.7, fOct);
    vec2 p = uv * sc + vec2(field * 0.92 + fOct * 5.3, 0.25 * noise2(uv * 17.0));
    float a = 9.0;
    float b = 9.0;
    float key = 0.0;
    for (int i = 0; i < 9; i++) {
      vec2 cell = floor(p) + vec2(float(i % 3), float(i / 3)) - vec2(1.0);
      vec2 q = cell - p + vec2(hashCell(ivec2(cell)), hashCell(ivec2(cell + vec2(1.13, 4.71))));
      float r = dot(q, q);
      b = min(b, max(a, r));
      if (r < a) {
        a = r;
        key = hashCell(ivec2(cell + vec2(17.0, 21.0)));
      }
    }
    float webWall = sqrt(b) - sqrt(a);
    float cMask = smoothstep(0.097 + 0.051 * grit, 0.413, webWall) * smoothstep(0.371, 0.861, key + 0.307 * field);
    cav = max(cav, cMask * mix(1.0, 0.68, fOct));
  }
  return cav;
}

vec4 draw(vec2 pixel) {
    vec2 uv = pixel/640.0;
    float field = fbm(uv*8.77);
    float grit = noise2(uv*231.0);
    float cavity = trabecularWebCavity(uv,field,grit);
    float mineral = fbm(uv*49.0+vec2(field));
    float relief = 0.391*field+0.091*grit+0.211*mineral-0.371*cavity;
    return vec4(field,relief,cavity,grit);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
