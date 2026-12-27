// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    spray: f32,
    daylight: f32,
    caustics: f32,
    breakers: f32,
    cloudsHigh: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var seaTex: texture_2d<f32>;
@group(0) @binding(2) var boundTex: texture_2d<f32>;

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

fn tau() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }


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

fn sailView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.241,max(0.29*displacement,max(direction,0.66*roll)+lens));
}

fn cayShape(i: i32) -> vec4f {
    if (i==0) { return vec4f(-25.0,39.0,9.0,30.0); }
    if (i==1) { return vec4f(-36.0,-8.0,6.7,15.9); }
    if (i==2) { return vec4f(-12.0,-41.0,6.8,23.1); }
    if (i==3) { return vec4f(25.0,-34.0,5.4,12.3); }
    return vec4f(44.0,4.0,7.7,20.3);
}

fn cayAngle(i: i32) -> f32 {
    if (i==0) { return 0.20; }
    if (i==1) { return -0.38; }
    if (i==2) { return 1.39; }
    if (i==3) { return -0.72; }
    return 0.27;
}

fn sailClear(eye: vec3f) -> vec3f {
    var floorY: f32 = eye.y;
    for (var i: i32 = 0; i<5; i++) {
        var cay: vec4f = cayShape(i);
        var rel: vec2f = eye.xz-cay.xy;
        var a: f32 = cayAngle(i);
        var local: vec2f = rel*cos(a)+vec2f(rel.y,-rel.x)*sin(a);
        var pad: vec2f = max(abs(local)-vec2f(5.17),vec2f(0.0));
        var r: f32 = length(pad/cay.zw);
        var crown: f32 = 1.0-smoothstep(0.97,1.69,r);
        floorY = max(floorY,10.53*crown);
    }
    var reach: f32 = length(eye.xz-vec2f(-9.40,15.71));
    var overhang: f32 = 1.0-smoothstep(4.41,9.37,reach);
    floorY = max(floorY,11.21*overhang);
    return vec3f(eye.x,floorY,eye.z);
}

