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
uniform float gust;
uniform float furl;
uniform sampler2D poseTex;
uniform sampler2D solarTex;
uniform sampler2D landTex;
uniform sampler2D sieveTex;
uniform sampler2D alpsTex;
uniform sampler2D foldTex;
uniform sampler2D harvestTex;
uniform sampler2D strawTex;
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

const float TAU = 6.28318530718;
float bell(float x) { return exp(-x*x); }
vec3 sun() { return normalize(vec3(0.136,0.135,1.0)); }

// Rise from behind the nearest inflorescence into the passing gust.
vec3 camera() {
    float t = TAU*fract(time);
    float lean = 0.42*(travel-0.5);
    return vec3(lean,1.69+0.48*(altitude-0.5)+0.156*sin(t),0.49*(approach-0.5));
}
vec3 station() {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.5);
}


vec3 filmPoint(vec3 p) {
    if (!moved) { return p; }
    vec3 q = p.x*viewMatrix[0].xyz+p.y*viewMatrix[1].xyz-p.z*viewMatrix[2].xyz;
    return vec3(q.xy/rigFov(),-q.z);
}
vec3 viewRay(vec2 uv) {
    float phase = TAU*fract(time);
    float portrait = 1.0-smoothstep(0.65,1.4,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (moved) { film *= rigFov(); }
    film = turn(film,0.018*gust*cos(phase));
    float pitch = 0.142+0.047*sin(phase)+0.128*(altitude-0.5);
    vec2 yz = turn(vec2(film.y,0.983),pitch);
    vec2 xz = turn(vec2(film.x,yz.y),-0.086*(0.5-travel)-0.245*portrait);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec2 cameraBin(vec2 slope) {
    return clamp(vec2(0.5,0.61)+vec2(0.34,0.691)*slope,vec2(0.0),vec2(0.99999));
}
vec2 solarBin(vec2 xy) {
    return clamp(vec2(0.5,0.54296875)+xy*vec2(0.0625,0.125),vec2(0.0),vec2(0.99999));
}
// Asymmetric costal margin and scalloped trailing edge. The same
// membrane and contour are used for the camera and solar visibility.
float wingSD(vec2 st, float seed) {
    float u = sat(0.5+0.5*st.y);
    float envelope = pow(sat(4.0*u*(1.0-u)),0.633)*(0.594+0.421*u);
    float scallop = 0.046*sin(u*23.0+TAU*seed)*smoothstep(0.24,0.85,u);
    float arch = mix(0.821+scallop,0.957+0.04*cos(seed*19.0),smoothstep(-0.23,0.18,st.x));
    float shift = 0.094*sin(TAU*0.5*u)-0.039*sin(TAU*u);
    return max(abs(st.x-shift)-envelope*arch,abs(st.y)-1.0);
}

vec3 membrane(vec3 eye, vec3 ray, vec3 center, vec4 across, vec4 axis, vec4 up, float seed) {
    float mid = dot(center-eye,ray);
    vec3 offset = eye-center+mid*ray;
    vec2 uv = vec2(dot(offset,across.xyz)/across.w,dot(offset,axis.xyz)/axis.w);
    vec2 dv = vec2(dot(ray,across.xyz)/across.w,dot(ray,axis.xyz)/axis.w);
    float camber = up.w;
    float curl = 0.32*camber;
    float a = camber*sq(dv.y)+curl*sq(dv.x);
    float b = dot(ray,up.xyz)+2.0*(camber*uv.y*dv.y+curl*uv.x*dv.x);
    float c = dot(offset,up.xyz)+camber*(sq(uv.y)-1.0)+curl*sq(uv.x);
    float det = b*b-4.0*a*c;
    if (det <= 0.0) { return vec3(180.0,0.0,0.0); }
    float q = -0.5*(b+(2.0*step(0.0,b)-1.0)*sqrt(det));
    float r0 = c/q;
    float r1 = q/max(0.0000000001,a);
    for (int j = 0; j < 2; j++) {
        float k = min(r0,r1);
        if (j > 0) { k = max(r0,r1); }
        vec2 st = uv+k*dv;
        if (mid+k > 0.0 && abs(st.x) <= 1.0 && abs(st.y) < 1.0 && wingSD(st,seed) <= 0.0) {
            return vec3(mid+k,st);
        }
    }
    return vec3(180.0,0.0,0.0);
}
// The closest approach to each section gives the radius and normal
// of a tapering stalk. Overlapping spherical ends keep the joints closed.
vec3 stalk(vec3 eye, vec3 ray, vec3 foot, vec4 bow, vec4 tip) {
    vec3 best = vec3(180.0);
    vec3 last = foot;
    for (int j = 1; j <= 6; j++) {
        float v = float(j)/6.0;
        vec3 end = mix(mix(foot,bow.xyz,v),mix(bow.xyz,tip.xyz,v),v);
        vec3 d = end-last;
        vec3 p = last-eye;
        vec3 a = p-ray*dot(p,ray);
        vec3 b = d-ray*dot(ray,d);
        float t = sat(-dot(a,b)/max(0.000000001,dot(b,b)));
        float u = v-(1.0-t)/6.0;
        float radius = mix(bow.w,tip.w,u);
        vec3 o = a+t*b;
        float f = sq(radius)-dot(o,o);
        if (f >= 0.0) {
            float dist = dot(p+d*t,ray)-sqrt(f);
            if (dist > 0.0 && dist < best.x) { best = vec3(dist,u,sqrt(f)/radius); }
        }
        last = end;
    }
    return best;
}

float bud(vec3 eye, vec3 ray, vec3 origin, vec4 u, vec4 v, vec4 w) {
    vec3 rel = eye-origin;
    vec3 size = vec3(u.w,v.w,w.w);
    vec3 a = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel))/size;
    vec3 b = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray))/size;
    float scale = 1.0/dot(b,b);
    float mid = -dot(a,b)*scale;
    vec3 foot = a+b*mid;
    float r2 = 1.0-dot(foot,foot);
    if (r2 <= 0.0) { return 180.0; }
    return mid-sqrt(r2*scale);
}
// Keep the opaque surface and both front membranes separately.
vec3 plantIds;
vec4 trace(vec3 eye, vec3 ray, float limit, vec2 bin, int layer) {
    vec3 best = vec3(limit);
    vec3 ids = vec3(0.0);
    ivec2 cell = clamp(ivec2(bin*512.0),ivec2(0),ivec2(511));
    int groups = 3;
    if (viewShift>0.0) { groups = 12; }
    for (int groupId = 0; groupId < groups; groupId++) {
        int sector = groupId/3;
        int y = layer*6+groupId%3+sector*12;
        vec4 wide = texelFetch(sieveTex,ivec2(cell.x,y),0);
        vec4 high = texelFetch(sieveTex,ivec2(cell.y,y+3),0);
        for (int ch = 0; ch < 4; ch++) {
            uint bits = uint(wide[ch]) & uint(high[ch]);
            for (int k = 0; k < 24; k++) {
                if (bits == 0u) { break; }
                uint next = bits & (bits-1u);
                int index = int(floatBitsToUint(float(next ^ bits)) >> 23u)-127;
                int i = sector*252+groupId%3*96+ch*24+index;
                bits = next;
                vec4 p = texelFetch(poseTex,ivec2(0,i),0);
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                float key = float(i+1);
                if (p.w < 1.0) {
                    float d = membrane(eye,ray,p.xyz,u,v,w,p.w).x;
                    if (d >= best.x || d >= best.z) { continue; }
                    if (d < best.y) {
                        best.z = best.y;
                        ids.z = ids.y;
                        best.y = d;
                        ids.y = key;
                    } else {
                        best.z = d;
                        ids.z = key;
                    }
                } else {
                    float d = 180.0;
                    if (p.w > 1.9) { d = stalk(eye,ray,p.xyz,u,v).x; }
                    else { d = bud(eye,ray,p.xyz,u,v,w); }
                    if (d > 0.0 && d < best.x) {
                        best.x = d;
                        ids.x = key;
                    }
                }
            }
        }
    }
    plantIds = ids;
    return vec4(best,0.0);
}
float sunTap(ivec2 pos, float z) {
    vec3 depths = texelFetch(solarTex,pos,0).xyz;
    float penumbra = smoothstep(-0.09,0.034,z-depths.x);
    float wing = smoothstep(-0.068,0.01,z-depths.y);
    float farWing = smoothstep(-0.068,0.01,z-depths.z);
    return penumbra*(0.68+0.32*wing)*(0.71+0.29*farWing);
}

