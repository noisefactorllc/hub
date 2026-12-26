#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float rapids;
uniform float maple;
uniform float mist;
uniform float sunbeams;
uniform float leaves;
uniform float warmth;
uniform sampler2D branchTex;
uniform sampler2D listTex;
uniform sampler2D standTex;
uniform sampler2D sectionTex;
uniform sampler2D faceTex;
uniform sampler2D wallTex;
uniform sampler2D bedTex;
uniform sampler2D flowTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 36.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}
float gorgeX(float z) {
    float a = z*TAU/PERIOD_Z;
    return 0.71*sin(a)-0.36*cos(2.0*a+0.35)+0.13*cos(4.0*a);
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

vec3 boat() {
    float z = fract(travel)*PERIOD_Z;
    float t = TAU*fract(time);
    return vec3(gorgeX(z)+1.15*(sat(drift)-0.5)+0.091*sin(t),1.08+0.045*cos(2.0*t),z);
}

mat3 gorgeAxes() {
    vec3 eye = boat();
    vec3 aim = vec3(gorgeX(eye.z+13.5),1.43,eye.z+13.5);
    vec3 front = normalize(aim-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),front));
    return mat3(right,cross(front,right),front);
}

vec3 gorgeEye() {
    vec3 eye = boat();
    if (rigChanged()) {
        mat3 axes = gorgeAxes();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.12);
    }
    return eye;
}

mat3 gorgeFrame() {
    mat3 a = gorgeAxes();
    return mat3(rigDirection(a[0],a[0],a[1],a[2]),rigDirection(a[1],a[0],a[1],a[2]),rigDirection(a[2],a[0],a[1],a[2]));
}

// The four corners of a cell at once: x and y are the two columns and the two rows.
ivec2 keyX(vec2 x) { return ivec2(floor(x*71.0+vec2(4.0))); }
ivec2 keyY(vec2 y) { return ivec2(floor(y*83.0+vec2(3.0))); }
vec4 hashCorners(ivec2 x, ivec2 y) {
    uvec4 h = (uvec4(x.xyxy)*1597334677u) ^ (uvec4(y.xxyy)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return vec4(h^(h>>16u))*2.32830643654e-10;
}
float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    vec4 h = hashCorners(keyX(vec2(i.x,i.x+1.0)),keyY(vec2(y0,y1)));
    return mix(mix(h.x,h.y,u.x),mix(h.z,h.w,u.x),u.y);
}

