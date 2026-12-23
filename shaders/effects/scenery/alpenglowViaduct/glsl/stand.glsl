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
uniform float alpenglow;
uniform float lamps;
uniform float mist;
uniform float pines;
uniform float dusk;
uniform sampler2D gorgeTex;
out vec4 fragColor;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

#include "shared/sceneryHash.glsl"

float viaductX(float z) {
    return 1.7 + 0.012 * z * z;
}
// Continuous filtering in world space keeps the same ledges under the firs
// and along the skyline at every camera elevation.
vec4 strata(vec2 tc) {
    vec2 pos = clamp(tc*vec2(0.80,0.75)-vec2(0.5),vec2(0.0,-96.0),vec2(702.999,382.999));
    ivec2 ip = ivec2(floor(pos))+ivec2(0,96);
    vec2 f = fract(pos);
    return mix(mix(texelFetch(gorgeTex,ip,0),texelFetch(gorgeTex,ip+ivec2(1,0),0),f.x),
               mix(texelFetch(gorgeTex,ip+ivec2(0,1),0),texelFetch(gorgeTex,ip+ivec2(1,1),0),f.x),f.y);
}

vec2 groundProfile(vec2 xz) {
    return strata((xz+vec2(66.0,40.0))*6.25).xy;
}

float faceProfile(vec2 xy) {
    return strata((xy+vec2(29.0,6.0))*vec2(10.0,16.0)).z;
}

float gorgeHeight(vec2 xz) {
    vec2 h = groundProfile(xz);
    if (xz.y > 12.0 && xz.y > faceProfile(vec2(xz.x,h.y))+0.12) { return max(h.x,h.y); }
    return h.x;
}

// A world-space stand inventory. Precompute slope, bedding and clearances
// once per root instead of repeating height samples for every viewing ray.
vec4 draw(vec2 pixel) {
    vec2 cell = floor(pixel)-vec2(36.0,32.0);
    float h = nm_scenery_hash(ivec2(roundEven((cell*vec2(7.3,11.7)+vec2(2.1,4.3))*100.0)));
    float h2 = nm_scenery_hash(ivec2(roundEven((cell*vec2(13.1,3.9)+vec2(5.7,19.1))*100.0)));
    float h3 = nm_scenery_hash(ivec2(roundEven((cell*vec2(3.7,17.1)+vec2(17.3,8.9))*100.0)));
    vec2 xz = (cell+vec2(0.38)+0.24*vec2(h2,h3))*1.86;
    float y = gorgeHeight(xz);
    float dx = gorgeHeight(xz+vec2(0.66,0.0))-y;
    float dz = gorgeHeight(xz+vec2(0.0,0.66))-y;
    float slope = length(vec2(dx,dz))*1.515;
    float high = smoothstep(14.0,20.0,y);
    float exposure = smoothstep(4.0,17.0,xz.x)*(1.0-high);
    float seed = nm_scenery_noise(xz*0.12);
    float tall = (2.6+3.74*h)*(0.73+0.38*sat(pines))*(1.0-0.24*high)*(0.83+0.40*seed);
    tall *= 1.0-0.62*exposure;
    if (h < 0.036 || y < -3.48 || slope > 3.75+0.51*h2) { return vec4(0.0); }
    if (xz.x>18.0 && xz.x<37.2 && y+tall>10.0 && xz.y < -6.0 && xz.y > -24.0) { return vec4(0.0); }
    if (abs(xz.x-viaductX(xz.y))<1.83 && y<15.0 && (abs(xz.y)>13.0 || y+tall>6.32 || abs(wrapMod(xz.y,6.0)-3.0)>1.9)) { return vec4(0.0); }
    return vec4(xz,y-0.25,tall);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
