// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    gust: f32,
    furl: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var harvestTex: texture_2d<f32>;
@group(0) @binding(2) var gmaskTex: texture_2d<f32>;
@group(0) @binding(3) var rowsTex: texture_2d<f32>;

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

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

var<private> moved: bool;
var<private> viewShift: f32;
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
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
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

const TAU: f32 = 6.28318530718;
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn sun() -> vec3f { return normalize(vec3f(0.136,0.135,1.0)); }

// Rise from behind the nearest inflorescence into the passing gust.
fn camera() -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var lean: f32 = 0.42*(uniforms.travel-0.5);
    return vec3f(lean,1.69+0.48*(uniforms.altitude-0.5)+0.156*sin(t),0.49*(uniforms.approach-0.5));
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
}


fn filmPoint(p: vec3f) -> vec3f {
    if (!moved) { return p; }
    var q: vec3f = p.x*viewMatrix[0].xyz+p.y*viewMatrix[1].xyz-p.z*viewMatrix[2].xyz;
    return vec3f(q.xy/rigFov(),-q.z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var phase: f32 = TAU*fract(uniforms.time);
    var portrait: f32 = 1.0-smoothstep(0.65,1.4,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (moved) { film *= rigFov(); }
    film = turn(film,0.018*uniforms.gust*cos(phase));
    var pitch: f32 = 0.142+0.047*sin(phase)+0.128*(uniforms.altitude-0.5);
    var yz: vec2f = turn(vec2f(film.y,0.983),pitch);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-0.086*(0.5-uniforms.travel)-0.245*portrait);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
// Tile in ray slopes rather than the output aspect ratio. All off-axis
// slopes share the boundary buckets, including the portrait fringes.
fn droop(id: f32, seed: f32) -> f32 {
    if (id > 0.942) { return 0.836; }
    return 0.23+0.61*seed;
}

fn meadowTile(p: vec2f) -> vec2f {
    return clamp(vec2f(0.5,0.58)+vec2f(0.341,0.702)*p,vec2f(0.0),vec2f(0.99999));
}
// The leaning plane and the curve within it have separate slopes.
// Intersecting in the plant frame gives parallax in both axes.
fn bladeHit(eye: vec3f, ray: vec3f, i: i32, row: i32, limit: f32) -> vec4f {
    var base: vec4f = textureLoad(harvestTex,vec2i(i,3*row),0);
    var tilt: vec4f = textureLoad(harvestTex,vec2i(i,3*row+1),0);
    var n: vec3f = vec3f(-tilt.y,-tilt.z/base.w,tilt.x);
    var den: f32 = dot(ray,n);
    if (abs(den) < 0.00001) { return vec4f(180.0); }
    var d: f32 = dot(base.xyz-eye,n)/den;
    if (d <= 0.001 || d >= limit) { return vec4f(180.0); }
    var rel: vec3f = eye+d*ray-base.xyz;
    var level: f32 = rel.y/base.w;
    if (level < 0.0 || level > 1.0) { return vec4f(180.0); }
    var bend: vec4f = textureLoad(harvestTex,vec2i(i,3*row+2),0);
    var fall: f32 = droop(bend.z,bend.w);
    var h: f32 = 2.0*level/(1.0+fall+sqrt(max(0.0,sq(1.0+fall)-4.0*fall*level)));
    var x: f32 = dot(rel.xz,tilt.xy)-h*(bend.x+h*bend.y);
    if (abs(x) > tilt.w+0.0079) { return vec4f(180.0); }
    var foot: f32 = min(0.0079,0.59*d/(min(uniforms.resolution.y,1.24*uniforms.resolution.x)*max(abs(den),0.27)));
    foot = min(0.0079,foot+0.0031*(1.0-smoothstep(0.79,1.672,d)));
    var width: f32 = tilt.w*sqrt(max(0.0,1.0-h))*(0.785+0.176*sin(7.64*h+bend.w*8.0));
    if (bend.z > 0.942) {
        var plume: f32 = smoothstep(0.767,0.849,h)*(1.0-smoothstep(0.851,1.0,h));
        var comb: f32 = abs(fract(42.0*h-0.87*abs(x)/tilt.w+step(0.0,x)*0.443)-0.5);
        var barbs: f32 = (0.45+0.55*bell(3.87*comb))*(0.823+0.109*sin(h*119.0+bend.w));
        width = tilt.w*(0.047+0.112*(1.0-h)+0.837*plume*barbs);
    }
    var coverage: f32 = min(sat(width/foot),sat(0.5+(width-abs(x))/(2.0*foot)));
    if (coverage < 0.009) { return vec4f(180.0); }
    return vec4f(d,h,x/max(width,0.00001),coverage);
}
// Preserve the second hit for fractional silhouettes against the
// sky. Rows overlap in depth, so order by ray distance within each tile.
fn grass(eye: vec3f, ray: vec3f) -> vec4f {
    var best: vec4f = vec4f(180.0,-1.0,180.0,-1.0);
    var localRay: vec3f = filmPoint(ray);
    var tile: vec2f = meadowTile(localRay.xy/max(0.000001,localRay.z));
    var bin: vec2i = clamp(vec2i(tile*vec2f(128.0,80.0)),vec2i(0),vec2i(127,79));
    var sectors: i32 = 1;
    if (viewShift>0.0) { sectors = 4; }
    var leading: i32 = 0;
    if (sectors>1) {
        var point: vec2f = eye.xz+0.7*ray.xz;
        if (abs(point.x)>abs(point.y)) {
            leading = 1;
            if (point.x<0.0) { leading = 3; }
        } else if (point.y<0.0) { leading = 2; }
    }
    for (var passId: i32 = 0; passId < sectors; passId++) {
        var sector: i32 = (leading+passId)%4;
        if (passId==2) { sector = (leading+3)%4; }
        if (passId==3) { sector = (leading+2)%4; }
        var fieldRay: vec2f = vec2f(eye.z,ray.z);
        if (sector==1 || sector==3) { fieldRay = vec2f(eye.x,ray.x); }
        if (sector>=2) { fieldRay = -fieldRay; }
        var column: i32 = bin.x+128*sector;
        var occupied: u32 = 268435455u;
        if (sectors>1) {
            var rows: vec2f = textureLoad(rowsTex,vec2i(column,bin.y),0).xy;
            occupied = u32(rows.x) | (u32(rows.y) << 14u);
        }
        for (var stepRow: i32 = 0; stepRow < 28; stepRow++) {
            var row: i32 = stepRow;
            if (sectors>1) {
                if (occupied==0u) { break; }
                var nextRow: u32 = occupied & (occupied-1u);
                row = i32(bitcast<u32>(f32(occupied ^ nextRow)) >> 23u)-127;
                if (fieldRay.y<0.0) {
                    var part: u32 = occupied;
                    var lift: i32 = 0;
                    if ((occupied >> 14u)>0u) {
                        part = occupied >> 14u;
                        lift = 14;
                    }
                    row = i32(bitcast<u32>(f32(part)) >> 23u)-127+lift;
                    nextRow = occupied & ~(1u << u32(row));
                }
                occupied = nextRow;
            }
            var r: f32 = f32(row);
            if (sectors==1 && r*(0.127+0.0146*r)-eye.z > best.z*ray.z) { break; }
            if (sectors>1 && (sector==0 || row<26)) {
                var lo: f32 = r*(0.127+0.0146*r);
                var q: f32 = r+0.78;
                var hi: f32 = q*(0.127+0.0146*q)+2.182;
                var farEnd: f32 = fieldRay.x+best.z*fieldRay.y;
                if (hi<min(fieldRay.x,farEnd) || lo>max(fieldRay.x,farEnd)) { continue; }
            }
            var flags: vec4f = textureLoad(gmaskTex,vec2i(column,80*row+bin.y),0);
            if (flags.x+flags.y+flags.z+flags.w == 0.0) { continue; }
            for (var j: i32 = 0; j < 4; j++) {
                var bits: u32 = u32(flags[j]);
                for (var k: i32 = 0; k < 24; k++) {
                    if (bits == 0u) { break; }
                    var next: u32 = bits & (bits-1u);
                    var index: i32 = i32(bitcast<u32>(f32(bits ^ next)) >> 23u)-127;
                    bits = next;
                    var i: i32 = 96*sector+24*j+index;
                    var hit: vec4f = bladeHit(eye,ray,i,row,best.z);
                    if (hit.x >= best.z) { continue; }
                    var id: f32 = f32(384*row+i);
                    if (hit.x < best.x) {
                        best = vec4f(hit.x,id,best.x,best.y);
                        if (hit.w >= 1.0) { best = vec4f(hit.x,id,hit.x,-1.0); }
                    } else {
                        best.z = hit.x;
                        best.w = id;
                    }
                }
            }
        }
    }
    return best;
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    return grass(station(),viewRay(uv));
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
