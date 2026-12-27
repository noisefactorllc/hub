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
@group(0) @binding(1) var poseTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }

fn arch(a: vec3f, b: vec3f, c: vec3f, u: f32) -> vec3f {
    return mix(mix(a,b,u),mix(b,c,u),u);
}

// The glumes spiral around the live rachis. Each one follows its own
// taper and projects a long fine awn beyond its seed.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.y)*4+1;
    // The near heads from the side and rear arcs follow the front heads.
    if (i>=273) { i += 688; }
    var k: f32 = floor(pixel.x/3.0);
    var a: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var b: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var c: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var seed: f32 = hashCell(vec2i(vec2f(k,f32(i))));
    var turnKey: f32 = hashCell(vec2i(vec2f(k+23.0,f32(i))));
    var u: f32 = (k+0.17+0.661*turnKey)/72.0;
    var p: vec3f = arch(a.xyz,b.xyz,c.xyz,u);
    var axis: vec3f = normalize(mix(b.xyz-a.xyz,c.xyz-b.xyz,u));
    var side: vec3f = normalize(cross(axis,vec3f(0.0,0.0,1.0)));
    var angle: f32 = k*2.399963+6.283*b.w+0.88*seed;
    var radial: vec3f = side*cos(angle)+cross(axis,side)*sin(angle);
    var r: f32 = a.w*(0.36+0.65*sqrt(sat(1.0-sq(2.0*u-1.0))))*(1.0-0.48*u*u);
    var foot: vec3f = p+0.26*r*radial;
    var end: vec3f = foot+radial*r*(0.817+0.884*sq(turnKey))+axis*r*(1.31+1.32*seed);
    if (i32(pixel.x)%3==2) {
        var flex: f32 = 0.16*sin(12.56637*fract(uniforms.time)+4.17*u+b.w);
        var sweep: vec3f = axis*(0.51+0.79*seed)+radial*(0.06+0.43*turnKey);
        var whisker: vec3f = mix(foot,end,0.87)+r*(sweep+vec3f(0.0,flex*uniforms.wind-0.18,0.0));
        return vec4f(whisker,seed);
    }
    if (i32(pixel.x)%3==0) { return vec4f(foot,r*(0.231+0.109*seed)); }
    return vec4f(end,seed);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
