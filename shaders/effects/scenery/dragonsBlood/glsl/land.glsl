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
uniform float spread;
uniform float wind;
uniform float veil;
uniform float resin;
uniform float sunset;
uniform float focus;
uniform float motes;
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

float plateau(vec2 p) {
    float z = p.y;
    float edge = 4.06+0.69*sin(p.y*0.571)+0.91*sin(p.y*0.24+0.6);
    return 0.041-0.057*p.x+0.086*sin(p.x*0.76+z*0.81)+0.069*cos(z*0.49)-3.91*smoothstep(edge,edge+1.3,p.x);
}
float trailOff(vec2 p) {
    float s = p.y;
    return p.x-0.42-0.064*s-0.87*sin(0.73*s-1.5)-0.24*sin(1.28*s+0.67)+0.079*noise2(p*1.57);
}

float basin(vec2 p, float trail) {
    float nearBowl = length(vec2((trail-0.027)*2.91,(p.y-4.55)*1.61));
    float farBowl = length(vec2((trail+0.085)*2.4,(p.y-7.45)*1.47));
    return min(nearBowl,farBowl)+0.79*(noise2(p*5.6)-0.5)+0.441*(noise2(p*13.3)-0.5);
}

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float karst(vec2 p) {
    float track = trailOff(p);
    float bank = smoothstep(0.33,1.17,abs(track));
    float small = noise2(p*11.0);
    float crumble = noise2(p*4.64);
    vec2 uv = turn(p,0.38)*vec2(1.28,1.93);
    uv += vec2(0.15,0.087)*noise2(1.3*p)+vec2(0.043*small,0.083*crumble);
    if (rigChanged()) {
        // Vary the direction of exposed bedding on the distant slopes.
        float weight = smoothstep(6.0,16.0,length(p));
        float shift = length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
        weight *= smoothstep(0.2,6.0,shift);
        if (weight>0.0) {
            vec2 valley = turn(p,0.39);
            vec2 bend = vec2(noise2(valley*0.42),noise2(valley*0.61+vec2(3.0,12.0)));
            vec2 run = vec2(sin(0.75*valley.x+0.62*valley.y),cos(1.13*valley.x-0.44*valley.y));
            uv += weight*(1.84*(bend-vec2(0.5))+run*0.54);
        }
    }
    // Project intersecting sets of joints through the sloped bedding.
    vec2 cell = floor(uv);
    vec2 f = fract(uv);
    vec2 seam = min(f,vec2(1.0)-f);
    float fissure = min(seam.x,seam.y*0.82);
    float stratum = hashCell(ivec2(cell));
    float folded = noise2(vec2(p.x*1.13+p.y*0.39,2.35*p.y));
    float cap = 0.46*stratum+0.54*folded-0.55*f.x*0.26+0.18*f.y;
    float lip = smoothstep(0.008,0.103+0.081*small,fissure+0.039*(crumble-0.5));
    float slab = 0.061+0.167*cap+0.14*smoothstep(0.33,0.41,cap)+0.11*smoothstep(0.62,0.71,cap);
    float floorZ = plateau(p)-7.11*smoothstep(0.0,7.4,max(-p.x-16.3,p.y-26.3));
    float debris = 0.016*small+0.047*crumble+0.035*smoothstep(0.41,0.68,folded);
    float fracture = 0.036*small+0.061*crumble+0.27*slab+0.67*slab*lip;
    float level = p.y*0.73+0.37*p.x+0.22*folded+0.15*noise2(turn(p,0.84)*0.52)+0.076*crumble;
    float band = fract(level);
    float bed = smoothstep(0.016,0.079,band)*(1.0-smoothstep(0.66,0.993,band));
    float flint = smoothstep(0.03,0.17,seam.x+0.035*small);
    float ledge = 0.032+0.13*bed+0.154*bed*flint+0.062*stratum;
    float ridges = mix(fracture,ledge+0.196*fracture,1.0-smoothstep(3.1,11.8,p.y));
    float height = floorZ+debris+(0.72+0.15*smoothstep(3.0,9.0,p.y))*ridges*bank*smoothstep(0.46,1.95,distance(p,vec2(-2.86,7.53)));
    float shore = basin(p,track);
    float water = mix(-0.136,-0.036,step(6.0,p.y));
    float stones = smoothstep(0.57,0.83,0.58*small+0.42*crumble);
    return mix(water+0.059*stones,height,smoothstep(0.98,1.43,shore));
}

// A second shoulder rises from the cloud layer beyond the eastern
// drop. Where the plateau ends, the tilted beds sink into the fog.
float hinterland(vec2 p, float height) {
    float back = smoothstep(14.0,22.0,-p.y);
    float east = smoothstep(8.9,15.0,p.x);
    float shelf = height;
    if (east>0.0) {
        vec2 xy = p*vec2(0.54,0.21);
        float vein = fbm(xy);
        float ridge = 0.72*sin(0.42*p.x+0.17*p.y)+0.83*vein;
        float knot = smoothstep(0.28,1.17,ridge)*smoothstep(0.23,0.78,vein);
        shelf += east*(3.53*knot+0.31*noise2(p*0.86)-1.19);
    }
    float rim = max(back,smoothstep(23.0,32.0,p.x));
    return shelf-9.25*rim;
}

vec4 draw(vec2 px) {
    vec2 p = (px-vec2(699.0,444.0))*0.028;
    p.x += 1.37*min(p.x+10.01,0.0);
    p.y += 2.41*max(p.y-17.99,0.0);
    p.x += 2.41*max(p.x-8.806,0.0);
    p.y += 2.41*min(p.y+3.346,0.0);
    float h = karst(p);
    if (p.y< -14.0 || p.x>8.9) { h = hinterland(p,h); }
    if (rigChanged() && (p.x< -14.0 || p.y>22.9 || p.y< -12.4)) {
        // Let the far rim break up into rock fins rather than ending
        // the bedding on the rectangular boundary of its height field.
        float run = max(-p.x-16.3,p.y-26.3);
        float wash = 7.11*smoothstep(0.0,7.4,run);
        float bend = fbm(turn(p,0.38)*vec2(0.22,0.49));
        float block = noise2(turn(p,0.41)*vec2(0.71,0.93));
        float rock = noise2(p*2.31);
        vec3 edge = vec3(-p.x-15.11,p.y-24.61,-p.y-13.35);
        float mouth = max(max(edge.x,edge.y),edge.z);
        float gap = mouth+3.27*(bend-0.5)+1.36*(block-0.5)+0.58*(rock-0.5);
        gap += 0.91*sin(0.57*p.x+0.43*p.y)+0.47*cos(1.82*p.x-1.07*p.y);
        float cut = smoothstep(0.0,4.47,gap);
        cut *= smoothstep(-0.16,2.46,mouth);
        float offset = max(length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0)),length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0)));
        float coverage = smoothstep(0.0,1.55,offset);
        h = mix(h,h+wash-8.38*cut,coverage);
    }
    return vec4(h,0.0,0.0,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
