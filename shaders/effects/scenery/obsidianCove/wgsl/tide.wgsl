// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    surf: f32,
    foam: f32,
    basalt: f32,
    horizonGlow: f32,
    mist: f32,
    exposure: f32,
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

fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

// Sweeping black-sand beach centerline curving gently along the sea-cave arcade
fn coveCenterX(pzLin: f32) -> f32 {
    var a: f32 = pzLin * (6.28318530718 / 24.0);
    return 0.72 * sin(a) - 0.24 * cos(2.0 * a + 0.4);
}

// Across the mouth of the arch the protected foreshore spreads into a fan.
// Further along the walk the beach narrows and sea runs up to the pillars.
fn draw(pixel: vec2f) -> vec4f {
    var xz: vec2f = (pixel-vec2f(0.5))/12.0-vec2f(9.0,0.0);
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var s: f32 = xz.y*0.130899694;
    var dx: f32 = xz.x-coveCenterX(xz.y);
    var apron: f32 = pow(max(0.0,0.5+0.5*cos(s-0.27)),9.0);
    var shelf: f32 = 0.742+3.54*apron+0.39*sin(3.0*s+0.71)+0.26*sin(5.0*s-0.34);
    var dist: f32 = dx-shelf;
    var runnel: f32 = noise2Z(xz*vec2f(0.41,0.375),18.0)-0.51;
    var grit: f32 = noise2Z(xz*vec2f(1.26,0.875),42.0)-0.51;
    var sand: f32 = -0.31-0.046*clamp(dist,-8.0,7.0)+0.048*runnel+0.017*grit;
    var shoal: f32 = smoothstep(-0.31,2.47,dist);
    var shallow: f32 = sin(0.71*dx+2.0*s+t+0.41*sin(t+4.0*s));
    var sea: f32 = -0.329+0.051*shallow+0.023*grit;
    var wave: f32 = 1.09+xz.x*1.143+5.0*s+5.0*t-0.43*sin(2.0*s)+0.82*runnel+0.73*sin(0.72*dx+3.0*s+t);
    var second: f32 = xz.x*1.94+2.0*s+7.0*t+1.27+0.46*sin(s*8.0);
    var cap: f32 = 0.5+0.5*sin(wave+0.361*sin(wave));
    var eddy: f32 = 0.5+0.5*sin(second);
    var chop: f32 = noise2Z(vec2f(xz.x*2.1+0.28*sin(t),xz.y*2.0),96.0)-0.5;
    var groups: f32 = sin(0.74+xz.x*0.49-2.0*s+2.0*t+0.73*runnel);
    var rail: f32 = (0.203+0.083*groups)*sq(sq(cap));
    var roll: f32 = rail+0.083*sq(eddy)-0.071+0.089*chop;
    sea += (0.42+0.79*sat(uniforms.surf))*shoal*roll;
    // Break the leading sheet into lobes where the wash runs up the sand.
    // Both scales wrap over the course, and the change dies out in deeper water.
    var swash: f32 = 1.0-smoothstep(0.0,0.083,abs(sea-sand));
    if (swash > 0.0) {
        var surge: f32 = noise2Z(vec2f(0.83*xz.x+0.21*sin(t),xz.y),48.0)-0.5;
        var curl: f32 = noise2Z(vec2f(1.9*xz.x-0.17*cos(t)+3.1*surge,2.25*xz.y),108.0)-0.5;
        sea += swash*(0.044*surge+0.021*curl);
    }
    return vec4f(sea,sand,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
