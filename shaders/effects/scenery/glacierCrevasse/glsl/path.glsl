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
uniform float subsurface;
uniform float glaze;
uniform float spindrift;
uniform float motes;
uniform float focus;
uniform sampler2D iceTex;
uniform sampler2D edgeTex;
uniform sampler2D domeTex;
uniform sampler2D dripTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
vec2 turn(vec2 p, float a) { return p * cos(a) + vec2(-p.y, p.x) * sin(a); }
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

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    float a = hashCell(ivec2(i));
    float b = hashCell(ivec2(i + vec2(1.0, 0.0)));
    float c = hashCell(ivec2(i + vec2(0.0, 1.0)));
    float d = hashCell(ivec2(i + vec2(1.0, 1.0)));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), f.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), f.x),
        f.y
    );
}

float fbm4(vec2 q) {
    vec2 p = q;
    float a = 0.50;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2(1.62 * p.x - 1.22 * p.y, 1.22 * p.x + 1.62 * p.y) + vec2(7.13, 4.29);
        a *= 0.50;
    }
    return v;
}

// Periodic Voronoi conchoidal meltwater scallop field: x = cup depth, y = sharp cusp ridge distance
vec2 scallopCellZ(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    float d1 = 4.0;
    float d2 = 4.0;
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            vec2 g = vec2(float(dx), float(dy));
            float cy = wrapMod(i.y + g.y, repY);
            vec2 id = vec2(i.x + g.x, cy);
            vec2 o = vec2(hashCell(ivec2(id)), hashCell(ivec2(id + vec2(17.0, 41.0))));
            vec2 r = g + vec2(0.16) + 0.68 * o - f;
            float d = dot(r, r);
            if (d < d1) {
                d2 = d1;
                d1 = d;
            } else {
                d2 = min(d2, d);
            }
        }
    }
    return vec2(sqrt(d1), sqrt(d2) - sqrt(d1));
}

float caveCenterX(float pz) {
    float a = pz * (TAU / PERIOD_Z);
    return 1.19*sin(2.0*a-0.73)+0.671*cos(a+0.13)-2.91*exp(5.4*(cos(a-3.36)-1.0))+0.81*exp(9.4*(cos(a-4.61)-1.0));
}
float bell(float x) { return exp(-x*x); }

vec3 camera(float t) {
    float bob = 0.033*sin(2.0*t+0.3);
    float z = 1.71+24.0*fract(time)+1.85*(approach-0.5);
    float x = caveCenterX(z)+0.83*(travel-0.5);
    return vec3(x,0.748+0.57*(altitude-0.5)+bob,z+24.0);
}

vec3 viewRay(vec2 uv, float t) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    float z = 1.71+24.0*fract(time)+1.85*(approach-0.5);
    float lift = 0.25+0.073*(altitude-0.5)+0.017*cos(2.0*t);
    float yaw = (caveCenterX(z+7.61)-caveCenterX(z))/7.61-0.087*(travel-0.5);
    vec2 yz = turn(vec2(film.y,0.791),-lift);
    vec2 xz = turn(vec2(film.x,yz.y),-yaw);
    return normalize(vec3(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station(float t) {
    vec3 eye = camera(t);
    if (rigChanged()) {
        mat3 axes = level(viewRay(vec2(0.5),t));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],1.75);
    }
    return eye;
}
vec3 gaze(vec2 uv, float t) {
    if (!rigChanged()) { return viewRay(uv,t); }
    mat3 axes = level(viewRay(vec2(0.5),t));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5),t),axes[0],axes[1],axes[2]);
}

