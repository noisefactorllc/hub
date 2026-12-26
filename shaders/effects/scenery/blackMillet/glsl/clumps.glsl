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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float wind;
uniform float ember;
uniform highp sampler2D boundsTex;
uniform highp sampler2D bristleTex;
out vec4 fragColor;

// Mask out whole heads before testing individual kernel hulls. Each
// channel carries an exact set of candidates on both graphics APIs.
vec4 draw(vec2 pixel) {
    int x = int(pixel.x);
    int y = int(pixel.y);
    int head = x/96+12*(y/80);
    if (head>=140) { return vec4(0.0); }
    int stem = head;
    if (head>=68) { stem += 172; }
    vec2 a = (vec2(float(x%96),float(y%80))-vec2(48.0,40.0))/32.0;
    vec2 b = a+vec2(0.03125);
    if (a.x< -1.49) { a.x = -100.0; }
    if (a.y< -1.24) { a.y = -100.0; }
    if (b.x>1.49) { b.x = 100.0; }
    if (b.y>1.24) { b.y = 100.0; }
    vec4 hull = texelFetch(boundsTex,ivec2(0,stem*4+1),0);
    if (a.x>=hull.z || a.y>=hull.w || b.x<=hull.x || b.y<=hull.y) { return vec4(0.0); }
    vec4 masks = vec4(0.0);
    for (int k = 0; k<3; k++) {
        uint bits = 0u;
        for (int j = 0; j<24; j++) {
            vec4 rect = texelFetch(bristleTex,ivec2(k*24+j,head),0);
            if (a.x<rect.z && a.y<rect.w && b.x>rect.x && b.y>rect.y) {
                bits = bits | (1u<<uint(j));
            }
        }
        masks[k] = float(bits);
    }
    return masks;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
