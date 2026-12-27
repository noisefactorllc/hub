#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float wind;
uniform float runnel;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D solarTex;
uniform sampler2D landTex;
uniform sampler2D visibilityTex;
uniform sampler2D peakTex;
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

float rainView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    return vec3(0.791*(travel-0.5),0.839+0.37*(altitude-0.5),1.37*(approach-0.5));
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    // Follow the valley bend as the dolly passes the lower buttresses.
    float bend = smoothstep(2.08,4.79,-eye.z)*(1.0-smoothstep(7.43,11.12,-eye.z));
    eye.x -= 1.67*bend;
    float z = clamp(eye.z,-2.1,11.6);
    float center = 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
    float rise = smoothstep(0.38,2.18,abs(eye.x-center));
    float outer = max(1.0-smoothstep(-1.04,-0.66,eye.z),smoothstep(10.3,11.6,eye.z));
    float floorY = 0.44+0.90*max(outer,rise);
    eye.y = max(eye.y,mix(min(floorY,shotOrigin().y),floorY,rainView()));
    return eye;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y,0.89),-(0.099+0.033*(altitude-0.5)));
    vec2 xz = turn(vec2(film.x,yz.y),0.12*(travel-0.5)-0.036);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 sun() { return normalize(vec3(0.613,0.554,1.0)); }

vec2 candidates(vec3 ray) {
    if (ray.z <= 0.001) { return vec2(262143.0,131071.0); }
    vec2 coord = (ray.xy/ray.z)/vec2(0.04,0.05)+vec2(64.0,32.0);
    if (coord.x < 0.0 || coord.y < 0.0 || coord.x >= 128.0 || coord.y >= 64.0) {
        return vec2(262143.0,131071.0);
    }
    return texelFetch(visibilityTex,ivec2(coord),0).xy;
}
// Clip the fitted river stones by bedding and oblique joint planes.
// The same cuts apply below the surface and in the canopy shadow pass.
vec4 joint(int side, float seed) {
    if (side==0) { return vec4(0.28,1.0,0.17,0.74+0.18*seed); }
    if (side==1) { return vec4(0.75,0.17,0.68,0.76+0.19*seed); }
    if (side==2) { return vec4(-0.69,0.61,-0.51,0.92-0.13*seed); }
    return vec4(0.38,0.53,-0.84,0.97-0.27*seed);
}
vec2 brokenStone(vec3 p,vec3 d,float entry,float exitT,float seed) {
    vec2 slab = vec2(entry,exitT);
    for (int j = 0; j<4; j++) {
        vec4 cut = joint(j,seed);
        float delta = cut.w-dot(cut.xyz,p);
        float slope = dot(cut.xyz,d);
        if (abs(slope)<0.0000001) {
            if (delta<0.0) { return vec2(1.0,-1.0); }
        } else if (slope<0.0) {
            slab.x = max(slab.x,delta/slope);
        } else {
            slab.y = min(slab.y,delta/slope);
        }
    }
    return slab;
}

// A half turn follows the upstream channel. On the flanks each set of
// buttresses, ribs and roots is translated along with its parent trunk.
vec3 treeOffset(int g) {
    if (g==0 || g==32 || (g>=10 && g%2==0)) { return vec3(-1.89,0.0,-6.08); }
    if (g==1 || g>=10) { return vec3(-0.98,0.0,-5.351); }
    if (g==2) { return vec3(-6.72,0.0,-9.09); }
    if (g==3) { return vec3(1.09,0.0,-9.61); }
    return vec3(10.161,0.0,-16.917);
}

vec3 trace(vec3 viewOrigin, vec3 beam, float limit, vec2 mask) {
    vec3 best = vec3(limit,-1.0,0.0);
    bool expanded = rainView()>0.0;
    for (int stand = 0; stand<3; stand++) {
        if (stand!=0 && !expanded) { break; }
        vec3 eye = viewOrigin;
        vec3 ray = beam;
        if (stand==1) {
            if (min(eye.z,eye.z+ray.z*best.x)> -2.079) { continue; }
            eye = vec3(-2.013-eye.x,eye.y,-2.079-eye.z);
            ray = vec3(-ray.x,ray.y,-ray.z);
        }
        vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
        uint groups = uint(mask.x);
        uint remaining = uint(mask.y);
        if (stand==1) { groups = 262143u; remaining = 32767u; }
        if (stand==2) { groups = 261151u; remaining = 16384u; }
        int baseIndex = 0;
        for (int stepId = 0; stepId<35; stepId++) {
            if (groups==0u) {
                if (remaining==0u) { break; }
                groups = remaining;
                remaining = 0u;
                baseIndex = 18;
            }
            int g = baseIndex + int(floatBitsToUint(float(groups & (~groups+1u)))>>23u)-127;
            groups = groups & (groups-1u);
            vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
            vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
            vec3 localEye = eye;
            if (stand==1 && g==5) { localEye.x -= 1.95; }
            if (stand==2) { localEye -= treeOffset(g); }
            vec3 t0g = (lo.xyz-localEye)*inv;
            vec3 t1g = (hi.xyz-localEye)*inv;
            vec3 entry = min(t0g,t1g);
            vec3 exitT = max(t0g,t1g);
            float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
            if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
            uint activeSet = 4095u;
            if (stand==0 && (mask.x!=262143.0 || mask.y!=131071.0)) {
                vec2 tile = (ray.xy/ray.z)/vec2(0.04,0.05)+vec2(64.0,32.0);
                int row = 64*(1+g/8);
                vec4 words = texelFetch(visibilityTex,ivec2(tile)+ivec2(0,row),0);
                activeSet = (uint(words[(g/2)%4]) >> uint(12*(g%2))) & 4095u;
            }
            for (int bit = 0; bit<12; bit++) {
                if (activeSet==0u) { break; }
                int i = int(lo.w)+int(floatBitsToUint(float(activeSet & (~activeSet+1u)))>>23u)-127;
                activeSet = activeSet & (activeSet-1u);
                vec3 rel = localEye-texelFetch(poseTex,ivec2(0,i),0).xyz;
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                vec3 extent = vec3(u.w,v.w,w.w);
                vec3 a = o/extent;
                vec3 b = d/extent;
                float scale = 1.0/dot(b,b);
                float mid = -dot(a,b)*scale;
                vec3 foot = a+b*mid;
                float r2 = 1.0-dot(foot,foot);
                if (r2 <= 0.0) { continue; }
                float halfT = sqrt(r2*scale);
                float nearT = mid-halfT;
                float farT = mid+halfT;
                if (g>=18 && g<32 && nearT<best.x) {
                    vec2 slab = brokenStone(foot,b,-halfT,halfT,fract(texelFetch(poseTex,ivec2(0,i),0).w));
                    nearT = mid+slab.x;
                    farT = mid+slab.y;
                }
                if (nearT > 0.0 && nearT < min(farT,best.x)) {
                    best = vec3(nearT,float(i),farT-nearT);
                    if (stand!=0) { best.z = -float(stand); }
                } else if (expanded && nearT<=0.0 && farT>0.0 && farT<best.x) {
                    best = vec3(farT,float(i),-float(stand));
                }
            }
        }
    }
    return best;
}

