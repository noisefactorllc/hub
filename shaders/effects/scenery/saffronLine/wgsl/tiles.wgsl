// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    curve: f32,
    snowline: f32,
    sunburst: f32,
    gold: f32,
    windage: f32,
    needles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rootsTex: texture_2d<f32>;

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }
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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
fn saffronView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn lineZ() -> f32 {
    if (!rigChanged()) { return 48.0*fract(uniforms.travel); }
    var advance: f32 = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0).z;
    return 48.0*fract(uniforms.travel+advance/48.0);
}
fn curveX(z: f32) -> f32 {
    return 0.0043*z*z*(0.58+0.89*uniforms.curve);
}

// Behind the camera, the same root record lies one period earlier.
// Convert its x coordinate back to rail space before bending it again.
fn rearTree(tree: vec4f) -> vec4f {
    var other: vec4f = tree;
    if (tree.z>2.26) {
        other.z -= 48.0;
        other.x += curveX(other.z)-curveX(tree.z);
    }
    return other;
}


fn shotOrigin() -> vec3f {
    var t: f32 = clockPhase();
    var sway: f32 = sin(6.0*t+0.61)*0.025+sin(t*4.0)*0.037;
    return vec3f(-0.218+0.38*(uniforms.approach-0.5)+sway,1.34+0.51*(uniforms.altitude-0.5)+0.013*sin(t*8.0),0.0);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    // Leave space for the catenary on the lake side. On the uphill
    // side climb over the cut before the camera reaches the larches.
    var dx: f32 = max(0.0,abs(eye.x)-0.79);
    var shoulder: f32 = mix(0.65,1.44,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(abs(eye.x),0.79)+dx/(1.0+dx/shoulder));
    var uphill: f32 = smoothstep(0.97,1.95,eye.x);
    eye.y = max(0.41,eye.y)+uphill*(1.62+1.09*max(0.0,eye.x-1.32));
    eye.z = 0.0;
    return eye;
}

fn draw(pixel: vec2f) -> vec4f {
    var lo: vec2f = (floor(pixel)-vec2f(48.0,40.0))*0.03125;
    var hi: vec2f = lo+vec2f(0.03125);
    // The edge texels represent unbounded slopes on both hemispheres.
    var boundary: f32 = 99.0;
    if (rigChanged()) { boundary = 1e20; }
    if (lo.x < -1.499) { lo.x = -boundary; }
    if (hi.x > 1.499) { hi.x = boundary; }
    if (lo.y < -1.249) { lo.y = -boundary; }
    if (hi.y > 1.249) { hi.y = boundary; }
    var eye: vec3f = camera();
    var mask: vec4f = vec4f(0.0);
    // Interleave the banks in camera order. Begin in the cell at
    // the wrap, so every candidate at the near end is visited.
    var start: i32 = (i32(floor((lineZ()+45.74)*0.5)))%24;
    for (var k: i32 = 0; k < 4; k++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j < 24; j++) {
            var rank: i32 = k*6+j/4;
            var i: i32 = (j%4)*24+(start+rank)%24;
            var tree: vec4f = textureLoad(rootsTex,vec2i(0,i),0);
            for (var side: i32 = 0; side<2; side++) {
                var rel: vec3f = tree.xyz-eye;
                if (side==1) {
                    if (!rigChanged()) { break; }
                    rel = rearTree(tree).xyz-eye;
                    rel.z = -rel.z;
                }
                var span: f32 = 0.229*tree.w;
                var nearD: f32 = max(0.001,rel.z-span);
                var farD: f32 = rel.z+span;
                if (rigChanged()) {
                    if (farD<0.0 || rel.z>44.0) { continue; }
                    nearD = max(0.00000001,rel.z-span);
                    farD = max(nearD,farD);
                } else if (farD < 0.03 || rel.z > 44.0) { continue; }
                var a: vec2f = rel.xy-vec2f(span,0.031*tree.w);
                var b: vec2f = rel.xy+vec2f(span,1.023*tree.w);
                var bot: vec2f = min(a/nearD,a/farD);
                var top: vec2f = max(b/nearD,b/farD);
                if (bot.x < hi.x && bot.y < hi.y && top.x >= lo.x && top.y >= lo.y) {
                    bits = bits | (1u << u32(j));
                    break;
                }
            }
        }
        mask[k] = f32(bits);
    }
    return mask;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
