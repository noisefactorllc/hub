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
uniform float incline;
uniform float lift;
uniform sampler2D poseTex;
uniform sampler2D solarTex;
uniform sampler2D landTex;
uniform sampler2D binsTex;
uniform sampler2D feedTex;
in vec2 v_texCoord;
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

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float turnTime() { return fract(time)*6.28318530718; }
float bell(float a) { return exp(-a*a); }
float sideOf(float x) { return 2.0*step(0.0,x)-1.0; }
float reciprocal(float x) { return sideOf(x)/max(0.00000001,abs(x)); }
vec3 inverseRay(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.00000001));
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

vec3 shotEye() {
    return vec3(2.717*(travel-0.5),2.719+0.93*(altitude-0.5),2.19*(approach-0.5));
}
vec3 camera() {
    vec3 origin = shotEye();
    if (!rigChanged()) { return origin; }
    vec3 shift = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.7);
    vec3 span = vec3(2.22,4.13,7.3)-origin;
    if (shift.x<0.0) { span.x = origin.x+2.22; }
    if (shift.y<0.0) { span.y = origin.y-1.45; }
    if (shift.z<0.0) { span.z = origin.z+9.3; }
    vec3 scaled = shift/span;
    return origin+shift/sqrt(vec3(1.0)+scaled*scaled);
}
vec3 sun() { return vec3(-0.213,1.0,0.171); }
vec2 projectSun(vec3 p) {
    return (p.xz-p.y*sun().xz-vec2(0.0,14.31))/12.0;
}
// The tilt frame carries the tooth roots, heated rims, suspension
// and discharge nozzles. Only the rim and teeth turn in this frame.
float wheelR(float k) { return 1.817+1.907*k; }
float wheelA(float k) {
    return (incline-0.51)*(0.173-0.049*k)*cos(2.91*k)+0.023*sin(turnTime()+k*2.1);
}
float spin(float k) {
    float t = turnTime();
    return t*(1.0-4.0*fract(0.5*k))+0.079*sin(3.0*t+k)+0.191*k;
}
float gauge(float k) { return 0.193+0.061*k; }
vec3 wheel(float k) {
    return vec3(0.0,5.371+1.373*k+0.719*(lift-0.5),14.31);
}
vec3 axial(float k) {
    float a = wheelA(k);
    return vec3(0.0,cos(a),sin(a));
}
vec3 radiusAxis(float k, float theta) {
    float a = wheelA(k);
    return vec3(cos(theta),-sin(theta)*sin(a),sin(theta)*cos(a));
}
vec3 viewRay(vec2 uv) {
    vec3 eye = shotEye();
    float t = turnTime();
    float aspect = resolution.x/resolution.y;
    float narrow = 1.0-smoothstep(0.69,1.41,aspect);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.191);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.019*sin(t*2.0));
    float pitch = 0.233+0.021*eye.z-0.047*(eye.y-2.719)+0.013*cos(t);
    vec2 yz = turn(vec2(film.y,1.141-0.311*narrow),-pitch);
    vec2 xz = turn(vec2(film.x,yz.y),0.069*eye.x-0.013*sin(t));
    vec3 axis = normalize(vec3(xz.x,yz.x,max(0.001,xz.y)));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec4 ironAt(vec2 p) {
    vec2 q = abs(fract(p/9.0)*2.0-vec2(1.0))*766.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0),texelFetch(landTex,i+ivec2(1,1),0),f.x),f.y);
}
float transmission(vec3 p) {
    vec2 uv = projectSun(p);
    vec2 q = clamp((uv+vec2(1.0))*192.0-vec2(0.5),vec2(0.0),vec2(382.999));
    ivec2 base = ivec2(q);
    vec2 f = fract(q);
    vec4 z = vec4(texelFetch(solarTex,base,0).x,texelFetch(solarTex,base+ivec2(1,0),0).x,
                  texelFetch(solarTex,base+ivec2(0,1),0).x,texelFetch(solarTex,base+ivec2(1,1),0).x);
    vec4 amount = smoothstep(vec4(-0.087),vec4(0.137),vec4(p.y)-z+vec4(0.13));
    float light = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    return mix(light,1.0,smoothstep(0.89,0.999,max(abs(uv.x),abs(uv.y))));
}
// A shared set of masks projects exact oriented components into
// perspective tiles and the overhead transmission atlas.
vec3 trace(vec3 eye, vec3 ray, float limit, vec2 tileUV, int viewId) {
    vec3 best = vec3(limit,-1.0,0.0);
    ivec2 tile = clamp(ivec2((tileUV+vec2(1.0))*vec2(32.0,24.0)),ivec2(0),ivec2(63,47));
    for (int g = 0; g<14; g++) {
        vec4 words = texelFetch(binsTex,tile+ivec2(64*g,48*viewId),0);
        if (dot(words,vec4(1.0))==0.0) { continue; }
        for (int lane = 0; lane<4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j<20; j++) {
                if (bits==0u) { break; }
                int i = 80*g+20*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 origin = texelFetch(poseTex,ivec2(0,i),0);
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 rel = eye-origin.xyz;
                vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                vec3 extent = vec3(u.w,v.w,w.w);
                vec3 inv = inverseRay(d);
                vec3 c0 = (-extent-o)*inv;
                vec3 c1 = (extent-o)*inv;
                vec3 lo = min(c0,c1);
                vec3 hi = max(c0,c1);
                float nearT = max(lo.x,max(lo.y,lo.z));
                float farT = min(hi.x,min(hi.y,hi.z));
                if (nearT>=min(best.x,farT) || farT<0.0) { continue; }
                if (origin.w>=20.0) {
                    float a = dot(d.xz,d.xz);
                    if (a>0.000000001) {
                        float middle = -dot(o.xz,d.xz)/a;
                        vec2 r = o.xz+d.xz*middle;
                        float h = sq(extent.x)-dot(r,r);
                        if (h<=0.0) { continue; }
                        float span = sqrt(h/a);
                        nearT = max(nearT,middle-span);
                        farT = min(farT,middle+span);
                    } else if (dot(o.xz,o.xz)>sq(extent.x)) { continue; }
                }
                if (nearT>0.0 && nearT<min(best.x,farT)) {
                    best = vec3(nearT,float(i),farT-nearT);
                }
            }
        }
    }
    return best;
}
// Intersect an annular cylinder, retaining both intervals across the bore.
float sleeve(vec3 o, vec3 d, float ring, float bore, float h) {
    vec2 slab = (vec2(-h,h)-vec2(o.y))*reciprocal(d.y);
    float lo = min(slab.x,slab.y);
    float hi = max(slab.x,slab.y);
    float a = dot(d.xz,d.xz);
    if (a<0.000000001) {
        float r = length(o.xz);
        if (r<ring && r>=bore && lo>0.0) { return lo; }
        return 131.0;
    }
    float mid = -dot(d.xz,o.xz)/a;
    vec2 c = o.xz+d.xz*mid;
    float dist = dot(c,c);
    float disc = ring*ring-dist;
    if (disc<=0.0) { return 131.0; }
    float delta = sqrt(disc/a);
    lo = max(lo,mid-delta);
    hi = min(hi,mid+delta);
    float inside = bore*bore-dist;
    if (inside>0.0) {
        float core = sqrt(inside/a);
        if (lo>=mid-core && lo<mid+core) { lo = mid+core; }
    }
    if (lo<hi && lo>0.0) { return lo; }
    return 131.0;
}
vec3 machine(vec3 eye, vec3 ray, vec3 raw) {
    vec3 hit = raw;
    for (int i = 0; i<3; i++) {
        float k = float(i);
        vec3 rel = eye-wheel(k);
        float a = -wheelA(k);
        vec3 o = vec3(rel.x,turn(rel.yz,a));
        vec3 d = vec3(ray.x,turn(ray.yz,a));
        float r = wheelR(k);
        float distanceT = sleeve(o,d,r+0.017,r-0.311-0.081*k,gauge(k));
        if (distanceT<hit.x) { hit = vec3(distanceT,1120.0+k,0.0); }
    }
    vec3 local = eye-vec3(0.0,1.011,14.31);
    float apron = sleeve(local,ray,3.931,3.679,1.107);
    if (apron<hit.x) { hit = vec3(apron,1123.0,0.0); }
    float lip = sleeve(local-vec3(0.0,0.991,0.0),ray,4.047,3.661,0.11);
    if (lip<hit.x) { hit = vec3(lip,1124.0,0.0); }
    float steel = sleeve(local-vec3(0.0,1.059,0.0),ray,3.701,0.0,0.037);
    if (steel<hit.x) { hit = vec3(steel,1125.0,0.0); }
    return hit;
}
// Polished ridges, scale, and reflected glow from the bath and the
// overhead belt. The roughness varies within the same casting.
vec3 foundry(vec3 p, vec3 ray, vec3 n, vec2 sheet, float rough, float sunlit) {
    vec4 m = ironAt(sheet*0.891);
    vec4 f = ironAt(sheet*2.371);
    float rust = smoothstep(0.317,0.71,0.5*m.x+0.37*f.x+0.31*m.y);
    vec3 gunmetal = mix(vec3(0.037,0.047,0.053),vec3(0.091,0.063,0.047),rust*rough);
    gunmetal *= (0.39+0.79*m.y+0.431*f.z)*(1.0-0.371*rough*f.w);
    vec3 furnace = vec3(0.0,2.13,14.31)-p;
    float atten = 1.0/(1.0+0.037*dot(furnace,furnace));
    vec3 dir = normalize(furnace);
    vec3 g = normalize(n+0.179*rough*(m.xyz-vec3(0.5)));
    vec3 r = reflect(ray,g);
    float fres = pow(sat(1.0+dot(ray,g)),3.2);
    float spec = pow(sat(dot(r,dir)),23.0);
    float underLit = sat(dot(g,dir)*0.711+0.29);
    float coolTop = sat(g.y*0.57+0.43);
    vec3 c = gunmetal*(vec3(0.47,0.579,0.71)*coolTop*(0.61+0.91*sunlit)+vec3(3.731,1.131,0.231)*underLit*atten);
    c += vec3(1.31,0.53,0.137)*spec*atten*(0.43+0.6*f.z);
    c += vec3(0.231,0.273,0.331)*fres*coolTop*(0.271+0.73*m.y);
    float along = max(0.0,dot(furnace.xz,r.xz)/max(dot(r.xz,r.xz),0.0001));
    float miss = length(furnace.xz-r.xz*along);
    float rise = p.y+along*r.y;
    float belt = (1.0-smoothstep(4.31,6.81,miss))*bell(0.531*(rise-7.771));
    c += vec3(0.217,0.091,0.019)*belt*(0.311+0.917*sq(f.y));
    float rim = pow(sat(dot(r,normalize(sun()))),71.0);
    c += vec3(1.21,1.31,1.417)*rim*sunlit;
    return c;
}
vec3 melt(float x) {
    vec3 red = vec3(2.711,0.231,0.005);
    vec3 gold = vec3(7.31,2.09,0.179);
    vec3 hot = vec3(13.51,9.211,3.419);
    return mix(mix(red,gold,smoothstep(0.193,0.691,x)),hot,smoothstep(0.69,0.97,x));
}
vec3 steelwork(vec3 p, vec3 ray, vec3 hit, float t, float sunlit) {
    int i = int(hit.y);
    vec4 origin = texelFetch(poseTex, ivec2(0, i), 0);
    vec4 u = texelFetch(poseTex, ivec2(1, i), 0);
    vec4 v = texelFetch(poseTex, ivec2(2, i), 0);
    vec4 w = texelFetch(poseTex, ivec2(3, i), 0);
    vec3 rel = p - origin.xyz;
    vec3 q = vec3(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    vec3 size = vec3(u.w, v.w, w.w);
    vec3 st = q / size;
    float key = origin.w;

    vec3 edge = size - abs(q);
    vec3 normal = u.xyz * mix(-1.0, 1.0, step(0.0, q.x));
    if (edge.y < edge.x) { normal = v.xyz * mix(-1.0, 1.0, step(0.0, q.y)); }
    if (edge.z < min(edge.x, edge.y)) { normal = w.xyz * mix(-1.0, 1.0, step(0.0, q.z)); }

    float bevel = min(max(edge.x,edge.y),min(max(edge.y,edge.z),max(edge.z,edge.x)));
    vec2 sheet = vec2(q.x+q.z,q.y);
    if (edge.y<min(edge.x,edge.z)) { sheet = q.xz; }
    if (key>=20.0) {
        float radius = length(q.xz);
        float radial = size.x-radius;
        float angle = atan(q.z,sideOf(q.x)*max(0.000001,abs(q.x)));
        if (i>=360 && i<520 && (i-360)%80>=6 && (i-360)%80<12) { angle -= t*sideOf(p.x); }
        bevel = max(edge.y,radial);
        if (radial<edge.y) {
            normal = normalize(q.x*u.xyz+q.z*w.xyz);
            sheet = vec2(radius*cos(angle)+0.53*radius*sin(angle),q.y);
        } else {
            normal = v.xyz*sideOf(q.y);
            sheet = vec2(cos(angle),sin(angle))*radius;
        }
    }
    vec4 alloy = ironAt(sheet*1.71);
    float lip = 1.0-smoothstep(0.0,0.013+0.011*alloy.x,bevel);
    vec3 lit = foundry(p,ray,normal,sheet,1.0,sunlit);
    float edgeLight = sat(0.31-0.57*normal.z-0.33*normal.y);
    lit += vec3(0.261,0.207,0.159)*lip*edgeLight*(0.51+0.69*alloy.z);
    if (key<3.0) {
        float bevelLight = smoothstep(0.171,0.93,0.49-0.47*normal.x);
        float polish = pow(sat(1.0+dot(ray,normal)),3.0);
        float root = 1.0-smoothstep(-0.931,-0.719,st.y-0.07*alloy.y);
        float heat = sat(root*(0.571+0.431*alloy.x));
        float cut = 0.5+0.5*sin(q.y*137.11+alloy.x*7.711);
        float temper = smoothstep(0.043,0.111,abs(st.z))*sq(alloy.y);
        lit *= 0.83+0.711*bevelLight+0.19*cut;
        lit += vec3(0.17,0.157,0.139)*temper*sat(-normal.z);
        lit += vec3(0.219,0.211,0.201)*polish*sunlit;
        lit += vec3(0.261,0.091,0.017)*sq(sat(0.57-0.53*st.y))*alloy.y;
        lit += melt(heat)*heat*(0.047+0.071*alloy.z);
        return lit;
    }
    if (key==6.0) {
        vec3 light = vec3(11.771,4.71,1.091);
        if (p.y>9.71) { light = vec3(3.71,4.51,5.111); }
        float housing = sat(-normal.x*sideOf(p.x)+0.93*sat(-normal.z)+0.29*normal.y);
        vec2 windowUV = st.yz;
        if (abs(normal.z)>0.53) { windowUV = st.xy; }
        float lens = 1.0-smoothstep(0.47,0.93,length(windowUV));
        return lit+light*housing*lens*(0.27+1.731*alloy.y);
    }
    if (key==7.0 || key==9.0) {
        lit += vec3(0.511,0.18,0.009)*sat(0.53-0.21*normal.y-0.47*normal.z)*alloy.x;
    }
    if (key>=20.0) {
        float stripe = bell((abs(st.y)-0.81)*19.0);
        float joint = 0.59+0.41*smoothstep(0.67,0.971,abs(st.y));
        lit *= joint;
        lit += vec3(0.231,0.131,0.071)*stripe*alloy.y;
        if (key==24.0) { lit += vec3(0.131,0.117,0.103)*alloy.y; }
        vec3 spout = vec3(sideOf(p.x)*4.171,3.451,9.91)-p;
        float spill = 1.0/(0.131+dot(spout,spout)*2.17);
        lit += vec3(0.561,0.117,0.009)*spill*sat(0.091+dot(normal,normalize(spout+vec3(0.00001))))*alloy.y;
        float scratch = smoothstep(0.661,0.887,alloy.y+0.171*alloy.z);
        lit += vec3(0.31,0.137,0.051)*scratch*sq(sat(normal.x*-sideOf(p.x)+0.11));
    }
    if (key==5.0 || key==8.0) {
        vec2 grid = fract(0.811*sheet)-vec2(0.5);
        float seam = max(abs(grid.x),abs(grid.y));
        float rivet = bell((length(abs(grid)-vec2(0.411))-0.027)*91.0);
        lit *= 1.0-0.59*smoothstep(0.461,0.491,seam);
        lit += vec3(0.09,0.073,0.059)*rivet*alloy.z;
    }
    if (i>=240 && i<360) {
        float bearing = length(st.xz);
        float edgeBand = bell(17.31*(bearing-0.79));
        if (key==22.0) {
            lit *= 0.511+0.51*bearing;
            lit += vec3(0.171,0.139,0.097)*edgeBand;
            lit += vec3(0.311,0.197,0.093)*(1.0-smoothstep(0.231,0.317,bearing))*alloy.x;
        }
        float heat = smoothstep(0.411,0.97,alloy.x+0.31*alloy.y);
        lit += vec3(0.291,0.091,0.019)*lip*heat;
        lit *= 0.57+0.731*alloy.x;
    }
    vec3 lamp = vec3(4.921*sideOf(p.x),2.671,7.291)-p;
    float glare = sat(dot(normalize(lamp+vec3(0.00001)),normal));
    lit += vec3(0.137,0.047,0.009)*glare*alloy.y/(0.091+dot(lamp,lamp));
    float spill = bell((abs(p.x)-5.47)*1.071)*bell((p.y-2.997)*0.911)*bell((p.z-9.41)*0.71);
    lit += vec3(0.231,0.079,0.017)*sq(alloy.y)*spill*sat(-normal.z+0.317);
    return lit;
}
vec3 moltenRing(vec3 p, vec3 ray, float k, float sunlit) {
    vec3 q = p-wheel(k);
    vec3 axis = axial(k);
    float h = dot(axis,q);
    vec3 radial = q-axis*h;
    float radius = length(radial);
    vec3 unit = radial/radius;
    float r = wheelR(k);
    float outside = r+0.017-radius;
    float inside = radius-r+0.311+0.081*k;
    vec3 n = sideOf(h)*axis;
    float rim = min(outside,inside);
    if (rim<gauge(k)-abs(h)) { n = sideOf(outside-inside)*unit; }
    vec2 ring = turn(vec2(q.x,dot(q,radiusAxis(k,1.57079633))),-spin(k));
    vec4 fire = ironAt(ring*0.971+vec2(h));
    vec4 grit = ironAt(ring*2.131+vec2(0.117*cos(turnTime()),0.137*sin(turnTime())));
    float bottom = (1.0-smoothstep(0.01,0.13,h+gauge(k)-0.047*fire.y));
    float alloy = sat(0.19*fire.z+0.77*fire.x+0.51*grit.y+0.39*grit.w-0.42);
    float heat = bottom*(0.171+0.829*alloy)+0.09*bell(9.0*(inside-0.09));
    vec3 c = foundry(p,ray,n,ring,0.79,sunlit);
    c += melt(alloy)*heat*(0.17+1.31*fire.y+0.29*grit.z);
    float channel = bell(47.1*(inside-0.131));
    c += melt(grit.y)*channel*bottom*sq(fire.y);
    c += vec3(1.31,0.231,0.007)*bell(71.0*(inside-0.037))*sat(0.17-h);
    return c;
}
vec3 bath(vec3 p, vec3 ray, int id, float t, float sunlit) {
    vec2 rel = p.xz-vec2(0.0,14.31);
    float r = length(rel);
    float angle = atan(rel.y,sideOf(rel.x)*max(abs(rel.x),0.00001));
    vec4 metal = ironAt(p.xz+vec2(0.093*cos(t),0.091*sin(t)));
    if (id==1125) {
        vec4 flow = ironAt(turn(rel,t)*0.61+0.19*(metal.yx-vec2(0.5)));
        float boil = sat(0.431*flow.x+0.479*flow.y+0.19*metal.z+0.437*flow.w);
        return melt(boil)*(0.57+1.17*flow.x+0.411*metal.z);
    }
    if (id==1123 || id==1124) {
        vec3 radial = normalize(vec3(rel.x,0.0,rel.y));
        vec3 n = radial;
        if (r<3.711) { n = -n; }
        if (p.y>2.109 && r<4.046) { n = vec3(0.0,1.0,0.0); }
        vec2 uv = vec2(p.x+0.311*p.z,p.y);
        vec3 c = foundry(p,ray,n,uv,0.91,sunlit);
        vec4 scale = ironAt(uv*0.971);
        vec4 runoff = ironAt(uv*vec2(1.311,0.39)+vec2(0.0,9.0*fract(time)));
        float crest = bell(19.7*(p.y-2.11));
        float seam = bell(13.31*sin(angle*13.0));
        c *= (0.71+0.471*scale.z)*(1.0-0.73*seam);
        c += vec3(0.21,0.047,0.013)*scale.x*(0.37+0.91*crest);
        float spill = smoothstep(0.59,0.913,0.911*runoff.x+0.31*runoff.y+0.19*runoff.w);
        float width = 0.231+0.19*scale.x;
        float flow = bell((p.x-0.279-0.117*sin(3.91*p.y+3.0*t))/width)*step(p.z,14.31);
        float edge = (0.11+0.57*spill)*crest+(0.051+0.619*spill)*flow;
        float crust = 0.29+1.49*sq(scale.x);
        edge += bell(63.71*(p.y-1.539))*sq(scale.y)*0.057;
        c *= crust;
        c += vec3(0.219,0.101,0.047)*sq(radial.x)*scale.z;
        vec4 patina = ironAt(uv*2.731);
        float stud = length(vec2(0.53*sin(angle*23.0),p.y-1.891));
        c += vec3(0.211,0.137,0.071)*bell((stud-0.031)*171.0)*scale.x;
        float molten = bell(0.91*(abs(p.x)-3.517))*sq(scale.y);
        c += vec3(0.831,0.231,0.037)*molten*sq(patina.z);
        float oxidation = smoothstep(0.341,0.731,0.771*scale.x+0.231*patina.z+0.131*patina.y);
        float mottled = 0.19+0.391*patina.z+1.131*oxidation;
        c *= mottled;
        c += vec3(0.071,0.053,0.047)*patina.w*oxidation;
        c += vec3(0.417,0.079,0.011)*sq(scale.y)*sq(radial.x)*sq(patina.z);
        c += vec3(0.531,0.097,0.007)*sq(spill)*sat(2.2-p.y)*sq(oxidation);
        return c+melt(runoff.y+0.19*metal.z)*edge;
    }
    float slag = metal.x;
    float groove = abs(slag-0.49);
    vec3 floorC = vec3(0.021,0.031,0.037)*(0.41+0.871*metal.y);
    vec2 grid = abs(fract(p.xz*0.45)-vec2(0.5));
    floorC *= 0.43+0.57*smoothstep(0.01,0.04,min(grid.x,grid.y));
    float wet = exp(-0.431*max(0.0,r-3.91));
    float river = exp(-57.0*groove)*sq(metal.y);
    float light = bell(0.79*(r-5.711));
    return floorC+vec3(0.411,0.071,0.017)*wet*metal.z+melt(slag)*(0.611+1.27*metal.w+river)*(river*wet+light);
}
vec3 pours(vec3 eye, vec3 ray, vec3 under, float depth, float t) {
    vec3 sum = under;
    float inv = 1.0/max(dot(ray.xz,ray.xz),0.001);
    for (int i = 0; i<21; i++) {
        vec4 source = texelFetch(feedTex,ivec2(0,i),0);
        vec2 xz = source.xz-eye.xz;
        float d = dot(xz,ray.xz)*inv;
        float y = eye.y+d*ray.y;
        if (d>depth+1.71 || y>source.y+0.631 || y< -0.71) { continue; }
        vec2 off = xz-d*ray.xz;
        float view = dot(off,off);
        if (view>2.21) { continue; }
        vec4 jet = texelFetch(feedTex,ivec2(1,i),0);
        float fall = max(0.0,source.y-y);
        vec2 aim = xz+jet.xy*sqrt(fall);
        d = dot(aim,ray.xz)*inv;
        if (d<=0.0 || d>depth+0.491) { continue; }
        y = eye.y+d*ray.y;
        if (y>source.y+0.119 || y<jet.z-0.191) { continue; }
        float k = float(i);
        float phase = 11.71*sqrt(0.051+max(0.0,source.y-y))-13.0*t+3.71*k;
        float wobble = 0.009*sin(phase)+0.005*cos(phase*2.0+3.711*k);
        if (dot(ray.xz,ray.xz)<0.00000001) { continue; }
        vec2 across = normalize(vec2(ray.z,-ray.x));
        float u = dot(across,aim-d*ray.xz)+wobble*smoothstep(0.01,0.411,fall);
        float mask = smoothstep(-0.117,0.017,depth-d)*smoothstep(-0.11,0.01,source.y-y);
        mask *= smoothstep(-0.137,0.071,y-jet.z);
        float scale = source.w*(1.0+0.171*sin(phase*3.0))*inversesqrt(1.0+0.37*fall);
        vec4 fold = ironAt(vec2(3.71*u+0.073*sin(phase),0.57*y+9.0*fract(time)+k));
        float strand = abs(u)/scale+0.917*(fold.x-0.51);
        float core = 1.0-smoothstep(0.531,1.391,strand);
        float halo = 0.079*bell(0.41*strand)+0.031*bell(9.1*u);
        float ripple = sat(0.411*fold.x+0.771*fold.y+0.39*fold.w);
        float feed = 0.531+0.27*fold.x;
        if (i<15) { feed *= 0.51+0.49*sq(sat(0.5+0.5*sin(4.0*t+k*3.71))); }
        if (i>=17) {
            float spill = smoothstep(0.371,0.739,fold.y+0.231*fold.x+0.17*cos(k+3.0*t));
            feed *= 0.11+0.731*spill;
        }
        if (i==1) {
            float sideA = 0.171+0.079*fold.x+0.037*cos(2.71*y-7.0*t);
            float sideB = 0.217+0.061*fold.y+0.017*cos(4.71*y-11.0*t);
            float breakUp = smoothstep(0.39,0.83,fold.x+0.33*fold.y);
            float splash = bell(39.71*(u-sideA))+bell(27.11*(u+sideB));
            core += smoothstep(0.0,1.17,fall)*splash*breakUp;
            feed = 0.97+0.311*breakUp;
        }
        if (i==2 || i==3 || i==11 || i==14 || i==6 || i==9) { feed += 0.419; }
        if (i==0 || i==5 || i==10) { feed *= 0.031*sq(fold.w); }
        sum += melt(ripple*0.91)*(core+halo)*mask*feed*(0.47+1.13*fold.z);
    }
    return sum;
}
float hallVisibility(vec3 eye) {
    vec3 axis = viewMatrix[2].xyz-vec3(0.0,0.0,1.0);
    float angle = length(axis)+0.41*length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.005,0.447,angle+0.177*length(eye-shotEye())+0.67*abs(rigFov()-1.0));
}

