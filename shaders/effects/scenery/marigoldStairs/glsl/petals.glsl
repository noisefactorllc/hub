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
uniform float turquoise;
uniform float sunlight;
uniform float focus;
uniform float motes;
out vec4 fragColor;

float hashPetal(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

// Pack overlapping cupped florets on the dome of a blossom.
// The outermost free ends contribute to both silhouette and relief.
vec4 draw(vec2 pixel) {
    vec2 uv = pixel/144.0;
    vec2 p = 2.0*fract(uv)-vec2(1.0);
    float variant = floor(uv.x)+3.0*floor(uv.y);
    float r = length(p);
    float az = atan(p.y,p.x);
    float best = -1.0;
    float shade = 0.0;
    float rib = 0.0;
    float hue = 0.0;
    for (int j = 0; j<8; j++) {
        float k = float(j);
        float petals = 5.0+4.0*k;
        float a = az*(petals/6.2831853)+0.337*k+0.269*variant;
        float idx = floor(a+0.5);
        float wrap = idx-petals*floor(idx/petals);
        float seed = hashPetal(ivec2(vec2(wrap+37.0*variant,k)));
        float angle = (a-idx+0.411*(seed-0.5))*6.2831853/petals;
        float center = 0.041+k*0.112+0.087*(seed-0.5);
        float u = r*sin(angle)*11.1;
        float v = (r*cos(angle)-center)*6.73;
        u += 0.157*cos(3.41*v+9.17*seed);
        float lip = 0.091*sin(11.3*u+seed)+0.057*sin(u*24.1);
        float q = (v-lip)*(v-lip)+u*u*(1.173-0.49*clamp(v,-1.0,1.0));
        if (q>1.0) { continue; }
        float height = 0.719*sqrt(max(0.0,1.0-center*center))+0.093*v+0.039*u*u+0.021*lip+0.077*seed;
        if (height>best) {
            best = height;
            rib = (0.53+0.47*sin(15.73*u+2.11*v))*(0.639+0.361*seed);
            shade = (0.477+0.563*v+0.231*sqrt(max(0.0,1.0-q)))*(0.641+0.811*seed);
            hue = seed;
        }
    }
    return vec4(best,shade,rib,hue);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
