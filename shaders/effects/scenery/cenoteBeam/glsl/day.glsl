#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float drift;
uniform float altitude;
uniform float sunbeam;
uniform float clarity;
uniform float caustics;
uniform float ripples;
uniform float foliage;
uniform float mist;
uniform sampler2D rimTex;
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
vec2 sunSlope() { return vec2(0.419,0.604); }
vec3 airSun() { return normalize(vec3(sunSlope().x,1.0,sunSlope().y)); }
vec3 underwaterSun() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75019); }
vec3 camera() {
    float t = tau();
    return vec3((drift-0.5)*3.19+0.19*sin(t),1.41+1.07*(altitude-0.5)+0.069*cos(t),-8.217+0.491*sin(t-0.51));
}
vec3 sight(vec2 uv) {
    vec3 eye = camera();
    vec3 fwd = normalize(vec3(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.257);
    return normalize(fwd*0.859+p.x*right+p.y*up);
}
float smin(float a, float b, float k) {
    float h = sat(0.5+0.5*(b-a)/k);
    return mix(b,a,h)-k*h*(1.0-h);
}
float aperture(vec2 p) {
    vec2 v = (p-vec2(0.391,3.271))*vec2(0.893,0.899);
    float u = v.x/max(0.00001,abs(v.x)+abs(v.y));
    float j = 1024.0*(1.0+u);
    if (v.y<0.0) { j = 1024.0*(3.0-u); }
    vec2 span = texelFetch(rimTex,ivec2(int(j)%4096,0),0).xy;
    return mix(span.x,span.y,fract(j))-length(v);
}
// Sun-facing cross section of the sinkhole. Store canopy radiance and
// the open fraction together, so moving gaps cast light into the pool.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(256.0))/46.0+vec2(0.391,3.271);
    float inside = aperture(p);
    if (inside<= -0.071) {
        vec3 outer = vec3(0.036,0.083,0.017)*(0.36+1.31*noise2(p*21.91));
        return vec4(outer,0.0);
    }
    vec2 q = p-vec2(0.391,3.271);
    float r = length(q);
    float t = tau();
    float light = bell(length((q-vec2(0.71,0.491))*0.77));
    vec3 c = vec3(0.813,0.947,1.097)*(1.073+0.591*noise2(p*0.61)+1.319*light);
    float trans = 1.0;
    for (int j = 0; j<3; j++) {
        float k = float(j);
        vec2 v = turn(q,1.791+2.073*k);
        v += vec2(0.073*sin(t+v.y*2.91),0.037*cos(2.0*t+v.x));
        float tree = noise2(v*1.37+vec2(9.07*k));
        float edge = 0.991+0.219*k+0.461*tree+0.23*noise2(4.19*v);
        float density = smoothstep(edge-0.37,edge+0.39,r+0.119*foliage+0.257*noise2(q*3.71));
        density *= smoothstep(0.09,0.44,tree+0.141*noise2(v*3.179));
        vec2 grid = vec2(v.x+v.y*0.41,v.y-v.x*0.13)*(5.71+3.971*k);
        grid += vec2(1.63*tree,1.83*noise2(v*2.93));
        grid += 0.17*sin(1.721*grid.yx+vec2(0.719,2.17));
        vec2 id = floor(grid);
        float seed = hashCell(ivec2(id));
        vec2 jitter = 0.261*(vec2(hashCell(ivec2(id+vec2(13.0,31.0))),seed)-vec2(0.5));
        vec2 leaf = turn(fract(grid)-vec2(0.5)-jitter,5.31*seed+0.271*cos(t+8.3*seed));
        float vein = 1.0-smoothstep(0.01,0.11,abs(leaf.y));
        float d = length(leaf*vec2(2.17,3.11+2.71*seed))+0.211*abs(leaf.x);
        float part = smoothstep(0.797,1.213,1.79+0.131*seed-d);
        float mask = sat(density*(part+0.47*smoothstep(0.21,0.741,noise2(v*19.17)))*(0.77+0.47*foliage));
        vec3 tissue = mix(vec3(0.023,0.049,0.009),vec3(0.269,0.49,0.049),seed*(0.41+0.71*tree));
        c = mix(c,tissue*(0.71+0.39*vein+0.191*k),mask);
        trans *= 1.0-0.91*mask;
    }
    // Dark overhanging boughs and successively finer laterals.
    for (int j = 0; j<5; j++) {
        float angle = 1.257*float(j)-0.391;
        vec2 v = turn(q,angle);
        float radius = 0.032+0.189*smoothstep(1.19,4.33,v.y);
        float x = v.x-0.241*cos(v.y*2.17+angle)+0.051*sin(9.71*v.y+angle)-0.19*v.y-0.041*sin(t+angle);
        float y = 0.271+0.611*hashCell(ivec2(vec2(float(j),173.0)));
        float endA = smoothstep(y,y+0.211,v.y);
        float trunk = 1.0-smoothstep(radius-0.013,radius+0.013,abs(x));
        float branch = v.y+0.73*abs(x)+0.071*sin(9.13*x+angle)+angle;
        float reach = 1.0-smoothstep(0.073,0.943,abs(x));
        float twig = smoothstep(0.91,0.991,cos(branch*14.71+0.47*sin(v.x*23.0)))*reach;
        float leaf = smoothstep(0.531,0.671,noise2(12.1*v+vec2(0.14*sin(t),1.31*angle)));
        float cut = endA*max(trunk,max(twig,leaf*reach));
        trans *= 1.0-cut;
        c = mix(c,mix(vec3(0.047,0.091,0.011),vec3(0.009,0.006,0.003),trunk),cut);
    }
    // A few outstretched twigs and leaflets cross the brightest gap.
    vec2 tip = q + vec2(0.067*cos(t+1.1*q.y),0.051*sin(2.0*t));
    float spine = 0.417 + 0.391*tip.x + 0.063*sin(5.3*tip.x);
    float off = tip.y - spine;
    float twigMask = 1.0-smoothstep(0.008,0.033,abs(off));
    float path = 7.71*tip.x-4.41*abs(off);
    float arc = sin(3.14159265*fract(path));
    float ellipse = 1.0-smoothstep(0.711,0.931,abs(off)*3.73+sq(2.0*fract(path)-1.0));
    float foliageMask = max(twigMask,ellipse*smoothstep(0.13,0.54,arc));
    float masking = foliageMask*smoothstep(-0.77,0.031,tip.x);
    trans *= 1.0-0.761*masking;
    c = mix(c,vec3(0.071,0.178,0.013)*(0.75+0.69*arc),masking);
    float opening = smoothstep(-0.071,0.13,inside);
    vec3 bank = vec3(0.036,0.083,0.017)*(0.36+1.31*noise2(p*21.91));
    return vec4(mix(bank,c,opening),opening*trans);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
