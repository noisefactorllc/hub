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

float phase() { return 6.28318530718*fract(time); }
float shore(float x) {
    float t = x*0.2617993878;
    return 2.411+0.191*sin(t)+0.139*sin(3.0*t+0.36)+0.085*sin(8.0*t+2.17);
}
float sandLevel(vec2 p) {
    float dist = shore(p.x)-p.y;
    return 0.091*dist+0.007*sin(3.14159265*p.x+3.77*p.y)+0.009*cos(5.7595865*p.x-2.71*p.y);
}

// Each slab is the intersection of oblique cuts through a tilted block.
// Cache plane normals and offsets. The near and reflected rays intersect
// the identical solids, including the submerged edges.
vec4 draw(vec2 pixel) {
    float j = floor(pixel.x);
    float index = floor(pixel.y);
    float g = floor(index/5.0);
    float member = index-5.0*g;
    float seed = hashCell(ivec2(vec2(g,7.0)));
    float heightSeed = hashCell(ivec2(vec2(g,19.0)));
    float x = 0.544+8.0*g;
    float z = 8.721+1.06*seed;
    float scale = 0.651+0.51*icebergs;
    float amp = 0.853+0.44*heightSeed;
    if (g>=3.0) {
        x = 3.17+6.0*(g-3.0);
        z = 12.13+2.73*seed;
        scale *= 0.694+0.161*seed;
        amp *= 1.371;
    }
    if (g>=7.0) {
        x = 3.98*(g-7.0)+1.71*heightSeed;
        z = 17.91+4.46*seed;
        scale *= 0.49;
        amp *= 0.71;
    }
    if (g>=13.0) {
        x = 2.998*(g-13.0)+2.17*seed;
        z = 24.9+11.72*heightSeed;
        scale *= 0.71+seed;
    }
    float t = phase();
    float shift = member-2.0;
    float a = hashCell(ivec2(vec2(index,2.0)));
    float b = hashCell(ivec2(vec2(index,1.0)));
    float c = hashCell(ivec2(vec2(index,8.0)));
    float h = 0.831*amp*mix(0.167,1.056,0.19+0.81*pow(abs(a),1.41));
    h *= 0.869+0.53*cos(1.31*shift+seed*8.73);
    if (g<1.0) { h *= 0.571; }
    if (g==1.0 && member<1.0) { h = h*2.43+0.31; }
    if (g==6.0) { h *= 0.639; }
    if (g==3.0) { h *= 1.391; }
    float tilt = (seed-0.5)*1.19+0.789*(c-0.5)+0.037*cos(t+g);
    if (g==1.0 && member<1.0) { tilt = -0.471; }
    float yaw = 0.531*(a-0.5)-0.673*seed;
    vec2 offset = turn(vec2(shift*0.794+(b-0.5)*0.49,(c-0.5)*1.663),-0.443*seed);
    vec3 pos = vec3(x+scale*offset.x+0.191*sin(t+g),0.125*h+0.027*sin(t+7.01*g),z+scale*offset.y+0.23*cos(t+g));
    vec3 radius = vec3(0.579+0.439*b,h,0.581+0.572*c)*scale;
    if (g==1.0 && member<1.0) { radius.z *= 0.613; radius.x *= 0.711; }
    if (g>=21.0) {
        float item = index-105.0;
        float row = floor(item/24.0);
        float u = item-24.0*row+0.729*(a-0.5)+0.137*sin(1.71*item);
        float v = shore(u)-0.859+0.646*row+(c-0.5)*0.891;
        float size = 0.046+0.162*b*b;
        if (row>1.5) { size *= 1.55; }
        if (row<0.5) { size *= 0.846; }
        if (row>2.5) {
            float home = item-72.0;
            float src = home+105.0+24.0*step(0.34,b);
            float along = hashCell(ivec2(vec2(src,2.0)));
            float towards = hashCell(ivec2(vec2(src,8.0)));
            float shiftU = 0.729*(along-0.5)+0.137*sin(1.71*(src-105.0));
            u = home+shiftU+0.212*cos(6.2831853*a);
            v = shore(home+shiftU)-0.859+0.646*step(0.34,b)+(towards-0.5)*0.891+0.157*sin(6.2831853*a);
            size = 0.022+0.067*c;
        }
        float bottom = sandLevel(vec2(u,v));
        pos = vec3(u,max(bottom,-0.045)-(0.013+0.116*abs(c-0.5))*size,v);
        tilt = 1.21*(c-0.5);
        yaw = a*6.28;
        radius = size*vec3(1.417,0.432+0.519*c,0.683+0.407*a);
    }
    if (g<21.0) {
        radius.x *= 1.09;
        radius.y *= 0.953;
        radius.z *= 1.128;
    }
    if (j<1.0) { return vec4(pos,length(radius)); }
    vec3 ux = vec3(cos(tilt)*cos(yaw),sin(tilt),cos(tilt)*sin(yaw));
    vec3 uz = vec3(-sin(yaw),0.0,cos(yaw));
    vec3 uy = cross(uz,ux);
    if (j<2.0) { return vec4(ux,radius.x); }
    if (j<3.0) { return vec4(uy,radius.y); }
    if (j<4.0) { return vec4(uz,radius.z); }
    vec2 id = vec2(index,j);
    float theta = j*2.39996+seed*8.0+0.31*hashCell(ivec2(id));
    vec3 dir = vec3(cos(theta),1.96*hashCell(ivec2(id+vec2(7.0)))-0.98,sin(theta));
    float bias = 0.812+0.231*hashCell(ivec2(id+vec2(33.0)));
    if (g==5.0 && j>9.5) {
        // Diagonal bedding breaks the shoulders of the tall paired floes.
        float side = sign(j-11.42);
        dir = vec3(side*(0.62+0.35*a),1.0,0.51*sign(j-10.49));
        bias = 0.788+0.058*b;
    }
    if (g>=21.0) { bias *= 0.697+0.334*hashCell(ivec2(id+vec2(11.0))); }
    vec3 nrm = normalize(dir)/radius;
    return vec4((nrm.x*ux+nrm.y*uy+nrm.z*uz)/length(nrm),bias/length(nrm));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
