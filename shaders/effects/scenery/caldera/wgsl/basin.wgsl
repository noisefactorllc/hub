// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    eruption: f32,
    wind: f32,
    charge: f32,
    river: f32,
    shimmer: f32,
    embers: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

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
var<private> lensRatio: f32;
var<private> rimOrigin: vec3f;
var<private> sweep: f32;
var<private> observer: vec3f;

fn openArc() -> f32 {
    if (!moved) { return 0.0; }
    var moveBy: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(lensRatio-1.0));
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

fn fbm(p: vec2f) -> f32 {
    var q: vec2f = p;
    var a: f32 = 0.52;
    var h: f32 = 0.0;
    for (var i: i32 = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2f(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2f(3.75);
        a *= 0.5;
    }
    return h;
}

fn sat(a: f32) -> f32 {
    return clamp(a,0.0,1.0);
}

fn sq(x: f32) -> f32 {
    return x*x;
}

fn unit(a: f32) -> vec2f {
    return vec2f(cos(a),sin(a));
}

fn ink(d: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(-aa,aa,d);
}

fn glow(r: f32, s: f32) -> f32 {
    return 1.0/(1.0+sq(r/s));
}

fn rimEye() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.178*(uniforms.travel-0.5)+0.026*sin(phase),0.244+0.057*(uniforms.altitude-0.5),0.147*(uniforms.approach-0.5));
}
fn station() -> vec3f {
    if (!moved) { return rimOrigin; }
    return rigOrigin(rimOrigin,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.0);
}
// One depth coordinate serves both the vent plane and the full panorama.
fn depthAxis(d: vec3f, turn: f32) -> f32 {
    return mix(max(0.0001,d.z),max(0.00001,length(d.xz)),turn);
}
fn distanceScale(eye: vec3f) -> f32 {
    return 1.0+max(0.0,eye.y-0.4)*2.5;
}
fn horizonGrid(turn: f32) -> vec3f {
    var baseEye: vec3f = rimOrigin;
    var k: f32 = mix(1.0/(1.0-baseEye.z),0.001,turn);
    var spread: f32 = mix(1.0,3.14159265359/atan2(703.5*k/493.0,1.0),turn);
    return vec3f(baseEye.x*(1.0-turn),k,spread);
}
fn radialRay(x: f32, turn: f32) -> vec2f {
    var chart: vec3f = horizonGrid(turn);
    var phi: f32 = atan2((x-chart.x)*chart.y,1.0)*chart.z;
    return vec2f(sin(phi),cos(phi));
}


// Survey the caldera in perspective columns. Nonuniform depth spacing
// gives the broken rim a much finer mesh than the distant hills.
fn rangeAt(row: f32) -> f32 {
    var u: f32 = row/447.0;
    return 0.131+0.45*u+1.284*u*u;
}
fn sectionDepth(row: f32) -> f32 {
    var origin: f32 = rimOrigin.z;
    var distant: f32 = rangeAt(max(0.0,row));
    if (row<0.0) { distant = mix(origin+0.00001,0.131,(row+64.0)/64.0); }
    return origin+(distant-origin)*distanceScale(observer);
}