// Continue the bend by staggering successive upstream sections. Join
// the gravel, moss and water at shared grid vertices so the two passes
// reconstruct the very same surface through each overlap.
vec4 runnelRow(int x, int z) {
    int i = 32+((x-32)%480+480)%480;
    vec4 h = texelFetch(landTex,ivec2(i,z),0);
    if (i>480) {
        h = mix(h,texelFetch(landTex,ivec2(i-480,z),0),smoothstep(480.0,511.0,float(i)));
    }
    return h;
}

vec4 runnelVertex(ivec2 cell, float motion) {
    int x = cell.x;
    int z = cell.y;
    if (motion<=0.0 || (x>=32 && x<=480 && z>=0 && z<=384)) {
        return texelFetch(landTex,cell,0);
    }
    if (z<0) {
        x = 352-x;
        z = -z;
    }
    if (z>=448) {
        int section = (z-128)/320;
        x -= 160*section;
        z -= 320*section;
    }
    vec4 h = runnelRow(x,z);
    if (z>384) {
        h = mix(h,runnelRow(x-160,z-320),smoothstep(384.0,447.0,float(z)));
    }
    if (cell.y<0 && cell.y> -32) {
        h = mix(runnelRow(cell.x,z),h,smoothstep(0.0,32.0,float(z)));
    }
    if (motion<1.0) {
        ivec2 edge = clamp(cell,ivec2(0),ivec2(511,447));
        vec2 gap = abs(vec2(cell-edge));
        float fade = mix(motion,1.0,smoothstep(0.0,32.0,max(gap.x,gap.y)));
        h = mix(texelFetch(landTex,edge,0),h,fade);
    }
    return h;
}

// One bound for both sizes of peak tile, including any reflected,
// staggered or clamped source contributing to a corner.
float runnelTop(int x, int z, int unit, int band) {
    int stride = 32/unit;
    int width = 480/unit;
    int i = stride+((x-stride)%width+width)%width;
    float h = texelFetch(peakTex,ivec2(i,z)*(unit/8),0)[band];
    if (i>=width) {
        h = max(h,texelFetch(peakTex,ivec2(i-width,z)*(unit/8),0)[band]);
    }
    return h;
}

float runnelBound(ivec2 cell, int unit, int band, float motion) {
    int x = cell.x;
    int z = cell.y;
    if (motion<=0.0 || (x>=32/unit && x<480/unit && z>=0 && z<384/unit)) {
        return texelFetch(peakTex,cell*(unit/8),0)[band];
    }
    if (z<0) {
        x = 352/unit-1-x;
        z = -1-z;
    }
    if (z>=448/unit) {
        int section = (z-128/unit)/(320/unit);
        x -= (160/unit)*section;
        z -= (320/unit)*section;
    }
    float h = runnelTop(x,z,unit,band);
    if (z>=384/unit) {
        h = max(h,runnelTop(x-160/unit,z-320/unit,unit,band));
    }
    if (cell.y<0 && cell.y>= -32/unit) {
        h = max(h,runnelTop(cell.x,z,unit,band));
    }
    if (motion<1.0) {
        ivec2 edge = clamp(cell,ivec2(0),ivec2(512/unit-1,448/unit-1));
        h = max(h,texelFetch(peakTex,edge*(unit/8),0)[band]);
    }
    return h;
}

vec4 channelAt(vec2 p) {
    float motion = rainView();
    if (motion>0.0) {
        vec2 q = p/0.033+vec2(206.5,31.5);
        ivec2 cell = ivec2(floor(q));
        vec2 uv = fract(q);
        vec4 lo = mix(runnelVertex(cell,motion),runnelVertex(cell+ivec2(1,0),motion),uv.x);
        vec4 hi = mix(runnelVertex(cell+ivec2(0,1),motion),runnelVertex(cell+ivec2(1),motion),uv.x);
        return mix(lo,hi,uv.y);
    }
    vec2 grid = clamp(p/0.033+vec2(206.5,31.5),vec2(0.0),vec2(510.999,446.999));
    ivec2 i = ivec2(grid);
    vec2 f = fract(grid);
    vec4 a = mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(landTex,i+ivec2(0,1),0),texelFetch(landTex,i+ivec2(1),0),f.x);
    return mix(a,b,f.y);
}
float floorAt(vec2 p) { return channelAt(p).x; }

// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
float terrain(vec3 eye, vec3 ray, float limit, int layer) {
    vec2 gridOrigin = eye.xz/0.033+vec2(206.5,31.5);
    vec2 velocity = ray.xz/0.033;
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    vec2 bounds = vec2(510.997,446.997);
    float motion = rainView();
    bool outside = min(gridOrigin.x,gridOrigin.y)<0.0 || gridOrigin.x>=bounds.x || gridOrigin.y>=bounds.y;
    if (outside && motion<=0.0) { return 180.0; }
    vec2 exitT = (mix(vec2(0.001),bounds,dir)-gridOrigin)*inv;
    float span = min(limit,min(exitT.x,exitT.y));
    if (motion>0.0) {
        if (outside) { span = 0.0; }
        span = mix(span,min(64.0,limit),motion);
    }
    float a = 0.0;
    if (motion>0.0 && layer==0 && eye.y>1.12) {
        if (ray.y>=0.0) { return 180.0; }
        a = (1.12-eye.y)/ray.y;
    }
    if (layer==1 && eye.y>0.111) {
        if (ray.y>=0.0) { return 180.0; }
        a = (0.111-eye.y)/ray.y;
    }
    float coarseTo = 0.0;
    float checkTo = 0.0;
    for (int k = 0; k<2760; k++) {
        if (a>=span || (motion<=0.0 && k>=974)) { break; }
        float h = eye.y+ray.y*a;
        if (ray.y>0.0 && h>2.11) { break; }
        vec2 g = gridOrigin+velocity*(a+0.000026);
        if (motion>0.0) { g += sign(velocity)*0.000115; }
        if (a>=checkTo-0.000001) {
            if (a>=coarseTo-0.000001) {
                vec2 block = floor(g*0.03125);
                vec2 edge = ((block+dir)*32.0-gridOrigin)*inv;
                if (velocity.x==0.0) { edge.x = span; }
                if (velocity.y==0.0) { edge.y = span; }
                coarseTo = min(span,min(edge.x,edge.y));
                float upper = runnelBound(ivec2(block),32,layer+2,motion);
                if (min(h,eye.y+ray.y*coarseTo)>upper) {
                    a = max(a+0.00001,coarseTo);
                    continue;
                }
            }
            vec2 tile = floor(g*0.125);
            vec2 boundary = ((tile+dir)*8.0-gridOrigin)*inv;
            if (velocity.x==0.0) { boundary.x = span; }
            if (velocity.y==0.0) { boundary.y = span; }
            checkTo = min(span,min(boundary.x,boundary.y));
            float ceiling = runnelBound(ivec2(tile),8,layer,motion);
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-gridOrigin)*inv;
        if (velocity.x==0.0) { next.x = span; }
        if (velocity.y==0.0) { next.y = span; }
        float b = min(span,min(next.x,next.y));
        ivec2 i = ivec2(cell);
        ivec2 j = i+ivec2(1);
        float h00 = runnelVertex(i,motion)[layer];
        float h10 = runnelVertex(ivec2(j.x,i.y),motion)[layer];
        float h01 = runnelVertex(ivec2(i.x,j.y),motion)[layer];
        float h11 = runnelVertex(j,motion)[layer];
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            vec2 uv = gridOrigin+velocity*a-cell;
            vec2 sl = vec2(h10-h00,h01-h00);
            float twist = h00-h10-h01+h11;
            float c = h-h00-dot(uv,sl)-twist*uv.x*uv.y;
            if (c<=0.0) { return a; }
            float m = ray.y-dot(velocity,sl)-twist*dot(uv,velocity.yx);
            float q = -twist*velocity.x*velocity.y;
            float disc = m*m-4.0*q*c;
            if (disc>=0.0) {
                float denom = sqrt(disc)-m;
                if (denom>0.0000001) {
                    float root = a+2.0*c/denom;
                    if (root<=b) { return root; }
                }
            }
        }
        a = max(a+0.00001,b);
    }
    return 180.0;
}

float canopySample(vec3 p, bool expanded) {
    vec2 at = (p.xy-p.z*sun().xy/sun().z)/0.045333333+vec2(287.5,220.0);
    if (expanded) { at = (p.xy-p.z*sun().xy/sun().z)/0.094+vec2(191.5,115.5); }
    vec2 pos = clamp(at,vec2(0.0),vec2(382.999,286.999));
    ivec2 i = ivec2(floor(pos));
    vec2 f = fract(pos);
    vec4 cella = texelFetch(solarTex,i,0);
    vec2 a = cella.xy;
    if (expanded) { a = cella.zw; }
    vec4 cellb = texelFetch(solarTex,i+ivec2(1,0),0);
    vec2 b = cellb.xy;
    if (expanded) { b = cellb.zw; }
    vec4 cellc = texelFetch(solarTex,i+ivec2(0,1),0);
    vec2 c = cellc.xy;
    if (expanded) { c = cellc.zw; }
    vec4 celld = texelFetch(solarTex,i+ivec2(1,1),0);
    vec2 d = celld.xy;
    if (expanded) { d = celld.zw; }
    vec4 lit = vec4(a.y,b.y,c.y,d.y)*smoothstep(vec4(-0.04),vec4(0.11),vec4(p.z+0.083)-vec4(a.x,b.x,c.x,d.x));
    float sunlit = mix(mix(lit.x,lit.y,f.x),mix(lit.z,lit.w,f.x),f.y);
    return mix(sunlit,0.22,smoothstep(0.0,16.0,length(pos-at)));
}

float shaft(vec3 p) {
    float motion = rainView();
    if (motion<=0.0) { return canopySample(p,false); }
    if (motion>=1.0) { return canopySample(p,true); }
    return mix(canopySample(p,false),canopySample(p,true),motion);
}

