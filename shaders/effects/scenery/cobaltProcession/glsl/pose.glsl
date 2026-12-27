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
uniform float ascend;
uniform float bankAngle;
uniform highp sampler2D landTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}


// The procession ascends on a rising curve. Keep the distant bends
// in the same frame as the nearest steps and the wind-carved valley.
float procession(float z, float t) {
    float a = 0.197*z+0.471*sin(t)+0.131*cos(2.0*t);
    return 0.061*z-(2.17+0.041*z)*sin(a)+0.37*sin(t*2.0+0.051*z);
}
float floorAt(vec2 p) {
    vec2 pixel = clamp(p/0.084+vec2(319.5,85.5),vec2(0.0),vec2(638.999,510.999));
    ivec2 i = ivec2(floor(pixel));
    vec2 f = fract(pixel);
    return mix(mix(texelFetch(landTex,i,0).r,texelFetch(landTex,i+ivec2(1,0),0).r,f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0).r,texelFetch(landTex,i+ivec2(1,1),0).r,f.x),f.y);
}


// Cull the far return behind the eye. Materials repeat once per loop,
// while the curve continues to rise past the last visible foreground tread.
vec4 draw(vec2 pixel) {
    float t = 6.28318530718*fract(time);
    int row = int(pixel.y);
    int groupId = row/6;
    int j = row%6;
    float k = float(groupId*4+j%4);
    float s = 128.0*fract((k-32.0*fract(time))/128.0)-6.0;
    float z = 0.81*s;
    float x = procession(z,t);
    float slope = (procession(z+0.405,t)-procession(z-0.405,t))/0.81;
    float bank = (0.031+bankAngle*0.117)*sin(0.197*z+0.47*sin(t));
    float height = s*(0.171+0.031*ascend)+0.00311*max(0.0,s-11.0)*max(0.0,s-11.0);
    vec3 center = vec3(x,height,z);
    // As step height falls below the pixel footprint, carry the rise
    // along the tread tangent so the outer stringer remains continuous.
    float pitch = (0.171+0.031*ascend+0.00622*max(0.0,s-11.0))/0.81;
    float incline = pitch/(1.0+slope*slope)*smoothstep(7.31,27.0,z)*0.97;
    vec3 axis = normalize(vec3(bank-incline*slope,1.0,-bank*slope-incline));
    vec3 right = normalize(cross(axis,vec3(slope,0.0,1.0)));
    vec3 front = cross(right,axis);
    float depth = 0.461*sqrt(1.0+slope*slope+incline*incline*(1.0+slope*slope)*(1.0+slope*slope))+0.139;
    float thickness = 0.189+0.121*smoothstep(9.0,31.0,z);
    float key = k-32.0*floor(k/32.0);
    vec3 extent = vec3(1.691,thickness,depth);
    if (j>=4) {
        float side = float(2*j-9);
        float lift = 0.031+(0.217+0.171*hashCell(ivec2(vec2(key,side))))*smoothstep(14.31,29.0,z);
        center += side*right*1.633+axis*(thickness-0.041);
        center.y += lift*0.5;
        extent = vec3(0.031,lift*0.5,0.031);
        axis = vec3(0.0,1.0,0.0);
        right = normalize(vec3(1.0,0.0,-slope));
        front = cross(right,axis);
        key = 41.0;
    }
    if (row>=192) {
        float id = float((row-192)/2);
        float side = float((row%2)*2-1);
        float seed = hashCell(ivec2(vec2(id+1.0,side+8.0)));
        float hz = 3.771+id*1.977+1.31*seed;
        float hx = side*(3.731+2.21*seed+id*0.177)+0.87*procession(hz,0.0);
        if (id==0.0) {
            hz = 5.61-0.117*side;
            hx = -5.019;
            if (side>0.0) { hx=4.61; }
        }
        float tall = 2.341+1.411*seed-0.51*smoothstep(0.0,0.5,side)*exp(-0.131*(id-3.0)*(id-3.0));
        float w = 0.117+0.117*seed;
        if (id==0.0) { tall=6.031-0.71*side; w=0.421; }
        float yaw = 0.091*side+0.29*(seed-0.5);
        center = vec3(hx,floorAt(vec2(hx,hz))+tall*0.5-0.911,hz);
        axis = vec3(0.0,1.0,0.0);
        right = vec3(cos(yaw),0.0,-sin(yaw));
        front = cross(right,axis);
        extent = vec3(w,tall*0.5,w);
        key = 42.0;
    }
    if (pixel.x<1.0) { return vec4(center,key); }
    if (pixel.x<2.0) { return vec4(right,extent.x); }
    if (pixel.x<3.0) { return vec4(axis,extent.y); }
    return vec4(front,extent.z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
