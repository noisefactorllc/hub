#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float stroll;
uniform float altitude;
uniform float lanterns;
uniform float cobalt;
uniform float wetness;
uniform float twilight;
uniform float foliage;
uniform sampler2D limeTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
float sat(float x) { return clamp(x,0.0,1.0); }
float sq(float x) { return x*x; }
float bell(float x) { return exp(-x*x); }
float hash21(ivec2 p) {
    uint a = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    a = (a^(a>>16u))*2246822519u;
    a = (a^(a>>13u))*3266489917u;
    return float(a^(a>>16u))*2.32830643654e-10;
}

vec4 chalk(vec2 st) {
    vec2 q = fract(st)*768.0-vec2(0.5);
    vec2 cell = floor(q);
    ivec2 i = ivec2(mix(cell,vec2(767.0),lessThan(cell,vec2(0.0))));
    ivec2 j = ivec2(mix(cell+1.0,vec2(0.0),greaterThanEqual(cell,vec2(767.0))));
    vec2 f = fract(q);
    vec4 a = mix(texelFetch(limeTex,i,0),texelFetch(limeTex,ivec2(j.x,i.y),0),f.x);
    vec4 b = mix(texelFetch(limeTex,ivec2(i.x,j.y),0),texelFetch(limeTex,j,0),f.x);
    return mix(a,b,f.y);
}

float cyclic(float k) { return k-6.0*floor(k/6.0); }
float center(float z) {
    float u = z*TAU/24.0;
    return -1.689*sin(u+1.37)+0.181*cos(2.0*u+0.311);
}
// Ground drops continuously. Building floors, thresholds and window lintels stay level.
float grade(float z) { return -0.083*z; }
vec3 camera() {
    float z = 24.0*fract(travel)-1.12;
    float t = fract(time)*TAU;
    return vec3(center(z)+0.69*(stroll-0.5)+0.043*sin(t),grade(z)+1.46+0.62*(altitude-0.5)+0.021*sin(t*4.0),z);
}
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

vec3 direction(vec2 uv, vec3 eye) {
    vec2 q = (uv-vec2(0.5))*resolution/min(resolution.x*1.32,resolution.y);
    vec3 f = normalize(vec3((center(eye.z+6.93)-eye.x)*0.133,0.031+0.011*sin(fract(time)*TAU),1.0));
    vec3 r = normalize(vec3(f.z,0.0,-f.x));
    vec3 ray = 0.84*f+r*q.x+cross(f,r)*q.y;
    return normalize(vec3(ray.xy,max(0.07,ray.z)));
}
float sideFor(float k) { return -1.0+2.0*(k-2.0*floor(k*0.5)); }
float endX(float k, float side) {
    float i = cyclic(k);
    return center(4.0*i)+side*(1.497+0.431*hash21(ivec2(vec2(i+1.0,side))));
}
// Each block has a slightly different setback and an oblique local frame.
vec4 blockAt(float k, float side) {
    float start = endX(k,side);
    float stop = endX(k+1.0,side);
    float h = hash21(ivec2(vec2(cyclic(k)+3.0,side+4.0)));
    return vec4(0.5*(start+stop)+side*0.31*(h-0.5),(stop-start)*0.25,4.0*k+2.0,4.47+2.71*h);
}
vec3 localPoint(vec3 p, vec4 slab, float side) {
    float w = p.z-slab.z;
    return vec3(side*(slab.x+slab.y*w-p.x),p.y-grade(slab.z),w);
}
vec3 localDir(vec3 ray, vec4 slab, float side) {
    return vec3(side*(slab.y*ray.z-ray.x),ray.y,ray.z);
}
float doorZ(float i, float side) {
    return (0.159+0.351*hash21(ivec2(vec2(i+5.0,side))))*side*sideFor(i);
}
vec3 starAt(float k) {
    float i = cyclic(k);
    float side = sideFor(i);
    float z = 4.0*k+3.29;
    float dx = side*(0.241+0.239*hash21(ivec2(vec2(i,18.0))));
    float swing = 0.023*sin(fract(time)*TAU+i*1.51);
    return vec3(center(z)+dx+swing,grade(z)+3.22+0.19*sin(i*1.9),z);
}
vec3 lightGold() { return vec3(1.0,0.548,0.189)*(0.217+lanterns*1.29); }
vec3 skylight() { return vec3(0.257,0.371,0.659)*(0.37+0.89*twilight); }


vec3 bounce(vec3 p, vec3 n) {
    vec3 c = skylight()*(0.36+0.53*sat(n.y+0.27)+0.51*smoothstep(1.93,5.2,p.y-grade(p.z)));
    float k0 = floor((p.z-1.29)*0.25);
    for (int j = -1;j<=1;j++) {
        float k = k0+float(j);
        vec3 v = starAt(k)-p;
        float power = (1.0-smoothstep(3.62,5.91,abs(v.z)))/(0.36+dot(v,v));
        vec3 l = normalize(v);
        vec2 polar = vec2(l.z,l.y);
        float radius = length(polar);
        float petals = cos(8.0*atan(polar.y,polar.x+0.00001)+0.411*cyclic(k));
        float rib = sin(radius*31.7+petals*2.1);
        float bias = (0.5+0.5*petals)*rib;
        float gobo = 0.259+0.74*smoothstep(-0.391,0.67,bias);
        float flick = 0.94+0.06*sin(fract(time)*2.0*TAU+cyclic(k)*2.1);
        c += lightGold()*(2.93*flick*gobo*power*(0.14+0.86*sat(dot(n,l))));
    }
    return c;
}
vec3 sky(vec3 ray) {
    vec2 uv = ray.xz/(0.24+max(ray.y,0.0)*0.86);
    float t = TAU*fract(time);
    vec4 a = chalk(uv*0.127+vec2(sin(t),cos(t))*0.061);
    vec4 b = chalk(uv*0.411+vec2(0.21*a.x));
    float m = smoothstep(0.31,0.741,0.73*a.x+0.27*b.x);
    return skylight()*mix(vec3(0.177,0.341,0.769),vec3(0.73,0.87,1.11),m);
}
float arch(vec2 p) {
    vec2 a = vec2(abs(p.x),p.y-1.817);
    float z = length(vec2(a.x+0.069,max(a.y,0.0)))-0.667;
    return z+0.043*(1.0-smoothstep(-0.262,-0.011,a.y));
}
float rect(vec2 p, vec2 size) {
    vec2 d = abs(p)-size;
    return max(d.x,d.y);
}
float cell(float x) { return abs(fract(x+0.5)-0.5); }
vec3 outward(vec3 n, float side, float slope) {
    return normalize(vec3(-side*n.x,n.y,n.z+slope*side*n.x));
}
vec3 plaster(vec3 q, vec4 a, vec4 b, float seed) {
    float band = 1.49+(a.x-0.5)*0.57+(a.w-0.5)*0.061+seed*0.35;
    float dado = 1.0-smoothstep(band-0.047,band+0.031,q.y);
    float weather = a.x*0.79+a.y*0.111+b.x*0.109+0.021*b.z;
    float peel = smoothstep(0.651,0.673,weather);
    float lip = smoothstep(0.637,0.65,weather)*(1.0-peel);
    float damp = (1.0-smoothstep(0.0,0.561,q.y+q.z*0.083-0.191*a.x));
    vec3 indigo = vec3(0.131,0.211,0.309);
    vec3 powder = vec3(0.227,0.307,0.411);
    vec3 chalky = vec3(0.423,0.439,0.479);
    float upper = smoothstep(0.813,4.371,q.y)*(0.251+0.431*a.x)+0.321*seed;
    vec3 wall = mix(mix(powder,chalky,upper),indigo,dado*(0.91+0.09*a.w));
    wall = mix(vec3(dot(wall,vec3(0.29,0.57,0.14))),wall,0.21+cobalt*1.041);
    wall = mix(wall,vec3(0.301,0.231,0.163),0.913*peel);
    wall *= (0.471+0.371*a.y+0.251*b.y+0.381*a.z+0.117*a.w)*(1.0-lip*0.47);
    return wall*(1.0-0.631*damp);
}


