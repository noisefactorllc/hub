@group(0) @binding(0) var samp: sampler;
@group(0) @binding(1) var inputTex: texture_2d<f32>;
@group(0) @binding(2) var<uniform> fullResolution: vec2<f32>;
@group(0) @binding(3) var<uniform> tileOffset: vec2<f32>;
@group(0) @binding(4) var<uniform> cropX: f32;
@group(0) @binding(5) var<uniform> cropY: f32;
@group(0) @binding(6) var<uniform> cropWidth: f32;
@group(0) @binding(7) var<uniform> cropHeight: f32;

@fragment
fn main(@builtin(position) position: vec4<f32>) -> @location(0) vec4<f32> {
    let uv = (position.xy + tileOffset) / fullResolution;
    let extent = vec2<f32>(cropWidth, cropHeight);
    let source = vec2<f32>(cropX, cropY) + uv * extent;
    if (any(extent <= vec2<f32>(0.0)) ||
        any(source < vec2<f32>(0.0)) || any(source >= vec2<f32>(1.0))) {
        return vec4<f32>(0.0);
    }
    let inset = 0.5 / vec2<f32>(textureDimensions(inputTex, 0));
    return textureSampleLevel(inputTex, samp, clamp(source, inset, 1.0 - inset), 0.0);
}
