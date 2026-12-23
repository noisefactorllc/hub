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
uniform float sunlight;
uniform float ripples;
uniform float mist;
uniform float motes;
uniform float focus;
uniform sampler2D wavesTex;
uniform sampler2D reliefTex;
uniform highp sampler2D lightTex;
uniform highp sampler2D faceTex;
in vec2 v_texCoord;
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
    // The four corners at once. Direct3D copies this into every place that calls it.
    vec2 j = i+vec2(1.0);
    uvec4 h = (uvec4(ivec4(vec4(i.x,j.x,i.x,j.x)))*1597334677u) ^ (uvec4(ivec4(vec4(i.y,i.y,j.y,j.y)))*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    vec4 v = vec4(h ^ (h >> 16u)) * 2.32830643654e-10;
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float phase() { return 6.28318531*fract(time); }
float repeatAt(float x,float period) { return x-period*floor(x/period); }
float centerAt(float x,float period) { return x-period*floor(x/period+0.5); }

float lane(float z) { return repeatAt(z,16.2); }
float course(float z) { return centerAt(z+0.79,5.4); }

vec3 camera(float t) {
    float heave = 0.045 * sin(2.0 * t + 0.4);
    return vec3(0.69 * (travel - 0.5), 1.387 + 0.42 * (altitude - 0.5) + heave, 2.2 * (approach - 0.5));
}

vec3 viewRay(vec2 uv, float t) {
    vec2 film = (uv - vec2(0.5)) * resolution / min(resolution.y, resolution.x * 1.24);
    film = turn(film, 0.010 * cos(t + 0.2));
    vec2 yz = turn(vec2(film.y, 0.821), -(0.101 - 0.03 * (altitude - 0.5)));
    vec2 xz = turn(vec2(film.x, yz.y), -0.07 * (travel - 0.5));
    return normalize(vec3(xz.x, yz.x, xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station(float t) {
    vec3 eye = camera(t);
    if (rigChanged()) {
        mat3 axes = level(viewRay(vec2(0.5),t));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.5);
    }
    return eye;
}
vec3 gaze(vec2 uv, float t) {
    if (!rigChanged()) { return viewRay(uv,t); }
    mat3 axes = level(viewRay(vec2(0.5),t));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5),t),axes[0],axes[1],axes[2]);
}

// 0 in the original shot, 1 after the first degrees of a turn.
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
// How far an eye has left the canal, upward or through the walls.
float outside(vec3 eye) {
    if (!rigChanged()) { return 0.0; }
    return leaving()*max(smoothstep(3.6,9.0,eye.y),smoothstep(3.2,5.6,abs(eye.x)));
}
// A high eye sees farther along the canal.
float sight(vec3 eye) {
    if (!rigChanged()) { return 1.0; }
    return 1.0+0.07*max(0.0,eye.y-4.0);
}

float scroll() { return 1.119+16.2*fract(time); }
float spanZ() { return scroll()+22.4-1.93*(approach-0.5); }
vec3 sunDirVec() {
    return normalize(vec3(-0.633,0.129+0.101*sunlight,0.829));
}

vec4 mineral(vec2 q) {
    vec2 pos = fract(q)*768.0-vec2(0.5);
    ivec2 a = (ivec2(floor(pos))+ivec2(768))%ivec2(768);
    ivec2 b = (a+ivec2(1))%ivec2(768);
    vec2 w = fract(pos);
    vec4 l = mix(texelFetch(reliefTex,a,0),texelFetch(reliefTex,ivec2(b.x,a.y),0),w.x);
    vec4 r = mix(texelFetch(reliefTex,ivec2(a.x,b.y),0),texelFetch(reliefTex,b,0),w.x);
    return mix(l,r,w.y);
}

// Each primitive returns ray distance, material, local face and object key.
vec3 safeInv(vec3 ray) {
    return (step(vec3(0.0),ray)*2.0-vec3(1.0))/max(abs(ray),vec3(0.0000001));
}
vec3 slabs(vec3 o,vec3 inv,vec3 center,vec3 radii) {
    vec3 mid = (center-o)*inv;
    vec3 ext = abs(inv)*radii;
    vec3 a = mid-ext;
    vec3 b = mid+ext;
    float lo = max(a.x,max(a.y,a.z));
    float side = 1.0-2.0*step(0.0,inv.x);
    if (lo==a.y) { side = 2.0-4.0*step(0.0,inv.y); }
    if (lo==a.z) { side = 3.0-6.0*step(0.0,inv.z); }
    return vec3(lo,min(b.x,min(b.y,b.z)),side);
}
vec4 box(vec3 o,vec3 inv,vec3 center,vec3 radii,float mat,float key,vec4 hit) {
    vec3 band = slabs(o,inv,center,radii);
    if (band.x>0.00001 && band.x<min(band.y,hit.x)) { return vec4(band.x,mat,band.z,key); }
    return hit;
}
vec3 norm(float face) {
    float side = step(0.0,face)*2.0-1.0;
    if (abs(face)==1.0) { return vec3(side,0.0,0.0); }
    if (abs(face)==2.0) { return vec3(0.0,side,0.0); }
    return vec3(0.0,0.0,side);
}
vec2 ellipse(vec3 local, vec3 rd, vec3 radii) {
    vec3 o = local/radii;
    vec3 d = rd/radii;
    float k = dot(d,d);
    float a = -dot(d,o)/k;
    vec3 p = o+d*a;
    float det = (1.0-dot(p,p))/k;
    if (det<=0.0) { return vec2(129.0,-1.0); }
    float r = sqrt(det);
    return vec2(a-r,a+r);
}
// Trace the actual ripple mesh on a periodic grid. The vertical bracket
// bounds the crest, so steep rays traverse very few cells.
vec3 water(vec3 eye, vec3 rd) {
    float miss = 129.0;
    if (rigChanged()) { miss = 10000.0; }
    if (rd.y>=-0.017) { return vec3(miss,0.0,0.0); }
    vec2 g = eye.xz*vec2(16.0,31.60493827)+vec2(128.0,0.0);
    vec2 v = rd.xz*vec2(16.0,31.60493827);
    vec2 dir = step(vec2(0.0),v);
    vec2 inv = (2.0*dir-vec2(1.0))/max(abs(v),vec2(0.0000001));
    float height = 0.02913*(0.089+0.574*ripples);
    float enter = (eye.y-height)/(-rd.y);
    float endT = min(79.0*sight(eye),(eye.y+height)/(-rd.y));
    if (rigChanged()) { enter = max(0.0,enter); }
    for (int k = 0; k<81; k++) {
        if (enter>=endT) { break; }
        vec2 tile = floor(g+v*(enter+0.000013));
        if ((tile.x<0.0 || tile.x>=256.0) && !rigChanged()) { break; }
        vec2 leave = (tile+dir-g)*inv;
        float next = min(leave.x,leave.y);
        ivec2 i = ivec2(int(clamp(tile.x,0.0,255.0)),int(repeatAt(tile.y,512.0)));
        ivec2 j = ivec2(i.x,int(repeatAt(tile.y+1.0,512.0)));
        vec3 a = texelFetch(wavesTex,i,0).xyz;
        vec3 b = texelFetch(wavesTex,i+ivec2(1,0),0).xyz;
        vec3 c = texelFetch(wavesTex,j,0).xyz;
        vec3 d = texelFetch(wavesTex,j+ivec2(1,0),0).xyz;
        vec2 u = g+v*enter-tile;
        float mixed = a.x-b.x-c.x+d.x;
        vec2 slope = vec2(b.x-a.x,c.x-a.x);
        float gap = eye.y+rd.y*enter-a.x-dot(u,slope)-mixed*u.x*u.y;
        float speed = rd.y-dot(v,slope)-mixed*dot(u,v.yx);
        float det = sq(speed)+4.0*mixed*v.x*v.y*gap;
        if (det>=0.0 || gap<=0.0) {
            float stepT = max(0.0,2.0*gap)/max(0.00000001,sqrt(max(0.0,det))-speed);
            if (enter+stepT<=next) {
                vec2 h = u+v*stepT;
                vec2 n = mix(mix(a.yz,b.yz,h.x),mix(c.yz,d.yz,h.x),h.y);
                return vec3(enter+stepT,n);
            }
        }
        enter = max(enter+0.000012,next);
    }
    return vec3(miss,0.0,0.0);
}
// Carve the spring and the semicircular vault as one convex opening.
// Work in the wall frame. The same exit solve handles either arcade,
// both tiers and the return bridge beyond the colonnade.
vec4 barrel(vec3 o,vec3 v,vec3 inv,vec3 front,float crossSpan,vec4 hit) {
    float nearT = max(front.x,0.0);
    float farT = min(front.y,hit.x);
    if (nearT>=farT) { return hit; }
    vec3 p = o+nearT*v;
    float high = step(5.037,p.y);
    float halfGap = mix(1.891,0.933,high);
    float spring = mix(2.337,6.244,high);
    float along = p.z+0.79-2.7+1.35*high;
    float width = mix(5.4,2.7,high);
    if (crossSpan>0.0) {
        halfGap = mix(2.863,0.897,high);
        spring = mix(1.397,6.013,high);
        along = p.z;
    }
    float dz = centerAt(along,width);
    if (crossSpan>0.0 && high==0.0) { dz = along; }
    float centre = p.z-dz;
    vec2 q = vec2(dz,p.y-spring);
    vec2 edge = vec2(q.x,max(0.0,q.y));
    if (dot(edge,edge)>=sq(halfGap) || (high>0.0 && p.y<5.351)) {
        return vec4(nearT,1.0+crossSpan,front.z,high);
    }
    float leave = (halfGap*(2.0*step(0.0,v.z)-1.0)-dz)*inv.z;
    float face = -3.0+6.0*step(v.z,0.0);
    if (v.y*leave+q.y>0.0 || q.y>0.0) {
        float a = max(0.00000001,dot(v.zy,v.zy));
        float b = dot(q,v.zy);
        float c = dot(q,q)-halfGap*halfGap;
        float root = (-b+sqrt(max(0.0,b*b-a*c)))/a;
        if (q.y+v.y*root>=0.0) { leave = root; face = 4.0; }
    }
    if (high>0.0 && v.y<0.0 && p.y+v.y*leave<5.351) {
        leave = (5.351-p.y)*inv.y;
        face = 2.0;
    }
    if (nearT+leave<farT) { return vec4(nearT+leave,3.0+crossSpan,face,centre); }
    return hit;
}

