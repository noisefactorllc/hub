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
uniform float aperture;
uniform float sway;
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

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

float orchidView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotEye() {
    float t = 6.28318530718*fract(time);
    return vec3(0.481*(travel-0.5)-0.067,0.496+0.311*(altitude-0.5)+0.041*cos(t),0.691*(approach-0.5)-0.231);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    if (eye.y<0.271) { eye.y = 0.18+0.008281/(0.362-eye.y); }
    return eye;
}

vec3 sun() { return normalize(vec3(0.611,0.231,1.0)); }
// Tile the direct view, its reflection and the parallel shadow projection.
// Reject an AABB only if it lies wholly beyond a separating plane.
vec4 draw(vec2 pixel) {
    bool solar = pixel.y>=128.0;
    int groupId = int(pixel.x)/96;
    if (groupId>=8 && (solar || !rigChanged())) { return vec4(0.0); }
    vec3 eye = camera();
    if (pixel.y>=64.0) { eye.y = 0.062-eye.y; }
    if (solar) { eye = vec3(0.0); }
    vec2 grid = vec2(48.0,32.0);
    vec2 tile = floor(pixel)-vec2(float(groupId)*96.0,64.0*floor(pixel.y/64.0));
    vec2 lo = tile/grid-vec2(1.0);
    vec2 hi = lo+vec2(1.0)/grid;
    vec2 low = vec2(1.0)-abs(lo);
    vec2 high = vec2(1.0)-abs(hi);
    vec4 words = vec4(0.0);
    for (int lane = 0; lane<4; lane++) {
        uint mask = 0u;
        for (int k = 0; k<24; k++) {
            int j = 96*groupId+lane*24+k;
            vec3 center = texelFetch(boundsTex,ivec2(0,j),0).xyz-eye;
            vec3 ext = texelFetch(boundsTex,ivec2(1,j),0).xyz;
            if (solar) {
                vec2 tilt = sun().xy/sun().z;
                vec2 pos = center.xy-tilt*center.z;
                vec2 reach = ext.xy+abs(tilt)*ext.z;
                vec2 diff = abs(pos-(tile+vec2(0.5)-vec2(32.0,16.0))*0.616)-reach;
                if (max(diff.x,diff.y)<0.313) { mask = mask | (1u<<uint(k)); }
                continue;
            }
            // Fold both hemispheres into the same conservative angular cell.
            center.z = abs(center.z);
            vec2 left = (center.xy+ext.xy)*low-center.z*lo+abs(lo)*ext.z;
            vec2 right = center.z*hi+abs(hi)*ext.z-(center.xy-ext.xy)*high;
            if (min(min(left.x,left.y),min(right.x,right.y))> -0.001) {
                mask = mask | (1u<<uint(k));
            }
        }
        words[lane] = float(mask);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
