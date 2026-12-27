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
@group(0) @binding(1) var sandTex: texture_2d<f32>;
@group(0) @binding(2) var peakTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }

fn sweep() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn relief(p: vec2f) -> vec4f {
    var q: vec2f = fract(p/42.0+vec2f(0.5,0.0))*768.0-vec2f(0.5);
    var f: vec2f = fract(q);
    var a: vec2i = (vec2i(floor(q))+vec2i(768))%vec2i(768);
    var b: vec2i = (a+vec2i(1))%vec2i(768);
    return mix(mix(textureLoad(sandTex,a,0),textureLoad(sandTex,vec2i(b.x,a.y),0),f.x),
               mix(textureLoad(sandTex,vec2i(a.x,b.y),0),textureLoad(sandTex,b,0),f.x),f.y);
}

// Store each magnetic needle once in its own tile coordinates. A blade
// remains a world-space segment with a separate foot and moving tip.
fn draw(pixel: vec2f) -> vec4f {
    var address: vec2i = vec2i(floor(pixel));
    var index: vec2i = vec2i(address.x/23,address.y%96);
    var tuftCell: vec4f = textureLoad(peakTex,index,0);
    if (tuftCell.y<0.049) { return vec4f(0.0); }
    var ij: vec2f = vec2f(index);
    var k: f32 = f32(address.x%23);
    var h: f32 = hashCell(vec2i(ij+vec2f(k,71.0)));
    var z: f32 = hashCell(vec2i(ij+vec2f(34.0,k)));
    var w: f32 = hashCell(vec2i(ij+vec2f(-k,131.0)));
    var base: vec2f = vec2f(0.219)+(tuftCell.zw-vec2f(4.0))*0.042;
    var o: vec2f = clamp(base+vec2f(w-0.5,z-0.5)*0.227,vec2f(0.029),vec2f(0.398));
    if (address.y<96) {
        var corner: vec2f = 0.4375*ij+vec2f(-20.97265625,0.02734375);
        var f: f32 = relief(corner+o).x-0.019;
        return vec4f(o.x,f,o.y,h);
    }
    var lift: f32 = 0.5+0.5*cos(2.0*sweep()+6.28*hashCell(vec2i(ij)));
    var wind: f32 = 0.041+0.041*lift;
    var strength: f32 = smoothstep(0.049,0.43,tuftCell.y)*(0.31+0.69*uniforms.ferrous);
    var amp: f32 = 0.151+0.351*strength;
    var len: f32 = amp*(0.147+0.853*sq(h))*(0.87+0.13*lift);
    var dest: vec2f = clamp(o+vec2f((wind+(w-0.31)*0.19)*(0.19+h),0.24*(z-0.57)),vec2f(0.021),vec2f(0.416));
    return vec4f(dest.x-o.x,len,dest.y-o.y,z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
