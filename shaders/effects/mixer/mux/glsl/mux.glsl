#version 300 es
precision highp float;

uniform sampler2D slot0Tex;
uniform sampler2D slot1Tex;
uniform sampler2D slot2Tex;
uniform sampler2D slot3Tex;
uniform vec2 resolution;
uniform float muxIndex;
uniform float muxBlend;

out vec4 fragColor;

vec4 sampleSlot(int slot, vec2 uv) {
    if (slot == 0) return textureLod(slot0Tex, uv, 0.0);
    if (slot == 1) return textureLod(slot1Tex, uv, 0.0);
    if (slot == 2) return textureLod(slot2Tex, uv, 0.0);
    return textureLod(slot3Tex, uv, 0.0);
}

void main() {
    vec2 uv = gl_FragCoord.xy / resolution;
    float index = clamp(muxIndex, 0.0, 3.0);
    int slot = int(floor(index));
    float width = clamp(muxBlend, 0.0, 1.0);
    float t = step(0.5, fract(index));
    if (width > 0.0) {
        t = clamp((fract(index) - 0.5) / width + 0.5, 0.0, 1.0);
    }
    if (t == 0.0) {
        fragColor = sampleSlot(slot, uv);
    } else if (t == 1.0) {
        fragColor = sampleSlot(slot + 1, uv);
    } else {
        fragColor = mix(sampleSlot(slot, uv), sampleSlot(slot + 1, uv), t);
    }
}
