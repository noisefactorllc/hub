#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float sway;
uniform float altitude;
uniform float lanterns;
uniform float sunbeams;
uniform float brass;
uniform float incense;
uniform float glaze;
uniform sampler2D stockTex;
uniform sampler2D gridTex;
uniform sampler2D listTex;
uniform sampler2D patinaTex;
uniform sampler2D shadowTex;
in vec2 v_texCoord;
out vec4 fragColor;

ivec2 stockCell(int lane, int row) {
    return ivec2(lane+4*(row/1152),row%1152);
}
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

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

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}
vec3 walkEye() {
    float t = TAU*fract(time);
    return vec3((sway-0.5)*1.25+0.10*sin(t),1.617+(altitude-0.5)*0.65+0.025*sin(t*2.0),fract(travel)*PERIOD_Z+0.912);
}
vec3 shadows(vec3 p, float h) {
    float offset = 0.0;
    if (p.x>=0.0) { offset = 128.0; }
    vec2 q = vec2(p.z*32.0-0.5,clamp(h*32.0-0.5,0.0,126.99)+offset);
    ivec2 lo = ivec2(floor(q));
    lo.x = (lo.x+3072)%768;
    ivec2 hi = ivec2((lo.x+1)%768,lo.y+1);
    vec2 f = fract(q);
    return mix(mix(texelFetch(shadowTex,lo,0),texelFetch(shadowTex,ivec2(hi.x,lo.y),0),f.x),
               mix(texelFetch(shadowTex,ivec2(lo.x,hi.y),0),texelFetch(shadowTex,hi,0),f.x),f.y).xyz;
}
// The two offset circles give the intrados a pointed crown.
// Intersect their upper halves only after crossing the facade.
vec2 archAt(vec3 p) { return vec2(wrapMod(p.z,4.0)-2.0,p.y-2.398); }
bool underArch(vec2 q) { return sq(abs(q.x)+0.354)+sq(max(q.y,0.0))<sq(1.711); }
bool indoors(vec3 p) {
    if (p.y<=0.0 || p.y>=5.38) { return false; }
    return abs(p.x)<2.64 || (abs(p.x)<4.32 && underArch(archAt(p)));
}
// A cutaway can expose the shop before the aisle. Start at the
// outer slab, clipped to the arch peak. While inside that slab,
// the next bay centre is always open, even at grazing incidence.
float shopEntry(vec3 eye, vec3 rd, vec2 inv, float stopT) {
    float crown = 2.398+sqrt(sq(1.711)-sq(0.354));
    vec2 a = (vec2(-4.32,0.0)-eye.xy)*inv;
    vec2 b = (vec2(4.32,crown)-eye.xy)*inv;
    vec2 lo = min(a,b);
    vec2 hi = max(a,b);
    float baseT = max(0.0,max(lo.x,lo.y));
    float ceilingT = min(stopT,min(hi.x,hi.y))-baseT;
    if (ceilingT<=0.0) { return stopT; }
    vec2 q = archAt(eye+rd*baseT);
    vec2 v = rd.zy;
    float speed2 = max(dot(v,v),0.0000000001);
    float along = 2.0*step(0.0,v.x)-1.0;
    float invZ = along/max(abs(v.x),0.0000001);
    for (int bay = 0; bay<2; bay++) {
        vec2 origin = q-vec2(4.0*along*float(bay),0.0);
        float start = max(0.0,(-1.357*along-origin.x)*invZ);
        float endT = min(ceilingT,(1.357*along-origin.x)*invZ);
        if (start>=endT) { continue; }
        // Above the spring line the opening is the intersection of two disks.
        if (origin.y+start*v.y>0.0) {
            for (int i = 0; i<2; i++) {
                vec2 local = origin+vec2(0.354-0.708*float(i),0.0);
                float mid = -dot(v,local)/speed2;
                vec2 foot = local+v*mid;
                float h = sq(1.711)-dot(foot,foot);
                if (h<=0.0) { endT = -1.0; break; }
                float reach = sqrt(h/speed2);
                start = max(start,mid-reach);
                endT = min(endT,mid+reach);
            }
        }
        if (start<endT) { return baseT+start; }
    }
    return stopT;
}
vec4 intrados(vec2 q, vec3 rd) {
    float along = 1.0;
    if (rd.z<0.0) { along = -1.0; }
    float d = (1.357-along*q.x)/max(abs(rd.z),0.0000001);
    vec3 normal = vec3(0.0,0.0,-along);
    if (q.y+d*rd.y>0.0) {
        vec2 v = rd.zy;
        float scale = max(0.0000000001,dot(v,v));
        float best = 99.0;
        for (int i = 0; i<2; i++) {
            vec2 local = q+vec2(0.354-0.708*float(i),0.0);
            float mid = -dot(v,local)/scale;
            vec2 foot = local+v*mid;
            float h = sq(1.711)-dot(foot,foot);
            if (h<=0.0) { continue; }
            float farT = mid+sqrt(h/scale);
            vec2 hit = local+v*farT;
            if (farT<best && hit.y>=0.0) {
                best = farT;
                normal = -normalize(vec3(0.0,hit.y,hit.x));
            }
        }
        d = best;
    }
    return vec4(normal,d);
}
vec4 vault(vec3 eye, vec3 rd, float limit) {
    float signX = sign(rd.x);
    float vx = max(abs(rd.x),0.000001);
    float t = (2.64-signX*eye.x)/vx;
    float deep = 1.68/vx;
    vec3 front = vec3(-signX,0.0,0.0);
    // An eye in an alcove sees its sides, whether it looks out or in.
    float way = (-signX*eye.x-2.64)/vx;
    if (way>0.0) {
        vec4 side = intrados(archAt(eye),rd);
        if (side.w<way) { return vec4(side.xyz,min(side.w,limit)); }
    }
    if (t<0.0) { deep += t; t = 0.0; }
    if (t>limit) { return vec4(0.0,0.0,0.0,limit); }
    vec2 q = archAt(eye+rd*t);
    if (!underArch(q)) { return vec4(front,t); }
    vec4 hit = intrados(q,rd);
    if (hit.w>deep) { hit = vec4(front,deep); }
    return vec4(hit.xyz,min(hit.w+t,limit));
}
vec4 woodBlock(vec3 q, vec3 rd, vec3 r) {
    vec3 inv = (2.0*step(vec3(0.0),rd)-vec3(1.0))/max(abs(rd),vec3(0.000001));
    vec3 halfT = abs(inv)*r;
    vec3 tm = -q*inv;
    vec3 a = tm-halfT;
    vec3 b = tm+halfT;
    float enter = max(a.x,max(a.y,a.z));
    if (enter>min(b.x,min(b.y,b.z)) || enter<0.0) { return vec4(0.0,0.0,0.0,91.0); }
    return vec4(-sign(inv)*step(vec3(enter),a),enter);
}
vec4 oval(vec3 q, vec3 v, vec3 r) {
    vec3 u = q/r;
    vec3 d = v/r;
    float k = dot(d,d);
    float t = -dot(u,d)/k;
    vec3 n = u+t*d;
    float gap = 1.0-dot(n,n);
    if (gap<=0.0 || t<=0.0) { return vec4(0.0,0.0,0.0,91.0); }
    float h = sqrt(gap/k);
    return vec4(normalize((n-d*h)/r),t-h);
}
// The teapot body, collar, cap, foot and spout are independent turned volumes.
vec4 vessel(vec3 q, vec3 v, vec3 r, float seed) {
    float s = 0.839+0.126*seed;
    float body = 0.469+0.203*seed;
    vec4 hit = oval(q-vec3(0.0,(body-0.94)*r.y,0.0),v,r*vec3(s,body,s));
    vec4 neck = oval(q-vec3(0.0,0.47*r.y,0.0),v,r*vec3(0.327,0.589,0.327));
    vec4 cap = oval(q-vec3(0.0,0.829*r.y,0.0),v,r*vec3(0.467,0.097,0.467));
    vec4 foot = oval(q+vec3(0.0,0.889*r.y,0.0),v,r*vec3(0.659,0.114,0.659));
    if (neck.w<hit.w) { hit = neck; }
    if (cap.w<hit.w) { hit = cap; }
    if (foot.w<hit.w) { hit = foot; }
    if (seed>0.339) {
        float sgn = 1.0;
        if (seed>0.72) { sgn = -1.0; }
        vec3 a = q-vec3(0.0,0.143*r.y,1.018*r.z*sgn);
        a.z -= 0.76*sgn*a.y;
        vec3 d = v-vec3(0.0,0.0,0.76*sgn*v.y);
        vec4 spout = oval(a,d,vec3(0.121*r.x,min(0.621*r.y,0.811*r.z),0.217*r.z));
        if (spout.w<hit.w) {
            spout.y -= 0.76*sgn*spout.z;
            hit = vec4(normalize(spout.xyz),spout.w);
        }
        vec3 u = q/r;
        vec3 w = v/r;
        vec3 delta = vec3(0.0,-0.057,0.861*sgn);
        vec4 hoop = oval(u+delta,w,vec3(0.091,0.409,0.41));
        if (hoop.w<hit.w && length((u+delta+w*hoop.w).yz)>0.31) {
            hit = vec4(normalize(hoop.xyz/r),hoop.w);
        }
    }
    return hit;
}
// Intersect the triangular faces of each point as an octagonal star lantern.
vec4 astral(vec3 q, vec3 rd, float size) {
    vec4 hit = vec4(0.0,0.0,0.0,91.0);
    vec2 az = vec2(1.0,0.0);
    for (int k = 0; k<4; k++) {
        vec2 p = vec2(dot(q.xy,az),dot(q.xy,vec2(-az.y,az.x)));
        vec2 v = vec2(dot(rd.xy,az),dot(rd.xy,vec2(-az.y,az.x)));
        vec3 local = vec3(p,q.z);
        vec3 dir = vec3(v,rd.z);
        float lo = 0.0;
        float hi = hit.w;
        vec3 n = vec3(0.0);
        for (int j = 0; j<4; j++) {
            vec3 face = vec3(1.0-2.0*float(j%2),4.11-8.22*float(j/2),0.0);
            float cut = dot(face,dir);
            float t = (size-dot(face,local))/max(abs(cut),0.000001);
            if (cut<0.0 && -t>lo) { lo = -t; n = face; }
            if (cut>=0.0) { hi = min(hi,t); }
            face = vec3(face.x,0.0,2.4249*sign(face.y));
            cut = dot(face,dir);
            t = (size-dot(face,local))/max(abs(cut),0.000001);
            if (cut<0.0 && -t>lo) { lo = -t; n = face; }
            if (cut>=0.0) { hi = min(hi,t); }
        }
        if (lo>0.0 && lo<hi) {
            hit = vec4(normalize(vec3(n.x*az+n.y*vec2(-az.y,az.x),n.z)),lo);
        }
        az = (az+vec2(-az.y,az.x))*0.70710678;
    }
    return hit;
}
vec4 lampHull(vec3 q, vec3 v, vec3 r, int kind) {
    if (kind==7) { return astral(q,v,r.x); }
    vec4 hit = oval(q,v,r);
    if (kind==6) {
        float k = 0.0;
        float hi = 99.0;
        vec3 n = vec3(0.0);
        vec2 axis = vec2(1.0,0.0);
        for (int i = 0; i<3; i++) {
            float proj = dot(axis,v.xz);
            float mid = -dot(axis,q.xz)*sign(proj);
            float low = (mid-0.842*r.x)/max(abs(proj),0.000001);
            if (low>k) { k = low; n = -sign(proj)*vec3(axis.x,0.0,axis.y); }
            hi = min(hi,(mid+0.842*r.x)/max(abs(proj),0.000001));
            axis = 0.5*axis+0.8660254*vec2(-axis.y,axis.x);
        }
        float top = 0.631*r.y;
        float tNear = (-sign(v.y)*q.y-top)/max(abs(v.y),0.000001);
        float tFar = (-sign(v.y)*q.y+top)/max(abs(v.y),0.000001);
        if (tNear>k) { k = tNear; n = vec3(0.0,-sign(v.y),0.0); }
        hi = min(hi,tFar);
        if (abs(q.y+v.y*hit.w)<top) { hit.w = 91.0; }
        if (k<hi && k<hit.w) { hit = vec4(n,k); }
    }
    for (int j = 0; j<2; j++) {
        float y = 1.0-2.0*float(j);
        vec4 tip = oval(q-vec3(0.0,1.061*r.y*y,0.0),v,r*vec3(0.257,0.299,0.257));
        if (tip.w<hit.w) { hit = tip; }
    }
    return hit;
}
// Ring-moulding at the spring line and foot, with cedar rails spanning the stalls.
vec4 trim(vec3 eye, vec3 rd, float limit, float sx) {
    vec4 hit = vec4(0.0,0.0,0.0,limit);
    float t = (2.491*sx-eye.x)*sign(rd.x)/max(abs(rd.x),0.000001);
    if (t<limit) {
        vec3 p = eye+rd*t;
        float bay = 4.0*floor(p.z/4.0+0.5);
        vec4 footing = woodBlock(eye-vec3(sx*2.629,0.137,bay),rd,vec3(0.133,0.137,0.722));
        if (footing.w<hit.w) { hit = footing; }
        vec4 bead = woodBlock(eye-vec3(sx*2.627,0.302,bay),rd,vec3(0.118,0.043,0.69));
        if (bead.w<hit.w) { hit = bead; }
        vec4 lip = woodBlock(eye-vec3(sx*2.631,2.429,bay),rd,vec3(0.131,0.051,0.703));
        if (lip.w<hit.w) { hit = lip; }
        vec4 band = woodBlock(eye-vec3(sx*2.627,2.357,bay),rd,vec3(0.089,0.031,0.684));
        if (band.w<hit.w) { hit = band; }
    }
    return hit;
}
vec4 rafters(vec3 eye, vec3 rd, float limit) {
    vec4 hit = vec4(0.0,0.0,0.0,limit);
    if (rd.y<=0.001) { return hit; }
    float baseT = (5.103-eye.y)/rd.y;
    if (baseT>=limit) { return hit; }
    vec3 p = eye+baseT*rd;
    float along = 1.0;
    if (rd.z<0.0) { along = -1.0; }
    float index = floor(0.75*along*p.z+0.09);
    float z = (index+1.0)/0.75;
    if (along*p.z<=(index+0.09)/0.75) { z = index/0.75; }
    z *= along;
    vec4 beam = woodBlock(eye-vec3(0.0,5.231,z),rd,vec3(2.679,0.127,0.111));
    if (beam.w<hit.w) { hit = beam; }
    for (int i = 0; i<2; i++) {
        vec4 rail = woodBlock(eye-vec3(0.861-1.722*float(i),5.29,eye.z+along*21.0),rd,vec3(0.073,0.079,22.0));
        if (rail.w<hit.w) { hit = rail; }
    }
    return hit;
}