// At the splash line use a rounded plinth cut by veins of soft stone.
// Trace the eroded boundary only while inside its enclosing block.
float toe(vec3 q) {
    vec3 a = abs(q)-vec3(0.821,0.163,0.863);
    vec2 u = q.xz+vec2(0.711,0.473)*q.y;
    float coarse = noise2(u*7.13);
    float chips = noise2(u*31.77+vec2(q.y*17.31));
    float r = 0.059+0.091*(coarse-0.5)+0.033*(chips-0.5);
    float stain = length(max(a,vec3(0.0)))+min(0.0,max(a.x,max(a.y,a.z)));
    return stain-max(0.011,r);
}

vec4 foot(vec3 o,vec3 v,vec3 inv,float z,vec4 prior) {
    vec3 local = o-vec3(3.851,0.053,z);
    vec3 fit = slabs(local,inv,vec3(0.0),vec3(0.948,0.291,0.992));
    float d = max(fit.x,0.0);
    float last = min(fit.y,prior.x);
    for (int i = 0; i<64; i++) {
        if (d>=last) { break; }
        float gap = toe(local+d*v);
        if (gap<0.002) { return vec4(d,9.0,fit.z,z); }
        d += gap*0.627;
    }
    return prior;
}

vec3 toeNormal(vec3 point) {
    vec3 h = vec3(0.0067,0.0,0.0);
    vec3 slope = vec3(toe(point+h.xyy)-toe(point-h.xyy),
                      toe(point+h.yxy)-toe(point-h.yxy),
                      toe(point+h.yyx)-toe(point-h.yyx));
    return slope/max(0.00001,length(slope));
}

vec4 pier(vec3 o,vec3 v,vec3 inv,float z,vec4 old) {
    vec3 fit = slabs(o,inv,vec3(3.851,1.063,z),vec3(0.951,1.639,0.997));
    if (fit.x>=min(old.x,fit.y) || fit.y<=0.0) { return old; }
    vec4 hit = box(o,inv,vec3(3.893,0.997,z),vec3(0.738,1.182,0.844),5.0,z,old);
    hit = foot(o,v,inv,z,hit);
    hit = box(o,inv,vec3(3.862,2.123,z),vec3(0.741,0.067,0.909),6.0,z,hit);
    hit = box(o,inv,vec3(3.842,2.239,z),vec3(0.881,0.057,0.971),6.0,z,hit);
    // Project the sloping cap planes onto the side and front faces.
    vec3 c = o-vec3(2.961,2.296,z);
    vec3 n = vec3(c.x-1.85*c.y,0.971-c.z-0.709*c.y,0.971+c.z-0.709*c.y);
    vec3 speed = vec3(v.x-1.85*v.y,-v.z-0.709*v.y,v.z-0.709*v.y);
    vec3 roots = -n*safeInv(speed);
    vec3 nearD = mix(vec3(-131.0),roots,step(vec3(0.0),speed));
    float entry = max(max(nearD.x,nearD.y),nearD.z);
    vec3 u = c+entry*v;
    if (entry>0.0 && entry<hit.x && u.y>=0.0 && u.y<=0.394 && u.x<1.761 && min(u.x-u.y*1.85,0.971-abs(u.z)-0.709*u.y)>=-0.000024) {
        float face = 5.0;
        if (entry==nearD.y) { face = 6.0; }
        if (entry==nearD.z) { face = -6.0; }
        hit = vec4(entry,6.0,face,z);
    }
    return hit;
}
// One arcade, its piers and its cornices, in the frame of that wall.
vec4 flank(vec3 o,vec3 v,vec3 inv,vec2 run,vec4 old) {
    vec4 hit = old;
    float start = min((2.893-o.x)*inv.x,(4.803-o.x)*inv.x);
    if (start>=hit.x) { return hit; }
    vec3 wall = slabs(o,inv,vec3(4.081,3.671,run.x),vec3(0.641,3.981,run.y));
    hit = barrel(o,v,inv,wall,0.0,hit);
    hit = box(o,inv,vec3(3.496,5.031,run.x),vec3(0.443,0.093,run.y),8.0,0.0,hit);
    hit = box(o,inv,vec3(3.478,4.892,run.x),vec3(0.357,0.048,run.y),8.0,1.0,hit);
    hit = box(o,inv,vec3(3.361,7.593,run.x),vec3(0.253,0.082,run.y),8.0,2.0,hit);
    start = max(0.0,start);
    if (v.y<0.0) { start = max(start,(2.71-o.y)*inv.y); }
    if (min(o.y+start*v.y,o.y+hit.x*v.y)<2.711) {
        float at = o.z+v.z*start;
        float base = at-course(at);
        float inc = 5.4*(2.0*step(0.0,v.z)-1.0);
        for (int j = 0; j<3; j++) {
            float key = base+inc*float(j);
            if ((key-o.z)*inv.z-1.0*abs(inv.z)>=hit.x) { break; }
            hit = pier(o,v,inv,key,hit);
        }
    }
    return hit;
}
vec4 arcade(vec3 eye,vec3 ray,float endT) {
    float side = 2.0*step(0.0,ray.x)-1.0;
    vec3 o = vec3(side*eye.x,eye.yz);
    vec3 v = vec3(abs(ray.x),ray.yz);
    vec3 inv = safeInv(v);
    vec4 hit = vec4(endT,0.0,0.0,0.0);
    float z = spanZ();
    vec3 crossO = eye.zyx;
    vec3 crossV = ray.zyx;
    vec3 crossInv = safeInv(crossV);
    // The two bridges, then the two walls, each by one call.
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        float at = z;
        if (i==0) {
            if (eye.z>=z+1.157 && !rigChanged()) { continue; }
        } else {
            if (hit.x*ray.z+eye.z<=z+8.19 && !rigChanged()) { break; }
            at = z+9.41;
        }
        vec3 bridge = slabs(crossO,crossInv,vec3(at,3.53,0.0),vec3(1.157,3.732,4.91));
        hit = barrel(crossO,crossV,crossInv,bridge,1.0,hit);
        if (i==0) {
            hit = box(o,inv,vec3(0.0,5.047,z),vec3(4.859,0.115,1.281),7.0,z,hit);
            hit = box(o,inv,vec3(0.0,7.247,z),vec3(4.859,0.089,1.297),7.0,z,hit);
        }
    }
    vec2 run = vec2(scroll()+18.0,24.0);
    bool behind = false;
    if (rigChanged()) {
        // The walls run on both ways, as far as the eye can see.
        run = mix(run,vec2(eye.z,62.0*sight(eye)),leaving());
        behind = o.x< -2.8;
    }
    for (int i = behind ? 0 : 1; i<2; i++) {
        vec3 turned = vec3(1.0);
        if (i==0) { turned.x = -1.0; }
        hit = flank(o*turned,v*turned,inv*turned,run,hit);
    }
    return hit;
}

