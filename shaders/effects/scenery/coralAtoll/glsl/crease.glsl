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
uniform float altitude;
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
uniform sampler2D beamFlux;
out vec4 fragColor;

// Measure cross-ridge contrast in the two depth planes. Wrap the
// interior explicitly so the padding tiles with the moving wave field.
vec2 photons(ivec2 at) {
    ivec2 size = ivec2(192,288);
    return texelFetch(beamFlux,(at+size-ivec2(1))%size+ivec2(1),0).xy;
}
vec4 draw(vec2 pixel) {
    ivec2 p = ivec2(pixel);
    vec2 mid = photons(p);
    vec2 ridge = vec2(0.0);
    vec2 top = vec2(0.0);
    for (int i = 0; i < 4; i++) {
        ivec2 stepP = ivec2(2,0);
        if (i==1) { stepP=ivec2(0,2); }
        if (i==2) { stepP=ivec2(2,2); }
        if (i==3) { stepP=ivec2(-2,2); }
        vec2 a = photons(p+stepP);
        vec2 b = photons(p-stepP);
        vec2 contrast = (mid-0.5*(a+b))/(mid+vec2(0.31));
        ridge = max(ridge,contrast);
        top = max(top,min(mid-a,mid-b));
    }
    vec2 gain = 0.38*mid+1.19*ridge+0.91*sqrt(top);
    return vec4(mix(gain,mid,0.173),0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
