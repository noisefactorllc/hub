// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    surf: f32,
    sheen: f32,
    twilight: f32,
    incandescence: f32,
    steam: f32,
    ejecta: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var pillowTex: texture_2d<f32>;
@group(0) @binding(2) var swellTex: texture_2d<f32>;
@group(0) @binding(3) var crestTex: texture_2d<f32>;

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

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cycle(s: f32) -> f32 { return 24.0*fract(s/24.0+0.5)-12.0; }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn camera() -> vec3f {
    var t: f32 = wave();
    var coast: f32 = fract(uniforms.travel);
    return vec3f(3.173+2.471*(uniforms.approach-0.5)+0.237*cos(2.0*t),3.321+1.421*uniforms.altitude,24.0*fract(coast+0.6041666667));
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    var place: vec3f = rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),8.0);
    place.z = 24.0*fract(place.z/24.0);
    return place;
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.61,1.51,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.217*uniforms.resolution.x);
    if (moved) { p *= rigFov(); }
    p = turn(p,0.0071*sin(t*2.0+1.61));
    var yz: vec2f = turn(vec2f(p.y,1.031-0.207*tall),0.217+0.071*tall+0.073*(uniforms.altitude-0.5)+0.019*sin(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.137+0.071*tall+0.271*(uniforms.approach-0.5)+0.071*sin(2.0*t));
    var axis: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!moved) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
// Reflect the inland strip at shared sample centers.
var<private> submerged: bool;
var<private> sight: f32;
var<private> arrival: f32;
fn inland(x: f32) -> f32 {
    if (x>=-9.5875) { return x; }
    return -1.9875-abs(15.2*fract((x+9.5875)/15.2)-7.6);
}
fn waveLevel(point: vec2f) -> f32 {
    var q: vec2f = fract(point/24.0)*640.0-vec2f(0.5);
    var indexSea: vec2i = (vec2i(floor(q))+vec2i(640))%vec2i(640);
    var h: vec4f = textureLoad(swellTex,indexSea,0);
    var uv: vec2f = fract(q);
    return mix(mix(h.x,h.y,uv.x),mix(h.z,h.w,uv.x),uv.y);
}
fn benchCell(ix: i32, iz: i32) -> vec4f {
    var corners: vec4f = vec4f(0.0);
    var col: i32 = min(ix,766);
    var row: i32 = (iz+11520)%960;
    if (ix<0) {
        var kFold: i32 = (303-ix)%608;
        col = max(303-kFold,kFold-304);
        corners = textureLoad(pillowTex,vec2i(col,row),0);
        var lift: vec2f = 0.001775*vec2f(f32(col-ix));
        if (kFold>=304) {
            corners = corners.yxwz;
            lift += vec2f(0.001775,-0.001775);
        }
        if (ix< -304 && viewShift<1.0) {
            var old: vec4f = textureLoad(pillowTex,vec2i(304,row),0);
            corners = mix(old.xxzz,corners,viewShift);
        }
        corners += lift.xyxy*viewShift;
    } else {
        corners = textureLoad(pillowTex,vec2i(col,row),0);
        if (submerged && ix>=582) {
            var shore: vec2f = (vec2f(f32(ix)-383.5)+vec2f(0.0,1.0))/40.0;
            var sink: vec2f = 5.0*smoothstep(vec2f(5.0),vec2f(9.6),shore);
            corners -= sink.xyxy*smoothstep(vec4f(0.6),vec4f(1.05),-corners);
        }
    }
    return corners;
}

fn ceilingAt(p: vec2f) -> vec4f {
    var x: f32 = inland(p.x);
    var i: i32 = i32(floor(x/0.15))+244;
    if (i>527) { i = 368+(i-368)%160; }
    var j: i32 = i32(floor(fract(p.y/24.0)*160.0))%160;
    var top: vec4f = textureLoad(crestTex,vec2i(i,j),0);
    if (p.x< -8.98) {
        var rise: f32 = viewShift*0.071*(x-p.x);
        top.x += rise+0.086;
        top.z += rise+0.022;
        if (viewShift<1.0 && p.x< -16.56) {
            var old: i32 = max(0,i32(floor(p.x/0.15))+244);
            top = max(top,textureLoad(crestTex,vec2i(old,j),0));
        }
    }
    if (submerged) {
        if (top.x< -1.05) { top.x = -1.05-5.0*smoothstep(5.0,9.6,p.x-0.62); }
        if (top.z< -1.05) { top.z = -1.05-5.0*smoothstep(5.0,9.6,p.x-0.17); }
    }
    return top;
}