float transmission(vec3 p) {
    vec2 xy = (p.xy-p.z*sun().xy/sun().z)*32.0+vec2(255.5,138.5);
    float border = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    if (border <= 0.01) { return 1.0; }
    ivec2 i = ivec2(floor(xy));
    vec2 f = fract(xy);
    float a = mix(sunTap(i,p.z),sunTap(i+ivec2(1,0),p.z),f.x);
    float b = mix(sunTap(i+ivec2(0,1),p.z),sunTap(i+ivec2(1,1),p.z),f.x);
    return mix(1.0,mix(a,b,f.y),smoothstep(0.0,19.0,border));
}
// Tile in ray slopes rather than the output aspect ratio. All off-axis
// slopes share the boundary buckets, including the portrait fringes.
float droop(float id, float seed) {
    if (id > 0.942) { return 0.836; }
    return 0.23+0.61*seed;
}

vec2 meadowTile(vec2 p) {
    return clamp(vec2(0.5,0.58)+vec2(0.341,0.702)*p,vec2(0.0),vec2(0.99999));
}
// The leaning plane and the curve within it have separate slopes.
// Intersecting in the plant frame gives parallax in both axes.
vec4 bladeHit(vec3 eye, vec3 ray, int i, int row, float limit) {
    vec4 base = texelFetch(harvestTex,ivec2(i,3*row),0);
    vec4 tilt = texelFetch(harvestTex,ivec2(i,3*row+1),0);
    vec3 n = vec3(-tilt.y,-tilt.z/base.w,tilt.x);
    float den = dot(ray,n);
    if (abs(den) < 0.00001) { return vec4(180.0); }
    float d = dot(base.xyz-eye,n)/den;
    if (d <= 0.001 || d >= limit) { return vec4(180.0); }
    vec3 rel = eye+d*ray-base.xyz;
    float level = rel.y/base.w;
    if (level < 0.0 || level > 1.0) { return vec4(180.0); }
    vec4 bend = texelFetch(harvestTex,ivec2(i,3*row+2),0);
    float fall = droop(bend.z,bend.w);
    float h = 2.0*level/(1.0+fall+sqrt(max(0.0,sq(1.0+fall)-4.0*fall*level)));
    float x = dot(rel.xz,tilt.xy)-h*(bend.x+h*bend.y);
    if (abs(x) > tilt.w+0.0079) { return vec4(180.0); }
    float foot = min(0.0079,0.59*d/(min(resolution.y,1.24*resolution.x)*max(abs(den),0.27)));
    foot = min(0.0079,foot+0.0031*(1.0-smoothstep(0.79,1.672,d)));
    float width = tilt.w*sqrt(max(0.0,1.0-h))*(0.785+0.176*sin(7.64*h+bend.w*8.0));
    if (bend.z > 0.942) {
        float plume = smoothstep(0.767,0.849,h)*(1.0-smoothstep(0.851,1.0,h));
        float comb = abs(fract(42.0*h-0.87*abs(x)/tilt.w+step(0.0,x)*0.443)-0.5);
        float barbs = (0.45+0.55*bell(3.87*comb))*(0.823+0.109*sin(h*119.0+bend.w));
        width = tilt.w*(0.047+0.112*(1.0-h)+0.837*plume*barbs);
    }
    float coverage = min(sat(width/foot),sat(0.5+(width-abs(x))/(2.0*foot)));
    if (coverage < 0.009) { return vec4(180.0); }
    return vec4(d,h,x/max(width,0.00001),coverage);
}
vec3 meadow(vec3 eye, vec3 ray, vec2 record, vec3 bg) {
    int id = int(record.y);
    int i = id%384;
    int row = id/384;
    vec4 hit = bladeHit(eye,ray,i,row,180.0);
    if (hit.x >= 180.0) { return bg; }
    vec4 base = texelFetch(harvestTex,ivec2(i,3*row),0);
    vec4 tilt = texelFetch(harvestTex,ivec2(i,3*row+1),0);
    vec4 bend = texelFetch(harvestTex,ivec2(i,3*row+2),0);
    float h = hit.y;
    float u = hit.z;
    float x = clamp(u,-1.0,1.0);
    bool oat = bend.z > 0.942;
    float slope = (bend.x+2.0*h*bend.y)/(base.w*(1.0+droop(bend.z,bend.w)*(1.0-2.0*h)));
    vec3 axis = normalize(vec3(tilt.x*slope,1.0,tilt.y*slope));
    vec3 facing = normalize(vec3(tilt.y,tilt.z/base.w,-tilt.x));
    float flute = 0.59*x+0.114*sin(19.0*h*bend.w+17.0*x)+0.67*(bend.z-0.5);
    if (oat) { flute = x*1.29; }
    vec3 normal = normalize(facing+cross(facing,axis)*flute);
    float phase = sat(dot(sun(),ray));
    float grazing = sat(1.0-abs(dot(ray,normal)));
    vec3 p = eye+record.x*ray;
    float clear = transmission(p);
    float sunny = sq(h)*(0.183+0.941*clear);
    float gold = sat(0.108+bend.w*0.68+0.24*sin(p.z*1.83)-0.14*(1.0-h));
    vec3 green = mix(vec3(0.008,0.014,0.003),vec3(0.107,0.134,0.023),h);
    vec3 straw = mix(vec3(0.082,0.043,0.009),vec3(0.671,0.302,0.053),h);
    vec3 tint = mix(green,straw,gold);
    float fibre = 0.64+0.18*sin(27.0*x+1.05*cos(h*19.0))+0.16*bell(x*12.0);
    float rim = smoothstep(0.62,0.998,abs(u));
    float sheen = pow(sat(dot(reflect(ray,normal),sun())),18.0);
    vec3 amber = vec3(1.62,0.839,0.232);
    vec3 lit = tint*fibre*(0.37+sunny*(0.47+1.19*sq(phase)));
    lit += amber*(0.058+sunny)*(0.19*grazing+0.31*sheen+0.093*rim*rim);
    if (oat) {
        float grain = smoothstep(0.685,0.789,h);
        float awn = 0.55+0.45*sin(42.0*TAU*h+2.7*x);
        lit = tint*(0.16+0.51*grain)+amber*sunny*(0.047+0.34*rim+0.15*grain*awn);
    }
    lit += amber*(0.063*sq(sunny)+0.23*rim)*pow(phase,23.0)*clear;
    float sundrop = noise2(vec2(2.16*float(96*row+i%96+2688*(i/96))+3.19*x+0.43*sin(31.0*h),73.0*h+1.36*x));
    float dew = smoothstep(0.771,0.936,sundrop);
    float glow = lit.r*0.51+clear*sq(h);
    float haze = pow(phase,7.0)*smoothstep(0.37,0.84,h);
    lit += vec3(1.47,0.697,0.118)*haze*(0.396*glow+0.436*rim);
    lit *= 0.71+0.39*smoothstep(0.16,0.69,h);
    lit += vec3(8.41,4.149,1.03)*dew*glow*(0.092+1.174*rim);
    float edgeLight = bell((x-0.842)*8.7);
    float arc = bell(3.31*(h-0.721));
    float flare = bell(5.12*(dot(axis,sun())+0.067));
    lit += vec3(1.76,0.85,0.132)*edgeLight*arc*(0.153+1.35*flare+0.67*pow(phase,6.0))*clear;
    lit = mix(lit,vec3(0.706,0.374,0.134),sat(0.014*record.x)*veil);
    return mix(bg,lit,hit.w);
}
vec2 gwHash22(ivec2 p) {
    uint hx = (uint(int(p.x)) * 1597334677u) ^ (uint(int(p.y)) * 3812015801u);
    uint hy = (uint(int(p.x)) * 2971215073u) ^ (uint(int(p.y)) * 1911520717u);
    hx = (hx ^ (hx >> 16u)) * 2246822519u;
    hy = (hy ^ (hy >> 16u)) * 3266489917u;
    hx = (hx ^ (hx >> 13u)) * 3266489917u;
    hy = (hy ^ (hy >> 13u)) * 2246822519u;
    return vec2(float(hx ^ (hx >> 16u)), float(hy ^ (hy >> 16u))) * 2.32830643654e-10;
}

