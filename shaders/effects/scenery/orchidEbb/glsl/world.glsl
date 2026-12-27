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
uniform float aperture;
uniform float sway;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D solarTex;
uniform sampler2D binsTex;
uniform sampler2D peakTex;
uniform sampler2D crestTex;
uniform sampler2D cloudTex;
uniform sampler2D vaporTex;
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

float wrapMod(float x, float m) { return x-m*floor(x/m); }
float bell(float x) { return exp(-x*x); }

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

// Break the rounded cobbles along three joint planes.
vec3 facets(vec3 q) {
    return vec3(q.x+0.77*q.y+0.131*q.z,q.y-0.739*q.z-0.413*q.x,q.z-0.557*q.x+0.73*q.y);
}
vec3 widths(float key) {
    float shift = 0.151*fract(key);
    return vec3(0.837+shift,0.923-0.619*shift,1.016-shift);
}
// The lip can curl back over the mouth. Test both crossings of the flared sheet.
float ruffledOrchidPetalCutout(vec2 st, float seed) {
    float u = sat((st.y+1.0)*0.5);
    float flare = 0.067+0.431*sq(u)+0.339*u;
    float ruffle = (0.043*sin(u*8.0+seed*11.3)+0.031*cos(u*15.0-seed*7.1))*smoothstep(0.28,0.92,u);
    float tip = 0.069*sin(st.x*13.0+seed*6.2831853)+0.033*sin(st.x*21.3+seed*3.71);
    float border = 0.897+tip-0.119*sq(st.x)-st.y;
    return min(flare+ruffle-abs(st.x),min(border,st.y+1.0));
}

float flutedSheet(vec3 o, vec3 d, float seed, vec2 span) {
    vec3 p = o+span.x*d;
    float a = 0.413*sq(d.y)+0.201*sq(d.x);
    float b = 0.413*(p.y+1.0)*d.y+0.201*p.x*d.x-0.5*d.z;
    float c = 0.413*sq(p.y+1.0)+0.201*sq(p.x)-0.841-p.z;
    float disc = b*b-a*c;
    if (disc<=0.0) { return 1000.0; }
    float safe = -b-(step(0.0,b)*2.0-1.0)*sqrt(disc);
    float nearest = 1000.0;
    for (int passId = 0; passId<2; passId++) {
        float dist = c/safe;
        if (passId==1) {
            if (abs(a)<0.0000001) { continue; }
            dist = safe/a;
        }
        float hit = span.x+dist;
        if (hit<span.x-0.00001 || hit>=min(nearest,span.y+0.00001)) { continue; }
        vec2 uv = p.xy+d.xy*dist;
        if (ruffledOrchidPetalCutout(uv,seed)>0.0) { nearest = hit; }
    }
    return nearest;
}
// Recover the local parabola from the endpoints and midpoint. Each chord
// is clipped to a narrow axial slab before solving its circular cross section.
float fiber(vec3 o, vec3 d, vec4 arc, vec2 span, float key) {
    float nearest = 1000.0;
    for (int k = 0; k<4; k++) {
        float y = -1.0+0.5*float(k);
        vec2 offset = arc.xy*(1.0-y*y);
        vec2 slope = -arc.xy*(2.0*y+0.5)/arc.z;
        vec2 p = o.xz-offset-(o.y-y*arc.z)*slope;
        vec2 v = d.xz-d.y*slope;
        // Solve a conic frustum over each chord, with identical radii at the joins.
        float flare = 0.0;
        if (key>2.5 && key<3.0) { flare = 0.359*arc.w; }
        float slopeR = flare*(0.625+0.5*y)/arc.z;
        float startR = arc.w+flare*sq(0.5*y+0.5);
        float R = startR+(o.y-y*arc.z)*slopeR;
        float dr = d.y*slopeR;
        float aa = dot(v,v)-dr*dr;
        float inv = (step(0.0,d.y)*2.0-1.0)/max(0.0000001,abs(d.y));
        float head = (y*arc.z-o.y-0.003*arc.w)*inv;
        float tail = ((y+0.5)*arc.z-o.y+0.003*arc.w)*inv;
        float lo = max(span.x,min(head,tail));
        float hi = min(span.y,max(head,tail));
        if (lo>=hi) { continue; }
        vec2 base = p+v*lo;
        float rad = R+dr*lo;
        float c = dot(base,base)-rad*rad;
        if (c<=0.0) { nearest = min(nearest,lo); continue; }
        float b = dot(base,v)-rad*dr;
        float disc = b*b-aa*c;
        if (disc<=0.0) { continue; }
        float denom = sqrt(disc)-b;
        if (denom>0.0 && c<(hi-lo)*denom) { nearest = min(nearest,lo+c/denom); }
    }
    return nearest;
}

