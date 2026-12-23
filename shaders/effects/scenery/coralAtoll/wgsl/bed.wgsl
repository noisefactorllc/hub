// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }

fn bend(z: f32) -> f32 {
    var p: f32 = z*0.3490658504;
    return 0.303*sin(p)+0.188*cos(2.0*p+1.34)+0.043*sin(5.0*p);
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    var q: vec2f = p;
    var r: f32 = repY;
    for (var i: i32 = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2f(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

// The highest of the overlapping outcrops defines the bed, including each
// clast's crown. The shell seed and relative rise control albedo and pores.
fn outcrop(p: vec2f, count: f32) -> vec3f {
    var u: vec2f = p*(count/18.0);
    var h: f32 = 0.0;
    var tone: f32 = 0.0;
    var crown: f32 = 0.0;
    for (var i: i32 = 0; i<9; i++) {
        var g: vec2f = floor(u)+vec2f(f32(i%3),f32(i/3))-vec2f(1.0);
        var st: vec2f = vec2f(g.x,wrapMod(g.y,count));
        var a: f32 = hashCell(vec2i(st+vec2f(7.0)));
        var v: vec2f = u-g-vec2f(hashCell(vec2i(st+vec2f(12.0))),hashCell(vec2i(st+vec2f(43.0))));
        v = turn(v,6.28*a);
        v.y *= 0.71+0.7*hashCell(vec2i(st+vec2f(109.0)));
        var r: f32 = 0.227+0.417*hashCell(vec2i(st));
        var cap: f32 = sqrt(max(0.0,r*r-dot(v,v)));
        var high: f32 = (cap-0.125*r)*(0.58+0.62*a);
        if (high>h) {
            h = high;
            tone = a;
            crown = cap/r;
        }
    }
    return vec3f(h*18.0/count,tone,crown);
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = vec2f(pixel.x-288.0,pixel.y-1.0)/60.0;
    var x: f32 = abs(p.x-bend(p.y));
    var grains: f32 = noise2Z(p*29.0,522.0);
    var f: f32 = fbm3Z(p*(16.0/18.0),16.0);
    var surf: f32 = 0.011*sin(p.x*17.0+2.443461*p.y+f*6.2)+0.004*grains;
    var edge: f32 = x+1.11*(f-0.49);
    var ledge: f32 = smoothstep(0.91,3.21,edge);
    var b: vec3f = outcrop(p,29.0);
    var c: vec3f = outcrop(p,83.0);
    var d: vec3f = outcrop(p,107.0);
    var mixin: f32 = smoothstep(0.61,1.44,edge+0.31*(b.y-0.5));
    var reef: f32 = 1.611*ledge+(0.09+0.46*ledge)*(fbm3Z(p*2.0,36.0)-0.44);
    var g: f32 = b.x*(0.67+0.66*mixin)+c.x*0.97+d.x*0.93;
    var shell: f32 = (g-0.026+0.046*(grains-0.37))*mixin+max(0.0,c.x-0.032)*0.51+0.59*max(0.0,d.x-0.046);
    // Small corallites thicken the shallow flanks. Corrugated folds
    // emerge only at the crowns of larger boulder corals.
    var tissue: f32 = smoothstep(0.21,0.81,b.y+0.48*c.y-0.13)*smoothstep(0.07,0.62,b.z)*mixin;
    var flute: f32 = sq(cos(fbm3Z(p*7.0,126.0)*14.0+p.x*17.0));
    var relief: f32 = (0.019+0.043*flute+0.101*b.z)*tissue;
    return vec4f(reef+surf*(1.0-ledge)+shell+relief, max(mixin,0.43*smoothstep(0.052,0.11,c.x)), tissue, mix(mix(c.z,b.z,0.41),flute,tissue));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
