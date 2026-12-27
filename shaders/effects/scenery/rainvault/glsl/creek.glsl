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
uniform sampler2D worldTex;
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
    vec2 film = (uv-vec2(0.5))*vec2(textureSize(worldTex,0))/min(float(textureSize(worldTex,0).y),float(textureSize(worldTex,0).x)*1.24);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y,0.89),-(0.099+0.033*(altitude-0.5)));
    vec2 xz = turn(vec2(film.x,yz.y),0.12*(travel-0.5)-0.036);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 sun() { return normalize(vec3(0.613,0.554,1.0)); }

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

vec3 origBackscatter(vec3 p, vec3 ray, vec3 hit) {
    // The rough stream reflects the broad bands of the trunk and the
    // backlit moss. Resolve the water surface ripples at full resolution.
    vec4 root = texelFetch(poseTex,ivec2(0,int(hit.y)),0);
    float vertical = noise2(vec2(5.4*p.x+2.7*p.z,0.68*p.y));
    float moss = sat(1.0-0.61*p.y)*smoothstep(0.31,0.71,vertical);
    vec3 base = mix(vec3(0.077,0.033,0.011),vec3(0.17,0.26,0.013),moss);
    if (root.w > 2.7) { base = vec3(0.042,0.047,0.033); }
    float dapple = shaft(p);
    float azimuth = max(0.0,dot(ray,sun()));
    return base*(0.16+dapple*sq(0.42+vertical))+vec3(0.45,0.32,0.14)*dapple*pow(azimuth,13.0);
}

vec3 backscatter360(vec3 p, vec3 ray, vec3 hit) {
    vec3 dir = normalize(ray);
    vec4 root = texelFetch(poseTex, ivec2(0, int(hit.y)), 0);
    float vertical = noise2(vec2(5.4 * p.x + 2.7 * p.z, 0.68 * p.y));
    float moss = sat(1.0 - 0.61 * p.y) * smoothstep(0.31, 0.71, vertical);
    vec3 base = mix(vec3(0.077, 0.033, 0.011), vec3(0.17, 0.26, 0.013), moss);
    if (root.w > 2.7) { base = vec3(0.042, 0.047, 0.033); }
    float dapple = shaft(p);
    float sunDot = max(0.0, dot(dir, sun()));
    float skyAmbient = 0.20 + 0.14 * max(0.0, dir.y);
    vec3 col = base * (skyAmbient + dapple * sq(0.42 + vertical));
    col += vec3(0.042, 0.092, 0.102) * (0.35 + 0.65 * moss) * (0.40 + 0.60 * max(0.0, dir.y));
    col += vec3(0.45, 0.32, 0.14) * dapple * pow(sunDot, 13.0);
    return col;
}

vec3 backscatter(vec3 p, vec3 ray, vec3 hit) {
    float viewW = sat(rainView());
    vec3 orig = vec3(0.0);
    if (viewW < 1.0) { orig = origBackscatter(p, ray, hit); }
    if (viewW <= 0.0) { return orig; }
    vec3 full = backscatter360(p, ray, hit);
    if (viewW >= 1.0) { return full; }
    return mix(orig, full, viewW);
}

