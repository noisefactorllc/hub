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
uniform float sunset;
uniform float lightning;
uniform float rain;
uniform float spines;
uniform float wind;
uniform float blossoms;
uniform float petals;
uniform float focus;
uniform sampler2D ribsTex;
uniform sampler2D budsTex;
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

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

float tau() { return 6.28318530718*fract(time); }
vec3 camera() {
    float t = tau();
    float x = 1.61*(travel-0.5)+0.067*sin(2.0*t);
    float z = 1.88*(approach-0.5)+0.118*cos(3.0*t);
    return vec3(x,0.653+1.52*altitude+0.027*sin(3.0*t),z);
}
// The camera can orbit a point in the valley. Keep the authored
// lens tilt and the roll of the rising shot in film space.
vec3 heading() {
    float angle = 0.19*(travel-0.5)-0.026*sin(tau());
    return vec3(-sin(angle),0.0,cos(angle));
}
vec3 steer(vec3 ray) {
    vec3 h = heading();
    return rigDirection(ray,vec3(h.z,0.0,-h.x),vec3(0.0,1.0,0.0),h);
}
vec3 station() {
    vec3 h = heading();
    return rigOrigin(camera(),vec3(h.z,0.0,-h.x),vec3(0.0,1.0,0.0),h,5.0);
}
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
float valleyDepth(float z, int side) {
    if (side>0) { return -2.8-z; }
    return z;
}

vec4 draw(vec2 pixel) {
    int page = int(floor(pixel.x/96.0));
    vec2 lo = (floor(pixel)-vec2(96.0*float(page)+48.0,40.0))*0.03125;
    vec2 hi = lo+vec2(0.03125);
    if (lo.x < -1.499) { lo.x = -99.0; }
    if (hi.x > 1.499) { hi.x = 99.0; }
    if (lo.y < -1.249) { lo.y = -99.0; }
    if (hi.y > 1.249) { hi.y = 99.0; }
    int halfIndex = page/8;
    if (halfIndex>0 && !rigChanged()) { return vec4(0.0); }
    page -= halfIndex*8;
    lo *= rigFov();
    hi *= rigFov();
    vec2 a = sqrt(vec2(1.0)+lo*lo);
    vec2 b = sqrt(vec2(1.0)+hi*hi);
    vec4 bins = vec4(0.0);
    vec3 eye = station();
    // Rotate each boundary once. All plants in the bin share its planes.
    vec3 axisX = vec3(1.0,0.0,0.0);
    vec3 axisY = vec3(0.0,1.0,0.0);
    vec3 axisZ = vec3(0.0,0.0,1.0);
    if (rigChanged()) {
        axisX = steer(axisX);
        axisY = steer(axisY);
        axisZ = steer(axisZ);
        // Bound world depth by the extreme corner rays of this bin.
        vec2 z0 = lo*vec2(axisX.z,axisY.z);
        vec2 z1 = hi*vec2(axisX.z,axisY.z);
        vec2 nearZ = min(z0,z1);
        vec2 farZ = max(z0,z1);
        if (axisZ.z+nearZ.x+nearZ.y>0.0001 && eye.z> -3.2 && halfIndex>0) { return vec4(0.0); }
        if (axisZ.z+farZ.x+farZ.y< -0.0001 && eye.z<0.4 && halfIndex==0) { return vec4(0.0); }
    }
    vec3 leftEdge = axisX-lo.x*axisZ;
    vec3 bottomEdge = axisY-lo.y*axisZ;
    vec3 rightEdge = hi.x*axisZ-axisX;
    vec3 topEdge = hi.y*axisZ-axisY;
    for (int k = 0; k < 4; k++) {
        uint bits = 0u;
        for (int j = 0; j < 24; j++) {
            int i = page*96+k*24+j;
            if (page >= 6) {
                int u = i-576+halfIndex*192;
                vec4 bud = texelFetch(budsTex,ivec2(0,u),0);
                vec3 e = bud.xyz-eye;
                vec3 m = texelFetch(budsTex,ivec2(2,u),0).xyz-eye;
                vec3 p = texelFetch(budsTex,ivec2(3,u),0).xyz-eye;
                float size = max(1.82*bud.w+0.017,0.164);
                float stem = size;
                if (u-halfIndex*192 < 138 && valleyDepth(bud.z,halfIndex) < 3.51) { stem = max(stem,0.381); }
                vec2 backMin = max(vec2(dot(leftEdge,m),dot(bottomEdge,m)),vec2(dot(leftEdge,p),dot(bottomEdge,p)));
                vec2 backMax = max(vec2(dot(rightEdge,m),dot(topEdge,m)),vec2(dot(rightEdge,p),dot(topEdge,p)));
                vec2 q = min(max(vec2(dot(leftEdge,e),dot(bottomEdge,e))+a*size,backMin+a*stem),max(vec2(dot(rightEdge,e),dot(topEdge,e))+b*size,backMax+b*stem));
                if (min(q.x,q.y) >= -0.0001) { bits = bits | (1u << uint(j)); }
                continue;
            }
            i += halfIndex*576;
            vec4 root = texelFetch(ribsTex,ivec2(0,i),0);
            vec3 r = root.xyz-eye;
            vec3 s = texelFetch(ribsTex,ivec2(1,i),0).xyz-eye;
            float width = 1.21*root.w;
            vec2 below = max(vec2(dot(leftEdge,r),dot(bottomEdge,r)),vec2(dot(leftEdge,s),dot(bottomEdge,s)))+a*width;
            vec2 above = max(vec2(dot(rightEdge,r),dot(topEdge,r)),vec2(dot(rightEdge,s),dot(topEdge,s)))+b*width;
            if (min(min(below.x,below.y),min(above.x,above.y)) >= -0.0001) {
                bits = bits | (1u << uint(j));
            }
        }
        bins[k] = float(bits);
    }
    return bins;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
