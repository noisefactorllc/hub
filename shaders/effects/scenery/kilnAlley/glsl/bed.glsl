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

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

// Drainage follows the switch in the lane. Edge boulders and inset
// fragments are measured in the same height field as the fired pavers.
float bend(float z) {
    float front = -0.331+0.317*sin(0.67*z+0.71)+0.191*sin(z*1.031);
    float farLane = -0.219+0.791*sin(z*0.671)+0.39*cos(z*0.39-1.0);
    return mix(front,farLane,smoothstep(5.0,11.0,z));
}
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(192.5,0.5))/vec2(80.0,48.0);
    float x = p.x-bend(p.y);
    float moss = noise2(p*3.91);
    float grit = noise2(p*19.37);
    float verge = smoothstep(0.411,1.191,abs(x)+0.237*(moss-0.391));
    float bank = verge*smoothstep(1.137,3.91,p.y);
    float rise = smoothstep(7.71,12.71,p.y);
    float shelf = floor((p.y+0.197*x+0.13*moss)*1.31);
    float stair = 0.141*(shelf-12.0)-0.081*(p.y-9.71);
    vec2 st = p*mix(vec2(3.27,5.391),vec2(1.93,3.81),rise);
    st.x += 0.131*sin(p.y*0.731)+0.271*noise2(p*0.81);
    st.y += 0.077*sin(1.31*p.x+0.69*p.y)+0.057*(grit-0.5);
    st.x += 0.51*floor(st.y)+0.171*hashCell(ivec2(vec2(floor(st.y),7.0)));
    float seed = hashCell(ivec2(floor(st)));
    vec2 edge = fract(st)-vec2(0.5);
    float margin = min(0.5-abs(edge.y),(0.5-abs(edge.x))*1.71);
    float bevel = smoothstep(-0.031,0.113,margin+0.061*(grit-0.53));
    float base = 0.023+0.017*seed+0.019*(seed-0.47)*edge.x+0.011*(moss-0.5);
    float bed = base-0.017*(1.0-bevel)+0.0037*(grit-0.5);
    vec2 shard = p*2.391;
    float fire = hashCell(ivec2(floor(shard)+vec2(11.0)));
    vec2 q = turn(fract(shard)-vec2(0.5),6.28*fire);
    float gap = max(length(q+vec2(0.071,0.0))-0.31,max(-q.x+0.071*q.y-0.141,abs(q.y)-0.111-0.57*q.x));
    float mask = step(0.571,fire)*(1.0-smoothstep(-0.039,0.037,gap));
    bed = mix(bed,0.057+0.067*q.y+0.119*q.x*q.x,mask);
    float chock = 0.0;
    for (int j = 0; j<2; j++) {
        vec2 grid = p*(2.431+3.71*float(j));
        vec2 cell = floor(grid);
        vec2 d = fract(grid)-vec2(0.5);
        float k = hashCell(ivec2(cell+vec2(71.0)));
        float b = sqrt(max(0.0,0.253-dot(d,d)));
        chock += b*(0.29+0.31*k)/(1.0+1.73*float(j));
    }
    float depth = bank*(0.017+0.791*chock+0.059*(grit-0.51))*smoothstep(1.73,8.1,p.y);
    float left = smoothstep(-0.841,-0.17,-p.x-1.91);
    float support = smoothstep(0.21,0.93,p.x+0.17*(moss-0.5));
    float slope = smoothstep(2.57,4.57,p.y);
    bed += depth*mix(1.0-0.91*left,1.0,smoothstep(7.31,11.31,p.y))+rise*stair;
    bed += support*(0.571*chock+0.101*moss+0.031*grit)*(1.0-0.919*rise);
    bed += 0.29*left*chock*slope;
    bed += (0.039+0.23*chock)*verge*rise;
    bed += 0.031*verge*(grit-0.5)+0.019*rise*moss;
    float underShelf = smoothstep(0.701,0.913,p.x)*(1.0-smoothstep(3.611,4.323,p.y));
    bed = mix(bed,min(bed,0.551-0.117*p.y+0.071*(moss-0.5)),underShelf);
    return vec4(bed,seed,bevel*(1.0-bank)+0.51*bank,mask*(1.0-bank));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