vec3 cedar(vec2 u, vec4 a, float seed) {
    float plank = floor((u.x+0.59)*10.0);
    float gap = cell((u.x+0.59)*10.0);
    vec2 v = vec2(u.x, u.y-0.141);
    vec2 joint = vec2(abs(v.x)-0.259,fract(v.y/0.61)*0.61-0.305);
    float coff = rect(joint,vec2(0.171,0.207));
    float bevel = bell((coff+0.017)*83.0)-0.731*bell((coff-0.015)*133.0);
    float pin = length(vec2(cell((v.x+0.019)/0.117)*0.117,abs(joint.y)-0.261));
    float iron = 1.0-smoothstep(0.008,0.016,pin);
    float grain = chalk(vec2(2.71*u.x+0.011*a.x,u.y*0.039)).w;
    vec3 wood = mix(vec3(0.101,0.041,0.017),vec3(0.307,0.128,0.039),hash21(ivec2(vec2(plank,19.0*seed))));
    wood *= (0.41+0.57*grain+0.31*a.z+0.137*a.x)*(0.31+0.691*smoothstep(0.0,0.063,gap));
    wood *= (1.0+bevel*0.71)*(1.0-0.371*bell(u.x*191.0));
    float rivet = bell((pin-0.007)*267.0);
    vec3 outColor = mix(wood,vec3(0.023,0.017,0.011)+vec3(0.29,0.191,0.079)*rivet,iron);
    if (u.y>1.841) {
        float bars = min(cell((u.x+u.y)*9.31),cell((u.x-u.y)*9.31));
        outColor = vec3(0.009,0.0071,0.005)*(0.73+4.31*bell(bars*7.1));
    }
    return outColor;
}
// Slab crossings return the face axis as a signed index for bevel shading.
vec3 boxRay(vec3 o, vec3 inv, vec3 size) {
    vec3 s = -o*inv;
    vec3 d = abs(inv)*size;
    vec3 a = s-d;
    vec3 b = s+d;
    float enter = max(a.x,max(a.y,a.z));
    float leave = min(b.x,min(b.y,b.z));
    float axis = -sign(inv.x);
    if (a.y>a.x) { axis = -2.0*sign(inv.y); }
    if (a.z>max(a.x,a.y)) { axis = -3.0*sign(inv.z); }
    return vec3(enter,leave,axis);
}
vec3 faceNormal(float face) {
    vec3 n = vec3(sign(face),0.0,0.0);
    if (abs(face)==2.0) { n = vec3(0.0,sign(face),0.0); }
    if (abs(face)==3.0) { n = vec3(0.0,0.0,sign(face)); }
    return n;
}
vec3 solid(vec3 hit, vec3 o, vec3 inv, vec3 c, vec3 size, float material) {
    vec3 t = boxRay(o-c,inv,size);
    if (t.x>0.012 && t.x<t.y && t.x<hit.x) { return vec3(t.x,material,t.z); }
    return hit;
}
float windowCut(vec2 p, float u) {
    vec2 v = vec2(abs(p.x)-1.09,p.y-u);
    return rect(v,vec2(0.321,0.497));
}
float aperture(vec2 p, float dz, float h) {
    float door = arch(vec2(p.x-dz,p.y));
    float grille = windowCut(p,h);
    float low = rect(vec2(p.x+sign(dz)*1.247,p.y-1.893),vec2(0.267,0.381));
    return min(door,min(low,grille));
}


// A row of half-round tiles pitched toward the street. Intersect in
// the roof frame so the edge and its hollow underside both silhouette.
vec3 hood(vec3 hit, vec3 o, vec3 d, vec3 inv, vec3 c, float width, float overhang) {
    vec3 q = o-c;
    vec3 r = vec3(q.x,q.y+0.31*q.x,q.z);
    vec3 v = vec3(d.x,d.y+0.31*d.x,d.z);
    vec3 ri = vec3(inv.x,(2.0*step(0.0,v.y)-1.0)/max(0.000001,abs(v.y)),inv.z);
    vec3 clip = boxRay(r,ri,vec3(overhang,0.074,width));
    if (clip.x>=clip.y || clip.y<=0.011 || clip.x>=hit.x) { return hit; }
    vec3 m = solid(hit,r,ri,vec3(-0.039,-0.041,0.0),vec3(overhang-0.04,0.019,width),6.0);
    float a = max(0.011,clip.x);
    for (int j = 0;j<23;j++) {
        if (a>min(m.x,clip.y)) { break; }
        vec3 p = r+a*v;
        float z = cell(p.z/0.137)*0.137;
        float e = abs(length(vec2(z,p.y+0.013))-0.061)-0.009;
        e = max(e,-p.y-0.023);
        if (e<0.0011) { return vec3(a,8.0,1.0); }
        a += 0.813*e;
    }
    return m;
}

