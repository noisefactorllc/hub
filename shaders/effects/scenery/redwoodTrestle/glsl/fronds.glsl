#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunbeams;
uniform float mist;
uniform float foliage;
uniform float water;
uniform float warmth;
uniform sampler2D landTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }

float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Gently meandering coastal redwood ravine creek centerline.
float creekCenterX(float pzLin) {
    float a = pzLin * (TAU / PERIOD_Z);
    return 0.72 * sin(a) - 0.28 * cos(2.0 * a + 0.6);
}

vec4 channelAt(vec2 p) {
    vec2 grid = vec2(clamp(p.x*32.0+255.5,0.001,510.999),wrapMod(p.y*32.0-0.5,768.0));
    ivec2 i = ivec2(grid);
    ivec2 j = ivec2(i.x,(i.y+1)%768);
    vec2 f = fract(grid);
    vec4 a = mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(landTex,j,0),texelFetch(landTex,j+ivec2(1,0),0),f.x);
    return mix(a,b,f.y);
}

// A single stem position for bark and crown, including the deck clearing.
vec3 treeRoot(float row, float side, float fc) {
    float r = wrapMod(row,6.0);
    float a = hash21(ivec2(vec2(r*73.0+fc*31.0,side*190.0+50.0)));
    float b = hash21(ivec2(vec2(r*117.0+fc*59.0,side*290.0+130.0)));
    float z = (row+0.5)*4.0;
    float x = creekCenterX(z)+side*(4.71+fc*2.23+1.15*(a-0.5));
    float depth = z+(b-0.5)*2.1;
    return vec3(x,a,depth);
}
vec4 draw(vec2 pixel) {
    int groupId = int(pixel.y)/15;
    float j = float(int(pixel.y)%15);
    float row = float(groupId/2)+floor(fract(travel)*32.0)-3.0;
    float side = float(groupId%2)*2.0-1.0;
    float id = wrapMod(row,32.0);
    vec2 key = vec2(id,side);
    float seed = hash21(ivec2(key));
    float b = hash21(ivec2(key+vec2(103.0,19.0)));
    float a = hash21(ivec2(key+vec2(177.0,51.0+j)));
    float z = row*0.75+0.39*(seed-0.5);
    float x = creekCenterX(z)+side*(2.07+1.74*b);
    float bridge = wrapMod(z-0.45*x-1.5,PERIOD_Z)-12.0;
    if (abs(bridge)<1.64) { x += side*1.72; }
    vec3 foot = vec3(x,channelAt(vec2(x,z)).x-0.035,z);
    float t = TAU*fract(time);
    float theta = j*2.39996+seed*TAU;
    float sweep = 0.046*sin(t*2.0+theta*0.24+id)+0.028*sin(t*5.0+x);
    vec3 chord = vec3(cos(theta),0.17+0.067*j+0.22*a+sweep,sin(theta));
    float scale = (0.70+0.52*seed+0.27*a)*(1.09-0.024*j)*(0.86+0.27*sat(foliage));
    float species = 0.09+a*0.86;
    if (b>0.68) { species += 1.0; }
    if (groupId>=64) {
        int cluster = groupId-64;
        float trunkRow = floor(fract(travel)*6.0)+float(cluster/4);
        vec3 stem = treeRoot(trunkRow,side,0.0);
        float clearance = abs(wrapMod(stem.z-0.45*stem.x-1.5,PERIOD_Z)-12.0);
        float treeId = wrapMod(trunkRow,6.0);
        float tier = float((cluster/2)%2);
        a = hash21(ivec2(vec2(treeId+side*17.0,j+tier*52.0)));
        b = hash21(ivec2(vec2(treeId+side*131.0,83.0+tier)));
        foot = vec3(stem.x,3.21+3.18*b+2.98*tier+0.35*(a-0.5),stem.z);
        if (clearance*0.9119215<1.94) { foot.y = 60.0; }
        float yaw = (j-7.0)*0.39+4.73*b;
        chord = vec3(cos(yaw),0.13+0.49*(a-0.69)+0.043*sin(t*2.0+yaw+treeId),sin(yaw));
        species = 2.09+0.75*a;
        scale = 1.43+0.88*a+0.76*b;
    }
    vec3 along = normalize(chord);
    vec3 lateral = normalize(cross(along,vec3(0.0,1.0,0.0)));
    vec3 rise = normalize(cross(lateral,along));
    float roll = (a-0.5)*1.37+sweep;
    if (species>2.0) { roll = 0.56*sin(j*4.06+a)+0.27; }
    vec3 across = lateral*cos(roll)+rise*sin(roll);
    vec3 face = normalize(cross(across,along));
    if (pixel.x < 1.0) { return vec4(foot+0.5*along*scale,species); }
    if (pixel.x < 2.0) { return vec4(along,0.5*scale); }
    if (pixel.x < 3.0) { return vec4(across,0.14*scale); }
    float arch = 0.207+0.066*fract(species)+0.014*sin(17.03*species+2.0*t);
    if (species>2.0) { arch = 0.054+0.039*fract(species); }
    return vec4(face,arch);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
