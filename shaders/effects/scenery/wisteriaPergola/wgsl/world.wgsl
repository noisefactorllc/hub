// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    blossom: f32,
    sunbeams: f32,
    breeze: f32,
    moss: f32,
    petals: f32,
    drift: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var gardenTex: texture_2d<f32>;
@group(0) @binding(2) var bedTex: texture_2d<f32>;
@group(0) @binding(3) var sprigsTex: texture_2d<f32>;
@group(0) @binding(4) var latticeTex: texture_2d<f32>;
@group(0) @binding(5) var occlusionTex: texture_2d<f32>;
@group(0) @binding(6) var lightTex: texture_2d<f32>;
@group(0) @binding(7) var softTex: texture_2d<f32>;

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

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn residue(x: f32, p: f32) -> f32 { return x-p*floor(x/p); }
// Only integral row names come through here. Division followed by
// fract can round a row down by one after the walk wraps.

@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;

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


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
fn vineView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn walk() -> f32 {
    if (!rigChanged()) { return 24.0*fract(uniforms.travel); }
    var advance: f32 = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5).z;
    return 24.0*fract(uniforms.travel+advance/24.0);
}

fn bendX(z: f32) -> f32 {
    var a: f32 = z*0.2617993878;
    return 1.117*sin(a)-0.351*cos(2.0*a+0.45);
}