float vaultRoofY(float ax) {
    if (ax <= 5.4) {
        return 21.70 + (5.4 - ax) * 0.38888889;
    }
    return 16.40 + (12.0 - ax) * 0.45454545;
}

vec4 vaultBox(vec3 eye, vec3 ray, vec3 bmin, vec3 bmax, float bestT) {
    vec3 inv = inverseRay(ray);
    vec3 t0 = (bmin - eye) * inv;
    vec3 t1 = (bmax - eye) * inv;
    vec3 lo = min(t0, t1);
    vec3 hi = max(t0, t1);
    float tNear = max(lo.x, max(lo.y, lo.z));
    float tFar = min(hi.x, min(hi.y, hi.z));
    if (tNear >= tFar || tNear <= 0.001 || tNear >= bestT) {
        return vec4(-1.0, 0.0, 0.0, 0.0);
    }
    vec3 n = vec3(-sideOf(ray.x), 0.0, 0.0);
    if (lo.y >= lo.x && lo.y >= lo.z) {
        n = vec3(0.0, -sideOf(ray.y), 0.0);
    } else if (lo.z > lo.x && lo.z > lo.y) {
        n = vec3(0.0, 0.0, -sideOf(ray.z));
    }
    return vec4(tNear, n);
}

vec4 vaultSlope(vec3 eye, vec3 ray, float xMin, float xMax, float zMin, float zMax, float sX, float c0, float c1, float bestT) {
    float invX = reciprocal(ray.x);
    float invZ = reciprocal(ray.z);
    float ds = sX * ray.x + ray.y;
    float invS = reciprocal(ds);
    float so = sX * eye.x + eye.y;

    float tx0 = (xMin - eye.x) * invX;
    float tx1 = (xMax - eye.x) * invX;
    float loX = min(tx0, tx1);
    float hiX = max(tx0, tx1);

    float tz0 = (zMin - eye.z) * invZ;
    float tz1 = (zMax - eye.z) * invZ;
    float loZ = min(tz0, tz1);
    float hiZ = max(tz0, tz1);

    float ts0 = (c0 - so) * invS;
    float ts1 = (c1 - so) * invS;
    float loS = min(ts0, ts1);
    float hiS = max(ts0, ts1);

    float tNear = max(loS, max(loX, loZ));
    float tFar = min(hiS, min(hiX, hiZ));
    if (tNear >= tFar || tNear <= 0.001 || tNear >= bestT) {
        return vec4(-1.0, 0.0, 0.0, 0.0);
    }
    vec3 n = normalize(vec3(sX, 1.0, 0.0)) * (-sideOf(ds));
    if (loX > loS && loX >= loZ) {
        n = vec3(-sideOf(ray.x), 0.0, 0.0);
    } else if (loZ > loS && loZ > loX) {
        n = vec3(0.0, 0.0, -sideOf(ray.z));
    }
    return vec4(tNear, n);
}

