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

// Use signed elevation for the two faces of the gorge. Intersecting
// these faces with the bed gives recessed walls below projecting strata.
vec4 draw(vec2 pixel) {
    vec2 u = (pixel-vec2(224.0,0.0))*vec2(0.0375,0.045);
    float y = abs(u.x);
    float s = sign(u.x);
    float a = u.y*TAU/36.0;
    float shoulder = mappedNoise(u*vec2(0.38,0.25),9.0);
    float grit = mappedNoise(u*vec2(7.2,6.5),234.0);
    vec2 p = vec2(u.x+0.45*sin(2.0*a)+0.213*cos(4.0*a+u.x),u.y+0.34*u.x);
    float joint = mappedNoise(p*vec2(2.04,1.25),45.0);
    float cleavage = abs(2.0*joint-1.0);
    float cut = 1.0-smoothstep(0.02,0.177,cleavage);
    vec2 ledge = rockShelf(p*vec2(1.53,1.0),13.0,0,0.04);
    vec2 cap = rockShelf(p,31.0,13,0.12);
    float jut = max(0.85*ledge.x,0.81*cap.x+0.18*ledge.x);
    float width = 3.94+0.21*s*sin(a*2.0+0.36)+0.93*(shoulder-0.5)+0.26*y;
    width += smoothstep(2.13,6.19,y)*(0.41+1.91*shoulder);
    width -= jut*(0.67+0.37*joint)+0.19*grit-0.094*cut;
    width = mix(5.43,width,smoothstep(0.02,1.47,y));
    float tuft = smoothstep(0.35,0.78,0.56*shoulder+0.34*joint+0.21*grit);
    return vec4(gorgeX(u.y)+s*width,ledge.y,tuft,jut);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
