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
uniform float surf;
uniform float sheen;
uniform float twilight;
uniform float incandescence;
uniform float steam;
uniform float ejecta;
uniform sampler2D pillowTex;
uniform sampler2D swellTex;
uniform sampler2D crestTex;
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

bool moved;
float viewShift;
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
float cycle(float s) { return 24.0*fract(s/24.0+0.5)-12.0; }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
vec3 camera() {
    float t = wave();
    float coast = fract(travel);
    return vec3(3.173+2.471*(approach-0.5)+0.237*cos(2.0*t),3.321+1.421*altitude,24.0*fract(coast+0.6041666667));
}
vec3 station() {
    if (!moved) { return camera(); }
    vec3 place = rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),8.0);
    place.z = 24.0*fract(place.z/24.0);
    return place;
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    float tall = 1.0-smoothstep(0.61,1.51,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.217*resolution.x);
    if (moved) { p *= rigFov(); }
    p = turn(p,0.0071*sin(t*2.0+1.61));
    vec2 yz = turn(vec2(p.y,1.031-0.207*tall),0.217+0.071*tall+0.073*(altitude-0.5)+0.019*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.137+0.071*tall+0.271*(approach-0.5)+0.071*sin(2.0*t));
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!moved) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
// Reflect the inland strip at shared sample centers.
bool submerged;
float sight;
float arrival;
float inland(float x) {
    if (x>=-9.5875) { return x; }
    return -1.9875-abs(15.2*fract((x+9.5875)/15.2)-7.6);
}
float waveLevel(vec2 point) {
    vec2 q = fract(point/24.0)*640.0-vec2(0.5);
    ivec2 indexSea = (ivec2(floor(q))+ivec2(640))%ivec2(640);
    vec4 h = texelFetch(swellTex,indexSea,0);
    vec2 uv = fract(q);
    return mix(mix(h.x,h.y,uv.x),mix(h.z,h.w,uv.x),uv.y);
}
vec4 benchCell(int ix, int iz) {
    vec4 corners = vec4(0.0);
    int col = min(ix,766);
    int row = (iz+11520)%960;
    if (ix<0) {
        int kFold = (303-ix)%608;
        col = max(303-kFold,kFold-304);
        corners = texelFetch(pillowTex,ivec2(col,row),0);
        vec2 lift = 0.001775*vec2(float(col-ix));
        if (kFold>=304) {
            corners = corners.yxwz;
            lift += vec2(0.001775,-0.001775);
        }
        if (ix< -304 && viewShift<1.0) {
            vec4 old = texelFetch(pillowTex,ivec2(304,row),0);
            corners = mix(old.xxzz,corners,viewShift);
        }
        corners += lift.xyxy*viewShift;
    } else {
        corners = texelFetch(pillowTex,ivec2(col,row),0);
        if (submerged && ix>=582) {
            vec2 shore = (vec2(float(ix)-383.5)+vec2(0.0,1.0))/40.0;
            vec2 sink = 5.0*smoothstep(vec2(5.0),vec2(9.6),shore);
            corners -= sink.xyxy*smoothstep(vec4(0.6),vec4(1.05),-corners);
        }
    }
    return corners;
}

vec4 ceilingAt(vec2 p) {
    float x = inland(p.x);
    int i = int(floor(x/0.15))+244;
    if (i>527) { i = 368+(i-368)%160; }
    int j = int(floor(fract(p.y/24.0)*160.0))%160;
    vec4 top = texelFetch(crestTex,ivec2(i,j),0);
    if (p.x< -8.98) {
        float rise = viewShift*0.071*(x-p.x);
        top.x += rise+0.086;
        top.z += rise+0.022;
        if (viewShift<1.0 && p.x< -16.56) {
            int old = max(0,int(floor(p.x/0.15))+244);
            top = max(top,texelFetch(crestTex,ivec2(old,j),0));
        }
    }
    if (submerged) {
        if (top.x< -1.05) { top.x = -1.05-5.0*smoothstep(5.0,9.6,p.x-0.62); }
        if (top.z< -1.05) { top.z = -1.05-5.0*smoothstep(5.0,9.6,p.x-0.17); }
    }
    return top;
}