// A split runs with the grain, while moss and water respond to gravity.
vec3 weather(vec3 p, vec3 n, vec3 ray, float grain, float stain, float moss, float roughness, vec3 bark) {
    float glow = shaft(p);
    float incidence = max(0.0, dot(n, sun()));
    float fresnel = sq(1.0 - abs(dot(ray, n)));
    float glaze = sat(dot(reflect(ray, n), sun()));
    float wet = 1.0 - smoothstep(0.06, 0.46, p.y);

    // Plush backlit emerald-chartreuse Pacific rainforest moss thriving on upward-facing roots & stones
    float upBias = smoothstep(0.08, 0.76, n.y);
    float nap = sat(moss * (0.72 + 0.48 * upBias) + 0.46 * sq(grain) - wet * 0.52);
    vec3 deepMoss = vec3(0.022, 0.068, 0.010);
    vec3 sunlitMoss = vec3(0.279, 0.476, 0.035);
    vec3 lichen = mix(deepMoss, sunlitMoss, sat(sq(grain + 0.22) * (0.55 + 0.65 * glow)));
    vec3 base = mix(bark, lichen, nap);

    float sky = 0.075 + 0.44 * sat(n.y + 0.36);
    float indirect = 0.38 + 0.62 * stain;
    vec3 coolMistLight = vec3(0.30, 0.49, 0.66) * sky * indirect;
    vec3 warmSun = vec3(1.18, 0.86, 0.42);
    vec3 light = coolMistLight + warmSun * glow * (0.183 + 2.19 * incidence);

    vec3 color = base * light * (0.36 + grain * 1.15) * (1.0 - 0.38 * wet);
    // Warm sunlit velvet moss subsurface translucency along grazing rims
    color += vec3(0.34, 0.54, 0.048) * nap * glow * fresnel * 0.78;
    vec3 reflection = vec3(0.18, 0.35, 0.44) * sky + warmSun * glow * 0.84;
    color += reflection * fresnel * (0.028 + 0.34 * wet + 0.213 * nap);
    color += warmSun * (0.18 + glow) * pow(glaze, 22.0 + 93.0 * roughness) * (0.061 + 1.37 * wet);
    return color;
}

// Fine grain falls below a pixel at walking distance. Keep its average
// energy and evaluate the low frequencies that survive the footprint.
float fineGrain(vec2 p) {
    vec2 q = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
    return 0.54*noise2(p)+0.27*noise2(q)+0.095;
}

vec3 redwood(vec3 p, vec3 ray, vec3 hit) {

    int i = int(hit.y);
    vec4 origin = texelFetch(poseTex,ivec2(0,i),0);
    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
    vec3 rel = p-origin.xyz;
    if (hit.z== -1.0) {
        rel = p-vec3(-2.013-origin.x,origin.y,-2.079-origin.z);
        if (i/12==5) { rel.x += 1.95; }
        u = vec4(-u.x,u.y,-u.z,u.w);
        v = vec4(-v.x,v.y,-v.z,v.w);
        w = vec4(-w.x,w.y,-w.z,w.w);
    } else if (hit.z== -2.0) { rel -= treeOffset(i/12); }
    vec3 q = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    vec3 size = vec3(u.w,v.w,w.w);
    vec3 st = q/size;
    float key = origin.w;

    vec3 grad = st/size;
    if (key>2.7) {
        for (int j = 0; j<4; j++) {
            vec4 cut = joint(j,fract(key));
            grad = mix(grad,cut.xyz/size,smoothstep(-0.11,-0.007,dot(st,cut.xyz)-cut.w));
        }
    }
    vec3 normal = normalize(grad.x*u.xyz+grad.y*v.xyz+grad.z*w.xyz);
    if (rainView()>0.0 && dot(normal,ray)>0.0) { normal = -normal; }

    vec2 projected = vec2(q.x*0.83+q.z*0.52,q.y+key*4.81);
    if (key<1.0) {
        projected = vec2(p.x-0.613*p.z+0.117*noise2(p.zy*vec2(1.1,0.73)),0.57*p.y);
    } else if (key<2.7) {
        projected = vec2(dot(p,vec3(0.779,-0.477,0.32)),p.z+0.74*p.y);
        projected.x += 0.17*noise2(projected*vec2(1.73,2.47));
    }
    if (key > 2.7) { projected = vec2(q.x+q.z,q.y+0.744*q.z); }
    float stain = fbm(projected*vec2(2.4,1.38));
    float knots = fbm(projected*vec2(8.0,2.76)+vec2(stain*1.36));
    vec2 scale = vec2(72.0);
    if (key<1.0) { scale = vec2(109.0,38.7); }
    float grain = fineGrain(projected*scale+vec2(3.41*knots));
    float grooves = fbm(projected*vec2(45.0,3.85)+vec2(4.02*knots,0.47*stain));
    float ridge = smoothstep(0.27,0.68,grooves);
    float moss = smoothstep(0.56,0.79,stain+normal.y*0.29+grain*0.14-0.039*p.y);
    vec3 wood = mix(vec3(0.007,0.002,0.001),vec3(0.381,0.091,0.026),ridge*ridge);
    vec3 bumpy = normalize(normal+vec3(0.22*(grain-0.5),0.31*(knots-0.5),0.0)+u.xyz*(grooves-0.5)*1.12);
    if (key > 2.7) {
        wood = mix(vec3(0.052,0.073,0.067),vec3(0.18,0.14,0.093),smoothstep(0.28,0.69,knots));
        moss *= smoothstep(0.03,0.25,p.y);
        vec2 chips = p.xy+vec2(-0.72,0.63)*p.z;
        float fracture = fbm(chips*23.0);
        bumpy = normalize(normal+0.57*vec3(grain-0.5,fracture-0.5,grooves-0.5));
    }
    // Split ridges catch a hairline of light. Pin the breakup to the
    // world rather than restarting the grain at each section of a root.
    vec2 cut = vec2(p.x*0.78+p.z*0.61,p.y);
    cut.x += 0.071*noise2(p.xy*vec2(3.7,1.1)+vec2(p.z));
    float fissure = noise2(cut*vec2(17.0,1.9)+vec2(stain*2.1));
    float fiber = noise2(cut*vec2(174.0,9.7)+vec2(7.0*fissure,0.0));
    vec2 pore = (p.xy+p.z*vec2(0.64,0.23))*214.0;
    if (key<1.0) { pore = projected*vec2(213.0,109.1)+vec2(4.6*knots,3.73*stain); }
    float pits = noise2(pore);
    float patina = smoothstep(0.36,0.71,grain+0.32*(pits-0.5));
    vec3 col = weather(p,bumpy,ray,grain,stain,moss,knots,wood);
    col *= 0.43+0.77*patina+0.36*pits;
    if (key<1.0) {
        float fold = fbm(projected*vec2(6.36,1.18)+vec2(0.613*stain));
        float flake = smoothstep(0.14,0.48,fissure);
        vec3 cedar = vec3(0.213,0.069,0.023)*sq(0.24+fold)*flake*(0.37+grain);
        col = col*(0.47+0.63*flake)+cedar*(1.0-moss)*(0.47+0.81*max(0.0,normal.x))*(0.56+0.97*sq(patina));
    }
    float glancing = sq(sat(dot(bumpy,sun())+0.37));
    if (key < 2.7) {
        float seam = smoothstep(0.49,0.89,fiber)*sq(ridge);
        col *= 0.48+0.751*fiber;
        col += vec3(0.71,0.19,0.039)*seam*(0.13+glancing)*(0.27+0.91*grain);
        col *= 0.56+0.86*smoothstep(0.18,0.59,fissure);
        col += vec3(0.32,0.089,0.012)*sq(fissure)*sq(fiber)*patina;
        col += vec3(0.297,0.41,0.019)*moss*patina*max(0.0,normal.y+0.16)*pits;
    } else {
        float sheen = pow(sat(dot(bumpy,normalize(sun()-ray+vec3(0.0,0.036,0.0)))),26.0);
        col += vec3(0.37,0.36,0.26)*sheen*sq(pits);
    }
    if (key<2.7 && p.y<2.64 && rainView()>0.0) {
        float gap = max(0.0,p.y-floorAt(p.xz));
        float mat = 1.0-smoothstep(0.13,0.65,gap+0.25*(knots-0.57)+0.19*(fiber-0.57));
        vec3 lichen = vec3(0.047,0.085,0.012)*sq(0.27+grain)*sat(0.073+0.57*patina+0.41*moss);
        float contact = smoothstep(0.0,0.45,gap);
        vec3 base = mix(col,0.21*col+lichen,mat);
        col = mix(col,base*(0.16+0.84*contact),rainView());
    }
    return col;
}

