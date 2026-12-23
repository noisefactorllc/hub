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
uniform float sunlight;
uniform float clouds;
uniform float wind;
uniform float lichen;
uniform float haze;
uniform sampler2D poseTex;
uniform sampler2D binsTex;
in vec2 v_texCoord;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool moved;
float viewShift = 0.0;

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

float fbm4Clean(vec2 p) {
    float s = 0.0;
    float a = 0.50;
    vec2 q = p;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float wave() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor((l+vec2(0.5))/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor((b+vec2(0.5))/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

float hill(vec2 p) {
    float a = cp(p.y);
    float ridge = 0.261*cos(0.217*p.x+0.361*sin(a)-1.03);
    float swell = 0.121*sin(a+0.431*p.x)+0.091*cos(2.0*a-0.131*p.x);
    return ridge+swell-0.061+0.153*min(0.0,p.x*0.337+1.23)+0.137*bell((p.x-2.491)*0.49);
}

vec3 sun() { return normalize(vec3(-0.09,0.099,1.0)); }
vec3 camera() {
    float z = fract(travel)*24.0;
    float a = cp(z);
    float x = (drift-0.5)*0.441-0.091*sin(a)-0.411*(1.0-cos(a));
    return vec3(x,1.377+0.59*(altitude-0.5)+0.053*cos(2.0*wave())+hill(vec2(x,z)),z);
}
vec3 viewRay(vec2 uv) {
    float a = wave();
    float tall = 1.0-smoothstep(0.601,1.497,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.17);
    film = turn(film,0.008*sin(2.0*a));
    float yaw = 0.261+0.191*tall+0.071*sin(a)+0.089*(drift-0.5);
    vec2 yz = turn(vec2(film.y,0.99-0.251*tall),0.007-0.009*cos(2.0*a)+0.033*tall);
    vec2 xz = turn(vec2(film.x,yz.y),-yaw);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = camera();
    if (moved) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}
// The axes of the film: right, up and ahead.
mat3 lens() {
    return mat3(normalize(gaze(vec2(1.0,0.5))-gaze(vec2(0.0,0.5))),
        normalize(gaze(vec2(0.5,1.0))-gaze(vec2(0.5,0.0))),gaze(vec2(0.5)));
}
vec3 inLens(vec3 v) {
    mat3 axes = lens();
    return vec3(dot(v,axes[0]),dot(v,axes[1]),dot(v,axes[2]));
}
// Remote stones go down behind the ridge. A free eye counts from its own place.
float sunk(vec3 way) {
    float far = way.z;
    if (moved) { far = mix(way.z,length(way.xz),viewShift); }
    return 5.71*smoothstep(24.0,34.0,far);
}

float polarity(float x) { return 2.0*step(0.0,x)-1.0; }

vec3 reciprocal(vec3 ray) {
    vec3 direction = 2.0*step(vec3(0.0),ray)-vec3(1.0);
    return direction/max(abs(ray),vec3(0.0000001));
}

vec3 localSpace(vec3 p, float yaw) {
    vec2 q = turn(p.xz,-yaw);
    return vec3(q.x,p.y,q.y);
}
// Plane intersections define torn shoulders, chamfered edges and
// flat facets. A second, finer displacement opens the frost joints.
float granite(vec3 p, vec4 size, int id) {
    float seed = size.w;
    vec3 q = p;
    float v = 0.5+0.5*p.y/size.y;
    float flare = 0.0;
    float tilt = 0.137*(seed-0.477);
    if (id>=3 && id<10) { tilt = 0.209*(seed-0.471)+0.039*sin(float(id)*3.97); }
    if (id==2) {
        tilt = 0.0;
        q.y -= 0.027*p.x-0.013*p.z+0.071*(1.0-sq(p.x/size.x))+0.041*sin(3.81*p.x+0.57)+0.013*sin(9.91*p.x+1.41*p.z);
        q.z += 0.029*p.x+0.041*cos(2.73*p.x);
        flare = 0.063*sin(2.373*p.x-0.871);
    } else {
        q.x -= p.y*tilt;
        q.z += 0.071*p.y*(seed-0.68);
        flare = 0.047-0.081*v*v+0.101*bell(v*5.11)+0.037*cos(p.y*4.13+seed*6.31);
    }
    float x = abs(q.x+0.039*q.z)-size.x-flare;
    float y = abs(q.y-p.x*tilt)-size.y;
    float z = abs(q.z+0.127*q.x)-size.z-0.73*flare;
    float h = max(max(x,y),z);
    if (id==2) {
        float shoulder = 0.251+0.043*cos(4.71*q.x);
        h = max(h,0.719*(z+y+shoulder));
        h = max(h,0.677*(x+z+0.271)+0.277*y);
    } else {
        h = max(h,0.667*(x+0.173)+0.531*(z+0.13)+0.377*(y+0.091));
    }
    h = max(h,0.711*(x+z+0.191+0.093*seed));
    h = max(h,0.817*y+0.579*(x+0.171));
    h = max(h,0.647*(y+z+0.141));
    float bank = 0.211+0.121*seed;
    h = max(h,0.737*x-0.653*q.z+0.293*y+0.61*bank-0.453*size.z);
    if (id!=2) {
        h = max(h,q.z*0.791+0.587*x+0.207*p.y-0.866*size.z-0.091);
        h = max(h,-0.311*q.x+0.711*z+0.673*y-0.059);
        h = max(h,0.581*q.x+0.17*q.y+0.81*q.z-0.891*size.x-0.181);
    }
    if (h>0.139) { return h-0.076; }
    vec2 uv = vec2(q.x+0.3*q.y,q.z+0.617*q.y)+vec2(27.311*seed);
    float flake = noise2(uv*2.117);
    float cleft = abs(noise2(q.zy*1.73+vec2(flake*0.411,seed+0.591*q.x))-0.51);
    float chip = noise2(vec2(q.x-0.711*q.z,q.y+0.511*q.z)*8.971);
    float lift = 0.103*abs(flake-0.491)+0.061*cleft+0.023*chip-0.047;
    if (id==2) { lift *= 0.911+0.271*p.y; }
    return h+lift;
}
vec3 facet(vec3 p, vec4 size, int id) {
    vec2 k = vec2(0.004,-0.004);
    vec3 g = k.xyy*granite(p+k.xyy,size,id)+k.yyx*granite(p+k.yyx,size,id)+k.yxy*granite(p+k.yxy,size,id)+k.xxx*granite(p+k.xxx,size,id);
    return normalize(g+vec3(0.0000001));
}

vec2 stones(vec3 eye, vec3 ray, float farDepth) {
    float best = farDepth;
    float key = -1.0;
    vec3 seen = ray;
    if (moved) { seen = inLens(ray); }
    vec2 slope = seen.xy/max(vec2(0.000001),abs(seen.xy)+vec2(max(seen.z,0.0)));
    ivec2 cell = clamp(ivec2((slope+vec2(1.0))*vec2(72.0,48.0)),ivec2(0),ivec2(143,95));
    vec4 bins = texelFetch(binsTex,cell,0);
    if (seen.z<=0.0) { bins = vec4(2097151.0); }
    for (int lane = 0; lane<2; lane++) {
        uint mask = uint(bins[lane]);
        for (int bit = 0; bit<21; bit++) {
            if (mask==0u) { break; }
            uint first = mask & (~mask+1u);
            mask = mask & (mask-1u);
            int j = 21*lane+int(floatBitsToUint(float(first))>>23u)-127;
            vec4 item = texelFetch(poseTex,ivec2(j,0),0);
            vec3 delta = item.xyz-eye;
            if (delta.z>33.0 && !moved) { continue; }
            delta.y -= sunk(delta);
            float mid = dot(delta,ray);
            if (mid>best+3.1 || mid< -3.1 || mid>farDepth+0.49) { continue; }
            vec3 miss = delta-mid*ray;
            if (dot(miss,miss)>8.53) { continue; }
            vec4 size = texelFetch(poseTex,ivec2(j,1),0);
            vec3 o = localSpace(-delta,item.w);
            vec3 d = localSpace(ray,item.w);
            vec3 inv = reciprocal(d);
            vec3 rad = abs(inv)*(size.xyz+vec3(0.327,0.221,0.457));
            vec3 base = -inv*o;
            vec3 lo = base-rad;
            vec3 hi = base+rad;
            float a = max(0.041,max(lo.x,max(lo.y,lo.z)));
            float b = min(best,min(hi.x,min(hi.y,hi.z)));
            if (a>b) { continue; }
            float previous = a;
            float epsilon = 0.00061+0.00013*a;
            for (int i = 0; i<597; i++) {
                if (a>b) { break; }
                float f = granite(o+d*a,size,j%14);
                if (f<epsilon) {
                    for (int k = 0; k<4; k++) {
                        float m = 0.5*(a+previous);
                        if (granite(o+d*m,size,j%14)<epsilon) { a = m; }
                        else { previous = m; }
                    }
                    best = a;
                    key = float(j);
                    break;
                }
                previous = a;
                a += max(0.000049, 0.501*(f-epsilon*0.913));
            }
        }
    }
    return vec2(best,key);
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    vec3 eye = station();
    vec3 ray = gaze(uv);
    float last = 37.51;
    if (moved) { last += 1.2*max(0.0,eye.y-2.0); }
    vec2 obj = stones(eye,ray,last);
    return vec4(obj,0.0,1.0);
}

void main() { fragColor = draw(v_texCoord); }
