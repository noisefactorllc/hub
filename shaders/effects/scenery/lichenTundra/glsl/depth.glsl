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
uniform float aurora;
uniform float lichen;
uniform float foliage;
uniform float ripples;
uniform float stars;
uniform sampler2D crestTex;
uniform sampler2D patchTex;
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

float braid(float z) {
    float a = cp(z);
    return 0.497*sin(a*2.0-0.97)+0.307*cos(a*3.0+0.913)-0.533*sin(a-0.56);
}

vec3 camera() {
    float t = wave();
    float z = fract(travel)*24.0;
    float x = 0.617*braid(z+1.33)+2.511*(drift-0.5)+0.147*sin(t);
    float h = 1.313+0.719*(altitude-0.5)+0.079*cos(cp(z)*2.0-1.681);
    return vec3(x,h,z);
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    float tall = 1.0-smoothstep(0.67,1.537,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.211*resolution.x);
    p = turn(p,0.0091*sin(t*2.0+0.37));
    vec2 yz = turn(vec2(p.y,1.031-0.193*tall),0.073+0.097*(altitude-0.51)+0.014*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.026+0.057*tall-0.039*sin(t+0.71)+0.101*(drift-0.5));
    return normalize(vec3(xz.x,yz.x,xz.y));
}
float anchor() { return floor(camera().z*32.0); }
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = camera();
    if (rigChanged()) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],5.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!rigChanged()) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}
// The ground repeats every 24 m along the stream. Beyond the map the dry
// tundra at its sides goes on, mirrored, without a second stream. The shot
// itself only draws out the edge of the map.
int fold(int i) {
    if (i<0) {
        int m = (-1-i)%576;
        return int(floor(float(min(m,575-m))*leaving()+0.5));
    }
    if (i>1151) {
        int m = (i-1152)%576;
        return 1151-int(floor(float(min(m,575-m))*leaving()+0.5));
    }
    return i;
}
int around(int i) {
    int offset = i-768*(i/768);
    if (offset<0) { return offset+768; }
    return offset;
}
vec4 cornersAt(int ix, int iz) {
    if (!rigChanged()) {
        ivec2 lo = clamp(ivec2(ix,iz),ivec2(0),ivec2(1151,767));
        vec4 corners = texelFetch(patchTex,lo,0);
        if (ix<0) { corners = corners.xxzz; }
        return corners;
    }
    int a = fold(ix);
    int b = fold(ix+1);
    vec4 c = texelFetch(patchTex,ivec2(min(a,b),around(iz)),0);
    if (a>b) { return c.yxwz; }
    if (a==b) { return c.xxzz; }
    return c;
}
// Sum the slopes of dispersive capillaries. Opposite sweeps carry
// the small ripples through the wider standing wave at the fork.
vec3 waterNormal(vec2 p) {
    float t = wave();
    float a = cp(p.y);
    float u = cos(3.11*p.x+19.0*a-2.0*t+0.57*sin(3.0*a));
    float v = cos(-9.611*p.x+33.0*a+3.0*t+1.1*u);
    float w = cos(12.0*p.x+57.0*a-4.0*t+0.71*v);
    float grit = tile(p*vec2(13.17,29.0),vec2(1024.0,696.0))-0.5;
    float fine = tile(p*vec2(16.67,49.0)+vec2(0.39*v,0.39*u),vec2(1024.0,1176.0))-0.5;
    return normalize(vec3((u-1.41*v+0.71*w+1.57*fine)*0.0057*ripples,1.0,(2.37*u+1.03*v-0.56*w+1.937*grit+0.641*fine)*0.0073*ripples));
}
// Solve for the nearest crossing on each bilinear patch, including
// the double root along the skyline of an arch.
float patchTrace(vec3 eye, vec3 ray, float span) {
    float size = 32.0;
    vec2 offset = vec2(575.5,-0.5-anchor());
    vec2 q = eye.xz*size+offset;
    vec2 v = ray.xz*size;
    vec2 cell = floor(q);
    vec2 positive = step(vec2(0.0),v);
    vec2 side = positive*2.0-vec2(1.0);
    vec2 stride = vec2(1.0)/max(abs(v),vec2(0.000001));
    vec2 edges = abs(positive-fract(q))*stride;
    float entry = 0.0;
    for (int k = 0; k<20; k++) {
        // Offsets span the entire bounded ray interval in both maps.
        vec4 corners = cornersAt(int(cell.x),int(cell.y));
        float endT = min(min(edges.x,edges.y),span);
        float lengthT = max(0.0,endT-entry);
        vec2 a = q-cell+entry*v;
        vec2 b = v*lengthT;
        float xy = corners.x+corners.w-corners.y-corners.z;
        vec2 grad = corners.yz-vec2(corners.x);
        float c = eye.y+ray.y*entry-(corners.x+dot(grad,a)+xy*a.x*a.y);
        if (c<=0.0) { return entry; }
        float slope = dot(grad+xy*a.yx,b)-ray.y*lengthT;
        float curve = -xy*b.x*b.y;
        float disc = slope*slope-4.0*c*curve;
        if (disc>=0.0) {
            float den = slope+sqrt(disc);
            if (den>=2.0*c) { return entry+lengthT*(2.0*c/den); }
        }
        if (endT>=span) { break; }
        if (edges.x<edges.y) {
            cell.x += side.x;
            edges.x += stride.x;
        } else {
            cell.y += side.y;
            edges.y += stride.y;
        }
        entry = endT;
    }
    return 211.0;
}