// 360-degree forest canopy and skylight reflection backdrop for open sky rays in creek().
vec3 creekSkyRefl(vec3 p, vec3 bounce, float t) {
    vec3 dir = normalize(bounce);
    vec2 hz = dir.xz / max(0.0001, length(dir.xz));
    vec3 sDir = sun();
    float sunDot = dot(dir, sDir);
    float sunD = length(dir - sDir);
    float sunFwd = smoothstep(-0.10, 0.35, sunDot);

    vec3 cleftDir = normalize(vec3(0.396, 0.11, 1.0));
    vec3 cRight = normalize(cross(vec3(0.0, 1.0, 0.0), cleftDir));
    vec3 cUp = cross(cleftDir, cRight);
    float opening = exp(-sq(6.5 * dot(dir, cRight)) - sq(3.8 * dot(dir, cUp))) * smoothstep(0.25, 0.70, dot(dir, cleftDir));

    vec3 upDir = normalize(vec3(-0.18, 0.09, -1.0));
    vec3 uRight = normalize(cross(vec3(0.0, 1.0, 0.0), upDir));
    vec3 uUp = cross(upDir, uRight);
    float upstream = exp(-sq(4.2 * dot(dir, uRight)) - sq(3.2 * dot(dir, uUp))) * smoothstep(0.30, 0.75, dot(dir, upDir));

    vec2 topUV = dir.xz / (0.22 + max(0.0, dir.y));
    vec2 topWind = vec2(sin(t), cos(t)) * 0.09 * wind;
    float crown = fbm(topUV * 2.1 + topWind + vec2(1.4, -2.1) + p.xz * 0.03);
    float leaf = noise2(topUV * 9.5 + topWind * 1.8);
    float canopy = smoothstep(0.34, 0.72, 0.68 * crown + 0.32 * leaf);
    float flank = smoothstep(0.0, 0.36, 0.24 + 0.32 * sq(hz.x) - dir.y);

    vec3 skyCol = mix(vec3(0.11, 0.22, 0.26), vec3(0.24, 0.42, 0.49), smoothstep(0.02, 0.65, max(0.0, dir.y)));
    skyCol += vec3(1.18, 1.12, 0.88) * opening + vec3(0.24, 0.38, 0.42) * upstream;
    skyCol += vec3(1.45, 1.02, 0.58) * exp(-4.8 * sunD) * sunFwd;
    vec3 foliage = mix(vec3(0.028, 0.068, 0.056), vec3(0.17, 0.28, 0.075), smoothstep(0.25, 0.78, leaf) * (0.45 + 0.55 * exp(-sunD * 2.2)));
    float shade = max(flank * 0.82, canopy * (1.0 - 0.65 * opening) * smoothstep(0.06, 0.42, dir.y));
    return mix(skyCol, foliage, shade * (1.0 - 0.55 * exp(-5.0 * sunD) * sunFwd));
}

// Advect periodic wave trains downstream and refract them around the shoals.

