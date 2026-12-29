#version 300 es
precision highp float;

const bool nmExtendedColor = false;

uniform sampler2D inputTex;
uniform sampler2D tex;
uniform vec2 fullResolution;
uniform vec2 tileOffset;
uniform int overlay_active;
uniform vec2 overlayAnchor;
uniform vec2 overlayOffset;
uniform float overlayScale;
uniform float rotation;
uniform float opacity;
uniform int blendMode;
out vec4 fragColor;

#include "shared/blendMode.glsl"

void main() {
    vec2 uv = (gl_FragCoord.xy + tileOffset) / fullResolution;
    vec4 base = texture(inputTex, uv);
    fragColor = base;
    if (overlay_active == 0 || overlayScale <= 0.0 || opacity <= 0.0) return;

    // Invert the placement in pixel space so rotation preserves aspect ratio.
    vec2 delta = (uv - overlayAnchor - overlayOffset) * fullResolution;
    float angle = radians(rotation);
    float c = cos(angle);
    float s = sin(angle);
    vec2 local = mat2(c, s, -s, c) * delta;
    vec2 source = overlayAnchor + local / (fullResolution * overlayScale);
    if (any(lessThan(source, vec2(0.0))) || any(greaterThanEqual(source, vec2(1.0)))) return;

    vec2 inset = 0.5 / vec2(textureSize(tex, 0));
    vec4 layer = textureLod(tex, clamp(source, inset, 1.0 - inset), 0.0);
    // Apply opacity to premultiplied RGBA independently of the blend mode.
    fragColor = nmBlendMode(base, layer * opacity, blendMode, blendMode == 8 ? 100.0 : 0.0);
}
