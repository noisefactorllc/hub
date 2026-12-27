// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    revolve: f32,
    tide: f32,
    basalt: f32,
    rain: f32,
    patina: f32,
    ember: f32,
    storm: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var duskTex: texture_2d<f32>;
@group(0) @binding(2) var bedTex: texture_2d<f32>;
@group(0) @binding(3) var frameTex: texture_2d<f32>;
@group(0) @binding(4) var roofTex: texture_2d<f32>;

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

fn tauTime() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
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

fn brassView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = tauTime();
    return vec3f(1.671*(uniforms.travel-0.5)+0.091*cos(2.0*t),0.641+0.417*uniforms.altitude+0.037*sin(2.0*t),1.191*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.85);
    // Pass to the seaward side of the instrument at low uniforms.altitude.
    // Allow the lens to cross the rings only once it clears the finial.
    var rise: f32 = max(0.0,eye.y-3.71);
    eye.y = max(0.51,min(3.71,eye.y)+rise/(1.0+rise/15.0));
    var above: f32 = smoothstep(4.79,6.71,eye.y);
    var xRun: f32 = max(0.0,abs(eye.x)-0.99);
    var reach: f32 = mix(4.01,1.31+6.0*above,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(abs(eye.x),0.99)+xRun/(1.0+xRun/reach));
    var freeLane: f32 = max(above,1.0-smoothstep(-1.93,-0.73,eye.x));
    var zRun: f32 = max(0.0,abs(eye.z)-0.91);
    var channel: f32 = mix(7.09,4.09+7.0*freeLane,step(0.0,eye.z));
    eye.z = sign(eye.z)*(min(abs(eye.z),0.91)+zRun/(1.0+zRun/channel));
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tauTime();
    var narrow: f32 = 1.0-smoothstep(0.69,1.47,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.231);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y,1.061-0.071*narrow),0.021+0.067*(uniforms.altitude-0.371)+0.003*(uniforms.approach-0.5)-0.079*narrow);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.181*(uniforms.travel-0.5)-0.211*narrow);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn center() -> vec3f { return vec3f(1.721,2.173,7.293); }
fn solar() -> vec3f { return normalize(vec3f(-0.649,0.057,1.0)); }
fn seaLevel() -> f32 { return 0.079*(uniforms.tide-0.5)+0.013*sin(tauTime()*2.0); }
fn brassWrap(x: f32, period: f32) -> f32 {
    return x - period * floor(x / period);
}

fn brassRingNoise(p: vec2f, period: f32) -> f32 {
    var cell: vec2f = floor(p);
    var frac: vec2f = fract(p);
    frac = frac * frac * (vec2f(3.0) - 2.0 * frac);
    var x0: f32 = brassWrap(cell.x, period);
    var x1: f32 = brassWrap(cell.x + 1.0, period);
    var a: f32 = hashCell(vec2i(vec2f(x0, cell.y)));
    var b: f32 = hashCell(vec2i(vec2f(x1, cell.y)));
    var c: f32 = hashCell(vec2i(vec2f(x0, cell.y + 1.0)));
    var d: f32 = hashCell(vec2i(vec2f(x1, cell.y + 1.0)));
    return mix(mix(a, b, frac.x), mix(c, d, frac.x), frac.y);
}

fn brassRingFbm3(q: vec2f, period: f32) -> f32 {
    var p: vec2f = q;
    var per: f32 = period;
    var amp: f32 = 0.54;
    var acc: f32 = 0.0;
    for (var i: i32 = 0; i < 3; i++) {
        acc += amp * brassRingNoise(p, per);
        p = vec2f(p.x * 2.0 + 0.31 * per, p.y * 2.03 + 6.41);
        per *= 2.0;
        amp *= 0.5;
    }
    return acc;
}

fn brassFbm3(q: vec2f) -> f32 {
    var p: vec2f = q;
    var amp: f32 = 0.54;
    var acc: f32 = 0.0;
    for (var i: i32 = 0; i < 3; i++) {
        acc += amp * noise2(p);
        p = vec2f(1.63 * p.x - 1.25 * p.y, 1.25 * p.x + 1.63 * p.y) + vec2f(8.31, 3.17);
        amp *= 0.5;
    }
    return acc;
}

// Isotropic 3D unit-sphere starfield (2x2x2 integer lattice): crisp across poles and 180 wrap.
fn brassStars3D(d: vec3f) -> vec3f {
    var scale: f32 = 144.0;
    var p: vec3f = d * scale;
    var base: vec3f = floor(p - vec3f(0.5));
    var acc: vec3f = vec3f(0.0);
    for (var ix: i32 = 0; ix < 2; ix++) {
        for (var iy: i32 = 0; iy < 2; iy++) {
            for (var iz: i32 = 0; iz < 2; iz++) {
                var cell: vec3f = base + vec3f(f32(ix), f32(iy), f32(iz));
                var hA: vec2f = vec2f(cell.x + cell.z * 73.0, cell.y + cell.z * 191.0);
                var seed: f32 = hashCell(vec2i(hA));
                if (seed > 0.969) {
                    var jx: f32 = hashCell(vec2i(hA + vec2f(19.0, 43.0)));
                    var jy: f32 = hashCell(vec2i(hA + vec2f(59.0, 97.0)));
                    var jz: f32 = hashCell(vec2i(hA + vec2f(83.0, 137.0)));
                    var starDir: vec3f = normalize(cell + vec3f(0.18) + 0.64 * vec3f(jx, jy, jz));
                    var dAng: f32 = length(d - starDir) * scale;
                    var core: f32 = bell(dAng * 5.8);
                    var mag: f32 = smoothstep(0.969, 1.0, seed);
                    acc += vec3f(0.731, 0.891, 1.17) * core * mag;
                }
            }
        }
    }
    return acc;
}

fn brassSkyAuthored(d: vec3f) -> vec3f {
    if (d.y < -0.011) { return vec3f(0.019, 0.031, 0.057); }
    var a: f32 = 0.0;
    if (dot(d.xz, d.xz) > 0.000000001) { a = atan2(d.x, d.z); }
    var w: f32 = (2.0 * step(0.0, a) - 1.0) * (sqrt(1.217 * 1.217 + 7.6983706 * abs(a)) - 1.217) / 3.8491853;
    var v: f32 = (sqrt(0.371 * 0.371 + 2.516 * abs(d.y)) - 0.371) / 1.258;
    var xPixel: f32 = abs(w) * 960.0;
    var yPixel: f32 = v * 576.0;
    xPixel = min(xPixel, 416.0) + max(0.0, xPixel - 416.0) / 4.25;
    yPixel = min(yPixel, 384.0) + max(0.0, yPixel - 384.0) / 3.0;
    var q: vec2f = vec2f(543.5 + (2.0 * step(0.0, w) - 1.0) * xPixel, clamp(yPixel - 0.5, 0.0, 446.991));
    var f: vec2f = fract(q);
    var u: i32 = (i32(floor(q.x)) + 1088) % 1088;
    var j: i32 = (u + 1) % 1088;
    var y: i32 = i32(q.y);
    var b: vec3f = mix(textureLoad(duskTex, vec2i(u, y), 0).rgb, textureLoad(duskTex, vec2i(j, y), 0).rgb, f.x);
    var c: vec3f = mix(textureLoad(duskTex, vec2i(u, y + 1), 0).rgb, textureLoad(duskTex, vec2i(j, y + 1), 0).rgb, f.x);
    return mix(b, c, f.y);
}

