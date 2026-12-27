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
uniform float sunset;
uniform float storm;
uniform float curl;
uniform float ferrous;
uniform float sway;
uniform float charge;
uniform float buoyancy;
uniform sampler2D sandTex;
out vec4 fragColor;

// Include the shared corner samples on the far edges of each tile.
vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(floor(pixel)*8.0);
    float top = -3.0;
    float tuft = 0.0;
    vec2 root = vec2(0.0);
    for (int y = 0; y<=8; y++) {
        for (int x = 0; x<=8; x++) {
            ivec2 cell = (base+ivec2(x,y))%ivec2(768);
            vec4 data = texelFetch(sandTex,cell,0);
            top = max(top,data.x);
            if (x>1 && x<6 && y>1 && y<7 && data.z>tuft) {
                tuft = data.z;
                root = vec2(float(x),float(y));
            }
        }
    }
    return vec4(top+0.00001,tuft,root);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