vec3 vaultSkyColor(vec3 eye, vec3 ray, float t) {
    float elev = ray.y;
    vec3 sunDir = normalize(sun());
    float sunAlign = sat(dot(ray, sunDir));

    // Seam-free isotropic dome sky: smoky steel-mill overcast with cool daylight cloud breaks.
    vec2 dome = ray.xz / (max(elev, 0.0) + 0.42);
    vec2 domeRot = vec2(0.8 * dome.x - 0.6 * dome.y, 0.6 * dome.x + 0.8 * dome.y);
    float c1 = noise2(dome * 1.12 + vec2(0.14 * cos(t), 0.11 * sin(t)));
    float c2 = noise2(domeRot * 2.48 + vec2(-0.10 * sin(t), 0.12 * cos(t)));
    float c3 = ironAt(domeRot * 0.78 + vec2(0.08 * sin(t), -0.07 * cos(t))).x;
    float c4 = noise2(dome * 4.95 - vec2(0.09 * cos(t), 0.08 * sin(t)));
    float clouds = sat(0.42 * c1 + 0.28 * c2 + 0.18 * c3 + 0.12 * c4);
    float breakSoft = smoothstep(0.26, 0.74, clouds);
    float breakRim = smoothstep(0.50, 0.84, clouds);

    vec3 skyHoriz = vec3(0.115, 0.145, 0.185);
    vec3 skyZen = vec3(0.048, 0.078, 0.125);
    vec3 col = mix(skyHoriz, skyZen, smoothstep(0.02, 0.78, elev));

    vec3 smokeDark = vec3(0.032, 0.042, 0.056);
    vec3 cloudMid = vec3(0.24, 0.31, 0.40);
    vec3 cloudBright = vec3(0.56, 0.65, 0.76);
    vec3 cloudCol = mix(smokeDark, cloudMid, breakSoft);
    cloudCol = mix(cloudCol, cloudBright, breakRim * (0.42 + 0.58 * sunAlign));
    col = mix(col, cloudCol, (0.42 + 0.54 * breakSoft) * smoothstep(-0.08, 0.28, elev));

    // Overcast daylight sun-break aligned with the foundry skylight shaft direction.
    float sunGlow = sq(sunAlign);
    col += vec3(0.42, 0.43, 0.44) * sunGlow * (0.28 + 0.72 * breakRim) * smoothstep(-0.02, 0.42, elev);
    col += vec3(0.32, 0.33, 0.34) * sq(sunGlow) * smoothstep(0.18, 0.72, elev);

    // Distant 360-degree industrial skyline & rising smelter haze on seam-free S^1 dirXZ.
    float horizLen = sqrt(max(0.0001, dot(ray.xz, ray.xz)));
    vec2 dirXZ = ray.xz / horizLen;
    float band = exp(-sq((elev - 0.03) * 4.8));
    float smogPlume = noise2(dirXZ * 3.8 + vec2(0.18 * cos(t), 0.18 * sin(t)));
    col += vec3(0.26, 0.072, 0.014) * (0.42 + 0.58 * sq(smogPlume)) * band;

    float roofMask = smoothstep(-0.18, -0.02, elev) * (1.0 - smoothstep(0.16, 0.34, elev));
    if (roofMask > 0.001) {
        float millA = noise2(dirXZ * 4.6 + vec2(2.3, -1.7) + eye.xz * 0.004);
        float millB = noise2(dirXZ * 14.0 + vec2(-5.1, 3.9));
        float ridge = 0.042 + 0.068 * smoothstep(0.28, 0.82, millA) + 0.024 * smoothstep(0.58, 0.86, millB);
        float sil = 1.0 - smoothstep(-0.004, 0.004, elev - ridge);
        vec3 millCol = vec3(0.030, 0.036, 0.044) + vec3(0.095, 0.030, 0.008) * sq(smogPlume);
        col = mix(col, millCol, sil * roofMask * 0.88);
    }

    // Nadir-safe dark foundry slag yard below the horizon.
    float groundMask = 1.0 - smoothstep(-0.12, 0.02, elev);
    if (groundMask > 0.001) {
        float dist = clamp(max(eye.y + 2.0, 2.5) / max(0.06, -elev + 0.04), 4.0, 96.0);
        vec2 gPos = eye.xz + ray.xz * dist;
        vec4 gTex = ironAt(gPos * 0.22);
        vec3 yard = vec3(0.024, 0.030, 0.036) * (0.55 + 0.75 * gTex.y);
        yard += vec3(0.085, 0.026, 0.007) * smoothstep(0.45, 0.88, gTex.x) * exp(-dist * 0.025);
        col = mix(col, yard, groundMask);
    }
    return col;
}

vec3 horizon(vec3 eye, vec3 ray, float t) {
    float smog = fbm(4.8 * ray.xy + vec2(0.32 * cos(t), 0.32 * sin(t)));
    float highSteam = fbm(ray.xy * vec2(8.5, 3.6) + vec2(0.0, -0.45 * sin(t)));
    // Dark smoky steel-foundry vault with warm molten furnace underglow & cool grey steam columns.
    vec3 vault = vec3(0.022, 0.026, 0.032) + vec3(0.11, 0.125, 0.145) * smoothstep(0.32, 0.78, highSteam) * smoothstep(-0.1, 0.55, ray.y);
    float coreLift = exp(-sq(ray.x * 2.2)) * exp(-2.2 * abs(ray.y - 0.08));
    vault += vec3(0.279, 0.073, 0.009) * (0.45 + 0.55 * sq(smog)) * coreLift;
    if (hallVisibility(eye)<1.0) {
        return mix(vault,vaultSkyColor(eye,ray,t),hallVisibility(eye));
    }
    float show = hallVisibility(eye);
    if (show <= 0.0001) {
        return mix(vault,vaultSkyColor(eye,ray,t),hallVisibility(eye));
    }
    return mix(vault, vaultSkyColor(eye, ray, t), show);
}

