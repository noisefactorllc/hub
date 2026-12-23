// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    subsurface: f32,
    glaze: f32,
    spindrift: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn turn(p: vec2f, a: f32) -> vec2f { return p * cos(a) + vec2f(-p.y, p.x) * sin(a); }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    var a: f32 = hashCell(vec2i(i));
    var b: f32 = hashCell(vec2i(i + vec2f(1.0, 0.0)));
    var c: f32 = hashCell(vec2i(i + vec2f(0.0, 1.0)));
    var d: f32 = hashCell(vec2i(i + vec2f(1.0, 1.0)));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), f.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), f.x),
        f.y
    );
}

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.50;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2f(1.62 * p.x - 1.22 * p.y, 1.22 * p.x + 1.62 * p.y) + vec2f(7.13, 4.29);
        a *= 0.50;
    }
    return v;
}

// Periodic Voronoi conchoidal meltwater scallop field: x = cup depth, y = sharp cusp ridge distance
fn scallopCellZ(p: vec2f, repY: f32) -> vec2f {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var d1: f32 = 4.0;
    var d2: f32 = 4.0;
    for (var dy: i32 = -1; dy <= 1; dy++) {
        for (var dx: i32 = -1; dx <= 1; dx++) {
            var g: vec2f = vec2f(f32(dx), f32(dy));
            var cy: f32 = wrapMod(i.y + g.y, repY);
            var id: vec2f = vec2f(i.x + g.x, cy);
            var o: vec2f = vec2f(hashCell(vec2i(id)), hashCell(vec2i(id + vec2f(17.0, 41.0))));
            var r: vec2f = g + vec2f(0.16) + 0.68 * o - f;
            var d: f32 = dot(r, r);
            if (d < d1) {
                d2 = d1;
                d1 = d;
            } else {
                d2 = min(d2, d);
            }
        }
    }
    return vec2f(sqrt(d1), sqrt(d2) - sqrt(d1));
}

fn caveCenterX(pz: f32) -> f32 {
    var a: f32 = pz * (TAU / PERIOD_Z);
    return 1.19*sin(2.0*a-0.73)+0.671*cos(a+0.13)-2.91*exp(5.4*(cos(a-3.36)-1.0))+0.81*exp(9.4*(cos(a-4.61)-1.0));
}
fn bell(x: f32) -> f32 { return exp(-x*x); }
// Coordinates across each wall run through the stratigraphy. Warping
// the layers before the melt cells keeps facets on the eroded surface.
fn wall(y: f32, z: f32, side: f32, arch: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    var swell: f32 = noise2Z(vec2f(y*0.94+7.33*side,z*0.25),6.0);
    var fault: f32 = noise2Z(vec2f(0.217*y-0.96*side,z*0.75+0.063*y),18.0);
    var slice: f32 = z-0.231*y+0.312*side*swell+0.17*sin(1.42*y+a);
    var u: f32 = y+0.79*(fault-0.5)+0.25*(swell-0.5)+0.43*cos(2.0*a-1.31*side+y*0.79)+0.36*sin(a+0.43*y);
    var driftRock: f32 = noise2Z(vec2f(u*0.68+4.81*side,slice*0.625),15.0);
    var b: f32 = noise2Z(vec2f(1.45*u+3.17*side,slice*0.75+0.29*u),18.0);
    var fold: f32 = u+0.37*driftRock+0.131*b;
    var sc: vec2f = scallopCellZ(vec2f(fold*1.05+side*4.17+0.43*b,slice*1.625+0.23*u+0.48*driftRock),39.0);
    var scoop: f32 = (0.221*sq(sc.x)-0.052);
    var keel: f32 = abs(sin(2.616*fold+a*2.0+0.57*side))*0.073;
    var rib: f32 = 0.004*abs(sin(17.4*fold+a*3.0+2.81*b));
    var iceRun: f32 = 0.084*sin(12.41*u+3.0*a);
    var rumple: f32 = 0.017*noise2Z(vec2f(13.0*u+side+iceRun,z*6.25),150.0);
    var shear: f32 = 0.093*sin(1.71*y+1.14*swell)+0.331*b;
    var flutes: f32 = noise2Z(vec2f(0.455*y+side*14.0,slice*1.25+shear),30.0);
    var shatter: f32 = 0.249*sqrt(sq(2.0*flutes-1.0)+0.09)+0.071*swell*bell(3.62*sc.y);
    var ledges: f32 = smoothstep(0.32,0.59,flutes)*(0.41+0.59*swell);
    var ice: f32 = scoop+keel+rib+0.79*(driftRock-0.53)+0.24*(b-0.47)+rumple;
    ice += (0.43+0.57*smoothstep(0.46,1.69,y))*(0.74*shatter-0.17+0.41*ledges);
    var neck: f32 = smoothstep(0.83,3.16,y)*(1.0-smoothstep(3.07,5.78,y));
    var inlet: f32 = (1.0-smoothstep(0.0,1.91,y))*cos(a*3.0-1.21*side);
    var width: f32 = 3.14-0.34*arch+0.314*sin(a*2.0+side)+0.21*inlet;
    width -= (0.497-0.39*arch)*neck;
    width -= 0.208*bell((y-0.029)*3.51)*(0.66+0.69*b);
    width -= 0.35*side*sin(a*2.0+0.63*y-0.6);
    var room: f32 = mix(1.891,0.791,smoothstep(1.21,2.34,y));
    var cavity: f32 = width-ice-0.47*(fault-0.5)+0.369*bell((y-0.72)*0.99);
    return side*(0.5*(room+cavity)+0.5*sqrt(sq(room-cavity)+0.035));
}

