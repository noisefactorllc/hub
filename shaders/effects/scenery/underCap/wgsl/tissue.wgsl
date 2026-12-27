// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    filaments: f32,
    fluting: f32,
    spread: f32,
    undulation: f32,
    transmission: f32,
    dew: f32,
    veil: f32,
    focus: f32,
    aperture: f32,
    drift: f32,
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

fn sq(a: f32) -> f32 { return a*a; }

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn curl(a: f32, t: f32) -> f32 {
    var lobe: f32 = 0.261*sin(3.0*a+0.313*sin(t)+0.71)+0.213*cos(5.0*a+0.57);
    var wave: f32 = 0.111*sin(9.0*a-0.41)+0.083*cos(14.0*a+0.31*sin(2.0*t));
    return lobe+wave+0.037*sin(23.0*a)+0.019*cos(41.0*a);
}
fn border(a: f32) -> f32 {
    return 2.451+0.163*sin(3.0*a-0.971)+0.119*cos(7.0*a-1.31)+0.071*sin(13.0*a+1.0)+0.033*cos(21.0*a);
}

// Each parent sends two shorter ribs out along the moist underside.
// The fork emerges from its own parent, then thins to a vein.
fn draw(pixel: vec2f) -> vec4f {
    var a: f32 = pixel.x*(6.28318530718/1536.0);
    var u: f32 = pixel.y/256.0;
    var ring: vec2f = vec2f(cos(a),sin(a));
    var bend: f32 = noise2(4.37*ring+vec2f(u*2.71,0.71*u));
    var warp: f32 = noise2(17.9*ring+vec2f(4.31*u));
    var f: f32 = 6.52535267*a+0.797*bend+0.193*sin(13.0*a+u*3.11)+0.149*warp;
    var seed: f32 = noise2(6.9*ring+vec2f(31.0));
    var branch: f32 = smoothstep(0.239,0.639,u+0.371*(bend-0.511)+0.151*(warp-0.47));
    var split: f32 = smoothstep(0.437,0.829,u+0.331*(seed-0.47));
    var major: f32 = abs(fract(f)-0.5);
    var minor: f32 = abs(fract(f+branch*(0.369+0.143*seed))-0.5);
    var twig: f32 = abs(fract(f-split*(0.237+0.061*warp))-0.5);
    var ridge: f32 = min(major,min(minor+0.121*(1.0-branch),twig+0.119*(1.0-split)));
    var gill: f32 = exp(-sq(ridge*(6.71+6.3*u)));
    var vein: f32 = pow(max(0.0,cos(37.69911*f+warp*4.71)),6.0);
    var fibre: f32 = smoothstep(0.121,0.431,u)*(1.0-smoothstep(0.691,0.963,u));
    var rib: f32 = fibre*(0.051*gill+0.0057*vein)*(0.391+0.911*uniforms.fluting);
    return vec4f(rib,gill,curl(a,phase()),border(a));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
