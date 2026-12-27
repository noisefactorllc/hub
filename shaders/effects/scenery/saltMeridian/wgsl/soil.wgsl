// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fan: f32,
    sunrise: f32,
    luster: f32,
    chop: f32,
    salinity: f32,
    motes: f32,
    focus: f32,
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

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sq(a: f32) -> f32 { return a*a; }

// The channel winds between outcrops. The crust thickens around their feet.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (floor(pixel)-vec2f(320.0,128.0))/32.0;
    var distanceToSide: f32 = abs(p.x-0.23*p.y-0.38*sin(1.51*p.y));
    var nearStone: f32 = min(length((p-vec2f(-3.28,1.51))*vec2f(0.87,0.67)),length((p-vec2f(5.81,6.16))*vec2f(0.78,0.68)));
    var island: f32 = 1.0-smoothstep(1.01,2.36,nearStone);
    var shelf: f32 = noise2(p*vec2f(0.64,1.61)+vec2f(3.8,5.5));
    var seed: f32 = fbm(p*vec2f(1.87,2.43)+vec2f(11.8,2.6));
    var air: f32 = noise2(p*19.6);
    var border: f32 = smoothstep(0.33,2.59,distanceToSide);
    var level: f32 = 0.62*shelf+0.41*seed+0.042*(air-0.5)+0.112*border+0.35*island+0.081*uniforms.salinity;
    var lip: f32 = smoothstep(0.786,0.937,level);
    var base: f32 = smoothstep(0.676,0.748,level);
    var scale: f32 = 0.6+1.02*island+0.41*border;
    var grains: f32 = 0.71*seed+0.23*air+0.06*hashCell(vec2i(floor(pixel)));
    var h: f32 = -0.043+base*(0.061+0.038*(grains-0.5))+lip*scale*(0.052+0.091*sq(grains));
    var edge: f32 = min(min(pixel.x,pixel.y),min(640.0-pixel.x,704.0-pixel.y));
    h -= 0.62*(1.0-smoothstep(0.0,71.0,edge));
    return vec4f(h,grains,seed,lip);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
