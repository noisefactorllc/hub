/*
 * Pixelation effect
 * Reduces image resolution for retro pixel art look.
 *
 * Tile-aware, mirroring glsl/pixels.glsl: computes the pixel grid in global
 * coordinates so blocks align across tiles, then maps back to tile-local UV.
 */

struct Uniforms {
    size: f32,
    _pad0: f32,
    tileOffset: vec2<f32>,
    fullResolution: vec2<f32>,
}

@group(0) @binding(0) var inputSampler: sampler;
@group(0) @binding(1) var inputTex: texture_2d<f32>;
@group(0) @binding(2) var<uniform> uniforms: Uniforms;

@fragment
fn main(@builtin(position) pos: vec4<f32>) -> @location(0) vec4<f32> {
    let texSize = vec2<f32>(textureDimensions(inputTex));
    let resolution = select(texSize, uniforms.fullResolution, uniforms.fullResolution.x > 0.0);
    let uv = pos.xy / texSize;

    if (uniforms.size <= 1.0) {
        return textureSample(inputTex, inputSampler, uv);
    }

    let pixelSize = uniforms.size;

    // Center the nearest cell on the full-image center so pixel grid aligns across tiles
    let halfRes = resolution * 0.5;
    let globalPx = pos.xy + uniforms.tileOffset;
    let cellCenterPx = floor((globalPx - halfRes) / pixelSize + 0.5) * pixelSize + halfRes;

    // Convert back to tile-local UV for sampling
    let coord = (cellCenterPx - uniforms.tileOffset) / texSize;
    return textureSample(inputTex, inputSampler, coord);
}
