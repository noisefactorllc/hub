#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float orbit;
uniform float track;
uniform float altitude;
uniform float starlight;
uniform float lamps;
uniform float brass;
uniform float polish;
uniform float motes;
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

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

const float PI = 3.14159265359;
const float TAU = 6.28318530718;

float meridian() { return 1.023-0.493*(track-0.5); }
vec3 radial(float az) { return vec3(sin(az),0.0,cos(az)); }

vec3 moonAxis() { return normalize(0.95*radial(meridian())+vec3(0.0,1.0,0.0)); }
vec2 footprintAt(vec3 p) {
    vec3 a = moonAxis();
    return p.xz-p.y*a.xz/a.y;
}

// Both the wall lining and the furniture use the same wrapped bay index.

float focalLength() {
    return 0.61+0.077*smoothstep(0.62,1.46,resolution.x/resolution.y);
}

// Each tile rejects solids wholly outside any of its frustum planes.
vec4 draw(vec2 pixel) {
    int groupId = int(pixel.x)/80;
    int column = 2+int(pixel.y)/48;
    vec2 stride = vec2(80.0,48.0);
    vec2 tile = floor(pixel)-vec2(float(groupId),float(column-2))*stride;
    vec2 extent = resolution/(min(resolution.y,resolution.x*1.17)*focalLength());
    if (rigChanged()) { extent *= rigFov(); }
    vec2 lo = (tile/stride-vec2(0.5))*extent;
    vec2 hi = lo+extent/stride;
    vec4 words = vec4(0.0);
    for (int lane = 0; lane<4; lane++) {
        uint mask = 0u;
        for (int k = 0; k<24; k++) {
            int i = groupId*96+lane*24+k;
            if (column==4) {
                vec3 p = texelFetch(boundsTex,ivec2(0,i),0).xyz;
                vec3 ext = texelFetch(boundsTex,ivec2(1,i),0).xyz;
                vec3 axis = moonAxis();
                vec2 reach = ext.xz+abs(axis.xz)*ext.y/axis.y;
                vec2 offset = (tile+vec2(0.5)-0.5*stride)*vec2(0.25,0.41666667);
                vec2 left = abs(footprintAt(p)-offset)-reach-vec2(0.126,0.209);
                if (max(left.x,left.y)<0.0) { mask = mask | (1u<<uint(k)); }
                continue;
            }
            vec3 c = texelFetch(boundsTex,ivec2(column,i),0).xyz;
            vec3 r = texelFetch(boundsTex,ivec2(4,i),0).xyz;
            if (c.z+r.z<0.0) { continue; }
            vec2 dist = max(lo*c.z-c.xy-abs(lo)*r.z,c.xy-hi*c.z-abs(hi)*r.z)-r.xy;
            if (max(dist.x,dist.y)<0.0001) { mask = mask | (1u<<uint(k)); }
        }
        words[lane] = float(mask);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
