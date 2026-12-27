#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float heave;
uniform float wash;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
out vec4 fragColor;

float polar(float a) { return 2.0*step(0.0,a)-1.0; }
vec3 sun() { return normalize(vec3(0.739,0.367,1.0)); }

// The centre is specified as a half-integral column and an integer
// row. The nearest-site test and the ray walk use the same bisectors.
vec2 siteAt(vec2 p) {
    float row = floor(p.y*1.15470054+0.5);
    float shift = fract(0.5*row);
    vec2 site = vec2(floor(p.x-shift+0.5)+shift,row);
    vec2 q = p-vec2(site.x,site.y*0.8660254);
    if (0.5*abs(q.x)+0.8660254*abs(q.y)>0.5) {
        site += vec2(0.5*polar(q.x),polar(q.y));
    }
    return site;
}
vec2 centre(vec2 site) { return vec2(site.x,site.y*0.8660254); }
vec4 basalt(vec2 site) {
    ivec2 key = ivec2(floor(site)+vec2(36.0,40.0));
    if (key.x<0 || key.x>=72 || key.y<0 || key.y>=80) { return vec4(-97.0); }
    return texelFetch(poseTex,key,0);
}
vec3 sides(vec2 p) {
    return vec3(p.x,0.5*p.x+0.8660254*p.y,-0.5*p.x+0.8660254*p.y);
}

vec3 planeNormal(int i) {
    if (i==0) { return vec3(1.0,0.0,0.0); }
    if (i==1) { return vec3(0.5,0.0,0.8660254); }
    return vec3(-0.5,0.0,0.8660254);
}
vec4 columns(vec3 eye,vec3 ray,float start,float limit,bool extended) {
    vec2 site = siteAt(eye.xz+ray.xz*start);
    vec3 speed = sides(ray.xz);
    vec3 outward = 2.0*step(vec3(0.0),speed)-vec3(1.0);
    vec3 inverse = outward/max(vec3(0.0000001),abs(speed));
    float z = start;
    for (int i = 0; i<144; i++) {
        if (z>=limit) { break; }
        if (site.x< -36.0 || site.x>35.51 || site.y< -40.0 || site.y>39.0) { break; }
        if (!extended && (site.x< -28.0 || site.x>27.51 || site.y< -4.0 || site.y>31.0)) { break; }
        if ((extended || ray.z>0.0) && i%4==0) {
            vec4 reach = texelFetch(boundsTex,ivec2(0,int(site.y)+40),0);
            vec2 bounds = reach.xy;
            if (ray.z<0.0) { bounds = reach.zw; }
            if (ray.x>=0.0 && site.x>bounds.x+0.5) { break; }
            if (ray.y>=0.0 && eye.y+z*ray.y>bounds.y) { break; }
        }
        vec2 rel = eye.xz-centre(site);
        vec3 q = sides(rel);
        vec3 exitAt = (outward*0.5-q)*inverse;
        float end = min(exitAt.x,min(exitAt.y,exitAt.z));
        vec4 b = basalt(site);
        if (!extended && site.x<=-3.0 && site.y<=0.0) { b.x = -2.71; }
        if (b.x> -1.71 && eye.y+min(z*ray.y,end*ray.y)<b.x+0.071) {
            vec3 nearFace = (-outward*b.y-q)*inverse;
            float entry = max(nearFace.x,max(nearFace.y,nearFace.z));
            vec3 farFace = (outward*b.y-q)*inverse;
            float leave = min(limit,min(farFace.x,min(farFace.y,farFace.z)));
            float h = eye.y-b.x-dot(rel,b.zw);
            float v = ray.y-dot(ray.xz,b.zw);
            float top = -h*polar(v)/max(0.0000001,abs(v));
            if (v>0.0) { leave = min(leave,top); }
            if (extended && abs(v)<0.0000001 && h>0.0) { leave = entry; }
            vec3 n = vec3(0.0,1.0,0.0);
            if (v<0.0 && top>entry) {
                entry = top;
                n = vec3(-b.z,1.0,-b.w);
            } else {
                int face = 0;
                if (entry==nearFace.y) { face = 1; }
                if (entry==nearFace.z) { face = 2; }
                n = -outward[face]*planeNormal(face);
            }
            if (entry<leave && entry>start) {
                if (h+v*entry> -0.047) {
                    vec3 cap = vec3(-b.z,1.0,-b.w);
                    for (int j = 0; j<3; j++) {
                        for (int k = 0; k<2; k++) {
                            float s = 2.0*float(k)-1.0;
                            float bevel = 0.009+0.031*fract(37.31*b.y+141.37*b.z+0.713*float(j)+0.13*s);
                            float dv = v+s*speed[j];
                            float cut = (b.y-bevel-s*q[j]-h)*polar(dv)/max(0.0000001,abs(dv));
                            if (dv<0.0 && cut>entry) {
                                entry = cut;
                                n = cap+planeNormal(j)*s;
                            }
                            if (dv>=0.0) { leave = min(leave,cut); }
                        }
                    }
                }
                if (entry<leave) { return vec4(normalize(n),entry); }
            }
        }
        if (end==exitAt.x) { site.x += outward.x; }
        else if (end==exitAt.y) { site += outward.y*vec2(0.5,1.0); }
        else { site += outward.z*vec2(-0.5,1.0); }
        z = end;
    }
    return vec4(0.0,0.0,0.0,limit);
}
// Shared orthographic view from the low sun.
vec4 draw(vec2 pixel) {
    vec3 axis = sun()/sun().z;
    if (pixel.y>=256.0) {
        // Wide sun frame on the return side, with one more open
        // row behind every visible stack so a miss cannot shade it.
        vec2 origin = (pixel-vec2(0.0,256.0))*vec2(0.13671875,0.15625)-vec2(56.5,14.0);
        vec3 eye = vec3(origin,0.0)+axis*33.1;
        float start = max(0.01,(eye.x-34.91)/axis.x);
        vec4 hit = columns(eye,-axis,start,68.5,true);
        return vec4(hit.xyz,eye.z-hit.w);
    }
    if (pixel.x>=512.0) { return vec4(0.0,0.0,0.0,-97.0); }
    vec3 base = vec3((pixel-vec2(256.0,128.0))*0.061+vec2(-4.0,2.0),9.0);
    vec3 eye = base+axis*17.41;
    float start = max(0.01,(eye.x-27.0)/axis.x);
    vec4 hit = columns(eye,-axis,start,30.0,false);
    return vec4(hit.xyz,eye.z-hit.w);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
