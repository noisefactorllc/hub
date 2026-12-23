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
@group(0) @binding(4) var dripTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn turn(p: vec2f, a: f32) -> vec2f { return p * cos(a) + vec2f(-p.y, p.x) * sin(a); }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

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

fn camera(t: f32) -> vec3f {
    var bob: f32 = 0.033*sin(2.0*t+0.3);
    var z: f32 = 1.71+24.0*fract(uniforms.time)+1.85*(uniforms.approach-0.5);
    var x: f32 = caveCenterX(z)+0.83*(uniforms.travel-0.5);
    return vec3f(x,0.748+0.57*(uniforms.altitude-0.5)+bob,z+24.0);
}

fn viewRay(uv: vec2f, t: f32) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    var z: f32 = 1.71+24.0*fract(uniforms.time)+1.85*(uniforms.approach-0.5);
    var lift: f32 = 0.25+0.073*(uniforms.altitude-0.5)+0.017*cos(2.0*t);
    var yaw: f32 = (caveCenterX(z+7.61)-caveCenterX(z))/7.61-0.087*(uniforms.travel-0.5);
    var yz: vec2f = turn(vec2f(film.y,0.791),-lift);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-yaw);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station(t: f32) -> vec3f {
    var eye: vec3f = camera(t);
    if (rigChanged()) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5),t));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],1.75);
    }
    return eye;
}

fn gaze(uv: vec2f, t: f32) -> vec3f {
    if (!rigChanged()) { return viewRay(uv,t); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5),t));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5),t),axes[0],axes[1],axes[2]);
}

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
// Match the snow line at the lip of the measured ice, then roll it
// into longer drifts. The lengthwise frequencies close over the valley.
fn snowCap(p: vec3f) -> f32 {
    var phaseZ: f32 = p.z*(TAU/PERIOD_Z);
    var shoulder: f32 = smoothstep(7.91,12.3,abs(p.x));
    var crest: f32 = 4.93+0.91*sin(0.57*p.x+phaseZ)+0.41*cos(p.x*1.37-3.0*phaseZ);
    crest += 0.81*noise2Z(p.xz*vec2f(0.43,0.375),9.0);
    if (shoulder>=1.0) { return crest; }
    return mix(shape(p).w,crest,shoulder);
}

fn rangeIce(eye: vec3f) -> f32 {
    return 54.0+max(0.0,eye.y-4.0)*2.8;
}

