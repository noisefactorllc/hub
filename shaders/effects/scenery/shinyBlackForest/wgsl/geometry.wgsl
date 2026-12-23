// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    bloom: f32,
    fracture: f32,
    fissure: f32,
    power: f32,
    current: f32,
    spores: f32,
    focus: f32,
    hue: f32,
    gloss: f32,
    halo: f32,
    trailIntensity: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn spin(p: vec2f, a: f32) -> vec2f {
    return vec2f(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

// Each row describes one crystal. Columns hold its bounding sphere and the
// inverse basis of its asymmetric octahedron, shared by all viewing rays.
fn packBlade(col: i32, center: vec3f, axis: vec3f, radius: f32, twist: f32, seed: f32) -> vec4f {
    var h: f32 = length(axis);
    var v: vec3f = axis/h;
    var side: vec3f = normalize(cross(v,vec3f(0.003,0.001,1.0)));
    var u: vec3f = side*cos(twist)+cross(v,side)*sin(twist);
    var w: vec3f = cross(u,v);
    var shear: f32 = 0.39*sin(13.0*seed);
    if (col == 0) { return vec4f(center,h*h+radius*radius); }
    if (col == 1) { return vec4f(u/radius+v*(shear/h),seed); }
    if (col == 2) { return vec4f(v/h,h); }
    return vec4f(w*(1.41/radius),radius);
}

fn draw(pixel: vec2f) -> vec4f {
    var col: i32 = i32(pixel.x);
    var rowId: i32 = i32(pixel.y);
    // The grove behind the rail grows from a second set of seeds.
    let rear = rowId >= 1486;
    if (rear) { rowId -= 1486; }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    if (rowId < 1200) {
        var i: i32 = rowId/240;
        var j: i32 = (rowId-i*240)/8;
        var part: i32 = rowId-i*240-j*8;
        var k: f32 = f32(i)-2.0;
        if (rear) { k += 5.0; }
        var hub: vec3f = vec3f(k*20.0,7.1+0.66*sin(phase+k),21.0+3.1*cos(k*4.1));
        if (rear) {
            hub = vec3f((k-5.35)*19.0,6.8+1.51*sin(phase+k),-19.0+5.2*cos(k*3.61));
            i = (i+2)%5;
        }

        var turn: f32 = phase+k*1.7;
        var tilt: f32 = 0.44*sin(phase+2.0*k);

        var f: f32 = f32(j);
        var seed: f32 = hashCell(vec2i(vec2f(f,k+17.0)));
        var a: f32 = f*2.399963+turn;
        var pulse: f32 = 0.5+0.5*sin(2.0*phase+f*0.39+k);
        var spread: f32 = uniforms.fracture*(0.55+0.45*pulse);
        var size: f32 = 1.0;
        var dir: vec3f = vec3f(cos(a),0.0,sin(a));
        var pos: vec3f = vec3f(0.0);
        if (i == 2) {
            // A pair of unfurling spiral arms.
            var arm: f32 = floor(f/15.0);
            var q: f32 = (f-arm*15.0)/14.0;
            a = 3.14159265*arm+turn+q*(3.9+1.2*uniforms.bloom);
            var r: f32 = 0.63+q*q*(4.3+1.6*spread);
            var xy: vec2f = spin(vec2f(r,0.0),a);
            var dv: vec2f = spin(vec2f(0.24+uniforms.bloom,1.0),a);
            pos = vec3f(xy,1.5*sin(2.0*a+phase)+seed*spread);
            dir = normalize(vec3f(dv,0.63*cos(2.0*a+phase)));
            size = 0.46+1.67*q;
        } else if (i == 1 || i == 4) {
            // A chalice of blades opens in successive whorls.
            var q: f32 = f/29.0;
            var opening: f32 = 0.16+q*(0.92+0.78*uniforms.bloom);
            dir = dir*sin(opening)+vec3f(0.0,cos(opening),0.0);
            pos = dir*(2.1+1.6*spread+seed)-vec3f(0.0,1.7,0.0);
            size = 1.35+0.74*seed;
        } else {
            // Dislocated vertebrae wind around a vertical spine.
            var q: f32 = f/29.0;
            a = f*0.51+turn*2.0;
            dir = normalize(vec3f(cos(a),0.43+0.78*sin(a+phase),sin(a)));
            size = 0.53+1.24*sin(3.14159265*q);
            pos = vec3f(cos(a),0.0,sin(a))*size*(0.86+spread)+vec3f(1.4*sin(q*5.0+phase),10.0*q-5.0,0.0);
        }
        var pp: vec2f = spin(pos.xy,tilt);
        var dd: vec2f = spin(dir.xy,tilt);
        var center: vec3f = hub+vec3f(pp,pos.z);
        var axis: vec3f = vec3f(dd,dir.z)*size*(0.88+0.44*seed);

        if (part == 0) { return packBlade(col,center,axis,size*(0.36+0.25*seed),a+phase,seed); }
        var lateral: vec3f = normalize(cross(dir,vec3f(0.12,1.0,0.31)));
        if (part >= 4) {
            // A second generation curls away from the long axis. As the
            // parent opens, the tips detach and rotate on their own axes.
            var t: f32 = f32(part-4)/3.0;
            var curl: f32 = a+phase+4.1*t;
            var tangent: vec3f = normalize(cross(normalize(axis),lateral)+vec3f(0.001));
            var radial: vec3f = cos(curl)*lateral+sin(curl)*tangent;
            var reach: f32 = 0.38+spread*0.89;
            var tip: vec3f = center+axis*(0.72+t*0.91)+size*reach*radial*(0.52+0.64*t);
            var scale: f32 = size*(0.31-0.18*t);
            return packBlade(col,tip,normalize(radial+0.68*dir)*scale,scale*0.33,curl,seed+t);
        }
        var g: f32 = f32(part-1);
        var side: f32 = cos(g*3.14159265);
        var drift: vec3f = lateral*side+vec3f(0.0,0.38*sin(a+g+phase),0.0);
        var bud: vec3f = center+axis*(0.43+0.32*g)+size*drift*(0.29+spread*(0.47+0.19*g));
        return packBlade(col,bud,(axis+size*drift*0.62)*(0.46-0.15*g),size*(0.135-0.045*g),turn+g,seed+g*0.13);
    }
    var i: i32 = (rowId-1200)/13;
    var j: i32 = rowId-1200-i*13;
    var k: f32 = f32(i);
    var row: f32 = floor(k/8.0);
    if (rear) { k += 24.0; }
    var seed: f32 = hashCell(vec2i(vec2f(k,11.0)));
    var h: f32 = (1.0+2.3*seed)*(1.0+row*0.72);
    var root: vec3f = vec3f((k-row*8.0-3.5)*11.0+4.1*row,0.0,10.0+15.0*row+5.2*sin(k*4.7));
    if (rear) {
        root = vec3f((k-24.0-row*8.0-3.25)*11.0-3.1*row,0.0,-10.0-15.0*row+3.4*sin(k*4.7));
    }
    var f: f32 = f32(j);
    var id: f32 = hashCell(vec2i(vec2f(k,f)));
    var a: f32 = f*2.4+0.34*sin(phase+k);
    var s: f32 = (0.24+0.81*id)*h;
    if (seed < 0.42) {
        // Fronds grow in opposing pairs up a flexing stem.
        var t: f32 = f/12.0;
        var bend: f32 = 0.38*sin(phase+k+2.3*t);
        var base: vec3f = root+h*vec3f(bend*t,1.75*t,0.13*sin(3.0*t+k));
        var axis: vec3f = h*(0.46-0.25*t)*vec3f(cos(f*3.14159265),0.72+0.32*sin(phase+f),0.36*sin(a));
        return packBlade(col,base+0.79*axis,axis,h*(0.085-0.054*t),a,id);
    }
    var bend: f32 = 0.18+0.84*f/13.0+0.17*sin(phase*2.0+f);
    var axis: vec3f = s*vec3f(bend*cos(a),1.0-0.46*bend,bend*sin(a));
    var center: vec3f = root+0.76*axis;

    return packBlade(col,center,axis,0.24*s,a+0.21*sin(phase),id);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