vec3 wallNormal(vec3 p,vec4 hit,float side) {
    float f = hit.z;
    vec3 n = norm(f);
    if (hit.y==9.0) {
        n = toeNormal(vec3(abs(p.x)-3.851,p.y-0.053,p.z-hit.w));
        return vec3(side*n.x,n.yz);
    }
    if (abs(f)==4.0) {
        float u = p.z;
        if (hit.y==4.0) { u = p.x; }
        float spring = 2.337;
        if (p.y>5.037) { spring = 6.244; }
        if (hit.y==4.0) { spring = mix(1.397,6.013,step(5.037,p.y)); }
        n = normalize(vec3(0.0,spring-p.y,hit.w-u));
    }
    if (f==5.0) { n = normalize(vec3(-1.0,1.85,0.0)); }
    if (abs(f)==6.0) { n = normalize(vec3(0.0,0.709,f/6.0)); }
    if (hit.y==2.0 || hit.y==4.0 || hit.y==7.0) {
        if (hit.y==7.0) { return n; }
        return n.zyx;
    }
    return vec3(side*n.x,n.yz);
}

// Project both lips of the sunward wall. The matching circular
// openings form a tunnel for the low light rather than a single mask.
float windowLight(vec2 point,float softness) {
    float u = abs(course(point.y));
    float arc = length(vec2(2.7-u,max(point.x-2.337,0.0)))-1.891;
    float twin = max(5.351-point.x,length(vec2(u-1.35,max(point.x-6.244,0.0)))-0.933);
    float distanceToEdge = min(min(arc,twin),7.675-point.x);
    return 1.0-smoothstep(-softness,softness,distanceToEdge);
}

float lit(vec3 p,vec2 sun,float softness) {
    vec2 a = p.yz+sun*max(0.0,p.x+3.44);
    vec2 b = p.yz+sun*max(0.0,p.x+4.722);
    float enter = windowLight(a,softness);
    if (p.x< -3.439) { enter = 1.0; }
    float leave = windowLight(b,softness);
    if (p.x< -4.721) { leave = 1.0; }
    return enter*leave;
}
// The guide is in stone space. Its screen right is along the canal.
const float BAY_LENS = 1.5;
ivec2 nm_gi_size() { return textureSize(lightTex,0); }
vec4 nm_gi_texel(ivec2 p) { return texelFetch(lightTex,p,0); }
vec3 nm_gi_normal(ivec2 p) { return texelFetch(faceTex,p,0).xyz; }
bool nm_gi_parallel() { return false; }
vec3 nm_gi_forward() { return vec3(-1.0,0.0,0.0); }
vec3 nm_gi_right() { return vec3(0.0,0.0,BAY_LENS); }
vec3 nm_gi_up() { return vec3(0.0,BAY_LENS,0.0); }
#include "shared/gi.glsl"
const vec3 BAY_EYE = vec3(-2.2,2.1,0.0);