vec4 readBed(vec2 p) {
    vec2 q = vec2(clamp(p.x*32.0+223.5,0.0,446.999),clamp(wrapMod(p.y/0.045-0.5,800.0),0.0,799.9999));
    ivec2 i = ivec2(q);
    ivec2 j = ivec2(i.x,(i.y+1)%800);
    vec2 f = fract(q);
    return mix(mix(texelFetch(bedTex,i,0),texelFetch(bedTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(bedTex,j,0),texelFetch(bedTex,j+ivec2(1,0),0),f.x),f.y);
}

vec4 readFlow(vec2 p) {
    vec2 q = vec2(clamp(p.x*32.0+223.5,0.0,446.999),clamp(wrapMod(p.y/0.045-0.5,800.0),0.0,799.9999));
    ivec2 i = ivec2(q);
    ivec2 j = ivec2(i.x,(i.y+1)%800);
    vec2 f = fract(q);
    return mix(mix(texelFetch(flowTex,i,0),texelFetch(flowTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(flowTex,j,0),texelFetch(flowTex,j+ivec2(1,0),0),f.x),f.y);
}

vec2 shell(vec2 p) {
    return vec2(readBed(p).x,readFlow(p).x);
}

vec4 readWall(vec2 p) {
    vec2 q = vec2(clamp(p.x/0.0375+223.5,0.0,446.999),clamp(wrapMod(p.y/0.045-0.5,800.0),0.0,799.9999));
    ivec2 i = ivec2(q);
    ivec2 j = ivec2(i.x,(i.y+1)%800);
    vec2 f = fract(q);
    return mix(mix(texelFetch(wallTex,i,0),texelFetch(wallTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(wallTex,j,0),texelFetch(wallTex,j+ivec2(1,0),0),f.x),f.y);
}

vec2 wallSpace(vec3 p) {
    return vec2(max(0.02,p.y)*(2.0*step(gorgeX(p.z),p.x)-1.0),p.z);
}
float cliffGap(vec3 p) {
    vec2 q = wallSpace(p);
    return (readWall(q).x-p.x)*sign(q.x);
}
float patchHeight(vec4 h, vec2 q) {
    vec2 f = fract(q);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
float shoulder(vec2 p) {
    return 7.31+0.36*sin(0.83*p.x+TAU*p.y/9.0)+0.19*sin(1.73*p.x-TAU*p.y/4.5);
}

vec2 clearances(vec3 p) {
    float v = clamp(wrapMod(p.z/0.045-0.5,800.0),0.0,799.9999);
    vec2 xz = vec2(clamp(p.x*32.0+223.5,0.0,446.999),v);
    float floorY = patchHeight(texelFetch(sectionTex,ivec2(xz),0),xz);
    float s = 2.0*step(0.0,p.x)-1.0;
    vec2 yz = vec2(clamp(s*max(0.02,p.y)/0.0375+223.5,0.0,446.999),v);
    float x = patchHeight(texelFetch(faceTex,ivec2(yz),0),yz);
    float side = (x-p.x)*s;
    if (rigChanged() && p.y>6.7) {
        side = max(side,p.y-shoulder(p.xz));
    }
    return vec2(p.y-floorY,side);
}

vec2 traceBanks(vec3 eye, vec3 ray, float limit) {
    float t = 0.08;
    float last = 0.0;
    float entry = 0.0;
    if (rigChanged()) {
        if (eye.y>8.0) {
            if (ray.y>=-0.0001) { return vec2(limit,0.0); }
            entry = (8.0-eye.y)/ray.y;
        }
        last = entry;
        t = entry+0.08;
    }
    for (int i = 0; i<211; i++) {
        if (t>=limit) { break; }
        vec3 p = eye+t*ray;
        if (p.y>8.26 || (!rigChanged() && abs(p.x)>6.96)) { break; }
        vec2 gap = clearances(p);
        if (min(gap.x,gap.y)<0.0) {
            float a = last;
            float b = t;
            for (int j = resolution.x<0.0 ? 1 : 0; j<6; j++) {
                float mid = 0.5*(a+b);
                vec2 g = clearances(eye+mid*ray);
                if (min(g.x,g.y)<0.0) { b = mid; gap = g; } else { a = mid; }
            }
            if (gap.y<gap.x) { return vec2(b,5.0); }
            vec2 height = shell(eye.xz+b*ray.xz);
            return vec2(b,1.0+step(height.x,height.y));
        }
        last = t;
        float stepY = gap.x*0.39;
        float stepX = gap.y*0.269;
        // Increase the minimum stride only on grazing rays that have
        // already spent the near part of the march along the river.
        float reach = max(0.0,float(i)-89.0);
        float stride = 0.013+0.0034*(t-entry)+0.000039*reach*reach;
        t += max(stride,min(stepX,stepY));
    }
    return vec2(limit,0.0);
}

// Two layers of mappedNoise(), 113 columns apart, with one look at their rows.
float mineralAt(vec3 p, float cycles) {
    vec3 v = p*(cycles*64.0/PERIOD_Z);
    float y = floor(v.y);
    float f = fract(v.y);
    float x = v.x+113.0*y;
    vec2 q = vec2(x,x+113.0);
    vec2 i = floor(q);
    vec2 u = fract(q);
    u = u*u*(vec2(3.0)-2.0*u);
    float w = fract(v.z);
    w = w*w*(3.0-2.0*w);
    vec2 rows = vec2(wrapMod(floor(v.z),cycles*64.0),wrapMod(floor(v.z)+1.0,cycles*64.0));
    vec4 a = hashCorners(keyX(vec2(i.x,i.x+1.0)),keyY(rows));
    vec4 b = hashCorners(keyX(vec2(i.y,i.y+1.0)),keyY(rows));
    return mix(mix(mix(a.x,a.y,u.x),mix(a.z,a.w,u.x),w),mix(mix(b.x,b.y,u.y),mix(b.z,b.w,u.y),w),f*f*(3.0-2.0*f));
}

vec4 mapleHit(vec3 eye, vec3 d, vec3 top, float limit) {
    vec3 scale = vec3(1.0,2.31,1.0);
    if (top.y<2.64) { scale.y = 1.71; }
    vec3 u = d*scale;
    vec3 v = (eye-top)*scale;
    float A = dot(u,u);
    float B = dot(v,u);
    float C = dot(v,v)-0.425;
    float disc = B*B-A*C;
    if (disc<=0.0) { return vec4(0.0,0.0,0.0,limit); }
    float nearT = (-B-sqrt(disc))/A;
    if (nearT>limit) { return vec4(0.0,0.0,0.0,limit); }
    float farT = (-B+sqrt(disc))/A;
    float wind = 0.27*sin(0.8*top.x+fract(time)*TAU+top.z*TAU/6.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<3; i++) {
        float dist = mix(nearT,farT,0.13+0.32*float(i));
        if (dist>limit) { break; }
        if (dist<0.03) { continue; }
        vec3 p = eye+d*dist;
        vec3 rel = v+u*dist;
        float span = dot(rel,rel);
        vec2 q = vec2(3.74*p.x-4.62*p.y,p.z*3.0+4.62*p.y);
        float a = 0.0;
        float b = 0.0;
        for (int m = resolution.x<0.0 ? 1 : 0; m<2; m++) {
            vec2 mp = q;
            float period = 108.0;
            if (m==1) { mp = vec2(8.71*p.x+wind,9.0*p.z+6.71*p.y+a); period = 324.0; }
            float value = mappedNoise(mp,period);
            if (m==0) { a = value; } else { b = value; }
        }
        float leaf = mineralAt(p+vec3(0.071*wind,0.012*b,0.0),15.0);
        float density = a*0.32+b*0.17+leaf*0.51;
        if (density<0.488+0.49*span-0.01*maple) { continue; }
        // A vector of length above two carries leaf radiance parameters.
        return vec4(2.0+leaf,b,rel.y+0.4*a,dist);
    }
    return vec4(0.0,0.0,0.0,limit);
}

// Intersect a tapered circular frustum and close each end with a sphere.
// Keep the normal in world coordinates for grazing and wet-bark highlights.
vec4 limbHit(vec3 eye, vec3 ray, vec4 a, vec4 b, float clipDepth, float limit) {
    vec3 axis = b.xyz-a.xyz;
    float len = max(0.001,length(axis));
    axis /= len;
    vec3 q = eye-a.xyz;
    float w = dot(axis,ray);
    float s = dot(axis,q);
    float slope = (b.w-a.w)/len;
    vec3 delta = q-axis*s;
    vec3 v = ray-axis*w;
    float r = a.w+s*slope;
    float k = w*slope;
    float A = dot(v,v)-k*k;
    float B = dot(v,delta)-k*r;
    float C = dot(delta,delta)-r*r;
    float disc = B*B-A*C;
    float d = limit;
    vec3 normal = vec3(0.0);
    if (disc>0.0 && abs(A)>1e-7) {
        float t = (-B-sqrt(disc))/A;
        float h = s+t*w;
        if (h>=0.0 && h<=len && t>clipDepth && t<d) {
            d = t;
            normal = (delta+t*v)-axis*(slope*(r+k*t));
        }
    }
    float nearT = -dot(q,ray);
    vec3 da = q+ray*nearT;
    float da2 = a.w*a.w-dot(da,da);
    if (da2>0.0) {
        float t = nearT-sqrt(da2);
        if (t>clipDepth && t<d) { d = t; normal = q+t*ray; }
    }
    vec3 db = da-axis*len+ray*(w*len);
    float db2 = b.w*b.w-dot(db,db);
    if (db2>0.0) {
        float t = nearT+w*len-sqrt(db2);
        if (t>clipDepth && t<d) { d = t; normal = q-axis*len+t*ray; }
    }
    return vec4(normal,d);
}

vec4 trees(vec3 eye, vec3 ray, float limit) {
    float clipDepth = 0.025;
    vec2 uv = ray.xy/max(ray.z,0.001)*vec2(0.3125,0.45)+vec2(0.5);
    if (rigChanged()) {
        vec3 localDir = transpose(gorgeFrame())*ray;
        uv = localDir.xy/max(localDir.z,0.001)*vec2(0.3125,0.45)+vec2(0.5);
    }
    ivec2 tile = ivec2(clamp(uv,vec2(0.0),vec2(0.99999))*vec2(72.0,48.0));
    vec4 closest = vec4(0.0,0.0,0.0,limit);
    vec4 jump = texelFetch(standTex,tile,0);
    for (int block = resolution.x<0.0 ? 1 : 0; block<2; block++) {
        uint activeSet = uint(jump[block]);
        for (int j = 0; j<14; j++) {
            if (activeSet==0u) { break; }
            uint lowest = activeSet & (~activeSet+1u);
            int col = int(floatBitsToUint(float(lowest)) >> 23u)-127;
            activeSet = activeSet & (activeSet-1u);
            int groupId = block*14+col;
            // Include the two rear stands, cell phase and full branch reach.
            if (!rigChanged() && float(groupId/2)*3.0-13.4>closest.w*ray.z) { return closest; }
            vec4 bits = texelFetch(listTex,tile+ivec2(groupId*72,0),0);
            uint left = uint(bits.x) | (uint(bits.y)<<16u);
            uint right = uint(bits.z) | (uint(bits.w)<<16u);
            for (int i = 0; i<64; i++) {
                uint mask = left;
                int offset = 0;
                if (left==0u) { mask = right; offset = 32; }
                if (mask==0u) { break; }
                uint lowBit = mask & (~mask+1u);
                int index = int(floatBitsToUint(float(lowBit)) >> 23u)-127;
                if (offset==0) { left = left & (left-1u); }
                else { right = right & (right-1u); }
                int id = groupId*64+offset+index;
                vec4 a = texelFetch(branchTex,ivec2(id,0),0);
                vec4 b = texelFetch(branchTex,ivec2(id,1),0);
                if (id%64>=32 || id%64==3) {
                    vec4 leaf = mapleHit(eye,ray,b.xyz,closest.w);
                    if (leaf.w<closest.w) { closest = leaf; }
                }
                vec4 hit = limbHit(eye,ray,a,b,clipDepth,closest.w);
                if (hit.w<closest.w) { closest = hit; }
            }
        }
    }
    return closest;
}

float boxDistance(vec3 p, vec3 b) {
    vec3 q = abs(p)-b;
    return length(max(q,vec3(0.0)))+min(max(q.x,max(q.y,q.z)),0.0);
}

// The abutments spread toward the riverbed. Each stone sits on a
// wavy bed joint, with recessed mortar and a staggered vertical joint.
vec2 pierJoint(vec3 p) {
    float run = p.x+p.z;
    float lift = p.y+0.016*sin(5.27*run+0.38*p.y)+0.012*cos(7.71*p.y-3.9*run);
    float row = floor(lift*3.45);
    return vec2(run*1.85+0.43*row+0.083*sin(7.13*p.y+1.14*run)+0.19*cos(4.27*row),lift*3.45);
}

float pierStone(vec3 p) {
    float apron = 1.0-smoothstep(0.03,1.83,p.y);
    vec3 d = vec3(abs(p.x)-3.44,p.y-0.86,p.z);
    float stone = boxDistance(d,vec3(0.401+0.124*apron,1.009,0.671+0.042*apron))-0.081;
    if (stone>0.08) { return stone; }
    vec2 joint = vec2(0.5)-abs(fract(pierJoint(p))-vec2(0.5));
    float bed = max(0.0,0.026-joint.y*0.29);
    float head = max(0.0,0.017-joint.x*0.54);
    float notch = min(head,joint.y*0.24);
    float chip = 0.0026*sin(33.0*d.x+27.0*d.z-41.0*d.y);
    return stone+0.65*max(bed,notch)+chip;
}

vec2 bridge(vec3 p) {
    float x = abs(p.x);
    float z = abs(p.z)-0.574;
    float y = p.y-2.86+0.071*x*x;
    float plank = boxDistance(vec3(x,y,p.z),vec3(4.27,0.103,0.652));
    float rib = boxDistance(vec3(x,y+0.16,z),vec3(4.14,0.117,0.060));
    float rail = boxDistance(vec3(x,y-0.68,z),vec3(4.16,0.039,0.056));
    float trim = boxDistance(vec3(x,abs(y-0.381)-0.106,z),vec3(4.16,0.021,0.038));
    float pitch = abs(fract(x*2.0+0.5)-0.5)*0.5;
    float post = boxDistance(vec3(pitch,y-0.41,z),vec3(0.028,0.32,0.039));
    float large = abs(fract(x*0.5+0.5)-0.5)*2.0;
    float newel = boxDistance(vec3(large,y-0.456,z),vec3(0.058,0.436,0.057));
    float cap = length(vec3(large,(y-0.952)*0.72,z))-0.071;
    float railings = max(min(min(rail,trim),min(post,newel)),x-4.14);
    float stone = pierStone(p);
    float wood = min(min(plank,rib),railings);
    float metal = min(stone,max(x-4.11,cap));
    if (metal<wood) { return vec2(metal,4.0); }
    return vec2(wood,3.0);
}
vec3 localBridge(vec3 p) {
    return vec3(p.x-gorgeX(14.0),p.y,wrapMod(p.z+4.0,36.0)-18.0);
}

vec2 findBridge(vec3 eye, vec3 ray, float limit) {
    // Intersect the nearest repeated crossing in either direction.
    // A sightline along the deck stays in the same slab.
    float front = 14.0+36.0*ceil((eye.z-14.82)/36.0);
    if (ray.z<0.0) { front = 14.0+36.0*floor((eye.z-13.18)/36.0); }
    float t = 0.0;
    float end = limit;
    if (abs(ray.z)>0.000001) {
        float lo = (front-eye.z-0.83)/ray.z;
        float hi = (front-eye.z+0.83)/ray.z;
        t = max(0.0,min(lo,hi));
        end = min(limit,max(lo,hi));
    } else if (abs(eye.z-front)>0.83) { return vec2(limit,0.0); }
    if (t>=end || min((eye+ray*t).y,(eye+ray*end).y)>4.12) { return vec2(limit,0.0); }
    float prevT = t;
    for (int k = 0; k<100; k++) {
        if (t>=end) { break; }
        vec2 h = bridge(localBridge(eye+t*ray));
        if (h.x<0.0012+0.00034*t) {
            if (h.x<0.0) {
                for (int i = resolution.x<0.0 ? 1 : 0; i<5; i++) {
                    float mid = 0.5*(prevT+t);
                    vec2 sampleHit = bridge(localBridge(eye+mid*ray));
                    if (sampleHit.x>0.0) { prevT = mid; }
                    else { t = mid; h = sampleHit; }
                }
            }
            return vec2(t,h.y);
        }
        prevT = t;
        float bound = 0.814;
        if (h.y>3.5 && h.x<0.11) { bound = 0.628; }
        t += max(0.016,bound*h.x);
    }
    return vec2(limit,0.0);
}

vec3 bridgeLight(vec3 p, vec3 ray, float id) {
    vec3 u = localBridge(p);
    float y = u.y - 2.86 + 0.071 * u.x * u.x;
    float g = mappedNoise(vec2(2.7 * u.x + 5.0 * u.z, y * 66.0), 128.0);
    vec2 e = vec2(0.004, 0.0);
    // The bridge distance at the hit and along each axis, by one call.
    float h = 0.0;
    vec3 grad = vec3(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<4; i++) {
        vec3 at = u;
        if (i==1) { at = u + e.xyy; }
        if (i==2) { at = u + e.yxy; }
        if (i==3) { at = u + e.yyx; }
        float d = bridge(at).x;
        if (i==0) { h = d; }
        if (i==1) { grad.x = d; }
        if (i==2) { grad.y = d; }
        if (i==3) { grad.z = d; }
    }
    vec3 normal = normalize(grad - vec3(h) + vec3(0.000001));
    float shine = pow(sat(dot(reflect(ray, normal), normalize(vec3(0.56, 0.6, 0.92)))), 24.0);
    float rim = pow(1.0 - sat(-dot(ray, normal)), 3.0);
    float amount = 0.35 + 0.92 * sat(normal.y) + 0.22 * g + 0.30 * mineralAt(p, 21.0);
    if (id > 3.5 && y < 0.82) {

        vec2 block = pierJoint(u);
        float rowId = floor(block.y);
        float jx = min(fract(block.x), 1.0 - fract(block.x));
        float jy = min(fract(block.y), 1.0 - fract(block.y));
        float seam = smoothstep(0.015, 0.092, min(jx, jy));
        // Pier grain, weathering and moss, by one call.
        float chip = 0.0;
        float weather = 0.0;
        float mossNoise = 0.0;
        for (int i = resolution.x<0.0 ? 1 : 0; i<3; i++) {
            vec2 mp = block * 5.8;
            float period = 64.0;
            if (i==1) { mp = block * 24.0; period = 128.0; }
            if (i==2) { mp = vec2((u.x + u.z) * 3.6, u.y * 3.2); period = 48.0; }
            float value = mappedNoise(mp, period);
            if (i==0) { chip = value; }
            if (i==1) { weather = value; }
            if (i==2) { mossNoise = value; }
        }
        float stoneVar = 0.38 * hash21(ivec2(floor((vec2(floor(block.x), rowId))*vec2(71.0,83.0)+vec2(4.0,3.0)))) + 0.30 * chip + 0.32 * weather;
        vec3 rockCol = mix(vec3(0.018, 0.017, 0.016), vec3(0.118, 0.106, 0.088), seam * stoneVar);
        float mossMask = sat((1.0 - smoothstep(0.25, 2.25, p.y)) * 0.72 + (1.0 - seam) * 0.55) * smoothstep(0.19, 0.65, 0.71*mossNoise+0.29*weather);
        vec3 mossCol = mix(vec3(0.022, 0.044, 0.012), vec3(0.068, 0.096, 0.022), weather);
        rockCol = mix(rockCol, mossCol, mossMask * 0.88);
        float wetBand = 1.0 - smoothstep(0.05, 0.68, p.y);
        rockCol *= (1.0 - 0.46 * wetBand);
        return rockCol * amount + vec3(0.45, 0.38, 0.28) * wetBand * shine * 0.18;
    }
    float joints = abs(fract(4.41 * u.x) - 0.5);
    vec3 varnish = mix(vec3(0.115, 0.010, 0.005), vec3(0.32, 0.042, 0.014), g);
    varnish *= 0.28 + 0.72 * smoothstep(-0.21, 0.036, y);
    if (y < 0.108 && abs(u.z) < 0.61) { varnish *= 1.0 - 0.40 * smoothstep(0.42, 0.5, joints); }
    if (y > 0.699 || id > 3.5) { varnish = vec3(0.045, 0.028, 0.018); }
    return varnish * amount + vec3(0.96, 0.68, 0.34) * (0.11 * rim + 0.48 * shine);
}

// Wet cambium and flecks of lichen wrap around the lifted roots.
vec3 bark(vec3 p, vec3 n, vec3 d, float depth, float t) {
    float x = p.x+0.21*p.y;
    float y = p.y;
    // Bark grain, fissures, lichen, scale and canopy shade, by one call.
    float r = 0.0;
    float fissure = 0.0;
    float lichen = 0.0;
    float scale = 0.0;
    float canopyShade = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<5; i++) {
        vec2 mp = vec2(x*8.4-4.28*y,p.z*7.0+2.87*y);
        float period = 252.0;
        if (i==1) { mp = vec2(x*24.3+9.6*y+0.65*r,p.z*24.0-9.35*y+1.46*r); period = 864.0; }
        if (i==2) { mp = vec2(11.4*p.x+16.61*y,p.z*21.0-12.7*p.x); period = 756.0; }
        if (i==3) { mp = vec2(57.8*p.x+41.4*y,p.z*53.0+28.0*y); period = 1908.0; }
        if (i==4) { mp = vec2(p.x*1.9-0.61*y+0.14*cos(t),p.z*1.5-0.28*y); period = 54.0; }
        float value = mappedNoise(mp,period);
        if (i==0) { r = value; }
        if (i==1) { fissure = value; }
        if (i==2) { lichen = value; }
        if (i==3) { scale = value; }
        if (i==4) { canopyShade = value; }
    }
    float footprint = smoothstep(6.0,16.5,depth);
    scale = mix(scale,0.5,0.84*footprint);
    float groove = smoothstep(0.008,0.135,abs(fissure-0.60));
    float dry = smoothstep(0.13,0.74,y+0.36*r-0.12);
    float sun = smoothstep(0.32,0.72,canopyShade+0.25*(lichen-0.50));
    vec3 light = normalize(vec3(0.35,0.56,0.63));
    vec3 perturbed = normalize(n+vec3(fissure-0.42,scale-0.5,lichen-0.50)*(0.32+0.19*r));
    float lambert = sat(dot(perturbed,light));
    float rim = pow(1.0-sat(dot(-d,perturbed)),3.0);
    float moist = pow(sat(dot(reflect(d,perturbed),light)),18.0);
    vec3 wood = mix(vec3(0.073,0.054,0.041),vec3(0.209,0.150,0.106),0.41*scale+0.59*r);
    vec3 shell = mix(wood,vec3(0.221,0.206,0.181),smoothstep(0.67,0.85,lichen+0.13*scale));
    float mottled = (0.62+0.73*scale)*(0.62+0.38*groove);
    vec3 base = shell*mottled*(0.18+0.82*dry);
    vec3 indirect = vec3(0.124,0.136,0.148)*(0.55+0.45*perturbed.y);
    vec3 key = vec3(1.06,0.87,0.68)*(0.11+1.11*sun*sunbeams)*(lambert*0.75+0.74*rim);
    vec3 sideFill = vec3(0.161,0.149,0.129)*sat(dot(perturbed,normalize(vec3(gorgeX(p.z)-p.x,1.9,1.8))))*dry;
    vec3 wet = vec3(0.84,0.72,0.61)*(sun+0.10)*(0.013*rim+moist*(0.116-0.097*dry));
    float caustic = sq(sat(0.65-0.5*cos(10.0*y+1.64*sin(4.0*p.x+t)+0.71*r)));
    float bounce = smoothstep(0.35,0.92,r+0.42*scale)*caustic;
    vec3 waterFill = vec3(0.098,0.054,0.014)*bounce*sat(1.25-y)*sat(0.37-perturbed.y);
    float cavity = smoothstep(0.02,0.72,y)*0.49+0.51;
    return base*(indirect+key+sideFill)*cavity+wet+waterFill;
}
vec3 fallColor(vec3 p, vec3 m, vec3 d) {
    float leaf = m.x - 2.0;
    float fleck = m.y;
    float vein = mineralAt(p, 24.0);
    float cluster = 0.0;
    float tone = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        vec2 mp = vec2(p.x * 1.55 + 0.38 * p.y, p.z * 1.0);
        float period = 36.0;
        if (i==1) { mp = vec2(0.62 * p.x, p.z * 0.5 + p.y * 0.64); period = 18.0; }
        float value = mappedNoise(mp, period);
        if (i==0) { cluster = value; } else { tone = value; }
    }
    float scarletMix = smoothstep(0.30, 0.72, 0.52 * tone + 0.30 * cluster + 0.18 * vein);
    float goldMix = smoothstep(0.56, 0.84, 0.60 * tone + 0.25 * vein + 0.15 * fleck);
    vec3 deepCrimson = vec3(0.185, 0.018, 0.007);
    vec3 brightScarlet = vec3(0.521, 0.083, 0.021);
    vec3 flameGold = vec3(0.62, 0.255, 0.022);
    vec3 base = mix(deepCrimson, brightScarlet, scarletMix);
    base = mix(base, flameGold, goldMix * (0.55 + 0.45 * warmth));
    base = mix(vec3(0.038, 0.054, 0.010), base, smoothstep(0.37, 0.835, maple * 0.56 + 0.64 * cluster));
    float sapling = smoothstep(1.45, 3.35, p.y);
    base = mix(vec3(0.062, 0.088, 0.014) * cluster, base, 0.18 + 0.82 * sapling);
    float sun = pow(sat(dot(d, normalize(vec3(0.24, 0.22, 0.96)))), 7.0);
    float glow = sat(0.38 + m.z * 0.54 + 0.42 * fleck + 0.56 * leaf - 0.72 * cluster);
    float rear = sat(1.42 - 0.22 * abs(p.x - gorgeX(p.z)));
    float light = (0.09 + 0.78 * glow * glow + 0.22 * vein) * (0.34 + 0.82 * rear);
    light *= (0.24 + 0.96 * vein) * (0.40 + 0.60 * leaf) * (0.81 + 1.84 * sun * sunbeams);
    vec3 trans = mix(vec3(0.95, 0.24, 0.035), vec3(1.12, 0.56, 0.10), goldMix);
    return base * light + vec3(0.014, 0.008, 0.005) + trans * smoothstep(0.66, 0.96, vein * 0.65 + glow * 0.35) * glow * rear * 0.78;
}

vec3 rockLight(vec3 p, vec3 dir, float dist, bool cliff) {
    vec3 lightDir = normalize(vec3(0.43,0.51,0.82));
    float epsilon = min(0.136,0.016+0.0021*dist);
    vec2 edge = vec2(epsilon,0.0);
    // Bed height, slope, concavity and shadow lookahead, by one call.
    vec4 layer = vec4(0.0);
    vec2 bedRise = vec2(0.0);
    float bedConc = 0.0;
    float overBed = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<10; i++) {
        vec2 at = p.xz+lightDir.xz*0.39;
        if (i==1) { at = p.xz; }
        if (i==2) { at = p.xz-edge; }
        if (i==3) { at = p.xz+edge; }
        if (i==4) { at = p.xz-edge.yx; }
        if (i==5) { at = p.xz+edge.yx; }
        if (i==6) { at = p.xz+vec2(0.085,0.0); }
        if (i==7) { at = p.xz-vec2(0.085,0.0); }
        if (i==8) { at = p.xz+vec2(0.0,0.085); }
        if (i==9) { at = p.xz-vec2(0.0,0.085); }
        vec4 sampleBed = readBed(at);
        if (i==0) {
            overBed = sampleBed.x;
            if (cliff) { break; }
        }
        if (i==1) { layer = sampleBed; }
        if (i==2) { bedRise.x = sampleBed.x; }
        if (i==3) { bedRise.x -= sampleBed.x; }
        if (i==4) { bedRise.y = sampleBed.x; }
        if (i==5) { bedRise.y -= sampleBed.x; }
        if (i==6) { bedConc = sampleBed.x; }
        if (i>6) { bedConc += sampleBed.x; }
    }
    vec3 n = vec3(0.0);
    float concavity = 0.0;
    float over = overBed-p.y-0.39*lightDir.y;
    if (!cliff) {
        n = normalize(vec3(bedRise.x,2.0*epsilon,bedRise.y));
        concavity = 0.25*bedConc-p.y;
    } else {
        vec2 u = wallSpace(p);
        // Wall height and slope, by one call.
        vec2 wallRise = vec2(0.0);
        for (int i = resolution.x<0.0 ? 1 : 0; i<5; i++) {
            vec2 at = u;
            if (i==1) { at = u+edge; }
            if (i==2) { at = u-edge; }
            if (i==3) { at = u+edge.yx; }
            if (i==4) { at = u-edge.yx; }
            vec4 sampleWall = readWall(at);
            if (i==0) { layer = sampleWall; }
            if (i==1) { wallRise.x = sampleWall.x; }
            if (i==2) { wallRise.x -= sampleWall.x; }
            if (i==3) { wallRise.y = sampleWall.x; }
            if (i==4) { wallRise.y -= sampleWall.x; }
        }
        n = normalize(vec3(-1.0,wallRise.x*sign(u.x)/(2.0*epsilon),
                          wallRise.y/(2.0*epsilon)))*sign(u.x);
        // Cliff concavity and shadow lookahead, by one call.
        float cliffSum = 0.0;
        float overCliff = 0.0;
        for (int i = resolution.x<0.0 ? 1 : 0; i<5; i++) {
            vec3 at = p+vec3(0.0,0.095,0.0);
            if (i==1) { at = p-vec3(0.0,0.095,0.0); }
            if (i==2) { at = p+vec3(0.0,0.0,0.095); }
            if (i==3) { at = p-vec3(0.0,0.0,0.095); }
            if (i==4) { at = p+lightDir*0.39; }
            float g = cliffGap(at);
            if (i==0) { cliffSum = g; }
            else if (i<4) { cliffSum += g; }
            else { overCliff = g; }
        }
        concavity = -0.25*cliffSum;
        over = max(over,-overCliff);
    }
    vec2 q = vec2(3.82*p.x+3.38*p.y,p.z*3.0-2.11*p.y);
    if (cliff) { q = vec2(p.y*4.23+p.x*0.68,p.z*3.0+0.47*p.y); }
    // Rock mineral layers, by one call.
    float grain = 0.0;
    float salt = 0.0;
    float mica = 0.0;
    float dust = 0.0;
    float quartz = 0.0;
    float jointVal = 0.0;
    float grains = 0.0;
    float lichen = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<8; i++) {
        vec3 at = p;
        float cycles = 7.0;
        if (i==1) { cycles = 18.0; }
        if (i==2) { at = p+vec3(1.32,0.0,0.0); cycles = 47.0; }
        if (i==3) { cycles = 76.0; }
        if (i==4) { cycles = 31.0; }
        if (i==5) { at = p*vec3(1.1,1.83,1.0)+vec3(0.047*grain); cycles = 3.0; }
        if (i==6) { at = p+vec3(0.0,0.51,0.13); cycles = 36.0; }
        if (i==7) { cycles = 15.0; }
        float value = mineralAt(at,cycles);
        if (i==0) { grain = value; }
        if (i==1) { salt = value; }
        if (i==2) { mica = value; }
        if (i==3) { dust = value; }
        if (i==4) { quartz = value; }
        if (i==5) { jointVal = value; }
        if (i==6) { grains = value; }
        if (i==7) { lichen = value; }
    }
    float fissure = 0.0;
    float sunNoise = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        vec2 mp = q*vec2(2.6,0.5)+vec2(0.28*grain,0.0);
        float period = 54.0;
        if (i==1) { mp = vec2(p.x*1.27-p.y*1.06,p.z*0.75-1.02*p.y); period = 27.0; }
        float value = mappedNoise(mp,period);
        if (i==0) { fissure = value; } else { sunNoise = value; }
    }
    // Fade unresolved grit into the mean albedo as the viewing footprint grows.
    float footprint = dist/(max(1.0,min(resolution.x,resolution.y))*max(0.22,abs(dot(dir,n))));
    dust = mix(dust,0.5,smoothstep(0.004,0.025,footprint));
    mica = mix(mica,0.5,smoothstep(0.008,0.027,footprint));
    quartz = mix(quartz,0.5,smoothstep(0.014,0.047,footprint));
    salt = mix(salt,0.5,smoothstep(0.022,0.063,footprint));
    float joint = abs(2.0*jointVal-1.0);
    float mineral = (0.48+0.70*grain+0.56*salt)*(0.39+0.74*mica+0.43*dust);
    float tone = (0.35+layer.y*0.42+0.36*quartz)*min(1.58,mineral);
    float crack = mix(0.28,1.0,smoothstep(0.015,0.12,joint));
    tone *= crack;
    float inclusion = smoothstep(0.72,0.93,0.85*mica+0.15*grain);
    float band = 1.0-smoothstep(0.01,0.10,abs(fissure-0.62));

    float moisture = 1.0-smoothstep(0.0,0.27+0.083*grain,p.y-readFlow(p.xz).x);
    float moss = smoothstep(0.36,0.68,0.59*layer.z+0.45*grain+0.33*n.y+0.26*quartz-0.38)*(1.0-moisture);
    vec3 stone = mix(vec3(0.052,0.052,0.065),vec3(0.23,0.214,0.179),layer.y);
    stone *= tone*(0.67+0.68*grain+0.65*inclusion+0.36*band);
    float pad = smoothstep(0.44,0.79,n.y)*smoothstep(0.47,0.74,0.45*grain+0.26*layer.z+0.39*salt);
    moss = max(0.72*moss,pad*(1.0-moisture));
    vec3 velvet = mix(vec3(0.018,0.038,0.014),vec3(0.201,0.249,0.029),smoothstep(0.30,0.80,0.61*grain+0.39*dust));
    stone = mix(stone,velvet*mineral,moss);
    float ao = smoothstep(0.0,0.09,layer.w)*0.68+0.32;
    ao *= 0.46+0.54*(1.0-smoothstep(-0.034,0.024,concavity));
    ao *= 0.44+0.56*(1.0-smoothstep(-0.13,0.15,over));
    vec3 micro = normalize(n+vec3(salt-0.5,grain-0.5,mica-0.5)*(0.48-0.22*moisture));
    float lambert = sat(dot(micro,lightDir));

    float sun = smoothstep(0.35,0.81,sunNoise+salt*0.14);
    vec3 fill = vec3(0.405,0.47,0.537)*(0.65+0.35*sat(micro.y));
    vec3 col = stone*(fill+vec3(1.15,0.72,0.36)*lambert*(sun*1.58*sunbeams+0.12))*ao;
    float rim = 0.02+0.73*pow(1.0-sat(dot(micro,-dir)),4.0);
    vec3 sky = vec3(0.38,0.49,0.72)*smoothstep(-0.1,0.58,reflect(dir,micro).y);
    float glint = pow(sat(dot(reflect(dir,micro),lightDir)),33.0);
    float polish = pow(sat(dot(reflect(dir,micro),normalize(vec3(0.17,0.35,0.93)))),57.0);
    col = mix(col*(1.0-0.64*moisture),sky,moisture*(0.036+rim));
    col += vec3(1.03,0.79,0.43)*moisture*(0.09+0.91*sun)*polish*ao;
    float aggregate = 0.059+1.45*grains+0.49*lichen;
    col *= mix(aggregate,1.0,smoothstep(5.0,15.0,dist));
    // A narrow hollow along each stone catches fallen maple leaves.
    if (!cliff && dist<13.0 && n.y>0.48 && p.y>0.021) {
        vec2 group = vec2(p.x*4.0,p.z*4.25);
        vec2 cell = floor(group);
        vec2 key = vec2(cell.x,wrapMod(cell.y,153.0));
        float a = hash21(ivec2(floor((key)*vec2(71.0,83.0)+vec2(4.0,3.0))));
        vec2 offset = vec2(hash21(ivec2(floor((key+vec2(21.73))*vec2(71.0,83.0)+vec2(4.0,3.0)))),hash21(ivec2(floor((key+vec2(63.81))*vec2(71.0,83.0)+vec2(4.0,3.0)))))-vec2(0.5);
        vec2 point = fract(group)-vec2(0.5)-0.413*offset;
        float phi = 6.28*a;
        vec2 rot = point*cos(phi)+vec2(-point.y,point.x)*sin(phi);
        float blade = abs(atan(abs(rot.x),rot.y+0.000001));
        float shape = 0.159+0.079*cos(8.0*blade)+0.033*cos(16.0*blade);
        float size = shape*(1.0-smoothstep(1.69,2.89,blade));
        float lamina = 1.0-smoothstep(size-0.043,size+0.038,length(rot));
        float gather = smoothstep(0.65,0.89,0.39*a+0.45*grain+0.29*moss+0.19*leaves);
        float lit = (0.431+0.79*sun+0.417*lambert)*(0.8+0.25*sign(rot.x));
        vec3 amber = mix(vec3(0.29,0.011,0.001),vec3(0.59,0.181,0.011),a*a);
        col = mix(col,amber*lit*ao,lamina*gather*(1.0-smoothstep(6.0,13.0,dist))*smoothstep(0.021,0.17,p.y)*smoothstep(0.48,0.70,n.y)*leaves);
    }
    return col+vec3(1.2,0.81,0.41)*sun*(glint*(0.15+1.71*moisture)+rim*0.13)*ao;
}
vec3 water(vec3 p, vec3 ray, float dist) {
    vec4 bed = readBed(p.xz);
    vec2 off = vec2(0.028 + 0.0014 * dist, 0.0);
    // Flow height and slope on both sides of each axis, by one call.
    vec4 flow = vec4(0.0);
    vec2 flowRise = vec2(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<5; i++) {
        vec2 at = p.xz;
        if (i==1) { at = p.xz - off; }
        if (i==2) { at = p.xz + off; }
        if (i==3) { at = p.xz - off.yx; }
        if (i==4) { at = p.xz + off.yx; }
        vec4 sampleFlow = readFlow(at);
        if (i==0) { flow = sampleFlow; }
        if (i==1) { flowRise.x = sampleFlow.x; }
        if (i==2) { flowRise.x -= sampleFlow.x; }
        if (i==3) { flowRise.y = sampleFlow.x; }
        if (i==4) { flowRise.y -= sampleFlow.x; }
    }
    vec3 n = normalize(vec3(flowRise.x, 2.0 * off.x, flowRise.y));
    float x = p.x - gorgeX(p.z);
    // Advect the foam with the surface. Long streamwise cells keep the
    // fine strands attached to their wakes as the boat heads upstream.
    vec2 u = vec2(x, p.z + 18.0 * fract(time));
    u.x += 0.013 * flow.w + 0.046 * flow.z + 0.024 * sin(12.0 * x + u.y * TAU / 3.0);
    float stamp = TAU*fract(time);
    // Foam strands, bubbles, standing ripples and grit, by one call.
    float fold = 0.0;
    float streakA = 0.0;
    float streakB = 0.0;
    float bubble = 0.0;
    float driftWave = 0.0;
    float grit = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<5; i++) {
        vec2 mp = u * vec2(11.0, 2.0);
        float period = 36.0;
        if (i==1) { mp = u * vec2(23.0, 3.5) + vec2(0.65 * streakA, 0.0); period = 63.0; }
        if (i==2) { mp = u * vec2(37.0, 4.5) + vec2(0.39 * streakB, 0.0); period = 81.0; }
        if (i==3) { mp = vec2(9.4*fold+0.64*streakB,4.75*p.z+0.32*cos(stamp)); period = 171.0; }
        if (i==4) { mp = vec2(67.0*fold+0.56*driftWave,(174.0/PERIOD_Z)*p.z+0.35*sin(stamp)); period = 174.0; }
        float value = mappedNoise(mp, period);
        if (i==0) { streakA = value; fold = x+0.019*flow.z+0.027*streakA; }
        if (i==1) { streakB = value; }
        if (i==2) { bubble = value; }
        if (i==3) { driftWave = value; }
        if (i==4) { grit = value; }
    }
    float footprint = smoothstep(1.8, 10.0, dist);
    bubble = mix(bubble, 0.5, 0.96 * footprint);
    n = normalize(n + vec3(streakB - 0.5, 0.35 * (bubble - 0.5), streakA - 0.5) * (0.20 + 0.18 * flow.y));

    // Carry fine breaking curls over slower, oblique standing ripples.
    // The long axis of each curl follows the local channel bend.
    float cap0 = TAU*(0.94*streakB+1.08*bubble+0.32*driftWave);
    float cap1 = TAU*(1.19*driftWave+1.28*flow.w+0.79*bubble);
    float flank = 0.5-0.5*cos(cap1+sin(cap0));
    float micro = (sin(cap0)+0.61*sin(cap1+1.7*flank))*0.052;
    float small = (sin(cap1)+0.47*sin(cap0+cap1))*0.064;
    float freshet = (1.0-footprint)*(0.53+0.38*rapids+0.81*flow.y);
    n = normalize(n+vec3(micro,0.0,small)*freshet);
    float tick = (grit-0.5)*(1.0-footprint);
    n = normalize(n+vec3(0.174,0.0,0.118)*tick);
    vec3 dir = reflect(ray, n);
    float sky = smoothstep(0.10, 0.52, dir.y - 0.48 * abs(dir.x) - 0.068 * abs(p.x));
    vec3 mapleRefl = mix(vec3(0.042, 0.046, 0.032), vec3(0.16, 0.081, 0.044), smoothstep(-0.10, 0.44, dir.y + 0.34 * dir.x + 0.36 * flow.w));
    vec3 env = mix(mapleRefl, vec3(0.68, 0.78, 0.81), sky * 0.82);
    float fres = 0.045 + 0.54 * pow(1.0 - sat(-dot(n, ray)), 3.8);
    float shallow = smoothstep(-0.38, -0.02, bed.x);
    vec3 body = mix(vec3(0.019, 0.089, 0.103), vec3(0.043, 0.128, 0.115) * (0.45 + 0.55 * bed.y), shallow);
    float stone = smoothstep(0.17,0.91,bed.y+0.29*driftWave);
    body *= (0.54+0.63*stone+0.33*grit);
    vec3 col = mix(body, env, fres);
    float underBridge = abs(wrapMod(p.z+4.0,36.0)-18.0);
    float vault = smoothstep(0.62,1.26,underBridge);
    float coast = 1.0-smoothstep(1.9,3.7,abs(x)+0.33*streakA);
    col *= (0.48+0.52*coast)*(0.42+0.58*vault);
    float glint = pow(sat(dot(dir, normalize(vec3(0.22, 0.34, 0.90)))), 92.0);
    col += vec3(0.54, 0.46, 0.30) * glint * (0.38 + sunbeams) * (0.17+0.83*vault);

    float rockWake = sat(flow.y * 0.95 + 0.20 * smoothstep(-0.08, 0.01, bed.x));
    float braid = sat(streakA * 0.44 + streakB * 0.38 + flow.z * 0.18);
    float crest = sat(flow.z * 0.35 + flow.w * 0.25 + streakB * 0.25 + bubble * 0.15);
    float laceWeb = smoothstep(0.38, 0.785, braid * 0.62 + rockWake * (0.46 + 0.26 * rapids) - 0.14);
    float fineThreads = smoothstep(0.56, 0.88, streakB * 0.52 + bubble * 0.28 + rockWake * 0.38);
    float aerated = sat(laceWeb * (0.38 + 0.48 * crest) + fineThreads * 0.36 * rockWake);

    // Isolate folds along the ridges of turbulent water. Let deep water
    // show through between pearly crests instead of painting the bank white.
    float filament = 1.0-smoothstep(0.006,0.065+footprint*0.09,abs(0.37*streakB+0.35*flow.z+0.28*bubble-0.56));
    float cont = smoothstep(0.02,0.50,flow.y+flow.z*0.13);
    float tendril = (0.42+0.41*flank)*(1.0-footprint)*filament;
    float stream = (0.04+cont*0.37)*tendril+0.12*cont*streakB;
    aerated = sat(aerated*(0.74+0.32*bubble)+stream);
    vec3 aquaChurn = mix(vec3(0.14, 0.28, 0.28), vec3(0.68, 0.76, 0.78), sat(0.35 + 0.45 * braid + 0.20 * n.y));
    vec3 foamCrest = vec3(0.88, 0.90, 0.89) * (0.72 + 0.28 * bubble);
    vec3 foamCol = mix(aquaChurn, foamCrest, smoothstep(0.38, 0.84, aerated * (0.68 + 0.42 * bubble)));
    float wash = (0.11+0.89*cont)*smoothstep(0.46,0.66,0.34*braid+0.31*streakB+0.35*grit);
    float glimmer = smoothstep(0.69,0.96,0.56*flank+0.44*bubble)*(1.0-footprint);
    col += vec3(0.48,0.49,0.44)*glimmer*(0.14+0.58*glint)*coast;
    col *= 0.915+0.38*tick;
    float drop = smoothstep(0.015,0.167,flow.x)*smoothstep(0.03,0.31,flow.y);
    float spiral = smoothstep(0.25,0.81,0.28*streakB+0.39*flank+0.41*grit);
    float jets = drop*(0.61*spiral+0.29*filament);
    float streamers = cont*(1.0-smoothstep(0.005,0.096,abs(fold*0.035+streakB-0.49)));
    float foam = aerated*(0.31+0.20*tick+0.21*spiral)+0.27*wash+0.43*jets+0.25*streamers;
    return mix(col,foamCol,sat(foam)*(0.64+0.36*coast));
}

