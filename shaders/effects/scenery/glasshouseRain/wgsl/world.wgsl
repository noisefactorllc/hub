// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rain: f32,
    lanterns: f32,
    humidity: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var houseTex: texture_2d<f32>;
@group(0) @binding(2) var leavesTex: texture_2d<f32>;
@group(0) @binding(3) var gardenTex: texture_2d<f32>;
@group(0) @binding(4) var canopyTex: texture_2d<f32>;

const BAY_Z: f32 = 3.2;
const PERIOD_Z: f32 = 9.6;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x) * 1597334677u) ^ (u32(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(mix(hashCell(vec2i(i)), hashCell(vec2i(i + vec2f(1.0, 0.0))), f.x),
               mix(hashCell(vec2i(i + vec2f(0.0, 1.0))), hashCell(vec2i(i + vec2f(1.0))), f.x), f.y);
}

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.5;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2f(1.63 * p.x - 1.25 * p.y, 1.25 * p.x + 1.63 * p.y) + vec2f(8.31, 3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn turn(p: vec2f, a: f32) -> vec2f { return p * cos(a) + vec2f(-p.y, p.x) * sin(a); }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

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

fn fbm4Z(q: vec2f, repY: f32) -> f32 {
    var v: f32 = 0.0;
    v += 0.500 * noise2Z(q, repY);
    v += 0.250 * noise2Z(q * 2.0 + vec2f(7.13, 3.0), repY * 2.0);
    v += 0.125 * noise2Z(q * 4.0 + vec2f(15.41, 7.0), repY * 4.0);
    v += 0.0625 * noise2Z(q * 8.0 + vec2f(29.83, 13.0), repY * 8.0);
    return v * 1.0666667;
}

const TAU: f32 = 6.28318530718;
const END_Z: f32 = 28.73;
const END_BACK: f32 = -30.0;
fn bell(x: f32) -> f32 { return exp(-x*x); }

fn apseCrown(side: f32) -> vec3f {
    return vec3f(2.311*side,2.89-0.31*side,END_Z+PERIOD_Z*fract(uniforms.time)-1.61+0.28*side);
}

fn palmCrown(side: f32, b: f32) -> vec3f {
    var grove: f32 = hashCell(vec2i(vec2f(311.0,b+19.0*side)));
    var high: f32 = sin(2.094395*b+1.32*side);
    return vec3f(2.86+0.26*high,1.43-0.61*high,2.21+0.78*cos(2.094395*b+2.78*grove+side*1.76));
}

@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn authoredEye(t: f32) -> vec3f {
    var stepBob: f32 = 0.028 * sin(4.0 * t);
    return vec3f(0.48 * (uniforms.travel - 0.5), 1.56 + 0.38 * (uniforms.altitude - 0.5) + stepBob, 1.6 * (uniforms.approach - 0.5) - 0.231 + 9.6 * fract(uniforms.time));
}
fn aisleOffset() -> vec3f {
    return rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.8);
}

fn vistaMotion() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var pan: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.89*length(aisleOffset())+2.1*max(pan,roll)+abs(rigFov()-1.0));
}

// The walk follows the paved aisle between the planter walls. Ease
// into the gallery overhead and keep the eye inside the glass vault.
fn camera(t: f32) -> vec3f {
    var eye: vec3f = authoredEye(t);
    if (!rigChanged()) { return eye; }
    var drift: vec3f = aisleOffset();
    var x: f32 = drift.x/sqrt(1.0+drift.x*drift.x/0.9025);
    var down: f32 = min(0.0,drift.y);
    var up: f32 = max(0.0,drift.y);
    var span: f32 = max(0.0,abs(drift.z)-9.6);
    var z: f32 = sign(drift.z)*(min(abs(drift.z),9.6)+span/(1.0+span/4.4));
    var lift: f32 = up/sqrt(1.0+up*up/33.64)+down/(1.0-down/(eye.y-0.32));
    return eye+vec3f(x,lift,z);
}

