// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    lavender: f32,
    sunlight: f32,
    breeze: f32,
    haze: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var frustumTex: texture_2d<f32>;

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
    var a: vec2f = l-count*floor(l/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn ribbon(z: f32) -> f32 {
    var a: f32 = cp(z);
    return 1.301*sin(a-0.719)+0.173*sin(2.0*a+0.811);
}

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

fn rail() -> vec3f {
    var t: f32 = wave();
    var z: f32 = fract(uniforms.travel)*24.0;
    var x: f32 = ribbon(z)+0.473+2.791*(uniforms.drift-0.5)+0.161*sin(2.0*t);
    var y: f32 = 1.577+0.976*(uniforms.altitude-0.48)+0.119*cos(cp(z)*2.0)+0.073*sin(t);
    return vec3f(x,y,z);
}

// The authored pitch and sway stay in the ray. Build the orbit frame
// from heading alone so a turn about world up keeps the horizon level.
fn shotAxis(a: vec3f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.62,1.51,uniforms.resolution.x/uniforms.resolution.y);
    let xz = turn(a.xz,-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(uniforms.drift-0.5));
    return vec3f(xz.x,a.y,xz.y);
}

fn camera() -> vec3f {
    let eye: vec3f = rail();
    if (!rigChanged()) { return eye; }
    return rigOrigin(eye, shotAxis(vec3f(1.0,0.0,0.0)), shotAxis(vec3f(0.0,1.0,0.0)), shotAxis(vec3f(0.0,0.0,1.0)), 3.2);
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.62,1.51,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.21*uniforms.resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.0057*sin(t*2.0));
    var yz: vec2f = turn(vec2f(p.y,1.046-0.179*tall),0.071+0.071*(uniforms.altitude-0.48)+0.011*sin(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(uniforms.drift-0.5));
    let ray: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return ray; }
    return rigDirection(ray, shotAxis(vec3f(1.0,0.0,0.0)), shotAxis(vec3f(0.0,1.0,0.0)), shotAxis(vec3f(0.0,0.0,1.0)));
}

fn mas() -> vec3f {
    var a: f32 = cp(rail().z);
    return vec3f(6.37,1.285,15.81-1.413*sin(a));
}
// Slide both maps in whole columns, keeping every root and seed
// in world coordinates, including when travelling past the field.
fn columnOffset() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var x: f32 = camera().x;
    return floor((x-clamp(x,-1.25,1.25))*32.0);
}
fn anchor() -> f32 {
    // The cache follows the view. Its origin moves by whole plant rows.
    var row: f32 = floor(camera().z*32.0);
    if (!rigChanged()) { return row; }
    var z: f32 = viewRay(vec2f(0.5)).z;
    var share: f32 = sat(0.5-0.671*z/max(1.0,rigFov()));
    return row-2.0*floor(383.0*share);
}
// Survey a grid snapped to the planted rows. Only whole cells
// enter and leave at the far edge as the eye moves through the field.
fn draw(pixel: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var p: vec2f = (pixel-vec2f(576.0-columnOffset(),-anchor()))/32.0;
    var x: f32 = p.x;
    var z: f32 = p.y-rail().z;
    // Allow for the root offset, lateral reach, filtering and the
    // neighbour used by the slope test on the edge of the bank.
    var span: vec3f = textureLoad(frustumTex,vec2i(0),0).xyz;
    var range: vec2f = eye.xx+max(p.y-eye.z,0.0)*span.xy;
    if (span.z<6.99 && (x<range.x-span.z || x>range.y+span.z)) { return vec4f(-4.0,0.0,0.0,0.0); }
    var a: f32 = cp(p.y);
    var house: vec3f = mas();
    var delta: vec2f = vec2f(x-house.x,z-house.z);
    var yard: f32 = 1.0-smoothstep(0.476,1.487,length(delta*vec2f(0.179,0.431)));
    var flow: f32 = ribbon(p.y);
    var valley: f32 = 0.093*sin(x*0.737+a)+0.086*cos(a*2.0)+0.032*sin(3.0*a+x*0.951);
    var crest: f32 = smoothstep(4.0,17.31,z)*mix(-0.061,1.127,smoothstep(-3.87,5.37,x+sin(z*0.517)));
    var land: f32 = valley+crest-0.17*bell((z-10.0)*0.29)-0.179*bell((x+3.2)*0.46)*bell((z-9.7)*0.251);
    land += 1.117*smoothstep(10.0,18.0,z)*smoothstep(2.1,7.5,-x);
    land += smoothstep(9.6,15.1,x)*smoothstep(8.1,14.7,z)*(0.263*cos(x*0.911+0.461*z)-0.151);
    if (z<0.0) {
        var farBank: f32 = 0.61+0.45*sin(x*0.43+a)+0.21*cos(x*0.8-a*2.0);
        land += smoothstep(0.0,16.0,-z)*farBank;
    }
    // The far side of the crest falls away behind the farmhouse.
    land = mix(land,valley,smoothstep(23.93,26.73,z));
    land = mix(land,house.y,yard);
    var orchard: f32 = bell((x-house.x)*0.246)*bell((z-house.z+2.411)*0.671);
    land += 0.053*orchard;
    var noiseA: f32 = tile(p*vec2f(4.1,5.0),vec2f(512.0,120.0));
    var noiseB: f32 = tile(p*vec2f(11.13,10.0),vec2f(512.0,240.0));
    var seed: f32 = hashCell(vec2i(vec2f(floor(pixel.x)+columnOffset(),floor(fract(p.y/24.0)*768.0))));
    var contour: f32 = x-flow-1.479*smoothstep(3.0,14.0,z)+0.146*sin(0.739*x+2.0*a)+0.087*sin(0.811*x-a);
    var lane: f32 = contour/1.077;
    var ravine: f32 = x+4.541+0.903*cos(2.0*a);
    var roadside: f32 = smoothstep(0.117,0.541,abs(ravine)+noiseA*0.15);
    if (ravine<0.0) { lane = p.y*1.375+0.37*sin(x*1.09)+0.616*x+0.29*sin(a); }
    var pulse: f32 = 0.019*uniforms.breeze*sin(2.0*wave()+4.0*a+x*1.671);
    var flank: f32 = fract(lane)-0.5-0.037*(noiseA-0.5)-pulse;
    var swell: f32 = cos(6.2831853*(p.y*1.625+(21.0/33.0)*floor(lane)+0.163*noiseA));
    var crown: f32 = 1.0-sq(flank/(0.369+0.026*swell+noiseA*0.019));
    var shrub: f32 = sqrt(max(0.0,crown))*roadside*(1.0-yard);
    var gravel: f32 = 0.011*(noiseB-0.51)+0.008*(seed-0.5)+0.011*noiseA;
    var top: f32 = (0.293+0.133*uniforms.lavender+0.027*swell+0.064*(noiseA-0.5)+0.041*(noiseB-0.5)+0.016*(seed-0.5))*shrub*(1.0-0.387*orchard);
    return vec4f(land+max(gravel,top),shrub,flank,swell);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