// A wrack frond drapes back down toward the pool on either side of its arch.
float wrack(vec3 p, vec3 d, vec2 span, float seed) {
    vec3 q = p+d*span.x;
    float b = q.y*d.y+0.5*d.z;
    float c = q.y*q.y+q.z-0.841;
    float a = d.y*d.y;
    float disc = b*b-a*c;
    if (disc<=0.0) { return 1000.0; }
    float safe = -b-(step(0.0,b)*2.0-1.0)*sqrt(disc);
    float nearest = 1000.0;
    for (int k = 0; k<2; k++) {
        float dt = c/safe;
        if (k==1) {
            if (a<0.0000001) { continue; }
            dt = safe/a;
        }
        float t = dt+span.x;
        if (t<span.x || t>=min(nearest,span.y)) { continue; }
        vec2 st = q.xy+dt*d.xy;
        float mid = 0.271*sin(st.y*5.33+seed*12.0);
        float width = (0.601+0.123*sin(st.y*17.3+seed*0.737))*sqrt(max(0.0,1.0-st.y*st.y));
        if (abs(st.x-mid)<width) { nearest = t; }
    }
    return nearest;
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

float orchidView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotEye() {
    float t = 6.28318530718*fract(time);
    return vec3(0.481*(travel-0.5)-0.067,0.496+0.311*(altitude-0.5)+0.041*cos(t),0.691*(approach-0.5)-0.231);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    if (eye.y<0.271) { eye.y = 0.18+0.008281/(0.362-eye.y); }
    return eye;
}
vec3 viewRay(vec2 uv) {
    float portrait = 1.0-smoothstep(0.67,1.471,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.53);
    if (rigChanged()) { film *= rigFov(); }
    float t = 6.28318530718*fract(time);
    film = turn(film,0.014*sway*sin(t));
    vec2 yz = turn(vec2(film.y,0.941-0.251*portrait),-0.093-0.031*cos(t*2.0)-0.131*portrait);
    vec2 xz = turn(vec2(film.x,yz.y),-0.051+0.047*(travel-0.5)-0.061*portrait);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec4 trace(vec3 eye, vec3 ray, int row, float start, float limit, ivec2 sunCell) {
    vec4 best = vec4(limit,-1.0,limit,-1.0);
    vec3 dir = ray;
    vec2 slope = dir.xy/max(vec2(0.000001),abs(dir.xy)+vec2(abs(dir.z)));
    ivec2 cell = clamp(ivec2((slope+vec2(1.0))*vec2(48.0,32.0)),ivec2(0),ivec2(95,63));
    if (row == 128) { cell = sunCell; }
    bool moved = orchidView()>0.0;
    for (int g = 0; g<20; g++) {
        if (g==8 && (!moved || row==128)) { break; }
        vec4 bits = texelFetch(binsTex,cell+ivec2(96*g,row),0);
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
                vec2 test = clipSlabs(rel,ray,box,vec2(start,best.z));
                if (test.y<=test.x) { continue; }
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 o = vec3(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
                vec3 d = vec3(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
                vec3 extent = vec3(u.w,v.w,w.w);
                vec2 slab = clipSlabs(o,d,extent,vec2(start,best.z));
                if (slab.x>=slab.y) { continue; }
                vec3 p = o/extent;
                vec3 delta = d/extent;
                float t = slab.x;
                if (center.w<1.0) {
                    t = flutedSheet(p,delta,center.w,slab);
                } else if (center.w>=2.0 && center.w<4.0) {
                    vec4 arc = texelFetch(poseTex,ivec2(4,i),0);
                    t = fiber(o,d,arc,slab,center.w);
                    if (moved && row==0 && t<=start) {
                        float endT = clipSlabs(o,d,extent,vec2(start,1000.0)).y;
                        float back = fiber(o+d*endT,-d,arc,vec2(0.0,endT-start),center.w);
                        t = endT-back;
                    }
                } else if ((center.w>=5.0 && center.w<6.0) || center.w>=7.0) {
                    t = wrack(p,delta,slab,center.w);
                } else {
                    if (center.w>=6.0 && center.w<7.0) {
                        slab = clipSlabs(facets(p),facets(delta),widths(center.w),slab);
                        if (slab.x>=slab.y) { continue; }
                        t = slab.x;
                    }
                    float aa = max(dot(delta,delta),0.0000001);
                    float mid = -dot(p,delta)/aa;
                    vec3 radial = p+mid*delta;
                    float gap = 1.0-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    float dt = sqrt(gap/aa);
                    t = max(t,mid-dt);
                    if (t>=min(mid+dt,slab.y)) { continue; }
                    if (moved && row==0 && t<=start) { t = min(mid+dt,slab.y); }
                }
                if (t<=start || t>=best.z) { continue; }
                if (t<best.x) {
                    best = vec4(t,float(i),best.x,best.y);
                    if (center.w>=1.0 || row==128 || (row==64 && !moved)) { best.z = best.x; best.w = -1.0; }
                } else {
                    best.z = t;
                    best.w = float(i);
                }
            }
        }
    }
    return best;
}

// Search back from the other end of the petal box for a folded-under lip.
vec2 orchidFar(vec3 eye, vec3 ray, vec4 hit) {
    if (hit.y<0.0) { return hit.zw; }
    int i = int(hit.y);
    vec4 center = texelFetch(boundsTex,ivec2(0,i),0);
    if (center.w>=1.0) { return hit.zw; }
    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
    vec3 rel = eye-center.xyz;
    vec3 o = vec3(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
    vec3 d = vec3(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
    vec3 extent = vec3(u.w,v.w,w.w);
    vec2 slab = clipSlabs(o,d,extent,vec2(hit.x,hit.z));
    if (slab.y<=slab.x) { return hit.zw; }
    float back = flutedSheet((o+d*slab.y)/extent,-d/extent,center.w,vec2(0.0,slab.y-slab.x));
    float fold = slab.y-back;
    if (fold>hit.x+0.00003+0.000002*hit.x && fold<hit.z) { return vec2(fold,hit.y); }
    return hit.zw;
}

vec3 sun() { return normalize(vec3(0.611,0.231,1.0)); }

float transmission(vec3 p) {
    vec2 xy = (p.xy-p.z*sun().xy/sun().z)/0.077+vec2(255.5,127.5);
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    ivec2 base = ivec2(floor(xy));
    vec2 f = fract(xy);
    vec4 z = vec4(texelFetch(solarTex,base,0).x,texelFetch(solarTex,base+ivec2(1,0),0).x,
                  texelFetch(solarTex,base+ivec2(0,1),0).x,texelFetch(solarTex,base+ivec2(1,1),0).x);
    vec4 amount = smoothstep(vec4(-0.15),vec4(0.36),vec4(p.z)-z+vec4(0.29));
    float light = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    float border = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}
// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.
float cutPatch(vec4 h, vec2 uv, vec2 vel, float height, float dy, float span) {
    if (height+dy*span>max(max(h.x,h.y),max(h.z,h.w))) { return 100.0; }
    vec2 sl = h.yz-vec2(h.x);
    float twist = h.x-h.y-h.z+h.w;
    float c = height-h.x-dot(uv,sl)-twist*uv.x*uv.y;
    if (c<=0.0) { return 0.0; }
    float m = dy-dot(vel,sl)-twist*dot(uv,vel.yx);
    float q = -twist*vel.x*vel.y;
    float disc = m*m-4.0*q*c;
    if (disc>=0.0) {
        float denom = sqrt(disc)-m;
        if (denom>0.0000001) {
            float root = 2.0*c/denom;
            if (root<=span) { return root; }
        }
    }
    return 100.0;
}

vec2 shoreHit(vec3 eye, vec3 ray, float limit, float scroll) {
    vec2 origin = (eye.xz+vec2(18.0,scroll))*12.0;
    vec2 velocity = ray.xz*12.0;
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    if (ray.y>=-0.000001) { return vec2(200.0,0.0); }
    float span = limit;
    float a = (eye.y-0.117)/max(0.000001,-ray.y);
    float checkTo = 0.0;
    for (int k = 0; k<352; k++) {
        if (a>=span) { break; }
        float h = eye.y+ray.y*a;
        vec2 g = origin+velocity*(a+0.00002);
        // Mirror whole cells and their parent tiles together across the shelf edges.
        if (!rigChanged() && (g.x<0.0 || g.x>=512.0 || k>=184)) { break; }
        if (a>=checkTo-0.000001) {
            vec2 tile = floor(g*0.125);
            vec2 boundary = ((tile+dir)*8.0-origin)*inv;
            if (velocity.x==0.0) { boundary.x = span; }
            if (velocity.y==0.0) { boundary.y = span; }
            checkTo = min(span,min(boundary.x,boundary.y));
            int ridge = (int(tile.x)%128+128)%128;
            float ceiling = texelFetch(peakTex,ivec2(min(ridge,127-ridge),(int(tile.y)%72+72)%72),0).x;
            if (eye.y+ray.y*checkTo>ceiling) {
                a = max(a+0.000015,checkTo);
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-origin)*inv;
        if (velocity.x==0.0) { next.x = span; }
        if (velocity.y==0.0) { next.y = span; }
        float b = min(span,min(next.x,next.y));
        int indexX = (int(cell.x)%1024+1024)%1024;
        ivec2 i = ivec2(min(indexX,1023-indexX),(int(cell.y)%576+576)%576);
        vec2 uv = origin+velocity*a-cell;
        vec2 walked = velocity;
        if (indexX>=512) {
            uv.x = 1.0-uv.x;
            walked.x = -walked.x;
        }
        float beach = cutPatch(texelFetch(crestTex,i+ivec2(0,576),0),uv,walked,h,ray.y,b-a);
        float sea = cutPatch(texelFetch(crestTex,i,0),uv,walked,h,ray.y,b-a);
        if (min(beach,sea)<99.0) { return vec2(a+min(sea,beach),step(sea,beach)); }
        a = max(a+0.000015,b);
    }
    // Only unresolved grazing rays can exhaust the walk. Continue at the
    // mean tidal elevation, behind the last tile known to be unobstructed.
    if (rigChanged() && a<span) {
        float tide = 0.019+0.016*cos(6.28318530718*fract(time));
        float farT = max(a,(eye.y-tide)/max(-ray.y,0.000001));
        if (farT<span) { return vec2(farT,1.0); }
    }
    return vec2(200.0,0.0);
}

float heightAt(vec2 p, float zScroll, int band) {
    vec2 q = (p+vec2(18.0,zScroll))*12.0;
    if (rigChanged() && (q.x<0.0 || q.x>=512.0)) {
        q.x = 512.0-abs(wrapMod(q.x,1024.0)-512.0);
    }
    q.x = clamp(q.x,0.0,511.999);
    q.y = clamp(wrapMod(q.y,576.0),0.0,575.99994);
    vec4 h = texelFetch(crestTex,ivec2(q)+ivec2(0,band),0);
    vec2 f = fract(q);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
float surfHeight(vec2 xz, float scroll) { return heightAt(xz,scroll,0); }
float beachHeight(vec2 xz, float scroll) { return heightAt(xz,scroll,576); }

vec3 openSky(vec2 slope) {
    vec2 grid = vec2(816.0, 336.0);
    vec2 q = (slope + vec2(1.205, 0.017)) / vec2(2.41, 0.963) * grid - vec2(0.5);
    vec2 pt = clamp(q, vec2(0.0), grid - vec2(1.001));
    ivec2 i = ivec2(pt);
    vec2 f = fract(pt);
    vec3 a = mix(texelFetch(cloudTex, i, 0), texelFetch(cloudTex, i + ivec2(1, 0), 0), f.x).rgb;
    vec3 b = mix(texelFetch(cloudTex, i + ivec2(0, 1), 0), texelFetch(cloudTex, i + ivec2(1, 1), 0), f.x).rgb;
    return mix(a, b, f.y);
}

vec3 origHorizon(vec3 eye, vec3 ray) {
    vec2 slope = ray.xy / max(0.071, ray.z);
    vec3 color = openSky(slope);
    if (slope.y > 0.319) { return color; }
    for (int i = 0; i < 3; i++) {
        float j = float(i);
        float z = 116.1 - 36.0 * j;
        float x = eye.x + slope.x * (z - eye.z);
        float y = (eye.y + slope.y * (z - eye.z)) / z;
        float u = x * (0.019 + 0.031 * j) + 0.193 + 1.79 * j;
        float id = hashCell(ivec2(vec2(floor(u), 312.0 + j)));
        float frac = fract(u) - 0.413 - 0.239 * id;
        float bare = fbm(vec2(x * 0.337, 71.3 + j * 4.21));
        float swell = 0.41 + 0.59 * smoothstep(0.187, 0.719, id);
        float summit = swell * (0.013 + 0.089 * id) * (1.11 - 0.237 * j) * bell(frac * (4.21 + 0.43 * id));
        float top = summit + 0.057 * (bare - 0.577) + 0.027 * (1.0 - j);
        if (j < 0.5) { top += 0.043 * bell((slope.x - 0.334) * 5.61); }
        float tree = fract(x * 2.191);
        float height = 0.0027 + 0.0061 * hashCell(ivec2(vec2(floor(2.191 * x), j)));
        float pine = height * (1.0 - abs(2.0 * tree - 1.0));
        pine *= 0.317 + 1.339 * noise2(vec2(0.739 * x, 13.0));
        top += 0.031 * (fbm(vec2(x * 0.119 + 11.43 * j, y * 6.919)) - 0.591);
        float under = top + pine - y;
        if (under < -0.001) { continue; }
        vec3 rock = mix(vec3(0.121, 0.077, 0.141), vec3(0.037, 0.024, 0.054), 0.5 * j);
        float face = noise2(vec2(1.491 * x + 19.71 * y, y * 41.93));
        rock *= 0.519 + 0.327 * face + 0.767 * sat(frac * 3.13);
        float spray = 0.21 * fbm(vec2(x * 0.141 + 0.71 * sin(6.28318530718 * fract(time)), y * 121.3));
        float mist = sat(0.131 + 0.221 * (2.0 - j) + exp(-31.0 * max(0.0, y)) * (0.367 + 0.433 * veil + 1.419 * spray));
        rock = mix(rock, vec3(0.497, 0.311, 0.437), mist);
        color = mix(color, rock, smoothstep(-0.001, 0.002, under));
    }
    float surf = exp(-sq(slope.y * 37.0));
    return mix(color, vec3(0.627, 0.411, 0.566), 0.573 * surf);
}

vec2 orchidCaldera(vec2 p) {
    vec2 u = floor(p);
    vec2 f = fract(p);
    vec2 c = vec2(hashCell(ivec2(u)), hashCell(ivec2(u + vec2(7.0, 131.0))));
    vec2 d = f - vec2(0.33) - 0.34 * c;
    float r = length(d) / (0.091 + 0.279 * c.x * c.y);
    float high = exp(-sq((r - 0.917) * 4.97));
    float floorLight = 1.0 - smoothstep(0.39, 0.917, r);
    return vec2(0.441 * high + floorLight * (1.19 * d.x - 0.359), exp(-3.07 * r));
}

vec3 orchidSky360(vec3 dir, float t) {
    float el = max(dir.y, 0.0);
    vec3 moonDir = normalize(vec3(0.549, 0.334, 1.0));
    float moonDot = dot(dir, moonDir);
    float moonAng = acos(clamp(moonDot, -1.0, 1.0));

    // Twilight lilac-rose to deep nocturnal plum sky dome.
    vec3 sky = mix(vec3(0.613, 0.327, 0.469), vec3(0.179, 0.113, 0.261), smoothstep(0.019, 0.48, el));
    sky = mix(sky, vec3(0.098, 0.064, 0.168), smoothstep(0.45, 0.96, el));

    // Warm sunset/moonrise rose glow in 3D spherical coordinates (no rear echo, no seam).
    vec3 glowDir = normalize(vec3(0.753, 0.06, 1.0));
    float glowAng = acos(clamp(dot(dir, glowDir), -1.0, 1.0));
    sky += vec3(0.197, 0.083, 0.061) * bell(glowAng * 1.85) * exp(-3.4 * el);
    sky += vec3(0.048, 0.029, 0.072) * exp(-4.2 * abs(dir.y));

    // Pinch-free curved cloud shell UV (isotropic across zenith, seamless across 180 deg).
    float tShell = sqrt(196.0 * el * el + 29.0) - 14.0 * el;
    vec2 shellUV = dir.xz * tShell;

    // Subtle crisp twilight stars in high dark sky away from the bright moon.
    vec2 sGrid = shellUV * 44.0;
    vec2 sCell = floor(sGrid);
    vec2 sFrac = fract(sGrid) - vec2(0.5);
    float sH = hashCell(ivec2(sCell));
    vec2 sOff = (vec2(hashCell(ivec2(sCell + vec2(17.0, 3.0))), hashCell(ivec2(sCell + vec2(5.0, 29.0)))) - vec2(0.5)) * 0.36;
    float star = smoothstep(0.958, 0.999, sH) * exp(-44.0 * dot(sFrac - sOff, sFrac - sOff));
    float starVis = smoothstep(0.20, 0.62, el) * smoothstep(0.32, 0.68, moonAng);
    sky += vec3(0.58, 0.48, 0.72) * star * starVis;

    // Giant cratered lilac moon in exact world-space slope projection (dir.z >= 0.71 across full disk),
    // matching cloud.glsl pixel-for-pixel so intermediate orchidView() blends never double-image the moon.
    if (dir.z > 0.25) {
        vec2 mSlope = dir.xy / dir.z;
        vec2 p = (mSlope - vec2(0.549, 0.334)) / 0.342;
        float r = length(p);
        float fwdGate = smoothstep(0.25, 0.45, dir.z);
        sky += vec3(0.209, 0.091, 0.157) * exp(-3.67 * max(0.0, r - 0.919)) * fwdGate;
        if (r < 1.011) {
            float z = sqrt(max(0.0, 1.0 - dot(p, p)));
            vec3 n = vec3(p, z);
            vec2 uv = p + vec2(0.269, -0.147) * z;
            float basin = fbm(uv * 3.431 + vec2(z * 0.313));
            float scar = fbm(uv * 11.71 + vec2(2.831 * basin));
            float high = smoothstep(0.443, 0.611, 0.56 * basin + 0.44 * scar);
            vec2 craters = orchidCaldera(uv * 4.879) + 0.591 * orchidCaldera(uv * 13.1) + 0.359 * orchidCaldera(uv * 27.31);
            float lit = sat(dot(n, normalize(vec3(0.921, 0.349, 0.169))));
            vec3 maria = mix(vec3(0.111, 0.071, 0.199), vec3(0.917, 0.571, 0.741), high);
            vec3 granite = maria * (0.419 + 0.971 * lit) * max(0.13, 0.319 + scar + craters.x);
            granite += vec3(0.629, 0.391, 0.351) * craters.y + vec3(0.291, 0.133, 0.209) * lit;
            float limb = exp(-sq((r - 0.961) * 16.91));
            granite += vec3(0.419, 0.217, 0.419) * limb * (0.113 + 0.891 * lit);
            granite += vec3(0.931, 0.511, 0.533) * pow(max(0.0001, lit), 4.181) * (0.211 + high);
            float phase = smoothstep(-0.713, 0.971, p.x + 0.168 * p.y);
            sky = mix(sky, granite, (0.197 + 0.733 * phase) * (1.0 - smoothstep(0.981, 1.011, r)));
        }
    }

    // Looping 2*pi-periodic dusk clouds: soft overhead wisps + warm coral offshore veil in front of moon.
    vec2 drift = vec2(0.082 * sin(t), 0.063 * cos(t));
    float wispA = fbm(turn(shellUV, 0.28) * vec2(0.55, 0.92) + drift * 0.7);
    float wispB = fbm(shellUV * 1.45 - drift * 0.55 + vec2(0.42 * wispA));
    float highCloud = smoothstep(0.46, 0.76, 0.62 * wispA + 0.38 * wispB) * smoothstep(0.04, 0.26, el) * (0.28 + 0.22 * veil);
    float highLit = sat(0.32 + 0.55 * smoothstep(-0.2, 0.85, moonDot) + 0.25 * (wispB - 0.45));
    vec3 highCol = mix(vec3(0.225, 0.128, 0.285), vec3(0.78, 0.44, 0.49), highLit);
    sky = mix(sky, highCol, highCloud * 0.52);

    float bankBand = smoothstep(0.014, 0.095, el) * (1.0 - smoothstep(0.22, 0.56, el));
    if (bankBand > 0.001) {
        vec2 bUV = shellUV * vec2(0.44, 0.62) + drift;
        float bankA = fbm(bUV + vec2(1.9, -0.7));
        float bankB = fbm(bUV * 2.35 + vec2(0.45 * bankA) - drift * 0.5);
        float dens = sat(2.25 * (bankA - 0.45) + 0.58 * (bankB - 0.42));
        float alpha = sat(dens * bankBand * (0.44 + 0.34 * veil));
        float litB = sat(0.42 + 0.44 * smoothstep(-0.25, 0.88, moonDot) + 0.18 * (bankB - 0.4));
        vec3 duskCol = mix(vec3(0.251, 0.131, 0.269), vec3(1.18, 0.54, 0.46), litB);
        sky = mix(sky, duskCol, alpha);
    }

    return sky;
}

vec3 horizon360(vec3 eye, vec3 ray) {
    vec3 dir = normalize(ray);
    float t = 6.28318530718 * fract(time);
    vec3 color = orchidSky360(dir, t);

    // Below-horizon distant twilight sea plane (beyond 35m lagoon trace in direct/aerial views).
    if (dir.y < 0.0) {
        vec2 hDir = normalize(dir.xz + vec2(0.00001, 0.0));
        vec2 moonAz = normalize(vec2(0.549, 1.0));
        float ripple = fbm(hDir * 14.0 + vec2(0.18 * sin(t), -dir.y * 28.0 + 0.14 * cos(t)));
        float glitter = pow(max(0.0001, dot(hDir, moonAz)), 18.0) * exp(14.0 * dir.y) * (0.45 + 0.85 * ripple);
        vec3 sea = mix(vec3(0.145, 0.088, 0.188), vec3(0.085, 0.049, 0.112), smoothstep(0.0, 0.22, -dir.y));
        sea += vec3(0.95, 0.58, 0.52) * glitter * 0.42;
        color = mix(color, sea, smoothstep(0.0, 0.018, -dir.y));
    }

    // 3 concentric 360-degree misty pine-clad coastal coves and headlands around lagoon center (0, 4).
    // Exact integer slot & pine counts + unit-circle hz noise guarantee zero 180-degree seam.
    if (dir.y < 0.34 && dir.y > -0.04) {
        vec2 relC = eye.xz - vec2(0.0, 4.0);
        float aCyl = dot(dir.xz, dir.xz);
        if (aCyl > 0.00001) {
            float bCyl = dot(relC, dir.xz);
            float rrC = dot(relC, relC);
            for (int i = 0; i < 3; i++) {
                float j = float(i);
                float radR = 118.0 - 33.0 * j;
                float cCyl = rrC - radR * radR;
                float disc = bCyl * bCyl - aCyl * cCyl;
                if (disc <= 0.0) { continue; }
                float tCyl = (-bCyl + sqrt(disc)) / aCyl;
                if (tCyl <= 0.2) { continue; }
                vec3 pW = eye + dir * tCyl;
                float y = pW.y / max(10.0, tCyl);
                if (y < -0.025 || y > 0.32) { continue; }

                vec2 relP = pW.xz - vec2(0.0, 4.0);
                vec2 hz = normalize(relP);
                float az = atan(relP.x, relP.y);

                float nHead = 16.0 + 6.0 * j;
                float u = (az * 0.15915494309 + 0.5) * nHead;
                float slotIdx = floor(u);
                float slot = slotIdx - nHead * floor(slotIdx / nHead);
                float id = hashCell(ivec2(vec2(slot, 312.0 + j)));
                float uFrac = fract(u);
                float frac = uFrac - 0.5;
                float slotEdge = smoothstep(0.0, 0.14, 0.5 - abs(frac));

                // Keep a calm open moonlit bay toward the north and a secondary opening to the south,
                // framed by layered pine-clad headlands all around the 360-degree coastline.
                float northBay = exp(-sq(length(hz - vec2(0.24, 0.97)) * 3.1));
                float southBay = exp(-sq(length(hz - vec2(-0.14, -0.99)) * 2.9));
                float coveMask = sat(1.0 - 0.62 * northBay - 0.45 * southBay);

                float bare = fbm(hz * (18.0 - 3.5 * j) + vec2(71.3 + j * 4.21, -13.7));
                float swell = 0.41 + 0.59 * smoothstep(0.187, 0.719, id);
                float summit = swell * (0.015 + 0.088 * id) * (1.11 - 0.237 * j) * bell(frac * (4.1 + 0.43 * id)) * slotEdge * coveMask;
                float top = summit + 0.044 * (bare - 0.56) * coveMask + 0.024 * (1.0 - j) * (0.35 + 0.65 * coveMask);
                if (j < 0.5) { top += 0.043 * bell(length(hz - normalize(vec2(0.334, 1.0))) * 5.2); }

                float nPines = 1560.0 - 380.0 * j;
                float pU = (az * 0.15915494309 + 0.5) * nPines;
                float pSlotIdx = floor(pU);
                float pSlot = pSlotIdx - nPines * floor(pSlotIdx / nPines);
                float tree = fract(pU);
                float pHeight = 0.0027 + 0.0061 * hashCell(ivec2(vec2(pSlot, j + 5.0)));
                float pine = pHeight * (1.0 - abs(2.0 * tree - 1.0));
                pine *= 0.317 + 1.339 * noise2(hz * (42.0 - 8.0 * j) + vec2(13.0, j * 3.7));
                top += 0.026 * (fbm(hz * (11.5 - 2.1 * j) + vec2(11.43 * j, y * 6.919)) - 0.591);

                float under = top + pine - y;
                if (under < -0.001) { continue; }

                vec3 rock = mix(vec3(0.121, 0.077, 0.141), vec3(0.037, 0.024, 0.054), 0.5 * j);
                float face = noise2(hz * (58.0 - 12.0 * j) + vec2(19.71 * y, y * 41.93));
                rock *= 0.519 + 0.327 * face + 0.767 * sat(frac * slotEdge * 3.13 + 0.15);
                float spray = 0.21 * fbm(hz * 11.0 + vec2(0.71 * sin(t), y * 82.0 + 0.43 * cos(t)));
                float mist = sat(0.131 + 0.221 * (2.0 - j) + exp(-31.0 * max(0.0, y)) * (0.367 + 0.433 * veil + 1.419 * spray));
                rock = mix(rock, vec3(0.497, 0.311, 0.437), mist);
                float baseClip = smoothstep(-0.012, 0.003, y);
                color = mix(color, rock, smoothstep(-0.001, 0.002, under) * baseClip);
            }
        }
    }

    float surf = exp(-sq(dir.y * 37.0));
    return mix(color, vec3(0.627, 0.411, 0.566), 0.573 * surf);
}

vec3 horizon(vec3 eye, vec3 ray) {
    float viewW = sat(orchidView());
    vec3 orig = vec3(0.0);
    if (viewW < 1.0) { orig = origHorizon(eye, ray); }
    if (viewW <= 0.0) { return orig; }
    vec3 full = horizon360(eye, ray);
    if (viewW >= 1.0) { return full; }
    return mix(orig, full, viewW);
}

vec2 volumeAt(vec3 p) {
    vec3 q = min(fract(p)*64.0,vec3(63.99991));
    float z = floor(q.z);
    vec2 tile = vec2(z-8.0*floor(z/8.0),floor(z/8.0));
    vec2 coord = q.xy+tile*65.0;
    ivec2 i = ivec2(coord);
    vec2 u = fract(coord);
    vec4 a = mix(texelFetch(vaporTex,i,0),texelFetch(vaporTex,i+ivec2(1,0),0),u.x);
    vec4 b = mix(texelFetch(vaporTex,i+ivec2(0,1),0),texelFetch(vaporTex,i+ivec2(1,1),0),u.x);
    vec4 f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
vec3 tidalRock(vec3 p, vec3 n, vec3 ray, float key, float light) {
    vec2 grain = volumeAt(p*1.73);
    vec2 chip = volumeAt(p*7.11+vec3(0.133*grain.x));
    vec2 dust = volumeAt(p*27.71);
    float strata = grain.x;
    float fine = sat(0.517+1.97*(chip.x-0.5));
    float slip = sat(0.53+0.079*grain.y);
    float pores = sat(0.43+1.611*(dust.x-0.471));
    vec3 pebble = normalize(n+vec3(0.051*chip.y+0.21*(pores-0.49),0.053*dust.y+0.63*(fine-0.49),0.079*grain.y));
    float away = orchidView();
    if (away>0.0) {
        // Constrain the porous relief to the tangent plane. The wet
        // face keeps its facet even when viewed from inside a stone.
        vec3 bump = pebble-n*dot(n,pebble);
        vec3 face = normalize(n+0.69*bump);
        pebble = mix(pebble,face,away);
        pebble = normalize(pebble);
        if (dot(pebble,ray)>0.0) { pebble = -pebble; }
    }
    vec3 reflection = reflect(ray,pebble);
    float fres = pow(1.0-sat(-dot(ray,pebble)),3.0);
    float wet = sat(0.67+slip-1.391*p.y);
    float moss = smoothstep(0.491,0.751,strata+0.233*pebble.y+0.071*slip);
    vec3 basalt = vec3(0.064,0.039,0.083)*(0.43+0.891*strata);
    vec3 kelp = mix(vec3(0.061,0.021,0.011),vec3(0.194,0.117,0.043),step(6.47,key));
    vec3 stone = mix(basalt,kelp,moss)*(0.511+0.739*fine+0.53*pores);
    stone *= 0.226+0.421*sat(pebble.y)+0.337*sat(dot(pebble,sun()))*light;
    float glint = pow(sat(dot(reflection,sun())),51.0);
    stone += vec3(0.291,0.204,0.337)*(0.071+fres)*wet*sat(reflection.y);
    stone += vec3(0.981,0.591,0.461)*wet*(glint+0.291*pow(pores,7.0))*light;
    if (away>0.0) {
        float tide = bell((p.y-0.029+0.014*(fine-0.5))*49.1);
        float mineral = bell((strata+0.073*pores+0.041*fine-0.679)*47.0);
        float faceLight = sat(0.173+0.73*dot(pebble,sun()))*light;
        vec3 film = vec3(0.251,0.141,0.139)*(0.187+faceLight)*mineral*(0.331+pores);
        film += vec3(0.171,0.107,0.209)*tide*(0.19+fine)*wet;
        float skyWeight = wet*sat(reflection.y)*(0.041+0.371*fres);
        if (skyWeight>0.011) {
            vec3 sky = min(horizon(p,reflection),vec3(2.17));
            film += sky*(skyWeight-0.011)*(0.271+0.37*slip);
        }
        stone += film*away;
    }
    return stone*(0.613+0.39*smoothstep(0.027,0.121,p.y));
}
vec4 ruffledOrchidNormalAndRim(vec3 baseN, vec3 uAxis, vec3 wAxis, vec2 st, float seed) {
  float u = clamp((st.y + 0.95) * 0.52, 0.0, 1.0);
  float flareW = 0.22 + 0.86 * pow(sin(u * 2.55), 0.72);
  float edgeProx = smoothstep(0.52, 1.0, abs(st.x) / max(0.08, flareW));
  float fluteWave = cos(st.x * 12.0 + sin(u * 9.0 + seed * 6.28) * 1.4);
  float frillCurl = sin(u * 11.0 + abs(st.x) * 16.0 + seed * 9.1) * edgeProx;
  vec3 n = normalize(baseN + uAxis * (0.117 * fluteWave + 0.167 * frillCurl) + wAxis * (0.18 * frillCurl));
  // Thin crystal-glass rim iridescence + dewdrop edge sparkle along crinkled outer edge
  float marginGlow = clamp(edgeProx * edgeProx + smoothstep(0.72, 0.96, u) * 0.65, 0.0, 1.0);
  return vec4(n,marginGlow);
}

// A filament's radius and bend vary linearly along each clipped
// chord. Differentiate that same frustum, including the stem flare.
vec3 orchidFiberNormal(vec3 q, vec4 arc, float key) {
    float y = clamp(q.y/arc.z,-1.0,1.0);
    float begin = 0.5*min(3.0,floor(2.0*(1.0+y)))-1.0;
    float l = q.y-begin*arc.z;
    vec2 tilt = -arc.xy*(2.0*begin+0.5)/arc.z;
    vec2 off = q.xz-arc.xy*(1.0-begin*begin)-l*tilt;
    float flare = 0.0;
    if (key>2.5 && key<3.0) { flare = 0.359*arc.w; }
    float rate = flare*(0.625+0.5*begin)/arc.z;
    float radius = arc.w+flare*sq(0.5*begin+0.5)+l*rate;
    if (abs(q.y)>=arc.z && dot(off,off)<0.999*radius*radius) {
        return vec3(0.0,2.0*step(0.0,y)-1.0,0.0);
    }
    float slope = -dot(off,tilt)-radius*rate;
    vec3 local = vec3(off.x,slope,off.y);
    return local*inversesqrt(max(0.0000000001,dot(local,local)));
}
vec4 nacre(vec3 eye, vec3 ray, vec2 hit) {
    vec3 p = eye+ray*hit.x;
    float sunlit = transmission(p);
    int i = int(hit.y);
    vec4 origin = texelFetch(poseTex, ivec2(0, i), 0);
    vec4 u = texelFetch(poseTex, ivec2(1, i), 0);
    vec4 v = texelFetch(poseTex, ivec2(2, i), 0);
    vec4 w = texelFetch(poseTex, ivec2(3, i), 0);
    vec3 rel = p - origin.xyz;
    vec3 q = vec3(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    vec3 size = vec3(u.w, v.w, w.w);
    vec3 st = q / size;
    float key = origin.w;
    float away = orchidView();

    vec3 grad = st / size;
    vec3 normal = normalize(grad.x * u.xyz + grad.y * v.xyz + grad.z * w.xyz);
    float ndv = sat(abs(dot(normal, ray)));
    float fresnel = pow(1.0 - ndv, 2.4);

    if ((key>=5.0 && key<6.0) || key>=7.0) {
        float mid = 0.271*sin(st.y*5.33+key*12.0);
        float roll = st.x-mid;
        vec3 blade = normalize(w.xyz+v.xyz*(2.0*st.y*size.z/size.y)+u.xyz*(0.379*roll+0.421*sin(roll*11.41+st.y)));
        float fiberLight = 0.5+0.5*cos(49.71*roll+1.471*st.y);
        float wet = pow(1.0-sat(abs(dot(ray,blade))),3.1);
        float rim = pow(sat(dot(sun(),reflect(ray,blade))),23.0);
        vec3 amber = mix(vec3(0.051,0.012,0.013),vec3(0.113,0.099,0.021),fract(key));
        vec3 frond = amber*(0.391+0.323*st.y+0.217*fiberLight+0.497*bell(roll*23.0))+vec3(0.761,0.443,0.317)*(rim+0.317*wet);
        if (away>0.0) {
            float side = smoothstep(-0.19,0.19,dot(ray,blade));
            float width = (0.601+0.123*sin(st.y*17.3+key*0.737))*sqrt(max(0.0,1.0-st.y*st.y));
            float seam = bell((width-abs(roll))*47.1);
            float through = sat(dot(blade,sun())*(2.0*side-1.0));
            frond *= 1.0+away*(0.37*through*sunlit+0.119*side-0.067);
            frond += away*vec3(0.467,0.237,0.117)*(0.19+0.811*through)*(0.19+fiberLight)*seam;
        }
        return vec4(frond,1.0);
    }
    if (key>=6.0) {
        vec3 clip = facets(st);
        vec3 weight = smoothstep(vec3(-0.131),vec3(0.0),abs(clip)-widths(key));
        vec3 signs = (2.0*step(vec3(0.0),clip)-vec3(1.0))*weight;
        vec3 n = st*0.491+signs.x*vec3(1.0,0.77,0.131)+signs.y*vec3(-0.413,1.0,-0.739)+signs.z*vec3(-0.557,0.73,1.0);
        if (away>0.0) {
            vec3 blend = smoothstep(vec3(-0.051),vec3(-0.001),abs(clip)-widths(key));
            vec3 sides = (2.0*step(vec3(0.0),clip)-vec3(1.0))*blend;
            vec3 face = sides.x*vec3(1.0,0.77,0.131)+sides.y*vec3(-0.413,1.0,-0.739)+sides.z*vec3(-0.557,0.73,1.0);
            float sphere = 1.0-max(blend.x,max(blend.y,blend.z));
            n = mix(n,st*sphere+face,away);
        }
        n = n/size;
        vec3 facet = normalize(u.xyz*n.x+v.xyz*n.y+w.xyz*n.z);
        return vec4(tidalRock(p,facet,ray,key,sunlit),1.0);
    }
    if (key>=4.0) {
        vec3 pollen = vec3(4.61,2.19,0.217)*(0.29+0.781*sat(normal.y)+fresnel);
        pollen += vec3(1.17,0.47,0.16)*noise2(st.xy*11.71);
        if (away>0.0) {
            float cell = noise2(st.yz*21.7+vec2(st.x*7.93));
            float lit = sat(dot(normal,sun()))*sunlit;
            pollen *= 1.0+away*(0.39*lit+0.191*cell-0.23);
            pollen += vec3(1.731,1.29,0.79)*away*pow(cell,7.0)*(0.211+fresnel+lit);
        }
        return vec4(pollen,1.0);
    }
    if (key>=3.0) {
        if (away>0.0) {
            vec4 spineArc = texelFetch(poseTex,ivec2(4,i),0);
            vec3 local = orchidFiberNormal(q,spineArc,key);
            vec3 shaft = local.x*u.xyz+local.y*v.xyz+local.z*w.xyz;
            float halo = pow(1.0-sat(abs(dot(ray,shaft))),2.4);
            float shade = sat(dot(sun(),shaft))*sunlit;
            fresnel = mix(fresnel,sat(0.79*halo+0.31*shade),away);
        }
        return vec4(mix(vec3(1.173,0.461,0.173),vec3(2.139,1.143,0.479),fresnel),1.0);
    }
    if (key>=2.0) {
        vec4 arc = texelFetch(poseTex,ivec2(4,i),0);
        float spine = clamp(q.y/arc.z,-1.0,1.0);
        vec2 off = q.xz-arc.xy*(1.0-spine*spine);
        float slope = 2.0*spine*dot(off,arc.xy)/arc.z;
        slope -= step(2.5,key)*length(off)*0.359*arc.w*(0.5+0.5*spine)/arc.z;
        vec3 curved = normalize(u.xyz*off.x+w.xyz*off.y+v.xyz*(slope+0.000001));
        if (away>0.0) {
            vec3 local = orchidFiberNormal(q,arc,key);
            vec3 shaft = local.x*u.xyz+local.y*v.xyz+local.z*w.xyz;
            curved = mix(curved,shaft,away);
            curved *= inversesqrt(max(0.00000001,dot(curved,curved)));
        }
        float glint = pow(1.0-sat(abs(dot(ray,curved))),2.3);
        float flute = 0.5+0.5*cos(atan(off.x,off.y+0.0001)*13.0+p.y*1.731);
        float fleck = noise2(p.xy*49.71);
        float mottling = noise2(p.yz*13.31);
        float tint = sat(key-1.979+st.y*0.25);
        vec3 stem = mix(vec3(0.013,0.023,0.019),vec3(0.097,0.043,0.031),tint);
        stem *= 1.0+away*(0.139*sat(curved.y)+0.617*sat(dot(sun(),curved))*sunlit-0.11);
        return vec4(stem*(0.531+flute)*(0.131+0.91*fleck+mottling)+vec3(0.143,0.091,0.159)*glint,1.0);
    }
    if (key>=1.0) {
        float rib = 0.5+0.5*cos(atan(st.x,st.z+0.0001)*13.0+st.y*0.631);
        vec3 calyx = mix(vec3(0.017,0.019,0.011),vec3(0.191,0.077,0.061),smoothstep(-0.867,0.731,st.y));
        float vein = 0.337+0.541*rib+0.269*noise2(st.xy*6.39);
        calyx *= 1.0+away*(0.61*sunlit*sat(dot(normal,sun()))+0.23*rib-0.13);
        return vec4(calyx*vein+vec3(0.213,0.089,0.117)*fresnel,1.0);
    }
    vec3 axis = vec3(-0.402*st.x/size.x,-0.826*(st.y+1.0)/size.y,1.0/size.z);
    vec3 base = normalize(axis.x*u.xyz+axis.y*v.xyz+axis.z*w.xyz);
    vec4 crimp = ruffledOrchidNormalAndRim(base,u.xyz,w.xyz,st.xy,key);
    float edge = ruffledOrchidPetalCutout(st.xy,key);
    float rim = exp(-abs(edge)*61.41);
    float radial = sat(0.5+0.5*st.y);
    float thin = 0.067+0.431*sq(radial)+0.339*radial;
    float chord = st.x/thin;
    float silk = noise2(vec2(chord*89.1,st.y*4.71));
    float warp = sin(st.y*4.9+key)*0.021+0.007*silk+0.031*sin(4.19*chord+radial*7.1+key);
    float flute = 0.5+0.5*cos(19.73*(chord+warp));
    float fine = 0.5+0.5*sin(68.97*(chord+warp)+1.71*flute);
    float line = pow(flute,9.0);
    float facing = sat(abs(dot(crimp.xyz,ray)));
    float fres = pow(1.0-facing,2.4);
    float burn = bell((radial-0.409)*5.77)*bell(chord*2.39);
    float fleck = pow(noise2(st.xy*vec2(71.17,93.17)+vec2(key*17.0)),6.0);
    float sparkle = pow(noise2(st.xy*vec2(29.31,39.77)+vec2(key*37.0)),8.0);
    vec3 fire = vec3(5.319,2.117,0.413)*burn*(0.511+0.789*aperture);
    vec3 tissue = mix(vec3(0.271,0.061,0.079),vec3(0.601,0.279,0.351),radial);
    tissue = mix(vec3(0.071,0.039,0.027),tissue,smoothstep(0.0,0.41,radial));
    vec3 opal = vec3(0.597,0.451,0.871)+0.417*sin(vec3(0.9,2.7,4.6)+vec3(9.5*fres+key*3.0+0.831*flute));
    vec3 color = (tissue+fire)*(0.46+0.59*sunlit+0.191*fine)*(0.597+0.36*silk+0.223*flute);
    color *= 1.0-0.483*line;
    color += opal*(0.041+0.251*fres+0.147*crimp.w)*(0.193+0.801*radial);
    color += (opal+vec3(0.217,0.121,0.073))*(0.613*rim+fleck*0.531+sparkle*0.907)*radial;
    float pearl = bell((flute-0.419)*9.3)*smoothstep(0.23,0.91,radial)*crimp.w;
    color += vec3(0.371,0.731,0.853)*pearl*(0.183+sparkle);
    vec3 iridescence = mix(vec3(0.131,0.771,1.171),vec3(0.791,0.391,1.171),flute);
    color += iridescence*(0.319+0.741*fres+0.431*silk)*rim*smoothstep(0.53,0.93,radial);
    float opacity = clamp(1.071-0.421*radial+0.319*fres+0.141*line,0.38,1.0);
    if (away>0.0) {
        // The paraboloid gradient points away from the blossom's axis.
        // The throat transmits amber light, the rear carries cooler ribs.
        float side = dot(base,ray);
        float inner = smoothstep(-0.13,0.13,side);
        vec3 tangent = normalize(u.xyz-base*dot(base,u.xyz));
        vec3 along = normalize(cross(base,tangent));
        float ribPhase = 19.73*(chord+warp);
        float strand = sin(ribPhase)*(0.5+0.5*line);
        float striae = noise2(vec2(127.3*chord,3.71*st.y)+vec2(51.37*key));
        float lace = sin(3.0*ribPhase+2.31*striae+5.71*radial);
        vec3 ridge = normalize(crimp.xyz+tangent*(0.091*strand+0.037*lace)+along*(0.041*(silk-0.5)));
        float incidence = dot(ridge,sun());
        float diffuse = sat(incidence*(1.0-2.0*inner));
        float transmitted = sat(-incidence*(1.0-2.0*inner));
        float gloss = pow(sat(dot(reflect(ray,ridge),sun())),57.0);
        float pearlShift = sq(1.0-sat(abs(dot(ridge,ray))));
        float seam = bell(chord*37.1)*smoothstep(0.17,0.41,radial)*(1.0-smoothstep(0.73,1.0,radial));
        vec3 skin = mix(vec3(0.913,0.923,1.103),vec3(1.083,1.011,0.933),inner);
        vec3 enamel = color*skin*(0.899+0.247*diffuse*sunlit+0.091*transmitted+0.123*(striae-0.5));
        enamel += fire*(0.037+0.131*inner+0.093*transmitted)*(0.73+0.29*fine);
        enamel += vec3(1.31,0.537,0.231)*seam*(0.073+0.191*inner);
        vec3 luster = mix(opal,iridescence,0.19+0.47*pearlShift);
        float catchLight = (0.17+0.83*sunlit)*(0.217+0.783*radial);
        enamel += luster*(0.079*line+0.321*gloss+0.143*pearlShift)*(0.43+striae)*catchLight;
        enamel += vec3(1.291,0.811,0.491)*gloss*(0.19+0.319*inner+0.681*sparkle)*catchLight;
        float laceRim = bell(edge*101.0)*smoothstep(0.17,0.71,radial);
        enamel += mix(iridescence,vec3(1.173,0.773,0.617),inner)*laceRim*(0.31+0.661*striae);
        color = mix(color,enamel,away);
        opacity = mix(opacity,clamp(opacity+0.097*pearlShift+0.079*laceRim+0.071*line,0.39,1.0),away);
    }
    return vec4(color,opacity);
}

vec3 lagoon(vec3 eye, vec3 ray, float t, vec2 wave) {
    vec3 p = eye+ray*wave.x;
    vec2 xz = p.xz;
    float motion = orchidView();
    float h = surfHeight(xz,0.0);
    float soil = beachHeight(xz,0.0);
    vec2 e = vec2(0.043,0.0);
    vec2 gradient = vec2(surfHeight(xz-e,0.0)-surfHeight(xz+e,0.0),surfHeight(xz-e.yx,0.0)-surfHeight(xz+e.yx,0.0))/0.086;
    float rough = noise2(xz*vec2(11.31,22.71)+vec2(0.237*cos(t),0.477*sin(t)));
    float grain = noise2(xz*vec2(21.31,61.07)+vec2(0.091*sin(t),0.59*cos(t)));
    vec3 n = normalize(vec3(gradient.x*0.397+0.039*(grain-0.5),1.0,gradient.y*0.491+0.067*(rough-0.5)));
    vec3 d = reflect(ray,n);
    vec2 slope = d.xy/max(0.071,d.z);
    vec3 image = openSky(slope);
    image = mix(image,vec3(0.441,0.297,0.429),0.801*bell(slope.y*8.49));
    if (motion>0.0) {
        vec3 skyRay = normalize(vec3(d.x,max(0.001,d.y),d.z));
        vec3 air = horizon(p,skyRay);
        air = mix(air,vec3(0.441,0.297,0.429),0.68*bell(skyRay.y*8.49));
        image = mix(image,air,motion);
    }
    vec3 mirror = eye;
    mirror.y = 0.062-eye.y;
    vec3 bounce = vec3(ray.x,-ray.y,ray.z);
    float start = max(0.0,(eye.y-0.031)/max(-ray.y,0.0001));
    vec3 flatRay = bounce;
    bounce = normalize(bounce+vec3(0.033*n.x,0.31*n.z+0.031*(grain-0.5),0.0));
    if (motion>0.0) {
        // Stay in the reflected eye's bins and begin the trace where the
        // rippled ray emerges at the actual surface elevation.
        vec3 ripple = mix(flatRay,d,0.19);
        ripple.y = max(0.0001,ripple.y);
        bounce = normalize(mix(bounce,normalize(ripple),motion));
        start = mix(start,max(0.0,p.y-mirror.y)/max(0.0001,bounce.y),motion);
    }
    if (start<23.0) {
        vec4 other = trace(mirror,bounce,64,start,46.0,ivec2(0));
        if (other.y>=0.0) {
            vec4 specimen = vec4(0.0);
            float reach = 1.0-smoothstep(14.0,23.0,start);
            for (int ni = 0; ni < 2; ni++) {
                if (ni == 1 && !(motion>0.0 && specimen.w<0.999 && other.w>=0.0)) { break; }
                vec2 hitPair = (ni == 0) ? other.xy : other.zw;
                vec4 nc = nacre(mirror,bounce,hitPair);
                if (ni == 0) {
                    specimen = nc;
                } else {
                    image = mix(image,nc.rgb,motion*nc.w*reach);
                }
            }
            image = mix(image,specimen.rgb,specimen.w*reach);
        }
    }
    float fres = pow(1.0-sat(-dot(n,ray)),3.17);
    float clear = smoothstep(-0.003,0.027,h-soil);
    vec3 mud = vec3(0.081,0.04,0.067)*(0.431+0.519*grain);
    vec3 water = mix(mud,image,0.123+0.591*fres+0.103*clear);
    float path = bell((d.x/max(d.z,0.01)-0.761)*11.87);
    path *= mix(1.0,smoothstep(0.01,0.54,d.z),motion);
    float fire = path*bell((d.y-0.167)*8.021)*pow(sat(0.271+grain+0.213*rough),9.0);
    water += vec3(3.511,1.411,0.521)*fire;
    float cap = h-0.016*cos(t);
    float foam = smoothstep(0.031,0.054,cap-0.177*gradient.y+0.013*(rough-0.5));
    float current = 0.5+0.5*cos(1.671*p.z+0.229*p.x+2.0*t+1.711*rough);
    float lace = smoothstep(0.29,0.79,grain+0.491*current-0.221);
    float breaker = foam*(0.131+0.881*lace)*smoothstep(1.83,5.73,p.z)*(1.0-smoothstep(8.3,19.3,p.z));
    if (motion>0.0) {
        float detail = 1.0-smoothstep(7.7,28.0,wave.x);
        float wet = smoothstep(-0.009,0.003,h-soil);
        float fleck = noise2(xz*vec2(63.7,44.1));
        float silt = noise2(xz*vec2(2.71,7.63));
        vec3 sand = mix(vec3(0.103,0.049,0.087),vec3(0.351,0.173,0.171),silt);
        sand *= 0.87+detail*(0.61*(fleck-0.5)+0.43*bell((fleck-0.77)*21.0));
        sand += image*(0.031+0.123*fres);
        water = mix(water,sand,motion*(1.0-wet));
        float wash = bell((h-soil-0.006+0.009*(rough-0.5))*79.0);
        float surf = foam*(0.131+0.881*lace)*(0.19+0.81*bell((h-soil-0.061)*13.0));
        surf += wash*(0.091+0.43*lace)*smoothstep(0.11,0.91,current);
        breaker = mix(breaker,surf*wet*(0.19+0.81*detail),motion);
    }
    water += vec3(0.719,0.551,0.661)*breaker*(0.361+grain);
    return water;
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float t = 6.28318530718*fract(time);
    vec4 hit = trace(eye,ray,0,0.001,141.0,ivec2(0));
    float tideLimit = mix(35.0,141.0,orchidView());
    vec2 wave = vec2(200.0,0.0);
    if (ray.y<mix(-0.004,-0.000001,orchidView())) { wave = shoreHit(eye,ray,min(hit.x,tideLimit),0.0); }
    vec3 c = vec3(0.0);
    float depth = hit.x;
    bool hitLagoon = (wave.x<hit.x);
    bool hitSpecimen = (!hitLagoon && hit.y>=0.0);
    bool needLagoon = hitLagoon;
    vec2 lagoonWave = wave;
    bool needHorizon = (!hitLagoon && !hitSpecimen);
    bool backIsLagoon = false;
    bool backIsHorizon = false;
    bool hasBackRig = false;
    vec4 specimen = vec4(0.0);
    vec3 through = vec3(0.0);
    vec3 backLight = vec3(0.0);
    if (hitSpecimen) {
        vec2 nextFace = vec2(0.0,-1.0);
        bool needNextNacre = false;
        for (int ni = 0; ni < 3; ni++) {
            if (ni == 1 && !(specimen.w<0.999 && hit.w>=0.0)) { continue; }
            if (ni == 2 && !needNextNacre) { break; }
            vec2 hitPair = (ni == 0) ? hit.xy : ((ni == 1) ? hit.zw : nextFace);
            vec4 nc = nacre(eye,ray,hitPair);
            if (ni == 0) {
                specimen = nc;
                c = specimen.rgb;
                if (specimen.w<0.999) {
                    if (hit.w<0.0) { through = openSky(ray.xy/max(ray.z,0.031)); }
                    if (rigChanged()) {
                        hasBackRig = true;
                        nextFace = orchidFar(eye,ray,hit);
                        vec2 backTide = vec2(200.0,0.0);
                        float endDepth = (nextFace.y>=0.0) ? nextFace.x : 141.0;
                        if (ray.y<mix(-0.004,-0.000001,orchidView())) { backTide = shoreHit(eye,ray,min(endDepth,tideLimit),0.0); }
                        if (backTide.x>hit.x && backTide.x<endDepth) {
                            needLagoon = true;
                            lagoonWave = backTide;
                            backIsLagoon = true;
                        } else if (nextFace.y>=0.0) {
                            needNextNacre = true;
                        } else {
                            needHorizon = true;
                            backIsHorizon = true;
                        }
                    }
                }
            } else if (ni == 1) {
                through = nc.rgb;
            } else {
                backLight = nc.rgb;
            }
        }
    }
    vec3 lagoonCol = vec3(0.0);
    if (needLagoon) { lagoonCol = lagoon(eye,ray,t,lagoonWave); }
    if (hitLagoon && wave.x>0.68*tideLimit && rigChanged()) { needHorizon = true; }
    vec3 horizonCol = vec3(0.0);
    if (needHorizon) { horizonCol = horizon(eye,ray); }
    if (hitLagoon) {
        c = lagoonCol;
        depth = wave.x;
    } else if (hitSpecimen) {
        if (specimen.w<0.999) {
            if (hasBackRig) {
                if (backIsLagoon) { backLight = lagoonCol; }
                else if (backIsHorizon) { backLight = horizonCol; }
                through = mix(through,backLight,orchidView());
            }
            c = mix(through*vec3(1.113,0.763,1.034),c,specimen.w);
        }
    } else {
        c = horizonCol;
        if (ray.y<0.0) { c *= 1.0-0.339*smoothstep(0.0,0.021,-ray.y); }
        return vec4(c,depth);
    }
    float air = (1.0-exp(-sq(depth*0.041)))*(0.59+0.421*veil);
    vec3 lit = mix(c,vec3(0.511,0.321,0.471),air);
    if (hitLagoon && wave.x>0.68*tideLimit && rigChanged()) {
        float fade = smoothstep(0.68*tideLimit,tideLimit,wave.x)*orchidView();
        vec3 haze = horizonCol*(1.0-0.339*smoothstep(0.0,0.021,-ray.y));
        lit = mix(lit,haze,fade);
    }
    return vec4(lit,depth);
}

void main() { fragColor = draw(v_texCoord); }
