// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    canopy: f32,
    sunbeams: f32,
    leaves: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 32.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

// The same for whole numbers, safe where a device rounds the division.
fn wrapCell(x: f32, m: f32) -> f32 { return x - m * floor((x + 0.5) / m); }

// The whole cell a value belongs to.
fn cellOf(p: vec2f) -> vec2i { return vec2i(floor(p*vec2f(71.0,83.0)+vec2f(4.0,3.0))); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

fn trail(z: f32) -> f32 {
    var a: f32 = z*TAU/PERIOD_Z;
    return 1.66*sin(a-0.16)-0.691*cos(2.0*a+0.62)+0.236*cos(3.0*a+0.74);
}
// Roots creep across the lower rut before turning back under the duff.
fn rootsAt(p: vec2f) -> f32 {
    var dz: f32 = wrapMod(p.y+4.0,8.0)-4.0;
    var phase: f32 = floor((p.y+4.0)/8.0);
    var id: f32 = wrapMod(phase,4.0);
    var x: f32 = (p.x-trail(p.y))*(1.0-2.0*wrapMod(id,2.0));
    var run: f32 = dz-0.317*x-0.109*sin(5.53*x+id)-0.051*sin(10.71*x+4.63*id);
    var tip: f32 = 1.0-smoothstep(0.14,0.56,x);
    var toe: f32 = smoothstep(-1.98,-1.01,x);
    var root: f32 = sat(1.0-sq(run/(0.041+0.024*tip)));
    var finger: f32 = sat(1.0-sq((run+0.27+0.37*x)/(0.032+0.016*toe)));
    var fork: f32 = finger*smoothstep(-0.81,-0.64,x)*(1.0-smoothstep(-0.56,-0.14,x));
    return max(root,0.73*fork)*toe*tip;
}
fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapCell(i.y,period);
    var y1: f32 = wrapCell(i.y+1.0,period);
    return mix(mix(hash21(cellOf(vec2f(i.x,y0))),hash21(cellOf(vec2f(i.x+1.0,y0))),u.x),
               mix(hash21(cellOf(vec2f(i.x,y1))),hash21(cellOf(vec2f(i.x+1.0,y1))),u.x),u.y);
}

// Fold each rosette into radial sectors. The spines arch up from the
// litter and carry alternating pairs of tapered leaflets.
fn rosette(p: vec2f) -> vec2f {
    var t: vec2f = p*vec2f(0.865,0.84375);
    var id: vec2f = floor(t);
    id.y = wrapCell(id.y,27.0);
    var seed: f32 = hash21(cellOf(id+vec2f(0.28)));
    var u: vec2f = fract(t)-vec2f(0.5)+0.22*(vec2f(seed,hash21(cellOf(id+vec2f(4.78))))-vec2f(0.5));
    var r: f32 = length(u);
    var angle: f32 = atan2(u.y,u.x+0.000013)+11.4*seed;
    var n: f32 = 7.0+floor(seed*4.78);
    var sector: f32 = angle*n/TAU;
    var j: f32 = wrapMod(floor(sector+0.5),n);
    var side: f32 = (fract(sector+0.5)-0.5)*r*TAU/n;
    var curl: f32 = hash21(cellOf(id+vec2f(3.71*j)));
    var s: f32 = r/(0.286+0.122*curl);
    var arc: f32 = max(0.0,3.54*s*(1.0-s));
    var f: f32 = abs(side)/(0.009+0.051*arc);
    var vane: f32 = 1.0-smoothstep(0.28,1.08,f);
    var rib: f32 = fract(11.0*s-abs(side)*17.0+0.12*sign(side));
    var teeth: f32 = max(1.0-smoothstep(0.21,0.52,abs(rib-0.5)),1.0-smoothstep(0.0,0.14,f));
    var life: f32 = smoothstep(0.32,0.64,seed)*smoothstep(0.0,0.21,1.0-s);
    return vec2f(life*(0.042+0.29*arc)*(0.313+0.731*vane),life*vane*teeth);
}
// A pair of worn ruts winds through glacial till. The old moraine on
// the west side rises behind the first row of trunks.
fn draw(pixel: vec2f) -> vec4f {
    var q: vec2f = (pixel-vec2f(320.0,0.0))*vec2f(0.046875,0.03125);
    var dx: f32 = q.x-trail(q.y);
    var a: f32 = q.y*TAU/PERIOD_Z;
    var driftwood: f32 = mappedNoise(q*vec2f(0.431,0.25),8.0);
    var mound: f32 = mappedNoise(q*vec2f(0.91,0.625),20.0);
    var hummock: f32 = mappedNoise(q*vec2f(2.23,1.9375),62.0);
    var grass: f32 = mappedNoise(q*vec2f(6.41,6.0),192.0);
    var leaf: f32 = hash21(cellOf(pixel));
    var gravel: f32 = hash21(cellOf(pixel+vec2f(117.0)));
    var x: f32 = abs(dx+0.132*sin(a*5.0)+0.61*(mound-0.5)+0.122*(hummock-0.5));
    var verge: f32 = smoothstep(0.69,1.17,x+0.273*(grass-0.5)+0.14*(leaf-0.5));
    var bed: f32 = 0.092*sin(a*2.0)+0.117*sin(a-0.82);
    bed -= 0.061*exp(-sq((x-0.48)*5.0));
    bed += (gravel+grass*0.75-0.82)*0.023;
    var bank: f32 = max(0.36*smoothstep(0.68,6.86,dx),0.94*smoothstep(0.89,5.52,-dx));
    var mass: f32 = 0.93*driftwood+0.43*mound+0.221*hummock-0.71;
    bed += (bank+smoothstep(0.54,3.73,x)*mass)*(1.0+0.79*smoothstep(7.0,14.6,x));
    var tussock: f32 = smoothstep(0.36,0.76,0.47*mound+0.48*hummock+0.22*grass);
    var moss: f32 = 0.58*grass+0.42*leaf;
    bed += verge*(0.019+0.061*moss+tussock*(0.073*leaf+0.028*gravel));
    var fern: vec2f = rosette(q);
    var grid: vec2f = vec2f(1.68*q.x,1.5*q.y);
    var coarse: vec2f = floor(grid);
    coarse.y = wrapCell(coarse.y,48.0);
    var seed: f32 = hash21(cellOf(coarse));
    var rel: vec2f = fract(grid)-vec2f(0.5);
    var slab: f32 = max(0.0,1.0-dot(rel,rel)*9.3-abs(rel.x+rel.y)*1.58+0.391*(grass-0.5));
    var stone: f32 = smoothstep(0.77,0.91,seed)*sqrt(slab)*smoothstep(0.46,1.32,x);
    bed += max(0.163*stone,fern.x*verge);
    bed += 0.052*rootsAt(q);
    return vec4f(bed,verge,tussock,moss-2.1*stone);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
