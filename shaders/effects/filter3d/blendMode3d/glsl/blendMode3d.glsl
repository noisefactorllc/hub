#version 300 es
precision highp float;

const bool nmExtendedColor = false;

uniform sampler2D inputTex3d;
uniform sampler2D tex;
uniform int mode;
uniform float mixAmt;
out vec4 fragColor;

#include "shared/blendMode.glsl"

void main() {
    // Match voxel centers on each axis before packing the source slice.
    int sizeA = textureSize(inputTex3d, 0).x;
    int sizeB = textureSize(tex, 0).x;
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    ivec3 voxel = ivec3(pixel.x, pixel.y % sizeA, pixel.y / sizeA);
    int span = max(sizeA - 1, 1);
    ivec3 b = (voxel * (sizeB - 1) + span / 2) / span;
    vec4 color1 = texelFetch(inputTex3d, pixel, 0);
    vec4 color2 = texelFetch(tex, ivec2(b.x, b.y + b.z * sizeB), 0);
    fragColor = nmBlendMode(color1, color2, mode, mixAmt);
}