vec3 vaultSteel(vec3 p, vec3 ray, vec3 n, int mat, float t) {
    vec2 sheet = vec2(p.x + p.z, p.y);
    if (abs(n.y) > 0.55) {
        sheet = p.xz;
    }
    vec4 m = ironAt(sheet * 0.891);
    vec4 f = ironAt(sheet * 2.371);
    float rust = smoothstep(0.317, 0.71, 0.5 * m.x + 0.37 * f.x + 0.31 * m.y);
    float rough = (mat == 3) ? 0.78 : 0.92;
    vec3 base = mix(vec3(0.038, 0.048, 0.056), vec3(0.096, 0.064, 0.046), rust * rough);
    base *= (0.44 + 0.74 * m.y + 0.38 * f.z) * (1.0 - 0.32 * rough * f.w);

    if (mat == 1) {
        // Corrugated steel roof deck, eave frieze & gable panels with standing-seam ribs.
        float ribCoord = (abs(n.z) > 0.7) ? p.x * 11.5 : p.z * 9.5;
        float seam = 0.5 + 0.5 * sin(ribCoord);
        float ribShade = 0.72 + 0.42 * smoothstep(0.18, 0.85, seam);
        base *= ribShade;
        float ridgeLine = smoothstep(0.92, 0.995, seam);
        base += vec3(0.014, 0.016, 0.019) * ridgeLine;
    } else if (mat == 2) {
        // Riveted heavy structural steel trusses, girders & columns.
        vec2 plate = abs(fract(sheet * 0.62) - vec2(0.5));
        float plateEdge = smoothstep(0.455, 0.492, max(plate.x, plate.y));
        base *= 1.0 - 0.44 * plateEdge;
        float rivet = bell((length(plate - vec2(0.415)) - 0.025) * 68.0);
        base += vec3(0.038, 0.032, 0.026) * rivet * m.z;
    } else if (mat == 3) {
        // Overhead traveling bridge crane: weathered iron-oxide industrial crane steel.
        base = mix(base, vec3(0.128, 0.068, 0.032) * (0.58 + 0.62 * m.y), 0.44);
        vec2 plate = abs(fract(sheet * 0.75) - vec2(0.5));
        float seam = smoothstep(0.45, 0.49, max(plate.x, plate.y));
        base *= 1.0 - 0.46 * seam;
        float flange = smoothstep(0.42, 0.485, abs(fract(p.y * 1.08) - 0.5));
        base += vec3(0.048, 0.036, 0.022) * flange;
    }

    vec3 g = normalize(n + 0.14 * rough * (m.xyz - vec3(0.5)));
    vec3 r = reflect(ray, g);
    float fres = sq(sq(sat(1.0 + dot(ray, g))));

    // Warm molten bath & suspended gear-wheel furnace underglow.
    vec3 toBath = vec3(0.0, 2.2, 14.31) - p;
    float attenBath = 1.0 / (1.0 + 0.0075 * dot(toBath, toBath));
    vec3 dirBath = normalize(toBath);
    float litBath = sat(dot(g, dirBath) * 0.68 + 0.32);
    float specBath = sq(sq(sq(sat(dot(r, dirBath)))));

    vec3 toRings = vec3(0.0, 7.6, 14.31) - p;
    float attenRings = 1.0 / (1.0 + 0.0105 * dot(toRings, toRings));
    vec3 dirRings = normalize(toRings);
    float litRings = sat(dot(g, dirRings) * 0.64 + 0.36);
    float specRings = sq(sq(sq(sat(dot(r, dirRings)))));

    // Cool overcast daylight from the central skylight monitor & exterior roof top.
    float skyProx = exp(-sq(p.x * 0.145)) * smoothstep(14.3, 20.6, p.y);
    float topFace = sat(g.y * 0.56 + 0.44);
    float sideCool = sat(0.32 + 0.45 * skyProx + 0.65 * topFace);
    float sunRim = sq(sq(sq(sat(dot(r, normalize(sun()))))));

    // Local cool fill near the even-bay high-bay ceiling flood lamps.
    float bayWave = 0.5 + 0.5 * cos((p.z - 5.71) * 0.948835);
    float lampNear = exp(-sq((abs(p.x) - 5.15) * 0.65)) * exp(-sq((p.y - 18.95) * 0.55)) * sq(bayWave);

    vec3 warmLight = vec3(3.10, 0.94, 0.16) * litBath * attenBath + vec3(1.75, 0.56, 0.10) * litRings * attenRings;
    vec3 coolLight = vec3(0.42, 0.54, 0.68) * sideCool * (0.64 + 0.82 * skyProx) + vec3(0.58, 0.70, 0.86) * lampNear;

    vec3 col = base * (coolLight + warmLight);
    col += vec3(1.18, 0.46, 0.11) * (specBath * attenBath + 0.65 * specRings * attenRings) * (0.45 + 0.55 * f.z);
    col += vec3(0.24, 0.30, 0.38) * fres * (0.35 + 0.75 * topFace + 0.45 * skyProx) * (0.35 + 0.65 * m.y);
    col += vec3(0.64, 0.70, 0.78) * sunRim * (0.25 + 0.75 * topFace) * (0.35 + 0.65 * skyProx);

    if (mat == 4) {
        // Cool industrial high-bay ceiling flood fixture.
        float face = sat(-n.y * 0.75 + 0.55 * (-n.x * sideOf(p.x)) + 0.22);
        col += vec3(3.15, 3.85, 4.45) * face * (0.55 + 0.45 * m.y);
    } else if (mat == 5) {
        // Overhead crane amber warning beacon (exact 2-cycle periodic pulse).
        float pulse = 0.78 + 0.22 * sin(2.0 * t);
        col += vec3(5.2, 1.82, 0.30) * pulse * (0.72 + 0.28 * m.y);
    }
    return col;
}

vec3 vaultGlass(vec3 p, vec3 ray, vec3 n, int kind, float t, vec3 behind) {
    vec2 gUV = (kind == 1) ? p.xz : ((kind == 2) ? p.zy : p.xy);
    vec4 grime = ironAt(gUV * 0.48 + vec2(1.7, -2.3));
    vec4 fine = ironAt(gUV * 1.95);
    float soot = smoothstep(0.28, 0.84, 0.55 * grime.x + 0.45 * fine.y);

    // Subtle frosted industrial glass specular + furnace bounce on inner face.
    vec3 toBath = vec3(0.0, 2.2, 14.31) - p;
    float atten = 1.0 / (1.0 + 0.008 * dot(toBath, toBath));
    vec3 dirBath = normalize(toBath);
    vec3 refl = reflect(ray, n);
    float fres = sq(sq(sat(1.0 + dot(ray, n))));
    float inner = step(0.0, -n.y * 0.6 + dot(n, dirBath));
    float specWarm = sq(sq(sat(dot(refl, dirBath)))) * atten;
    float specCool = sq(sq(sat(dot(refl, normalize(sun())))));

    vec3 glaze = vec3(0.11, 0.145, 0.185) * (0.55 + 0.65 * soot);
    glaze += vec3(0.82, 0.28, 0.055) * atten * (0.34 + 0.66 * soot) * (0.45 + 0.55 * inner);
    glaze += vec3(1.05, 0.42, 0.09) * specWarm;
    glaze += vec3(0.46, 0.55, 0.66) * (fres * 0.55 + specCool * 0.48);

    float alpha = 0.14 + 0.14 * soot + 0.16 * fres;
    if (kind == 1) {
        // Ribbed overhead skylight glazing: translucent from below and above.
        float rib = 0.5 + 0.5 * sin(p.z * 16.5);
        glaze *= 0.86 + 0.26 * rib;
        alpha = clamp(alpha + 0.04 * rib, 0.12, 0.36);
    } else if (kind == 2) {
        // Clerestory sidewall louvered vent glazing + intermediate steel sash mullion.
        float louver = smoothstep(0.32, 0.72, sin(p.y * 26.0));
        float midPost = 1.0 - smoothstep(-0.996, -0.980, cos((p.z - 5.71) * 1.89767));
        float barMask = sat(midPost + 0.62 * louver);
        vec3 barCol = vaultSteel(p, ray, n, 2, t);
        vec3 paneCol = mix(behind, glaze, clamp(alpha + 0.06, 0.16, 0.38));
        return mix(paneCol, barCol, barMask * 0.86);
    } else {
        // High gable clerestory glazing.
        float rib = 0.5 + 0.5 * sin(p.x * 15.0);
        glaze *= 0.88 + 0.24 * rib;
        alpha = clamp(alpha + 0.08, 0.18, 0.42);
    }
    return mix(behind, glaze, alpha);
}

vec3 vaultSmoke(vec3 eye, vec3 ray, float t0, float t1, float t, vec3 col) {
    float span = t1 - t0;
    if (span <= 0.05) {
        return col;
    }
    float dt = span / 6.0;
    float tr = 1.0;
    vec3 air = vec3(0.0);
    float veilScale = 0.42 + 0.58 * veil;

    for (int i = 0; i < 6; i++) {
        float dist = t0 + (float(i) + 0.5) * dt;
        vec3 p = eye + ray * dist;
        float roofTop = vaultRoofY(abs(p.x));
        if (p.y < 14.6 || p.y > roofTop || abs(p.x) > 12.0 || p.z < -16.0 || p.z > 34.0) {
            continue;
        }
        vec2 swirl = vec2(0.45 * cos(t), 0.45 * sin(t));
        vec2 uvA = p.xz * 0.135 + vec2(0.065 * p.y, -0.055 * p.y) + swirl;
        vec2 uvB = vec2(p.x * 0.23 - p.z * 0.16, p.y * 0.24 + p.z * 0.14) - swirl * 0.72;
        float n1 = noise2(uvA);
        float n2 = ironAt(uvB).x;
        float wisp = smoothstep(0.32, 0.82, 0.62 * n1 + 0.38 * n2);

        vec2 rel = p.xz - vec2(0.0, 14.31);
        float r2 = dot(rel, rel);
        float corePlume = exp(-r2 * 0.011) * smoothstep(14.5, 16.4, p.y);
        float highDrift = smoothstep(16.6, 22.8, p.y) * exp(-sq(p.x * 0.12));

        float sigma = (0.0045 + 0.022 * wisp * (0.45 + 0.95 * corePlume + 0.45 * highDrift)) * veilScale;
        float a = 1.0 - exp(-dt * sigma);

        vec3 warmSmoke = vec3(0.92, 0.27, 0.042) * (0.35 + 0.85 * corePlume) * (0.55 + 0.45 * n2);
        vec3 coolSmoke = vec3(0.19, 0.24, 0.30) * (0.42 + 0.78 * highDrift) * (0.50 + 0.50 * n1);
        vec3 fog = mix(coolSmoke, warmSmoke, sat(0.18 + 0.74 * corePlume));

        air += tr * a * fog;
        tr *= 1.0 - a;
    }
    return col * tr + air;
}

