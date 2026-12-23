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
uniform float shutter;
uniform float lamps;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D binsTex;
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

bool moved;
float viewShift;
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

float sq(float a) { return a*a; }

vec3 reciprocal(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.000001));
}
vec2 clipSlabs(vec3 o, vec3 d, vec3 ext, vec2 span) {
    vec3 inv = reciprocal(d);
    vec3 a = (-ext-o)*inv;
    vec3 b = (ext-o)*inv;
    vec3 enter = min(a,b);
    vec3 leave = max(a,b);
    return vec2(max(max(enter.x,enter.y),max(enter.z,span.x)),min(min(leave.x,leave.y),min(leave.z,span.y)));
}

float roundover(float kind) {
    if (kind==4.0) { return 0.019; }
    if (kind==3.0) { return 0.063; }
    return 0.115;
}
// Bevel the fired clay at the rim. Intersect sloping sides of the earthen towers.
vec2 masonry(vec3 o, vec3 d, vec3 e, vec2 span, float key) {
    vec2 bounds = span;
    float r = roundover(floor(key));
    float slope = 0.0;
    if (key<2.0 || key>=14.0) { slope = 0.037*min(min(e.x,e.z)/e.y,1.0); }
    for (int k = 0; k<2; k++) {
        float s = 2.0*float(k)-1.0;
        vec3 a = vec3(o.y+s*o.x,o.y+s*o.z,o.x+s*o.z);
        vec3 b = vec3(d.y+s*d.x,d.y+s*d.z,d.x+s*d.z);
        vec3 l = vec3(e.y+e.x,e.y+e.z,e.x+e.z)-vec3(r);
        vec3 inv = reciprocal(b);
        vec3 enter = (-l-a)*inv;
        vec3 exitT = (l-a)*inv;
        vec3 nearT = min(enter,exitT);
        vec3 farT = max(enter,exitT);
        bounds = vec2(max(bounds.x,max(nearT.x,max(nearT.y,nearT.z))),min(bounds.y,min(farT.x,min(farT.y,farT.z))));
        if (slope>0.0) {
            vec2 dw = s*d.xz+vec2(slope*d.y);
            vec2 dist = (e.xz-s*o.xz-vec2(slope*(o.y+e.y)))*reciprocal(vec3(dw,1.0)).xy;
            if (dw.x<0.0) { bounds.x = max(bounds.x,dist.x); } else { bounds.y = min(bounds.y,dist.x); }
            if (dw.y<0.0) { bounds.x = max(bounds.x,dist.y); } else { bounds.y = min(bounds.y,dist.y); }
        }
    }
    return bounds;
}
vec3 trace(vec3 eye, vec3 ray, int row, float start, float limit, ivec2 sunCell) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec2 slope = ray.xy/max(vec2(0.000001),abs(ray.xy)+vec2(max(ray.z,0.0)));
    ivec2 cell = clamp(ivec2((slope+vec2(1.0))*vec2(48.0,32.0)),ivec2(0),ivec2(95,63));
    if (row == 64) { cell = sunCell; }
    for (int g = 0; g<20; g++) {
        if (!moved && g>=10) { break; }
        if (g==12 || g==19) { continue; }
        // Later groups start beyond the foreground stalls, terraces and keep.
        // A closer solid already masks the whole remaining depth interval.
        if (!moved && row==0 && ray.z>0.0 && g>=3) {
            float z = eye.z+ray.z*best.x;
            if (z<3.61 || (g>=5 && z<5.37) || (g>=7 && z<16.71) || (g>=8 && z<37.41) || (g==9 && z<47.61)) { break; }
        }
        vec4 bits = texelFetch(binsTex,cell+ivec2(96*g,row),0);
        if (ray.z<=0.0 && row<64) { bits = vec4(16777215.0); }
        if (dot(bits,vec4(1.0))<0.5) { continue; }
        for (int lane = 0; lane<4; lane++) {
            uint mask = uint(bits[lane]);
            for (int j = 0; j<24; j++) {
                if (mask==0u) { break; }
                uint first = mask & (~mask+1u);
                mask = mask & (mask-1u);
                int i = 96*g+24*lane+int(floatBitsToUint(float(first))>>23u)-127;
                vec4 center = texelFetch(boundsTex,ivec2(0,i),0);
                vec3 rel = eye-center.xyz;
                vec3 box = texelFetch(boundsTex,ivec2(1,i),0).xyz;
                vec2 test = clipSlabs(rel,ray,box,vec2(start,best.x));
                if (test.y<=test.x) { continue; }
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 o = vec3(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
                vec3 d = vec3(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
                vec2 slab = clipSlabs(o,d,vec3(u.w,v.w,w.w),vec2(-1000.0,1000.0));
                if (slab.x>=min(slab.y,best.x)) { continue; }
                if (center.w<5.0 || center.w>=14.0 || floor(center.w)==8.0) {
                    slab = masonry(o,d,vec3(u.w,v.w,w.w),slab,center.w);
                }
                // A thin curved sheet with deep cuts between the palm leaflets.
                if (floor(center.w)==10.0) {
                    vec3 dim = vec3(u.w,v.w,w.w);
                    vec3 a = o/dim;
                    vec3 b = d/dim;
                    float aa = 0.89*b.y*b.y;
                    float bb = 0.89*a.y*b.y-0.5*b.z;
                    float cc = 0.89*(a.y*a.y-1.0)-a.z;
                    float disc = bb*bb-aa*cc;
                    if (disc<=0.0) { continue; }
                    float safe = -bb-(step(0.0,bb)*2.0-1.0)*sqrt(disc);
                    for (int root = 0; root<2; root++) {
                        float dist = safe/max(0.00000001,aa);
                        if (root==1) { dist = cc/safe; }
                        if (dist<=start || dist>=best.x || dist<slab.x-0.001 || dist>slab.y+0.001) { continue; }
                        vec3 pt = (o+dist*d)/dim;
                        float cut = 1.0-sq(pt.y);
                        float rib = fract(11.271*pt.y-1.431*abs(pt.x)+0.079*sin(17.0*pt.y));
                        if (center.w>=10.81) { cut *= 0.151+0.849*smoothstep(0.063,0.407,rib); }
                        if (sq(pt.x)<cut) { best = vec3(dist,float(i),0.007); }
                    }
                    continue;
                }
                if (center.w>=9.0 && center.w<12.0) {
                    vec3 extent = vec3(u.w,v.w,w.w);
                    vec3 a = o/extent;
                    vec3 b = d/extent;
                    float aa = max(0.0000001,dot(b,b));
                    float mid = -dot(a,b)/aa;
                    vec3 radial = a+mid*b;
                    float gap = 1.0-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    float dt = sqrt(gap/aa);
                    slab = vec2(mid-dt,mid+dt);
                }
                if (center.w>=12.0 && center.w<14.0) {
                    float aa = dot(d.xz,d.xz);
                    float mid = -dot(o.xz,d.xz)/max(0.0000001,aa);
                    vec2 radial = o.xz+mid*d.xz;
                    float gap = u.w*u.w-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    float dt = sqrt(gap/max(0.0000001,aa));
                    slab = vec2(max(mid-dt,slab.x),min(mid+dt,slab.y));
                }
                if (slab.x>start && slab.x<min(slab.y,best.x)) {
                    best = vec3(slab.x,float(i),slab.y-slab.x);
                }
            }
        }
    }
    return best;
}
vec3 sun() { return normalize(vec3(-0.51,0.217,1.0)); }
// Parallel solar rays through an orthographic slice shared by surfaces and mist.
vec4 draw(vec2 pixel) {
    moved = rigChanged();
    viewShift = leaving();
    vec3 axis = sun()/sun().z;
    vec3 start = vec3((pixel-vec2(256.0,128.0))*0.077,0.0)+axis*142.0;
    float reach = 150.0;
    if (moved) { reach = 212.0; }
    vec3 hit = trace(start,-axis,64,0.0,reach,ivec2(pixel/8.0));
    return vec4(142.0-hit.x,hit.z,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