// 2D cellular edge distance (F2 - F1) for authentic insect-wing stained-glass mullions.
// Returns vec2(edgeDist, cellSeed).
vec2 gwWingCellEdge(vec2 uv) {
    vec2 n = floor(uv);
    vec2 f = fract(uv);
    float d1 = 8.0;
    float d2 = 8.0;
    float id = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 o = gwHash22(ivec2(n + g));
            vec2 r = g + (vec2(0.14) + 0.72 * o) - f;
            float d = dot(r, r);
            if (d < d1) {
                d2 = d1;
                d1 = d;
                id = o.x;
            } else if (d < d2) {
                d2 = d;
            }
        }
    }
    return vec2(sqrt(d2) - sqrt(d1), id);
}

vec3 glaze(vec3 bg, vec3 eye, vec3 ray, float distanceT, int i) {
    vec4 origin = texelFetch(poseTex,ivec2(0,i),0);
    vec4 across = texelFetch(poseTex,ivec2(1,i),0);
    vec4 axis = texelFetch(poseTex,ivec2(2,i),0);
    vec4 up = texelFetch(poseTex,ivec2(3,i),0);
    vec3 p = eye+distanceT*ray;
    vec3 delta = p-origin.xyz;
    vec2 st = vec2(dot(delta,across.xyz)/across.w,dot(delta,axis.xyz)/axis.w);
    float u = sat(st.y*0.5+0.5);
    float key = origin.w;
    float edge = -wingSD(st,key);
    float fanX = (st.x-0.143*sin(u*3.142)+0.119*sin(u*4.137)*st.x)/(0.164+0.931*sqrt(u));
    float mainRib = abs(fanX);
    float fan = abs(fract((2.62-0.276*u)*fanX+0.5+0.37*sin(u*4.7+fanX))-0.5);
    vec2 cells = vec2(fanX*3.98,u*8.71)+key*vec2(13.7,5.3);
    vec2 net = gwWingCellEdge(cells);
    float foot = min(0.143,distanceT/(across.w*min(resolution.y,resolution.x*1.24)));
    float primary = 1.0-smoothstep(0.013,0.024+foot,min(mainRib,0.43*fan));
    float rim = 1.0-smoothstep(0.018,0.035+foot,edge);
    float capillary = (1.0-smoothstep(0.018,0.066+foot,net.x))*0.817;
    float vein = max(rim,max(primary,capillary));
    vec3 n = up.xyz+2.0*up.w*(st.y*axis.xyz/axis.w+0.32*st.x*across.xyz/across.w);
    float textureV = noise2(st*vec2(43.0,116.0));
    n = normalize(n+(0.067*(net.y-0.5)+0.049*vein+0.021*textureV)*across.xyz);
    float cosine = sat(abs(dot(ray,n)));
    float fresnel = pow(1.0-cosine,2.4);
    float phase = 5.41*cosine+2.9*u+0.46*net.y+key*11.0+5.43*fanX;
    vec3 opal = vec3(0.55)+0.45*cos(vec3(phase)+vec3(0.0,2.094,4.188));
    vec3 amber = vec3(1.27,0.623,0.192);
    vec3 tint = mix(vec3(1.19,0.713,0.326),mix(vec3(0.076,1.048,0.857),vec3(1.21,0.213,0.748),opal.b),0.743*opal.g);
    float lit = transmission(p);
    float align = sat(dot(ray,sun()));
    float scattering = 0.346*sq(align)+1.38*pow(align,23.0);
    vec3 transmitted = bg*mix(vec3(1.0),tint,0.61);
    float fleck = pow(sat((textureV+0.51*net.y)/1.47),10.0);
    vec3 glow = tint*(0.079+0.329*scattering)*(0.52+0.64*net.y+0.93*fleck)+0.381*opal*fresnel;
    vec3 glass = transmitted+glow*(0.39+0.61*lit);
    glass += vec3(2.92,1.73,0.43)*scattering*fleck*(0.79+0.598*lit);
    vec3 chitin = mix(vec3(0.113,0.031,0.004),amber,0.118*net.y*scattering*lit);
    vec3 color = mix(glass,chitin,vein*0.871);
    color += amber*(0.33*rim+0.27*primary+0.57*bell(6.9*u)+0.23*fleck)*scattering*lit;
    // Side-scatter along the thick costa and fine liquid beads on the ribs.
    float fine = noise2(st*vec2(87.0,232.0)+vec2(key*29.0));
    float lobe = bell(5.1*(fanX+0.269))*bell(3.1*(u-0.384));
    float flash = bell((fine-0.873)*12.0)*(0.56+1.09*capillary);
    float fire = 1.049*bell(7.86*u)+0.23*bell(8.8*(u-0.166))*bell(fanX*1.42);
    vec3 flare = vec3(2.56,0.82,0.071)*(fire+0.211*lobe);
    color += (0.329+0.54*smoothstep(0.0,0.113,across.w))*(flare+vec3(10.15,5.89,1.73)*flash*(0.183+1.27*lobe))*(0.43+0.57*lit)*(1.0-0.72*vein);
    return mix(bg,color,sat(0.49+edge/max(foot,0.0001)));
}

