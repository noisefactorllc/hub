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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float curl;
uniform float pulse;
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

float sq(float a) { return a*a; }

float bell(float x) { return exp(-x*x); }

// Unroll a scalloped limestone gallery around its longitudinal axis.
// Store a radius, translucency, iron stain and cavity mask. Distance
// between stations increases toward the deep blue opening.
vec4 draw(vec2 pixel) {
    float angle = (pixel.x-1.0)*0.0122718463-1.57079633;
    float z = sq((pixel.y-1.0)/166.0)-1.63;
    vec2 n = vec2(cos(angle),sin(angle));
    vec2 p = vec2(angle*4.31,z);
    vec2 u = p+0.623*vec2(noise2(p*0.83),noise2(vec2(7.3)+p*0.76));
    float fluted = fbm(u*vec2(0.921,0.516));
    float pocket = noise2(u*vec2(2.13,1.67)+vec2(fluted*2.13));
    float crevasse = abs(noise2(p*vec2(0.973,0.83)+vec2(2.26*fluted))-0.483);
    float grit = noise2(p*11.71+vec2(pocket*1.82));
    float throat = 0.5+0.5*cos(1.331*z+0.47*n.x+1.94*fluted);
    float ledge = bell((n.y+0.618+0.196*fluted)*6.1);
    float pore = smoothstep(0.607,0.837,pocket+0.131*grit);
    float vault = 3.782+1.13*throat+0.39*cos(3.0*angle+0.651*z);
    vault -= 1.07*ledge*(0.536+0.26*sin(z*1.43+2.61*n.x));
    vault += 1.128*(fluted-0.51)+0.326*pore+0.451*sqrt(crevasse)+0.061*grit;
    vault += 0.223*n.x*bell((z-3.32)*0.441);
    // The roof scallops in bays, with a raised lip at each wet joint.
    float lip = cos(1.056*z+0.691*n.x+0.553*n.y+0.791*fluted);
    float rim = smoothstep(0.553,0.97,lip)*smoothstep(3.1,11.3,z);
    vault -= (0.29+0.873*rim)*smoothstep(7.1,12.1,z);
    vault -= 0.371*rim*smoothstep(0.41,0.72,n.y);

    // A series of grottos hollowed from the outer radius. Arched lips
    // go almost to the water, interrupted by the side galleries.
    float reach = n.x*0.42+n.y*0.32;
    float k = z+reach+0.36*fluted+0.17*pocket;
    float cut = noise2(u*vec2(1.94,0.61)+vec2(0.27*grit,fluted));
    float plated = 0.5+0.5*cos(5.73*angle+0.78*z+1.32*fluted);
    float basin = sin(1.32*k+1.07*n.x);
    float breach = bell((k-6.02)*0.69)*bell((n.x+0.91)*2.71);
    float balcony = bell((k-9.83)*0.52)*bell((n.x-0.81)*2.47);
    float buttress = bell((k-7.45)*1.20)+bell((k-12.24)*1.14)+bell((k-16.74)*1.12);
    float pock = 0.23*fluted+0.51*pocket+0.26*cut;
    float pit = sqrt(max(0.0,pock-0.51))*smoothstep(0.49,0.59,pock);
    float seam = exp(-sq(14.5*(crevasse+0.044*cut-0.093)));
    float edge = 0.27*cut+0.18*fluted;
    float fillet = bell((n.y+0.59-edge)*8.6);
    float rib = bell((n.y+0.34-0.18*cut)*10.5);
    vault = mix(vault,4.21+0.33*basin,0.36);
    vault -= (0.51+0.74*plated)*buttress;
    vault += 0.73*pit-0.109*seam+0.46*fillet;
    vault += 1.11*breach+0.87*balcony;
    vault -= 0.69*bell((k-4.91)*0.88)*bell((n.y+0.38)*2.31);
    vault -= rib*(0.35+0.35*plated);
    vault += 0.251*plated+0.061*grit;
    float window = smoothstep(-0.2,0.5,n.x)*bell((k-7.19)*0.38);
    float bank = smoothstep(0.32,0.89,-n.x)*bell((z-4.8)*0.52);
    vault += 0.74*bank+0.43*window+0.36*sin(7.41*angle+1.76*z+0.91*fluted);
    vault -= 0.84*bell((k-5.76)*1.74)*bell((n.y+0.428)*5.56);
    // Channels cut by the pool meet receding limestone ribs.
    float ceiling = smoothstep(-0.68,0.23,n.y);
    float s = 0.91*n.x+0.413*sin(3.1*angle)+0.73*fluted+0.23*cut;
    float section = z+s;
    float archZ = abs(section-7.92);
    archZ = min(archZ,abs(section-13.88));
    archZ = min(archZ,abs(section-19.90));
    archZ = min(archZ,abs(section-25.33));
    float axis = 3.86+0.316*cos(2.74*angle+z*0.32)-0.62*smoothstep(6.0,19.41,z);
    float arch = axis+0.58*archZ*archZ+0.61*(cut-0.5)+0.319*(fluted-0.51);
    float reachZ = smoothstep(2.43,6.41,z);
    vault += 0.91*reachZ+0.31*ceiling;
    float join = max(0.0,0.736-abs(arch-vault));
    vault = min(vault,arch)-join*join/2.944;
    vault += 0.16*pit+0.062*grit-0.072*seam;
    vault += 0.47*smoothstep(15.3,25.42,z);
    vault -= 1.26*bell((z-4.2)*0.881)*bell((n.y+0.251)*5.64)*smoothstep(0.24,0.6,-n.x);
    vault += 0.53*bell((z-4.25)*0.572)*bell((n.x+0.88)*4.81);
    float foot = bell((z-4.18)*0.96)*smoothstep(0.34,0.63,-n.x);
    float waveCut = bell((n.y+0.38+0.12*cut)*5.1);
    float toeLip = bell((n.y+0.54+0.058*pocket)*9.81);
    vault -= foot*(0.37+1.26*waveCut+0.72*toeLip+0.19*grit);
    float otter = 0.71*bell((z-6.37)*0.53)*smoothstep(0.31,0.66,n.x);
    vault -= otter*(0.63+0.63*toeLip);
    float dist = vault-2.03;
    vault = 2.03+0.5*(dist+sqrt(dist*dist+0.282));
    return vec4(vault,fluted,crevasse,max(pore,pit));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
