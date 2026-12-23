// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    pitch: f32,
    heat: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn hash2(p: vec2i) -> vec2f {
    return vec2f(hashCell(vec2i(p + vec2i(11, 3))), hashCell(vec2i(p + vec2i(47, 29))));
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

// Sharp ridged multifractal noise for angular volcanic crags and fractured ridges.
fn ridgedFbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.54;
    var v: f32 = 0.0;
    var w: f32 = 1.0;
    for (var i: i32 = 0; i < 5; i++) {
        var n: f32 = 1.0 - abs(2.0 * noise2(p) - 1.0);
        n = n * n * w;
        w = clamp(n * 1.65, 0.25, 1.0);
        v += a * n;
        p = vec2f(1.68*p.x-1.22*p.y,1.22*p.x+1.68*p.y) + vec2f(5.17, -9.43);
        a *= 0.50;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

// Cellular Voronoi returning (f1, edgeDist = f2 - f1, cellId).
fn voronoi2(p: vec2f) -> vec3f {
    var n: vec2f = floor(p);
    var f: vec2f = fract(p);
    var f1: f32 = 8.0;
    var f2: f32 = 8.0;
    var id: f32 = 0.0;
    for (var j: i32 = -1; j <= 1; j++) {
        for (var i: i32 = -1; i <= 1; i++) {
            var g: vec2f = vec2f(f32(i), f32(j));
            var o: vec2f = vec2f(0.12) + 0.76 * hash2(vec2i(n + g));
            var r: vec2f = g + o - f;
            var d: f32 = dot(r, r);
            if (d < f1) {
                f2 = f1;
                f1 = d;
                id = hashCell(vec2i(n + g + vec2f(71.0, 19.0)));
            } else if (d < f2) {
                f2 = d;
            }
        }
    }
    var d1: f32 = sqrt(f1);
    var d2: f32 = sqrt(f2);
    return vec3f(d1, d2 - d1, id);
}

// Diagonal cliff break separating the raised left basalt headland from the lower braided melt plain.
fn headlandEdge(z: f32) -> f32 {
    return -1.25 + 0.14 * z + 0.88 * sin(0.27 * z + 0.52) - 0.44 * sin(0.59 * z - 0.8);
}

// Evaluate height (r), molten lava mask (g), angular basalt plate relief (b), and cascade/flow coord (a).
fn terrainField(p: vec2f) -> vec4f {
    var outcrop: f32 = fbm(p * 0.24 + vec2f(2.1, -1.3));
    var field: f32 = fbm(p * 0.96 + vec2f(3.79, 1.42));
    var ridgeCoarse: f32 = ridgedFbm(p * 0.68 + vec2f(-2.4, 4.1));
    var ridgeFine: f32 = ridgedFbm(p * 2.15 + vec2f(7.3, -3.8));
    var warp: vec2f = vec2f(fbm(p * 0.52 + vec2f(4.2, 1.7)) - 0.5,
                     fbm(p * 0.52 + vec2f(-3.1, 7.9)) - 0.5);

    // Sharp flat-topped polygonal basalt slabs (steep fracture cliffs, flat angular tops, not round domes).
    var vCoarse: vec3f = voronoi2(p * 0.62 + 0.45 * warp);
    var vMed: vec3f = voronoi2(p * 1.85 + 0.28 * warp + 0.14 * vec2f(field - 0.5));
    var slabTop: f32 = pow(smoothstep(0.015, 0.17, vCoarse.y), 0.45);
    var slabTilt: f32 = (vCoarse.z - 0.5) * 0.22 + (vMed.z - 0.5) * 0.10;
    var cragFacet: f32 = pow(smoothstep(0.012, 0.16, vMed.y), 0.50);
    var fractureSeam: f32 = 1.0 - smoothstep(0.01, 0.085, vCoarse.y);

    // Diagonal left-to-right stepped basalt headland opening into a wide flat distant volcanic plain.
    var edgeX: f32 = headlandEdge(p.y) + 0.82 * (outcrop - 0.5) + 0.36 * (field - 0.5);
    var diag: f32 = p.x - edgeX;
    var camClear: f32 = smoothstep(1.35, 4.25, p.y);
    var nearBank: f32 = 1.0 - 0.92 * smoothstep(10.5, 29.0, p.y);
    var rawShelf: f32 = sat((-diag + 0.65) / 3.8) * camClear * nearBank;

    // Crisp stepped basalt terraces with angular fractured cliff risers and flat stepped benches.
    var tCoord: f32 = rawShelf * 2.75 + 0.28 * (vCoarse.z - 0.5) + 0.16 * (ridgeCoarse - 0.5);
    var tFloor: f32 = floor(tCoord);
    var tFrac: f32 = fract(tCoord);
    var tSmooth: f32 = smoothstep(0.08, 0.54, tFrac);
    var terraceLevel: f32 = (tFloor + tSmooth) / 2.75;
    var riserSlope: f32 = smoothstep(0.04, 0.28, tFrac) * (1.0 - smoothstep(0.32, 0.62, tFrac));
    var terraceH: f32 = terraceLevel * 1.12;

    // Seat hero tower (-2.16, 8.42) on a firm rocky basalt bench and right tower (4.35, 17.4) on a volcanic island.
    var heroPad: f32 = exp(-dot(p - vec2f(-2.16, 8.42), p - vec2f(-2.16, 8.42)) / 6.2);
    var islandDist: f32 = length((p - vec2f(4.35, 17.4)) * vec2f(0.85, 1.05));
    var rightIsland: f32 = (1.0 - smoothstep(0.85, 2.75, islandDist + 0.48 * (field - 0.5))) * (0.45 + 0.55 * slabTop);

    // Distant volcanic benches with subtle stepped shelves across the whole plain.
    var farFade: f32 = 1.0 - smoothstep(26.0, 42.0, p.y);
    var farShelf: f32 = smoothstep(14.0, 34.0, p.y) * smoothstep(0.48, 0.78, outcrop + 0.16 * slabTop) * 0.24;
    var lowRim: f32 = smoothstep(0.36, 0.76, outcrop + 0.24 * slabTilt) * 0.14 * farFade;

    // Sharp-crested ropy pahoehoe folds arcing downslope across the dark basalt headland.
    var ropeCoord: f32 = (p.x * 1.24 - p.y * 0.52) * 5.2 + 4.4 * field + 1.9 * vCoarse.x;
    var ropeCrest: f32 = 1.0 - abs(sin(ropeCoord));
    ropeCrest = ropeCrest * ropeCrest;
    var ropeMask: f32 = sat(rawShelf * 1.25 + 0.28 * rightIsland) * (0.40 + 0.60 * slabTop);

    // Main braided molten river along the headland foot, plus wide right and far braided magma veins.
    var mainCenter: f32 = edgeX + 1.32 + 0.72 * sin(0.42 * p.y - 0.35) + 0.62 * (field - 0.5);
    var forkCenter: f32 = edgeX + 4.05 - 1.15 * sin(0.31 * p.y + 1.15) + 0.80 * (outcrop - 0.5);
    var wideSpread: f32 = 1.0 + 0.72 * smoothstep(12.0, 36.0, p.y);
    var mainRiver: f32 = 1.0 - smoothstep(0.28 * wideSpread, 1.42 * wideSpread, abs(p.x - mainCenter));
    var forkRiver: f32 = 1.0 - smoothstep(0.22 * wideSpread, 1.12 * wideSpread, abs(p.x - forkCenter));

    // Upper lava cascades pouring diagonally over stepped basalt risers from the left shelf.
    var spillA: f32 = p.x - (-1.75 + 0.36 * (p.y - 5.2) + 0.44 * sin(0.75 * p.y + 0.6) + 0.34 * (field - 0.5));
    var spillB: f32 = p.x - (-0.65 + 0.42 * (p.y - 11.2) + 0.52 * sin(0.62 * p.y - 1.1) + 0.38 * (field - 0.5));
    var cascadeA: f32 = (1.0 - smoothstep(0.12, 0.56, abs(spillA))) * smoothstep(3.4, 5.2, p.y) * (1.0 - smoothstep(10.6, 13.0, p.y));
    var cascadeB: f32 = (1.0 - smoothstep(0.14, 0.66, abs(spillB))) * smoothstep(8.6, 10.8, p.y) * (1.0 - smoothstep(18.5, 22.0, p.y));
    var cascadeMask: f32 = sat(max(cascadeA, cascadeB) * (1.0 - 0.88 * heroPad));

    // High-contrast dark cooled crust islands inside the braided basin and distant plain (both left & right).
    var basinZone: f32 = sat(smoothstep(-0.30, 1.25, diag) * (1.0 - 0.88 * rightIsland));
    var farPlainZone: f32 = smoothstep(20.0, 38.0, p.y);
    var braidUV: vec2f = vec2f(p.x * 0.64 + 0.48 * sin(p.y * 0.30), p.y * 0.34);
    var braidNoise: f32 = fbm(braidUV * 1.45 + 0.55 * warp);
    var braidRibbon: f32 = 1.0 - smoothstep(0.035, 0.19, abs(braidNoise - 0.49));
    var farVeins: f32 = (1.0 - smoothstep(0.03, 0.16, abs(fbm(p * vec2f(0.24, 0.16) + 0.45 * warp) - 0.50))) * farPlainZone * 0.72;
    var crustRaft: f32 = smoothstep(0.45, 0.62, fbm(braidUV * 2.2 + vec2f(6.2, -2.4)) + 0.24 * cragFacet);
    var basinMolten: f32 = sat(max(max(mainRiver, forkRiver), max(basinZone * braidRibbon * 0.95, farVeins)) * (1.0 - 0.76 * crustRaft * (1.0 - 0.58 * mainRiver)));

    // Selective incandescent Voronoi fissure cracks tucked deep inside the dark left basalt headland.
    var crackGate: f32 = smoothstep(0.38, 0.72, fbm(p * 0.50 + vec2f(-5.4, 2.8)));
    var basaltCrack: f32 = fractureSeam * crackGate * sat(rawShelf + 0.35) * (1.0 - 0.55 * heroPad);

    var lavaMask: f32 = sat(max(max(basinMolten, cascadeMask * 0.94), basaltCrack * 0.86));
    lavaMask *= (1.0 - 0.86 * rightIsland) * (1.0 - 0.82 * heroPad);

    // Jagged volcanic rock height: flat fractured slabs + ridged multifractal crags + sharp ropy folds.
    var angularRock: f32 = (0.14 * slabTop + 0.10 * cragFacet + 0.22 * ridgeCoarse + 0.10 * ridgeFine + slabTilt)
                      * (0.16 * farFade + 0.84 * rawShelf + 0.42 * rightIsland);
    var crustRelief: f32 = (0.08 * slabTop + 0.06 * ridgeFine) * crustRaft * basinZone * (1.0 - lavaMask);
    var pahoehoeRelief: f32 = (0.075 * ropeCrest + 0.045 * ridgeFine) * ropeMask;
    var rockSteps: f32 = terraceH + rightIsland * 0.28 + farShelf + lowRim * (1.0 - 0.65 * basinMolten);
    var riverCarve: f32 = 0.24 * basinMolten + 0.15 * cascadeMask + 0.11 * basaltCrack;
    var camBed: f32 = -0.14 + 0.045 * sin(p.y * 0.42) * farFade + 0.035 * (outcrop - 0.5);
    var height: f32 = camBed + rockSteps + angularRock + crustRelief + pahoehoeRelief - riverCarve;

    // Seat hero tower shelf cleanly around y=0.55..0.88 (generous blade-tip clearance, solid rock footing).
    height = mix(height, clamp(height, 0.54, 0.86), heroPad * 0.75);
    // Keep camera travel envelope well clear of foreground rock.
    var camZone: f32 = exp(-dot(p - vec2f(0.0, 0.5), p - vec2f(0.0, 0.5)) / 5.5);
    height = mix(height, min(height, 0.48), camZone);

    // Pack sharp basalt facet/ridge relief in B (0 in deep cracks, 1 on sharp crests), flow boost in A.
    var rockFacet: f32 = sat(0.42 * slabTop + 0.34 * ridgeCoarse + 0.28 * ropeCrest * ropeMask + 0.18 * cragFacet - 0.55 * fractureSeam);
    var flowBoost: f32 = sat(0.28 + 0.62 * riserSlope * cascadeMask + 0.36 * mainRiver + 0.26 * cascadeMask);
    return vec4f(height, lavaMask, rockFacet, flowBoost);
}

fn draw(pixel: vec2f) -> vec4f {
    // Share fractured basalt height, molten channels, rock facets, and flow potential across passes.
    // Stretch the far cells with distance. Keep the steps around the camera fine.
    var uv: vec2f = (pixel - vec2f(320.0, 190.0)) * 0.076;
    var tailZ: f32 = max(0.0, uv.y - 16.0);
    var z: f32 = uv.y + 0.32 * tailZ * tailZ;
    // Pack the reverse slope and both lateral aprons more coarsely.
    // The first derivative matches the central grid at each join.
    var back: f32 = max(0.0,-3.0-uv.y);
    z -= 1.04*back*back;
    var side: f32 = max(0.0,abs(uv.x)-13.0);
    var sideX: f32 = uv.x+sign(uv.x)*0.96*side*side;
    var p: vec2f = vec2f(sideX * (1.0 + 0.063 * max(0.0, z - 9.0)), z);
    return terrainField(p);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