vec3 grid(vec3 p) {
    return vec3(clamp(p.x*(384.0/16.0)+192.0,0.0,382.999),
                clamp(p.y*48.0,0.0,382.999),wrapMod(p.z*(768.0/24.0),768.0));
}
ivec2 nextZ(ivec2 q) { return ivec2(q.x,(q.y+1)%768); }
vec4 fieldPair(vec3 u) {
    ivec2 a = ivec2(u.yz);
    ivec2 b = ivec2(u.xz);
    return vec4(texelFetch(iceTex,a,0).xy,texelFetch(iceTex,b,0).zw);
}
vec4 shape(vec3 p) {
    vec3 q = grid(p);
    vec3 f = fract(q);
    ivec2 a = ivec2(q.yz);
    ivec2 b = ivec2(q.xz);
    ivec2 c = nextZ(a);
    ivec2 d = nextZ(b);
    ivec2 u = ivec2(1,0);
    vec2 v = mix(mix(texelFetch(iceTex,a,0).xy,texelFetch(iceTex,a+u,0).xy,f.y),
                 mix(texelFetch(iceTex,c,0).xy,texelFetch(iceTex,c+u,0).xy,f.y),f.z);
    vec2 h = mix(mix(texelFetch(iceTex,b,0).zw,texelFetch(iceTex,b+u,0).zw,f.x),
                 mix(texelFetch(iceTex,d,0).zw,texelFetch(iceTex,d+u,0).zw,f.x),f.z);
    return vec4(v,h);
}
// Match the snow line at the lip of the measured ice, then roll it
// into longer drifts. The lengthwise frequencies close over the valley.
float snowCap(vec3 p) {
    float phaseZ = p.z*(TAU/PERIOD_Z);
    float shoulder = smoothstep(7.91,12.3,abs(p.x));
    float crest = 4.93+0.91*sin(0.57*p.x+phaseZ)+0.41*cos(p.x*1.37-3.0*phaseZ);
    crest += 0.81*noise2Z(p.xz*vec2(0.43,0.375),9.0);
    if (shoulder>=1.0) { return crest; }
    return mix(shape(p).w,crest,shoulder);
}

float rangeIce(vec3 eye) {
    return 54.0+max(0.0,eye.y-4.0)*2.8;
}

float mapGlacier(vec3 p) {
    vec4 h = shape(p);
    if (rigChanged() && abs(p.x)>7.91) { return p.y-snowCap(p); }
    return max(p.y-h.w,min(min(p.x-h.x,h.y-p.x),h.z-p.y));
}
vec3 iceNormal(vec3 p) {
    float e = 0.0107;
    vec3 k = vec3(1.0,-1.0,-1.0);
    return normalize(k*mapGlacier(p+k*e)+k.yxy*mapGlacier(p+k.yxy*e)
                    +k.yyx*mapGlacier(p+k.yyx*e)+k.xxx*mapGlacier(p+k.xxx*e));
}
bool clearOfIce(vec3 p, vec3 q, vec4 h) {
    return (max(p.y,q.y) < h.z && min(p.x,q.x) > h.x && max(p.x,q.x) < h.y) || min(p.y,q.y) > h.w;
}
float least(vec3 x) { return min(x.x,min(x.y,x.z)); }