float delta(float x) { return abs(fract(x+0.5)-0.5); }
vec4 stucco(vec2 q) {
    vec2 tex = fract(q)*512.0;
    ivec2 i = ivec2(tex)%ivec2(512);
    ivec2 j = (i+ivec2(1))%ivec2(512);
    vec2 f = fract(tex);
    return mix(mix(texelFetch(patinaTex,i,0),texelFetch(patinaTex,ivec2(j.x,i.y),0),f.x),
               mix(texelFetch(patinaTex,ivec2(i.x,j.y),0),texelFetch(patinaTex,j,0),f.x),f.y);
}
float grill(vec2 p, float aa) {
    float beam = delta(p.y*0.75)-0.089;
    float pane = 0.829-abs(p.x);
    float crossed = min(delta((p.x+p.y)*3.0),delta((p.x-p.y)*3.0))-0.129;
    float edge = 1.0-smoothstep(0.813,0.879,abs(p.x));
    float glare = mix(smoothstep(-aa,aa,crossed),0.562,smoothstep(0.097,0.39,aa));
    float slat = (1.0-step(0.0,pane))*smoothstep(0.461,0.496,delta(p.y*7.5))*0.137;
    return (edge*glare+slat)*smoothstep(-0.39*aa,0.39*aa,beam);
}
float sunlight(vec3 p, float width) {
    vec2 q = p.xz+vec2(0.458,-0.231)*(5.38-p.y);
    float gap = 0.211+0.789*sq(sin(q.y*0.392699+0.31));
    return grill(q,width)*gap;
}
vec3 roof(vec3 p, float d) {
    vec2 q = p.xz;
    float wood = stucco(vec2(q.x*0.109,q.y*1.25)).a;
    float arch = smoothstep(0.036,0.053,delta(p.z*0.75));
    float fillet = 1.0-smoothstep(0.003,0.029,abs(abs(p.x)-0.917));
    vec3 cedar = vec3(0.097,0.061,0.037)*(0.17+wood*wood)*(0.49+arch*0.91+fillet*1.41);
    float bright = grill(q,0.019+0.0031*d);
    return mix(cedar,vec3(1.307,1.312,1.411)*(0.61+sunbeams),bright);
}
vec3 stone(vec3 p, vec3 normal, vec3 ray, float dist) {
    float x = abs(p.x);
    float bz = abs(wrapMod(p.z,4.0)-2.0);
    float height = max(0.0,p.y-2.398);
    vec2 u = vec2(p.z*0.5,p.y*0.5);
    if (abs(normal.x)<0.5) { u = vec2(x*0.5,p.y*0.5+0.25*bz); }
    vec4 base = stucco(u);
    u += 0.017*base.x*vec2(ray.z,ray.y);
    vec4 f = stucco(u);
    vec2 grad = vec2(stucco(u+vec2(0.002,0.0)).x,stucco(u+vec2(0.0,0.002)).x)-vec2(f.x);
    vec3 n = normalize(normal+vec3(grad.x,grad.y,grad.x)*3.08);
    float curve = length(vec2(bz+0.354,height))-1.711;
    float cut = abs(curve-0.191);
    float mould = abs(abs(p.y-2.389)-0.057);
    float joint = abs(atan(height,0.354+bz)*11.0);
    float ash = 1.0-smoothstep(0.009,0.034,cut);
    float sill = 1.0-smoothstep(0.002,0.021,mould);
    float grout = 0.0;
    if (height>0.016 && curve<0.19) { grout = 1.0-smoothstep(0.019,0.09,delta(joint)); }
    float broken = sat(f.y+0.39*ash+0.39*grout);
    vec3 terra = mix(vec3(0.341,0.157,0.104),vec3(0.669,0.386,0.281),f.a);
    terra = mix(terra,vec3(0.329,0.217,0.162),broken);
    float whitewash = 0.36+0.67*f.b+0.81*f.a-0.64*f.x;
    terra *= whitewash*(1.0-0.441*broken-0.16*grout);
    terra *= (1.0-0.648*sill)*(0.489+0.511*smoothstep(0.0,0.49,p.y));
    if (x>4.31 || p.y<0.237) { terra *= vec3(0.311,0.239,0.183)*(0.866+0.429*sin(81.0*p.y)); }
    float ambient = 1.0-0.88*smoothstep(2.63,3.928,x);
    float indirect = (0.197+0.483*sat(0.5-0.39*sign(p.x)*n.x+0.47*n.y))*ambient;
    vec3 light = vec3(0.517,0.483,0.539)*indirect;
    float edge = sat((p.y-0.37)*0.612);
    float pool = exp(-1.4*sq(bz-0.97)-sq(p.y-2.183))*ambient;
    light += vec3(0.591,0.269,0.094)*lanterns*pool;
    light += vec3(5.71,4.79,3.61)*sunlight(p,0.019+0.006*dist)*sat(dot(n,vec3(0.419,0.871,-0.229)))*sunbeams*edge;
    float dirt = 1.0-smoothstep(0.023,0.071,abs(curve-0.227));
    float fleck = hash21(ivec2(floor(fract(u)*641.0)));
    float mortar = 0.671+0.281*f.b+0.297*fleck;
    float wallAO = (0.61+0.39*smoothstep(0.0,0.267,abs(2.37-p.y)))*(1.0-0.39*dirt);
    vec3 ao = shadows(p,p.y);
    if (x<2.737) { wallAO *= ao.x; }
    if (x>2.627) { light += vec3(0.591,0.321,0.079)*lanterns*ao.z; }
    float chalk = 1.0-smoothstep(0.411,0.79,f.a+0.093*f.b);
    float groove = 1.0-smoothstep(0.0041,0.013,abs(f.a+0.013*f.b-0.519));
    float diff = 0.91+0.21*f.b-0.37*groove*chalk;
    vec3 striation = vec3(3.79,2.82,1.97)*sunbeams*max(0.0,-p.x-1.83);
    vec2 q = p.xz+vec2(0.731,-0.231)*(5.38-p.y);
    float upper = smoothstep(1.01,2.19,p.y)*(1.0-smoothstep(3.491,3.76,p.y));
    light += striation*upper*grill(q,0.091)*smoothstep(0.091,0.476,delta(q.y*0.25));
    return terra*light*mortar*wallAO*diff;
}
// A tarnished metal lobe with broad skylight, small sources and dark shop reflections.
vec3 alloy(vec3 p, vec3 n, vec3 ray, float seed, float ridge, float grate) {
    vec2 u = vec2(p.x*0.89+p.z*1.25,p.y*1.161);
    vec4 f = stucco(u);
    float polish = sat(0.34+0.57*brass-0.39*f.g-0.18*grate);
    vec3 nor = normalize(n+vec3(f.r-0.298,f.b-0.5,f.a-0.5)*(0.089+0.16*(1.0-polish)));
    vec3 r = reflect(ray,nor);
    vec3 hue = mix(vec3(0.731,0.342,0.086),vec3(0.821,0.584,0.229),seed);
    vec3 tint = mix(hue,vec3(0.221,0.147,0.091),sat(f.g*0.62+grate*0.67));
    float view = sat(-dot(nor,ray));
    float fres = sq(sq(1.0-view));
    vec3 col = tint*(0.027+0.291*sq(f.a)+0.051*ridge)*(0.271+0.69*sat(0.47+nor.y-0.31*sign(p.x)*nor.x));
    float up = sat(r.y);
    float strip = exp(-14.1*sq(r.x+0.307*sign(p.x)))*up;
    float refRoof = 0.473+0.527*sq(cos(23.11*r.z+0.785398*p.z));
    float lit = sat(dot(r,normalize(vec3(-0.188,0.628,-0.76))));
    float lit2 = sat(dot(r,normalize(vec3(-sign(p.x)*0.81,0.47,0.311))));
    float bounce = pow(lit,59.0)+0.81*pow(lit2,111.0);
    float shine = (strip*refRoof+sq(up)*0.076)*0.71+2.8*bounce;
    shine += 0.201*fres*(0.52+0.48*sin(19.1*r.y))+0.057*ridge;
    float band = pow(sat(dot(r,normalize(vec3(0.49,0.11,-0.794)))),249.0);
    shine += 2.1*band+0.671*pow(sat(1.0-abs(r.y-0.353)),29.0)*sq(cos(r.z*14.31));
    col += mix(tint,vec3(1.0,0.926,0.751),fres*0.64)*shine*polish;
    if (abs(p.x)>2.0 && p.y<3.11) {
        float incandescent = shadows(p,p.y).z;
        col += vec3(0.981,0.381,0.069)*incandescent*(0.093+0.961*pow(sat(r.y),6.11))*lanterns;
    }
    float reflectedSun = sunlight(p,0.073)*sat(dot(nor,vec3(0.417,0.873,-0.217)));
    return col*(0.36+0.73*brass)*(0.537+0.431*lanterns+0.39*f.b+1.69*sunbeams*reflectedSun);
}

