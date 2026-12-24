#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float uplights;
uniform float ripples;
uniform float mist;
uniform float patina;
uniform float warmth;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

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

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// The four corners of a cell at once. Direct3D copies this into every
// place that calls it.
vec4 hashCorners(ivec2 x, ivec2 y) {
    uvec4 h = (uvec4(x.xyxy)*1597334677u) ^ (uvec4(y.xxyy)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return vec4(h ^ (h >> 16u)) * 2.32830643654e-10;
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    vec4 v = hashCorners(ivec2(vec2(i.x,i.x+1.0)),ivec2(vec2(i.y,i.y+1.0)));
    return mix(mix(v.x,v.y,u.x),mix(v.z,v.w,u.x),u.y);
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    vec4 v = hashCorners(ivec2(vec2(i.x,i.x+1.0)),ivec2(vec2(y0,y1)));
    return mix(mix(v.x,v.y,u.x),mix(v.z,v.w,u.x),u.y);
}

float fbm3Z(vec2 p, float repY) {
    float v = 0.0;
    float a = 0.52;
    vec2 q = p;
    float r = repY;
    for (int i = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

float fbm4(vec2 p) {
    float s = 0.0;
    float a = 0.50;
    vec2 q = p;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80 * q.x + 0.60 * q.y, -0.60 * q.x + 0.80 * q.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

const float BAY = 4.0;
const float SPRING = 5.12;

vec2 localColumn(vec2 p) {
    return vec2(wrapMod(p.x,BAY),wrapMod(p.y+2.0,BAY))-vec2(2.0);
}

vec2 bay(vec2 p) {
    return vec2(wrapMod(p.x+2.0,BAY),wrapMod(p.y,BAY))-vec2(2.0);
}

float sdBox(vec3 p, vec3 b) {
    vec3 q = abs(p)-b;
    return length(max(q,vec3(0.0)))+min(max(q.x,max(q.y,q.z)),0.0);
}

float torus(vec2 p, float r, float y, float w) {
    return length(p-vec2(r,y))-w;
}

float bearing(vec2 p) {
    if (dot(p,p)<0.00000001) { return 0.0; }
    if (abs(p.x)<0.0000001) { return (2.0*step(0.0,p.y)-1.0)*0.25*TAU; }
    return atan(p.y,p.x);
}

// Each tier rolls out from the bell and hooks down past its own lip.
// The lobes are cut into the blades, leaving the midrib standing.
float acanthus(float angle, float ry, float seed) {
    float u = wrapMod(angle*1.90985932+seed,1.0)-0.5;
    float v = sat(ry);
    float fold = 0.5+0.5*cos(v*17.0-abs(u)*8.0);
    float envelope = 1.0-smoothstep(0.18,0.48,abs(u)+0.11*fold);
    float spine = 0.36+0.64*exp(-sq(12.0*u));
    return (0.058+0.017*fold+spine*0.036)*envelope*sq(v)*smoothstep(0.0,0.16,ry)*(1.0-smoothstep(0.89,1.14,ry));
}

float capital(vec3 q, float r, float a) {
    float level = q.y-4.32;
    float h = sat(level*1.79);
    float lip = acanthus(a,level*3.59,0.0)+acanthus(a,(level-0.17)*3.23,0.5);
    float bell = r-0.279-0.151*h*h-lip;
    float d = max(bell*0.41,max(-level,level-0.576));
    // Carved corner scrolls. Fold a pair of axes into the same mould.
    vec2 corner = abs(q.xz);
    vec2 uv = vec2(min(corner.x,corner.y)-0.329,level-0.491);
    float curl = length(uv);
    float phase = curl*22.0-bearing(uv)/TAU;
    float incise = 0.012*smoothstep(0.13,0.37,abs(fract(phase)-0.5))*smoothstep(0.009,0.044,curl);
    float scroll = max(curl-0.113,abs(max(corner.x,corner.y)-0.337)-0.094+incise);
    d = min(d,scroll);
    float roll = torus(vec2(r,level),0.287,0.01,0.032);
    float second = torus(vec2(r,level),0.279,-0.043,0.014);
    d = min(d,min(roll,second));
    float abacus = sdBox(vec3(q.x,level-0.604,q.z),vec3(0.462,0.041,0.462))-0.011;
    float impost = sdBox(vec3(q.x,level-0.741,q.z),vec3(0.502,0.095,0.502))-0.013;
    float rail = sdBox(vec3(q.x,level-0.839,q.z),vec3(0.548,0.031,0.548))-0.009;
    return min(d,min(abacus,min(impost,rail)));
}

float column(vec3 p, float wear) {
    float r = length(p.xz);
    float y = p.y;
    vec2 h = vec2(r,y);
    float taper = 0.332-0.062*sat((y-0.38)*0.253);
    float a = bearing(p.xz);
    float flute = sat(0.5-0.5*cos(20.0*a));
    float cut = (0.007+0.017*wear)*smoothstep(0.06,0.99,flute);
    cut *= smoothstep(0.345,0.433,y)*(1.0-smoothstep(4.16,4.26,y));
    float d = max(r-taper+cut,max(0.223-y,y-4.35));
    if (y<0.96) {
        float plinth = sdBox(vec3(p.x,y-0.013,p.z),vec3(0.488,0.108,0.488))-0.011;
        float socle = sdBox(vec3(p.x,y-0.165,p.z),vec3(0.448,0.044,0.448))-0.009;
        float lower = torus(h,0.361,0.226,0.058);
        float upper = torus(h,0.338,0.325,0.027);
        d = min(d,min(min(plinth,socle),min(lower,upper)));
        d = min(d,max(r-0.353,abs(y-0.252)-0.054));
    } else { d = min(d,y-0.355); }
    if (y>3.63) { d = min(d,capital(p,r,a)); }
    else { d = min(d,4.24-y); }
    return d;
}

float stoneVariation(vec2 center) {
    return hash21(ivec2(vec2(floor(center.x*0.25),wrapMod(floor(center.y*0.25+0.25),6.0))));
}

// Traverse column cells in order. Narrow tall columns get a second
// cylindrical bound before the carved shaft and capital are evaluated.
float columnTrace(vec3 eye, vec3 ray, float limit) {
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    vec2 delta = 2.0*step(vec2(0.0),ray.xz)-vec2(1.0);
    vec2 center = floor((eye.xz+vec2(0.0,2.0))*0.25)*4.0+vec2(2.0,0.0);
    vec2 boundary = (center+2.0*delta-eye.xz)*inv.xz;
    for (int i = 0; i<27; i++) {
        vec3 rel = eye-vec3(center.x,2.535,center.y);
        vec3 a = -rel*inv;
        vec3 r = vec3(0.565,2.67,0.565)*abs(inv);
        vec3 lo = a-r;
        vec3 hi = a+r;
        float t = max(max(lo.x,lo.z),max(0.002,lo.y));
        float end = min(min(hi.x,hi.z),min(limit,hi.y));
        if (end>t) {
            float wear = smoothstep(0.15,0.79,stoneVariation(center));
            vec3 local = vec3(eye.x-center.x,eye.y,eye.z-center.y);
            if (eye.y+ray.y*t>0.4 && eye.y+ray.y*end>0.4 && max(eye.y+ray.y*t,eye.y+ray.y*end)<4.23) {
                float u = dot(local.xz,ray.xz);
                float v = max(0.0000001,dot(ray.xz,ray.xz));
                float disc = u*u-v*(dot(local.xz,local.xz)-0.34*0.34);
                if (disc<0.0) { end = -1.0; }
                else { t = max(t,(-u-sqrt(disc))/v); }
            }
            for (int j = 0; j<192; j++) {
                if (t>end) { break; }
                vec3 q = local+ray*t;
                float d = column(q,wear);
                if (d<0.00065+0.000088*t) { return t; }
                t += max(d*0.63,0.00043);
            }
        }
        if (min(boundary.x,boundary.y)>=limit) { break; }
        if (boundary.x<boundary.y) {
            center.x += 4.0*delta.x;
            boundary.x += 4.0*abs(inv.x);
        } else {
            center.y += 4.0*delta.y;
            boundary.y += 4.0*abs(inv.z);
        }
    }
    return limit;
}

// Intersecting barrel vaults with a stepped brick band along each bay.
float vault(vec3 p) {
    vec2 uv = abs(bay(p.xz));
    float h = max(0.0,p.y-SPRING);
    float cut = min(uv.x,uv.y);
    float radius = length(vec2(cut,h));
    float arch = 2.0-radius;
    float run = 2.0-max(uv.x,uv.y);
    float fascia = max(1.798-radius,run-0.163);
    float trim = max(1.868-radius,run-0.207);
    float ridge = max(1.948-radius,abs(uv.x-uv.y)*0.7071-0.066);
    return max(min(min(arch,ridge),min(fascia,trim)),SPRING-p.y);
}

// Where a ray first stands in the open hall, between the two walls, over
// the water and under the vaults. A wall, vault or floor seen from behind
// is not drawn, nor the half columns of that wall, nor a column around the
// eye. -1 is never.
float hallEntry(vec3 eye, vec3 ray) {
    float side = 13.779;
    if (abs(eye.x)>side) { side = 13.44; }
    vec2 inv = (2.0*step(vec2(0.0),ray.xy)-vec2(1.0))/max(abs(ray.xy),vec2(0.0000001));
    vec2 a = (vec2(-side,0.006)-eye.xy)*inv;
    vec2 b = (vec2(side,7.13)-eye.xy)*inv;
    vec2 lo = min(a,b);
    vec2 hi = max(a,b);
    float t = max(0.0,max(lo.x,lo.y));
    float end = min(hi.x,hi.y);
    // The first step tells whether the eye stands in a column. The column is asked
    // there and on the way out by one call.
    bool within = t==0.0;
    for (int i = 0; i<512; i++) {
        if (t>=end) { return -1.0; }
        vec3 p = eye+ray*t;
        float gap = vault(p);
        bool open = gap>0.0005;
        if (within && (open || i==0)) {
            vec2 d = localColumn(p.xz);
            float solid = column(vec3(d.x,p.y,d.y),0.5);
            if (i==0) { within = solid<0.003; }
            if (open && within) { gap = solid; }
        }
        if (open && (!within || gap>0.003)) { return t; }
        t += max(0.006,0.9*abs(gap));
    }
    return -1.0;
}

// Within a bay each opening is the union of two perpendicular barrels.
// Project onto each bearing plane and discard the intervals inside the
// barrels. This also handles rays grazing several crowns in succession.
vec4 barrelIntervals(vec3 p, vec3 ray, float r) {
    vec2 a = ray.xz*ray.xz+vec2(ray.y*ray.y);
    vec2 b = ray.xz*p.xz+vec2(ray.y*p.y);
    vec2 c = p.xz*p.xz+vec2(p.y*p.y-r*r);
    vec2 det = b*b-a*c;
    vec2 mid = -b/a;
    vec2 w = sqrt(max(det,vec2(0.0)))/a;
    return vec4(mid-w,mid+w);
}

float outside(vec4 cut, float start) {
    float t = start;
    if (t>cut.x && t<cut.z) { t = cut.z; }
    if (t>cut.y && t<cut.w) { t = cut.w; }
    if (t>cut.x && t<cut.z) { t = cut.z; }
    return t;
}

float transverse(vec4 cut, vec2 origin, vec2 rd, float width, float end) {
    vec2 s = step(vec2(0.0),rd)*2.0-vec2(1.0);
    vec2 speed = max(abs(rd),vec2(0.0000001));
    vec2 p = s*origin;
    vec2 a = (vec2(width)-p)/speed;
    vec2 b = (-vec2(width)-p)/speed;
    float t = outside(cut,0.0);
    if (t<=max(b.x,b.y)) { return min(end,t); }
    return min(end,outside(cut,max(0.0,min(a.x,a.y))));
}

float diagonalRib(vec4 cut, float p, float v, float end) {
    float inv = (2.0*step(0.0,v)-1.0)/max(0.0000001,abs(v));
    float center = -p*inv;
    float halfSpan = 0.09333899*abs(inv);
    float t = outside(cut,max(0.0,center-halfSpan));
    if (t<=center+halfSpan) { return min(t,end); }
    return end;
}

float roofTrace(vec3 eye, vec3 ray, float limit) {
    float start = 0.0;
    float stop = limit;
    if (eye.y>SPRING) {
        // Between the capitals and the crown the vaults stand on every
        // side. A falling ray leaves them at the height of the spring.
        if (ray.y<0.0) { stop = min(limit,(SPRING-eye.y)/ray.y); }
    } else {
        if (ray.y<0.0001) { return limit; }
        start = (SPRING-eye.y)/ray.y;
    }
    if (start>=stop) { return limit; }
    vec2 direction = 2.0*step(vec2(0.0),ray.xz)-vec2(1.0);
    vec2 inv = direction/max(abs(ray.xz),vec2(0.0000001));
    vec2 center = floor((eye.xz+ray.xz*start+vec2(2.0,0.0))*0.25)*4.0+vec2(0.0,2.0);
    vec2 border = (center+direction*2.0-eye.xz)*inv;
    for (int i = 0; i<25; i++) {
        vec3 p = eye+ray*start-vec3(center.x,SPRING,center.y);
        float span = max(0.0,min(stop,min(border.x,border.y))-start);
        float t = outside(barrelIntervals(p,ray,2.0),0.0);
        vec4 fascia = barrelIntervals(p,ray,1.798);
        if (outside(fascia,0.0)<=span) {
            t = transverse(fascia,p.xz,ray.xz,1.837,t);
            t = transverse(barrelIntervals(p,ray,1.868),p.xz,ray.xz,1.793,t);
            vec4 slab = barrelIntervals(p,ray,1.948);
            t = diagonalRib(slab,p.x-p.z,ray.x-ray.z,t);
            t = diagonalRib(slab,p.x+p.z,ray.x+ray.z,t);
        }
        if (t<=span) { return min(start+t,limit); }
        start += span;
        if (start>=stop) { break; }
        if (border.x<border.y) {
            center.x += direction.x*4.0;
            border.x += abs(inv.x)*4.0;
        } else {
            center.y += direction.y*4.0;
            border.y += abs(inv.y)*4.0;
        }
    }
    return limit;
}

float braceTrace(vec3 eye, vec3 ray, float limit) {
    if (abs(ray.y)<0.0001) { return limit; }
    float mid = (4.992-eye.y)/ray.y;
    if (mid<0.0 || mid-0.019/abs(ray.y)>limit) { return limit; }
    vec2 d = localColumn(eye.xz+ray.xz*mid);
    vec2 a = ray.xz*ray.xz+vec2(ray.y*ray.y);
    vec2 b = ray.xz*d;
    vec2 det = b*b-a*(d*d-vec2(0.018*0.018));
    float t = limit;
    if (det.x>=0.0) { t = min(t,mid-(b.x+sqrt(det.x))/a.x); }
    if (det.y>=0.0) { t = min(t,mid-(b.y+sqrt(det.y))/a.y); }
    return t;
}

vec2 trace(vec3 eye, vec3 ray, float limit) {
    vec2 hit = vec2(limit,0.0);
    float wall = (13.78-(2.0*step(0.0,ray.x)-1.0)*eye.x)/max(0.000001,abs(ray.x));
    if (wall<hit.x) { hit = vec2(wall,3.0); }
    float roof = roofTrace(eye,ray,hit.x);
    if (roof<hit.x) { hit = vec2(roof,2.0); }
    float iron = braceTrace(eye,ray,hit.x);
    if (iron<hit.x) { hit = vec2(iron,4.0); }
    float stem = columnTrace(eye,ray,hit.x);
    if (stem<hit.x) { hit = vec2(stem,1.0); }
    return hit;
}

vec3 vaultNormal(vec3 p) {
    vec3 e = vec3(0.002,0.0,0.0);
    float a = vault(p);
    return normalize(vec3(vault(p+e.xyy),vault(p+e.yxy),vault(p+e.yyx))-vec3(a-0.00000012));
}

// Proconnesian marble. Veins, losses on the arrises and granular inclusions
// share a world-stable chart across the torus and the fluted shaft.
vec3 marble(vec3 p, vec3 ray, float distanceToEye) {
    vec2 d = localColumn(p.xz);
    vec3 q = vec3(d.x,p.y,d.y);
    float seed = stoneVariation(p.xz-d);
    float wear = smoothstep(0.15,0.79,seed);
    float size = min(0.010,0.0012+0.00023*distanceToEye);
    float carved = smoothstep(4.17,4.36,p.y)*(1.0-smoothstep(4.91,4.99,p.y));
    // The column is asked on both sides of each axis for its slope, then for the
    // contact of the light and once more under the carving, by one call. Direct3D
    // would write out a loop whose length it knows.
    vec3 rise = vec3(0.0);
    vec3 normal = vec3(0.0,1.0,0.0);
    float contact = 0.0;
    float overhang = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<8; i++) {
        if (i==7 && carved<=0.0) { break; }
        vec3 at = q;
        if (i==0) { at.x += size; }
        if (i==1) { at.x -= size; }
        if (i==2) { at.y += size; }
        if (i==3) { at.y -= size; }
        if (i==4) { at.z += size; }
        if (i==5) { at.z -= size; }
        if (i==6) { at = q+normal*0.068; }
        if (i==7) { at = q+vec3(0.0,-0.086,0.0)+normal*0.051; }
        float gap = column(at,wear);
        if (i==0) { rise.x = gap; }
        if (i==1) { rise.x -= gap; }
        if (i==2) { rise.y = gap; }
        if (i==3) { rise.y -= gap; }
        if (i==4) { rise.z = gap; }
        if (i==5) {
            rise.z -= gap;
            normal = normalize(rise+vec3(0.00000012));
        }
        if (i==6) { contact = sat(gap*16.0); }
        if (i==7) { overhang = sat(gap*19.5); }
    }
    vec2 uv = vec2(q.x+0.57*q.z,q.y+0.69*q.z)+seed*vec2(5.7,13.1);
    float v = fbm4(uv*vec2(3.7,1.43));
    float grain = noise2(uv*38.0);
    float fine = noise2(uv*115.0);
    float stripe = abs(sin(7.4*uv.x+v*9.2+1.71*uv.y+grain*0.33));
    float stain = smoothstep(0.33,0.73,v+0.11*grain-0.08*fine);
    vec3 stone = mix(vec3(0.43,0.39,0.34),vec3(0.508,0.507,0.522),seed);
    stone *= 1.0-patina*(0.48*stain+0.38*exp(-10.0*stripe));
    float erosion = smoothstep(0.28,0.72,grain*0.74+fine*0.26);
    float etch = smoothstep(0.03,0.41,v);
    float wet = 1.0-smoothstep(0.05,0.57,p.y);
    float crag = sat(0.27+0.66*seed+0.35*patina);
    stone *= (0.96-0.67*wet)*(0.82+0.29*etch+crag*(0.53*(erosion-0.5)+0.56*(fine-0.5)));
    vec3 chipped = vec3(grain-0.5,fine-0.5,erosion-0.5);
    vec3 n = normalize(normal+chipped*(0.27+0.391*crag)*(1.0-smoothstep(17.0,42.0,distanceToEye)));
    float up = 0.23+1.19*sat(uplights);
    float fade = 1.0-0.81*smoothstep(2.5,13.5,abs(p.x));
    float lobe = 0.82+0.18*seed;
    float side = 1.0-2.0*step(0.0,p.x);
    vec3 offset = vec3(side*0.291,0.171,-0.554)-q;
    float r2 = dot(offset,offset);
    vec3 light = offset/max(0.002,sqrt(r2));
    float gate = smoothstep(-0.25,0.61,-light.y);
    float cosI = dot(n,light);
    float face = sat(0.22+0.78*dot(normal,normalize(vec3(side*0.3,-0.04,-0.76))));
    float shadow = 0.21+0.79*contact;
    float a = bearing(q.xz);
    float trough = sat(0.5-0.5*cos(20.0*a));
    float recessed = smoothstep(0.1,0.96,trough)*smoothstep(0.39,0.47,p.y)*(1.0-smoothstep(4.16,4.26,p.y));
    shadow *= 1.0-0.59*recessed*(0.28+0.72*wear);
    float normalLight = 0.041+0.629*sat(cosI)+0.227*face;
    float radiant = up*lobe*gate*normalLight*fade/(0.40+0.897*r2);
    vec3 lightCol = vec3(2.09,1.158,0.476)*radiant;
    float bounce = (0.49+0.51*sat(-n.y))*fade;
    vec3 ambience = vec3(0.067,0.069,0.085)*(0.47+0.53*fade);
    ambience += vec3(0.194,0.143,0.105)*up*bounce*sat(0.5-0.5*dot(ray,n));
    float glint = pow(sat(dot(n,normalize(light-ray+vec3(0.000001)))),22.0);
    float neck = 1.0-0.39*exp(-sq((p.y-4.891)*12.4));
    float lamp = exp(-sq(length(q.xz-vec2(side*0.25,-0.408))*17.0))*smoothstep(0.066,0.175,p.y)*(1.0-smoothstep(0.176,0.229,p.y));
    vec3 col = stone*(lightCol+ambience*(1.0+0.76*carved*(0.37+sat(-n.y))))*shadow*neck;
    float chisel = contact*(0.24+0.76*overhang);
    col += carved*stone*vec3(0.537,0.354,0.217)*chisel*sat(-normal.y+0.17)*up*fade;
    col += vec3(0.84,0.63,0.34)*radiant*glint*(0.23+wet);
    return col+vec3(1.42,0.89,0.369)*lamp*up;
}

// The nearer barrel determines the tangent of the intrados. Bond lengths
// are commensurate with the bay so alternate courses meet at the crown.
vec3 brick(vec3 p, float dist, bool wall) {
    vec2 cell = bay(p.xz);
    vec2 d = abs(cell);
    float useX = step(d.x,d.y);
    float arc = mix(cell.y,cell.x,useX);
    float run = mix(p.x,p.z,useX);
    float h = max(0.0,p.y-SPRING);
    float angle = bearing(vec2(arc,h));
    float row = angle*15.2788745;
    float along = run*3.5;
    float stitch = 2.0-max(d.x,d.y);
    float rib = 1.0-smoothstep(0.17,0.218,stitch);
    float ridge = 1.0-smoothstep(0.02,0.22,abs(d.x-d.y));
    vec3 n = vec3(1.0-2.0*step(0.0,p.x),0.0,0.0);
    if (wall) {
        row = p.y*10.0;
        along = p.z*3.5;
        rib = 0.0;
        ridge = 0.0;
    } else {
        n = vaultNormal(p);
        if (rib>0.5) { row = angle*21.645072; along = run*2.0+0.5; }
    }
    vec2 course = vec2(along+0.5*wrapMod(floor(row),2.0),row);
    vec2 grout = abs(fract(course)-vec2(0.5));
    float coursePeriod = 84.0;
    if (rib>0.5) { coursePeriod = PERIOD_Z*2.0; }
    vec2 code = vec2(wrapMod(floor(course.x),coursePeriod),floor(course.y));
    float hue = hash21(ivec2(code));
    float aa = clamp(dist*0.006,0.031,0.22);
    float channel = max(grout.x-0.462,grout.y-0.408);
    float mortar = smoothstep(-aa,aa,channel);
    float lip = exp(-sq((channel+0.072)*14.6));
    float damp = fbm3Z(vec2((p.x+p.y)*1.45,p.z*0.75),18.0);
    float soot = noise2Z(vec2(p.x*5.2+p.y*3.8,p.z*3.5),84.0);
    float pits = noise2Z(vec2(p.x*47.0+p.y*50.0,p.z*43.5),1044.0);
    vec3 base = mix(vec3(0.172,0.075,0.042),vec3(0.376,0.219,0.145),hue);
    base *= 0.59+0.33*damp+0.29*soot;
    base = mix(base,vec3(0.062,0.044,0.036),mortar*0.93);
    base += vec3(0.086,0.048,0.023)*lip*step(0.5,fract(course.y));
    base = mix(base,vec3(0.42,0.37,0.321),patina*smoothstep(0.54,0.829,damp+0.15*soot)*0.77);
    base *= 0.76+0.46*pits;
    float fade = 1.0-0.73*smoothstep(3.5,13.8,abs(p.x));
    float shade = (0.39+0.61*sat(-n.y))*(1.0-0.34*ridge)*(0.78+0.22*rib);
    shade *= 1.0-0.64*exp(-sq((stitch-0.23)*18.6));
    if (wall) {
        float alcove = length(vec2(cell.y,max(0.0,p.y-3.59)));
        shade *= 0.42+0.69*smoothstep(1.29,1.37,alcove);
        shade += 0.14*exp(-sq((alcove-1.42)*22.0));
    }
    if (wall) { shade *= 1.37*(0.67+1.33*smoothstep(0.15,2.44,p.y)); }
    return base*(vec3(0.363,0.289,0.209)*shade*fade*(0.44+uplights)+vec3(0.021,0.019,0.021));
}

vec3 gallery(vec3 eye, vec3 ray, vec2 hit) {
    vec3 p = eye+ray*hit.x;
    vec3 color = vec3(0.009,0.006,0.005);
    if (hit.y==1.0) {
        color = marble(p,ray,hit.x*rigFov());
    } else if (hit.y>=2.0 && hit.y<3.5) {
        color = brick(p,hit.x*rigFov(),hit.y>2.5);
    } else if (hit.y>3.5) {
        float rim = smoothstep(0.0,0.016,abs(p.y-4.992));
        color = vec3(0.011,0.006,0.004)+vec3(0.043,0.021,0.009)*rim;
    }
    float haze = 1.0-exp(-max(0.0,hit.x-1.5)*(0.015+0.022*mist));
    vec3 air = vec3(0.054,0.039,0.033)*(0.34+0.66*uplights);
    float endMist = smoothstep(41.0,61.0,hit.x);
    vec3 breach = vec3(0.055,0.055,0.068)*exp(-0.046*dot(p.xy,p.xy));
    float farGate = length(vec2(p.x,max(0.0,p.y-1.47)));
    float aperture = (1.0-smoothstep(0.41,0.62,farGate))*smoothstep(0.0,0.65,p.y);
    vec3 recess = vec3(0.013,0.008,0.005)+breach+vec3(0.064,0.091,0.123)*aperture;
    return mix(mix(color,air,haze*0.76),recess,endMist);
}

// Intersect the moving surface before launching the reflected ray. Circular
// wave trains die out before crossing into the next column's domain.
float level(vec2 p, float t) {
    vec2 c = localColumn(p);
    float r = length(c);
    float wake = cos(r*21.0-2.0*t)*exp(-0.84*r)*(1.0-smoothstep(1.28,1.98,r));
    float a = sin(p.x*3.91+p.y*(TAU/3.0)+t+0.47*sin(4.0*p.x-2.0*t));
    float b = sin(-8.65*p.x+p.y*(TAU*23.0/24.0)-3.0*t+0.82*a);
    float h = noise2Z(vec2(p.x*6.0+0.31*sin(t),p.y*7.25-0.32*cos(t)),174.0)-0.5;
    return (0.14+1.02*sat(ripples))*(0.00065*a+0.00039*b+0.000715*h+0.00138*wake);
}

float poolTrace(vec3 eye, vec3 ray, float limit, float t) {
    if (ray.y>=-0.0001) { return limit; }
    float u = -eye.y/ray.y;
    if (u>limit+0.44) { return limit; }
    for (int i = 0; i<4; i++) {
        u = (level(eye.xz+ray.xz*u,t)-eye.y)/ray.y;
    }
    return min(limit,u);
}

// The normal of the moving surface, from the levels on both sides of each axis.
vec3 poolNormal(vec3 p, float t) {
    vec2 rise = vec2(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<4; i++) {
        vec2 e = vec2(0.011,0.0);
        if (i>1) { e = vec2(0.0,0.011); }
        float side = 1.0;
        if (i==1 || i==3) { side = -1.0; }
        float h = side*level(p.xz-side*e,t);
        if (i<2) { rise.x += h; } else { rise.y += h; }
    }
    return normalize(vec3(rise.x,0.022,rise.y));
}

// Integrate a low, broken veil of vapor along the visible ray.
vec3 airLight(vec3 eye, vec3 ray, float depth, float t) {
    vec3 sum = vec3(0.0);
    for (int i = 0; i<10; i++) {
        float a = 2.1*float(i);
        float width = clamp(depth-a,0.0,2.1);
        if (width<=0.0) { break; }
        vec3 p = eye+ray*(a+width*0.5);
        if (p.y>2.37) { continue; }
        float haze = exp(-sq((p.y-0.59)*1.73));
        float vapor = noise2Z(vec2(p.x*0.52+0.27*sin(t),p.z*0.375+0.16*cos(t)),9.0);
        vec2 d = localColumn(p.xz);
        float lamp = 0.095+0.83*exp(-1.44*dot(d,d));
        sum += vec3(0.098,0.063,0.042)*haze*width*lamp*sq(vapor)*mist*uplights;
    }
    return sum;
}

vec4 draw(vec2 uv) {
    vec2 res = max(resolution,vec2(1.0));
    vec2 film = (uv-vec2(0.5))*res/min(res.y,res.x*1.24);
    float t = TAU*fract(time);
    float sway = (sat(drift)-0.5)*1.15+0.085*sin(t);
    float altY = 1.435+(sat(altitude)-0.5)*0.85+0.024*cos(2.0*t);
    vec3 eye = vec3(sway,altY,fract(travel)*PERIOD_Z-1.31);
    vec3 fwd = normalize(vec3(-sway*0.78,0.354-0.37*(altitude-0.5),12.0));
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    vec3 ray = normalize(fwd*0.659+right*film.x+up*(film.y+0.079));
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,4.0);
        ray = rigDirection(normalize(fwd*0.659+rigFov()*(right*film.x+up*(film.y+0.079))),right,up,fwd);
        eye.z = wrapMod(eye.z,PERIOD_Z);
        float entry = hallEntry(eye,ray);
        if (entry<0.0) { return vec4(0.011,0.007,0.005,1.0); }
        eye += ray*entry;
        eye.z = wrapMod(eye.z,PERIOD_Z);
    }
    float waterDepth = poolTrace(eye,ray,61.0,t);
    // First the view, then from the water what it mirrors. One call traces both, and
    // one shades what is seen last.
    vec3 start = eye;
    vec3 way = ray;
    vec2 hit = vec2(0.0);
    float limit = waterDepth;
    float depth = 0.0;
    float fresnel = 0.0;
    bool pool = false;
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        if (i==1) {
            pool = hit.y==0.0 && waterDepth<61.0;
            if (!pool) { break; }
            vec3 p = eye+ray*waterDepth;
            vec3 normal = poolNormal(p,t);
            vec3 bounce = reflect(ray,normal);
            bounce.y = max(0.004,bounce.y);
            bounce = normalize(bounce);
            fresnel = 0.046+0.794*pow(1.0-sat(dot(normal,-ray)),4.14);
            start = p+bounce*0.001;
            way = bounce;
            limit = 61.0;
        }
        hit = trace(start,way,limit);
        if (i==0) { depth = hit.x; }
    }
    vec3 color = gallery(start,way,hit);
    if (pool) { color = mix(vec3(0.0052,0.004,0.0032),color*vec3(0.836,0.81,0.782),fresnel); }
    color += airLight(eye,ray,depth,t);
    return vec4(max(color,vec3(0.0)),1.0);
}

void main() { fragColor = draw(v_texCoord); }
