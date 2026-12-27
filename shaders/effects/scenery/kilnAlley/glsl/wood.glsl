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
uniform float heat;
uniform float glaze;
uniform float focus;
uniform float motes;
uniform sampler2D bedTex;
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

float turnTime() { return fract(time)*6.28318530718; }
float bell(float x) { return exp(-x*x); }
float gradeY(float z) { return 0.117*z; }

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 shotEye() {
    float t = turnTime();
    float z = -0.041+0.79*(approach-0.5)+0.071*sin(2.0*t);
    return vec3(0.503+0.399*(travel-0.5),1.213+0.371*(altitude-0.5)+gradeY(z),z);
}
vec3 camera() {
    vec3 origin = shotEye();
    if (!rigChanged()) { return origin; }
    // Follow the grade between the firing chambers and the shelves.
    vec3 slide = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),3.5);
    float reach = 11.75;
    if (slide.z<0.0) { reach = 15.21; }
    float dz = slide.z/sqrt(1.0+(slide.z/reach)*(slide.z/reach));
    float z = origin.z+dz;
    float under = smoothstep(0.4,2.7,-z);
    float recentre = smoothstep(0.0,2.4,abs(dz));
    float mid = mix(origin.x,-0.095+under*0.153,recentre);
    float width = 0.758+under*0.213-mid;
    if (slide.x<0.0) { width = 1.033+mid; }
    float x = mid+slide.x/sqrt(1.0+(slide.x/width)*(slide.x/width));
    float ground = gradeY(z)+0.121*(min(0.0,z)-min(0.0,origin.z))+0.113*max(0.0,z-7.5);
    float bank = smoothstep(1.3,4.7,z);
    float head = origin.y-gradeY(origin.z)+0.229*bank;
    float clearance = head-0.673-0.245*bank;
    if (slide.y>0.0) {
        float gate = min(abs(z+6.8),abs(z+16.8));
        clearance = mix(2.01,3.79,smoothstep(0.73,3.1,gate))-head;
    }
    float climb = slide.y/clearance;
    return vec3(x,ground+head+slide.y/sqrt(1.0+climb*climb),z);
}

