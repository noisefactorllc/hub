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
uniform float rift;
uniform float sunHeight;
uniform float dust;
uniform float wind;
uniform float ash;
uniform float unfold;
uniform float upheaval;
uniform float particles;
uniform float focus;
uniform float aperture;
out vec4 fragColor;


// Integer avalanche keeps the same masonry and rock field on both backends.
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

vec2 spin(vec2 p, float a) {
    return vec2(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

// Store the inverse basis and half extents of each solid once per frame.
// Both the camera and the sun trace exactly the same moving architecture.
vec4 block(int column, vec3 center, vec3 halfSize, float yaw, float roll, float rake, float circuit) {
    float c = cos(yaw);
    float s = sin(yaw);
    float a = cos(roll);
    float b = sin(roll);
    if (column == 0) { return vec4(center,circuit); }
    if (column == 1) { return vec4(a*c,b-rake,a*s,halfSize.x); }
    if (column == 2) { return vec4(-b*c,a,-b*s,halfSize.y); }
    return vec4(-s,0.0,c,halfSize.z);
}

vec4 draw(vec2 pixel) {
    int col = int(pixel.x);
    int row = int(pixel.y);
    int groupId = row/10;
    int item = row-groupId*10;
    float phase = 6.28318530718*fract(time);
    if (groupId < 5) {
        int i = groupId;
        int j = item;
        if (groupId == 1 && j >= 5) { j += 1; }
        if (groupId >= 2) {
            i = 2+(groupId-2)*3+item/3;
            j = (item%3)*2;
        }
        float k = float(i);
        vec2 site = vec2((hashCell(ivec2(vec2(k,3.0)))-0.5)*109.0,49.0+k*6.0);
        float h = 5.0+21.0*hashCell(ivec2(vec2(k,7.0)));
        float angle = -0.36+0.5*hashCell(ivec2(vec2(k,8.0)));
        float lean = 0.17*(hashCell(ivec2(vec2(k,6.0)))-0.5);
        if (i == 0) { site = vec2(-6.4,20.0); h = 12.1; angle = -0.43; lean = 0.115; }
        if (i == 1) { site = vec2(15.8,35.0); h = 11.9; angle = -0.24; lean = -0.19; }
        if (i == 2) { site = vec2(-23.0,34.0); h = 9.6; lean = 0.26; }
        if (i == 3) { site = vec2(4.0,49.0); h = 6.8; }
        float gap = 0.012+0.083*rift;
        // Local offsets, half widths and unequal crowns form a broken gate.
        vec3 spec = vec3(-0.068,0.068,1.0);
        float depth = 0.102;
        float z = 0.0;
        if (j == 1) { spec = vec3(gap+0.036,0.036,0.91); }
        if (j == 2) { spec = vec3(-0.161,0.024,0.77); depth = 0.071; }
        if (j == 3) { spec = vec3(-0.106,0.016,0.64); z = -0.101; depth = 0.018; }
        if (j == 4) { spec = vec3(0.0,0.205,0.14); depth = 0.15; }
        if (j == 5) { spec = vec3(-0.066,0.002,1.059); depth = 0.003; }
        if (j == 6) { spec = vec3(-0.22,0.073,0.075); depth = 0.17; }
        if (j == 7) { spec = vec3(0.19,0.104,0.052); depth = 0.18; }
        if (j == 8) { spec = vec3(-0.093,0.0012,1.025); depth = 0.002; }
        if (j == 9) { spec = vec3(-0.044,0.0008,1.086); depth = 0.001; }
        if (i == 1) {
            if (j == 0) { spec = vec3(-0.12,0.12,0.79); }
            if (j == 1) { spec = vec3(gap+0.018,0.018,1.16); depth = 0.055; }
            if (j == 2) { spec = vec3(-0.253,0.012,0.49); }
            if (j == 3) { spec = vec3(-0.082,0.08,0.84); z = 0.06; }
        }
        vec2 delta = h*vec2(cos(angle)*spec.x-sin(angle)*z,sin(angle)*spec.x+cos(angle)*z);
        float y = 0.5*h*spec.z-1.0;
        delta += vec2(cos(angle),sin(angle))*lean*y;
        float circuit = 0.0;
        if (row == 0) { circuit = -1.0; }
        return block(col,vec3(site.x+delta.x,y,site.y+delta.y),vec3(h*spec.y,y+2.0,h*depth),angle,0.0,lean,circuit);
    }
    if (groupId < 10) {
        // Counter-rotating broken rings and a plinth.
        float k = float((groupId-5)*10+item);
        if (groupId == 9 && item == 6) {
            return block(col,vec3(-33.0,0.3,25.0),vec3(3.5,0.63,1.2),-0.47+0.44*sin(phase),0.0,0.0,0.0);
        }
        if (groupId >= 8) { k = 28.0+float((groupId-8)*7+item); }
        if (k >= 30.0) { k += 2.0; }
        if (k >= 41.0) { k += 1.0; }
        vec3 hub = vec3(-33.0,7.3+0.7*sin(phase),25.0);
        float yaw = -0.47+0.44*sin(phase);
        float seed = hashCell(ivec2(vec2(k,81.0)));
        float a = k*0.224399475+phase;
        float spread = smoothstep(0.38,0.99,sin(3.0*a-2.0*phase));
        float radius = 5.15+unfold*spread*(0.55+seed*1.8);
        vec3 size = vec3(0.53,0.75+0.43*seed,0.84+0.42*seed);
        float z = 0.42*sin(2.0*a+phase);
        if (k >= 28.0) {
            a = (k-28.0)*0.392699082-phase;
            radius = 3.42+0.18*sin(3.0*a+phase);
            size = vec3(0.61,0.16,0.33);
            z = -0.8+0.65*sin(phase+a*2.0);
        }
        vec2 xy = spin(vec2(0.0,radius),a);
        vec2 xz = spin(vec2(xy.x,z),yaw);
        return block(col,hub+vec3(xz.x,xy.y,xz.y),size,yaw,a,0.0,0.075);
    }
    if (groupId < 12) {
        if (row == 100) {
            return block(col,vec3(32.0,1.4,26.0),vec3(0.44,3.3,0.52),0.4,0.0,0.0,0.0);
        }
        float k = float((groupId-10)*7+item-1);
        float f = k/12.0;
        float lift = unfold*(0.5+0.5*sin(2.0*phase-f*4.5));
        float y = 5.45+0.46*k+lift*(1.3+3.2*f);
        float width = 0.46+5.45*f*f;
        float angle = 0.28+0.43*sin(phase+f*2.5)+lift*0.64;
        return block(col,vec3(32.0,y,26.0),vec3(width,0.20,width*0.69),angle,0.0,0.0,0.038);
    }
    if (groupId == 12) {
        float a = float(item)*0.6981317+phase;
        vec3 p = vec3(32.0+6.8*cos(a),6.5+3.9*sin(2.0*a+phase),26.0+5.0*sin(a));
        return block(col,p,vec3(0.115,0.64+0.46*cos(3.0*a),0.19),a,0.39*sin(a+phase),0.0,0.09);
    }
    int bank = groupId-13;
    vec3 root = vec3(11.6,0.0,15.0);
    float size = 1.0;
    if (bank == 1) { root = vec3(-19.5,0.0,13.0); size = 0.73; }
    if (bank == 2) { root = vec3(46.0,0.0,41.0); size = 2.35; }
    float k = float(item);
    float wave = sin(phase*2.0-k*0.57+float(bank)*2.1);
    float h = size*(2.1+0.49*k+unfold*(1.2+1.2*wave));
    float tilt = 0.78-0.165*k+0.29*wave*unfold;
    vec3 foot = root+size*vec3((k-4.0)*0.68,-0.5,k*0.54);
    vec2 mid = spin(vec2(0.0,h*0.5),tilt);
    return block(col,foot+vec3(mid,0.0),vec3(0.13*size,h*0.53,0.48*size),-0.2,tilt,0.0,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
