// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    wind: f32,
    ember: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var boundsTex: texture_2d<f32>;
@group(0) @binding(2) var bristleTex: texture_2d<f32>;

// Mask out whole heads before testing individual kernel hulls. Each
// channel carries an exact set of candidates on both graphics APIs.
fn draw(pixel: vec2f) -> vec4f {
    var x: i32 = i32(pixel.x);
    var y: i32 = i32(pixel.y);
    var head: i32 = x/96+12*(y/80);
    if (head>=140) { return vec4f(0.0); }
    var stem: i32 = head;
    if (head>=68) { stem += 172; }
    var a: vec2f = (vec2f(f32(x%96),f32(y%80))-vec2f(48.0,40.0))/32.0;
    var b: vec2f = a+vec2f(0.03125);
    if (a.x< -1.49) { a.x = -100.0; }
    if (a.y< -1.24) { a.y = -100.0; }
    if (b.x>1.49) { b.x = 100.0; }
    if (b.y>1.24) { b.y = 100.0; }
    var hull: vec4f = textureLoad(boundsTex,vec2i(0,stem*4+1),0);
    if (a.x>=hull.z || a.y>=hull.w || b.x<=hull.x || b.y<=hull.y) { return vec4f(0.0); }
    var masks: vec4f = vec4f(0.0);
    for (var k: i32 = 0; k<3; k++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<24; j++) {
            var rect: vec4f = textureLoad(bristleTex,vec2i(k*24+j,head),0);
            if (a.x<rect.z && a.y<rect.w && b.x>rect.x && b.y>rect.y) {
                bits = bits | (1u<<u32(j));
            }
        }
        masks[k] = f32(bits);
    }
    return masks;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
