// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    pulse: f32,
    tide: f32,
    radiance: f32,
    sunlight: f32,
    coral: f32,
    particles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var branchTex: texture_2d<f32>;

// Intersect separate row and column masks in the two consumers.
// A capsule touching a tile must overlap both projected intervals.
fn draw(pixel: vec2f) -> vec4f {
    var row: i32 = i32(pixel.x);
    var horizontal: bool = pixel.y>128.0;
    var axis: f32 = (pixel.y-92.0)/111.0;
    if (horizontal) { axis = (pixel.y-320.0)/55.5; }
    var field: vec4f = vec4f(0.0);
    var aa: f32 = 0.00872;
    if (horizontal) { aa = 0.0132; }
    // Live views use the full grid, compacting each screen coordinate
    // by x/(1+abs(x)) so that tall frames also fit in the bank.
    var extent: f32 = 64.0;
    var center: f32 = pixel.y-64.0;
    if (horizontal) {
        extent = 192.0;
        center = pixel.y-320.0;
    }
    var limits: vec2f = (vec2f(center)+vec2f(-0.5,0.5))/extent;
    limits = limits/max(vec2f(0.00001),vec2f(1.0)-abs(limits))+vec2f(-0.0041,0.0041);
    var slope: vec2f = (abs(limits)+vec2f(0.081))/0.519;
    var reach: vec2f = sqrt(vec2f(1.0)+slope*slope);
    for (var k: i32 = 0; k<3; k++) {
        var mask: u32 = 0u;
        for (var j: i32 = 0; j<21; j++) {
            var node: i32 = 1+k*21+j;
            var a: vec4f = textureLoad(branchTex,vec2i(node/2,row),0);
            var b: vec4f = textureLoad(branchTex,vec2i(node,row),0);
            if (a.w==0.0 || b.w==0.0) { continue; }
            if (a.w<0.0) {
                // Test the swept radius against the two side planes
                // before division. A fork may straddle the near plane.
                var radius: f32 = max(-a.w,-b.w)*(1.0+0.691*step(32.0,f32(node)));
                if (max(a.z,b.z)*0.519+radius<=0.0) { continue; }
                var ends: vec2f = vec2f(a.y,b.y);
                if (horizontal) { ends = vec2f(a.x,b.x); }
                var depths: vec2f = vec2f(a.z,b.z);
                var lowEdge: vec2f = ends-depths*limits.x;
                var highEdge: vec2f = ends-depths*limits.y;
                if (max(lowEdge.x,lowEdge.y)< -radius*reach.x ||
                    min(highEdge.x,highEdge.y)>radius*reach.y) { continue; }
            } else {
                var r: f32 = max(a.w,b.w*(1.0+0.691*step(32.0,f32(node))));
                var span: vec2f = vec2f(a.y,b.y);
                if (horizontal) { span = vec2f(a.x,b.x); }
                if (axis+aa<min(span.x,span.y)-r || axis-aa>max(span.x,span.y)+r) { continue; }
            }
            mask = mask | (1u<<u32(j));
        }
        field[k] = f32(mask);
    }
    return field;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
