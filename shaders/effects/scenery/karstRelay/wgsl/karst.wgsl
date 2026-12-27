// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sag: f32,
    sunrise: f32,
    overgrowth: f32,
    haze: f32,
    enamel: f32,
    swing: f32,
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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}
fn wrap(v: f32, per: f32) -> f32 { return per*fract(v/per+0.5)-0.5*per; }
fn bell(v: f32) -> f32 { return exp(-v*v); }
fn taper(y: f32) -> f32 { return 0.0171*(y+13.0); }
fn bedJoint(layer: f32) -> f32 {
    return max(0.0,0.107-0.671*abs(fract(layer)-0.5));
}
fn bedding(p: vec3f) -> f32 { return 0.431*p.y+0.079*p.x; }
// The summits, cliff gardens and way stations share these coordinates.
fn summit(k: i32) -> vec4f {
    if (k==0) { return vec4f(-11.113,10.671,4.017,-1.937); }
    if (k==1) { return vec4f(-11.31,18.79,2.317,-12.791); }
    if (k==2) { return vec4f(-14.63,26.5,2.17,-13.7); }
    if (k==3) { return vec4f(-17.8,39.2,3.35,-16.2); }
    if (k==4) { return vec4f(12.731,17.2,2.57,-16.8); }
    if (k==5) { return vec4f(10.91,39.97,3.171,-7.291); }
    if (k==6) { return vec4f(9.8,43.2,2.55,-11.4); }
    if (k==7) { return vec4f(3.41,6.8,1.93,-22.9); }
    if (k==8) { return vec4f(-3.8,28.8,1.85,-18.2); }
    return vec4f(0.0,34.0,3.85,-13.631);
}
// Lay out a repeating valley. Store the signed radius of each column,
// its crown height, and two scales of erosion at the same horizontal point.
fn crag(p: vec2f, axis: vec2f, w: f32, h: f32, prev: vec2f) -> vec2f {
    var v: vec2f = p-axis;
    v.y -= 48.0*floor(v.y/48.0+0.5);
    var local: vec2f = v/max(w,0.001);
    var d: f32 = length(v)-w;
    var flute: f32 = max(abs(local.x+0.161*local.y),abs(local.y-0.117*local.x))-0.91;
    d = mix(d,max(d,flute*w),0.431);
    if (d < prev.x) { return vec2f(d,h); }
    return prev;
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel - vec2f(512.0, 0.0)) * 0.09375;
    var s: vec2f = vec2f(71.0, -43.0);
    var side: f32 = mix(-1.0, 1.0, step(0.0, p.x));
    var row: f32 = floor(p.y / 12.0);
    var lane: f32 = max(0.0, floor((abs(p.x) - 13.5) / 9.5));
    for (var j: i32 = -1; j <= 1; j++) {
        for (var i: i32 = -1; i <= 1; i++) {
            var u: f32 = lane + f32(i);
            if (u < 0.0) { continue; }
            var v: f32 = row + f32(j);
            var id: f32 = 4.0 * fract(v * 0.25);
            var k: vec2f = vec2f((1.0 + u) * side, id);
            var x: f32 = 16.5 + 9.5 * u + 5.4 * hashCell(vec2i(k));
            var z: f32 = (0.20 + hashCell(vec2i(k + vec2f(5.0))) * 0.54 + v) * 12.0;
            var h: f32 = -27.5 + 24.5 * hashCell(vec2i(k + vec2f(13.0))) + u * 1.65;
            var w: f32 = 1.65 + 2.35 * hashCell(vec2i(k + vec2f(131.0)));
            s = crag(p, vec2f(x * side, z), w, h, s);
        }
    }
    for (var k: i32 = 0; k<10; k++) {
        var a: vec4f = summit(k);
        s = crag(p,a.xy,a.z,a.w,s);
    }
    // Slender satellite stacks break up the broad foot of each ridge.
    s = crag(p,vec2f(-6.71,38.71),1.31,-17.71,s);
    s = crag(p,vec2f(-9.371,35.11),1.771,-13.71,s);
    s = crag(p,vec2f(4.81,31.31),1.131,-14.831,s);
    s = crag(p,vec2f(5.917,33.37),1.417,-16.79,s);
    s = crag(p,vec2f(9.131,27.61),1.391,-12.71,s);
    s = crag(p,vec2f(-7.77,25.13),1.93,-16.27,s);
    s = crag(p,vec2f(-6.171,23.19),1.031,-17.63,s);
    s = crag(p,vec2f(7.41,13.11),1.471,-17.79,s);
    s = crag(p,vec2f(4.19,17.81),1.071,-18.97,s);
    var q: vec2f = p;
    q.y = abs(q.y - 24.0);
    q.x += 0.41 * q.y;
    var grit: f32 = fbm(q * 2.45);
    var lobe: f32 = fbm(q * 0.58 + vec2f(17.0));
    var channel: f32 = abs(fbm(q*vec2f(0.73,1.79))-0.49);
    var d: f32 = s.x+0.691*bell(channel*14.17) + (1.51 + 0.43 * uniforms.overgrowth) * (lobe - 0.51) + 0.85 * (grit - 0.511);
    var h: f32 = s.y + 3.531*(lobe-0.491)+1.361*(grit-0.517)-0.37*max(0.0,s.x+0.55);
    var rib: f32 = smoothstep(0.43,0.56,lobe+0.21*(grit-0.5));
    h += 0.931*(rib-0.53)-0.371*bell(channel*17.1);
    var shoulder: f32 = bell((s.x+0.27)*0.891);
    d += 0.231*shoulder*(grit-0.617);
    var pillar: f32 = length(vec2f(p.x-summit(0).x,wrap(p.y-summit(0).y,48.0)));
    h -= (1.0-smoothstep(4.7,6.73,pillar))*max(0.0,0.691*(abs(p.x-summit(0).x)-1.27)+0.71*(q.y-14.131));
    var flank: f32 = (1.0-smoothstep(3.79,5.91,pillar))*smoothstep(2.57,4.91,pillar);
    var incision: f32 = smoothstep(0.23,0.71,lobe+0.53*(grit-0.571));
    h -= flank*(0.47+1.13*incision);
    d += 0.177*flank-0.431*shoulder;
    var base: vec2f = p-summit(9).xy;
    var apron: f32 = 1.0 - smoothstep(1.71, 3.85, length(base));
    var pad: f32 = 1.0 - smoothstep(0.491, 1.871, length(p-summit(5).xy));
    h = mix(h, -13.141 + 0.11 * grit, apron);
    h = mix(h, summit(5).w+0.101 + 0.09 * grit, pad);
    return vec4f(d, h, grit, lobe);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
