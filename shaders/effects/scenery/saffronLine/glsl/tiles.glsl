#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float curve;
uniform float snowline;
uniform float sunburst;
uniform float gold;
uniform float windage;
uniform float needles;
uniform float focus;
uniform sampler2D rootsTex;
out vec4 fragColor;

float clockPhase() { return 6.28318530718*fract(time); }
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


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
float saffronView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

float lineZ() {
    if (!rigChanged()) { return 48.0*fract(travel); }
    float advance = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0).z;
    return 48.0*fract(travel+advance/48.0);
}
float curveX(float z) {
    return 0.0043*z*z*(0.58+0.89*curve);
}

// Behind the camera, the same root record lies one period earlier.
// Convert its x coordinate back to rail space before bending it again.
vec4 rearTree(vec4 tree) {
    vec4 other = tree;
    if (tree.z>2.26) {
        other.z -= 48.0;
        other.x += curveX(other.z)-curveX(tree.z);
    }
    return other;
}


vec3 shotOrigin() {
    float t = clockPhase();
    float sway = sin(6.0*t+0.61)*0.025+sin(t*4.0)*0.037;
    return vec3(-0.218+0.38*(approach-0.5)+sway,1.34+0.51*(altitude-0.5)+0.013*sin(t*8.0),0.0);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0);
    // Leave space for the catenary on the lake side. On the uphill
    // side climb over the cut before the camera reaches the larches.
    float dx = max(0.0,abs(eye.x)-0.79);
    float shoulder = mix(0.65,1.44,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(abs(eye.x),0.79)+dx/(1.0+dx/shoulder));
    float uphill = smoothstep(0.97,1.95,eye.x);
    eye.y = max(0.41,eye.y)+uphill*(1.62+1.09*max(0.0,eye.x-1.32));
    eye.z = 0.0;
    return eye;
}

vec4 draw(vec2 pixel) {
    vec2 lo = (floor(pixel)-vec2(48.0,40.0))*0.03125;
    vec2 hi = lo+vec2(0.03125);
    // The edge texels represent unbounded slopes on both hemispheres.
    float boundary = 99.0;
    if (rigChanged()) { boundary = 1e20; }
    if (lo.x < -1.499) { lo.x = -boundary; }
    if (hi.x > 1.499) { hi.x = boundary; }
    if (lo.y < -1.249) { lo.y = -boundary; }
    if (hi.y > 1.249) { hi.y = boundary; }
    vec3 eye = camera();
    vec4 mask = vec4(0.0);
    // Interleave the banks in camera order. Begin in the cell at
    // the wrap, so every candidate at the near end is visited.
    int start = (int(floor((lineZ()+45.74)*0.5)))%24;
    for (int k = 0; k < 4; k++) {
        uint bits = 0u;
        for (int j = 0; j < 24; j++) {
            int rank = k*6+j/4;
            int i = (j%4)*24+(start+rank)%24;
            vec4 tree = texelFetch(rootsTex,ivec2(0,i),0);
            for (int side = 0; side<2; side++) {
                vec3 rel = tree.xyz-eye;
                if (side==1) {
                    if (!rigChanged()) { break; }
                    rel = rearTree(tree).xyz-eye;
                    rel.z = -rel.z;
                }
                float span = 0.229*tree.w;
                float nearD = max(0.001,rel.z-span);
                float farD = rel.z+span;
                if (rigChanged()) {
                    if (farD<0.0 || rel.z>44.0) { continue; }
                    nearD = max(0.00000001,rel.z-span);
                    farD = max(nearD,farD);
                } else if (farD < 0.03 || rel.z > 44.0) { continue; }
                vec2 a = rel.xy-vec2(span,0.031*tree.w);
                vec2 b = rel.xy+vec2(span,1.023*tree.w);
                vec2 bot = min(a/nearD,a/farD);
                vec2 top = max(b/nearD,b/farD);
                if (bot.x < hi.x && bot.y < hi.y && top.x >= lo.x && top.y >= lo.y) {
                    bits = bits | (1u << uint(j));
                    break;
                }
            }
        }
        mask[k] = float(bits);
    }
    return mask;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