vec3 achene(vec3 eye, vec3 ray, float dist, int i) {
    vec4 origin = texelFetch(poseTex,ivec2(0,i),0);
    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
    vec3 p = eye+dist*ray;
    float lit = transmission(p);
    vec3 amber = vec3(1.61,0.832,0.188);
    if (origin.w > 1.9) {
        vec3 stem = stalk(eye,ray,origin.xyz,u,v);
        float rib = 0.51+0.294*cos(stem.z*21.0+stem.y*3.0);
        return mix(vec3(0.043,0.036,0.007),vec3(0.389,0.206,0.019),rib*stem.y)+amber*sq(1.0-stem.z)*lit;
    }
    vec3 d = p-origin.xyz;
    vec3 st = vec3(dot(d,u.xyz),dot(d,v.xyz),dot(d,w.xyz))/vec3(u.w,v.w,w.w);
    vec3 n = normalize(st.x*u.xyz/u.w+st.y*v.xyz/v.w+st.z*w.xyz/w.w);
    float rim = sq(sat(1.0-abs(dot(ray,n))));
    float pollen = noise2(vec2(31.0*st.y,17.0*atan(st.z,st.x+0.00001)));
    vec3 budColor = mix(vec3(0.143,0.039,0.005),vec3(0.436,0.156,0.021),sq(pollen));
    return budColor*(0.47+0.65*lit)+amber*(rim+0.33*pow(pollen,7.0))*(0.28+0.72*lit);
}
vec2 soilPoint(vec2 p) {
    vec2 halfSize = vec2(26.0,20.5);
    vec2 home = vec2(0.0,14.5);
    vec2 u = (p-home)/halfSize;
    return home+halfSize*(1.0-4.0*abs(fract((u+1.0)*0.25)-0.5));
}
float floorAt(vec2 p) {
    vec2 site = p;
    if (moved) { site = soilPoint(p); }
    vec2 pixel = clamp(site/0.084+vec2(319.5,85.5),vec2(0.0),vec2(638.999,510.999));
    ivec2 i = ivec2(floor(pixel));
    vec2 f = fract(pixel);
    return mix(mix(texelFetch(landTex,i,0).r,texelFetch(landTex,i+ivec2(1,0),0).r,f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0).r,texelFetch(landTex,i+ivec2(1,1),0).r,f.x),f.y);
}

