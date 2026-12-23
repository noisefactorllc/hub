#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float sundial;
uniform float moon;
uniform float brine;
uniform float polish;
uniform float encounter;
uniform float exposureLevel;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    int k = int(pixel.x);
    vec2 c = vec2(0.49,-0.19);
    vec2 r = vec2(1.911,0.19);
    float pitch = 0.0;
    float halfSpan = 1.0;
    if (k == 1) { c = vec2(2.01,0.067); r = vec2(0.063,0.073); }
    if (k == 2) { c = vec2(2.266,0.029); r = vec2(0.061,0.036); }
    if (k == 3) { c = vec2(5.18,0.064); r = vec2(1.379,0.156); }
    if (k == 4 || k == 5) { c = vec2(4.161+2.038*float(k-4),0.269); r = vec2(0.113,0.094); }
    if (k == 6 || k == 7) { c = vec2(4.161+2.038*float(k-6),0.37); r = vec2(0.161,0.057); }
    if (k == 8) { c = vec2(5.18,-0.216); r = vec2(1.431,0.127); pitch = 2.25; halfSpan = 0.197; }
    if (k == 9) { c = vec2(5.18,-0.577); r = vec2(1.121,0.114); pitch = 4.5; halfSpan = 0.313; }
    if (k == 10) { c = vec2(5.18,-2.411); r = vec2(1.261,1.701); pitch = 4.5; halfSpan = 0.387; }
    if (k == 11) { c = vec2(4.021,0.039); r = vec2(0.141,0.217); pitch = 2.25; halfSpan = 0.137; }
    if (k == 12) { c = vec2(2.127,0.051); r = vec2(0.241,0.043); pitch = 1.125; halfSpan = 0.076; }
    if (k == 13) { c = vec2(0.487,-2.1); r = vec2(1.499,1.83); pitch = 4.5; halfSpan = 0.451; }
    // Co-moving guardrail on the open observation car.
    if (k == 14) { c = vec2(-0.572,0.431); r = vec2(0.096,0.462); }
    if (k == 15) { c = vec2(-0.556,1.019); r = vec2(0.021,0.141); pitch = 1.41; halfSpan = 0.021; }
    if (k == 16) { c = vec2(-0.569,0.858); r = vec2(0.101,0.053); }
    if (k == 17) { c = vec2(-0.556,1.148); r = vec2(0.036); }
    if (k == 18) { c = vec2(-1.391,0.21); r = vec2(0.793,0.27); }
    if (k == 19) { c = vec2(-0.557,0.919); r = vec2(0.042,0.016); pitch = 1.41; halfSpan = 0.042; }
    if (k == 20) { c = vec2(-0.483,0.791); r = vec2(0.009,0.024); pitch = 1.41; halfSpan = 0.024; }
    if (k == 21) { c = vec2(3.903,0.151); r = vec2(0.116,0.034); }
    if (k == 22) { c = vec2(3.914,-0.098); r = vec2(0.127,0.027); }
    if (k == 23) { c = vec2(4.04,-0.529); r = vec2(0.141,0.091); pitch = 2.25; halfSpan = 0.141; }
    if (k == 24) { c = vec2(3.983,-0.612); r = vec2(0.174,0.117); pitch = 4.5; halfSpan = 0.317; }
    if (k == 25) { c = vec2(5.18,-0.752); r = vec2(1.299,0.064); pitch = 4.5; halfSpan = 0.451; }
    if (k == 26) { c = vec2(-1.029,0.493); r = vec2(0.344,0.147); }
    if (k == 27) { c = vec2(3.938,0.105); r = vec2(0.184,0.117); pitch = 2.25; halfSpan = 0.173; }
    if (k == 28) { c = vec2(3.883,-0.269); r = vec2(0.087,0.084); pitch = 2.25; halfSpan = 0.081; }
    if (k == 29) { c = vec2(3.879,-0.476); r = vec2(0.056,0.157); pitch = 4.5; halfSpan = 0.214; }
    if (k == 30) { c = vec2(5.18,-0.881); r = vec2(1.344,0.089); pitch = 4.5; halfSpan = 0.511; }
    if (k == 31) { c = vec2(5.18,-1.056); r = vec2(1.376,0.139); pitch = 4.5; halfSpan = 0.544; }
    if (pixel.y<1.0) { return vec4(c,r); }
    return vec4(pitch,halfSpan,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