// Switch to radial bed joints through the arch ring. Inside the
// vault carry each voussoir along the barrel to the outside face.
vec3 travertine(vec3 p,vec3 rd,vec4 hit) {
    float hand = 2.0*step(0.0,rd.x)-1.0;
    if (rigChanged()) { hand = 2.0*step(0.0,p.x)-1.0; }
    vec3 n = wallNormal(p,hit,hand);
    bool bridge = hit.y==2.0 || hit.y==4.0 || hit.y==7.0;
    bool inside = hit.y==3.0 || hit.y==4.0;
    bool ledge = hit.y>=6.0;
    float hi = step(5.037,p.y);
    float axis = p.z;
    float deep = p.x;
    float dz = centerAt(p.z+0.79-2.7+1.35*hi,5.4-2.7*hi);
    float spring = mix(2.337,6.244,hi);
    float radius = mix(1.891,0.933,hi);
    vec3 along = vec3(0.0,0.0,1.0);
    vec3 across = vec3(1.0,0.0,0.0);
    if (bridge) {
        along = vec3(1.0,0.0,0.0);
        across = vec3(0.0,0.0,1.0);
        axis = p.x;
        deep = p.z-spanZ()-9.41*step(4.78,p.z-spanZ());
        dz = mix(p.x,centerAt(p.x,2.7),hi);
        spring = mix(1.397,6.013,hi);
        radius = mix(2.863,0.897,hi);
    }
    if (inside) { dz = axis-hit.w; }
    float dy = p.y-spring;
    vec2 radial = vec2(dz,dy);
    float r = length(radial);
    float ring = r-radius;
    float pitch = 0.392-0.107*hi;
    float side = axis;
    vec3 u = along;
    if (abs(dot(n,along))>0.67 || inside) {
        side = deep;
        u = across;
    }
    if (abs(n.y)>0.99) { u = along; side = axis; }
    float seam = smoothstep(0.001,0.391,abs(p.y-4.967));
    vec2 st = vec2(side,p.y);
    if (abs(n.y)>0.99) { st.y = deep; }
    vec2 brick = vec2(st.x*(15.0/16.2),st.y*(2.857+0.781*hi));
    brick.x += hashCell(ivec2(vec2(floor(brick.y),37.0)))*0.91;
    vec2 key = vec2(repeatAt(floor(brick.x),15.0),floor(brick.y));
    float rim = 0.0;
    float ringBlock = 0.0;
    if (dy>=0.0 && (inside || (ring>=-0.0002 && ring<pitch && hit.y<=2.0))) {
        float arc = atan(dy,dz);
        float polar = arc*mix(5.41127,3.50141,hi);
        float path = clamp(ring/pitch,0.0,1.0);
        if (inside) {
            path = deep*1.11;
            st.y = arc*radius;
        } else {
            u = (along*dy-vec3(0.0,dz,0.0))/max(0.01,r);
            rim = 1.0-smoothstep(0.011,0.097,ring);
            ringBlock = 1.0;
        }
        brick = vec2(polar,path);
        key = floor(brick)+vec2(47.0,2.0*hi);
    }
    if (ledge) { brick.y = 0.5; }
    vec4 a = mineral(st*vec2(0.24691358,0.287));
    vec4 b = mineral(st*vec2(0.61728395,0.851)+vec2(0.311,0.133));
    float seed = hashCell(ivec2(key));
    vec2 joint = fract(brick)-vec2(0.5);
    vec2 width = (vec2(0.5)-abs(joint))*vec2(1.99-1.073*ringBlock,1.0);
    float corner = max(0.0,0.167-width.x-width.y);
    float gap = min(width.x,width.y)-corner*(0.13+0.537*seed)+0.053*(b.y-0.597)+0.057*(a.y-0.431);
    float softness = min(0.051,0.0021*hit.x);
    float bevel = 1.0-smoothstep(-0.017,0.061+softness,gap);
    float grout = 1.0-smoothstep(0.003-softness,0.017+softness,gap);
    vec2 slope = (a.zw*1.39+b.zw*0.891)*(1.0-0.791*smoothstep(5.0,32.0,hit.x));
    vec2 edge = vec2(step(width.x,width.y),step(width.y,width.x));
    slope += edge*joint*bevel*1.71;
    vec3 bitangent = cross(n,u);
    vec3 relief = normalize(n+slope.x*u+slope.y*bitangent);
    vec3 sun = sunDirVec();
    float visible = lit(p+n*0.013,sun.yz/(-sun.x),0.067+0.018*hit.x);
    float lambert = max(0.0,dot(relief,sun));
    float direct = visible*lambert*smoothstep(-0.21,0.23,dot(n,sun));
    float wet = 1.0-smoothstep(0.083,0.39,p.y+0.163*(b.x-0.5));
    float tide = (1.0-smoothstep(0.026,0.417,p.y-0.187*a.x))*smoothstep(0.379,0.68,b.x);
    float ochre = sat(0.21+0.797*seed+0.881*(a.x-0.5));
    vec3 stone = mix(vec3(0.633,0.527,0.408),vec3(0.773,0.561,0.331),ochre);
    stone *= clamp(1.049+1.21*(a.x-0.5)+0.418*(b.y-0.5)+0.317*(a.y-0.5),0.163,1.421);
    stone *= (1.0-0.271*bevel-0.39*grout)*(0.781+0.539*hashCell(ivec2(key+vec2(83.31,42.76)))+ringBlock*0.437);
    float root = p.z-course(p.z);
    float ivy = hashCell(ivec2(vec2(floor(lane(root)/5.4),2.0*step(0.0,p.x)-1.0+17.0*hi)));
    float hanging = mix(5.161,7.751,hi)-p.y;
    float veil = (1.0-smoothstep(0.019,0.279+0.851*ivy,abs(course(p.z)+0.137)))*smoothstep(0.16,0.41,ivy);
    float drape = smoothstep(0.0,0.13,hanging)*(1.0-smoothstep(0.091,1.93+1.33*ivy,hanging));
    if (!bridge) { stone *= 1.0-veil*drape*(0.371+0.643*a.x); }
    float age = 1.0-smoothstep(0.071,0.633,p.y-0.211*(a.x+b.y-1.0));
    float moss = smoothstep(0.37,0.679,0.491*a.x+0.573*b.y)*age;
    stone = mix(stone,vec3(0.239,0.261,0.059),max(moss,tide));
    stone *= (1.0-0.477*age)*(0.761+0.239*smoothstep(0.13,0.379,p.y));
    stone *= 1.0-0.523*wet;
    if (hit.y==9.0) {
        float growth = sat(0.323+0.613*n.y+0.297*a.y-0.532*wet);
        stone = mix(vec3(0.013,0.018,0.017),vec3(0.221,0.231,0.087),growth);
        stone *= 0.773+0.39*b.y;
    }
    float sky = sat(0.533+0.497*relief.y);
    float access = 0.693+0.307*seam;
    if (inside) { access *= 0.627+0.293*sky; }
    if (p.y<2.1) { access *= 0.69+0.31*smoothstep(0.0,0.513,abs(p.y-2.067)); }
    // The wall repeats every bay. Keep the painted contribution from
    // the opposite arcade and leaves outside the guide.
    float bayZ = centerAt(p.z-1.91,5.4);
    bool within = (hit.y==3.0 || hit.y==5.0 || hit.y==6.0) && p.x<0.0 && p.y<4.3 && abs(bayZ)<2.05 && abs(n.x)<0.4;
    float painted = 1.0;
    if (within) { painted = 0.35; }
    vec3 light = vec3(0.083,0.079,0.079)*painted+vec3(0.321,0.351,0.399)*sky;
    light += vec3(0.127,0.069,0.031)*sat(-n.y+0.41)*painted;
    light *= access*(0.69+0.31*smoothstep(0.0,0.73,p.y));
    light += vec3(1.93,1.197,0.603)*(0.17+0.99*sunlight)*direct;
    if (BAY==1) { return stone*light; }
    if (BAY==2) { return n; }
    if (within) {
        vec3 delta = vec3(p.xy,bayZ)-BAY_EYE;
        vec2 uv = delta.zy/(-delta.x*BAY_LENS)*0.5+vec2(0.5);
        light += nm_gi_upsample(uv,-delta.x,n);
    }
    vec3 halfDir = (sun-rd)/max(0.00001,length(sun-rd));
    float spec = pow(sat(dot(halfDir,relief)),24.0);
    float sparkle = smoothstep(0.009,0.027,p.y)*(1.0-smoothstep(0.029,0.061,p.y+0.019*(b.y-0.5)));
    return stone*light+vec3(0.091,0.079,0.053)*sparkle*sky+vec3(1.0,0.75,0.427)*(0.067+wet*0.911)*direct*spec+stone*rim*0.141;
}
// Intersect the foliage hull, then test successively deeper clumps.
// Tangential rays break through to the sky between the sprays.
vec4 canopy(vec3 eye,vec3 rd,vec3 pos,vec3 radius,float seed,vec4 prior) {
    vec2 span = ellipse(eye-pos,rd,radius);
    if (span.x>prior.w || span.y<=0.0) { return prior; }
    // Mirror the oblique grain on the two banks. Otherwise an
    // oblique view through the arch can collapse a spray to a line.
    float slant = 1.0-2.0*step(0.0,pos.x);
    float thick = (span.y-span.x)/6.0;
    float begin = max(span.x,0.0);
    vec3 sun = sunDirVec();
    for (int i = 0; i<5; i++) {
        float d = begin+(float(i)+0.37)*thick;
        if (d>=prior.w) { break; }
        vec3 q = (eye+rd*d-pos)/radius;
        vec2 plane = vec2(q.x+q.z*(0.671*slant),q.y-0.293*q.z);
        vec4 grain = mineral(plane*radius.xy*0.379+vec2(seed));
        float density = 0.79*grain.x+0.41*grain.y;
        // Samples that no fringe can make a leaf need no noise.
        float least = dot(q,q)-0.689;
        if (density<0.361 || least>density*1.173+0.061) { continue; }
        vec2 sprig = (plane+vec2(0.41*slant,0.41)*q.zy)*radius.xy;
        float fringe = noise2(sprig*13.773+vec2(seed))+0.371*noise2(sprig*37.317)-0.672;
        float edge = dot(q,q)+0.811*fringe;
        if (radius.y>radius.x*2.0) {
            edge += max(0.0,q.y)*(0.33+dot(q.xz,q.xz)*1.33);
            edge += 0.143*sin(9.0*q.y+7.71*seed);
        }
        if (edge>density*1.173+0.061) { continue; }
        vec3 normQ = normalize(q/radius+vec3(grain.zw*3.74,0.0));
        float key = sat(0.263+0.947*dot(normQ,sun));
        float gold = pow(sat(dot(rd,sun)),12.0)*smoothstep(0.147,0.971,edge);
        float leaf = sat(2.31*(grain.y-0.273));
        vec3 tint = mix(vec3(0.022,0.041,0.016),vec3(0.362,0.337,0.083),leaf*key);
        tint += vec3(1.671,0.971,0.173)*gold*(0.183+0.817*leaf);
        tint *= (0.611+0.497*seed)*(0.5+0.619*density);
        return vec4(tint,d);
    }
    return prior;
}

