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
uniform float breath;
uniform float curl;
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

float spine(float z) {
    return 0.213*z+0.197*sin(0.493*z)+0.276*smoothstep(4.0,8.0,z)+10.63*smoothstep(11.0,26.0,z);
}
float scaleAt(float z) {
    return 1.0-0.842*smoothstep(11.0,27.0,z);
}
float crest(float z) {
    return 0.251*sin(z*0.631)+0.049*z+1.137*smoothstep(16.0,22.0,z)-1.31*smoothstep(22.0,26.3,z);
}

// Trabecular cavities deepen toward the outer sockets.
float marrowPit(vec2 p, float scale) {
    vec2 q = turn(p, 0.42) * scale;
    vec2 id = floor(q);
    float bestD = 1.0;
    for (int iy = -1; iy <= 1; iy++) {
        for (int ix = -1; ix <= 1; ix++) {
            vec2 g = id + vec2(float(ix), float(iy));
            vec2 o = vec2(hashCell(ivec2(g + vec2(11.0, 3.0))), hashCell(ivec2(g + vec2(29.0, 17.0))));
            vec2 d = (g + vec2(0.18) + 0.64 * o) - q;
            bestD = min(bestD, dot(d, d));
        }
    }
    return 1.0 - smoothstep(0.02, 0.28, bestD);
}

float heightAt(vec2 p) {
    float size = scaleAt(p.y);
    float x = min(2.7, abs(p.x - spine(p.y)) / size);
    float z = (p.y - 2.51 - 0.107 * sin((p.y - 2.51) * 1.138)) / 1.687;
    float fold = abs(fract(z + 0.5) - 0.5);
    float macroWear = fbm(p * 1.45);
    float fineBone = fbm(p * 4.20);
    float baseY = crest(p.y) + 0.047 + 0.032 * (macroWear - 0.5) + 0.022 * (fineBone - 0.5);

    float inlet = max(0.0, 1.0 - 1.45 * fold);
    float buckle = abs(fract(z + 0.5 + 0.036 * sin(3.4 * x + 0.72 * p.y) + 0.045 * (noise2(1.8 * p) - 0.5)) - 0.5);

    // Hollow the track between the flared rib roots.
    float pathDip = -0.027 * (1.0 - smoothstep(0.18, 0.92, x));

    float saddle = 0.247 * exp(-61.07 * buckle * buckle) * (0.193 + 0.807 * smoothstep(0.29, 1.113, x));
    float ribFlare = 0.119 * sq(smoothstep(0.55, 1.58, x)) * (0.42 + 0.58 * inlet);
    float ridge = pathDip + saddle + ribFlare;

    // Marrow cavities cut into both edges of the saddle.
    float flankZone = smoothstep(0.58, 1.38, x) * (1.0 - smoothstep(1.62, 2.02, x));
    float pitBig = marrowPit(p, 1.85);
    float pitMid = marrowPit(p + vec2(4.7, -2.3), 3.65);
    ridge -= (0.071 * pitBig + 0.041 * pitMid) * flankZone * (0.45 + 0.55 * smoothstep(0.32, 0.76, macroWear));

    vec2 grit = turn(p, 0.371) * 6.71;
    vec2 id = floor(grit);
    vec2 drift = vec2(hashCell(ivec2(id)), hashCell(ivec2(id + vec2(3.0)))) - vec2(0.5);
    vec2 q = fract(grit) - vec2(0.5) - 0.431 * drift;
    float r = 0.067 + 0.214 * hashCell(ivec2(id + vec2(5.0)));
    float pebble = sqrt(max(0.0, r * r - dot(q, q))) * 0.067;
    float scree = smoothstep(0.637,1.227,x);
    ridge += pebble * scree * smoothstep(0.271, 0.721, 0.511 * hashCell(ivec2(id+vec2(13.0))) + 0.389*noise2(p * 1.15) + x * 0.131);

    vec2 ledge = turn(p, -0.31) * 2.217;
    vec2 key = floor(ledge);
    vec2 grain = fract(ledge) - vec2(0.5) - 0.367 * (vec2(hashCell(ivec2(key)),hashCell(ivec2(key+vec2(11.0))))-vec2(0.5));
    float large = sqrt(max(0.0,sq(0.117+0.201*hashCell(ivec2(key+vec2(3.1,4.1)))) - dot(grain,grain)));
    ridge += large * 0.193 * scree * smoothstep(0.547,0.803,0.71*macroWear+0.347*hashCell(ivec2(key+vec2(13.0)))+0.167*x);
    ridge += 0.013 * noise2(p*19.13) * (macroWear+0.217);
    float edge = smoothstep(1.611, 2.171, x + 0.12 * (macroWear - 0.5) + 0.381 * fold);
    return baseY + ridge * size - edge * 2.07 - smoothstep(1.86, 2.237, x) * 8.0 - smoothstep(24.11, 28.0, p.y) * 9.0;
}

vec4 draw(vec2 pixel) {

    float z = (pixel.y - 65.0) * 0.027;
    vec2 p = vec2(spine(z) + (pixel.x - 160.0) * 0.014, z);
    return vec4(heightAt(p), 0.0, 0.0, 1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
