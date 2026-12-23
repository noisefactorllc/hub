// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var waveTex: texture_2d<f32>;

fn waveLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(waveTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(waveTex,a,0),textureLoad(waveTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(waveTex,a+vec2i(0,1),0),textureLoad(waveTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}


// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
fn airSun() -> vec3f { return normalize(vec3f(0.527,0.807,1.0)); }
fn sunlight() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75); }
fn slopeSun() -> vec2f { return sunlight().xz/sunlight().y; }
fn seaUV(p: vec2f) -> vec2f {
    return (fract(p/vec2f(6.0,9.0))*vec2f(384.0,576.0)+vec2f(1.0))/vec2f(386.0,578.0);
}

fn waveAt(p: vec2f) -> vec4f { return waveLinear(seaUV(p)); }

// Refract a pencil of light at each surface sample and intersect its
// neighbors with the receiver. Store their differential footprint as
// a conic. Light intensifies where a wave compresses the cross section.
fn landing(p: vec2f, depth: f32) -> vec3f {
    var wave: vec3f = waveAt(p).xyz;
    wave *= vec3f(0.566, 0.541, 0.541);
    var n: vec3f = normalize(vec3f(-wave.y, 1.0, -wave.z));
    var r: vec3f = refract(-airSun(), n, 0.75);
    var shift: vec2f = depth * slopeSun() + (depth + wave.x) * r.xz / max(0.21, -r.y);
    return vec3f(shift, smoothstep(0.0, 0.28, dot(airSun(), n)));
}

fn draw(pixel: vec2f) -> vec4f {
    var level: f32 = floor(pixel.y / 86.0);
    var p: vec2f = vec2f(pixel.x - 62.0 * floor(pixel.x / 62.0) - 7.0, pixel.y - 86.0 * level - 7.0) * 0.125;
    var h: f32 = 1.38 + level * 1.82;
    var center: vec3f = landing(p, h);
    var x: vec2f = vec2f(0.028, 0.0);
    var y: vec2f = x.yx;
    var a: vec2f = (landing(p + x, h).xy - landing(p - x, h).xy) / 0.056 + vec2f(1.0, 0.0);
    var b: vec2f = (landing(p + y, h).xy - landing(p - y, h).xy) / 0.056 + vec2f(0.0, 1.0);
    var xx: f32 = 0.0091 + 0.217 * (a.x * a.x + b.x * b.x);
    var yy: f32 = 0.0091 + 0.217 * (a.y * a.y + b.y * b.y);
    var xy: f32 = 0.217 * (a.x * a.y + b.x * b.y);
    var det: f32 = max(0.00008, xx * yy - xy * xy);
    if (pixel.x < 62.0) { return vec4f(8.0 * center.xy, center.z * 0.15915494 * inverseSqrt(det), 0.0); }
    return vec4f(vec3f(yy, -2.0 * xy, xx) * (-0.5 / det), 1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
