// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    subsurface: f32,
    glaze: f32,
    spindrift: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var iceTex: texture_2d<f32>;
@group(0) @binding(2) var edgeTex: texture_2d<f32>;
@group(0) @binding(3) var domeTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn turn(p: vec2f, a: f32) -> vec2f { return p * cos(a) + vec2f(-p.y, p.x) * sin(a); }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    var a: f32 = hashCell(vec2i(i));
    var b: f32 = hashCell(vec2i(i + vec2f(1.0, 0.0)));
    var c: f32 = hashCell(vec2i(i + vec2f(0.0, 1.0)));
    var d: f32 = hashCell(vec2i(i + vec2f(1.0, 1.0)));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), f.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), f.x),
        f.y
    );
}

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.50;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2f(1.62 * p.x - 1.22 * p.y, 1.22 * p.x + 1.62 * p.y) + vec2f(7.13, 4.29);
        a *= 0.50;
    }
    return v;
}

// Periodic Voronoi conchoidal meltwater scallop field: x = cup depth, y = sharp cusp ridge distance
fn scallopCellZ(p: vec2f, repY: f32) -> vec2f {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var d1: f32 = 4.0;
    var d2: f32 = 4.0;
    for (var dy: i32 = -1; dy <= 1; dy++) {
        for (var dx: i32 = -1; dx <= 1; dx++) {
            var g: vec2f = vec2f(f32(dx), f32(dy));
            var cy: f32 = wrapMod(i.y + g.y, repY);
            var id: vec2f = vec2f(i.x + g.x, cy);
            var o: vec2f = vec2f(hashCell(vec2i(id)), hashCell(vec2i(id + vec2f(17.0, 41.0))));
            var r: vec2f = g + vec2f(0.16) + 0.68 * o - f;
            var d: f32 = dot(r, r);
            if (d < d1) {
                d2 = d1;
                d1 = d;
            } else {
                d2 = min(d2, d);
            }
        }
    }
    return vec2f(sqrt(d1), sqrt(d2) - sqrt(d1));
}

fn caveCenterX(pz: f32) -> f32 {
    var a: f32 = pz * (TAU / PERIOD_Z);
    return 1.19*sin(2.0*a-0.73)+0.671*cos(a+0.13)-2.91*exp(5.4*(cos(a-3.36)-1.0))+0.81*exp(9.4*(cos(a-4.61)-1.0));
}
fn bell(x: f32) -> f32 { return exp(-x*x); }

fn grid(p: vec3f) -> vec3f {
    return vec3f(clamp(p.x*(384.0/16.0)+192.0,0.0,382.999),
                clamp(p.y*48.0,0.0,382.999),wrapMod(p.z*(768.0/24.0),768.0));
}
fn nextZ(q: vec2i) -> vec2i { return vec2i(q.x,(q.y+1)%768); }
fn fieldPair(u: vec3f) -> vec4f {
    var a: vec2i = vec2i(u.yz);
    var b: vec2i = vec2i(u.xz);
    return vec4f(textureLoad(iceTex,a,0).xy,textureLoad(iceTex,b,0).zw);
}
fn shape(p: vec3f) -> vec4f {
    var q: vec3f = grid(p);
    var f: vec3f = fract(q);
    var a: vec2i = vec2i(q.yz);
    var b: vec2i = vec2i(q.xz);
    var c: vec2i = nextZ(a);
    var d: vec2i = nextZ(b);
    var u: vec2i = vec2i(1,0);
    var v: vec2f = mix(mix(textureLoad(iceTex,a,0).xy,textureLoad(iceTex,a+u,0).xy,f.y),
                 mix(textureLoad(iceTex,c,0).xy,textureLoad(iceTex,c+u,0).xy,f.y),f.z);
    var h: vec2f = mix(mix(textureLoad(iceTex,b,0).zw,textureLoad(iceTex,b+u,0).zw,f.x),
                 mix(textureLoad(iceTex,d,0).zw,textureLoad(iceTex,d+u,0).zw,f.x),f.z);
    return vec4f(v,h);
}
fn mapGlacier(p: vec3f) -> f32 {
    var h: vec4f = shape(p);
    return max(p.y-h.w,min(min(p.x-h.x,h.y-p.x),h.z-p.y));
}
fn iceNormal(p: vec3f) -> vec3f {
    var e: f32 = 0.0107;
    var k: vec3f = vec3f(1.0,-1.0,-1.0);
    return normalize(k*mapGlacier(p+k*e)+k.yxy*mapGlacier(p+k.yxy*e)
                    +k.yyx*mapGlacier(p+k.yyx*e)+k.xxx*mapGlacier(p+k.xxx*e));
}
fn clearOfIce(p: vec3f, q: vec3f, h: vec4f) -> bool {
    return (max(p.y,q.y) < h.z && min(p.x,q.x) > h.x && max(p.x,q.x) < h.y) || min(p.y,q.y) > h.w;
}
fn least(x: vec3f) -> f32 { return min(x.x,min(x.y,x.z)); }