vec3 lattice(vec3 hit, vec3 o, vec3 d, vec3 inv, vec2 pivot, vec2 size) {
    vec3 u = o-vec3(0.037,pivot.y,pivot.x);
    vec3 b = boxRay(u,inv,vec3(0.041,size.y+0.033,size.x+0.019));
    float cap = min(b.y,hit.x);
    if (b.x>=cap || b.x<0.01) { return hit; }
    float t = b.x;
    for (int j = 0;j<19;j++) {
        if (t>cap) { break; }
        vec3 p = u+t*d;
        float bar = cell(p.z*11.27)/11.27;
        float brace = cell((p.y-0.031)*3.51)/3.51;
        float v = length(vec2(p.x,bar))-0.009;
        float w = length(vec2(p.x-0.015,brace))-0.012;
        vec2 edge = abs(abs(p.zy)-size);
        float frame = max(abs(p.x),min(edge.x,edge.y))-0.017;
        float rhomb = abs(abs(p.y)+abs(p.z)*0.71-0.261);
        float scroll = length(vec2(p.x-0.011,rhomb*0.77))-0.009;
        float dist = min(min(frame,scroll),min(v,w));
        if (dist<0.00071) { return vec3(t,9.0,1.0); }
        t += dist*0.67;
    }
    return hit;
}
vec3 basketIron(vec3 hit, vec3 o, vec3 d, vec3 inv, float dz) {
    vec3 p = o-vec3(0.236,1.612,-sign(dz)*1.247);
    vec3 test = boxRay(p-vec3(0.0,-0.15,0.0),inv,vec3(0.431,0.417,0.211));
    float t = max(test.x,0.013);
    for (int j = 0;j<24;j++) {
        if (t>=min(test.y,hit.x)) { break; }
        vec3 r = p+t*d;
        float hoop = length(vec2(length(r.xz)-0.119,r.y+0.189))-0.013;
        float strut = length(vec2(r.y+0.433,max(abs(r.z)-0.131,0.0)));
        float arm = max(max(strut-0.021,r.x-0.139),-r.x-0.273);
        float brace = max(abs(length(vec2(r.x+0.21,r.y+0.247))-0.179)-0.011,abs(abs(r.z)-0.069)-0.013);
        float back = max(abs(r.x+0.222)-0.023,max(abs(r.z)-0.099,abs(r.y+0.257)-0.237));
        float a = min(arm,min(back,min(hoop,brace)));
        if (a<0.0011) { return vec3(t,9.0,1.0); }
        t += a*0.671;
    }
    return hit;
}

vec3 shelter(vec3 o, vec3 d, vec3 inv, vec3 hit0, float dz, float h, float roof, float basket) {
    vec3 hit = hit0;
    // Cast through the portal and shutter recesses. A crossing on an interior
    // jamb is found between the outer face and the back of the reveal.
    vec3 face = boxRay(o-vec3(-0.729,roof*0.5-0.211,0.0),inv,vec3(0.729,roof*0.5+0.211,2.0));
    vec3 trim = boxRay(o-vec3(0.069,1.253,dz),inv,vec3(0.071,1.389,0.803));
    float front = face.x;
    float axis = face.z;
    if (trim.x<front && trim.x<trim.y && trim.x>0.0) {
        front = trim.x;
        axis = trim.z;
    }
    if (front>0.0 && front<hit.x && (front<face.y || front==trim.x)) {
        vec3 p = o+d*front;
        float cut = aperture(p.zy,dz,h);
        // Doors and windows open to the lane, not through the back wall.
        if (p.x<-0.24) { cut = 1.0; }
        if (cut>=0.0) {
            hit = vec3(front,1.0,axis);
        } else if (d.x < -0.00001) {
            float depth = -0.163;
            float mat = 3.0;
            if (arch(vec2(p.z-dz,p.y))<0.0) {
                depth = -0.229;
                mat = 2.0;
            }
            float end = (depth-o.x)*inv.x;
            vec3 r = o+d*end;
            if (aperture(r.zy,dz,h)<0.0 && abs(p.z-r.z)<1.19) {
                if (end<hit.x) { hit = vec3(end,mat,1.0); }
            } else {
                float a = front;
                float b = end;
                for (int j = 0;j<9;j++) {
                    float mid = 0.5*(a+b);
                    if (aperture(o.zy+mid*d.zy,dz,h)<0.0) { a=mid; }
                    else { b=mid; }
                }
                if (b<hit.x) { hit = vec3(b,4.0,axis); }
            }
        }
    }
    hit = solid(hit,o,inv,vec3(0.023,-0.019+grade(dz),dz),vec3(0.271,0.119,0.711),5.0);
    if (basket>0.0) { hit = hood(hit,o,d,inv,vec3(0.241,2.734,dz),0.891,0.243); }
    hit = solid(hit,o,inv,vec3(0.117,2.641,dz),vec3(0.159,0.078,0.843),7.0);
    for (int j = -1;j<=1;j+=2) {
        float s = float(j);
        hit = solid(hit,o,inv,vec3(0.144,1.747,dz+s*0.705),vec3(0.037,0.049,0.141),7.0);
        hit = solid(hit,o,inv,vec3(0.127,2.491,dz+s*0.711),vec3(0.163,0.097,0.059),7.0);
        hit = solid(hit,o,inv,vec3(0.091,2.347,dz+s*0.711),vec3(0.111,0.069,0.049),7.0);
        hit = lattice(hit,o,d,inv,vec2(s*1.09,h),vec2(0.321,0.497));
        hit = solid(hit,o,inv,vec3(0.071,h-0.541,s*1.09),vec3(0.119,0.051,0.41),7.0);
        hit = hood(hit,o,d,inv,vec3(0.171,h+0.593,s*1.09),0.479,0.189);
    }
    hit = solid(hit,o,inv,vec3(0.08,1.458,-sign(dz)*1.247),vec3(0.151,0.061,0.367),7.0);
    hit = solid(hit,o,inv,vec3(0.051,roof-0.071,0.0),vec3(0.097,0.071,2.0),7.0);
    hit = lattice(hit,o,d,inv,vec2(-sign(dz)*1.247,1.893),vec2(0.267,0.381));
    if (basket>0.0) { hit=basketIron(hit,o,d,inv,dz); }
    return hit;
}