vec3 finishMetal(vec3 p, vec3 normal, vec3 ray, vec3 local, float seed, int kind, float dist) {
    vec3 n = normal;
    float engraving = 0.0;
    float ridge = 0.0;
    float occlusion = 1.0;
    if (kind==2) {
        float wood = stucco(vec2(p.y*5.13,p.x*0.317+p.z*0.25)).a;
        float bead = sq(sin(119.0*p.y));
        return vec3(0.091,0.041,0.017)*(0.18+0.811*wood+0.34*bead)*(0.283+0.571*sat(n.y+0.51));
    }
    if (kind==8) {
        return vec3(0.031,0.019,0.014)*(0.497+0.914*sq(sin(123.0*p.y)));
    }
    if (kind==3 || kind==4) {
        vec2 w = local.zy;
        if (kind==4) { w = local.xy; }
        float r = length(w);
        float a = atan(w.y,w.x+0.000001);
        float phi = a*12.0;
        float star = abs(sin(phi*0.5));
        float flower = r*8.36+0.63*star;
        float teeth = abs(sin(2.0*phi));
        float grooves = sin(56.0*r+1.341*cos(phi));
        float rim = smoothstep(0.818,0.863,r);
        ridge = 0.59*sq(sin(46.0*r+0.741*star));
        engraving = 1.0-smoothstep(0.016,0.149,delta(flower));
        engraving += 0.461*(1.0-rim)*smoothstep(0.471,0.876,teeth)+0.281*abs(grooves);
        if (r>0.788) { engraving = 0.49+0.461*sin(79.0*r+0.691*teeth); }
        vec3 bend = vec3(0.0,w.y,w.x);
        if (kind==4) { bend = vec3(w,0.0); }
        float convex = 0.438*r+0.411*sin(36.13*r)+0.118*grooves;
        vec3 face = vec3(sign(normal.x),0.0,0.0);
        if (kind==4) { face = vec3(0.0,0.0,sign(normal.z)); }
        n = normalize(mix(face-bend*convex,normal,smoothstep(0.811,0.98,r)));
        occlusion = (0.73+0.27*star)*(0.821+0.179*sat(0.5+local.y));
    } else if (kind==1) {
        float angle = atan(local.z,local.x+0.000001);
        float h = local.y;
        ridge = smoothstep(0.71,0.89,cos(21.17*h));
        engraving = 1.0-smoothstep(0.039,0.261,delta(6.72*h+0.411*sin(13.0*angle)));
        n = normalize(normal+vec3(0.0,0.097*sin(h*39.1),0.0));
        occlusion = 0.27+0.731*smoothstep(-1.0,-0.247,h);
    }
    vec3 col = alloy(p,n,ray,seed,ridge,sat(engraving))*occlusion;
    if (kind>=5) {
        float az = atan(local.z,local.x+0.000001);
        float y = local.y;
        float h = abs(y);
        float lampLight = 0.212+1.011*lanterns;
        float light = lampLight*(0.921+0.079*sin(2.0*TAU*fract(time)+seed*TAU));
        float holes = 0.0;
        float limit = smoothstep(0.047,0.089,h)*(1.0-smoothstep(0.731,0.807,h));
        if (kind==5) {
            float weave = cos(16.0*az)*sin(21.16*y);
            float lace = abs(weave+0.33*cos(8.0*az-11.41*y));
            float openwork = smoothstep(0.717,0.919,lace);
            holes = mix(openwork,0.164,smoothstep(7.0,21.0,dist))*limit;
            col *= (0.391+0.43*limit+0.283*sq(sin(27.41*y)));
        }
        if (kind==6) {
            float bar = delta(az*0.95492966);
            float pane = smoothstep(0.013,0.091,0.614-h)*smoothstep(0.051,0.111,0.5-bar);
            float muntin = 1.0-smoothstep(0.061,0.126,abs(bar*3.0-abs(y)*1.31));
            holes = 0.739*pane*(1.0-0.79*muntin)*(0.42+0.58*sq(cos(y*3.27)));
            if (h>0.631 && h<0.891) { holes = 0.68*smoothstep(0.41,0.73,sin(39.0*az)); }
        }
        if (kind==7) {
            float a = atan(local.y,local.x+0.000001);
            float radius = length(local.xy);
            float seam = smoothstep(0.094,0.183,abs(sin(4.0*a)));
            holes = seam*(0.21+0.386*sq(cos(21.0*radius)))*smoothstep(0.091,0.27,radius);
        }
        float brightness = sat(0.36-0.621*dot(normal,ray));
        col += vec3(1.637,0.817,0.23)*light*(0.021*brightness+holes)*(0.337+0.67*brightness);
    }
    if (kind==5 || kind==6) {
        float border = abs(local.y);
        float band = exp(-sq((border-0.741)*34.0))+exp(-sq((border-0.081)*49.0));
        col += vec3(0.363,0.199,0.041)*band*brass;
        float lens = pow(sat(-dot(normal,ray)),9.0);
        col += vec3(0.496,0.219,0.031)*lens*lanterns;
    }
    return col;
}

