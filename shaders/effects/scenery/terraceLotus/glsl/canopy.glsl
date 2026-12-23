#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float glide;
uniform float altitude;
uniform float sunrise;
uniform float mist;
uniform float ripples;
uniform float foliage;
uniform float clouds;
uniform float shimmer;
uniform sampler2D sightTex;
uniform sampler2D orchardTex;
uniform sampler2D grovesTex;
out vec4 fragColor;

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

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

float aperture;
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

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

float season() { return 6.28318530718*fract(time); }
float bell(float a) { return exp(-a*a); }

vec3 camera() {
    float t = season();
    return vec3(3.71*(glide-0.5)+0.27*sin(t),7.231+1.97*(altitude-0.5)+0.107*cos(t),0.0);
}
vec3 station() {
    if (!rigChanged()) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),10.0);
}

vec3 viewRay(vec2 uv) {
    float mobile = 1.0-smoothstep(0.571,1.57,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/max(min(resolution.y,resolution.x*1.21),resolution.x*0.513);
    vec2 yz = turn(vec2(film.y,0.981-0.119*mobile),0.221+0.173*(altitude-0.5)+0.061*mobile);
    vec2 xz = turn(vec2(film.x,yz.y),0.174*(glide-0.5)-0.037*mobile);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
vec3 gaze(vec2 uv) {
    if (!rigChanged()) { return viewRay(uv); }
    vec3 local = viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5));
    return rigDirection(local,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
// The length unit of a section is forward depth in the shot and
// horizontal distance as the view opens to a full circle.
vec3 section(vec3 ray) {
    if (!rigChanged()) { return vec3(ray.xy/ray.z,1.0); }
    float lengthXZ = max(0.00001,length(ray.xz));
    return ray/mix(max(ray.z,0.001),lengthXZ,aperture);
}
// Keep the terraces resolved over a larger area as the eye climbs.
float horizonScale(float height) {
    return mix(1.0,max(1.0,(height-4.33)*0.25),aperture);
}
float azimuth(vec2 u) {
    if (dot(u,u)<0.00000001) { return 0.0; }
    return atan(u.x,u.y);
}

vec3 sunriseDir() {
    return normalize(vec3(-0.226+0.017*cos(season()),0.031+0.057*sunrise,1.0));
}

float terrace() { return 0.147; }

float reflectedGrade(vec3 p,vec2 bearing) {
    vec2 wind = vec2(cos(season()),sin(season()));
    float grad = noise2(p.xz*vec2(11.71,39.331)-wind*0.271)-0.5;
    float rip = (0.013+0.023*ripples)/(1.0+mix(p.z,length(p.xz-station().xz),aperture)*0.081);
    return max(0.0001,-bearing.y+rip*grad);
}
// Intersect the whole arched blade rather than a card through its root.
// Split the edge into pinnae on alternating sides of the rachis.
vec4 palm(vec3 eye,vec3 dir,vec4 tree,int k,float lower,vec4 under) {
    vec3 q = eye-tree.xyz;
    float id = float(k);
    float h = tree.w;
    float t = season();
    float sway = 0.031*sin(2.0*t+id);
    float bend = 0.087*cos(id*5.71)+sway;
    if (k>7) { bend += 0.071*sin(id*13.31); }
    vec3 axis = vec3(bend,1.0,0.0);
    vec2 trunk = vec2(q.x-q.y*bend,q.z);
    vec2 d = vec2(dir.x-dir.y*bend,dir.z);
    float b = -dot(trunk,d)/max(0.0000001,dot(d,d));
    float radius = h*(0.029-0.013*sat((q.y+b*dir.y)/h));
    if (k>7) { radius *= 0.319; }
    float r = length(trunk+b*d)/radius;
    vec4 hit = under;
    if (b>lower && b<hit.w && r<1.0 && q.y+b*dir.y> -0.139 && q.y+b*dir.y<h*0.893) {
        float wood = 0.37+0.17*sin(93.0*(q.y+b*dir.y)/h)+0.41*r;
        hit = vec4(vec3(0.027,0.017,0.011)*wood,b);
    }
    // Clip the complete crown before solving individual leaf pairs.
    bool broad = rigChanged();
    float cy = q.y-q.z*dir.y;
    float spread = 0.491*h*abs(dir.y);
    if (!broad && (cy>1.339*h+spread || cy<0.031*h-spread)) { return hit; }
    if (!broad && (k<=7 && cy<0.371*h-spread)) { return hit; }
    float total = 19.0;
    if (k>7) { total = 13.0; }
    for (int j = 0; j<19; j++) {
        if (float(j)>=total) { break; }
        float leaf = float(j);
        float u0 = leaf/total;
        float az = id+2.39996*leaf+sway*2.91;
        vec2 major = vec2(cos(az),sin(az));
        vec2 minor = vec2(-major.y,major.x);
        float stroke = 0.321+0.151*hashCell(ivec2(vec2(id,leaf)));
        float rise = 0.819+0.973*u0+0.071*sin(t+az);
        float start = 0.89+0.111*u0;
        if (k>7) { start = 0.321+0.631*u0; rise += 0.391; stroke *= 0.791; }
        float len = h*stroke;
        vec3 at = q-h*start*axis;
        if (broad) {
            vec2 sideAxis = vec2(dir.z,-dir.x);
            float origin = dot(at.xz,sideAxis);
            float endShift = len*dot(major,sideAxis);
            if (abs(origin-endShift*0.5)>abs(endShift)*0.5+0.24*len*length(sideAxis)) { continue; }
        }
        vec2 central = at.xy-at.z*dir.xy;
        if (!broad && (abs(central.x-len*0.5*major.x)>len*(0.761+abs(dir.x)*1.041))) { continue; }
        // The projected quadratic is inside the convex hull of its
        // root, tangent intersection and tip. Expand by the leaf half-width.
        float driftY = rise-dir.y*major.y;
        float sag = 1.691+0.117*cos(az*5.0);
        float roll = 0.391*sin(az+id);
        float spanY = abs(roll-dir.y*minor.y)*0.234;
        if (!broad && (central.y<len*(min(0.0,driftY-sag)-spanY))) { continue; }
        if (!broad && (central.y>len*(max(0.0,max(0.5*driftY,driftY-sag))+spanY))) { continue; }
        float along = dot(dir.xz,major);
        float root = dot(at.xz,major);
        float m = sag/len;
        float A = m*along*along;
        float B = dir.y-rise*along+2.0*m*along*root-roll*dot(dir.xz,minor);
        float C = at.y-rise*root+m*root*root-roll*dot(at.xz,minor);
        float disc = B*B-4.0*A*C;
        if (disc<0.0) { continue; }
        float D = -0.5*(B+(2.0*step(0.0,B)-1.0)*sqrt(disc));
        vec2 roots = vec2(D/max(A,0.0000001),C/(D+0.0000001));
        for (int m0 = 0; m0<2; m0++) {
            float z = roots[m0];
            if (z<=lower || z>=hit.w) { continue; }
            float u = (root+along*z)/len;
            if (u<=0.0 || u>=1.0) { continue; }
            float side = dot(at.xz+z*dir.xz,minor)/len;
            float span = 0.233*sqrt(max(0.0,4.0*u*(1.0-u)))*(1.0-0.451*u);
            float v = abs(side)/max(span,0.00001);
            if (v>1.0) { continue; }
            float phase = u*15.0-abs(side)*(6.7+2.31*u)+0.231*(2.0*step(0.0,side)-1.0);
            float tooth = abs(fract(phase+0.5)-0.5);
            if (tooth>0.489-0.231*v && abs(side)>0.011) { continue; }
            vec2 slope = (2.0*m*len*u-rise)*major-(roll+0.53*(2.0*step(0.0,side)-1.0)+0.59*sin(phase*6.28318))*minor;
            vec3 normal = normalize(vec3(slope.x,1.0,slope.y));
            float key = abs(dot(normal,sunriseDir()));
            float lit = (0.211+0.91*key)*(0.311+0.93*u0)*(0.63+0.631*u);
            vec3 green = mix(vec3(0.013,0.019,0.003),vec3(0.089,0.111,0.018),lit);
            green *= 0.471+0.371*v+0.37*bell(tooth*11.0);
            hit = vec4(green,z);
        }
    }
    return hit;
}
float beam(vec3 q,vec3 h) {
    vec3 d = abs(q)-h;
    return max(d.x,max(d.y,d.z));
}
// The ridge beam, upturned hip, eaves and open railing are carved out
// in the same local frame on both the direct and reflected rays.
vec2 shelter(vec3 p) {
    vec2 xz = turn(p.xz,0.431);
    vec3 a = vec3(abs(xz.x),p.y,abs(xz.y));
    float post = beam(a-vec3(0.307,0.241,0.239),vec3(0.017,0.249,0.017));
    float deck = beam(a-vec3(0.0,0.037,0.0),vec3(0.391,0.047,0.301));
    float fence = max(a.x-0.311,a.z-0.241);
    float rail = max(abs(fence)-0.011,abs(a.y-0.187)-0.013);
    float slat = max(abs(fence)-0.009,max(abs(a.y-0.137)-0.057,abs(fract((a.x+a.z)*12.17)-0.5)*0.082-0.007));
    float brace = max(abs(fence)-0.013,max(abs(0.97-a.x-a.z-a.y)-0.017,a.x+a.z-0.549));
    float board = min(min(post,deck),min(min(rail,slat),brace));
    float hip = max(a.x-0.131,a.z);
    float roof = 0.717-0.931*hip+0.761*hip*hip+0.237*a.x*a.x*hip;
    float tile = max((abs(a.y-roof)-0.027)*0.69,hip-0.399);
    float ridge = beam(a-vec3(0.0,0.737,0.0),vec3(0.169,0.029,0.021));
    float thatch = min(tile,ridge);
    return vec2(min(board,thatch),step(thatch,board));
}
vec4 hut(vec3 eye,vec3 dir,float lower,vec4 under) {
    vec3 q = eye-vec3(3.97,29.0*terrace(),14.3);
    float b = -dot(dir,q)/dot(dir,dir);
    vec3 mid = q+dir*b;
    if (dot(mid,mid)>1.0 || b<lower-1.0 || b>under.w+1.0) { return under; }
    float dz = 1.0/length(dir);
    float t = max(lower,b-dz);
    for (int i = 0; i<56; i++) {
        if (t>min(b+dz,under.w)) { break; }
        vec3 v = q+dir*t;
        vec2 test = shelter(v);
        if (test.x<0.0027) {
            vec3 d = vec3(0.004,0.0,0.0);
            vec3 n = vec3(shelter(v+d.xyz).x-shelter(v-d.xyz).x,shelter(v+d.yxz).x-shelter(v-d.yxz).x,shelter(v+d.zyx).x-shelter(v-d.zyx).x);
            n = n/max(length(n),0.00001);
            float sun = sat(dot(n,sunriseDir()));
            vec3 wood = vec3(0.029,0.019,0.009)*(0.31+0.61*noise2(v.xy*61.713));
            float tile = fract(23.0*turn(v.xz,0.431).x);
            vec3 roof = vec3(0.031,0.021,0.017)*(0.53+0.9*tile);
            vec3 c = mix(wood,roof,test.y)*(0.491+1.71*sat(n.y)+sun*3.71);
            c += vec3(0.139,0.089,0.033)*sun*sun;
            return vec4(c,t);
        }
        t += test.x*0.731*dz;
    }
    return under;
}
// Low shrubs and crown clusters intersect the same rays as the palms. Small
// interior cuts break the silhouette between overlapping sprays.
float leafCut(vec2 uv) {
    float toss = hashCell(ivec2(floor(uv)));
    vec2 bend = vec2(fract(toss*7.13),fract(toss*3.91))-vec2(0.5);
    vec2 blade = turn(fract(uv)-vec2(0.5)+0.371*bend,toss*5.711);
    float disk = 1.0-smoothstep(0.081,0.231,abs(blade.y)+0.961*sq(blade.x));
    return disk*(0.411+0.71*toss);
}
vec4 copse(vec3 eye,vec3 dir,float lower,vec4 under) {
    int cell = clamp(int(floor(96.0+dir.x*(96.0/1.51))),0,191);
    bool polar = rigChanged();
    float stepXZ = max(0.00001,length(dir.xz));
    int slice = 0;
    if (polar) {
        cell = clamp(int(floor(96.0+azimuth(dir.xz)*(192.0/6.28318530718))),0,191);
    }
    if (lower==2.93 && dir.y>= -1.0 && dir.y<0.312) { slice = min(32,1+int(floor((dir.y+1.0)/0.041))); }
    int bounce = -1;
    if (lower!=2.93 && dir.y>=0.0 && dir.y<1.344 && eye.y>= -10.0 && eye.y<4.0) {
        bounce = min(27,int(floor(2.0*(eye.y+10.0))));
    }
    if (polar) {
        bounce = -1;
        slice = 0;
        float m = dir.y/stepXZ;
        if (eye.y==station().y && m>= -1.0 && m<0.312) { slice = min(32,1+int(floor((m+1.0)/0.041))); }
    }
    vec4 hit = under;
    float stretch = dot(dir,dir);
    for (int group = 0; group<6; group++) {
        if (!polar && (group>=3 || (group>0 && hit.w<15.0))) { break; }
        if (!polar && group>1 && hit.w<45.0) { break; }
        if (!polar && dir.y>0.0 && group>0 && eye.y+dir.y*15.0>9.0) { break; }
        vec4 words = texelFetch(grovesTex,ivec2(cell,group%3+3*slice+183*(group/3)),0);
        if (dot(words,vec4(1.0))<0.5) { continue; }
        vec4 mask = vec4(1048575.0);
        if (bounce>=0) { mask = texelFetch(grovesTex,ivec2(min(191,int(dir.y/0.007)),99+group+3*bounce),0); }
        for (int lane = 0; lane<4; lane++) {
            uint bits = uint(words[lane]) & uint(mask[lane]);
            for (int j = 0; j<20; j++) {
                if (bits==0u) { break; }
                int k = 80*group+20*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 a = texelFetch(orchardTex,ivec2(k,0),0);
                k = k%240;
                vec3 q = eye-a.xyz;
                float h = a.w;
                if (polar) {
                    float distXZ = length(q.xz);
                    float closest = -dot(q.xz,dir.xz)/stepXZ;
                    float reach = 0.591*h;
                    float mid = 0.341*h;
                    float height = 0.571*h;
                    if (k<20) {
                        reach = 0.633*h;
                        mid = 0.671*h;
                        height = 0.677*h+0.139;
                    }
                    if (abs((q.y-mid)*stepXZ+dir.y*closest)>height*stepXZ+reach*abs(dir.y)) { continue; }
                    if (distXZ-h>hit.w*stepXZ || distXZ+h<lower*stepXZ) { continue; }
                    if (abs(q.x*dir.z-q.z*dir.x)>0.68*h*stepXZ) { continue; }
                } else if (a.z-h>hit.w || a.z+h<lower) { continue; }
                vec2 center = q.xy+dir.xy*a.z;
                if (k<20) {
                    if (!polar && abs(center.x)>0.633*h*length(dir.xz)) { continue; }
                    if (!polar && abs(center.y-0.641*h)>0.717*h+0.139+0.511*h*abs(dir.y)) { continue; }
                    hit = palm(eye,dir,a,k,lower,hit);
                    continue;
                }
                if (!polar && abs(center.x)>0.591*h*length(dir.xz)) { continue; }
                if (!polar && abs(center.y-0.341*h)>0.571*h+0.591*h*abs(dir.y)) { continue; }
                float id = float(k);
                for (int lobe = 0; lobe<5; lobe++) {
                    if (group%3>0 && lobe>=3) { break; }
                    float s = float(lobe);
                    float theta = id*2.171+s*2.3999;
                    float reach = 0.261*min(1.0,s);
                    vec3 root = vec3(cos(theta)*reach,0.554-0.131*s,sin(theta)*reach);
                    float w = (0.311-0.021*s)*(0.811+0.317*hashCell(ivec2(vec2(id,s))));
                    vec3 delta = q-h*root;
                    float t = -dot(delta,dir)/stretch;
                    float dist = h*w;
                    vec3 mid = (delta+t*dir)/dist;
                    float r2 = dot(mid,mid);
                    if (r2>=1.0) { continue; }
                    float offset = sqrt(max(0.0,(1.0-r2)/stretch));
                    float depth = t-dist*offset;
                    if (depth<=lower || depth>=hit.w) { continue; }
                    vec3 n = mid-dir*offset;
                    vec2 uv = n.xy/max(0.001,abs(n.x)+abs(n.y)+abs(n.z));
                    if (n.z>0.0) { uv = (vec2(1.0)-abs(uv.yx))*(2.0*step(vec2(0.0),uv)-vec2(1.0)); }
                    uv += vec2(0.0,id);
                    float tuft = noise2(uv*4.711);
                    float leaf = noise2(uv*18.71);
                    if (r2>0.792+0.761*tuft) { continue; }
                    float tips = 0.0;
                    if (group%3==0) {
                        tips = 0.551*leafCut(uv*7.81)+0.449*leafCut(turn(uv,0.731)*12.731);
                        leaf = 0.391*leaf+tips*(0.391+0.761*tuft);
                    }
                    if (r2>0.091+0.761*tuft+0.491*leaf) { continue; }
                    float sun = sat(dot(n,sunriseDir())+0.391*tuft);
                    float lit = (0.103+1.211*tuft+0.991*leaf)*(1.0-0.137*s);
                    vec3 c = mix(vec3(0.0023,0.0061,0.003),vec3(0.037,0.043,0.011),sat(n.y*0.73+0.371));
                    c += vec3(0.117,0.101,0.027)*(sun*sun+0.37*tips*sat(n.y+0.17));
                    hit = vec4(c*lit*(0.31+0.69*smoothstep(-0.151,0.71,(q.y+depth*dir.y)/h)),depth);
                }
            }
        }
    }
    return hit;
}
vec4 garden(vec3 eye,vec3 dir,float lower,float upper) {
    vec4 hit = vec4(0.0,0.0,0.0,upper);
    if (rigChanged() || (lower<15.3 && upper>13.3 && abs(eye.x+dir.x*14.3-3.97)<1.21)) {
        hit = hut(eye,dir,lower,hit);
    }
    if (rigChanged() || (lower<73.0 && upper>5.3)) { hit = copse(eye,dir,lower,hit); }
    return hit;
}
// Direct and reflected foliage never need to be returned together.
// Positive depth means a foreground hit, negative a reflection.
vec4 draw(vec2 pixel) {
    aperture = leaving();
    vec3 eye = station();
    vec3 ray = gaze(pixel/resolution);
    vec2 b = section(ray).xy;
    vec4 data = texelFetch(sightTex,ivec2(pixel),0);
    float z = data.x;
    vec3 ro = eye;
    vec3 dir = section(ray);
    float nearZ = mix(2.93,0.00001,aperture);
    float endZ = z;
    for (int path = 0; path<2; path++) {
        vec4 trees = garden(ro,dir,nearZ,endZ);
        if (trees.w<endZ) { return vec4(trees.rgb,trees.w*(1.0-2.0*float(path))); }
        if (path>0 || data.y!=0.0 || z>=31.0*horizonScale(eye.y)) { break; }
        vec3 p = eye+dir*z;
        dir.y = reflectedGrade(p,b);
        ro.y = floor(p.y/terrace()+0.5)*terrace()-z*dir.y;
        nearZ = z+max(0.0017,z*0.00007);
        endZ = data.w;
        if (nearZ>=endZ) { break; }
    }
    return vec4(0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