// Radiused split timber, pot handles and autumn branches in camera space.
vec4 draw(vec2 pixel) {
    int groupId = int(pixel.y)/2;
    int i = int(pixel.x);
    float k = float(i);
    float g = float(groupId);
    float v = floor(pixel.y)-2.0*g;
    float t = turnTime();
    float a = hashCell(ivec2(vec2(k,g)));
    float b = hashCell(ivec2(vec2(k,g+43.0)));
    float c = hashCell(ivec2(vec2(k,g+91.0)));
    float r = 0.0;
    vec3 p = vec3(0.0);
    if (groupId==0) {
        if (i<24) {
            float angle = ((k+v)/24.0-0.5)*4.89;
            p = vec3(1.373,1.308,2.261)+vec3(0.207*sin(angle),0.273*cos(angle),-0.037*sin(angle));
            r = 0.0341;
        } else {
            float u = float((i-24)%14);
            float pile = floor((k-24.0)/14.0);
            float z = 5.147+3.371*pile+(float(int(u)%3)-1.0)*0.181;
            float layer = floor(u/3.0);
            p = vec3(-1.811+0.71*v+0.391*(c-0.317)-0.041*layer,gradeY(z)+0.071+layer*0.153+v*(0.11*(a-0.631)-0.019*layer)+0.057*c,z+0.171*(b-0.5)*v);
            r = 0.069+0.031*a;
        }
    } else if (groupId<3) {
        float unit = float(i%10);
        float block = floor(k/10.0);
        float z = 2.891+block*2.671;
        if (groupId==1) {
            p = vec3(2.551-1.771*v,2.739+0.117*(z-1.10)+v*(-0.737)-0.047*sin(3.14159*v),z-unit*0.261);
            p.y += 0.371;
            r = 0.057;
            if (block>=6.0) {
                float slot = 1.0+floor(unit/2.0);
                float rackZ = 1.791+slot*2.671;
                float span = 1.214-2.428*(unit-2.0*floor(unit/2.0));
                float shelf = 0.369+0.689*(block-5.0);
                p = vec3(2.389-0.211*v,0.117*rackZ+shelf-0.361*(1.0-v),rackZ+span);
                r = 0.031;
            }
        } else {
            float house = floor(k/20.0);
            float rid = float(i%10)-4.5;
            float side = 1.0-4.0*fract((house+7.0)*0.5);
            float slope = -1.0+float((i%20)/10)*2.0;
            float z = 16.819+3.971*house;
            float ridge = (4.471-0.29*house)*side;
            float h = 0.117*z+0.41+house*0.631;
            float span = rid*0.311;
            p = vec3(ridge+slope*(1.417+span),h+3.47-0.437*span,z-2.23+4.51*v);
            r = 0.071;
        }
    } else if (groupId<11) {
        // A fork carries many short sprays. The gust displacement is shared at each joint.
        float u = (g-3.0)/8.0;
        vec3 base = vec3(2.611,1.191,6.261);
        vec3 elbow = vec3(1.413,3.891,6.391);
        vec3 aim = vec3(-0.591+2.311*u,3.817+0.671*u,5.911+1.691*cos(16.371*u));
        float unit = floor((k-2.0)/13.0);
        vec3 branch = mix(elbow,aim,0.537+unit*0.091);
        vec3 tip = branch+vec3(0.319*cos(unit*11.71+g)-0.197,0.331*sin(unit*3.91+g),0.431*cos(unit+g));
        if (i==0) {
            p = mix(base,elbow,v);
            r = 0.137-0.071*v;
        } else if (i==1) {
            p = mix(elbow,aim,v);
            r = 0.051-0.041*v;
        } else if ((i-2)%13==0) {
            p = mix(branch,tip,v);
            r = 0.026-0.021*v;
        } else {
            p = mix(branch,tip,0.191+0.803*a)+v*vec3(0.177*cos(b*6.28),0.211*(c-0.617),0.173*sin(b*6.28));
            r = 0.119;
        }
        float wave = 0.071*sin(t*2.0+p.z*1.711)+0.042*sin(t*3.0+p.x*2.361);
        p.x += wave*sat((2.61-p.x)*0.711);
    } else if (groupId==11) {
        float z = 1.471+7.311*a;
        float x = mix(0.331,0.791,c);
        if (i%2==0) { x = -1.517+0.891*c; }
        if (i<4) { x = 0.989+0.097*c; z = 1.11+1.31*a; }
        float len = 0.107+0.081*b;
        vec2 vein = vec2(cos(k),sin(k))*len;
        vec2 loc = vec2(x,z)+(v-0.5)*vein;
        ivec2 cell = ivec2(floor(loc*vec2(80.0,48.0)+vec2(192.5,0.5)));
        float base = texelFetch(bedTex,cell,0).x+gradeY(loc.y)+0.0091;
        if (i<4) { base = 0.6221; }
        p = vec3(loc.x,base,loc.y);
        vec2 there = vec2(x,z)+(0.5-v)*vein;
        ivec2 other = ivec2(floor(there*vec2(80.0,48.0)+vec2(192.5,0.5)));
        float diff = texelFetch(bedTex,other,0).x+gradeY(there.y)+0.0091-base;
        if (i<4) { diff = 0.0; }
        r = 0.43*length(vec2(len,diff));
    } else {
        // The downhill maples lean out from beneath the awnings. Bend
        // the shared joints before interpolating the twigs and petioles.
        int site = (groupId-12)/4;
        int fork = groupId%4;
        float j = float(site);
        float side = 2.0*float(site%2)-1.0;
        float z = -3.65;
        if (site==1) { z = -9.41; }
        if (site==2) { z = -13.74; }
        if (site==3) { z = -20.18; }
        float gust = sin(2.0*t+z*1.711)+0.53*sin(3.0*t+j*2.361);
        float lift = 0.33*cos(4.71*j+0.71);
        float sway = 0.161*cos(j*2.73+0.41);
        vec3 foot = vec3(0.09+side*(1.76+0.011*j),0.238*z,z);
        vec3 root = foot-vec3(0.0,0.31,0.0);
        vec3 bend = foot+vec3(-0.571*side,1.93,sway);
        vec3 crown = bend+vec3(-0.351*side+0.021*gust,0.921+0.33*lift,-0.131);
        vec3 arm = bend+vec3(-0.571*side+0.031*gust,0.783+0.25*lift,0.61+sway);
        vec3 top = crown+vec3(-0.239*side+0.043*gust,0.821+0.29*lift,0.311-sway);
        vec3 start = root;
        vec3 joint = bend;
        vec3 end = foot+vec3(-1.39*side,2.961+lift,-1.155+sway);
        r = mix(0.149,0.089,v);
        if (fork==1) {
            start = bend;
            joint = crown;
            end = foot+vec3(-2.157*side,3.677+lift,-0.691-sway);
            r = mix(0.097,0.069,v);
        }
        if (fork==2) {
            start = bend;
            joint = arm;
            end = foot+vec3(-1.371*side,3.297+lift,1.309+sway);
            r = mix(0.078,0.043,v);
        }
        if (fork==3) {
            start = crown;
            joint = top;
            end = foot+vec3(-2.439*side,3.973+lift,0.491+sway);
            r = mix(0.071,0.041,v);
        }
        end += vec3(0.057*gust-0.133*side*sin(g*1.71),0.037*cos(t*3.0+g),0.091*sin(g*1.33));
        if (i==0) {
            p = mix(start,joint,v);
        } else if (i==1) {
            p = mix(joint,end,v);
            r = mix(0.047,0.013,v);
        } else {
            float spray = floor((k-2.0)/13.0);
            vec3 knot = mix(joint,end,0.281+0.139*spray);
            float fan = 2.39996*spray+1.079*g+0.051*gust;
            vec3 tip = knot+vec3(0.331*cos(fan)-0.151*side,0.113+0.273*sin(fan+g),0.481*sin(fan));
            if ((i-2)%13==0) {
                p = mix(knot,tip,v);
                r = mix(0.021,0.006,v);
            } else {
                float tilt = t*3.0+g+6.28*c;
                float angle = 6.28*b+0.191*sin(tilt);
                float reach = 0.141+0.073*hashCell(ivec2(vec2(k,g+73.0)));
                vec3 axis = vec3(cos(angle),0.961*(c-0.599)+0.179*sin(tilt),sin(angle))*reach;
                p = mix(knot,tip,0.143+0.851*a)+v*axis;
                r = 0.43*length(axis);
            }
        }
    }
    return vec4(p-camera(),r);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