fn mapGlacier(p: vec3f) -> f32 {
    var h: vec4f = shape(p);
    if (rigChanged() && abs(p.x)>7.91) { return p.y-snowCap(p); }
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
    // Enter the top of the height field before walking its cells.
    if (rigChanged() && eye.y>7.42) {
        if (ray.y>=0.0) { return limit; }
        d = max(d,(eye.y-7.42)/(-ray.y)+0.00001);
    }
    for (var i: i32 = 0; i < 820; i++) {
        var p: vec3f = eye+d*ray;
        if (d > limit || p.y > 7.421 || p.y < 0.0) { break; }
        if (abs(p.x)>7.91) {
            if (!rigChanged()) { break; }
            var gapSnow: f32 = p.y-snowCap(p);
            if (gapSnow<0.002) { return d; }
            var advance: f32 = max(0.001,gapSnow*0.29);
            if (p.x*ray.x<0.0) { advance = min(advance,(abs(p.x)-7.909)/abs(ray.x)); }
            d += advance;
            continue;
        }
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
// Scan only drips whose footprint overlaps the visible ray segment.
// Clip to the width of a row before projecting it onto the x axis.
// This also covers crosswise rays at the outside of steep turns.
fn icicles(eye: vec3f, ray: vec3f, stop: f32) -> vec4f {
    var best: f32 = stop;
    var norm: vec3f = vec3f(0.0);
    var signZ: f32 = 2.0*step(0.0,ray.z)-1.0;
    var den: f32 = max(abs(ray.z),0.000001);
    var signX: f32 = 2.0*step(0.0,ray.x)-1.0;
    var invX: f32 = 1.0/max(0.000001,abs(ray.x));
    var start: f32 = floor((eye.z-0.026*signZ)/0.75);
    for (var j: i32 = 0; j < 74; j++) {
        var line: f32 = start+signZ*f32(j);
        var z: f32 = rowZ(line);
        var dz: f32 = (z-eye.z)*signZ;
        if (dz-0.026 > best*den) { break; }
        if (dz+0.026 < 0.0) { continue; }
        var lo: f32 = max(0.0,(dz-0.026)/den);
        var hi: f32 = min(best,(dz+0.026)/den);
        var a0: vec3f = eye+lo*ray;
        var a1: vec3f = eye+hi*ray;
        if (max(a0.y,a1.y) < 0.37 || min(a0.y,a1.y) > 6.05) { continue; }
        var first: i32 = max(0,i32(floor((min(a0.x,a1.x)-0.026)/0.066))+64);
        var last: i32 = min(127,i32(floor((max(a0.x,a1.x)+0.026)/0.066))+64);
        var row: i32 = i32(wrapMod(line,32.0));
        for (var ix: i32 = first; ix <= last; ix++) {
            var h: vec4f = textureLoad(dripTex,vec2i(ix,row),0);
            if (h.w <= 0.0 || max(a0.y,a1.y) < h.z || min(a0.y,a1.y) > h.y) { continue; }
            // A grazing ray can run along this row for metres. Solve
            // at the nearer edge of this drip to avoid cancellation.
            var begin: f32 = max(lo,((h.x-eye.x)*signX-0.026)*invX);
            var p: vec3f = (eye-vec3f(h.x,h.z,z))+begin*ray;
            var r: f32 = sq(h.w);
            var a: f32 = dot(ray.xz,ray.xz)-r*sq(ray.y);
            var b: f32 = 2.0*(dot(ray.xz,p.xz)-ray.y*p.y*r);
            var c: f32 = dot(p.xz,p.xz)-r*sq(p.y);
            var root: f32 = entry(a,b,c);
            var hit: f32 = begin+root;
            var q: vec3f = p+root*ray;
            if (root < 0.0 || hit >= best || q.y <= 0.0 || q.y > h.y-h.z) { continue; }
            best = hit;
            var bead: f32 = 1.0+0.28*sin(q.y*36.0);
            norm = normalize(vec3f(q.x,-q.y*r*bead,q.z));
        }
    }
    return vec4f(norm,best);
}

fn waterNormal(p: vec3f, ray: vec3f, t: f32) -> vec3f {
    var x: f32 = abs(p.x-caveCenterX(p.z));
    var a: f32 = noise2Z(p.xz*1.25,30.0);
    var b: f32 = noise2Z(p.xz*4.25+vec2f(a),102.0);
    var strata: f32 = noise2Z(p.xz*19.0+vec2f(b),456.0);
    var edge: f32 = smoothstep(1.41,2.8,x+1.11*(a-0.53)+0.43*(b-0.51));
    var ripple: f32 = noise2Z(p.xz*11.0-vec2f(0.213*sin(t),0.146*cos(t)),264.0);
    var roughness: f32 = 0.0018+0.007*(1.0-uniforms.glaze)+0.013*edge;
    var n: vec3f = normalize(vec3f(b+0.43*ripple-0.71,1.0/roughness,strata+0.43*a-0.71));
    return n;
}
fn waterRay(ray: vec3f, n: vec3f) -> vec3f {
    var r: vec3f = reflect(ray,n);
    return normalize(vec3f(r.x,max(0.002,r.y),r.z));
}


// Trace on the full image first. A negative distance marks the
// reflected branch. The sign of drip depth carries its normal's z.
fn draw(uv: vec2f) -> vec4f {
    var t: f32 = TAU*fract(uniforms.time);
    var eye: vec3f = station(t);
    var ray: vec3f = gaze(uv,t);
    var floorT: f32 = eye.y/max(0.00001,-ray.y);
    var cut: f32 = 0.0;
    if (rigChanged() && (eye.y<=0.0 || mapGlacier(eye)<0.0)) {
        // Look through the back of the ice. Keep all depths measured
        // from the real eye so spray and reflections still line up.
        if (eye.y<=0.0) {
            if (ray.y<=0.0) { return vec4f(0.0); }
            cut = (0.00043-eye.y)/ray.y;
            floorT = rangeIce(eye);
        }
        var endCut: f32 = min(rangeIce(eye),floorT);
        var openRay: bool = false;
        for (var i: i32 = 0; i < 196; i++) {
            if (cut>=endCut) { break; }
            var sampleAt: vec3f = eye+ray*cut;
            // Beyond the bore an outward ray with positive slope
            // must clear the bounded snow cap, even at the horizon.
            if (ray.y>0.0 && abs(sampleAt.x)>7.91 && sampleAt.x*ray.x>=0.0) {
                return vec4f(endCut,endCut,0.0,0.0);
            }
            var gap: f32 = mapGlacier(sampleAt);
            if (gap>0.003) {
                // Once the cut reaches daylight through the cap the
                // ridges on its far side belong to the same ice mass.
                if (ray.y>0.0 && sampleAt.y>=snowCap(sampleAt)) {
                    return vec4f(endCut,endCut,0.0,0.0);
                }
                openRay = true;
                break;
            }
            cut += clamp(-gap*0.21,0.009,0.59);
        }
        if (!openRay) {
            if (eye.y+endCut*ray.y>7.42) { return vec4f(endCut,endCut,0.0,0.0); }
            return vec4f(0.0);
        }
    }
    var entryPoint: vec3f = eye+ray*cut;
    var limit: f32 = min(rangeIce(eye),floorT);
    var span: f32 = trace(entryPoint,ray,limit-cut);
    var ic: vec4f = icicles(entryPoint,ray,span);
    var d: f32 = cut+span;
    if (span >= limit-cut) { d = limit; }
    if (ic.w >= span) { ic.w = d; } else { ic.w += cut; }
    if (d >= floorT && ic.w >= d && ray.y<0.0) {
        var p: vec3f = eye+ray*floorT;
        var start: vec3f = p+vec3f(0.0,0.00043,0.0);
        var bounce: vec3f = waterRay(ray,waterNormal(p,ray,t));
        d = -trace(start,bounce,54.0);
        ic = icicles(start,bounce,-d);
    }
    var drip: f32 = ic.w;
    if (ic.z < 0.0) { drip = -drip; }
    return vec4f(d,drip,ic.xy);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
