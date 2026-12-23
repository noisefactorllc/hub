// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rootTex: texture_2d<f32>;
@group(0) @binding(2) var stemTex: texture_2d<f32>;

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

fn bend(z: f32) -> f32 {
    var p: f32 = z*0.3490658504;
    return 0.303*sin(p)+0.188*cos(2.0*p+1.34)+0.043*sin(5.0*p);
}
fn rail() -> vec3f {
    var z: f32 = 18.0*fract(uniforms.travel);
    return vec3f(bend(z)+(uniforms.drift-0.5)*0.93,1.837+1.13*(uniforms.altitude-0.5),z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return rail(); }
    return rigOrigin(rail(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.32);
}

// Conservative angular rectangles for each spray and its parent colony.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.y);
    var bank: i32 = i/96;
    i = i%96;
    var arm: i32 = i32(pixel.x);
    var eye: vec3f = camera();
    var lohi: vec4f = vec4f(90.0,90.0,-90.0,-90.0);
    if (bank>0 && !rigChanged()) { return lohi; }
    eye.z += 18.0*f32(bank);
    var right: vec3f = rigDirection(vec3f(1.0,0.0,0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
    var up: vec3f = rigDirection(vec3f(0.0,1.0,0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
    var forward: vec3f = rigDirection(vec3f(0.0,0.0,1.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
    var gene: vec4f = textureLoad(rootTex,vec2i(1,i),0);
    for (var j: i32 = 0; j<8; j++) {
        var ix: i32 = 16*arm+2*j;
        var a: vec4f = textureLoad(stemTex,vec2i(ix,i),0);
        var b: vec3f = textureLoad(stemTex,vec2i(ix+1,i),0).xyz;
        var r: vec3f = vec3f(a.w);
        if (gene.z<0.235 && arm>0) {
            r.y *= 0.22;
            a = vec4f(b,a.w);
        }
        var lo: vec3f = min(a.xyz,b)-r-eye;
        var hi: vec3f = max(a.xyz,b)+r-eye;
        // Project the swept radius along the camera axes. A branch
        // straddling the near plane can cover either side of the frame.
        if (rigChanged()) {
            var u: vec3f = a.xyz-eye;
            var v: vec3f = b-eye;
            var p: vec3f = vec3f(dot(u,right),dot(u,up),dot(u,forward));
            var q: vec3f = vec3f(dot(v,right),dot(v,up),dot(v,forward));
            var ext: vec3f = vec3f(dot(r,abs(right)),dot(r,abs(up)),dot(r,abs(forward)));
            lo = min(p,q)-ext;
            hi = max(p,q)+ext;
            if (hi.z<=0.0) { continue; }
        }
        var z0: f32 = max(0.001,lo.z);
        var z1: f32 = max(0.001,hi.z);
        lohi = vec4f(min(lohi.xy,min(lo.xy/z0,lo.xy/z1)),max(lohi.zw,max(hi.xy/z0,hi.xy/z1)));
        if (gene.z<0.394 && arm>0) { break; }
    }
    return lohi;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