vec3 creek(vec3 p, vec3 ray, float t) {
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
    float wall = terrain(p,bounce,18.0,0);
    vec3 hit = trace(p, bounce, min(32.0,wall), vec2(262143.0, 131071.0));
    vec3 refl = vec3(0.061,0.123,0.099);
    float toward = abs(bounce.x - 0.36 + 0.32*(bend-0.5));
    float glitter = exp(-7.5 * toward) * sq(0.54 + 0.36 * wave + 0.39*(gravel-0.43));
    if (hit.y > -0.5) {
        vec3 rp = p + bounce * hit.x;
        vec3 bs = backscatter(rp,bounce,hit);
        if (hit.x<8.0) {
            vec3 nearCol = redwood(rp,bounce,hit);
            refl = mix(nearCol,bs,smoothstep(4.1,8.0,hit.x));
        } else {
            refl = bs;
        }
        refl = mix(refl,vec3(0.09,0.17,0.191),1.0-exp(-0.048*hit.x));
    } else if (wall<18.0) {
        refl = mossyBank(p+bounce*wall,bounce);
    } else {
        if (rainView()>0.0) {
            refl = mix(refl,creekSkyRefl(p,bounce,t),rainView());
            glitter *= mix(1.0,smoothstep(-0.03,0.93,dot(sun(),bounce)),rainView());
        }
        refl += vec3(1.17, 1.05, 0.79) * glitter;
    }

    float fresnel = 0.077 + 0.714 * pow(max(0.0, 1.0 + ray.y), 3.0);
    float mu = sat(-dot(ray,up));
    vec3 refracted = 0.749*ray+(0.749*mu-sqrt(0.439+0.561*mu*mu))*up;
    float depth = min(0.68,terrain(p,refracted,0.68,0));
    vec3 st = trace(p,refracted,depth,vec2(262143.0,131071.0));
    vec3 q = p+refracted*st.x;
    vec2 uv = q.xz;
    vec2 sl = vec2(0.027,0.0);
    vec2 slGrad = vec2(0.0);
    for (int si = 0; si < 4; si++) {
        vec2 off = (si == 0) ? -sl : ((si == 1) ? sl : ((si == 2) ? -sl.yx : sl.yx));
        float sv = floorAt(uv+off);
        if (si < 2) { slGrad.x += (si == 0) ? sv : -sv; } else { slGrad.y += (si == 2) ? sv : -sv; }
    }
    float slopeX = slGrad.x;
    float slopeZ = slGrad.y;
    vec3 stoneN = normalize(vec3(slopeX,0.054,slopeZ));
    float pebbles = 0.18+0.37*noise2(uv*15.0+vec2(0.58*gravel))+0.47*sat(dot(stoneN,sun()));
    float stoneVar = noise2(uv * 32.0);
    // Warm sunlit emerald-amber translucent stream bed showing smooth wet river cobbles
    vec3 bed = mix(vec3(0.012, 0.056, 0.048), vec3(0.36, 0.237, 0.091), sq(pebbles) * (0.55 + 0.45 * stoneVar));
    if (st.y>=0.0) {
        bed = redwood(q,refracted,st)*vec3(0.69,0.84,0.67);
    }
    // Estimate the solar ray footprint on the bed from the local wave
    // curvature. Crests focus light, while troughs spread it out.
    vec2 ds = vec2(0.051,0.0);
    vec2 at = uv+st.x*sun().xz;
    float h0 = 0.0;
    float xx = 0.0;
    float zz = 0.0;
    float xz = 0.0;
    for (int ki = 0; ki < 9; ki++) {
        int gx = (ki % 3) - 1;
        int gy = (ki / 3) - 1;
        float hv = channelAt(at + vec2(float(gx)*ds.x, float(gy)*ds.x)).y;
        if (gx == 0 && gy == 0) { h0 = hv; }
        else if (gy == 0) { xx += hv; }
        else if (gx == 0) { zz += hv; }
        else { xz += float(gx * gy) * hv; }
    }
    xx -= 2.0*h0;
    zz -= 2.0*h0;
    float path = 371.0*st.x;
    float area = (1.0+xx*path)*(1.0+zz*path)-sq(0.25*xz*path);
    float caustic = min(1.7,0.37/(0.19+abs(area)))*(0.31+shaft(q));
    bed += vec3(0.21, 0.153, 0.051) * caustic * (0.45 + 0.55 * gravel);
    bed = mix(bed,vec3(0.003,0.071,0.067),1.0-exp(-2.71*st.x));
    return mix(bed,refl,fresnel);
}

// Use a real receiver from the primary pass, including its lens ray.
// Film coordinates use the full camera aspect even at odd resolutions.
vec4 draw(vec2 uv) {
    ivec2 size = ivec2(textureSize(worldTex,0));
    // Resolve half-texel depth ties toward the higher address.
    ivec2 raster = max((size*ivec2(53))/ivec2(100),ivec2(1));
    ivec2 sampleCell = ivec2(uv*vec2(raster));
    ivec2 parentCell = ((sampleCell*ivec2(2)+ivec2(1))*size)/(raster*ivec2(2));
    ivec2 px = parentCell;
    float d = -texelFetch(worldTex,px,0).w;
    if (d<=0.0) { return vec4(0.0); }
    vec2 lens = (vec2(px)+vec2(0.5))/vec2(size);
    vec3 ray = viewRay(lens);
    vec3 p = camera()+d*ray;
    return vec4(creek(p,ray,6.28318530718*fract(time)),d);
}

void main() { fragColor = draw(v_texCoord); }