fn brassSkyVista(d: vec3f) -> vec3f {
    if (d.y < -0.016) { return vec3f(0.019, 0.031, 0.057); }
    var y: f32 = max(0.0, d.y);
    var t: f32 = tauTime();
    var sunDir: vec3f = solar();
    var sunXZ: vec2f = normalize(sunDir.xz);
    var horizLen: f32 = length(d.xz);
    var dirXZ: vec2f = vec2f(0.0, 1.0);
    if (horizLen > 0.00001) { dirXZ = d.xz / horizLen; }
    var sunAzDot: f32 = dot(dirXZ, sunXZ);
    var duskDist: f32 = sqrt(max(0.0, 2.0 - 2.0 * sunAzDot));
    var duskGate: f32 = smoothstep(0.0, 0.08, horizLen);
    var warmth: f32 = bell(duskDist * 4.113) * bell(11.71 * (y - 0.049)) * duskGate;
    var sunSide: f32 = sat(0.5 + 0.5 * sunAzDot);

    // Coherent 360-degree rain-lit twilight sky dome with subtle east-west dusk gradient
    var lowSky: vec3f = mix(vec3f(0.078, 0.148, 0.289), vec3f(0.119, 0.217, 0.391), sunSide);
    var skyCol: vec3f = mix(lowSky, vec3f(0.013, 0.041, 0.117), 1.0 - exp(-8.91 * y));
    skyCol += vec3f(0.047, 0.021, 0.009) * warmth;
    var sunDisc: f32 = bell(91.0 * length(vec2f(duskDist, y - 0.057))) * duskGate;
    skyCol += vec3f(0.211, 0.031, 0.011) * sunDisc;

    // Single true 3D crescent moon in the western sky (strictly front hemisphere, zero rear duplicate)
    var moonDir: vec3f = normalize(vec3f(-0.519, 0.281, 0.807));
    var moonDot: f32 = dot(d, moonDir);
    var moonOcc: f32 = 1.0;
    var moonGlow: vec3f = vec3f(0.0);
    if (moonDot > 0.0) {
        var moonRight: vec3f = normalize(cross(vec3f(0.0, 1.0, 0.0), moonDir));
        var moonUp: vec3f = cross(moonDir, moonRight);
        var moonLoc: vec2f = vec2f(dot(d - moonDir, moonRight), dot(d - moonDir, moonUp));
        var mDist: f32 = length(moonLoc);
        var lunar: f32 = 1.0 - smoothstep(0.0103, 0.0127, mDist);
        var cut: f32 = smoothstep(0.0103, 0.0127, length(moonLoc - vec2f(0.0013, 0.0019)));
        moonOcc = 1.0 - lunar;
        moonGlow = vec3f(2.71, 2.319, 2.017) * lunar * cut + vec3f(0.041, 0.071, 0.121) * bell(mDist * 21.1);
    }

    // Seam-free 2D Cartesian dome projection for rain-heavy dusk storm clouds
    var cover: f32 = 0.0;
    var cloudVal: f32 = 0.0;
    var fineVal: f32 = 0.0;
    var tuftVal: f32 = 0.0;
    var crestVal: f32 = 0.0;
    var hazeVal: f32 = 0.0;
    var flow: vec2f = turn(vec2f(0.24, 0.065), t);
    if (y < 0.56) {
        var plane: vec2f = d.xz / (0.28 + 1.35 * y);
        var windP: vec2f = vec2f(plane.x * 0.86 - plane.y * 0.51, plane.x * 0.51 + plane.y * 0.86);
        hazeVal = brassFbm3(windP * 1.45 + flow);
        var pCloud: vec2f = windP * vec2f(2.35, 3.85) + vec2f(0.95 * hazeVal, -0.55 * hazeVal);
        cloudVal = brassFbm3(pCloud * 1.25 + flow);
        fineVal = brassFbm3(pCloud * 3.85 + vec2f(0.95 * cloudVal) + flow);
        tuftVal = noise2(pCloud * 9.8 + vec2f(1.15 * fineVal) + flow);
        var fineMix: f32 = 0.72 * fineVal + 0.28 * tuftVal;
        var rolls: f32 = 0.42 * cloudVal + 0.38 * hazeVal + 0.20 * fineMix;
        var deck: f32 = 0.391 + 0.171 * uniforms.storm - 0.055 * bell((y - 0.185) * 5.8);
        var windowGap: f32 = bell(duskDist * 6.1) * bell((y - 0.029) * 71.0) * duskGate;
        crestVal = brassFbm3(vec2f(windP.x * 4.4 + 0.65 * hazeVal, y * 36.0 + 0.9 * fineMix) + flow);
        cover = smoothstep(deck, deck + 0.135, rolls + 0.145 * crestVal - 0.091 * windowGap);
        cover *= (0.92 + 0.08 * tuftVal) * (1.0 - smoothstep(0.27, 0.55, y));

        var vapor: vec3f = vec3f(0.011, 0.027, 0.073) * (0.57 + 0.79 * fineMix);
        vapor += vec3f(0.13, 0.191, 0.311) * sq(sat(1.79 - 2.37 * rolls)) * fineMix * (0.68 + 0.32 * sunSide);
        vapor += vec3f(0.191, 0.079, 0.011) * warmth * sq(fineMix + 0.171);
        skyCol = mix(skyCol, vapor, cover);
        skyCol += vec3f(0.049, 0.091, 0.171) * sq(crestVal) * cover;
        skyCol += vec3f(2.117, 0.417, 0.011) * windowGap * (0.691 - 0.571 * cover) * crestVal;

        var tear: f32 = smoothstep(0.371, 0.691, crestVal + 0.311 * (tuftVal - 0.5));
        var beam: f32 = bell((y - 0.031 + 0.013 * (hazeVal - 0.611)) * 137.0) * bell(duskDist * 6.73) * duskGate;
        skyCol += vec3f(1.337, 0.333, 0.017) * beam * (1.0 - tear);
        skyCol += vec3f(3.791, 0.617, 0.011) * bell((y - 0.031) * 193.31) * bell(duskDist * 71.0) * duskGate;
    }

    // Crisp 3D stars visible through gaps in the storm deck and across the open zenith
    var starVis: f32 = smoothstep(0.04, 0.18, y) * (1.0 - cover) * moonOcc;
    if (starVis > 0.01) {
        skyCol += brassStars3D(d) * starVis;
    }
    skyCol += moonGlow * (1.0 - 0.72 * cover);

    // Detailed 360-degree layered offshore coastal silhouettes, sea arch, and rain-misted breakers
    if (y < 0.285 && horizLen > 0.00001) {
        var az: f32 = atan2(d.x, d.z);
        var uRing: f32 = fract(az * 0.15915494309 + 0.5);
        // Keep the sunset channel (-0.58 rad) open while raising coastal headlands east/behind and skerries west
        var sunsetGap: f32 = abs(brassWrap(az + 0.58 + 3.14159265359, 6.28318530718) - 3.14159265359);
        var openChannel: f32 = smoothstep(0.08, 0.46, sunsetGap);
        var mainlandFlank: f32 = sat(0.5 + 0.5 * dot(dirXZ, normalize(vec2f(0.84, 0.54))));
        var rearStacks: f32 = sat(0.5 + 0.5 * dot(dirXZ, normalize(vec2f(-0.35, -0.94))));

        var atmosphere: f32 = 0.0;
        var cliffs: vec3f = vec3f(0.0);
        var through: f32 = 1.0;
        for (var j: i32 = 0; j < 4; j++) {
            var k: i32 = 3 - j;
            var layer: f32 = f32(k);
            var massFreq: f32 = 6.0 + 2.0 * layer;
            var ridge: f32 = brassRingFbm3(vec2f(uRing * massFreq + 0.19 * layer, 7.3 * layer + 1.1), massFreq);
            var detailFreq: f32 = 28.0 + 8.0 * layer;
            var scree: f32 = brassRingFbm3(vec2f(uRing * detailFreq + 0.37 * ridge, 3.9 * layer + 2.5), detailFreq);

            // Mainland east headland rises taller; rear & western quadrants form discrete layered sea stacks & islands
            var stackGate: f32 = smoothstep(0.32 - 0.22 * mainlandFlank - 0.08 * rearStacks, 0.64 - 0.14 * mainlandFlank, ridge);
            var baseH: f32 = (0.032 + 0.088 * ridge + 0.125 * mainlandFlank * smoothstep(0.28, 0.75, ridge) - 0.022 * layer + 0.028 * (scree - 0.5));
            var h: f32 = baseH * openChannel * stackGate;

            // Preserve the iconic basalt sea arch near az = -0.371 on the nearest headland stratum
            var archAz: f32 = abs(brassWrap(az + 0.371 + 3.14159265359, 6.28318530718) - 3.14159265359);
            if (k == 0) {
                var spur: f32 = bell(archAz * 26.0) * 0.062 + bell((az + 0.467) * 62.0) * 0.028;
                h = max(h, spur * (0.75 + 0.45 * scree));
                var archCut: f32 = length(vec2f(archAz * 33.0, (y - 0.009) * 27.0));
                if (archCut < 0.619 + 0.199 * scree) { continue; }
            }

            // Vary the crown and exposed flanks with the same uniforms.basalt
            // joints so the island profile holds up under a long lens.
            var stepCount: f32 = 631.0+layer*104.0;
            var flute: f32 = uRing*stepCount+0.271*layer+0.417*scree+0.377*sin(6.2831853*uRing*79.0);
            var column: f32 = floor(flute);
            var rise: f32 = brassRingNoise(vec2f(column,11.0+layer),stepCount);
            var edge: f32 = smoothstep(0.0,0.071,abs(fract(flute)-0.5));
            var crest: f32 = brassRingFbm3(vec2f(uRing*237.0,0.49+layer*3.1),237.0);
            var crown: f32 = (crest-0.5)*0.021+(rise-0.5)*0.008;
            h += (crown-0.004*(1.0-edge))*smoothstep(0.0,0.053,h);
            if (k>0) { h *= smoothstep(0.023,0.087,archAz); }
            var z: f32 = h - y;
            if (z <= 0.0) { continue; }
            var cliffPer: f32 = 64.0 - 8.0 * layer;
            var facets: f32 = brassRingFbm3(vec2f(uRing * cliffPer + y * 11.4 + 0.45 * ridge, y * 58.0 + 3.1 * layer), cliffPer);
            var seams: f32 = brassRingNoise(vec2f(uRing * cliffPer * 2.0 + 0.35 * facets, y * 135.0 + 5.7 * layer), cliffPer * 2.0);
            var light: f32 = smoothstep(0.33, 0.691, facets + 0.311 * (seams - 0.5));
            var ledge: f32 = bell((z - 0.019) * 63.1) * sq(seams);

            var rock: vec3f = vec3f(0.013, 0.033, 0.053) * (0.371 + light);
            rock += vec3f(0.071, 0.109, 0.089) * ledge;
            // Warm ember sunset rim catching west-facing cliff shoulders near the sunset window
            rock += vec3f(0.16, 0.058, 0.016) * warmth * smoothstep(0.0, 0.04, z) * (1.0 - smoothstep(0.015, 0.09, z));
            var bank: f32 = bell((z + 0.057 * hazeVal - 0.071) * 51.13);
            var vapor: f32 = smoothstep(0.311, 0.719, 0.471 * cloudVal + 0.391 * crestVal + 0.269 * seams);
            rock += vec3f(0.067, 0.097, 0.157) * bank * vapor * (0.179 + 0.73 * tuftVal);
            rock += vec3f(0.037, 0.061, 0.113) * (0.719 - 0.217 * layer) * (0.65 + 0.35 * sunSide);

            var seam: f32 = 1.0-smoothstep(0.021,0.111,abs(fract(flute+y*2.7+0.37*seams)-0.5));
            var stone: f32 = brassRingFbm3(vec2f(uRing*1361.0+1.71*facets+y*41.1,y*193.0+0.27*ridge),1361.0);
            var diffuse: f32 = (0.43+0.31*rise+0.39*stone)*(1.0-0.27*seam);
            rock *= diffuse;
            rock += vec3f(0.121,0.121,0.133)*bell(z*311.0)*(0.29+0.71*stone)*rise;
            rock += vec3f(0.041,0.047,0.069)*smoothstep(0.43,0.77,stone)*bell((z-0.029)*21.0);
            var coverage: f32 = smoothstep(0.0, 0.00171, z);
            cliffs += through * coverage * rock;
            through *= 1.0 - coverage;
            atmosphere = 1.0 - through;
            if (through <= 0.001) { break; }
        }
        skyCol = skyCol * through + cliffs;
        var foot: f32 = bell((y - 0.003) * 103.1) * atmosphere;
        var breakers: f32 = smoothstep(0.48, 0.73, 0.32 * fineVal + 0.20 * crestVal + 0.48 * brassRingNoise(vec2f(uRing * 96.0 + 0.2 * flow.x, y * 340.0 + flow.y), 96.0));
        skyCol += vec3f(0.041, 0.073, 0.117) * foot * breakers;
        skyCol += vec3f(0.071, 0.111, 0.179) * atmosphere * bell((y - 0.021) * 39.1) * sq(cloudVal);
    }

    // Smooth blend below y = 0 to match distant wet ocean horizon without a seam
    if (d.y < 0.0) {
        skyCol = mix(skyCol, vec3f(0.019, 0.031, 0.057), smoothstep(0.0, 0.016, -d.y));
    }
    return skyCol;
}