// Pack wall positions in yz, vault soffit and snow cap in xz.
// The bore turns between vaults and cuts across the next sunlit rib.
fn draw(px: vec2f) -> vec4f {
    var z: f32 = (px.y-0.5)*(24.0/768.0);
    var a: f32 = z*(TAU/PERIOD_Z);
    var y: f32 = (px.x-0.5)*(8.0/384.0);
    var x: f32 = (px.x-192.5)*(16.0/384.0);
    var dz: f32 = wrapMod(z-7.72+6.0,12.0)-6.0;
    var tight: f32 = 1.0-smoothstep(0.46,3.39,abs(dz));
    var mid: f32 = caveCenterX(z)+0.22*sin(2.0*a+y*1.02)*smoothstep(0.61,2.91,y);
    var left: f32 = mid+wall(y,z,-1.0,tight);
    var right: f32 = mid+wall(y,z,1.0,tight);
    var lx: f32 = x-caveCenterX(z);
    var fine: f32 = noise2Z(vec2f(x*7.15,z*6.25),150.0);
    var ridge: f32 = noise2Z(vec2f(x*1.31,z*0.875),21.0)+0.13*fine;
    var axis: f32 = lx+0.106*sin(3.0*a+0.79*lx);
    var chord: f32 = 1.0-sq(axis/2.52);
    var arc: f32 = 1.68*sqrt(0.5*(chord+sqrt(chord*chord+0.018)));
    var side: f32 = abs(dz+0.16*sin(2.24*x+a)+0.35*(ridge-0.53));
    var width: f32 = 1.03+0.17*abs(lx)+0.28*cos(a);
    var h: f32 = 0.61+0.05*sin(a*3.0)+arc+0.29*(ridge-0.51)+0.064*sin(3.9*lx-a);
    var throat: f32 = h+1.85*max(0.0,side-width);
    var crest: f32 = 3.31+0.18*lx+0.117*sin(a+3.62*x)+0.57*(ridge-0.49);
    crest += 1.946*smoothstep(1.04,5.21,abs(dz))+0.312*abs(lx);
    return vec4f(left,right,throat,min(7.4,crest));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