float terrain(vec3 eye, vec3 ray, float limit) {
    if (!moved && ray.y > 0.03) { return 180.0; }
    float horizon = 13.54;
    if (moved) {
        horizon = mix(horizon,horizon/max(length(ray.xz),0.0001),viewShift);
        if (min(eye.y,eye.y+ray.y*min(horizon,limit))>1.04) { return 180.0; }
    }
    // Over the near field the two noise bands cannot exceed 0.18
    // and the rolling term vanishes entirely until z = 3.
    vec3 end = eye+ray*min(13.54,limit);
    float crest = 0.18+0.024*max(eye.x,end.x)-0.043*eye.z;
    if (!moved && end.z <= 3.0 && min(end.y,eye.y) > crest) { return 180.0; }
    if (!moved && min(end.y,eye.y) > crest+0.66) { return 180.0; }
    float d = 0.35;
    float last = 0.0;
    for (int k = 0; k < 60; k++) {
        d = min(d,min(horizon,limit));
        vec3 p = eye+ray*d;
        float h = p.y-floorAt(p.xz);
        if (h < 0.0) {
            for (int i = 0; i < 7; i++) {
                float mid = (last+d)*0.5;
                vec3 pos = eye+ray*mid;
                if (pos.y > floorAt(pos.xz)) { last = mid; } else { d = mid; }
            }
            return d;
        }
        if (d >= limit || d >= horizon) { break; }
        last = d;
        d += max(0.039+d*0.011,h*0.691);
    }
    return 180.0;
}