// Walk each crossed cell exactly once. Intersecting a bilinear
// height patch with a ray gives a quadratic, including grazing hits
// whose two endpoints both lie above the surface.
fn patchTrace(eye: vec3f, ray: vec3f, span: f32, oceanLayer: bool) -> f32 {
    var size: f32 = 40.0;
    var offset: vec2f = vec2f(383.5,-0.5);
    if (oceanLayer) {
        size = 640.0/24.0;
        offset = vec2f(-0.5);
    }
    var q: vec2f = eye.xz*size+offset;
    var v: vec2f = ray.xz*size;
    var cell: vec2f = floor(q);
    var positive: vec2f = step(vec2f(0.0),v);
    var side: vec2f = positive*2.0-vec2f(1.0);
    var stride: vec2f = vec2f(1.0)/max(abs(v),vec2f(0.000001));
    var edges: vec2f = abs(positive-fract(q))*stride;
    var entry: f32 = 0.0;
    for (var k: i32 = 0; k<20; k++) {
        // Offsets span the entire bounded ray interval in both maps.
        var ix: i32 = i32(cell.x);
        var iz: i32 = i32(cell.y);
        var corners: vec4f = vec4f(0.0);
        if (oceanLayer) {
            corners = textureLoad(swellTex,vec2i(ix-640*i32(floor(f32(ix)/640.0)),(iz+11520)%640),0);
        } else {
            corners = benchCell(ix,iz);
        }
        var endT: f32 = min(min(edges.x,edges.y),span);
        var lengthT: f32 = max(0.0,endT-entry);
        var a: vec2f = q-cell+entry*v;
        var b: vec2f = v*lengthT;
        var xy: f32 = corners.x+corners.w-corners.y-corners.z;
        var grad: vec2f = corners.yz-vec2f(corners.x);
        var c: f32 = eye.y+ray.y*entry-(corners.x+dot(grad,a)+xy*a.x*a.y);
        if (oceanLayer && submerged) { c = -c; }
        if (c<=0.0) { return entry; }
        var slope: f32 = dot(grad+xy*a.yx,b)-ray.y*lengthT;
        var curve: f32 = -xy*b.x*b.y;
        if (oceanLayer && submerged) { slope = -slope; curve = -curve; }
        var disc: f32 = slope*slope-4.0*c*curve;
        if (disc>=0.0) {
            var den: f32 = slope+sqrt(disc);
            if (den>=2.0*c) { return entry+lengthT*(2.0*c/den); }
        }
        if (endT>=span) { break; }
        if (edges.x<edges.y) {
            cell.x += side.x;
            edges.x += stride.x;
        } else {
            cell.y += side.y;
            edges.y += stride.y;
        }
        entry = endT;
    }
    return 211.0;
}

fn trace(eye: vec3f, ray: vec3f) -> vec2f {
    // Enter either the sea slab or the rising inland half-space.
    var h: f32 = eye.y-3.131;
    var inlandH: f32 = h+viewShift*0.071*(eye.x+9.5875);
    var rate: f32 = ray.y+viewShift*0.071*ray.x;
    var first: f32 = 211.0;
    if (h<=0.0) { first = 0.0; }
    else if (ray.y<0.0) { first = -h/ray.y; }
    if (inlandH<=0.0) { first = 0.0; }
    else if (rate<0.0) { first = min(first,-inlandH/rate); }
    arrival = viewShift*max(0.0,first-3.0);
    var start: f32 = max(0.117,first);
    var limit: f32 = min(209.0,arrival+37.1*sight);
    if (submerged) { limit = 14.0; start = 0.001; }
    if (rate>0.0 && ray.y>0.0) { limit = min(limit,max(-inlandH/rate,-h/ray.y)); }
    for (var cell: i32 = 0; cell<48; cell++) {
        var d: f32 = start+f32(cell)*1.19;
        if (d>limit) { break; }
        var far: vec3f = eye+ray*(d+1.19);
        var coarse: vec4f = ceilingAt(eye.xz+ray.xz*(d+0.595));
        if (min(far.y,eye.y+ray.y*d)>max(coarse.x,coarse.y)+0.0001) { continue; }
        for (var row: i32 = 0; row<4; row++) {
            var a: f32 = d+f32(row)*0.2975;
            if (a>limit) { break; }
            var b: vec3f = eye+ray*(a+0.2975);
            var peak: vec4f = ceilingAt(eye.xz+ray.xz*(a+0.14875));
            var hit: f32 = 211.0;
            var p: vec3f = eye+ray*a;
            var span: f32 = min(0.2975,limit-a);
            if (min(b.y,p.y)<=peak.z+0.0001) { hit = patchTrace(p,ray,span,false); }
            if (min(b.y,p.y)<=peak.w+0.0001 && (!submerged || max(p.y,b.y)>=-0.45)) {
                var water: f32 = patchTrace(p,ray,min(hit,span),true);
                if (water<hit && water<=span) { return vec2f(a+water,1.0); }
            }
            if (hit<=span) { return vec2f(a+hit,0.0); }
        }
    }
    return vec2f(211.0,0.0);
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    var eye: vec3f = station();
    submerged = eye.y<0.8 && eye.y<waveLevel(eye.xz);
    // Test the same lifted, submerged cell as the ray walk at the eye.
    if (moved && eye.y<3.131+0.071*max(0.0,-eye.x)) {
        var grid: vec2f = eye.xz*40.0+vec2f(383.5,-0.5);
        var cell: vec2i = vec2i(floor(grid));
        var h: vec4f = benchCell(cell.x,cell.y);
        var f: vec2f = fract(grid);
        var floorY: f32 = mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
        if (eye.y<floorY) { return vec4f(0.0,0.0,0.0,-1.0); }
    }
    sight = 1.0+0.09*viewShift*max(0.0,eye.y-4.0);
    var hit: vec2f = trace(eye,viewRay(uv));
    var rangeD: f32 = max(0.0,hit.x-arrival)/sight;
    if (hit.x>=210.0) { rangeD = 211.0; }
    if (submerged) { return vec4f(hit,rangeD,0.0); }
    return vec4f(hit,rangeD,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
