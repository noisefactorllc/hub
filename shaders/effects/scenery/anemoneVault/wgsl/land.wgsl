// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    curl: f32,
    pulse: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sq(a: f32) -> f32 { return a*a; }

fn bell(x: f32) -> f32 { return exp(-x*x); }

// Unroll a scalloped limestone gallery around its longitudinal axis.
// Store a radius, translucency, iron stain and cavity mask. Distance
// between stations increases toward the deep blue opening.
fn draw(pixel: vec2f) -> vec4f {
    var angle: f32 = (pixel.x-1.0)*0.0122718463-1.57079633;
    var z: f32 = sq((pixel.y-1.0)/166.0)-1.63;
    var n: vec2f = vec2f(cos(angle),sin(angle));
    var p: vec2f = vec2f(angle*4.31,z);
    var u: vec2f = p+0.623*vec2f(noise2(p*0.83),noise2(vec2f(7.3)+p*0.76));
    var fluted: f32 = fbm(u*vec2f(0.921,0.516));
    var pocket: f32 = noise2(u*vec2f(2.13,1.67)+vec2f(fluted*2.13));
    var crevasse: f32 = abs(noise2(p*vec2f(0.973,0.83)+vec2f(2.26*fluted))-0.483);
    var grit: f32 = noise2(p*11.71+vec2f(pocket*1.82));
    var throat: f32 = 0.5+0.5*cos(1.331*z+0.47*n.x+1.94*fluted);
    var ledge: f32 = bell((n.y+0.618+0.196*fluted)*6.1);
    var pore: f32 = smoothstep(0.607,0.837,pocket+0.131*grit);
    var vault: f32 = 3.782+1.13*throat+0.39*cos(3.0*angle+0.651*z);
    vault -= 1.07*ledge*(0.536+0.26*sin(z*1.43+2.61*n.x));
    vault += 1.128*(fluted-0.51)+0.326*pore+0.451*sqrt(crevasse)+0.061*grit;
    vault += 0.223*n.x*bell((z-3.32)*0.441);
    // The roof scallops in bays, with a raised lip at each wet joint.
    var lip: f32 = cos(1.056*z+0.691*n.x+0.553*n.y+0.791*fluted);
    var rim: f32 = smoothstep(0.553,0.97,lip)*smoothstep(3.1,11.3,z);
    vault -= (0.29+0.873*rim)*smoothstep(7.1,12.1,z);
    vault -= 0.371*rim*smoothstep(0.41,0.72,n.y);

    // A series of grottos hollowed from the outer radius. Arched lips
    // go almost to the water, interrupted by the side galleries.
    var reach: f32 = n.x*0.42+n.y*0.32;
    var k: f32 = z+reach+0.36*fluted+0.17*pocket;
    var cut: f32 = noise2(u*vec2f(1.94,0.61)+vec2f(0.27*grit,fluted));
    var plated: f32 = 0.5+0.5*cos(5.73*angle+0.78*z+1.32*fluted);
    var basin: f32 = sin(1.32*k+1.07*n.x);
    var breach: f32 = bell((k-6.02)*0.69)*bell((n.x+0.91)*2.71);
    var balcony: f32 = bell((k-9.83)*0.52)*bell((n.x-0.81)*2.47);
    var buttress: f32 = bell((k-7.45)*1.20)+bell((k-12.24)*1.14)+bell((k-16.74)*1.12);
    var pock: f32 = 0.23*fluted+0.51*pocket+0.26*cut;
    var pit: f32 = sqrt(max(0.0,pock-0.51))*smoothstep(0.49,0.59,pock);
    var seam: f32 = exp(-sq(14.5*(crevasse+0.044*cut-0.093)));
    var edge: f32 = 0.27*cut+0.18*fluted;
    var fillet: f32 = bell((n.y+0.59-edge)*8.6);
    var rib: f32 = bell((n.y+0.34-0.18*cut)*10.5);
    vault = mix(vault,4.21+0.33*basin,0.36);
    vault -= (0.51+0.74*plated)*buttress;
    vault += 0.73*pit-0.109*seam+0.46*fillet;
    vault += 1.11*breach+0.87*balcony;
    vault -= 0.69*bell((k-4.91)*0.88)*bell((n.y+0.38)*2.31);
    vault -= rib*(0.35+0.35*plated);
    vault += 0.251*plated+0.061*grit;
    var window: f32 = smoothstep(-0.2,0.5,n.x)*bell((k-7.19)*0.38);
    var bank: f32 = smoothstep(0.32,0.89,-n.x)*bell((z-4.8)*0.52);
    vault += 0.74*bank+0.43*window+0.36*sin(7.41*angle+1.76*z+0.91*fluted);
    vault -= 0.84*bell((k-5.76)*1.74)*bell((n.y+0.428)*5.56);
    // Channels cut by the pool meet receding limestone ribs.
    var ceiling: f32 = smoothstep(-0.68,0.23,n.y);
    var s: f32 = 0.91*n.x+0.413*sin(3.1*angle)+0.73*fluted+0.23*cut;
    var section: f32 = z+s;
    var archZ: f32 = abs(section-7.92);
    archZ = min(archZ,abs(section-13.88));
    archZ = min(archZ,abs(section-19.90));
    archZ = min(archZ,abs(section-25.33));
    var axis: f32 = 3.86+0.316*cos(2.74*angle+z*0.32)-0.62*smoothstep(6.0,19.41,z);
    var arch: f32 = axis+0.58*archZ*archZ+0.61*(cut-0.5)+0.319*(fluted-0.51);
    var reachZ: f32 = smoothstep(2.43,6.41,z);
    vault += 0.91*reachZ+0.31*ceiling;
    var join: f32 = max(0.0,0.736-abs(arch-vault));
    vault = min(vault,arch)-join*join/2.944;
    vault += 0.16*pit+0.062*grit-0.072*seam;
    vault += 0.47*smoothstep(15.3,25.42,z);
    vault -= 1.26*bell((z-4.2)*0.881)*bell((n.y+0.251)*5.64)*smoothstep(0.24,0.6,-n.x);
    vault += 0.53*bell((z-4.25)*0.572)*bell((n.x+0.88)*4.81);
    var foot: f32 = bell((z-4.18)*0.96)*smoothstep(0.34,0.63,-n.x);
    var waveCut: f32 = bell((n.y+0.38+0.12*cut)*5.1);
    var toeLip: f32 = bell((n.y+0.54+0.058*pocket)*9.81);
    vault -= foot*(0.37+1.26*waveCut+0.72*toeLip+0.19*grit);
    var otter: f32 = 0.71*bell((z-6.37)*0.53)*smoothstep(0.31,0.66,n.x);
    vault -= otter*(0.63+0.63*toeLip);
    var dist: f32 = vault-2.03;
    vault = 2.03+0.5*(dist+sqrt(dist*dist+0.282));
    return vec4f(vault,fluted,crevasse,max(pore,pit));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