vec3 mossyBank(vec3 p, vec3 ray) {
    vec2 stepX = vec2(0.024,0.0);
    vec2 fGrad = vec2(0.0);
    for (int fi = 0; fi < 4; fi++) {
        vec2 off = (fi == 0) ? -stepX : ((fi == 1) ? stepX : ((fi == 2) ? -stepX.yx : stepX.yx));
        float fv = floorAt(p.xz+off);
        if (fi < 2) { fGrad.x += (fi == 0) ? fv : -fv; } else { fGrad.y += (fi == 2) ? fv : -fv; }
    }
    vec3 n = normalize(vec3(fGrad.x,0.048,fGrad.y));
    float clump = fbm(p.xz*6.2);
    vec2 root = p.xz+p.y*vec2(-0.91,-0.51);
    float tuft = noise2(root*141.0);
    float grain = 0.62*fineGrain(root*77.0+vec2(clump*1.71))+0.38*tuft;
    float soil = noise2(root*33.0);
    float motion = rainView();
    float fineFilter = 0.0;
    if (motion>0.0) {
        float footprint = rigFov()*length(camera()-p)/(min(resolution.x,resolution.y)*max(0.21,abs(dot(ray,n))));
        fineFilter = motion*smoothstep(0.003,0.017,footprint);
        float mossDetail = 0.41+0.19*noise2(root*13.1);
        grain = mix(grain,mossDetail,0.81*fineFilter);
        tuft = mix(tuft,mossDetail,0.91*fineFilter);
        soil = mix(soil,clump,motion*0.71*smoothstep(0.013,0.061,footprint));
    }
    vec3 down = normalize(n+vec3(0.81*(grain-0.5),0.0,0.67*(soil-0.5)));
    float moss = smoothstep(0.37,0.699,clump+0.113*n.y);
    vec3 earth = vec3(0.104,0.047,0.021)*sq(0.36+clump);
    float flock = noise2(p.yz*vec2(179.1,81.3)+vec2(11.31*p.x));
    flock = mix(flock,0.47+0.11*(clump-0.5),0.93*fineFilter);
    vec3 base = weather(p,down,ray,grain,clump,moss,0.59,earth);
    base += vec3(0.071,0.131,0.008)*moss*smoothstep(0.59,0.91,tuft)*sat(0.47+down.y);
    if (motion>0.0) {
        float rim = exp(-19.0*abs(p.y-channelAt(p.xz).y));
        float sheen = sq(1.0-sat(-dot(n,ray)));
        base += vec3(0.103,0.173,0.121)*rim*(0.19+sheen)*(0.17+grain)*motion;
    }
    return base*(0.069+0.81*tuft*soil+0.091*grain+0.38*flock);
}

