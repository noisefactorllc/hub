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

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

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
// A rational quadratic projects inside its positive-depth control
// triangle. Include the full seed plume and the antialiasing margin.
fn bladeRange(index: i32, row: i32, line: f32, eye: vec3f) -> vec2f {
    var base: vec4f = textureLoad(harvestTex,vec2i(index,3*row),0);
    var tilt: vec4f = textureLoad(harvestTex,vec2i(index,3*row+1),0);
    var bend: vec4f = textureLoad(harvestTex,vec2i(index,3*row+2),0);
    var origin: vec3f = base.xyz-eye;
    var across: vec3f = vec3f(tilt.x,0.0,tilt.y);
    var rise: vec3f = vec3f(-tilt.y*tilt.z,base.w,tilt.x*tilt.z);
    var fall: f32 = droop(bend.z,bend.w);
    var along: vec3f = rise*(1.0+fall)+across*bend.x;
    var arc: vec3f = across*bend.y-rise*fall;
    var halfWidth: f32 = tilt.w+0.008;
    var edge: vec3f = across*halfWidth;
    if (moved) {
        origin = filmPoint(origin);
        along = filmPoint(along);
        arc = filmPoint(arc);
        edge = filmPoint(edge);
    }
    // Enclose the whole quadratic before projecting the subintervals.
    var mid: vec2f = origin.yz+0.5*along.yz;
    var tip: vec2f = origin.yz+along.yz+arc.yz;
    var low: vec2f = min(origin.yz,min(mid,tip))-abs(edge.yz);
    var high: vec2f = max(origin.yz,max(mid,tip))+abs(edge.yz);
    if (high.y < -0.001) { return vec2f(1.0,0.0); }
    if (low.y > 0.012) {
        var y0: f32 = min(low.x/low.y,low.x/high.y);
        var y1: f32 = max(high.x/low.y,high.x/high.y);
        if ((line<79.0 && 46.4+56.16*y0>line+1.02) ||
            (line>0.0 && 46.4+56.16*y1<line-0.02)) { return vec2f(1.0,0.0); }
    }
    var lo: f32 = 1.0;
    var hi: f32 = 0.0;
    for (var j: i32 = 0; j < 6; j++) {
        var t: f32 = f32(j)/6.0;
        var a: vec3f = origin+t*(along+t*arc);
        var b: vec3f = a+(along+2.0*arc*t)/12.0;
        var c: vec3f = a+(along+arc*(2.0*t+1.0/6.0))/6.0;
        var p: vec3f = min(a,min(b,c))-abs(edge);
        var q: vec3f = max(a,max(b,c))+abs(edge);
        if (q.z<=0.0) { continue; }
        if (p.z <= 0.01) { return vec2f(0.0,1.0); }
        var minB: vec2f = meadowTile(min(p.xy/p.z,p.xy/q.z));
        var maxB: vec2f = meadowTile(max(q.xy/p.z,q.xy/q.z));
        if (minB.y*80.0 > line+1.001 || maxB.y*80.0 < line-0.001) { continue; }
        lo = min(lo,minB.x);
        hi = max(hi,maxB.x);
    }
    return vec2f(lo,hi);
}

fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    if (pixel.x>=48.0 && viewShift<=0.0) { return vec4f(0.0); }
    var i: i32 = 2*i32(pixel.x);
    var row: i32 = i32(pixel.y)/80;
    var line: f32 = f32(i32(pixel.y)%80);
    var eye: vec3f = station();
    return vec4f(bladeRange(i,row,line,eye),bladeRange(i+1,row,line,eye));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
