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
uniform float pulse;
uniform float tide;
uniform float radiance;
uniform float sunlight;
uniform float coral;
uniform float particles;
uniform float focus;
uniform highp sampler2D beamTex;
out vec4 fragColor;

// Each source pencil can touch several receiver tiles. Bound its
// projected ellipse against the entire tile before the pixel gather.
vec4 draw(vec2 pixel) {
    int groupIndex = int(pixel.y)/72;
    int start = max(0,groupIndex-1)*84;
    int width = 9;
    int level = 0;
    if (groupIndex>0) { width = 15; level = 72; }
    ivec2 cell = ivec2(int(pixel.x)+48,int(pixel.y)%72+72);
    vec4 masks = vec4(0.0);
    for (int k = 0; k<4; k++) {
        uint bits = 0u;
        for (int j = 0; j<21; j++) {
            int index = start+21*k+j;
            if (index>=width*width) { break; }
            ivec2 delta = ivec2(index%width,index/width)-ivec2(width/2);
            ivec2 ij = ivec2((cell.x+delta.x)%48,(cell.y+delta.y)%72+level);
            vec4 focusRay = texelFetch(beamTex,ij,0);
            vec2 gap = max(vec2(0.0),abs(vec2(delta)+focusRay.xy)-vec2(0.5001));
            if (dot(gap,gap)>14.44 || focusRay.z<=0.0) { continue; }
            vec3 m = texelFetch(beamTex,ij+ivec2(48,0),0).xyz;
            // Maximize the Gaussian over the unconstrained axis. The
            // larger of the two resulting distances is a lower bound.
            float det = max(0.0,m.x*m.z-0.25*m.y*m.y);
            vec2 tail = gap*gap*det/max(vec2(0.000001),-m.zx);
            if (max(tail.x,tail.y)>18.1) { continue; }
            bits = bits | (1u<<uint(j));
        }
        masks[k] = float(bits);
    }
    return masks;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