vec3 origValley(vec3 eye, vec3 ray, float t) {
    vec2 uv = ray.xy/max(0.16,ray.z);
    float opening = exp(-sq(9.0*(uv.x-0.396))-sq(4.8*(uv.y-0.11)));
    float sunD = length(ray-sun());
    vec3 col = vec3(0.34,0.561,0.63)+vec3(2.39,2.41,2.17)*opening;
    col += vec3(2.7,1.81,1.08)*exp(-4.4*sunD);
    for (int k = 0; k < 7; k++) {
        float f = float(k);
        float z = 66.2-8.4*f;
        vec2 p = eye.xy+uv*(z-eye.z);
        float x = p.x*0.31+2.1*f;
        float axis = x+0.029*p.y*sin(f+1.47)+0.025*noise2(p*vec2(1.4,0.53));
        float id = floor(axis);
        float seed = hashCell(ivec2(vec2(id,f)));
        float width = 0.028+0.101*seed;
        float dist = abs(fract(axis)-0.17-0.63*seed);
        float branch = noise2(p*vec2(0.31,0.59)+vec2(f));
        float spray = noise2(p*vec2(1.75,3.12)+vec2(sin(t)*0.17*wind));
        float leaf = noise2(p*vec2(8.4,10.4));
        float bed = 0.8+0.161*abs(p.x-0.34*z)+1.33*spray;
        float edge = smoothstep(bed,bed+0.16,p.y);
        float cover = 1.0-smoothstep(width-0.005,width+0.005,dist);
        float canopy = smoothstep(0.84,0.94,0.62*branch+0.43*spray+0.34*leaf);
        float shade = max(1.0-edge,max(cover,canopy));
        vec3 bark = mix(vec3(0.019,0.047,0.039),vec3(0.17,0.34,0.39),1.0-f*0.157);
        bark *= 0.74+0.66*leaf;
        bark += vec3(0.21,0.31,0.031)*canopy*sq(leaf)*exp(-sunD*2.1);
        bark += vec3(0.69,0.58,0.32)*exp(-9.0*sunD)*spray;
        col = mix(col,bark,shade*(0.39+f*0.097)*(1.0-0.797*opening));
    }
    return col;
}

vec3 valley360(vec3 eye, vec3 ray, float t) {
    vec3 dir = normalize(ray);
    float horiz = length(dir.xz);
    vec2 hz = dir.xz / max(0.0001, horiz);
    float az = atan(hz.y, hz.x);
    float uNorm = az / 6.28318530718 + 0.5;
    vec3 sDir = sun();
    float sunDot = dot(dir, sDir);
    float sunD = length(dir - sDir);
    float sunFwd = smoothstep(-0.10, 0.35, sunDot);

    // Downstream skylight cleft (matches authored opening) and misty upstream gorge gap.
    vec3 cleftDir = normalize(vec3(0.396, 0.11, 1.0));
    vec3 cRight = normalize(cross(vec3(0.0, 1.0, 0.0), cleftDir));
    vec3 cUp = cross(cleftDir, cRight);
    float cleftFwd = smoothstep(0.25, 0.70, dot(dir, cleftDir));
    float opening = exp(-sq(9.0 * dot(dir, cRight)) - sq(4.8 * dot(dir, cUp))) * cleftFwd;

    vec3 upDir = normalize(vec3(-0.18, 0.09, -1.0));
    vec3 uRight = normalize(cross(vec3(0.0, 1.0, 0.0), upDir));
    vec3 uUp = cross(upDir, uRight);
    float upFwd = smoothstep(0.30, 0.75, dot(dir, upDir));
    float upstream = exp(-sq(4.8 * dot(dir, uRight)) - sq(3.6 * dot(dir, uUp))) * upFwd;

    vec3 skyLow = vec3(0.34, 0.561, 0.63);
    vec3 skyHigh = vec3(0.18, 0.39, 0.53);
    vec3 col = mix(skyLow, skyHigh, smoothstep(0.05, 0.85, max(0.0, dir.y)));
    col += vec3(2.39, 2.41, 2.17) * opening;
    col += vec3(0.42, 0.64, 0.72) * upstream;
    col += vec3(2.7, 1.81, 1.08) * exp(-4.4 * sunD) * sunFwd;

    // Seven concentric 360-degree old-growth forest cylinders around the canyon.
    float ringFade = 1.0 - smoothstep(0.62, 0.88, dir.y);
    if (ringFade > 0.0) {
        float safeHoriz = max(0.24, horiz);
        float windDrift = sin(t) * 0.17 * wind;
        for (int k = 0; k < 7; k++) {
            float f = float(k);
            float rad = 58.0 - 6.8 * f;
            float slots = 112.0 - 12.0 * f;
            float py = eye.y + dir.y * (rad / safeHoriz);
            vec2 ringC = hz * (6.0 + 1.3 * f) + vec2(3.7 * f, -2.3 * f);
            float swayN = noise2(ringC * 2.1 + vec2(0.0, py * 0.45));
            float axis = uNorm * slots + 0.024 * py * sin(f + 1.47) + 0.022 * swayN;
            float idRaw = floor(axis);
            float id = idRaw - slots * floor(idRaw / slots);
            float seed = hashCell(ivec2(vec2(id, f)));
            float width = 0.032 + 0.095 * seed;
            float center = 0.22 + 0.56 * seed;
            float dist = abs(fract(axis) - center);
            float cover = 1.0 - smoothstep(0.0, 0.010, dist - width + 0.005);

            float branch = noise2(ringC * 1.4 + vec2(0.0, py * 0.59) + vec2(f));
            float spray = noise2(ringC * 3.6 + vec2(windDrift, py * 1.15 + windDrift));
            float leaf = noise2(ringC * 9.5 + vec2(py * 2.1, -py * 1.7));
            float flank = 0.35 + 0.85 * sq(hz.x);
            float ridgeN = fbm(hz * (2.4 + 0.6 * f) + vec2(2.7 * f, -3.1 * f));
            float bed = 0.65 + (1.6 + 3.4 * ridgeN) * flank * (1.0 - 0.55 * opening - 0.40 * upstream) + 1.15 * spray;
            float edge = smoothstep(0.0, 0.16, py - bed);
            float canopy = smoothstep(0.82, 0.94, 0.62 * branch + 0.43 * spray + 0.34 * leaf);
            float shade = max(1.0 - edge, max(cover, canopy));

            vec3 bark = mix(vec3(0.019, 0.047, 0.039), vec3(0.17, 0.34, 0.39), 1.0 - f * 0.157);
            bark *= 0.74 + 0.66 * leaf;
            bark += vec3(0.21, 0.31, 0.031) * canopy * sq(leaf) * exp(-sunD * 2.1);
            bark += vec3(0.69, 0.58, 0.32) * exp(-9.0 * sunD) * spray * sunFwd;
            float layerW = shade * (0.39 + f * 0.097) * (1.0 - 0.797 * opening) * (1.0 - 0.42 * upstream) * ringFade;
            col = mix(col, bark, layerW);
        }
    }

    // Pinch-free overhead Cartesian redwood canopy cathedral for high and zenith views.
    float crownW = smoothstep(0.24, 0.62, dir.y);
    if (crownW > 0.0) {
        vec2 topUV = dir.xz / (0.18 + max(0.0, dir.y));
        vec2 topWind = vec2(sin(t), cos(t)) * 0.07 * wind;
        float boughA = fbm(topUV * 4.2 + topWind + vec2(1.4, -2.1));
        float boughB = fbm(turn(topUV, 0.72) * 9.8 - topWind * 1.3 + vec2(-3.7, 2.8));
        float frond = noise2(turn(topUV, -0.45) * 24.0 + topWind * 1.8);
        float needle = noise2(topUV * 44.0 + topWind * 2.4);
        float densA = smoothstep(0.36, 0.62, 0.64 * boughA + 0.22 * frond + 0.14 * needle);
        float densB = smoothstep(0.38, 0.66, 0.52 * boughB + 0.28 * frond + 0.20 * needle);
        float skyGap = 1.0 - smoothstep(0.46, 0.76, 0.56 * boughA + 0.44 * boughB);
        vec3 deepCrown = vec3(0.008, 0.026, 0.020) * (0.65 + 0.55 * needle);
        vec3 litFoliage = vec3(0.22, 0.40, 0.065) * (0.45 + 0.75 * frond) * (0.35 + 1.05 * exp(-sunD * 2.2));
        litFoliage += vec3(0.76, 0.64, 0.28) * exp(-5.4 * sunD) * sunFwd * (0.35 + 0.65 * densB);
        vec3 crownCol = mix(deepCrown, litFoliage, smoothstep(0.34, 0.78, densB * 0.65 + frond * 0.35) * (0.55 + 0.45 * exp(-sunD * 1.6)));
        float coverCrown = sat(max(densA * 0.92, densB * 0.80) * (1.0 - 0.62 * skyGap));
        col = mix(col, crownCol, coverCrown * crownW * (1.0 - 0.38 * exp(-4.8 * sunD) * sunFwd));
    }

    // Misty mossy canyon floor beyond terrain bounds for grazing downward rays.
    if (dir.y < 0.02) {
        float down = max(0.0, -dir.y);
        vec2 floorUV = dir.xz / (0.16 + down);
        float mossN = fbm(floorUV * 0.75 + vec2(2.3, -1.7));
        float fernN = noise2(floorUV * 4.2 + vec2(-1.1, 3.4));
        vec3 gorgeFloor = mix(vec3(0.026, 0.062, 0.052), vec3(0.088, 0.175, 0.145), sat(0.35 + 0.55 * mossN + 0.22 * fernN));
        vec3 mistFloor = mix(gorgeFloor, vec3(0.145, 0.275, 0.315), 0.38 + 0.52 * exp(-9.5 * down));
        col = mix(mistFloor, col, smoothstep(-0.04, 0.02, dir.y));
    }
    return col;
}

