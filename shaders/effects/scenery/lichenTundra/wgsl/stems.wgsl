// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    aurora: f32,
    lichen: f32,
    foliage: f32,
    ripples: f32,
    stars: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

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

fn braid(z: f32) -> f32 {
    var a: f32 = cp(z);
    return 0.497*sin(a*2.0-0.97)+0.307*cos(a*3.0+0.913)-0.533*sin(a-0.56);
}

fn camera() -> vec3f {
    var t: f32 = wave();
    var z: f32 = fract(uniforms.travel)*24.0;
    var x: f32 = 0.617*braid(z+1.33)+2.511*(uniforms.drift-0.5)+0.147*sin(t);
    var h: f32 = 1.313+0.719*(uniforms.altitude-0.5)+0.079*cos(cp(z)*2.0-1.681);
    return vec3f(x,h,z);
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.67,1.537,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.211*uniforms.resolution.x);
    p = turn(p,0.0091*sin(t*2.0+0.37));
    var yz: vec2f = turn(vec2f(p.y,1.031-0.193*tall),0.073+0.097*(uniforms.altitude-0.51)+0.014*sin(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.026+0.057*tall-0.039*sin(t+0.71)+0.101*(uniforms.drift-0.5));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
fn anchor() -> f32 { return floor(camera().z*32.0); }
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (rigChanged()) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],5.0);
    }
    return eye;
}

// The ground repeats every 24 m along the stream. Beyond the map the dry
// tundra at its sides goes on, mirrored, without a second stream. The shot
// itself only draws out the edge of the map.
fn fold(i: i32) -> i32 {
    if (i<0) {
        var m: i32 = (-1-i)%576;
        return i32(floor(f32(min(m,575-m))*leaving()+0.5));
    }
    if (i>1151) {
        var m: i32 = (i-1152)%576;
        return 1151-i32(floor(f32(min(m,575-m))*leaving()+0.5));
    }
    return i;
}

fn around(i: i32) -> i32 {
    var offset: i32 = i-768*(i/768);
    if (offset<0) { return offset+768; }
    return offset;
}

// The corner of the plot of plants around the eye, in whole cells.
fn plot() -> vec2i { return vec2i(floor(station().xz*32.0))-vec2i(256); }

// Attach each little stand to the ground. The waterline hosts
// a taller sedge, with a lean that follows the breeze.
fn draw(pixel: vec2f) -> vec4f {
    var index: vec2i = vec2i(pixel)+vec2i(320,0);
    var id: vec2f = floor(vec2f(pixel.x,fract((pixel.y+anchor())/768.0)*768.0));
    if (rigChanged()) {
        // The plot lies around the eye. Every stand keeps its place.
        var cell: vec2i = vec2i(pixel)+plot();
        index = vec2i(fold(cell.x+576),around(cell.y-i32(anchor())));
        id = vec2f(f32(cell.x+256),f32(around(cell.y)));
    } else if (pixel.y>288.0) { return vec4f(-4.0); }
    var f: vec4f = textureLoad(landTex,index,0);
    if (f.x<0.031 || f.w>0.571) { return vec4f(-4.0); }
    var seed: f32 = hashCell(vec2i(id));
    var v: f32 = hashCell(vec2i(id+vec2f(19.0,71.0)));
    var phase: f32 = wave()+cp((id.y+0.5)/32.0)*3.0+id.x*0.081;
    var species: f32 = 0.0;
    if (v<f.y*uniforms.lichen*1.031) {
        species = 1.0;
    } else if (v<1.061*f.z*uniforms.foliage) {
        species = 2.0;
    } else if (v<0.21+0.39*uniforms.foliage) {
        species = 3.0;
    }
    if (f.x<0.133 && seed<0.739) { species = 3.0; }
    var lean: f32 = 0.159*sin(phase)+0.073*cos(phase*3.0)+0.831*(v-0.5);
    return vec4f(f.x,lean,seed,species);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
