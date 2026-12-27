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
uniform float sunrise;
uniform float eruption;
uniform float wind;
uniform float steam;
uniform float frost;
uniform float clarity;
uniform float ripples;
uniform float flurries;
uniform float focus;
out vec4 fragColor;

ivec2 cellIndex(vec2 p) {
    return ivec2(int(p.x),int(p.y));
}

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
    return mix(mix(hashCell(cellIndex(i)),hashCell(cellIndex(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(cellIndex(i+vec2(0.0,1.0))),hashCell(cellIndex(i+vec2(1.0))),f.x),f.y);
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
float bell(float a) { return exp(-a*a); }

// Density is cached in horizontal rows of depth slices. Lift the folds
// through a full period while curling a slower octave around the plume.
float eddy(vec3 p) {
    vec3 b = floor(p);
    vec3 f = fract(p);
    f = f*f*(vec3(3.0)-2.0*f);
    vec2 uv = b.xy+vec2(39.0,91.0)*b.z;
    float a = mix(hashCell(cellIndex(uv)),hashCell(cellIndex(uv+vec2(1.0,0.0))),f.x);
    float c = mix(hashCell(cellIndex(uv+vec2(0.0,1.0))),hashCell(cellIndex(uv+vec2(1.0))),f.x);
    uv += vec2(39.0,91.0);
    float d = mix(hashCell(cellIndex(uv)),hashCell(cellIndex(uv+vec2(1.0,0.0))),f.x);
    float e = mix(hashCell(cellIndex(uv+vec2(0.0,1.0))),hashCell(cellIndex(uv+vec2(1.0))),f.x);
    return mix(mix(a,c,f.y),mix(d,e,f.y),f.z);
}

vec4 draw(vec2 px) {
    vec2 tile = floor(px/vec2(160.0,64.0));
    vec2 uv = px-tile*vec2(160.0,64.0)-vec2(0.5);
    float z = 7.0+(tile.x+tile.y*8.0)*0.5;
    float t = tau();
    float x = uv.x*0.20-12.0;
    float y = uv.y*0.145-0.58;
    vec3 axis = vec3(0.47*x,0.57*y,0.51*z)+0.37*vec3(cos(t),sin(t),cos(t*2.0));
    float fold = eddy(axis)+0.32*eddy(axis*2.47)-0.66;
    float twist = eddy(axis.zxy+vec3(4.61,3.21,1.72))+0.47*eddy(axis*2.41+vec3(1.07))-0.735;
    float floorY = y-0.07*(z-8.0);
    float v = max(0.0,floorY+1.26*fold*smoothstep(0.0,1.1,floorY));
    float shear = 0.84+0.64*wind;
    float u = x-v*shear+2.97*twist+0.61*fold;
    float h = 0.79*exp(-0.117*v);
    float mainVent = 0.0;
    vec3 warped = vec3(x+1.61*twist,v,z+1.13*fold);
    for (int i = 0; i < 7; i++) {
        float k = float(i);
        float level = 0.42+0.89*k+0.21*sin(2.37*k-2.0*t);
        vec3 core = vec3(-3.71+shear*level+0.49*sin(t-k*1.31),level,22.0+0.77*cos(k*2.16+t));
        vec3 delta = (warped-core)/vec3(1.22+0.19*level,0.83+0.15*level,1.49+0.081*level);
        mainVent += 0.57*(1.0-smoothstep(0.11,1.84,dot(delta,delta)));
    }
    float cauldron = bell((u-9.22)/(1.48+0.5*v))*bell((z-16.9)/2.04);
    float seeps = bell((u-2.23)/(1.41+0.24*v))*bell((z-19.7)/1.73);
    float damp = 0.22*bell((v-0.26)/0.54)*bell((z-13.9)/5.75);
    float weight = damp+h*(1.89*mainVent+0.28*cauldron*exp(-0.24*v)+0.52*seeps*exp(-0.38*v));
    if (weight < 0.014) { return vec4(0.0); }
    vec3 p = vec3(0.56*x+0.13*twist,0.68*v,0.68*z);
    float phase = fract(time);
    float a = eddy(p+vec3(0.27*sin(t),-3.39*phase,0.19*cos(t)));
    float b = eddy(p+vec3(0.27*sin(t),3.39*(1.0-phase),0.19*cos(t)));
    float swirl = mix(a,b,smoothstep(0.0,1.0,phase));
    p.x += 1.14*(swirl-0.49);
    vec3 drift = vec3(sin(2.0*t),cos(2.0*t),0.42*sin(t));
    float g = eddy(p*2.08+0.83*drift);
    float billow = 1.0-abs(2.0*eddy(3.8*p+vec3(1.32*g)-0.54*drift)-1.0);
    float turbulence = 0.59*swirl+0.31*g+0.237*billow;
    float rho = smoothstep(0.525,0.749,turbulence+0.147*weight)*weight;
    rho *= smoothstep(0.01,0.54,floorY)*(1.0-smoothstep(6.32,8.05,y));
    rho *= smoothstep(-11.9,-9.0,x)*(1.0-smoothstep(17.8,19.71,x));
    return vec4(rho,billow,g,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
