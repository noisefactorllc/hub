#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float canopy;
uniform float sunbeams;
uniform float leaves;
uniform float mist;
uniform float warmth;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 32.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }
// The same for whole numbers, safe where a device rounds the division.
float wrapCell(float x, float m) { return x - m * floor((x + 0.5) / m); }

// The whole cell a value belongs to.
ivec2 cellOf(vec2 p) { return ivec2(floor(p*vec2(71.0,83.0)+vec2(4.0,3.0))); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

float trail(float z) {
    float a = z*TAU/PERIOD_Z;
    return 1.66*sin(a-0.16)-0.691*cos(2.0*a+0.62)+0.236*cos(3.0*a+0.74);
}
// Roots creep across the lower rut before turning back under the duff.
float rootsAt(vec2 p) {
    float dz = wrapMod(p.y+4.0,8.0)-4.0;
    float phase = floor((p.y+4.0)/8.0);
    float id = wrapMod(phase,4.0);
    float x = (p.x-trail(p.y))*(1.0-2.0*wrapMod(id,2.0));
    float run = dz-0.317*x-0.109*sin(5.53*x+id)-0.051*sin(10.71*x+4.63*id);
    float tip = 1.0-smoothstep(0.14,0.56,x);
    float toe = smoothstep(-1.98,-1.01,x);
    float root = sat(1.0-sq(run/(0.041+0.024*tip)));
    float finger = sat(1.0-sq((run+0.27+0.37*x)/(0.032+0.016*toe)));
    float fork = finger*smoothstep(-0.81,-0.64,x)*(1.0-smoothstep(-0.56,-0.14,x));
    return max(root,0.73*fork)*toe*tip;
}
float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapCell(i.y,period);
    float y1 = wrapCell(i.y+1.0,period);
    return mix(mix(hash21(cellOf(vec2(i.x,y0))),hash21(cellOf(vec2(i.x+1.0,y0))),u.x),
               mix(hash21(cellOf(vec2(i.x,y1))),hash21(cellOf(vec2(i.x+1.0,y1))),u.x),u.y);
}

// Fold each rosette into radial sectors. The spines arch up from the
// litter and carry alternating pairs of tapered leaflets.
vec2 rosette(vec2 p) {
    vec2 t = p*vec2(0.865,0.84375);
    vec2 id = floor(t);
    id.y = wrapCell(id.y,27.0);
    float seed = hash21(cellOf(id+vec2(0.28)));
    vec2 u = fract(t)-vec2(0.5)+0.22*(vec2(seed,hash21(cellOf(id+vec2(4.78))))-vec2(0.5));
    float r = length(u);
    float angle = atan(u.y,u.x+0.000013)+11.4*seed;
    float n = 7.0+floor(seed*4.78);
    float sector = angle*n/TAU;
    float j = wrapMod(floor(sector+0.5),n);
    float side = (fract(sector+0.5)-0.5)*r*TAU/n;
    float curl = hash21(cellOf(id+vec2(3.71*j)));
    float s = r/(0.286+0.122*curl);
    float arc = max(0.0,3.54*s*(1.0-s));
    float f = abs(side)/(0.009+0.051*arc);
    float vane = 1.0-smoothstep(0.28,1.08,f);
    float rib = fract(11.0*s-abs(side)*17.0+0.12*sign(side));
    float teeth = max(1.0-smoothstep(0.21,0.52,abs(rib-0.5)),1.0-smoothstep(0.0,0.14,f));
    float life = smoothstep(0.32,0.64,seed)*smoothstep(0.0,0.21,1.0-s);
    return vec2(life*(0.042+0.29*arc)*(0.313+0.731*vane),life*vane*teeth);
}
// A pair of worn ruts winds through glacial till. The old moraine on
// the west side rises behind the first row of trunks.
vec4 draw(vec2 pixel) {
    vec2 q = (pixel-vec2(320.0,0.0))*vec2(0.046875,0.03125);
    float dx = q.x-trail(q.y);
    float a = q.y*TAU/PERIOD_Z;
    float driftwood = mappedNoise(q*vec2(0.431,0.25),8.0);
    float mound = mappedNoise(q*vec2(0.91,0.625),20.0);
    float hummock = mappedNoise(q*vec2(2.23,1.9375),62.0);
    float grass = mappedNoise(q*vec2(6.41,6.0),192.0);
    float leaf = hash21(cellOf(pixel));
    float gravel = hash21(cellOf(pixel+vec2(117.0)));
    float x = abs(dx+0.132*sin(a*5.0)+0.61*(mound-0.5)+0.122*(hummock-0.5));
    float verge = smoothstep(0.69,1.17,x+0.273*(grass-0.5)+0.14*(leaf-0.5));
    float bed = 0.092*sin(a*2.0)+0.117*sin(a-0.82);
    bed -= 0.061*exp(-sq((x-0.48)*5.0));
    bed += (gravel+grass*0.75-0.82)*0.023;
    float bank = max(0.36*smoothstep(0.68,6.86,dx),0.94*smoothstep(0.89,5.52,-dx));
    float mass = 0.93*driftwood+0.43*mound+0.221*hummock-0.71;
    bed += (bank+smoothstep(0.54,3.73,x)*mass)*(1.0+0.79*smoothstep(7.0,14.6,x));
    float tussock = smoothstep(0.36,0.76,0.47*mound+0.48*hummock+0.22*grass);
    float moss = 0.58*grass+0.42*leaf;
    bed += verge*(0.019+0.061*moss+tussock*(0.073*leaf+0.028*gravel));
    vec2 fern = rosette(q);
    vec2 grid = vec2(1.68*q.x,1.5*q.y);
    vec2 coarse = floor(grid);
    coarse.y = wrapCell(coarse.y,48.0);
    float seed = hash21(cellOf(coarse));
    vec2 rel = fract(grid)-vec2(0.5);
    float slab = max(0.0,1.0-dot(rel,rel)*9.3-abs(rel.x+rel.y)*1.58+0.391*(grass-0.5));
    float stone = smoothstep(0.77,0.91,seed)*sqrt(slab)*smoothstep(0.46,1.32,x);
    bed += max(0.163*stone,fern.x*verge);
    bed += 0.052*rootsAt(q);
    return vec4(bed,verge,tussock,moss-2.1*stone);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