fn sky(d: vec3f) -> vec3f {
    var motion: f32 = brassView();
    var authored: vec3f = vec3f(0.0);
    if (motion < 1.0) { authored = brassSkyAuthored(d); }
    if (motion <= 0.0) { return authored; }
    var vista: vec3f = brassSkyVista(d);
    if (motion >= 1.0) { return vista; }
    return mix(authored, vista, motion);
}

fn sphereAt(p: vec3f, ray: vec3f, r: f32) -> f32 {
    var m: f32 = -dot(ray,p);
    var h: vec3f = p+m*ray;
    var d: f32 = r*r-dot(h,h);
    if (d<0.0) { return 1000.0; }
    var first: f32 = m-sqrt(d);
    if (brassView()>0.0 && first<0.0 && m+sqrt(d)<=0.0) { return 1000.0; }
    return first;
}
// Shore clusters share the same positions for attachment and shade.
fn anemone(p: vec2f, root: vec2f, scale: f32) -> vec3f {
    var q: vec2f = (p-root)/scale;
    var r: f32 = length(q);
    if (r>1.0) { return vec3f(0.0); }
    var a: f32 = atan2(q.y,q.x+0.000001)+0.11*sin(tauTime()+r*4.311);
    var fine: f32 = noise2(q*9.13);
    var tips: f32 = pow(sat(0.5+0.5*cos(31.0*a+2.11*fine)),2.7);
    var rim: f32 = 1.0-smoothstep(0.49,0.91,r+0.31*(fine-0.57));
    var rays: f32 = tips*rim*smoothstep(0.071,0.29,r);
    var core: f32 = bell((r-0.239)*21.11);
    return vec3f(0.013,0.437,0.939)*(0.19*rim+1.73*core+1.31*rays);
}
fn shoal(id: f32) -> vec2f {
    if (id>=14.0 && id<32.0) {
        var groupIndex: f32 = floor((id-14.0)/3.0);
        var offset: f32 = id-15.0-3.0*groupIndex;
        var rock: vec2f = vec2f(1.49,-1.93);
        if (groupIndex==1.0) { rock = vec2f(-0.71,-1.91); }
        if (groupIndex==2.0) { rock = vec2f(-1.43,-3.87); }
        if (groupIndex==3.0) { rock = vec2f(1.44,-4.53); }
        if (groupIndex==4.0) { rock = vec2f(-1.92,-6.68); }
        if (groupIndex==5.0) { rock = vec2f(0.57,-7.93); }
        var arc: f32 = 2.39996*groupIndex;
        var axis: vec2f = vec2f(cos(arc),sin(arc));
        return rock+0.159*offset*axis+0.079*sin(3.731*id)*vec2f(-axis.y,axis.x);
    }
    var group: f32 = floor(id/3.0);
    var off: f32 = id-group*3.0;
    var base: vec2f = vec2f(-0.271,1.791);
    if (group==1.0) { base = vec2f(0.011,2.931); }
    if (group==2.0) { base = vec2f(2.031,2.119); }
    if (group==3.0) { base = vec2f(2.271,3.713); }
    if (id==12.0) { base = vec2f(0.311,4.731); }
    return base+vec2f(0.091*sin(3.731*id),0.149*(off-1.0));
}
// Overlapping conical shells, bunched at the high water mark.
fn shoreCups(q: vec2f, p: vec3f, n: vec3f, ray: vec3f, depth: f32) -> vec3f {
    var salt: f32 = smoothstep(0.47,0.71,noise2(q*5.37)+0.091*noise2(q*13.19));
    var amount: f32 = salt*(1.0-smoothstep(0.13,0.43,p.y))*(1.0-smoothstep(0.57,0.931,n.y));
    if (amount<0.011 || depth>8.71) { return vec3f(0.0); }
    if (brassView()>0.0) { amount *= 1.0-brassView()*smoothstep(6.1,8.71,depth); }
    var uv: vec2f = q*26.79+vec2f(0.137*noise2(q*47.0));
    var cell: vec2f = floor(uv);
    var brightest: f32 = 0.0;
    var nearest: f32 = 11.0;
    for (var i: i32 = 0; i<9; i++) {
        var key: vec2f = cell+vec2f(f32(i%3),f32(i/3))-vec2f(1.0);
        var a: f32 = hashCell(vec2i(key));
        var b: f32 = hashCell(vec2i(key+vec2f(0.0,131.0)));
        var offset: vec2f = fract(uv)-key+cell-vec2f(0.213)-vec2f(a,b)*0.571;
        var delta: vec2f = offset/(0.39+0.41*b);
        var r: f32 = length(delta);
        var foot: f32 = 1.0-smoothstep(0.61,1.019,r);
        var glow: f32 = sat(0.61-0.491*delta.x+0.497*delta.y);
        var teeth: f32 = 0.719+0.281*cos(31.719*dot(delta,vec2f(b,a)));
        var wall: f32 = foot*smoothstep(0.117,0.251,r)*glow*teeth;
        if (r<nearest) {
            nearest = r;
            brightest = (wall+0.47*bell((r-0.319)*13.1))*(0.419+0.79*a);
        }
    }
    return vec3f(0.291,0.211,0.137)*brightest*amount;
}

// Small colonies on both sides of the channel live at bed depth. Evaluate
// them at the refracted point used for gravel, including through ripples.
fn tidalPolyps(floorPos: vec2f) -> vec3f {
    var motion: f32 = brassView();
    if (motion<=0.0 || floorPos.y> -1.0) { return vec3f(0.0); }
    var color: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j<7; j++) {
        var root: vec2f = vec2f(0.21,-2.27);
        if (j==1) { root = vec2f(-2.63,-3.91); }
        if (j==2) { root = vec2f(-0.51,-4.21); }
        if (j==3) { root = vec2f(3.98,-4.75); }
        if (j==4) { root = vec2f(-0.72,-6.4); }
        if (j==5) { root = vec2f(-0.969,-8.31); }
        if (j==6) { root = vec2f(6.41,-5.07); }
        var local: vec2f = floorPos-root;
        if (dot(local,local)>0.33) { continue; }
        var id: f32 = f32(j);
        var seed: f32 = hashCell(vec2i(vec2f(id,91.0)));
        var bed: vec2f = turn(local,2.39996*id);
        var cluster: vec3f = anemone(bed,vec2f(0.0),0.111+0.061*seed);
        cluster += anemone(bed,vec2f(0.193,-0.098),0.093+0.031*seed);
        cluster += anemone(bed,vec2f(-0.147,0.189),0.077);
        color += cluster*vec3f(1.19,0.81+0.37*seed,1.0-0.29*seed);
    }
    return color*motion;
}

