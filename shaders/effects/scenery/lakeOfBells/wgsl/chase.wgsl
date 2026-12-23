// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    dawn: f32,
    patina: f32,
    mist: f32,
    rings: f32,
    ripples: f32,
    petals: f32,
    motes: f32,
    focus: f32,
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
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

// One quadrant of the mould. Leave a sample on either side of its
// periodic seam so bilinear taps never borrow an unrelated texel.
fn tendril(p: vec2f, phase: f32, size: f32) -> f32 {
    var r: f32 = length(p)/size;
    var a: f32 = atan2(p.y,p.x);
    var u: f32 = fract(1.29*r+a*0.159154943+phase);
    var coil: f32 = ridge(u-0.5,0.129)+0.52*ridge(u-0.23,0.083);
    return (coil+ridge(r,0.129))*(1.0-smoothstep(0.84,1.08,r));
}

fn draw(pixel: vec2f) -> vec4f {
    var a: f32 = (pixel.x-1.0)/3072.0;
    var y: f32 = (pixel.y-0.5)/480.0;
    var h: f32 = 0.0;
    var chisel: f32 = 0.0;
    var bead: f32 = 0.0;
    if (y<0.484) {
        var x: f32 = 2.0*abs(fract(a*20.0+0.487)-0.5);
        var s: f32 = sat((y-0.086)/0.351);
        var w: f32 = 0.919+0.131*sin(4.71*s)-0.163*sq(s)-0.611*pow(s,4.3);
        var d: f32 = w-x;
        var rim: f32 = ridge(d,0.032)+0.421*ridge(d-0.087,0.029);
        var midrib: f32 = ridge(x,0.024)*smoothstep(0.14,0.81,s);
        var line: f32 = ridge(sin(10.91*x+2.1*s+1.77*x*s),0.177);
        var cup: f32 = sqrt(sat(d))*(1.0+0.089*cos(10.491*x+0.79*s));
        var second: f32 = 1.0-x;
        var lip: f32 = second+0.57*abs(s-0.772)-0.22;
        var small: f32 = ridge(lip,0.037)+0.47*ridge(lip+0.12,0.029);
        var root: f32 = smoothstep(0.0,0.067,s)*(1.0-smoothstep(0.931,1.0,s));
        h = 0.026*cup+0.0033*midrib+0.00132*line*smoothstep(0.0,0.1,d);
        chisel = root*(0.86*rim+0.37*line*sat(d)+0.27*midrib+0.69*small*sat(-d*3.1));
        h = root*h+0.007*chisel+0.007*ridge(y-0.097,0.0038);
        h += 0.005*ridge(y-0.436,0.0047);
        bead = root*ridge(d+0.079,0.089);
    }
    if ((y>0.461 && y<0.657) || (y>1.017 && y<1.193)) {
        var u: vec2f = vec2f(fract(a*16.0)-0.5,(y-0.561)*3.29);
        if (y>1.0) { u = vec2f(fract(a*20.0)-0.5,(y-1.106)*4.9); }
        var z: f32 = abs(u.y);
        var x: f32 = abs(u.x);
        var r: f32 = length(u);
        var angle: f32 = atan2(u.y,u.x);
        var petalsRay: f32 = cos(8.0*angle+1.71*r);
        var flower: f32 = r-0.152-0.047*petalsRay;
        var fold: f32 = ridge(flower,0.021)+0.62*ridge(flower+0.047,0.019);
        var center: f32 = ridge(r-0.051,0.011)+0.961*ridge(r,0.031);
        var veins: f32 = 0.41*ridge(sin(4.0*angle+0.86*r),0.174)*smoothstep(0.042,0.089,r);
        var rosace: f32 = fold+center+veins*(1.0-smoothstep(0.061,0.164,r));
        var hook: vec2f = vec2f(x-0.349,z-0.111);
        var coils: f32 = tendril(hook,0.18,0.121);
        var opposite: vec2f = vec2f(x-0.219,0.176-z);
        coils += 0.67*tendril(opposite,0.09,0.074);
        var arc: f32 = ridge(z-0.079-0.076*cos(x*21.0+0.69),0.015)*smoothstep(0.209,0.26,x);
        var line: f32 = ridge(0.273-z,0.017)+0.39*ridge(0.235-z,0.009);
        chisel += 0.96*rosace+0.746*coils+0.64*arc+line;
        h += 0.0069*chisel+0.005*smoothstep(0.0,0.117,-flower);
        bead = ridge(z-0.251,0.127);
        if (y>1.0) { h *= 0.61; chisel *= 0.79; }
    }
    if (y>1.17) {
        var flutes: f32 = cos(150.79645*a+28.0*y);
        h += 0.005*ridge(y-1.201,0.008)+0.008*ridge(y-1.264,0.009);
        h += (0.003+0.003*flutes)*smoothstep(1.292,1.314,y);
    }
    return vec4f(h,chisel,bead,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