// A solid interval starts either inside the cell, at one of the three
// inward faces, or at the cap. Only roots with negative slope enter.
float entry(float a, float b, float c) {
    float d = b*b-4.0*a*c;
    if (d < 0.0) { return 1000.0; }
    float s = sqrt(d);
    if (b < 0.0) { return (2.0*c)/(s-b); }
    if (a >= 0.0) { return 1000.0; }
    return (-b-s)/(2.0*a);
}
float trace(vec3 eye, vec3 ray, float limit) {
    vec3 v = ray*vec3(384.0/16.0,48.0,768.0/24.0);
    vec3 side = step(vec3(0.0),v);
    vec3 inv = vec3(1.0)/max(abs(v),vec3(0.000001));
    float hop = least(inv)*24.0;
    float d = 0.00021;
    // Enter the top of the height field before walking its cells.
    if (rigChanged() && eye.y>7.42) {
        if (ray.y>=0.0) { return limit; }
        d = max(d,(eye.y-7.42)/(-ray.y)+0.00001);
    }
    for (int i = 0; i < 820; i++) {
        vec3 p = eye+d*ray;
        if (d > limit || p.y > 7.421 || p.y < 0.0) { break; }
        if (abs(p.x)>7.91) {
            if (!rigChanged()) { break; }
            float gapSnow = p.y-snowCap(p);
            if (gapSnow<0.002) { return d; }
            float advance = max(0.001,gapSnow*0.29);
            if (p.x*ray.x<0.0) { advance = min(advance,(abs(p.x)-7.909)/abs(ray.x)); }
            d += advance;
            continue;
        }
        vec3 q = grid(p);
        // A neighbourhood about the midpoint bounds both halves of the hop.
        vec3 mid = grid(p+ray*(0.5*hop))*0.25;
        vec4 dome = vec4(texelFetch(domeTex,ivec2(mid.yz),0).xy,texelFetch(domeTex,ivec2(mid.xz),0).zw);
        if (clearOfIce(p,p+ray*hop,dome)) { d += hop; continue; }
        vec3 tile = q*0.25;
        ivec2 ia = ivec2(tile.yz);
        ivec2 ib = ivec2(tile.xz);
        vec4 edge = vec4(texelFetch(edgeTex,ia,0).xy,texelFetch(edgeTex,ib,0).zw);
        float gap = least(abs(side-fract(tile))*inv)*4.0;
        if (clearOfIce(p,p+ray*gap,edge)) { d += gap+0.000005; continue; }
        vec3 f = fract(q);
        float span = least(abs(side-f)*inv);
        vec3 cell = floor(q);
        vec3 row = vec3(cell.xy,wrapMod(cell.z+1.0,768.0));
        vec3 across = vec3(1.0,1.0,0.0);
        vec4 h = fieldPair(cell);
        vec4 ex = fieldPair(cell+across)-h;
        vec4 ez = fieldPair(row)-h;
        vec4 twist = fieldPair(row+across)-h-ex-ez;
        vec4 flip = vec4(-1.0,1.0,1.0,-1.0);
        vec4 c = flip*(h-p.xxyy+f.yyxx*ex+f.z*(ez+twist*f.yyxx));
        if (least(c.xyz) <= 0.0 && c.w <= 0.0) { return d; }
        vec4 b = flip*(v.yyxx*ex+v.z*ez+(f.z*v.yyxx+v.z*f.yyxx)*twist-ray.xxyy);
        vec4 a = flip*twist*v.z*v.yyxx;
        float nearest = 1000.0;
        for (int j = 0; j < 3; j++) {
            float k = entry(a[j],b[j],c[j]);
            if (k >= 0.0 && k <= span && c.w+k*(b.w+k*a.w) <= 0.0) { nearest = min(nearest,k); }
        }
        float k = entry(a.w,b.w,c.w);
        if (k >= 0.0 && k <= span && least(c.xyz+k*(b.xyz+k*a.xyz)) <= 0.0) { nearest = min(nearest,k); }
        if (nearest < 999.0) { return min(d+nearest,limit); }
        d += span+0.000005;
    }
    return limit;
}
float rowZ(float line) {
    return 0.75*(line+0.5)+0.243*(hashCell(ivec2(vec2(wrapMod(line,32.0),711.0)))-0.5);
}
// Scan only drips whose footprint overlaps the visible ray segment.
// Clip to the width of a row before projecting it onto the x axis.
// This also covers crosswise rays at the outside of steep turns.
vec4 icicles(vec3 eye, vec3 ray, float stop) {
    float best = stop;
    vec3 norm = vec3(0.0);
    float signZ = 2.0*step(0.0,ray.z)-1.0;
    float den = max(abs(ray.z),0.000001);
    float signX = 2.0*step(0.0,ray.x)-1.0;
    float invX = 1.0/max(0.000001,abs(ray.x));
    float start = floor((eye.z-0.026*signZ)/0.75);
    for (int j = 0; j < 74; j++) {
        float line = start+signZ*float(j);
        float z = rowZ(line);
        float dz = (z-eye.z)*signZ;
        if (dz-0.026 > best*den) { break; }
        if (dz+0.026 < 0.0) { continue; }
        float lo = max(0.0,(dz-0.026)/den);
        float hi = min(best,(dz+0.026)/den);
        vec3 a0 = eye+lo*ray;
        vec3 a1 = eye+hi*ray;
        if (max(a0.y,a1.y) < 0.37 || min(a0.y,a1.y) > 6.05) { continue; }
        int first = max(0,int(floor((min(a0.x,a1.x)-0.026)/0.066))+64);
        int last = min(127,int(floor((max(a0.x,a1.x)+0.026)/0.066))+64);
        int row = int(wrapMod(line,32.0));
        for (int ix = first; ix <= last; ix++) {
            vec4 h = texelFetch(dripTex,ivec2(ix,row),0);
            if (h.w <= 0.0 || max(a0.y,a1.y) < h.z || min(a0.y,a1.y) > h.y) { continue; }
            // A grazing ray can run along this row for metres. Solve
            // at the nearer edge of this drip to avoid cancellation.
            float begin = max(lo,((h.x-eye.x)*signX-0.026)*invX);
            vec3 p = (eye-vec3(h.x,h.z,z))+begin*ray;
            float r = sq(h.w);
            float a = dot(ray.xz,ray.xz)-r*sq(ray.y);
            float b = 2.0*(dot(ray.xz,p.xz)-ray.y*p.y*r);
            float c = dot(p.xz,p.xz)-r*sq(p.y);
            float root = entry(a,b,c);
            float hit = begin+root;
            vec3 q = p+root*ray;
            if (root < 0.0 || hit >= best || q.y <= 0.0 || q.y > h.y-h.z) { continue; }
            best = hit;
            float bead = 1.0+0.28*sin(q.y*36.0);
            norm = normalize(vec3(q.x,-q.y*r*bead,q.z));
        }
    }
    return vec4(norm,best);
}

