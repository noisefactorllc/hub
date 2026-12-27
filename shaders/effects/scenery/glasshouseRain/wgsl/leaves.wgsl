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
@group(0) @binding(2) var gardenTex: texture_2d<f32>;
@group(0) @binding(3) var coverageTex: texture_2d<f32>;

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
fn bell(x: f32) -> f32 { return exp(-x*x); }

fn apseCrown(side: f32) -> vec3f {
    return vec3f(2.311*side,2.89-0.31*side,END_Z+PERIOD_Z*fract(uniforms.time)-1.61+0.28*side);
}

fn palmCrown(side: f32, b: f32) -> vec3f {
    var grove: f32 = hashCell(vec2i(vec2f(311.0,b+19.0*side)));
    var high: f32 = sin(2.094395*b+1.32*side);
    return vec3f(2.86+0.26*high,1.43-0.61*high,2.21+0.78*cos(2.094395*b+2.78*grove+side*1.76));
}

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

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

// Project the side of the aisle onto the camera and mirrored camera.
// Ratio space stays continuous at the front of the bed.
fn projectGarden(p: vec3f, eye: vec3f) -> vec3f {
    var x: f32 = max(0.001,abs(p.x-eye.x));
    var z: f32 = abs(p.z-eye.z);
    var y: vec2f = vec2f(p.y-eye.y,p.y+eye.y);
    return vec3f(z/(4.0*x+z),vec2f(0.5)+0.5*y/(vec2f(2.0*x)+abs(y)));
}
fn projectRay(ray: vec3f) -> vec2f {
    var x: f32 = max(0.000001,abs(ray.x));
    return vec2f(abs(ray.z)/(4.0*x+abs(ray.z)),0.5+0.5*ray.y/(2.0*x+abs(ray.y)));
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
// The midrib arches along u and the edges curl across v. Solve both
// intersections so a hole in the near lobe can reveal the far one.
fn leafHit(eye: vec3f, ray: vec3f, ix: i32, row: i32, limit: f32) -> vec4f {
    var root: vec4f = textureLoad(gardenTex,vec2i(ix,row),0);
    var axis: vec4f = textureLoad(gardenTex,vec2i(ix,row+1),0);
    var span: vec4f = textureLoad(gardenTex,vec2i(ix,row+2),0);
    var normal: vec4f = textureLoad(gardenTex,vec2i(ix,row+3),0);
    var mid: f32 = dot(root.xyz-eye+0.5*axis.xyz*root.w,ray);
    var offset: vec3f = (eye-root.xyz)+mid*ray;
    var uv: vec2f = vec2f(dot(offset,axis.xyz)/root.w,dot(offset,span.xyz)/span.w);
    var dv: vec2f = vec2f(dot(ray,axis.xyz)/root.w,dot(ray,span.xyz)/span.w);
    var sag: f32 = axis.w*4.0;
    var curl: f32 = span.w*0.147;
    var a: f32 = sag*sq(dv.x)+curl*sq(dv.y);
    var b: f32 = dot(ray,normal.xyz)+sag*(2.0*uv.x-1.0)*dv.x+2.0*curl*uv.y*dv.y;
    var c: f32 = dot(offset,normal.xyz)+sag*uv.x*(uv.x-1.0)+curl*sq(uv.y);
    var det: f32 = b*b-4.0*a*c;
    var best: vec4f = vec4f(limit,-1.0,0.0,0.0);
    if (det <= 0.0) { return best; }
    var q: f32 = -0.5*(b+(2.0*step(0.0,b)-1.0)*sqrt(det));
    var r0: f32 = c/q;
    var r1: f32 = q/max(0.000000001,a);
    for (var j: i32 = 0; j < 2; j++) {
        var rootT: f32 = min(r0,r1);
        if (j > 0) { rootT = max(r0,r1); }
        var t: f32 = mid+rootT;
        if (t <= 0.001 || t >= limit) { continue; }
        if (eye.y < 0.0 && rigChanged() && eye.y+t*ray.y <= 0.0) { continue; }
        var st: vec2f = uv+rootT*dv;
        if (botanical(normal.w,st.x,st.y).x < 0.5) { continue; }
        return vec4f(t,f32(row*96+ix),st);
    }
    return best;
}

fn closestLeaf(eye: vec3f, ray: vec3f, groupId: i32, wide: vec4f, high: vec4f, prior: vec4f) -> vec4f {
    var best: vec4f = prior;
    for (var i: i32 = 0; i < 4; i++) {
        var bits: u32 = u32(wide[i]) & u32(high[i]);
        for (var k: i32 = 0; k < 24; k++) {
            if (bits == 0u) { break; }
            var next: u32 = bits & (bits-1u);
            var bit: u32 = bits ^ next;
            var index: i32 = i32(bitcast<u32>(f32(bit)) >> 23u)-127;
            bits = next;
            var hit: vec4f = leafHit(eye,ray,24*i+index,groupId*4,best.x);
            if (hit.x < best.x) { best = hit; }
        }
    }
    return best;
}

fn leafGroup(eye: vec3f, ray: vec3f, bin: vec2i, heightRow: i32, groupId: i32, prior: vec4f) -> vec4f {
    var wide: vec4f = textureLoad(coverageTex,vec2i(bin.x,5*groupId),0);
    var high: vec4f = textureLoad(coverageTex,vec2i(bin.y,5*groupId+heightRow),0);
    return closestLeaf(eye,ray,groupId,wide,high,prior);
}

fn foliage(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    var best: vec4f = vec4f(limit,-1.0,0.0,0.0);
    var moved: bool = rigChanged();
    if (!moved && abs(eye.x+ray.x*limit) < 0.43 && abs(eye.x)<0.43) { return best; }
    var side: i32 = i32(step(0.0,ray.x));
    var heightRow: i32 = 1+i32(step(eye.y,0.0));
    var bin: vec2i = clamp(vec2i(projectRay(ray)*384.0),vec2i(0),vec2i(383));
    var here: f32 = floor(eye.z/BAY_Z);
    var anchor: f32 = floor(authoredEye(TAU*fract(uniforms.time)).z/BAY_Z);
    var center: i32 = 11+i32(here-anchor);
    var baseZ: f32 = (here-1.0)*BAY_Z-eye.z;
    var strideZ: i32 = 1;
    if (ray.z < 0.0) { strideZ = -1; }
    // A translated eye may look through its own bed before crossing the aisle.
    for (var passId: i32 = 0; passId < 2; passId++) {
        if (passId > 0) {
            if (!moved || (2.0*f32(side)-1.0)*eye.x >= 0.0) { break; }
            side = 1-side;
        }
        var signX: f32 = 2.0*f32(side)-1.0;
        if (moved && max(signX*eye.x,signX*(eye.x+ray.x*best.x)) <= 0.0) { continue; }
        for (var k: i32 = 0; k < 23; k++) {
            var offsetZ: i32 = (k-1)*strideZ;
            var j: i32 = center+offsetZ;
            if (j < 0 || j >= 23 || (!moved && k >= 12)) { break; }
            var z: f32 = baseZ+f32(offsetZ+1)*BAY_Z;
            if (z-2.6 > best.x*max(ray.z,0.0) || z+BAY_Z+2.6 < best.x*min(ray.z,0.0)) { continue; }
            if (!moved && ray.z>0.0 && abs(eye.x*ray.z+ray.x*(z+BAY_Z+2.6)) < 0.43*ray.z) { continue; }
            best = leafGroup(eye,ray,bin,heightRow,j*2+side,best);
        }
        if (best.x*ray.z > END_Z+PERIOD_Z*fract(uniforms.time)-eye.z-4.11) {
            best = leafGroup(eye,ray,bin,heightRow,46+side,best);
        }
    }
    return best;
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

fn chooseLeaf(eye: vec3f, ray: vec3f, distanceToWall: f32, t: f32) -> vec4f {
    if (distanceToWall > 0.0) { return foliage(eye,ray,distanceToWall); }
    var floorT: f32 = eye.y/(-ray.y);
    var p: vec3f = eye+floorT*ray;
    var nearLeaf: vec4f = foliage(eye,ray,floorT);
    if (nearLeaf.y >= 0.0) { return nearLeaf; }
    var bounce: vec3f = floorBounce(p,ray,t);
    var mirrorEye: vec3f = mirrorStart(eye,ray,p,bounce,floorT);
    var leaf: vec4f = foliage(mirrorEye,bounce,-distanceToWall);
    return vec4f(-leaf.x,leaf.yzw);
}
fn draw(uv: vec2f) -> vec4f {
    var t: f32 = TAU*fract(uniforms.time);
    var eye: vec3f = camera(t);
    var ray: vec3f = viewRay(uv,t);
    var dims: vec2i = vec2i(textureDimensions(houseTex,0));
    var i: vec2i = clamp(vec2i(uv*vec2f(dims)),vec2i(0),dims-vec2i(1));
    var scene: vec4f = textureLoad(houseTex,i,0);
    return chooseLeaf(eye,ray,scene.w,t);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
