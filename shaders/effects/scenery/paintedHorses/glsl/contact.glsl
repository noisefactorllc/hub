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
uniform float ochre;
uniform float torch;
uniform float karst;
uniform float skylight;
uniform float embers;
uniform float pools;
uniform sampler2D rockTex;
uniform sampler2D ridgeTex;
uniform sampler2D rimTex;
in vec2 v_texCoord;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float cycle() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }

float tile(vec2 p, float size) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-floor(l/size)*size;
    vec2 b = a+vec2(1.0);
    b -= floor(b/size)*size;
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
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

float horseView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

// Keep the free camera within the limestone passage. Ease toward the
// sides, ceiling and uneven bank while leaving longitudinal travel free.
float clearance(float value, float anchor, float lo, float hi) {
    float rise = hi-anchor;
    float fall = anchor-lo;
    if (value>anchor) { return anchor+rise*(value-anchor)/(rise+value-anchor); }
    return anchor-fall*(anchor-value)/(fall+anchor-value);
}

vec3 shotEye() {
    float t = cycle();
    return vec3(-0.323+0.619*(approach-0.5)+0.181*sin(t*2.0),0.989+0.431*altitude+0.031*cos(t*5.0),12.0*fract(travel));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 place = rigOrigin(shotEye(),vec3(cos(0.637),0.0,-sin(0.637)),vec3(0.0,1.0,0.0),vec3(sin(0.637),0.0,cos(0.637)),2.0);
    place.z = 12.0*fract(place.z/12.0);
    vec3 home = shotEye();
    place.x = clearance(place.x,home.x,-0.84,1.019);
    place.y = clearance(place.y,home.y,0.932,2.078);
    return place;
}
vec3 viewRay(vec2 uv) {
    float portrait = 1.0-smoothstep(0.63,1.317,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.23);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.019*cos(cycle()));
    vec2 yz = turn(vec2(p.y,0.953-0.31*portrait),-0.089-0.037*sin(cycle()*2.0));
    vec2 xz = turn(vec2(p.x,yz.y),-0.637-0.031*cos(cycle())-0.157*portrait);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(cos(0.637),0.0,-sin(0.637)),vec3(0.0,1.0,0.0),vec3(sin(0.637),0.0,cos(0.637)));
}

// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.
float cutPatch(vec4 h, vec2 uv, vec2 vel, float height, float dy, float span, bool roaming) {
    if (height+min(dy,0.0)*span>max(max(h.x,h.y),max(h.z,h.w))) { return 100.0; }
    vec2 sl = h.yz-vec2(h.x);
    float twist = h.x-h.y-h.z+h.w;
    float c = height-h.x-dot(uv,sl)-twist*uv.x*uv.y;
    if (c<=0.0) { return 0.0; }
    float m = dy-dot(vel,sl)-twist*dot(uv,vel.yx);
    float q = -twist*vel.x*vel.y;
    float disc = m*m-4.0*q*c;
    if (disc>=0.0) {
        if (roaming && m>0.0 && q<0.0) {
            float later = (m+sqrt(disc))/(-2.0*q);
            if (later<=span) { return later; }
            return 100.0;
        }
        float denom = sqrt(disc)-m;
        if (denom>0.0000001) {
            float root = 2.0*c/denom;
            if (root<=span) { return root; }
        }
    }
    return 100.0;
}

vec4 corners(ivec2 cell, int index) {
    int j = (cell.y+3072)%768;
    int k = (j+1)%768;
    int i = cell.x;
    return vec4(texelFetch(rockTex,ivec2(i,j),0)[index],texelFetch(rockTex,ivec2(i+1,j),0)[index],
                texelFetch(rockTex,ivec2(i,k),0)[index],texelFetch(rockTex,ivec2(i+1,k),0)[index]);
}

// Snap the crossed edge to the entering cell instead of nudging the ray.
// At a nearly parallel edge a time nudge can round back to the same texel.
vec2 nextCaveCell(vec2 origin, vec2 velocity, vec2 dir, vec2 blockId, float spanCells, vec2 edge, float atT) {
    vec2 lower = blockId*spanCells;
    vec2 upper = lower+vec2(spanCells-1.0);
    vec2 atEdge = clamp(floor(origin+velocity*atT),lower,upper);
    if (edge.x<=atT) { atEdge.x = lower.x+dir.x*(spanCells+1.0)-1.0; }
    if (edge.y<=atT) { atEdge.y = lower.y+dir.y*(spanCells+1.0)-1.0; }
    return atEdge;
}

