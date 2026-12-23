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
uniform float rapids;
uniform float maple;
uniform float mist;
uniform float sunbeams;
uniform float leaves;
uniform float warmth;
uniform sampler2D bedTex;
uniform sampler2D flowTex;
out vec4 fragColor;

// A bilinear patch of the union of bed and river for each ray step.
float heightAt(ivec2 p) {
    return max(texelFetch(bedTex,p,0).x,texelFetch(flowTex,p,0).x);
}
vec4 draw(vec2 pixel) {
    ivec2 a = ivec2(pixel);
    ivec2 b = ivec2(min(447,a.x+1),(a.y+1)%800);
    return vec4(heightAt(a),heightAt(ivec2(b.x,a.y)),heightAt(ivec2(a.x,b.y)),heightAt(b));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
