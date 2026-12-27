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

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float polarity(float x) { return 2.0*step(0.0,x)-1.0; }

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
vec3 viewRay(vec2 uv) {
    float t = phase();
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.33);
    p = turn(p,0.014*sin(t));
    vec2 yz = turn(vec2(p.y,1.011),-0.231+0.023*(altitude-0.5));
    vec2 xz = turn(vec2(p.x,yz.y),0.051*(travel-0.5)-0.017*sin(t));
    return normalize(vec3(xz.x,yz.x,xz.y));
}

// Angular footprint of the gill lights seen in the stream. A wider
// vertical lobe accounts for the spread of slopes across the ripples.
vec4 draw(vec2 pixel) {
    vec3 eye = camera();
    eye.y = -eye.y;
    vec2 slopes = (pixel-vec2(256.0,0.0))/vec2(213.33333,133.33333);
    float shine = 0.0;
    float fall = 0.0;
    float t = phase();
    for (int i = 0; i<64; i++) {
        vec4 head = texelFetch(bedTex,ivec2(1,i),0);
        vec3 diff = head.xyz-eye;
        float inv = 1.0/max(0.017,diff.z);
        float x = diff.x*inv-slopes.x;
        if (abs(x)>0.61) { continue; }
        float radius = texelFetch(bedTex,ivec2(0,i),0).w*inv;
        float y = diff.y*inv-slopes.y;
        float w = radius+0.029;
        float power = (0.851+0.149*sin(2.0*t+head.w*93.4))*radius/w;
        shine += power*exp(-sq(x/w)-sq(y/(0.093+radius)));
        fall += power*exp(-sq(x/(w*1.49))-sq(y/(0.231+radius)));
    }
    // Pack a directional map of both banks into the remaining channels.
    vec2 field = vec2(0.0);
    if (mothView()>0.0) {
        vec2 square = pixel/vec2(256.0,48.0)-vec2(1.0);
        vec2 axis = vec2(square.x-square.y,square.x+square.y)*0.5;
        vec3 lightRay = normalize(vec3(axis.x,1.0-abs(axis.x)-abs(axis.y),axis.y));
        for (int i = 0; i<64; i++) {
            vec4 lamp = texelFetch(bedTex,ivec2(1,i),0);
            float capWidth = texelFetch(bedTex,ivec2(0,i),0).w;
            for (int j = 0; j<2; j++) {
                vec3 center = lamp.xyz;
                if (j==1) { center = vec3(-center.x,center.y,-center.z-1.3125); }
                vec3 delta = center-eye;
                float rangeTo = max(0.031,length(delta));
                vec3 axisLight = delta/rangeTo;
                float cosine = dot(axisLight,lightRay);
                if (cosine<0.619) { continue; }
                float span = min(0.79,capWidth/rangeTo);
                float width = span+0.027;
                float blink = (0.851+0.149*sin(2.0*t+lamp.w*93.4))*span/width;
                float dist2 = max(0.0,2.0-2.0*cosine);
                float dy2 = sq(axisLight.y-lightRay.y);
                float dx2 = max(0.0,dist2-dy2);
                float beam = exp(-dx2/sq(width)-dy2/sq(0.093+span));
                float halo = exp(-dx2/sq(width*1.49)-dy2/sq(0.231+span));
                field += vec2(beam,halo)*blink*smoothstep(0.619,0.831,cosine);
            }
        }
    }
    return vec4(shine,fall,field);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
