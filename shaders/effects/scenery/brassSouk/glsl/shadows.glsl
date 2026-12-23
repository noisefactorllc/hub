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

float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

// Project each stall's inventory onto its plaster pier and the aisle.
// A cell overlaps its neighbours so occlusion can cross a bay boundary.
vec4 draw(vec2 pixel) {
    int sector = int(pixel.x)/128;
    int side = int(pixel.y)/128;
    vec2 q = (pixel-vec2(float(sector),float(side))*128.0)/32.0;
    float z = 4.0*float(sector)+q.x;
    float first = floor(texelFetch(stockTex,stockCell(0,0),0).z/4.0);
    float wall = 0.0;
    float ground = 0.0;
    float warmth = 0.0;
    for (int k = -1; k<=1; k++) {
        if ((k==-1 && q.x>0.94) || (k==1 && q.x<3.06)) { continue; }
        int row = 192*int(wrapMod(float(sector+k)-first,6.0))+96*side;
        for (int i = 34; i<82; i++) {
            if (i>=48 && i<70) { continue; }
            vec4 pos = texelFetch(stockTex,stockCell(0,row+i),0);
            vec4 scale = texelFetch(stockTex,stockCell(1,row+i),0);
            float along = wrapMod(z-pos.z+12.0,24.0)-12.0;
            if (abs(along)>scale.z+0.73) { continue; }
            float nearX = abs(pos.x);
            float height = pos.y;
            if (i<48 && nearX<2.781) {
                float dy = q.y-height;
                float rr = length(vec2(dy+0.041,along-0.037))/scale.y;
                wall = max(wall,(1.0-smoothstep(0.83,1.731,rr))*0.83);
            }
            if (height<0.61) {
                vec2 v = vec2(q.y-nearX,along);
                float size = 0.73*scale.z+0.071;
                ground = max(ground,(1.0-smoothstep(0.46,1.77,length(v)/size))*0.93);
            }
        }
        {
            for (int i = 90; i<=92; i = i+2) {
                vec3 p = texelFetch(stockTex,stockCell(0,row+i),0).xyz;
                float d = wrapMod(z-p.z+12.0,24.0)-12.0;
                warmth += 0.111*(1.0-smoothstep(1.33,1.913,abs(d)))/(0.067+sq(q.y-p.y)+d*d);
            }
        }
    }
    return vec4(1.0-wall,1.0-ground,warmth,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
