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
uniform float curl;
uniform float pulse;
uniform sampler2D boundsTex;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float slopeOf(float row) {
    if (!rigChanged()) { return row/128.0-0.5; }
    float s = row/128.0-1.0;
    return s/(1.0-abs(s));
}

vec4 draw(vec2 pixel) {
    int page = int(pixel.x)/40;
    float lift = 0.0054;
    float line = pixel.y-256.0*floor(pixel.y/256.0);
    if (rigChanged()) { lift *= pow(1.0+abs(slopeOf(line)),2.0); }
    float x = (pixel.x-float(page)*40.0-20.0)/14.0;
    vec4 masks = vec4(0.0);
    for (int k = 0; k<4; k++) {
        uint bits = 0u;
        for (int j = 0; j<24; j++) {
            vec4 p = texelFetch(boundsTex,ivec2(96*page+24*k+j,int(pixel.y)),0);
            float radius = 0.041+abs(p.y)*lift;
            float glow = 0.061;
            if (rigChanged() && p.z>0.00001) { glow *= max(1.0,3.5/p.z); }
            if (p.w<glow) { radius += glow; }
            // The end columns also carry the outermost fibers, so
            // their lights survive when the camera enters the cave.
            if (p.z>0.0 && abs(clamp(p.x,-1.39285714,1.39285714)-x)<radius) { bits = bits | (1u << uint(j)); }
        }
        masks[k] = float(bits);
    }
    return masks;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