// Strands root in the cap flashing. A pair of heart-shaped lobes
// and a taper form each blade around its midrib. Stagger the layers
// in depth so the curved stems separate from their shadows.
vec4 creeper(vec3 eye,vec3 ray,float side,vec4 old) {
    vec4 front = old;
    // From outside, through an arch, the strands are seen from behind.
    float way = 2.0*step(0.0,ray.x*side)-1.0;
    if (abs(ray.x)<0.081 || (way>0.0 && (eye.x+ray.x*old.w)*side<2.628)) { return front; }
    if (way<0.0 && (eye.x+ray.x*old.w)*side>3.163) { return front; }
    float inv = way/abs(ray.x);
    float base = (2.677-side*eye.x)*inv;
    if (way<0.0) { base = (3.163-side*eye.x)*inv; }
    if (eye.y+max(base,old.w*step(0.0,ray.y))*ray.y<1.37) { return front; }
    float phaseT = phase();
    for (int j = 0; j<4; j++) {
        float layer = float(j);
        if (way<0.0) { layer = 3.0-layer; }
        float v = 3.163-0.113*layer;
        float d = (v-side*eye.x)*inv;
        if (d<=0.0 || d>=front.w) { continue; }
        vec3 p = eye+ray*d;
        if (p.y<1.381 || p.y>7.741) { continue; }
        float tier = step(5.153,p.y);
        float y = mix(5.161,7.751,tier)-p.y;
        float key = layer+4.0*tier+13.1*side;
        float dz = course(p.z);
        float id = hashCell(ivec2(vec2(floor(lane(p.z-dz)/5.4),side+17.0*tier)));
        float range = 0.169+0.657*id;
        float swing = 0.027*sin(phaseT*2.0+y*4.7+key);
        float z = dz+0.049*layer+0.191*sin(phaseT+y*0.87+3.17*id)*y;
        float lengthY = (1.57+2.417*id)*(1.0-smoothstep(0.049,range,abs(z)));
        if (id<0.23 || y>lengthY || y<0.0) { continue; }
        float laneZ = (z+0.047*sin(5.0*y+key)+swing)*8.517;
        float seed = hashCell(ivec2(vec2(floor(laneZ),key+0.5)));
        if (y>lengthY*(0.391+0.613*seed)) { continue; }
        float node = y*11.31+seed*6.31;
        float signZ = 1.0-2.0*step(0.5,fract(floor(node)*0.5));
        float vein = fract(laneZ)-0.5;
        vec2 st = turn(vec2(vein,fract(node)-0.5),signZ*(0.19+0.541*seed)+swing);
        float leaf = length(vec2(abs(st.x)-0.107,st.y+0.09))-0.327;
        float cut = abs(st.x)+0.581*st.y-0.341;
        if (st.y>0.0) { leaf = max(cut,st.y-0.571); }
        float gap = min(leaf,abs(vein)-0.047);
        float aa = clamp(d*0.013,0.021,0.219);
        float alpha = 1.0-smoothstep(-aa,aa,gap);
        if (alpha<0.007) { continue; }
        float fold = sat(0.5-0.731*st.x+0.319*signZ);
        float midrib = 1.0-smoothstep(0.0,0.069,abs(st.x));
        float light = sat(0.313+0.278*side-0.053*layer+0.347*fold);
        vec3 olive = mix(vec3(0.013,0.027,0.009),vec3(0.187,0.249,0.053),light*seed);
        olive += vec3(0.117,0.163,0.047)*(0.27+fold)*midrib;
        olive += vec3(0.261,0.177,0.039)*smoothstep(0.87,1.0,seed)*fold;
        front = vec4(mix(front.rgb,olive,alpha),mix(front.w,d,alpha));
    }
    return front;
}

// The trees of one bay on top of a wall.
vec4 crown(vec3 eye,vec3 ray,float side,float root,vec4 old) {
    float seed = hashCell(ivec2(vec2(floor(lane(root)/5.4),side)));
    float height = 3.071+3.69*seed;
    vec3 base = vec3(side*(3.311+0.137*seed),7.251,root+0.917*seed);
    vec4 c = canopy(eye,ray,base+vec3(0.0,0.48*height,0.0),vec3(0.297,0.739*height,0.433),seed,old);
    vec3 pine = base+vec3(0.377*side,0.881+0.701*seed,1.183);
    c = canopy(eye,ray,pine,vec3(0.971+0.561*seed,0.437+0.231*seed,0.937),1.0-seed,c);
    c = canopy(eye,ray,pine+vec3(-0.67*side,-0.117,0.57),vec3(0.817,0.369,0.891),0.73*seed,c);
    c = canopy(eye,ray,pine+vec3(0.14*side,0.191,0.61),vec3(0.993,0.517,0.899),0.937-0.37*seed,c);
    return canopy(eye,ray,pine-vec3(0.023,0.719,0.177),vec3(0.111,0.921,0.089),0.19,c);
}
// The bushes of one bay on a bank.
vec4 bush(vec3 eye,vec3 ray,float side,float key,vec4 old) {
    float id = hashCell(ivec2(vec2(floor(lane(key)/5.4),side+21.0)));
    vec3 pos = vec3(side*(6.31+1.13*id),0.601+0.491*id,key+1.17);
    vec4 c = canopy(eye,ray,pos,vec3(1.617,1.037+0.641*id,2.07),id,old);
    return canopy(eye,ray,pos+vec3(side*1.631,0.481,2.1),vec3(1.617,1.531,2.063),1.0-id,c);
}
// The trees that close the canal behind the bridges, on one side.
vec4 stand(vec3 eye,vec3 ray,float side,vec4 old) {
    vec4 c = old;
    for (int j = 0; j<4; j++) {
        float k = float(j);
        vec3 pos = vec3(side*(3.209+1.067*sin(4.1*k+1.031*side)),1.13+0.731*cos(4.6*k),spanZ()+2.17+3.03*k);
        c = canopy(eye,ray,pos,vec3(1.539,1.975,1.732),fract(0.317*k+0.27),c);
        c = canopy(eye,ray,pos+vec3(0.49*side,1.233,0.711),vec3(0.573,2.771,0.683),fract(0.711*k),c);
    }
    return c;
}
// Where a ray runs between two planes, both ways.
vec2 within(vec2 span,float o,float inv,float low,float high) {
    float a = (low-o)*inv;
    float b = (high-o)*inv;
    return vec2(max(span.x,min(a,b)),min(span.y,max(a,b)));
}

