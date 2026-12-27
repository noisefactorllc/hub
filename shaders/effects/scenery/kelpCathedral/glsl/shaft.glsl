#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float surge;
uniform float altitude;
uniform float sunrays;
uniform float kelpGlow;
uniform float clarity;
uniform float school;
uniform float plankton;
uniform sampler2D fluxTex;
out vec4 fragColor;

vec4 fluxLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(fluxTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(fluxTex,a,0),texelFetch(fluxTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(fluxTex,a+ivec2(0,1),0),texelFetch(fluxTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}


float causticAt(vec2 p, float depth) {
    vec2 uv = (fract(p/vec2(6.0,9.0))*vec2(144.0,216.0)+vec2(1.0))/vec2(146.0,218.0);
    vec2 flux = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.29,3.227,depth));
}

// Parameterize each refracted sheet by its footprint on the surface.
// Two neighboring flux samples fit in one fetch at integration time.
float profileAt(float x, float z) {
    float band = causticAt(vec2(x,z)*0.375,2.693);
    float iris = exp(-0.131*(x+0.53)*(x+0.53));
    float cone = smoothstep(0.576,3.374,band);
    float thin = causticAt(vec2(x*0.876,z*0.375),2.417);
    cone *= 0.274+1.341*smoothstep(0.57,2.271,thin);
    return (0.137+iris)*(0.017+cone)*(1.0-smoothstep(8.1,11.8,abs(x)));
}
vec4 draw(vec2 pixel) {
    float x = (floor(pixel.x)-512.0)*(24.0/1024.0);
    float z = 1.2*floor(pixel.y);
    return vec4(profileAt(x,z),profileAt(x+24.0/1024.0,z),0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
