#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float sway;
uniform float altitude;
uniform float lanterns;
uniform float sunbeams;
uniform float brass;
uniform float incense;
uniform float glaze;
uniform sampler2D stockTex;
out vec4 fragColor;

ivec2 stockCell(int lane, int row) {
    return ivec2(lane+4*(row/1152),row%1152);
}
vec4 draw(vec2 pixel) {
    ivec2 tile = ivec2(pixel);
    int group = tile.x/64;
    vec2 lo = (vec2(float(tile.x%64),float(tile.y%40))-vec2(32.0,20.0))/24.0;
    vec2 hi = lo+vec2(1.0/24.0);
    if (tile.x%64==0) { lo.x = -100000000.0; }
    if (tile.x%64==63) { hi.x = 100000000.0; }
    if (tile.y%40==0) { lo.y = -100000000.0; }
    if (tile.y%40==39) { hi.y = 100000000.0; }
    vec4 mask = vec4(0.0);
    for (int c = 0; c<4; c++) {
        uint bits = 0u;
        for (int j = 0; j<24; j++) {
            vec4 b = texelFetch(stockTex,stockCell(2+(tile.y/40)%2,2304*(tile.y/80)+group*96+c*24+j),0);
            if (b.x<=hi.x && b.z>=lo.x && b.y<=hi.y && b.w>=lo.y) { bits = bits | (1u<<uint(j)); }
        }
        mask[c] = float(bits);
    }
    return mask;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
