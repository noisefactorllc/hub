// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunset: f32,
    storm: f32,
    curl: f32,
    ferrous: f32,
    sway: f32,
    charge: f32,
    buoyancy: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rootTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var tree: i32 = i32(pixel.x)/56;
    var intervals: vec2f = vec2f(28.0,23.0);
    // Project each hemisphere into its own rows. Fold only the Z
    // coordinate so the same angular half-spaces work on both sides.
    var rear: i32 = i32(pixel.y)/46;
    var side: f32 = 1.0-2.0*f32(rear);
    var bundle: i32 = tree-tree%16+tree%8+8;
    var reach: vec4f = textureLoad(rootTex,vec2i(79,2*bundle),0);
    if (reach.z<0.001) { return vec4f(0.0); }
    if (reach.w<=0.0 && (rear!=0 || tree>=16)) { return vec4f(0.0); }
    if (side*reach.x+reach.y<0.0) { return vec4f(0.0); }
    var tile: vec2f = floor(pixel)-vec2f(56.0*f32(tree),46.0*f32(rear));
    var lo: vec2f = tile/intervals-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0)/intervals;
    var low: vec2f = vec2f(1.0)-abs(lo);
    var high: vec2f = vec2f(1.0)-abs(hi);
    var h: vec2f = sqrt(high*high+hi*hi);
    var l: vec2f = sqrt(low*low+lo*lo);
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane < 4; lane++) {
        var mask: u32 = 0u;
        for (var j: i32 = 0; j < 20; j++) {
            var k: i32 = 20*lane+j;
            if (k>=72 && tree%16>=8) { break; }
            var a: vec4f = textureLoad(rootTex,vec2i(k,2*tree),0);
            var b: vec4f = textureLoad(rootTex,vec2i(k,2*tree+1),0);
            a.z *= side;
            b.z *= side;
            var pad: f32 = 0.031+max(a.z,b.z)*(0.011+0.001*uniforms.charge);
            if (reach.w>0.0) {
                // At grazing angles the halo footprint grows with
                // distance along the ray, not the projected depth.
                pad = 0.031+max(length(a.xyz),length(b.xyz))*(0.011+0.001*uniforms.charge);
            }
            a.w += pad;
            b.w += pad;
            if (max(a.z+a.w,b.z+b.w)<0.0 || min(a.z-a.w,b.z-b.w)>58.0) { continue; }
            var nearL: vec2f = max(a.xy*low-a.z*lo+l*a.w,b.xy*low-b.z*lo+l*b.w);
            var nearR: vec2f = max(a.z*hi-a.xy*high+h*a.w,b.z*hi-b.xy*high+h*b.w);
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))> -0.021) {
                mask = mask | (1u<<u32(j));
            }
        }
        words[lane] = f32(mask);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
