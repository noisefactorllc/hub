// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    lanterns: f32,
    sunbeams: f32,
    brass: f32,
    incense: f32,
    glaze: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}
fn localNoise(q: vec2f, count: f32) -> f32 {
    var p: vec2f = fract(q)*count;
    var lo: vec2f = floor(p);
    var hi: vec2f = lo+vec2f(1.0);
    if (hi.x>=count) { hi.x = 0.0; }
    if (hi.y>=count) { hi.y = 0.0; }
    var uv: vec2f = fract(p);
    uv = uv*uv*(vec2f(3.0)-2.0*uv);
    return mix(mix(hash21(vec2i(lo)),hash21(vec2i(vec2f(hi.x,lo.y))),uv.x),mix(hash21(vec2i(vec2f(lo.x,hi.y))),hash21(vec2i(hi)),uv.x),uv.y);
}
fn draw(pixel: vec2f) -> vec4f {
    var u: vec2f = pixel/512.0;
    var rise: f32 = localNoise(u,7.0);
    var breakage: f32 = localNoise(u.yx+vec2f(rise*0.0371),16.0);
    var clay: f32 = localNoise(u+vec2f(0.0171*breakage),31.0);
    var stone: f32 = localNoise(u+vec2f(0.0067*breakage),83.0);
    var grit: f32 = localNoise(u,191.0);
    var dust: f32 = hash21(vec2i(pixel));
    var fault: f32 = abs(0.52*breakage+0.31*clay+0.111*stone+0.059*grit-0.471);
    var vein: f32 = (1.0-smoothstep(0.003,0.019,fault))*smoothstep(0.47,0.79,rise);
    var dry: f32 = 0.36*rise+0.273*breakage+0.194*clay+0.11*stone+0.063*grit;
    var hole: f32 = smoothstep(0.619,0.681,dry+0.041*dust);
    var relief: f32 = 0.27*clay+0.13*stone+0.117*grit+0.091*dust+0.24*hole+0.184*vein;
    return vec4f(relief,0.71*hole+0.29*vein,0.62*grit+0.38*dust,dry);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
