#version 300 es
precision highp float;
const bool nmExtendedColor = false;
precision highp sampler2D;
precision highp int;

uniform float particleDepth;
uniform float fieldActive;
uniform float diffuseActive;
uniform int particleNormalize;

uniform sampler2D xyzTex;
uniform sampler2D velTex;
uniform sampler2D heightTex;
uniform sampler2D diffuseTex;
uniform sampler2D inputTex3d;
#include "shared/pointVolume.glsl"
uniform float gridScale;
uniform float heightScale;
uniform float heightOffset;
uniform float aspectInv;

layout(location = 0) out vec4 outXYZ;
layout(location = 1) out vec4 outVel;
layout(location = 2) out vec4 outRGBA;

void main() {
    ivec2 coord = ivec2(gl_FragCoord.xy);
    ivec2 stateSize = textureSize(xyzTex, 0);
    // pointsEmit allocates a square state texture: one grid vertex per slot.
    vec2 uv = (vec2(coord) + 0.5) / vec2(stateSize);
    // A volume supplies the XZ plane through its center. The flat layout
    // reads the XY plane through the same center.
    vec3 source = particleDepth > 0.0 ? vec3(uv.x, 0.5, 1.0 - uv.y) : vec3(uv, 0.5);
    vec3 heightColor = texture(heightTex, uv).rgb;
    if (fieldActive < 0.5 && hasPointVolume()) { heightColor = pointVolume(source).color.rgb; }
    float elevation = dot(heightColor, vec3(0.2126, 0.7152, 0.0722));
    // The base grid follows the frame aspect. A positive emitter depth
    // scales the spacing between image rows along Z, leaving X spacing
    // and height-map elevation along Y unchanged.
    float gridDepth = gridScale * aspectInv;
    // The image's top row lies at -Z, so a view from above along -Y with
    // screen right on +X shows the image as authored, not mirrored.
    vec3 point = vec3((uv.x - 0.5) * gridScale, elevation * heightScale + heightOffset, (0.5 - uv.y) * gridDepth);
    vec3 frame = particleDepth > 0.0 ? point * vec3(1.0, 1.0, particleDepth) / 80.0 + vec3(0.5, 0.5, 0.0) : point;
    if (particleNormalize != 0 && particleDepth <= 0.0) {
        frame = vec3((uv - 0.5) * (gridScale / 80.0) + 0.5, 0.0);
    }
    outXYZ = vec4(frame, texelFetch(xyzTex, coord, 0).w);
    outVel = vec4(0.0, 0.0, 0.0, texelFetch(velTex, coord, 0).w);
    // The state texture is rgba8, and a render target's float-to-unorm8
    // rounding of the 127.5 halfway value differs per driver (measured 128 on
    // SwiftShader, 127 on ANGLE D3D11). Quantize to the state grid here with
    // the deterministic round-half-up idiom, so every driver stores the same
    // byte and the sampled 8-bit value round-trips exactly.
    vec4 color = texture(diffuseTex, uv);
    if (diffuseActive < 0.5 && hasPointVolume()) {
        // Downstream behaviors sample the published position in the emitter frame.
        vec3 uvw = particleDepth > 0.0 || particleNormalize != 0 ? pointUVW(frame, particleDepth) : source;
        color = pointVolume(uvw).color;
    }
    outRGBA = nmExtendedColor ? color : floor(color * 255.0 + 0.5) / 255.0;
}
