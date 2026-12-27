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
uniform float scan;
uniform float ion;
uniform sampler2D atlasTex;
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

float fbm4(vec2 q) {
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
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

vec4 fieldAt(vec2 p) {
    vec2 q = abs(fract(p/9.0)*2.0-vec2(1.0))*766.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(atlasTex,i,0),texelFetch(atlasTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(atlasTex,i+ivec2(0,1),0),texelFetch(atlasTex,i+ivec2(1,1),0),f.x),f.y);
}
// Pack a warped heightfield so a fissure at the edge of the bog gets
// more samples than an entire boulder on the horizon.
vec4 draw(vec2 pixel) {
    vec2 uv = pixel/vec2(1024.0,704.0);
    float z = 4.0*(exp(2.917*uv.y)-1.0);
    vec2 p = vec2((uv.x-0.5)*2.619*(z+4.0),z);
    vec4 large = fieldAt(p*0.071+vec2(3.47,1.103));
    vec4 meso = fieldAt(p*0.273+vec2(0.517,3.103)+large.xy*0.151);
    vec4 tuft = fieldAt(p*1.29+vec2(0.417,1.47));
    float x = p.x;
    float slope = smoothstep(12.0,54.0,z)*(2.87+2.75*large.y);
    slope += smoothstep(4.0,32.0,abs(x))*(0.271+1.31*large.x);
    slope += smoothstep(9.0,42.0,z)*1.134*sin(x*0.24+0.611*large.z);
    float nearLeft = ridge(x+4.51,2.67)*ridge(z-4.81,3.21);
    float nearRight = ridge(x-5.61,2.91)*ridge(z-6.391,2.491);
    float mound = ridge(x+5.601,5.11)*ridge(z-12.81,4.751);
    float next = ridge(x-7.041,4.914)*ridge(z-23.63,5.314);
    float hill = 0.373*nearLeft+0.381*nearRight+0.277*mound+0.458*next;
    float center = 0.311+0.591*sin(z*0.473)+0.396*sin(0.975*z);
    float water = length(vec2((x-center)*0.261,(z-6.13)*0.177));
    water += 0.73*(meso.x-0.51)+0.381*(meso.z-0.51)+0.13*(tuft.x-0.49);
    float basin = 1.0-smoothstep(0.371,1.241,water);
    float h = 0.131+slope+hill+(meso.y-0.54)*(0.34+0.081*min(9.0,0.36*z));
    h += (tuft.y-0.5)*0.144+0.033*tuft.w;
    h -= basin*0.391;
    // Jointed blocks with a planar weathered cap, fractured shoulders
    // and rounded intersections where the peat fills the gaps.
    vec2 q = turn(p,0.34)*vec2(0.637,0.981);
    vec2 u = floor(q);
    float outcrop = 0.0;
    for (int j = -1; j<=1; j++) {
        for (int i = -1; i<=1; i++) {
            vec2 c = u+vec2(float(i),float(j));
            float key = hashCell(ivec2(c));
            float r = hashCell(ivec2(c+vec2(71.0,6.0)));
            vec2 d = q-c-vec2(0.21+0.619*r,0.21+0.61*fract(43.146*key));
            if (dot(d,d)>0.95 || key<0.31) { continue; }
            vec2 v = turn(d,0.49*(r-0.413));
            float size = 0.157+0.43*sq(key);
            vec2 sides = abs(v)-vec2(size,size*(0.61+0.373*r));
            float cut = max(max(sides.x,sides.y),max(abs(v.x+0.51*v.y)-1.111*size,abs(v.x-v.y*0.961)-size*1.273));
            float top = 0.841*size+v.x*(0.397*r-0.17)-0.161*v.y;
            float edge = -cut*(1.031+2.761*r);
            float face = min(top,edge)-0.049*ridge(top-edge,0.139);
            outcrop = max(outcrop,face);
        }
    }
    float broken = 1.0-smoothstep(0.021,0.11,abs(meso.y+0.273*tuft.x-0.617));
    float crag = outcrop*(0.581+0.853*meso.x)+0.061*(tuft.z-0.5)+0.047*(tuft.y-0.5);
    crag -= 0.035*broken+0.397*basin;
    float rock = smoothstep(0.064,0.176,crag);
    float turf = (0.021+0.112*smoothstep(0.28,0.81,tuft.x))*smoothstep(-0.07,0.051,h);
    h += max(crag,turf)*(1.0-0.81*smoothstep(10.0,28.0,z));
    h = mix(h,slope+hill+0.13+(meso.x-0.51)*0.391,smoothstep(13.0,29.0,z));
    float moss = sat(0.521*meso.z+0.741*tuft.x-0.41*rock+0.17*broken);
    h = mix(0.071,h,smoothstep(0.118,1.17,z));
    return vec4(h,rock,moss,tuft.w);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
