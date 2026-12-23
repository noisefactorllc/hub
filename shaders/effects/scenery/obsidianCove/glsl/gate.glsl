#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float surf;
uniform float foam;
uniform float basalt;
uniform float horizonGlow;
uniform float mist;
uniform float exposure;
uniform sampler2D ringTex;
out vec4 fragColor;

// Each pixel holds the first and last possible occupied radial interval.
vec4 draw(vec2 pixel) {
    float slope0 = (floor(pixel.y)-64.0)/32.0;
    float slope1 = slope0+0.03125;
    vec2 span = vec2(100.0,-1.0);
    for (int i = 0; i<37; i++) {
        vec3 h = texelFetch(ringTex,ivec2(int(pixel.x),i),0).xyz;
        float lo = slope0*float(i)+min(slope0,0.0);
        float hi = slope1*float(i)+max(slope1,0.0);
        if (lo<=h.x || (hi>=h.y && lo<=h.z)) {
            span.x = min(span.x,float(i));
            span.y = float(i+1);
        }
    }
    return vec4(span,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
