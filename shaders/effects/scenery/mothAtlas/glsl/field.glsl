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
uniform float flight;
uniform float wingbeat;
uniform float silkTint;
uniform float lanterns;
uniform float mist;
uniform float ripples;
uniform float motes;
uniform float focus;
uniform sampler2D bedTex;
out vec4 fragColor;

float phase() { return 6.28318530718*fract(time); }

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

float mothView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.27,max(0.058*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotEye() {
    float a = phase();
    return vec3(0.179*(travel-0.5)+0.041*sin(2.0*a),0.304+0.091*(altitude-0.5)+0.018*sin(a*3.0),0.413*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    vec3 rawEye = eye;
    if (abs(eye.x)>1.27) {
        float beyond = abs(eye.x)-1.27;
        eye.x = sign(eye.x)*(1.27+2.73*beyond/(2.73+beyond));
    }
    if (eye.z< -2.0) { eye.z = -2.0-3.0*(-eye.z-2.0)/(1.0-eye.z); }
    if (eye.z>6.0) { eye.z = 6.0+4.0*(eye.z-6.0)/(eye.z-2.0); }
    if (eye.y>3.61) { eye.y = 3.61+2.39*(eye.y-3.61)/(eye.y-1.22); }
    float distanceZ = max(eye.z,-eye.z-1.3125);
    float line = abs(eye.x)+0.409*smoothstep(1.21,5.97,distanceZ);
    float crown = smoothstep(0.39,1.19,line)*smoothstep(0.21,1.19,distanceZ);
    float slope = 0.481*max(0.0,line-0.359)+0.477*max(0.0,line-1.27);
    float floorY = 0.161+slope+0.711*crown+0.79*smoothstep(1.73,3.87,line)*smoothstep(2.01,6.19,distanceZ);
    float t = phase();
    float frame = smoothstep(0.59,1.56,resolution.x/resolution.y);
    float mothZ = 2.119+0.111*sin(t)+0.081*cos(2.0*t);
    float mothX = (-0.377+0.791*(flight-0.51))*(0.21+0.79*frame);
    float mothY = 0.251-0.231*approach+(0.391+0.063*frame)*mothZ+0.047*sin(2.0*t+0.011)+0.021*cos(t*7.0)+0.11*sin(t);
    float clearance = length(eye.xz-vec2(mothX,mothZ));
    floorY = max(floorY,(mothY+0.247)*(1.0-smoothstep(0.189,0.519,clearance)));
    if (eye.y<floorY+0.07) { eye.y = floorY+0.0049/(floorY+0.14-eye.y); }
    return mix(rawEye,eye,mothView());
}
// Index fungi twice, from the eye and from its mirror below the waterline.
vec4 farBank(vec4 item) {
    return vec4(-item.x,item.y,-item.z-1.3125,item.w);
}

vec4 draw(vec2 pixel) {
    int g = int(floor(pixel.x/96.0));
    float above = floor(pixel.y/80.0);
    vec2 lo = (floor(pixel)-vec2(float(g)*96.0+48.0,80.0*above+24.0))*0.03125;
    vec2 hi = lo+vec2(0.03125);
    if (lo.x < -1.499) { lo.x = -99.0; }
    if (hi.x > 1.499) { hi.x = 99.0; }
    if (lo.y < -0.749) { lo.y = -99.0; }
    if (hi.y > 1.749) { hi.y = 99.0; }
    vec3 eye = camera();
    eye.y *= 1.0-2.0*above;
    // Each row bank holds cube faces for either half of the creek.
    bool moving = rigChanged();
    bool rear = false;
    int face = 0;
    vec2 left = vec2(0.0);
    vec2 right = vec2(0.0);
    if (moving) {
        vec2 tile = floor(pixel)-vec2(96.0*float(g),80.0*above);
        vec2 size = vec2(24.0,26.0);
        vec2 origin = floor(tile/size);
        int panel = int(origin.x)+4*int(origin.y);
        rear = panel>=6;
        face = panel%6;
        if (panel>=12 || (rear && g==4)) { return vec4(0.0); }
        lo = 2.0*(tile-origin*size)/size-vec2(1.0);
        hi = lo+vec2(2.0)/size;
        left = sqrt(vec2(1.0)+lo*lo);
        right = sqrt(vec2(1.0)+hi*hi);
    }
    vec4 mask = vec4(0.0);
    for (int k = 0; k < 4; k++) {
        uint bits = 0u;
        for (int j = 0; j < 24; j++) {
            int i = g*96+k*24+j;
            vec4 stalk = texelFetch(bedTex,ivec2(0,i),0);
            vec4 cap = texelFetch(bedTex,ivec2(1,i),0);
            if (rear) { stalk = farBank(stalk); cap = farBank(cap); }
            vec3 a = stalk.xyz-eye;
            vec3 b = cap.xyz-eye;
            if (moving) {
                if (face>=4) { a = a.xzy; b = b.xzy; }
                else if (face>=2) { a = a.zyx; b = b.zyx; }
                if (face%2==1) { a.z = -a.z; b.z = -b.z; }
                float radius = 1.331*stalk.w;
                if (g<2) { radius = 1.531*stalk.w; }
                if (max(a.z,b.z)< -radius) { continue; }
                vec2 below = max(a.xy-lo*a.z,b.xy-lo*b.z)+radius*left;
                vec2 upper = max(hi*a.z-a.xy,hi*b.z-b.xy)+radius*right;
                if (min(min(below.x,below.y),min(upper.x,upper.y))>= -0.00005) {
                    bits = bits | (1u << uint(j));
                }
                continue;
            }
            vec2 u = a.xy/max(0.0001,a.z);
            vec2 w = b.xy/max(0.0001,b.z);
            float r = 1.531*stalk.w;
            if (g>1) { r = 1.331*stalk.w; }
            vec2 padding = r*(vec2(1.0)+abs(w))/max(0.031,b.z-r);
            float footWidth = r;
            if (g<2) { footWidth = 0.781*stalk.w; }
            vec2 bark = footWidth*(vec2(1.0)+abs(u))/max(0.031,a.z-footWidth);
            vec2 bot = min(u-bark,w-padding);
            vec2 top = max(u+bark,w+padding);
            if (min(a.z-footWidth,b.z-r)<0.029) { bot = vec2(-100.0); top = vec2(100.0); }
            if (bot.x < hi.x && bot.y < hi.y && top.x >= lo.x && top.y >= lo.y) {
                bits = bits | (1u << uint(j));
            }
        }
        mask[k] = float(bits);
    }
    return mask;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
