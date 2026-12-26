const nmExtendedColor: bool = false;

@group(0) @binding(0) var samp : sampler;
@group(0) @binding(1) var inputTex3d : texture_2d<f32>;
@group(0) @binding(2) var tex : texture_2d<f32>;
@group(0) @binding(3) var<uniform> mode : i32;
@group(0) @binding(4) var<uniform> mixAmt : f32;

#include "shared/blendMode.wgsl"

@fragment
fn main(@builtin(position) position: vec4<f32>) -> @location(0) vec4<f32> {
    // Match voxel centers on each axis before packing the source slice.
    let dims = textureDimensions(inputTex3d);
    let sizeA = dims.x;
    let sizeB = textureDimensions(tex).x;
    let pixel = vec2<u32>(position.xy);
    let voxel = vec3<u32>(pixel.x, pixel.y % sizeA, pixel.y / sizeA);
    let span = max(sizeA - 1u, 1u);
    let b = (voxel * (sizeB - 1u) + vec3<u32>(span / 2u)) / span;
    let color1 = textureSample(inputTex3d, samp, position.xy / vec2<f32>(dims));
    let color2 = textureLoad(tex, vec2<u32>(b.x, b.y + b.z * sizeB), 0);
    return nmBlendMode(color1, color2, mode, mixAmt);
}