vec3 background(vec3 ray) {
    float yUp = sat(ray.y);
    vec3 skyLow = vec3(0.84, 0.78, 0.64);
    vec3 skyHigh = vec3(0.64, 0.72, 0.78);
    vec3 col = mix(skyLow, skyHigh, smoothstep(0.08, 0.58, yUp));
    float glow = pow(sat(dot(ray, normalize(vec3(0.18, 0.32, 0.93)))), 14.0);
    col += glow * vec3(0.24, 0.16, 0.08) * (0.55 + 0.45 * sunbeams);

    for (int i = resolution.x<0.0 ? 1 : 0; i < 3; i++) {
        float idx = float(i);
        vec3 p = gorgeEye() + (48.0 - 6.0 * idx) * ray;
        float along = p.x;
        if (rigChanged()) {
            // Beyond the original frame the hills follow the horizon.
            float turn = atan(abs(ray.x), max(0.0000001,abs(ray.z)));
            if (turn > 0.85) {
                along += sign(ray.x) * (48.0 - 6.0 * idx) * length(ray.xz) * (0.7513 + 0.66 * (turn - 0.85) - sin(turn));
            }
        }
        vec2 uv = vec2(along + 0.20 * p.y, p.y);
        float height = 12.2 - 3.29 * idx + 0.46 * abs(p.x);
        float large = mineralAt(p + vec3(11.26 * idx), 1.0);
        float group = 0.0;
        float brush = 0.0;
        float fleck = 0.0;
        for (int m = resolution.x<0.0 ? 1 : 0; m<3; m++) {
            vec2 mp = uv * vec2(0.38, 0.46) + vec2(idx * 25.0);
            float period = 256.0;
            if (m==1) { mp = uv * vec2(2.45, 2.40) + vec2(3.7 * idx); }
            if (m==2) { mp = uv * 6.8 + vec2(17.0 * idx); period = 128.0; }
            float value = mappedNoise(mp, period);
            if (m==0) { group = value; }
            if (m==1) { brush = value; }
            if (m==2) { fleck = value; }
        }
        float edge = height + 3.4 * group + 1.55 * large + 0.78 * brush + 0.38 * fleck;
        float cover = smoothstep(-0.22, 0.45, edge - p.y);
        vec3 mistBase = mix(vec3(0.39, 0.353, 0.301), vec3(0.055, 0.071, 0.102), idx * 0.46);
        vec3 autumnWash = mix(vec3(0.12, 0.134, 0.093), vec3(0.27, 0.118, 0.038), smoothstep(0.32, 0.78, group * 0.65 + brush * 0.35));
        vec3 treesFar = mistBase + autumnWash * (0.125 + 0.68 * sq(0.40 * brush + 0.40 * group + 0.20 * fleck));
        treesFar *= 0.583+0.36*group+0.47*brush+0.14*fleck;
        col = mix(col, treesFar, cover);
    }
    return min(col, vec3(0.96, 0.93, 0.86));
}

