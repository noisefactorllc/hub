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
uniform float incline;
uniform float lift;
uniform sampler2D speckTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    int groupId = int(pixel.x)/54;
    vec2 tile = floor(pixel)+vec2(0.5)-vec2(54.0*float(groupId),0.0);
    vec4 words = vec4(0.0);
    for (int lane = 0; lane<4; lane++) {
        uint bits = 0u;
        for (int j = 0; j<20; j++) {
            int i = groupId*80+20*lane+j;
            vec4 drop = texelFetch(speckTex,ivec2(1,i),0);
            if (drop.x>=4096.0) {
                vec2 bounds = drop.xy-vec2(4096.0);
                vec2 lower = floor(bounds/64.0);
                vec2 upper = bounds-64.0*lower+vec2(1.0);
                if (drop.z>0.0 && tile.x>=lower.x && tile.y>=lower.y && tile.x<upper.x && tile.y<upper.y) {
                    bits = bits | (1u<<uint(j));
                }
                continue;
            }
            vec2 d = abs(tile-drop.xy);
            if (max(d.x,d.y)<2.091 && drop.z>0.0) {
                vec4 body = texelFetch(speckTex,ivec2(0,i),0);
                float size = 4.41*(body.w+0.00063*abs(length(body.xyz)-2.1-16.1*focus));
                float guard = size*max(31.0+31.0*abs(body.x/body.z),29.0+29.0*abs(body.y/body.z))/(body.z-size);
                if (max(d.x,d.y)<0.501+guard) { bits = bits | (1u<<uint(j)); }
            }
        }
        words[lane] = float(bits);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
