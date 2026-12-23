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
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
vec2 turn(vec2 p, float a) { return p * cos(a) + vec2(-p.y, p.x) * sin(a); }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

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
float mapGlacier(vec3 p) {
    vec4 h = shape(p);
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
    for (int i = 0; i < 820; i++) {
        vec3 p = eye+d*ray;
        if (d > limit || p.y > 7.42 || p.y < 0.0 || abs(p.x) > 7.91) { break; }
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
// Enclose the root disc by whole cells. Each signed constraint at a
// fixed height is bilinear in xz and reaches its extrema at vertices.
// Require the entire footprint inside one wall or the underside.
bool embedded(vec3 p) {
    vec2 rate = vec2(24.0,768.0/24.0);
    vec2 lo = floor((p.xz-vec2(0.026))*rate);
    vec2 hi = ceil((p.xz+vec2(0.026))*rate);
    vec4 high = vec4(-100.0);
    for (int j = 0; j <= 3; j++) {
        for (int i = 0; i <= 3; i++) {
            vec2 corner = lo+vec2(float(i),float(j));
            if (corner.x > hi.x || corner.y > hi.y) { continue; }
            vec2 q = corner/rate;
            vec4 h = shape(vec3(q.x,p.y,q.y));
            high = max(high,vec4(q.x-h.x,h.y-q.x,h.z-p.y,p.y-h.w));
        }
    }
    return max(least(high.xyz),high.w) < -0.008;
}

// Cast upwards from the channel. Roots only grow on overhangs.
vec4 draw(vec2 px) {
    float z = rowZ(floor(px.y));
    vec2 id = floor(px);
    float roll = hashCell(ivec2(id+vec2(17.0,43.0)));
    float x = (px.x-64.0)*0.066+(roll-0.5)*0.031;
    float wet = noise2Z(vec2(x*1.86,z*1.5),36.0);
    float seed = hashCell(ivec2(id+vec2(73.0,119.0)));
    if (seed+0.48*wet < 0.601) { return vec4(0.0); }
    vec3 base = vec3(x,0.23,z);
    float h = 0.23+trace(base,vec3(0.0,1.0,0.0),7.2);
    if (h < 1.24 || h > 5.83) { return vec4(0.0); }
    vec3 roof = vec3(x,h+0.214,z);
    if (iceNormal(vec3(x,h,z)).y > -0.32 || !embedded(roof)) { return vec4(0.0); }
    float outer = smoothstep(0.27,1.66,abs(x-caveCenterX(z)));
    float dz = abs(wrapMod(z-7.72+6.0,12.0)-6.0);
    float rim = smoothstep(0.86,1.45,dz)*(1.0-smoothstep(1.73,2.77,dz));
    float cornice = max(rim,smoothstep(2.23,3.28,h));
    float veil = noise2Z(vec2(x*1.17+47.0,z*0.75),18.0);
    if (wet*0.33+seed*0.24+0.43*veil < 0.943-0.327*outer-0.219*cornice) { return vec4(0.0); }
    float reach = 0.094+(0.36+0.67*outer)*sq(seed)*(0.23+wet)+0.16*roll;
    float safe = mix(1.367,0.38,smoothstep(0.58,1.43,abs(x-caveCenterX(z))));
    float tip = max(h-reach,safe);
    if (tip > h-0.141) { return vec4(0.0); }
    float width = (0.009+0.007*wet+0.009*seed)*(0.73+0.27*roll);
    return vec4(x,roof.y,tip,width/(roof.y-tip));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
