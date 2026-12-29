const nmExtendedColor: bool = false;

@group(0) @binding(0) var samp: sampler;
@group(0) @binding(1) var inputTex: texture_2d<f32>;
@group(0) @binding(2) var tex: texture_2d<f32>;
@group(0) @binding(3) var<uniform> fullResolution: vec2<f32>;
@group(0) @binding(4) var<uniform> tileOffset: vec2<f32>;
@group(0) @binding(5) var<uniform> overlay_active: i32;
@group(0) @binding(6) var<uniform> overlayAnchor: vec2<f32>;
@group(0) @binding(7) var<uniform> overlayOffset: vec2<f32>;
@group(0) @binding(8) var<uniform> overlayScale: f32;
@group(0) @binding(9) var<uniform> rotation: f32;
@group(0) @binding(10) var<uniform> opacity: f32;
@group(0) @binding(11) var<uniform> blendMode: i32;

#include "shared/blendMode.wgsl"

@fragment
fn main(@builtin(position) position: vec4<f32>) -> @location(0) vec4<f32> {
    let uv = (position.xy + tileOffset) / fullResolution;
    let base = textureSample(inputTex, samp, uv);
    if (overlay_active == 0 || overlayScale <= 0.0 || opacity <= 0.0) { return base; }

    // Invert the placement in pixel space so rotation preserves aspect ratio.
    let delta = (uv - overlayAnchor - overlayOffset) * fullResolution;
    let angle = radians(rotation);
    let c = cos(angle);
    let s = sin(angle);
    let local = vec2<f32>(fma(c, delta.x, -s * delta.y), fma(c, delta.y, s * delta.x));
    let source = overlayAnchor + local / (fullResolution * overlayScale);
    if (any(source < vec2<f32>(0.0)) || any(source >= vec2<f32>(1.0))) { return base; }

    let inset = 0.5 / vec2<f32>(textureDimensions(tex, 0));
    let layer = textureSampleLevel(tex, samp, clamp(source, inset, 1.0 - inset), 0.0);
    // Apply opacity to premultiplied RGBA independently of the blend mode.
    return nmBlendMode(base, layer * opacity, blendMode, select(0.0, 100.0, blendMode == 8));
}
