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
uniform float altitude;
uniform float canopy;
uniform float sunbeams;
uniform float leaves;
uniform float mist;
uniform float warmth;
uniform sampler2D rootTex;
uniform sampler2D laneTex;
uniform sampler2D branchTex;
uniform sampler2D listTex;
uniform sampler2D floorTex;
uniform sampler2D patchTex;
uniform sampler2D sunTex;
uniform sampler2D budTex;
in vec2 v_texCoord;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
// The view is constant during traversal. Evaluate it once per ray.
bool moved;
float viewShift = 0.0;
vec3 trailEye;
vec3 rigEye;
mat3 rigAxes;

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

// 0 in the original shot, 1 after the first degrees of a turn.
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
const float TAU = 6.28318530718;
const float PERIOD_Z = 32.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }
// The same for whole numbers, safe where a device rounds the division.
float wrapCell(float x, float m) { return x - m * floor((x + 0.5) / m); }

// The whole cell a value belongs to.
ivec2 cellOf(vec2 p) { return ivec2(floor(p*vec2(71.0,83.0)+vec2(4.0,3.0))); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

float trail(float z) {
    float a = z*TAU/PERIOD_Z;
    return 1.66*sin(a-0.16)-0.691*cos(2.0*a+0.62)+0.236*cos(3.0*a+0.74);
}
vec3 walker() {
    float z = PERIOD_Z*fract(travel);
    float t = TAU*fract(time);
    float x = trail(z)+1.18*(drift-0.5)+0.045*sin(2.0*t);
    return vec3(x,1.371+0.051*cos(3.0*t)+0.67*(altitude-0.5),z);
}
vec3 viewRay(vec2 uv) {
    vec3 eye = trailEye;
    vec2 film = (uv-vec2(0.5))*resolution/max(1.0,min(resolution.y,1.24*resolution.x));
    vec3 f = normalize(vec3(trail(eye.z+7.7)-eye.x,0.044+0.17*(altitude-0.5),8.94));
    vec3 r = normalize(cross(vec3(0.0,1.0,0.0),f));
    return normalize(f*0.935+r*film.x+cross(f,r)*film.y);
}
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = trailEye;
    if (moved) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],5.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}
// The axes of the image tiles. The shot counts them along the trail, a free
// view along its own film.
mat3 lens() {
    if (!moved) { return mat3(1.0,0.0,0.0,0.0,1.0,0.0,0.0,0.0,1.0); }
    vec3 eye = trailEye;
    vec3 f = normalize(vec3(trail(eye.z+7.7)-eye.x,0.044+0.17*(altitude-0.5),8.94));
    vec3 r = normalize(cross(vec3(0.0,1.0,0.0),f));
    mat3 axes = level(viewRay(vec2(0.5)));
    return mat3(rigDirection(r,axes[0],axes[1],axes[2]),rigDirection(cross(f,r),axes[0],axes[1],axes[2]),
        rigDirection(f,axes[0],axes[1],axes[2]));
}
vec3 inLens(vec3 v) {
    mat3 axes = rigAxes;
    return vec3(dot(v,axes[0]),dot(v,axes[1]),dot(v,axes[2]));
}
// Share of the tiles per unit of slope, so they just cover the film.
vec2 spread() {
    if (!moved) { return vec2(0.3125,0.45); }
    return vec2(0.915)*max(1.0,min(resolution.y,1.24*resolution.x))/(resolution*rigFov());
}
// For a free eye the grove goes on to both sides, in half strips of 17.59 m.
// Four of them stand around the eye. Even ones lie to the right of a trail.
float stripOf(int groupId) { return floor(rigEye.x/17.59-0.5)-1.0+float(groupId%4); }
float shiftOf(int groupId) {
    if (!moved) { return 0.0; }
    return 35.18*floor((stripOf(groupId)+1.0)*0.5);
}
// The first of the 24 ranks. They reach where the view looks.
int rankOf(int order) {
    vec3 aim = rigAxes[2];
    float ahead = aim.z/max(0.3,length(aim.xz));
    int first = int(floor(rigEye.z*0.5))+int(floor(9.0*ahead-11.5));
    if (ahead < 0.0) { return first+23-order; }
    return first+order;
}
// Strips repeat every 35.18 m. Where two of them meet, under the hedges, the
// ground of both runs together.
float inStrip(float x) {
    if (!moved) { return x; }
    return x-35.18*floor((x+17.59)/35.18);
}
float seamAt(float x) {
    if (!moved) { return 0.0; }
    return 0.5*viewShift*smoothstep(12.6,17.59,abs(x));
}
float across(float x) { return x-35.18*(2.0*step(0.0,x)-1.0); }
// The shot knows one strip and draws out its edge. The others come with the
// first degrees.
bool coming(float x) { return moved && abs(x)>17.59 && viewShift<1.0; }
// The four corners of a cell at once: x and y are the two columns and the two rows,
// numbered as in cellOf(). Direct3D copies this into every place that calls it.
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
    float y0 = wrapCell(i.y,period);
    float y1 = wrapCell(i.y+1.0,period);
    vec4 h = hashCorners(keyX(vec2(i.x,i.x+1.0)),keyY(vec2(y0,y1)));
    return mix(mix(h.x,h.y,u.x),mix(h.z,h.w,u.x),u.y);
}

