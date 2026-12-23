#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float glide;
uniform float altitude;
uniform float sunrise;
uniform float mist;
uniform float ripples;
uniform float foliage;
uniform float clouds;
uniform float shimmer;
uniform sampler2D orchardTex;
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

float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

float season() { return 6.28318530718*fract(time); }

vec3 camera() {
    float t = season();
    return vec3(3.71*(glide-0.5)+0.27*sin(t),7.231+1.97*(altitude-0.5)+0.107*cos(t),0.0);
}
vec3 station() {
    if (!rigChanged()) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),10.0);
}


// A horizontal mirror preserves azimuth. One set of angular bins covers
// both paths, even where the eye is reflected about a different level.
vec4 draw(vec2 pixel) {
    float slope = (pixel.x-96.0)*(1.51/96.0);
    int g = int(pixel.y)%3;
    int slice = (int(pixel.y)%183)/3;
    float angle = (float(slice)-0.5)*0.041-1.0;
    vec3 eye = station();
    bool polar = rigChanged();
    if (!polar && pixel.y>=183.0) { return vec4(0.0); }
    if (polar && slice>=33) { return vec4(0.0); }
    float phi = (pixel.x-96.0)*(6.28318530718/192.0);
    vec2 axis = vec2(sin(phi),cos(phi));
    // Mirror rows index the virtual eye height and rising ray slope.
    // Intersect those bits with the all-elevations azimuth mask.
    if (slice>=33) {
        angle = pixel.x*0.007;
        eye.y = (float(slice-33)+0.5)*0.5-10.0;
    }
    vec4 result = vec4(0.0);
    for (int lane = 0; lane<4; lane++) {
        uint bits = 0u;
        for (int j = 0; j<20; j++) {
            int k = g*80+lane*20+j;
            if (pixel.y>=183.0) { k += 240; }
            vec4 plant = texelFetch(orchardTex,ivec2(k,0),0);
            float radius = plant.w*0.591;
            float mid = 0.341*plant.w;
            float tall = 0.571*plant.w;
            if (k%240<20) {
                radius = plant.w*0.633;
                mid = 0.671*plant.w;
                tall = 0.677*plant.w+0.139;
            }
            if (polar) {
                vec2 delta = plant.xz-eye.xz;
                float along = dot(axis,delta);
                float norm = length(delta);
                float reach = radius+0.017*norm;
                if (along< -reach || abs(dot(delta,vec2(axis.y,-axis.x)))>reach) { continue; }
                float low = (plant.y+mid)-eye.y;
                float pad = tall+radius*abs(angle)+0.021*(norm+radius);
                if (slice==0 || abs(low-norm*angle)<=pad) { bits = bits | (1u<<uint(j)); }
                continue;
            }
            float d = plant.x-eye.x-plant.z*slope;
            float dy = plant.y+mid-eye.y-plant.z*angle;
            float band = tall+radius*(abs(angle)+0.021)+plant.z*0.021+0.001;
            if (slice>=33) {
                float r = tall+0.251+plant.z*0.00351+radius*(angle+0.00351);
                if (abs(dy)<r) { bits = bits | (1u<<uint(j)); }
                continue;
            }
            if ((slice==0 || abs(dy)<band) && abs(d)<=radius*(0.009+sqrt(1.0+slope*slope))+plant.z*0.008) { bits = bits | (1u<<uint(j)); }
        }
        result[lane] = float(bits);
    }
    return result;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
