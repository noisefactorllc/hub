// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    mist: f32,
    foliage: f32,
    water: f32,
    warmth: f32,
    _pad0: f32,
};

@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

fn softWorld(coord: vec2f) -> vec3f {
    let size = vec2i(textureDimensions(worldTex,0));
    let grid = clamp(coord*vec2f(size)-vec2f(0.5),vec2f(0.0),vec2f(size)-vec2f(1.0));
    let p = vec2i(grid);
    let q = min(p+vec2i(1),size-vec2i(1));
    let w = fract(grid);
    let lo = mix(textureLoad(worldTex,p,0).rgb,textureLoad(worldTex,vec2i(q.x,p.y),0).rgb,w.x);
    let hi = mix(textureLoad(worldTex,vec2i(p.x,q.y),0).rgb,textureLoad(worldTex,q,0).rgb,w.x);
    return mix(lo,hi,w.y);
}

fn softThresh(c: vec3f, th: f32) -> vec3f {
    let l = max(c.r, max(c.g, c.b));
    return max(c - vec3f(th * 0.74), vec3f(0.0)) * smoothstep(th, th + 0.58, l);
}

@fragment
fn main(@location(0) uvIn: vec2f) -> @location(0) vec4f {
    let uv = vec2f(uvIn.x, 1.0 - uvIn.y);
    let px = 1.0 / max(uniforms.resolution, vec2f(1.0));
    let th = mix(1.06, 0.88, clamp(uniforms.sunbeams, 0.0, 1.0));
    var acc = vec3f(0.0);
    var wSum = 0.0;
    for (var j: i32 = -2; j <= 2; j = j + 1) {
        for (var i: i32 = -2; i <= 2; i = i + 1) {
            let fi = f32(i);
            let fj = f32(j);
            let off = vec2f(fi, fj) * px * 3.0;
            let w = exp(-0.22 * (fi * fi + fj * fj));
            let s = softWorld(clamp(uv + off, vec2f(0.001), vec2f(0.999)));
            acc += softThresh(s, th) * w;
            wSum += w;
        }
    }
    let glow = acc / max(wSum, 0.0001);
    let tint = mix(vec3f(0.96, 1.02, 0.94), vec3f(1.12, 0.98, 0.76), clamp(uniforms.warmth, 0.0, 1.0) * 0.65);
    return vec4f(glow * tint, 1.0);
}