fn oxide(p: vec3f, n: vec3f, ray: vec3f, marks: f32) -> vec3f {
    var uv: vec2f = vec2f(p.x+0.73*p.z,p.y-0.611*p.z);
    var grain: f32 = noise2(uv*81.0);
    var age: f32 = fbm(uv*3.91+vec2f(0.031*grain));
    var salt: f32 = smoothstep(0.57,0.711,age+0.217*(uniforms.patina-0.5)+0.073*(grain-0.531));
    var face: vec3f = normalize(n+vec3f(grain-0.5,age-0.5,grain-0.5)*(0.009+0.053*salt));
    var r: vec3f = reflect(ray,face);
    var delta: vec3f = center()-p;
    var g: vec3f = normalize(delta);
    var lamp: f32 = (0.317+2.31*uniforms.ember)/(0.711+dot(delta,delta));
    var warm: vec3f = vec3f(1.0,0.371,0.049);
    var view: f32 = sat(-dot(face,ray));
    var diffuse: f32 = sat(dot(face,g));
    var sheen: f32 = pow(sat(dot(r,g)),mix(43.0,17.0,salt));
    var f: f32 = pow(1.0-view,4.1);
    var metal: vec3f = mix(vec3f(0.61,0.311,0.091),vec3f(0.99,0.779,0.317),age);
    metal = mix(metal,vec3f(0.11,0.191,0.179),salt);
    var reflected: vec3f = mix(metal,vec3f(1.0),f);
    var slit: f32 = bell((r.x+0.219)*13.73)*sat(r.z)+bell((r.y+0.331)*15.0);
    var skyLight: f32 = bell((r.y-0.59)*6.9)*(0.791+0.191*grain);
    var env: vec3f = sky(r)*0.611+vec3f(0.137,0.239,0.471)*skyLight;
    env += warm*(slit*0.671+0.211*bell((r.x-0.713)*6.91));
    var c: vec3f = 1.17*reflected*env+metal*(0.013+0.059*sat(face.y));
    c += warm*lamp*(0.247*diffuse+6.73*sheen)*(1.0-0.817*salt);
    c += vec3f(1.371,0.771,0.291)*f*(0.131+0.111*grain);
    c *= (0.419+0.957*age)*(0.971+0.051*grain);
    var light: f32 = smoothstep(0.071,0.39,c.y);
    var ink: vec3f = mix(warm*0.479,vec3f(0.013,0.009,0.003),light);
    return mix(c,ink,sat(1.171*marks));
}
fn jewel(p: vec3f, n: vec3f, ray: vec3f, id: f32) -> vec3f {
    var inside: vec3f = refract(ray,n,0.691);
    var w: vec3f = reflect(ray,n);
    var q: vec3f = p-center();
    var t: f32 = tauTime();
    var a: f32 = fbm(vec2f(6.711*q.x+inside.x*1.771,3.671*q.y+inside.y)+vec2f(0.311*sin(t),0.471*cos(t)));
    var amber: f32 = fbm(q.xy*21.17+vec2f(3.711*a));
    var caustic: f32 = bell((a+0.217*amber-0.671)*41.19);
    var light: f32 = 0.43+1.371*uniforms.ember;
    var spark: vec3f = vec3f(1.0,0.331,0.013);
    var fresnel: f32 = pow(sat(1.0+dot(ray,n)),3.171);
    var c: vec3f = spark*light*(0.013+0.937*caustic+sq(a)*0.331+0.411*sq(sat(-n.y)));
    c += vec3f(0.41,0.11,0.017)*pow(sat(dot(n,normalize(vec3f(-0.371,-0.57,-0.611)))),9.71);
    c *= 0.271+1.171*sq(amber+0.271);
    c += sky(w)*vec3f(0.471,0.191,0.071)*(0.239+fresnel);
    c += vec3f(0.491,0.217,0.061)*bell((n.y+0.23*a-0.31)*41.73)*sq(amber);
    c += vec3f(2.19,2.39,3.71)*pow(sat(dot(w,normalize(vec3f(-0.391,0.791,-0.41)))),37.1);
    var core: vec3f = vec3f(0.0,-0.411,0.0);
    var local: vec3f = n-core;
    var dist: f32 = length(local-dot(local,inside)*inside);
    c += vec3f(3.91,1.191,0.071)*light*(0.319*bell(dist*3.13)+1.31*bell(dist*11.731));
    c += vec3f(0.711,0.177,0.013)*pow(sat(-n.y),2.0)*sq(0.371+amber);
    var exitPoint: vec3f = n-2.0*inside*dot(n,inside);
    var outgoing: vec3f = refract(inside,-exitPoint,1.447);
    if (id<9.5) {
        var stripe: f32 = 0.0;
        for (var i: i32 = 0; i<4; i++) {
            var plane: vec3f = textureLoad(frameTex,vec2i(2,i),0).xyz;
            var angle: f32 = dot(plane,outgoing+0.217*exitPoint);
            stripe += bell((abs(angle)-0.031)*69.1);
        }
        c = mix(c,c*0.19,sat(stripe*0.691));
        c += spark*(0.791*caustic+0.391*sq(sat(-n.y)))*light;
        c += vec3f(0.791,0.419,0.117)*(0.319+0.481*amber)*fresnel;
    } else {
        c += vec3f(4.13,1.131,0.137)*sq(sq(sat(dot(-ray,n))))*uniforms.ember;
    }
    return c;
}

// Annular bronze ribs. The outer cylinder is clipped by the end faces
// before cutting the inner cylinder, preserving both sides of each band.
fn instrument(eye: vec3f, ray: vec3f, scene: vec4f) -> vec4f {
    var origin: vec3f = eye-center();
    var nearT: f32 = sphereAt(origin,ray,2.191);
    if (nearT>scene.a || (nearT<0.0 && (brassView()<=0.0 || dot(origin,origin)>sq(2.191)))) { return scene; }
    var depth: f32 = scene.a;
    var id: i32 = -1;
    var normal: vec3f = vec3f(0.0);
    var mark: f32 = 0.0;
    var gem: vec3f = vec3f(0.0);
    var radius: f32 = 0.331;
    var glass: f32 = sphereAt(origin,ray,radius);
    if (glass<depth) { id=9; depth=glass; }
    for (var k: i32 = 0; k<6; k++) {
        var az: vec4f = textureLoad(frameTex,vec2i(0,k),0);
        var up: vec4f = textureLoad(frameTex,vec2i(1,k),0);
        var axis: vec4f = textureLoad(frameTex,vec2i(2,k),0);
        var n: vec3f = axis.xyz;
        var z: f32 = dot(origin,n);
        var dz: f32 = dot(ray,n);
        var p: vec3f = origin-z*n;
        var d: vec3f = ray-dz*n;
        var f: f32 = max(0.0000001,dot(d,d));
        var mid: f32 = -dot(p,d)/f;
        var foot: vec3f = p+mid*d;
        var r2: f32 = dot(foot,foot);
        var ro: f32 = az.w+up.w;
        var ri: f32 = az.w-up.w;
        var os: f32 = ro*ro-r2;
        var hole: f32 = ri*ri-r2;
        if (os>0.0) {
            var span: f32 = sqrt(os/f);
            var gap: f32 = sqrt(max(0.0,hole)/f);
            var inv: f32 = (2.0*step(0.0,dz)-1.0)/max(0.00000001,abs(dz));
            var start: f32 = -z*inv-axis.w*abs(inv);
            var endT: f32 = -z*inv+axis.w*abs(inv);
            var t: f32 = max(mid-span,start);
            if (t>mid-gap && t<mid+gap) { t=mid+gap; }
            if (t<min(depth,min(endT,mid+span)) && t>0.0) {
                id=k;
                depth=t;
                var q: vec3f = origin+ray*t;
                var v: f32 = dot(q,n);
                var u: vec3f = q-v*n;
                var r: f32 = length(u);
                var a: vec3f = normalize(u)*(2.0*step(az.w,r)-1.0);
                var bevel: f32 = smoothstep(-0.011,0.011,abs(v)-axis.w-abs(r-az.w)+up.w);
                normal = normalize(mix(a,n*(2.0*step(0.0,v)-1.0),bevel)+vec3f(0.000001));
                var phi: f32 = atan2(dot(u,up.xyz),dot(u,az.xyz));
                var angle: f32 = phi/6.283185307+0.5;
                var divisions: f32 = angle*144.0;
                var tick: f32 = abs(fract(divisions+0.5)-0.5);
                var coord: f32 = sat(abs(r-az.w)/up.w);
                var edge: f32 = mix(sat(abs(v)/axis.w),coord,bevel);
                var footprint: f32 = clamp(t*11.11/uniforms.resolution.y,0.01,0.411);
                var lateral: f32 = mix(v/axis.w,(r-az.w)/up.w,bevel);
                var major: f32 = 1.0-smoothstep(0.011,0.031,abs(fract(divisions/12.0+0.5)-0.5));
                var midTick: f32 = 1.0-smoothstep(0.031,0.071,abs(fract(divisions/3.0+0.5)-0.5));
                var reach: f32 = -0.37+0.39*midTick+0.711*major;
                var etch: f32 = (1.0-smoothstep(0.031,0.091+footprint,tick))*(1.0-smoothstep(reach-0.091,reach+0.091,lateral))*smoothstep(-1.0,-0.81,lateral);
                etch *= 0.131/(footprint+0.093);
                var rivet: f32 = length(vec2f((edge-0.33)*1.31,(fract(angle*24.0+0.5)-0.5)*3.91));
                etch += 0.919*bell(rivet*4.71);
                mark = 0.931*etch+0.231*bell((edge-0.89)*17.3);
                if (k>=2) { mark *= 0.19; }
            }
        }
        if (k<4) {
            var a: f32 = tauTime()+1.217*f32(k)+2.11*uniforms.revolve;
            if (k==0) { a=0.193; }
            var pin: vec3f = (az.xyz*cos(a)+up.xyz*sin(a))*az.w;
            for (var j: i32 = 0; j<2; j++) {
                var bead: vec3f = pin*(2.0*f32(j)-1.0);
                var size: f32 = 0.057-0.004*f32(k);
                if (k==0) {
                    var axisDir: vec3f = normalize(bead);
                    var seat: vec3f = bead+axisDir*0.079;
                    var socket: f32 = sphereAt(origin-seat,ray,0.131);
                    if (socket<depth) {
                        id = 7;
                        depth = socket;
                        normal = normalize(origin+ray*socket-seat);
                        mark = 0.719*bell((dot(axisDir,normal)-0.431)*41.71);
                    }
                    bead += axisDir*0.141;
                    size = 0.081;
                }
                var t: f32 = sphereAt(origin-bead,ray,size);
                if (t<depth) { id=10+k; depth=t; gem=bead; radius=size; }
            }
        }
    }
    // Extend the pedestal through the globe. The rocking rings clear this axis.
    var axis: vec3f = normalize(vec3f(-0.437,1.0,0.417));
    var apex: vec3f = axis*0.47;
    var collar: f32 = sphereAt(origin-apex,ray,0.107);
    if (collar<depth) {
        depth = collar;
        id = 7;
        normal = normalize(origin+ray*depth-apex);
        mark = 0.357*bell(dot(normal,axis)*7.11);
    }
    var finial: vec3f = axis*1.819;
    var capT: f32 = sphereAt(origin-finial,ray,0.083);
    if (capT<depth) {
        depth = capT;
        normal = normalize(origin+capT*ray-finial);
        id = 7;
        mark = 0.41;
    }
    var foot: vec3f = origin-axis*dot(origin,axis);
    var delta: vec3f = ray-axis*dot(ray,axis);
    var scale: f32 = max(0.00000001,dot(delta,delta));
    var m: f32 = -dot(foot,delta)/scale;
    var radial: vec3f = foot+delta*m;
    var disc: f32 = sq(0.019)-dot(radial,radial);
    if (disc>0.0) {
        var t: f32 = m-sqrt(disc/scale);
        var y: f32 = dot(origin+t*ray,axis);
        if (t>0.0 && t<depth && y<1.819 && y> -0.281) {
            id=7;
            normal=normalize(foot+t*delta);
            mark=0.21;
            depth=t;
        }
    }
    if (id<0) { return scene; }
    var p: vec3f = eye+depth*ray;
    if (id>=9) {
        var n: vec3f = normalize(p-center()-gem);
        return vec4f(jewel(p,n,ray,f32(id)),depth);
    }
    var brass: vec3f = oxide(p,normal,ray,mark);
    if (id>=4 && id<=5) { brass *= 0.59; }
    if (id<=1) {
        var side: f32 = abs(dot(normal,textureLoad(frameTex,vec2i(2,id),0).xyz));
        var burnish: f32 = 0.39+0.611*sat(0.31+normal.y-0.71*normal.x);
        brass += vec3f(0.147,0.091,0.047)*side*burnish;
        brass += vec3f(0.111,0.147,0.207)*side*sat(normal.y);
    }
    return vec4f(brass,depth);
}
fn spindle(p: vec3f) -> f32 {
    var y: f32 = p.y;
    var radial: f32 = length(p.xz);
    var r: f32 = 0.217+0.541*exp(-5.19*max(0.0,y-0.43));
    r += 0.021*cos(33.1*y)+0.097*bell((y-1.119)*27.0)+0.057*bell((y-1.31)*21.7);
    var angle: f32 = 0.0;
    if (radial>0.001) { angle=atan2(p.x,p.z); }
    r += 0.11*sq(cos(angle*5.0))*bell((y-0.713)*4.13);
    var scroll: f32 = abs(sin(angle*5.0));
    r += 0.061*bell((scroll-0.37-0.23*sin(y*13.11))*9.71)*bell((y-0.791)*3.71);
    var under: f32 = max(radial-r,max(y-1.37,0.33-y));
    var flange: f32 = max(radial-0.931,abs(y-0.419)-0.107);
    var shaft: f32 = max(radial-0.057-0.091*bell((y-1.471)*9.71),abs(y-1.451)-0.471);
    var crown: f32 = max(radial-(0.141+0.041*cos(y*33.0)),abs(y-1.787)-0.131);
    return min(min(flange,under),min(crown,shaft));
}
fn baseAt(eye: vec3f, ray: vec3f, scene: vec4f) -> vec4f {
    var origin: vec3f = eye-vec3f(center().x,0.0,center().z);
    var t: f32 = sphereAt(origin-vec3f(0.0,1.17,0.0),ray,1.39);
    if (brassView()>0.0 && t<0.0) { t = 0.001; }
    if (t<0.0 || t>scene.a) { return scene; }
    for (var i: i32 = 0; i<87; i++) {
        var p: vec3f = origin+t*ray;
        var f: f32 = spindle(p);
        if (f<0.0019) {
            var h: vec3f = vec3f(0.0021,0.0,0.0);
            var n: vec3f = normalize(vec3f(spindle(p+h)-spindle(p-h),spindle(p+h.yxz)-spindle(p-h.yxz),spindle(p+h.zyx)-spindle(p-h.zyx))+vec3f(0.00001));
            var rib: f32 = sq(cos(p.y*37.71));
            var metal: vec3f = oxide(eye+t*ray,n,ray,0.039*rib);
            var bronze: vec3f = vec3f(0.071,0.039,0.011)*sq(sat(-n.x*0.71+n.y*0.711));
            var age: f32 = fbm(vec2f(p.x*17.71+p.y*4.311,p.z*11.311));
            metal *= vec3f(1.311,1.19,0.939)*(0.59+0.53*age);
            metal += bronze+vec3f(0.039,0.091,0.079)*smoothstep(0.57,0.83,age);
            return vec4f(metal,t);
        }
        t += max(0.0011,0.247*f);
        if (t>=scene.a || t>14.0+30.0*brassView()) { break; }
    }
    return scene;
}

