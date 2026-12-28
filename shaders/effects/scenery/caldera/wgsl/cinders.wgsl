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
@group(0) @binding(1) var sceneTex: texture_2d<f32>;

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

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
fn rimEye() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.178*(uniforms.travel-0.5)+0.026*sin(phase),0.244+0.057*(uniforms.altitude-0.5),0.147*(uniforms.approach-0.5));
}
fn station() -> vec3f {
    if (!moved) { return rimOrigin; }
    return rigOrigin(rimOrigin,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.0);
}
fn ventRay(film: vec2f) -> vec3f {
    var local: vec3f = normalize(vec3f(film,1.0)-rimOrigin);
    if (!moved) { return local; }
    return rigDirection(local,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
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

fn spin(p: vec2f, a: f32) -> vec2f {
    var cs: vec2f = unit(a);
    return vec2f(dot(vec2f(cs.x,-cs.y),p),dot(cs.yx,p));
}

fn ink(d: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(-aa,aa,d);
}

fn glow(r: f32, s: f32) -> f32 {
    return 1.0/(1.0+sq(r/s));
}

fn scaleView() -> f32 {
    return max(1.0/uniforms.resolution.y,1.12/uniforms.resolution.x);
}

fn view(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)*scaleView();
}

fn film(c: vec3f) -> vec3f {
    var x: vec3f = max(c,vec3f(0.0));
    var mapped: vec3f = x*(x*2.51+vec3f(0.03))/(x*(2.43*x+vec3f(0.59))+vec3f(0.14));
    return sqrt(clamp(mapped,vec3f(0.0),vec3f(1.0)));
}

fn summit(pixel: vec2f) -> vec2f {
    var lens: f32 = 1.0;
    if (moved) { lens = lensRatio; }
    return view(pixel)*lens/(0.85+0.34*uniforms.approach)+vec2f(0.279*(uniforms.travel-0.5),0.091*(uniforms.altitude-0.5)+0.076);
}
fn blast(t: f32) -> f32 {
    return 0.31+0.39*uniforms.eruption+0.45*sq(sq(0.5+0.5*cos(3.0*t-0.24)));
}


fn emberField(base: vec3f, p: vec2f, t: f32) -> vec3f {
    var c: vec3f = base;
    for (var j: i32 = 0; j<8; j++) {
        var k: f32 = f32(j);
        var s: f32 = 3.1+1.87*k;
        var q: vec2f = spin(p,-0.45+uniforms.wind)*s+vec2f(0.34*k*uniforms.travel,-fract(uniforms.time)*(3.0+floor(k/4.0)*3.0))+0.43*unit(t*2.0+k);
        var id: vec2f = floor(q);
        var r: f32 = hashCell(vec2i(vec2f(id.x+31.0*k,3.0*fract(id.y/3.0)+0.15)));
        var d: vec2f = fract(q)-vec2f(0.5+0.21*sin(83.0*r),0.43+0.24*cos(55.0*r));
        var a: f32 = 0.003+0.016*sq(1.0-k/8.0);
        var wobble: f32 = 0.033*sin(t*(3.0+k)+r*64.0);
        d.x += wobble;
        var spinRate: f32 = 4.0+floor(r*8.0);
        var fleck: vec2f = spin(d,t*spinRate+71.0*r);
        var core: f32 = length(fleck*vec2f(1.49,0.69));
        var bright: f32 = (0.72*glow(core,a*0.7)+0.39*glow(length(d),1.77*a))*ink(length(d)-0.17,0.051);
        if (k<2.0) {
            var chip: f32 = ink(core-a*(0.51+0.14*sin(8.0*t+r)),0.64*a);
            c *= 1.0-chip*(0.35+0.48*r);
            bright += 0.48*glow(core-a,0.29*a);
        }
        c += vec3f(1.27,0.149,0.008)*uniforms.embers*sq(sq(r))*bright*(0.51+0.48*sin(4.0*t+51.0*r));
    }
    return c;
}
fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    lensRatio = rigFov();
    rimOrigin = rimEye();
    sweep = openArc();
    observer = station();
    var p: vec2f = summit(pixel);
    var t: f32 = 6.2831853*fract(uniforms.time);
    var scene: vec4f = textureLoad(sceneTex,vec2i(pixel),0);
    if (scene.a<0.0) { return vec4f(0.002,0.001,0.004,1.0); }
    var c: vec3f = scene.rgb;

    var turn: f32 = sweep;
    if (turn==0.0) { c = emberField(c,p,t); }
    else {
        var ray: vec3f = ventRay(p);
        var eye: vec3f = observer;
        var axis: vec3f = abs(ray);
        var weights: vec3f = max(vec3f(0.0),axis/max(max(axis.x,axis.y),axis.z)-vec3f(0.88));
        weights /= weights.x+weights.y+weights.z;
        var sparks: vec3f = vec3f(0.0);
        if (weights.z>0.0001) {
            var q: vec2f = ray.xy/max(0.0001,abs(ray.z));
            sparks += weights.z*emberField(c,eye.xy+(1.0-rimOrigin.z)*q,t);
        }
        if (weights.x>0.0001) {
            var q: vec2f = ray.zy/max(0.0001,abs(ray.x));
            sparks += weights.x*emberField(c,eye.zy+q,t);
        }
        if (weights.y>0.0001) {
            var q: vec2f = ray.xz/max(0.0001,abs(ray.y));
            sparks += weights.y*emberField(c,eye.xz+q,t);
        }
        if (turn<1.0) { sparks = mix(emberField(c,p,t),sparks,turn); }
        c = sparks;
    }
    return vec4f(film(c*1.21),1.0);
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return nmCompositeAlpha(draw(pos.xy), pos.xy); }
