// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    heat: f32,
    glaze: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

// Drainage follows the switch in the lane. Edge boulders and inset
// fragments are measured in the same height field as the fired pavers.
fn bend(z: f32) -> f32 {
    var front: f32 = -0.331+0.317*sin(0.67*z+0.71)+0.191*sin(z*1.031);
    var farLane: f32 = -0.219+0.791*sin(z*0.671)+0.39*cos(z*0.39-1.0);
    return mix(front,farLane,smoothstep(5.0,11.0,z));
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(192.5,0.5))/vec2f(80.0,48.0);
    var x: f32 = p.x-bend(p.y);
    var moss: f32 = noise2(p*3.91);
    var grit: f32 = noise2(p*19.37);
    var verge: f32 = smoothstep(0.411,1.191,abs(x)+0.237*(moss-0.391));
    var bank: f32 = verge*smoothstep(1.137,3.91,p.y);
    var rise: f32 = smoothstep(7.71,12.71,p.y);
    var shelf: f32 = floor((p.y+0.197*x+0.13*moss)*1.31);
    var stair: f32 = 0.141*(shelf-12.0)-0.081*(p.y-9.71);
    var st: vec2f = p*mix(vec2f(3.27,5.391),vec2f(1.93,3.81),rise);
    st.x += 0.131*sin(p.y*0.731)+0.271*noise2(p*0.81);
    st.y += 0.077*sin(1.31*p.x+0.69*p.y)+0.057*(grit-0.5);
    st.x += 0.51*floor(st.y)+0.171*hashCell(vec2i(vec2f(floor(st.y),7.0)));
    var seed: f32 = hashCell(vec2i(floor(st)));
    var edge: vec2f = fract(st)-vec2f(0.5);
    var margin: f32 = min(0.5-abs(edge.y),(0.5-abs(edge.x))*1.71);
    var bevel: f32 = smoothstep(-0.031,0.113,margin+0.061*(grit-0.53));
    var base: f32 = 0.023+0.017*seed+0.019*(seed-0.47)*edge.x+0.011*(moss-0.5);
    var bed: f32 = base-0.017*(1.0-bevel)+0.0037*(grit-0.5);
    var shard: vec2f = p*2.391;
    var fire: f32 = hashCell(vec2i(floor(shard)+vec2f(11.0)));
    var q: vec2f = turn(fract(shard)-vec2f(0.5),6.28*fire);
    var gap: f32 = max(length(q+vec2f(0.071,0.0))-0.31,max(-q.x+0.071*q.y-0.141,abs(q.y)-0.111-0.57*q.x));
    var mask: f32 = step(0.571,fire)*(1.0-smoothstep(-0.039,0.037,gap));
    bed = mix(bed,0.057+0.067*q.y+0.119*q.x*q.x,mask);
    var chock: f32 = 0.0;
    for (var j: i32 = 0; j<2; j++) {
        var grid: vec2f = p*(2.431+3.71*f32(j));
        var cell: vec2f = floor(grid);
        var d: vec2f = fract(grid)-vec2f(0.5);
        var k: f32 = hashCell(vec2i(cell+vec2f(71.0)));
        var b: f32 = sqrt(max(0.0,0.253-dot(d,d)));
        chock += b*(0.29+0.31*k)/(1.0+1.73*f32(j));
    }
    var depth: f32 = bank*(0.017+0.791*chock+0.059*(grit-0.51))*smoothstep(1.73,8.1,p.y);
    var left: f32 = smoothstep(-0.841,-0.17,-p.x-1.91);
    var support: f32 = smoothstep(0.21,0.93,p.x+0.17*(moss-0.5));
    var slope: f32 = smoothstep(2.57,4.57,p.y);
    bed += depth*mix(1.0-0.91*left,1.0,smoothstep(7.31,11.31,p.y))+rise*stair;
    bed += support*(0.571*chock+0.101*moss+0.031*grit)*(1.0-0.919*rise);
    bed += 0.29*left*chock*slope;
    bed += (0.039+0.23*chock)*verge*rise;
    bed += 0.031*verge*(grit-0.5)+0.019*rise*moss;
    var underShelf: f32 = smoothstep(0.701,0.913,p.x)*(1.0-smoothstep(3.611,4.323,p.y));
    bed = mix(bed,min(bed,0.551-0.117*p.y+0.071*(moss-0.5)),underShelf);
    return vec4f(bed,seed,bevel*(1.0-bank)+0.51*bank,mask*(1.0-bank));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