vec3 ground(vec3 p, vec3 ray, float t, float sunlit) {
    vec2 d = vec2(0.081, 0.0);
    vec3 norm = normalize(vec3(floorAt(p.xz - d) - floorAt(p.xz + d), 0.162, floorAt(p.xz - d.yx) - floorAt(p.xz + d.yx)));
    float fine = fbm(p.xz * 13.9);
    float field = fbm(p.xz * 1.86);
    float light = max(0.0, dot(norm, sun())) * sunlit;
    float glare = pow(max(0.0, dot(reflect(ray, norm), sun())), 14.0);
    vec3 turf = mix(vec3(0.065, 0.105, 0.032), vec3(0.48, 0.36, 0.085), smoothstep(0.26, 0.76, field));
    return turf * (0.38 + 1.35 * fine) * (0.28 + 1.18 * light) + vec3(0.55, 0.40, 0.16) * glare * fine * sunlit;
}

// Logarithmic radial slices allocate comparable projected resolution
// to the close pasture and to the glaciated peaks behind it.
float ridgeDistance(float row) { return 13.0*exp2(row/47.0); }
vec2 compass(float col) {
    float a = (col-895.5)*(3.144/1792.0);
    return vec2(sin(a),cos(a));
}
vec4 ridgeAt(int i, int j, float f) {
    vec4 a = texelFetch(alpsTex,ivec2(i,j),0);
    vec4 b = texelFetch(alpsTex,ivec2(i+1,j),0);
    return mix(a,b,f);
}
float ridgeColumn(vec3 ray) {
    float bearing = atan(ray.x,ray.z);
    float col = clamp(895.5+bearing*(1792.0/3.144),1.0,1789.99);
    if (moved) {
        float seam = 894.5*(3.144/1792.0);
        if (bearing< -seam) { bearing += 6.28318530718; }
        col = 895.5+bearing*(1792.0/3.144);
        if (bearing>seam) { col = 1790.0+(bearing-seam)*(1793.0/(6.28318530718-2.0*seam)); }
        col = clamp(col,1.0,3583.0);
    }
    return col;
}
vec4 ridge(vec3 ray) {
    if (length(ray.xz)<0.000001) { return vec4(-1.0); }
    float col = ridgeColumn(ray);
    int i = int(col);
    float f = fract(col);
    float height = ray.y/length(ray.xz);
    if ((!moved && height > 0.43) || height>0.9) { return vec4(-1.0); }
    for (int j = 0; j < 6; j++) {
        vec4 a = texelFetch(foldTex,ivec2(i,j),0);
        vec4 b = texelFetch(foldTex,ivec2(i+1,j),0);
        vec4 bounds = mix(a,b,f);
        for (int k = 0; k < 4; k++) {
            if (height > bounds[k]) { continue; }
            int line = j*32+k*8;
            vec4 prev = ridgeAt(i,line,f);
            for (int u = 1; u <= 8; u++) {
                int y = line+u;
                vec4 next = ridgeAt(i,y,f);
                if (next.x >= height) {
                    float w = sat((height-prev.x)/max(0.000001,next.x-prev.x));
                    return vec4(col,float(y-1)+w,mix(prev.zw,next.zw,w));
                }
                prev = next;
            }
        }
    }
    return vec4(-1.0);
}

