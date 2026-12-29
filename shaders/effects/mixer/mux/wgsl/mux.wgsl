@group(0) @binding(0) var samp: sampler;
@group(0) @binding(1) var slot0Tex: texture_2d<f32>;
@group(0) @binding(2) var slot1Tex: texture_2d<f32>;
@group(0) @binding(3) var slot2Tex: texture_2d<f32>;
@group(0) @binding(4) var slot3Tex: texture_2d<f32>;
@group(0) @binding(5) var<uniform> resolution: vec2<f32>;
@group(0) @binding(6) var<uniform> muxIndex: f32;
@group(0) @binding(7) var<uniform> muxBlend: f32;

fn sampleSlot(slot: i32, uv: vec2<f32>) -> vec4<f32> {
    if (slot == 0) { return textureSampleLevel(slot0Tex, samp, uv, 0.0); }
    if (slot == 1) { return textureSampleLevel(slot1Tex, samp, uv, 0.0); }
    if (slot == 2) { return textureSampleLevel(slot2Tex, samp, uv, 0.0); }
    return textureSampleLevel(slot3Tex, samp, uv, 0.0);
}

@fragment
fn main(@builtin(position) position: vec4<f32>) -> @location(0) vec4<f32> {
    let uv = position.xy / resolution;
    let index = clamp(muxIndex, 0.0, 3.0);
    let slot = i32(floor(index));
    let width = clamp(muxBlend, 0.0, 1.0);
    var t = step(0.5, fract(index));
    if (width > 0.0) {
        t = clamp((fract(index) - 0.5) / width + 0.5, 0.0, 1.0);
    }
    if (t == 0.0) { return sampleSlot(slot, uv); }
    if (t == 1.0) { return sampleSlot(slot + 1, uv); }
    return mix(sampleSlot(slot, uv), sampleSlot(slot + 1, uv), t);
}
