#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float fill;
uniform float pressure;
uniform float lamps;
uniform float weather;
uniform float focus;
uniform float motes;
uniform sampler2D binsTex;
out vec4 fragColor;

// One tile word for the mooring and vegetation, one for the finer
// branches, and a separate word for the transparent splash droplets.
vec4 draw(vec2 pixel) {
    vec4 words = vec4(0.0);
    for (int i = 0; i < 40; i++) {
        vec4 rangeBits = texelFetch(binsTex,ivec2(pixel)+ivec2(56*i,0),0);
        if (dot(rangeBits,vec4(1.0)) < 0.5) { continue; }
        if (i < 18) { words.x += float(1u<<uint(i)); }
        else if (i < 27) { words.z += float(1u<<uint(i-18)); }
        else { words.y += float(1u<<uint(i-27)); }
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
