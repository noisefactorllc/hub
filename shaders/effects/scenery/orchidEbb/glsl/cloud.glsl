#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float aperture;
uniform float sway;
uniform sampler2D vaporTex;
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

float bell(float x) { return exp(-x*x); }

vec2 volumeAt(vec3 p) {
    vec3 q = min(fract(p)*64.0,vec3(63.99991));
    float z = floor(q.z);
    vec2 tile = vec2(z-8.0*floor(z/8.0),floor(z/8.0));
    vec2 coord = q.xy+tile*65.0;
    ivec2 i = ivec2(coord);
    vec2 u = fract(coord);
    vec4 a = mix(texelFetch(vaporTex,i,0),texelFetch(vaporTex,i+ivec2(1,0),0),u.x);
    vec4 b = mix(texelFetch(vaporTex,i+ivec2(0,1),0),texelFetch(vaporTex,i+ivec2(1,1),0),u.x);
    vec4 f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
// A raised rim, excavated floor and pale ejecta follow the spherical limb.
vec2 caldera(vec2 p) {
    vec2 u = floor(p);
    vec2 f = fract(p);
    vec2 c = vec2(hashCell(ivec2(u)),hashCell(ivec2(u+vec2(7.0,131.0))));
    vec2 d = f-vec2(0.33)-0.34*c;
    float r = length(d)/(0.091+0.279*c.x*c.y);
    float high = exp(-sq((r-0.917)*4.97));
    float floorLight = 1.0-smoothstep(0.39,0.917,r);
    return vec2(0.441*high+floorLight*(1.19*d.x-0.359),exp(-3.07*r));
}

vec3 moon(vec3 base, vec2 slope) {
    vec2 p = (slope-vec2(0.549,0.334))/0.342;
    float r = length(p);
    vec3 sky = base+vec3(0.209,0.091,0.157)*exp(-3.67*max(0.0,r-0.919));
    if (r>=1.011) { return sky; }
    float z = sqrt(max(0.0,1.0-dot(p,p)));
    vec3 n = vec3(p,z);
    vec2 uv = p+vec2(0.269,-0.147)*z;
    float basin = fbm(uv*3.431+vec2(z*0.313));
    float scar = fbm(uv*11.71+vec2(2.831*basin));
    float high = smoothstep(0.443,0.611,0.56*basin+0.44*scar);
    vec2 craters = caldera(uv*4.879)+0.591*caldera(uv*13.1)+0.359*caldera(uv*27.31);
    float lit = sat(dot(n,normalize(vec3(0.921,0.349,0.169))));
    vec3 maria = mix(vec3(0.111,0.071,0.199),vec3(0.917,0.571,0.741),high);
    vec3 granite = maria*(0.419+0.971*lit)*max(0.13,0.319+scar+craters.x);
    granite += vec3(0.629,0.391,0.351)*craters.y+vec3(0.291,0.133,0.209)*lit;
    float limb = exp(-sq((r-0.961)*16.91));
    granite += vec3(0.419,0.217,0.419)*limb*(0.113+0.891*lit);
    granite += vec3(0.931,0.511,0.533)*pow(lit,4.181)*(0.211+high);
    float phase = smoothstep(-0.713,0.971,p.x+0.168*p.y);
    return mix(sky,granite,(0.197+0.733*phase)*(1.0-smoothstep(0.981,1.011,r)));
}

// An illuminated layer above the offshore sea fog, composited in front of the moon.
vec4 draw(vec2 pixel) {
    vec2 slope = pixel/vec2(816.0,336.0)*vec2(2.41,0.963)-vec2(1.205,0.017);
    vec3 ray = normalize(vec3(slope,1.0));
    float t = 6.28318530718*fract(time);
    float h = max(0.0,slope.y);
    vec3 sky = mix(vec3(0.613,0.327,0.469),vec3(0.179,0.113,0.261),smoothstep(0.019,0.561,h));
    sky += vec3(0.197,0.083,0.061)*bell((slope.x-0.753)*2.41)*exp(-3.721*h);
    sky = moon(sky,slope);
    float gap = smoothstep(0.016,0.093,h)*(1.0-smoothstep(0.219,0.573,h));
    if (gap<=0.0) { return vec4(sky,1.0); }
    float through = 1.0;
    vec3 haze = vec3(0.0);
    vec3 wind = vec3(0.111*sin(t),0.0,0.063*cos(t));
    for (int i = 0; i<9; i++) {
        float dist = 3.07+float(i)*0.77;
        vec3 p = ray*dist+wind;
        vec3 q = p*vec3(0.101,0.377,0.147);
        vec2 eddy = volumeAt(q);
        float wisps = volumeAt(q*3.71+vec3(0.113*eddy.x)).x;
        float height = (p.y-1.177-0.243*sin(1.811*q.x))/0.41;
        float density = sat(3.81*(eddy.x-0.469)+0.771*(wisps-0.41)-0.631*height*height);
        float a = density*gap*(0.47+0.39*veil);
        float lit = sat(0.571+0.17*height-0.083*eddy.y);
        vec3 dusk = mix(vec3(0.251,0.131,0.269),vec3(1.34,0.574,0.461),lit);
        haze += dusk*a*through;
        through *= 1.0-a;
    }
    return vec4(haze+through*sky,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