float contact(vec2 coord, vec2 direction, float h0, float dy, int index, float start, float end, bool roaming) {
    vec2 origin = coord*64.0;
    vec2 velocity = direction*64.0;
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    float a = max(0.0001,start);
    if (roaming) { inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(1.0e-20)); }
    vec2 cursor = floor(origin+velocity*a);
    float checkTo = 0.0;
    float verifyTo = 0.0;
    for (int k = 0; k<1728; k++) {
        if (a>=end || (!roaming && k>=247)) { break; }
        vec2 g = origin+velocity*(a+0.000011);
        if (roaming) { g = cursor; }
        if (g.x<0.0 || g.x>=512.0) { break; }
        if (a>=checkTo-0.000001) {
            vec2 blockId = floor(g/16.0);
            vec2 edge = ((blockId+dir)*16.0-origin)*inv;
            checkTo = min(end,min(edge.x,edge.y));
            float roof = texelFetch(rimTex,ivec2(int(blockId.x),(int(blockId.y)+192)%48),0)[index];
            if (h0+min(dy*a,dy*checkTo)>roof) {
                if (roaming) {
                    cursor = nextCaveCell(origin,velocity,dir,blockId,16.0,edge,checkTo);
                    a = max(a,checkTo);
                } else { a = max(a+0.000009,checkTo); }
                continue;
            }
        }
        if (a>=verifyTo-0.000001) {
            vec2 blockId = floor(g*0.25);
            vec2 edge = ((blockId+dir)*4.0-origin)*inv;
            verifyTo = min(end,min(edge.x,edge.y));
            float roof = texelFetch(ridgeTex,ivec2(int(blockId.x),(int(blockId.y)+768)%192),0)[index];
            if (h0+min(dy*a,dy*verifyTo)>roof) {
                if (roaming) {
                    cursor = nextCaveCell(origin,velocity,dir,blockId,4.0,edge,verifyTo);
                    a = max(a,verifyTo);
                } else { a = max(a+0.000009,verifyTo); }
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-origin)*inv;
        float b = min(end,min(next.x,next.y));
        vec4 h = corners(ivec2(cell),index);
        float cut = cutPatch(h,origin+velocity*a-cell,velocity,h0+dy*a,dy,b-a,roaming);
        if (cut<99.0) { return a+cut; }
        if (roaming) {
            cursor = nextCaveCell(origin,velocity,dir,cell,1.0,next,b);
            a = max(a,b);
        } else { a = max(a+0.000009,b); }
    }
    return 100.0;
}

// Intersect the enclosing gallery in its two wall charts and floor chart.
// Rising reflected rays can still graze the bank before reaching the roof.
vec2 trace(vec3 eye, vec3 ray) {
    bool roaming = horseView()>0.0;
    float limit = 19.0;
    float materialId = 4.0;
    float h = 0.163;
    if (ray.y< -0.0001 && eye.y>h+0.001) {
        float water = (h-eye.y)/ray.y;
        if (water<limit) { limit = water; materialId = 5.0; }
    }
    if (ray.y>0.0001) {
        float hole = (5.617-eye.y)/ray.y;
        if (hole<limit) { limit = hole; materialId = 6.0; }
    }
    if (ray.x>0.0 || eye.x>=1.113) {
        float start = (1.113-eye.x)/max(0.000001,ray.x);
        float wall = contact(eye.yz,ray.yz,-eye.x,-ray.x,0,start,limit,roaming);
        if (wall<limit) { limit = wall; materialId = 0.0; }
    }
    if (ray.x<0.0 || eye.x<= -1.117) {
        float start = (eye.x+1.117)/max(0.000001,-ray.x);
        float left = contact(eye.yz,ray.yz,eye.x,ray.x,3,start,limit,roaming);
        if (left<limit) { limit = left; materialId = 3.0; }
    }
    vec2 pos = eye.xz+vec2(3.75,0.0);
    float cap = 0.913;
    if (eye.x+min(0.0,ray.x*limit)< -0.841) { cap = 2.21; }
    if (eye.y<=cap || ray.y<0.0) {
        float start = (eye.y-cap)/max(0.000001,-ray.y);
        float stopAt = limit;
        if (ray.y>0.0) { stopAt = min(limit,(cap-eye.y)/ray.y); }
        float ground = contact(pos,ray.xz,eye.y,ray.y,1,start,stopAt,roaming);
        if (ground<limit) { limit = ground; materialId = 1.0; }
    }
    if (ray.y>0.0 || (roaming && eye.y>=2.179)) {
        float start = 0.0;
        float stopAt = limit;
        if (ray.y>0.0) { start = (2.179-eye.y)/ray.y; }
        if (ray.y<0.0) { stopAt = min(stopAt,(2.179-eye.y)/ray.y); }
        float roof = contact(pos,ray.xz,-eye.y,-ray.y,2,start,stopAt,roaming);
        if (roof<limit) { limit = roof; materialId = 2.0; }
    }
    return vec2(limit,materialId);
}

