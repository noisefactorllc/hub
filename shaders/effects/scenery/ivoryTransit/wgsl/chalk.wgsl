// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sundial: f32,
    moon: f32,
    brine: f32,
    polish: f32,
    encounter: f32,
    exposureLevel: f32,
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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }

// A soft intersection of the cap and a radial skirt of rubble.
// Wind and erosion displace the contour before the slope is evaluated.
fn draw(pixel: vec2f) -> vec4f {
    var v: f32 = (pixel.y-0.5)/128.0;
    var a: f32 = (pixel.x/2048.0-0.5)*2.44+0.39;
    var az: f32 = a+0.024*sin(phase()+0.7)*sin(a)/(v+0.51);
    var p: vec2f = vec2f(az,v);
    var chip: f32 = fbm(p*vec2f(57.0,49.0));
    var flute: f32 = fbm(p*vec2f(114.0,13.0)+vec2f(chip*0.41));
    var fine: f32 = noise2(p*vec2f(293.0,91.0));
    var cut: f32 = 1.0-abs(2.0*flute-1.0);
    var warp: f32 = 0.007*(chip-0.5)+0.009*(flute-0.5)+0.004*(fine-0.5);
    var base: f32 = noise2(p*vec2f(5.71,9.31));
    var flank: f32 = 0.029*base+0.026*chip;
    var u: f32 = az-1.041+0.079*(v-0.441);
    var shape: vec2f = vec2f(u,(v-0.453)*0.69);
    var a1: f32 = length(shape)-0.088;
    var a2: f32 = length(vec2f(az-0.951,0.73*(v-0.571)))-0.026;
    var a3: f32 = length(vec2f(az+0.294,0.53*(v-0.47)))-0.086;
    var a4: f32 = length(vec2f(az+0.241,0.61*(v-0.72)))-0.059;
    var foot: f32 = min(min(a1,a2),min(a3,a4));
    var ridge: f32 = 0.321+(0.73-base)*0.231+0.241*abs(v-0.89);
    var fall: f32 = min(foot,ridge)+warp+0.003*(1.0-cut);
    var wall: f32 = 1.0-smoothstep(-0.014,0.019,fall);
    var toe: f32 = max(0.0,1.0-3.84*max(0.0,fall));
    var crown: f32 = 0.126;
    if (foot>ridge) { crown = 0.044+0.021*base; }
    if (a2<=a1 && a2<=ridge) { crown *= 0.68; }
    if (min(a3,a4)<min(a1,a2)) { crown *= 0.67; }
    var dome: f32 = smoothstep(0.0,0.313,v);
    var plateau: f32 = crown+0.011*(chip-0.5)+0.004*(fine-0.5);
    var ribs: f32 = noise2(vec2f(52.0*u/(1.0+2.8*max(0.0,fall)),v*3.71));
    var cone: f32 = toe*toe*(0.088+0.062*(ribs-0.5)+0.011*(flute-0.5));
    var leftBank: f32 = 1.0-smoothstep(-0.117,0.04,az);
    plateau = mix(plateau,0.081+0.005*(chip-0.5)+0.001*(fine-0.5),leftBank);
    cone *= 1.0-0.39*leftBank;
    var h: f32 = mix(cone,plateau,wall)*dome;
    h += (0.005*(flute-0.5)+0.002*(cut-0.5)+0.001*(fine-0.5))*toe*(1.0-wall);
    h += smoothstep(0.67,0.91,v)*flank*(0.68-0.257*leftBank);
    h += mix(-0.025,0.008,smoothstep(0.0,0.33,v));
    var bank: f32 = 0.71+0.26*chip+0.13*cut+0.28*(fine-0.5);
    return vec4f(h,bank,flute,wall);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
