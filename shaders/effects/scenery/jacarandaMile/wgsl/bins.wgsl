// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    flowers: f32,
    breeze: f32,
    sunlight: f32,
    petals: f32,
    wetness: f32,
    lamps: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var woodTex: texture_2d<f32>;

fn season() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn street(z: f32) -> f32 {
    var a: f32 = 6.28318530718 * fract(z / 40.0);
    return 0.78 * sin(a - 0.17) + 0.14 * cos(a * 2.0 + 1.271);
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

fn rigFrame(p: vec3f) -> vec3f {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3f(1.0,1.0,-1.0);
}

fn authoredEye() -> vec3f {
    var z: f32 = 40.0*fract(uniforms.travel);
    return vec3f(street(z)-0.711+1.291*(uniforms.approach-0.5),0.974+0.966*uniforms.altitude+0.039*sin(4.0*season()),z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var eye: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.11);
    // Follow the grade below the kerb and clear the balconies on a lateral crane.
    var grade: f32 = 0.201+12.21*smoothstep(5.81,8.31,abs(eye.x));
    var lift: f32 = max(0.0,0.91-abs(eye.y-grade));
    eye.y = max(eye.y,grade)+lift*lift/3.64;
    eye.z = 40.0*fract(eye.z/40.0);
    return eye;
}
fn draw(pixel: vec2f) -> vec4f {
    var tree: i32 = i32(pixel.x)/56;
    var intervals: vec2f = vec2f(28.0,23.0);
    var mirrorEye: f32 = step(46.0,pixel.y);
    var tile: vec2f = floor(pixel)-vec2f(56.0*f32(tree),46.0*mirrorEye);
    var dy: f32 = 2.0*camera().y*mirrorEye;
    var lo: vec2f = tile/intervals-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0)/intervals;
    var low: vec2f = vec2f(1.0)-abs(lo);
    var high: vec2f = vec2f(1.0)-abs(hi);
    var h: vec2f = sqrt(high*high+hi*hi);
    var l: vec2f = sqrt(low*low+lo*lo);
    var words: vec4f = vec4f(0.0);
    var reach: f32 = 64.0+55.0*(1.0-smoothstep(0.36,0.85,rigFov()));
    // Each bit also covers the same branch one avenue length behind the eye.
    let bothWays = rigChanged() && textureLoad(woodTex,vec2i(0,2*tree),0).z>8.0;
    for (var lane: i32 = 0; lane < 4; lane++) {
        var mask: u32 = 0u;
        for (var j: i32 = 0; j < 24; j++) {
            var k: i32 = 24*lane+j;
            for (var copyIndex: i32 = 0; copyIndex < 4; copyIndex++) {
                if (copyIndex >= 2 && rigFov()>=0.85) { break; }
                if (copyIndex == 1 && !bothWays) { continue; }
                var a: vec4f = textureLoad(woodTex,vec2i(k,2*tree),0);
                var b: vec4f = textureLoad(woodTex,vec2i(k,2*tree+1),0);
                // On a long lens include the next grove in each direction.
                var shiftZ: f32 = 0.0;
                if (copyIndex == 1) { shiftZ = -80.0; }
                if (copyIndex == 2) { shiftZ = 80.0; }
                if (copyIndex == 3) {
                    shiftZ = -80.0;
                    if (bothWays) { shiftZ -= 80.0; }
                }
                a.z += shiftZ;
                b.z += shiftZ;
                a.y += dy;
                b.y += dy;
                if (rigChanged()) {
                    a.y *= 1.0-2.0*mirrorEye;
                    b.y *= 1.0-2.0*mirrorEye;
                    a = vec4f(rigFrame(a.xyz),a.w);
                    b = vec4f(rigFrame(b.xyz),b.w);
                    a.y *= 1.0-2.0*mirrorEye;
                    b.y *= 1.0-2.0*mirrorEye;
                }
                if (k>=44 && k<90) { b.w *= 0.73+0.391*uniforms.flowers; }
                if (max(a.z+a.w,b.z+b.w)<0.0 || min(a.z-a.w,b.z-b.w)>reach) { continue; }
                var nearL: vec2f = max(a.xy*low-a.z*lo+l*a.w,b.xy*low-b.z*lo+l*b.w);
                var nearR: vec2f = max(a.z*hi-a.xy*high+h*a.w,b.z*hi-b.xy*high+h*b.w);
                if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))> -0.021) {
                    mask = mask | (1u<<u32(j));
                }
            }
        }
        words[lane] = f32(mask);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