// The free view meets the planting of every bay, the shot only that of the
// bays it shows. Both walk the same way: the bank behind the eye, the one
// ahead, then the stand between the bridges. Only the transition needs both.
vec4 grove(vec3 eye,vec3 ray,vec4 old) {
    vec3 inv = safeInv(ray);
    float side = 2.0*step(0.0,ray.x)-1.0;
    float ahead = 2.0*step(0.0,ray.z)-1.0;
    float blend = leaving();
    vec4 near = old;
    vec4 c = old;
    for (int walk = blend>0.0 ? 0 : 1; walk<2; walk++) {
        bool shot = walk==1;
        if (shot && blend>=1.0) { break; }
        c = old;
        for (int b = !shot && side*eye.x< -1.8 ? 0 : 1; b<2; b++) {
            float bank = side;
            if (b==0) { bank = -side; }
            c = creeper(eye,ray,bank,c);
            // Carry the planting to the same far fade as its masonry.
            float reach = min(c.w,41.0*sight(eye));
            float pace = 5.4*ahead;
            // The trees on the wall, from the first bay to the last.
            float root = 0.0;
            float last = -1.0;
            if (shot) {
                pace = 5.4;
                float top = eye.z+max(0.0,(7.267-eye.y)*inv.y)*ray.z;
                if (ray.y>0.0 && top<spanZ()+8.1 && eye.y+c.w*ray.y>7.23) {
                    root = top-course(top);
                    last = 3.0;
                }
            } else {
                vec2 span = within(vec2(0.0,reach),eye.y,inv.y,mix(7.267,5.4,smoothstep(3.0,5.0,eye.y)),15.6);
                vec2 beside = within(span,eye.x,inv.x,bank*1.8,bank*5.9);
                if (abs(eye.x)<2.2) { beside.x = span.x; }
                if (beside.x<beside.y) {
                    root = eye.z+beside.x*ray.z;
                    // The tree of the bay behind reaches forward into this one.
                    root -= course(root)+5.4*step(0.0,ray.z)*step(1.0,leaving());
                    last = min(63.0,floor((2.1-ahead*(root+1.6-eye.z-beside.y*ray.z))/5.4));
                }
            }
            for (int i = 0; i<64; i++) {
                if (float(i)>last) { break; }
                c = crown(eye,ray,bank,root+pace*float(i),c);
            }
            // The bushes at its foot.
            last = -1.0;
            if (shot) {
                if (abs(eye.x+ray.x*c.w)>4.74 && ray.y<0.451) {
                    root = eye.z+(side*6.63-eye.x)*inv.x*ray.z;
                    root -= course(root)+5.4;
                    last = 2.0;
                }
            } else {
                vec2 span = within(vec2(0.0,reach),eye.y,inv.y,-0.8,3.4);
                span = within(span,eye.x,inv.x,bank*4.6,bank*10.9);
                if (span.x<span.y) {
                    root = eye.z+span.x*ray.z;
                    root -= course(root)+5.4*step(0.0,ray.z);
                    last = min(63.0,floor((3.2-ahead*(root+2.2-eye.z-span.y*ray.z))/5.4));
                }
            }
            for (int i = 0; i<64; i++) {
                if (float(i)>last) { break; }
                c = bush(eye,ray,bank,root+pace*float(i),c);
            }
        }
        bool between = eye.z+c.w*ray.z>spanZ()-1.0 && abs(ray.x)<0.31;
        if (!shot) {
            vec2 span = within(vec2(0.0,c.w),eye.z,inv.z,spanZ()+0.3,spanZ()+17.6);
            span = within(within(span,eye.y,inv.y,-1.6,5.9),eye.x,inv.x,-6.4,6.4);
            between = span.x<span.y;
        }
        if (between) {
            c = canopy(eye,ray,vec3(0.69,0.367,spanZ()+14.7),vec3(2.07,1.341,2.81),0.731,c);
            for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
                if (i==1 && (shot || side*eye.x>= -0.5)) { break; }
                float bank = side;
                if (i==1) { bank = -side; }
                c = stand(eye,ray,bank,c);
            }
        }
        if (!shot) { near = c; }
    }
    if (blend>=1.0) { return near; }
    if (blend>0.0) { return mix(c,near,blend); }
    return c;
}
vec3 distanceLight(vec3 ray,float veil) {
    vec3 sun = sunDirVec();
    float m = sat(dot(ray,sun));
    float halo = pow(m,7.0);
    float g = sat(ray.y*1.57);
    float t = phase();
    vec2 uv = ray.xz/max(ray.y+0.117,0.059);
    vec4 bank = mineral(uv*vec2(0.069,0.211)+vec2(0.017*cos(t),0.031*sin(t)));
    vec3 sky = mix(vec3(2.731,1.791,0.869),vec3(0.673,0.671,0.769),g);
    sky += vec3(1.0,0.73,0.369)*halo*(1.97+0.391*bank.x);
    sky += vec3(0.51,0.41,0.31)*(bank.x-0.5);
    sky += vec3(1.0,0.819,0.527)*(3.7*pow(m,149.0)+13.0*pow(m,1211.0));
    vec2 q = vec2(ray.x*0.733+ray.z*0.131,ray.y);
    vec4 canopy = mineral(q*vec2(1.373,2.57));
    if (rigChanged()) {
        // Around the horizon the tree line follows the bearing.
        float a = atan(ray.x,ray.z+0.000001*step(abs(ray.z),0.0000005));
        canopy = mix(canopy,mineral(vec2(0.18+0.95492966*a,2.57*ray.y)),leaving());
    }
    float edge = -0.027+0.101*abs(ray.x)+0.083*canopy.x+0.019*canopy.y;
    vec3 shore = mix(vec3(0.023,0.043,0.022),vec3(0.441,0.379,0.096),sat(0.73*canopy.x+0.81*canopy.y-0.4));
    if (veil>0.0) {
        // From above, the haze over the wood reaches the farthest trees.
        vec3 air = mix(vec3(0.389,0.373,0.309),vec3(0.819,0.641,0.423),m*m);
        shore = mix(shore,air,0.71*veil*(1.0-smoothstep(-0.02,0.21,ray.y)));
    }
    return mix(shore,sky,smoothstep(edge-0.037,edge+0.017,ray.y+0.019*bank.y));
}

