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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float wind;
uniform float ember;
uniform highp sampler2D boundsTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    int page = int(pixel.x)/96;
    vec2 a = (floor(pixel)-vec2(96.0*float(page)+48.0,40.0))/32.0;
    vec2 b = a+vec2(0.03125);
    if (a.x< -1.49) { a.x = -100.0; }
    if (a.y< -1.24) { a.y = -100.0; }
    if (b.x>1.49) { b.x = 100.0; }
    if (b.y>1.24) { b.y = 100.0; }
    vec4 masks = vec4(0.0);
    for (int k = 0; k<4; k++) {
        uint bits = 0u;
        for (int j = 0; j<24; j++) {
            vec4 box = texelFetch(boundsTex,ivec2(0,96*page+24*k+j),0);
            if (a.x<box.z && a.y<box.w && b.x>box.x && b.y>box.y) {
                bits = bits | (1u << uint(j));
            }
        }
        masks[k] = float(bits);
    }
    return masks;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
