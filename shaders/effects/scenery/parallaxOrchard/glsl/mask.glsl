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
uniform sampler2D seedTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    // Each page stores one set of pods in folded angular coordinates.
    int page = int(pixel.x)/96;
    vec2 tile = floor(pixel)-vec2(96.0*float(page),0.0);
    vec2 lo = tile/vec2(48.0,32.0)-vec2(1.0);
    vec2 hi = lo+vec2(1.0)/vec2(48.0,32.0);
    vec2 l = vec2(1.0)-abs(lo);
    vec2 h = vec2(1.0)-abs(hi);
    vec2 scaleL = sqrt(lo*lo+l*l);
    vec2 scaleH = sqrt(hi*hi+h*h);
    vec4 words = vec4(0.0);
    for (int i = 0; i<4; i++) {
        uint bits = 0u;
        for (int j = 0; j<20; j++) {
            vec4 p = texelFetch(seedTex,ivec2(80*page+20*i+j,0),0);
            if (texelFetch(seedTex,ivec2(80*page+20*i+j,1),0).x<0.001) { continue; }
            float bound = p.w*(1.711+0.051*curl);
            p.z = abs(p.z);
            vec2 nearL = p.xy*l-p.z*lo+scaleL*bound;
            vec2 nearH = p.z*hi-p.xy*h+scaleH*bound;
            if (min(min(nearL.x,nearL.y),min(nearH.x,nearH.y))>=-0.017) { bits = bits | (1u<<uint(j)); }
        }
        words[i] = float(bits);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
