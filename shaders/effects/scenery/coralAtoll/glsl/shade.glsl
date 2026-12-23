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
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
uniform sampler2D rootTex;
out vec4 fragColor;

float sat(float a) { return clamp(a,0.0,1.0); }

float wrapMod(float x, float m) { return x-m*floor(x/m); }

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
vec3 airSun() { return normalize(vec3(0.527,0.807,1.0)); }
vec3 sunlight() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75); }
vec2 slopeSun() { return sunlight().xz/sunlight().y; }

// A soft colony shadow uses the same upward growth envelope as the tips.
// Store cover and blocker height in coordinates perpendicular to the sun.
vec4 draw(vec2 pixel) {
    vec2 p = vec2(pixel.x-101.0,pixel.y-1.0)/20.0;
    float high = -1.0;
    float sum = 0.0;
    float cloud = 0.0;
    float mean = 0.0;
    for (int i = 0; i<96; i++) {
        vec4 base = texelFetch(rootTex,ivec2(0,i),0);
        float size = base.w;
        vec2 delta = p-base.xz;
        delta.y = wrapMod(delta.y+9.0,18.0)-9.0;
        if (abs(delta.x)>3.3 || abs(delta.y)>4.81) { continue; }
        vec4 gene = texelFetch(rootTex,ivec2(1,i),0);
        float h = base.y+size*0.623;
        vec2 q = (delta+slopeSun()*h+vec2(0.32*size*gene.w,0.0))/size;
        q.y -= 0.24*q.x;
        float r = length(q*vec2(1.0,0.88));
        float w = (1.0-smoothstep(0.39,1.09,r));
        if (w>0.0) {
            float tip = h+size*(0.31+0.05*sin(8.0*q.x+4.0*q.y))*(1.0-sat(r));
            if (gene.z<0.235) { tip = h+0.041*size; }
            high = max(high,tip);
            cloud = max(cloud,w);
            mean += tip*w;
            sum += w;
        }
    }
    return vec4(cloud,mean/max(0.0001,sum),high,min(1.0,sum));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
