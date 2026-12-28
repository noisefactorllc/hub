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
uniform float pulse;
uniform float tide;
uniform float radiance;
uniform float sunlight;
uniform float coral;
uniform float particles;
uniform float focus;
uniform sampler2D sceneTex;
uniform sampler2D glowTex;
uniform sampler2D flareTex;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

// Reconstruct the compact halo with a separable quadratic B-spline, so its
// brightness stays constant as a spark crosses a reduced-resolution texel.
vec3 spline(float f) {
    float a = 0.5-f;
    float b = 0.5+f;
    return vec3(0.5*a*a,0.75-f*f,0.5*b*b);
}

vec3 optics(vec2 uv) {
    ivec2 dims = ivec2(textureSize(glowTex,0));
    ivec2 hi = dims-ivec2(1);
    vec2 pos = uv*vec2(dims);
    ivec2 center = ivec2(pos);
    vec2 f = fract(pos)-vec2(0.5);
    vec3 wx = spline(f.x);
    vec3 wy = spline(f.y);
    vec3 glow = vec3(0.0);
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            ivec2 p = clamp(center+ivec2(i,j),ivec2(0),hi);
            glow += wx[i+1]*wy[j+1]*texelFetch(glowTex,p,0).rgb;
        }
    }
    vec3 veil = vec3(0.0);
    ivec2 base = ivec2(floor(pos-vec2(0.5)));
    vec2 t = fract(pos-vec2(0.5));
    for (int j = 0; j <= 1; j++) {
        for (int i = 0; i <= 1; i++) {
            ivec2 p = clamp(base+ivec2(i,j),ivec2(0),hi);
            vec2 w = vec2(1.0)-abs(t-vec2(float(i),float(j)));
            veil += w.x*w.y*texelFetch(flareTex,p,0).rgb;
        }
    }
    return 0.56*glow+veil;
}

float intensity(vec3 c) {
    return dot(c,vec3(0.25,0.55,0.20));
}

// Weight neighbours along the edge tangent. Depth distinguishes a silhouette
// from the thin, bright filaments drawn on a continuous facet.
vec3 resolve(ivec2 p) {
    ivec2 hi = ivec2(textureSize(sceneTex,0))-ivec2(1);
    vec4 c = texelFetch(sceneTex,p,0);
    vec4 l = texelFetch(sceneTex,max(p-ivec2(1,0),ivec2(0)),0);
    vec4 r = texelFetch(sceneTex,min(p+ivec2(1,0),hi),0);
    vec4 b = texelFetch(sceneTex,max(p-ivec2(0,1),ivec2(0)),0);
    vec4 t = texelFetch(sceneTex,min(p+ivec2(0,1),hi),0);
    vec2 jump = abs(vec2(r.a-l.a,t.a-b.a))/max(0.1,c.a);
    vec2 silhouette = smoothstep(vec2(0.04),vec2(0.32),jump);
    float gx = abs(intensity(r.rgb-l.rgb))+0.34*silhouette.x;
    float gy = abs(intensity(t.rgb-b.rgb))+0.34*silhouette.y;
    float contrast = abs(intensity(4.0*c.rgb-l.rgb-r.rgb-b.rgb-t.rgb));
    float detail = contrast/(0.10+contrast+gx+gy);
    float edge = max(silhouette.x,silhouette.y);
    float direction = (gx+0.023)/(gx+gy+0.046);
    vec3 along = mix(l.rgb+r.rgb,t.rgb+b.rgb,mix(direction,0.5,edge*0.28));
    float blend = mix(0.14+0.19*detail,0.46,edge);
    return mix(c.rgb,0.5*along,blend);
}

vec4 draw(vec2 pixel) {
    vec2 uv = pixel/resolution;
    vec3 direct = resolve(ivec2(pixel));
    vec3 spill = 0.87*optics(uv);
    // Compare the source with the surrounding glow in linear light.
    // Isolated sparks can take more exposure than a broad luminous facet.
    float source = intensity(direct);
    float surround = intensity(spill);
    float isolation = source/(source+0.033+2.1*surround);
    vec3 light = direct*(0.95+0.72*isolation)+0.94*spill;
    vec2 off = uv-vec2(0.5);
    light = max(vec3(0.0),light-vec3(0.0016));
    light *= vec3(1.06,1.03,1.13)*(1.0-0.85*dot(off,off));

    // Blend a per-channel film curve with a shared gain to keep neon hues
    // distinct. Ease just the brightest reflections toward neutral.
    float peak = max(light.r,max(light.g,light.b));
    float y = intensity(light);
    float highlight = smoothstep(1.35,7.0,y);
    vec3 x = mix(light,vec3(y),0.24*highlight);
    vec3 film = x*(x+vec3(0.117))/(x*(x+vec3(0.54))+vec3(0.32));
    vec3 chroma = light*((peak+0.12)/(peak*(peak+0.55)+0.3));
    vec3 display = sqrt(mix(film,chroma,0.30-0.22*highlight));
    return vec4(clamp(display+vec3((hashCell(ivec2(pixel))-0.5)*0.009),vec3(0.0),vec3(1.0)),1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(gl_FragCoord.xy)); }