vec4 upperVault(vec3 eye, vec3 ray, vec4 prior) {
    if (!rigChanged()) {
        return prior;
    }

    // Fast outer vault AABB rejection for rays that never enter y >= 14.6.
    vec3 vInv = inverseRay(ray);
    vec3 vt0 = (vec3(-12.26, 14.60, -16.26) - eye) * vInv;
    vec3 vt1 = (vec3(12.26, 24.04, 34.26) - eye) * vInv;
    vec3 vLo = min(vt0, vt1);
    vec3 vHi = max(vt0, vt1);
    float vEnter = max(vLo.x, max(vLo.y, vLo.z));
    float vExit = min(vHi.x, min(vHi.y, vHi.z));
    if (vEnter >= vExit || vExit <= 0.001 || vEnter >= prior.w) {
        return prior;
    }

    float t = turnTime();
    float bestT = prior.w;
    vec3 bestPos = vec3(0.0);
    vec3 bestNorm = vec3(0.0, -1.0, 0.0);
    int bestMat = 0;

    // Up to two depth-sorted translucent glazing hits (skylight, clerestory, gable window).
    float g1T = -1.0;
    vec3 g1Pos = vec3(0.0);
    vec3 g1Norm = vec3(0.0, -1.0, 0.0);
    int g1Kind = 0;

    float g2T = -1.0;
    vec3 g2Pos = vec3(0.0);
    vec3 g2Norm = vec3(0.0, -1.0, 0.0);
    int g2Kind = 0;

    // 1. Sloped outer corrugated steel roof decks (y = 16.40 at |x| = 12.0 up to 19.40 at |x| = 5.4).
    float sideC0 = 21.8545454;
    float sideC1 = 22.0345454;
    vec4 h = vaultSlope(eye, ray, 5.40, 12.22, -16.22, 34.22, 0.45454545, sideC0, sideC1, bestT);
    if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 1; }
    h = vaultSlope(eye, ray, -12.22, -5.40, -16.22, 34.22, -0.45454545, sideC0, sideC1, bestT);
    if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 1; }

    // 2. Upper eave frieze walls & longitudinal structural girders (crane runways, clerestory sills, purlins, ridge).
    for (int s = 0; s < 2; s++) {
        float sx = (s == 0) ? -1.0 : 1.0;
        // Upper eave wall band sealing seamlessly onto outer walls at x = +/-12.0, y = 14.60..16.48.
        float wx0 = (sx < 0.0) ? -12.08 : 11.74;
        float wx1 = (sx < 0.0) ? -11.74 : 12.08;
        h = vaultBox(eye, ray, vec3(wx0, 14.60, -16.08), vec3(wx1, 16.48, 34.08), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 1; }

        // Crane runway box girder supporting the overhead traveling bridge cranes.
        float rx0 = (sx < 0.0) ? -11.26 : 10.42;
        float rx1 = (sx < 0.0) ? -10.42 : 11.26;
        h = vaultBox(eye, ray, vec3(rx0, 14.66, -15.96), vec3(rx1, 15.46, 33.96), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // Clerestory sill curb, middle transom & top eave header along x = +/-5.40.
        float cx0 = (sx < 0.0) ? -5.60 : 5.20;
        float cx1 = (sx < 0.0) ? -5.20 : 5.60;
        h = vaultBox(eye, ray, vec3(cx0, 19.20, -16.02), vec3(cx1, 19.62, 34.02), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3(cx0, 21.40, -16.02), vec3(cx1, 21.78, 34.02), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        float tx0 = (sx < 0.0) ? -5.52 : 5.28;
        float tx1 = (sx < 0.0) ? -5.28 : 5.52;
        h = vaultBox(eye, ray, vec3(tx0, 20.52, -15.96), vec3(tx1, 20.66, 33.96), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // Mid-slope side roof longitudinal purlins.
        float p1x0 = (sx < 0.0) ? -7.78 : 7.42;
        float p1x1 = (sx < 0.0) ? -7.42 : 7.78;
        h = vaultBox(eye, ray, vec3(p1x0, 18.02, -15.96), vec3(p1x1, 18.38, 33.96), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        float p2x0 = (sx < 0.0) ? -9.88 : 9.52;
        float p2x1 = (sx < 0.0) ? -9.52 : 9.88;
        h = vaultBox(eye, ray, vec3(p2x0, 17.06, -15.96), vec3(p2x1, 17.42, 33.96), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // Monitor skylight longitudinal purlin bars (framed both beneath and above glass).
        float sp1x0 = (sx < 0.0) ? -1.94 : 1.78;
        float sp1x1 = (sx < 0.0) ? -1.78 : 1.94;
        h = vaultBox(eye, ray, vec3(sp1x0, 22.84, -15.96), vec3(sp1x1, 23.22, 33.96), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        float sp2x0 = (sx < 0.0) ? -3.56 : 3.40;
        float sp2x1 = (sx < 0.0) ? -3.40 : 3.56;
        h = vaultBox(eye, ray, vec3(sp2x0, 22.22, -15.96), vec3(sp2x1, 22.60, 33.96), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
    }

    // Central monitor ridge spine girder.
    h = vaultBox(eye, ray, vec3(-0.42, 23.26, -16.16), vec3(0.42, 23.98, 34.16), bestT);
    if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

    // 3. Two heavy overhead traveling bridge cranes centered cleanly in bay midpoints (fore z = 0.74, aft z = 23.92).
    for (int c = 0; c < 2; c++) {
        float cz = (c == 0) ? 0.74 : 23.92;
        float tx = (c == 0) ? -1.65 : 2.15;

        // Twin box bridge girders spanning x = [-10.85, +10.85], clearing side roof and trusses cleanly.
        h = vaultBox(eye, ray, vec3(-10.85, 15.46, cz - 0.74), vec3(10.85, 16.36, cz - 0.30), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 3; }
        h = vaultBox(eye, ray, vec3(-10.85, 15.46, cz + 0.30), vec3(10.85, 16.36, cz + 0.74), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 3; }

        // Crane end-truck wheel carriages riding on runway girders.
        h = vaultBox(eye, ray, vec3(-11.26, 15.46, cz - 1.06), vec3(-10.40, 16.20, cz + 1.06), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 3; }
        h = vaultBox(eye, ray, vec3(10.40, 15.46, cz - 1.06), vec3(11.26, 16.20, cz + 1.06), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 3; }

        // Central hoist trolley housing, drum & underside sheave head (all y >= 14.72).
        h = vaultBox(eye, ray, vec3(tx - 0.96, 16.36, cz - 0.78), vec3(tx + 0.96, 17.24, cz + 0.78), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 3; }
        h = vaultBox(eye, ray, vec3(tx - 0.34, 14.72, cz - 0.24), vec3(tx + 0.34, 15.46, cz + 0.24), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3(tx - 0.14, 15.20, cz - 0.44), vec3(tx + 0.14, 15.46, cz - 0.28), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 5; }
    }

    // 4. Transverse riveted roof truss bays (k = -6..+8, z_k = 5.71 + k * 3.311, aligned to hall piers).
    float zEnter = eye.z + ray.z * max(0.0, vEnter);
    float zExit = eye.z + ray.z * min(bestT, vExit);
    int kDir = (ray.z >= 0.0) ? 1 : -1;
    int kStart = int(floor((zEnter - 5.71) / 3.311 + 0.5));
    int kEnd = int(floor((zExit - 5.71) / 3.311 + 0.5));
    if (kDir > 0) {
        kStart = max(-6, kStart - 1);
        kEnd = min(8, kEnd + 1);
    } else {
        kStart = min(8, kStart + 1);
        kEnd = max(-6, kEnd - 1);
    }

    float monC0 = 23.80;
    for (int stepIdx = 0; stepIdx < 16; stepIdx++) {
        int k = kStart + stepIdx * kDir;
        if ((kDir > 0 && k > kEnd) || (kDir < 0 && k < kEnd)) {
            break;
        }
        float zk = 5.71 + float(k) * 3.311;
        // Quick slab rejection against the bay z-band [zk - 0.22, zk + 0.22].
        float bz0 = (zk - 0.22 - eye.z) * vInv.z;
        float bz1 = (zk + 0.22 - eye.z) * vInv.z;
        float bNear = min(bz0, bz1);
        float bFar = max(bz0, bz1);
        if (bFar <= 0.001 || bNear >= bestT) {
            continue;
        }

        // Wall-pilaster brackets carrying crane runway girders and side roof trusses.
        h = vaultBox(eye, ray, vec3(-11.76, 14.60, zk - 0.18), vec3(-11.24, 16.46, zk + 0.18), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3(11.24, 14.60, zk - 0.18), vec3(11.76, 16.46, zk + 0.18), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // High-clearance side-aisle truss tie-chords & monitor tie-chord (clear above bridge cranes).
        h = vaultBox(eye, ray, vec3(-11.74, 16.52, zk - 0.16), vec3(-5.40, 16.86, zk + 0.16), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3(5.40, 16.52, zk - 0.16), vec3(11.74, 16.86, zk + 0.16), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3(-5.40, 19.16, zk - 0.15), vec3(5.40, 19.56, zk + 0.15), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // Monitor curb columns & truss king/queen posts.
        h = vaultBox(eye, ray, vec3(-5.58, 16.52, zk - 0.16), vec3(-5.22, 21.74, zk + 0.16), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3(5.22, 16.52, zk - 0.16), vec3(5.58, 21.74, zk + 0.16), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3(-0.14, 19.56, zk - 0.13), vec3(0.14, 23.36, zk + 0.13), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3(-2.86, 19.56, zk - 0.12), vec3(-2.60, 22.68, zk + 0.12), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3(2.60, 19.56, zk - 0.12), vec3(2.86, 22.68, zk + 0.12), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3(-8.74, 16.86, zk - 0.12), vec3(-8.44, 17.90, zk + 0.12), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultBox(eye, ray, vec3(8.44, 16.86, zk - 0.12), vec3(8.74, 17.90, zk + 0.12), bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // Sloped truss rafters beneath outer side roof & framing the monitor skylight roof.
        h = vaultSlope(eye, ray, 5.40, 11.90, zk - 0.15, zk + 0.15, 0.45454545, sideC0 - 0.34, sideC0, bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultSlope(eye, ray, -11.90, -5.40, zk - 0.15, zk + 0.15, -0.45454545, sideC0 - 0.34, sideC0, bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultSlope(eye, ray, 0.36, 5.40, zk - 0.15, zk + 0.15, 0.38888889, monC0 - 0.30, monC0 + 0.16, bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }
        h = vaultSlope(eye, ray, -5.40, -0.36, zk - 0.15, zk + 0.15, -0.38888889, monC0 - 0.30, monC0 + 0.16, bestT);
        if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 2; }

        // Even-bay high-bay industrial ceiling flood lamps tucked inside the monitor curb.
        if (((k + 6) % 2) == 0) {
            h = vaultBox(eye, ray, vec3(-5.24, 18.80, zk - 0.18), vec3(-4.96, 19.14, zk + 0.18), bestT);
            if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 4; }
            h = vaultBox(eye, ray, vec3(4.96, 18.80, zk - 0.18), vec3(5.24, 19.14, zk + 0.18), bestT);
            if (h.x > 0.0) { bestT = h.x; bestNorm = h.yzw; bestPos = eye + ray * h.x; bestMat = 4; }
        }
    }

    // 5. Gable end walls at z = -16.0 and z = +34.0 (y >= 14.60 up to roofline, with clerestory gable windows).
    for (int e = 0; e < 2; e++) {
        float gz0 = (e == 0) ? -16.24 : 33.96;
        float gz1 = (e == 0) ? -15.96 : 34.24;
        h = vaultBox(eye, ray, vec3(-12.06, 14.60, gz0), vec3(12.06, 24.00, gz1), bestT);
        if (h.x > 0.0) {
            vec3 gp = eye + ray * h.x;
            float ax = abs(gp.x);
            if (gp.y <= vaultRoofY(ax) + 0.16) {
                bool inUpperWin = (ax > 0.52 && ax < 4.78 && gp.y > 19.66 && gp.y < 21.34);
                bool onMullion = (abs(ax - 1.94) <= 0.075 || abs(ax - 3.36) <= 0.075 || abs(gp.y - 20.50) <= 0.065);
                if (inUpperWin && !onMullion) {
                    if (g1T < 0.0) { g1T = h.x; g1Pos = gp; g1Norm = h.yzw; g1Kind = 3; }
                    else if (g2T < 0.0) { g2T = h.x; g2Pos = gp; g2Norm = h.yzw; g2Kind = 3; }
                } else {
                    bool isFrame = (ax < 0.34 || abs(ax - 5.40) < 0.24 || abs(ax - 8.60) < 0.18 || ax > 11.65 || gp.y < 14.92 || abs(gp.y - 16.58) < 0.20 || abs(gp.y - 19.36) < 0.20 || inUpperWin);
                    bestT = h.x; bestNorm = h.yzw; bestPos = gp; bestMat = isFrame ? 2 : 1;
                }
            }
        }
    }

    // 6. Monitor pitched skylight roof (solid eave fascia & end bays; translucent ribbed skylight glazing over hall).
    for (int s = 0; s < 2; s++) {
        float sX = (s == 0) ? -0.38888889 : 0.38888889;
        float x0 = (s == 0) ? -5.58 : 0.0;
        float x1 = (s == 0) ? 0.0 : 5.58;
        h = vaultSlope(eye, ray, x0, x1, -16.20, 34.20, sX, monC0, monC0 + 0.14, bestT);
        if (h.x > 0.0) {
            vec3 sp = eye + ray * h.x;
            float ax = abs(sp.x);
            bool solidRoof = (ax <= 0.44 || ax >= 4.92 || sp.z <= -13.60 || sp.z >= 31.60);
            if (solidRoof) {
                bestT = h.x; bestNorm = h.yzw; bestPos = sp; bestMat = 1;
            } else {
                if (g1T < 0.0) { g1T = h.x; g1Pos = sp; g1Norm = h.yzw; g1Kind = 1; }
                else if (g2T < 0.0) { g2T = h.x; g2Pos = sp; g2Norm = h.yzw; g2Kind = 1; }
            }
        }
    }

    // 7. Clerestory monitor sidewall louvered glazing (x = +/-5.40, y in [19.62, 21.40]).
    for (int s = 0; s < 2; s++) {
        float lx0 = (s == 0) ? -5.42 : 5.38;
        float lx1 = (s == 0) ? -5.38 : 5.42;
        h = vaultBox(eye, ray, vec3(lx0, 19.62, -15.96), vec3(lx1, 21.40, 33.96), bestT);
        if (h.x > 0.0) {
            vec3 lp = eye + ray * h.x;
            if (lp.z <= -13.80 || lp.z >= 31.80) {
                bestT = h.x; bestNorm = h.yzw; bestPos = lp; bestMat = 1;
            } else {
                if (g1T < 0.0) { g1T = h.x; g1Pos = lp; g1Norm = h.yzw; g1Kind = 2; }
                else if (g2T < 0.0) { g2T = h.x; g2Pos = lp; g2Norm = h.yzw; g2Kind = 2; }
            }
        }
    }

    vec3 col = prior.rgb;
    if (bestMat > 0) {
        col = vaultSteel(bestPos, ray, bestNorm, bestMat, t);
    }

    // Depth-sorted translucent skylight / clerestory / gable glazing compositing (farther pane first).
    bool has1 = (g1T > 0.0 && g1T < bestT);
    bool has2 = (g2T > 0.0 && g2T < bestT);
    if (has1 && has2) {
        if (g1T >= g2T) {
            col = vaultGlass(g1Pos, ray, g1Norm, g1Kind, t, col);
            col = vaultGlass(g2Pos, ray, g2Norm, g2Kind, t, col);
        } else {
            col = vaultGlass(g2Pos, ray, g2Norm, g2Kind, t, col);
            col = vaultGlass(g1Pos, ray, g1Norm, g1Kind, t, col);
        }
    } else if (has1) {
        col = vaultGlass(g1Pos, ray, g1Norm, g1Kind, t, col);
    } else if (has2) {
        col = vaultGlass(g2Pos, ray, g2Norm, g2Kind, t, col);
    }

    // Volumetric furnace smoke & skylight mist drifting beneath the upper vault trusses.
    float s0 = max(0.0, vEnter);
    float s1 = min(bestT, vExit);
    col = vaultSmoke(eye, ray, s0, s1, t, col);

    return vec4(col, bestT);
}

// Long troughs connect the casting stations to the bath. Return a signed
// distance to their union with the transverse drains under the feeders.
float troughDistance(vec2 q) {
    float x = abs(q.x);
    float along = max(abs(x-3.7)-0.323,abs(q.y+1.13)-10.96);
    float across = max(abs(abs(q.y+8.5)-3.0)-0.261,x-8.68);
    float outer = max(abs(x-7.31)-0.219,abs(q.y+8.5)-3.19);
    return min(min(along,across),outer);
}

vec2 crossBars(vec2 q) {
    return vec2(q.x+q.y,q.x-q.y)*0.70710678;
}

vec3 castingFloor(vec3 p, vec3 ray, vec3 original) {
    if (!rigChanged()) { return original; }
    vec3 eye = camera();
    vec2 q = p.xz;
    float radius = length(q-vec2(0.0,14.31));
    float detail = hallVisibility(eye)*smoothstep(6.71,8.67,radius);
    if (detail<=0.0) { return original; }

    float footprint = length(p-eye)*rigFov()/min(resolution.y,resolution.x*1.191);
    float aa = clamp(footprint*0.57/sqrt(max(-ray.y,0.011)),0.0004,0.119);
    float fine = 1.0-smoothstep(0.021,0.087,aa);
    float x = abs(p.x);
    float cut = troughDistance(q);
    float heat = exp(-1.97*max(0.0,cut));
    float apron = 1.0-smoothstep(-4.31,2.93,p.z);
    vec4 grit = ironAt(q*0.731+vec2(2.17,1.61));
    vec4 oxide = ironAt(q*0.193+vec2(3.47,2.59));

    // Staggered firebrick between the tie strips, ash and vitrified slag
    // outside them. A chipped bevel catches the light at each mortar joint.
    vec2 size = vec2(0.614,0.319);
    vec2 course = q/size;
    course += vec2(0.5*floor(course.y),0.0);
    vec2 edge = (vec2(0.5)-abs(fract(course)-vec2(0.5)))*size;
    float brick = noise2(floor(course));
    float lip = min(edge.x,edge.y)-0.014*grit.w-0.013*sq(grit.x);
    float face = smoothstep(0.004-aa,0.011+aa,lip);
    float bevel = face*(1.0-smoothstep(0.012,0.029+aa,lip))*fine;
    float path = 1.0-smoothstep(2.344-aa,2.344+aa,x);
    float fleck = mix(0.5,grit.z,fine);
    float ash = (0.417+0.83*oxide.y)*(0.479+0.47*grit.y+0.411*fleck);
    vec3 clay = mix(vec3(0.067,0.056,0.044),vec3(0.247,0.107,0.043),brick);
    vec3 road = original*(0.54+0.39*face)+ash*(clay*(0.21+0.79*face)+vec3(0.156,0.083,0.041)*bevel);
    vec3 c = mix(original+vec3(0.049,0.038,0.031)*ash,road,path);
    float rail = abs(x-2.344);
    float pin = length(vec2(rail,(fract(q.y/0.383)-0.5)*0.383));
    float stud = 1.0-smoothstep(0.021-aa,0.031+aa,pin);
    float glint = (bell(133.0*(rail-0.072))+bell(191.0*(pin-0.023)))*fine;
    vec3 strip = vec3(0.089,0.078,0.071)*ash*(0.87+0.91*stud+3.71*glint);
    c = mix(c,strip,1.0-smoothstep(0.081-aa,0.087+aa,rail));
    float crust = smoothstep(0.51,0.79,oxide.x+0.23*grit.x-0.19*path);
    c *= 1.0-crust*(0.31+0.41*grit.w);
    c += vec3(0.319,0.053,0.007)*heat*ash*(0.33+0.67*apron);
    c += vec3(2.91,0.431,0.031)*heat*crust*sq(grit.w)*sq(fleck);

    // Quench pools reflect the hot mouth and the feeder pairs. Use a
    // perturbed world normal so the highlights travel with the eye.
    float pool = smoothstep(0.51,0.66,oxide.y+0.17*grit.x-0.09*crust);
    vec3 n = normalize(vec3(0.16*(grit.x-0.5),1.0,0.19*(grit.y-0.5)));
    vec3 bounce = reflect(ray,n);
    float light = pow(sat(dot(bounce,normalize(vec3(0.0,2.13,14.31)-p))),29.0);
    for (int i = 0; i<2; i++) {
        vec3 left = vec3(-3.7,1.71,-5.5-6.0*float(i));
        vec3 right = vec3(3.7,1.71,left.z);
        light += pow(sat(dot(bounce,normalize(left-p))),57.0);
        light += pow(sat(dot(bounce,normalize(right-p))),57.0);
    }
    c += vec3(1.31,0.327,0.047)*light*(0.073+pool*(0.33+0.71*fleck));

    if (cut<0.108+aa) {
        // Intersect the top and bottom of both diagonal webs. Offset the
        // exposed liquid by its depth, stopping at the inner trough walls.
        vec2 slope = ray.xz/max(-ray.y,0.011);
        vec2 bars = crossBars(q+0.013*slope);
        vec2 web = abs(fract(bars/0.197+vec2(0.5))-vec2(0.5))*0.197;
        vec2 gap = web-0.013*abs(crossBars(slope));
        float clear = min(gap.x,gap.y);
        float opening = smoothstep(0.013-aa,0.021+aa,clear);
        float lipLight = bell(157.0*(min(web.x,web.y)-0.013))*fine;
        vec2 deep = q+0.103*slope;
        float wall = smoothstep(-0.057-aa,0.012+aa,troughDistance(deep));
        float phase = turnTime();
        vec2 drift = vec2(0.053*sin(phase+deep.y),9.0*fract(time));
        vec4 flow = ironAt(deep*vec2(0.711,0.279)+drift);
        float pour = length(vec2(x-3.7,abs(p.z+8.5)-3.0));
        float impact = bell(1.711*pour)*(0.811+0.139*sin(3.0*phase+9.17*pour));
        float alloy = sat(0.51*flow.x+0.33*flow.y+0.21*flow.w+0.343*impact);
        float lava = (0.119+0.451*apron+0.721*impact)*(0.137+0.93*smoothstep(0.27,0.63,alloy));
        vec3 channel = mix(melt(alloy)*lava,vec3(0.63,0.091,0.013)*ash,wall);
        vec3 lattice = vec3(0.107,0.061,0.039)*ash+vec3(0.421,0.119,0.017)*(lipLight+0.61*impact);
        vec3 rim = vec3(0.117,0.089,0.061)*ash+vec3(0.413,0.123,0.031)*fine*bell(161.0*(cut-0.063));
        vec3 drain = mix(mix(lattice,channel,opening),rim,smoothstep(-0.027-aa,-0.007+aa,cut));
        c = mix(c,drain,1.0-smoothstep(0.077-aa,0.108+aa,cut));
    }
    return mix(original,c,detail);
}

// Local x runs along a bay and z measures the relief into the hall.
struct HallPart {
    vec3 n;
    float t;
    float kind;
    float edge;
};

HallPart hallBox(HallPart best, vec3 o, vec3 d, vec3 inv, vec3 r, float kind) {
    vec3 a = (-r-o)*inv;
    vec3 b = (r-o)*inv;
    vec3 lo = min(a,b);
    vec3 hi = max(a,b);
    float t = max(lo.x,max(lo.y,lo.z));
    if (t<=0.0001 || t>=min(best.t,min(hi.x,min(hi.y,hi.z)))) { return best; }
    vec3 n = vec3(-sideOf(inv.x),0.0,0.0);
    if (lo.y>lo.x) { n = vec3(0.0,-sideOf(inv.y),0.0); }
    if (lo.z>max(lo.x,lo.y)) { n = vec3(0.0,0.0,-sideOf(inv.z)); }
    vec3 e = r-abs(o+t*d);
    float edge = min(max(e.x,e.y),min(max(e.y,e.z),max(e.x,e.z)));
    return HallPart(n,t,kind,edge);
}

// The same hollow-cylinder intersection as the pouring rings, turned to
// the pipe or hatch axis. Keep the bore and the lip as separate surfaces.
HallPart hallSleeve(HallPart best, vec3 o, vec3 d, float r, float bore, float h, int axis, float kind) {
    vec3 p = o;
    vec3 v = d;
    if (axis==0) { p = o.yxz; v = d.yxz; }
    if (axis==2) { p = o.xzy; v = d.xzy; }
    float t = sleeve(p,v,r,bore,h);
    if (t<=0.0001 || t>=best.t) { return best; }
    vec3 q = p+t*v;
    float radial = length(q.xz);
    float wall = r-radial;
    if (bore>0.0) { wall = min(wall,radial-bore); }
    float cap = h-abs(q.y);
    vec3 n = vec3(0.0,sideOf(q.y),0.0);
    if (wall<cap) {
        n = vec3(q.x,0.0,q.z)/max(0.00001,radial);
        if (bore>0.0 && radial-bore<r-radial) { n = -n; }
    }
    if (axis==0) { n = n.yxz; }
    if (axis==2) { n = n.xzy; }
    return HallPart(n,t,kind,max(wall,cap));
}

HallPart hallBrace(HallPart best, vec3 o, vec3 d, vec3 r, vec2 a, float kind) {
    vec2 b = vec2(-a.y,a.x);
    vec3 q = vec3(dot(o.xy,a),dot(o.xy,b),o.z);
    vec3 v = vec3(dot(d.xy,a),dot(d.xy,b),d.z);
    HallPart bar = hallBox(best,q,v,inverseRay(v),r,kind);
    if (bar.t>=best.t) { return best; }
    bar.n = vec3(a*bar.n.x+b*bar.n.y,bar.n.z);
    return bar;
}

HallPart hallDoor(HallPart prior, vec3 o, vec3 d, vec3 inv) {
    vec3 p = o-vec3(0.0,3.107,0.0);
    HallPart best = hallSleeve(prior,p-vec3(0.0,0.0,0.463),d,2.103,1.713,0.473,2,8.0);
    best = hallSleeve(best,p-vec3(0.0,0.0,1.027),d,2.201,1.779,0.109,2,8.0);
    best = hallSleeve(best,p-vec3(0.0,0.0,0.789),d,1.741,1.517,0.081,2,3.0);
    best = hallSleeve(best,p-vec3(0.0,0.0,0.117),d,1.719,0.0,0.119,2,5.0);
    best = hallSleeve(best,p-vec3(0.0,0.0,1.037),d,0.507,0.0,0.267,2,8.0);
    best = hallSleeve(best,p-vec3(0.0,0.0,1.314),d,0.363,0.0,0.071,2,3.0);
    vec2 spoke = vec2(1.0,0.0);
    for (int i = 0; i<4; i++) {
        best = hallBrace(best,p-vec3(0.0,0.0,0.917),d,vec3(1.811,0.079,0.091),spoke,2.0);
        spoke = vec2(spoke.x-spoke.y,spoke.x+spoke.y)*0.70710678118;
    }
    best = hallBox(best,p-vec3(0.0,-2.571,0.471),d,inv,vec3(1.973,0.537,0.473),2.0);
    return best;
}

HallPart hallStoke(HallPart prior, vec3 o, vec3 d, vec3 inv, float seed) {
    vec3 p = o-vec3(0.0,2.817,0.0);
    HallPart best = hallBox(prior,p-vec3(0.0,-1.707,0.433),d,inv,vec3(1.697,0.217,0.439),2.0);
    best = hallBox(best,p-vec3(0.0,1.709,0.317),d,inv,vec3(1.641,0.181,0.321),3.0);
    for (int i = 0; i<2; i++) {
        float s = float(i)*2.0-1.0;
        best = hallBox(best,p-vec3(1.399*s,0.0,0.311),d,inv,vec3(0.151,1.591,0.321),2.0);
        vec2 a = vec2(0.70710678118,-0.70710678118*s);
        best = hallBrace(best,p-vec3(1.097*s,1.279,0.309),d,vec3(0.491,0.231,0.309),a,3.0);
    }
    best = hallBox(best,p-vec3(0.0,0.0,0.037),d,inv,vec3(1.311,1.573,0.047),5.0);
    if (seed<0.39) {
        best = hallBox(best,p-vec3(0.0,0.293,0.211),d,inv,vec3(1.281,1.291,0.111),6.0);
    }
    for (int i = 0; i<5; i++) {
        float s = (float(i)-2.0)*0.447;
        best = hallBox(best,p-vec3(s,0.0,0.391),d,inv,vec3(0.053,1.571,0.071),2.0);
    }
    best = hallBox(best,p-vec3(0.0,-0.709,0.471),d,inv,vec3(1.391,0.083,0.059),3.0);
    return best;
}

HallPart hallBay(HallPart prior, vec3 o, vec3 d, vec3 inv, float halfBay, vec2 rangeY, float seed, bool door) {
    HallPart best = prior;
    // The two halves of each flanged column meet on the bay boundary.
    for (int i = 0; i<2; i++) {
        float s = 2.0*float(i)-1.0;
        vec3 post = vec3(o.x*s-halfBay,o.yz);
        vec3 v = vec3(d.x*s,d.yz);
        vec3 reciprocalV = vec3(inv.x*s,inv.yz);
        HallPart pier = hallBox(best,post-vec3(-0.139,7.391,0.521),v,reciprocalV,vec3(0.139,7.391,0.53),2.0);
        pier = hallBox(pier,post-vec3(-0.253,7.391,1.073),v,reciprocalV,vec3(0.253,7.391,0.079),3.0);
        if (rangeY.x<1.3) {
            pier = hallBox(pier,post-vec3(-0.337,0.491,0.663),v,reciprocalV,vec3(0.337,0.491,0.671),2.0);
            pier = hallBox(pier,post-vec3(-0.371,1.03,0.691),v,reciprocalV,vec3(0.371,0.109,0.699),3.0);
        }
        if (rangeY.y>4.87 && rangeY.x<7.12) {
            vec2 a = vec2(0.86193422,0.50702013);
            vec2 b = vec2(-a.y,a.x);
            vec2 foot = post.yz-vec2(5.981,1.441);
            vec3 braceO = vec3(post.x+0.217,dot(foot,a),dot(foot,b));
            vec3 braceD = vec3(v.x,dot(v.yz,a),dot(v.yz,b));
            HallPart support = hallBox(pier,braceO,braceD,inverseRay(braceD),vec3(0.117,1.041,0.101),2.0);
            if (support.t<pier.t) {
                pier = support;
                pier.n = vec3(support.n.x,a*support.n.y+b*support.n.z);
            }
        }
        if (pier.t<best.t) {
            best = pier;
            best.n.x *= s;
        }
    }

    if (rangeY.x<5.971) {
        if (door) { best = hallDoor(best,o,d,inv); }
        else {
            best = hallStoke(best,o,d,inv,seed);
            vec3 returnLine = o-vec3(-1.799,2.971,0.691);
            best = hallSleeve(best,returnLine,d,0.107,0.0,2.971,1,10.0);
            best = hallSleeve(best,returnLine+vec3(0.0,1.41,0.0),d,0.157,0.0,0.069,1,3.0);
        }
    }
    if (rangeY.x<8.87 && rangeY.y>5.38) {
        // Live steam and return lines run behind the service walk.
        vec3 feed = o-vec3(0.0,5.831,0.691);
        best = hallSleeve(best,feed,d,0.261,0.0,halfBay,0,10.0);
        best = hallSleeve(best,feed-vec3(0.927,0.0,0.0),d,0.347,0.0,0.091,0,3.0);
        best = hallSleeve(best,feed-vec3(0.0,0.523,0.0),d,0.119,0.0,halfBay,0,10.0);
        best = hallBox(best,o-vec3(0.0,6.969,1.011),d,inv,vec3(halfBay,0.141,1.027),2.0);
        best = hallBox(best,o-vec3(0.0,6.749,1.917),d,inv,vec3(halfBay,0.097,0.119),3.0);
        for (int i = 0; i<2; i++) {
            float k = float(i);
            best = hallBox(best,o-vec3(0.0,7.66+0.591*k,1.951),d,inv,vec3(halfBay,0.039,0.037),3.0);
        }
        for (int i = 0; i<3; i++) {
            float x = 1.941*(float(i)-1.0);
            best = hallBox(best,o-vec3(x,7.674,1.931),d,inv,vec3(0.043,0.619,0.051),2.0);
        }
        if (seed>0.48 || door) {
            best = hallBox(best,o-vec3(1.941,8.397,1.931),d,inv,vec3(0.097,0.129,0.097),7.0);
            best = hallBox(best,o-vec3(1.941,8.551,1.931),d,inv,vec3(0.143,0.041,0.141),2.0);
        }
    }
    if (rangeY.y>8.913) {
        vec3 pane = o-vec3(0.0,11.029,0.0);
        best = hallBox(best,pane-vec3(0.0,0.0,0.041),d,inv,vec3(1.873,1.693,0.061),4.0);
        for (int i = 0; i<3; i++) {
            float level = (float(i)-1.0)*1.693;
            best = hallBox(best,pane-vec3(0.0,level,0.241),d,inv,vec3(2.107,0.091,0.253),2.0);
        }
        for (int i = 0; i<5; i++) {
            float stud = (float(i)-2.0)*0.937;
            best = hallBox(best,pane-vec3(stud,0.0,0.199),d,inv,vec3(0.063,1.73,0.207),2.0);
        }
        best = hallBox(best,o-vec3(0.0,13.741,0.579),d,inv,vec3(halfBay,0.217,0.597),2.0);
        for (int i = 0; i<2; i++) {
            float s = float(i)*2.0-1.0;
            vec3 strut = o-vec3(1.311*s,12.65,0.933);
            best = hallBrace(best,strut,d,vec3(1.357,0.119,0.171),vec2(0.70710678,-0.70710678*s),3.0);
        }
    }
    return best;
}

vec3 hallSurface(vec3 p, vec3 ray, HallPart part, vec3 q, vec3 n, float seed, bool door) {
    vec2 uv = q.xy;
    if (abs(part.n.x)>0.71) { uv = q.zy; }
    if (abs(part.n.y)>0.71) { uv = q.xz; }
    vec4 scale = ironAt(uv*1.143+vec2(seed,3.17*seed));
    vec4 grit = ironAt(uv*3.119);
    float kind = part.kind;
    float t = turnTime();
    float pulse = 0.931+0.071*sin(11.0*t+seed*17.0)+0.031*sin(7.0*t+2.1*q.x);
    float pixel = part.t*rigFov()/max(1.0,min(resolution.y,resolution.x*1.191));
    float detail = 1.0-smoothstep(0.031,0.199,pixel);
    if (kind==5.0) {
        vec2 fire = q.xy-vec2(0.0,2.817);
        if (door) { fire.y -= 0.29; }
        vec4 flow = ironAt(vec2(0.871*fire.x+seed,0.713*fire.y-9.0*fract(time)));
        float burn = 0.47+0.53*flow.x+0.31*flow.z+0.217*scale.w;
        float breeze = sin(3.1*fire.x+2.0*t+1.19*fire.y);
        float hot = sat(burn-0.37-0.271*fire.y+0.187*breeze-0.143*sq(fire.x));
        if (door) {
            float ring = length(fire);
            hot = sat(hot*0.59+0.491*bell((ring-1.191)*4.971)+0.071*breeze);
        }
        float coal = sq(grit.y)*smoothstep(0.411,0.931,scale.x+flow.w);
        return melt(hot)*(0.101+0.71*sq(hot)+0.31*coal)*pulse;
    }
    if (kind==4.0) {
        vec2 unit = vec2(q.x/0.937,(q.y-11.029)/0.8465);
        float pane = hashCell(ivec2(floor(unit)+vec2(17.0,37.0+floor(87.0*seed))));
        float bar = abs(fract(unit.y)-0.5);
        float seam = 1.0-detail*smoothstep(0.439,0.493,bar)*0.83;
        float streak = ironAt(uv*vec2(3.31,0.317)).x;
        vec3 glass = mix(vec3(0.039,0.059,0.093),vec3(0.47,0.59,0.71),sq(pane));
        if (seed>0.61) { glass = vec3(0.279,0.119,0.043)*(0.69+pane); }
        return glass*seam*(0.31+0.73*sq(streak)+0.31*scale.z)+vec3(0.031,0.017,0.009)*grit.x;
    }
    if (kind==7.0) {
        return vec3(7.71,2.619,0.419)*pulse*(0.49+0.79*scale.x);
    }

    vec3 portal = vec3(0.0,2.631,0.047)-q;
    float opening = 1.0;
    if (!door && seed<0.39) { opening = 0.271; portal.y -= 1.07; }
    float distance2 = dot(portal,portal);
    float spread = pulse*opening/(0.631+0.133*distance2);
    float wash = sat(0.39+dot(part.n,portal)*inversesqrt(0.001+distance2));
    float pool = bell(0.111*(p.z-14.31))*bell(0.231*(q.y-3.71));
    if (kind==1.0) {
        vec2 cell = q.xy*vec2(1.731,3.79);
        cell.x += 0.5*floor(cell.y);
        float seedBrick = hashCell(ivec2(floor(cell)+vec2(19.0,97.0)));
        vec2 joint = abs(fract(cell)-vec2(0.5));
        float grout = smoothstep(0.391,0.501,max(joint.x,joint.y)+0.071*(grit.y-0.5));
        vec3 clay = mix(vec3(0.041,0.027,0.023),vec3(0.177,0.061,0.029),seedBrick);
        vec3 soot = mix(clay,vec3(0.027,0.029,0.031),smoothstep(0.37,0.83,scale.x));
        soot *= (0.51+0.73*grit.y)*(1.0-0.81*grout);
        float light = (0.33+0.77*scale.y)*(0.53+0.471*grit.z);
        float age = smoothstep(0.0,0.931,q.y)*(1.0-0.69*smoothstep(12.61,14.71,q.y));
        return soot*(vec3(0.61,0.719,0.791)+vec3(1.31,0.611,0.29)*(pool+spread))*light*age;
    }

    float daylight = transmission(p)*smoothstep(2.13,11.7,p.y);
    vec3 c = foundry(p,ray,n,uv,0.913,daylight);
    float rim = 1.0-smoothstep(0.003,0.031+0.019*pixel,part.edge);
    vec2 plates = abs(fract(uv*vec2(0.917,0.733))-vec2(0.5));
    float seam = smoothstep(0.479,0.497,max(plates.x,plates.y));
    float pin = bell((length(plates-vec2(0.421))-0.031)*73.0);
    float lining = 0.47*rim+0.29*pin*detail;
    if (kind==6.0) {
        float slat = fract(q.y*5.7);
        c *= 0.571+0.891*slat;
        lining += 0.071*bell(19.0*(slat-0.93));
    }
    if (kind==8.0 && part.n.z>0.73) {
        vec2 radial = q.xy-vec2(0.0,3.107);
        float r = length(radial);
        vec2 a = radial/max(r,0.00001);
        // Double-angle steps place rivets on the flange without an azimuth seam.
        for (int i = 0; i<4; i++) { a = vec2(a.x*a.x-a.y*a.y,2.0*a.x*a.y); }
        float studs = bell(13.0*(r-1.987))*bell(1.71*(a.x-1.0));
        lining += 0.311*studs+0.077*bell(47.0*(r-1.817));
    }
    if (kind==3.0 || kind==10.0) {
        c *= vec3(1.39,0.89,0.63);
        float highlight = sat(0.37+0.63*dot(part.n,normalize(vec3(0.0,0.913,0.31))));
        c += vec3(0.21,0.091,0.041)*sq(highlight)*scale.x;
        lining += 0.037;
    }
    c *= 1.0-0.47*seam*detail;
    c += vec3(0.41,0.311,0.219)*lining*(0.311+0.937*scale.z);
    vec3 reflected = reflect(ray,n);
    float stripe = bell(5.7*reflected.y+0.31);
    float sparks = smoothstep(0.531,0.891,0.971*scale.y+0.371*grit.z);
    vec3 warm = vec3(1.0,0.237,0.031);
    c += warm*spread*(0.069+0.31*wash+0.21*stripe)*(0.23+0.911*sq(grit.x)+0.33*sparks);
    c += warm*pool*(0.119+0.271*sparks)*sq(scale.x);
    return c;
}

vec4 hall(vec3 eye, vec3 ray, vec4 prior) {
    if (!rigChanged()) { return prior; }
    HallPart best = HallPart(vec3(0.0),prior.w,0.0,0.0);
    vec3 q = vec3(0.0);
    vec3 n = vec3(0.0);
    float choice = 0.0;
    bool hatch = false;

    // From the clear floor a ray approaches one side and one end wall.
    for (int bank = 0; bank<2; bank++) {
        float side = sideOf(ray.x);
        vec3 o = vec3(eye.z-9.0,eye.y,12.0-eye.x*side);
        vec3 d = vec3(ray.z,ray.y,-abs(ray.x));
        float extent = 25.0;
        float pitch = 5.0;
        if (bank==1) {
            side = sideOf(ray.z);
            o = vec3(eye.x,eye.y,25.0-(eye.z-9.0)*side);
            d = vec3(ray.x,ray.y,-abs(ray.z));
            extent = 12.0;
            pitch = 4.8;
        }
        if (d.z > -0.000001) { continue; }
        vec3 inv = inverseRay(d);
        float front = max(0.0,(2.143-o.z)*inv.z);
        float back = -o.z*inv.z;
        if (front>=best.t || back<=0.0) { continue; }
        float before = best.t;
        vec2 atWall = o.xy+back*d.xy;
        if (back<best.t && abs(atWall.x)<=extent && atWall.y>=0.0 && atWall.y<=14.8) {
            best = HallPart(vec3(0.0,0.0,1.0),back,1.0,0.0);
        }

        vec2 boundsY = (vec2(0.0,14.8)-vec2(o.y))*inv.y;
        float entry = max(front,min(boundsY.x,boundsY.y));
        float exitT = min(min(back,best.t),max(boundsY.x,boundsY.y));
        float first = o.x+d.x*entry;
        float last = o.x+d.x*exitT;
        int low = int(clamp(floor((min(first,last)+extent)/pitch),0.0,9.0));
        int high = int(clamp(floor((max(first,last)+extent)/pitch),0.0,9.0));
        if (bank==1) { high = min(high,4); }
        for (int i = low; i<=high; i++) {
            float center = (float(i)+0.5)*pitch-extent;
            vec3 local = o-vec3(center,0.0,0.0);
            vec2 ends = (vec2(-0.5,0.5)*pitch-vec2(local.x))*inv.x;
            float a = max(entry,min(ends.x,ends.y));
            float b = min(min(exitT,best.t),max(ends.x,ends.y));
            if (a>=b) { continue; }
            float y0 = o.y+a*d.y;
            float y1 = o.y+b*d.y;
            vec2 heights = vec2(min(y0,y1),max(y0,y1));
            float seed = hashCell(ivec2(vec2(11.0+float(i),179.0+side+11.0*float(bank))));
            bool door = bank==1 && i==2 && side<0.0;
            HallPart bay = hallBay(best,local,d,inv,0.5*pitch,heights,seed,door);
            if (bay.t<best.t) {
                best = bay;
                choice = seed;
                hatch = door;
                q = local+d*bay.t;
            }
        }
        if (best.t<before) {
            if (best.kind==1.0) {
                float center = (floor((atWall.x+extent)/pitch)+0.5)*pitch-extent;
                q = vec3(atWall.x-center,atWall.y,0.0);
                choice = 0.53;
                hatch = false;
            }
            n = vec3(-side*best.n.z,best.n.y,best.n.x);
            if (bank==1) { n = vec3(best.n.xy,-side*best.n.z); }
        }
    }
    if (best.t>=prior.w) { return prior; }
    vec3 color = hallSurface(eye+ray*best.t,ray,best,q,n,choice,hatch);
    return vec4(color,best.t);
}

// The return aisle passes the annealing presses and open casting pots.
// Store the distance, surface family, radius and height relative to the cap.
vec4 pressHit(vec4 prior, vec3 o, vec3 d, float radius, float inner, float center, float h, float kind) {
    vec3 local = o-vec3(0.0,center,0.0);
    float depth = sleeve(local,d,radius,inner,h);
    if (depth>=prior.x) { return prior; }
    vec3 p = local+d*depth;
    float signY = 0.0;
    if (abs(abs(p.y)-h)<0.00017) { signY = sideOf(p.y); }
    float face = radius;
    if (inner>0.0 && length(p.xz)<0.5*(radius+inner)) { face = -inner; }
    return vec4(depth,kind,face,signY);
}

vec4 pouringPress(vec3 eye, vec3 ray, vec4 prior, float side, float station) {
    float lane = 3.7*side;
    float z = -5.5-6.0*station;
    float t = turnTime();
    float pulse = 0.5+0.5*cos(2.0*t+1.571*station+1.213*side);
    float reach = 2.13+0.71*station+0.41*side;
    vec3 axis = vec3(lane,0.0,z);
    vec3 o = eye-axis;
    if (o.z*ray.z>=0.0 && abs(o.z)>1.47) { return prior; }
    vec3 inv = inverseRay(ray);
    vec3 q = (vec3(1.37*side,7.17,0.0)-o)*inv;
    vec3 size = vec3(2.69,7.19,1.47)*abs(inv);
    vec3 lo = q-size;
    vec3 hi = q+size;
    if (max(lo.x,max(lo.y,lo.z))>min(prior.w,min(hi.x,min(hi.y,hi.z)))) { return prior; }
    vec4 hit = vec4(prior.w,0.0,0.0,0.0);
    hit = pressHit(hit,o,ray,1.197,0.0,0.203,0.203,1.0);
    hit = pressHit(hit,o,ray,0.927,0.768,0.793,0.401,2.0);
    hit = pressHit(hit,o,ray,0.999,0.756,1.153,0.068,1.0);
    hit = pressHit(hit,o,ray,0.773,0.0,1.049,0.06,3.0);
    float nozzle = reach+1.45+0.57*pulse;
    // Conserve flux as gravity accelerates the falling strand of metal.
    float wave = 0.089+0.029*pulse;
    float across = dot(ray.xz,ray.xz);
    float nearD = clamp(-dot(o.xz,ray.xz)/max(0.000001,across),0.0,prior.w);
    float fall = max(0.0,nozzle-o.y-ray.y*nearD);
    float transit = sqrt(1.0+4.9*fall)-1.0;
    float phase = 5.0*t-8.1*transit+station+side;
    float radius = wave*(1.0+0.119*sin(phase))/sqrt(1.0+transit);
    vec3 stream = o+vec3(sin(phase),0.0,cos(phase))*min(0.017,0.011*fall);
    hit = pressHit(hit,stream,ray,radius,0.0,(nozzle+1.081)*0.5,(nozzle-1.081)*0.5,4.0);
    hit = pressHit(hit,o,ray,0.223,0.0,nozzle+0.227,0.231,2.0);
    hit = pressHit(hit,o,ray,0.41,0.0,nozzle+0.501,0.091,1.0);
    hit = pressHit(hit,o,ray,0.759,0.0,nozzle+1.217,0.631,2.0);
    hit = pressHit(hit,o,ray,0.833,0.0,nozzle+1.691,0.131,1.0);
    hit = pressHit(hit,o,ray,0.463,0.0,nozzle+2.197,0.411,5.0);
    hit = pressHit(hit,o,ray,0.219,0.0,nozzle+5.197,2.74,1.0);
    hit = pressHit(hit,o,ray,0.641,0.0,12.07,2.717,2.0);
    hit = pressHit(hit,o,ray,0.733,0.0,9.36,0.147,1.0);
    vec3 piston = o-vec3(2.23*side,0.0,0.0);
    vec4 back = pressHit(hit,piston,ray,1.301,0.0,3.031,3.031,2.0);
    back = pressHit(back,piston,ray,1.433,0.0,0.17,0.17,1.0);
    back = pressHit(back,piston,ray,1.361,0.0,2.13,0.113,1.0);
    back = pressHit(back,piston,ray,1.381,0.0,5.85,0.19,1.0);
    back = pressHit(back,piston,ray,1.19,0.0,6.31,0.279,5.0);
    back = pressHit(back,piston,ray,0.61,0.0,10.61,4.16,1.0);
    vec3 p = o+ray*hit.x;
    if (back.x<hit.x) {
        hit = back;
        p = piston+ray*hit.x;
    }
    if (hit.x>=prior.w) { return prior; }
    if (hit.y==4.0) { p = stream+ray*hit.x; }
    vec3 n = vec3(0.0,hit.w,0.0);
    if (hit.w==0.0) { n = normalize(vec3(p.x,0.0,p.z))*sideOf(hit.z); }
    float angle = atan(p.z,sideOf(p.x)*max(0.000001,abs(p.x)));
    vec2 st = vec2(abs(hit.z)*angle,p.y);
    if (hit.w!=0.0) { st = p.xz; }
    vec4 flakes = ironAt(st*2.251+vec2(1.51*side,station*1.137));
    vec3 color = foundry(eye+ray*hit.x,ray,n,st,0.791,0.681);
    float rim = sq(sat(1.0+dot(ray,n)));
    float rings = smoothstep(0.79,0.931,cos(p.y*26.71));
    float grooves = smoothstep(0.817,0.96,cos(31.0*angle));
    vec3 jet = axis+vec3(0.0,clamp(p.y,1.09,nozzle),0.0)-eye-ray*hit.x;
    float warmth = (0.391+0.719*pulse)*sat(0.31+dot(normalize(jet),n))/(0.71+dot(jet,jet));
    float skin = smoothstep(0.231,0.741,flakes.x+0.31*flakes.w);
    color += vec3(1.531,0.39,0.03)*warmth*(0.29+flakes.y+0.611*rim);
    if (hit.y==2.0) {
        float studs = smoothstep(0.811,0.971,cos(17.0*angle))*rings;
        color *= 0.37+0.71*skin+0.11*grooves;
        color += vec3(0.13,0.169,0.23)*studs*(0.71+0.31*rim);
        color += vec3(0.47,0.093,0.011)*grooves*(0.191+skin)*sq(sat(n.y+0.53));
    }
    if (hit.y==3.0) {
        float flow = sin(5.0*t-length(p.xz)*27.1+2.711*flakes.y);
        color = melt(sat(0.71+0.11*flow-0.33*skin+0.211*pulse));
    }
    if (hit.y==4.0) {
        vec4 streak = ironAt(vec2(0.27*angle,1.91*p.y+fract(time)*9.0));
        float heat = sat(0.29+0.337*streak.x+0.149*streak.z-0.331*rim+0.079*cos(phase));
        color = melt(heat)*(0.379+0.319*streak.y+0.47*heat);
    }
    if (hit.y==5.0) {
        color += vec3(1.77,0.211,0.027)*(0.41+flakes.z)*(1.0-rings)*smoothstep(-0.6,0.7,cos(23.0*angle-2.0*t));
    }
    if (hit.y==1.0) { color += vec3(0.133,0.149,0.163)*(0.23+skin)*rim; }
    return vec4(color,hit.x);
}

vec4 pressLine(vec3 eye, vec3 ray, vec4 prior) {
    if (!rigChanged() || (ray.z>=0.0 && eye.z> -3.9)) { return prior; }
    vec4 hit = prior;
    for (int i = 0; i<2; i++) {
        float side = 1.0;
        if (ray.x<0.0) { side = -1.0; }
        hit = pouringPress(eye,ray,hit,side,float(i));
    }
    return hit;
}

vec4 draw(vec2 uv) {
    float t = turnTime();
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec2 tile = ray.xy/(abs(ray.xy)+vec2(max(0.000001,abs(ray.z))));
    vec3 hit = trace(eye,ray,mix(37.0,61.0,hallVisibility(eye)),tile,0);
    hit = machine(eye,ray,hit);
    if (ray.y< -0.001) {
        float d = -eye.y/ray.y;
        if (d>0.0 && d<hit.x) { hit = vec3(d,1126.0,0.0); }
    }
    vec3 p = eye+ray*hit.x;
    float vis = transmission(p);
    vec3 c = vec3(0.0);
    if (hit.y<0.0) {
        c = horizon(eye,ray,t);
    } else if (hit.y<1120.0) {
        c = steelwork(p,ray,hit,t,vis);
    } else if (hit.y<1123.0) {
        c = moltenRing(p,ray,hit.y-1120.0,vis);
    } else {
        c = bath(p,ray,int(hit.y),t,vis);
        if (hit.y==1126.0) { c = castingFloor(p,ray,c); }
    }
    float view = hallVisibility(eye);
    vec4 scene = vec4(c,hit.x);
    if (view>0.0) {
        scene = hall(eye,ray,scene);
        scene = upperVault(eye,ray,scene);
        scene = pressLine(eye,ray,scene);
        scene = mix(vec4(c,hit.x),scene,view);
    }
    return vec4(pours(eye,ray,scene.rgb,scene.w,t),scene.w);
}

void main() { fragColor = draw(v_texCoord); }
