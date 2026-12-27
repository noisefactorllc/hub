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
uniform float curtain;
uniform float braid;
uniform float power;
uniform float beacon;
uniform float ripples;
uniform float wind;
uniform float snow;
uniform float focus;
uniform highp sampler2D weatherTex;
in vec2 v_texCoord;
out vec4 fragColor;

float phaseAngle() {
    return 6.28318530718*fract(time);
}

float zoom() {
    return mix(1.083,1.346,approach);
}

vec2 projectView(vec2 pixel) {
    float span = max(1.0,1.03*resolution.y/resolution.x);
    return (pixel-vec2(0.5,0.211+0.052*altitude)*resolution)*span/resolution.y;
}

vec4 field(vec2 p) {
    vec2 g = fract(p)*512.0;
    ivec2 i = ivec2(floor(g));
    ivec2 j = (i+ivec2(1)) & ivec2(511);
    vec2 f = fract(g);
    return mix(mix(texelFetch(weatherTex,i,0),texelFetch(weatherTex,ivec2(j.x,i.y),0),f.x),
               mix(texelFetch(weatherTex,ivec2(i.x,j.y),0),texelFetch(weatherTex,j,0),f.x),f.y);
}

// Match the slope and the angular derivative of the forward chart,
// then ease into uniform sampling along the outer arc.
float polarArc(float edge, float angle) {
    return edge+angle*(1.0+edge*edge/(1.0+6.0*angle));
}

vec4 polarFold(float x0, float s) {
    float ph = phaseAngle();
    float warp = 0.46*braid+0.13;
    float u = (x0+0.068*sin(4.0*x0+ph))*(1.0-0.52*s)-0.13*s;
    float a = 5.8*u+ph+0.9*sin(8.0*u-2.0*ph);
    float x = u+0.076*warp*sin(2.6*(a-ph)+5.0*ph)+0.19*sin(ph);
    float baseY = 0.345+0.157*curtain+0.048*sin(a)+0.024*sin(14.0*u-2.0*ph)+0.019*sin(29.0*u+ph)+0.036*field(vec2(u*0.63,0.09*sin(ph))).r;
    // Low folds curl back on themselves. At a grazing angle several sheets
    // focus onto the same line, producing a narrow, travelling hem.
    float pleat = sin(28.0*u+2.0*ph+2.1*sin(a+ph));
    baseY += 0.028*warp*pleat+0.007*warp*sin(55.0*u-3.0*ph);
    float origin = baseY+0.58*s;
    float fold = origin+0.083+0.058*sin((a-ph)*1.55+2.0*ph+1.7);
    float ray = field(vec2(x*1.41+0.025*cos(ph),0.08*x+0.013*sin(ph))).r;
    float striation = field(vec2(4.2*x+0.018*sin(2.0*ph),0.44)).r;
    float thread = field(vec2(x*12.2,0.16*cos(2.0*ph))).r;
    float energy = (0.11+3.15*ray*ray)*(0.17+2.23*striation*striation);
    energy *= 0.24+1.42*thread;
    energy *= 0.86+0.29*sin(21.0*x+3.0*ph+2.0*ray);
    float filament = field(vec2(x*5.06+0.036*sin(ph),0.28)).g;
    energy *= 0.48+1.05*filament;
    return vec4(origin,fold,energy*exp(-5.2*s),s);
}

// Keep the first atlas band in the authored projection. The remaining
// bands run around the horizon from the right edge back to the left.
vec4 draw(vec2 uv) {
    float panel = floor(5.0*uv.y);
    float s = (floor(fract(5.0*uv.y)*72.0)+0.5)/72.0;
    float shift = 0.08*(travel-0.5);
    if (panel<1.0) {
        return polarFold(projectView(uv*resolution).x+shift,s);
    }
    float edge = 0.5*max(1.03,resolution.x/resolution.y);
    float extent = polarArc(edge,3.14159265359-atan(edge));
    float across = (panel-1.0+uv.x)*0.5-1.0;
    float x = sign(-across)*mix(extent,edge,abs(across));
    vec4 fold = polarFold(x+shift,s);
    if (abs(across)<0.19) {
        // Join the nonperiodic folds on both sides of the rear meridian.
        float blend = 0.5*(1.0-smoothstep(0.0,0.19,abs(across)));
        fold = mix(fold,polarFold(x+shift-2.0*sign(x)*extent,s),blend);
    }
    return fold;
}

void main() { fragColor = draw(v_texCoord); }
