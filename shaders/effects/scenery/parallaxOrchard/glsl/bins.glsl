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
uniform sampler2D rootTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    int tree = int(pixel.x)/56;
    vec2 intervals = vec2(28.0,23.0);
    // Project each hemisphere into its own rows. Fold only the Z
    // coordinate so the same angular half-spaces work on both sides.
    int rear = int(pixel.y)/46;
    float side = 1.0-2.0*float(rear);
    int bundle = tree-tree%16+tree%8+8;
    vec4 reach = texelFetch(rootTex,ivec2(79,2*bundle),0);
    if (reach.z<0.001) { return vec4(0.0); }
    if (reach.w<=0.0 && (rear!=0 || tree>=16)) { return vec4(0.0); }
    if (side*reach.x+reach.y<0.0) { return vec4(0.0); }
    vec2 tile = floor(pixel)-vec2(56.0*float(tree),46.0*float(rear));
    vec2 lo = tile/intervals-vec2(1.0);
    vec2 hi = lo+vec2(1.0)/intervals;
    vec2 low = vec2(1.0)-abs(lo);
    vec2 high = vec2(1.0)-abs(hi);
    vec2 h = sqrt(high*high+hi*hi);
    vec2 l = sqrt(low*low+lo*lo);
    vec4 words = vec4(0.0);
    for (int lane = 0; lane < 4; lane++) {
        uint mask = 0u;
        for (int j = 0; j < 20; j++) {
            int k = 20*lane+j;
            if (k>=72 && tree%16>=8) { break; }
            vec4 a = texelFetch(rootTex,ivec2(k,2*tree),0);
            vec4 b = texelFetch(rootTex,ivec2(k,2*tree+1),0);
            a.z *= side;
            b.z *= side;
            float pad = 0.031+max(a.z,b.z)*(0.011+0.001*charge);
            if (reach.w>0.0) {
                // At grazing angles the halo footprint grows with
                // distance along the ray, not the projected depth.
                pad = 0.031+max(length(a.xyz),length(b.xyz))*(0.011+0.001*charge);
            }
            a.w += pad;
            b.w += pad;
            if (max(a.z+a.w,b.z+b.w)<0.0 || min(a.z-a.w,b.z-b.w)>58.0) { continue; }
            vec2 nearL = max(a.xy*low-a.z*lo+l*a.w,b.xy*low-b.z*lo+l*b.w);
            vec2 nearR = max(a.z*hi-a.xy*high+h*a.w,b.z*hi-b.xy*high+h*b.w);
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))> -0.021) {
                mask = mask | (1u<<uint(j));
            }
        }
        words[lane] = float(mask);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