vec2 chart(vec3 p, int id) {
    if (id==0 || id==3) { return p.yz; }
    return p.xz+vec2(3.75,0.0);
}
float stone(vec2 uv, int id) {
    vec2 g = uv*64.0;
    g.x = clamp(g.x,0.0,511.999);
    vec4 h = corners(ivec2(floor(g)),id);
    vec2 f = fract(g);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

// Mirror the gallery across the pool. Each drop expands into a fading
// packet of capillaries. Both the drop positions and the wave slope wrap.
vec4 poolRefined(vec3 eye, vec3 ray, float depth) {
    vec3 p = eye+ray*depth;
    float t = cycle();
    vec2 q = p.xz*vec2(1.0,3.0);
    float surge = tile(q*3.5-vec2(0.0,0.331*sin(t)),126.0);
    float choppy = tile(q*6.5+vec2(0.317*cos(t*2.0),0.491*sin(t)),234.0);
    vec2 cell = floor(p.xz);
    float seed = hashCell(ivec2(vec2(cell.x,cell.y-12.0*floor(cell.y/12.0))));
    float age = fract(5.0*fract(time)+seed*41.3);
    vec2 delta = fract(p.xz)-vec2(0.37+0.26*seed,0.51+0.11*cos(73.1*seed));
    float radius = length(delta);
    float s = radius-0.359*age;
    float ring = sin(s*229.7)*bell(s*17.0)*sq(sin(3.14159*age))*smoothstep(0.17,0.67,seed);
    vec2 ripple = 0.017*ring*delta/max(0.011,radius);
    vec3 n = normalize(vec3(0.017*(surge-0.5)+ripple.x,1.0,0.027*(choppy-0.5)+ripple.y));
    float motion = horseView();
    if (motion>0.0) {
        // Average the shortest wave packets across the projected footprint.
        float footprint = depth*rigFov()/max(1.0,min(resolution.y,1.23*resolution.x)*max(0.049,-ray.y));
        float packet = 1.0-smoothstep(0.0061,0.0261,footprint);
        float swell = 1.0-smoothstep(0.043,0.191,footprint);
        float reach = 1.0-smoothstep(0.077,0.31,footprint);
        vec2 current = vec2(0.023*(surge-0.5)*reach,0.034*(choppy-0.5)*swell);
        float phase = 5.235987756*p.z+3.11*p.x+2.0*t+0.77*surge;
        float secondary = 2.617993878*p.z-5.23*p.x-3.0*t+1.23*choppy;
        current += vec2(0.0036,0.004)*sin(phase)*reach;
        current += vec2(-0.004,0.002)*sin(secondary)*reach;
        current += ripple*packet;
        // Limit local slope at grazing incidence so the bounce exits the pool.
        current = mix(n.xz/n.y,current,motion);
        float slope = max(0.00001,length(current));
        current *= min(1.0,0.461*max(0.0001,-ray.y)/slope);
        n = normalize(vec3(current.x,1.0,current.y));
    }
    float fresnel = 0.147+0.791*pow(1.0-sat(-dot(ray,n)),3.0);
    float edge = smoothstep(0.0,0.141,0.163-stone(chart(p,1),1));
    return vec4(reflect(ray,n),pools*(fresnel+0.37)*(0.59+0.41*edge));
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec2 h = vec2(0.0);
    float first = 0.0;
    for (int hop = 0; hop<2; hop++) {
        h = trace(eye,ray);
        if (hop==0) { first = h.x; }
        if (h.y!=5.0) { break; }
        vec4 bounce = poolRefined(eye,ray,h.x);
        eye += ray*h.x;
        ray = bounce.xyz;
        first = -first;
    }
    return vec4(h,first,0.0);
}

void main() { fragColor = draw(v_texCoord); }
