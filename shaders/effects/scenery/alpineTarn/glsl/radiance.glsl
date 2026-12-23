#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float alpenglow;
uniform float snow;
uniform float clarity;
uniform float ripples;
uniform float mist;
uniform sampler2D profileTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

float tarnCenterX(float z) {
    float a = z*(TAU/24.0);
    return 0.62*sin(a)-0.28*cos(2.0*a+0.7);
}

float surveyAngle(float col) {
    // Keep the original angular density over the glacier. The outer
    // columns continue around the tarn, with a guard texel at the join.
    if (col<321.0) { return -1.05+(col-321.0)*((3.14159265-1.05)/320.0); }
    if (col>1473.0) { return 1.05+(col-1473.0)*((3.14159265-1.05)/320.0); }
    return ((col-321.0)/1152.0-0.5)*2.10;
}

vec3 surveyOffset() {
    if (!rigChanged()) { return vec3(0.0); }
    float t = fract(time)*TAU;
    float scroll = fract(travel)*24.0;
    float driftX = (drift-0.5)*1.15+0.14*sin(t);
    vec3 eye = vec3(tarnCenterX(scroll)+driftX,1.39+(altitude-0.5)*0.62+0.025*cos(t),scroll);
    vec3 lookAt = vec3(tarnCenterX(scroll+12.0)+driftX*0.35,1.38+(altitude-0.5)*0.24,scroll+14.0);
    vec3 fwd = normalize(lookAt-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    return rigOrigin(vec3(0.0),right,up,fwd,5.0);
}

float surveyColumn(float angle) {
    if (abs(angle)<=1.05) { return 321.0+(angle/2.10+0.5)*1152.0; }
    return 897.0+sign(angle)*(576.0+(abs(angle)-1.05)*(320.0/(3.14159265-1.05)));
}

#include "shared/sceneryHash.glsl"

float fbm3(vec2 p) {
    float a = nm_scenery_noise(p);
    vec2 q = vec2(1.71*p.x-1.11*p.y,1.11*p.x+1.71*p.y)+vec2(6.5,0.34);
    return a*0.55+nm_scenery_noise(q)*0.28+nm_scenery_noise(q*2.13+vec2(56.31))*0.17;
}

vec3 sunVector() {
    return normalize(vec3(-0.76,0.28,-0.58));
}
// Sharp ridged multifractal noise for craggy glaciated granite horns, vertical headwalls, and aretes.
float cirqueRidge(vec2 q) {
    vec2 p = q;
    float s = 0.0;
    float a = 0.52;
    float w = 1.0;
    for (int i = 0; i < 4; i++) {
        float n = 1.0 - abs(2.0 * nm_scenery_noise(p) - 1.0);
        n = n * n * w;
        w = clamp(n * 1.78, 0.20, 1.0);
        s += a * n;
        p = vec2(1.64 * p.x - 1.20 * p.y, 1.20 * p.x + 1.64 * p.y) + vec2(9.7, -6.3);
        a *= 0.49;
    }
    return s;
}

// Curved U-shaped far tarn shoreline distance (closest along flanking walls, deepest in central scree cove).

float radialSample(int col, int row) {
    return texelFetch(profileTex,ivec2(col,row/4),0)[row%4];
}

float cirqueHeight(vec2 xz) {
    vec2 rel = xz-vec2(0.45*sin(fract(travel)*TAU),0.0);
    rel -= surveyOffset().xz;
    float tc = clamp(surveyColumn(atan(rel.x,rel.y))-0.5,0.0,1792.999);
    float d = clamp((length(rel)-24.0)/0.75,0.0,166.999);
    int i = int(tc);
    int j = int(d);
    return mix(mix(radialSample(i,j),radialSample(i+1,j),fract(tc)),
               mix(radialSample(i,j+1),radialSample(i+1,j+1),fract(tc)),fract(d));
}

// High-frequency analytical granite cleavage & dihedral rock micro-relief for sharp cliff shading.
float graniteRelief(vec3 p) {
    // Vertical fracture ribs + tilted granite jointing planes + crisp fine crag grain.
    float vRib = 1.0 - abs(2.0 * nm_scenery_noise(vec2(p.x * 0.62 + p.z * 0.14, p.y * 0.20 + p.z * 0.10)) - 1.0);
    float jDiag = 1.0 - abs(2.0 * nm_scenery_noise(vec2(p.x * 0.36 + p.y * 0.58, p.z * 0.26 - p.y * 0.32)) - 1.0);
    float fineCrag = 1.0 - abs(2.0 * nm_scenery_noise(vec2(p.x * 1.48 - p.y * 0.52, p.y * 1.32 + p.z * 0.64)) - 1.0);
    float grit = nm_scenery_noise(vec2(p.x * 3.4 + p.z * 1.1, p.y * 3.1 - p.x * 0.7));
    return vRib * vRib * 0.44 + jDiag * jDiag * 0.28 + fineCrag * 0.19 + grit * 0.09;
}

// Dense overlapping multi-spire subalpine conifer skyline silhouette (organic tiered boughs, no 1D toothpicks).
// Returns vec2(crownHeight, boughEdgeShade) for a layered stand at azimuth u.
vec2 coniferStandProfile(float u, float density, float seed) {
    float hMax = 0.0;
    float shade = 0.5;
    float s = u * density + seed;
    float cell0 = floor(s);
    for (int k = -2; k <= 2; k++) {
        float id = cell0 + float(k);
        float h1 = nm_scenery_hash(ivec2(roundEven((vec2(id, seed + 1.37))*100.0)));
        float h2 = nm_scenery_hash(ivec2(roundEven((vec2(id, seed + 7.91))*100.0)));
        float h3 = nm_scenery_hash(ivec2(roundEven((vec2(id, seed + 15.23))*100.0)));
        // Natural clustered spruce stands with varied heights & broad overlapping bases.
        float cluster = 0.52 + 0.48 * nm_scenery_noise(vec2(id * 0.19, seed * 0.7));
        float center = id + 0.18 + 0.64 * h1;
        float dx = abs(s - center);
        float halfW = 0.48 + 0.46 * h2;
        float peakH = (0.34 + 0.66 * h3 * h3) * cluster;
        // Tapered spruce cone with subtle stepped horizontal bough ledges along its flank.
        float normD = sat(1.0 - dx / halfW);
        float cone = pow(normD, 1.42) * peakH;
        float boughStep = 0.055 * sin(normD * 19.0 + h1 * TAU) * normD * peakH;
        float treeH = max(0.0, cone + boughStep);
        if (treeH > hMax) {
            hMax = treeH;
            // Subtle sunlit left-side crown sheen vs deep shadowed core.
            shade = sat(0.25 + 0.75 * normD * (0.65 + 0.35 * step(s, center)));
        }
    }
    return vec2(hMax, shade);
}

// Evaluate complete far alpine cirque, dawn sky, layered subalpine conifer forest, and delicate morning mist.
vec3 evalAlpineHorizon(vec3 rd, vec3 sunDir, float zScroll, float t) {
    float az = atan(rd.x,rd.z);
    float rdY = rd.y;
    float yUp = max(0.0, rdY);
    float phase = (zScroll / 24.0) * TAU;
    // Gentle cyclic lateral parallax sway matched to foreground travel (strictly periodic over 24.0).
    float azP = az + 0.011 * sin(phase);
    azP = mix(azP,1.72*rd.x+0.011*sin(phase),smoothstep(1.42,3.10,abs(az)));
    float glowAmt = sat(alpenglow);
    float snowAmt = sat(snow);
    float mAmt = sat(mist);

    float flankPol = smoothstep(0.18, 0.98, abs(azP));
    vec3 skyZen = mix(vec3(0.056, 0.145, 0.365), vec3(0.036, 0.098, 0.275), flankPol * 0.65);
    vec3 skyMid = vec3(0.158, 0.295, 0.560);
    vec3 skyLowCool = vec3(0.290, 0.415, 0.655);
    // Warm delicate rose-lavender dawn blush pooled behind the left-center & central glacier pass.
    float dawnPool = exp(-sq((azP + 0.14) / 0.52)) * (1.0 - smoothstep(0.06, 0.34, yUp));
    vec3 blushCol = mix(vec3(0.44, 0.41, 0.58), vec3(0.76, 0.56, 0.62), glowAmt);
    vec3 skyLow = mix(skyLowCool, blushCol, dawnPool * (0.42 + 0.46 * glowAmt));

    vec3 sky = mix(skyMid, skyZen, pow(max(1e-4, yUp), 0.54));
    sky = mix(skyLow, sky, smoothstep(0.0, 0.28, yUp));

    // Defined diagonal wispy rose-violet & salmon-peach high dawn cirrus streaks sweeping across the sky.
    if (yUp > 0.03) {
        // Sheared diagonal streak coordinates sweeping gracefully from lower-left to upper-right.
        float diagU = azP * 2.75 - yUp * 2.15 + 0.04 * sin(t);
        float diagV = yUp * 16.5 + azP * 2.8 + 0.03 * cos(t);
        float c1 = fbm3(vec2(diagU * 1.35 + 1.4, diagV * 0.92 + 2.1));
        float c2 = fbm3(vec2(diagU * 2.95 + c1 * 1.15, diagV * 1.95 - c1 * 0.72));
        float filament = smoothstep(0.42, 0.80, c1 * 0.52 + c2 * 0.48);
        // Fine parallel feathered cirrus striations inside each streak band.
        float stria = 0.55 + 0.45 * sin(diagV * 6.2 + c2 * 5.2);
        float streak = filament * stria * smoothstep(0.04, 0.16, yUp) * (1.0 - smoothstep(0.34, 0.60, yUp));
        // Concentrate warm rosy wisps over left-to-center sky, fading softer toward upper right.
        float warmSide = sat(0.85 - 0.55 * smoothstep(-0.32, 0.58, azP));
        vec3 cirrusCool = vec3(0.34, 0.42, 0.66);
        vec3 cirrusWarm = mix(vec3(0.68, 0.50, 0.62), vec3(0.92, 0.62, 0.56), glowAmt * warmSide);
        vec3 cirrusCol = mix(cirrusCool, cirrusWarm, sat(0.28 + 0.72 * c2 * warmSide));
        sky = mix(sky, cirrusCol, streak * (0.34 + 0.24 * glowAmt));
    }

    vec3 col = sky;

    float hitD = -1.0;
    vec3 hitP = vec3(0.0);
    if (rdY < 0.49) {
        vec3 eyeC = vec3(0.45*sin(phase),1.25+0.06*cos(phase),0.0);
        eyeC += surveyOffset();
        vec2 axis = normalize(rd.xz);
        float slope = max(0.0001,rd.y)/max(length(rd.xz),0.001);
        if (rigChanged()) { slope = rd.y/max(length(rd.xz),0.001); }
        int colId = int(clamp(surveyColumn(az),0.0,1793.0));
        float prev = -1000.0;
        for (int k = 0; k < 42; k++) {
            float d = 24.0+float(k)*3.0;
            vec4 heights = texelFetch(profileTex,ivec2(colId,k),0);
            vec4 delta = heights-vec4(eyeC.y+slope*d)-slope*vec4(0.0,0.75,1.50,2.25);
            if (max(max(delta.x,delta.y),max(delta.z,delta.w))>=0.0) {
                for (int j = 0; j < 4; j++) {
                    if (delta[j]>=0.0) {
                        float ratio = sat(delta[j]/max(0.0001,delta[j]-prev));
                        hitD = d+(float(j)-ratio)*0.75;
                        hitP = eyeC+vec3(axis.x,slope,axis.y)*hitD;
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
        float eps = 0.34;
        float hL = cirqueHeight(hitP.xz - vec2(eps, 0.0));
        float hR = cirqueHeight(hitP.xz + vec2(eps, 0.0));
        float hD = cirqueHeight(hitP.xz - vec2(0.0, eps));
        float hU = cirqueHeight(hitP.xz + vec2(0.0, eps));
        vec3 macroN = normalize(vec3(hL - hR, 2.0 * eps, hD - hU));
        float concavity = sat((0.25 * (hL + hR + hD + hU) - hitP.y) * 0.65);

        // Analytical high-frequency rock cleavage micro-normal perturbation (crisp faceted granite cliffs!).
        float mEps = 0.24;
        float r0 = graniteRelief(hitP);
        float rx = graniteRelief(hitP + vec3(mEps, 0.0, 0.0)) - r0;
        float ry = graniteRelief(hitP + vec3(0.0, mEps, 0.0)) - r0;
        float rz = graniteRelief(hitP + vec3(0.0, 0.0, mEps)) - r0;
        float distFade = 1.0 - smoothstep(68.0, 142.0, hitD) * 0.35;
        vec3 rockN = normalize(macroN - vec3(rx, ry * 0.55, rz) * (2.65 * distFade));

        float sunVis = 1.0;
        float shD = 2.4;
        for (int s = 0; s < 6; s++) {
            vec3 sp = hitP + sunDir * shD;
            float shH = cirqueHeight(sp.xz);
            float clearance = sp.y - shH;
            sunVis = min(sunVis, smoothstep(-0.35, 1.35 + 0.045 * shD, clearance));
            shD = shD * 1.62 + 1.8;
        }

        // Snow collects below the cirque headwall in recessed saddles.
        // The deposition line breaks at fissures, exposed fins and talus.
        vec2 seamUV = vec2(hitP.x+0.22*hitP.y,hitP.z-0.31*hitP.x+0.46*hitP.y);
        float flake = nm_scenery_noise(seamUV*vec2(2.31,1.72));
        float groove = abs(2.0*nm_scenery_noise(seamUV*vec2(0.58,0.21)+vec2(0.59*r0,0.24*flake))-1.0);
        float rockBreak = sat(0.43*r0+0.34*flake+0.23*groove);
        float snowline = 12.2+4.7*(1.0-snowAmt)+1.85*sin(hitP.x*0.24+1.48*r0)+1.8*groove;
        float dip = smoothstep(0.20,0.88,0.55*macroN.y+0.47*rockN.y+0.80*concavity);
        float bedding = 0.55*nm_scenery_noise(hitP.xz*vec2(0.31,0.56))+0.45*flake;
        float lee = smoothstep(0.28,0.63,dip+0.47*(bedding-0.48)-0.18*groove);
        float drifts = smoothstep(snowline-1.8,snowline+2.4,hitP.y+2.6*concavity);
        float basin = exp(-sq((hitP.y-17.8-0.074*hitP.x)*0.32));
        float glacierMask = sat((0.29*drifts+0.69*basin)*lee);
        float wash = (1.0-smoothstep(0.02,0.115,groove))*smoothstep(7.4,17.2,hitP.y);
        float snowMask = sat(glacierMask+wash*(0.085+0.27*concavity))*smoothstep(0.13,0.48,bedding+0.45*concavity);
        // Crisp blue-ice crevasse striations & bergschrund shadow arcs inside the hanging glacier bowls.
        float flowWarp = nm_scenery_noise(vec2(hitP.x * 0.18, hitP.z * 0.18)) * 2.2;
        float crevWave = abs(sin((hitP.y * 1.45 + hitP.z * 0.42 + flowWarp) * 2.1));
        float crevasse = (1.0 - smoothstep(0.03, 0.22, crevWave)) * glacierMask;
        // Wind-sculpted snow normal (smoother than craggy granite, carrying subtle crevasse & sastrugi edges).
        vec3 snowN = normalize(mix(macroN, rockN, 0.24) + vec3(0.0, 0.12 * crevasse, -0.18 * crevasse));

        // Sweeping pale slate-grey scree & talus cones descending cleanly from the sheer granite headwalls.
        float centerTalus = exp(-sq((hitP.x + 6.5) / 24.0)) * (1.0 - smoothstep(4.5, 13.5, hitP.y));
        float rightTalus = smoothstep(18.0, 48.0, hitP.x) * (1.0 - smoothstep(3.5, 11.5, hitP.y));
        float talusZone = sat(max(centerTalus, rightTalus * 0.85)) * smoothstep(0.28, 0.62, macroN.y) * (1.0 - snowMask);
        float screeStreak = nm_scenery_noise(vec2(hitP.x * 1.85 + hitP.z * 0.25, hitP.y * 0.36 + hitP.z * 0.15));
        float screePebble = nm_scenery_noise(vec2(hitP.x * 4.8, hitP.y * 4.4 + hitP.z * 1.8));

        // Dark charcoal-slate fractured granite cliffs + pale dove-grey scree fans + subtle subalpine turf pockets.
        float darkJoint = smoothstep(0.66, 0.92, 1.0 - r0);
        float lichenTone = nm_scenery_noise(hitP.xz * 0.34 + vec2(2.7, -4.1));
        vec3 granShadow = vec3(0.024, 0.030, 0.044);
        vec3 granFace = mix(vec3(0.095, 0.104, 0.122), vec3(0.145, 0.142, 0.152), lichenTone);
        vec3 rockAlb = mix(granShadow, granFace, sat(r0 * 0.72 + rockBreak * 0.28));
        rockAlb *= (1.0 - 0.52 * darkJoint);

        // Crisp pale grey rocky talus apron with gravity-sorted scree chute lines.
        vec3 screeCol = mix(vec3(0.105, 0.114, 0.128), vec3(0.205, 0.215, 0.228), sat(screeStreak * 0.58 + screePebble * 0.42));
        rockAlb = mix(rockAlb, screeCol, talusZone * 0.82);

        // Subtle dark alpine spruce-moss & high heather patches clinging to lower flanking benches (off center scree).
        float flankSlope = smoothstep(18.0, 44.0, abs(hitP.x + 2.0)) * (1.0 - smoothstep(4.5, 14.0, hitP.y)) * smoothstep(0.32, 0.68, macroN.y);
        float turfNoise = smoothstep(0.40, 0.74, fbm3(hitP.xz * 0.17 + vec2(4.2, -1.9)));
        vec3 alpineTurf = mix(vec3(0.022, 0.042, 0.020), vec3(0.068, 0.092, 0.036), screePebble);
        rockAlb = mix(rockAlb, alpineTurf, flankSlope * turfNoise * 0.62 * (1.0 - talusZone * 0.55));

        // Dramatic dawn photography lighting: crisp cool twilight-blue cliff shadows + warm golden-peach alpenglow crests.
        float ndlRock = sat(dot(rockN, sunDir));
        float ndlSnow = sat(dot(snowN, sunDir));
        float summitBoost = smoothstep(11.0, 23.0, hitP.y);
        float sunDirectRock = ndlRock * sunVis;
        float sunDirectSnow = ndlSnow * sunVis;
        // Grazing warm dawn wrap strictly on high sunlit right/crest slopes.
        float dawnCrest = sat(dot(macroN, normalize(vec3(-0.82, 0.36, -0.45)))) * sunVis * summitBoost;

        float rockAO = sat(0.45 + 0.55 * (1.0 - concavity * 0.55) * (0.65 + 0.35 * r0));
        vec3 skyAmbRock = mix(vec3(0.18, 0.25, 0.44), vec3(0.34, 0.43, 0.64), sat(rockN.y * 0.55 + 0.45)) * rockAO;
        vec3 alpenRockCol = vec3(1.88, 0.96, 0.54) * glowAmt * (sunDirectRock * 0.95 + dawnCrest * 0.42) * (0.28 + 0.82 * summitBoost);
        float cleft = smoothstep(0.012,0.14,groove);
        float patina = (0.65+0.58*flake+0.16*r0)*(0.54+0.46*cleft);
        vec3 litRock = rockAlb*(skyAmbRock+alpenRockCol)*patina;
        litRock += vec3(0.24,0.097,0.038)*dawnCrest*glowAmt*smoothstep(8.0,37.0,hitP.x);

        // Glacier & snow shading: cool deep alpine glacier blue in shadow, glowing warm golden-apricot where sun hits.
        vec3 iceShadow = mix(vec3(0.22, 0.31, 0.47), vec3(0.18, 0.35, 0.60), crevasse * 0.72);
        vec3 iceSunCol = vec3(1.12, 0.86, 0.66);
        float snowLit = sat((sunDirectSnow * 1.15 + dawnCrest * 0.45) * (0.45 + 0.75 * glowAmt));
        vec3 litSnow = mix(iceShadow * (0.74 + 0.30 * sat(snowN.y)), iceSunCol, snowLit) * (1.0 - 0.28 * crevasse);

        vec3 mtnCol = mix(litRock,litSnow*(0.65+0.46*flake),snowMask);
        // Subtle crisp alpine aerial perspective separating close flanks (d~38) from back central peak (d~120).
        float airHaze = sat((hitD - 40.0) / 135.0) * 0.125;
        vec3 hazeCol = mix(vec3(0.15, 0.23, 0.42), vec3(0.36, 0.40, 0.58), smoothstep(0.0, 0.24, rdY));
        float dust = nm_scenery_noise(vec2(hitP.x*4.2,hitP.z*3.17+hitP.y*3.5));
        float apron = smoothstep(0.37,0.66,macroN.y)*(1.0-smoothstep(3.0,10.0,hitP.y));
        mtnCol *= mix(vec3(0.96,0.94,0.87),vec3(1.06,1.01,0.79),apron)*(0.63+0.74*dust);
        col = mix(mtnCol, hazeCol, airHaze);
    }

    float leftBay = smoothstep(0.075, 0.22, -azP);
    float rightBay = smoothstep(0.015, 0.16, azP);
    float bayGate = max(leftBay, rightBay);
    float lift = max(0.0,surveyOffset().y);
    if (lift>0.0) {
        float reach = 60.0;
        if (hitD>0.0) { reach = max(24.0,hitD); }
        rdY = sin(asin(clamp(rd.y,-1.0,1.0))+atan(lift/reach));
    }
    if (bayGate > 0.005) {
        vec2 farStand = coniferStandProfile(azP, 138.0, 3.7);
        float farHill = 0.002 * bayGate + 0.052 * pow(max(1e-4, smoothstep(0.14, 0.82, abs(azP + 0.03))), 1.55);
        float farH = farHill + (0.006 + 0.031 * farStand.x) * bayGate;
        if (rdY < farH + 0.004) {
            float tMask = (1.0 - smoothstep(farH - 0.0020, farH + 0.0020, rdY)) * smoothstep(-0.025, 0.001, rdY) * bayGate;
            float needle = nm_scenery_noise(vec2(azP * 195.0, rdY * 210.0));
            float hFrac = sat(rdY / max(0.022, farH));
            vec3 firDeep = vec3(0.006, 0.014, 0.014);
            vec3 firCrown = vec3(0.024, 0.044, 0.028);
            vec3 firCol = mix(firDeep, firCrown, sat(needle * 0.45 + farStand.y * 0.35 + hFrac * 0.20));
            // Subtle cool distant air softening along far shore bases.
            firCol = mix(firCol, vec3(0.06, 0.09, 0.15), 0.18 * (1.0 - hFrac));
            col = mix(col, firCol, tMask * 0.96);
        }
    }

    float leftFlank = smoothstep(0.24, 0.62, -azP);
    float rightFlank = smoothstep(0.24, 0.64, azP);
    float midGate = max(leftFlank, rightFlank);
    if (midGate > 0.005) {
        vec2 midStand = coniferStandProfile(azP, 103.0, 11.9);
        float leftRamp = 0.022 + 0.153 * pow(max(1e-4, smoothstep(0.24, 0.96, -azP)), 1.42);
        // Right slope dips gently around the exposed lower-right talus fan (azP ~ 0.38..0.58) then climbs steep right wall.
        float talusDip = 0.034 * exp(-sq((azP - 0.46) / 0.16));
        float rightRamp = max(0.012, 0.018 + 0.129 * pow(max(1e-4, smoothstep(0.22, 0.96, azP)), 1.48) - talusDip);
        float flankRamp = mix(leftRamp, rightRamp, step(0.0, azP));
        float midH = flankRamp+0.047*midGate*fbm3(vec2(azP*8.0,19.3)) + (0.008 + 0.082 * midStand.x) * midGate;
        if (rdY < midH + 0.005) {
            float mMask = (1.0 - smoothstep(midH - 0.0024, midH + 0.0024, rdY)) * smoothstep(-0.025, 0.002, rdY) * midGate;
            float boughTex = fbm3(vec2(azP*224.0,rdY*98.0));
            float crest = smoothstep(0.36,0.82,nm_scenery_noise(vec2(azP*13.4,rdY*9.0))+0.45*boughTex-0.17);
            float fingers = smoothstep(0.24,0.85,boughTex+0.12*nm_scenery_noise(vec2(azP*242.0,rdY*280.0)));
            mMask *= mix(0.51,1.0,crest);
            float hFrac = sat(rdY / max(0.035, midH));
            vec3 midDeep = vec3(0.004, 0.012, 0.011);
            vec3 midLit = vec3(0.026, 0.048, 0.024);
            vec3 midCol = mix(midDeep, midLit, sat(boughTex * 0.55 + midStand.y * 0.30 + hFrac * 0.18));
            midCol *= (0.43+1.25*fingers)*(0.52+0.78*crest);
            col = mix(col,midCol,mMask*0.98);
        }
    }

    float edgeGate = max(smoothstep(0.62, 0.96, -azP), smoothstep(0.64, 0.96, azP));
    if (edgeGate > 0.005) {
        vec2 edgeStand = coniferStandProfile(azP, 69.0, 23.4);
        float edgeH = 0.095 * edgeGate + (0.052 + 0.104 * edgeStand.x) * edgeGate;
        if (rdY < edgeH + 0.006) {
            float eMask = (1.0 - smoothstep(edgeH - 0.0026, edgeH + 0.0026, rdY)) * edgeGate;
            float needleTex = nm_scenery_noise(vec2(azP * 150.0, rdY * 170.0));
            vec3 edgeCol = mix(vec3(0.003, 0.009, 0.008), vec3(0.020, 0.038, 0.020), sat(needleTex * 0.52 + edgeStand.y * 0.38));
            col = mix(col, edgeCol, eMask * 0.96);
        }
    }

    if (lift>0.0) { rdY = sin(asin(clamp(rd.y,-1.0,1.0))+atan(lift/60.0)); }
    float wA = fbm3(vec2(azP * 4.4 + 0.12 * sin(t) + 0.09 * sin(phase), rdY * 32.0 + 0.06 * cos(t)));
    float wB = fbm3(vec2(azP * 10.6 - 0.14 * cos(t) + 0.16 * cos(phase), rdY * 54.0 + azP * 4.2));
    float wCurl = smoothstep(0.38, 0.80, wA * 0.54 + wB * 0.46);

    // Paper-thin morning vapor hovering gently just above the far cove waterline.
    float covePuff = exp(-sq((azP + 0.24) / 0.18)) * 0.85
                   + exp(-sq((azP - 0.18) / 0.20)) * 0.92
                   + exp(-sq((azP + 0.02) / 0.26)) * 0.42;
    float waterMistY = 0.003 + 0.009 * wA + 0.003 * sin(azP * 7.2 + phase);
    float waterMist = exp(-sq((rdY - waterMistY) / (0.0075 + 0.0065 * wB))) * (0.28 + 0.72 * wCurl) * sat(covePuff);

    // Signature floating cool blue-white mist ribbon draped organically across the dark right spruce slope.
    float rightMistY = 0.056 + 0.054 * smoothstep(0.24, 0.68, azP) + 0.013 * (wA - 0.5);
    float rightMist = exp(-sq((rdY - rightMistY) / (0.012 + 0.009 * wB))) * smoothstep(0.40, 0.82, wB)
                    * smoothstep(0.22, 0.36, azP) * (1.0 - smoothstep(0.58, 0.78, azP));

    // Softer twin mist wisp tucked quietly inside the dark left conifer hillside.
    float leftMistY = 0.044 + 0.048 * smoothstep(0.28, 0.70, -azP) + 0.012 * (wB - 0.5);
    float leftMist = exp(-sq((rdY - leftMistY) / (0.011 + 0.008 * wA))) * smoothstep(0.46, 0.84, wA)
                   * smoothstep(0.26, 0.42, -azP) * (1.0 - smoothstep(0.58, 0.78, -azP));

    float mistAlpha = sat((waterMist * 0.36 + rightMist * 0.42 + leftMist * 0.28) * mAmt);
    vec3 mistCol = mix(vec3(0.44, 0.56, 0.72), vec3(0.68, 0.64, 0.74), glowAmt * 0.26);
    col = mix(col, mistCol, mistAlpha);

    float frost = fbm3(vec2(azP*19.0+0.26*cos(t),rdY*135.0+0.23*sin(t)));
    float hollow = exp(-sq((rdY-0.016-0.13*sq(azP)-0.012*frost)*85.0));
    col = mix(col,vec3(0.18,0.21,0.27),hollow*(1.0-smoothstep(1.08,1.40,abs(azP)))*smoothstep(0.23,0.77,frost)*mAmt*0.59);
    return col*mix(vec3(0.87,0.88,0.84),vec3(0.47,0.51,0.58),smoothstep(0.25,0.52,rd.y));
}

vec4 draw(vec2 pixel) {
    float az = surveyAngle(pixel.x);
    float angle = (pixel.y/344.0)*(0.605+0.575*pixel.y/344.0)-0.022;
    angle -= atan(max(0.0,surveyOffset().y)/60.0);
    vec3 dir = vec3(sin(az)*cos(angle),sin(angle),cos(az)*cos(angle));
    vec3 light = evalAlpineHorizon(dir,sunVector(),fract(travel)*PERIOD_Z,fract(time)*TAU);
    return vec4(light,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
