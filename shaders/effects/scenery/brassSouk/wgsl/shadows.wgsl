// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    lanterns: f32,
    sunbeams: f32,
    brass: f32,
    incense: f32,
    glaze: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var stockTex: texture_2d<f32>;

fn stockCell(lane: i32, row: i32) -> vec2i {
    return vec2i(lane+4*(row/1152),row%1152);
}

fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

// Project each stall's inventory onto its plaster pier and the aisle.
// A cell overlaps its neighbours so occlusion can cross a bay boundary.
fn draw(pixel: vec2f) -> vec4f {
    var sector: i32 = i32(pixel.x)/128;
    var side: i32 = i32(pixel.y)/128;
    var q: vec2f = (pixel-vec2f(f32(sector),f32(side))*128.0)/32.0;
    var z: f32 = 4.0*f32(sector)+q.x;
    var first: f32 = floor(textureLoad(stockTex,stockCell(0,0),0).z/4.0);
    var wall: f32 = 0.0;
    var ground: f32 = 0.0;
    var warmth: f32 = 0.0;
    for (var k: i32 = -1; k<=1; k++) {
        if ((k==-1 && q.x>0.94) || (k==1 && q.x<3.06)) { continue; }
        var row: i32 = 192*i32(wrapMod(f32(sector+k)-first,6.0))+96*side;
        for (var i: i32 = 34; i<82; i++) {
            if (i>=48 && i<70) { continue; }
            var pos: vec4f = textureLoad(stockTex,stockCell(0,row+i),0);
            var scale: vec4f = textureLoad(stockTex,stockCell(1,row+i),0);
            var along: f32 = wrapMod(z-pos.z+12.0,24.0)-12.0;
            if (abs(along)>scale.z+0.73) { continue; }
            var nearX: f32 = abs(pos.x);
            var height: f32 = pos.y;
            if (i<48 && nearX<2.781) {
                var dy: f32 = q.y-height;
                var rr: f32 = length(vec2f(dy+0.041,along-0.037))/scale.y;
                wall = max(wall,(1.0-smoothstep(0.83,1.731,rr))*0.83);
            }
            if (height<0.61) {
                var v: vec2f = vec2f(q.y-nearX,along);
                var size: f32 = 0.73*scale.z+0.071;
                ground = max(ground,(1.0-smoothstep(0.46,1.77,length(v)/size))*0.93);
            }
        }
        {
            for (var i: i32 = 90; i<=92; i = i+2) {
                var p: vec3f = textureLoad(stockTex,stockCell(0,row+i),0).xyz;
                var d: f32 = wrapMod(z-p.z+12.0,24.0)-12.0;
                warmth += 0.111*(1.0-smoothstep(1.33,1.913,abs(d)))/(0.067+sq(q.y-p.y)+d*d);
            }
        }
    }
    return vec4f(1.0-wall,1.0-ground,warmth,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
