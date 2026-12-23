// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunlight: f32,
    clouds: f32,
    wind: f32,
    lichen: f32,
    haze: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var binsTex: texture_2d<f32>;

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
var<private> moved: bool;
var<private> viewShift: f32;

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

// 0 in the original shot, 1 after the first degrees of a turn.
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

fn fbm4Clean(p: vec2f) -> f32 {
    var s: f32 = 0.0;
    var a: f32 = 0.50;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor((l+vec2f(0.5))/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor((b+vec2f(0.5))/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn hill(p: vec2f) -> f32 {
    var a: f32 = cp(p.y);
    var ridge: f32 = 0.261*cos(0.217*p.x+0.361*sin(a)-1.03);
    var swell: f32 = 0.121*sin(a+0.431*p.x)+0.091*cos(2.0*a-0.131*p.x);
    return ridge+swell-0.061+0.153*min(0.0,p.x*0.337+1.23)+0.137*bell((p.x-2.491)*0.49);
}

fn sun() -> vec3f { return normalize(vec3f(-0.09,0.099,1.0)); }
fn camera() -> vec3f {
    var z: f32 = fract(uniforms.travel)*24.0;
    var a: f32 = cp(z);
    var x: f32 = (uniforms.drift-0.5)*0.441-0.091*sin(a)-0.411*(1.0-cos(a));
    return vec3f(x,1.377+0.59*(uniforms.altitude-0.5)+0.053*cos(2.0*wave())+hill(vec2f(x,z)),z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var a: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.601,1.497,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.17);
    film = turn(film,0.008*sin(2.0*a));
    var yaw: f32 = 0.261+0.191*tall+0.071*sin(a)+0.089*(uniforms.drift-0.5);
    var yz: vec2f = turn(vec2f(film.y,0.99-0.251*tall),0.007-0.009*cos(2.0*a)+0.033*tall);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-yaw);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (moved) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

// The axes of the film: right, up and ahead.
fn lens() -> mat3x3f {
    return mat3x3f(normalize(gaze(vec2f(1.0,0.5))-gaze(vec2f(0.0,0.5))),
        normalize(gaze(vec2f(0.5,1.0))-gaze(vec2f(0.5,0.0))),gaze(vec2f(0.5)));
}

fn inLens(v: vec3f) -> vec3f {
    var axes: mat3x3f = lens();
    return vec3f(dot(v,axes[0]),dot(v,axes[1]),dot(v,axes[2]));
}

// Remote stones go down behind the ridge. A free eye counts from its own place.
fn sunk(way: vec3f) -> f32 {
    var far: f32 = way.z;
    if (moved) { far = mix(way.z,length(way.xz),viewShift); }
    return 5.71*smoothstep(24.0,34.0,far);
}

fn polarity(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }

fn reciprocal(ray: vec3f) -> vec3f {
    var direction: vec3f = 2.0*step(vec3f(0.0),ray)-vec3f(1.0);
    return direction/max(abs(ray),vec3f(0.0000001));
}

fn localSpace(p: vec3f, yaw: f32) -> vec3f {
    var q: vec2f = turn(p.xz,-yaw);
    return vec3f(q.x,p.y,q.y);
}
// Plane intersections define torn shoulders, chamfered edges and
// flat facets. A second, finer displacement opens the frost joints.
fn granite(p: vec3f, size: vec4f, id: i32) -> f32 {
    var seed: f32 = size.w;
    var q: vec3f = p;
    var v: f32 = 0.5+0.5*p.y/size.y;
    var flare: f32 = 0.0;
    var tilt: f32 = 0.137*(seed-0.477);
    if (id>=3 && id<10) { tilt = 0.209*(seed-0.471)+0.039*sin(f32(id)*3.97); }
    if (id==2) {
        tilt = 0.0;
        q.y -= 0.027*p.x-0.013*p.z+0.071*(1.0-sq(p.x/size.x))+0.041*sin(3.81*p.x+0.57)+0.013*sin(9.91*p.x+1.41*p.z);
        q.z += 0.029*p.x+0.041*cos(2.73*p.x);
        flare = 0.063*sin(2.373*p.x-0.871);
    } else {
        q.x -= p.y*tilt;
        q.z += 0.071*p.y*(seed-0.68);
        flare = 0.047-0.081*v*v+0.101*bell(v*5.11)+0.037*cos(p.y*4.13+seed*6.31);
    }
    var x: f32 = abs(q.x+0.039*q.z)-size.x-flare;
    var y: f32 = abs(q.y-p.x*tilt)-size.y;
    var z: f32 = abs(q.z+0.127*q.x)-size.z-0.73*flare;
    var h: f32 = max(max(x,y),z);
    if (id==2) {
        var shoulder: f32 = 0.251+0.043*cos(4.71*q.x);
        h = max(h,0.719*(z+y+shoulder));
        h = max(h,0.677*(x+z+0.271)+0.277*y);
    } else {
        h = max(h,0.667*(x+0.173)+0.531*(z+0.13)+0.377*(y+0.091));
    }
    h = max(h,0.711*(x+z+0.191+0.093*seed));
    h = max(h,0.817*y+0.579*(x+0.171));
    h = max(h,0.647*(y+z+0.141));
    var bank: f32 = 0.211+0.121*seed;
    h = max(h,0.737*x-0.653*q.z+0.293*y+0.61*bank-0.453*size.z);
    if (id!=2) {
        h = max(h,q.z*0.791+0.587*x+0.207*p.y-0.866*size.z-0.091);
        h = max(h,-0.311*q.x+0.711*z+0.673*y-0.059);
        h = max(h,0.581*q.x+0.17*q.y+0.81*q.z-0.891*size.x-0.181);
    }
    if (h>0.139) { return h-0.076; }
    var uv: vec2f = vec2f(q.x+0.3*q.y,q.z+0.617*q.y)+vec2f(27.311*seed);
    var flake: f32 = noise2(uv*2.117);
    var cleft: f32 = abs(noise2(q.zy*1.73+vec2f(flake*0.411,seed+0.591*q.x))-0.51);
    var chip: f32 = noise2(vec2f(q.x-0.711*q.z,q.y+0.511*q.z)*8.971);
    var lift: f32 = 0.103*abs(flake-0.491)+0.061*cleft+0.023*chip-0.047;
    if (id==2) { lift *= 0.911+0.271*p.y; }
    return h+lift;
}
fn facet(p: vec3f, size: vec4f, id: i32) -> vec3f {
    var k: vec2f = vec2f(0.004,-0.004);
    var g: vec3f = k.xyy*granite(p+k.xyy,size,id)+k.yyx*granite(p+k.yyx,size,id)+k.yxy*granite(p+k.yxy,size,id)+k.xxx*granite(p+k.xxx,size,id);
    return normalize(g+vec3f(0.0000001));
}

fn stones(eye: vec3f, ray: vec3f, farDepth: f32) -> vec2f {
    var best: f32 = farDepth;
    var key: f32 = -1.0;
    var seen: vec3f = ray;
    if (moved) { seen = inLens(ray); }
    var slope: vec2f = seen.xy/max(vec2f(0.000001),abs(seen.xy)+vec2f(max(seen.z,0.0)));
    var cell: vec2i = clamp(vec2i((slope+vec2f(1.0))*vec2f(72.0,48.0)),vec2i(0),vec2i(143,95));
    var bins: vec4f = textureLoad(binsTex,cell,0);
    if (seen.z<=0.0) { bins = vec4f(2097151.0); }
    for (var lane: i32 = 0; lane<2; lane++) {
        var mask: u32 = u32(bins[lane]);
        for (var bit: i32 = 0; bit<21; bit++) {
            if (mask==0u) { break; }
            var first: u32 = mask & (~mask+1u);
            mask = mask & (mask-1u);
            var j: i32 = 21*lane+i32(bitcast<u32>(f32(first))>>23u)-127;
            var item: vec4f = textureLoad(poseTex,vec2i(j,0),0);
            var delta: vec3f = item.xyz-eye;
            if (delta.z>33.0 && !moved) { continue; }
            delta.y -= sunk(delta);
            var mid: f32 = dot(delta,ray);
            if (mid>best+3.1 || mid< -3.1 || mid>farDepth+0.49) { continue; }
            var miss: vec3f = delta-mid*ray;
            if (dot(miss,miss)>8.53) { continue; }
            var size: vec4f = textureLoad(poseTex,vec2i(j,1),0);
            var o: vec3f = localSpace(-delta,item.w);
            var d: vec3f = localSpace(ray,item.w);
            var inv: vec3f = reciprocal(d);
            var rad: vec3f = abs(inv)*(size.xyz+vec3f(0.327,0.221,0.457));
            var base: vec3f = -inv*o;
            var lo: vec3f = base-rad;
            var hi: vec3f = base+rad;
            var a: f32 = max(0.041,max(lo.x,max(lo.y,lo.z)));
            var b: f32 = min(best,min(hi.x,min(hi.y,hi.z)));
            if (a>b) { continue; }
            var previous: f32 = a;
            var epsilon: f32 = 0.00061+0.00013*a;
            for (var i: i32 = 0; i<597; i++) {
                if (a>b) { break; }
                var f: f32 = granite(o+d*a,size,j%14);
                if (f<epsilon) {
                    for (var k: i32 = 0; k<4; k++) {
                        var m: f32 = 0.5*(a+previous);
                        if (granite(o+d*m,size,j%14)<epsilon) { a = m; }
                        else { previous = m; }
                    }
                    best = a;
                    key = f32(j);
                    break;
                }
                previous = a;
                a += max(0.000049, 0.501*(f-epsilon*0.913));
            }
        }
    }
    return vec2f(best,key);
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    var eye: vec3f = station();
    var ray: vec3f = gaze(uv);
    var last: f32 = 37.51;
    if (moved) { last += 1.2*max(0.0,eye.y-2.0); }
    var obj: vec2f = stones(eye,ray,last);
    return vec4f(obj,0.0,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
