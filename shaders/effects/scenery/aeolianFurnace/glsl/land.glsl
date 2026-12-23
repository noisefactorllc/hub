#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float pitch;
uniform float heat;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

vec2 hash2(ivec2 p) {
    return vec2(hashCell(ivec2(p + ivec2(11, 3))), hashCell(ivec2(p + ivec2(47, 29))));
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

// Sharp ridged multifractal noise for angular volcanic crags and fractured ridges.
float ridgedFbm(vec2 q) {
    vec2 p = q;
    float a = 0.54;
    float v = 0.0;
    float w = 1.0;
    for (int i = 0; i < 5; i++) {
        float n = 1.0 - abs(2.0 * noise2(p) - 1.0);
        n = n * n * w;
        w = clamp(n * 1.65, 0.25, 1.0);
        v += a * n;
        p = vec2(1.68*p.x-1.22*p.y,1.22*p.x+1.68*p.y) + vec2(5.17, -9.43);
        a *= 0.50;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

// Cellular Voronoi returning (f1, edgeDist = f2 - f1, cellId).
vec3 voronoi2(vec2 p) {
    vec2 n = floor(p);
    vec2 f = fract(p);
    float f1 = 8.0;
    float f2 = 8.0;
    float id = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 o = vec2(0.12) + 0.76 * hash2(ivec2(n + g));
            vec2 r = g + o - f;
            float d = dot(r, r);
            if (d < f1) {
                f2 = f1;
                f1 = d;
                id = hashCell(ivec2(n + g + vec2(71.0, 19.0)));
            } else if (d < f2) {
                f2 = d;
            }
        }
    }
    float d1 = sqrt(f1);
    float d2 = sqrt(f2);
    return vec3(d1, d2 - d1, id);
}

// Diagonal cliff break separating the raised left basalt headland from the lower braided melt plain.
float headlandEdge(float z) {
    return -1.25 + 0.14 * z + 0.88 * sin(0.27 * z + 0.52) - 0.44 * sin(0.59 * z - 0.8);
}

// Evaluate height (r), molten lava mask (g), angular basalt plate relief (b), and cascade/flow coord (a).
vec4 terrainField(vec2 p) {
    float outcrop = fbm(p * 0.24 + vec2(2.1, -1.3));
    float field = fbm(p * 0.96 + vec2(3.79, 1.42));
    float ridgeCoarse = ridgedFbm(p * 0.68 + vec2(-2.4, 4.1));
    float ridgeFine = ridgedFbm(p * 2.15 + vec2(7.3, -3.8));
    vec2 warp = vec2(fbm(p * 0.52 + vec2(4.2, 1.7)) - 0.5,
                     fbm(p * 0.52 + vec2(-3.1, 7.9)) - 0.5);

    // Sharp flat-topped polygonal basalt slabs (steep fracture cliffs, flat angular tops, not round domes).
    vec3 vCoarse = voronoi2(p * 0.62 + 0.45 * warp);
    vec3 vMed = voronoi2(p * 1.85 + 0.28 * warp + 0.14 * vec2(field - 0.5));
    float slabTop = pow(smoothstep(0.015, 0.17, vCoarse.y), 0.45);
    float slabTilt = (vCoarse.z - 0.5) * 0.22 + (vMed.z - 0.5) * 0.10;
    float cragFacet = pow(smoothstep(0.012, 0.16, vMed.y), 0.50);
    float fractureSeam = 1.0 - smoothstep(0.01, 0.085, vCoarse.y);

    // Diagonal left-to-right stepped basalt headland opening into a wide flat distant volcanic plain.
    float edgeX = headlandEdge(p.y) + 0.82 * (outcrop - 0.5) + 0.36 * (field - 0.5);
    float diag = p.x - edgeX;
    float camClear = smoothstep(1.35, 4.25, p.y);
    float nearBank = 1.0 - 0.92 * smoothstep(10.5, 29.0, p.y);
    float rawShelf = sat((-diag + 0.65) / 3.8) * camClear * nearBank;

    // Crisp stepped basalt terraces with angular fractured cliff risers and flat stepped benches.
    float tCoord = rawShelf * 2.75 + 0.28 * (vCoarse.z - 0.5) + 0.16 * (ridgeCoarse - 0.5);
    float tFloor = floor(tCoord);
    float tFrac = fract(tCoord);
    float tSmooth = smoothstep(0.08, 0.54, tFrac);
    float terraceLevel = (tFloor + tSmooth) / 2.75;
    float riserSlope = smoothstep(0.04, 0.28, tFrac) * (1.0 - smoothstep(0.32, 0.62, tFrac));
    float terraceH = terraceLevel * 1.12;

    // Seat hero tower (-2.16, 8.42) on a firm rocky basalt bench and right tower (4.35, 17.4) on a volcanic island.
    float heroPad = exp(-dot(p - vec2(-2.16, 8.42), p - vec2(-2.16, 8.42)) / 6.2);
    float islandDist = length((p - vec2(4.35, 17.4)) * vec2(0.85, 1.05));
    float rightIsland = (1.0 - smoothstep(0.85, 2.75, islandDist + 0.48 * (field - 0.5))) * (0.45 + 0.55 * slabTop);

    // Distant volcanic benches with subtle stepped shelves across the whole plain.
    float farFade = 1.0 - smoothstep(26.0, 42.0, p.y);
    float farShelf = smoothstep(14.0, 34.0, p.y) * smoothstep(0.48, 0.78, outcrop + 0.16 * slabTop) * 0.24;
    float lowRim = smoothstep(0.36, 0.76, outcrop + 0.24 * slabTilt) * 0.14 * farFade;

    // Sharp-crested ropy pahoehoe folds arcing downslope across the dark basalt headland.
    float ropeCoord = (p.x * 1.24 - p.y * 0.52) * 5.2 + 4.4 * field + 1.9 * vCoarse.x;
    float ropeCrest = 1.0 - abs(sin(ropeCoord));
    ropeCrest = ropeCrest * ropeCrest;
    float ropeMask = sat(rawShelf * 1.25 + 0.28 * rightIsland) * (0.40 + 0.60 * slabTop);

    // Main braided molten river along the headland foot, plus wide right and far braided magma veins.
    float mainCenter = edgeX + 1.32 + 0.72 * sin(0.42 * p.y - 0.35) + 0.62 * (field - 0.5);
    float forkCenter = edgeX + 4.05 - 1.15 * sin(0.31 * p.y + 1.15) + 0.80 * (outcrop - 0.5);
    float wideSpread = 1.0 + 0.72 * smoothstep(12.0, 36.0, p.y);
    float mainRiver = 1.0 - smoothstep(0.28 * wideSpread, 1.42 * wideSpread, abs(p.x - mainCenter));
    float forkRiver = 1.0 - smoothstep(0.22 * wideSpread, 1.12 * wideSpread, abs(p.x - forkCenter));

    // Upper lava cascades pouring diagonally over stepped basalt risers from the left shelf.
    float spillA = p.x - (-1.75 + 0.36 * (p.y - 5.2) + 0.44 * sin(0.75 * p.y + 0.6) + 0.34 * (field - 0.5));
    float spillB = p.x - (-0.65 + 0.42 * (p.y - 11.2) + 0.52 * sin(0.62 * p.y - 1.1) + 0.38 * (field - 0.5));
    float cascadeA = (1.0 - smoothstep(0.12, 0.56, abs(spillA))) * smoothstep(3.4, 5.2, p.y) * (1.0 - smoothstep(10.6, 13.0, p.y));
    float cascadeB = (1.0 - smoothstep(0.14, 0.66, abs(spillB))) * smoothstep(8.6, 10.8, p.y) * (1.0 - smoothstep(18.5, 22.0, p.y));
    float cascadeMask = sat(max(cascadeA, cascadeB) * (1.0 - 0.88 * heroPad));

    // High-contrast dark cooled crust islands inside the braided basin and distant plain (both left & right).
    float basinZone = sat(smoothstep(-0.30, 1.25, diag) * (1.0 - 0.88 * rightIsland));
    float farPlainZone = smoothstep(20.0, 38.0, p.y);
    vec2 braidUV = vec2(p.x * 0.64 + 0.48 * sin(p.y * 0.30), p.y * 0.34);
    float braidNoise = fbm(braidUV * 1.45 + 0.55 * warp);
    float braidRibbon = 1.0 - smoothstep(0.035, 0.19, abs(braidNoise - 0.49));
    float farVeins = (1.0 - smoothstep(0.03, 0.16, abs(fbm(p * vec2(0.24, 0.16) + 0.45 * warp) - 0.50))) * farPlainZone * 0.72;
    float crustRaft = smoothstep(0.45, 0.62, fbm(braidUV * 2.2 + vec2(6.2, -2.4)) + 0.24 * cragFacet);
    float basinMolten = sat(max(max(mainRiver, forkRiver), max(basinZone * braidRibbon * 0.95, farVeins)) * (1.0 - 0.76 * crustRaft * (1.0 - 0.58 * mainRiver)));

    // Selective incandescent Voronoi fissure cracks tucked deep inside the dark left basalt headland.
    float crackGate = smoothstep(0.38, 0.72, fbm(p * 0.50 + vec2(-5.4, 2.8)));
    float basaltCrack = fractureSeam * crackGate * sat(rawShelf + 0.35) * (1.0 - 0.55 * heroPad);

    float lavaMask = sat(max(max(basinMolten, cascadeMask * 0.94), basaltCrack * 0.86));
    lavaMask *= (1.0 - 0.86 * rightIsland) * (1.0 - 0.82 * heroPad);

    // Jagged volcanic rock height: flat fractured slabs + ridged multifractal crags + sharp ropy folds.
    float angularRock = (0.14 * slabTop + 0.10 * cragFacet + 0.22 * ridgeCoarse + 0.10 * ridgeFine + slabTilt)
                      * (0.16 * farFade + 0.84 * rawShelf + 0.42 * rightIsland);
    float crustRelief = (0.08 * slabTop + 0.06 * ridgeFine) * crustRaft * basinZone * (1.0 - lavaMask);
    float pahoehoeRelief = (0.075 * ropeCrest + 0.045 * ridgeFine) * ropeMask;
    float rockSteps = terraceH + rightIsland * 0.28 + farShelf + lowRim * (1.0 - 0.65 * basinMolten);
    float riverCarve = 0.24 * basinMolten + 0.15 * cascadeMask + 0.11 * basaltCrack;
    float camBed = -0.14 + 0.045 * sin(p.y * 0.42) * farFade + 0.035 * (outcrop - 0.5);
    float height = camBed + rockSteps + angularRock + crustRelief + pahoehoeRelief - riverCarve;

    // Seat hero tower shelf cleanly around y=0.55..0.88 (generous blade-tip clearance, solid rock footing).
    height = mix(height, clamp(height, 0.54, 0.86), heroPad * 0.75);
    // Keep camera travel envelope well clear of foreground rock.
    float camZone = exp(-dot(p - vec2(0.0, 0.5), p - vec2(0.0, 0.5)) / 5.5);
    height = mix(height, min(height, 0.48), camZone);

    // Pack sharp basalt facet/ridge relief in B (0 in deep cracks, 1 on sharp crests), flow boost in A.
    float rockFacet = sat(0.42 * slabTop + 0.34 * ridgeCoarse + 0.28 * ropeCrest * ropeMask + 0.18 * cragFacet - 0.55 * fractureSeam);
    float flowBoost = sat(0.28 + 0.62 * riserSlope * cascadeMask + 0.36 * mainRiver + 0.26 * cascadeMask);
    return vec4(height, lavaMask, rockFacet, flowBoost);
}

vec4 draw(vec2 pixel) {
    // Share fractured basalt height, molten channels, rock facets, and flow potential across passes.
    // Stretch the far cells with distance. Keep the steps around the camera fine.
    vec2 uv = (pixel - vec2(320.0, 190.0)) * 0.076;
    float tailZ = max(0.0, uv.y - 16.0);
    float z = uv.y + 0.32 * tailZ * tailZ;
    // Pack the reverse slope and both lateral aprons more coarsely.
    // The first derivative matches the central grid at each join.
    float back = max(0.0,-3.0-uv.y);
    z -= 1.04*back*back;
    float side = max(0.0,abs(uv.x)-13.0);
    float sideX = uv.x+sign(uv.x)*0.96*side*side;
    vec2 p = vec2(sideX * (1.0 + 0.063 * max(0.0, z - 9.0)), z);
    return terrainField(p);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