fn atlas(p: vec2f) -> vec4f {
    var cell: vec2f = ((p+vec2f(7.0,1.0))/vec2f(14.0,15.0))*768.0-vec2f(0.5);
    var q: vec2f = clamp(cell,vec2f(0.0,-640.0*brassView()),vec2f(766.991+256.0*brassView(),766.991));
    var a: vec2i = vec2i(floor(q))+vec2i(0,640);
    var f: vec2f = fract(q);
    var x: vec4f = mix(textureLoad(bedTex,a,0),textureLoad(bedTex,a+vec2i(1,0),0),f.x);
    var y: vec4f = mix(textureLoad(bedTex,a+vec2i(0,1),0),textureLoad(bedTex,a+vec2i(1,1),0),f.x);
    return mix(x,y,f.y);
}
fn lava(p: vec3f, n: vec3f, ray: vec3f, depth: f32) -> vec3f {
    var d: f32 = length(p-center());
    var lamp: vec3f = (center()-p)/max(0.001,d);
    var q: vec2f = p.xz+vec2f(0.31*p.y,p.y*1.71);
    if (abs(n.x)>abs(n.y) && abs(n.x)>abs(n.z)) { q = p.zy; }
    else if (abs(n.z)>abs(n.y)) { q = p.xy; }
    var rock: f32 = fbm(q*17.0);
    var grit: f32 = mix(noise2(q*91.0),0.5,smoothstep(0.031,0.31,depth*17.31/uniforms.resolution.y));
    var normal: vec3f = normalize(n+vec3f(rock-0.49,grit-0.49,grit-0.49)*0.139);
    var fresnel: f32 = pow(sat(1.0+dot(ray,normal)),3.0);
    var r: vec3f = reflect(ray,normal);
    var skyR: vec3f = vec3f(0.0);
    var reflection: vec3f = vec3f(0.0);
    for (var si: i32 = 0; si < 2; si++) {
        var sd: vec3f = select(normalize(r+vec3f(0.0,0.031,0.0)), r, si == 0);
        var sc: vec3f = sky(sd);
        if (si == 0) { skyR = sc; } else { reflection = sc; }
    }
    var wet: f32 = 1.0-smoothstep(0.071,0.711,p.y);
    var c: vec3f = vec3f(0.011,0.017,0.023)*sq(rock+0.319);
    c += skyR*(0.031+0.113*fresnel)*(0.39+0.61*wet);
    var glint: f32 = pow(sat(dot(r,lamp)),41.0);
    var edge: f32 = pow(sat(dot(r,solar())),21.0);
    c += vec3f(1.931,0.71,0.117)*(edge*0.039+glint*uniforms.ember/(0.79+0.091*d*d));
    c += vec3f(0.071,0.031,0.009)*sat(dot(normal,lamp))*uniforms.ember/(0.79+0.171*d*d);
    var low: f32 = 1.0-smoothstep(0.031,0.231,p.y);
    var lichen: f32 = fbm(p.xz*13.31);
    c += vec3f(0.013,0.029,0.041)*sq(rock+0.217)*sat(n.y);
    c += vec3f(0.047,0.059,0.021)*low*sq(lichen);
    c += shoreCups(q,p,n,ray,depth);
    var skin: f32 = smoothstep(0.437,0.531,lichen+0.131*(grit-0.491)-0.191*(1.0-sat(n.y)));
    var streak: f32 = bell((r.y-0.39)*5.31);
    c += vec3f(0.041,0.091,0.179)*streak*(0.191+skin)*wet;
    var amber: f32 = bell((r.x-lamp.x)*13.0)*bell((r.y-lamp.y)*4.71);
    c += vec3f(0.511,0.219,0.041)*amber*wet*skin*uniforms.ember;
    var gloss: f32 = smoothstep(0.27,0.71,noise2(q*2.419)+0.139*(rock-0.43));
    var exposed: f32 = smoothstep(0.811,0.991,n.y);
    c += reflection*sq(fresnel+0.57)*exposed*gloss*wet;
    var rim: f32 = bell((atlas(p.xz).w-0.371)*3.71);
    var gilding: f32 = rim*smoothstep(0.41,0.71,rock+0.31*(grit-0.5));
    c += vec3f(0.491,0.171,0.021)*sat(n.y)*gilding*uniforms.ember;
    var slit: f32 = bell((r.x+0.517)*6.17)*bell((r.y-0.411)*3.9);
    var sparkle: f32 = smoothstep(0.57,0.811,rock+0.291*(grit-0.5));
    c += vec3f(0.571,0.217,0.031)*sparkle*(slit+0.319)*wet*exposed;
    var joint: f32 = abs(fract(2.071*q.x+0.79*q.y+0.079*rock)-0.51);
    c *= 0.33+0.67*smoothstep(0.0,0.017,joint);
    var shade: f32 = 0.0;
    if (depth<7.0) {
        for (var i: i32 = 0; i<13; i++) {
            var v: vec2f = (p.xz-shoal(f32(i)))*vec2f(5.13,4.131);
            shade += max(0.0,1.0-dot(v,v));
        }
        if (p.z< -1.0) {
            var coverage: f32 = brassView();
            for (var i: i32 = 14; i<32; i++) {
                var v: vec2f = (p.xz-shoal(f32(i)))*vec2f(5.13,4.131);
                shade += coverage*max(0.0,1.0-dot(v,v));
            }
        }
    }
    return c*(0.719+0.271*grit)*(1.0-0.817*sat(shade));
}
// A ray over a bilinear cell has a quadratic signed gap. Check the
// interior minimum too, so grazing rays see the near lip of the rock.
fn levelAt(cell: vec2f) -> f32 {
    var p: vec2i = vec2i(clamp(cell,vec2f(0.0,-640.0),vec2f(1023.0,767.0)))+vec2i(0,640);
    return textureLoad(bedTex,p,0).x;
}
fn firstShelf(eye: vec3f, ray: vec3f, origin: vec2f, speed: vec2f, inv: vec2f, dir: vec2f, start: f32, limit: f32) -> f32 {
    var t: f32 = start;
    var cell: vec2f = floor(origin+speed*t);
    var side: vec2f = cell+dir;
    var along: vec2f = dir*2.0-vec2f(1.0);
    for (var i: i32 = 0; i<19; i++) {
        var exitAt: vec2f = (side-origin)*inv;
        var end: f32 = max(t,min(limit,min(exitAt.x,exitAt.y)));
        var a: f32 = levelAt(cell);
        var b: f32 = levelAt(cell+vec2f(1.0,0.0));
        var c: f32 = levelAt(cell+vec2f(0.0,1.0));
        var d: f32 = levelAt(cell+vec2f(1.0));
        var lo: vec2f = clamp(origin+speed*t-cell,vec2f(0.0),vec2f(1.0));
        var hi: vec2f = clamp(origin+speed*end-cell,vec2f(0.0),vec2f(1.0));
        var g: f32 = eye.y+ray.y*t-mix(mix(a,b,lo.x),mix(c,d,lo.x),lo.y);
        var h: f32 = eye.y+ray.y*end-mix(mix(a,b,hi.x),mix(c,d,hi.x),hi.y);
        if (g<=0.0) { return t; }
        var curve: f32 = (b+c-a-d)*(hi.x-lo.x)*(hi.y-lo.y);
        var slope: f32 = h-g-curve;
        if (h<=0.0 || (curve>0.0 && slope<0.0 && slope> -2.0*curve)) {
            var disc: f32 = slope*slope-4.0*g*curve;
            if (disc>=0.0 || h<=0.0) {
                var fraction: f32 = 2.0*g/max(0.00000001,sqrt(max(0.0,disc))-slope);
                return mix(t,end,clamp(fraction,0.0,1.0));
            }
        }
        if (end>=limit) { break; }
        if (exitAt.x<=exitAt.y) { cell.x += along.x; side.x += along.x; }
        else { cell.y += along.y; side.y += along.y; }
        t = end;
    }
    return limit;
}
fn bedDepth(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    if (ray.y>=0.0 && eye.y>=0.281) { return limit; }
    var origin: vec2f = (eye.xz+vec2f(7.0,1.0))*vec2f(768.0/14.0,768.0/15.0)-vec2f(0.5);
    var speed: vec2f = ray.xz*vec2f(768.0/14.0,768.0/15.0);
    var dir: vec2f = step(vec2f(0.0),speed);
    var along: vec2f = dir*2.0-vec2f(1.0);
    var inv: vec2f = along/max(vec2f(0.00000001),abs(speed));
    // Intersect the entire patch before walking its signed tile grid.
    // A reflected ray enters at the water and rises towards the tallest rock.
    var reach: f32 = brassView();
    var lowEdge: vec2f = vec2f(0.0,-640.0*reach);
    var highEdge: vec2f = vec2f(767.0+256.0*reach,767.0);
    var nearEdge: vec2f = (mix(highEdge,lowEdge,dir)-origin)*inv;
    var farEdge: vec2f = (mix(lowEdge,highEdge,dir)-origin)*inv;
    var start: f32 = max(0.00031,max(nearEdge.x,nearEdge.y));
    var stop: f32 = min(limit,min(farEdge.x,farEdge.y));
    if (ray.y<0.0) {
        start = max(start,max(0.01,(0.281-eye.y)/ray.y));
    } else if (ray.y>0.0) {
        stop = min(stop,(0.281-eye.y)/ray.y);
    }
    if (start>=stop) { return limit; }
    var tile: vec2f = floor((origin+speed*start)/8.0);
    for (var i: i32 = 0; i<307; i++) {
        if (start>=stop) { break; }
        var exitAt: vec2f = ((tile+dir)*8.0-origin)*inv;
        var end: f32 = max(start,min(stop,min(exitAt.x,exitAt.y)));
        var key: vec2i = vec2i(clamp(tile,vec2f(0.0,-80.0),vec2f(127.0,95.0)))+vec2i(0,80);
        var peak: f32 = textureLoad(roofTex,key,0).x;
        if (eye.y+min(ray.y*start,ray.y*end)<=peak+0.0001) {
            var hit: f32 = firstShelf(eye,ray,origin,speed,inv,dir,start,end);
            if (hit<end) { return hit; }
        }
        if (exitAt.x<=exitAt.y) { tile.x += along.x; }
        else { tile.y += along.y; }
        start = end;
    }
    return limit;
}
fn headland(eye: vec3f, ray: vec3f, scene: vec4f) -> vec4f {
    var t: f32 = bedDepth(eye,ray,scene.a);
    if (t>=scene.a) { return scene; }
    var p: vec3f = eye+t*ray;
    var e: vec2f = vec2f(0.011+0.0017*t,0.0);
    var dx: f32 = atlas(p.xz-e).x-atlas(p.xz+e).x;
    var dz: f32 = atlas(p.xz-e.yx).x-atlas(p.xz+e.yx).x;
    var n: vec3f = normalize(vec3f(dx,2.0*e.x,dz));
    var c: vec3f = lava(p,n,ray,t);
    var gapY: f32 = p.y-seaLevel();
    var wash: f32 = 1.0-smoothstep(0.001,0.019,gapY);
    c += vec3f(0.079,0.137,0.179)*wash*sq(noise2(p.xz*31.0));
    return vec4f(c,t);
}

