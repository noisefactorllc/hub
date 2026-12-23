// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    cascades: f32,
    emerald: f32,
    sunbeams: f32,
    moss: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var quadTex: texture_2d<f32>;
@group(0) @binding(2) var peakTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const BAY_Z: f32 = 6.0;

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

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

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

var<private> moved: bool;
var<private> viewShift: f32;
fn openArc() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var moveBy: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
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
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(
        mix(hashCell(vec2i(i)), hashCell(vec2i(i + vec2f(1.0, 0.0))), u.x),
        mix(hashCell(vec2i(i + vec2f(0.0, 1.0))), hashCell(vec2i(i + vec2f(1.0, 1.0))), u.x),
        u.y
    );
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    var q: vec2f = p;
    var r: f32 = repY;
    for (var i: i32 = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2f(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

fn fbm4Clean(st: vec2f) -> f32 {
    var p: vec2f = st;
    var s: f32 = 0.0;
    var a: f32 = 0.5;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(p);
        p = vec2f(0.80 * p.x - 0.60 * p.y, 0.60 * p.x + 0.80 * p.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

fn gorgeCenterX(pzLin: f32) -> f32 {
    var a: f32 = pzLin * (TAU / PERIOD_Z);
    return 0.381 * sin(a) - 0.147 * cos(2.0 * a + 0.5);
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn springZ(id: f32) -> f32 { return 5.971+12.0*id; }
fn springY(id: f32) -> f32 { return 3.13+0.31*id; }
fn springX(id: f32) -> f32 { return -2.817+gorgeCenterX(springZ(id)); }
fn halfLight(delta: vec3f) -> vec3f { return delta*inverseSqrt(max(dot(delta,delta),0.00000001)); }
fn season() -> f32 { return fract(uniforms.time)*TAU; }
fn scroll() -> f32 { return fract(uniforms.travel)*PERIOD_Z; }
fn period(s: f32) -> f32 { return (fract(s/24.0+0.5)-0.5)*24.0; }

fn sun() -> vec3f { return normalize(vec3f(-0.191,0.489,1.0)); }
fn camera() -> vec3f {
    var t: f32 = season();
    var swayX: f32 = (sat(uniforms.drift)-0.5)*1.371+0.117*sin(t);
    return vec3f(gorgeCenterX(scroll())+swayX,1.201+0.061*cos(2.0*t),0.0);
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
}
fn gorgeAxis(v: vec3f) -> vec3f {
    if (!moved) { return v; }
    return rigDirection(v,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn inFilm(v: vec3f) -> vec3f {
    if (!moved) { return v; }
    var q: vec3f = viewMatrix[0].xyz*v.x+viewMatrix[1].xyz*v.y-viewMatrix[2].xyz*v.z;
    return vec3f(q.xy,-q.z);
}

fn viewRay(coord: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var uv: vec2f = (coord-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.25);
    var look: vec3f = vec3f(gorgeCenterX(scroll()+12.0)*0.73,2.31,12.0);
    var forward: vec3f = normalize(look-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),forward));
    var up: vec3f = cross(forward,right);
    if (moved) { uv *= rigFov(); }
    return gorgeAxis(normalize(forward*0.971+right*uv.x+up*uv.y));
}
// Parametrize each chart as (u, v, elevation). Stride whole empty tiles,
// then solve the quadratic against the bilinear patch over each crossed cell.
fn intersectChart(o: vec3f, dir: vec3f, start: vec2f, range: vec2f, gate: f32, cap: f32) -> vec4f {
    var d: f32 = max(gate,0.017);
    var inv: vec2f = vec2f(1.0)/max(abs(dir.xy),vec2f(0.000001));
    var edges: vec2f = step(vec2f(0.0),dir.xy);
    var v: vec2f = dir.xy*24.0;
    for (var k: i32 = 0; k<1024; k++) {
        if (d>=cap) { break; }
        var pos: vec3f = o+d*dir;
        var uv: vec2f = pos.xy*24.0+start;
        // Negative rays own the cell just below an exact lattice boundary.
        var lower: vec2f = mix(ceil(uv)-vec2f(1.0),floor(uv),edges);
        if (lower.x<range.x || lower.x>=range.y) { break; }
        var cell: vec2i = vec2i(lower);
        cell.y -= 576*i32(floor((lower.y+0.5)/576.0));
        var high: f32 = textureLoad(peakTex,cell/8,0).x;
        var tileSpan: vec2f = abs(floor(lower*0.125)+edges-uv*0.125)*inv;
        var skip: f32 = min(tileSpan.x,tileSpan.y)/3.0;
        if (min(pos.z,pos.z+skip*dir.z)>high) {
            d += skip+0.000004;
            continue;
        }
        var a: vec2f = uv-lower;
        var nextCell: vec2f = abs(edges-a)*inv;
        var span: f32 = min(nextCell.x,nextCell.y)/24.0;
        var h: vec4f = textureLoad(quadTex,cell,0);
        var bend: f32 = h.w-h.z-h.y+h.x;
        var grad: vec2f = vec2f(h.y-h.x,h.z-h.x);
        var c: f32 = pos.z-h.x-dot(a,grad)-bend*a.x*a.y;
        var b: f32 = dir.z-dot(v,grad)-bend*(v.x*a.y+v.y*a.x);
        var disc: f32 = b*b+4.0*bend*v.x*v.y*c;
        var denom: f32 = sqrt(max(disc,0.0))-b;
        if (c<=0.0 || (disc>=0.0 && denom*span>=2.0*c)) {
            var dt: f32 = max(0.0,2.0*c)/max(0.0000001,denom);
            var x: f32 = start.x+24.0*(o.x+dir.x*(d+dt));
            if (x<range.x || x>=range.y) { break; }
            var slope: vec2f = grad+bend*(a+v*dt).yx;
            return vec4f(normalize(vec3f(-24.0*slope,1.0)),d+dt);
        }
        d += span+0.000004;
    }
    return vec4f(0.0,0.0,1.0,51.0);
}
fn abutmentHit(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    var side: f32 = 2.0*step(0.0,ray.x)-1.0;
    var gate: f32 = max(0.0,(1.651-eye.x*side)/max(0.00001,abs(ray.x)));
    // The virtual eye can begin below the side chart.
    if (eye.y< -0.6666) {
        if (ray.y<=0.0) { return vec4f(0.0,0.0,1.0,51.0); }
        gate = max(gate,(-0.6666-eye.y)/ray.y);
    }
    if (gate>=limit) { return vec4f(0.0,0.0,1.0,51.0); }
    var first: f32 = 296.0+248.0*step(0.0,ray.x);
    var origin: vec3f = vec3f(eye.y,eye.z+scroll(),-side*eye.x);
    var a: vec4f = intersectChart(origin,vec3f(ray.y,ray.z,-abs(ray.x)),vec2f(first+16.0,0.0),vec2f(first,first+240.0),gate,limit);
    return vec4f(-side*a.z,a.x,a.y,a.w);
}
fn fallHit(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    if (ray.z<=0.0) { return vec4f(0.0,0.0,1.0,51.0); }
    var start: f32 = max(0.0,(9.917-eye.z)/max(ray.z,0.00001));
    if (start>=limit || abs(eye.x+ray.x*start)>=7.987) { return vec4f(0.0,0.0,1.0,51.0); }
    var a: vec4f = intersectChart(vec3f(eye.xy,-eye.z),vec3f(ray.xy,-ray.z),vec2f(984.0,16.0),vec2f(792.0,1176.0),start,limit);
    return vec4f(a.xy,-a.z,a.w);
}
fn channelHit(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    if (ray.y>=0.0) { return vec4f(0.0,1.0,0.0,51.0); }
    var origin: vec3f = vec3f(eye.x,eye.z+scroll(),eye.y);
    // Include the highest exposed block and the lowest wave trough.
    var first: f32 = max(0.017,(eye.y-0.821)/(-ray.y));
    var last: f32 = min(limit,(eye.y+0.061)/(-ray.y));
    var a: vec4f = intersectChart(origin,ray.xzy,vec2f(144.0,0.0),vec2f(0.0,288.0),first,last);
    return a.xzyw;
}
// Signed distances distinguish the two walls and the far staircase
// from the riverbed. All rays reuse the same normal and visibility.
fn firstBank(eye: vec3f, ray: vec3f, bed: vec4f) -> vec4f {
    var wall: vec4f = abutmentHit(eye,ray,min(27.0,bed.w));
    var ledge: vec4f = fallHit(eye,ray,min(25.0,min(wall.w,bed.w)));
    if (wall.w<min(27.0,bed.w) && wall.w<ledge.w) { return vec4f(wall.xyz,-wall.w); }
    if (ledge.w<min(25.0,bed.w)) { return vec4f(ledge.xyz,-32.0-ledge.w); }
    return bed;
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = openArc();
    var eye: vec3f = station();
    var ray: vec3f = viewRay(uv);
    var ground: vec4f = channelHit(eye,ray,23.71);
    if (ground.w>=23.71) { ground.w = 31.0; }
    return firstBank(eye,ray,ground);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