vec3 valley(vec3 eye, vec3 ray, float t) {
    float viewW = sat(rainView());
    vec3 orig = vec3(0.0);
    if (viewW < 1.0) { orig = origValley(eye, ray, t); }
    if (viewW <= 0.0) { return orig; }
    vec3 full = valley360(eye, ray, t);
    if (viewW >= 1.0) { return full; }
    return mix(orig, full, viewW);
}

// Advect periodic wave trains downstream and refract them around the shoals.

vec3 surfaceLight(vec3 p, vec3 ray, float t, float level) {
    float bottom = floorAt(p.xz);
    float gravel = noise2(p.xz * 11.5);
    float riffle = smoothstep(-0.08, 0.058, bottom);
    vec2 v = p.xz;
    float phase = 2.0 * t;
    float bend = fbm(v * vec2(3.71, 1.36) + vec2(cos(t), sin(t)) * 0.34);
    float wave = sin(21.4 * v.y + 4.9 * v.x + 13.0 * bend + 6.0 * gravel + 3.0 * phase);
    float fine = cos(74.0 * v.y - 13.9 * v.x + 12.0 * gravel + 5.0 * phase);
    float crossFlow = sin(32.4 * v.x + 9.24 * v.y + 11.0 * bend + phase);
    float rough = 0.26 + 0.73 * riffle;
    vec2 dx = vec2(0.021,0.0);
    vec2 cGrad = vec2(0.0);
    for (int ci = 0; ci < 4; ci++) {
        vec2 off = (ci == 0) ? -dx : ((ci == 1) ? dx : ((ci == 2) ? -dx.yx : dx.yx));
        float cv = channelAt(v+off).y;
        if (ci < 2) { cGrad.x += (ci == 0) ? cv : -cv; } else { cGrad.y += (ci == 2) ? cv : -cv; }
    }
    vec3 up = normalize(vec3(cGrad.x+0.00068*crossFlow*rough,0.042,
                              cGrad.y+0.00088*fine*rough));

    vec3 bounce = reflect(ray, up);
    bounce.y = max(0.003, bounce.y);
    bounce = normalize(bounce);
    float toward = abs(bounce.x - 0.36 + 0.32*(bend-0.5));
    float glitter = exp(-7.5 * toward) * sq(0.54 + 0.36 * wave + 0.39*(gravel-0.43));
    float glints = noise2(v * vec2(81.0, 143.0) + vec2(wave + sin(t), fine));
    float glare = sq(sq(sat(0.10 + 0.38 * wave + 0.42 * fine + 0.62 * (glints - 0.4))));
    vec3 water = vec3(2.77, 1.81, 0.77) * glare * (0.019 + 0.71 * glitter);
    float foam = exp(-28.0 * abs(level - bottom)) * smoothstep(0.44, 0.80, gravel + 0.18 * fine);
    return water + vec3(0.31, 0.39, 0.47) * foam;
}