vec3 masonry(vec3 p, vec3 q, vec4 slab, float side, float dz, float h, vec3 hit, float seed) {
    float mat = hit.y;
    vec3 n = faceNormal(hit.z);
    vec2 u = vec2(q.z-dz,q.y);
    float portal = arch(u);
    if (mat==4.0) {
        vec2 a = q.zy;
        float m = aperture(a,dz,h);
        n = normalize(vec3(0.00003,m-aperture(a+vec2(0.0,0.009),dz,h),m-aperture(a+vec2(0.009,0.0),dz,h)));
    }
    vec2 uv = vec2(q.z+seed*7.1+q.x,q.y+0.331*q.x);
    if (n.y>0.5 && q.y>slab.w-0.5) { uv = vec2(q.z+seed*7.1,q.x); }
    vec4 a = chalk(uv*0.233);
    vec4 b = chalk(uv*1.47);
    vec3 base = plaster(q,a,b,seed);
    float occl = 0.71+0.29*smoothstep(0.011,0.331,q.y+q.z*0.083);
    float drip = sat((a.w*0.39+a.x)*0.91);
    float margin = rect(vec2(u.x,q.y-1.192),vec2(0.809,1.443));
    float wet = bell((q.y-0.317)*3.0)*wetness;
    float wear = sat(0.5+0.781*(a.y-0.5)+0.371*(b.x-0.5));
    if (mat==1.0 || mat==7.0) {
        float rim = bell((portal-0.063)*97.0)+bell((abs(u.x)-0.739)*111.0);
        if (q.x>0.1 && margin<0.013) {
            base *= 0.771+0.33*wear+0.37*rim;
            base *= 1.0-0.617*bell((portal-0.081)*147.0);
        } else {
            occl *= 1.0-0.417*bell(max(0.0,margin)*11.7);
        }
        float beneath = max(0.0,2.63-q.y);
        if (q.y<2.64 && abs(u.x)<0.92) { occl *= 1.0-0.77*bell(beneath*6.31); }
        float nearWin = windowCut(q.zy,h);
        if (q.x<-0.24) { nearWin = 1.0; }
        occl *= 0.49+0.51*smoothstep(0.0,0.177,nearWin);
        float pipe = abs(q.z+1.771+0.063*smoothstep(2.27,2.51,q.y)+0.004*a.x);
        float conduit = abs(q.y-3.081+0.097*sq(q.z*0.5)+0.013*sin(7.17*q.z));
        float line = min(pipe,conduit*2.19);
        float aa = 0.001*hit.x;
        float dark = 1.0-smoothstep(0.008,0.016+aa,line);
        float patina = smoothstep(0.067,0.121,abs(cell(q.y*1.41)));
        base = mix(base,vec3(0.029,0.017,0.013)*(0.83+0.71*bell((pipe-0.011)*331.0)),dark*(0.671+0.329*patina));
        base *= 1.0-0.521*bell((line-0.021)*47.0);
        float plaque = rect(vec2(q.z+sign(dz)*1.117,q.y-0.811),vec2(0.281,0.177));
        if (plaque<0.0) {
            base = mix(base,vec3(0.021,0.081,0.111)*(0.511+0.71*wear),0.617);
            base *= 1.0+0.31*bell((plaque+0.021)*133.0)-0.39*bell(plaque*137.0);
        }
    }
    if (mat==2.0) {
        base = cedar(u,a,seed);
        occl *= (0.21+0.79*smoothstep(0.0,0.279,-portal))*(1.0-0.411*smoothstep(1.49,2.19,u.y));
        vec2 ring = vec2(abs(u.x)-0.211,u.y-1.127);
        float r = abs(length(ring)-0.076);
        base = mix(base,vec3(0.433,0.217,0.093)*(0.571+0.531*sign(ring.y)),1.0-smoothstep(0.009,0.014,r));
        base *= 1.0-0.59*bell((r-0.023)*93.0);
    }
    if (mat==3.0) {
        float slat = fract(q.y*12.1+0.03*b.x);
        float centerSeam = cell((q.z+1.09)*0.918);
        float shadow = 1.0-0.417*bell(cell((q.z-0.09)*11.27)*6.71);
        base = mix(vec3(0.061,0.037,0.021),vec3(0.027,0.057,0.101),seed);
        base *= shadow*(0.43+0.797*slat)*(0.31+0.69*smoothstep(0.0,0.021,centerSeam));
        occl *= 0.63+0.37*wear;
    }
    if (mat==9.0) {
        float shine = bell(cell(q.z*11.27-0.057)*13.071);
        return vec3(0.013,0.009,0.006)*(0.57+0.671*a.y)+0.036*shine*bounce(p,vec3(-side,0.0,0.0));
    }
    if (mat==4.0) { occl *= 0.27+0.58*smoothstep(-0.171,0.167,q.x); }
    if (mat==5.0) { base = vec3(0.271,0.173,0.117)*(0.171+1.13*a.z+0.259*wear)*(0.31+0.69*smoothstep(0.01,0.043,cell(q.z*4.17))); }
    if (mat==6.0 || mat==8.0) {
        float hinge = dz;
        if (q.y>3.0) { hinge=sign(q.z)*1.09; }
        float v = fract((q.z-hinge)/0.137+0.5)-0.5;
        float crown = sqrt(max(0.0,1.0-4.0*sq(v)));
        base = mix(vec3(0.117,0.053,0.031),vec3(0.357,0.167,0.071),0.71*a.x+0.29*seed);
        base *= (0.31+0.67*crown)*(0.53+0.93*b.y);
        if (mat==8.0) {
            float front = 0.484;
            if (q.y>3.0) { front=0.36; }
            n = normalize(vec3(0.29+0.71*step(front-0.002,q.x),crown,v*2.0));
        } else { occl*=0.59; }
    }
    if (mat==1.0 || mat==4.0 || mat==7.0) {
        float holes = smoothstep(0.63,0.713,0.54*b.x+0.46*b.z);
        float lip = max(0.0,0.039-abs(a.x*0.79+a.y*0.111+b.x*0.109+0.021*b.z-0.648));
        float crack = 0.71+0.29*smoothstep(0.0,0.017,abs(0.634*a.x+0.267*b.x+0.11*a.y-0.647));
        base *= (1.0-0.59*holes)*crack;
        n = normalize(n+lip*vec3(0.57,27.3*(b.y-0.5),39.1*(a.y-0.5)));
        if (mat==1.0 && q.x<0.111) {
            float shadow = smoothstep(0.0,0.39,2.739-q.y)*(1.0-smoothstep(0.19,0.81,2.739-q.y));
            occl *= 1.0-0.319*shadow*(1.0-smoothstep(0.73,1.31,abs(u.x)));
        }
    }
    vec3 bump = vec3(b.x-0.5,a.y+0.53*b.z-0.765,b.y+0.33*a.w-0.665);
    n = outward(normalize(n+(0.67-0.43*smoothstep(3.0,13.0,hit.x))*bump),side,slab.y);
    return base*occl*bounce(p,n)*(1.0-0.331*wet);
}

