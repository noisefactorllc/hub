#include "shared/hash.wgsl"
#include "shared/spawn.wgsl"

struct Uniforms {
    diffuseActive: f32,
    particleDepth: f32,
    typeCount: i32,
    speciesLayout: i32,
    speciesRotation: f32,
    seed: i32,
}

struct Outputs {
    @location(0) fragColor: vec4f,
    @location(1) outData: vec4f,
}

@group(0) @binding(0) var<uniform> u: Uniforms;
@group(0) @binding(1) var xyzTex: texture_2d<f32>;
@group(0) @binding(2) var rgbaTex: texture_2d<f32>;
@group(0) @binding(3) var baseColorTex: texture_2d<f32>;
@group(0) @binding(4) var dataTex: texture_2d<f32>;
@group(0) @binding(5) var diffuseTex: texture_2d<f32>;

// Classify before force evaluation. A neighbor sees exactly the same type
// on the birth tick, without repeating the spatial search for each pair.
fn birthType(slot: u32, pos: vec3f) -> i32 {
    let key = u32(u.seed);
    if (u.speciesLayout == 0 || (u.speciesLayout == 13 && u.diffuseActive < 0.5)) {
        return i32(nm_hash_uvec2(vec2u(slot, key)) % u32(u.typeCount));
    }
    var p = vec3f(nm_spawn_rotate(pos.xy - 0.5, -u.speciesRotation), 0.0);
    if (u.particleDepth > 0.0) { p.z = pos.z / u.particleDepth; }

    let phase = nm_rand_f32(key, 0u);
    var t: f32;
    if (u.speciesLayout == 1) {
        t = fract(2.0 * p.x + phase);
    } else if (u.speciesLayout == 2) {
        t = fract(2.0 * length(p) + phase);
    } else if (u.speciesLayout == 3) {
        var theta = 0.0;
        if (dot(p.xy, p.xy) > 0.0) { theta = atan2(p.y, p.x); }
        t = fract(theta / NM_SPAWN_TAU + phase);
    } else if (u.speciesLayout == 4) {
        var nearest = 0;
        var best = 1e10;
        for (var i = 0; i < u.typeCount; i++) {
            let group = nm_hash_uvec2(vec2u(u32(i), key));
            var center = nm_spawn_draw(group) - 0.5;
            if (u.particleDepth <= 0.0) { center.z = 0.0; }
            let delta = p - center;
            let d = dot(delta, delta);
            if (d < best) { best = d; nearest = i; }
        }
        return nearest;
    } else if (u.speciesLayout == 5) {
        var tile = floor((p + 0.5) * f32(2 * u.typeCount) + phase);
        if (u.particleDepth <= 0.0) { tile.z = 0.0; }
        return (i32(tile.x + tile.y + tile.z) + 4 * u.typeCount) % u.typeCount;
    } else if (u.speciesLayout == 13) {
        let size = vec2i(textureDimensions(diffuseTex, 0));
        let pixel = clamp(vec2i((p.xy + 0.5) * vec2f(size)), vec2i(0), size - 1);
        let color = textureLoad(diffuseTex, pixel, 0);
        t = dot(color.rgb, vec3f(0.2126, 0.7152, 0.0722)) * color.a;
    } else {
        t = p.x + 0.5;
    }
    return min(u.typeCount - 1, i32(clamp(t, 0.0, 1.0) * f32(u.typeCount)));
}

@fragment
fn main(@builtin(position) position: vec4f) -> Outputs {
    let coord = vec2i(position.xy);
    let xyz = textureLoad(xyzTex, coord, 0);
    if (xyz.w < 0.5) { return Outputs(vec4f(0.0), vec4f(0.0)); }
    var base = textureLoad(baseColorTex, coord, 0);
    if (xyz.w > 1.5 || base.a == 0.0) { base = textureLoad(rgbaTex, coord, 0); }
    let color = vec4f(base.rgb, max(base.a, 1.0 / 255.0));

    var data = textureLoad(dataTex, coord, 0);
    if (xyz.w > 1.5 || data.y == 0.0) {
        let slot = u32(coord.x + coord.y * i32(textureDimensions(xyzTex, 0).x));
        data = vec4f(f32(birthType(slot, xyz.xyz)), 0.0, 0.0, 0.0);
    }
    return Outputs(color, data);
}