// A whorl of twigs grows from the local trunk axis. Tilt each tier
// independently so its tips overlap the next in steep upward views.
vec3 upperBoughs(vec3 eye, vec3 ray, vec3 color, float depth, float t) {
    if (ray.y<=0.0 || eye.y+ray.y*depth<10.0 || eye.y>28.0) { return color; }
    float nearest = depth;
    vec3 tint = color;
    float opacity = 0.0;
    float lo = max(0.0,(10.0-eye.y)/ray.y);
    vec2 breeze = vec2(sin(t),cos(t))*wind;
    for (int g = 0; g<10; g++) {
        vec3 trunk = texelFetch(poseTex,ivec2(0,12*g),0).xyz;
        vec4 axis = texelFetch(poseTex,ivec2(2,12*g),0);
        float girth = texelFetch(poseTex,ivec2(1,12*g),0).w;
        for (int stand = 0; stand<3; stand++) {
            if (stand==2 && g>=5) { break; }
            vec3 root = trunk;
            vec2 lean = axis.xz/axis.y;
            if (stand==1) {
                root = vec3(-2.013-root.x,root.y,-2.079-root.z);
                if (g==5) { root.x -= 1.95; }
                lean = -lean;
            }
            if (stand==2) { root += treeOffset(g); }
            float hi = min(nearest,(28.0-eye.y)/ray.y);
            if (lo>=hi) { continue; }
            vec2 rel = eye.xz-root.xz-lean*(eye.y-root.y);
            vec2 slope = ray.xz-lean*ray.y;
            float along = clamp(-dot(rel,slope)/max(0.0000001,dot(slope,slope)),lo,hi);
            vec2 radial = rel+slope*along;
            float span = 1.421+1.42*girth;
            if (dot(radial,radial)>sq(1.24*span)) { continue; }
            float seed = hashCell(ivec2(ivec2(g,stand+37)));
            float base = 12.47+1.93*seed;
            float top = root.y+axis.w*axis.y-0.039;
            for (int k = 0; k<9; k++) {
                float f = float(k);
                float u = f*0.125;
                float bud = fract(seed*7.73+0.618034*f);
                float phase = seed*6.2831853+2.39996*f;
                float height = mix(base,top,u*(1.341-0.341*u))+(bud-0.5)*0.63*(1.0-u);
                float radius = span*(1.01-0.731*u*u)*(0.839+0.197*bud);
                vec2 axisXZ = vec2(cos(phase),sin(phase));
                vec2 tilt = axisXZ*0.437+0.071*breeze;
                float dy = ray.y-dot(tilt,slope);
                if (abs(dy)<0.00001) { continue; }
                float d = (height-eye.y+dot(tilt,rel))/dy;
                if (d<=lo || d>=hi) { continue; }
                vec2 q = (rel+slope*d)/radius;
                float r = length(q);
                if (r>1.17) { continue; }
                q += 0.043*r*breeze;
                float tufts = noise2(q*4.31+axisXZ*17.1);
                float needle = noise2(q*27.0+vec2(3.1*f,11.3*seed));
                float angle = atan(q.y,q.x+0.000001);
                float twig = 0.5+0.5*cos((5.0+floor(4.0*bud))*angle+phase*3.7+3.1*tufts+r);
                float edge = 0.157+0.427*twig+0.44*tufts+0.263*needle-r;
                float cover = smoothstep(0.0,0.151,edge)*smoothstep(0.19,0.41,tufts+0.57*needle+0.29*twig);
                cover = max(cover,1.0-smoothstep(0.13,0.31,r));
                if (cover<0.157) { continue; }
                float light = sat(0.51+0.29*dot(q,vec2(0.613,1.0))+0.38*u-0.34*twig);
                float sparkle = smoothstep(0.713,0.953,needle)*light;
                vec3 leaves = mix(vec3(0.007,0.029,0.026),vec3(0.113,0.247,0.061),light*tufts);
                leaves *= 0.56+0.71*needle;
                leaves += vec3(1.61,1.37,0.541)*sparkle*(0.21+0.79*r);
                float mist = 1.0-exp(-d*(0.0097+0.0131*veil));
                tint = mix(leaves,vec3(0.121,0.241,0.277),mist);
                opacity = 0.53+0.47*cover;
                nearest = d;
                hi = d;
            }
        }
    }
    return mix(color,tint,opacity);
}

vec4 draw(vec2 uv) {
    float t = 6.28318530718*fract(time);
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec3 hit = trace(eye,ray,mix(54.0,64.0,rainView()),candidates(ray));
    float landT = hit.x;
    float waterT = hit.x;
    for (int ti = 0; ti < 2; ti++) {
        float limit = (ti == 0) ? hit.x : min(hit.x,landT);
        float tv = terrain(eye,ray,limit,ti);
        if (ti == 0) { landT = tv; } else { waterT = tv; }
    }
    float depth = min(waterT,min(hit.x,landT));
    vec3 p = eye+ray*depth;
    if (waterT < min(landT,hit.x)) {
        return vec4(surfaceLight(p,ray,t,p.y),-depth);
    }
    bool hitSolid = (landT < hit.x || hit.y >= 0.0);
    bool needValley = (!hitSolid) || (rainView()>0.0 && depth>23.0);
    vec3 valCol = vec3(0.0);
    if (needValley) { valCol = valley(eye,ray,t); }
    vec3 color = valCol;
    if (landT < hit.x) {
        color = mossyBank(p,ray);
    } else if (hit.y >= 0.0) {
        color = redwood(p,ray,hit);
    }
    if (rainView()>0.0 && depth>23.0 && hitSolid) {
        color = mix(color,valCol,rainView()*smoothstep(23.0,63.0,depth));
    }
    if (ray.y>0.0 && rainView()>0.0) {
        color = mix(color,upperBoughs(eye,ray,color,depth,t),rainView());
    }
    return vec4(color,depth);
}

void main() { fragColor = draw(v_texCoord); }
