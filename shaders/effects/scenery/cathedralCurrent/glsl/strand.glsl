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
uniform float pulse;
uniform float tide;
uniform float radiance;
uniform float sunlight;
uniform float coral;
uniform float particles;
uniform float focus;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

vec2 spin(vec2 p, float a) {
    return vec2(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}


float square(float a) {
    return a*a;
}

vec2 centered(vec2 pixel) {
    return (pixel-0.5*resolution)/resolution.y*max(1.0,1.16*resolution.y/resolution.x);
}

vec2 eyeShift() {
    return vec2(1.65*(travel-0.5),0.58*(altitude-0.5));
}

float inclination(float t) {
    return -0.371-0.151*cos(t+0.471)+0.107*sin(2.0*t);
}
// Index live tentacles in bell coordinates. The centerline slope never
// exceeds 2.91. Include its change over half a row, the tile half-width,
// the full glow cutoff and the antialiasing radius.
vec4 draw(vec2 pixel) {
    float t = 6.2831853*fract(time);
    float x = (pixel.x-48.0)/32.0;
    float y = (pixel.y-35.0)/50.0;
    float spread = 0.965-0.52*smoothstep(0.02,1.6,y);
    float baseAngle = 0.21*sin(t);
    vec4 masks = vec4(0.0);
    for (int g = 0; g<2; g++) {
        uint bits = 0u;
        for (int j = 0; j<22; j++) {
            float k = float(j+22*g);
            float angle = k*2.39996+baseAngle;
            float tiltY = inclination(t)*cos(angle);
            float offset = tiltY*(0.73+0.22*pulse)*inversesqrt(1.0+square(tiltY))-0.031;
            float seed = hashCell(ivec2(vec2(k,31.0)));
            float age = y-offset;
            if (age< -0.011 || age>0.571+2.80*seed) { continue; }
            float id = hashCell(ivec2(vec2(k,41.0)));
            float phase = t*3.0+6.2831853*id-(2.3+seed*1.4)*y;
            float flicker = t*5.0+6.2*y+19.0*id;
            float stem = sin(angle)*spread+sin(phase)*(0.029+0.11*y)+0.033*sin(flicker)*y;
            if (abs(x-stem)<=0.143) { bits = bits | (1u<<uint(j)); }
        }
        masks[g] = float(bits);
    }
    return masks;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