vec3 airLight(vec3 eye, vec3 ray, float depth, vec3 col, float t) {
    float horizon = smoothstep(17.0,25.5,depth);
    float low = 1.0-smoothstep(0.024,0.42,abs(ray.y));
    float haze = 1.0-exp(-max(0.0,depth-3.72)*(0.007+0.009*mist));
    vec3 sun = normalize(vec3(0.31,0.35,0.93));
    float glare = pow(sat(dot(ray,sun)),11.0);
    vec3 fog = vec3(0.431,0.398,0.351)+vec3(0.62,0.367,0.111)*glare;
    vec3 color = mix(col,fog,haze*haze);
    if (horizon>0.0) { color = mix(color,background(ray),horizon); }
    float beam = 0.0;
    float vapor = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<7; i++) {
        if (abs(ray.z)<0.00001) { break; }
        float z = (floor(eye.z/3.0)+sign(ray.z)*float(i)+0.5)*3.0;
        float d = (z-eye.z)/ray.z;
        if (d<0.08 || d>=depth) { continue; }
        vec3 p = eye+ray*d;
        float fade = smoothstep(0.32,2.7,d)*smoothstep(0.0,1.96,depth-d)*(1.0-smoothstep(13.0,18.0,d));
        vec2 q = p.xz-p.y*sun.xz/sun.y;
        float a = 0.0;
        float b = 0.0;
        for (int m = resolution.x<0.0 ? 1 : 0; m<2; m++) {
            vec2 mp = q*vec2(0.96,0.5);
            float period = 18.0;
            if (m==1) { mp = q*vec2(5.7,3.0)+vec2(0.17*sin(t),0.0); period = 108.0; }
            float value = mappedNoise(mp,period);
            if (m==0) { a = value; } else { b = value; }
        }
        beam += smoothstep(0.57,0.82,0.76*a+0.24*b)*fade;
        vapor += a*exp(-sq((p.y-0.42)*1.72))*fade;
    }
    color += vec3(0.067,0.057,0.044)*mist*low*vapor+vec3(0.101,0.074,0.042)*beam*(0.16+glare)*sunbeams;
    if (leaves>0.0) {
        for (int j = resolution.x<0.0 ? 5 : 4; j>=0; j--) {
            if (abs(ray.z)<0.00001) { break; }
            float iz = floor(eye.z/3.0)+sign(ray.z)*float(j);
            float z = (iz+0.34)*3.0;
            float d = (z-eye.z)/ray.z;
            if (d<0.9 || d>=depth || d>12.0) { continue; }
            vec2 p = (eye+d*ray).xy;
            float phase = t+wrapMod(iz,12.0)*1.276;
            vec2 uv = (p+vec2(0.26*sin(phase),t*3.0/TAU+0.16*cos(phase)))*2.0;
            vec2 c = floor(uv);
            vec2 cell = vec2(c.x+wrapMod(iz,12.0)*9.0,wrapMod(c.y,6.0));
            float a = hash21(ivec2(floor((cell)*vec2(71.0,83.0)+vec2(4.0,3.0))));
            if (a<0.839) { continue; }
            float b = hash21(ivec2(floor((cell+vec2(3.6,2.1))*vec2(71.0,83.0)+vec2(4.0,3.0))));
            vec2 q = fract(uv)-vec2(0.16+0.68*b,0.21+0.57*hash21(ivec2(floor((cell+vec2(7.2))*vec2(71.0,83.0)+vec2(4.0,3.0)))));
            float r = phase+7.93*b;
            vec2 blade = vec2(q.x*cos(r)-q.y*sin(r),q.y*cos(r)+q.x*sin(r));
            blade.x *= 1.12+1.94*sq(sin(r+t));
            float lobe = cos(5.0*atan(blade.x,blade.y+0.000001));
            float opacity = 1.0-smoothstep(0.038,0.056+0.002*d,length(blade)-0.017*lobe);
            float fade = smoothstep(0.13,0.43,p.y)*smoothstep(0.9,2.1,d)*(1.0-smoothstep(9.0,12.0,d));
            color = mix(color,vec3(0.55,0.034+0.21*b,0.009),opacity*fade*sat(1.51*leaves));
        }
    }
    return color;
}

