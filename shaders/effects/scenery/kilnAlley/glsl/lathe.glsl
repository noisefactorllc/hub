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
uniform float heat;
uniform float glaze;
uniform float focus;
uniform float motes;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }

float gradeY(float z) { return 0.117*z; }

// A thrown section is stored as pairs of profile nodes with adjacent slopes.
// The upper nodes turn inward, so the lip and open mouth remain visible.
vec2 profile(float v, float family, float seed) {
    float y = min(1.0,v*0.0833333333);
    float belly = sqrt(max(0.071,1.0-0.681*sq((y-0.437)*2.11)));
    float shoulder = smoothstep(0.617,0.911,y);
    float radius = mix(belly,0.51+0.171*seed,shoulder);
    if (family>0.5 && family<1.5) {
        radius = mix(0.27,1.0,sqrt(y))*0.941;
    }
    if (family>1.5 && family<2.5) {
        radius = mix(sqrt(max(0.091,1.0-0.611*sq((y-0.317)*2.49))),0.511,shoulder);
    }
    if (family>2.5) { radius = mix(belly,0.291,shoulder); }
    if (v==11.0) { y = 0.931; radius *= 0.971; }
    if (v==12.0) { y = 0.941; radius *= 1.061; }
    if (v==13.0) { y = 0.977; radius *= 1.123; }
    if (v==14.0) { y = 1.0; radius *= 1.061; }
    if (v==15.0) { y = 1.001; radius *= 0.951; }
    if (v==16.0) { y = 0.981; radius *= 0.897; }
    if (v==17.0) { y = 0.89; radius *= 0.891; }
    if (v==18.0) {
        y = 0.21;
        radius *= 0.89;
        // A shallow bowl narrows sharply below the belly.
        if (family==1.0) { radius = 0.471; }
    }
    return vec2(radius,y);
}

vec4 draw(vec2 pixel) {
    int i = int(pixel.y);
    int j = int(pixel.x);
    float id = float(i);
    float a = hashCell(ivec2(vec2(id,0.31)));
    float b = hashCell(ivec2(vec2(id,3.71)));
    float family = floor(3.97*b);
    float r = 0.14+0.091*a;
    float h = 0.319+0.21*b;
    int slot = max(i-8,0);
    float block = float(slot/12);
    float tier = float((slot/4)%3);
    float span = float(slot%4);
    float z = 1.791+2.671*block;
    float floorY = 0.117*z+0.416+0.689*tier;
    vec3 root = vec3(1.891+0.131*a,floorY,z+(span-1.5)*0.571);
    if (family==1.0) { h *= 0.47; }
    if (i==0) { root = vec3(1.469,0.6195,1.511); r=0.369; h=0.819; family=0.0; }
    if (i==1) { root = vec3(1.373,0.6195,2.261); r=0.327; h=0.739; family=2.0; }
    if (i==2) { root = vec3(1.433,0.6195,3.047); r=0.441; h=1.157; family=0.0; }
    if (i>=3 && i<6) { root = vec3(0.996,0.6195+0.037*(id-3.0),2.661); r=0.143; h=0.133; family=1.0; }
    if (i==6) { root = vec3(-1.191,gradeY(6.317)+0.037,6.317); r=0.261; h=0.673; family=3.0; }
    if (i==7) { root = vec3(1.307,gradeY(4.462)+0.338,4.311); r=0.259; h=0.671; family=0.0; }
    if (block==0.0 && i>=8) {
        root.x = 2.111;
        if (tier<0.5) { root.x = 2.199; r*=0.73; }
    }
    if (j==0) { return vec4(root,r); }
    if (j==1) { return vec4(h,family,a,glaze); }
    float v = float(j-2);
    vec2 ratios = vec2(r,h);
    vec2 below = profile(max(0.0,v-1.0),family,a)*ratios;
    vec2 here = profile(v,family,a)*ratios;
    vec2 above = profile(min(18.0,v+1.0),family,a)*ratios;
    vec2 tangent = normalize(above-below);
    return vec4(here,tangent.y,-tangent.x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
