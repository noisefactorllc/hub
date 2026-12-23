// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunset: f32,
    lightning: f32,
    rain: f32,
    spines: f32,
    wind: f32,
    blossoms: f32,
    petals: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var ribsTex: texture_2d<f32>;
@group(0) @binding(2) var budsTex: texture_2d<f32>;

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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn camera() -> vec3f {
    var t: f32 = tau();
    var x: f32 = 1.61*(uniforms.travel-0.5)+0.067*sin(2.0*t);
    var z: f32 = 1.88*(uniforms.approach-0.5)+0.118*cos(3.0*t);
    return vec3f(x,0.653+1.52*uniforms.altitude+0.027*sin(3.0*t),z);
}
// The camera can orbit a point in the valley. Keep the authored
// lens tilt and the roll of the rising shot in film space.
fn heading() -> vec3f {
    var angle: f32 = 0.19*(uniforms.travel-0.5)-0.026*sin(tau());
    return vec3f(-sin(angle),0.0,cos(angle));
}
fn steer(ray: vec3f) -> vec3f {
    var h: vec3f = heading();
    return rigDirection(ray,vec3f(h.z,0.0,-h.x),vec3f(0.0,1.0,0.0),h);
}
fn station() -> vec3f {
    var h: vec3f = heading();
    return rigOrigin(camera(),vec3f(h.z,0.0,-h.x),vec3f(0.0,1.0,0.0),h,5.0);
}
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
fn valleyDepth(z: f32, side: i32) -> f32 {
    if (side>0) { return -2.8-z; }
    return z;
}

fn draw(pixel: vec2f) -> vec4f {
    var page: i32 = i32(floor(pixel.x/96.0));
    var lo: vec2f = (floor(pixel)-vec2f(96.0*f32(page)+48.0,40.0))*0.03125;
    var hi: vec2f = lo+vec2f(0.03125);
    if (lo.x < -1.499) { lo.x = -99.0; }
    if (hi.x > 1.499) { hi.x = 99.0; }
    if (lo.y < -1.249) { lo.y = -99.0; }
    if (hi.y > 1.249) { hi.y = 99.0; }
    var halfIndex: i32 = page/8;
    if (halfIndex>0 && !rigChanged()) { return vec4f(0.0); }
    page -= halfIndex*8;
    lo *= rigFov();
    hi *= rigFov();
    var a: vec2f = sqrt(vec2f(1.0)+lo*lo);
    var b: vec2f = sqrt(vec2f(1.0)+hi*hi);
    var bins: vec4f = vec4f(0.0);
    var eye: vec3f = station();
    // Rotate each boundary once. All plants in the bin share its planes.
    var axisX: vec3f = vec3f(1.0,0.0,0.0);
    var axisY: vec3f = vec3f(0.0,1.0,0.0);
    var axisZ: vec3f = vec3f(0.0,0.0,1.0);
    if (rigChanged()) {
        axisX = steer(axisX);
        axisY = steer(axisY);
        axisZ = steer(axisZ);
        // Bound world depth by the extreme corner rays of this bin.
        var z0: vec2f = lo*vec2f(axisX.z,axisY.z);
        var z1: vec2f = hi*vec2f(axisX.z,axisY.z);
        var nearZ: vec2f = min(z0,z1);
        var farZ: vec2f = max(z0,z1);
        if (axisZ.z+nearZ.x+nearZ.y>0.0001 && eye.z> -3.2 && halfIndex>0) { return vec4f(0.0); }
        if (axisZ.z+farZ.x+farZ.y< -0.0001 && eye.z<0.4 && halfIndex==0) { return vec4f(0.0); }
    }
    var leftEdge: vec3f = axisX-lo.x*axisZ;
    var bottomEdge: vec3f = axisY-lo.y*axisZ;
    var rightEdge: vec3f = hi.x*axisZ-axisX;
    var topEdge: vec3f = hi.y*axisZ-axisY;
    for (var k: i32 = 0; k < 4; k++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j < 24; j++) {
            var i: i32 = page*96+k*24+j;
            if (page >= 6) {
                var u: i32 = i-576+halfIndex*192;
                var bud: vec4f = textureLoad(budsTex,vec2i(0,u),0);
                var e: vec3f = bud.xyz-eye;
                var m: vec3f = textureLoad(budsTex,vec2i(2,u),0).xyz-eye;
                var p: vec3f = textureLoad(budsTex,vec2i(3,u),0).xyz-eye;
                var size: f32 = max(1.82*bud.w+0.017,0.164);
                var stem: f32 = size;
                if (u-halfIndex*192 < 138 && valleyDepth(bud.z,halfIndex) < 3.51) { stem = max(stem,0.381); }
                var backMin: vec2f = max(vec2f(dot(leftEdge,m),dot(bottomEdge,m)),vec2f(dot(leftEdge,p),dot(bottomEdge,p)));
                var backMax: vec2f = max(vec2f(dot(rightEdge,m),dot(topEdge,m)),vec2f(dot(rightEdge,p),dot(topEdge,p)));
                var q: vec2f = min(max(vec2f(dot(leftEdge,e),dot(bottomEdge,e))+a*size,backMin+a*stem),max(vec2f(dot(rightEdge,e),dot(topEdge,e))+b*size,backMax+b*stem));
                if (min(q.x,q.y) >= -0.0001) { bits = bits | (1u << u32(j)); }
                continue;
            }
            i += halfIndex*576;
            var root: vec4f = textureLoad(ribsTex,vec2i(0,i),0);
            var r: vec3f = root.xyz-eye;
            var s: vec3f = textureLoad(ribsTex,vec2i(1,i),0).xyz-eye;
            var width: f32 = 1.21*root.w;
            var below: vec2f = max(vec2f(dot(leftEdge,r),dot(bottomEdge,r)),vec2f(dot(leftEdge,s),dot(bottomEdge,s)))+a*width;
            var above: vec2f = max(vec2f(dot(rightEdge,r),dot(topEdge,r)),vec2f(dot(rightEdge,s),dot(topEdge,s)))+b*width;
            if (min(min(below.x,below.y),min(above.x,above.y)) >= -0.0001) {
                bits = bits | (1u << u32(j));
            }
        }
        bins[k] = f32(bits);
    }
    return bins;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
