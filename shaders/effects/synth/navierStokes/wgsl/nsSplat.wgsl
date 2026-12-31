/*
 * WGSL Navier-Stokes external-force / source pass.
 * Mirrors glsl/nsSplat.glsl: seeds velocity and dye on reset/first frame, applies input-driven
 * force and dye on subsequent frames. State is rgba16f so velocity is stored unencoded.
 */

#include "shared/hash.wgsl"
#include "shared/spawn.wgsl"

struct Uniforms {
    // data[0] = (resolution.x, resolution.y, _, seed)
    // data[1] = (speed, inputForce, inputDye, resetState)
    // data[2] = (layoutMode, layoutScale, layoutSpread, layoutCount)
    // data[3] = (layoutRotation, layoutOffsetX, layoutOffsetY, layoutJitter)
    // data[4] = (seedActive)
    data : array<vec4<f32>, 5>,
};

@group(0) @binding(0) var<uniform> uniforms : Uniforms;
@group(0) @binding(1) var samp : sampler;
@group(0) @binding(2) var bufTex : texture_2d<f32>;
@group(0) @binding(3) var inputTex : texture_2d<f32>;

fn lum(c: vec3<f32>) -> f32 {
    return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
}

@fragment
fn main(@builtin(position) pos : vec4<f32>) -> @location(0) vec4<f32> {
    let seedI = i32(round(uniforms.data[0].w));
    let speed = uniforms.data[1].x;
    let inputForce = uniforms.data[1].y;
    let inputDye = uniforms.data[1].z;
    let resetState = uniforms.data[1].w > 0.5;

    let texSizeI = vec2<i32>(textureDimensions(bufTex, 0));
    let texSize = vec2<f32>(texSizeI);
    let fragCoord = pos.xy;
    let uv = fragCoord / texSize;

    // State is rgba16f — read with textureLoad on integer texel coords (sampler-filterable
    // float textures aren't guaranteed in WebGPU).
    let prev = textureLoad(bufTex, clamp(vec2<i32>(fragCoord), vec2<i32>(0), texSizeI - vec2<i32>(1)), 0);

    let bufferEmpty = (prev.a == 0.0);
    if (resetState || bufferEmpty) {
        let shape = uniforms.data[2];
        let transform = uniforms.data[3];
        let seedActive = uniforms.data[4].x;
        let mode = select(i32(shape.x), 0, shape.x == 13.0 && seedActive < 0.5);
        let spawn = NmSpawn(mode, shape.y, shape.z, i32(shape.w),
            transform.x, vec3<f32>(transform.yz, 0.0), transform.w, nm_seed_u32(seedI));
        let cellSize = vec2<f32>(1.0) / texSize;
        if (mode == 13) {
            let dye = clamp(lum(textureSampleLevel(inputTex, samp, uv, 0.0).rgb), 0.0, 1.0);
            let right = clamp(lum(textureSampleLevel(inputTex, samp, uv + vec2<f32>(cellSize.x, 0.0), 0.0).rgb), 0.0, 1.0);
            let up = clamp(lum(textureSampleLevel(inputTex, samp, uv + vec2<f32>(0.0, cellSize.y), 0.0).rgb), 0.0, 1.0);
            return vec4<f32>(right - dye, up - dye, dye, 1.0);
        }
        return vec4<f32>(nm_spawn_fluid_2d(uv, cellSize, spawn), 1.0);
    }

    var vel = prev.rg;
    var dye = prev.b;

    let dt = clamp(speed, 0.0, 200.0) * 0.0001;

    let iForce = clamp(inputForce, 0.0, 100.0) * 0.01;
    let iDye = clamp(inputDye, 0.0, 100.0) * 0.01;
    if (iForce > 0.0 || iDye > 0.0) {
        let texel = vec2<f32>(1.0, 1.0) / texSize;
        let lc = lum(textureSampleLevel(inputTex, samp, uv, 0.0).rgb);
        let lr = lum(textureSampleLevel(inputTex, samp, uv + vec2<f32>(texel.x, 0.0), 0.0).rgb);
        let lu = lum(textureSampleLevel(inputTex, samp, uv + vec2<f32>(0.0, texel.y), 0.0).rgb);
        let grad = vec2<f32>(lr - lc, lu - lc);
        vel = vel + grad * iForce * 50.0;
        dye = dye + lc * iDye * dt * 60.0;
    }

    dye = clamp(dye, 0.0, 2.0);

    return vec4<f32>(vel, dye, 1.0);
}