// Walk each crossed cell exactly once. Intersecting a bilinear
// height patch with a ray gives a quadratic, including grazing hits
// whose two endpoints both lie above the surface.
float patchTrace(vec3 eye, vec3 ray, float span, bool oceanLayer) {
    float size = 40.0;
    vec2 offset = vec2(383.5,-0.5);
    if (oceanLayer) {
        size = 640.0/24.0;
        offset = vec2(-0.5);
    }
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
        int ix = int(cell.x);
        int iz = int(cell.y);
        vec4 corners = vec4(0.0);
        if (oceanLayer) {
            corners = texelFetch(swellTex,ivec2(ix-640*int(floor(float(ix)/640.0)),(iz+11520)%640),0);
        } else {
            corners = benchCell(ix,iz);
        }
        float endT = min(min(edges.x,edges.y),span);
        float lengthT = max(0.0,endT-entry);
        vec2 a = q-cell+entry*v;
        vec2 b = v*lengthT;
        float xy = corners.x+corners.w-corners.y-corners.z;
        vec2 grad = corners.yz-vec2(corners.x);
        float c = eye.y+ray.y*entry-(corners.x+dot(grad,a)+xy*a.x*a.y);
        if (oceanLayer && submerged) { c = -c; }
        if (c<=0.0) { return entry; }
        float slope = dot(grad+xy*a.yx,b)-ray.y*lengthT;
        float curve = -xy*b.x*b.y;
        if (oceanLayer && submerged) { slope = -slope; curve = -curve; }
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

vec2 trace(vec3 eye, vec3 ray) {
    // Enter either the sea slab or the rising inland half-space.
    float h = eye.y-3.131;
    float inlandH = h+viewShift*0.071*(eye.x+9.5875);
    float rate = ray.y+viewShift*0.071*ray.x;
    float first = 211.0;
    if (h<=0.0) { first = 0.0; }
    else if (ray.y<0.0) { first = -h/ray.y; }
    if (inlandH<=0.0) { first = 0.0; }
    else if (rate<0.0) { first = min(first,-inlandH/rate); }
    arrival = viewShift*max(0.0,first-3.0);
    float start = max(0.117,first);
    float limit = min(209.0,arrival+37.1*sight);
    if (submerged) { limit = 14.0; start = 0.001; }
    if (rate>0.0 && ray.y>0.0) { limit = min(limit,max(-inlandH/rate,-h/ray.y)); }
    for (int cell = 0; cell<48; cell++) {
        float d = start+float(cell)*1.19;
        if (d>limit) { break; }
        vec3 far = eye+ray*(d+1.19);
        vec4 coarse = ceilingAt(eye.xz+ray.xz*(d+0.595));
        if (min(far.y,eye.y+ray.y*d)>max(coarse.x,coarse.y)+0.0001) { continue; }
        for (int row = 0; row<4; row++) {
            float a = d+float(row)*0.2975;
            if (a>limit) { break; }
            vec3 b = eye+ray*(a+0.2975);
            vec4 peak = ceilingAt(eye.xz+ray.xz*(a+0.14875));
            float hit = 211.0;
            vec3 p = eye+ray*a;
            float span = min(0.2975,limit-a);
            if (min(b.y,p.y)<=peak.z+0.0001) { hit = patchTrace(p,ray,span,false); }
            if (min(b.y,p.y)<=peak.w+0.0001 && (!submerged || max(p.y,b.y)>=-0.45)) {
                float water = patchTrace(p,ray,min(hit,span),true);
                if (water<hit && water<=span) { return vec2(a+water,1.0); }
            }
            if (hit<=span) { return vec2(a+hit,0.0); }
        }
    }
    return vec2(211.0,0.0);
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = leaving();
    vec3 eye = station();
    submerged = eye.y<0.8 && eye.y<waveLevel(eye.xz);
    // Test the same lifted, submerged cell as the ray walk at the eye.
    if (moved && eye.y<3.131+0.071*max(0.0,-eye.x)) {
        vec2 grid = eye.xz*40.0+vec2(383.5,-0.5);
        ivec2 cell = ivec2(floor(grid));
        vec4 h = benchCell(cell.x,cell.y);
        vec2 f = fract(grid);
        float floorY = mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
        if (eye.y<floorY) { return vec4(0.0,0.0,0.0,-1.0); }
    }
    sight = 1.0+0.09*viewShift*max(0.0,eye.y-4.0);
    vec2 hit = trace(eye,viewRay(uv));
    float rangeD = max(0.0,hit.x-arrival)/sight;
    if (hit.x>=210.0) { rangeD = 211.0; }
    if (submerged) { return vec4(hit,rangeD,0.0); }
    return vec4(hit,rangeD,1.0);
}

void main() { fragColor = draw(v_texCoord); }