// A solid interval starts either inside the cell, at one of the three
// inward faces, or at the cap. Only roots with negative slope enter.
fn entry(a: f32, b: f32, c: f32) -> f32 {
    var d: f32 = b*b-4.0*a*c;
    if (d < 0.0) { return 1000.0; }
    var s: f32 = sqrt(d);
    if (b < 0.0) { return (2.0*c)/(s-b); }
    if (a >= 0.0) { return 1000.0; }
    return (-b-s)/(2.0*a);
}
fn trace(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var v: vec3f = ray*vec3f(384.0/16.0,48.0,768.0/24.0);
    var side: vec3f = step(vec3f(0.0),v);
    var inv: vec3f = vec3f(1.0)/max(abs(v),vec3f(0.000001));
    var hop: f32 = least(inv)*24.0;
    var d: f32 = 0.00021;
    for (var i: i32 = 0; i < 820; i++) {
        var p: vec3f = eye+d*ray;
        if (d > limit || p.y > 7.42 || p.y < 0.0 || abs(p.x) > 7.91) { break; }
        var q: vec3f = grid(p);
        // A neighbourhood about the midpoint bounds both halves of the hop.
        var mid: vec3f = grid(p+ray*(0.5*hop))*0.25;
        var dome: vec4f = vec4f(textureLoad(domeTex,vec2i(mid.yz),0).xy,textureLoad(domeTex,vec2i(mid.xz),0).zw);
        if (clearOfIce(p,p+ray*hop,dome)) { d += hop; continue; }
        var tile: vec3f = q*0.25;
        var ia: vec2i = vec2i(tile.yz);
        var ib: vec2i = vec2i(tile.xz);
        var edge: vec4f = vec4f(textureLoad(edgeTex,ia,0).xy,textureLoad(edgeTex,ib,0).zw);
        var gap: f32 = least(abs(side-fract(tile))*inv)*4.0;
        if (clearOfIce(p,p+ray*gap,edge)) { d += gap+0.000005; continue; }
        var f: vec3f = fract(q);
        var span: f32 = least(abs(side-f)*inv);
        var cell: vec3f = floor(q);
        var row: vec3f = vec3f(cell.xy,wrapMod(cell.z+1.0,768.0));
        var across: vec3f = vec3f(1.0,1.0,0.0);
        var h: vec4f = fieldPair(cell);
        var ex: vec4f = fieldPair(cell+across)-h;
        var ez: vec4f = fieldPair(row)-h;
        var twist: vec4f = fieldPair(row+across)-h-ex-ez;
        var flip: vec4f = vec4f(-1.0,1.0,1.0,-1.0);
        var c: vec4f = flip*(h-p.xxyy+f.yyxx*ex+f.z*(ez+twist*f.yyxx));
        if (least(c.xyz) <= 0.0 && c.w <= 0.0) { return d; }
        var b: vec4f = flip*(v.yyxx*ex+v.z*ez+(f.z*v.yyxx+v.z*f.yyxx)*twist-ray.xxyy);
        var a: vec4f = flip*twist*v.z*v.yyxx;
        var nearest: f32 = 1000.0;
        for (var j: i32 = 0; j < 3; j++) {
            var k: f32 = entry(a[j],b[j],c[j]);
            if (k >= 0.0 && k <= span && c.w+k*(b.w+k*a.w) <= 0.0) { nearest = min(nearest,k); }
        }
        var k: f32 = entry(a.w,b.w,c.w);
        if (k >= 0.0 && k <= span && least(c.xyz+k*(b.xyz+k*a.xyz)) <= 0.0) { nearest = min(nearest,k); }
        if (nearest < 999.0) { return min(d+nearest,limit); }
        d += span+0.000005;
    }
    return limit;
}
fn rowZ(line: f32) -> f32 {
    return 0.75*(line+0.5)+0.243*(hashCell(vec2i(vec2f(wrapMod(line,32.0),711.0)))-0.5);
}
// Enclose the root disc by whole cells. Each signed constraint at a
// fixed height is bilinear in xz and reaches its extrema at vertices.
// Require the entire footprint inside one wall or the underside.
fn embedded(p: vec3f) -> bool {
    var rate: vec2f = vec2f(24.0,768.0/24.0);
    var lo: vec2f = floor((p.xz-vec2f(0.026))*rate);
    var hi: vec2f = ceil((p.xz+vec2f(0.026))*rate);
    var high: vec4f = vec4f(-100.0);
    for (var j: i32 = 0; j <= 3; j++) {
        for (var i: i32 = 0; i <= 3; i++) {
            var corner: vec2f = lo+vec2f(f32(i),f32(j));
            if (corner.x > hi.x || corner.y > hi.y) { continue; }
            var q: vec2f = corner/rate;
            var h: vec4f = shape(vec3f(q.x,p.y,q.y));
            high = max(high,vec4f(q.x-h.x,h.y-q.x,h.z-p.y,p.y-h.w));
        }
    }
    return max(least(high.xyz),high.w) < -0.008;
}