fn slab(eye: vec3f, ray: vec3f, p: vec3f, extent: vec3f) -> vec2f {
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.00000001));
    var a: vec3f = (p-eye-extent)*inv;
    var b: vec3f = (p-eye+extent)*inv;
    var lo: vec3f = min(a,b);
    var hi: vec3f = max(a,b);
    return vec2f(max(lo.x,max(lo.y,lo.z)),min(hi.x,min(hi.y,hi.z)));
}
fn brick(p: vec3f, n: vec3f, ray: vec3f, t: f32, recess: f32) -> vec3f {
    var uv: vec2f = p.zy;
    if (abs(n.z)>abs(n.x)) { uv = p.xy; }
    if (abs(n.y)>0.791) { uv = p.xz; }
    var rough: f32 = fbm(uv*11.91);
    var tile: vec2f = uv*vec2f(1.791,3.71);
    tile.y += 0.039*(rough-0.5);
    tile.x += 0.49*floor(tile.y)+0.053*(rough-0.5);
    var seam: vec2f = abs(fract(tile)-vec2f(0.5));
    var joint: f32 = max(seam.x,seam.y);
    var key: f32 = hashCell(vec2i(floor(tile)));
    var edge: f32 = smoothstep(0.37,0.491,joint);
    var wear: f32 = fbm(uv*vec2f(13.71,3.191)+vec2f(3.37*key));
    var shine: f32 = noise2(uv*64.11);
    var face: vec3f = normalize(n+vec3f(rough-0.491,shine-0.47,wear-0.53)*(0.11+edge*0.37));
    var g: vec3f = normalize(center()-p);
    var ambient: f32 = 0.37+0.71*sat(dot(face,normalize(vec3f(-0.317,0.79,-0.511))));
    var mask: f32 = (1.0-smoothstep(0.459,0.501,joint)*0.89)*(0.17+0.83*recess);
    var wet: f32 = 1.0-smoothstep(0.031,0.819,p.y);
    var r: vec3f = reflect(ray,face);
    var corrosion: f32 = smoothstep(0.49,0.71,wear+0.391*(rough-0.5));
    var sand: f32 = sat(0.19+0.47*shine+0.39*rough);
    var c: vec3f = vec3f(0.051,0.073,0.119)*ambient*sq(sand)*(0.37+key)*(1.0-0.591*wet);
    c += vec3f(0.061,0.047,0.011)*corrosion*(0.37+wet);
    var spec: f32 = pow(sat(dot(r,g)),39.71);
    var grazing: f32 = sat(dot(g,face));
    var hot: f32 = (0.027+0.37*edge*rough+0.41*wet*sq(wear))*sq(grazing);
    hot += (0.37+0.73*wet)*spec+0.591*sq(sat(n.y));
    c += vec3f(1.119,0.417,0.071)*hot*uniforms.ember*(0.37+0.63*shine);
    c += vec3f(0.071,0.131,0.191)*bell((r.y-0.219)*5.11)*wet;
    if (p.y<0.43) { c += shoreCups(uv,p,face,ray,t); }
    return c*mask;
}

// Retain only the nearest face so neighbouring stones share one shade call.
fn quayBox(eye: vec3f, ray: vec3f, p: vec3f, extent: vec3f, nearest: vec4f) -> vec4f {
    var span: vec2f = slab(eye,ray,p,extent);
    var t: f32 = span.x;
    if (span.y<=0.0 || span.y<=span.x) { return nearest; }
    if (t<=0.0 && brassView()>0.0) { t=span.y; }
    if (t<=0.0 || t>=nearest.a) { return nearest; }
    var hit: vec3f = eye+ray*t;
    var q: vec3f = hit-p;
    var n: vec3f = normalize((2.0*step(vec3f(0.0),q)-vec3f(1.0))*max(vec3f(0.027)-extent+abs(q),vec3f(0.0))+vec3f(0.00001));
    return vec4f(n,t);
}

// The broken return wall encloses the lee side of the tidal pool.
// Split coping stones step down from the surviving arch to the water.
fn breakwater(eye: vec3f, ray: vec3f, nearest: vec4f) -> vec4f {
    var h: vec4f = nearest;
    h=quayBox(eye,ray,vec3f(3.997,-0.233,-5.861),vec3f(0.841,1.139,4.141),h);
    h=quayBox(eye,ray,vec3f(4.571,3.131,-7.381),vec3f(0.479,0.091,1.117),h);
    h=quayBox(eye,ray,vec3f(4.571,3.117,-5.507),vec3f(0.457,0.089,0.743),h);
    h=quayBox(eye,ray,vec3f(4.571,1.257,-3.691),vec3f(0.389,0.391,0.693),h);
    h=quayBox(eye,ray,vec3f(4.571,1.903,-4.071),vec3f(0.373,0.271,0.291),h);
    h=quayBox(eye,ray,vec3f(4.579,1.021,-2.341),vec3f(0.341,0.141,0.371),h);
    h=quayBox(eye,ray,vec3f(4.421,1.539,-9.463),vec3f(0.447,0.641,0.489),h);
    h=quayBox(eye,ray,vec3f(4.341,2.303,-9.471),vec3f(0.359,0.131,0.391),h);

    h=quayBox(eye,ray,vec3f(1.471,-0.233,-10.691),vec3f(3.367,1.139,0.691),h);
    h=quayBox(eye,ray,vec3f(-2.811,-0.427,-10.691),vec3f(0.917,0.991,0.639),h);
    h=quayBox(eye,ray,vec3f(-4.709,-0.537,-10.771),vec3f(0.981,0.877,0.571),h);
    h=quayBox(eye,ray,vec3f(0.271,3.131,-10.811),vec3f(1.051,0.091,0.479),h);
    h=quayBox(eye,ray,vec3f(-1.183,1.411,-10.811),vec3f(0.471,0.521,0.411),h);
    h=quayBox(eye,ray,vec3f(-1.029,2.059,-10.799),vec3f(0.309,0.139,0.391),h);
    h=quayBox(eye,ray,vec3f(1.633,1.153,-10.817),vec3f(0.379,0.267,0.381),h);
    h=quayBox(eye,ray,vec3f(3.441,1.247,-10.743),vec3f(0.457,0.351,0.431),h);
    h=quayBox(eye,ray,vec3f(-3.099,0.787,-10.793),vec3f(0.307,0.239,0.411),h);
    h=quayBox(eye,ray,vec3f(-4.382,0.489,-10.671),vec3f(0.391,0.167,0.311),h);
    return h;
}

