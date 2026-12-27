#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float ascend;
uniform float bankAngle;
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


// The procession ascends on a rising curve. Keep the distant bends
// in the same frame as the nearest steps and the wind-carved valley.
float procession(float z, float t) {
    float a = 0.197*z+0.471*sin(t)+0.131*cos(2.0*t);
    return 0.061*z-(2.17+0.041*z)*sin(a)+0.37*sin(t*2.0+0.051*z);
}
vec2 heightAt(vec2 p, float t) {
    float stairX = procession(p.y,0.0);
    float sideDist = abs(p.x - stairX);

    // Sculpted asymmetric barchan dune ridges with crisp knife-edge crests (1.0 - abs(sin(...))).
    float warp = 0.55 * sin(p.y * 0.19 + p.x * 0.14) + 0.35 * fbm(p * 0.18);
    float ridgeA = 1.0 - abs(sin(p.x * 0.34 - p.y * 0.14 + warp * 1.15));
    float ridgeB = 1.0 - abs(sin(p.x * 0.21 + p.y * 0.23 - warp * 0.85 + 1.4));
    float crestA = pow(clamp(ridgeA, 0.0, 1.0), 1.65);
    float crestB = pow(clamp(ridgeB, 0.0, 1.0), 1.85);

    // Broad rolling swells rise higher farther off the staircase flanks so dunes frame the procession.
    float flankLift = smoothstep(1.9, 6.8, sideDist) * 1.29;
    float baseSlope = p.y * 0.046 - 0.64;
    float macroDune = (1.219 * crestA + 0.827 * crestB) * (0.45 + 0.55 * smoothstep(1.6, 5.2, sideDist));
    // Subtle periodic wind-driven sand ripples across dune slopes (exact t0 == t1 via sin/cos of t).
    float curl = 2.33*sin(p.x*1.071+p.y*0.73)+1.771*warp;
    float ripple = 0.013 * sin(p.x*13.9+p.y*8.731+0.43*sin(t)+curl);
    // Keep dune terrain safely tucked underneath the carved stair treads along the centerline.
    float stairClear = smoothstep(0.73, 3.73, sideDist);
    float swell = 0.51*smoothstep(7.0,15.0,p.y)*sin(p.x*0.81+0.271*p.y);
    float ridge = smoothstep(6.0,12.0,p.y)*(0.431+0.719*crestB);
    float h = baseSlope + (macroDune + flankLift + swell + ridge)*stairClear + ripple;
    return vec2(h,h-ripple);
}

vec4 draw(vec2 pixel) {
    // Share the elevation field between tracing, shading and contact tests.
    vec2 p = (pixel-vec2(320.0,86.0))*0.084;
    float t = fract(time)*6.28318530718;
    vec2 h = heightAt(p,t);
    vec2 wideP = (pixel-vec2(320.0,256.0))*0.513+vec2(0.0,14.28);
    vec2 wide = heightAt(wideP,t)-vec2(0.046*(wideP.y-clamp(wideP.y,-29.0,37.0)));
    return vec4(h.x,wide.x,h.y,wide.y);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