fn viewRay(uv: vec2f, t: f32) -> vec3f {
    var film: vec2f = (uv - vec2f(0.5)) * uniforms.resolution / min(uniforms.resolution.y, uniforms.resolution.x * 1.24);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y, 0.914), -(0.109 - 0.03 * (uniforms.altitude - 0.5)));
    var xz: vec2f = turn(vec2f(film.x, yz.y), -0.06 * (uniforms.travel - 0.5));
    if (!rigChanged()) { return normalize(vec3f(xz.x, yz.x, xz.y)); }
    return rigDirection(normalize(vec3f(xz.x, yz.x, xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn evalMonsteraDeliciosa(uv: vec2f, rad: f32, seed: f32) -> vec3f {
    var p: vec2f = uv / max(0.05, rad);
    if (abs(p.x) > 1.15 || p.y < -0.95 || p.y > 1.28) { return vec3f(0.0); }
    var sideS: f32 = mix(-1.0, 1.0, step(0.0, p.x));
    var asym: f32 = 1.0 + 0.08 * sideS * sin(seed * 19.0 + p.y * 2.1);
    var tipTaper: f32 = 1.0 - 0.50 * sq(sat((p.y - 0.16) / 1.08));
    var baseNotch: f32 = 0.25 * exp(-sq(p.x * 4.4)) * (1.0 - smoothstep(-0.76, -0.14, p.y));
    var rEll: f32 = length(vec2f(p.x / (0.76 * asym * max(0.28, tipTaper)), (p.y - 0.14) / 1.04));
    var wobble: f32 = 0.042 * sin(p.y * 7.5 + seed * 13.0) + 0.028 * cos(p.x * 9.0 - seed * 7.0);
    var edgeDist: f32 = (1.0 - baseNotch + wobble) - rEll;
    if (edgeDist < 0.0) { return vec3f(0.0); }

    var ax: f32 = abs(p.x);
    var sOff: f32 = mix(0.0, 0.12 + 0.09 * fract(seed * 5.3), step(0.0, sideS));

    for (var si: i32 = 0; si < 4; si++) {
        var fs: f32 = f32(si);
        var ySplit: f32 = -0.44 + 0.31 * fs + sOff + 0.06 * sin(seed * 23.0 + fs * 4.1 + sideS * 2.7);
        var curveY: f32 = ySplit + 0.30 * sq(ax) + 0.17 * ax;
        var splitStart: f32 = 0.203 + 0.095 * fract(seed * 7.1 + fs * 0.41 + sideS * 0.29);
        var splitW: f32 = (0.048 + 0.021 * fract(seed * 11.3 + fs * 0.63)) * smoothstep(splitStart, splitStart + 0.22, ax);
        if (ax > splitStart && abs(p.y - curveY) < splitW) {
            return vec3f(0.0);
        }
    }

    for (var hi: i32 = 0; hi < 2; hi++) {
        var fh: f32 = f32(hi);
        var hx: f32 = 0.171 + 0.082 * fract(seed * 9.7 + fh * 0.53 + sideS * 0.31);
        var hy: f32 = -0.16 + 0.38 * fh + 0.5 * sOff + 0.06 * cos(seed * 17.0 + fh * 3.7);
        var hd: vec2f = vec2f(ax - hx, p.y - (hy + 0.24 * ax)) * vec2f(1.0, 1.85);
        if (length(hd) < 0.073) {
            return vec3f(0.0);
        }
    }

    var midrib: f32 = exp(-sq(ax * 30.0)) * (1.0 - smoothstep(-0.55, 1.12, p.y));
    var latPhase: f32 = (p.y - 0.30 * sq(ax) - 0.17 * ax) * (12.0 + 2.8 * fract(seed * 4.7));
    var latVein: f32 = pow(0.5 + 0.5 * cos(latPhase + 0.35 * sin(ax * 6.0 + seed * 9.0)), 4.0)
        * smoothstep(0.06, 0.28, ax) * (1.0 - smoothstep(0.25, 0.98, rEll));
    var relief: f32 = 0.24 + 0.26 * (1.0 - rEll) + 0.42 * midrib + 0.36 * latVein;
    var edgeWet: f32 = 1.0 - smoothstep(0.0, 0.16, edgeDist);
    return vec3f(1.0, sat(relief), edgeWet);
}

fn evalFanPalmBlade(uv: vec2f, rad: f32, seed: f32) -> vec2f {
    var p: vec2f = uv / max(0.08, rad);
    var r: f32 = length(p);
    if (r > 1.08 || p.y < -0.42) { return vec2f(0.0); }
    var ang: f32 = atan2(p.x, p.y+0.00001); // 0 straight out, +-2.2 rad fan spread
    if (abs(ang) > 2.15) { return vec2f(0.0); }

    var nSeg: f32 = 22.0 + 4.0 * floor(fract(seed * 7.3) * 2.0);
    var segPhase: f32 = ang * (nSeg / 4.3) + 0.15 * sin(seed * 11.0);
    var segLocal: f32 = abs(fract(segPhase) - 0.5) * 2.0; // 0 at rib crest, 1 at cleft between spikes
    var tipLen: f32 = (0.78 + 0.22 * cos(ang * 0.72)) * (0.90 + 0.10 * sin(floor(segPhase) * 3.7 + seed * 17.0));
    var cleftCut: f32 = smoothstep(0.38, 0.96, r / max(0.1, tipLen));
    var spikeWidth: f32 = mix(1.05, 0.08, cleftCut);
    if (r > tipLen || segLocal > spikeWidth) { return vec2f(0.0); }

    var pleat: f32 = 0.5 + 0.5 * cos(segPhase * 6.2831853);
    var hubGlow: f32 = exp(-r * 3.6) * 0.32;
    var shade: f32 = sat(0.24 + 0.46 * pleat + 0.22 * (1.0 - cleftCut) + hubGlow);
    return vec2f(1.0, shade);
}

fn botanical(species: f32, u: f32, v: f32) -> vec3f {
    var seed: f32 = fract(species);
    var w: f32 = abs(v);
    if (u < 0.0 || u > 1.0 || w > 1.0) { return vec3f(0.0); }
    if (species >= 6.0) { return vec3f(step(w,1.0-0.59*u),1.0-w,0.0); }
    var rib: f32 = bell(18.0*v);
    var stemEnd: f32 = 0.934;
    var stemWidth: f32 = 0.009+0.036*sq(1.0-u);
    if (species < 1.0) { stemEnd = 0.604; stemWidth = 0.032-0.032*u; }
    else if (species < 2.0) { stemEnd = 0.307; stemWidth = 0.024-0.042*u; }
    if (u < stemEnd && w < stemWidth) { return vec3f(1.0,0.26+0.52*rib,0.24*rib); }
    if (species < 1.0) {
        var web: vec2f = evalFanPalmBlade(vec2f(v,2.48*(u-0.60)),1.0,seed);
        return vec3f(web,0.18*web.y);
    }
    if (species < 2.0) {
        return evalMonsteraDeliciosa(vec2f(v,2.38*(u-0.476)),1.0,seed);
    }
    if (species < 4.0) {
        // Pinholes separate the pairs of leaflets on a curving rachis.
        var strip: f32 = 16.0+floor(9.0*seed);
        var along: f32 = (u-0.086*w-0.033*v*v)*strip+0.41*step(0.0,v);
        var id: f32 = floor(along);
        var s: f32 = id/strip;
        if (s < 0.087 || s >= 0.98) { return vec3f(0.0); }
        var lobe: f32 = sqrt(sat(4.0*s*(1.0-s)))*(1.05-0.41*s)*(0.88+0.121*sin(id*31.87+seed*9.1));
        var x: f32 = w/max(0.001,lobe);
        var lean: f32 = abs(fract(along)-0.5);
        var taper: f32 = 0.504*sqrt(max(0.0,1.0-sq(x)))*(0.91+0.16*sin(4.31*x));
        if (x >= 1.0 || lean >= taper) { return vec3f(0.0); }
        return vec3f(1.0,0.23+0.47*bell(lean*4.1)+0.17*sin(id*6.1),smoothstep(0.72,1.0,x));
    }
    var lamina: f32 = sat((u-0.147)*1.1723);
    var envelope: f32 = pow(sat(4.0*lamina*(1.0-lamina)),0.72)*(0.71+0.29*lamina);
    var fold: f32 = 21.0*u-1.75*w-0.16*sq(w);
    var split: f32 = 0.0;
    if (species < 5.0) {
        var rip: f32 = hashCell(vec2i(vec2f(floor(fold),floor(seed*47.0))));
        split = smoothstep(0.77,0.98,rip)*smoothstep(0.425,0.49,fract(fold))*(1.0-smoothstep(0.51,0.61,fract(fold)));
    }
    var margin: f32 = envelope*(1.0-0.82*split)-w+0.021*sin(75.0*u+8.0*seed);
    if (margin <= 0.0) { return vec3f(0.0); }
    var vein: f32 = bell(7.2*(fract(fold)-0.5));
    return vec3f(1.0,0.26+0.24*vein+0.47*rib,1.0-smoothstep(0.0,0.09,margin));
}
// A broad skylight softens contact as the receiver drops below a frond.
fn coverAt(cell: vec2i, side: f32, height: f32) -> f32 {
    var i: vec2i = vec2i(clamp(cell.x,0,127)+128*i32(side),(cell.y+324)%324);
    var top: f32 = textureLoad(canopyTex,i,0).x;
    return smoothstep(0.035,0.27,top-height)*(1.0-0.55*smoothstep(0.68,2.91,top-height));
}
fn skyCover(p: vec3f, t: f32) -> f32 {
    var side: f32 = step(0.0,p.x);
    var x: f32 = (abs(p.x)-0.24*p.y+0.6)*(128.0/6.0);
    var z: f32 = wrapMod(p.z+0.13*p.y-floor(camera(t).z/BAY_Z)*BAY_Z,PERIOD_Z)*(324.0/PERIOD_Z);
    var at: vec2f = vec2f(x,z)-vec2f(0.5);
    var f: vec2f = fract(at);
    var i: vec2i = vec2i(floor(at));
    var a: f32 = mix(coverAt(i,side,p.y),coverAt(i+vec2i(1,0),side,p.y),f.x);
    var b: f32 = mix(coverAt(i+vec2i(0,1),side,p.y),coverAt(i+vec2i(1,1),side,p.y),f.x);
    var soft: f32 = coverAt(i+vec2i(-1,0),side,p.y)+coverAt(i+vec2i(2,1),side,p.y);
    soft += coverAt(i+vec2i(0,2),side,p.y)+coverAt(i+vec2i(1,-1),side,p.y);
    return (0.61*mix(a,b,f.y)+0.0975*soft)*smoothstep(0.12,0.61,abs(p.x));
}

fn lanternCenter(side: f32, bay: f32) -> vec3f {
    return vec3f(side*2.68,3.16,(bay+0.5)*BAY_Z);
}
fn wick(bay: f32, t: f32) -> f32 {
    var phase: f32 = wrapMod(bay,3.0)*2.0943951;
    return (0.27+1.03*uniforms.lanterns)*(0.93+0.05*sin(3.0*t+phase)+0.021*sin(11.0*t-phase));
}
fn lampLight(p: vec3f, n: vec3f, t: f32) -> vec3f {
    var acc: vec3f = vec3f(0.0);
    var side: f32 = 2.0*step(0.0,p.x)-1.0;
    for (var j: i32 = -1; j <= 1; j++) {
        var bay: f32 = floor(p.z/BAY_Z)+f32(j);
        var l: vec3f = lanternCenter(side,bay)-p;
        var d2: f32 = dot(l,l);
        var facing: f32 = sat(dot(n,l)*inverseSqrt(max(d2,0.00001)));
        acc += vec3f(2.43,1.28,0.491)*(0.139+0.861*facing)*wick(bay,t)*(1.0-smoothstep(3.26,4.79,abs(l.z)))/(0.35+d2);
    }
    return acc;
}
fn shadeLeaf(eye: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    var row: i32 = i32(hit.y)/96;
    var ix: i32 = i32(hit.y)%96;
    var root: vec4f = textureLoad(gardenTex,vec2i(ix,row),0);
    var axis: vec4f = textureLoad(gardenTex,vec2i(ix,row+1),0);
    var span: vec4f = textureLoad(gardenTex,vec2i(ix,row+2),0);
    var normal: vec4f = textureLoad(gardenTex,vec2i(ix,row+3),0);
    var p: vec3f = eye+ray*hit.x;
    var u: f32 = hit.z;
    var v: f32 = hit.w;
    var seed: f32 = fract(normal.w);
    var w: f32 = abs(v);
    var blade: vec3f = botanical(normal.w,u,v);
    var vein: f32 = blade.y;
    var rim: f32 = blade.z;
    var q: vec2f = vec2f(u,v);
    var streak: f32 = noise2(vec2f(34.0*u-1.62*w,9.1*v+seed*17.0));
    var cell: f32 = noise2(q*vec2f(77.0,38.0)+vec2f(21.0*seed));
    var drop: f32 = smoothstep(0.818,0.959,noise2(q*vec2f(138.0,82.0)+vec2f(0.0,0.13*sin(t))));
    var n: vec3f = normal.xyz-(4.0*axis.w/root.w)*(1.0-2.0*u)*axis.xyz+0.294*v*span.xyz;
    n = normalize(n+(0.034*(cell-0.5)+0.071*(streak-0.5)+0.246*(vein-0.47))*axis.xyz
                   +span.xyz*(0.092*(cell-0.53)+0.097*drop+0.217*sign(v)*bell(8.0*v)));
    if (normal.w >= 1.0 && normal.w < 2.0) {
        var fold: f32 = (2.38*(u-0.476)-0.30*v*v-0.17*w)*20.26;
        var groove: f32 = bell(5.1*sin(0.5*fold))*smoothstep(0.011,0.23,w);
        var ripple: f32 = sin(fold)*0.151+0.069*groove;
        n = normalize(n+axis.xyz*ripple-span.xyz*(0.38*v*ripple+0.071*sin(87.0*v)));
        vein += groove*0.132;
    }
    if (dot(n,ray) > 0.0) { n = -n; }
    var refl: vec3f = reflect(ray,n);
    var skyDir: vec3f = normalize(vec3f(-0.52*sign(p.x),0.82,0.34));
    var incidence: f32 = sat(dot(n,skyDir));
    var trans: f32 = sat(-dot(n,skyDir));
    var light: f32 = sat(0.41+0.81*incidence+0.23*trans);
    var canopy: f32 = 0.51+0.49*smoothstep(0.53,2.26,p.y+0.27*u-0.129*(abs(p.x)-2.0));
    var shade: f32 = 0.57+0.43*smoothstep(0.0,0.81,u);
    var color: vec3f = mix(vec3f(0.005,0.073,0.031),vec3f(0.065,0.174,0.027),seed);
    if (normal.w < 1.0) { color = vec3f(0.013,0.094,0.024)*(0.72+0.51*seed); }
    if (normal.w >= 1.0 && normal.w < 2.0) { color = mix(vec3f(0.007,0.094,0.039),vec3f(0.038,0.157,0.052),seed); }
    if (normal.w >= 2.0 && normal.w < 3.0) { color = vec3f(0.039,0.171,0.017)*(0.74+0.44*seed); }
    if (normal.w >= 4.0 && normal.w < 5.0) { color = vec3f(0.030,0.149,0.066)*(0.57+0.76*seed); }
    if (normal.w >= 6.0) { color = vec3f(0.029,0.074,0.013); }
    color *= (0.317+0.83*vein+0.29*rim+0.29*streak+0.22*cell);
    color += vec3f(0.037,0.073,0.013)*bell(53.0*v);
    var lamp: vec3f = lampLight(p,n,t);
    var sky: vec3f = vec3f(0.34,0.63,0.87)*(0.22+0.83*light)+vec3f(0.57,0.39,0.036)*trans;
    var occlusion: f32 = skyCover(p,t);
    var lit: vec3f = color*shade*(sky*canopy*(1.0-0.779*occlusion)+lamp*(0.25+0.61*canopy)*(1.0-0.46*occlusion));
    var source: vec3f = lanternCenter(sign(p.x),floor(p.z/BAY_Z))-p;
    var toLamp: vec3f = source*inverseSqrt(max(0.00001,dot(source,source)));
    var lampSpec: f32 = pow(sat(dot(toLamp,refl)),69.0)*(1.0-smoothstep(1.24,1.596,abs(source.z)));
    var skySpec: f32 = pow(sat(dot(skyDir,refl)),24.0);
    var fres: f32 = pow(1.0-sat(dot(-ray,n)),4.0);
    var gloss: f32 = (0.51+0.74*uniforms.rain+0.465*drop)*(0.36+0.79*streak+0.52*rim);
    lit += canopy*(1.0-0.68*occlusion)*gloss*(vec3f(0.174,0.237,0.303)*(skySpec+0.287*fres)
           +vec3f(0.71,0.43,0.173)*(lampSpec+0.19*fres+0.17*rim)*lamp);
    if (normal.w >= 1.0 && normal.w < 2.0) {
        var cold: f32 = sq(sat(dot(n,normalize(vec3f(-sign(p.x),0.48,-1.0)))));
        lit += cold*(1.0-0.68*occlusion)*vec3f(0.008,0.038,0.049)*(0.051+vein+0.27*streak);
    }
    return lit;
}
fn tiles(xzWorld: vec2f) -> vec4f {
    var albedo: vec3f = vec3f(0.0);
    var tileRough: f32 = 0.0;
    var joint: f32 = 0.0;
    var pzW: f32 = wrapMod(xzWorld.y, PERIOD_Z);
    var ax: f32 = abs(xzWorld.x);
    if (ax < 0.86) {
        var sUV: vec2f = vec2f(xzWorld.x * 1.45, pzW * (11.0 / PERIOD_Z));
        var row: f32 = floor(sUV.y);
        sUV.x += 0.35 * wrapMod(row, 11.0);
        var sf: vec2f = abs(fract(sUV) - vec2f(0.5));
        joint = smoothstep(0.455, 0.495, max(sf.x, sf.y));
        var sId: f32 = hashCell(vec2i(vec2f(floor(sUV.x), wrapMod(row, 11.0))));
        var micro: f32 = fbm4Z(vec2f(xzWorld.x * 9.0, pzW * (88.0 / PERIOD_Z)), 88.0);
        albedo = mix(vec3f(0.023, 0.031, 0.043), vec3f(0.062, 0.084, 0.098), sId * 0.65 + micro * 0.35);
        albedo *= (1.0 - 0.64 * joint);
        tileRough = 0.20 + 0.50 * micro;
    } else {
        var hScale: f32 = 24.0 / PERIOD_Z;
        var rUV: vec2f = vec2f(xzWorld.x + pzW, xzWorld.x - pzW) * hScale;
        var idx: vec2f = floor(rUV);
        var f: vec2f = fract(rUV);
        var parity: f32 = wrapMod(idx.x + idx.y, 2.0);
        var diag: f32 = step(parity, 0.5);
        var bLoc: vec2f = mix(vec2f(fract(f.x * 2.0), f.y), vec2f(f.x, fract(f.y * 2.0)), diag);
        var bf: vec2f = abs(bLoc - vec2f(0.5));
        joint = smoothstep(0.42, 0.478, max(bf.x, bf.y));

        var idSum: f32 = idx.x + idx.y;
        var idDiff: f32 = wrapMod(idx.x - idx.y, 48.0);
        var subIdx: f32 = floor(mix(f.x, f.y, diag) * 2.0);
        var bId: f32 = hashCell(vec2i(vec2f(idSum + mix(17.0, 0.0, diag), idDiff * 2.0 + subIdx)));
        var micro: f32 = noise2Z(vec2f(xzWorld.x * 18.0, pzW * (176.0 / PERIOD_Z)), 176.0);
        albedo = mix(vec3f(0.139, 0.052, 0.028), vec3f(0.327, 0.141, 0.071), bId) * (0.85 + 0.276 * micro);
        albedo = mix(albedo, vec3f(0.030, 0.026, 0.024), joint * 0.85);
        tileRough = 0.28 + 0.46 * micro;
    }
    return vec4f(albedo,tileRough+0.24*joint);
}

// A ripple changes direction at the wet slab. The negative-depth ray
// starts below the floor, reaching that same point after the direct leg.
fn mirrorStart(eye: vec3f, ray: vec3f, p: vec3f, bounce: vec3f, floorT: f32) -> vec3f {
    var original: vec3f = vec3f(eye.x,-eye.y,eye.z);
    if (!rigChanged()) { return original; }
    var projected: vec3f = p-bounce*floorT;
    var span: f32 = length(projected-original);
    var amount: f32 = vistaMotion()*min(1.0,0.119/max(0.000001,span));
    return mix(original,projected,amount);
}

fn floorBounce(p: vec3f, ray: vec3f, t: f32) -> vec3f {
    var wobble: vec2f = vec2f(0.11*cos(t),0.19*sin(t));
    var basin: f32 = fbm4Z(vec2f(2.41*p.x,p.z*(24.0/PERIOD_Z)),24.0);
    var grain: f32 = noise2Z(vec2f(11.0*p.x,p.z*(105.0/PERIOD_Z))+wobble,105.0);
    var strike: f32 = noise2Z(vec2f(28.0*p.x,p.z*(251.0/PERIOD_Z))-wobble,251.0);
    var ripple: f32 = 0.0039+(0.041+0.009*uniforms.rain)*smoothstep(0.39,0.72,basin);
    ripple *= 1.0-smoothstep(1.39,1.62,abs(p.x));
    var slope: vec2f = vec2f(grain+0.41*strike-0.705,strike+0.44*grain-0.72)*ripple;
    // Irregular slab fall and bevels interrupt the reflection in the
    // joints. A standing film masks the tilt of the stone beneath.
    if (abs(p.x) < 0.86) {
        var rowZ: f32 = wrapMod(p.z,PERIOD_Z)*(11.0/PERIOD_Z);
        var slab: vec2f = vec2f(1.45*p.x+0.35*floor(rowZ),rowZ);
        var f: vec2f = fract(slab)-vec2f(0.5);
        var edge: vec2f = vec2f(bell(52.0*(abs(f.x)-0.453)),bell(52.0*(abs(f.y)-0.453)));
        var tilt: vec2f = vec2f(hashCell(vec2i(floor(slab))),hashCell(vec2i(floor(slab)+vec2f(17.0,93.0))))-vec2f(0.5);
        slope += (0.042*tilt+0.137*f*edge)*smoothstep(0.29,0.615,basin);
    }
    var bounce: vec3f = normalize(vec3f(ray.x+slope.x,max(-0.58*ray.y,-ray.y+slope.y),ray.z));
    if (!rigChanged()) { return bounce; }
    var flatRay: vec3f = vec3f(ray.x,-ray.y,ray.z);
    var floorT: f32 = camera(t).y/max(0.000001,-ray.y);
    var shift: f32 = length(bounce-flatRay)*floorT;
    var limit: f32 = min(1.0,0.118/max(0.000001,shift));
    return normalize(mix(bounce,flatRay,vistaMotion()*(1.0-limit)));
}

fn paving(p: vec3f, reflected: vec3f, bounce: vec3f, ray: vec3f, t: f32) -> vec3f {
    var tile: vec4f = tiles(p.xz);
    var basin: f32 = fbm4Z(vec2f(2.41*p.x,p.z*(24.0/PERIOD_Z)),24.0);
    var puddle: f32 = smoothstep(0.33,0.638,0.827-0.73*basin+0.31*uniforms.rain-0.42*tile.w);
    var grain: f32 = noise2Z(vec2f(22.0*p.x,p.z*(228.0/PERIOD_Z)),228.0);
    var n: vec3f = vec3f(0.0,1.0,0.0);
    var color: vec3f = tile.rgb*(vec3f(0.35,0.46,0.56)+1.04*lampLight(p,n,t))*(0.87+0.25*grain);
    var fresnel: f32 = pow(1.0-sat(-ray.y),3.9);
    var film: f32 = (0.046+0.55*fresnel+0.327*puddle)*(0.91+0.16*grain);
    color *= 1.0-0.49*skyCover(p,t);
    color += reflected*film;
    var moved: f32 = vistaMotion();
    if (moved<1.0) {
        var side: f32 = 2.0*step(0.0,p.x)-1.0;
        var bay: f32 = floor(p.z/BAY_Z);
        for (var j: i32 = 0; j <= 6; j++) {
            var idx: f32 = bay+f32(j);
            var l: vec3f = lanternCenter(side,idx)-p;
            var d2: f32 = dot(l,l);
            var delta: vec3f = bounce-normalize(l);
            var streak: f32 = bell(7.83*delta.y)*bell((33.0+51.0*puddle)*delta.x);
            var pool: f32 = bell(14.0*delta.y)*bell(12.0*delta.x);
            var fade: f32 = (1.0-smoothstep(14.0,19.0,l.z))*smoothstep(-1.55,0.0,l.z);
            var fringe: f32 = bell(21.0*delta.x)*bell(7.0*delta.y)*smoothstep(0.46,0.82,abs(p.x));
            var sparkle: f32 = 0.29*fringe*puddle+streak*(0.12+1.75*puddle)*(0.27+1.31*grain)+0.084*pool;
            color += vec3f(1.54,0.817,0.28)*sparkle*fade*(1.0-moved)*wick(idx,t)/(1.0+0.033*d2);
        }
    }
    if (moved>0.0) {
        // Resolve each lamp against the reflected azimuth. A lamp
        // behind the bounce cannot leave a second streak in the aisle.
        var first: f32 = floor(p.z/BAY_Z)-6.0;
        var phase: f32 = PERIOD_Z*fract(uniforms.time);
        for (var j: i32 = 0; j < 13; j++) {
            var idx: f32 = first+f32(j);
            var z: f32 = (idx+0.5)*BAY_Z;
            var edge: f32 = min(END_Z+phase-z,z-END_BACK-phase);
            var fade: f32 = smoothstep(0.15,2.16,edge)*(1.0-smoothstep(14.0,19.0,abs(z-p.z)));
            if (fade<=0.0) { continue; }
            for (var i: i32 = 0; i < 2; i++) {
                var l: vec3f = lanternCenter(2.0*f32(i)-1.0,idx)-p;
                var d2: f32 = dot(l,l);
                var aim: vec3f = l*inverseSqrt(d2);
                var delta: vec3f = bounce-aim;
                var radial: f32 = dot(delta.xz,delta.xz);
                if (radial>=0.24) { continue; }
                var across: f32 = dot(delta.xz,normalize(vec2f(l.z,-l.x)));
                var streak: f32 = bell(7.83*delta.y)*bell((33.0+51.0*puddle)*across);
                var pool: f32 = bell(14.0*delta.y)*bell(12.0*across);
                var fringe: f32 = bell(21.0*across)*bell(7.0*delta.y)*smoothstep(0.46,0.82,abs(p.x));
                var sparkle: f32 = 0.29*fringe*puddle+streak*(0.12+1.75*puddle)*(0.27+1.31*grain)+0.084*pool;
                var visibility: f32 = 1.0-smoothstep(0.035,0.24,radial);
                color += vec3f(1.54,0.817,0.28)*sparkle*visibility*fade*moved*wick(idx,t)/(1.0+0.033*d2);
            }
        }
    }
    return color*(1.0-0.59*smoothstep(1.38,1.62,abs(p.x)));
}
fn authoredAtmosphere(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32) -> vec3f {
    var d: f32 = max(0.0,depth-3.1);
    var tau: f32 = d*(0.0041+0.0163*uniforms.humidity);
    var mist: vec3f = vec3f(0.109,0.208,0.305);
    var horizon: f32 = bell(5.68*(ray.y-0.061));
    mist = mix(mist,vec3f(0.239,0.176,0.095)*uniforms.lanterns,horizon*0.61);
    var c: vec3f = mix(col,mist,1.0-exp(-tau));
    var side: f32 = 2.0*step(0.0,ray.x)-1.0;
    var first: f32 = floor(eye.z/BAY_Z);
    for (var j: i32 = 0; j < 10; j++) {
        var b: f32 = first+f32(j)*sign(ray.z);
        var l: vec3f = lanternCenter(side,b)-eye;
        if (l.z*sign(ray.z) < 0.01) { continue; }
        if (abs(l.z) > depth+0.45) { break; }
        var dist: f32 = length(l);
        var r: f32 = length(l-ray*dist);
        var glow: f32 = 0.53*exp(-5.61*r)+0.119*exp(-1.62*r);
        var remaining: f32 = END_Z+PERIOD_Z*fract(uniforms.time)-eye.z-l.z;
        var reveal: f32 = smoothstep(dist-0.53,dist-0.05,depth)*smoothstep(0.01,1.13,abs(l.z));
        reveal *= smoothstep(0.15,2.16,remaining);
        c += vec3f(1.91,0.88,0.316)*wick(b,t)*glow*reveal*(0.24+0.59*uniforms.humidity+0.83*smoothstep(6.0,14.0,dist))/(1.0+0.0034*dist*dist);
    }
    return c;
}

// Reflections begin at the paving. The virtual eye below it is not in the air.
fn aisleAtmosphere(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32) -> vec3f {
    var entry: f32 = 0.0;
    if (eye.y < 0.0) {
        if (ray.y <= 0.0) { return col; }
        entry = -eye.y / ray.y;
    }
    var span: f32 = depth - entry;
    if (span <= 0.0) { return col; }
    var start: vec3f = eye + entry * ray;
    var tau: f32 = max(0.0,span-3.1)*(0.0041+0.0163*uniforms.humidity);
    var horizon: f32 = bell(5.68*(ray.y-0.061));
    var mist: vec3f = mix(vec3f(0.109,0.208,0.305),vec3f(0.239,0.176,0.095)*uniforms.lanterns,horizon*0.61);
    var c: vec3f = mix(col,mist,1.0-exp(-tau));

    // Include both rows of lamps that can illuminate this ray segment.
    var back: f32 = END_BACK + PERIOD_Z * fract(uniforms.time);
    var front: f32 = END_Z + PERIOD_Z * fract(uniforms.time);
    var endZ: f32 = start.z + span * ray.z;
    var first: f32 = floor(max(back,min(start.z,endZ)-3.65)/BAY_Z);
    var lastZ: f32 = min(front,max(start.z,endZ)+3.65);
    for (var j: i32 = 0; j < 20; j++) {
        var b: f32 = first + f32(j);
        var z: f32 = (b+0.5)*BAY_Z;
        if (z > lastZ) { break; }
        var edge: f32 = smoothstep(0.15,2.16,min(front-z,z-back));
        if (edge <= 0.0) { continue; }
        for (var i: i32 = 0; i < 2; i++) {
            var l: vec3f = lanternCenter(2.0*f32(i)-1.0,b)-start;
            var along: f32 = dot(l,ray);
            if (along <= 0.0 || along >= span+0.53) { continue; }
            var r: f32 = length(l-ray*along);
            if (r >= 3.6) { continue; }
            var dist: f32 = length(l);
            var glow: f32 = 0.53*exp(-5.61*r)+0.119*exp(-1.62*r);
            var reveal: f32 = smoothstep(0.0,0.53,along)*smoothstep(along-0.53,along-0.05,span);
            reveal *= edge*(1.0-smoothstep(2.9,3.6,r));
            c += vec3f(1.91,0.88,0.316)*wick(b,t)*glow*reveal*(0.24+0.59*uniforms.humidity+0.83*smoothstep(6.0,14.0,dist))/(1.0+0.0034*dist*dist);
        }
    }
    return c;
}

fn atmosphere(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32) -> vec3f {
    var amount: f32 = vistaMotion();
    if (amount <= 0.0) { return authoredAtmosphere(eye,ray,col,depth,t); }
    var c: vec3f = aisleAtmosphere(eye,ray,col,depth,t);
    if (amount >= 1.0) { return c; }
    return mix(authoredAtmosphere(eye,ray,col,depth,t),c,amount);
}

fn resolveGarden(eye: vec3f, ray: vec3f, scene: vec4f, leaf: vec4f, t: f32) -> vec4f {
    var col: vec3f = scene.rgb;
    var d: f32 = leaf.x;
    var start: vec3f = eye;
    var dir: vec3f = ray;
    var floorT: f32 = eye.y/max(0.000001,-ray.y);
    if (d < 0.0) {
        dir = floorBounce(eye+floorT*ray,ray,t);
        start = mirrorStart(eye,ray,eye+floorT*ray,dir,floorT);
    }
    if (leaf.y >= 0.0) { col = shadeLeaf(start,dir,vec4f(abs(d),leaf.yzw),t); }
    if (d < 0.0) {
        col = atmosphere(start,dir,col,-d,t);
        col = paving(eye+floorT*ray,col,dir,ray,t);
        d = floorT;
    }
    col = atmosphere(eye,ray,col,d,t);
    return vec4f(max(col,vec3f(0.0)),d);
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = TAU*fract(uniforms.time);
    var eye: vec3f = camera(t);
    var ray: vec3f = viewRay(uv,t);
    var dims: vec2i = vec2i(textureDimensions(houseTex,0));
    var i: vec2i = clamp(vec2i(uv*vec2f(dims)),vec2i(0),dims-vec2i(1));
    var scene: vec4f = textureLoad(houseTex,i,0);
    var leaf: vec4f = textureLoad(leavesTex,i,0);
    return resolveGarden(eye,ray,scene,leaf,t);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