vec4 ceilingAt(vec2 p) {
    vec2 q = vec2(p.x*32.0+576.0,p.y*32.0-anchor());
    if (rigChanged()) {
        q.x = float(fold(int(floor(q.x))))+0.5;
        q.y = q.y-768.0*floor(q.y/768.0);
    }
    return texelFetch(crestTex,clamp(ivec2(q/6.0),ivec2(0),ivec2(191,127)),0);
}

float march(vec3 eye, vec3 ray, float last, float start) {
    for (int stepId = 0; stepId<24; stepId++) {
        float d = start+float(stepId)*1.46;
        if (d>last) { break; }
        vec4 coarse = ceilingAt(eye.xz+ray.xz*(d+0.73));
        if (eye.y+ray.y*d+min(0.0,ray.y*1.46)>coarse.x+0.0001) { continue; }
        for (int row = 0; row<4; row++) {
            float a = d+float(row)*0.365;
            if (a>=last) { break; }
            vec4 peak = ceilingAt(eye.xz+ray.xz*(a+0.1825));
            vec3 p = eye+ray*a;
            if (p.y+min(0.0,ray.y*0.365)>peak.z+0.0001) { continue; }
            float hit = patchTrace(p,ray,min(last-a,0.365));
            if (hit<1.0) { return a+hit; }
        }
    }
    if (rigChanged()) { return 60000.0; }
    return 211.0;
}

vec4 draw(vec2 uv) {
    vec3 eye = station();
    vec3 ray = gaze(uv);
    if (ray.y>=0.0 && !rigChanged()) { return vec4(211.0); }
    float maxT = min(34.0,23.737/max(0.01,ray.z));
    float soak = -eye.y/ray.y;
    float first = max(0.131,(eye.y-1.065)/max(0.00001,-ray.y));
    if (rigChanged()) {
        // A low eye may meet a hummock on a level ray as well.
        if ((ray.y>=0.0 && eye.y>1.065) || first>3000.0) { return vec4(60000.0); }
        if (ray.y>=0.0) { soak = 60000.0; }
        maxT = mix(maxT,first+34.0,leaving());
    }
    float land = march(eye,ray,min(maxT,soak+0.031),first);
    if (soak<land && soak<maxT) {
        vec3 point = eye+ray*soak;
        vec3 bounce = reflect(ray,waterNormal(point.xz));
        float reach = min(14.0,(23.749-point.z+eye.z)/max(0.017,bounce.z));
        if (rigChanged()) { reach = 14.0; }
        float bank = march(point,bounce,reach,0.001);
        return vec4(soak,bank,1.0,1.0);
    }
    return vec4(land,211.0,0.0,1.0);
}

void main() { fragColor = draw(v_texCoord); }