// Beyond the banks the wood closes in, seen from above. Each point belongs
// to the crown that stands highest over it.
vec3 woods(vec3 p,vec3 ray,float dist) {
    vec3 sun = sunDirVec();
    float far = smoothstep(24.0,140.0,dist);
    float gold = 0.37;
    float light = 0.47;
    if (far<1.0) {
        vec4 b = mineral(p.xz*vec2(0.5213,0.493827161));
        vec4 c = mineral(p.xz*vec2(0.1931,0.185185185));
        // Twigs reach over into the next crown.
        vec2 q = p.xz*0.49382716+0.83*(vec2(c.y,b.x)-vec2(0.5))+0.47*(vec2(b.y,c.x)-vec2(0.5));
        vec2 base = floor(q);
        vec3 top = vec3(0.0,0.0,-1.0);
        float id = 0.0;
        for (int k = 0; k<9; k++) {
            vec2 cell = base+vec2(float(k-3*(k/3)),float(k/3))-vec2(1.0);
            float seed = hashCell(ivec2(vec2(cell.x,repeatAt(cell.y,8.0)+61.0)));
            float size = hashCell(ivec2(vec2(cell.x+97.0,repeatAt(cell.y,8.0))));
            vec2 d = q-cell-vec2(0.5)-0.31*vec2(cos(39.0*seed),sin(39.0*seed));
            float high = 0.33+0.47*size-dot(d,d);
            if (high>top.z) { top = vec3(d,high); id = seed; }
        }
        vec4 a = mineral(p.xz*vec2(0.1931,0.185185185)+vec2(0.37*id));
        vec3 n = normalize(vec3(top.x+3.1*a.z+2.7*b.z,0.31+0.5*sqrt(max(0.0,top.z)),top.y+3.1*a.w+2.7*b.w));
        float leaf = sat(0.23+0.93*dot(n,sun))*smoothstep(-0.13,0.31,top.z+0.97*(b.y-0.5)+0.41*(a.x-0.5));
        light = mix(leaf,light,far);
        gold = mix(sat(0.61*id+0.79*a.x+0.53*b.x-0.61),gold,far);
    }
    vec3 tint = mix(vec3(0.019,0.037,0.017),mix(vec3(0.113,0.147,0.046),vec3(0.473,0.391,0.101),gold),light);
    float forward = sat(dot(ray,sun));
    vec3 air = mix(vec3(0.389,0.373,0.309),vec3(0.819,0.641,0.423),forward*forward);
    return mix(tint*(0.67+0.61*sunlight),air,1.0-exp(-0.0049*dist));
}
// What lies behind the walls: the sky and the tree line, and for an eye that
// has left the canal the ground of the wood.
vec3 beyond(vec3 eye,vec3 ray) {
    float open = outside(eye);
    float above = open*smoothstep(0.0,0.07,-ray.y);
    vec3 color = vec3(0.0);
    if (above<1.0) { color = distanceLight(ray,open); }
    if (above>0.0) {
        float dist = max(0.0,eye.y)/max(0.004,-ray.y);
        color = mix(color,woods(eye+ray*dist,ray,dist),above);
    }
    return color;
}

// Integrate each shaft over the actual interval where the ray
// sees daylight through both faces of the vault. Fine gaps in the
// overhanging branches project into the mist along the same sun ray.
float fan(vec3 eye,vec3 ray,vec2 slope,float depth) {
    vec2 o = eye.yz+slope*(eye.x+3.44);
    vec2 v = ray.yz+slope*ray.x;
    vec2 shift = slope*(4.722-3.44);
    float side = step(0.0,v.y)*2.0-1.0;
    float last = min(depth,15.7);
    float origin = o.y+shift.y*0.5;
    float first = origin-course(origin)+2.7-5.4*step(course(origin),0.0);
    float lengthInv = side/max(0.000001,abs(v.y));
    float ratio = 1.853-shift.y*0.5;
    float base = min((first-origin-ratio)*lengthInv,(first-origin+ratio)*lengthInv);
    float radius = ratio*abs(lengthInv);
    float total = 0.0;
    for (int i = 0; i<6; i++) {
        float start = base+5.4*float(i)*abs(lengthInv);
        if (start>=last) { break; }
        float a = max(start,0.0);
        float b = min(start+2.0*radius,last);
        if (b<=a) { continue; }
        float y = o.x+shift.x+(a+b)*0.5*v.x;
        float top = 1.0-smoothstep(2.51,4.073,y);
        float centre = (a+b)*0.5;
        float span = b-a;
        float len = span*abs(v.x)*0.33;
        float blades = 0.317+0.371*sin(17.3*y+0.71)*exp(-sq(5.3*len));
        blades += 0.261*sin(30.7*y-0.13)*exp(-sq(8.7*len));
        blades += 0.187*sin(61.7*y+0.7)*exp(-sq(17.7*len));
        float density = exp(-0.093*centre)*(0.069+1.919*sq(max(0.0,blades)));
        total += span*top*density;
    }
    return total;
}

vec3 scatter(vec3 col,vec3 eye,vec3 ray,float depth) {
    vec3 sun = sunDirVec();
    float forward = sat(dot(ray,sun));
    float entry = 0.0;
    if (rigChanged()) {
        // The shafts stand between the walls. An eye outside meets them there.
        vec3 inv = safeInv(ray);
        vec2 span = within(vec2(0.0,depth),eye.x,inv.x,-3.44,3.44);
        span = within(span,eye.y,inv.y,-1.0,7.7);
        entry = span.x;
        if (span.x>=span.y) { entry = depth; }
    }
    float acc = fan(eye+ray*entry,ray,sun.yz/(-sun.x),depth-entry);
    vec3 tint = mix(vec3(0.389,0.373,0.309),vec3(0.819,0.641,0.423),forward*forward);
    float extinction = exp(-min(depth,45.0)*(0.0021+0.009*mist));
    vec3 shaft = vec3(1.37,0.799,0.317)*sunlight*acc*(0.061+0.203*mist)*(0.097+pow(forward,6.0));
    return mix(tint,col,extinction)+shaft;
}

vec3 bankLight(vec3 eye,vec3 ray,vec4 hit,vec3 open) {
    if (hit.y<0.5) { return open; }
    float far = sight(eye);
    vec3 p = eye+ray*hit.x;
    vec3 c = travertine(p,ray,hit);
    if (hit.x>32.0*far) { c = mix(c,open,smoothstep(32.0*far,41.0*far,hit.x)); }
    return c;
}

// Project a small patch of the moving wave grid along the refracted
// sunlight. Its signed area on the bed gives a bounded caustic gain.
vec2 landing(ivec2 edge,float depth,vec3 beam) {
    ivec2 cell = ivec2(clamp(edge.x,0,256),int(repeatAt(float(edge.y),512.0)));
    vec3 waves = texelFetch(wavesTex,cell,0).xyz;
    vec3 normal = normalize(vec3(-waves.y,1.0,-waves.z));
    vec3 ray = refract(beam,normal,0.751);
    return ray.xz*(depth+waves.x)/max(0.161,-ray.y);
}

float focusAt(ivec2 cell,float depth,vec3 beam) {
    vec2 f = landing(cell,depth,beam);
    vec2 a = vec2(1.0,0.0)+(landing(cell+ivec2(1,0),depth,beam)-f)*16.0;
    vec2 b = vec2(0.0,1.0)+(landing(cell+ivec2(0,1),depth,beam)-f)*31.60493827;
    float area = abs(a.x*b.y-a.y*b.x);
    return 1.0/max(0.231,area);
}

float poolLight(vec3 q,vec3 sun,float depth) {
    vec3 ray = refract(-sun,vec3(0.0,1.0,0.0),0.751);
    vec2 u = q.xz+ray.xz*depth/ray.y;
    vec2 z = u*vec2(16.0,31.60493827)+vec2(128.0,0.0);
    ivec2 c = ivec2(floor(z));
    vec2 f = fract(z);
    float low = mix(focusAt(c,depth,-sun),focusAt(c+ivec2(1,0),depth,-sun),f.x);
    float high = mix(focusAt(c+ivec2(0,1),depth,-sun),focusAt(c+ivec2(1,1),depth,-sun),f.x);
    return mix(low,high,f.y);
}

