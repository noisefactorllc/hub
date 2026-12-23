#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float surf;
uniform float sunlight;
uniform float chalk;
uniform float turf;
uniform float warmth;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 48.0;
float wrapMod(float x, float m) { return x-m*floor(x/m); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hash21(ivec2(i)),hash21(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hash21(ivec2(i+vec2(0.0,1.0))),hash21(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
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

float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }

float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(ivec2(vec2(i.x,y0))),hash21(ivec2(vec2(i.x+1.0,y0))),u.x),
               mix(hash21(ivec2(vec2(i.x,y1))),hash21(ivec2(vec2(i.x+1.0,y1))),u.x),u.y);
}


float alongNoise(vec2 p, float cycles) {
    return mappedNoise(p*(cycles/PERIOD_Z),cycles);
}
float cove(float z) { return wrapMod(z+9.0,PERIOD_Z)-24.0; }
float strata(vec3 p) {
    float z = TAU*(p.z/PERIOD_Z);
    return p.y+0.187*sin(z*2.0+0.241*p.x)+0.016*p.x+0.056*sin(0.91*p.x+3.0*z);
}
float inshore(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 0.17+0.89*sin(3.0*a-1.1)+1.11*sin(2.0*a+0.13)-1.171*bell(0.61*(cove(z)-13.0))-3.971*bell(0.41*(cove(z)+10.5));
}
// Wave sorted shingle. Break each chalk fall into irregular buttressed
// blocks, with smaller fragments wedged between the larger stones.
float debris(vec2 p, float cells) {
    vec2 q = p*(cells/PERIOD_Z);
    vec2 ij = floor(q);
    vec2 uv = fract(q);
    float height = -1.0;
    for (int j = 0; j<9; j++) {
        vec2 k = vec2(float(j%3),float(j/3))-vec2(1.0);
        vec2 id = vec2(ij.x+k.x,wrapMod(ij.y+k.y,cells));
        float a = hash21(ivec2(id));
        float b = hash21(ivec2(id+vec2(91.0,17.0)));
        vec2 c = vec2(0.157+0.681*a,0.197+0.617*b);
        vec2 v = turn(uv-k-c,13.21*a);
        vec2 w = abs(v)*vec2(1.417+0.603*b,1.71+0.59*a);
        float rim = max(max(w.x,w.y),0.671*w.x+0.73*w.y);
        float h = (0.439*b+0.521)*sqrt(max(0.0,1.0-rim*rim))-0.921*max(0.0,rim-0.771);
        height = max(height,h+0.11*v.x);
    }
    return max(0.0,height);
}
vec4 draw(vec2 pixel) {
    vec2 v = (pixel-vec2(272.0,1.0))/24.0;
    float base = inshore(v.y);
    float n = alongNoise(v,38.0);
    float reach = base-v.x;
    float width = 1.89+0.911*sin(6.28318531*v.y/24.0-0.37)+0.59*alongNoise(v,19.0);
    float sand = (width-reach)*0.231+0.091*n;
    float tide = 1.0-smoothstep(0.31,0.97,reach/width);
    float pass0 = alongNoise(v,17.0);
    float fall = smoothstep(0.17,0.61,pass0)*smoothstep(-0.77,0.071,sand);
    float raw = debris(v,89.0);
    float coarse = raw*(0.597+0.151*chalk+0.271*n);
    float grit = alongNoise(v,379.0);
    float chips = debris(v+vec2(0.121,-0.381),249.0);
    float rise = (0.314*coarse+0.103*chips)*fall+0.13*tide*n;
    rise *= 0.51+0.67*alongNoise(v,43.0);
    float h = sand+rise+0.021*grit+0.041*(alongNoise(v,179.0)-0.5);
    return vec4(h,rise,grit,pass0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