vec3 crownField(vec3 p) {
    float x = abs(p.x-gorgeX(p.z));
    if (x<2.22) { return vec3(3.24-x,0.0,0.0); }
    float grove = 0.0;
    float tuft = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        vec2 mp = p.xz*vec2(0.21,8.0/36.0);
        float period = 8.0;
        if (i==1) { mp = p.xz*vec2(0.82,31.0/36.0); period = 31.0; }
        float value = mappedNoise(mp,period);
        if (i==0) { grove = value; } else { tuft = value; }
    }
    float shoulderX = x+1.3*grove+0.57*tuft;
    float rim = smoothstep(4.9,8.3,shoulderX);
    float roof = 6.42+rim*(1.76+3.82*grove)+2.51*tuft;
    float edge = max(p.y-roof,4.8-shoulderX+0.42*(p.y-8.63));
    // The boughs end at different heights below.
    edge = max(edge,5.83+1.21*tuft+0.92*grove-p.y);
    return vec3(edge,rim,tuft);
}

vec4 highForest(vec3 eye, vec3 ray, float depth) {
    float top = max(0.0,eye.y-14.7)/max(0.0001,-ray.y)+max(0.0,5.38-eye.y)/max(0.0001,ray.y);
    if (top>72.0 || top>=depth) { return vec4(0.0,0.0,0.0,depth); }
    float d = max(top,0.83);
    float prev = d;
    vec3 field = vec3(0.0);
    vec3 p = eye;
    bool inCrown = false;
    for (int j = 0; j<35; j++) {
        p = eye+ray*d;
        if (p.y<5.37 || p.y>14.91 || d>depth || d>68.0) { return vec4(0.0,0.0,0.0,depth); }
        field = crownField(p);
        if (field.x<0.51) {
            float detail = mineralAt(p,2.0);
            if (field.x<0.85*(detail-0.50)) { inCrown = true; break; }
        }
        prev = d;
        d += clamp(0.38*field.x+0.17,0.19,1.56);
    }
    if (!inCrown) { return vec4(0.0,0.0,0.0,depth); }
    for (int k = resolution.x<0.0 ? 1 : 0; k<4; k++) {
        float m = (prev+d)*0.5;
        p = eye+ray*m;
        field = crownField(p);
        float d2 = 0.0;
        float d9 = 0.0;
        for (int s = resolution.x<0.0 ? 1 : 0; s<2; s++) {
            float cycles = 2.0;
            if (s==1) { cycles = 9.0; }
            float value = mineralAt(p,cycles);
            if (s==0) { d2 = value; } else { d9 = value; }
        }
        float edge = 0.85*(d2-0.5)+0.14*(d9-0.5);
        if (field.x<edge) { d = m; } else { prev = m; }
    }
    p = eye+ray*d;
    float sunField = 0.0;
    for (int s = resolution.x<0.0 ? 1 : 0; s<2; s++) {
        vec3 at = p;
        if (s==1) { at = p+vec3(0.24,0.38,0.41); }
        vec3 sampleField = crownField(at);
        if (s==0) { field = sampleField; } else { sunField = sampleField.x; }
    }
    float group = 0.0;
    float tip = 0.0;
    for (int s = resolution.x<0.0 ? 1 : 0; s<2; s++) {
        float cycles = 3.0;
        if (s==1) { cycles = 13.0; }
        float value = mineralAt(p,cycles);
        if (s==0) { group = value; } else { tip = value; }
    }
    float red = mappedNoise(p.xz*vec2(0.39,16.0/36.0)+vec2(14.2,0.0),16.0);
    float sun = smoothstep(-0.32,0.57,sunField);
    float fleck = smoothstep(0.32,0.82,0.63*tip+0.37*group);
    vec3 leaf = mix(vec3(0.128,0.022,0.007),vec3(0.621,0.084,0.015),smoothstep(0.14,0.63,red+0.11*tip));
    leaf = mix(leaf,vec3(0.938,0.443,0.072),smoothstep(0.54,0.89,red+0.16*group));
    leaf *= (0.31+1.17*fleck+0.43*field.z)*(0.2+0.58*sun+0.22*field.y);
    return vec4(leaf,d);
}

