// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    drift: f32,
    altitude: f32,
    sunbeam: f32,
    clarity: f32,
    caustics: f32,
    ripples: f32,
    foliage: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var caveTex: texture_2d<f32>;
@group(0) @binding(2) var dayTex: texture_2d<f32>;
@group(0) @binding(3) var rootTex: texture_2d<f32>;
@group(0) @binding(4) var maskTex: texture_2d<f32>;
@group(0) @binding(5) var shaftTex: texture_2d<f32>;

@group(0) @binding(6) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(7) var<uniform> viewTanHalfFov: f32;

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
    for (var i: i32 = 0; i < 4; i++) {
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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn sunSlope() -> vec2f { return vec2f(0.419,0.604); }
fn airSun() -> vec3f { return normalize(vec3f(sunSlope().x,1.0,sunSlope().y)); }
fn underwaterSun() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75019); }
fn camera() -> vec3f {
    var t: f32 = tau();
    return vec3f((uniforms.drift-0.5)*3.19+0.19*sin(t),1.41+1.07*(uniforms.altitude-0.5)+0.069*cos(t),-8.217+0.491*sin(t-0.51));
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
}

fn sight(uv: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var fwd: vec3f = normalize(vec3f(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.257);
    if (moved) { p *= rigFov(); }
    var axis: vec3f = normalize(fwd*0.859+p.x*right+p.y*up);
    if (!moved) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn smin(a: f32, b: f32, k: f32) -> f32 {
    var h: f32 = sat(0.5+0.5*(b-a)/k);
    return mix(b,a,h)-k*h*(1.0-h);
}
fn dayAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(dayTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(dayTex,i,0),textureLoad(dayTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(dayTex,i+vec2i(0,1),0),textureLoad(dayTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn windowUV(p: vec2f) -> vec2f {
    return (p-vec2f(0.391,3.271))*(46.0/512.0)+vec2f(0.5);
}
fn daylight(p: vec3f) -> vec4f {
    return dayAt(windowUV(p.xz+sunSlope()*(6.631-p.y)));
}
fn sunlightAt(p: vec3f) -> f32 {
    return daylight(p).w;
}
fn rootAt(id: i32, y: f32) -> vec4f {
    var row: f32 = clamp(y*32.0-0.5,0.0,254.999);
    var j: i32 = i32(floor(row));
    return mix(textureLoad(rootTex,vec2i(id,j),0),textureLoad(rootTex,vec2i(id,j+1),0),fract(row));
}
// Integrate the light column once. Each layer only contributes along
// its visible interval. Thin roots partially cover the back layer.
fn mistLight(eye: vec3f, ray: vec3f, stops: vec3f, weights: vec3f, layer: i32) -> vec3f {
    var start: vec2f = eye.xz+(6.631-eye.y)*sunSlope();
    var stepDir: vec2f = ray.xz-ray.y*sunSlope();
    var span: f32 = max(0.041,dot(stepDir,stepDir));
    var u: f32 = dot(vec2f(0.391,3.271)-start,stepDir)/span;
    var begin: f32 = max(0.0,u-4.671*inverseSqrt(span));
    var stop: f32 = min(23.1,stops.x);
    var end: f32 = min(stop,u+4.671*inverseSqrt(span));
    if (begin>=end) { return vec3f(0.0); }
    // Bound the projected light column including the rim filter footprint.
    var delta: vec2f = start-vec2f(0.391,3.271);
    var along: f32 = clamp(-dot(delta,stepDir)/max(0.0000001,dot(stepDir,stepDir)),begin,end);
    var nearestBeam: vec2f = delta+along*stepDir;
    if (dot(nearestBeam,nearestBeam)>24.01) { return vec3f(0.0); }
    var count: i32 = 17;
    if (layer==1) { count = 9; }
    var spacing: f32 = (end-begin)/f32(count);
    var light: vec2f = vec2f(0.0);
    var origin: vec2f = (start-vec2f(0.391,3.271))*46.0+vec2f(255.5);
    var deltaUV: vec2f = stepDir*46.0;
    for (var i: i32 = 0; i<26; i++) {
        if (i>=count) { break; }
        var offset: f32 = begin+spacing*f32(i);
        var widths: vec3f = clamp(stops-vec3f(offset),vec3f(0.0),vec3f(spacing));
        var width: f32 = dot(weights,widths);
        if (width<=0.0) { break; }
        var d: f32 = offset+0.5*dot(weights,widths*widths)/max(0.000001,width);
        var coord: vec2f = clamp(origin+d*deltaUV,vec2f(0.0),vec2f(510.999));
        var corners: vec4f = textureLoad(shaftTex,vec2i(floor(coord)),0);
        var f: vec2f = fract(coord);
        var beam: f32 = mix(mix(corners.x,corners.y,f.x),mix(corners.z,corners.w,f.x),f.y);
        var y: f32 = eye.y+d*ray.y;
        var plume: f32 = beam*smoothstep(-0.5,0.37,y)*(1.0-smoothstep(5.97,7.51,y));
        light += vec2f(1.0,sat(y*0.147))*plume*(0.683+0.065*y)*width;
    }
    var shafts: vec3f = vec3f(0.015,0.178,0.186)*light.x+vec3f(0.211,0.189,0.107)*light.y;
    return shafts*uniforms.sunbeam*(0.117+0.811*uniforms.mist);
}
fn vines(eye: vec3f, ray: vec3f, base: vec4f, layer: i32) -> vec4f {
    var slope: f32 = ray.y/max(0.001,dot(ray.xz,ray.xz));
    var planar: f32 = length(ray.xz);
    var side: vec2f = vec2f(1.0,0.0);
    if (planar>0.000001) { side = normalize(vec2f(-ray.z,ray.x)); }
    var page: i32 = layer;
    if (ray.z<0.0) { page += 2; }
    var nearest: f32 = base.w;
    var coverage: f32 = 0.0;
    var second: f32 = base.w;
    var rear: vec4f = vec4f(0.0);
    var plant: vec3f = vec3f(0.0);
    var angles: vec2f = ray.xy/max(0.000001,planar);
    var cell: vec2f = floor(angles*vec2f(96.0,32.0)+vec2f(96.0,24.0));
    var tile: vec2i = vec2i(clamp(cell,vec2f(0.0),vec2f(191.0,79.0)));
    var lanes: vec4f = textureLoad(maskTex,tile+vec2i(0,page*80),0);
    for (var c: i32 = 0; c<3; c++) {
        if (!moved && ray.z<0.11) { break; }
        var bits: u32 = u32(lanes[c]);
        for (var j: i32 = 0; j<16; j++) {
            if (bits==0u) { break; }
            var lowBit: u32 = bits & (~bits+1u);
            var i: i32 = c*16+i32(bitcast<u32>(f32(lowBit)) >> 23u)-127;
            bits = bits & (bits-1u);
            var seed: vec4f = textureLoad(rootTex,vec2i(i,96),0);
            var h: f32 = eye.y+dot(seed.xy-eye.xz,ray.xz)*slope;
            var root: vec4f = vec4f(0.0);
            var d: f32 = 0.0;
            var x: f32 = 0.0;
            if (moved && abs(ray.y)>planar) {
                // Near the zenith, solve along height rather than azimuth.
                var run: vec2f = ray.xz/ray.y;
                h = clamp(h,0.0,7.86);
                var lean: vec2f = vec2f(0.0);
                for (var stepId: i32 = 0; stepId<4; stepId++) {
                    var gap: vec2f = rootAt(i,h).xy-eye.xz-run*(h-eye.y);
                    lean = 2.5*(rootAt(i,h+0.2).xy-rootAt(i,h-0.2).xy);
                    var slip: vec2f = lean-run;
                    h = clamp(h-dot(gap,slip)/max(0.01,dot(slip,slip)),-0.3,8.16);
                }
                if (h<0.0 || h>7.86) { continue; }
                root = rootAt(i,h);
                d = (h-eye.y)/ray.y;
                if (d<0.01 || d>second || root.z<0.0001) { continue; }
                var gap: vec2f = root.xy-eye.xz-ray.xz*d;
                var lateral: vec3f = cross(ray,vec3f(lean.x,1.0,lean.y));
                x = length(gap);
                if (dot(lateral,lateral)>0.0000001) {
                    x = dot(vec3f(gap.x,0.0,gap.y),normalize(lateral));
                }
            } else {
                if (abs(dot(seed.xy-eye.xz,side))>2.531) { continue; }
                if (h< -1.0 || h>10.0) { continue; }
                root = rootAt(i,h);
                if (abs(dot(root.xy-eye.xz,side))>0.931) { continue; }
                for (var k: i32 = 0; k<2; k++) {
                    h = eye.y+dot(root.xy-eye.xz,ray.xz)*slope;
                    root = rootAt(i,h);
                }
                if (h<0.0 || h>7.86 || root.z<0.0001) { continue; }
                d = dot(root.xy-eye.xz,ray.xz)/dot(ray.xz,ray.xz);
                if (d<0.01 || d>second) { continue; }
                x = dot(root.xy-eye.xz,side);
            }
            if (abs(x)>0.573) { continue; }
            var aa: f32 = clamp(0.791*d*rigFov()/(0.71875*min(uniforms.resolution.y,1.257*uniforms.resolution.x)),0.002,0.061);
            if (layer==1) {
                // The mirrored eye projects a wider horizontal footprint.
                var reach: f32 = d+station().y/max(0.0001,ray.y);
                var projected: f32 = reach*mix(ray.z*ray.z,dot(ray.xz,ray.xz),viewShift)/max(0.001,planar);
                aa = clamp(0.791*projected*(3.24/448.0),0.002,0.19);
            }
            var body: f32 = smoothstep(-aa,aa,x+root.z)-smoothstep(-aa,aa,x-root.z);
            var thick: f32 = root.z*(0.89+0.11*sin(24.0*h+66.7*root.w));
            var rad: f32 = x/max(thick,0.001);
            var u: f32 = 3.17*(h+1.77*x*x)+6.11*root.w;
            var s: f32 = hashCell(vec2i(vec2f(f32(i),floor(u))));
            var wing: f32 = x*sign(s-0.5);
            var taper: f32 = sq(sin(fract(u)*3.1415926));
            var leaf: f32 = (0.118+0.367*root.w)*taper*(0.61+0.37*sin(91.7*x+33.7*h+2.74*sin(21.0*x)));
            var fern: f32 = smoothstep(0.011,0.081,wing)*(1.0-smoothstep(leaf-aa,leaf+aa,wing));
            fern *= smoothstep(0.0,aa,leaf)*smoothstep(0.21,0.69,uniforms.foliage+0.7*s-0.43)*smoothstep(2.71,4.41,h)*smoothstep(0.001,0.014,thick);
            var alpha: f32 = max(body,fern);
            if (alpha<0.021) { continue; }
            var p: vec3f = vec3f(root.x,h,root.y);
            var lighting: f32 = sunlightAt(p);
            var vein: f32 = sq(0.5+0.5*cos(61.7*x-2.73*h));
            var rim: f32 = smoothstep(0.47,1.07,abs(rad));
            var bark: vec3f = vec3f(0.114,0.049,0.017)*(0.31+0.61*vein);
            var color: vec3f = mix(bark,vec3f(0.113,0.381,0.041)*(0.31+1.171*vein),fern);
            var pigment: vec3f = color*(0.481+1.31*lighting+0.59*rim)+vec3f(0.163,0.169,0.097)*rim*(0.127+lighting)*(0.311+0.84*vein);
            if (d<nearest) {
                rear = vec4f(plant,coverage);
                second = nearest;
                coverage = alpha;
                plant = pigment;
                nearest = d;
            } else {
                rear = vec4f(pigment,alpha);
                second = d;
            }
        }
    }
    var stops: vec3f = vec3f(base.w,second,nearest);
    var weights: vec3f = vec3f((1.0-coverage)*(1.0-rear.a),(1.0-coverage)*rear.a,coverage);
    var trans: vec3f = exp(-(0.002+0.0183*uniforms.mist)*min(vec3f(21.71),stops));
    var energy: vec3f = weights*trans;
    var color: vec3f = base.rgb*energy.x+rear.rgb*energy.y+plant*energy.z;
    color += vec3f(0.013,0.043,0.047)*(1.0-dot(trans,weights));
    color += mistLight(eye,ray,stops,weights,layer);
    return vec4f(color,dot(weights,stops));
}
// Reconstruct the opaque background with a bounded cubic kernel. Keep
// depth positive and within the nearest cell during silhouette crossings.
fn cubic(x: f32) -> vec4f {
    var x2: f32 = x*x;
    var tail: vec2f = -0.53*vec2f(x*(1.0-x)*(1.0-x),x2*(1.0-x));
    var center: f32 = x+tail.x-2.0*tail.y;
    return vec4f(tail.x,1.0-tail.x-center-tail.y,center,tail.y);
}
fn caveAt(p: vec2i) -> vec4f {
    var upper: vec2i = vec2i(textureDimensions(caveTex,0))-vec2i(1);
    return textureLoad(caveTex,clamp(p,vec2i(0),upper),0);
}
fn rowAt(ij: vec2i, weights: vec4f) -> vec4f {
    var a: vec4f = caveAt(ij+vec2i(-1,0));
    var b: vec4f = caveAt(ij);
    var c: vec4f = caveAt(ij+vec2i(1,0));
    var d: vec4f = caveAt(ij+vec2i(2,0));
    return weights.x*a+weights.y*b+weights.z*c+weights.w*d;
}
fn opaqueAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(caveTex,0));
    var p: vec2f = clamp(size*uv-vec2f(0.5),vec2f(0.0),max(vec2f(0.0),size-vec2f(1.001)));
    var ij: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var x: vec4f = cubic(f.x);
    var y: vec4f = cubic(f.y);
    var a: vec4f = rowAt(ij+vec2i(0,-1),x);
    var b: vec4f = rowAt(ij,x);
    var c: vec4f = rowAt(ij+vec2i(0,1),x);
    var d: vec4f = rowAt(ij+vec2i(0,2),x);
    var q: vec4f = a*y.x+b*y.y+c*y.z+d*y.w;
    var s0: vec4f = caveAt(ij);
    var s1: vec4f = caveAt(ij+vec2i(1,0));
    var s2: vec4f = caveAt(ij+vec2i(0,1));
    var s3: vec4f = caveAt(ij+vec2i(1));
    var lo: vec4f = min(min(s0,s1),min(s2,s3));
    var hi: vec4f = max(max(s0,s1),max(s2,s3));
    var nearColor: vec4f = mix(mix(s0,s1,f.x),mix(s2,s3,f.x),f.y);
    var center: vec4f = caveAt(vec2i(floor(p+vec2f(0.5))));
    var filtered: vec4f = clamp(q,lo,hi);
    var edge: f32 = smoothstep(0.031,0.571,hi.w-lo.w);
    filtered.w = mix(filtered.w,center.w,edge);
    filtered = vec4f(mix(filtered.rgb,nearColor.rgb,0.19*edge),filtered.w);
    return filtered;
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    var eye: vec3f = station();
    var ray: vec3f = sight(uv);
    var scene: vec4f = opaqueAt(uv);
    if (moved && (eye.y<0.0 || scene.w<=0.0)) { return vec4f(0.004,0.021,0.024,0.0); }
    // Microscopic mineral grains resolve on the surface, independent
    // of the travel direction, rather than following the screen.
    var p: vec3f = eye+scene.w*ray;
    var weight: f32 = smoothstep(0.051,0.21,p.y)*(1.0-smoothstep(10.0,21.0,scene.w));
    var q: vec2f = p.xy+vec2f(0.431,-0.711)*p.z;
    var pore: f32 = noise2(q*33.71);
    var grit: f32 = noise2(q*69.17+vec2f(0.571*pore));
    var contrast: f32 = 0.51*(pore-0.5)+0.37*(grit-0.5);
    scene = vec4f(scene.rgb*(1.0+contrast*weight),scene.w);
    return vines(eye,ray,scene,0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