// Which piece of the stock the search met. -1 is nothing, -2 the open roof, -3
// plaster and -4 the wood under the roof.
int best = -1;
vec4 market(vec3 eye, vec3 rd, float limit, bool mirror, float anchor, float advance) {
    float depth = limit;
    best = -1;
    vec3 normal = vec3(0.0);
    if (rd.y>0.001) {
        float d = (5.38-eye.y)/rd.y;
        if (d<depth) { depth = d; best = -2; }
    }
    vec4 wall = vault(eye,rd,depth);
    if (wall.w<depth) { normal = wall.xyz; depth = wall.w; best = -3; }
    vec4 plinth = trim(eye,rd,depth,sign(rd.x));
    if (eye.x*sign(rd.x)<-2.496) {
        vec4 jamb = trim(eye,rd,plinth.w,-sign(rd.x));
        if (jamb.w<plinth.w) { plinth = jamb; }
    }
    if (plinth.w<depth) { normal = plinth.xyz; depth = plinth.w; best = -3; }
    vec4 beam = rafters(eye,rd,depth);
    if (beam.w<depth) { normal = beam.xyz; depth = beam.w; best = -4; }
    float axial = max(abs(rd.z),0.0000001);
    vec2 slope = rd.xy/axial;
    ivec2 tile = clamp(ivec2(floor(slope*24.0))+ivec2(32,20),ivec2(0),ivec2(63,39));
    int bound = 2;
    if (mirror) { tile.y += 40; bound = 3; }
    int section = 0;
    if (rd.z<0.0) { tile.y += 80; section = 2304; }
    uint groups = uint(texelFetch(listTex,tile,0).x);
    for (int g = resolution.x<0.0 ? 1 : 0; g<24; g++) {
        if (groups==0u) { break; }
        uint on = groups&1u;
        groups = groups>>1u;
        if (on==0u) { continue; }
        float reach = 0.0;
        if (rigChanged()) { reach = 0.25; }
        float front = 4.0*float(g/2)-wrapMod(anchor-reach,4.0)-reach-0.43;
        if (rd.z<0.0) { front = 4.0*float(g/2)+wrapMod(anchor+reach,4.0)-reach-4.43; }
        if (front>(depth+advance)*axial) { break; }
        vec4 masks = texelFetch(gridTex,tile+ivec2(64*g,0),0);
        for (int c = 0; c<4; c++) {
            uint bits = uint(masks[c]);
            for (int k = resolution.x<0.0 ? 1 : 0; k<24; k++) {
                if (bits==0u) { break; }
                uint low = bits&(0u-bits);
                int j = int(floatBitsToUint(float(low))>>23u)-127;
                bits = bits&(bits-1u);
                int index = section+g*96+c*24+j;
                vec4 bounds = texelFetch(stockTex,stockCell(bound,index),0);
                if (slope.x<bounds.x || slope.x>bounds.z || slope.y<bounds.y || slope.y>bounds.w) { continue; }
                vec4 pos = texelFetch(stockTex,stockCell(0,index),0);
                vec4 scale = texelFetch(stockTex,stockCell(1,index),0);
                vec3 r = scale.xyz;
                vec3 q = eye-pos.xyz;
                int kind = int(pos.w);
                vec4 hit = vec4(0.0,0.0,0.0,91.0);
                if (kind==2 || kind==8) { hit = woodBlock(q,rd,r); }
                else if (kind==1) { hit = vessel(q,rd,r,scale.w); }
                else if (kind==3) {
                    float tilt = 0.037;
                    if (pos.y<0.61) { tilt = 0.281; }
                    tilt *= sign(pos.x);
                    vec3 skew = vec3(tilt,0.0,0.0);
                    hit = oval(q-skew*q.y,rd-skew*rd.y,r);
                    if (hit.w<depth) {
                        hit.y -= hit.x*tilt;
                        hit = vec4(normalize(hit.xyz),hit.w);
                    }
                }
                else if (kind==4) { hit = oval(q,rd,r); }
                else { hit = lampHull(q,rd,r,kind); }
                if (hit.w>0.01 && hit.w<depth) { best = index; depth = hit.w; normal = hit.xyz; }
            }
        }
    }
    return vec4(normal,depth);
}
// What the search met: the wood of the roof, the plaster, the open roof or the wares.
vec3 wares(vec3 eye, vec3 rd, vec4 found) {
    vec3 normal = found.xyz;
    float depth = found.w;
    vec3 p = eye+rd*depth;
    vec3 col = vec3(0.026,0.017,0.013);
    if (best==-4) {
        float grain = stucco(vec2(p.x*0.46+p.z*0.25,p.y*7.14)).z;
        col = vec3(0.176,0.087,0.046)*(0.151+0.89*grain)*(0.269+0.719*abs(normal.z));
        col += vec3(0.113,0.079,0.037)*sq(1.0-sat(-dot(normal,rd)))*grain;
    }
    if (best==-3) { col = stone(p,normal,rd,depth); }
    if (best==-2) { col = roof(p,depth); }
    if (best>=0) {
        vec4 pos = texelFetch(stockTex,stockCell(0,best),0);
        vec4 scale = texelFetch(stockTex,stockCell(1,best),0);
        vec3 local = (p-pos.xyz)/scale.xyz;
        col = finishMetal(p,normal,rd,local,scale.w,int(pos.w),depth);
    }
    return col;
}

