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
uniform float wind;
uniform float ember;
uniform highp sampler2D densityTex;
out vec4 fragColor;

// Offset the shadow probes in the same sheared coordinates as the eye.
// A short directional path and a wider sky path model direct and diffuse
// transmission without rerunning the turbulence for every shadow ray.
ivec2 slot(int z) {
    return ivec2(z%8,z/8)*128;
}
float extinction(vec3 p) {
    if (min(p.x,min(p.y,p.z))<0.0 || p.x>=128.0 || p.y>=128.0 || p.z>=64.0) { return 0.0; }
    return texelFetch(densityTex,slot(int(p.z))+ivec2(p.xy),0).x;
}
vec4 draw(vec2 pixel) {
    vec4 core = texelFetch(densityTex,ivec2(pixel),0);
    if (core.x<0.002) { return vec4(0.0); }
    ivec2 id = ivec2(pixel)/128;
    vec3 p = vec3(pixel-128.0*vec2(id),float(id.x+8*id.y)+0.5);
    vec3 light = vec3(-1.63,1.33,-0.478);
    float nearD = extinction(p+light);
    float mid = extinction(p+light*2.3)+1.33*extinction(p+light*4.73);
    float farD = extinction(p+light*8.1)+1.71*extinction(p+light*13.3)+2.29*extinction(p+light*21.1);
    float optical = 0.541*nearD+0.687*mid+0.632*farD;
    float dome = extinction(p+vec3(-1.23,2.89,-0.73))+extinction(p+vec3(1.61,7.93,0.79));
    dome += extinction(p+vec3(-7.0,14.49,-0.09));
    float rim = exp(-0.914*optical)*(1.0-0.476*core.x);
    float bounce = 0.141*exp(-0.34*optical)+0.211*exp(-1.02*dome);
    float tilt = clamp(0.495+(extinction(p-light*1.16)-nearD)*0.58,0.0,1.0);
    float scatter = (0.013+rim*(0.108+0.301*tilt)+bounce*(0.168+0.342*tilt))*(0.56+0.571*core.y+0.62*core.z);
    vec3 smoke = vec3(0.054,0.059,0.074)*(0.61+core.y*0.62)+vec3(0.763,0.72,0.701)*scatter;
    smoke += vec3(0.226,0.042,0.011)*ember*exp(-p.y*0.149)*(0.94-0.56*core.x);
    float tau = 1.0-exp(-1.166*core.x);
    return vec4(tau*smoke,tau);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
