// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    weathering: f32,
    rain: f32,
    focus: f32,
    lamps: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rigTex: texture_2d<f32>;

fn cycle() -> f32 { return fract(uniforms.time)*6.28318530718; }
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

fn authoredEye() -> vec3f {
    var t: f32 = cycle();
    return vec3f(0.351+0.537*(uniforms.travel-0.5),0.871+0.319*(uniforms.altitude-0.5)+0.027*sin(4.0*t),2.117*(uniforms.approach-0.5)+0.231*sin(2.0*t));
}
fn camera() -> vec3f {
    var origin: vec3f = authoredEye();
    if (!rigChanged()) { return origin; }
    var pos: vec3f = rigOrigin(origin,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),12.0);
    // Follow the graving dock when low. The side tracks rise past the
    // hull and the crane rail to carry the camera over the quay.
    var clearance: f32 = max(0.0,0.46-pos.y);
    pos.y += clearance*clearance/(clearance+0.23);
    var basin: f32 = smoothstep(-18.0,-8.0,pos.z)*(1.0-smoothstep(62.0,83.0,pos.z));
    var port: f32 = smoothstep(1.18,5.7,-pos.x);
    var hull: f32 = smoothstep(1.03,4.5,pos.x)*(1.0-smoothstep(12.0,21.0,pos.x));
    var quay: f32 = smoothstep(10.0,16.5,pos.x);
    var lift: f32 = max(11.63*port,max(14.77*hull,9.27*quay));
    lift *= 1.0-smoothstep(28.0,61.0,abs(pos.x));
    var height: f32 = basin*lift;
    var climb: f32 = max(0.0,height+0.9-pos.y);
    pos.y += smoothstep(0.0,1.21,height)*climb*climb/(0.81+climb);
    // A rising lateral track skims the curved plating before clearing
    // the hatch coamings. Keep the eye outside the metal on the way up.
    var side: f32 = 0.657+0.041*(pos.y-7.919)*(pos.y-7.919)+0.00141*(pos.z-22.51)*(pos.z-22.51);
    var approachEdge: f32 = smoothstep(-10.7,-4.0,pos.z)*(1.0-smoothstep(61.0,67.0,pos.z));
    var rail: f32 = smoothstep(0.03,0.71,hull)*(1.0-smoothstep(12.97,14.53,pos.y));
    var drift: f32 = max(0.0,pos.x-side+0.211);
    pos.x -= rail*approachEdge*drift*drift/(0.087+drift);
    return pos;
}
// Each tree has a direction atlas for the real eye and another for the
// reflected eye. Pack the signed X, Y and Z face pairs side by side.
fn draw(pixel: vec2f) -> vec4f {
    var tree: i32 = i32(pixel.x)/56;
    var tileX: i32 = i32(pixel.x)-56*tree;
    var face: i32 = min(tileX/18,2);
    var side: i32 = i32(pixel.y)/23;
    var span: f32 = 18.0;
    if (face==2) { span = 20.0; }
    var eye: vec3f = camera();
    if (side>=2) { eye.y = -eye.y; }
    var tile: vec2f = vec2f(f32(tileX-18*face),f32(i32(pixel.y)-23*side));
    var size: vec2f = vec2f(span,23.0);
    var lo: vec2f = 2.0*tile/size-vec2f(1.0);
    var hi: vec2f = 2.0*(tile+vec2f(1.0))/size-vec2f(1.0);
    var l: vec2f = sqrt(vec2f(1.0)+lo*lo);
    var h: vec2f = sqrt(vec2f(1.0)+hi*hi);
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane < 4; lane++) {
        var mask: u32 = 0u;
        for (var j: i32 = 0; j < 20; j++) {
            var k: i32 = 20*lane+j;
            var a: vec4f = textureLoad(rigTex,vec2i(k,2*tree),0);
            var b: vec4f = textureLoad(rigTex,vec2i(k,2*tree+1),0);
            a -= vec4f(eye,0.0);
            b -= vec4f(eye,0.0);
            if (face==0) { a = a.zyxw; b = b.zyxw; }
            if (face==1) { a = a.xzyw; b = b.xzyw; }
            if (side%2==1) { a.z = -a.z; b.z = -b.z; }
            // Expand each half-space by the cable radius and the maximum
            // pixel filter. Keep segments straddling the eye or waterline.
            var radius: f32 = max(a.w,b.w)+0.081;
            if (max(a.z,b.z)+radius<=0.0) { continue; }
            var nearL: vec2f = max(a.xy-a.z*lo,b.xy-b.z*lo)+l*radius;
            var nearR: vec2f = max(a.z*hi-a.xy,b.z*hi-b.xy)+h*radius;
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))>=0.0) {
                mask = mask | (1u<<u32(j));
            }
        }
        words[lane] = f32(mask);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