vec4 draw(vec2 uv) {
    vec3 eye = gorgeEye();
    vec2 film = (uv-vec2(0.5))*resolution/max(1.0,min(resolution.y,1.26*resolution.x));
    vec3 aim = vec3(gorgeX(eye.z+13.5),1.43,eye.z+13.5);
    vec3 f = normalize(aim-eye);
    vec3 r = normalize(cross(vec3(0.0,1.0,0.0),f));
    vec3 ray = normalize(0.956*f+film.x*r+film.y*cross(f,r));
    if (rigChanged()) {
        ray = normalize(gorgeFrame()*vec3(film*rigFov(),0.956));
    }
    float t = TAU*fract(time);
    float extra = 0.0;
    if (rigChanged()) {
        vec2 gap = clearances(eye);
        if (gap.y<0.0 || bridge(localBridge(eye)).x<0.0) {
            return vec4(0.004,0.003,0.002,1.0);
        }
        if (gap.x<0.0) {
            vec2 surface = shell(eye.xz);
            if (eye.y<surface.x) { return vec4(0.006,0.005,0.003,1.0); }
            return vec4(vec3(0.019,0.061,0.056)*(0.78+ray.y*0.51),1.0);
        }
        if (eye.y>8.0 && ray.y<0.0) { extra = min(95.0,(8.0-eye.y)/ray.y); }
    }
    vec2 span = findBridge(eye,ray,28.0+extra);
    vec2 ground = traceBanks(eye,ray,span.x);
    if (ground.x<span.x) { span = ground; }
    vec4 branch = trees(eye,ray,span.x);
    float depth = branch.w;
    vec3 p = eye+depth*ray;
    vec3 col = vec3(0.0);
    if (branch.w<span.x) {
        if (branch.x>1.9) { col = fallColor(p,branch.xyz,ray); }
        else { col = bark(p,normalize(branch.xyz+vec3(0.000001)),ray,depth,t); }
    } else if (span.y==1.0 || span.y==5.0) { col = rockLight(p,ray,depth,span.y==5.0); }
    else if (span.y==2.0) { col = water(p,ray,depth); }
    else if (span.y>2.0) { col = bridgeLight(p,ray,span.y); }
    float air = depth;
    if (rigChanged()) {
        vec4 crown = highForest(eye,ray,depth);
        if (crown.w<depth) {
            depth = crown.w;
            col = crown.rgb;
        }
        // The canopy and valley use the same atmospheric path to the first hit.
        float expansion = smoothstep(3.0,17.0,eye.y);
        air = depth/(1.0+0.020*expansion*depth);
        if (span.y==0.0 && depth>=span.x) { air = 28.0; }
    }
    col = airLight(eye,ray,air,col,t);
    return vec4(max(col,vec3(0.0)),1.0);
}

void main() { fragColor = draw(v_texCoord); }
