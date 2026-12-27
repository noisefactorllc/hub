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
@group(0) @binding(1) var canopyTex: texture_2d<f32>;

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

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

fn rigDivide(d: f32) -> f32 {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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
// Pixel coverage of a narrow iron bar across an oblique pane.
fn barCoverage(d: f32, radius: f32, footprint: f32) -> f32 {
    return min(sat(2.0*radius/footprint),sat(0.5+(radius-abs(d))/footprint));
}
fn shadeGlassAndMullions(p: vec3f, ray: vec3f, n: vec3f, arcPos: f32, pz: f32, t: f32, dist: f32) -> vec3f {
    var bayZ: f32 = wrapMod(pz, BAY_Z);
    var bayMod: f32 = wrapMod(floor(pz / BAY_Z), 3.0);
    var dMainRib: f32 = min(bayZ, BAY_Z - bayZ);
    var subBar: f32 = abs(fract(bayZ / (BAY_Z * 0.25)) - 0.5) * (BAY_Z * 0.25);
    var purlin: f32 = abs(fract(arcPos / 0.54) - 0.5) * 0.54;
    var mainPurlin: f32 = abs(fract(arcPos / 2.16) - 0.5) * 2.16;

    var pixel: f32 = dist/(0.914*min(uniforms.resolution.y,1.24*uniforms.resolution.x));
    if (rigChanged()) { pixel *= rigFov(); }
    var track: f32 = max(0.002,pixel/max(0.06,abs(dot(n,ray))));
    var stepArc: f32 = max(0.002,1.17*pixel);
    var band: f32 = barCoverage(dMainRib,0.052,track);
    if (p.y > 4.1) {
        var ring: f32 = length(vec2f(dMainRib-0.102,abs(fract(arcPos*2.87)-0.5)/2.87));
        band = max(band,barCoverage(ring-0.073,0.011,track*0.67+0.33*stepArc));
        band = max(band,barCoverage(dMainRib-0.187,0.031,track));
    }
    band = max(band,barCoverage(mainPurlin,0.041,stepArc));
    band = max(band,barCoverage(p.y-4.08,0.14,stepArc));
    band = max(band,barCoverage(p.y-1.95,0.034,stepArc));
    var line: f32 = max(barCoverage(subBar,0.019,track),barCoverage(purlin,0.016,stepArc));
    var cover: f32 = 1.0-(1.0-band)*(1.0-line);
    var ironGrain: f32 = noise2Z(vec2f(arcPos*14.0,pz*(134.0/PERIOD_Z)),134.0);
    var ironBase: vec3f = mix(vec3f(0.014,0.033,0.039),vec3f(0.039,0.066,0.061),ironGrain);
    var skyFill: vec3f = vec3f(0.18,0.34,0.52)*(0.42+0.58*smoothstep(2.0,8.5,p.y));
    var lLit: vec3f = lampLight(p,n,t);
    var rivet: f32 = band*0.17*bell((fract(arcPos*4.5)-0.5)*13.0);
    var iron: vec3f = ironBase*(skyFill+lLit*0.42)+vec3f(0.08,0.16,0.2)*rivet;
    if (cover >= 1.0) { return iron; }
    var elev: f32 = sat((p.y - 0.4) / 8.8);
    var skyLow: vec3f = vec3f(0.32, 0.54, 0.74);
    var skyMid: vec3f = vec3f(0.192, 0.393, 0.641);
    var skyZenith: vec3f = vec3f(0.179, 0.354, 0.589);
    var cloudMix: vec3f = mix(mix(skyLow, skyMid, smoothstep(0.0, 0.52, elev)), skyZenith, smoothstep(0.42, 1.0, elev));
    var cl: f32 = fbm4Z(vec2f(arcPos*0.34+0.16*cos(t),pz*(2.0/PERIOD_Z)+0.14*sin(t)),2.0);
    var gm: f32 = 0.0;
    var smoothArc: f32 = arcPos;
    if (rigChanged()) {
        gm = vistaMotion();
        var sideSign: f32 = mix(-1.0, 1.0, step(0.0, p.x));
        var sArc: f32 = sideSign * (7.932521 + (4.1 - p.y));
        if (p.y > 4.1) { sArc = 5.05 * atan2(p.x, max(0.00001, p.y - 4.1)); }
        smoothArc = 12.032521 - sArc;
        var clSmooth: f32 = fbm4Z(vec2f(smoothArc*0.34+0.16*cos(t),pz*(2.0/PERIOD_Z)+0.14*sin(t)),2.0);
        cl = mix(cl, clSmooth, gm);
    }
    var outside: vec3f = cloudMix * (0.79 + 0.61 * cl);

    var sideOff: f32 = mix(-3.7, 5.1, step(0.0, p.x));
    var treeLine: f32 = 2.583 + 2.45 * fbm4Z(vec2f(sideOff,pz*(4.0/PERIOD_Z)),4.0);
    if (p.y < treeLine) {
        var tMask: f32 = smoothstep(0.0, 0.60, treeLine - p.y);
        var canopy: f32 = noise2Z(vec2f(p.y*3.6,pz*(41.0/PERIOD_Z)),41.0);
        var woods: vec3f = vec3f(0.036, 0.092, 0.135) * (0.65 + 0.58 * canopy);
        outside = mix(outside, woods, tMask * 0.795);
    }

    var rAmp: f32 = 0.32 + 1.04 * uniforms.rain;
    var gUV: vec2f = vec2f(wrapMod(pz, PERIOD_Z) * (96.0/PERIOD_Z), arcPos * 4.8);
    var colSide: f32 = mix(0.0, 3.0, step(0.0, p.x));
    var colId: f32 = hashCell(vec2i(vec2f(floor(gUV.x), bayMod * 7.0 + colSide)));
    var dropY: f32 = fract(gUV.y * 0.55 + fract(uniforms.time) * 2.0 + colId * 7.0);
    var dropX: f32 = fract(gUV.x) - 0.5 - 0.14 * sin(gUV.y * 4.2 + colId * 19.0);
    var head: f32 = exp(-sq(dropX * 14.0) - sq((dropY - 0.16) * 20.0));
    var trail: f32 = exp(-sq(dropX * 20.0)) * smoothstep(0.14, 0.22, dropY) * (1.0 - smoothstep(0.22, 0.88, dropY)) * 0.38;
    var microBead: f32 = smoothstep(0.64, 0.90, noise2Z(gUV.yx*vec2f(6.0,7.0)+vec2f(0.25*sin(t),0.0),672.0));
    var crownMask: f32 = 0.0;
    if (rigChanged()) {
        crownMask = gm * smoothstep(7.2, 8.9, p.y);
        if (crownMask > 0.0) {
            head *= 1.0 - crownMask;
            trail *= 1.0 - crownMask;
            var crownMicro: f32 = smoothstep(0.64, 0.90, noise2Z(vec2f(smoothArc * 28.8 + 0.25 * sin(t), pz * (672.0 / PERIOD_Z)), 672.0));
            microBead = mix(microBead, crownMicro, crownMask);
        }
    }
    var wetGlass: f32 = sat((head + trail + microBead * 0.34) * rAmp);

    var fogPane: f32 = (1.0 - smoothstep(0.015, 0.20, min(subBar, purlin))) * (0.24 + 0.48 * uniforms.humidity);
    var warmRefl: vec3f = lLit * (0.022 + 0.095 * wetGlass + 0.065 * fogPane) * (1.0 - smoothstep(3.8, 5.8, p.y));
    var rainGlint: vec3f = (vec3f(0.42, 0.59, 0.84) * 0.32 + lLit * 0.20) * (head * 0.52 + trail * 0.23 + microBead * 0.053) * rAmp;

    var col: vec3f = mix(outside, outside * 0.84 + vec3f(0.08, 0.17, 0.26), fogPane * 0.45);
    col += warmRefl + rainGlint;
    var runs: f32 = noise2Z(vec2f(p.y*1.74+sin(t),pz*(128.0/PERIOD_Z)),128.0);
    var beads: f32 = noise2Z(vec2f(p.y*31.7+0.18*cos(t),pz*(305.0/PERIOD_Z)),305.0);
    if (crownMask > 0.0) {
        var crownRuns: f32 = noise2Z(vec2f(smoothArc * 1.74 + sin(t), pz * (128.0 / PERIOD_Z)), 128.0);
        var crownBeads: f32 = noise2Z(vec2f(smoothArc * 19.5 + 0.18 * cos(t), pz * (305.0 / PERIOD_Z)), 305.0);
        runs = mix(runs, crownRuns, crownMask);
        beads = mix(beads, crownBeads, crownMask);
    }
    var streak: f32 = (0.126*(runs-0.5)+0.26*(beads-0.5))*rAmp;
    col *= 1.0+streak;
    col += (vec3f(0.061,0.091,0.13)+lLit*0.145)*bell((beads-0.84)*27.0)*rAmp;
    return mix(col,iron,cover);
}

fn shadeEndWall(p: vec3f, dist: f32) -> vec3f {
    var ax: f32 = abs(p.x);
    var rArch: f32 = length(vec2f(p.x, max(0.0, p.y - 4.10)));
    var inVault: bool = (p.y < 4.10 && ax < 5.05) || (p.y >= 4.10 && rArch < 5.05);
    if (!inVault) { return vec3f(0.02, 0.04, 0.06); }

    var vMull: f32 = abs(fract(p.x / 0.84) - 0.5) * 0.84;
    var hMull: f32 = abs(fract(p.y / 0.72) - 0.5) * 0.72;
    var mainFrame: bool = (abs(p.y - 4.08) < 0.11) || (abs(p.y - 2.45) < 0.07) || (abs(ax - 1.65) < 0.07) || (abs(rArch - 4.95) < 0.09);
    var distScale: f32 = dist;
    if (rigChanged()) { distScale *= rigFov(); }
    var footprint: f32 = max(0.002,distScale/(0.914*min(uniforms.resolution.y,1.24*uniforms.resolution.x)));
    var frame: f32 = max(barCoverage(vMull,0.025,footprint),barCoverage(hMull,0.022,footprint));

    var doorFrame: bool = (ax < 1.05 && p.y < 2.45) && ((ax < 0.04) || (abs(ax - 1.0) < 0.05) || (abs(p.y - 0.85) < 0.04));

    if (mainFrame || doorFrame) {
        return vec3f(0.007,0.017,0.024);
    }
    var elev: f32 = sat(p.y / 8.8);
    var skyEnd: vec3f = mix(vec3f(0.43, 0.69, 0.946), vec3f(0.11, 0.24, 0.42), pow(elev, 0.75));
    var trees: f32 = 3.1 + 2.5 * fbm4(vec2f(p.x * 0.46, 2.3)) + 0.82 * fbm4(p.xy*2.91);
    if (p.y < trees) {
        var tm: f32 = smoothstep(0.0, 0.8, trees - p.y);
        skyEnd = mix(skyEnd, vec3f(0.027, 0.079, 0.113) * (0.63 + 0.77 * noise2(p.xy * 6.4)), tm * 0.83);
    }
    var bars: f32 = abs(fract(p.x*3.56)-0.5);
    var grate: f32 = abs(fract(p.y*3.2)-0.5);
    if (ax < 0.99 && p.y < 2.45 && min(grate,bars) < 0.053) { return vec3f(0.051,0.072,0.069); }
    var pane: f32 = fbm4(p.xy*vec2f(3.2,1.73));
    if (ax < 0.95 && p.y < 0.82) { return vec3f(0.018,0.028,0.028); }
    return mix(skyEnd*(0.49+0.75*pane),vec3f(0.007,0.017,0.024),frame);
}

// Victorian conservatory rear entrance gable: radial spoked fanlight arch,
// matching planter masonry plinth, double entrance doors and wet twilight glass.
fn shadeRearWall(p: vec3f, dist: f32) -> vec3f {
    var ax: f32 = abs(p.x);
    var rArch: f32 = length(vec2f(p.x, max(0.0, p.y - 4.10)));
    var inVault: bool = (p.y < 4.10 && ax < 5.05) || (p.y >= 4.10 && rArch < 5.05);
    if (!inVault) { return vec3f(0.015, 0.032, 0.048); }

    var t: f32 = TAU * fract(uniforms.time);
    var distScale: f32 = dist;
    if (rigChanged()) { distScale *= rigFov(); }
    var footprint: f32 = max(0.002, distScale / (0.914 * min(uniforms.resolution.y, 1.24 * uniforms.resolution.x)));
    var n: vec3f = vec3f(0.0, 0.0, 1.0);
    var lLit: vec3f = lampLight(p, n, t);

    var ironGrain: f32 = noise2(vec2f(p.x * 14.0, p.y * 14.0));
    var ironBase: vec3f = mix(vec3f(0.014, 0.033, 0.039), vec3f(0.039, 0.066, 0.061), ironGrain);
    var skyFill: vec3f = vec3f(0.18, 0.34, 0.52) * (0.42 + 0.58 * smoothstep(2.0, 8.5, p.y));
    var ironCol: vec3f = ironBase * (skyFill + lLit * 0.42);

    // Brick-and-iron plinth terminating the flanking side planters.
    if (p.y < 0.605 && ax >= 1.62) {
        var pilaster: f32 = min(abs(ax - 1.65), min(abs(ax - 3.39), abs(ax - 4.98)));
        var ironTrim: f32 = max(barCoverage(p.y - 0.59, 0.024, footprint), barCoverage(p.y - 0.435, 0.016, footprint));
        ironTrim = max(ironTrim, barCoverage(pilaster, 0.064, footprint));
        var tile: vec2f = vec2f(p.y * 9.1, p.x * (40.0 / PERIOD_Z));
        tile = tile + vec2f(0.0, 0.5 * floor(tile.x));
        var cell: vec2f = abs(fract(tile) - vec2f(0.5));
        var mortar: f32 = smoothstep(0.417, 0.49, max(cell.x, cell.y));
        var rough: f32 = noise2(tile * 9.0 + vec2f(17.0, 5.0));
        var tone: f32 = hashCell(vec2i(vec2f(floor(tile.x), floor(tile.y) + 61.0)));
        var stain: f32 = fbm4(vec2f(p.y * 6.2 + 3.1, p.x * 1.35 + 9.7));
        var clay: vec3f = mix(vec3f(0.105, 0.068, 0.046), vec3f(0.417, 0.269, 0.136), tone);
        var brick: vec3f = mix(clay, vec3f(0.092, 0.089, 0.071), mortar) * (0.66 + 0.74 * rough);
        brick = mix(brick, vec3f(0.033, 0.068, 0.027) * rough, smoothstep(0.54, 0.86, stain));
        var plinth: vec3f = brick * (vec3f(0.379, 0.481, 0.51) + 1.49 * lLit) * (1.0 - 0.41 * smoothstep(0.31, 0.57, p.y));
        return mix(plinth, ironCol * 1.15, ironTrim);
    }

    // Structural ironwork: perimeter arch, gallery tie-beam, radial lunette,
    // doorway pilasters and subdivided glass mullions.
    var band: f32 = barCoverage(p.y - 4.08, 0.125, footprint);
    var line: f32 = 0.0;
    var mullDist: f32 = 1.0;

    if (p.y >= 4.10) {
        var ang: f32 = atan2(p.x, max(0.0001, p.y - 4.10));
        var majorAng: f32 = abs(fract(ang / 0.52359878 + 0.5) - 0.5) * 0.52359878;
        var minorAng: f32 = abs(fract(ang / 0.26179939 + 0.5) - 0.5) * 0.26179939;
        var dOuter: f32 = abs(rArch - 4.97);
        var dRingA: f32 = abs(rArch - 3.44);
        var dRingB: f32 = abs(rArch - 1.78);
        var dRingC: f32 = abs(rArch - 4.62);
        var dHubRing: f32 = abs(rArch - 0.72);
        band = max(band, barCoverage(dOuter, 0.085, footprint));
        band = max(band, barCoverage(dRingA, 0.044, footprint));
        band = max(band, barCoverage(dRingB, 0.036, footprint));
        band = max(band, 1.0 - smoothstep(0.40, 0.44 + footprint, rArch));
        var majorSpoke: f32 = rArch * majorAng;
        var minorSpoke: f32 = rArch * minorAng;
        if (rArch >= 0.40) {
            band = max(band, barCoverage(majorSpoke, 0.032, footprint));
            line = max(line, barCoverage(dHubRing, 0.022, footprint));
        }
        if (rArch >= 1.78) {
            line = max(line, barCoverage(minorSpoke, 0.018, footprint));
        }
        line = max(line, barCoverage(dRingC, 0.022, footprint));
        var ringAng: f32 = abs(fract(ang / 0.13089969) - 0.5) * 0.13089969;
        var eyelet: f32 = length(vec2f(rArch - 4.79, ringAng * 4.79)) - 0.112;
        line = max(line, barCoverage(eyelet, 0.015, footprint));
        mullDist = min(min(dRingA, dRingB), min(majorSpoke, minorSpoke));
    } else {
        band = max(band, barCoverage(ax - 4.98, 0.075, footprint));
        band = max(band, barCoverage(ax - 3.39, 0.062, footprint));
        band = max(band, barCoverage(ax - 1.65, 0.068, footprint));
        band = max(band, barCoverage(p.y - 2.68, 0.065, footprint));
        if (ax >= 1.65) {
            band = max(band, barCoverage(p.y - 1.95, 0.032, footprint));
            var vMull: f32 = abs(fract((ax - 1.65) / 0.58) - 0.5) * 0.58;
            var hMull: f32 = abs(fract((p.y - 0.605) / 0.68) - 0.5) * 0.68;
            line = max(barCoverage(vMull, 0.020, footprint), barCoverage(hMull, 0.018, footprint));
            mullDist = min(vMull, hMull);
        } else if (p.y >= 2.68) {
            var vTop: f32 = abs(fract(p.x / 0.55) - 0.5) * 0.55;
            var hTop: f32 = abs(fract((p.y - 2.68) / 0.70) - 0.5) * 0.70;
            line = max(barCoverage(vTop, 0.022, footprint), barCoverage(hTop, 0.020, footprint));
            mullDist = min(vTop, hTop);
        } else {
            band = max(band, barCoverage(ax - 1.16, 0.056, footprint));
            if (ax < 1.16) {
                band = max(band, barCoverage(ax, 0.042, footprint));
                band = max(band, barCoverage(p.y - 0.92, 0.044, footprint));
                band = max(band, barCoverage(p.y - 0.08, 0.065, footprint));
                if (p.y < 0.92) {
                    var panelX: f32 = abs(ax - 0.58);
                    var panelY: f32 = abs(p.y - 0.50);
                    var recess: f32 = max(barCoverage(panelX - 0.36, 0.018, footprint), barCoverage(panelY - 0.28, 0.018, footprint));
                    var inset: f32 = (1.0 - smoothstep(0.35, 0.38, panelX)) * (1.0 - smoothstep(0.27, 0.30, panelY));
                    var wainscot: vec3f = ironCol * (0.78 + 0.24 * inset) + vec3f(0.045, 0.072, 0.088) * recess;
                    return mix(wainscot, ironCol * 1.12, band);
                }
                var dMullX: f32 = abs(fract(ax / 0.58) - 0.5) * 0.58;
                var dMullY: f32 = abs(fract((p.y - 0.92) / 0.585) - 0.5) * 0.585;
                line = max(barCoverage(dMullX, 0.018, footprint), barCoverage(dMullY, 0.016, footprint));
                mullDist = min(dMullX, dMullY);
            } else {
                band = max(band, barCoverage(p.y - 0.92, 0.036, footprint));
                if (p.y < 0.92) {
                    return mix(ironCol * 0.86, ironCol * 1.12, band);
                }
                var sMullY: f32 = abs(fract((p.y - 0.92) / 0.585) - 0.5) * 0.585;
                line = barCoverage(sMullY, 0.018, footprint);
                mullDist = min(abs(ax - 1.405), sMullY);
            }
        }
    }

    var cover: f32 = 1.0 - (1.0 - band) * (1.0 - line);
    var rivet: f32 = band * 0.14 * bell((fract((ax + p.y) * 4.5) - 0.5) * 13.0);
    var iron: vec3f = ironCol + vec3f(0.08, 0.16, 0.20) * rivet;
    if (ax < 0.16 && abs(p.y - 1.08) < 0.11) {
        var handle: f32 = bell(length(vec2f(ax - 0.105, (p.y - 1.08) * 0.45)) * 28.0);
        iron += vec3f(0.46, 0.32, 0.14) * handle * (0.35 + 0.65 * sat(lLit.r));
        cover = max(cover, smoothstep(0.35, 0.75, handle));
    }
    if (cover >= 1.0) { return iron; }

    var elev: f32 = sat((p.y - 0.4) / 8.8);
    var skyLow: vec3f = vec3f(0.285, 0.495, 0.715);
    var skyMid: vec3f = vec3f(0.174, 0.365, 0.612);
    var skyZenith: vec3f = vec3f(0.162, 0.328, 0.560);
    var cloudMix: vec3f = mix(mix(skyLow, skyMid, smoothstep(0.0, 0.52, elev)), skyZenith, smoothstep(0.42, 1.0, elev));
    var cl: f32 = fbm4(vec2f(p.x * 0.31 + 0.16 * cos(t) + 7.4, p.y * 0.28 + 0.14 * sin(t) - 3.1));
    var outside: vec3f = cloudMix * (0.76 + 0.58 * cl);

    var trees: f32 = 2.75 + 2.15 * fbm4(vec2f(p.x * 0.42 + 11.7, 5.1)) + 0.68 * fbm4(p.xy * 2.4 + vec2f(9.3, 1.7));
    if (p.y < trees) {
        var tm: f32 = smoothstep(0.0, 0.75, trees - p.y);
        var foliage: f32 = noise2(p.xy * 5.8 + vec2f(13.4, 2.1));
        var woods: vec3f = vec3f(0.032, 0.084, 0.126) * (0.64 + 0.68 * foliage);
        outside = mix(outside, woods, tm * 0.82);
    }

    var rAmp: f32 = 0.32 + 1.04 * uniforms.rain;
    var gUV: vec2f = vec2f(p.x * 7.5 + 19.0, p.y * 4.4);
    var colId: f32 = hashCell(vec2i(vec2f(floor(gUV.x), 29.0)));
    var dropY: f32 = fract(gUV.y * 0.55 + fract(uniforms.time) * 2.0 + colId * 7.0);
    var dropX: f32 = fract(gUV.x) - 0.5 - 0.14 * sin(gUV.y * 4.2 + colId * 19.0);
    var head: f32 = exp(-sq(dropX * 14.0) - sq((dropY - 0.16) * 20.0));
    var trail: f32 = exp(-sq(dropX * 20.0)) * smoothstep(0.14, 0.22, dropY) * (1.0 - smoothstep(0.22, 0.88, dropY)) * 0.38;
    var microBead: f32 = smoothstep(0.64, 0.90, noise2(gUV * vec2f(6.5, 5.5) + vec2f(0.25 * sin(t), 0.18 * cos(t))));
    var wetGlass: f32 = sat((head + trail + microBead * 0.34) * rAmp);

    var paneFog: f32 = (1.0 - smoothstep(0.02, 0.24, mullDist)) * (0.24 + 0.48 * uniforms.humidity);
    var glassCloud: f32 = fbm4(p.xy * vec2f(2.6, 1.6) + vec2f(4.1, 2.3));
    var warmRefl: vec3f = lLit * (0.025 + 0.095 * wetGlass + 0.070 * paneFog) * (1.0 - smoothstep(3.8, 6.2, p.y));
    var rainGlint: vec3f = (vec3f(0.42, 0.59, 0.84) * 0.30 + lLit * 0.20) * (head * 0.52 + trail * 0.23 + microBead * 0.053) * rAmp;

    var col: vec3f = mix(outside, outside * 0.84 + vec3f(0.075, 0.165, 0.255), paneFog * 0.45);
    col *= 0.84 + 0.28 * glassCloud;
    col += warmRefl + rainGlint;
    var runs: f32 = noise2(vec2f(p.x * 11.2, p.y * 1.74 + sin(t)));
    var beads: f32 = noise2(vec2f(p.x * 29.0, p.y * 31.7 + 0.18 * cos(t)));
    var streak: f32 = (0.115 * (runs - 0.5) + 0.24 * (beads - 0.5)) * rAmp;
    col *= 1.0 + streak;
    col += (vec3f(0.058, 0.088, 0.128) + lLit * 0.14) * bell((beads - 0.84) * 27.0) * rAmp;
    return mix(col, iron, cover);
}

fn lantern(eye: vec3f, ray: vec3f, center: vec3f, best: vec4f) -> vec4f {
    var tMax: f32 = best.x;
    var ro: vec3f = eye - center;

    var b: f32 = dot(ro, ray);
    var c: f32 = dot(ro, ro) - 0.261;
    var disc: f32 = b * b - c;
    if (disc < 0.0) { return best; }
    var tNear: f32 = -b - sqrt(disc);
    if (tNear >= tMax || (-b + sqrt(disc)) <= 0.05) { return best; }

    var t0: f32 = 0.05;
    var t1: f32 = tMax;
    var nNear: vec3f = vec3f(0.0, 1.0, 0.0);

    for (var k: i32 = 0; k < 2; k++) {
        var s: f32 = mix(-1.0, 1.0, f32(k));
        var planeD: f32 = mix(0.24, 0.471, f32(k));
        var num: f32 = planeD - s * ro.y;
        var den: f32 = s * ray.y;
        if (abs(den) < 0.00001) {
            if (num < 0.0) { return best; }
        } else {
            var t: f32 = num / den;
            if (den > 0.0) {
                t1 = min(t1, t);
            } else if (t > t0) {
                t0 = t;
                nNear = vec3f(0.0, s, 0.0);
            }
        }
    }

    // The cap shares the eaves with the splayed glazed panels.
    for (var i: i32 = 0; i < 12; i++) {
        var kTilt: f32 = -0.22;
        var kInvLen: f32 = 0.976645;
        var extent: f32 = 0.168;
        if (i >= 6) {
            kTilt = 0.91;
            kInvLen = 0.739605;
            extent = 0.4505;
        }
        var ang: f32 = f32(i%6) * 1.04719755 + 0.52359878;
        var pn: vec3f = vec3f(cos(ang), kTilt, sin(ang)) * kInvLen;
        var pd: f32 = extent * kInvLen;
        var num: f32 = pd - dot(pn, ro);
        var den: f32 = dot(pn, ray);
        if (abs(den) < 0.00001) {
            if (num < 0.0) { return best; }
        } else {
            var t: f32 = num / den;
            if (den > 0.0) {
                t1 = min(t1, t);
            } else if (t > t0) {
                t0 = t;
                nNear = pn;
            }
        }
    }
    if (t0 >= t1 || t0 >= tMax) { return best; }

    var hp: vec3f = ro + ray * t0;

    var angH: f32 = atan2(hp.z,hp.x+0.000001);
    var sector: f32 = abs(fract((angH + 3.14159265) / 1.04719755) - 0.5);
    var isIron: bool = (hp.y > 0.166) || (hp.y < -0.200) || (sector > 0.401 || abs(hp.y+0.086) < 0.012);
    if (isIron) {
        var trim: f32 = bell(48.0*(hp.y-0.24))+bell(89.0*(hp.y-0.18))+bell(44.0*(hp.y+0.217));
        return vec4f(t0,7.0,abs(dot(ray,nNear)),trim);
    }

    var toCore: vec3f = -hp + vec3f(0.0, 0.01, 0.0);
    var perpD: f32 = length(toCore - ray * dot(toCore, ray));
    var coreGlow: f32 = exp(-perpD * perpD * 198.0) * 0.934 + exp(-hp.y * hp.y * 47.0) * 0.11;
    return vec4f(t0,8.0,coreGlow,abs(dot(ray,nNear)));
}

// Depth, material and local coordinates. The gallery overhang, wall
// and barrel are intersected in world space even on the reflected ray.
fn enclosure(origin: vec3f, ray: vec3f) -> vec4f {
    var changed: bool = rigChanged();
    var eye: vec3f = origin;
    var entry: f32 = 0.0;
    if (changed && origin.y < 0.0 && ray.y > 0.0) {
        // Start the virtual ray on the wet paving, then restore mirror depth.
        entry = -origin.y/ray.y;
        eye = vec3f(origin.x+entry*ray.x,0.0,origin.z+entry*ray.z);
    }
    var side: f32 = 2.0*step(0.0,ray.x)-1.0;
    var endZ: f32 = END_Z+fract(uniforms.time)*PERIOD_Z;
    var inv: f32 = 1.0/max(0.000001,abs(ray.x));
    var hit: vec4f = vec4f((endZ-eye.z)/rigDivide(ray.z),0.0,0.0,0.0);
    if (changed) {
        if (ray.z < 0.0) {
            hit = vec4f((eye.z-END_BACK-fract(uniforms.time)*PERIOD_Z)/max(0.00000001,-ray.z),0.0,0.0,1.0);
        } else {
            hit.x = (endZ-eye.z)/max(0.00000001,ray.z);
        }
    } else if (ray.z<=0.00001 || hit.x<=0.0) { hit.x = 30.0/max(abs(ray.z),0.00001); }
    var wall: f32 = (5.05-eye.x*side)*inv;
    var height: f32 = eye.y+ray.y*wall;
    if (wall > 0.0 && wall < hit.x && height <= 4.1) { hit = vec4f(wall,1.0,0.0,0.0); }
    // A camera above the spring line can see the barrel on a descending ray.
    if (ray.y > 0.0001 || (changed && (eye.y > 4.1 || ray.y > 0.0) && dot(ray.xy,ray.xy) > 1e-14)) {
        var start: vec2f = eye.xy-vec2f(0.0,4.1);
        var a: f32 = dot(ray.xy,ray.xy);
        var b: f32 = dot(start,ray.xy);
        var c: f32 = dot(start,start)-sq(5.05);
        var d: f32 = (-b+sqrt(max(0.0,b*b-a*c)))/a;
        var p: vec3f = eye+ray*d;
        if (p.y >= 4.1 && d>0.0 && d < hit.x) { hit = vec4f(d,1.0,1.0,0.0); }
    }
    if (ray.y > 0.0001 || (changed && abs(ray.y) > 0.0000001)) {
        var deck: f32 = (4.06-eye.y)/ray.y;
        if (deck > 0.0 && deck < hit.x) {
            var q: vec3f = eye+ray*deck;
            var x: f32 = abs(q.x);
            var z: f32 = wrapMod(q.z,BAY_Z);
            var beam: f32 = min(min(abs(x-3.48),abs(x-4.31)),min(z,BAY_Z-z));
            if (x >= 3.386 && beam < 0.071) {
                hit = vec4f(deck,2.0,1.0,0.0);
            }
        }
    }

    var post: f32 = (3.399-side*eye.x)*inv;
    if (post > 0.0 && post < hit.x) {
        var p: vec3f = eye+ray*post;
        var z: f32 = wrapMod(p.z,BAY_Z);
        var rib: f32 = min(z,BAY_Z-z);
        var y: f32 = p.y-4.06;
        var baluster: f32 = abs(fract(z*5.0)-0.5);
        var rail: bool = abs(y-0.937) < 0.037 || abs(y) < 0.101 || abs(y-0.194) < 0.021;
        var pillar: bool = rib < 0.058 && y < 1.007;
        var corner: f32 = length(vec2f(rib-0.72,y+0.81));
        var scroll: f32 = length(vec2f(rib-0.207,y+0.265));
        var fret: bool = rib < 0.73 && y > -0.84 && y < 0.0 && (abs(corner-0.688) < 0.038 || abs(scroll-0.107) < 0.021);
        if (rail || pillar || fret || (baluster < 0.125+0.142*bell((y-0.51)*14.0) && y > 0.0 && y < 0.94)) {
            hit = vec4f(post,2.0,0.0,0.0);
        }
    }

    var planter: f32 = (1.62-side*eye.x)*inv;
    var py: f32 = eye.y+ray.y*planter;
    if (planter > 0.0 && planter < hit.x && py <= 0.605) { hit = vec4f(planter,3.0,0.0,0.0); }
    if (ray.y < -0.0001 || (changed && ray.y < -0.0000001)) {
        var top: f32 = (0.605-eye.y)/ray.y;
        if (top > 0.0 && top < hit.x && abs(eye.x+top*ray.x) >= 1.62) { hit = vec4f(top,3.0,1.0,0.0); }
    }
    if (entry > 0.0) { hit.x += entry; }
    return hit;
}

// Intersect a beam in coordinates centred near the ray, including
// steep rays directed down onto a planter or up to the gallery.
fn beamHit(eye: vec3f, ray: vec3f, a: vec3f, b: vec3f, radius: f32, code: f32, best: vec4f) -> vec4f {
    var ab: vec3f = b-a;
    var extent: f32 = length(ab);
    var dir: vec3f = ab/extent;
    var mid: f32 = dot(a-eye+0.5*ab,ray);
    var v: vec3f = eye+mid*ray-a;
    var h: f32 = dot(dir,v);
    var k: f32 = dot(dir,ray);
    var o: vec3f = v-h*dir;
    var d: vec3f = ray-k*dir;
    // The near cap is visible when looking into a hanging basket or
    // sighting along a rod. The opposite cap is hidden by the barrel.
    if (rigChanged() && abs(k) > 0.000001) {
        var tip: f32 = 1.0-step(0.0,k);
        var cap: f32 = (tip*extent-h)/k;
        var offset: vec3f = o+cap*d;
        if (mid+cap > 0.001 && mid+cap < best.x && dot(offset,offset) < radius*radius) {
            return vec4f(mid+cap,code,tip,abs(k));
        }
    }
    var den: f32 = dot(d,d);
    var f: f32 = dot(o,d);
    var disc: f32 = f*f-den*(dot(o,o)-radius*radius);
    if (disc < 0.0 || den < 0.0000001) { return best; }
    var t: f32 = -(f+sqrt(disc))/den;
    var s: f32 = h+t*k;
    if (s < 0.0 || s > extent || mid+t >= best.x || mid+t < 0.001) { return best; }
    return vec4f(mid+t,code,s/extent,sqrt(disc)/radius);
}

// Cull against the whole fixture, including its bracket and chain.
// Projecting a centre onto the bay plane fails for rays across the aisle.
fn fixtureVisible(delta: vec3f, reach: vec3f, invRay: vec3f, depth: f32) -> bool {
    var a: vec3f = (delta-reach)*invRay;
    var b: vec3f = (delta+reach)*invRay;
    var lo: vec3f = min(a,b);
    var hi: vec3f = max(a,b);
    return max(0.0,max(lo.x,max(lo.y,lo.z))) < min(depth,min(hi.x,min(hi.y,hi.z)));
}

fn fixtures(origin: vec3f, ray: vec3f, base: vec4f) -> vec4f {
    var changed: bool = rigChanged();
    var eye: vec3f = origin;
    var entry: f32 = 0.0;
    if (changed && origin.y < 0.0 && ray.y > 0.0) {
        // Start the virtual ray on the wet paving, then restore mirror depth.
        entry = -origin.y/ray.y;
        eye = vec3f(origin.x+entry*ray.x,0.0,origin.z+entry*ray.z);
    }
    var hit: vec4f = base;
    if (entry > 0.0) { hit.x -= entry; }
    var side: f32 = 2.0*step(0.0,ray.x)-1.0;
    var invRay: vec3f = vec3f(0.0);
    var first: f32 = floor(eye.z/BAY_Z);
    var count: i32 = 11;
    if (changed) {
        invRay = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(1e-8));
        var start: f32 = (2.1-eye.x*side)*abs(invRay.x);
        if (start >= hit.x) { return base; }
        var startY: f32 = eye.y+start*ray.y;
        if ((startY > 4.14 && ray.y >= 0.0) || (startY < 0.39 && ray.y <= 0.0)) { return base; }
        // Include a basket straddling the first bay boundary in either direction.
        first = floor((eye.z+start*ray.z-0.14*(2.0*step(0.0,ray.z)-1.0))/BAY_Z);
        count = 21;
    }
    var trunk: vec3f = apseCrown(side);
    if (hit.x*ray.z > trunk.z-eye.z-0.3) {
        var root: vec3f = vec3f(side*2.62,0.55,trunk.z);
        hit = beamHit(eye,ray,root,trunk,0.138,4.0,hit);
    }
    for (var j: i32 = 0; j < count; j++) {
        var bay: f32 = first+f32(j);
        if (ray.z < 0.0) {
            bay = first-f32(j);
            if ((bay+1.0)*BAY_Z < eye.z+hit.x*ray.z-0.14) { break; }
        } else if (bay*BAY_Z > eye.z+hit.x*ray.z+0.14) { break; }
        var cen: vec3f = lanternCenter(side,bay);
        var light: bool = false;
        if (changed) {
            light = fixtureVisible(cen+vec3f(0.27*side,0.32,0.0)-eye,vec3f(0.56,0.67,0.27),invRay,hit.x);
        } else {
            var plane: f32 = (cen.z-eye.z)/rigDivide(ray.z);
            var q: vec3f = eye+ray*plane;
            light = abs(q.x*side-2.98) < 0.57+0.269*abs(ray.x)/max(abs(ray.z),0.00001) && abs(q.y-3.51) < 0.713+0.269*abs(ray.y)/max(abs(ray.z),0.00001);
        }
        if (light) {
            hit = lantern(eye,ray,cen,hit);
            var elbow: vec3f = cen+vec3f(0.0,0.73,0.0);
            hit = beamHit(eye,ray,cen+vec3f(0.0,-0.325,0.0),elbow,0.013,7.0,hit);
            hit = beamHit(eye,ray,elbow,elbow+vec3f(0.769*side,0.151,0.0),0.025,7.0,hit);
            hit = beamHit(eye,ray,cen+vec3f(0.0,0.423,0.0),cen+vec3f(0.0,0.546,0.0),0.035,7.0,hit);
            hit = beamHit(eye,ray,cen+vec3f(0.0,-0.289,0.0),cen+vec3f(0.0,-0.22,0.0),0.047,7.0,hit);
            var strut: vec3f = cen+vec3f(0.719*side,0.19,0.0);
            hit = beamHit(eye,ray,strut,strut+vec3f(0.0,0.73,0.0),0.027,7.0,hit);
            var last: vec3f = elbow+vec3f(0.148*side,0.032,0.0);
            for (var u: i32 = 1; u <= 5; u++) {
                var ang: f32 = 0.314159*f32(u);
                var next: vec3f = strut+vec3f(-0.571*side*(1.0-sin(ang)),0.572*cos(ang),0.0);
                hit = beamHit(eye,ray,last,next,0.019,7.0,hit);
                last = next;
            }
        }
        var point: vec3f = palmCrown(side,wrapMod(bay,3.0));
        var crown: vec3f = vec3f(side*point.x,point.y,bay*BAY_Z+point.z);
        var palm: bool = false;
        var sockets: bool = false;
        if (changed) {
            var halfStem: f32 = 0.5*(crown.y-0.51);
            palm = fixtureVisible(crown+vec3f(0.11*side,-halfStem,0.0)-eye,vec3f(0.33,halfStem+0.22,0.23),invRay,hit.x);
            sockets = palm && fixtureVisible(crown+vec3f(0.08*side,-0.04,0.0)-eye,vec3f(0.3,0.25,0.23),invRay,hit.x);
        } else {
            var cp: vec3f = eye+ray*((crown.z-eye.z)/rigDivide(ray.z));
            palm = abs(cp.x-crown.x) < 0.49+0.26*abs(ray.x)/max(abs(ray.z),0.00001) && cp.y < crown.y+0.22+0.26*abs(ray.y)/max(abs(ray.z),0.00001);
            sockets = abs(cp.x-crown.x) < 0.25+0.26*abs(ray.x)/max(abs(ray.z),0.00001) && cp.y > crown.y-0.38-0.26*abs(ray.y)/max(abs(ray.z),0.00001);
        }
        if (palm) {
            var foot: vec3f = crown+vec3f(0.27*side,0.51-crown.y,0.053);
            hit = beamHit(eye,ray,foot,crown,0.091,4.0,hit);
            if (sockets) {
                // Old petiole bases radiate around the growing tip.
                for (var k: i32 = 0; k < 14; k++) {
                    var f: f32 = f32(k);
                    var phase: f32 = f*2.399963+point.y;
                    var z: f32 = 0.032+0.21*f/14.0;
                    var socket: vec3f = crown+normalize(foot-crown)*z;
                    var end: vec3f = socket+vec3f(0.141*cos(phase),0.16-z*0.43,0.141*sin(phase));
                    hit = beamHit(eye,ray,socket,end,0.026,4.0,hit);
                }
            }
        }
        var pot: vec3f = vec3f(3.12*side,2.929,bay*BAY_Z+3.04);
        var basket: bool = false;
        if (changed) {
            basket = fixtureVisible(pot+vec3f(0.065*side,0.488,0.0)-eye,vec3f(0.271,0.70,0.184),invRay,hit.x);
        } else {
            var pp: vec3f = eye+ray*((pot.z-eye.z)/rigDivide(ray.z));
            basket = abs(pp.x*side-3.12) < 0.74 && abs(pp.y-3.33) < 1.133;
        }
        if (basket) {
            hit = beamHit(eye,ray,pot-vec3f(0.0,0.184,0.0),pot,0.18,5.0,hit);
            for (var k: i32 = 0; k < 3; k++) {
                var phi: f32 = TAU*f32(k)/3.0;
                var basePoint: vec3f = pot+vec3f(0.17*cos(phi),-0.028,0.17*sin(phi));
                hit = beamHit(eye,ray,basePoint,pot+vec3f(0.31*side,1.162,0.0),0.008,7.0,hit);
            }
        }
    }
    if (entry > 0.0) { hit.x += entry; }
    return hit;
}
fn castIron(p: vec3f, n: vec3f, t: f32, gloss: f32) -> vec3f {
    var spot: f32 = noise2Z(vec2f(24.0*(p.y+0.38*p.x),p.z*(240.0/PERIOD_Z)),240.0);
    var metal: vec3f = mix(vec3f(0.014,0.022,0.023),vec3f(0.041,0.068,0.062),spot);
    return metal*1.31*(vec3f(0.22,0.36,0.48)+0.72*lampLight(p,n,t))*(0.54+1.94*gloss);
}
// Integrate the open fraction across the projected footprint. The
// glass beyond the grating can stay visible through subpixel slots.
fn slotRun(x: f32) -> f32 {
    return floor(x)*0.214+min(0.214,fract(x));
}
fn slotCover(center: f32, width: f32) -> f32 {
    var a: f32 = center-0.5*width;
    return sat((slotRun(a+width)-slotRun(a))/width);
}