// A convex opening terminates at its vertical jamb or its curved soffit.
// The local longitudinal coordinate also serves the transverse wall.
fn pier(origin: vec3f, direction: vec3f, c: vec4f, run: i32) -> vec4f {
    var eye: vec3f = origin;
    var ray: vec3f = direction;
    var pivot: vec3f = vec3f(4.571,1.971,5.637);
    var halfRun: f32 = 2.973;
    var front: f32 = 2.664;
    if (run==1) {
        pivot=vec3f(4.571,1.971,-6.366);
        halfRun=1.982;
        front=-8.348;
    }
    if (run==2) {
        eye=origin.zyx;
        ray=direction.zyx;
        pivot=vec3f(-10.811,1.971,0.271);
        halfRun=0.991;
        front=-0.720;
    }
    var m: f32 = brassView();
    if (m<=0.0 && ray.x<0.037) { return c; }
    var span: vec2f = slab(eye,ray,pivot,vec3f(0.411,1.091,halfRun));
    var t: f32 = max(0.0,span.x);
    var end: f32 = min(span.y,c.a);
    if (t>=end || (m<=0.0 && t<=0.0)) { return c; }
    var p: vec3f = eye+t*ray;
    var z: f32 = (fract((p.z-front)/1.982)-0.5)*1.982;
    var spring: f32 = p.y-1.891;
    var radius: f32 = 0.639;
    var edge: f32 = length(vec2f(z,max(0.0,spring)))-radius;
    var n: vec3f = vec3f(-1.0,0.0,0.0);
    if (p.z<2.665) { n=vec3f(0.0,0.0,-1.0); }
    if (p.y>3.061) { n=vec3f(0.0,1.0,0.0); }
    if (m>0.0) {
        var local: vec3f = p-pivot;
        var clearance: vec3f = vec3f(0.411,1.091,halfRun)-abs(local);
        var face: vec3f = vec3f(sign(local.x),0.0,0.0);
        if (clearance.z<clearance.x) { face=vec3f(0.0,0.0,sign(local.z)); }
        if (clearance.y<min(clearance.x,clearance.z)) { face=vec3f(0.0,sign(local.y),0.0); }
        if (run>0) { n=face; }
        else { n=normalize(mix(n,face,m)+vec3f(0.0000001)); }
    }
    if (edge<0.0) {
        var q: vec2f = vec2f(z,spring);
        var v: vec2f = ray.zy;
        var jamb: f32 = (radius-(2.0*step(0.0,v.x)-1.0)*q.x)/max(0.000001,abs(v.x));
        if (m>0.0) {
            if (dot(v,v)<0.000000000000000001) { return c; }
            jamb=(radius-sign(v.x)*q.x)/max(0.000000000000001,abs(v.x));
        }
        var along: f32 = jamb;
        if (q.y+jamb*v.y>0.0) {
            var a: f32 = dot(v,v);
            var offset: f32 = dot(q,v);
            var disc: f32 = offset*offset+a*(radius*radius-dot(q,q));
            if (disc<0.0) { return c; }
            along = (sqrt(disc)-offset)/max(0.0000001,a);
            if (m>0.0) {
                along=(sqrt(disc)-offset)/a;
                if (offset>0.0) { along=(radius*radius-dot(q,q))/(sqrt(disc)+offset); }
            }
        }
        t += along;
        if (t>=end || t<=0.0) { return c; }
        p=eye+t*ray;
        var wall: vec2f = q+v*along;
        n=normalize(vec3f(0.0,-max(0.0,wall.y),-wall.x));
    } else if (t<=0.0) { return c; }
    var recess: f32 = 1.0-smoothstep(4.167,4.91,p.x);
    if (m>0.0) {
        var cavity: f32 = 1.0;
        if (edge<0.0) { cavity=0.33+0.67*smoothstep(0.0,0.407,abs(p.x-pivot.x)); }
        recess=mix(recess,cavity,m);
    }
    if (run==2) { n=n.zyx; p=p.zyx; }
    var color: vec3f = brick(p,n,direction,t,recess);
    if (edge>0.0 && edge<0.111) {
        var bevel: f32 = bell((edge-0.031)*39.0);
        color += vec3f(0.271,0.117,0.031)*bevel*uniforms.ember*(0.13+noise2(p.zy*31.0))*bell((p.z-center().z)*0.41);
    }
    if (m>0.0 && edge>0.0 && edge<0.219) {
        var az: f32 = atan2(z,max(0.00001,spring));
        var mortar: f32 = bell((fract(az*3.5014+0.5)-0.5)*19.17);
        var rim: f32 = 1.0-smoothstep(0.159,0.219,edge);
        color*=1.0-0.61*m*rim*mortar*smoothstep(-0.019,0.031,spring);
        color+=vec3f(0.111,0.073,0.039)*(0.29+0.71*uniforms.ember)*bell((edge-0.041)*49.0)*m;
    }
    return vec4f(color,t);
}
// A forged ring hangs out from each iron eye in the quay.
fn mooring(p: vec3f) -> f32 {
    var q: vec3f = p-vec3f(3.043,0.561,4.11);
    q.z -= 1.711*clamp(floor(q.z/1.711+0.5),0.0,2.0);
    var ring: f32 = length(vec2f(length(q.yz)-0.147,q.x-0.149*q.y))-0.029;
    var eyelet: f32 = length(vec2f(length(q.xy-vec2f(0.077,0.149))-0.073,q.z))-0.023;
    var plate: f32 = max(length(q.yz-vec2f(0.149,0.0))-0.111,abs(q.x-0.111)-0.029);
    return min(min(ring,eyelet),plate);
}

fn moor(eye: vec3f, ray: vec3f, c: vec4f, shift: f32) -> vec4f {
    var m: f32 = brassView();
    if (ray.x<=0.0 && m<=0.0) { return c; }
    var anchor: vec3f = vec3f(0.0,0.0,shift);
    var clip: vec2f = slab(eye,ray,vec3f(3.079,0.593,5.821)+anchor,vec3f(0.161,0.239,1.913));
    var start: f32 = max(0.011,clip.x);
    var end: f32 = min(c.w,clip.y);
    if (start>end) { return c; }
    // Along the wall, isolating each eye keeps a grazing ray from
    // exhausting its steps on the gap before the next ring.
    for (var k: i32 = 0; k<3; k++) {
        var t: f32 = start;
        var farT: f32 = end;
        var budget: i32 = 31;
        if (m>0.0) {
            var id: f32 = f32(k);
            if (ray.z<0.0) { id=2.0-id; }
            var pivot: vec3f = vec3f(3.079,0.593,4.11+1.711*id)+anchor;
            var bounds: vec2f = slab(eye,ray,pivot,vec3f(0.161,0.239,0.179));
            t=max(start,bounds.x);
            farT=min(end,bounds.y);
            budget=47;
        }
        for (var i: i32 = 0; i<budget; i++) {
            if (t>farT) { break; }
            var p: vec3f = eye+t*ray;
            var u: vec3f = p-anchor;
            var d: f32 = mooring(u);
            if (d<0.0011) {
                var e: vec3f = vec3f(0.0017,0.0,0.0);
                var n: vec3f = normalize(vec3f(mooring(u+e)-mooring(u-e),mooring(u+e.yxz)-mooring(u-e.yxz),mooring(u+e.zyx)-mooring(u-e.zyx))+vec3f(0.000001));
                var pit: f32 = fbm(p.zy*37.7);
                var rust: f32 = smoothstep(0.33,0.719,pit);
                var iron: vec3f = oxide(p,n,ray,0.0)*0.231;
                var metal: vec3f = mix(iron,vec3f(0.171,0.049,0.023)*(0.23+0.731*sat(n.y)),rust*0.831);
                metal += vec3f(0.17,0.231,0.417)*sq(sat(n.y))*(0.17+pit);
                return vec4f(metal,t);
            }
            t+=0.81*d;
        }
        if (m<=0.0) { break; }
    }
    return c;
}

fn upper(eye: vec3f, ray: vec3f) -> vec4f {
    var h: vec4f = vec4f(0.0,0.0,0.0,151.0);
    h=quayBox(eye,ray,vec3f(center().x,-0.047,center().z),vec3f(1.331,0.409,1.191),h);
    h=quayBox(eye,ray,vec3f(3.997,0.159,5.711),vec3f(0.841,0.747,4.11),h);
    h=quayBox(eye,ray,vec3f(4.571,3.131,5.637),vec3f(0.479,0.091,3.031),h);
    var rear: bool = false;
    if (brassView()>0.0) {
        var gate: vec2f = slab(eye,ray,vec3f(-0.311,0.917,-6.571),vec3f(5.491,2.411,4.911));
        rear=gate.y>0.0 && max(0.0,gate.x)<min(gate.y,h.a);
        if (rear) { h=breakwater(eye,ray,h); }
    }
    var c: vec4f = vec4f(sky(ray),151.0);
    if (h.a<c.a) { c=vec4f(brick(eye+h.a*ray,h.xyz,ray,h.a,1.0),h.a); }
    for (var mi: i32 = 0; mi < 2; mi++) {
        if (mi == 1 && !rear) { break; }
        c=moor(eye,ray,c,select(-12.171, 0.0, mi == 0));
    }
    for (var pi: i32 = 0; pi < 3; pi++) {
        if (pi > 0 && !rear) { break; }
        c=pier(eye,ray,c,pi);
    }
    c=baseAt(eye,ray,c);
    return instrument(eye,ray,c);
}