vec2 potBase(float i, float side) {
    float dz = doorZ(i,side);
    return vec2(0.391,dz+0.999*sign(dz));
}
vec3 jar(vec3 p) {
    float r = length(p.xz);
    float rim = length(vec2(r-0.181,p.y-0.499))-0.031;
    float body = r-(0.16+0.091*bell((p.y-0.229)*6.117));
    float foot = r-0.161;
    float h = min(max(body,max(-p.y,p.y-0.487)),max(foot,max(p.y-0.057,-p.y-0.051)));
    return vec3(min(h,rim),body,rim);
}
vec4 fern(vec3 o, vec3 d, float cap, float seed) {
    float best = cap;
    vec3 leaves = vec3(0.0);
    float t = TAU*fract(time);
    for (int j = 0;j<22;j++) {
        float i = float(j);
        float a = i*2.39996+seed*27.0+0.041*sin(t+17.0*seed+i);
        vec2 root = vec2(cos(a),sin(a));
        vec2 across = vec2(-root.y,root.x);
        float tilt = float((281*j+int(round(1000.0*seed))+1000)%1000)*0.001;
        float reach = (0.491-0.241*tilt)*(0.79+0.34*foliage);
        float rise = (0.41+tilt*0.643)*(0.871+0.19*foliage);
        float fall = 0.681-0.093*tilt+0.039*sin(2.0*t+i);
        // Intersect the curved frond along its radial axis, then clip the
        // leaflets across its spine. The two roots see both sides of an arch.
        float x = (dot(o.xz,root)-0.037)/reach;
        float v = dot(d.xz,root)/reach;
        float b = d.y+(2.0*x*fall-rise)*v;
        float c = o.y-0.483+(x*fall-rise)*x;
        float disc = b*b-4.0*fall*v*v*c;
        if (disc < 0.0) { continue; }
        float h = -0.5*(b+mix(-1.0,1.0,step(0.0,b))*sqrt(disc));
        for (int f = 0;f<2;f++) {
            float dist = h/max(0.00000001,fall*v*v);
            if (f==1) { dist=c/(h+0.0000001); }
            if (dist<=0.013 || dist>=best) { continue; }
            float u = x+v*dist;
            if (u<=0.0 || u>1.0) { continue; }
            float lateral = dot(o.xz+dist*d.xz,across);
            float w = abs(lateral);
            float spine = 1.0-smoothstep(0.001,0.0041,w);
            float teeth = cell(u*17.0-w*7.3);
            float pinna = 1.0-smoothstep(0.177,0.469,teeth);
            if (fract(7.1*seed)<0.19) { pinna=0.53+0.11*pinna; }
            float size = (0.021+0.041*foliage)*sqrt(max(0.0,u*(1.0-u)))*2.0;
            if (w>size*(0.091+0.909*pinna)+0.0021) { continue; }
            best = dist;
            leaves = mix(vec3(0.007,0.021,0.004),vec3(0.081,0.147,0.031),sat(0.49*u+0.17*spine+0.31*tilt+0.15*root.y));
            leaves *= (0.39+0.77*pinna+0.373*spine)*(0.61+0.41*tilt);
        }
    }
    return vec4(leaves,best);
}
vec4 garden(vec3 eye, vec3 ray, vec3 o, vec3 d, vec3 inv, float side, vec4 slab, float k, vec4 old, float high) {
    vec2 root = potBase(cyclic(k),side);
    vec3 c = vec3(root.x,grade(root.y),root.y);
    float scale = 1.0;
    if (high>0.0) {
        c = vec3(0.236,1.198,-sign(doorZ(cyclic(k),side))*1.247);
        scale = 0.611;
    }
    vec3 p = (o-c)/scale;
    vec3 clip = boxRay(p-vec3(0.0,0.47,0.0),inv,vec3(0.61,0.531,0.61));
    if (clip.x>=clip.y || clip.y<0.0 || clip.x*scale>=old.w) { return old; }
    vec4 result = old;
    vec3 lo = boxRay(p-vec3(0.0,0.233,0.0),inv,vec3(0.259,0.299,0.259));
    float m = max(0.011,lo.x);
    for (int j = 0;j<24;j++) {
        if (m>=min(lo.y,result.w/scale)) { break; }
        vec3 q = p+m*d;
        vec3 r = jar(q);
        if (r.x<0.002) {
            vec3 n = normalize(vec3(jar(q+vec3(0.003,0.0,0.0)).x,jar(q+vec3(0.0,0.003,0.0)).x,jar(q+vec3(0.0,0.0,0.003)).x)-vec3(r.x)+vec3(0.000001));
            vec4 a = chalk(q.xy+q.zy*0.41);
            vec3 stain = vec3(0.219,0.093,0.041)*(0.119+0.731*a.y+0.513*a.w+0.197*a.z);
            stain *= (0.39+0.61*smoothstep(0.07,0.249,q.y))*(1.0-0.619*bell((q.y-0.45)*83.0));
            result = vec4(stain*bounce(eye+ray*m*scale,outward(n,side,slab.y)),m*scale);
            break;
        }
        m += r.x*0.531;
    }
    vec4 leaf = fern(p,d,result.w/scale,0.117*cyclic(k)+0.23*side);
    if (leaf.y>0.0) {
        vec3 n = normalize(vec3(-0.41*side,0.731,-0.232));
        result = vec4(leaf.rgb*bounce(eye+ray*leaf.w*scale,n),leaf.w*scale);
    }
    return result;
}