// Cast upwards from the channel. Roots only grow on overhangs.
fn draw(px: vec2f) -> vec4f {
    var z: f32 = rowZ(floor(px.y));
    var id: vec2f = floor(px);
    var roll: f32 = hashCell(vec2i(id+vec2f(17.0,43.0)));
    var x: f32 = (px.x-64.0)*0.066+(roll-0.5)*0.031;
    var wet: f32 = noise2Z(vec2f(x*1.86,z*1.5),36.0);
    var seed: f32 = hashCell(vec2i(id+vec2f(73.0,119.0)));
    if (seed+0.48*wet < 0.601) { return vec4f(0.0); }
    var base: vec3f = vec3f(x,0.23,z);
    var h: f32 = 0.23+trace(base,vec3f(0.0,1.0,0.0),7.2);
    if (h < 1.24 || h > 5.83) { return vec4f(0.0); }
    var roof: vec3f = vec3f(x,h+0.214,z);
    if (iceNormal(vec3f(x,h,z)).y > -0.32 || !embedded(roof)) { return vec4f(0.0); }
    var outer: f32 = smoothstep(0.27,1.66,abs(x-caveCenterX(z)));
    var dz: f32 = abs(wrapMod(z-7.72+6.0,12.0)-6.0);
    var rim: f32 = smoothstep(0.86,1.45,dz)*(1.0-smoothstep(1.73,2.77,dz));
    var cornice: f32 = max(rim,smoothstep(2.23,3.28,h));
    var veil: f32 = noise2Z(vec2f(x*1.17+47.0,z*0.75),18.0);
    if (wet*0.33+seed*0.24+0.43*veil < 0.943-0.327*outer-0.219*cornice) { return vec4f(0.0); }
    var reach: f32 = 0.094+(0.36+0.67*outer)*sq(seed)*(0.23+wet)+0.16*roll;
    var safe: f32 = mix(1.367,0.38,smoothstep(0.58,1.43,abs(x-caveCenterX(z))));
    var tip: f32 = max(h-reach,safe);
    if (tip > h-0.141) { return vec4f(0.0); }
    var width: f32 = (0.009+0.007*wet+0.009*seed)*(0.73+0.27*roll);
    return vec4f(x,roof.y,tip,width/(roof.y-tip));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
