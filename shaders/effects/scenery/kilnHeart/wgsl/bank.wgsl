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
    incline: f32,
    lift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var speckTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var groupId: i32 = i32(pixel.x)/54;
    var tile: vec2f = floor(pixel)+vec2f(0.5)-vec2f(54.0*f32(groupId),0.0);
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<20; j++) {
            var i: i32 = groupId*80+20*lane+j;
            var drop: vec4f = textureLoad(speckTex,vec2i(1,i),0);
            if (drop.x>=4096.0) {
                var bounds: vec2f = drop.xy-vec2f(4096.0);
                var lower: vec2f = floor(bounds/64.0);
                var upper: vec2f = bounds-64.0*lower+vec2f(1.0);
                if (drop.z>0.0 && tile.x>=lower.x && tile.y>=lower.y && tile.x<upper.x && tile.y<upper.y) {
                    bits = bits | (1u<<u32(j));
                }
                continue;
            }
            var d: vec2f = abs(tile-drop.xy);
            if (max(d.x,d.y)<2.091 && drop.z>0.0) {
                var body: vec4f = textureLoad(speckTex,vec2i(0,i),0);
                var size: f32 = 4.41*(body.w+0.00063*abs(length(body.xyz)-2.1-16.1*uniforms.focus));
                var guard: f32 = size*max(31.0+31.0*abs(body.x/body.z),29.0+29.0*abs(body.y/body.z))/(body.z-size);
                if (max(d.x,d.y)<0.501+guard) { bits = bits | (1u<<u32(j)); }
            }
        }
        words[lane] = f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