// Tilt the pool toward each passing swell. The quiet inlet shelters
// the capillary waves that race across the open sea.

fn tideWave(p: vec2f) -> f32 {
    var t: f32 = tauTime();
    var shelter: f32 = smoothstep(3.31,11.31,p.y)+smoothstep(0.191,2.31,-p.x);
    var slope: f32 = sin(1.719*p.x+4.331*p.y-t*3.0);
    var chop: f32 = sin(7.11*p.y+3.13*p.x+0.47*slope+t*4.0);
    var grain: f32 = noise2(p*vec2f(3.71,11.31)+vec2f(0.771*sin(t),0.631*cos(t)));
    var fine: f32 = noise2(p*vec2f(9.73,27.17)+vec2f(0.291*grain+0.51*cos(3.0*t),0.711*sin(2.0*t)));
    var h: f32 = 0.00171*slope+0.00111*chop+0.0041*grain+0.00181*fine;
    return h*(0.217+2.19*min(1.0,shelter));
}
// Each impact is born and dies inside its cell. The launch key
// changes in the quiet interval between impacts.
fn ringsAt(p: vec2f, depth: f32) -> vec3f {
    if (depth>7.0 || uniforms.rain<0.001) { return vec3f(0.0); }
    var q: vec2f = p*1.631;
    var cell: vec2f = floor(q);
    var tick: f32 = 3.0*fract(uniforms.time)+hashCell(vec2i(cell));
    var age: f32 = fract(tick);
    var id: f32 = floor(tick)-3.0*floor(tick/3.0);
    var key: vec2f = cell+vec2f(id*53.0,19.0);
    var a: f32 = hashCell(vec2i(key));
    var b: f32 = hashCell(vec2i(key+vec2f(39.0,17.0)));
    var offset: vec2f = vec2f(a,b)*0.291+vec2f(0.351);
    var delta: vec2f = fract(q)-offset;
    var r: f32 = length(delta);
    var phase: f32 = r-(0.227+0.081*a)*sqrt(age);
    var strength: f32 = smoothstep(0.11,0.29,hashCell(vec2i(key+vec2f(31.0,91.0))));
    var window: f32 = smoothstep(0.0,0.071,age)*(1.0-smoothstep(0.57,1.0,age));
    var packet: f32 = bell((phase+0.031)*14.91)*smoothstep(0.0,0.031,r)*(1.0-smoothstep(0.297,0.341,r));
    var wave: f32 = sin(121.0*phase-0.591);
    var fade: f32 = strength*window*uniforms.rain*(1.0-smoothstep(3.41,6.7,depth));
    return vec3f(delta/max(0.001,r)*packet*wave*0.159,packet*pow(sat(wave),3.0))*fade;
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var t: f32 = (eye.y-seaLevel())/max(0.00001,-ray.y);
    // Only the authored view keeps the near inlet clear of masonry.
    var p: vec3f = vec3f(0.0);
    var n: vec3f = vec3f(0.0);
    var r: vec3f = vec3f(0.0);
    var pulse: vec3f = vec3f(0.0);
    var bounce: vec4f = vec4f(0.0);
    for (var dp: i32 = 0; dp < 2; dp++) {
        var pe: vec3f = select(p, eye, dp == 0);
        var pr: vec3f = select(r, ray, dp == 0);
        var runUpper: bool = select(true, t>=1.97 || brassView()>0.0, dp == 0);
        var scene: vec4f = vec4f(0.0,0.0,0.0,t);
        var hitScene: bool = false;
        if (runUpper) {
            scene = upper(pe,pr);
            if (dp == 0) { hitScene = (t>=scene.a); }
        }
        var runHead: bool = select(brassView()>0.0 && t<21.0, true, dp == 0);
        var headBase: vec4f = select(scene, select(vec4f(0.0,0.0,0.0,t), scene, hitScene), dp == 0);
        var headRes: vec4f = scene;
        if (runHead) { headRes = headland(pe,pr,headBase); }
        if (dp == 0) {
            if (hitScene) { return headRes; }
            if (headRes.a<t) { return headRes; }
            p = eye+t*ray;
            var e: vec2f = vec2f(0.0037+0.00131*t,0.0);
            var h: f32 = tideWave(p.xz);
            var dx: f32 = (h-tideWave(p.xz+e))/e.x;
            var dz: f32 = (h-tideWave(p.xz+e.yx))/e.x;
            pulse = ringsAt(p.xz,t);
            n = normalize(vec3f(dx+pulse.x,1.0,dz+pulse.y));
            r = reflect(ray,n);
            r.y = max(0.001,r.y);
            r = normalize(r);
        } else {
            bounce = scene;
            if (runHead) {
                var amount: f32 = (1.0-smoothstep(15.0,21.0,t))*brassView();
                bounce = mix(bounce,headRes,amount);
            }
        }
    }
    var color: vec3f = bounce.xyz;
    var toLight: vec3f = center()-p;
    var d: f32 = length(toLight);
    var l: vec3f = toLight/d;
    var mirror: vec3f = reflect(ray,vec3f(0.0,1.0,0.0));
    var rim: f32 = atlas(p.xz+0.123*r.xz).x;
    var occlusion: f32 = (1.0-smoothstep(7.31,10.31,t))*smoothstep(0.0,0.157,rim-seaLevel());
    var rough: f32 = noise2(p.xz*vec2f(21.13,57.71)+vec2f(0.319*sin(3.0*tauTime()),0.31*cos(tauTime())));
    var f: f32 = sat(1.0+dot(ray,n));
    var fresnel: f32 = 0.231+0.611*sq(f);
    var glint: f32 = pow(sat(dot(r,l)),93.0);
    var amber: vec3f = vec3f(1.0,0.307,0.031);
    var shaft: f32 = bell((l.x-r.x)*9.91)*bell((l.y-r.y)*1.731);
    var spot: f32 = bell((l.x-mirror.x)*23.91)*bell((l.y-mirror.y)*19.31);
    // Test the angular separation in the reflection hemisphere. A
    // projection onto the film plane alone also lights the opposite bay.
    var motion: f32 = brassView();
    if (motion>0.0) {
        var alignment: f32 = dot(l.xz,mirror.xz);
        var stretch: f32 = (l.x*mirror.z-l.z*mirror.x)/max(0.19,length(l.xz));
        var streak: f32 = bell(stretch*9.91)*bell((l.y-r.y)*1.731);
        var fleck: f32 = bell(stretch*23.91)*bell((l.y-mirror.y)*19.31);
        var beam: f32 = smoothstep(-0.101,0.119,alignment);
        shaft = mix(shaft,streak*beam,motion);
        spot = mix(spot,fleck*beam,motion);
    }
    var shallow: vec3f = vec3f(0.019,0.039,0.063);
    if (t<7.31) {
        var inside: vec3f = refract(ray,n,0.749);
        var sink: f32 = max(0.0,seaLevel()-atlas(p.xz).x);
        var floorPos: vec2f = p.xz+inside.xz*min(0.29,sink/max(0.1,-inside.y));
        var pebbles: f32 = fbm(floorPos*19.17);
        var debris: f32 = noise2(floorPos*61.39+vec2f(1.17*pebbles));
        var wet: f32 = sq(pebbles+0.17)*debris;
        var floorColor: vec3f = mix(vec3f(0.037,0.071,0.109),vec3f(0.091,0.117,0.137),debris)*wet;
        floorColor += vec3f(0.261,0.207,0.139)*smoothstep(0.777,0.957,pebbles+0.397*(debris-0.5));
        floorColor += anemone(floorPos,vec2f(0.631,2.571),0.113);
        floorColor += anemone(floorPos,vec2f(1.591,2.471),0.113);
        floorColor += anemone(floorPos,vec2f(1.291,4.171),0.119);
        floorColor += tidalPolyps(floorPos);
        shallow = mix(floorColor,shallow,smoothstep(3.19,7.31,t));
    }
    var reflected: f32 = mix(0.491,0.891,smoothstep(0.171,0.931,rough))+0.217*shaft;
    color = mix(shallow,color,fresnel*reflected);
    color += vec3f(0.157,0.071,0.009)*pow(sat(dot(r,solar())),91.0);
    color += vec3f(0.181,0.061,0.013)*pow(sat(dot(mirror,solar())),13.0)*rough;
    var z: f32 = 0.417*sq(rough)+1.97*smoothstep(0.711,0.931,rough);
    color += amber*uniforms.ember*(0.137+z)*(0.317*shaft+0.411*glint+0.831*spot);
    color += pulse.z*(vec3f(0.141,0.217,0.311)+amber*(0.371+4.117*shaft)*uniforms.ember);
    color *= 1.0-0.771*occlusion;
    var gleam: f32 = bell((ray.x+0.53)*4.71);
    if (brassView()>0.0) {
        var margin: f32 = smoothstep(4.0,15.0,t)*brassView();
        var glintAz: f32 = (ray.x+0.649*ray.z)*0.839;
        var facing: f32 = smoothstep(0.0,0.91,dot(ray,solar()));
        gleam = mix(gleam,bell(glintAz*4.71)*facing,margin);
        var rainGrit: f32 = noise2(p.xz*vec2f(0.39,0.67)+0.23*vec2f(cos(tauTime()),sin(tauTime())));
        var white: f32 = smoothstep(0.691,0.848,rough+rainGrit*0.211);
        color += vec3f(0.071,0.099,0.131)*margin*white*(0.21+0.49*uniforms.storm);
    }
    color = mix(color,vec3f(0.039,0.081,0.137)+vec3f(0.137,0.057,0.011)*gleam,smoothstep(13.0,93.0,t)*0.91);
    return vec4f(color,t);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
