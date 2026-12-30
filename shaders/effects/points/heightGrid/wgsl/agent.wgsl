const nmExtendedColor: bool = false;
struct Uniforms {
    particleDepth: f32,
    fieldActive: f32,
    diffuseActive: f32,
    particleNormalize: i32,
    gridScale: f32,
    heightScale: f32,
    heightOffset: f32,
    aspectInv: f32,
}
struct Outputs {
    @location(0) outXYZ: vec4f,
    @location(1) outVel: vec4f,
    @location(2) outRGBA: vec4f,
}
@group(0) @binding(0) var<uniform> u: Uniforms;
@group(0) @binding(1) var xyzTex: texture_2d<f32>;
@group(0) @binding(2) var velTex: texture_2d<f32>;
@group(0) @binding(3) var heightTex: texture_2d<f32>;
@group(0) @binding(4) var heightSampler: sampler;
@group(0) @binding(5) var diffuseTex: texture_2d<f32>;
@group(0) @binding(6) var diffuseSampler: sampler;
@group(0) @binding(7) var inputTex3d: texture_2d<f32>;
#include "shared/pointVolume.wgsl"

// MRT state update, with the same slot identity as pointsEmit on each backend.
@fragment
fn main(@builtin(position) fragCoord: vec4f) -> Outputs {
    let coord = vec2i(fragCoord.xy);
    let stateSize = textureDimensions(xyzTex, 0);
    let uv = (vec2f(coord) + 0.5) / vec2f(stateSize);
    // Match the surface texel coordinates to the particle slot coordinates.
    let imageUV = uv;
    // A volume supplies the XZ plane through its center. The flat layout
    // reads the XY plane through the same center.
    var source = vec3f(uv, 0.5);
    if (u.particleDepth > 0.0) { source = vec3f(uv.x, 0.5, 1.0 - uv.y); }
    var heightColor = textureSampleLevel(heightTex, heightSampler, imageUV, 0.0).rgb;
    if (u.fieldActive < 0.5 && hasPointVolume()) { heightColor = pointVolume(source).color.rgb; }
    let elevation = dot(heightColor, vec3f(0.2126, 0.7152, 0.0722));
    // The base grid follows the frame aspect. A positive emitter depth
    // scales the spacing between image rows along Z, leaving X spacing
    // and height-map elevation along Y unchanged.
    let gridDepth = u.gridScale * u.aspectInv;
    // The image's top row lies at -Z, so a view from above along -Y with
    // screen right on +X shows the image as authored, not mirrored.
    let point = vec3f((uv.x - 0.5) * u.gridScale, elevation * u.heightScale + u.heightOffset, (0.5 - uv.y) * gridDepth);
    var frame = select(point, point * vec3f(1.0, 1.0, u.particleDepth) / 80.0 + vec3f(0.5, 0.5, 0.0), u.particleDepth > 0.0);
    if (u.particleNormalize != 0 && u.particleDepth <= 0.0) {
        frame = vec3f((uv - 0.5) * (u.gridScale / 80.0) + 0.5, 0.0);
    }
    // The rgba8 state texture's float-to-unorm8 rounding of the 127.5 halfway
    // value differs per driver (measured 128 on SwiftShader, 127 on ANGLE
    // D3D11). Quantize to the state grid here with the deterministic
    // round-half-up idiom, so every driver stores the same byte and the
    // sampled 8-bit value round-trips exactly.
    var color = textureSampleLevel(diffuseTex, diffuseSampler, imageUV, 0.0);
    if (u.diffuseActive < 0.5 && hasPointVolume()) {
        // Downstream behaviors sample the published position in the emitter frame.
        let uvw = select(source, pointUVW(frame, u.particleDepth), u.particleDepth > 0.0 || u.particleNormalize != 0);
        color = pointVolume(uvw).color;
    }
    let diffuse = select(floor(color * 255.0 + 0.5) / 255.0, color, nmExtendedColor);
    return Outputs(
        vec4f(frame, textureLoad(xyzTex, coord, 0).w),
        vec4f(0.0, 0.0, 0.0, textureLoad(velTex, coord, 0).w),
        diffuse
    );
}
