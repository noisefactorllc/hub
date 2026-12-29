#version 300 es
precision highp float;

uniform sampler2D inputTex;
uniform vec2 fullResolution;
uniform vec2 tileOffset;
uniform float cropX;
uniform float cropY;
uniform float cropWidth;
uniform float cropHeight;

out vec4 fragColor;

void main() {
    vec2 uv = (gl_FragCoord.xy + tileOffset) / fullResolution;
    vec2 extent = vec2(cropWidth, cropHeight);
    vec2 source = vec2(cropX, cropY) + uv * extent;
    if (any(lessThanEqual(extent, vec2(0.0))) ||
        any(lessThan(source, vec2(0.0))) || any(greaterThanEqual(source, vec2(1.0)))) {
        fragColor = vec4(0.0);
        return;
    }
    vec2 inset = 0.5 / vec2(textureSize(inputTex, 0));
    fragColor = textureLod(inputTex, clamp(source, inset, 1.0 - inset), 0.0);
}
