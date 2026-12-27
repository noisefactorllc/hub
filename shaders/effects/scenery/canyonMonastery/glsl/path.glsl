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
uniform float erosion;
uniform float lamps;
uniform float sunlight;
uniform float haze;
uniform float motes;
uniform float focus;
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
vec3 camera() {
    float t = tau();
    float z = 3.931*approach-2.661;
    return vec3(-1.691+0.601*(travel-0.5)-0.307*z+0.131*sin(2.0*t),1.871+0.741*altitude+0.056*sin(8.0*t),z);
}
vec3 viewRay(vec2 uv) {
    float t = tau();
    float tall = 1.0-smoothstep(0.67,1.49,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.241);
    p = turn(p,0.019*sin(2.0*t)-0.016*cos(t));
    vec2 yz = turn(vec2(p.y,1.029-0.347*tall),0.011+0.061*(0.5-altitude)+0.026*cos(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.202-0.098*(travel-0.5)-0.154*tall);
    return normalize(vec3(xz.x,yz.x,xz.y));
}


vec3 keyLight() { return normalize(vec3(-1.131,0.417,1.0)); }
float faceX(float z) { return 3.917-0.307*z; }
float lip(float z) {
    return -4.421+0.594*sin(0.841*z+0.33)+0.151*sin(1.78*z)+0.49*smoothstep(5.7,8.7,z);
}
float meander(float z) {
    return -12.97-0.494*z+3.831*sin(z*0.251+0.781)+1.13*sin(0.413*z)+1.317*sin(0.586*z);
}
float bench(float z) {
    return -3.01*smoothstep(14.71,18.41,z)-4.33*smoothstep(17.13,34.71,z)-3.69*smoothstep(34.71,41.19,z)-3.14*smoothstep(41.19,60.0,z);
}
// Worn flagstones and angular clasts follow the curved stair nosings.
vec4 draw(vec2 pixel) {
    vec2 g = pixel/vec2(73.0,61.0)-vec2(6.0,0.521);
    float x = g.x;
    float z = g.y;
    vec2 q = vec2(x-0.307*z,z);
    float band = fbm(q*2.79);
    float grain = noise2(q*83.31);
    float ridge = noise2(q*13.41+vec2(0.811*band));
    float edge = lip(z)+0.193*(band-0.5)+0.129*(ridge-0.5);
    float span = x-edge;
    float mid = span-1.391-0.47*cos(0.717*z);
    float shoulder = 0.179+0.81*smoothstep(0.521,1.691,abs(mid));
    float line = z-4.714+0.069*x+0.223*sin(x*1.41+z*0.771)+0.031*(ridge-0.47)*erosion+0.031*band;
    float fx = x+0.331*sin(0.931*z)+0.041*band;
    float stair = line/0.471;
    float wear = 1.0-shoulder;
    float height = clamp(floor(stair)+smoothstep(0.834-0.191*wear,1.0,fract(stair)),0.0,6.0)*0.147;
    float seam = min(abs(fract(fx*1.093+floor(stair)*0.481)-0.5),min(fract(stair),1.0-fract(stair)));
    float block = hashCell(ivec2(vec2(floor(stair),floor(fx*1.093+floor(stair)*0.481+0.5))));
    float crack = 1.0-smoothstep(0.011,0.061,seam);
    float worn = smoothstep(0.21,0.84,band+0.316*(ridge-0.419));
    float outcrop = smoothstep(0.63,1.61,abs(mid))*smoothstep(0.26,0.671,band);
    float side = smoothstep(-1.47,-0.19,x)*(1.0-smoothstep(3.7,6.94,z));
    float amount = (0.71*side+0.071*outcrop)*(1.0-smoothstep(7.81,10.0,z));
    float rock = max(0.0,1.0-abs(2.0*noise2(q*3.71+vec2(0.41*band))-1.0));
    float tile = height+0.028*block-0.019*crack+0.018*worn+0.006*ridge;
    float sand = height+0.039*band+0.031*shoulder*ridge;
    float relief = mix(tile,sand,wear*smoothstep(0.31,0.741,band));
    relief += amount*(0.31+0.081*rock+0.053*ridge)+0.003*(grain-0.51);
    relief -= smoothstep(0.39,0.733,-span+0.419)*(0.681+0.31*ridge);
    return vec4(relief,span,crack,worn);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