fn surfaceLight(eye: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    var p: vec3f = eye+ray*hit.x;
    if (hit.y < 0.5) {
        if (hit.w>0.5) { return shadeRearWall(p,hit.x); }
        return shadeEndWall(p,hit.x);
    }
    var wallN: vec3f = vec3f(-sign(p.x),0.0,0.0);
    if (hit.y < 1.5) {
        var arc: f32 = p.y;
        var n: vec3f = wallN;
        if (hit.z > 0.5) {
            n = normalize(vec3f(-p.x,4.1-p.y,0.0));
            arc = 4.1+5.05*atan2(p.y-4.1,abs(p.x));
        }
        var pane: vec3f = shadeGlassAndMullions(p,ray,n,arc,p.z,t,hit.x);
        return pane;
    }
    if (hit.y < 2.5) {
        var n: vec3f = mix(wallN,vec3f(0.0,-sign(ray.y),0.0),hit.z);
        var bead: f32 = bell(17.0*(fract(p.z*5.0)-0.41));
        return castIron(p,n,t,0.13+bead);
    }
    if (hit.y < 3.5) {
        var x: f32 = abs(p.x);
        var id: f32 = wrapMod(p.z,1.6);
        var post: f32 = min(id,1.6-id);
        var edge: f32 = min(post,min(p.y,0.598-p.y));
        if (hit.z > 0.5 && x > 1.743) {
            var moss: f32 = fbm4Z(vec2f(12.0*x,p.z*(127.0/PERIOD_Z)),127.0);
            return vec3f(0.021,0.053,0.014)*sq(moss)*(0.52+0.21*lampLight(p,vec3f(0.0,1.0,0.0),t).r);
        }
        if (hit.z > 0.5 || edge < 0.042 || abs(p.y-0.435) < 0.016) {
            var bead: f32 = bell((edge-0.036)*182.0);
            return castIron(p,wallN,t,bead+0.43*hit.z);
        }
        var tile: vec2f = vec2f(p.y*9.1,p.z*(40.0/PERIOD_Z));
        tile = tile+vec2f(0.0,0.5*floor(tile.x));
        var cell: vec2f = abs(fract(tile)-vec2f(0.5));
        var mortar: f32 = smoothstep(0.417,0.49,max(cell.x,cell.y));
        var rough: f32 = noise2Z(tile*9.0,360.0);
        var tone: f32 = hashCell(vec2i(vec2f(floor(tile.x),wrapMod(floor(tile.y),40.0))));
        var stain: f32 = fbm4Z(vec2f(p.y*6.2,p.z*(13.0/PERIOD_Z)),13.0);
        var clay: vec3f = mix(vec3f(0.105,0.068,0.046),vec3f(0.417,0.269,0.136),tone);
        var wet: vec3f = mix(clay,vec3f(0.092,0.089,0.071),mortar)*(0.66+0.74*rough);
        wet = mix(wet,vec3f(0.033,0.068,0.027)*rough,smoothstep(0.54,0.86,stain));
        return wet*(1.0-0.47*skyCover(p,t))*(vec3f(0.379,0.481,0.51)+1.49*lampLight(p,wallN,t))*(1.0-0.41*smoothstep(0.31,0.57,p.y));
    }
    if (hit.y < 4.5) {
        var uv: vec2f = vec2f(8.0*p.x,wrapMod(p.z,PERIOD_Z)*(74.0/PERIOD_Z));
        var grain: f32 = noise2Z(9.0*uv+vec2f(2.0*p.y),666.0);
        var scar: f32 = hit.z*15.31+0.321*grain;
        var twist: f32 = uv.x*0.91-sign(p.x)*uv.y;
        var scales: vec2f = fract(vec2f(scar+twist,scar-twist));
        var line: f32 = min(scales.x,scales.y);
        var recess: f32 = smoothstep(0.0,0.24,line);
        var bark: f32 = (0.157+0.94*recess+0.62*bell((line-0.787)*11.0))*(0.27+1.22*grain);
        var husk: vec3f = mix(vec3f(0.076,0.042,0.019),vec3f(0.225,0.137,0.077),sat(hit.z*0.91+grain*0.29));
        return husk*bark*(0.29+0.89*hit.w)*(vec3f(0.19,0.25,0.324)+0.56*lampLight(p,wallN,t));
    }
    if (hit.y < 5.5) {
        var wicker: f32 = cos(hit.z*78.0+1.2*cos(p.z*(614.0*TAU/PERIOD_Z)));
        return vec3f(0.081,0.037,0.012)*(0.71+0.37*wicker)*hit.w;
    }
    if (hit.y < 7.5) {
        return castIron(p,wallN,t,0.17+0.28*hit.w)+vec3f(0.018,0.010,0.004)*sat(hit.w)*uniforms.lanterns;
    }
    var flame: f32 = hit.z;
    var pane: vec3f = mix(vec3f(0.59,0.287,0.089),vec3f(4.1,2.39,0.974),sat(flame));
    return pane*(0.38+0.71*hit.w)*wick(floor(p.z/BAY_Z),t);
}
// A ripple changes direction at the wet slab. The negative-depth ray
// starts below the floor, reaching that same point after the direct leg.
fn architecture(eye: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    var behind: vec3f = surfaceLight(eye,ray,hit,t);
    if (abs(ray.y)<=0.0001) { return behind; }
    if (!rigChanged() && (hit.y<0.5 || hit.y>=1.5 || ray.y<0.0 || eye.y+ray.y*hit.x<=4.06)) { return behind; }
    var deck: f32 = (4.06-eye.y)/ray.y;
    if (deck<=0.0 || deck>=hit.x) { return behind; }
    var q: vec3f = eye+ray*deck;
    if (abs(q.x)<3.386) { return behind; }
    var rates: vec2f = vec2f(8.0,21.0/BAY_Z);
    var cell: vec2f = vec2f(q.x,wrapMod(q.z,BAY_Z))*rates+vec2f(0.107);
    var footprint: f32 = deck*rigFov()/(0.914*min(uniforms.resolution.y,1.24*uniforms.resolution.x));
    var reach: vec2f = ray.xz/ray.y;
    var size: vec2f = rates*footprint*vec2f(sqrt(1.0+sq(reach.x)),sqrt(1.0+sq(reach.y)));
    var openArea: f32 = slotCover(cell.x,max(0.02,size.x))*slotCover(cell.y,max(0.02,size.y));
    var grate: vec3f = castIron(q,vec3f(0.0,-sign(ray.y),0.0),t,0.11);
    return mix(grate,behind,openArea);
}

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

// The wet paving uses the same shell and lamps seen from below.
// A negative distance distinguishes the mirror from the direct path.
fn housing(eye: vec3f, ray: vec3f, t: f32) -> vec4f {
    var floorT: f32 = eye.y/max(0.000001,-ray.y);
    var p: vec3f = eye+ray*floorT;
    var start: vec3f = eye;
    var dir: vec3f = ray;
    var branch: f32 = 1.0;
    var phaseZ: f32 = PERIOD_Z*fract(uniforms.time);
    if (ray.y < -0.000001 && p.z > END_BACK+phaseZ && p.z < END_Z+phaseZ && abs(p.x)<1.62) {
        dir = floorBounce(p,ray,t);
        start = mirrorStart(eye,ray,p,dir,floorT);
        branch = -1.0;
    }
    var hit: vec4f = fixtures(start,dir,enclosure(start,dir));
    return vec4f(architecture(start,dir,hit,t),branch*hit.x);
}
fn draw(uv: vec2f) -> vec4f {
    var t: f32 = TAU*fract(uniforms.time);
    var eye: vec3f = camera(t);
    var ray: vec3f = viewRay(uv,t);
    return housing(eye,ray,t);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