vec4 tillAt(vec2 p) {
    vec2 q = vec2(clamp(p.x/0.046875+319.5,0.0,638.999),clamp(wrapMod(p.y*32.0-0.5,1024.0),0.0,1023.9999));
    ivec2 i = ivec2(q);
    ivec2 j = ivec2(i.x,(i.y+1)%1024);
    vec2 f = fract(q);
    return mix(mix(texelFetch(floorTex,i,0),texelFetch(floorTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(floorTex,j,0),texelFetch(floorTex,j+ivec2(1,0),0),f.x),f.y);
}

vec4 till(vec2 p) {
    if (!moved) { return tillAt(p); }
    float x = inStrip(p.x);
    vec4 ground = tillAt(vec2(x,p.y));
    float seam = seamAt(x);
    if (seam>0.0) { ground = mix(ground,tillAt(vec2(across(x),p.y)),seam); }
    if (coming(p.x)) { ground = mix(tillAt(p),ground,viewShift); }
    return ground;
}

float groundAt(vec2 p) {
    vec2 q = vec2(clamp(p.x/0.046875+319.5,0.0,638.999),clamp(wrapMod(p.y*32.0-0.5,1024.0),0.0,1023.9999));
    vec2 f = fract(q);
    vec4 h = texelFetch(patchTex,ivec2(q),0);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

float heightAt(vec2 p) {
    if (!moved) { return groundAt(p); }
    float x = inStrip(p.x);
    float height = groundAt(vec2(x,p.y));
    float seam = seamAt(x);
    if (seam>0.0) { height = mix(height,groundAt(vec2(across(x),p.y)),seam); }
    if (coming(p.x)) { height = mix(groundAt(p),height,viewShift); }
    return height;
}

// The grove is drawn 35.5 m far, for a free eye measured along the ground.
float farthest(vec3 ray) {
    if (!moved) { return 35.5; }
    return 35.5/mix(1.0,max(0.2,length(ray.xz)),viewShift);
}
// Pick the single strip or the wrapped grove before marching. Constant
// arguments keep the common path to one height fetch per step.
float trailSample(vec2 p, bool tiled) {
    if (!tiled) { return groundAt(p); }
    return heightAt(p);
}
float traceTrail(vec3 eye, vec3 ray, float last, bool tiled) {
    float d = 0.15;
    float prev = 0.0;
    if (tiled && eye.y>4.3) {
        if (ray.y>-0.001) { return last; }
        d = (4.3-eye.y)/ray.y;
        prev = d;
    }
    for (int j = 0; j<392; j++) {
        vec3 p = eye+d*ray;
        if (d>=last || p.y>4.35) { break; }
        float gap = p.y-trailSample(p.xz,tiled);
        if (gap<=0.0) {
            for (int k = 0; k<6; k++) {
                float test = (d+prev)*0.5;
                vec3 u = eye+test*ray;
                if (u.y<trailSample(u.xz,tiled)) { d = test; } else { prev = test; }
            }
            return d;
        }
        prev = d;
        d += max((gap-0.017)*0.375,0.0105+0.0017*d);
    }
    return last;
}
float trailHit(vec3 eye, vec3 ray) {
    if (!moved) { return traceTrail(eye,ray,35.5,false); }
    return traceTrail(eye,ray,farthest(ray),true);
}

vec2 solar(vec3 p) {
    vec2 q = vec2(22.0*(p.z-0.79*p.x),16.0*(p.y-0.48*p.x+7.0));
    return vec2(clamp(wrapMod(q.x,704.0),0.0,703.9999),clamp(q.y,0.0,303.999));
}
float beamAt(vec3 p) {
    vec2 data = texelFetch(sunTex,ivec2(solar(p)),0).xy;
    return data.y*mix(0.032,1.0,smoothstep(-0.15,0.09,p.x+0.19-data.x));
}
float beam(vec3 p) {
    if (!moved) { return beamAt(p); }
    float x = inStrip(p.x);
    float light = beamAt(vec3(x,p.yz));
    float seam = seamAt(x);
    if (seam>0.0) { light = mix(light,beamAt(vec3(across(x),p.yz)),seam); }
    if (coming(p.x)) { light = mix(beamAt(p),light,viewShift); }
    return light;
}
float insolation(vec3 p) {
    // The beam at the place and at four around it, by one call. Direct3D would
    // write out a loop whose length it knows.
    float sun = 0.0;
    float around = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<5; i++) {
        vec3 at = p;
        if (i==1) { at.y += 0.031; }
        if (i==2) { at.y -= 0.031; }
        if (i==3) { at.z += 0.031; }
        if (i==4) { at.z -= 0.031; }
        float light = beam(at);
        if (i==0) { sun = 0.28*light; } else { around += light; }
    }
    sun += 0.18*around;
    return sun*(0.41+1.02*sunbeams);
}
float buds(vec2 q, float period, float anchor) {
    vec2 f = fract(q);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float x = floor(q.x)+160.0-anchor;
    float y = wrapCell(floor(q.y),period);
    if (x<0.0 || x>=320.0) { return mappedNoise(q,period); }
    vec4 values = texelFetch(budTex,ivec2(int(x),int(y)),0);
    if (y==95.0 && period==96.0) { values = vec4(values.xy,texelFetch(budTex,ivec2(int(x),0),0).xy); }
    return mix(mix(values.x,values.y,u.x),mix(values.z,values.w,u.x),u.y);
}
bool bearing(int id) {
    int s = id%64;
    if (s<32) { return s==3 || (s>=8 && (s-8)%3>0); }
    return s%8>=3;
}
float extent(int id) {
    if (id%64>=32) { return 1.19; }
    return 0.785;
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
    vec2 rows = vec2(wrapCell(floor(v.z),cycles*64.0),wrapCell(floor(v.z)+1.0,cycles*64.0));
    vec4 a = hashCorners(keyX(vec2(i.x,i.x+1.0)),keyY(rows));
    vec4 b = hashCorners(keyX(vec2(i.y,i.y+1.0)),keyY(rows));
    return mix(mix(mix(a.x,a.y,u.x),mix(a.z,a.w,u.x),w),mix(mix(b.x,b.y,u.y),mix(b.z,b.w,u.y),w),f*f*(3.0-2.0*f));
}

vec4 crownHit(vec3 eye, vec3 d, vec3 top, int id, float clipDepth, float limit) {
    vec3 scale = vec3(1.0,1.81,1.0)/extent(id);
    vec3 u = d*scale;
    vec3 v = (eye-top)*scale;
    float A = dot(u,u);
    float B = dot(v,u);
    float C = dot(v,v)-0.969;
    float disc = B*B-A*C;
    if (disc<=0.0) { return vec4(0.0,0.0,0.0,limit); }
    float nearT = (-B-sqrt(disc))/A;
    if (nearT>limit) { return vec4(0.0,0.0,0.0,limit); }
    float farT = (-B+sqrt(disc))/A;
    float wind = 0.27*sin(0.8*top.x+fract(time)*TAU+top.z*TAU/8.0);
    for (int i = 0; i<2; i++) {
        float dist = mix(nearT,farT,0.24+0.52*float(i));
        if (dist>limit) { break; }
        if (dist<clipDepth+0.005) { continue; }
        vec3 p = eye+d*dist;
        vec3 rel = v+u*dist;
        float span = dot(rel,rel);
        vec2 q = vec2(3.74*p.x-4.62*p.y,p.z*3.0+4.62*p.y);
        float a = buds(q,96.0,floor(trailEye.x));
        float b = buds(vec2(8.71*p.x+wind,9.0*p.z+6.71*p.y+a),288.0,floor(trailEye.x));
        float leaf = mineralAt(p+vec3(0.071*wind,0.012*b,0.0),13.0);
        float density = a*0.32+b*0.17+leaf*0.51;
        if (density<0.557+0.311*span-0.123*canopy) { continue; }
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

vec4 traverse(vec3 origin, vec3 ray, float limit, bool tiled) {
    float clipDepth = 0.025;
    vec3 eye = origin;
    vec3 seen = ray;
    vec3 ahead = vec3(0.0,0.0,1.0);
    if (tiled) {
        seen = inLens(ray);
        ahead = rigAxes[2];
    }
    vec2 uv = seen.xy/max(seen.z,0.001)*spread()+vec2(0.5);
    ivec2 tile = ivec2(clamp(uv,vec2(0.0),vec2(0.99999))*vec2(64.0,44.0));
    vec4 closest = vec4(0.0,0.0,0.0,limit);
    vec4 lanes = texelFetch(laneTex,tile,0);
    int lanesUsed = 2;
    if (tiled) { lanesUsed = 4; }
    for (int lane = 0; lane<lanesUsed; lane++) {
        uint groups = uint(lanes[lane]);
        for (int j = 0; j<24; j++) {
        if (groups==0u) { break; }
        uint next = groups & (~groups+1u);
        int groupId = 24*lane+int(floatBitsToUint(float(next))>>23u)-127;
        groups = groups & (groups-1u);
        if (tiled) {
            // Leave out a stand the ray meets only behind the closest hit.
            float strip = stripOf(groupId);
            float right = 1.0-(strip-2.0*floor(strip*0.5));
            float shift = shiftOf(groupId);
            eye = origin-vec3(shift,0.0,0.0);
            clipDepth = 0.025;
            if (strip< -1.5 || strip>0.5) { clipDepth = max(0.025,36.0*(1.0-viewShift)); }
            float z = 2.0*float(rankOf(groupId/4));
            vec2 lo = vec2(-19.7+15.5*right,z-3.9)-eye.xz;
            vec2 hi = vec2(4.2+15.5*right,z+5.9)-eye.xz;
            vec2 inv = (2.0*step(vec2(0.0),ray.xz)-vec2(1.0))/max(abs(ray.xz),vec2(0.0000001));
            vec2 a = min(lo*inv,hi*inv);
            vec2 b = max(lo*inv,hi*inv);
            if (max(a.x,a.y)>closest.w || min(b.x,b.y)<0.0) { continue; }
        } else if (float(groupId/2)*2.0-13.7>closest.w*ray.z) { break; }
        vec4 bits = texelFetch(listTex,tile+ivec2((groupId%24)*64,(groupId/24)*44),0);
        for (int c = 0; c<4; c++) {
            uint mask = uint(bits[c]);
            for (int i = 0; i<16; i++) {
                if (mask==0u) { break; }
                uint lowBit = mask & (~mask+1u);
                int index = int(floatBitsToUint(float(lowBit)) >> 23u)-127;
                mask = mask & (mask-1u);
                int id = groupId*64+c*16+index;
                vec4 a = texelFetch(branchTex,ivec2(id%1536,(id/1536)*2+0),0);
                vec4 b = texelFetch(branchTex,ivec2(id%1536,(id/1536)*2+1),0);
                if (bearing(id) && dot(b.xyz-eye,ahead)-extent(id)<=closest.w*seen.z) {
                    vec4 leaf = crownHit(eye,ray,b.xyz,id,clipDepth,closest.w);
                    if (leaf.w<closest.w) { closest = leaf; }
                }
                // The canopy is wider than its branch. A tile can contain
                // the foliage with no chance of reaching the tapered wood.
                float reach = max(a.w,b.w)+0.0031;
                float nearZ = min(dot(a.xyz-eye,ahead),dot(b.xyz-eye,ahead))-reach;
                if (nearZ>closest.w*seen.z) { continue; }
                vec3 plane = cross(a.xyz-eye,b.xyz-a.xyz);
                float offset = dot(plane,ray)*max(0.0,nearZ);
                if (offset*offset>sq(reach*seen.z)*dot(plane,plane)+0.000001) { continue; }
                vec4 hit = limbHit(eye,ray,a,b,clipDepth,closest.w);
                if (hit.w<closest.w) {
                    float k = float(id%64);
                    if (k>=32.0) { k = wrapMod(k,8.0); }
                    if (k>3.5) { hit = vec4(normalize(hit.xyz)*0.014,hit.w); }
                    closest = hit;
                }
            }
        }
    }
    }
    return closest;
}
vec4 trees(vec3 origin, vec3 ray, float limit) {
    if (!moved) { return traverse(origin,ray,limit,false); }
    return traverse(origin,ray,limit,true);
}
// Roots creep across the lower rut before turning back under the duff.
float rootsAt(vec2 p) {
    float dz = wrapMod(p.y+4.0,8.0)-4.0;
    float phase = floor((p.y+4.0)/8.0);
    float id = wrapMod(phase,4.0);
    float x = (p.x-trail(p.y))*(1.0-2.0*wrapMod(id,2.0));
    float run = dz-0.317*x-0.109*sin(5.53*x+id)-0.051*sin(10.71*x+4.63*id);
    float tip = 1.0-smoothstep(0.14,0.56,x);
    float toe = smoothstep(-1.98,-1.01,x);
    float root = sat(1.0-sq(run/(0.041+0.024*tip)));
    float finger = sat(1.0-sq((run+0.27+0.37*x)/(0.032+0.016*toe)));
    float fork = finger*smoothstep(-0.81,-0.64,x)*(1.0-smoothstep(-0.56,-0.14,x));
    return max(root,0.73*fork)*toe*tip;
}

// Fold each rosette into radial sectors. The spines arch up from the
// litter and carry alternating pairs of tapered leaflets.
vec2 rosette(vec2 p) {
    vec2 t = p*vec2(0.865,0.84375);
    vec2 id = floor(t);
    id.y = wrapCell(id.y,27.0);
    float seed = hash21(cellOf(id+vec2(0.28)));
    vec2 u = fract(t)-vec2(0.5)+0.22*(vec2(seed,hash21(cellOf(id+vec2(4.78))))-vec2(0.5));
    float r = length(u);
    float angle = atan(u.y,u.x+0.000013)+11.4*seed;
    float n = 7.0+floor(seed*4.78);
    float sector = angle*n/TAU;
    float j = wrapMod(floor(sector+0.5),n);
    float side = (fract(sector+0.5)-0.5)*r*TAU/n;
    float curl = hash21(cellOf(id+vec2(3.71*j)));
    float s = r/(0.286+0.122*curl);
    float arc = max(0.0,3.54*s*(1.0-s));
    float f = abs(side)/(0.009+0.051*arc);
    float vane = 1.0-smoothstep(0.28,1.08,f);
    float rib = fract(11.0*s-abs(side)*17.0+0.12*sign(side));
    float teeth = max(1.0-smoothstep(0.21,0.52,abs(rib-0.5)),1.0-smoothstep(0.0,0.14,f));
    float life = smoothstep(0.32,0.64,seed)*smoothstep(0.0,0.21,1.0-s);
    return vec2(life*(0.042+0.29*arc)*(0.313+0.731*vane),life*vane*teeth);
}

// Irregular lenticels interrupt the silvery paper. The lower trunk
// splits vertically as its young outer bark gives way to cork.
vec3 birch(vec3 p, vec3 n, vec3 d, float radius, float depth, float key) {
    vec3 sun = normalize(vec3(1.0,0.48,0.79));
    float rise = abs(n.y);
    float baseY = p.y-heightAt(p.xz);
    float old = 1.0-smoothstep(0.12,1.24,baseY);
    vec2 q = vec2(p.y+0.219*p.x+0.073*sin(2.0*p.y+2.0*p.x),p.z+0.714*p.x);
    // Five grains of the bark, two of them stretched along the trunk, by one call.
    float pebble = 0.0;
    float burl = 0.0;
    float grime = 0.0;
    float grain = 0.0;
    float cork = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<5; i++) {
        vec2 kind = vec2(1.0,12.0);
        if (i==1) { kind = vec2(0.481,6.0); }
        if (i==2) { kind = vec2(1.0,26.0); }
        if (i==3) { kind = vec2(1.0,48.0); }
        if (i==4) { kind = vec2(0.14,13.0); }
        float value = mineralAt(vec3(p.x,p.y*kind.x,p.z),kind.y);
        if (i==0) { pebble = value; }
        if (i==1) { burl = value; }
        if (i==2) { grime = value; }
        if (i==3) { grain = mix(value,0.53,smoothstep(5.0,11.4,depth)); }
        if (i==4) { cork = value; }
    }
    float split = mappedNoise(vec2(q.x*26.31+0.61*burl+0.18*grime,6.5*q.y),208.0);
    float peel = mappedNoise(vec2(79.18*q.x+1.03*pebble,15.0*q.y),480.0);
    float scars = 0.49*split+0.27*peel+0.33*pebble+0.17*grain;
    float knots = smoothstep(0.67,0.814,burl+0.27*split-0.11*pebble);
    float ageLines = 1.0-smoothstep(0.053,0.214,abs(cork-0.49));
    float crack = smoothstep(0.679,0.863,scars+knots*0.28+old*(0.07+0.31*ageLines-0.28*grime));
    float age = 0.14+0.18*burl+0.22*pebble+0.19*peel+0.23*grime+0.26*grain;
    float paper = smoothstep(0.016,0.076,radius)*(1.0-0.49*old);
    vec3 pale = vec3(0.805,0.786,0.723)*age;
    vec3 carbon = vec3(0.029,0.024,0.017)*sq(0.26+1.44*grime+0.43*grain);
    vec3 col = mix(carbon,pale,paper*(1.0-crack));
    float wrap = sat(dot(n,sun)*0.79+0.21+(pebble-0.5)*0.33);
    vec3 sky = vec3(0.339,0.351,0.371)*(0.65+0.35*burl)*(1.0-0.47*old);
    sky *= (0.64+0.61*sat(n.x*0.39+n.y*0.61+0.57))*(1.0-0.57*ageLines*old);
    float rim = pow(1.0-sat(-dot(d,n)),3.0);
    float moss = 1.0-smoothstep(0.02,0.29,baseY+0.27*grime-0.16*burl);
    vec3 root = mix(vec3(0.078,0.059,0.013),vec3(0.153,0.172,0.017),cork);
    col = mix(col,root*(0.31+0.97*peel),moss*0.91);
    float sunKiss = smoothstep(0.28,0.87,n.x)*rim;
    col += vec3(0.48,0.284,0.081)*sunKiss*(1.0-old);
    return col*(sky+vec3(1.52,1.156,0.76)*key*wrap)+vec3(0.212,0.139,0.075)*rim*key*(0.49+0.51*rise);
}

vec3 blade(vec3 p, vec3 d, vec3 data, float key) {
    float value = data.x-2.0;
    float hue = data.y;
    float shade = data.z;
    float r = mineralAt(p,22.0);
    float backlight = pow(sat(dot(d,normalize(vec3(1.0,0.48,0.79)))),3.0);
    vec3 base = mix(vec3(0.248,0.064,0.0076),vec3(0.992,0.524,0.061),sat(0.72*hue+0.45*r));
    float light = sat(0.12+0.48*value+0.53*shade+0.54*r-0.34);
    return base*(0.108+light*light*(0.31+key*1.72+backlight));
}

// Offset the curled blades within each patch of leaf litter. Darkness
// accumulates on the folded midrib and where one leaf overlaps another.
vec3 litter(vec3 p, float depth, float key) {
    vec4 ground = till(p.xz);
    float stepSize = 0.014+min(depth,23.0)*0.0017;
    // The slope from the ground on both sides of each axis, by one call.
    vec2 rise = vec2(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<4; i++) {
        vec2 e = vec2(stepSize,0.0);
        if (i>1) { e = vec2(0.0,stepSize); }
        float side = 1.0;
        if (i==1 || i==3) { side = -1.0; }
        float h = side*heightAt(p.xz-side*e);
        if (i<2) { rise.x += h; } else { rise.y += h; }
    }
    vec3 n = normalize(vec3(rise.x,2.0*stepSize,rise.y));
    // Four grains of the duff, by one call.
    float a = 0.0;
    float b = 0.0;
    float c = 0.0;
    float v = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<4; i++) {
        float cycles = 5.0;
        if (i==1) { cycles = 13.0; }
        if (i==2) { cycles = 29.0; }
        if (i==3) { cycles = 68.0; }
        float value = mineralAt(p,cycles);
        if (i==0) { a = value; }
        if (i==1) { b = value; }
        if (i==2) { c = value; }
        if (i==3) { v = value; }
    }
    float turf = ground.y;
    vec3 dirt = mix(vec3(0.164,0.113,0.067),vec3(0.397,0.231,0.139),a);
    vec3 bracken = mix(vec3(0.037,0.039,0.007),vec3(0.148,0.174,0.029),sat(ground.w));
    vec3 col = mix(dirt,bracken,turf*sat(0.313+ground.z));
    float crease = 0.0;
    for (int j = 0; j<2; j++) {
        vec2 q = p.xz*(10.5+float(j)*3.5)+vec2(4.17*float(j));
        vec2 k = floor(q);
        k.y = wrapCell(k.y,336.0+112.0*float(j));
        float seed = hash21(cellOf(k));
        float tone = hash21(cellOf(k+vec2(74.55)));
        vec2 u = fract(q)-vec2(0.5)+vec2(seed-0.5,tone-0.5)*0.167;
        float ang = seed*TAU;
        vec2 f = vec2(dot(u,vec2(sin(ang),cos(ang))),dot(u,vec2(-cos(ang),sin(ang))));
        float w = abs(f.x)*2.42+sq(f.y*2.69)+0.51*abs(f.y)+0.32*(v-0.5);
        float amount = smoothstep(0.312,0.569,0.38*seed+0.31*a+0.16*leaves+0.13*turf+0.31*tone);
        float cover = (1.0-smoothstep(0.62,1.03,w))*amount;
        crease = max(crease,cover*exp(-sq(28.7*f.y)));
        vec3 leaf = mix(vec3(0.237,0.049,0.0039),vec3(0.958,0.531,0.092),tone);
        col = mix(col,leaf*(0.36+0.97*b),cover);
    }
    float stone = smoothstep(0.11,0.71,-ground.w);
    float fern = rosette(p.xz).y*turf;
    vec3 frond = mix(vec3(0.089,0.151,0.014),vec3(0.34,0.327,0.033),a);
    col = mix(col,frond*(0.52+1.28*c),fern);
    col = mix(col,vec3(0.126,0.139,0.136)*(0.41+0.72*a+0.37*c),stone);
    float rootMask = rootsAt(p.xz);
    col = mix(col,vec3(0.087,0.045,0.019)*(0.49+1.38*c),smoothstep(0.12,0.53,rootMask));
    float nd = sat(dot(n,normalize(vec3(1.0,0.48,0.79)))+0.27*(c-0.5));
    vec3 sky = vec3(0.247,0.267,0.291)*sat(n.y+0.22);
    col *= (sky+vec3(1.93,1.33,0.79)*key*nd)*(0.76+0.94*c)*sq(0.42+0.96*v)*(1.0-0.68*crease);
    col += vec3(0.114,0.091,0.041)*key*turf*ground.z*sq(c);
    float nearest = 2.0;
    int row = int(floor(wrapMod(p.z,32.0)*0.5));
    for (int side = 0; side<4; side++) {
        for (int j = -1; j<=1; j++) {
            vec4 root = texelFetch(rootTex,ivec2(side,(row+j+16)%16),0);
            vec2 delta = vec2(p.x-root.x,wrapMod(p.z-root.z+16.0,32.0)-16.0);
            nearest = min(nearest,length(delta)-1.21*root.w);
        }
    }
    float ambient = smoothstep(0.0,0.39,nearest);
    return col*(0.28+0.72*ambient);
}

// Extend the grove behind the path. Fade the distant ranks at both
// ends of the walk and wrap their seeds with the terrain.
vec3 receding(vec3 eye, vec3 d, vec3 sunlit) {
    float way = 1.0;
    if (moved) { way = 2.0*step(0.0,d.z)-1.0; }
    if (way*d.z<=0.46 || d.y>0.44) { return sunlit; }
    vec3 result = sunlit;
    float amount = smoothstep(0.46,0.79,way*d.z)*(1.0-smoothstep(0.32,0.435,d.y));
    for (int j = 6; j>=0; j--) {
        float k = floor(eye.z*0.25)+way*(float(j)+8.0);
        float row = wrapMod(k,8.0);
        float dz = way*(4.0*k+1.97+1.31*sin(row*2.46)-eye.z);
        float cover = smoothstep(31.5,36.4,dz)*(1.0-smoothstep(48.3,54.3,dz));
        if (cover<0.001) { continue; }
        vec3 p = eye+(dz/(way*d.z))*d;
        float a = row*0.761;
        float lean = 0.056*cos(a*8.13);
        float cell = (p.x+p.y*lean+0.061*sin(p.y*1.66+a))*0.86+a;
        vec2 key = vec2(floor(cell),row);
        float seed = hash21(cellOf(key));
        float u = fract(cell)-0.13-0.74*seed;
        float trunk = 1.0-smoothstep(0.041,0.123,abs(u)*(1.0+0.084*p.y));
        float fork = abs(u)+0.191*(2.91+seed*2.46-p.y);
        float limb = 1.0-smoothstep(0.003,0.036,abs(fork));
        vec2 uv = p.xy+vec2(a*4.73,0.0);
        float lobe = mappedNoise(uv*vec2(0.81,0.97),192.0);
        float gold = mappedNoise(uv*vec2(3.13,4.31),512.0);
        float leaf = mappedNoise(uv*vec2(8.5,10.1),1024.0);
        float head = smoothstep(0.44,0.65,0.43*lobe+0.39*gold+0.41*leaf);
        float crown = smoothstep(2.51,6.62,p.y+1.5*lobe)*head;
        float heath = (1.0-smoothstep(0.06,1.45,p.y-1.77*gold))*head;
        float leafMask = max(heath,crown);
        float paper = max(trunk,limb)*(1.0-smoothstep(6.47,10.82,p.y));
        vec3 ochre = mix(vec3(0.087,0.051,0.014),vec3(0.541,0.274,0.036),leaf*lobe);
        vec3 bark = vec3(0.072,0.052,0.034)*(0.47+gold+0.45*leaf+3.75*sat(u*12.0));
        vec3 color = mix(bark,ochre,leafMask);
        float haze = smoothstep(28.0,68.0,dz);
        float alpha = max(leafMask,paper)*cover*amount;
        if (moved) {
            // An eye above the crowns sees where they end.
            float top = mix(60.0,9.7+1.9*lobe,smoothstep(2.5,8.0,eye.y));
            alpha *= mix(1.0,smoothstep(-1.5,0.0,p.y),viewShift)*(1.0-smoothstep(top-1.3,top,p.y))*(1.0-smoothstep(15.0,25.0,eye.y));
        }
        result = mix(result,mix(color,sunlit,0.13+0.73*haze),alpha);
    }
    return result;
}

// Continue the canopy beyond the individual branches. Traverse the
// crown layer one row at a time, with Z on the same period as the path.
vec3 farBirch(vec3 eye, vec3 d, float dist, float stand) {
    vec2 ground = eye.xz+dist*d.xz;
    float gap = mappedNoise(ground*vec2(0.31,0.3125),10.0);
    vec3 under = mix(vec3(0.019,0.009,0.005),vec3(0.103,0.039,0.007),0.43*stand+0.57*gap);
    float best = 1000.0;
    vec3 sphere = vec3(0.0);
    float tint = 0.0;
    float cluster = 0.0;
    float down = max(0.0001,-d.y);
    float begin = max(0.0,(eye.y-11.9)/down);
    float end = min(234.4,(eye.y-4.0)/down);
    if (begin>end) { return under; }
    vec2 plan = d.xz;
    vec2 origin = eye.xz;
    bool side = abs(plan.x)>abs(plan.y);
    if (side) { plan = plan.yx; origin = origin.yx; }
    float direction = step(0.0,plan.y)*2.0-1.0;
    float pitch = 1.6;
    float first = floor((origin.y+begin*plan.y)/pitch)-direction;
    float last = floor((origin.y+end*plan.y)/pitch)+direction;
    for (int j = 0; j<152; j++) {
        float row = first+direction*float(j);
        if ((row-last)*direction>0.0) { break; }
        float t = (pitch*(row+0.5)-origin.y)*direction/max(0.0001,abs(plan.y));
        if ((t-best)*abs(plan.y)>2.4) { break; }
        float col = floor((origin.x+plan.x*clamp(t,begin,end))/pitch);
        for (int k = -2; k<=2; k++) {
            vec2 id = vec2(col+float(k),row);
            if (side) { id = id.yx; }
            vec2 key = vec2(id.x,wrapMod(id.y,20.0));
            float a = hash21(cellOf(key));
            float b = hash21(cellOf(key+vec2(11.73,3.97)));
            float c = hash21(cellOf(key+vec2(5.17,8.91)));
            float width = 0.83+0.72*hash21(cellOf(key+vec2(25.4,8.13)));
            vec2 site = pitch*(id+vec2(0.5)+0.90*(vec2(a,b)-vec2(0.5)));
            float y = 5.65+3.72*c+0.87*b;
            vec3 delta = vec3(site.x,y,site.y)-eye;
            float mid = dot(delta,d);
            if (mid>best+width || mid<0.0) { continue; }
            vec3 miss = mid*d-delta;
            float disc = width*width-dot(miss,miss);
            if (disc<=0.0) { continue; }
            float nearT = mid-sqrt(disc);
            if (nearT>=best) { continue; }
            // Cut out the thin tips of the boughs before choosing the
            // closest hit. The next crown shows through gaps in this one.
            vec3 q = eye+nearT*d;
            vec2 branch = q.xz+q.y*vec2(0.54,-0.89);
            float clump = mappedNoise(branch*vec2(2.23,2.21875),71.0);
            float tip = mappedNoise(branch*vec2(9.33,9.34375),299.0);
            float dense = 0.58*clump+0.42*tip;
            if (dense+0.32*disc/(width*width)<0.535) { continue; }
            best = nearT;
            sphere = (d*nearT-delta)/width;
            tint = a;
            cluster = dense;
        }
    }
    if (best>=1000.0) { return under; }
    vec3 pos = eye+best*d;
    vec2 detail = pos.xz+vec2(0.61,-0.47)*pos.y;
    float tuft = mappedNoise(detail*vec2(2.16,2.15625),69.0);
    float leaves = mappedNoise(detail*vec2(6.85,6.84375)+vec2(1.63*tuft),219.0);
    float freckle = mappedNoise(detail*vec2(13.82,13.8125),442.0);
    vec3 n = normalize(sphere+vec3(leaves-0.5,tuft-0.5,freckle-0.5)*1.04);
    float lambert = sat(dot(n,normalize(vec3(1.0,0.48,0.79))));
    float rim = 1.0-sat(dot(-d,n));
    float top = smoothstep(6.28,10.2,pos.y);
    float broken = 0.52*cluster+0.22*leaves+0.26*freckle;
    float scatter = 0.31*rim*rim*pow(sat(dot(d,normalize(vec3(1.0,0.48,0.79)))),3.0);
    float direct = (0.19+0.61*top+1.14*lambert+scatter)*(0.18+0.96*broken+0.38*tuft);
    vec3 pigment = mix(vec3(0.248,0.064,0.0076),vec3(0.992,0.524,0.061),sat(0.38*stand+0.55*tint+0.38*leaves));
    float light = direct*direct*(0.12+0.79*top)*smoothstep(0.19,0.74,broken);
    return under*0.29+pigment*(0.071+light);
}

// The track repeats along Z. Group crowns into stands on the same
// period, and carry the low sun across the hollows between them.
vec3 upland(vec3 eye, vec3 d, vec3 back) {
    float sunward = sat(dot(d,normalize(vec3(1.0,0.48,0.79))));
    float height = smoothstep(7.3,14.3,eye.y);
    float horizontal = max(0.001,length(d.xz));
    vec2 bearing = d.xz/horizontal;
    vec3 airlight = vec3(0.552,0.527,0.486)+vec3(0.667,0.422,0.202)*sq(sunward);
    vec3 view = mix(back,airlight,1.0-smoothstep(0.025,0.225,d.y));
    float slope = d.y/horizontal;
    // The hill silhouettes use unit bearings, so a full turn has no seam.
    for (int i = 0; i<3; i++) {
        float k = float(i);
        float radius = 683.0/(1.0+k*1.73);
        vec2 arc = bearing*(4.7+k*4.3)+vec2(19.0*k+0.01*eye.x,18.0);
        float fold = mappedNoise(arc,64.0);
        float rock = mappedNoise(arc*3.11+vec2(0.731*k),128.0);
        float timber = mappedNoise(arc*29.31,1024.0);
        float rim = (0.048+0.091*fold+0.038*rock+0.018*timber)/(1.0+0.48*k)+(8.0-eye.y)/radius;
        float band = 1.0-smoothstep(rim-0.005,rim+0.003,slope);
        vec3 tint = mix(vec3(0.155,0.139,0.144),vec3(0.439,0.246,0.072),k*0.18+0.39*rock);
        float hollow = smoothstep(0.0,0.112,rim-slope);
        view = mix(view,mix(airlight,tint,(0.226+0.201*k)*(1.0-0.54*hollow)),band);
    }
    if (d.y<0.0) {
        float dist = max(0.01,eye.y-8.0)/max(-d.y,0.0001);
        if (dist<232.0) {
            vec2 q = eye.xz+d.xz*dist;
            float falloff = 1.0-smoothstep(72.0,232.0,dist);
            float stand = mappedNoise(q*vec2(0.096,0.09375),3.0);
            vec3 birches = farBirch(eye,d,dist,stand);
            view = mix(view,birches,falloff*(0.93-0.46*smoothstep(37.0,141.0,dist)));
        }
    }
    return mix(back,view,height);
}

// The hedge goes beyond the last rank of birches. Intersect tapered
// spindles along each contour, then cut slots through the lower boughs.
vec3 thicket(vec3 eye, vec3 d) {
    float sun = sat(dot(d,normalize(vec3(1.0,0.48,0.79))));
    vec3 sky = mix(vec3(0.46,0.326,0.168),vec3(1.32,1.18,0.92),smoothstep(0.054,0.26,d.y));
    sky += vec3(0.89,0.72,0.49)*pow(sun,9.0);
    if (d.y>0.135) {
        float driftZ = cos(TAU*fract(travel));
        vec2 ridge = vec2(eye.x+27.0*d.x+driftZ,eye.y+d.y*27.0);
        float plume = mappedNoise(ridge*vec2(0.673,0.163),64.0);
        float broad = mappedNoise(ridge*vec2(0.804,1.78),256.0);
        float vein = smoothstep(0.26,0.54,0.59*plume+0.41*broad);
        sky = mix(sky,vec3(0.088,0.070,0.019),0.41*vein*(1.0-smoothstep(0.135,0.25,d.y))*smoothstep(0.135,0.18,d.y));
    }
    if (moved && eye.y>7.3 && d.y<0.225) { sky = upland(eye,d,sky); }
    sky = receding(eye,d,sky);
    return sky;
}

vec3 trailHedge(vec3 eye, vec3 d, vec3 sky) {
    if (abs(d.x)<0.16) { return sky; }
    vec3 result = sky;
    for (int j = 4; j>=0; j--) {
        float x = (10.3+float(j)*1.62)*sign(d.x);
        float t = (x-eye.x)/d.x;
        if (t>42.0) { continue; }
        vec3 p = eye+d*t;
        float z = p.z*0.5625+float(j)*0.731+0.031*p.y;
        float id = wrapCell(floor(z),18.0);
        float h = hash21(cellOf(vec2(id,float(j))));
        float f = fract(z)-0.17-h*0.66;
        float center = 9.57+3.11*hash21(cellOf(vec2(id+12.0,float(j))));
        float shaft = 1.0-smoothstep(0.018,0.042,abs(f));
        float tufts = mappedNoise(vec2(5.371*p.y,3.75*p.z),120.0);
        float leaf = mineralAt(p,5.0);
        float span = (center-p.y)*(0.055+0.081*tufts);
        float branches = smoothstep(0.0,0.07,span-abs(f)-0.39*leaf);
        float distanceToTip = center-p.y;
        float whorl = fract(distanceToTip*2.16+1.32*abs(f)+0.19*h);
        float fringe = 0.67-0.61*sq(whorl)+0.48*tufts;
        float spread = min(0.467,max(0.0,0.073*distanceToTip))*fringe;
        float spruce = smoothstep(0.0,0.067,spread-abs(f)-leaf*0.16);
        float pine = smoothstep(0.17,0.66,h)*(1.0-smoothstep(-0.59,-0.06,d.x));
        branches = mix(branches,spruce,pine);
        float thick = max(branches,shaft*smoothstep(0.0,0.27,center-p.y));
        float dust = mappedNoise(vec2(p.y*14.3,p.z*11.0),352.0);
        vec3 alder = mix(vec3(0.043,0.046,0.014),vec3(0.192,0.121,0.023),dust*tufts);
        vec3 wood = mix(vec3(0.146,0.127,0.106),alder,branches);
        wood = mix(wood,vec3(0.018,0.024,0.009)*(0.39+tufts*0.91+dust),pine*branches);
        wood *= 0.37+0.86*dust+0.81*sq(dust);
        wood *= (0.39+1.34*leaf)*(0.35+1.21*tufts);
        result = mix(result,wood,(1.0-smoothstep(18.0,42.0,t))*thick);
    }
    return result;
}

// One plane of a hedge, its cover in w. Order counts the planes from the trail.
vec4 hedgeAt(vec3 p, float order, float spruces) {
    float z = p.z*0.5625+order*0.731+0.031*p.y;
    float id = wrapCell(floor(z),18.0);
    float h = hash21(cellOf(vec2(id,order)));
    float f = fract(z)-0.17-h*0.66;
    float center = 9.57+3.11*hash21(cellOf(vec2(id+12.0,order)));
    float shaft = 1.0-smoothstep(0.018,0.042,abs(f));
    float tufts = mappedNoise(vec2(5.371*p.y,3.75*p.z),120.0);
    float leaf = mineralAt(p,5.0);
    float span = (center-p.y)*(0.055+0.081*tufts);
    float branches = smoothstep(0.0,0.07,span-abs(f)-0.39*leaf);
    float distanceToTip = center-p.y;
    float whorl = fract(distanceToTip*2.16+1.32*abs(f)+0.19*h);
    float fringe = 0.67-0.61*sq(whorl)+0.48*tufts;
    float spread = min(0.467,max(0.0,0.073*distanceToTip))*fringe;
    float spruce = smoothstep(0.0,0.067,spread-abs(f)-leaf*0.16);
    float pine = smoothstep(0.17,0.66,h)*spruces;
    branches = mix(branches,spruce,pine);
    float thick = max(branches,shaft*smoothstep(0.0,0.27,center-p.y));
    float dust = mappedNoise(vec2(p.y*14.3,p.z*11.0),352.0);
    vec3 alder = mix(vec3(0.043,0.046,0.014),vec3(0.192,0.121,0.023),dust*tufts);
    vec3 wood = mix(vec3(0.146,0.127,0.106),alder,branches);
    wood = mix(wood,vec3(0.018,0.024,0.009)*(0.39+tufts*0.91+dust),pine*branches);
    wood *= 0.37+0.86*dust+0.81*sq(dust);
    wood *= (0.39+1.34*leaf)*(0.35+1.21*tufts);
    return vec4(wood,thick);
}
// Ten planes stand between two strips. A free eye meets the next five, in
// front of the ground behind them.
vec3 hedges(vec3 eye, vec3 d, float limit, float behind, vec3 bg) {
    if (abs(d.x)<0.02) { return bg; }
    vec3 result = bg;
    float way = 2.0*step(0.0,d.x)-1.0;
    float turned = viewShift;
    float place = eye.x-10.3;
    float band = floor(place/35.18);
    float inside = place-35.18*band;
    float first = 9.0;
    if (inside<14.58) {
        first = floor(inside/1.62);
        if (way>0.0) { first += 1.0; }
    } else if (way>0.0) {
        first = 0.0;
        band += 1.0;
    }
    for (int j = 4; j>=0; j--) {
        float k = first+way*float(j);
        if (k<0.0 || k>9.0) { continue; }
        float t = (10.3+35.18*band+1.62*k-eye.x)/d.x;
        if (t>42.0 || t>limit || t<0.0) { continue; }
        vec3 p = eye+d*t;
        float left = step(4.5,k);
        float spruces = mix(1.0-smoothstep(-0.59,-0.06,d.x),left,turned);
        vec4 plane = hedgeAt(p,mix(k,9.0-k,left),spruces);
        result = mix(result,plane.rgb,(1.0-smoothstep(18.0,42.0,t))*plane.w*mix(behind,smoothstep(4.0,8.0,t),turned));
    }
    return result;
}

float shafts(vec3 eye, vec3 d, float start, float stride, bool tiled) {
    float shaft = 0.0;
    for (int j = 0; j<14; j++) {
        float t = (float(j)+0.49+0.29*sin(float(j)*14.13))*stride+start;
        vec3 p = eye+d*t;
        float lit = beamAt(p);
        if (tiled) { lit = beam(p); }
        shaft += lit*(1.0-smoothstep(1.41,6.17,p.y))*exp(-t*0.038);
    }
    return shaft;
}

// Integrate illuminated mist only up to the first opaque surface.
// Dappled light follows the same projected gaps as the path underneath.
vec3 air(vec3 eye, vec3 d, float depth, vec3 color) {
    vec3 sun = normalize(vec3(1.0,0.48,0.79));
    float mu = sat(dot(d,sun));
    float fog = 1.0-exp(-depth*(0.005+0.021*mist));
    float phase = 0.044/pow(max(0.073,1.851-1.79*mu),1.41);
    float stride = min(depth,28.0)/14.0;
    float start = 0.0;
    if (eye.y>6.17 && moved) {
        // From above, the beams begin under the crowns.
        start = min(depth,(6.17-eye.y)/min(-0.001,d.y));
        stride = min(depth-start,28.0)/14.0;
    }
    float shaft = 0.0;
    if (!moved) { shaft = shafts(eye,d,0.0,stride,false); }
    else { shaft = shafts(eye,d,start,stride,true); }
    vec3 veil = vec3(0.093,0.067,0.044)+vec3(0.231,0.154,0.087)*mu;
    vec3 col = mix(color,veil,fog);
    col += vec3(1.0,0.684,0.351)*shaft*stride*sunbeams*(0.005+0.106*phase)*(0.19+mist);
    return col;
}

vec3 falling(vec3 eye, vec3 d, float limit, vec3 bg) {
    float t = TAU*fract(time);
    vec3 col = bg;
    float way = 1.0;
    float weight = 1.0;
    if (moved) {
        way = 2.0*step(0.0,d.z)-1.0;
        weight = mix(1.0,smoothstep(0.23,0.53,abs(d.z)),viewShift);
    }
    for (int j = 11; j>=0; j--) {
        // Beside the view a second set of leaves falls along the trail.
        bool beside = j>5;
        if (beside && weight>=1.0) { continue; }
        float row = floor(eye.z*0.5)+way*float(j);
        if (beside) { row = floor(eye.x*0.5)+(2.0*step(0.0,d.x)-1.0)*float(j-6); }
        float id = wrapMod(row,16.0);
        float z = 2.0*row+1.14+0.33*sin(t+3.74*id);
        float depth = (z-eye.z)/d.z;
        if (beside) { depth = (z-eye.x)/d.x; }
        if (depth<0.39 || depth>=limit || depth>=9.95) { continue; }
        vec3 p = eye+depth*d;
        float phase = fract(fract(time)+id*0.359);
        float x = p.x;
        if (beside) { x = p.z; }
        vec2 xy = vec2(x+0.38*sin(2.0*t+id),p.y+phase*4.73+2.17*sin(id*3.31))*1.29;
        vec2 k = floor(xy)+vec2(id*15.17);
        float seed = hash21(cellOf(k));
        if (seed<0.853) { continue; }
        float roll = t*3.0+TAU*seed*24.4+id*5.1;
        vec2 u = fract(xy)-vec2(0.5)+(vec2(seed*5.0-4.53,hash21(cellOf(k+vec2(7.0)))-0.5))*0.53;
        vec2 q = vec2(dot(u,vec2(cos(roll),sin(roll))),dot(u,vec2(-sin(roll),cos(roll))));
        float leaf = abs(q.x)*18.1+abs(q.y)*(14.0+14.1*abs(cos(roll)))+sq(19.0*q.y);
        float fade = smoothstep(0.39,1.79,depth)*(1.0-smoothstep(7.5,9.95,depth));
        fade *= smoothstep(0.06,0.46,p.y-heightAt(p.xz))*(1.0-smoothstep(3.97,5.51,p.y));
        float alpha = (1.0-smoothstep(0.52,1.29,leaf))*fade*leaves*sin(3.14159265*phase);
        if (beside) { alpha *= 1.0-weight; } else { alpha *= weight; }
        col = mix(col,vec3(0.956,0.427,0.032)*(0.42+0.78*cos(roll)*cos(roll)),alpha);
    }
    return col;
}

vec3 surfaceAt(vec3 p, vec3 d, vec4 hit, float ground, float last, vec3 back) {
    if (hit.w>=ground && ground>=last) { return back; }
    // All three materials stand in the same light.
    float key = insolation(p);
    if (hit.w<ground) {
        if (hit.x>1.9) { return blade(p,d,hit.xyz,key); }
        return birch(p,normalize(hit.xyz),d,length(hit.xyz),hit.w,key);
    }
    return litter(p,ground,key);
}

vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    trailEye = walker();
    rigEye = station();
    if (moved) { rigAxes = lens(); }
    vec3 eye = rigEye;
    vec3 d = gaze(uv);
    if (moved) {
        // An eye in the ground sees one dark tone.
        if (eye.y<heightAt(eye.xz)) { return vec4(0.012,0.010,0.007,1.0); }
    }
    float last = farthest(d);
    float ground = trailHit(eye,d);
    vec4 hit = trees(eye,d,ground);
    vec3 p = eye+d*hit.w;
    float run = hit.w*(35.5/last);
    float open = smoothstep(29.5,35.5,run);
    vec3 background = vec3(0.0);
    if (run>29.5) { background = thicket(eye,d); }
    // Beside the first strip the surface is asked once more at its own place.
    vec3 surface = vec3(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        if (i==1 && !coming(p.x)) { break; }
        vec3 at = p;
        if (i==0 && moved) { at = vec3(inStrip(p.x),p.yz); }
        vec3 seen = surfaceAt(at,d,hit,ground,last,background);
        if (i==0) { surface = seen; } else { surface = mix(seen,surface,viewShift); }
    }
    vec3 color = mix(surface,background,open);
    // At the path the hedge sits behind the last birches. Between
    // strips, nearer hedge planes can cross in front of the trail.
    if (open>0.0 && viewShift<1.0) {
        color = mix(surface,trailHedge(eye,d,background),open);
    }
    if (viewShift>0.0) {
        vec3 grove = hedges(eye,d,mix(hit.w,100.0,open),open,mix(surface,background,open));
        color = mix(color,grove,viewShift);
    }
    color = air(eye,d,hit.w,color);
    return vec4(falling(eye,d,hit.w,color),1.0);
}

void main() { fragColor = draw(v_texCoord); }
