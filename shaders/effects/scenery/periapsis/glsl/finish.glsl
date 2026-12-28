#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
const bool nmExtendedColor = false;

// Linear Display P3 to linear sRGB (D65).
vec3 nmP3Linear(vec3 c) {
    return vec3(dot(c.rg, vec2(1.22493995, -0.224940095)),
                dot(c.rg, vec2(-0.042056822, 1.04205693)),
                dot(c, vec3(-0.019637657, -0.078635984, 1.09827363)));
}

// Keep the authored primaries through the optics, then return signed, encoded sRGB.
vec3 nmP3ToWorking(vec3 c) {
    vec3 m = abs(c);
    vec3 decoded = sign(c) * mix(pow((m + vec3(0.055)) / 1.055, vec3(2.4)), m / 12.92, lessThanEqual(m, vec3(0.04045)));
    vec3 rgb = nmP3Linear(decoded);
    m = abs(rgb);
    return sign(rgb) * mix(1.055 * pow(m, vec3(1.0 / 2.4)) - vec3(0.055), m * 12.92, lessThanEqual(m, vec3(0.0031308)));
}

uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float inclination;
uniform float bank;
uniform float eclipse;
uniform float shear;
uniform float ice;
uniform float debris;
uniform float focus;
uniform float corona;
uniform float halo;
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


vec4 draw(vec2 pixel) {
    vec2 uv = pixel/resolution;
    vec3 direct = texelFetch(sceneTex,ivec2(pixel),0).rgb;
    vec3 veil = halo*optics(uv);
    float lum = intensity(direct);
    float isolation = lum/(lum+0.13+2.7*intensity(veil));
    vec3 col = direct*(1.04+0.68*isolation)+veil*0.74;
    vec2 off = uv-vec2(0.5);
    col *= vec3(1.04,1.01,0.98)*(1.0-0.91*dot(off,off));
    col = max(vec3(0.0),col-vec3(0.0028));
    float peak = max(col.r,max(col.g,col.b));
    float y = intensity(col);
    float hot = smoothstep(1.6,8.0,y);
    vec3 x = mix(col,vec3(y),0.27*hot);
    vec3 film = x*(x+vec3(0.129))/(x*(x+vec3(0.48))+vec3(0.36));
    vec3 chroma = col*((peak+0.129)/(peak*(peak+0.48)+0.36));
    vec3 display = sqrt(mix(film,chroma,0.21*(1.0-hot)));
    // Preserve the solar core through the final dither.
    display *= 1.0-0.009*hot;
    float grain = hashCell(ivec2(pixel))-0.5;
    if (nmExtendedColor) { return vec4(nmP3ToWorking(clamp(display+vec3(0.013*grain),vec3(0.0),vec3(1.0))),1.0); }
    return vec4(clamp(display+vec3(0.013*grain),vec3(0.0),vec3(1.0)),1.0);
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