fn shotEye() -> vec3f {
    var t: f32 = tau();
    return vec3f(1.917*(uniforms.travel-0.5),0.711+0.517*uniforms.altitude+0.117*sin(4.0*t),1.717*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.0);
    var radius: f32 = length(eye.xz);
    if (radius>36.0) {
        var factor: f32 = (36.0+18.0*(radius-36.0)/(radius-18.0))/radius;
        eye = vec3f(eye.x*factor,eye.y,eye.z*factor);
    }
    var crossing: f32 = (1.0-smoothstep(3.91,5.63,abs(eye.z-7.73)))*(1.0-smoothstep(4.37,6.91,abs(eye.x-1.69)));
    var freeboard: f32 = 0.511+0.56*crossing;
    if (eye.y<freeboard+0.08) { eye.y = freeboard+0.0064/(freeboard+0.16-eye.y); }
    if (eye.y>18.0) { eye.y = 18.0+8.0*(eye.y-18.0)/(eye.y-10.0); }
    return sailClear(eye);
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tau();
    var tall: f32 = 1.0-smoothstep(0.61,1.4,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.11);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.021*sin(3.0*t)+0.015*sin(t));
    var yz: vec2f = turn(vec2f(p.y,0.917-0.341*tall),0.009+0.013*sin(t)+0.009*sin(5.0*t)-0.142*tall);
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.111*(uniforms.travel-0.5)+0.039*sin(t)-0.251*tall);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// Clip the ray to each block. Within a cell the gap from the water
// is quadratic in distance, including at grazing angles.
fn surface(eye: vec3f, ray: vec3f, stepX: f32) -> f32 {
    if (ray.y>= -0.0013) { return 501.0; }
    var slope: f32 = -ray.y;
    var plane: f32 = eye.y/slope;
    var away: f32 = sailView();
    if (away>0.0) {
        plane = min(plane,499.0);
        if (plane>117.0) { return plane; }
    }
    if (slope<0.017) { return plane; }
    var start: vec2f = (eye.xz+vec2f(stepX,0.0))*64.0;
    var walk: vec2f = ray.xz*64.0;
    var dir: vec2f = step(vec2f(0.0),walk);
    var inv: vec2f = (dir*2.0-vec2f(1.0))/max(abs(walk),vec2f(0.000001));
    var s: f32 = (eye.y-0.469)/slope;
    if (s*ray.z>4.31 || s*ray.x>0.79) { s = (eye.y-0.181)/slope; }
    var origin: vec2f = eye.xz-shotEye().xz;
    var nudge: f32 = 0.00029;
    if (away>0.0) {
        // The wave atlas repeats, but its breaking crest is a single feature.
        // Only descend from crest height if the ray can cross that patch.
        var early: f32 = max(0.0,(eye.y-0.533)/slope);
        var late: f32 = (eye.y+0.183)/slope;
        var a0: vec2f = origin+early*ray.xz;
        var a1: vec2f = origin+late*ray.xz;
        var lo: vec2f = min(a0,a1);
        var hi: vec2f = max(a0,a1);
        s = max(0.0,(eye.y-0.183)/slope);
        if (lo.x<5.85 && hi.x> -5.85 && lo.y<6.0 && hi.y> -0.97) { s = early; }
        nudge = 0.0021;
    }
    for (var stepIndex: i32 = 0; stepIndex<480; stepIndex++) {
        // The full height interval bounds travel even at a diagonal.
        if (away==0.0 && stepIndex>=68) { break; }
        if (eye.y-s*slope< -0.183) { break; }
        var local: vec2f = start+s*walk;
        var base: vec2f = floor((local+nudge*(dir-vec2f(0.5)))/8.0);
        var exitAt: vec2f = ((base+dir)*8.0-start)*inv;
        var end: f32 = min(exitAt.x,exitAt.y);
        var cell: vec2i = (vec2i(base)+vec2i(96,64)*32)%vec2i(96,64);
        var caps: vec2f = textureLoad(boundTex,cell,0).xy;
        var nearWave: bool = s*ray.z<6.0 && abs(s*ray.x)<5.69;
        if (away>0.0) {
            var block: vec2f = (base+vec2f(0.5))*0.125-vec2f(stepX,0.0)-shotEye().xz;
            nearWave = abs(block.x)<5.85 && block.y> -0.97 && block.y<6.0;
        }
        var cap: f32 = caps.x;
        if (nearWave) { cap = caps.y; }
        var t: f32 = max(s,(eye.y-cap)/slope);
        if (t<=end) {
            for (var j: i32 = 0; j<17; j++) {
                if (t>end) { break; }
                var at: vec2f = start+t*walk;
                var tile: vec2f = floor(at+max(0.00031,nudge)*(dir-vec2f(0.5)));
                var farP: vec2f = (tile+dir-start)*inv;
                var hi: f32 = min(end,min(farP.x,farP.y));
                var loCell: vec2i = (vec2i(tile)+vec2i(768,512)*32)%vec2i(768,512);
                var hiCell: vec2i = (loCell+vec2i(1))%vec2i(768,512);
                var a: vec4f = textureLoad(seaTex,loCell,0);
                var b: vec4f = textureLoad(seaTex,vec2i(hiCell.x,loCell.y),0);
                var c: vec4f = textureLoad(seaTex,vec2i(loCell.x,hiCell.y),0);
                var d: vec4f = textureLoad(seaTex,hiCell,0);
                var h: vec4f = vec4f(a.x,b.x,c.x,d.x);
                if (nearWave) { h += 0.271*vec4f(a.w,b.w,c.w,d.w); }
                var height: f32 = eye.y-t*slope;
                if (eye.y-hi*slope<=max(max(h.x,h.y),max(h.z,h.w))) {
                    var p: vec2f = at-tile;
                    var g: vec2f = vec2f(h.y,h.z)-vec2f(h.x);
                    var crossTerm: f32 = h.x-h.y-h.z+h.w;
                    var cc: f32 = height-h.x-dot(g,p)-crossTerm*p.x*p.y;
                    var bb: f32 = -slope-dot(g,walk)-crossTerm*dot(p,walk.yx);
                    var aa: f32 = -crossTerm*walk.x*walk.y;
                    if (cc<=0.0) { return t; }
                    var disc: f32 = bb*bb-4.0*aa*cc;
                    if (disc>=0.0) {
                        var denom: f32 = sqrt(disc)-bb;
                        if (denom>0.0) {
                            var dt: f32 = 2.0*cc/denom;
                            if (dt<=hi-t+0.000002) { return t+dt; }
                        }
                    }
                }
                t = hi+0.000003;
            }
        }
        s = end+0.000005;
    }
    return plane;
}

fn draw(uv: vec2f) -> vec4f {
    var d: f32 = surface(camera(),viewRay(uv),tau()*1.909859317);
    return vec4f(d,0.0,0.0,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
