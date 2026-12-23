#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float rapids;
uniform float maple;
uniform float mist;
uniform float sunbeams;
uniform float leaves;
uniform float warmth;
uniform sampler2D clastTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 36.0;

float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}
float gorgeX(float z) {
    float a = z*TAU/PERIOD_Z;
    return 0.71*sin(a)-0.36*cos(2.0*a+0.35)+0.13*cos(4.0*a);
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

vec2 rockShelf(vec2 xz, float repeatZ, int row, float abrasion) {
    float size = PERIOD_Z/repeatZ;
    vec2 q = vec2(xz.x*0.78,xz.y)/size;
    vec2 base = floor(q);
    vec2 best = vec2(0.0);
    for (int i = 0; i < 9; i++) {
        vec2 g = base+vec2(float(i%3),float(i/3))-vec2(1.0);
        vec4 seed = texelFetch(clastTex,ivec2(int(g.x)+48,int(wrapMod(g.y,repeatZ))+row),0);
        vec2 u = q-g-vec2(0.13)-seed.xy*0.74;
        float a = seed.x;
        float b = seed.y;
        vec2 axis = seed.zw;
        // Intersect a compressed ellipsoid with tilted joint planes.
        // Opposing facets flatten the crown, with a rounded water-worn toe.
        vec2 r = vec2(dot(u,axis),dot(u,vec2(-axis.y,axis.x)))/vec2(0.719,0.491+0.103*b);
        vec2 t = abs(r);
        float octagon = max(max(t.x,t.y),0.57*t.x+0.773*t.y);
        if (octagon>=1.0) { continue; }
        float c = (inversesqrt(dot(axis,axis))-0.44)/0.64;
        float upper = 0.63+0.263*a+(0.19-0.36*b)*r.x+(0.25*a-0.11)*r.y;
        upper = min(upper,0.941-0.361*r.x-0.341*r.y);
        upper = min(upper,1.067+0.497*r.x+0.247*r.y);
        float bevel = 1.04-0.343*octagon-1.871*max(0.0,octagon-0.587);
        float dome = sqrt(max(0.0,1.0-dot(r,r)*0.85));
        float clast = min(bevel,mix(upper,dome,abrasion));
        float h = max(0.0,clast-0.079)*size*(0.232+0.322*c);
        if (h>best.x) { best = vec2(h,c); }
    }
    return best;
}

// A periodic survey shared by the camera, rapids and contact shadows.
// Conjugate fractures cut both the river stones and the upper shelves.
vec4 draw(vec2 pixel) {
    vec2 p = pixel*vec2(0.03125,0.045)-vec2(7.0,0.0);
    float x = abs(p.x-gorgeX(p.y));
    float a = p.y*(TAU/PERIOD_Z);
    float mass = mappedNoise(vec2(p.x*0.62,p.y*0.25),9.0);
    float scree = mappedNoise(p*vec2(1.79,1.5),54.0);
    float grit = mappedNoise(p*vec2(7.3,7.0),252.0);
    float bank = x-2.91+0.27*sin(3.0*a+0.9*p.x)+1.1*(mass-0.50)+0.37*(scree-0.5);
    float ridge = smoothstep(-1.04,0.87,bank);
    float wall = smoothstep(0.19,2.17,bank);
    float crest = smoothstep(-0.48,0.18,cos(6.0*a+0.82*sin(2.0*a)+0.54*p.x));
    float bed = -0.543+0.084*grit+0.141*scree+0.066*crest;
    bed += 0.45*ridge+wall*(0.43+0.58*mass+0.33*scree);
    vec2 granite = rockShelf(p,13.0,0,0.045);
    vec2 block = rockShelf(p+vec2(3.28,1.63),31.0,13,0.125);
    vec2 gravel = rockShelf(p,85.0,44,0.55);
    float cut = abs(2.0*mappedNoise(vec2(p.x*1.98+0.17*scree,p.y*2.25),81.0)-1.0);
    float vein = 1.0-smoothstep(0.003,0.153,cut);
    float slab = granite.x*(0.517+0.079*crest+0.58*ridge+0.23*wall);
    float cobble = block.x*(0.48+0.19*crest+0.93*ridge);
    float rise = max(max(slab,cobble+0.15*slab),gravel.x);
    rise *= (0.91+0.16*scree+0.092*grit-0.091*vein);
    float moss = smoothstep(0.36,0.77,mass*0.51+0.42*scree+0.26*grit)*ridge;
    // Gravel bars pin a pair of exposed slabs across the stream.
    float bar = wrapMod(p.y-0.84,9.0)-4.5;
    float stagger = 0.48*sin(4.0*a);
    vec2 d0 = vec2((p.x-gorgeX(p.y)+1.43+stagger)*1.12,(bar-0.6)*1.65);
    vec2 d1 = vec2((p.x-gorgeX(p.y)-1.18+stagger)*1.28,(bar+0.13)*1.51);
    float radial = min(dot(d0,d0),dot(d1,d1));
    float roof = min(0.94+0.37*bar-0.13*p.x,0.91-0.37*bar+0.13*p.x);
    float shelf = min(sqrt(max(0.0,1.17-radial+0.24*scree)),roof);
    rise = max(rise,(0.74+0.16*scree)*(shelf-0.087*vein+0.098*(grit-0.51)));
    rise += 0.105*exp(-bar*bar*1.25);
    float h = bed+rise+ridge*(0.084*grit+0.164*moss-0.097*vein);
    float seam = smoothstep(0.04,0.24,h);
    h += seam*(0.042*(grit-0.6)-0.051*vein);
    float tone = mix(gravel.y,block.y,step(gravel.x,cobble));
    if (radial<1.0) { tone = 0.31+0.43*mass; }
    return vec4(h,mix(tone,granite.y,step(cobble,slab)),moss,rise);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