// The two random numbers of the tile at a place.
vec2 tileChip(vec3 p, vec4 f) {
    vec2 xz = p.xz+vec2(0.0147*f.x,0.0123*f.y);
    vec2 tile = floor(vec2(xz.x+xz.y,xz.y-xz.x)*6.5);
    tile = tile-vec2(156.0)*floor(tile/156.0);
    return vec2(hash21(ivec2(tile)),hash21(ivec2(tile+vec2(11.0,39.0))));
}
// The ray that a tile of the floor throws back, bent by its patina and its own tilt.
vec3 tileBounce(vec3 rd, vec3 p) {
    vec4 f = stucco(p.xz);
    vec2 chip = tileChip(p,f);
    vec2 lobe = 0.0091*(chip-vec2(0.5))+0.043*(f.zw-vec2(0.5));
    return normalize(vec3(rd.x+lobe.x,-rd.y+lobe.y,rd.z));
}
vec3 zellige(vec3 eye, vec3 rd, vec3 p, vec3 bounce, vec3 image) {
    vec4 f = stucco(p.xz);
    vec2 xz = p.xz+vec2(0.0147*f.x,0.0123*f.y);
    vec2 q = vec2(xz.x+xz.y,xz.y-xz.x)*6.5;
    vec2 chip = tileChip(p,f);
    float a = chip.x;
    float b = chip.y;
    float edge = min(delta(q.x),delta(q.y));
    float grout = 1.0-smoothstep(0.009,0.071,edge);
    vec3 ceramic = mix(vec3(0.081,0.174,0.163),vec3(0.283,0.356,0.316),a);
    if (b>0.789) { ceramic = vec3(0.296,0.234,0.153)*(0.639+0.361*a); }
    ceramic = mix(ceramic,vec3(0.184,0.164,0.133),grout*0.746);
    float foot = abs(wrapMod(p.z,4.0)-2.0);
    float shadow = 1.0-smoothstep(1.361+0.211*foot,2.271,abs(p.x))*0.921;
    shadow *= shadows(p,abs(p.x)).y;
    float along = 1.0;
    if (rd.z<0.0) { along = -1.0; }
    float sunPatch = sunlight(p,0.031+0.0091*abs(p.z-eye.z))*sunbeams;
    vec3 light = vec3(0.683,0.594,0.515)*(0.71+0.53*f.a)+vec3(11.91,9.87,7.61)*sunPatch;
    vec3 color = ceramic*light*shadow*(0.68+0.63*f.b-0.23*grout);
    float glint = 0.0;
    float dz = abs(p.z-eye.z);
    for (int k = 0; k<3; k++) {
        float z = 4.0*floor((p.z+min(along,0.0)*3.0)/4.0)+along*float(k)*4.0+3.0;
        vec3 d = vec3(0.0,3.54,z)-p;
        glint += pow(sat(dot(normalize(d),bounce)),74.0)*smoothstep(0.0,1.0,along*d.z)*(1.0-smoothstep(5.9,10.9,along*d.z));
    }
    float row = 4.0*floor((p.z+min(along,0.0)*2.21)/4.0);
    for (int j = 0; j<3; j++) {
        float z = row+along*4.0*float(j)+2.21;
        vec3 d = vec3(sign(p.x)*1.18,3.81,z)-p;
        glint += 0.91*pow(sat(dot(normalize(d),bounce)),131.0)*smoothstep(0.0,1.0,along*d.z)*(1.0-smoothstep(6.3,10.2,along*d.z));
    }
    vec3 radiance = image*(0.69+0.49*f.b)+vec3(1.73,0.835,0.156)*glint*lanterns;
    float fresnel = 0.209+0.593*sq(1.0+rd.y);
    return mix(color,radiance,fresnel*(0.13+0.86*glaze)*(1.0-grout*0.86)*shadow*(1.0-smoothstep(11.3,29.0,dz)));
}
// The detailed stalls give way to a deep perspective arcade beyond them.
vec3 endArcade(vec3 eye, vec3 rd, float sun) {
    float wall = (2.64-eye.x*sign(rd.x))/max(0.0001,abs(rd.x));
    float ground = eye.y/max(-rd.y,0.0001);
    float ceiling = (5.38-eye.y)/max(rd.y,0.0001);
    float d = min(wall,min(ground,ceiling));
    vec3 p = eye+rd*min(128.0,d);
    float bay = abs(wrapMod(p.z,4.0)-2.0);
    float arch = length(vec2(bay+0.354,max(0.0,p.y-2.398)))-1.711;
    vec3 town = vec3(0.067,0.037,0.022)*(0.51+0.761*smoothstep(-0.23,0.061,arch));
    float lamp = exp(-sq((bay-1.09)*5.7)-sq((p.y-2.16)*6.91));
    town += vec3(0.627,0.283,0.089)*lamp;
    if (d==ground) { town = vec3(0.129,0.097,0.081)*(0.94+0.279*cos(3.14159*p.z)); }
    if (d==ceiling) { town = vec3(0.193,0.153,0.106)*(1.0-0.76*smoothstep(0.31,1.21,abs(p.x))); }
    town = mix(town,vec3(0.031,0.017,0.012),smoothstep(42.0,104.0,d));
    for (int j = 6; j>=0; j--) {
        float along = 1.0;
        if (rd.z<0.0) { along = -1.0; }
        float z = (floor(along*eye.z/8.0)+6.0+float(j))*8.0*along;
        float t = (z-eye.z)*along/max(abs(rd.z),0.0000001);
        if (t>=d) { continue; }
        vec2 uv = eye.xy+rd.xy*t;
        float x = abs(uv.x);
        float radius = length(vec2(x+0.429,max(uv.y-1.798,0.0)));
        vec3 facade = vec3(0.116,0.061,0.033)*(0.39+0.51*smoothstep(2.11,2.36,radius));
        float lampD = length(vec2(x-2.071,uv.y-2.07));
        facade += vec3(1.31,0.639,0.206)*(0.217*exp(-4.1*lampD)+1.0-smoothstep(0.067,0.161,lampD));
        town = mix(town,facade,smoothstep(2.029,2.091,radius)*smoothstep(42.0,51.0,t)*(1.0-smoothstep(78.0,88.0,t)));
    }
    return town+sun*vec3(0.99,1.07,1.19);
}
// Stratify within the slab of air crossed by light from the roof.
// Shadow frequencies beyond a step footprint converge on the open area.
vec3 shafts(vec3 eye, vec3 rd, vec3 col, float depth, float jitter) {
    float t = TAU*fract(time);
    float x0 = eye.x+(5.38-eye.y)*0.458;
    float xSlope = rd.x-0.458*rd.y;
    float start = 0.0;
    float last = min(27.0,depth);
    if (abs(xSlope)>0.0001) {
        float t0 = (-0.86-x0)/xSlope;
        float t1 = (0.86-x0)/xSlope;
        start = max(0.0,min(t0,t1));
        last = min(last,max(t0,t1));
    }
    float energy = 0.0;
    if (last>start) {
        float ds = (last-start)/32.0;
        float aa = 0.023+0.061*ds;
        float blur = smoothstep(0.083,0.561,ds*abs(rd.z));
        for (int j = 0; j<32; j++) {
            float d = start+(float(j)+jitter)*ds;
            vec3 p = eye+rd*d;
            float x = p.x+(5.38-p.y)*0.458;
            float z = p.z-(5.38-p.y)*0.231;
            float sheet = 0.41+0.59*sq(sin(2.513*p.y+2.35619449*z+t*2.0+sin(7.17*x-t)));
            float bay = sq(0.5+0.5*cos(0.78539816*z-1.31));
            float mask = mix(smoothstep(0.066,0.19,delta(0.75*z)),0.77,blur);
            float strips = 0.061+0.961*smoothstep(0.369-aa,0.369+aa,delta(x*3.11));
            float shaft = (0.067+0.933*bay)*mask*strips*(1.0-smoothstep(0.71,0.859,abs(x)));
            float limit = smoothstep(0.0,0.67,p.y)*(1.0-smoothstep(4.41,5.38,p.y));
            energy += shaft*sheet*ds*limit*(1.0-smoothstep(17.0,27.0,d));
        }
    }
    float fog = 1.0-exp(-depth*(0.0053+0.016*incense));
    vec3 haze = mix(vec3(0.143,0.113,0.119),vec3(0.061,0.042,0.032),smoothstep(16.0,41.0,depth));
    vec3 base = mix(col,haze,fog);
    float dir = smoothstep(-0.719,-0.051,rd.x);
    float sun = energy*(0.08+0.371*incense)*sunbeams*(0.089+0.54*dir);
    base += vec3(0.991,1.074,1.19)*sun;
    if (depth>32.0) { base = mix(base,endArcade(eye,rd,sun),smoothstep(32.0,42.0,depth)); }
    return base;
}
// World-space illuminated motes drift with the smoke. Coarser flecks
// are brighter in the nearest shafts, then disappear into the haze.
vec3 motes(vec3 eye, vec3 rd, float depth) {
    float t = TAU*fract(time);
    float sum = 0.0;
    for (int j = 0; j<9; j++) {
        float along = 1.0;
        if (rd.z<0.0) { along = -1.0; }
        float k = floor(eye.z/1.5)+along*float(j);
        float z = (k+0.5)*1.5;
        float d = (z-eye.z)*along/max(abs(rd.z),0.0000001);
        if (d>depth || d<=0.33) { continue; }
        vec3 p = eye+d*rd;
        float x = p.x+(5.38-p.y)*0.458;
        if (abs(x)>1.41) { continue; }
        float seed = wrapMod(k,16.0);
        vec2 drift = vec2(0.391*sin(t+seed),0.291*cos(2.0*t-3.11*seed));
        vec2 u = 2.79*p.xy+drift+vec2(seed*169.0);
        vec2 i = floor(u);
        float a = hash21(ivec2(i));
        vec2 r = fract(u)-vec2(0.5)-(vec2(a,hash21(ivec2(i+vec2(13.0))))-vec2(0.5))*0.751;
        r += vec2(0.046*cos(t+21.0*a),0.096*sin(t*2.0+79.4*a));
        float glow = 1.0-smoothstep(0.391,1.41,abs(x));
        float radius = 0.0033+0.00179*d+0.012*sq(a);
        float fall = smoothstep(0.33,1.27,d)*(1.0-smoothstep(8.61,12.0,d))*smoothstep(0.0,0.17,depth-d);
        sum += exp(-dot(r,r)/sq(radius))*fall*glow*sq(a)*(0.51+0.49*cos(3.0*t+a*23.481));
    }
    return vec3(1.91,1.641,1.137)*sum*sunbeams*incense;
}
vec4 draw(vec2 uv) {
    vec3 eye = walkEye();
    vec3 fwd = normalize(vec3(-0.75*eye.x,3.226+(altitude-0.5)*0.25-eye.y,18.0));
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    // Build the view and its mirror from one point in the aisle.
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,4.8);
        eye.z = wrapMod(eye.z,PERIOD_Z);
    }
    vec2 plane = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    vec3 rd = normalize(fwd*0.901+right*plane.x+up*plane.y);
    if (rigChanged()) {
        rd = rigDirection(normalize(fwd*0.901+rigFov()*(right*plane.x+up*plane.y)),right,up,fwd);
    }
    // The stock atlas projects from the camera. Move the start of
    // each visible segment independently, keeping those projections.
    float anchor = eye.z;
    float advance = 0.0;
    if (rigChanged() && !indoors(eye)) {
        vec2 inv = (2.0*step(vec2(0.0),rd.xy)-vec2(1.0))/max(abs(rd.xy),vec2(0.0000001));
        vec2 first = (vec2(-2.64,0.0)-eye.xy)*inv;
        vec2 last = (vec2(2.64,5.38)-eye.xy)*inv;
        vec2 nearT = min(first,last);
        vec2 farT = max(first,last);
        advance = max(0.0,max(nearT.x,nearT.y));
        if (advance>=min(farT.x,farT.y)) { advance = 1.0e7; }
        advance = shopEntry(eye,rd,inv,advance)+0.0002;
        if (advance>=1.0e7 || !indoors(eye+rd*advance)) { return vec4(0.010,0.005,0.002,1.0); }
        eye = eye+rd*advance;
    }
    float floorT = eye.y/max(-rd.y,0.0001);
    if (advance>0.0 && rd.y>=0.0) { floorT = 43.0; }
    // First the view, then from the floor what its tiles mirror. One call searches
    // both, and one shades what is seen last. Direct3D would write out a loop whose
    // length it knows.
    vec3 start = eye;
    vec3 way = rd;
    vec4 found = vec4(0.0);
    float limit = min(floorT,42.0);
    float depth = 0.0;
    bool tiled = false;
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        if (i==1) {
            tiled = floorT<=depth;
            if (!tiled) { break; }
            start = vec3(eye.x,-eye.y,eye.z);
            way = tileBounce(rd,eye+rd*floorT);
            limit = 34.0;
        }
        found = market(start,way,limit,i==1,anchor,advance);
        if (i==0) { depth = found.w; }
    }
    vec3 color = wares(start,way,found);
    if (tiled) { color = zellige(eye,rd,eye+rd*floorT,way,color); }
    return vec4(motes(eye,rd,depth)+shafts(eye,rd,color,depth,hash21(ivec2(floor(uv*resolution)))),1.0);
}

void main() { fragColor = draw(v_texCoord); }
