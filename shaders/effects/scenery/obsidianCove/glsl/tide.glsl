#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float surf;
uniform float foam;
uniform float basalt;
uniform float horizonGlow;
uniform float mist;
uniform float exposure;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }

float wrapMod(float x, float m) { return x-m*floor(x/m); }

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

// Sweeping black-sand beach centerline curving gently along the sea-cave arcade
float coveCenterX(float pzLin) {
    float a = pzLin * (6.28318530718 / 24.0);
    return 0.72 * sin(a) - 0.24 * cos(2.0 * a + 0.4);
}

// Across the mouth of the arch the protected foreshore spreads into a fan.
// Further along the walk the beach narrows and sea runs up to the pillars.
vec4 draw(vec2 pixel) {
    vec2 xz = (pixel-vec2(0.5))/12.0-vec2(9.0,0.0);
    float t = 6.28318530718*fract(time);
    float s = xz.y*0.130899694;
    float dx = xz.x-coveCenterX(xz.y);
    float apron = pow(max(0.0,0.5+0.5*cos(s-0.27)),9.0);
    float shelf = 0.742+3.54*apron+0.39*sin(3.0*s+0.71)+0.26*sin(5.0*s-0.34);
    float dist = dx-shelf;
    float runnel = noise2Z(xz*vec2(0.41,0.375),18.0)-0.51;
    float grit = noise2Z(xz*vec2(1.26,0.875),42.0)-0.51;
    float sand = -0.31-0.046*clamp(dist,-8.0,7.0)+0.048*runnel+0.017*grit;
    float shoal = smoothstep(-0.31,2.47,dist);
    float shallow = sin(0.71*dx+2.0*s+t+0.41*sin(t+4.0*s));
    float sea = -0.329+0.051*shallow+0.023*grit;
    float wave = 1.09+xz.x*1.143+5.0*s+5.0*t-0.43*sin(2.0*s)+0.82*runnel+0.73*sin(0.72*dx+3.0*s+t);
    float second = xz.x*1.94+2.0*s+7.0*t+1.27+0.46*sin(s*8.0);
    float cap = 0.5+0.5*sin(wave+0.361*sin(wave));
    float eddy = 0.5+0.5*sin(second);
    float chop = noise2Z(vec2(xz.x*2.1+0.28*sin(t),xz.y*2.0),96.0)-0.5;
    float groups = sin(0.74+xz.x*0.49-2.0*s+2.0*t+0.73*runnel);
    float rail = (0.203+0.083*groups)*sq(sq(cap));
    float roll = rail+0.083*sq(eddy)-0.071+0.089*chop;
    sea += (0.42+0.79*sat(surf))*shoal*roll;
    // Break the leading sheet into lobes where the wash runs up the sand.
    // Both scales wrap over the course, and the change dies out in deeper water.
    float swash = 1.0-smoothstep(0.0,0.083,abs(sea-sand));
    if (swash > 0.0) {
        float surge = noise2Z(vec2(0.83*xz.x+0.21*sin(t),xz.y),48.0)-0.5;
        float curl = noise2Z(vec2(1.9*xz.x-0.17*cos(t)+3.1*surge,2.25*xz.y),108.0)-0.5;
        sea += swash*(0.044*surge+0.021*curl);
    }
    return vec4(sea,sand,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
