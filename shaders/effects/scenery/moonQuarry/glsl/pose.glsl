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
uniform float orbHeight;
uniform float orbit;
uniform sampler2D landTex;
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

float tau() { return fract(time)*6.28318530718; }
float bell(float x) { return exp(-x*x); }

vec3 camera() {
    float a = tau();
    return vec3(2.631*(travel-0.5)+0.451*sin(2.0*a),1.071+1.141*altitude,3.271*(approach-0.5));
}
vec3 source() {
    return vec3(0.513,4.141+1.971*orbHeight,13.1);
}
vec3 viewRay(vec2 uv) {
    float phase = tau();
    float tall = 1.0-smoothstep(0.61,1.37,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.201);
    film = turn(film,0.017*sin(phase)+0.017*sin(3.0*phase));
    vec3 offset = source()-camera();
    float yaw = atan(offset.x,offset.z)-0.193+0.211*tall+0.045*sin(phase)+0.057*sin(2.0*phase);
    float pitch = atan(offset.y,length(offset.xz))-0.117-0.051*tall;
    vec2 yz = turn(vec2(film.y,0.989-0.369*tall),-pitch);
    vec2 xz = turn(vec2(film.x,yz.y),-yaw);
    return normalize(vec3(xz.x,yz.x,xz.y));
}

float floorAt(vec2 p) {
    vec2 pixel = clamp(p/0.084+vec2(319.5,85.5),vec2(0.0),vec2(638.999,510.999));
    ivec2 i = ivec2(floor(pixel));
    vec2 f = fract(pixel);
    return mix(mix(texelFetch(landTex,i,0).r,texelFetch(landTex,i+ivec2(1,0),0).r,f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0).r,texelFetch(landTex,i+ivec2(1,1),0).r,f.x),f.y);
}

// Store one frame per cut stone, keeping the geometry fixed to the
// benches while the equatorial rubble rotates around the light.
vec4 draw(vec2 pixel) {
    int id = int(pixel.y);
    float t = tau();
    float s = floor(pixel.y);
    float a = hashCell(ivec2(vec2(s,3.0)));
    float b = hashCell(ivec2(vec2(s,7.0)));
    float c = hashCell(ivec2(vec2(s,41.0)));
    float d = hashCell(ivec2(vec2(s,21.0)));
    float yaw = 0.0;
    vec3 center = vec3(0.0);
    vec3 axis = vec3(0.0,1.0,0.0);
    vec3 extent = vec3(0.1);
    if (id<288) {
        float level = floor(s/36.0);
        float sector = s-level*36.0;
        float angle = (sector-17.5+0.37*sin(level*1.317)+0.091*(a-0.5))*0.119;
        float seam = 0.117*sin(angle*7.73+level*1.13)+0.091*cos(17.71*angle)+0.151*(d-0.5);
        float r = 9.971+level*1.419+seam;
        float mound = smoothstep(0.193,1.373,abs(angle+0.119));
        float shelf = 1.283+0.451*mound+0.139*cos(angle*5.713+1.731);
        float top = shelf*(level+1.0)+0.339*(b-0.531)+0.213*sin(angle*7.73+level);
        float halfH = 1.157+0.229*c+0.411*mound;
        center = vec3(r*sin(angle),top-halfH,6.137+r*cos(angle));
        extent = vec3((0.0717+0.009*b)*r,halfH,1.137+0.317*c);
        yaw = angle+0.137*(a-0.491);
        axis = normalize(vec3(0.231*(a-0.5),1.0,0.181*(c-0.39)));
    } else if (id<480) {
        float z = 1.79+12.311*sq(b);
        float side = 2.0*step(0.5,d)-1.0;
        float x = side*(0.771+6.81*a);
        float lobe = smoothstep(0.417,5.37,abs(x-0.717));
        float radius = 0.031+0.117*c+0.557*sq(sq(c))*lobe;
        float y = floorAt(vec2(x,z))+0.117*radius;
        center = vec3(x,y,z);
        extent = radius*vec3(1.21,0.713+0.53*a,0.93);
        if (id==288) { center = vec3(-4.931,0.639,4.117); extent = vec3(1.517,1.471,1.173); }
        if (id==289) { center = vec3(3.017,0.053,4.917); extent = vec3(1.17,1.039,0.837); }
        if (id==290) { center = vec3(-5.937,1.137,5.217); extent = vec3(1.43,1.289,1.11); }
        if (id==291) { center = vec3(6.317,1.17,10.331); extent = vec3(1.917,0.787,1.37); }
        if (id==292) { center = vec3(-4.711,0.231,6.731); extent = vec3(1.437,0.839,1.219); }
        if (id>=293 && id<332) {
            float x0 = -3.27-2.81*b;
            float z0 = 3.731-0.217*x0+1.77*(d-0.5);
            float radius0 = 0.147+0.429*a;
            center = vec3(x0,floorAt(vec2(x0,z0))+radius0*0.231,z0);
            extent = vec3(0.641,1.511,0.77)*radius0;
        }
        yaw = 6.2831853*d;
        axis = normalize(vec3(0.971*(a-0.5),0.537,1.271*(b-0.5)));
        if (id>=332 && id<349) {
            float x0 = -3.01-2.316*b;
            float z0 = 3.51+0.73*d;
            float height = 0.279+0.671*a;
            center = vec3(x0,floorAt(vec2(x0,z0))+0.239*height,z0);
            extent = vec3(0.219,1.0,0.297)*height;
            axis = normalize(vec3(-0.47+0.31*d,0.93,0.317*c));
        }
    } else {
        float lane = floor((s-480.0)/96.0);
        float index = s-480.0-lane*96.0;
        float angle = (index+0.73*(b-0.5))*0.065449847+t+0.891*(orbit-0.819)+0.271*lane;
        float radius = 5.173+0.279*lane+0.397*(d-0.5);
        float rock = 0.016+0.027*sq(a)+0.043*c;
        if (lane<0.5) { rock += 0.091*sq(sq(c)); }
        if (lane>1.5) { rock *= 0.683; }
        if (lane>2.5) { rock = 0.019+0.027*c; }
        if (id==480 || id==509 || id==549) { rock = 0.169; }
        vec3 delta = vec3(sin(angle)*radius,-1.439+0.057*sin(angle+0.131)+0.141*(a-0.5),-cos(angle)*radius);
        delta.y += 0.081*delta.z+0.029*lane+0.059*sin(t+3.731*b);
        center = source()+delta;
        extent = vec3(1.137+0.531*a,0.737+0.341*c,0.841+0.57*d)*rock;
        yaw = angle+6.17*a+1.213*sin(t+3.71*d);
        axis = normalize(vec3(cos(2.0*t+b*6.71),0.471+0.39*d,sin(2.0*t+b*6.71)));
    }
    vec3 right = normalize(cross(axis,vec3(sin(yaw),0.0,cos(yaw))));
    vec3 front = cross(right,axis);
    if (pixel.x<1.0) { return vec4(center,c); }
    if (pixel.x<2.0) { return vec4(right,extent.x); }
    if (pixel.x<3.0) { return vec4(axis,extent.y); }
    return vec4(front,extent.z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