vec3 paving(vec3 p, vec3 ray, float d) {
    vec4 s = chalk(p.xz*vec2(0.271,0.25));
    vec4 grit = chalk(p.xz*vec2(1.71,1.25));
    float row = 4.0*p.z+0.071*sin(p.x*4.31+p.z*TAU*0.125)+0.211*(s.x-0.5)+0.077*(s.y-0.5);
    float jitter = hash21(ivec2(vec2(0.0,floor(fract(row/96.0)*96.0))));
    vec2 uv = vec2((p.x-0.311*center(p.z))*2.291+0.71*jitter+0.097*s.y+0.097*s.x,row);
    vec2 box = fract(uv)-vec2(0.5);
    vec2 id = vec2(floor(uv.x),floor(fract(uv.y/96.0)*96.0));
    float shade = hash21(ivec2(id));
    vec2 cellQ = abs(box)-vec2(0.317,0.319);
    float edge = length(max(cellQ,vec2(0.0)))+min(0.0,max(cellQ.x,cellQ.y))-0.153+0.087*(grit.y-0.471)+0.021*(shade-0.5);
    float gap = smoothstep(-0.033,0.019,edge+0.047*(grit.z-0.5));
    float bevel = smoothstep(-0.189,-0.009,edge)*(1.0-gap);
    vec3 stone = mix(vec3(0.061,0.051,0.043),vec3(0.13,0.111,0.107),sat(shade*0.731+0.611*s.x-0.21));
    stone *= (0.291+0.479*s.y+0.793*grit.z)*(1.0-0.619*gap);
    vec2 delta = (0.031+0.31*bevel)*box+0.141*(grit.yz-vec2(0.5))+0.049*(s.yx-vec2(0.5));
    vec3 n = normalize(vec3(delta.x,1.0,0.083+delta.y));
    float k = floor(p.z*0.25);
    float side = sign(p.x-center(p.z)+0.00001);
    vec4 slab = blockAt(k,side);
    vec3 q = localPoint(p,slab,side);
    float pot = length(q.xz-potBase(cyclic(k),side));
    float ao = (0.34+0.66*smoothstep(-0.01,0.491,q.x))*(1.0-0.81*bell(pot*3.6));
    float doorstep = rect(vec2(q.x-0.071,q.z-doorZ(cyclic(k),side)),vec2(0.25,0.711));
    ao *= 1.0-0.71*bell(max(0.0,doorstep)*12.1);
    vec3 c = stone*bounce(p,n)*ao;
    float channel = bell((p.x-center(p.z))*1.371);
    float wet = sat(wetness*(0.319+1.131*channel)*(0.311+smoothstep(0.331,0.731,0.72*s.x+0.28*grit.x)))*(1.0-0.813*gap);
    vec3 r = normalize(reflect(ray,n));
    float band = 0.0;
    float flicker = 0.0;
    for (int j = -1;j<6;j++) {
        vec3 v = starAt(k+float(j))-p;
        float l = dot(v,v);
        vec3 h = normalize(v);
        float err = 1.0-sat(dot(r,h));
        float stretch = bell((r.x-h.x)*(19.7+7.31*shade))*bell((r.y-h.y)*4.191);
        float visible = smoothstep(1.13,2.31,v.z)*(1.0-smoothstep(11.7,15.31,v.z));
        band += (1.37*stretch+0.117*bell((r.x-h.x)*13.7)*bell((r.y-h.y)*1.91))*visible;
        flicker += (exp(-err*181.0)+0.191*exp(-err*31.0))*(1.0-smoothstep(13.0,16.0,v.z))/(1.0+0.027*l);
    }
    float spec = 0.311+pow(sat(1.0+ray.y),3.0);
    vec3 sheen = lightGold()*(flicker*0.89+0.651*band)+skylight()*0.231*smoothstep(0.0,0.63,r.y);
    return (1.0-0.38*wet)*c+wet*ao*spec*sheen*(0.041+1.31*smoothstep(0.19,0.831,grit.z));
}

// Intersect the inclined faces in the lantern's own rotating frame.
vec4 fixture(vec3 eye, vec3 ray, float k, float survey, vec4 old) {
    vec3 c = starAt(k);
    vec3 oc = eye-c;
    vec4 result = old;
    float dist = -oc.z/(max(0.00001,abs(ray.z))*(2.0*step(0.0,ray.z)-1.0));
    if (dist<=0.0 || dist>old.w+0.621) {
        if (survey<=0.0 || dot(oc,ray)>0.46 || dot(oc,ray)<-old.w-0.621) { return old; }
        dist = -1.0;
    }
    float i = cyclic(k);
    float t = TAU*fract(time);
    float side = sideFor(i);
    vec2 wh = oc.xy+ray.xy*dist;
    vec4 slab = blockAt(k,side);
    float wall = (slab.x+slab.y*(c.z-slab.z)-c.x)*side;
    float span = wh.x*side;
    float aa = 0.00077*dist+0.001;
    if (dist>0.0 && dist < result.w && wh.y>0.15 && wh.y<1.311 && span<wall+0.051) {
        float bracket = 0.761;
        float cord = max(abs(wh.x)-0.0043,wh.y-bracket);
        float height = bracket+0.013*span+0.041*sq(span);
        float line = abs(wh.y-height)-0.011;
        float iron = max(line,max(span-wall,-span-0.097));
        float tendril = abs(length(vec2(span-wall+0.217,wh.y-height+0.209))-0.211)-0.0081;
        float little = abs(length(vec2(span-0.091,wh.y-height+0.093))-0.091)-0.0087;
        float mount = max(abs(span-wall+0.037)-0.027,abs(wh.y-height+0.281)-0.371);
        float cable = abs(wh.y-(bracket+0.107*span+0.081*span*span))-0.0061;
        if (span<0.0) { iron=min(iron,cable); }
        float scroll = min(min(iron,mount),min(cord,min(tendril,little)));
        float coverage = 1.0-smoothstep(-aa,aa,scroll);
        result = vec4(mix(result.rgb,vec3(0.011,0.008,0.007),coverage),mix(result.w,dist,step(0.49,coverage)));
    }
    float qb = dot(oc,ray);
    float d2 = max(dot(oc,oc)-qb*qb,0.0);
    float vis = smoothstep(-0.361,0.0,old.w+qb);
    // A lantern behind the ray does not glow in front of it.
    if (survey>0.0) { vis *= mix(step(0.0,dist),smoothstep(-0.05,0.31,-qb),survey); }
    float halo = 0.049*exp(-d2*3.47)+0.021*exp(-d2*0.79);
    result = vec4(result.rgb+lightGold()*vis*halo*(1.0-smoothstep(17.0,23.0,dist)),result.w);
    if (d2>0.2116) { return result; }
    float halfChord = sqrt(max(0.0,0.2116-d2));
    float lo = max(0.07,-qb-halfChord);
    float hi = min(old.w,-qb+halfChord);
    float rot = 0.281*sin(t+1.1*i)+i*1.11;
    float cr = cos(rot);
    float sr = sin(rot);
    for (int j = 0;j<28;j++) {
        if (lo>hi) { break; }
        vec3 v = (oc+lo*ray)*1.33;
        vec3 q = vec3(v.x*cr-v.z*sr,v.y,v.x*sr+v.z*cr);
        vec3 a = abs(q);
        float mx = max(a.x,max(a.y,a.z));
        float mn = min(a.x,min(a.y,a.z));
        float md = a.x+a.y+a.z-mx-mn;
        float axis = mx*0.391+md*0.761+mn*0.761-0.161;
        float diag = (mx+md+mn)*0.319+(mx-mn)*1.293-0.187;
        float stepD = min(axis,diag);
        if (stepD<0.0031+0.00029*dist) {
            float r = length(q);
            float seam = min(abs(md-mn),min(abs(mx-md),1.15*mn))/max(0.021,r);
            float solder = 1.0-smoothstep(0.034,0.079,seam);
            float az = atan(q.z,q.x+0.000001)*24.0;
            float punch = abs(sin(az+q.y*52.0)*cos(az-q.y*52.0));
            float hole = smoothstep(0.39,0.79,punch);
            float shine = exp(-r*5.1);
            vec3 brass = vec3(0.077,0.039,0.013)+0.121*lightGold()*shine;
            vec3 gold = mix(lightGold()*1.43,vec3(4.11,2.911,1.453)*lanterns,sat(shine+hole));
            float pulse = 0.93+0.07*sin(t*2.0+i*2.1);
            vec3 color = mix(brass,gold*pulse,sat(0.213+0.731*hole+0.61*shine)*(1.0-0.94*solder));
            result = vec4(color,lo);
            break;
        }
        lo += stepD*0.411;
    }
    return result;
}

