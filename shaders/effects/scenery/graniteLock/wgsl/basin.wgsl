// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fill: f32,
    pressure: f32,
    lamps: f32,
    weather: f32,
    focus: f32,
    motes: f32,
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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn tide() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn level() -> f32 { return -0.291+0.761*uniforms.fill+0.037*sin(2.0*tide()); }

// Each lintel has its own lip. The lowest outlets feed the wave
// surface and the ballistic particles with the same launch conditions.
fn spill(k: i32, tier: i32) -> vec4f {
    var wing: f32 = 1.0;
    if (k%2==0) { wing = -1.0; }
    var along: f32 = 0.834-0.097*wing+0.057*f32(tier);
    if (k>=2) { along = 2.42+0.118*wing; }
    if (k>=4) { along = 1.418+0.137*wing; }
    if (k>=6) { along = 2.891+0.051*wing; }
    var lip: f32 = 0.703-0.134*f32(tier);
    var angle: f32 = 0.213+0.011*uniforms.pressure+0.0017*sin(2.0*tide());
    var y: f32 = 1.645+1.311*f32(tier);
    var x: f32 = 1.041+wing*(0.009+0.021*uniforms.pressure+cos(angle)*along-sin(angle)*lip);
    var z: f32 = 11.97-sin(angle)*along-cos(angle)*lip;
    var v: f32 = 0.094+uniforms.pressure*(0.097+0.063*sin(17.91*f32(k)));
    if (tier==0) { v = 0.428+uniforms.pressure*(0.514+0.257*sin(17.91*f32(k))); }
    if (k==8) { x = 1.041; z = 11.281; y = 2.471; }
    return vec4f(x,y,z,v);
}
fn outlet(k: i32) -> vec4f { return spill(k,0); }

// Outside the lock, carry the wind waves on a gentler downstream current.
fn openCanal(p: vec2f, t: f32) -> vec4f {
    var drift: vec2f = vec2f(sin(t),cos(t));
    var curl: f32 = noise2(1.631*p+drift*0.633);
    var swell: f32 = 0.018*sin(3.66*p.y+3.0*t+0.83*sin(1.93*p.x));
    swell += 0.009*sin(8.37*p.y-3.21*p.x+7.0*t+curl*2.61);
    swell += 0.006*sin(5.87*p.y+6.23*p.x+4.0*t+0.53*drift.x);
    swell += 0.019*(curl-0.5);
    return vec4f(level()+swell,0.036+0.092*curl,0.0,curl);
}

// The same ballistic outlets launch the falls, the impact ripples and
// the spray. Wind waves cross a faster current carried down the lock.
fn draw(pixel: vec2f) -> vec4f {
    // Keep the chamber on its original lattice. Lengthen the outer cells
    // in stages aligned with the crest blocks.
    var row: f32 = floor(pixel.y)-512.0;
    row += min(row+64.0,0.0)+max(row-576.0,0.0);
    row += min(row+256.0,0.0)+max(row-768.0,0.0);
    var p: vec2f = (vec2f(floor(pixel.x),row)-vec2f(196.0,18.0))*0.025;
    var t: f32 = tide();
    var quiet: f32 = smoothstep(0.0,64.0,max(-row,row-511.0));
    if (quiet >= 1.0) { return openCanal(p,t); }
    var ripples: f32 = 0.0;
    var surf: f32 = 0.0;
    var spume: f32 = 0.0;
    for (var j: i32 = 0; j < 9; j++) {
        var src: vec4f = outlet(j);
        var fall: f32 = sqrt(max(0.0,(src.y-level())/4.905));
        var delta: vec2f = p-vec2f(src.x,src.z-src.w*fall);
        var r2: f32 = dot(delta,delta);
        if (r2 > 11.0) { continue; }
        var a: f32 = sqrt(r2);
        var wave: f32 = sin(18.7*a-8.0*t+0.41*f32(j));
        ripples += wave*exp(-1.21*r2)*(1.0-0.41*exp(-15.0*r2));
        var band: f32 = exp(-1.871*r2);
        surf += band*(0.985+0.17*wave);
        spume += exp(-6.83*r2);
    }
    var skew: f32 = 0.361*sin(p.y*1.22+0.466*sin(t))+0.128*sin(3.11*p.y+3.0*t);
    var crossFlow: f32 = p.x-1.806-skew+0.164*(p.y-6.18);
    var rapid: f32 = bell(crossFlow*0.942)+0.42*bell((crossFlow+1.38)*1.79);
    var flow: f32 = sat(rapid+0.67*surf);
    var surge: f32 = t*5.0+7.92*p.y+skew+0.681*cos(5.91*p.x+3.0*t);
    var drift: vec2f = vec2f(sin(t),cos(t));
    var q: vec2f = p+0.137*vec2f(sin((surge-5.0*t)*0.631+3.0*t),cos(surge));
    // Two staggered drifts carry individual crests downstream without
    // reversing the current or snapping when a parcel is recycled.
    var u: f32 = fract(fract(uniforms.time)*2.0);
    var v: f32 = fract(u+0.5);
    var axis: vec2f = vec2f(-0.201,1.43);
    var h0: f32 = noise2((q+axis*u)*3.37);
    var h1: f32 = noise2((q+axis*v)*3.37);
    var churn: f32 = mix(h1,h0,0.5-0.5*cos(u*6.28318530718));
    var curl: f32 = noise2(1.631*p+drift*0.633);
    var breaker: f32 = noise2(5.71*q+vec2f(0.411*sin(surge),0.37*cos(surge)));
    var fine: f32 = noise2(q*16.91+drift*0.61);
    var wave: f32 = 0.018*sin(3.66*p.y+3.0*t+0.83*sin(1.93*p.x));
    wave += 0.012*sin(11.36*p.y-3.21*p.x+7.0*t+curl*3.81);
    wave += 0.0069*sin(21.91*p.y+8.7*p.x+9.0*t+4.29*churn);
    wave += (0.043+0.069*flow)*(churn-0.51)+0.014*(breaker-0.49);
    wave += (0.42+0.58*uniforms.pressure)*(0.037*ripples+0.027*flow*sin(surge+3.71*curl));
    var fold: f32 = 0.71*churn+0.28*breaker+0.19*curl+0.089*fine;
    var cell: f32 = bell((fold-0.675)*37.0)+0.57*bell((fold-0.831)*41.3);
    var aeration: f32 = flow*sat((wave-0.019)*14.4+0.82*churn);
    var foam: f32 = sat(spume*0.562+(1.34*cell+0.141*fine+0.26*breaker)*aeration*sat(rapid+surf));
    var water: vec4f = vec4f(level()+clamp(wave,-0.121,0.121),flow,foam,churn);
    if (quiet > 0.0) { return mix(water,openCanal(p,t),quiet); }
    return water;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
