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
uniform float sag;
uniform float sunrise;
uniform float overgrowth;
uniform float haze;
uniform float enamel;
uniform float swing;
uniform sampler2D karstTex;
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
float wrap(float v, float per) { return per*fract(v/per+0.5)-0.5*per; }
float bell(float v) { return exp(-v*v); }
float taper(float y) { return 0.0171*(y+13.0); }
float bedJoint(float layer) {
    return max(0.0,0.107-0.671*abs(fract(layer)-0.5));
}
float bedding(vec3 p) { return 0.431*p.y+0.079*p.x; }
float cycle() { return 6.28318530718*fract(time); }
float lineHeight(float z) {
    float x = wrap(z-10.0,48.0)/24.0;
    return (x*x-1.0)*(1.171+0.511*sag);
}
vec3 camera() {
    float z = 48.0*fract(travel);
    float t = cycle();
    return vec3(-2.137+0.111*sin(3.0*t)+0.191*(approach-0.5),lineHeight(z)-3.041+(altitude-0.5)*1.1,z);
}
vec3 viewRay(vec2 uv) {
    float t = cycle();
    float tall = 1.0-smoothstep(0.69,1.59,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.157*resolution.x);
    p = turn(p,0.023*sin(3.0*t+0.431)+0.009*cos(t));
    vec2 yz = turn(vec2(p.y,1.073-0.307*tall),0.103+0.031*sin(2.0*t+0.171)+0.031*tall);
    vec2 xz = turn(vec2(p.x,yz.y),-0.057-0.121*(approach-0.5)-0.071*tall);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
vec3 sun() { return normalize(vec3(-0.311,0.049+0.043*sunrise,1.0)); }
vec4 field(vec2 p) {
    vec2 q = vec2(clamp(p.x*10.66666667+511.5,0.0,1022.99),p.y*10.66666667-0.5);
    vec2 f = fract(q);
    int k = int(q.x);
    int m = int(floor(q.y)) & 511;
    int n = (m+1) & 511;
    vec4 a = mix(texelFetch(karstTex,ivec2(k,m),0),texelFetch(karstTex,ivec2(k+1,m),0),f.x);
    vec4 b = mix(texelFetch(karstTex,ivec2(k,n),0),texelFetch(karstTex,ivec2(k+1,n),0),f.x);
    return mix(a,b,f.y);
}
// The valley volume stores the crest, condensate, self-shadow and
// sunward clearance in a periodic chart of the ground below.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(384.5,0.5))*0.125;
    float t = cycle();
    float z = abs(wrap(p.y+2.171*sin(t),48.0));
    vec2 uv = vec2(p.x+0.83*sin(t),z+0.71*cos(t));
    vec2 tide = vec2(0.43*sin(t+0.37*uv.y),0.37*cos(0.19*uv.x+2.0*t));
    float sky = fbm(uv*0.119+tide);
    float billow = fbm(uv*0.47+vec2(1.73*sky)+tide);
    float froth = fbm(uv*1.511+vec2(billow,sky)*1.37+tide);
    float dune = 0.61*sky+0.29*billow+0.1*froth;
    float center = -18.91+4.77*(haze-0.5)+10.71*(dune-0.5);
    float density = smoothstep(0.331,0.637,dune+0.29*(froth-0.491));
    float cover = 0.0;
    float shadow = -53.0;
    vec3 s = sun();
    for (int j = 0; j<7; j++) {
        float k = float(j);
        float stepZ = 1.81+2.71*k+0.27*k*k;
        vec2 q = p+s.xz*stepZ;
        vec2 h = field(q).xy;
        float reach = h.y-stepZ*s.y;
        float vis = (1.0-smoothstep(-0.53,1.671,h.x))*smoothstep(center-3.1,center+4.31,reach);
        shadow = max(shadow,reach-17.1*smoothstep(0.17,2.17,h.x));
        cover = max(cover,vis);
    }
    float bright = (0.397+0.91*billow+0.73*(froth-0.5))*(1.0-0.57*cover);
    return vec4(center,density,bright,shadow);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