// The evening haze of the lane closes the horizon in every direction.
vec3 horizon(vec3 ray) {
    return mix(skylight()*0.199,sky(ray),smoothstep(0.071,0.18,ray.y));
}

vec4 terraces(vec3 eye, vec3 ray, vec4 old) {
    // Walk the roof lots in ray order. Each floor is level on the inclined lane.
    vec3 inv = (step(vec3(0.0),ray)*2.0-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    vec2 lot = floor(eye.xz/3.0);
    vec2 inc = sign(inv.xz);
    vec2 nextT = (3.0*(lot+0.5+0.5*inc)-eye.xz)*inv.xz;
    float t = 0.0;
    for (int j = 0;j<20;j++) {
        if (t>=old.w) { break; }
        float z = lot.y*3.0+1.5;
        float x = lot.x*3.0+1.5;
        float lane = center(z);
        float edge = abs(x-lane);
        if (edge>1.84) {
            float row = lot.y-8.0*floor(lot.y*0.125);
            float seed = hash21(ivec2(vec2(lot.x,row)));
            float scale = fract(17.713*seed);
            float height = 2.41+2.97*seed;
            float halfX = min(1.44-0.36*scale,0.5*(edge-1.41));
            float shift = sign(x-lane)*max(0.0,2.85+halfX-edge);
            halfX = min(halfX,1.48-0.5*shift);
            float base = grade(z);
            vec3 mid = vec3(x+sign(shift)*min(1.48-halfX,abs(shift)),base+0.5*height-0.2,z);
            vec3 size = vec3(halfX,0.5*height+0.2,1.42-0.23*fract(6.71*seed));
            vec3 b = boxRay(eye-mid,inv,size);
            // One dark tone for an eye inside a house.
            if (j==0 && b.x<0.0 && b.y>0.0) { return vec4(0.003,0.005,0.012,0.0); }
            vec3 top = vec3(mid.x+(scale-0.5)*halfX,base+height+0.53,z-0.51);
            vec3 ts = vec3(halfX*0.43,0.53,0.53);
            vec3 crown = boxRay(eye-top,inv,ts);
            if (seed>0.41 && crown.x>0.001 && crown.x<crown.y && (b.x<0.001 || b.x>=b.y || crown.x<b.x)) {
                b = crown;
                mid = top;
                size = ts;
            }
            if (b.x>0.001 && b.x<b.y && b.x<old.w) {
                vec3 p = eye+b.x*ray;
                vec3 q = p-mid;
                vec3 n = faceNormal(b.z);
                float course = size.y-q.y;
                float u = q.x+q.z;
                float aa = 0.005+0.0018*b.x;
                vec2 st = vec2(u+seed*11.0,p.y-grade(z));
                if (n.y>0.5) { st = q.xz+vec2(seed*11.0,0.0); }
                vec4 stone = chalk(st*0.211);
                vec3 plasterTint = mix(vec3(0.19,0.31,0.61),vec3(0.83,0.74,0.60),scale);
                vec3 shade = plasterTint*skylight()*(0.51+stone.x)*(0.52+0.39*n.y+0.14*n.x-0.12*n.z);
                if (n.y>0.5) {
                    float rim = min(size.x-abs(q.x),size.z-abs(q.z));
                    shade *= 0.66+0.64*smoothstep(0.04,0.14,rim);
                    shade *= 0.89+0.11*smoothstep(0.0,0.05,cell(2.0*q.z));
                } else {
                    float v = course-1.92*floor(course/1.92)-0.89;
                    float w = cell(u*1.04);
                    float opening = max(w-0.181,max(abs(v)-0.336,length(vec2(w,min(0.0,v+0.19)))-0.181));
                    float mask = (1.0-smoothstep(-aa,aa,opening))*step(0.48,course);
                    float glow = step(0.66,fract(9.75*seed+floor(u*1.04+0.5)*0.397+floor(course/1.92)*0.22));
                    float bars = smoothstep(0.021,0.065,cell(w*12.0));
                    shade *= 0.68+0.32*smoothstep(0.081,0.15,abs(course-0.19));
                    shade = mix(shade,vec3(0.008,0.011,0.023)+lightGold()*glow*(0.21+0.37*bars),mask);
                }
                return vec4(shade,b.x);
            }
        }
        if (nextT.x<nextT.y) {
            t = nextT.x;
            nextT.x += 3.0*abs(inv.x);
            lot.x += inc.x;
        } else {
            t = nextT.y;
            nextT.y += 3.0*abs(inv.z);
            lot.y += inc.y;
        }
    }
    return old;
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = direction(uv,eye);
    float sense = 1.0;
    float travelZ = ray.z;
    float entry = 0.0;
    float survey = 0.0;
    if (rigChanged()) {
        vec2 q = rigFov()*(uv-vec2(0.5))*resolution/min(resolution.x*1.32,resolution.y);
        vec3 f = normalize(vec3((center(eye.z+6.93)-eye.x)*0.133,0.031+0.011*sin(fract(time)*TAU),1.0));
        vec3 r = normalize(vec3(f.z,0.0,-f.x));
        vec3 up = vec3(0.0,1.0,0.0);
        vec3 ahead = cross(r,up);
        vec3 film = 0.84*f+r*q.x+cross(f,r)*q.y;
        ray = rigDirection(normalize(vec3(film.xy,max(0.07,film.z))),r,up,ahead);
        eye = rigOrigin(eye,r,up,ahead,1.13);
        // Bring in the side lots and nearby fixtures as the shot opens up.
        survey = smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))
            +length(viewMatrix[1].xyz-up)+abs(rigFov()-1.0)
            +0.2*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0)));
        float distY = eye.y-grade(eye.z);
        float rate = ray.y+0.083*ray.z;
        if (distY<0.0) { return vec4(0.003,0.005,0.012,0.01); }
        if (distY>7.85) {
            if (rate>=-0.0001) { return vec4(horizon(ray),38.0); }
            entry = (7.85-distY)/rate;
            if (entry>87.0) { return vec4(horizon(ray),38.0); }
            eye += ray*entry;
        }
        float offset = floor(eye.z/24.0)*24.0;
        eye -= vec3(0.0,grade(offset),offset);
        if (ray.z<0.0) { sense = -1.0; }
        travelZ = sense*max(0.00001,abs(ray.z));
    }
    float slope = ray.y+0.083*ray.z;
    float floorD = (eye.y-grade(eye.z))/max(0.0001,-slope);
    float cap = min(floorD,38.0);
    vec4 hit = vec4(cap,0.0,0.0,0.0);
    float chosen = 0.0;
    float k0 = floor(eye.z*0.25);
    vec4 gardenHit = vec4(0.0,0.0,0.0,cap);
    for (int j = 0;j<11;j++) {
        float k = k0+sense*float(j);
        float t0 = max(0.01,(4.0*k+2.0*(1.0-sense)-eye.z)/travelZ);
        if (t0>min(hit.x,gardenHit.w) || (eye.y+ray.y*t0-grade(k*4.0)>7.43 && slope>=0.0)) { break; }
        for (int u = 0;u<2;u++) {
            float side = 2.0*float(u)-1.0;
            vec4 slab = blockAt(k,side);
            vec3 o = localPoint(eye,slab,side);
            if (j==0 && rigChanged() && o.x>-1.458 && o.x<-0.24 && o.y>0.0 && o.y<slab.w && abs(o.z)<2.0) {
                return vec4(0.003,0.005,0.012,0.01);
            }
            vec3 d = localDir(ray,slab,side);
            vec3 inv = (step(vec3(0.0),d)*2.0-vec3(1.0))/max(abs(d),vec3(0.0000001));
            vec3 limits = boxRay(o-vec3(-0.231,slab.w*0.5-0.171,0.0),inv,vec3(1.251,0.5*slab.w+0.34,2.079));
            if (limits.x>=limits.y || limits.y<0.0 || limits.x>=min(hit.x,gardenHit.w)) { continue; }
            float dz = doorZ(cyclic(k),side);
            float h = 3.471+(slab.w-4.47)*0.39;
            vec3 m = shelter(o,d,inv,hit.xyz,dz,h,slab.w,sideFor(k)*side);
            if (m.x<hit.x) {
                hit = vec4(m,side);
                chosen = k;
            }
            gardenHit = garden(eye,ray,o,d,inv,side,slab,k,gardenHit,0.0);
            if (sideFor(k)==side) {
                gardenHit = garden(eye,ray,o,d,inv,side,slab,k,gardenHit,1.0);
            }
        }
    }
    vec4 result = vec4(0.0,0.0,0.0,hit.x);
    vec3 p = eye+hit.x*ray;
    if (gardenHit.w<hit.x) {
        result = gardenHit;
    } else if (hit.y>0.0) {
        vec4 slab = blockAt(chosen,hit.w);
        vec3 q = localPoint(p,slab,hit.w);
        float seed = hash21(ivec2(vec2(cyclic(chosen),hit.w)));
        float dz = doorZ(cyclic(chosen),hit.w);
        float h = 3.471+(slab.w-4.47)*0.39;
        result = vec4(masonry(p,q,slab,hit.w,dz,h,hit.xyz,seed),hit.x);
    } else if (floorD<38.0) {
        result = vec4(paving(p,ray,hit.x),hit.x);
    } else {
        result = vec4(sky(ray),38.0);
    }
    if (rigChanged() && (abs(eye.x-center(eye.z))>1.0 || eye.y-grade(eye.z)>3.4 || result.w>2.1)) {
        result = mix(result,terraces(eye,ray,result),survey);
    }
    for (int j = 0;j<9;j++) {
        float k = k0+sense*float(j);
        if ((4.0*k+3.29-eye.z)/travelZ > result.w+0.71) {
            if (survey<=0.0 || abs(ray.z)>0.86) { break; }
        }
        result = fixture(eye,ray,k,survey,result);
    }
    float fog = (1.0-exp(-0.021*max(result.w-3.7,0.0)))*0.641;
    vec3 haze = mix(skylight()*0.199,sky(ray),smoothstep(0.071,0.18,ray.y));
    vec3 lit = mix(result.rgb,haze,max(fog,smoothstep(28.0,37.0,result.w)));
    if (entry>0.0) {
        lit = mix(lit,haze,max(1.0-exp(-0.017*entry),smoothstep(34.0,85.0,entry)));
    }
    return vec4(max(lit,vec3(0.0)),result.w+entry);
}

void main() { fragColor = draw(v_texCoord); }
