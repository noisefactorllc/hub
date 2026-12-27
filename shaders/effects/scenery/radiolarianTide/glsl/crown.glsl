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
uniform float spines;
uniform float swell;
out vec4 fragColor;

// Evaluate the skeletal struts once in polar coordinates. Use the
// nearest competing cell distances to round and flare each junction.
vec4 draw(vec2 pixel) {
    float angle = (pixel.x/768.0-0.5)*6.28318531;
    float latitude = (pixel.y/384.0-0.5)*3.14159265;
    vec2 distort = vec2(0.044*cos(angle*5.0+latitude*6.0),0.036*sin(angle*4.0-latitude*8.0))*cos(latitude);
    angle += distort.x;
    latitude += distort.y;
    vec2 ring = vec2(cos(angle),sin(angle))*cos(latitude);
    float h = sin(latitude);
    vec3 rank = vec3(-2.0);
    vec2 dir = vec2(1.0,0.0);
    for (int j = 0; j<89; j++) {
        float k = (float(j)+0.5)/44.5-1.0;
        float score = h*k+dot(ring,dir)*sqrt(1.0-k*k);
        dir = -0.737369*dir+0.675490*vec2(-dir.y,dir.x);
        rank.z = max(rank.z,min(rank.y,score));
        rank.y = max(rank.y,min(rank.x,score));
        rank.x = max(rank.x,score);
    }
    float gap = max(0.0,rank.x-rank.y);
    float node = exp(-53.0*(rank.x-rank.z));
    float seam = gap-0.00419-0.025*node;
    float rim = exp(-87.1*gap);
    return vec4(seam,node,rim,rank.x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