vec3 rangeLight(vec3 ray, vec4 hit) {
    int i = int(hit.x);
    int j = clamp(int(floor(hit.y)),0,191);
    float f = fract(hit.x);
    float g = fract(max(0.0,hit.y));
    float radial = ridgeDistance(hit.y);
    float d = ridgeDistance(float(j+1))-ridgeDistance(float(j));
    float along = (ridgeAt(i,j+1,f).y-ridgeAt(i,j,f).y)/d;
    float cross0 = ridgeAt(i+1,j,f).y-ridgeAt(i-1,j,f).y;
    float cross1 = ridgeAt(i+1,j+1,f).y-ridgeAt(i-1,j+1,f).y;
    float slope = mix(cross0,cross1,g)/(radial*(6.288/1792.0));
    vec2 dir = normalize(ray.xz);
    vec2 grad = -slope*vec2(dir.y,-dir.x)-along*dir;
    vec3 n = normalize(vec3(grad.x,1.0,grad.y));
    vec3 p = station()+ray*(radial/length(ray.xz));
    float nearSun = exp(-3.91*length(ray-sun()));
    vec2 stoneUV = vec2(p.x+0.71*p.z,p.y+0.37*p.z);
    float rock = fbm(stoneUV*vec2(0.92,0.32));
    float exposed = smoothstep(-0.153,0.074,dot(sun(),n));
    float snow = smoothstep(0.824,1.068,n.y*0.45+0.61*rock+0.21*hit.w+0.0121*p.y-0.108);
    vec3 slate = mix(vec3(0.013,0.039,0.081),vec3(0.064,0.093,0.119),rock);
    vec3 ice = mix(vec3(0.221,0.303,0.439),vec3(2.19,1.26,0.576),exposed);
    vec3 peak = mix(slate,ice,snow)*(0.56+0.79*rock);
    vec3 turf = mix(vec3(0.033,0.063,0.023),vec3(0.339,0.208,0.046),hit.w);
    vec3 hill = turf*(0.284+0.71*exposed)*(0.52+0.754*rock);
    hill += vec3(1.07,0.556,0.143)*pow(sat(dot(n,sun())+0.37),2.81)*rock;
    float field = fbm(vec2(0.181*p.x+0.17*p.z,0.429*p.z));
    float meadow = sat(0.416+2.64*dot(n,sun()))*smoothstep(0.18,0.788,field);
    hill += vec3(0.572,0.284,0.041)*meadow*(0.659+0.543*hit.w);
    hill *= 0.51+0.83*field;
    vec3 valley = mix(hill,peak,hit.z);
    vec3 air = mix(vec3(0.093,0.179,0.266),vec3(1.23,0.517,0.081),nearSun);
    float haze = sat((0.071+0.0022*radial)*(0.63+veil));
    return mix(valley,air,haze)+vec3(1.6,0.736,0.17)*nearSun*nearSun*(0.28+0.42*veil);
}
// Sheared cloud banks shade one another against the setting sun.
// Use the change of optical depth toward the sun for the silver edge.
float billow(vec2 uv) {
    float roll = noise2(uv*vec2(0.939,0.517));
    return fbm(uv+vec2(0.51*roll,-0.673*roll));
}

