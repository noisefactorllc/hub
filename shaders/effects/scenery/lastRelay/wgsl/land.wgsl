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
    scan: f32,
    ion: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var atlasTex: texture_2d<f32>;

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

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn fieldAt(p: vec2f) -> vec4f {
    let q = abs(fract(p/9.0)*2.0-vec2f(1.0))*766.999;
    let i = vec2i(q);
    let f = fract(q);
    return mix(mix(textureLoad(atlasTex,i,0),textureLoad(atlasTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(atlasTex,i+vec2i(0,1),0),textureLoad(atlasTex,i+vec2i(1,1),0),f.x),f.y);
}
// Pack a warped heightfield so a fissure at the edge of the bog gets
// more samples than an entire boulder on the horizon.
fn draw(pixel: vec2f) -> vec4f {
    var uv: vec2f = pixel/vec2f(1024.0,704.0);
    var z: f32 = 4.0*(exp(2.917*uv.y)-1.0);
    var p: vec2f = vec2f((uv.x-0.5)*2.619*(z+4.0),z);
    var large: vec4f = fieldAt(p*0.071+vec2f(3.47,1.103));
    var meso: vec4f = fieldAt(p*0.273+vec2f(0.517,3.103)+large.xy*0.151);
    var tuft: vec4f = fieldAt(p*1.29+vec2f(0.417,1.47));
    var x: f32 = p.x;
    var slope: f32 = smoothstep(12.0,54.0,z)*(2.87+2.75*large.y);
    slope += smoothstep(4.0,32.0,abs(x))*(0.271+1.31*large.x);
    slope += smoothstep(9.0,42.0,z)*1.134*sin(x*0.24+0.611*large.z);
    var nearLeft: f32 = ridge(x+4.51,2.67)*ridge(z-4.81,3.21);
    var nearRight: f32 = ridge(x-5.61,2.91)*ridge(z-6.391,2.491);
    var mound: f32 = ridge(x+5.601,5.11)*ridge(z-12.81,4.751);
    var next: f32 = ridge(x-7.041,4.914)*ridge(z-23.63,5.314);
    var hill: f32 = 0.373*nearLeft+0.381*nearRight+0.277*mound+0.458*next;
    var center: f32 = 0.311+0.591*sin(z*0.473)+0.396*sin(0.975*z);
    var water: f32 = length(vec2f((x-center)*0.261,(z-6.13)*0.177));
    water += 0.73*(meso.x-0.51)+0.381*(meso.z-0.51)+0.13*(tuft.x-0.49);
    var basin: f32 = 1.0-smoothstep(0.371,1.241,water);
    var h: f32 = 0.131+slope+hill+(meso.y-0.54)*(0.34+0.081*min(9.0,0.36*z));
    h += (tuft.y-0.5)*0.144+0.033*tuft.w;
    h -= basin*0.391;
    // Jointed blocks with a planar weathered cap, fractured shoulders
    // and rounded intersections where the peat fills the gaps.
    var q: vec2f = turn(p,0.34)*vec2f(0.637,0.981);
    var u: vec2f = floor(q);
    var outcrop: f32 = 0.0;
    for (var j: i32 = -1; j<=1; j++) {
        for (var i: i32 = -1; i<=1; i++) {
            var c: vec2f = u+vec2f(f32(i),f32(j));
            var key: f32 = hashCell(vec2i(c));
            var r: f32 = hashCell(vec2i(c+vec2f(71.0,6.0)));
            var d: vec2f = q-c-vec2f(0.21+0.619*r,0.21+0.61*fract(43.146*key));
            if (dot(d,d)>0.95 || key<0.31) { continue; }
            var v: vec2f = turn(d,0.49*(r-0.413));
            var size: f32 = 0.157+0.43*sq(key);
            var sides: vec2f = abs(v)-vec2f(size,size*(0.61+0.373*r));
            var cut: f32 = max(max(sides.x,sides.y),max(abs(v.x+0.51*v.y)-1.111*size,abs(v.x-v.y*0.961)-size*1.273));
            var top: f32 = 0.841*size+v.x*(0.397*r-0.17)-0.161*v.y;
            var edge: f32 = -cut*(1.031+2.761*r);
            var face: f32 = min(top,edge)-0.049*ridge(top-edge,0.139);
            outcrop = max(outcrop,face);
        }
    }
    var broken: f32 = 1.0-smoothstep(0.021,0.11,abs(meso.y+0.273*tuft.x-0.617));
    var crag: f32 = outcrop*(0.581+0.853*meso.x)+0.061*(tuft.z-0.5)+0.047*(tuft.y-0.5);
    crag -= 0.035*broken+0.397*basin;
    var rock: f32 = smoothstep(0.064,0.176,crag);
    var turf: f32 = (0.021+0.112*smoothstep(0.28,0.81,tuft.x))*smoothstep(-0.07,0.051,h);
    h += max(crag,turf)*(1.0-0.81*smoothstep(10.0,28.0,z));
    h = mix(h,slope+hill+0.13+(meso.x-0.51)*0.391,smoothstep(13.0,29.0,z));
    var moss: f32 = sat(0.521*meso.z+0.741*tuft.x-0.41*rock+0.17*broken);
    h = mix(0.071,h,smoothstep(0.118,1.17,z));
    return vec4f(h,rock,moss,tuft.w);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
