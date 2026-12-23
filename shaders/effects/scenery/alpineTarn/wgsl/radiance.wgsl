// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    alpenglow: f32,
    snow: f32,
    clarity: f32,
    ripples: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var profileTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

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

fn tarnCenterX(z: f32) -> f32 {
    var a: f32 = z*(TAU/24.0);
    return 0.62*sin(a)-0.28*cos(2.0*a+0.7);
}

fn surveyAngle(col: f32) -> f32 {
    // Keep the original angular density over the glacier. The outer
    // columns continue around the tarn, with a guard texel at the join.
    if (col<321.0) { return -1.05+(col-321.0)*((3.14159265-1.05)/320.0); }
    if (col>1473.0) { return 1.05+(col-1473.0)*((3.14159265-1.05)/320.0); }
    return ((col-321.0)/1152.0-0.5)*2.10;
}

fn surveyOffset() -> vec3f {
    if (!rigChanged()) { return vec3f(0.0); }
    var t: f32 = fract(uniforms.time)*TAU;
    var scroll: f32 = fract(uniforms.travel)*24.0;
    var driftX: f32 = (uniforms.drift-0.5)*1.15+0.14*sin(t);
    var eye: vec3f = vec3f(tarnCenterX(scroll)+driftX,1.39+(uniforms.altitude-0.5)*0.62+0.025*cos(t),scroll);
    var lookAt: vec3f = vec3f(tarnCenterX(scroll+12.0)+driftX*0.35,1.38+(uniforms.altitude-0.5)*0.24,scroll+14.0);
    var fwd: vec3f = normalize(lookAt-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    return rigOrigin(vec3f(0.0),right,up,fwd,5.0);
}

fn surveyColumn(angle: f32) -> f32 {
    if (abs(angle)<=1.05) { return 321.0+(angle/2.10+0.5)*1152.0; }
    return 897.0+sign(angle)*(576.0+(abs(angle)-1.05)*(320.0/(3.14159265-1.05)));
}

#include "shared/sceneryHash.wgsl"

fn fbm3(p: vec2f) -> f32 {
    var a: f32 = nm_scenery_noise(p);
    var q: vec2f = vec2f(1.71*p.x-1.11*p.y,1.11*p.x+1.71*p.y)+vec2f(6.5,0.34);
    return a*0.55+nm_scenery_noise(q)*0.28+nm_scenery_noise(q*2.13+vec2f(56.31))*0.17;
}

fn sunVector() -> vec3f {
    return normalize(vec3f(-0.76,0.28,-0.58));
}
// Sharp ridged multifractal noise for craggy glaciated granite horns, vertical headwalls, and aretes.
fn cirqueRidge(q: vec2f) -> f32 {
    var p: vec2f = q;
    var s: f32 = 0.0;
    var a: f32 = 0.52;
    var w: f32 = 1.0;
    for (var i: i32 = 0; i < 4; i++) {
        var n: f32 = 1.0 - abs(2.0 * nm_scenery_noise(p) - 1.0);
        n = n * n * w;
        w = clamp(n * 1.78, 0.20, 1.0);
        s += a * n;
        p = vec2f(1.64 * p.x - 1.20 * p.y, 1.20 * p.x + 1.64 * p.y) + vec2f(9.7, -6.3);
        a *= 0.49;
    }
    return s;
}

// Curved U-shaped far tarn shoreline distance (closest along flanking walls, deepest in central scree cove).

fn radialSample(col: i32, row: i32) -> f32 {
    return textureLoad(profileTex,vec2i(col,row/4),0)[row%4];
}

fn cirqueHeight(xz: vec2f) -> f32 {
    var rel: vec2f = xz-vec2f(0.45*sin(fract(uniforms.travel)*TAU),0.0);
    rel -= surveyOffset().xz;
    var tc: f32 = clamp(surveyColumn(atan2(rel.x,rel.y))-0.5,0.0,1792.999);
    var d: f32 = clamp((length(rel)-24.0)/0.75,0.0,166.999);
    var i: i32 = i32(tc);
    var j: i32 = i32(d);
    return mix(mix(radialSample(i,j),radialSample(i+1,j),fract(tc)),
               mix(radialSample(i,j+1),radialSample(i+1,j+1),fract(tc)),fract(d));
}

// High-frequency analytical granite cleavage & dihedral rock micro-relief for sharp cliff shading.
fn graniteRelief(p: vec3f) -> f32 {
    // Vertical fracture ribs + tilted granite jointing planes + crisp fine crag grain.
    var vRib: f32 = 1.0 - abs(2.0 * nm_scenery_noise(vec2f(p.x * 0.62 + p.z * 0.14, p.y * 0.20 + p.z * 0.10)) - 1.0);
    var jDiag: f32 = 1.0 - abs(2.0 * nm_scenery_noise(vec2f(p.x * 0.36 + p.y * 0.58, p.z * 0.26 - p.y * 0.32)) - 1.0);
    var fineCrag: f32 = 1.0 - abs(2.0 * nm_scenery_noise(vec2f(p.x * 1.48 - p.y * 0.52, p.y * 1.32 + p.z * 0.64)) - 1.0);
    var grit: f32 = nm_scenery_noise(vec2f(p.x * 3.4 + p.z * 1.1, p.y * 3.1 - p.x * 0.7));
    return vRib * vRib * 0.44 + jDiag * jDiag * 0.28 + fineCrag * 0.19 + grit * 0.09;
}

// Dense overlapping multi-spire subalpine conifer skyline silhouette (organic tiered boughs, no 1D toothpicks).
// Returns vec2(crownHeight, boughEdgeShade) for a layered stand at azimuth u.
fn coniferStandProfile(u: f32, density: f32, seed: f32) -> vec2f {
    var hMax: f32 = 0.0;
    var shade: f32 = 0.5;
    var s: f32 = u * density + seed;
    var cell0: f32 = floor(s);
    for (var k: i32 = -2; k <= 2; k++) {
        var id: f32 = cell0 + f32(k);
        var h1: f32 = nm_scenery_hash(vec2i(round((vec2f(id, seed + 1.37))*100.0)));
        var h2: f32 = nm_scenery_hash(vec2i(round((vec2f(id, seed + 7.91))*100.0)));
        var h3: f32 = nm_scenery_hash(vec2i(round((vec2f(id, seed + 15.23))*100.0)));
        // Natural clustered spruce stands with varied heights & broad overlapping bases.
        var cluster: f32 = 0.52 + 0.48 * nm_scenery_noise(vec2f(id * 0.19, seed * 0.7));
        var center: f32 = id + 0.18 + 0.64 * h1;
        var dx: f32 = abs(s - center);
        var halfW: f32 = 0.48 + 0.46 * h2;
        var peakH: f32 = (0.34 + 0.66 * h3 * h3) * cluster;
        // Tapered spruce cone with subtle stepped horizontal bough ledges along its flank.
        var normD: f32 = sat(1.0 - dx / halfW);
        var cone: f32 = pow(normD, 1.42) * peakH;
        var boughStep: f32 = 0.055 * sin(normD * 19.0 + h1 * TAU) * normD * peakH;
        var treeH: f32 = max(0.0, cone + boughStep);
        if (treeH > hMax) {
            hMax = treeH;
            // Subtle sunlit left-side crown sheen vs deep shadowed core.
            shade = sat(0.25 + 0.75 * normD * (0.65 + 0.35 * step(s, center)));
        }
    }
    return vec2f(hMax, shade);
}

// Evaluate complete far alpine cirque, dawn sky, layered subalpine conifer forest, and delicate morning mist.
fn evalAlpineHorizon(rd: vec3f, sunDir: vec3f, zScroll: f32, t: f32) -> vec3f {
    var az: f32 = atan2(rd.x,rd.z);
    var rdY: f32 = rd.y;
    var yUp: f32 = max(0.0, rdY);
    var phase: f32 = (zScroll / 24.0) * TAU;
    // Gentle cyclic lateral parallax sway matched to foreground travel (strictly periodic over 24.0).
    var azP: f32 = az + 0.011 * sin(phase);
    azP = mix(azP,1.72*rd.x+0.011*sin(phase),smoothstep(1.42,3.10,abs(az)));
    var glowAmt: f32 = sat(uniforms.alpenglow);
    var snowAmt: f32 = sat(uniforms.snow);
    var mAmt: f32 = sat(uniforms.mist);

    var flankPol: f32 = smoothstep(0.18, 0.98, abs(azP));
    var skyZen: vec3f = mix(vec3f(0.056, 0.145, 0.365), vec3f(0.036, 0.098, 0.275), flankPol * 0.65);
    var skyMid: vec3f = vec3f(0.158, 0.295, 0.560);
    var skyLowCool: vec3f = vec3f(0.290, 0.415, 0.655);
    // Warm delicate rose-lavender dawn blush pooled behind the left-center & central glacier pass.
    var dawnPool: f32 = exp(-sq((azP + 0.14) / 0.52)) * (1.0 - smoothstep(0.06, 0.34, yUp));
    var blushCol: vec3f = mix(vec3f(0.44, 0.41, 0.58), vec3f(0.76, 0.56, 0.62), glowAmt);
    var skyLow: vec3f = mix(skyLowCool, blushCol, dawnPool * (0.42 + 0.46 * glowAmt));

    var sky: vec3f = mix(skyMid, skyZen, pow(max(1e-4, yUp), 0.54));
    sky = mix(skyLow, sky, smoothstep(0.0, 0.28, yUp));

    // Defined diagonal wispy rose-violet & salmon-peach high dawn cirrus streaks sweeping across the sky.
    if (yUp > 0.03) {
        // Sheared diagonal streak coordinates sweeping gracefully from lower-left to upper-right.
        var diagU: f32 = azP * 2.75 - yUp * 2.15 + 0.04 * sin(t);
        var diagV: f32 = yUp * 16.5 + azP * 2.8 + 0.03 * cos(t);
        var c1: f32 = fbm3(vec2f(diagU * 1.35 + 1.4, diagV * 0.92 + 2.1));
        var c2: f32 = fbm3(vec2f(diagU * 2.95 + c1 * 1.15, diagV * 1.95 - c1 * 0.72));
        var filament: f32 = smoothstep(0.42, 0.80, c1 * 0.52 + c2 * 0.48);
        // Fine parallel feathered cirrus striations inside each streak band.
        var stria: f32 = 0.55 + 0.45 * sin(diagV * 6.2 + c2 * 5.2);
        var streak: f32 = filament * stria * smoothstep(0.04, 0.16, yUp) * (1.0 - smoothstep(0.34, 0.60, yUp));
        // Concentrate warm rosy wisps over left-to-center sky, fading softer toward upper right.
        var warmSide: f32 = sat(0.85 - 0.55 * smoothstep(-0.32, 0.58, azP));
        var cirrusCool: vec3f = vec3f(0.34, 0.42, 0.66);
        var cirrusWarm: vec3f = mix(vec3f(0.68, 0.50, 0.62), vec3f(0.92, 0.62, 0.56), glowAmt * warmSide);
        var cirrusCol: vec3f = mix(cirrusCool, cirrusWarm, sat(0.28 + 0.72 * c2 * warmSide));
        sky = mix(sky, cirrusCol, streak * (0.34 + 0.24 * glowAmt));
    }

    var col: vec3f = sky;

    var hitD: f32 = -1.0;
    var hitP: vec3f = vec3f(0.0);
    if (rdY < 0.49) {
        var eyeC: vec3f = vec3f(0.45*sin(phase),1.25+0.06*cos(phase),0.0);
        eyeC += surveyOffset();
        var axis: vec2f = normalize(rd.xz);
        var slope: f32 = max(0.0001,rd.y)/max(length(rd.xz),0.001);
        if (rigChanged()) { slope = rd.y/max(length(rd.xz),0.001); }
        var colId: i32 = i32(clamp(surveyColumn(az),0.0,1793.0));
        var prev: f32 = -1000.0;
        for (var k: i32 = 0; k < 42; k++) {
            var d: f32 = 24.0+f32(k)*3.0;
            var heights: vec4f = textureLoad(profileTex,vec2i(colId,k),0);
            var delta: vec4f = heights-vec4f(eyeC.y+slope*d)-slope*vec4f(0.0,0.75,1.50,2.25);
            if (max(max(delta.x,delta.y),max(delta.z,delta.w))>=0.0) {
                for (var j: i32 = 0; j < 4; j++) {
                    if (delta[j]>=0.0) {
                        var ratio: f32 = sat(delta[j]/max(0.0001,delta[j]-prev));
                        hitD = d+(f32(j)-ratio)*0.75;
                        hitP = eyeC+vec3f(axis.x,slope,axis.y)*hitD;
                        break;
                    }
                    prev = delta[j];
                }
                break;
            }
            prev = delta.w;
        }

    }
    if (hitD > 0.0) {
        // Macro granite normal + concavity from cirqueHeight.
        var eps: f32 = 0.34;
        var hL: f32 = cirqueHeight(hitP.xz - vec2f(eps, 0.0));
        var hR: f32 = cirqueHeight(hitP.xz + vec2f(eps, 0.0));
        var hD: f32 = cirqueHeight(hitP.xz - vec2f(0.0, eps));
        var hU: f32 = cirqueHeight(hitP.xz + vec2f(0.0, eps));
        var macroN: vec3f = normalize(vec3f(hL - hR, 2.0 * eps, hD - hU));
        var concavity: f32 = sat((0.25 * (hL + hR + hD + hU) - hitP.y) * 0.65);

        // Analytical high-frequency rock cleavage micro-normal perturbation (crisp faceted granite cliffs!).
        var mEps: f32 = 0.24;
        var r0: f32 = graniteRelief(hitP);
        var rx: f32 = graniteRelief(hitP + vec3f(mEps, 0.0, 0.0)) - r0;
        var ry: f32 = graniteRelief(hitP + vec3f(0.0, mEps, 0.0)) - r0;
        var rz: f32 = graniteRelief(hitP + vec3f(0.0, 0.0, mEps)) - r0;
        var distFade: f32 = 1.0 - smoothstep(68.0, 142.0, hitD) * 0.35;
        var rockN: vec3f = normalize(macroN - vec3f(rx, ry * 0.55, rz) * (2.65 * distFade));

        var sunVis: f32 = 1.0;
        var shD: f32 = 2.4;
        for (var s: i32 = 0; s < 6; s++) {
            var sp: vec3f = hitP + sunDir * shD;
            var shH: f32 = cirqueHeight(sp.xz);
            var clearance: f32 = sp.y - shH;
            sunVis = min(sunVis, smoothstep(-0.35, 1.35 + 0.045 * shD, clearance));
            shD = shD * 1.62 + 1.8;
        }

        // Snow collects below the cirque headwall in recessed saddles.
        // The deposition line breaks at fissures, exposed fins and talus.
        var seamUV: vec2f = vec2f(hitP.x+0.22*hitP.y,hitP.z-0.31*hitP.x+0.46*hitP.y);
        var flake: f32 = nm_scenery_noise(seamUV*vec2f(2.31,1.72));
        var groove: f32 = abs(2.0*nm_scenery_noise(seamUV*vec2f(0.58,0.21)+vec2f(0.59*r0,0.24*flake))-1.0);
        var rockBreak: f32 = sat(0.43*r0+0.34*flake+0.23*groove);
        var snowline: f32 = 12.2+4.7*(1.0-snowAmt)+1.85*sin(hitP.x*0.24+1.48*r0)+1.8*groove;
        var dip: f32 = smoothstep(0.20,0.88,0.55*macroN.y+0.47*rockN.y+0.80*concavity);
        var bedding: f32 = 0.55*nm_scenery_noise(hitP.xz*vec2f(0.31,0.56))+0.45*flake;
        var lee: f32 = smoothstep(0.28,0.63,dip+0.47*(bedding-0.48)-0.18*groove);
        var drifts: f32 = smoothstep(snowline-1.8,snowline+2.4,hitP.y+2.6*concavity);
        var basin: f32 = exp(-sq((hitP.y-17.8-0.074*hitP.x)*0.32));
        var glacierMask: f32 = sat((0.29*drifts+0.69*basin)*lee);
        var wash: f32 = (1.0-smoothstep(0.02,0.115,groove))*smoothstep(7.4,17.2,hitP.y);
        var snowMask: f32 = sat(glacierMask+wash*(0.085+0.27*concavity))*smoothstep(0.13,0.48,bedding+0.45*concavity);
        // Crisp blue-ice crevasse striations & bergschrund shadow arcs inside the hanging glacier bowls.
        var flowWarp: f32 = nm_scenery_noise(vec2f(hitP.x * 0.18, hitP.z * 0.18)) * 2.2;
        var crevWave: f32 = abs(sin((hitP.y * 1.45 + hitP.z * 0.42 + flowWarp) * 2.1));
        var crevasse: f32 = (1.0 - smoothstep(0.03, 0.22, crevWave)) * glacierMask;
        // Wind-sculpted snow normal (smoother than craggy granite, carrying subtle crevasse & sastrugi edges).
        var snowN: vec3f = normalize(mix(macroN, rockN, 0.24) + vec3f(0.0, 0.12 * crevasse, -0.18 * crevasse));

        // Sweeping pale slate-grey scree & talus cones descending cleanly from the sheer granite headwalls.
        var centerTalus: f32 = exp(-sq((hitP.x + 6.5) / 24.0)) * (1.0 - smoothstep(4.5, 13.5, hitP.y));
        var rightTalus: f32 = smoothstep(18.0, 48.0, hitP.x) * (1.0 - smoothstep(3.5, 11.5, hitP.y));
        var talusZone: f32 = sat(max(centerTalus, rightTalus * 0.85)) * smoothstep(0.28, 0.62, macroN.y) * (1.0 - snowMask);
        var screeStreak: f32 = nm_scenery_noise(vec2f(hitP.x * 1.85 + hitP.z * 0.25, hitP.y * 0.36 + hitP.z * 0.15));
        var screePebble: f32 = nm_scenery_noise(vec2f(hitP.x * 4.8, hitP.y * 4.4 + hitP.z * 1.8));

        // Dark charcoal-slate fractured granite cliffs + pale dove-grey scree fans + subtle subalpine turf pockets.
        var darkJoint: f32 = smoothstep(0.66, 0.92, 1.0 - r0);
        var lichenTone: f32 = nm_scenery_noise(hitP.xz * 0.34 + vec2f(2.7, -4.1));
        var granShadow: vec3f = vec3f(0.024, 0.030, 0.044);
        var granFace: vec3f = mix(vec3f(0.095, 0.104, 0.122), vec3f(0.145, 0.142, 0.152), lichenTone);
        var rockAlb: vec3f = mix(granShadow, granFace, sat(r0 * 0.72 + rockBreak * 0.28));
        rockAlb *= (1.0 - 0.52 * darkJoint);

        // Crisp pale grey rocky talus apron with gravity-sorted scree chute lines.
        var screeCol: vec3f = mix(vec3f(0.105, 0.114, 0.128), vec3f(0.205, 0.215, 0.228), sat(screeStreak * 0.58 + screePebble * 0.42));
        rockAlb = mix(rockAlb, screeCol, talusZone * 0.82);

        // Subtle dark alpine spruce-moss & high heather patches clinging to lower flanking benches (off center scree).
        var flankSlope: f32 = smoothstep(18.0, 44.0, abs(hitP.x + 2.0)) * (1.0 - smoothstep(4.5, 14.0, hitP.y)) * smoothstep(0.32, 0.68, macroN.y);
        var turfNoise: f32 = smoothstep(0.40, 0.74, fbm3(hitP.xz * 0.17 + vec2f(4.2, -1.9)));
        var alpineTurf: vec3f = mix(vec3f(0.022, 0.042, 0.020), vec3f(0.068, 0.092, 0.036), screePebble);
        rockAlb = mix(rockAlb, alpineTurf, flankSlope * turfNoise * 0.62 * (1.0 - talusZone * 0.55));

        // Dramatic dawn photography lighting: crisp cool twilight-blue cliff shadows + warm golden-peach alpenglow crests.
        var ndlRock: f32 = sat(dot(rockN, sunDir));
        var ndlSnow: f32 = sat(dot(snowN, sunDir));
        var summitBoost: f32 = smoothstep(11.0, 23.0, hitP.y);
        var sunDirectRock: f32 = ndlRock * sunVis;
        var sunDirectSnow: f32 = ndlSnow * sunVis;
        // Grazing warm dawn wrap strictly on high sunlit right/crest slopes.
        var dawnCrest: f32 = sat(dot(macroN, normalize(vec3f(-0.82, 0.36, -0.45)))) * sunVis * summitBoost;

        var rockAO: f32 = sat(0.45 + 0.55 * (1.0 - concavity * 0.55) * (0.65 + 0.35 * r0));
        var skyAmbRock: vec3f = mix(vec3f(0.18, 0.25, 0.44), vec3f(0.34, 0.43, 0.64), sat(rockN.y * 0.55 + 0.45)) * rockAO;
        var alpenRockCol: vec3f = vec3f(1.88, 0.96, 0.54) * glowAmt * (sunDirectRock * 0.95 + dawnCrest * 0.42) * (0.28 + 0.82 * summitBoost);
        var cleft: f32 = smoothstep(0.012,0.14,groove);
        var patina: f32 = (0.65+0.58*flake+0.16*r0)*(0.54+0.46*cleft);
        var litRock: vec3f = rockAlb*(skyAmbRock+alpenRockCol)*patina;
        litRock += vec3f(0.24,0.097,0.038)*dawnCrest*glowAmt*smoothstep(8.0,37.0,hitP.x);

        // Glacier & snow shading: cool deep alpine glacier blue in shadow, glowing warm golden-apricot where sun hits.
        var iceShadow: vec3f = mix(vec3f(0.22, 0.31, 0.47), vec3f(0.18, 0.35, 0.60), crevasse * 0.72);
        var iceSunCol: vec3f = vec3f(1.12, 0.86, 0.66);
        var snowLit: f32 = sat((sunDirectSnow * 1.15 + dawnCrest * 0.45) * (0.45 + 0.75 * glowAmt));
        var litSnow: vec3f = mix(iceShadow * (0.74 + 0.30 * sat(snowN.y)), iceSunCol, snowLit) * (1.0 - 0.28 * crevasse);

        var mtnCol: vec3f = mix(litRock,litSnow*(0.65+0.46*flake),snowMask);
        // Subtle crisp alpine aerial perspective separating close flanks (d~38) from back central peak (d~120).
        var airHaze: f32 = sat((hitD - 40.0) / 135.0) * 0.125;
        var hazeCol: vec3f = mix(vec3f(0.15, 0.23, 0.42), vec3f(0.36, 0.40, 0.58), smoothstep(0.0, 0.24, rdY));
        var dust: f32 = nm_scenery_noise(vec2f(hitP.x*4.2,hitP.z*3.17+hitP.y*3.5));
        var apron: f32 = smoothstep(0.37,0.66,macroN.y)*(1.0-smoothstep(3.0,10.0,hitP.y));
        mtnCol *= mix(vec3f(0.96,0.94,0.87),vec3f(1.06,1.01,0.79),apron)*(0.63+0.74*dust);
        col = mix(mtnCol, hazeCol, airHaze);
    }

    var leftBay: f32 = smoothstep(0.075, 0.22, -azP);
    var rightBay: f32 = smoothstep(0.015, 0.16, azP);
    var bayGate: f32 = max(leftBay, rightBay);
    var lift = max(0.0,surveyOffset().y);
    if (lift>0.0) {
        var reach = 60.0;
        if (hitD>0.0) { reach = max(24.0,hitD); }
        rdY = sin(asin(clamp(rd.y,-1.0,1.0))+atan(lift/reach));
    }
    if (bayGate > 0.005) {
        var farStand: vec2f = coniferStandProfile(azP, 138.0, 3.7);
        var farHill: f32 = 0.002 * bayGate + 0.052 * pow(max(1e-4, smoothstep(0.14, 0.82, abs(azP + 0.03))), 1.55);
        var farH: f32 = farHill + (0.006 + 0.031 * farStand.x) * bayGate;
        if (rdY < farH + 0.004) {
            var tMask: f32 = (1.0 - smoothstep(farH - 0.0020, farH + 0.0020, rdY)) * smoothstep(-0.025, 0.001, rdY) * bayGate;
            var needle: f32 = nm_scenery_noise(vec2f(azP * 195.0, rdY * 210.0));
            var hFrac: f32 = sat(rdY / max(0.022, farH));
            var firDeep: vec3f = vec3f(0.006, 0.014, 0.014);
            var firCrown: vec3f = vec3f(0.024, 0.044, 0.028);
            var firCol: vec3f = mix(firDeep, firCrown, sat(needle * 0.45 + farStand.y * 0.35 + hFrac * 0.20));
            // Subtle cool distant air softening along far shore bases.
            firCol = mix(firCol, vec3f(0.06, 0.09, 0.15), 0.18 * (1.0 - hFrac));
            col = mix(col, firCol, tMask * 0.96);
        }
    }

    var leftFlank: f32 = smoothstep(0.24, 0.62, -azP);
    var rightFlank: f32 = smoothstep(0.24, 0.64, azP);
    var midGate: f32 = max(leftFlank, rightFlank);
    if (midGate > 0.005) {
        var midStand: vec2f = coniferStandProfile(azP, 103.0, 11.9);
        var leftRamp: f32 = 0.022 + 0.153 * pow(max(1e-4, smoothstep(0.24, 0.96, -azP)), 1.42);
        // Right slope dips gently around the exposed lower-right talus fan (azP ~ 0.38..0.58) then climbs steep right wall.
        var talusDip: f32 = 0.034 * exp(-sq((azP - 0.46) / 0.16));
        var rightRamp: f32 = max(0.012, 0.018 + 0.129 * pow(max(1e-4, smoothstep(0.22, 0.96, azP)), 1.48) - talusDip);
        var flankRamp: f32 = mix(leftRamp, rightRamp, step(0.0, azP));
        var midH: f32 = flankRamp+0.047*midGate*fbm3(vec2f(azP*8.0,19.3)) + (0.008 + 0.082 * midStand.x) * midGate;
        if (rdY < midH + 0.005) {
            var mMask: f32 = (1.0 - smoothstep(midH - 0.0024, midH + 0.0024, rdY)) * smoothstep(-0.025, 0.002, rdY) * midGate;
            var boughTex: f32 = fbm3(vec2f(azP*224.0,rdY*98.0));
            var crest: f32 = smoothstep(0.36,0.82,nm_scenery_noise(vec2f(azP*13.4,rdY*9.0))+0.45*boughTex-0.17);
            var fingers: f32 = smoothstep(0.24,0.85,boughTex+0.12*nm_scenery_noise(vec2f(azP*242.0,rdY*280.0)));
            mMask *= mix(0.51,1.0,crest);
            var hFrac: f32 = sat(rdY / max(0.035, midH));
            var midDeep: vec3f = vec3f(0.004, 0.012, 0.011);
            var midLit: vec3f = vec3f(0.026, 0.048, 0.024);
            var midCol: vec3f = mix(midDeep, midLit, sat(boughTex * 0.55 + midStand.y * 0.30 + hFrac * 0.18));
            midCol *= (0.43+1.25*fingers)*(0.52+0.78*crest);
            col = mix(col,midCol,mMask*0.98);
        }
    }

    var edgeGate: f32 = max(smoothstep(0.62, 0.96, -azP), smoothstep(0.64, 0.96, azP));
    if (edgeGate > 0.005) {
        var edgeStand: vec2f = coniferStandProfile(azP, 69.0, 23.4);
        var edgeH: f32 = 0.095 * edgeGate + (0.052 + 0.104 * edgeStand.x) * edgeGate;
        if (rdY < edgeH + 0.006) {
            var eMask: f32 = (1.0 - smoothstep(edgeH - 0.0026, edgeH + 0.0026, rdY)) * edgeGate;
            var needleTex: f32 = nm_scenery_noise(vec2f(azP * 150.0, rdY * 170.0));
            var edgeCol: vec3f = mix(vec3f(0.003, 0.009, 0.008), vec3f(0.020, 0.038, 0.020), sat(needleTex * 0.52 + edgeStand.y * 0.38));
            col = mix(col, edgeCol, eMask * 0.96);
        }
    }

    if (lift>0.0) { rdY = sin(asin(clamp(rd.y,-1.0,1.0))+atan(lift/60.0)); }
    var wA: f32 = fbm3(vec2f(azP * 4.4 + 0.12 * sin(t) + 0.09 * sin(phase), rdY * 32.0 + 0.06 * cos(t)));
    var wB: f32 = fbm3(vec2f(azP * 10.6 - 0.14 * cos(t) + 0.16 * cos(phase), rdY * 54.0 + azP * 4.2));
    var wCurl: f32 = smoothstep(0.38, 0.80, wA * 0.54 + wB * 0.46);

    // Paper-thin morning vapor hovering gently just above the far cove waterline.
    var covePuff: f32 = exp(-sq((azP + 0.24) / 0.18)) * 0.85
                   + exp(-sq((azP - 0.18) / 0.20)) * 0.92
                   + exp(-sq((azP + 0.02) / 0.26)) * 0.42;
    var waterMistY: f32 = 0.003 + 0.009 * wA + 0.003 * sin(azP * 7.2 + phase);
    var waterMist: f32 = exp(-sq((rdY - waterMistY) / (0.0075 + 0.0065 * wB))) * (0.28 + 0.72 * wCurl) * sat(covePuff);

    // Signature floating cool blue-white mist ribbon draped organically across the dark right spruce slope.
    var rightMistY: f32 = 0.056 + 0.054 * smoothstep(0.24, 0.68, azP) + 0.013 * (wA - 0.5);
    var rightMist: f32 = exp(-sq((rdY - rightMistY) / (0.012 + 0.009 * wB))) * smoothstep(0.40, 0.82, wB)
                    * smoothstep(0.22, 0.36, azP) * (1.0 - smoothstep(0.58, 0.78, azP));

    // Softer twin mist wisp tucked quietly inside the dark left conifer hillside.
    var leftMistY: f32 = 0.044 + 0.048 * smoothstep(0.28, 0.70, -azP) + 0.012 * (wB - 0.5);
    var leftMist: f32 = exp(-sq((rdY - leftMistY) / (0.011 + 0.008 * wA))) * smoothstep(0.46, 0.84, wA)
                   * smoothstep(0.26, 0.42, -azP) * (1.0 - smoothstep(0.58, 0.78, -azP));

    var mistAlpha: f32 = sat((waterMist * 0.36 + rightMist * 0.42 + leftMist * 0.28) * mAmt);
    var mistCol: vec3f = mix(vec3f(0.44, 0.56, 0.72), vec3f(0.68, 0.64, 0.74), glowAmt * 0.26);
    col = mix(col, mistCol, mistAlpha);

    var frost: f32 = fbm3(vec2f(azP*19.0+0.26*cos(t),rdY*135.0+0.23*sin(t)));
    var hollow: f32 = exp(-sq((rdY-0.016-0.13*sq(azP)-0.012*frost)*85.0));
    col = mix(col,vec3f(0.18,0.21,0.27),hollow*(1.0-smoothstep(1.08,1.40,abs(azP)))*smoothstep(0.23,0.77,frost)*mAmt*0.59);
    return col*mix(vec3f(0.87,0.88,0.84),vec3f(0.47,0.51,0.58),smoothstep(0.25,0.52,rd.y));
}

fn draw(pixel: vec2f) -> vec4f {
    var az: f32 = surveyAngle(pixel.x);
    var angle: f32 = (pixel.y/344.0)*(0.605+0.575*pixel.y/344.0)-0.022;
    angle -= atan(max(0.0,surveyOffset().y)/60.0);
    var dir: vec3f = vec3f(sin(az)*cos(angle),sin(angle),cos(az)*cos(angle));
    var light: vec3f = evalAlpineHorizon(dir,sunVector(),fract(uniforms.travel)*PERIOD_Z,fract(uniforms.time)*TAU);
    return vec4f(light,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
