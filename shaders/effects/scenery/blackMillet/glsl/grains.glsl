#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float wind;
uniform float ember;
uniform highp sampler2D poseTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }

vec3 arch(vec3 a, vec3 b, vec3 c, float u) {
    return mix(mix(a,b,u),mix(b,c,u),u);
}

// The glumes spiral around the live rachis. Each one follows its own
// taper and projects a long fine awn beyond its seed.
vec4 draw(vec2 pixel) {
    int i = int(pixel.y)*4+1;
    // The near heads from the side and rear arcs follow the front heads.
    if (i>=273) { i += 688; }
    float k = floor(pixel.x/3.0);
    vec4 a = texelFetch(poseTex,ivec2(0,i),0);
    vec4 b = texelFetch(poseTex,ivec2(1,i),0);
    vec4 c = texelFetch(poseTex,ivec2(2,i),0);
    float seed = hashCell(ivec2(vec2(k,float(i))));
    float turnKey = hashCell(ivec2(vec2(k+23.0,float(i))));
    float u = (k+0.17+0.661*turnKey)/72.0;
    vec3 p = arch(a.xyz,b.xyz,c.xyz,u);
    vec3 axis = normalize(mix(b.xyz-a.xyz,c.xyz-b.xyz,u));
    vec3 side = normalize(cross(axis,vec3(0.0,0.0,1.0)));
    float angle = k*2.399963+6.283*b.w+0.88*seed;
    vec3 radial = side*cos(angle)+cross(axis,side)*sin(angle);
    float r = a.w*(0.36+0.65*sqrt(sat(1.0-sq(2.0*u-1.0))))*(1.0-0.48*u*u);
    vec3 foot = p+0.26*r*radial;
    vec3 end = foot+radial*r*(0.817+0.884*sq(turnKey))+axis*r*(1.31+1.32*seed);
    if (int(pixel.x)%3==2) {
        float flex = 0.16*sin(12.56637*fract(time)+4.17*u+b.w);
        vec3 sweep = axis*(0.51+0.79*seed)+radial*(0.06+0.43*turnKey);
        vec3 whisker = mix(foot,end,0.87)+r*(sweep+vec3(0.0,flex*wind-0.18,0.0));
        return vec4(whisker,seed);
    }
    if (int(pixel.x)%3==0) { return vec4(foot,r*(0.231+0.109*seed)); }
    return vec4(end,seed);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
