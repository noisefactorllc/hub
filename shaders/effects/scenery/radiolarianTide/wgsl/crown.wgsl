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
    spines: f32,
    swell: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

// Evaluate the skeletal struts once in polar coordinates. Use the
// nearest competing cell distances to round and flare each junction.
fn draw(pixel: vec2f) -> vec4f {
    var angle: f32 = (pixel.x/768.0-0.5)*6.28318531;
    var latitude: f32 = (pixel.y/384.0-0.5)*3.14159265;
    var distort: vec2f = vec2f(0.044*cos(angle*5.0+latitude*6.0),0.036*sin(angle*4.0-latitude*8.0))*cos(latitude);
    angle += distort.x;
    latitude += distort.y;
    var ring: vec2f = vec2f(cos(angle),sin(angle))*cos(latitude);
    var h: f32 = sin(latitude);
    var rank: vec3f = vec3f(-2.0);
    var dir: vec2f = vec2f(1.0,0.0);
    for (var j: i32 = 0; j<89; j++) {
        var k: f32 = (f32(j)+0.5)/44.5-1.0;
        var score: f32 = h*k+dot(ring,dir)*sqrt(1.0-k*k);
        dir = -0.737369*dir+0.675490*vec2f(-dir.y,dir.x);
        rank.z = max(rank.z,min(rank.y,score));
        rank.y = max(rank.y,min(rank.x,score));
        rank.x = max(rank.x,score);
    }
    var gap: f32 = max(0.0,rank.x-rank.y);
    var node: f32 = exp(-53.0*(rank.x-rank.z));
    var seam: f32 = gap-0.00419-0.025*node;
    var rim: f32 = exp(-87.1*gap);
    return vec4f(seam,node,rim,rank.x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
