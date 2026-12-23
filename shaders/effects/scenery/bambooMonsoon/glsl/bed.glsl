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
uniform float rain;
uniform float lanterns;
uniform float mist;
uniform float wind;
uniform float focus;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

float pathX(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 0.807*sin(a+0.21)-0.339*cos(2.0*a+0.32)+0.16*sin(3.0*a-1.13);
}
float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(ivec2(floor((vec2(i.x,y0))*vec2(71.0,83.0)+vec2(4.0,3.0)))),hash21(ivec2(floor((vec2(i.x+1.0,y0))*vec2(71.0,83.0)+vec2(4.0,3.0)))),u.x),
               mix(hash21(ivec2(floor((vec2(i.x,y1))*vec2(71.0,83.0)+vec2(4.0,3.0)))),hash21(ivec2(floor((vec2(i.x+1.0,y1))*vec2(71.0,83.0)+vec2(4.0,3.0)))),u.x),u.y);
}

// Cut each slab against the bisectors to its neighbours, then break
// the arris and lower the recessed mortar into the drainage bed.
vec3 slate(vec2 p) {
    vec2 uv = p*vec2(2.19,2.75);
    vec2 i = floor(uv);
    vec2 f = fract(uv);
    vec2 best = vec2(9.0);
    float value = 0.0;
    for (int j = 0; j<9; j++) {
        vec2 q = vec2(float(j%3),float(j/3))-vec2(1.0);
        vec2 id = vec2(i.x+q.x,wrapMod(i.y+q.y,66.0));
        vec2 center = vec2(hash21(ivec2(floor((id)*vec2(71.0,83.0)+vec2(4.0,3.0)))),hash21(ivec2(floor((id+vec2(12.0,31.0))*vec2(71.0,83.0)+vec2(4.0,3.0)))));
        vec2 d = q+vec2(0.081)+center*0.838-f;
        float dsq = dot(d,d);
        if (dsq<best.x) {
            best = vec2(dsq,best.x);
            value = hash21(ivec2(floor((id+vec2(33.0,81.0))*vec2(71.0,83.0)+vec2(4.0,3.0))));
        } else { best.y = min(best.y,dsq); }
    }
    best = sqrt(best);
    return vec3(best.y-best.x,value,best.x);
}

vec4 draw(vec2 pixel) {
    vec2 p = pixel*vec2(0.01875,0.025)-vec2(6.0,0.0);
    float x = abs(p.x-pathX(p.y));
    float a = mappedNoise(p*vec2(0.81,0.75),18.0);
    float b = mappedNoise(p*vec2(2.95,3.25),78.0);
    float grit = mappedNoise(p*vec2(16.7,16.0),384.0);
    float ground = 0.081*sin(p.y*TAU/12.0);
    if (x<1.51) {
        vec3 tile = slate(p+vec2(0.024*b,0.031*grit));
        float joint = smoothstep(0.019,0.103,0.77*tile.x+0.025*grit);
        float wet = sat(0.94+0.65*b-0.57*tile.y-0.76*a);
        float relief = 0.012*tile.y-0.012*tile.z+0.025*joint;
        float curb = smoothstep(1.31,1.35,x);
        if (x>1.346) {
            joint = smoothstep(0.01,0.086,abs(fract(p.y*2.0)-0.5));
            relief = 0.042+0.014*joint-0.031*smoothstep(1.46,1.51,x);
        }
        return vec4(ground+relief+0.007*grit+0.012*b,joint,tile.y,wet*(1.0-curb));
    }
    float bank = smoothstep(1.66,2.46,x);
    float ramp = smoothstep(2.24,5.93,x);
    float d = 0.41*a+0.46*b+0.23*grit;
    float drainage = -0.053-0.015*b;
    float stone = smoothstep(0.42,0.87,d);
    float height = drainage+bank*(0.18+0.32*d+0.29*stone)+ramp*(0.61+1.57*a+0.91*b);
    return vec4(ground+height,stone,a,d);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
