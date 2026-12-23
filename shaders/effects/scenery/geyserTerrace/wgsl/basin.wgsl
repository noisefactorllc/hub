// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    steam: f32,
    minerals: f32,
    turquoise: f32,
    sunlight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const TIER_SCALE: f32 = 3.08;
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hash21(vec2i(i)),hash21(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hash21(vec2i(i+vec2f(0.0,1.0))),hash21(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn sat(x: f32) -> f32 { return clamp(x,0.0,1.0); }
fn sq(x: f32) -> f32 { return x*x; }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(vec2i(vec2f(i.x, y0))), hash21(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hash21(vec2i(vec2f(i.x, y1))), hash21(vec2i(vec2f(i.x + 1.0, y1))), u.x),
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

fn fbm4(p: vec2f) -> f32 {
    var s: f32 = 0.0;
    var a: f32 = 0.5;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

fn rimstoneCellZ(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var d1: f32 = 4.0;
    var d2: f32 = 4.0;
    for (var dy: i32 = -1; dy <= 1; dy++) {
        for (var dx: i32 = -1; dx <= 1; dx++) {
            var g: vec2f = vec2f(f32(dx), f32(dy));
            var cy: f32 = wrapMod(i.y + g.y, repY);
            var id: vec2f = vec2f(i.x + g.x, cy);
            var o: vec2f = vec2f(hash21(vec2i(id + vec2f(13.0, 29.0))), hash21(vec2i(id + vec2f(57.0, 83.0))));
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
    return sqrt(d2) - sqrt(d1);
}

// Cascading left-to-right travertine hillside with broad scalloped shelves & dramatic left-bank stalactite cascades
fn macroSlope(xz: vec2f, zScroll: f32) -> f32 {
    var pzLin: f32 = xz.y + zScroll;
    var a: f32 = pzLin * (TAU / PERIOD_Z);
    // Overlapping spring heads lay down broad crescents. Distance to
    // the source wraps with the flight instead of resetting the shelf.
    var rough: f32 = fbm3Z(vec2f(xz.x*0.44,pzLin*0.375),9.0)-0.5;
    var w: f32 = xz.x+2.24*rough+0.54*cos(3.0*a+0.36*xz.x);
    var dz: f32 = wrapMod(pzLin-9.31+12.0,24.0)-12.0;
    var d: f32 = length(vec2f(w+6.58,dz*0.89+1.43*rough));
    var d2: f32 = length(vec2f(w+6.88,(wrapMod(pzLin-18.71+12.0,24.0)-12.0)*1.23));
    var d3: f32 = length(vec2f(w+6.83,(wrapMod(pzLin-1.17+12.0,24.0)-12.0)*1.41));
    var west: f32 = 1.18*(1.0-smoothstep(1.23,6.36,d));
    west = max(west,1.02*(1.0-smoothstep(0.62,6.01,d2)));
    west = max(west,1.41*(1.0-smoothstep(1.07,6.42,d3)));
    var channel: f32 = xz.x+0.79*cos(4.0*a-3.19)+0.67*sin(2.0*a)+3.69*rough;
    var grade: f32 = 0.294*smoothstep(1.91,6.11,channel);
    var bump: f32 = 0.171*sin(a+xz.x*0.46)+0.079*cos(2.0*a-xz.x*0.601);
    var seep: f32 = noise2Z(vec2f(1.31*w,pzLin*1.25),30.0)-0.5;
    var shield: f32 = max(west,0.56*(1.0-smoothstep(-8.1,-2.11,xz.x)));
    return 0.547+shield+grade+0.611*bump+rough*0.267+0.061*seep
        -0.049*bell(0.93*(xz.x-1.64))*bell(0.53*(wrapMod(pzLin+8.44,24.0)-12.0));
}

// Evaluate stepped travertine rimstone terraces: x = rockH, y = waterH, z = raised calcified ivory rim lip
fn evalTerrace(xz: vec2f, zScroll: f32) -> vec4f {
    var pzLin: f32 = xz.y + zScroll;
    var m: f32 = macroSlope(xz, zScroll);
    var tiers: f32 = m * TIER_SCALE;
    var tid: f32 = floor(tiers);
    var f: f32 = fract(tiers);

    // Steep sculpted vertical fluted stalactite face on each terrace riser + scalloped overhanging lip
    var stepRise: f32 = smoothstep(0.019,0.227,f);
    var rimLip: f32 = exp(-sq((f - 0.20) * 15.0)) * 0.044 + exp(-sq((f - 0.96) * 18.0)) * 0.032;
    var fineFlute: f32 = (noise2Z(xz*13.25,318.0)-0.37)*0.041*bell((f-0.13)*11.2);
    var basinMask: f32 = smoothstep(0.20, 0.33, f) * (1.0 - smoothstep(0.87, 0.96, f));
    var microCrust: f32 = (noise2Z(vec2f(xz.x * 5.6, pzLin * 5.0), 120.0) - 0.5) * 0.020;

    // Intricate miniature cellular rimstone micro-dams across the shallow ochre/turquoise shelves
    var fault: vec2f = vec2f(noise2Z(xz*1.75,42.0),noise2Z(xz*1.25,30.0))-vec2f(0.5);
    var cells: vec2f = vec2f(xz.x*1.16+0.49*sin(4.8*m),pzLin*1.5+0.71*m);
    cells += 0.43*fault+vec2f(0.14*sin(6.11*xz.x+0.84*noise2Z(xz*6.0,144.0)),0.21*cos(xz.x*4.17));
    var cellEdge: f32 = rimstoneCellZ(cells,36.0);
    var fine: f32 = noise2Z(vec2f(xz.x*14.0,pzLin*14.0),336.0);
    var basin: f32 = noise2Z(vec2f(xz.x*0.28+0.17*m,pzLin*(7.0/PERIOD_Z)),7.0);
    var seep: f32 = fbm3Z(vec2f(xz.x*1.48+0.31*basin,pzLin*1.75),42.0);
    var edge: f32 = abs(f-0.56);
    var microDam: f32 = (1.0-smoothstep(0.009,0.073,cellEdge+0.046*(fine-0.47)))*(1.0-smoothstep(0.23,0.38,edge));
    var y: f32 = TAU*pzLin/PERIOD_Z;
    var ridge: f32 = 0.51*cos(y-0.92)+0.33*cos(3.0*y-2.7)+0.16*cos(5.0*y+1.1);
    var runoff: f32 = smoothstep(0.21,0.82,0.42*basin+0.17*seep+0.47*ridge+0.041*xz.x);
    var apron: f32 = smoothstep(0.369,0.69,0.46*basin+0.29*seep+0.16*runoff+0.018*xz.x);
    apron = mix(apron,0.97,smoothstep(0.28,0.69,ridge+0.117*seep)*smoothstep(-5.0,-1.6,xz.x));
    var crust: f32 = mix(0.179,0.96,apron);
    var fill: f32 = 0.037+0.453*sq(1.0-apron);
    var stepZ: f32 = 0.83*sin(4.0*y+0.26)+0.66*sin(2.0*y+0.73)+0.314*seep;
    var crescent: f32 = xz.x-2.11-0.891*cos(3.0*y)-0.67*sq(stepZ)-0.71*fault.x-0.73*(basin-0.51);
    var lobe: f32 = bell((crescent+0.54*(seep-0.5))*5.21)*smoothstep(0.28,0.72,basin+0.38*seep-0.18*stepZ);
    var rockH: f32 = (tid+stepRise)/TIER_SCALE+rimLip+fineFlute+microDam*crust*0.027;
    rockH += microCrust+0.023*(fine-0.52)+0.043*(seep-0.53)*apron;
    rockH -= fill*basinMask;
    var cap: f32 = (tid+0.862)/TIER_SCALE+0.148*lobe+0.057*(seep-0.52)+0.021*(fine-0.51);
    rockH = mix(rockH,max(rockH,cap),smoothstep(0.033,0.519,lobe)*basinMask);
    var waterH: f32 = (tid+0.964)/TIER_SCALE-0.017*apron;
    var mouth: f32 = smoothstep(0.155,0.24,f)*(1.0-smoothstep(0.91,0.986,f));
    var pool: f32 = smoothstep(-10.0,-6.1,xz.x)*(1.0-smoothstep(6.41,12.51,xz.x));
    var t: f32 = TAU*fract(uniforms.time);
    var waves: f32 = 0.0037*sin(6.13*xz.x+66.0*(TAU/PERIOD_Z)*pzLin-2.0*t);
    waves += 0.0022*sin(11.17*xz.x-99.0*(TAU/PERIOD_Z)*pzLin+3.0*t);
    var liquid: f32 = mix(rockH-0.135,waterH+waves,mouth*pool);
    return vec4f(rockH,liquid,sat(17.0*rimLip+0.37*microDam*crust+0.68*lobe),apron);
}

fn draw(px: vec2f) -> vec4f {
    var q: vec2f = (px-vec2f(480.5,0.5))*(24.0/1024.0);
    // Keep the full grid pitch in the foreground. Both changes of
    // pitch fall on block boundaries, so a cell stays bilinear.
    var shoulder: f32 = min(q.x+5.625,0.0)+max(q.x-5.625,0.0);
    var farBank: f32 = min(q.x+7.3125,0.0)+max(q.x-7.3125,0.0);
    q.x += shoulder+9.0*farBank;
    return evalTerrace(q,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