vec3 waterNormal(vec3 p, vec3 ray, float t) {
    float x = abs(p.x-caveCenterX(p.z));
    float a = noise2Z(p.xz*1.25,30.0);
    float b = noise2Z(p.xz*4.25+vec2(a),102.0);
    float strata = noise2Z(p.xz*19.0+vec2(b),456.0);
    float edge = smoothstep(1.41,2.8,x+1.11*(a-0.53)+0.43*(b-0.51));
    float ripple = noise2Z(p.xz*11.0-vec2(0.213*sin(t),0.146*cos(t)),264.0);
    float roughness = 0.0018+0.007*(1.0-glaze)+0.013*edge;
    vec3 n = normalize(vec3(b+0.43*ripple-0.71,1.0/roughness,strata+0.43*a-0.71));
    return n;
}
vec3 waterRay(vec3 ray, vec3 n) {
    vec3 r = reflect(ray,n);
    return normalize(vec3(r.x,max(0.002,r.y),r.z));
}


// Trace on the full image first. A negative distance marks the
// reflected branch. The sign of drip depth carries its normal's z.
vec4 draw(vec2 uv) {
    float t = TAU*fract(time);
    vec3 eye = station(t);
    vec3 ray = gaze(uv,t);
    float floorT = eye.y/max(0.00001,-ray.y);
    float cut = 0.0;
    if (rigChanged() && (eye.y<=0.0 || mapGlacier(eye)<0.0)) {
        // Look through the back of the ice. Keep all depths measured
        // from the real eye so spray and reflections still line up.
        if (eye.y<=0.0) {
            if (ray.y<=0.0) { return vec4(0.0); }
            cut = (0.00043-eye.y)/ray.y;
            floorT = rangeIce(eye);
        }
        float endCut = min(rangeIce(eye),floorT);
        bool openRay = false;
        for (int i = 0; i < 196; i++) {
            if (cut>=endCut) { break; }
            vec3 sampleAt = eye+ray*cut;
            // Beyond the bore an outward ray with positive slope
            // must clear the bounded snow cap, even at the horizon.
            if (ray.y>0.0 && abs(sampleAt.x)>7.91 && sampleAt.x*ray.x>=0.0) {
                return vec4(endCut,endCut,0.0,0.0);
            }
            float gap = mapGlacier(sampleAt);
            if (gap>0.003) {
                // Once the cut reaches daylight through the cap the
                // ridges on its far side belong to the same ice mass.
                if (ray.y>0.0 && sampleAt.y>=snowCap(sampleAt)) {
                    return vec4(endCut,endCut,0.0,0.0);
                }
                openRay = true;
                break;
            }
            cut += clamp(-gap*0.21,0.009,0.59);
        }
        if (!openRay) {
            if (eye.y+endCut*ray.y>7.42) { return vec4(endCut,endCut,0.0,0.0); }
            return vec4(0.0);
        }
    }
    vec3 entryPoint = eye+ray*cut;
    float limit = min(rangeIce(eye),floorT);
    float span = trace(entryPoint,ray,limit-cut);
    vec4 ic = icicles(entryPoint,ray,span);
    float d = cut+span;
    if (span >= limit-cut) { d = limit; }
    if (ic.w >= span) { ic.w = d; } else { ic.w += cut; }
    if (d >= floorT && ic.w >= d && ray.y<0.0) {
        vec3 p = eye+ray*floorT;
        vec3 start = p+vec3(0.0,0.00043,0.0);
        vec3 bounce = waterRay(ray,waterNormal(p,ray,t));
        d = -trace(start,bounce,54.0);
        ic = icicles(start,bounce,-d);
    }
    float drip = ic.w;
    if (ic.z < 0.0) { drip = -drip; }
    return vec4(d,drip,ic.xy);
}

void main() { fragColor = draw(v_texCoord); }