vec3 surface(vec3 p,vec3 rd,vec3 surf,vec3 up,vec3 refRay,vec4 reflection) {
    vec3 mirror = reflection.rgb;
    float lengthW = min(reflection.w,29.0);
    mirror = mix(mirror*vec3(1.209,1.093,0.963),vec3(0.431,0.357,0.226),1.0-exp(-lengthW*(0.003+0.009*mist)));
    float under = 0.917+0.193*min(1.0,surf.x*0.037);
    float cosine = dot(-rd,up);
    vec3 beam = 0.751*rd+(0.751*cosine-sqrt(0.435999+0.564001*cosine*cosine))*up;
    vec3 floorP = p+beam*under/max(0.217,-beam.y);
    vec2 tiles = floorP.xz*vec2(0.891,1.11111111);
    tiles.x += hashCell(ivec2(vec2(repeatAt(floor(tiles.y),18.0),0.0)));
    vec2 q = abs(fract(tiles)-vec2(0.5));
    vec4 sand = mineral(floorP.xz*vec2(0.477,0.308641975));
    float rocks = 1.0-smoothstep(0.417,0.507,max(q.x,q.y)+0.057*(sand.y-0.5));
    vec3 sun = sunDirVec();
    vec3 path = refract(-sun,vec3(0.0,1.0,0.0),0.751);
    vec3 aperture = floorP+path*(under/path.y);
    float through = lit(aperture,sun.yz/(-sun.x),0.137);
    if (through>0.001 && surf.x<9.0) {
        float gain = poolLight(floorP,sun,under);
        through *= mix(gain,1.0,smoothstep(4.7,9.0,surf.x));
    }
    vec3 bottom = vec3(0.419,0.349,0.149)*sand.x*(0.291+0.871*rocks)*(0.169+0.731*through);
    float patina = hashCell(ivec2(vec2(floor(tiles.x),repeatAt(floor(tiles.y),18.0))));
    bottom *= 0.591+0.931*patina;
    vec3 waterCol = mix(bottom,vec3(0.009,0.021,0.013),0.337+0.549*smoothstep(2.0,11.0,surf.x));
    float angle = sat(dot(up,-rd));
    float fresnel = 0.121+0.789*pow(1.0-angle,2.741);
    float glint = pow(sat(dot(refRay,sun)),1107.0)*lit(p,sun.yz/(-sun.x),0.057);
    return mix(waterCol,mirror,fresnel)+vec3(5.17,3.77,1.87)*glint;
}

// Inside a pier or its cap.
bool buried(vec3 eye) {
    vec3 q = vec3(abs(eye.x),eye.y,course(eye.z));
    vec3 a = abs(q-vec3(3.893,0.997,0.0))-vec3(0.738,1.182,0.844);
    vec3 b = abs(q-vec3(3.842,2.178,0.0))-vec3(0.881,0.118,0.971);
    vec3 cap = q-vec3(2.961,2.296,0.0);
    if (cap.y>=0.0 && cap.y<0.394 && cap.x<1.761 && cap.x>cap.y*1.85 && abs(cap.z)<0.971-0.709*cap.y) { return true; }
    return min(max(a.x,max(a.y,a.z)),max(b.x,max(b.y,b.z)))<0.0;
}

// Use the same intersections and material for the guide and the visible wall.
vec4 guide(vec2 uv) {
    vec2 film = (uv*2.0-vec2(1.0))*BAY_LENS;
    vec3 ray = normalize(vec3(-1.0,film.y,film.x));
    vec3 eye = BAY_EYE+vec3(0.0,0.0,1.91);
    vec3 o = vec3(-eye.x,eye.yz);
    vec3 v = vec3(-ray.x,ray.yz);
    vec4 hit = flank(o,v,safeInv(v),vec2(1.91,8.1),vec4(59.0,0.0,0.0,0.0));
    if (ray.y<0.0 && -eye.y/ray.y<hit.x) {
        if (BAY==2) { return vec4(0.0,1.0,0.0,0.0); }
        return vec4(0.0,0.0,0.0,eye.y*ray.x/ray.y);
    }
    if (hit.y<0.5) { return vec4(0.0); }
    return vec4(travertine(eye+ray*hit.x,ray,hit),-hit.x*ray.x);
}

vec4 draw(vec2 uv) {
    float t = phase();
    vec3 eye = station(t)+vec3(0.0,0.0,scroll());
    vec3 ray = gaze(uv,t);
    float far = sight(eye);
    vec3 surf = water(eye,ray);
    // What the view meets, then what the water mirrors, by one call.
    // Direct3D would write out a loop whose length it knows.
    vec3 start = eye;
    vec3 refRay = ray;
    vec3 up = vec3(0.0,1.0,0.0);
    vec4 hit = vec4(0.0);
    vec4 bounce = vec4(0.0);
    bool wet = false;
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        float end = 55.0;
        if (i==0) { end = min(59.0*far,surf.x); }
        bounce = arcade(start,refRay,end);
        if (i==1) { break; }
        hit = bounce;
        if (rigChanged()) {
            // One dark tone in the stone, in the ground and under the water.
            if (eye.y<0.0 || (hit.y>0.5 && hit.x<=0.0) || buried(eye)) { return vec4(0.012,0.014,0.010,0.0); }
            // The canal ends at its banks. The wood begins there.
            float x = eye.x+ray.x*surf.x;
            float z = eye.z+ray.z*surf.x;
            float bank = 8.0-leaving()*(0.1+1.1*mineral(vec2(0.137,z*0.0617283951)).x);
            if (hit.y<0.5 && surf.x<59.0*far && abs(x)>bank) {
                hit.x = mix(59.0*far,surf.x,outside(eye));
                surf.x = 10000.0;
            }
        }
        wet = hit.y<0.5 && surf.x<59.0*far;
        if (!wet) { break; }
        up = normalize(vec3(-surf.y,1.0,-surf.z));
        refRay = reflect(ray,up);
        start = eye+ray*surf.x+0.003*up;
    }
    // First the light of what the water mirrors, then of the view itself.
    vec3 color = vec3(0.0);
    vec3 open = vec3(0.0);
    vec4 litScene = vec4(0.0);
    for (int i = wet ? 0 : 1; i<2; i++) {
        vec3 origin = eye;
        vec3 along = ray;
        vec4 wall = hit;
        if (i==0) {
            origin = start;
            along = refRay;
            wall = bounce;
        }
        // The open land lies behind the walls. In the distance the walls, the
        // water and the planting fade to it.
        bool built = i==0 || !wet;
        bool land = built && (wall.y<0.5 || wall.x>32.0*sight(origin));
        if (i==1 && rigChanged()) { land = land || hit.x>32.0*far || (wet && surf.x>38.0*far); }
        if (land) { open = beyond(origin,along); }
        if (built) { color = bankLight(origin,along,wall,open); }
        else if (rigChanged() && surf.x>38.0*far) { color = mix(color,open,leaving()*smoothstep(38.0*far,57.0*far,surf.x)); }
        litScene = grove(origin,along,vec4(color,wall.x));
        if (i==0) { color = surface(eye+ray*surf.x,ray,surf,up,refRay,litScene); }
    }
    if (rigChanged() && litScene.w<hit.x && litScene.w>32.0*far) {
        // Planting goes with the wall that carries it.
        litScene = vec4(mix(litScene.rgb,open,leaving()*smoothstep(32.0*far,41.0*far,litScene.w)),litScene.w);
    }
    return vec4(scatter(litScene.rgb,eye,ray,litScene.w),litScene.w);
}

void main() {
    if (BAY!=0) { fragColor = guide(v_texCoord); }
    else { fragColor = draw(v_texCoord); }
}
