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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float wind;
uniform float ember;
out vec4 fragColor;

float tau() { return 6.28318530718*fract(time); }

// The log-spaced smoke columns share a repeating sequence. Store the
// orbit, height and inverse scale once for both eye and shadow rays.
vec4 draw(vec2 pixel) {
    float fi = floor(pixel.x)-6.0;
    float key = 2.09439510239*fi;
    float s = 0.143*exp((fi+3.0*fract(time))/4.53);
    if (pixel.y<1.0) {
        return vec4(0.193*s*cos(key),s,0.092*s*sin(key),1.0/s);
    }
    float a = key+1.03+tau();
    return vec4(0.262*cos(a),0.149*sin(a),-0.206,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
