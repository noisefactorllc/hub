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
uniform float filaments;
uniform float fluting;
uniform float spread;
uniform float undulation;
uniform float transmission;
uniform float dew;
uniform float veil;
uniform float focus;
uniform float aperture;
uniform float drift;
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

float phase() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
// Projected clearing in the near stand. Branch and bark distances are
// evaluated here once for direct visibility and the path to the light.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(480.0,211.0))/24.0;
    float t = phase();
    float q = p.x-0.131*p.y-0.133*sin(p.y*0.67);
    float k = floor((q+0.831)/7.91);
    float seed = hashCell(ivec2(vec2(k,31.0)));
    float x = q-7.91*k-1.371-2.17*seed;
    float grain = noise2(p*vec2(6.31,0.91));
    float bark = fbm(p*vec2(14.17,1.97)+vec2(1.431*grain,0.0));
    float width = 0.591+0.531*seed+0.731*bell(p.y*0.37)-0.017*p.y;
    float trunk = abs(x)-width+0.179*(bark-0.5);
    float side = 2.0*step(0.0,x)-1.0;
    float span = abs(x)-width+0.27;
    float branchY = p.y-3.73*seed-1.37*side-0.531*span;
    float level = floor(branchY/3.731);
    float branch = hashCell(ivec2(vec2(k+0.3*side,level)));
    float along = fract(branchY/3.731)*3.731-1.831+0.371*sin(x*2.1+31.1*branch)+0.13*grain;
    float reach = span/(1.37+1.87*branch);
    float wood = abs(along)-0.159*sat(1.0-reach);
    float cover = smoothstep(1.1,5.3,p.y);
    float leaf = fbm(p*2.317+vec2(0.123*sin(t+p.y),0.091*cos(2.0*t)));
    float tip = smoothstep(0.091,0.911,reach);
    float needles = abs(along)+0.531*grain+1.39*leaf-0.79-tip*0.87;
    float spray = 1.0-smoothstep(0.77,1.37,reach);
    float hard = 1.0-smoothstep(-0.041,0.041,trunk);
    float arm = (1.0-smoothstep(-0.03,0.03,wood))*spray;
    float pad = (1.0-smoothstep(-0.17,0.19,needles))*spray;
    float twigs = (1.0-smoothstep(0.031,0.113,abs(along)))*spray;
    pad = min(pad,max(twigs,1.0-smoothstep(0.13,0.531,abs(along))));
    float coverage = max(hard,max(max(arm,twigs),pad)*cover);
    float sunlit = sat(-x/max(0.17,width)+1.17*grain-0.713);
    vec3 pigment = mix(vec3(0.037,0.027,0.041),vec3(0.147,0.097,0.127),bark);
    pigment += vec3(0.491,0.411,0.131)*sunlit*sq(bark);
    pigment = mix(pigment,vec3(0.039,0.071,0.009)*(0.471+grain),pad*(1.0-hard));
    return vec4(pigment*coverage,coverage);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