vec3 sunset(vec3 ray, float t) {
    float glare = length(ray-sun());
    float up = sat(ray.y);
    vec3 zen = vec3(0.049,0.163,0.298);
    vec3 dusk = vec3(0.298,0.293,0.368);
    vec3 apricot = vec3(1.649,0.565,0.132);
    vec3 sky = mix(apricot,dusk,smoothstep(0.026,0.246,up));
    sky = mix(sky,zen,smoothstep(0.14,0.436,up));
    vec2 uv = ray.xz/max(0.051,ray.y+0.071);
    uv = uv*vec2(1.63,2.24)+vec2(0.31*sin(t)+37.17,0.14*cos(t)+18.89);
    float cloud = billow(uv);
    float underside = billow(uv*1.86-vec2(0.29*cos(t),0.109*sin(t)));
    float vapour = cloud*0.71+underside*0.29;
    float mask = smoothstep(0.416,0.659,vapour)*smoothstep(0.053,0.241,up+0.083);
    vec2 offset = vec2(sun().x-ray.x,1.03)*0.147;
    float porosity = billow(uv+offset);
    float occlusion = smoothstep(0.38,0.681,porosity+0.41*(cloud-0.45));
    vec3 rose = mix(vec3(1.082,0.532,0.319),vec3(0.157,0.193,0.257),occlusion);
    float edge = bell((vapour-0.513)*29.0)*sat(1.16-occlusion);
    rose += vec3(3.41,1.627,0.418)*edge*(0.24+exp(-2.85*glare));
    sky = mix(sky,rose,mask);
    float rayAngle = atan(ray.y-sun().y,ray.x-sun().x+0.000001);
    float beam = pow(0.5+0.5*cos(rayAngle*10.0),21.0)*exp(-14.0*glare);
    sky += vec3(1.87,0.913,0.233)*(0.49*exp(-4.56*glare)+1.88*exp(-34.0*glare)+0.764*beam);
    sky += vec3(12.0,8.6,5.74)*(1.0-smoothstep(0.011,0.015,glare));
    return sky;
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = leaving();
    vec3 eye = station();
    if (moved && eye.y<floorAt(eye.xz)) { return vec4(0.009,0.005,0.002,0.0); }
    vec3 ray = viewRay(uv);
    float t = TAU*fract(time);
    ivec2 size = ivec2(textureSize(strawTex,0));
    ivec2 i = clamp(ivec2(uv*vec2(size)),ivec2(0),size-ivec2(1));
    vec4 field = texelFetch(strawTex,i,0);
    float limit = 179.0;
    bool covered = field.y >= 0.0 && field.z == field.x && field.w < 0.0;
    if (covered) { limit = field.x; }
    vec3 localRay = filmPoint(ray);
    vec4 hit = trace(eye,ray,limit,cameraBin(localRay.xy/max(0.000001,localRay.z)),0);
    float depth = terrain(eye,ray,hit.x);
    vec3 c = vec3(0.0);
    if (depth < hit.x) {
        vec3 p = eye+ray*depth;
        c = ground(p,ray,t,transmission(p));
        float rr = depth*length(ray.xz);
        if (viewShift>0.0 && rr>4.5) {
            float col = ridgeColumn(ray);
            vec4 edge = ridgeAt(int(col),0,fract(col));
            vec4 nearRidge = vec4(col,47.0*log2(rr/13.0),edge.zw);
            c = mix(c,rangeLight(ray,nearRidge),viewShift*smoothstep(4.5,12.5,rr));
        }
    } else if (hit.x < limit) {
        depth = hit.x;
        c = achene(eye,ray,depth,int(plantIds.x)-1);
    } else if (covered) {
        depth = 180.0;
    } else {
        vec4 mountain = ridge(ray);
        if (mountain.x > 0.0) {
            depth = ridgeDistance(mountain.y)/length(ray.xz);
            c = rangeLight(ray,mountain);
        } else {
            c = sunset(ray,t);
        }
    }
    int wing0 = int(plantIds.y)-1;
    int wing1 = int(plantIds.z)-1;
    // Merge two distance-sorted streams. Choose the farthest layer
    // still in front of the paint surface, then advance that stream.
    float d0 = field.x;
    float d1 = field.z;
    if (field.w < 0.0 || d1 >= depth) { d1 = -1.0; }
    if (field.y < 0.0 || d0 >= depth) { d0 = -1.0; }
    float a = hit.y;
    float b = hit.z;
    if (wing0 < 0 || a >= depth) { a = -1.0; }
    if (wing1 < 0 || b >= depth) { b = -1.0; }
    for (int j = 0; j < 4; j++) {
        float next = max(max(a,b),max(d0,d1));
        if (next < 0.0) { break; }
        if (next == a || next == b) {
            int index = wing0;
            if (next == b) { index = wing1; b = -1.0; }
            else { a = -1.0; }
            c = glaze(c,eye,ray,next,index);
        } else {
            float id = field.y;
            if (next == d1) { id = field.w; d1 = -1.0; }
            else { d0 = -1.0; }
            c = meadow(eye,ray,vec2(next,id),c);
        }
        depth = next;
    }
    return vec4(max(c,vec3(0.0)),depth);
}

void main() { fragColor = draw(v_texCoord); }