fn shotOrigin() -> vec3f {
    var t: f32 = clockPhase();
    return vec3f(bendX(walk())+0.72*(uniforms.drift-0.5)+0.055*sin(t),1.48+0.032*cos(2.0*t),0.0);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    var spine: f32 = bendX(walk());
    var lateral: f32 = eye.x-spine;
    var reach: f32 = 0.82+0.77*smoothstep(4.0,5.9,eye.y);
    var edge: f32 = max(0.0,abs(lateral)-0.62);
    eye.x = spine+sign(lateral)*(min(0.62,abs(lateral))+edge*reach/(reach+edge));
    eye.y = clamp(eye.y+1.18*smoothstep(2.31,3.89,eye.y),0.4,10.0);
    eye.z = 0.0;
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var eye: vec3f = shotOrigin();
    var aim: vec3f = vec3f(bendX(walk()+10.0)+0.2*(eye.x-bendX(walk())),1.54,11.5);
    var fwd: vec3f = normalize(aim-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var localRay: vec3f = normalize(0.82*fwd+film.x*right+film.y*cross(fwd,right));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn sun() -> vec3f { return normalize(vec3f(0.883,1.0,0.937)); }

fn field(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    var y: f32 = i.y-period*floor(i.y/period);
    var z: f32 = y+1.0;
    if (z>=period) { z=0.0; }
    return mix(mix(hashCell(vec2i(vec2f(i.x,y))),hashCell(vec2i(vec2f(i.x+1.0,y))),f.x),
               mix(hashCell(vec2i(vec2f(i.x,z))),hashCell(vec2i(vec2f(i.x+1.0,z))),f.x),f.y);
}
fn periodic(p: vec2f, freq: f32) -> f32 { return field(p*freq,24.0*freq); }

fn filterbed(uv: vec2f) -> vec4f {
    var q: vec2f = uv*vec2f(512.0,768.0)-vec2f(0.5);
    var col: f32 = q.x-255.5;
    var wing: f32 = max(0.0,abs(col)-319.5);
    if (wing>0.0) {
        q.x = 255.5+sign(col)*(319.5+2.0*wing/(1.0+sqrt(1.0+0.112*wing)));
    }
    q.x = clamp(q.x,-256.0,766.999);
    var a: vec2i = vec2i(floor(q))+vec2i(256,0);
    var f: vec2f = fract(q);
    var y: i32 = a.y;
    var z: i32 = a.y+1;
    if (y<0) { y=767; }
    if (z>=768) { z=0; }
    var l: vec4f = textureLoad(bedTex,vec2i(a.x,y),0);
    var r: vec4f = textureLoad(bedTex,vec2i(a.x+1,y),0);
    var s: vec4f = textureLoad(bedTex,vec2i(a.x,z),0);
    var t: vec4f = textureLoad(bedTex,vec2i(a.x+1,z),0);
    return mix(mix(l,r,f.x),mix(s,t,f.x),f.y);
}
fn underfoot(xz: vec2f) -> vec4f {
    var st: vec2f = vec2f(clamp(xz.x/16.0+0.5,0.0011,0.9989),fract(xz.y/24.0));
    var u: f32 = xz.x/16.0+0.5;
    if (u==st.x) { return filterbed(st); }
    var live: f32 = vineView();
    if (live<=0.0) { return filterbed(st); }
    var earth: vec4f = filterbed(vec2f(u,st.y));
    if (live>=1.0) { return earth; }
    return mix(filterbed(st),earth,live);
}

fn filtersoft(uv: vec2f) -> vec4f {
    var q: vec2f = uv*vec2f(512.0,160.0)-vec2f(0.5);
    var a: vec2i = vec2i(floor(q));
    var f: vec2f = fract(q);
    var y: i32 = a.y;
    var z: i32 = a.y+1;

    var l: vec4f = textureLoad(softTex,vec2i(a.x,y),0);
    var r: vec4f = textureLoad(softTex,vec2i(a.x+1,y),0);
    var s: vec4f = textureLoad(softTex,vec2i(a.x,z),0);
    var t: vec4f = textureLoad(softTex,vec2i(a.x+1,z),0);
    return mix(mix(l,r,f.x),mix(s,t,f.x),f.y);
}
fn filtergarden(uv: vec2f) -> vec4f {
    var q: vec2f = uv*vec2f(1024.0,320.0)-vec2f(0.5);
    var a: vec2i = vec2i(floor(q));
    var f: vec2f = fract(q);
    var y: i32 = a.y;
    var z: i32 = a.y+1;

    var l: vec4f = textureLoad(gardenTex,vec2i(a.x,y),0);
    var r: vec4f = textureLoad(gardenTex,vec2i(a.x+1,y),0);
    var s: vec4f = textureLoad(gardenTex,vec2i(a.x,z),0);
    var t: vec4f = textureLoad(gardenTex,vec2i(a.x+1,z),0);
    return mix(mix(l,r,f.x),mix(s,t,f.x),f.y);
}
fn atlas(kind: f32, uv: vec2f, footprint: f32) -> vec4f {
    var coord: vec2f = vec2f(96.0*kind,0.0)+uv*vec2f(96.0,320.0);
    if (kind>=6.0) {
        var i: f32 = kind-6.0;
        var cell: vec2f = vec2f(residue(i,2.0),floor(i*0.5));
        coord = vec2f(576.0,0.0)+(cell+vec2f(uv.x,1.0-uv.y))*vec2f(224.0,160.0);
    }
    var st: vec2f = clamp(coord,vec2f(1.01),vec2f(1022.99,318.99))/vec2f(1024.0,320.0);
    if (footprint<0.91) { return filtergarden(st); }
    if (footprint>1.97) { return filtersoft(st); }
    return mix(filtergarden(st),filtersoft(st),smoothstep(0.91,1.97,footprint));
}
fn filterlight(uv: vec2f) -> vec4f {
    var q: vec2f = uv*vec2f(432.0,864.0)-vec2f(0.5);
    var a: vec2i = vec2i(floor(q));
    var f: vec2f = fract(q);
    var y: i32 = a.y;
    var z: i32 = a.y+1;
    a.x += 296;
    if (y<0) { y=863; }
    if (z>=864) { z=0; }
    var l: vec4f = textureLoad(lightTex,vec2i(a.x,y),0);
    var r: vec4f = textureLoad(lightTex,vec2i(a.x+1,y),0);
    var s: vec4f = textureLoad(lightTex,vec2i(a.x,z),0);
    var t: vec4f = textureLoad(lightTex,vec2i(a.x+1,z),0);
    return mix(mix(l,r,f.x),mix(s,t,f.x),f.y);
}
fn shaft(p: vec3f) -> vec4f {
    var floorPoint: vec2f = p.xz-sun().xz*(p.y/sun().y);
    var st: vec2f = vec2f(clamp(floorPoint.x/12.0+0.5,0.0012,0.9988),fract(floorPoint.y/24.0));
    var movement: f32 = vineView();
    if (movement<=0.0 || abs(floorPoint.x)<5.97) { return filterlight(st); }
    // Invert the coarser spacing outside the original garden strip.
    var flank: f32 = max(0.0,abs(floorPoint.x)-7.0);
    var x: f32 = min(7.0,abs(floorPoint.x))+2.0*flank/(1.0+sqrt(1.0+2.92*flank));
    var dapple: vec4f = filterlight(vec2f(0.5+sign(floorPoint.x)*min(14.20,x)/12.0,st.y));
    if (movement>=1.0) { return dapple; }
    return mix(filterlight(st),dapple,movement);
}

fn tileFor(ray: vec3f) -> vec2i {
    if (vineView()>0.0) {
        // Pack signed Z, X and Y sectors in each page. Divide only
        // by the largest ray component, even at a transverse seam.
        var a: vec3f = abs(ray);
        var q: vec3f = ray;
        var face: i32 = 0;
        if (a.x>a.z && a.x>=a.y) { q=ray.yzx; face=1; }
        if (a.y>a.z && a.y>a.x) { q=ray.zxy; face=2; }
        var row: i32 = 0;
        if (q.z<0.0) { row=24; }
        var uv: vec2f = (q.xy/abs(q.z)+vec2f(1.0))*vec2f(13.0,12.0);
        return vec2i(face*26,row)+clamp(vec2i(floor(uv)),vec2i(0),vec2i(25,23));
    }

    var slope: vec2f = ray.xy/max(0.0001,abs(ray.z));
    return clamp(vec2i(floor(slope*vec2f(16.0,16.0)))+vec2i(40,24),vec2i(0),vec2i(79,47));
}

fn vineHash3(p: vec3i) -> f32 {
    var h: u32 = (bitcast<u32>(p.x) * 1597334677u) ^ (bitcast<u32>(p.y) * 3812015801u) ^ (bitcast<u32>(p.z) * 2798796415u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn vineNoise3(p: vec3f) -> f32 {
    let i: vec3i = vec3i(floor(p));
    var f: vec3f = fract(p);
    f = f * f * (vec3f(3.0) - 2.0 * f);
    let n00: f32 = mix(vineHash3(i), vineHash3(i + vec3i(1, 0, 0)), f.x);
    let n10: f32 = mix(vineHash3(i + vec3i(0, 1, 0)), vineHash3(i + vec3i(1, 1, 0)), f.x);
    let n01: f32 = mix(vineHash3(i + vec3i(0, 0, 1)), vineHash3(i + vec3i(1, 0, 1)), f.x);
    let n11: f32 = mix(vineHash3(i + vec3i(0, 1, 1)), vineHash3(i + vec3i(1, 1, 1)), f.x);
    return mix(mix(n00, n10, f.y), mix(n01, n11, f.y), f.z);
}

fn vineFbm3(q: vec3f) -> f32 {
    var p: vec3f = q;
    var a: f32 = 0.52;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a * vineNoise3(p);
        p = vec3f(
            1.62 * p.x - 1.18 * p.z,
            1.94 * p.y + 0.36 * p.x + 0.34 * p.z,
            1.18 * p.x + 1.62 * p.z
        ) + vec3f(5.31, 3.17, 7.13);
        a *= 0.5;
    }
    return v;
}

fn vineCylDist(oc: vec2f, dirXZ: vec2f, rad: f32) -> f32 {
    let lenOc: f32 = length(oc);
    var safeOc: vec2f = oc;
    if (lenOc > rad * 0.86) { safeOc = oc * (rad * 0.86 / max(lenOc, 0.0001)); }
    let b: f32 = dot(safeOc, dirXZ);
    let c2: f32 = dot(safeOc, safeOc) - rad * rad;
    return max(0.5, -b + sqrt(max(0.0, b * b - c2)));
}

fn vineHazeCol(ray: vec3f) -> vec3f {
    let sunDir: vec3f = sun();
    let warm: f32 = pow(sat(dot(ray, sunDir)), 6.0);
    let halo: f32 = exp(-14.5 * sq(ray.y - 0.085));
    let t: f32 = clockPhase();
    let sway: vec3f = vec3f(0.09 * sin(t), 0.0, 0.09 * cos(t));
    let foliage: f32 = 0.24 + 0.48 * vineFbm3(ray * 6.4 + sway);
    let sunLow: vec3f = normalize(vec3f(0.283, 0.143, 0.948));
    let disk: f32 = exp(-36.0 * dot(ray - sunLow, ray - sunLow));
    let grove: vec3f = mix(vec3f(0.024, 0.041, 0.015), vec3f(0.235, 0.242, 0.132), halo * foliage);
    return grove + vec3f(0.49, 0.371, 0.231) * (warm + 0.57 * disk);
}

fn skyRest(ray: vec3f) -> vec3f {
    var lift: f32 = smoothstep(-0.07,0.39,ray.y);
    var v: f32 = noise2(ray.xy*3.17)+0.61*noise2(ray.xy*11.7)+0.42*noise2(ray.xy*43.1)+0.27*noise2(ray.xy*117.0);
    var hole: f32 = smoothstep(1.37,1.76,v);
    var flare: f32 = pow(sat(dot(ray,sun())),8.0);
    return vec3f(0.023,0.029,0.009)*(0.57+0.61*v)+vec3f(0.731,0.69,0.39)*(0.51+2.7*flare)*lift*hole;
}

fn skyWorld(ray: vec3f) -> vec3f {
    let eye: vec3f = camera();
    let sunDir: vec3f = sun();
    let t: f32 = clockPhase();
    let sunDot: f32 = dot(ray, sunDir);
    let sunDist: f32 = length(ray - sunDir);
    let flare: f32 = pow(sat(sunDot), 8.0);
    let mistSway: vec3f = vec3f(0.08 * sin(t), 0.03 * cos(t), 0.08 * cos(t));
    let skyMist: f32 = vineFbm3(ray * 3.1 + mistSway);
    let zenithAir: vec3f = mix(vec3f(0.42, 0.49, 0.31), vec3f(0.34, 0.47, 0.54), smoothstep(0.18, 0.92, ray.y));
    var springSky: vec3f = mix(vec3f(0.56, 0.54, 0.34), zenithAir, smoothstep(0.04, 0.55, ray.y));
    springSky *= 0.82 + 0.34 * skyMist;
    springSky += vec3f(0.88, 0.72, 0.38) * (0.38 * pow(sat(sunDot * 0.5 + 0.5), 4.0) + 1.35 * exp(-14.0 * sunDist) + 2.1 * exp(-1800.0 * sq(sunDist)));
    var c: vec3f = springSky;

    // Surrounding 360 Japanese cedar and garden hillside grove (exact integer azimuth rings).
    let rh: f32 = length(ray.xz);
    var dirXZ: vec2f = vec2f(0.0, 1.0);
    if (rh > 0.0001) { dirXZ = ray.xz / rh; }
    let sunXZ: vec2f = normalize(sunDir.xz);
    let ringElev: f32 = 1.0 - smoothstep(0.48, 0.82, ray.y);
    let ringLow: f32 = smoothstep(-0.55, -0.08, ray.y);
    if (ringElev > 0.001 && ringLow > 0.001 && rh > 0.04) {
        for (var i: i32 = 0; i < 3; i++) {
            let id: f32 = f32(i);
            let rDist: f32 = 44.0 - 10.0 * id;
            let rCount: f32 = 48.0 - 10.0 * id;
            let rArc: f32 = 6.28318530718 * rDist / rCount;
            let distXZ: f32 = vineCylDist(eye.xz, dirXZ, rDist);
            let hitXZ: vec2f = eye.xz + dirXZ * distXZ;
            let py: f32 = eye.y + distXZ * (ray.y / rh);
            let ang: f32 = atan2(hitXZ.x, hitXZ.y);
            let leanFrac: f32 = (0.045 * sin(id * 9.7) * py + 4.31 * id) / (rCount * rArc);
            let rSlot: f32 = fract(ang * 0.15915494309 + leanFrac) * rCount;
            let rk: f32 = floor(rSlot);
            let rShift: f32 = vineHash3(vec3i(i32(rk), i, 7));
            let rLocal: f32 = (rSlot - rk - 0.5) * rArc;
            let rEnv: f32 = 1.0 - smoothstep(0.36 * rArc, 0.48 * rArc, abs(rLocal));
            let rx: f32 = rLocal - (rShift - 0.5) * 1.35 + 0.12 * sin(0.41 * py + id);
            let trunkW: f32 = (0.28 + 0.36 * rShift) * (1.0 - 0.22 * smoothstep(2.0, 18.0, py));
            let bark: f32 = vineNoise3(vec3f(rx * 5.8 + rk * 4.7, py * 0.65, id * 3.1));
            var trunkMask: f32 = (1.0 - smoothstep(trunkW - 0.08, trunkW + 0.09, abs(rx) + 0.16 * (bark - 0.5))) * rEnv;
            let topCut: f32 = 1.0 - smoothstep(14.5 + 4.5 * rShift, 20.5 + 4.5 * rShift, py);
            trunkMask *= topCut;
            let leafNoise: f32 = vineFbm3(vec3f(hitXZ * 0.16, py * 0.22) + mistSway * 0.6);
            let crownShift: f32 = vineNoise3(vec3f(hitXZ * 0.09, id * 3.7 + 1.3));
            let crownBand: f32 = smoothstep(2.4 + 1.8 * crownShift, 6.5 + 2.0 * crownShift, py) * (1.0 - smoothstep(16.0, 23.0, py));
            let crownCov: f32 = smoothstep(0.36, 0.68, leafNoise + 0.22 * (1.0 - id * 0.25)) * crownBand;
            let bushCov: f32 = smoothstep(0.34, 0.66, leafNoise + 0.18) * (1.0 - smoothstep(1.8, 5.2, py)) * smoothstep(-5.5, -0.5, py);
            let sunSide: f32 = sat(dot(-normalize(hitXZ), sunXZ) * 0.5 + 0.5);
            var trunkCol: vec3f = mix(vec3f(0.032, 0.025, 0.015), vec3f(0.088, 0.067, 0.035), bark);
            trunkCol += vec3f(0.11, 0.082, 0.034) * sunSide * bark;
            var leafCol: vec3f = mix(vec3f(0.021, 0.036, 0.010), vec3f(0.125, 0.158, 0.032), leafNoise);
            leafCol += vec3f(0.18, 0.165, 0.048) * (0.25 + 0.75 * sunSide) * smoothstep(0.45, 0.78, leafNoise);
            let fogMix: f32 = mix(0.58, 0.16, id * 0.5);
            let hazeTint: vec3f = mix(vec3f(0.14, 0.17, 0.09), vec3f(0.34, 0.31, 0.18), sat(sunDot * 0.5 + 0.5));
            var layerCol: vec3f = mix(leafCol, trunkCol, sat(trunkMask * 0.92));
            layerCol = mix(layerCol, hazeTint, fogMix);
            let cov: f32 = max(trunkMask, max(crownCov * (0.72 + 0.12 * id), bushCov * 0.85)) * ringElev * ringLow;
            c = mix(c, layerCol, cov * (0.58 + 0.16 * id));
        }
    }

    // Pinch-free overhead leafy canopy lattice for upper and zenith views.
    let topMask: f32 = smoothstep(0.16, 0.52, ray.y);
    if (topMask > 0.001) {
        let domeP: vec2f = ray.xz / (0.42 + max(0.0, ray.y));
        let leafShift: vec2f = vec2f(0.06 * sin(t), 0.06 * cos(t));
        let v: f32 = vineNoise3(ray * 3.8 + mistSway) + 0.61 * vineNoise3(vec3f(domeP * 6.8 + leafShift, 1.7)) + 0.42 * vineNoise3(vec3f(domeP * 19.5 - leafShift, 3.3)) + 0.27 * vineNoise3(vec3f(domeP * 47.0, 5.1));
        let hole: f32 = smoothstep(1.24, 1.72, v);
        let canopyLeaf: vec3f = vec3f(0.026, 0.038, 0.011) * (0.58 + 0.68 * v) + vec3f(0.16, 0.17, 0.045) * smoothstep(0.95, 1.45, v) * (0.4 + 0.6 * flare);
        let canopySky: vec3f = mix(c, vec3f(0.731, 0.69, 0.39) * (0.55 + 1.85 * flare), 0.45);
        let overhead: vec3f = mix(canopyLeaf, canopySky, hole);
        c = mix(c, overhead, topMask * 0.88);
    }

    // Continuous mossy garden floor undergrowth below horizon (prevents void on high/side views).
    let belowMask: f32 = smoothstep(-0.02, 0.26, -ray.y);
    if (belowMask > 0.001) {
        let underN: f32 = vineFbm3(ray * 8.5 + vec3f(1.7, 0.0, 2.3));
        var mossFloor: vec3f = mix(vec3f(0.024, 0.036, 0.012), vec3f(0.095, 0.118, 0.032), underN);
        mossFloor += vec3f(0.14, 0.12, 0.042) * smoothstep(0.55, 0.85, underN);
        c = mix(c, mossFloor, belowMask * 0.86);
    }

    // Soft horizon mist weld matching airWorld() haze.
    let horMist: f32 = exp(-20.0 * sq(ray.y - 0.03));
    c = mix(c, vineHazeCol(ray), horMist * 0.56);
    return c;
}

fn sky(ray: vec3f) -> vec3f {
    let view: f32 = vineView();
    if (view <= 0.0) { return skyRest(ray); }
    if (view >= 1.0) { return skyWorld(ray); }
    return mix(skyRest(ray), skyWorld(ray), view);
}

fn airRest(color: vec3f, z: f32, ray: vec3f) -> vec3f {
    var f: f32 = smoothstep(3.91,21.0,z);
    var warm: f32 = pow(sat(dot(ray,sun())),6.0);
    var halo: f32 = exp(-19.1*sq(ray.y-0.091));
    var slope: vec2f = ray.xy/max(0.19,abs(ray.z));
    var leaves: vec2f = vec2f(slope.x*11.73+camera().x*0.37,slope.y*17.0);
    var foliage: f32 = 0.191+0.331*noise2(leaves)+0.17*noise2(leaves*5.31)+0.091*noise2(leaves*11.7);
    var disk: f32 = exp(-43.0*dot(ray.xy-vec2f(0.283,0.143),ray.xy-vec2f(0.283,0.143)));
    var grove: vec3f = mix(vec3f(0.021,0.037,0.014),vec3f(0.227,0.231,0.129),halo*foliage);
    var fog: vec3f = grove+vec3f(0.49,0.371,0.231)*(warm+0.57*disk);
    return mix(color,fog,f);
}

fn airWorld(color: vec3f, z: f32, ray: vec3f) -> vec3f {
    let f: f32 = smoothstep(4.5, 25.5, z) * (1.0 - 0.55 * smoothstep(0.28, 0.85, ray.y));
    let fog: vec3f = vineHazeCol(ray);
    return mix(color, fog, f);
}

fn air(color: vec3f, z: f32, ray: vec3f) -> vec3f {
    let view: f32 = vineView();
    if (view <= 0.0) { return airRest(color, z, ray); }
    if (view >= 1.0) { return airWorld(color, z, ray); }
    return mix(airRest(color, z, ray), airWorld(color, z, ray), view);
}


// Clip timber at the near plane as the camera rises through the trellis.
fn timberHit(o: vec3f, d: vec3f, e: vec3f, shape: f32, limit: f32) -> f32 {
    var inv: vec3f = (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.00000001));
    var a: vec3f = (-e-o)*inv;
    var b: vec3f = (e-o)*inv;
    var lo: vec3f = min(a,b);
    var hi: vec3f = max(a,b);
    var entry: f32 = max(max(lo.x,lo.y),lo.z);
    var exitT: f32 = min(min(hi.x,hi.y),hi.z);
    if (entry>exitT || exitT<=0.001 || entry>=limit) { return limit; }
    if (shape!=1.0) {
        var radial: f32 = dot(d.xy,d.xy);
        if (radial<0.000000000001) {
            if (dot(o.xy,o.xy)>e.x*e.x) { return limit; }
            entry=lo.z;
            exitT=hi.z;
        } else {
            var t: f32 = -dot(o.xy,d.xy)/radial;
            var q: vec2f = o.xy+t*d.xy;
            var disc: f32 = (e.x*e.x-dot(q,q))/radial;
            if (disc<0.0) { return limit; }
            entry=max(t-sqrt(disc),lo.z);
            exitT=min(t+sqrt(disc),hi.z);
        }
        if (entry>exitT || exitT<=0.001 || entry>=limit) { return limit; }
    }
    var result: f32 = entry;
    if (result<=0.001) { return limit; }
    if (shape==2.0 && abs(o.z+result*d.z)>e.z-e.x) {
        var endZ: f32 = clamp(o.z+result*d.z,-e.z+e.x,e.z-e.x);
        var off: vec3f = o-vec3f(0.0,0.0,endZ);
        var at: f32 = -dot(off,d);
        var q: vec3f = off+d*at;
        var chord: f32 = e.x*e.x-dot(q,q);
        if (chord<0.0) { return limit; }
        result=at-sqrt(chord);
        if (result<=0.001) { result=at+sqrt(chord); }
    }
    if (result<=0.001) { return limit; }
    return min(result,limit);
}

// The branch plane follows the trunk grain so its orientation persists
// across row index changes at the end of a bay.
fn branchSpread(u: vec4f, w: vec4f) -> vec3f {
    var angle: f32 = 31.73*u.w+6.41*w.w;
    return vec3f(cos(angle),0.0,sin(angle));
}
fn limbOffset(spread: vec3f, limb: f32) -> vec3f {
    if (limb<0.5) { return vec3f(0.0,0.317,0.0); }
    if (limb<1.5) { return 1.121*spread+vec3f(0.0,-0.391,0.0); }
    return -0.953*spread+vec3f(-0.373*spread.z,-0.711,0.373*spread.x);
}

// Return distance and part of the crown. Matte cutouts break up the
// exterior of each clump, with a second surface behind its thin edge.
fn treeTop(origin: vec3f, ray: vec3f, u: vec4f, w: vec4f, size: f32, limit: f32) -> vec2f {
    var spread: vec3f = branchSpread(u,w);
    var best: vec2f = vec2f(limit,0.0);
    for (var k: i32 = 0; k<3; k++) {
        var limb: f32 = f32(k);
        var tip: vec3f = limbOffset(spread,limb)*size;
        if (k>0) {
            var base: vec3f = -w.xyz*((1.391+0.173*limb)*size);
            var line: vec3f = tip-base;
            var axis: vec3f = normalize(line);
            var rel: vec3f = origin-base;
            var left: vec3f = normalize(cross(spread,vec3f(0.0,1.0,0.0)));
            var side: vec3f = normalize(cross(axis,left));
            left=cross(side,axis);
            var halfLen: f32 = 0.5*length(line);
            var o: vec3f = vec3f(dot(rel,left),dot(rel,side),dot(rel,axis)-halfLen);
            var d: vec3f = vec3f(dot(ray,left),dot(ray,side),dot(ray,axis));
            var width: f32 = u.w*size*0.531;
            var hit: f32 = timberHit(o,d,vec3f(width,width,halfLen+width),2.0,best.x);
            if (hit<best.x) { best=vec2f(hit,3.0+limb); }
        }
        var r: vec3f = vec3f(0.811+u.w,0.931+u.w,0.827+u.w)*size;
        var v: vec3f = (origin-tip)/r;
        var d: vec3f = ray/r;
        var inv: f32 = 1.0/dot(d,d);
        var mid: f32 = -dot(v,d)*inv;
        var q: vec3f = v+mid*d;
        var ellipse: f32 = dot(q,q);
        if (ellipse>=1.0) { continue; }
        var chord: f32 = sqrt((1.0-ellipse)*inv);
        if (mid+chord<=0.001 || mid-chord>=best.x) { continue; }
        for (var j: i32 = 0; j<2; j++) {
            var hit: f32 = mid+(f32(j)*2.0-1.0)*chord;
            if (hit<=0.001 || hit>=best.x) { continue; }
            var p: vec3f = v+hit*d;
            var uv: vec2f = p.xy+vec2f(0.61,-0.77)*p.z+vec2f(7.63*w.w,limb);
            var gap: f32 = 0.41*noise2(uv*3.77)+0.27*noise2(uv*23.1)+0.32*noise2(uv*89.1);
            if (gap<0.271+0.33*ellipse*ellipse) { continue; }
            best=vec2f(hit,6.0+limb);
            break;
        }
    }
    return best;
}
fn carpentry(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var motion: f32 = vineView();
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var tile: vec2i = tileFor(ray);
    for (var g: i32 = 0; g < 4; g++) {
        var data: vec4f = textureLoad(occlusionTex,tile+vec2i(0,1152+48*g),0);
        for (var k: i32 = 0; k < 4; k++) {
            var bits: u32 = u32(data[k]);
            for (var l: i32 = 0; l < 24; l++) {
                if (bits==0u) { break; }
                var first: u32 = bits & (~bits+1u);
                var slot: i32 = i32(bitcast<u32>(f32(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                var i: i32 = 96*g+24*k+slot;
                var center: vec4f = textureLoad(latticeTex,vec2i(0,i),0);
                var u: vec4f = textureLoad(latticeTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(latticeTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(latticeTex,vec2i(3,i),0);

                if (motion>0.0) {
                    var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                    var extent: vec3f = vec3f(u.w,v.w,w.w);
                    var reach: f32 = abs(u.z)*u.w+abs(v.z)*v.w+abs(w.z)*w.w+0.003;
                    if (center.w==3.0) { reach+=2.31*motion; }
                    var farZ: f32 = ray.z*min(24.0,best.x);
                    var lowZ: f32 = min(0.0,farZ)-reach;
                    var highZ: f32 = max(0.0,farZ)+reach;
                    var z: f32 = center.z+24.0*ceil((lowZ-center.z)/24.0);
                    for (var copyID: i32 = 0; copyID<2; copyID++) {
                        if (z>highZ) { break; }
                        var rel: vec3f = eye-vec3f(center.xy,z);
                        var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                        var hit: f32 = timberHit(o,d,extent,center.w,min(best.x,24.0));
                        if (hit>0.28*motion && hit<min(best.x,24.0)) { best=vec3f(hit,f32(i),center.w); }
                        if (center.w==3.0 && motion>0.0001) {
                            var top: vec3f = rel-w.xyz*w.w;
                            var nearT: f32 = clamp(-dot(top,ray),0.0,min(best.x,24.0));
                            var nearP: vec3f = top+ray*nearT;
                            if (dot(nearP,nearP)<6.25*motion*motion) {
                                var twig: vec2f = treeTop(top,ray,u,w,motion,min(best.x,24.0));
                                if (twig.x<min(best.x,24.0)) { best=vec3f(twig.x,f32(i),twig.y); }
                            }
                        }
                        z+=24.0;
                    }
                    continue;
                }
                if (ray.z<0.0 && center.z>=0.0) { center.z -= 24.0; }
                var rel: vec3f = eye-center.xyz;
                var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                var extent: vec3f = vec3f(u.w,v.w,w.w);
                var inv: vec3f = (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.000001));
                var l1: vec3f = (-extent-o)*inv;
                var l2: vec3f = (extent-o)*inv;
                var lo: vec3f = min(l1,l2);
                var hi: vec3f = max(l1,l2);
                var fromT: f32 = max(lo.x,lo.y);
                var toT: f32 = min(hi.x,hi.y);
                if (center.w!=1.0) {
                    var f: f32 = max(0.0000001,dot(d.xy,d.xy));
                    var t: f32 = -dot(o.xy,d.xy)/f;
                    var q: vec2f = o.xy+t*d.xy;
                    var disc: f32 = (u.w*u.w-dot(q,q))/f;
                    if (disc<0.0) { continue; }
                    fromT = t-sqrt(disc);
                    toT = t+sqrt(disc);
                }
                var hit: f32 = max(fromT,lo.z);
                if (center.w==2.0 && abs(o.z+hit*d.z)>extent.z-extent.x) {
                    var endZ: f32 = clamp(o.z+hit*d.z,-extent.z+extent.x,extent.z-extent.x);
                    var off: vec3f = o-vec3f(0.0,0.0,endZ);
                    var at: f32 = -dot(off,d);
                    var q: vec3f = off+d*at;
                    var chord: f32 = extent.x*extent.x-dot(q,q);
                    if (chord<0.0) { continue; }
                    hit = at-sqrt(chord);
                }
                if (hit>0.001 && hit<min(best.x,min(toT,hi.z))) {
                    best = vec3f(hit,f32(i),center.w);
                }
            }
        }
    }
    return best;
}

fn cedar(hit: vec3f, p: vec3f) -> vec3f {
    var i: i32 = i32(hit.y);
    var rel: vec3f = p-textureLoad(latticeTex,vec2i(0,i),0).xyz;
    var u: vec4f = textureLoad(latticeTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(latticeTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(latticeTex,vec2i(3,i),0);
    if (rel.z< -12.0) { rel.z += 24.0; }
    if (rel.z>12.0) { rel.z-=24.0; }
    if (hit.z>=6.0) {
        var size: f32 = max(0.0001,vineView());
        var tip: vec3f = limbOffset(branchSpread(u,w),hit.z-6.0)*size;
        var r: vec3f = vec3f(0.811+u.w,0.931+u.w,0.827+u.w)*size;
        var oak: vec3f = (rel-w.xyz*w.w-tip)/r;
        var uv: vec2f = oak.xy+vec2f(0.61,-0.77)*oak.z+vec2f(7.63*w.w,hit.z-6.0);
        var clump: f32 = noise2(uv*3.77);
        var grain: f32 = noise2(uv*23.1);
        var tipLight: f32 = noise2(uv*89.1);
        var coords: vec2f = vec2f(0.037)+0.926*fract(uv*vec2f(0.77,0.58));
        var leaf: vec4f = atlas(8.0,coords,hit.x*121.0*rigFov()/uniforms.resolution.y);
        var shade: f32 = sat(-0.337+0.391*clump+0.47*grain+0.57*tipLight);
        var pigment: vec3f = mix(vec3f(0.021,0.039,0.007),vec3f(0.23,0.249,0.031),shade);
        pigment=pigment*(1.0-0.69*leaf.w)+0.69*leaf.rgb;
        var skyLeaf: vec4f = shaft(p+vec3f(0.0,0.0,walk()));
        var sunward: f32 = sat(0.391+0.61*dot(oak,sun()));
        var light: vec3f = vec3f(0.39+0.57*skyLeaf.w+0.47*skyLeaf.y)+vec3f(3.71,2.79,1.71)*skyLeaf.x*sunward;
        return pigment*light*(0.237+0.339*sunward);
    }
    var q: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    var n: vec3f = u.xyz*q.x+v.xyz*q.y;
    if (hit.z==2.0) { n += w.xyz*(q.z-clamp(q.z,-w.w+u.w,w.w-u.w)); }
    if (hit.z==1.0) {
        var d: vec3f = abs(q)/vec3f(u.w,v.w,w.w);
        n = u.xyz*q.x;
        if (d.y>d.x) { n=v.xyz*q.y; }
        if (d.z>max(d.x,d.y)) { n=w.xyz*q.z; }
    }

    if (hit.z==4.0 || hit.z==5.0) {
        var size: f32 = vineView();
        var limb: f32 = hit.z-3.0;
        var base: vec3f = -w.xyz*((1.391+0.173*limb)*size);
        var line: vec3f = limbOffset(branchSpread(u,w),limb)*size-base;
        var branch: vec3f = rel-w.xyz*w.w-base;
        n=branch-line*clamp(dot(branch,line)/dot(line,line),0.0,1.0);
    }
    if ((hit.z==0.0 || hit.z==3.0) && abs(q.z)>w.w-0.0001) {
        n=mix(n,sign(q.z)*w.xyz*u.w,vineView());
    }
    n = normalize(n+vec3f(0.00001));
    var st: vec2f = vec2f((q.x+q.y)*19.0,q.z*1.41);
    var t: f32 = fbm(st);
    var grain: f32 = noise2(vec2f(st.x*9.73+2.11*t,st.y*3.71));
    var scar: f32 = smoothstep(0.17,0.23,grain+0.23*t);
    var bark: f32 = 0.24+0.893*sq(t)+0.83*grain+0.17*scar;
    var rind: f32 = smoothstep(0.53,0.77,0.41*t+0.59*noise2(st*vec2f(0.23,1.31))-0.17*p.y);
    var wood: vec3f = mix(vec3f(0.047,0.037,0.023),vec3f(0.053,0.071,0.017),uniforms.moss*rind);
    var side: f32 = sat(dot(n,sun()));
    var light: f32 = shaft(p+vec3f(0.0,0.0,walk())).x;
    var ao: f32 = 0.21+0.79*smoothstep(0.071,0.47,p.y);
    if (hit.z>=2.0) { wood *= vec3f(0.417,0.469,0.293); }
    return wood*ao*bark*(0.41+0.24*n.y+side*0.77+vec3f(8.71,6.31,3.13)*light*(0.17+0.83*side));
}

fn traceBed(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var live: f32 = vineView();
    var t: f32 = mix(0.73,0.011,live);
    if (ray.y>mix(0.52,1.01,live)) { return limit; }
    if (eye.y>3.39 && ray.y<0.0) {
        t = max(t,live*(eye.y-3.39)/max(0.00001,-ray.y));
    }
    var last: f32 = 0.0;
    var boundX: f32 = mix(7.97,48.17,live);
    var steps: i32 = 71+i32(157.0*live);
    for (var i: i32 = 0; i<228; i++) {
        if (i>=steps) { break; }
        if (t>=limit) {
            if (live<=0.0 || last>=limit || t-limit>live*(t-last)) { break; }
            t = limit;
        }
        var p: vec3f = eye+t*ray;
        if ((p.y>3.39 && ray.y>=0.0) || (abs(p.x)>boundX && p.x*ray.x>=0.0)) { break; }
        var h: f32 = p.y-underfoot(p.xz).x;
        if (h<0.0) {
            for (var k: i32 = 0; k < 6; k++) {
                var m: f32 = 0.5*(t+last);
                var q: vec3f = eye+m*ray;
                if (q.y>underfoot(q.xz).x) { last=m; } else { t=m; }
            }
            return t;
        }
        last=t;
        var pace: f32 = mix(0.057+0.014*t,0.014+0.006*t+0.0017*t*t,live);
        var advance: f32 = mix(0.47,0.171+0.137*smoothstep(0.77,2.97,h),live);
        t += max(pace,h*advance);
    }
    return limit;
}

fn flagstone(p: vec3f) -> vec3f {
    var q: vec2f = p.xz;
    var bed: vec4f = underfoot(q);
    var e: vec2f = vec2f(0.023,0.0);
    var n: vec3f = normalize(vec3f(underfoot(q-e).x-underfoot(q+e).x,2.0*e.x,underfoot(q-e.yx).x-underfoot(q+e.yx).x));
    var fine: f32 = periodic(q+vec2f(p.y*0.713,0.0),111.0);
    var grain: f32 = periodic(q+vec2f(0.0,p.y*0.871),29.0);
    var live: f32 = vineView();
    var footprint: f32 = 0.0;
    if (live>0.0) {
        var delta: vec3f = p-camera()-vec3f(0.0,0.0,walk());
        var dist: f32 = max(0.001,length(delta));
        var tilt: f32 = max(0.271,abs(dot(delta,n))/dist);
        var pitch: f32 = dist/(tilt*max(1.0,uniforms.resolution.y));
        footprint = live*smoothstep(0.002,0.033,pitch);
        fine = mix(fine,0.5,footprint*0.917);
        grain = mix(grain,0.5,footprint*0.419);
    }
    var edges: f32 = abs(q.x-bendX(q.y));
    var patches: f32 = periodic(q,5.0)+0.63*periodic(q,11.0);
    var green: f32 = sat((1.0-bed.y)*uniforms.moss+bed.z+0.67*smoothstep(1.19,1.51,patches));
    var rock: vec3f = mix(vec3f(0.041,0.027,0.019),vec3f(0.131,0.113,0.087),bed.y*bed.w+0.211*grain);
    var turf: vec3f = vec3f(0.037,0.039,0.017)*(0.47+1.69*uniforms.moss*sq(patches));
    var base: vec3f = mix(rock,turf,green);
    if (live>0.0 && edges>1.511) {
        var verge: f32 = live*smoothstep(1.511,3.971,edges);
        var tuft: f32 = smoothstep(0.361,0.841,patches+0.371*(grain-0.5));
        var fern: vec3f = mix(vec3f(0.027,0.039,0.009),vec3f(0.119,0.167,0.039),tuft);
        var lichen: f32 = smoothstep(0.71,1.17,patches)*smoothstep(0.371,0.911,n.y);
        var slate: vec3f = mix(rock*vec3f(0.83,0.97,1.29),fern,lichen*0.61);
        var fieldColor: vec3f = mix(slate,mix(turf,fern,0.411),bed.z);
        base = mix(base,fieldColor,verge*(0.79+0.21*n.y));
    }
    var r: vec2f = q*27.0;
    var j: vec2f = floor(r);
    j.y = residue(j.y,648.0);
    var b: f32 = hashCell(vec2i(j));
    var petal: vec2f = turn(fract(r)-vec2f(0.5),b*41.0);
    var drop: f32 = length(petal*vec2f(1.39,2.27));
    var drifted: f32 = 0.069+0.477*exp(-7.91*abs(edges-1.17))+0.097*smoothstep(1.47,2.11,edges);
    var fallen: f32 = smoothstep(0.49,0.89,n.y)*(1.0-smoothstep(0.31,0.63,drop))*step(b,uniforms.petals*drifted);
    fallen = mix(fallen,0.211*drifted*uniforms.petals*smoothstep(0.49,0.89,n.y),footprint*0.731);
    base = mix(base,vec3f(0.387,0.207,0.317),fallen);
    var spot: f32 = shaft(p).x;
    var light: f32 = sat(dot(n,sun()));
    var contact: f32 = smoothstep(0.101,0.437,length(vec2f(edges-2.18,3.0*fract(p.z/3.0+0.5)-1.5)));
    var ao: f32 = 0.19+0.81*contact;
    if (live>0.0 && edges>1.47) {
        var crossSlope: vec2f = vec2f(0.173,0.073);
        var lip: f32 = underfoot(q+crossSlope).x+underfoot(q-crossSlope).x;
        var gap: f32 = underfoot(q+crossSlope.yx).x+underfoot(q-crossSlope.yx).x;
        var hollow: f32 = smoothstep(0.031,0.411,0.5*(lip+gap)-2.0*p.y);
        ao *= 1.0-0.51*live*hollow*smoothstep(1.47,2.13,edges);
    }
    return base*(0.39+0.69*grain+0.51*fine)*ao*(0.57+0.471*n.y+vec3f(8.17,6.39,3.71)*light*spot);
}

// A shrub has a rounded crown, including a lit top. Attach the leaf
// pattern to the surface with three projections so it holds at the poles.
fn shrubLeaves(q: vec3f, footprint: f32) -> vec4f {
    var w: vec3f = q*q;
    w = w*w*w;
    w /= max(0.0001,w.x+w.y+w.z);
    var origin: vec2f = vec2f(0.5,0.41);
    var spread: vec2f = vec2f(0.489,0.401);
    var leaf: vec4f = vec4f(0.0);
    if (w.x>0.001) { leaf += w.x*atlas(8.0,origin+spread*q.zy,footprint); }
    if (w.y>0.001) { leaf += w.y*atlas(8.0,origin+spread*q.xz,footprint); }
    if (w.z>0.001) { leaf += w.z*atlas(8.0,origin+spread*q.xy,footprint); }
    return leaf;
}
fn arborLayer(eye: vec3f, ray: vec3f, back: vec3f, limit: f32, volume: bool) -> vec4f {
    var tile: vec2i = tileFor(ray);
    var color: vec3f = vec3f(0.0);
    var remaining: f32 = 1.0;
    var depth: f32 = 0.0;
    var depths: vec4f = vec4f(limit);
    var nearLeaf: vec4f = vec4f(0.0);
    var midLeaf: vec4f = vec4f(0.0);
    var farLeaf: vec4f = vec4f(0.0);
    var lastLeaf: vec4f = vec4f(0.0);
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    for (var g: i32 = 0; g < 24; g++) {
        var row: i32 = g;
        if (volume) {
            if (f32(g)-4.51>=depths.w*abs(ray.z)) { break; }
            row = (22+g)%24;
            if (ray.z<0.0) { row = (26-g)%24; }
        } else {
            if (remaining<0.013 || f32(g)-1.717>=limit*abs(ray.z)) { break; }
            if (ray.z<0.0) { row = (24-g)%24; }
        }
        var data: vec4f = textureLoad(occlusionTex,tile+vec2i(0,row*48),0);
        for (var k: i32 = 0; k < 4; k++) {
            var bits: u32 = u32(data[k]);
            for (var j: i32 = 0; j<24; j++) {
                if (bits==0u || remaining<0.013) { break; }
                var first: u32 = bits & (~bits+1u);
                var slot: i32 = i32(bitcast<u32>(f32(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                var i: i32 = row*96+24*k+slot;
                var root: vec4f = textureLoad(sprigsTex,vec2i(0,i),0);
                var axis: vec4f = textureLoad(sprigsTex,vec2i(1,i),0);
                var tint: vec4f = textureLoad(sprigsTex,vec2i(2,i),0);
                if (volume) {
                    if (ray.z>=0.0 && root.z>22.51) { root.z -= 24.0; }
                    if (ray.z<0.0 && root.z>1.49) { root.z -= 24.0; }
                    var tie: f32 = 0.5*tint.z;
                    var width: f32 = 0.5*axis.x;
                    var spread: f32 = abs(tie)+abs(axis.w)+0.019;
                    var mid: vec3f = root.xyz-eye+vec3f(tie,0.5*axis.y,tie*axis.z);
                    var radius: vec3f = vec3f(width+spread,0.5*abs(axis.y),width+spread*abs(axis.z));
                    var enter: vec3f = mid*inv-radius*abs(inv);
                    var exitD: vec3f = mid*inv+radius*abs(inv);
                    if (max(0.0,max(enter.x,max(enter.y,enter.z)))>=min(depths.w,min(exitD.x,min(exitD.y,exitD.z)))) { continue; }
                } else if (ray.z<0.0 && root.z>=0.0) { root.z -= 24.0; }
                var rel: vec3f = root.xyz-eye;
                var lead: f32 = min(0.211,0.41*abs(tint.z));
                var rounded: bool = volume && root.w==8.0;
                for (var fan: i32 = 0; fan<3; fan++) {
                    if (fan>0 && (!volume || rounded)) { break; }
                    var d: f32 = 0.0;
                    var u: f32 = 0.0;
                    var v: f32 = 0.0;
                    var join: f32 = 0.0;
                    var coverage: f32 = 1.0;
                    var kind: f32 = root.w;
                    var startV: f32 = lead;
                    var crown: vec3f = vec3f(0.0);
                    if (rounded) {
                        var size: vec3f = vec3f(0.489*axis.x,0.443*axis.y,0.489*axis.x);
                        var q: vec3f = (-rel-vec3f(0.27*axis.w,0.443*axis.y,0.0))/size;
                        var dir: vec3f = ray/size;
                        var scale: f32 = 1.0/dot(dir,dir);
                        var mid: f32 = -dot(q,dir)*scale;
                        var chord: vec3f = q+dir*mid;
                        var disc: f32 = 1.0-dot(chord,chord);
                        if (disc<=0.0) { continue; }
                        var halfD: f32 = sqrt(disc*scale);
                        d = mid-halfD;
                        if (d<=0.001) { d = mid+halfD; }
                        if (d<=0.001 || d>=depths.w) { continue; }
                        crown = q+dir*d;
                        u = 0.5+0.47*crown.x;
                        v = 0.443+0.443*crown.y;
                        coverage = smoothstep(0.0,0.087,disc);
                    } else if (fan==0) {
                        var denom: f32 = ray.z-axis.z*ray.x;
                        if (abs(denom)<=0.012 || (denom<0.0 && !rigChanged())) { continue; }
                        d = (rel.z-axis.z*rel.x)/denom;
                        if (d<=0.017 || d>=depths.w) { continue; }
                        var delta: vec2f = d*ray.xy-rel.xy;
                        v = delta.y/axis.y;
                        if (v<=0.0 || v>=1.0) { continue; }
                        var flex: f32 = axis.w*v*v+0.019*sin(tint.w+4.71*v)*v;
                        join = smoothstep(0.0,0.039+lead,v);
                        flex += tint.z*(1.0-join);
                        u = 0.5+(delta.x-flex)/axis.x;
                        if (volume) { coverage = smoothstep(0.012,0.19,abs(denom)); }
                    } else {
                        // The secondary sprays diverge from the hanging stem
                        // below its tie. Give each its own tilt and azimuth.
                        var hand: f32 = 2.0*f32(fan)-3.0;
                        var yaw: f32 = 1.031*hand+axis.z+0.371*(tint.y-0.5);
                        var wide: vec2f = vec2f(cos(yaw),sin(yaw));
                        var side: vec2f = vec2f(-wide.y,wide.x);
                        startV = lead+0.039;
                        var base: f32 = axis.w*startV*startV+0.019*sin(tint.w+4.71*startV)*startV;
                        var spread: f32 = axis.w+0.019*sin(tint.w+4.71)-base;
                        var hinge: vec2f = vec2f(1.0,axis.z);
                        var swing: vec2f = spread*hinge+side*(axis.x*hand*0.263);
                        var foot: vec2f = rel.xz+base*hinge;
                        var height: f32 = axis.y*(1.0-startV);
                        var pitch: f32 = dot(side,swing)/height;
                        var denom: f32 = dot(side,ray.xz)-pitch*ray.y;
                        if (abs(denom)<0.001) { continue; }
                        d = (dot(side,foot)-pitch*(rel.y+startV*axis.y))/denom;
                        if (d<=0.003 || d>=depths.w) { continue; }
                        v = (ray.y*d-rel.y)/axis.y;
                        if (v<=startV || v>=1.0) { continue; }
                        var f: f32 = (v-startV)/(1.0-startV);
                        var delta: vec2f = ray.xz*d-foot-f*swing;
                        u = 0.5+dot(delta,wide)/(axis.x*0.789);
                        coverage = smoothstep(0.001,0.119,abs(denom))*0.911;
                        if (kind<6.0) { kind = residue(kind+f32(fan),6.0); }
                    }
                    if (u<=0.0 || u>=1.0) { continue; }
                    var density: f32 = 160.0;
                    if (root.w<6.0) { density=320.0; }
                    var footprint: f32 = d*density/(max(0.071,abs(axis.y))*0.82*min(uniforms.resolution.y,uniforms.resolution.x*1.24));
                    if (rigChanged()) { footprint *= rigFov(); }
                    var flowerV: f32 = max(0.0,v-startV)/(1.0-startV);
                    var leaf: vec4f = vec4f(0.0);
                    if (rounded) { leaf = shrubLeaves(crown,footprint); }
                    else { leaf = atlas(kind,vec2f(u,flowerV),footprint); }
                    if (v<lead) {
                        var width: f32 = 0.0051+0.003*join;
                        var cover: f32 = min(0.017,0.0011*d);
                        var stem: f32 = 1.0-smoothstep(width-cover,width+cover,abs(u-0.5)*axis.x);
                        leaf = vec4f(0.041,0.032,0.011,1.0)*stem;
                    }
                    if (leaf.w<=0.001) { continue; }
                    var p: vec3f = eye+ray*d;
                    p.z += walk();
                    var light: vec4f = shaft(p);
                    var skyLight: f32 = 0.39+0.57*light.w+0.47*light.y;
                    var wax: f32 = 0.61+0.47*u+0.29*tint.y;
                    var gain: f32 = 0.421;
                    if (root.w<6.0) { gain=0.673*(0.671+0.329*smoothstep(1.87,2.73,root.y)); }
                    var lit: vec3f = leaf.rgb*gain*tint.x*(skyLight+vec3f(3.71,2.79,1.71)*light.x*wax);
                    lit += leaf.rgb*sq(v)*vec3f(0.291,0.289,0.227)*uniforms.sunbeams;
                    var fade: f32 = 1.0-smoothstep(17.0,22.91,abs(root.z));
                    if (!volume) {
                        color += remaining*fade*air(lit/leaf.w,d,ray)*leaf.w;
                        depth += d*remaining*leaf.w*fade;
                        remaining *= 1.0-leaf.w*fade;
                        continue;
                    }
                    var alpha: f32 = leaf.w*coverage*smoothstep(0.37,0.91,d)*(1.0-smoothstep(17.0,22.51,abs(root.z)));
                    if (alpha<0.009) { continue; }
                    // At the poles the order of the beds need not be the
                    // order of the hits. Preserve the nearest transparent layers.
                    var sampleLeaf: vec4f = vec4f(air(lit/leaf.w,d,ray)*alpha,alpha);
                    if (d<depths.x) {
                        depths = vec4f(d,depths.xyz);
                        lastLeaf = farLeaf;
                        farLeaf = midLeaf;
                        midLeaf = nearLeaf;
                        nearLeaf = sampleLeaf;
                    } else if (d<depths.y) {
                        depths = vec4f(depths.x,d,depths.yz);
                        lastLeaf = farLeaf;
                        farLeaf = midLeaf;
                        midLeaf = sampleLeaf;
                    } else if (d<depths.z) {
                        depths = vec4f(depths.xy,d,depths.z);
                        lastLeaf = farLeaf;
                        farLeaf = sampleLeaf;
                    } else {
                        depths.w = d;
                        lastLeaf = sampleLeaf;
                    }
                }
            }
        }
    }
    if (volume) {
        color = nearLeaf.rgb;
        depth = nearLeaf.a*depths.x;
        remaining = 1.0-nearLeaf.a;
        color += remaining*midLeaf.rgb;
        depth += remaining*midLeaf.a*depths.y;
        remaining *= 1.0-midLeaf.a;
        color += remaining*farLeaf.rgb;
        depth += remaining*farLeaf.a*depths.z;
        remaining *= 1.0-farLeaf.a;
        color += remaining*lastLeaf.rgb;
        depth += remaining*lastLeaf.a*depths.w;
        remaining *= 1.0-lastLeaf.a;
    }
    return vec4f(color+remaining*back,depth+limit*remaining);
}
fn arbor(eye: vec3f, ray: vec3f, back: vec3f, limit: f32) -> vec4f {
    var motion: f32 = vineView();
    if (motion<=0.0) { return arborLayer(eye,ray,back,limit,false); }
    var around: vec4f = arborLayer(eye,ray,back,limit,true);
    if (motion>=1.0) { return around; }
    return mix(arborLayer(eye,ray,back,limit,false),around,motion);
}
// Integrate the illuminated gaps over the depth actually visible
// between leaves. The shaft cross section is fixed in light space.

// Integrate the illuminated gaps over the depth actually visible
// between leaves. The shaft cross section is fixed in light space.
// Integrate the illuminated gaps over the depth actually visible
// between leaves. The shaft cross section is fixed in light space.
fn sunDustRest(eye: vec3f, ray: vec3f, limit: f32, jitter: f32) -> vec3f {
    var sum: f32 = 0.0;
    var slope: vec2f = sun().xz/sun().y;
    var origin: vec2f = eye.xz-eye.y*slope;
    var dir: vec2f = ray.xz-ray.y*slope;
    for (var j: i32 = 0; j < 34; j++) {
        var u: f32 = f32(j)+0.047*jitter;
        var d: f32 = 0.731+u*(0.141+0.00771*u);
        if (d>=limit) { break; }
        var uv: vec2f = origin+d*dir;
        var h: f32 = eye.y+d*ray.y;
        if (h>3.71 || h<0.0) { break; }
        var density: f32 = smoothstep(1.89,4.39,d)*(1.0-smoothstep(8.91,13.0,d));
        var lit: vec4f = shaft(eye+ray*d);
        var dx: f32 = uv.x-bendX(uv.y)-0.031;
        var beam: f32 = exp(-1.231*dx*dx);
        var w: f32 = (0.141+0.01542*u)*density*smoothstep(0.0,0.83,limit-d);
        sum += w*beam*(lit.x+0.037*lit.z)*(0.417+0.83*lit.y);
    }
    var lobe: f32 = 0.27+1.741*pow(sat(dot(ray,sun())),3.0);
    return vec3f(1.0,0.693,0.411)*sum*sq(uniforms.sunbeams)*lobe*0.487;
}

fn sunDustWorld(eye: vec3f, ray: vec3f, limit: f32, jitter: f32) -> vec3f {
    let sunDir: vec3f = sun();
    var sum: f32 = 0.0;
    let slope: vec2f = sunDir.xz / sunDir.y;
    let origin: vec2f = eye.xz - eye.y * slope;
    let dir: vec2f = ray.xz - ray.y * slope;
    var dStart: f32 = 0.0;
    if (eye.y > 4.2) {
        if (ray.y >= -0.002) { return vec3f(0.0); }
        dStart = max(0.0, (4.2 - eye.y) / ray.y);
    }
    for (var j: i32 = 0; j < 34; j++) {
        let u: f32 = f32(j) + 0.047 * jitter;
        let dRel: f32 = 0.731 + u * (0.141 + 0.00771 * u);
        let d: f32 = dStart + dRel;
        if (d >= limit) { break; }
        let h: f32 = eye.y + d * ray.y;
        if ((h > 4.2 && ray.y >= 0.0) || (h < 0.0 && ray.y <= 0.0)) { break; }
        if (h > 4.2 || h < 0.0) { continue; }
        let uv: vec2f = origin + d * dir;
        let ceilFade: f32 = 1.0 - smoothstep(3.15, 4.2, h);
        let density: f32 = smoothstep(1.89, 4.39, dRel) * (1.0 - smoothstep(8.91, 13.0, dRel)) * (1.0 - smoothstep(16.0, 24.0, d)) * ceilFade;
        let lit: vec4f = shaft(eye + ray * d);
        let dx: f32 = uv.x - bendX(uv.y) - 0.031;
        let beam: f32 = max(exp(-1.231 * dx * dx), 0.24 * exp(-0.055 * dx * dx));
        let w: f32 = (0.141 + 0.01542 * u) * density * smoothstep(0.0, 0.83, limit - d);
        sum += w * beam * (lit.x + 0.037 * lit.z) * (0.417 + 0.83 * lit.y);
    }
    let mu: f32 = dot(ray, sunDir);
    let lobe: f32 = mix(0.16, 0.27, smoothstep(-0.8, 0.0, mu)) + 1.741 * pow(sat(mu), 3.0);
    return vec3f(1.0, 0.693, 0.411) * sum * sq(uniforms.sunbeams) * lobe * 0.487;
}

fn sunDust(eye: vec3f, ray: vec3f, limit: f32, jitter: f32) -> vec3f {
    let view: f32 = vineView();
    if (view <= 0.0) { return sunDustRest(eye, ray, limit, jitter); }
    if (view >= 1.0) { return sunDustWorld(eye, ray, limit, jitter); }
    return mix(sunDustRest(eye, ray, limit, jitter), sunDustWorld(eye, ray, limit, jitter), view);
}

fn shotPetals(origin: vec3f, ray: vec3f, limit: f32, back: vec3f) -> vec3f {
    var color: vec3f = back;
    if (abs(ray.z)<0.00001) { return color; }
    var t: f32 = clockPhase();
    for (var k: i32 = 0; k<11; k++) {
        var row: f32 = floor(origin.z*0.5)+f32(k);
        if (ray.z<0.0) { row -= 2.0*f32(k); }
        var id: f32 = residue(row,12.0);
        var z: f32 = 2.0*(row+0.5)+0.31*sin(t+id);
        var d: f32 = (z-origin.z)/ray.z;
        if (d<0.54 || d>limit) { continue; }
        var p: vec3f = origin+ray*d;
        var x: f32 = p.x-bendX(z);
        var st: vec2f = vec2f(2.09*x+0.73*sin(2.0*t+id),1.71*p.y+6.0*fract(uniforms.time)+0.27*sin(t+id));
        var cell: vec2f = floor(st);
        cell.y = residue(cell.y,6.0);
        var a: f32 = hashCell(vec2i(cell+vec2f(47.0*id,0.0)));
        if (a>0.173*uniforms.petals) { continue; }
        var q: vec2f = fract(st)-vec2f(0.5)-0.29*sin(vec2f(613.0,473.0)*a+vec2f(t,2.0*t));
        var pt: vec2f = turn(q,a*317.0+t*2.0);
        var span: f32 = length(vec2f(pt.x,pt.y*(1.21+1.47*sq(cos(3.0*t+id)))));
        var edge: f32 = 0.011+0.0017*d;
        var petal: f32 = 1.0-smoothstep(0.029-edge,0.029+edge,span);
        var alpha: f32 = petal*smoothstep(0.81,1.91,d)*(1.0-smoothstep(13.7,18.7,d));
        alpha *= smoothstep(0.1,0.57,p.y)*(1.0-smoothstep(2.83,3.17,p.y));
        if (alpha>0.0) {
            color=mix(color,vec3f(0.54,0.29,0.413)*(0.67+1.79*shaft(p).x),alpha);
        }
    }
    return color;
}
// March the repeating garden in depth order. Each drifting petal
// tumbles around its own stem axis and catches light from the trellis.
fn falling(origin: vec3f, ray: vec3f, limit: f32, back: vec3f) -> vec3f {
    var movement: f32 = vineView();
    if (movement<=0.0) { return shotPetals(origin,ray,limit,back); }
    var t: f32 = clockPhase();
    var size: vec3f = vec3f(0.75,0.6,0.75);
    var sway: vec3f = vec3f(0.317*sin(t*2.0),0.073*sin(t),0.19*cos(2.0*t))*uniforms.breeze;
    var start: vec3f = (origin-sway)/size+vec3f(0.0,6.0*fract(uniforms.time),0.0);
    var cell: vec3f = floor(start);
    var positive: vec3f = step(vec3f(0.0),ray);
    var direction: vec3f = 2.0*positive-vec3f(1.0);
    var period: vec3f = size/max(abs(ray),vec3f(0.000001));
    var edge: vec3f = (cell+positive-start)*direction*period;
    var bound: f32 = min(18.7,limit);
    var sum: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    for (var k: i32 = 0; k < 60; k++) {
        var layer: f32 = residue(cell.z,32.0);
        var key: vec2f = vec2f(cell.x+47.0*layer,residue(cell.y,6.0));
        var odds: f32 = hashCell(vec2i(key));
        if (odds<0.107*uniforms.petals) {
            var a: f32 = hashCell(vec2i(key+vec2f(11.0,23.0)));
            var b: f32 = hashCell(vec2i(key+vec2f(9.0,47.0)));
            var c: f32 = hashCell(vec2i(key+vec2f(31.0,13.0)));
            var delta: vec3f = (cell+vec3f(0.207)+0.586*vec3f(a,b,c)-start)*size;
            delta += vec3f(0.079*sin(2.0*t+47.0*a),0.029*cos(t+17.0*b),0.053*cos(t+39.0*c))*uniforms.breeze;
            var d: f32 = dot(delta,ray);
            var gap: vec3f = delta-d*ray;
            if (d>0.34 && d<bound && dot(gap,gap)<0.0049) {
                var p: vec3f = origin+delta;
                var ang: f32 = 317.0*a+2.0*t;
                var roll: f32 = t+31.1*b;
                var normal: vec3f = vec3f(cos(ang)*cos(roll),sin(roll),sin(ang)*cos(roll));
                var plane: vec3f = normal-ray*dot(normal,ray);
                var lengthP: f32 = length(plane);
                var y: f32 = dot(plane,gap)/max(0.00001,lengthP);
                var aspect: f32 = 1.0+1.91*lengthP*lengthP;
                var radial: f32 = sqrt(dot(gap,gap)+y*y*(aspect*aspect-1.0));
                var blur: f32 = 0.0031+0.00107*d;
                var alpha: f32 = 1.0-smoothstep(0.013-blur,0.013+blur,radial);
                alpha *= smoothstep(0.34,1.19,d)*(1.0-smoothstep(13.7,18.7,d));
                alpha *= smoothstep(0.0,0.17,limit-d)*smoothstep(0.127,0.55,p.y)*(1.0-smoothstep(2.87,3.49,p.y));
                alpha *= 1.0-smoothstep(2.19,4.53,abs(p.x-bendX(p.z)));
                var color: vec3f = mix(vec3f(0.347,0.151,0.331),vec3f(0.653,0.371,0.531),c);
                color *= 0.417+0.37*abs(dot(normal,sun()))+1.79*shaft(p).x;
                sum += through*alpha*color;
                through *= 1.0-alpha;
            }
        }
        if (min(edge.x,min(edge.y,edge.z))>=bound || through<0.001) { break; }
        if (edge.x<=min(edge.y,edge.z)) {
            cell.x += direction.x;
            edge.x += period.x;
        } else if (edge.y<=edge.z) {
            cell.y += direction.y;
            edge.y += period.y;
        } else {
            cell.z += direction.z;
            edge.z += period.z;
        }
    }
    var flurry: vec3f = sum+through*back;
    if (movement>=1.0) { return flurry; }
    return mix(shotPetals(origin,ray,limit,back),flurry,movement);
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var hit: vec3f = carpentry(eye,ray,27.0);
    var ground: f32 = traceBed(eye+vec3f(0.0,0.0,walk()),ray,hit.x);
    var p: vec3f = eye+ground*ray;
    var base: vec3f = vec3f(0.0);
    if (ground<hit.x) { base=flagstone(p+vec3f(0.0,0.0,walk())); }
    else if (hit.y>=0.0) { base=cedar(hit,p); }
    else { base=sky(ray); }
    if (ground<hit.x || hit.y>=0.0 || vineView()<=0.0) {
        base = air(base,ground,ray);
    } else if (vineView()<1.0) {
        base = mix(air(base,ground,ray),base,vineView());
    }
    var leaves: vec4f = arbor(eye,ray,base,ground);
    var worldEye: vec3f = eye+vec3f(0.0,0.0,walk());
    var col: vec3f = falling(worldEye,ray,leaves.w,leaves.rgb);
    col += sunDust(worldEye,ray,leaves.w,fract(52.982*fract(dot(floor(uv*uniforms.resolution),vec2f(0.06711056,0.00583715)))));
    return vec4f(col,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