// Intersect neighbouring joint planes to break the inner rim into
// tilted slabs. Smaller basalt clasts follow the same seams.
fn joints(w: vec2f) -> vec3f {
    var cell: vec2f = floor(w);
    var loc: vec2f = fract(w);
    var a: f32 = 8.0;
    var b: f32 = 9.0;
    var top: f32 = 0.0;
    for (var i: i32 = 0; i<9; i++) {
        var at: vec2f = vec2f(f32(i%3),f32(i/3))-vec2f(1.0);
        var id: vec2f = cell+at;
        var seed: vec2f = vec2f(hashCell(vec2i(id)),hashCell(vec2i(id+vec2f(19.0,63.0))));
        var q: vec2f = loc-at-vec2f(0.146)-0.708*seed;
        var d: f32 = dot(q,q);
        if (d<a) {
            b = a;
            a = d;
            top = seed.x*0.59+0.31+dot(seed-vec2f(0.5),q)*0.46;
        } else { b = min(b,d); }
    }
    var gap: f32 = sqrt(b)-sqrt(a);
    var chip: f32 = smoothstep(0.009,0.171,gap);
    return vec3f(top*(0.43+0.57*chip),gap,top);
}
fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    lensRatio = rigFov();
    rimOrigin = rimEye();
    sweep = openArc();
    observer = station();
    var eye: vec3f = rimOrigin;
    var bearing: f32 = (pixel.x-704.0)/493.0;
    var sampleRow: f32 = pixel.y-64.5;
    if (sampleRow<0.0 && !moved) { return vec4f(-100.0,0.0,0.0,0.0); }
    var z: f32 = rangeAt(sampleRow);
    if (moved) { z = sectionDepth(sampleRow); }
    var a: f32 = (z-eye.z)/(1.0-eye.z);
    var x: f32 = mix(eye.x,bearing,a);
    var turn: f32 = sweep;
    if (moved) {
        var axis: vec2f = radialRay(bearing,turn);
        var plan: vec2f = observer.xz+axis*((z-eye.z)/depthAxis(vec3f(axis.x,0.0,axis.y),turn));
        x = plan.x;
        z = plan.y;
        eye = observer;
    }
    var w: vec2f = vec2f(x,z);
    var strata: f32 = fbm(w*vec2f(5.79,7.47));
    var base: f32 = noise2(w*13.71+vec2f(strata*0.51));
    var angular: f32 = 1.0-abs(2.0*noise2(w*vec2f(29.31,32.41)+vec2f(base*0.671))-1.0);
    var wrinkle: f32 = noise2(w*vec2f(61.7,48.1)+vec2f(base*1.71));
    var stone: f32 = sq(angular)*0.64+wrinkle*0.363;
    var radius: f32 = length(vec2f(x,(z-1.0)*1.113));
    var outer: f32 = length(vec2f(x*0.71,(z-0.872)*1.21));
    var hummock: f32 = 0.046*strata+0.003*stone+0.017*base;
    var bowl: f32 = -0.141+(0.131+0.37*hummock)*exp(-sq((outer-0.691+0.091*strata)*4.11));
    var rear: f32 = smoothstep(0.886,1.143,z);
    var rim: f32 = -0.124+(0.171+0.691*hummock)*exp(-sq((radius-0.467+0.071*base)*3.66));
    var flanks: f32 = -0.167+0.176*exp(-sq(radius*3.1))+0.019*(strata-0.44)+0.003*(stone-0.61);
    var crater: f32 = 0.009+0.026*strata-0.047*exp(-sq(radius*34.0))-max(0.0,radius-0.046)*0.461;
    var under: f32 = max(flanks,crater);
    var height: f32 = max(under,mix(bowl-0.069,max(bowl,rim),rear));
    height = max(height,-0.113+0.049*strata+0.011*base+0.002*angular);
    var shore: f32 = abs(x+0.017*sin(z*17.0));
    var clast: f32 = 0.0;
    var rimBand: f32 = mix(z,1.0-length(w-vec2f(0.0,1.0)),turn);
    if (rimBand<0.493 && rimBand> -0.15) {
        var coarse: vec3f = joints(w*vec2f(34.6,41.8)+vec2f(base*0.27));
        var fine: vec3f = joints(w*vec2f(97.1,111.9)+vec2f(0.16*wrinkle));
        clast = 0.023*coarse.x+0.009*fine.x;
        stone = mix(stone,0.77*coarse.x+0.34*fine.x,1.0-smoothstep(0.36,0.491,rimBand));
    }
    var shelf: f32 = 0.121+0.026*strata+0.008*stone+0.017*base+clast;
    var ramp: f32 = smoothstep(0.039,0.213,shore);
    ramp = mix(ramp,1.0,turn*smoothstep(0.41,0.77,z));
    var ledge: f32 = shelf+0.084*ramp-0.891*abs(rimBand-0.31+0.046*strata)-0.097;
    height = max(height,ledge);
    var run: f32 = 1.0-z;
    var warp: f32 = 0.024*(base-0.47)+0.009*(wrinkle-0.51)+0.004*(stone-0.52);
    var braid: f32 = 0.293*sin(5.003*run)+0.098*sin(14.1*run)-0.013;
    var line: f32 = x-braid+warp;
    var tributary: f32 = x+0.338*sin(4.1*run+0.571)+0.051*cos(19.8*run)+warp;
    var bank: f32 = abs(line);
    var branch: f32 = abs(tributary);
    var split: f32 = abs(line+0.141*sin(run*8.249)+0.091*(strata-0.51)+0.034);
    var channel: f32 = min(bank,min(branch*1.53,split*1.971));
    var width: f32 = (0.0036+0.021*uniforms.river+0.007*base)*(0.67+0.74*smoothstep(0.31,0.661,run));
    var reach: f32 = smoothstep(-0.046,0.067,run)*(1.0-smoothstep(0.151,0.223,ledge));
    reach *= mix(1.0,smoothstep(0.2,0.31,z),turn);
    var scar: f32 = 1.0-smoothstep(0.571*width,2.191*width,channel);
    var spill: f32 = smoothstep(-0.017,0.041,run)*(1.0-smoothstep(0.047,0.114,ledge));
    var levee: f32 = exp(-sq((channel/width-1.43)*2.11));
    var erosion: f32 = 1.0-smoothstep(width,0.109+width,channel);
    height = mix(height,min(height,-0.149*run+0.009*base-0.031),0.139*erosion*reach);
    height += (0.0023*levee-0.0014*scar)*reach;
    height += (0.0017*base+0.0011*stone-0.0014)*smoothstep(0.061,0.198,radius);
    var riverbed: f32 = smoothstep(0.343,0.458,z)*(1.0-smoothstep(0.046,0.113,ledge));
    var temp: f32 = spill*riverbed*ink(channel-width*0.779,width*0.561);
    var grade: f32 = (height-eye.y*(1.0-a))/a;
    return vec4f(grade,temp,stone,channel);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
