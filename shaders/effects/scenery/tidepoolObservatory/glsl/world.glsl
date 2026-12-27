#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float revolve;
uniform float tide;
uniform float basalt;
uniform float rain;
uniform float patina;
uniform float ember;
uniform float storm;
uniform sampler2D duskTex;
uniform sampler2D bedTex;
uniform sampler2D frameTex;
uniform sampler2D roofTex;
in vec2 v_texCoord;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float tauTime() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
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

float brassView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = tauTime();
    return vec3(1.671*(travel-0.5)+0.091*cos(2.0*t),0.641+0.417*altitude+0.037*sin(2.0*t),1.191*(approach-0.5));
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.85);
    // Pass to the seaward side of the instrument at low altitude.
    // Allow the lens to cross the rings only once it clears the finial.
    float rise = max(0.0,eye.y-3.71);
    eye.y = max(0.51,min(3.71,eye.y)+rise/(1.0+rise/15.0));
    float above = smoothstep(4.79,6.71,eye.y);
    float xRun = max(0.0,abs(eye.x)-0.99);
    float reach = mix(4.01,1.31+6.0*above,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(abs(eye.x),0.99)+xRun/(1.0+xRun/reach));
    float freeLane = max(above,1.0-smoothstep(-1.93,-0.73,eye.x));
    float zRun = max(0.0,abs(eye.z)-0.91);
    float channel = mix(7.09,4.09+7.0*freeLane,step(0.0,eye.z));
    eye.z = sign(eye.z)*(min(abs(eye.z),0.91)+zRun/(1.0+zRun/channel));
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = tauTime();
    float narrow = 1.0-smoothstep(0.69,1.47,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.231);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y,1.061-0.071*narrow),0.021+0.067*(altitude-0.371)+0.003*(approach-0.5)-0.079*narrow);
    vec2 xz = turn(vec2(film.x,yz.y),0.181*(travel-0.5)-0.211*narrow);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 center() { return vec3(1.721,2.173,7.293); }
vec3 solar() { return normalize(vec3(-0.649,0.057,1.0)); }
float seaLevel() { return 0.079*(tide-0.5)+0.013*sin(tauTime()*2.0); }
float brassWrap(float x, float period) {
    return x - period * floor(x / period);
}

float brassRingNoise(vec2 p, float period) {
    vec2 cell = floor(p);
    vec2 frac = fract(p);
    frac = frac * frac * (vec2(3.0) - 2.0 * frac);
    float x0 = brassWrap(cell.x, period);
    float x1 = brassWrap(cell.x + 1.0, period);
    float a = hashCell(ivec2(vec2(x0, cell.y)));
    float b = hashCell(ivec2(vec2(x1, cell.y)));
    float c = hashCell(ivec2(vec2(x0, cell.y + 1.0)));
    float d = hashCell(ivec2(vec2(x1, cell.y + 1.0)));
    return mix(mix(a, b, frac.x), mix(c, d, frac.x), frac.y);
}

float brassRingFbm3(vec2 q, float period) {
    vec2 p = q;
    float per = period;
    float amp = 0.54;
    float acc = 0.0;
    for (int i = 0; i < 3; i++) {
        acc += amp * brassRingNoise(p, per);
        p = vec2(p.x * 2.0 + 0.31 * per, p.y * 2.03 + 6.41);
        per *= 2.0;
        amp *= 0.5;
    }
    return acc;
}

float brassFbm3(vec2 q) {
    vec2 p = q;
    float amp = 0.54;
    float acc = 0.0;
    for (int i = 0; i < 3; i++) {
        acc += amp * noise2(p);
        p = vec2(1.63 * p.x - 1.25 * p.y, 1.25 * p.x + 1.63 * p.y) + vec2(8.31, 3.17);
        amp *= 0.5;
    }
    return acc;
}

// Isotropic 3D unit-sphere starfield (2x2x2 integer lattice): crisp across poles and 180 wrap.
vec3 brassStars3D(vec3 d) {
    float scale = 144.0;
    vec3 p = d * scale;
    vec3 base = floor(p - vec3(0.5));
    vec3 acc = vec3(0.0);
    for (int ix = 0; ix < 2; ix++) {
        for (int iy = 0; iy < 2; iy++) {
            for (int iz = 0; iz < 2; iz++) {
                vec3 cell = base + vec3(float(ix), float(iy), float(iz));
                vec2 hA = vec2(cell.x + cell.z * 73.0, cell.y + cell.z * 191.0);
                float seed = hashCell(ivec2(hA));
                if (seed > 0.969) {
                    float jx = hashCell(ivec2(hA + vec2(19.0, 43.0)));
                    float jy = hashCell(ivec2(hA + vec2(59.0, 97.0)));
                    float jz = hashCell(ivec2(hA + vec2(83.0, 137.0)));
                    vec3 starDir = normalize(cell + vec3(0.18) + 0.64 * vec3(jx, jy, jz));
                    float dAng = length(d - starDir) * scale;
                    float core = bell(dAng * 5.8);
                    float mag = smoothstep(0.969, 1.0, seed);
                    acc += vec3(0.731, 0.891, 1.17) * core * mag;
                }
            }
        }
    }
    return acc;
}

vec3 brassSkyAuthored(vec3 d) {
    if (d.y < -0.011) { return vec3(0.019, 0.031, 0.057); }
    float a = 0.0;
    if (dot(d.xz, d.xz) > 0.000000001) { a = atan(d.x, d.z); }
    float w = (2.0 * step(0.0, a) - 1.0) * (sqrt(1.217 * 1.217 + 7.6983706 * abs(a)) - 1.217) / 3.8491853;
    float v = (sqrt(0.371 * 0.371 + 2.516 * abs(d.y)) - 0.371) / 1.258;
    float xPixel = abs(w) * 960.0;
    float yPixel = v * 576.0;
    xPixel = min(xPixel, 416.0) + max(0.0, xPixel - 416.0) / 4.25;
    yPixel = min(yPixel, 384.0) + max(0.0, yPixel - 384.0) / 3.0;
    vec2 q = vec2(543.5 + (2.0 * step(0.0, w) - 1.0) * xPixel, clamp(yPixel - 0.5, 0.0, 446.991));
    vec2 f = fract(q);
    int u = (int(floor(q.x)) + 1088) % 1088;
    int j = (u + 1) % 1088;
    int y = int(q.y);
    vec3 b = mix(texelFetch(duskTex, ivec2(u, y), 0).rgb, texelFetch(duskTex, ivec2(j, y), 0).rgb, f.x);
    vec3 c = mix(texelFetch(duskTex, ivec2(u, y + 1), 0).rgb, texelFetch(duskTex, ivec2(j, y + 1), 0).rgb, f.x);
    return mix(b, c, f.y);
}

vec3 brassSkyVista(vec3 d) {
    if (d.y < -0.016) { return vec3(0.019, 0.031, 0.057); }
    float y = max(0.0, d.y);
    float t = tauTime();
    vec3 sunDir = solar();
    vec2 sunXZ = normalize(sunDir.xz);
    float horizLen = length(d.xz);
    vec2 dirXZ = vec2(0.0, 1.0);
    if (horizLen > 0.00001) { dirXZ = d.xz / horizLen; }
    float sunAzDot = dot(dirXZ, sunXZ);
    float duskDist = sqrt(max(0.0, 2.0 - 2.0 * sunAzDot));
    float duskGate = smoothstep(0.0, 0.08, horizLen);
    float warmth = bell(duskDist * 4.113) * bell(11.71 * (y - 0.049)) * duskGate;
    float sunSide = sat(0.5 + 0.5 * sunAzDot);

    // Coherent 360-degree rain-lit twilight sky dome with subtle east-west dusk gradient
    vec3 lowSky = mix(vec3(0.078, 0.148, 0.289), vec3(0.119, 0.217, 0.391), sunSide);
    vec3 skyCol = mix(lowSky, vec3(0.013, 0.041, 0.117), 1.0 - exp(-8.91 * y));
    skyCol += vec3(0.047, 0.021, 0.009) * warmth;
    float sunDisc = bell(91.0 * length(vec2(duskDist, y - 0.057))) * duskGate;
    skyCol += vec3(0.211, 0.031, 0.011) * sunDisc;

    // Single true 3D crescent moon in the western sky (strictly front hemisphere, zero rear duplicate)
    vec3 moonDir = normalize(vec3(-0.519, 0.281, 0.807));
    float moonDot = dot(d, moonDir);
    float moonOcc = 1.0;
    vec3 moonGlow = vec3(0.0);
    if (moonDot > 0.0) {
        vec3 moonRight = normalize(cross(vec3(0.0, 1.0, 0.0), moonDir));
        vec3 moonUp = cross(moonDir, moonRight);
        vec2 moonLoc = vec2(dot(d - moonDir, moonRight), dot(d - moonDir, moonUp));
        float mDist = length(moonLoc);
        float lunar = 1.0 - smoothstep(0.0103, 0.0127, mDist);
        float cut = smoothstep(0.0103, 0.0127, length(moonLoc - vec2(0.0013, 0.0019)));
        moonOcc = 1.0 - lunar;
        moonGlow = vec3(2.71, 2.319, 2.017) * lunar * cut + vec3(0.041, 0.071, 0.121) * bell(mDist * 21.1);
    }

    // Seam-free 2D Cartesian dome projection for rain-heavy dusk storm clouds
    float cover = 0.0;
    float cloudVal = 0.0;
    float fineVal = 0.0;
    float tuftVal = 0.0;
    float crestVal = 0.0;
    float hazeVal = 0.0;
    vec2 flow = turn(vec2(0.24, 0.065), t);
    if (y < 0.56) {
        vec2 plane = d.xz / (0.28 + 1.35 * y);
        vec2 windP = vec2(plane.x * 0.86 - plane.y * 0.51, plane.x * 0.51 + plane.y * 0.86);
        hazeVal = brassFbm3(windP * 1.45 + flow);
        vec2 pCloud = windP * vec2(2.35, 3.85) + vec2(0.95 * hazeVal, -0.55 * hazeVal);
        cloudVal = brassFbm3(pCloud * 1.25 + flow);
        fineVal = brassFbm3(pCloud * 3.85 + vec2(0.95 * cloudVal) + flow);
        tuftVal = noise2(pCloud * 9.8 + vec2(1.15 * fineVal) + flow);
        float fineMix = 0.72 * fineVal + 0.28 * tuftVal;
        float rolls = 0.42 * cloudVal + 0.38 * hazeVal + 0.20 * fineMix;
        float deck = 0.391 + 0.171 * storm - 0.055 * bell((y - 0.185) * 5.8);
        float windowGap = bell(duskDist * 6.1) * bell((y - 0.029) * 71.0) * duskGate;
        crestVal = brassFbm3(vec2(windP.x * 4.4 + 0.65 * hazeVal, y * 36.0 + 0.9 * fineMix) + flow);
        cover = smoothstep(deck, deck + 0.135, rolls + 0.145 * crestVal - 0.091 * windowGap);
        cover *= (0.92 + 0.08 * tuftVal) * (1.0 - smoothstep(0.27, 0.55, y));

        vec3 vapor = vec3(0.011, 0.027, 0.073) * (0.57 + 0.79 * fineMix);
        vapor += vec3(0.13, 0.191, 0.311) * sq(sat(1.79 - 2.37 * rolls)) * fineMix * (0.68 + 0.32 * sunSide);
        vapor += vec3(0.191, 0.079, 0.011) * warmth * sq(fineMix + 0.171);
        skyCol = mix(skyCol, vapor, cover);
        skyCol += vec3(0.049, 0.091, 0.171) * sq(crestVal) * cover;
        skyCol += vec3(2.117, 0.417, 0.011) * windowGap * (0.691 - 0.571 * cover) * crestVal;

        float tear = smoothstep(0.371, 0.691, crestVal + 0.311 * (tuftVal - 0.5));
        float beam = bell((y - 0.031 + 0.013 * (hazeVal - 0.611)) * 137.0) * bell(duskDist * 6.73) * duskGate;
        skyCol += vec3(1.337, 0.333, 0.017) * beam * (1.0 - tear);
        skyCol += vec3(3.791, 0.617, 0.011) * bell((y - 0.031) * 193.31) * bell(duskDist * 71.0) * duskGate;
    }

    // Crisp 3D stars visible through gaps in the storm deck and across the open zenith
    float starVis = smoothstep(0.04, 0.18, y) * (1.0 - cover) * moonOcc;
    if (starVis > 0.01) {
        skyCol += brassStars3D(d) * starVis;
    }
    skyCol += moonGlow * (1.0 - 0.72 * cover);

    // Detailed 360-degree layered offshore coastal silhouettes, sea arch, and rain-misted breakers
    if (y < 0.285 && horizLen > 0.00001) {
        float az = atan(d.x, d.z);
        float uRing = fract(az * 0.15915494309 + 0.5);
        // Keep the sunset channel (-0.58 rad) open while raising coastal headlands east/behind and skerries west
        float sunsetGap = abs(brassWrap(az + 0.58 + 3.14159265359, 6.28318530718) - 3.14159265359);
        float openChannel = smoothstep(0.08, 0.46, sunsetGap);
        float mainlandFlank = sat(0.5 + 0.5 * dot(dirXZ, normalize(vec2(0.84, 0.54))));
        float rearStacks = sat(0.5 + 0.5 * dot(dirXZ, normalize(vec2(-0.35, -0.94))));

        float atmosphere = 0.0;
        vec3 cliffs = vec3(0.0);
        float through = 1.0;
        for (int j = 0; j < 4; j++) {
            int k = 3 - j;
            float layer = float(k);
            float massFreq = 6.0 + 2.0 * layer;
            float ridge = brassRingFbm3(vec2(uRing * massFreq + 0.19 * layer, 7.3 * layer + 1.1), massFreq);
            float detailFreq = 28.0 + 8.0 * layer;
            float scree = brassRingFbm3(vec2(uRing * detailFreq + 0.37 * ridge, 3.9 * layer + 2.5), detailFreq);

            // Mainland east headland rises taller; rear & western quadrants form discrete layered sea stacks & islands
            float stackGate = smoothstep(0.32 - 0.22 * mainlandFlank - 0.08 * rearStacks, 0.64 - 0.14 * mainlandFlank, ridge);
            float baseH = (0.032 + 0.088 * ridge + 0.125 * mainlandFlank * smoothstep(0.28, 0.75, ridge) - 0.022 * layer + 0.028 * (scree - 0.5));
            float h = baseH * openChannel * stackGate;

            // Preserve the iconic basalt sea arch near az = -0.371 on the nearest headland stratum
            float archAz = abs(brassWrap(az + 0.371 + 3.14159265359, 6.28318530718) - 3.14159265359);
            if (k == 0) {
                float spur = bell(archAz * 26.0) * 0.062 + bell((az + 0.467) * 62.0) * 0.028;
                h = max(h, spur * (0.75 + 0.45 * scree));
                float archCut = length(vec2(archAz * 33.0, (y - 0.009) * 27.0));
                if (archCut < 0.619 + 0.199 * scree) { continue; }
            }

            // Vary the crown and exposed flanks with the same basalt
            // joints so the island profile holds up under a long lens.
            float stepCount = 631.0+layer*104.0;
            float flute = uRing*stepCount+0.271*layer+0.417*scree+0.377*sin(6.2831853*uRing*79.0);
            float column = floor(flute);
            float rise = brassRingNoise(vec2(column,11.0+layer),stepCount);
            float edge = smoothstep(0.0,0.071,abs(fract(flute)-0.5));
            float crest = brassRingFbm3(vec2(uRing*237.0,0.49+layer*3.1),237.0);
            float crown = (crest-0.5)*0.021+(rise-0.5)*0.008;
            h += (crown-0.004*(1.0-edge))*smoothstep(0.0,0.053,h);
            if (k>0) { h *= smoothstep(0.023,0.087,archAz); }
            float z = h - y;
            if (z <= 0.0) { continue; }
            float cliffPer = 64.0 - 8.0 * layer;
            float facets = brassRingFbm3(vec2(uRing * cliffPer + y * 11.4 + 0.45 * ridge, y * 58.0 + 3.1 * layer), cliffPer);
            float seams = brassRingNoise(vec2(uRing * cliffPer * 2.0 + 0.35 * facets, y * 135.0 + 5.7 * layer), cliffPer * 2.0);
            float light = smoothstep(0.33, 0.691, facets + 0.311 * (seams - 0.5));
            float ledge = bell((z - 0.019) * 63.1) * sq(seams);

            vec3 rock = vec3(0.013, 0.033, 0.053) * (0.371 + light);
            rock += vec3(0.071, 0.109, 0.089) * ledge;
            // Warm ember sunset rim catching west-facing cliff shoulders near the sunset window
            rock += vec3(0.16, 0.058, 0.016) * warmth * smoothstep(0.0, 0.04, z) * (1.0 - smoothstep(0.015, 0.09, z));
            float bank = bell((z + 0.057 * hazeVal - 0.071) * 51.13);
            float vapor = smoothstep(0.311, 0.719, 0.471 * cloudVal + 0.391 * crestVal + 0.269 * seams);
            rock += vec3(0.067, 0.097, 0.157) * bank * vapor * (0.179 + 0.73 * tuftVal);
            rock += vec3(0.037, 0.061, 0.113) * (0.719 - 0.217 * layer) * (0.65 + 0.35 * sunSide);

            float seam = 1.0-smoothstep(0.021,0.111,abs(fract(flute+y*2.7+0.37*seams)-0.5));
            float stone = brassRingFbm3(vec2(uRing*1361.0+1.71*facets+y*41.1,y*193.0+0.27*ridge),1361.0);
            float diffuse = (0.43+0.31*rise+0.39*stone)*(1.0-0.27*seam);
            rock *= diffuse;
            rock += vec3(0.121,0.121,0.133)*bell(z*311.0)*(0.29+0.71*stone)*rise;
            rock += vec3(0.041,0.047,0.069)*smoothstep(0.43,0.77,stone)*bell((z-0.029)*21.0);
            float coverage = smoothstep(0.0, 0.00171, z);
            cliffs += through * coverage * rock;
            through *= 1.0 - coverage;
            atmosphere = 1.0 - through;
            if (through <= 0.001) { break; }
        }
        skyCol = skyCol * through + cliffs;
        float foot = bell((y - 0.003) * 103.1) * atmosphere;
        float breakers = smoothstep(0.48, 0.73, 0.32 * fineVal + 0.20 * crestVal + 0.48 * brassRingNoise(vec2(uRing * 96.0 + 0.2 * flow.x, y * 340.0 + flow.y), 96.0));
        skyCol += vec3(0.041, 0.073, 0.117) * foot * breakers;
        skyCol += vec3(0.071, 0.111, 0.179) * atmosphere * bell((y - 0.021) * 39.1) * sq(cloudVal);
    }

    // Smooth blend below y = 0 to match distant wet ocean horizon without a seam
    if (d.y < 0.0) {
        skyCol = mix(skyCol, vec3(0.019, 0.031, 0.057), smoothstep(0.0, 0.016, -d.y));
    }
    return skyCol;
}

vec3 sky(vec3 d) {
    float motion = brassView();
    vec3 authored = vec3(0.0);
    if (motion < 1.0) { authored = brassSkyAuthored(d); }
    if (motion <= 0.0) { return authored; }
    vec3 vista = brassSkyVista(d);
    if (motion >= 1.0) { return vista; }
    return mix(authored, vista, motion);
}

float sphereAt(vec3 p, vec3 ray, float r) {
    float m = -dot(ray,p);
    vec3 h = p+m*ray;
    float d = r*r-dot(h,h);
    if (d<0.0) { return 1000.0; }
    float first = m-sqrt(d);
    if (brassView()>0.0 && first<0.0 && m+sqrt(d)<=0.0) { return 1000.0; }
    return first;
}
// Shore clusters share the same positions for attachment and shade.
vec3 anemone(vec2 p,vec2 root,float scale) {
    vec2 q = (p-root)/scale;
    float r = length(q);
    if (r>1.0) { return vec3(0.0); }
    float a = atan(q.y,q.x+0.000001)+0.11*sin(tauTime()+r*4.311);
    float fine = noise2(q*9.13);
    float tips = pow(sat(0.5+0.5*cos(31.0*a+2.11*fine)),2.7);
    float rim = 1.0-smoothstep(0.49,0.91,r+0.31*(fine-0.57));
    float rays = tips*rim*smoothstep(0.071,0.29,r);
    float core = bell((r-0.239)*21.11);
    return vec3(0.013,0.437,0.939)*(0.19*rim+1.73*core+1.31*rays);
}
vec2 shoal(float id) {
    if (id>=14.0 && id<32.0) {
        float groupIndex = floor((id-14.0)/3.0);
        float offset = id-15.0-3.0*groupIndex;
        vec2 rock = vec2(1.49,-1.93);
        if (groupIndex==1.0) { rock = vec2(-0.71,-1.91); }
        if (groupIndex==2.0) { rock = vec2(-1.43,-3.87); }
        if (groupIndex==3.0) { rock = vec2(1.44,-4.53); }
        if (groupIndex==4.0) { rock = vec2(-1.92,-6.68); }
        if (groupIndex==5.0) { rock = vec2(0.57,-7.93); }
        float arc = 2.39996*groupIndex;
        vec2 axis = vec2(cos(arc),sin(arc));
        return rock+0.159*offset*axis+0.079*sin(3.731*id)*vec2(-axis.y,axis.x);
    }
    float group = floor(id/3.0);
    float off = id-group*3.0;
    vec2 base = vec2(-0.271,1.791);
    if (group==1.0) { base = vec2(0.011,2.931); }
    if (group==2.0) { base = vec2(2.031,2.119); }
    if (group==3.0) { base = vec2(2.271,3.713); }
    if (id==12.0) { base = vec2(0.311,4.731); }
    return base+vec2(0.091*sin(3.731*id),0.149*(off-1.0));
}
// Overlapping conical shells, bunched at the high water mark.
vec3 shoreCups(vec2 q,vec3 p,vec3 n,vec3 ray,float depth) {
    float salt = smoothstep(0.47,0.71,noise2(q*5.37)+0.091*noise2(q*13.19));
    float amount = salt*(1.0-smoothstep(0.13,0.43,p.y))*(1.0-smoothstep(0.57,0.931,n.y));
    if (amount<0.011 || depth>8.71) { return vec3(0.0); }
    if (brassView()>0.0) { amount *= 1.0-brassView()*smoothstep(6.1,8.71,depth); }
    vec2 uv = q*26.79+vec2(0.137*noise2(q*47.0));
    vec2 cell = floor(uv);
    float brightest = 0.0;
    float nearest = 11.0;
    for (int i = 0; i<9; i++) {
        vec2 key = cell+vec2(float(i%3),float(i/3))-vec2(1.0);
        float a = hashCell(ivec2(key));
        float b = hashCell(ivec2(key+vec2(0.0,131.0)));
        vec2 offset = fract(uv)-key+cell-vec2(0.213)-vec2(a,b)*0.571;
        vec2 delta = offset/(0.39+0.41*b);
        float r = length(delta);
        float foot = 1.0-smoothstep(0.61,1.019,r);
        float glow = sat(0.61-0.491*delta.x+0.497*delta.y);
        float teeth = 0.719+0.281*cos(31.719*dot(delta,vec2(b,a)));
        float wall = foot*smoothstep(0.117,0.251,r)*glow*teeth;
        if (r<nearest) {
            nearest = r;
            brightest = (wall+0.47*bell((r-0.319)*13.1))*(0.419+0.79*a);
        }
    }
    return vec3(0.291,0.211,0.137)*brightest*amount;
}

// Small colonies on both sides of the channel live at bed depth. Evaluate
// them at the refracted point used for gravel, including through ripples.
vec3 tidalPolyps(vec2 floorPos) {
    float motion = brassView();
    if (motion<=0.0 || floorPos.y> -1.0) { return vec3(0.0); }
    vec3 color = vec3(0.0);
    for (int j = 0; j<7; j++) {
        vec2 root = vec2(0.21,-2.27);
        if (j==1) { root = vec2(-2.63,-3.91); }
        if (j==2) { root = vec2(-0.51,-4.21); }
        if (j==3) { root = vec2(3.98,-4.75); }
        if (j==4) { root = vec2(-0.72,-6.4); }
        if (j==5) { root = vec2(-0.969,-8.31); }
        if (j==6) { root = vec2(6.41,-5.07); }
        vec2 local = floorPos-root;
        if (dot(local,local)>0.33) { continue; }
        float id = float(j);
        float seed = hashCell(ivec2(vec2(id,91.0)));
        vec2 bed = turn(local,2.39996*id);
        vec3 cluster = anemone(bed,vec2(0.0),0.111+0.061*seed);
        cluster += anemone(bed,vec2(0.193,-0.098),0.093+0.031*seed);
        cluster += anemone(bed,vec2(-0.147,0.189),0.077);
        color += cluster*vec3(1.19,0.81+0.37*seed,1.0-0.29*seed);
    }
    return color*motion;
}

vec3 oxide(vec3 p,vec3 n,vec3 ray,float marks) {
    vec2 uv = vec2(p.x+0.73*p.z,p.y-0.611*p.z);
    float grain = noise2(uv*81.0);
    float age = fbm(uv*3.91+vec2(0.031*grain));
    float salt = smoothstep(0.57,0.711,age+0.217*(patina-0.5)+0.073*(grain-0.531));
    vec3 face = normalize(n+vec3(grain-0.5,age-0.5,grain-0.5)*(0.009+0.053*salt));
    vec3 r = reflect(ray,face);
    vec3 delta = center()-p;
    vec3 g = normalize(delta);
    float lamp = (0.317+2.31*ember)/(0.711+dot(delta,delta));
    vec3 warm = vec3(1.0,0.371,0.049);
    float view = sat(-dot(face,ray));
    float diffuse = sat(dot(face,g));
    float sheen = pow(sat(dot(r,g)),mix(43.0,17.0,salt));
    float f = pow(1.0-view,4.1);
    vec3 metal = mix(vec3(0.61,0.311,0.091),vec3(0.99,0.779,0.317),age);
    metal = mix(metal,vec3(0.11,0.191,0.179),salt);
    vec3 reflected = mix(metal,vec3(1.0),f);
    float slit = bell((r.x+0.219)*13.73)*sat(r.z)+bell((r.y+0.331)*15.0);
    float skyLight = bell((r.y-0.59)*6.9)*(0.791+0.191*grain);
    vec3 env = sky(r)*0.611+vec3(0.137,0.239,0.471)*skyLight;
    env += warm*(slit*0.671+0.211*bell((r.x-0.713)*6.91));
    vec3 c = 1.17*reflected*env+metal*(0.013+0.059*sat(face.y));
    c += warm*lamp*(0.247*diffuse+6.73*sheen)*(1.0-0.817*salt);
    c += vec3(1.371,0.771,0.291)*f*(0.131+0.111*grain);
    c *= (0.419+0.957*age)*(0.971+0.051*grain);
    float light = smoothstep(0.071,0.39,c.y);
    vec3 ink = mix(warm*0.479,vec3(0.013,0.009,0.003),light);
    return mix(c,ink,sat(1.171*marks));
}
vec3 jewel(vec3 p, vec3 n, vec3 ray, float id) {
    vec3 inside = refract(ray,n,0.691);
    vec3 w = reflect(ray,n);
    vec3 q = p-center();
    float t = tauTime();
    float a = fbm(vec2(6.711*q.x+inside.x*1.771,3.671*q.y+inside.y)+vec2(0.311*sin(t),0.471*cos(t)));
    float amber = fbm(q.xy*21.17+vec2(3.711*a));
    float caustic = bell((a+0.217*amber-0.671)*41.19);
    float light = 0.43+1.371*ember;
    vec3 spark = vec3(1.0,0.331,0.013);
    float fresnel = pow(sat(1.0+dot(ray,n)),3.171);
    vec3 c = spark*light*(0.013+0.937*caustic+sq(a)*0.331+0.411*sq(sat(-n.y)));
    c += vec3(0.41,0.11,0.017)*pow(sat(dot(n,normalize(vec3(-0.371,-0.57,-0.611)))),9.71);
    c *= 0.271+1.171*sq(amber+0.271);
    c += sky(w)*vec3(0.471,0.191,0.071)*(0.239+fresnel);
    c += vec3(0.491,0.217,0.061)*bell((n.y+0.23*a-0.31)*41.73)*sq(amber);
    c += vec3(2.19,2.39,3.71)*pow(sat(dot(w,normalize(vec3(-0.391,0.791,-0.41)))),37.1);
    vec3 core = vec3(0.0,-0.411,0.0);
    vec3 local = n-core;
    float dist = length(local-dot(local,inside)*inside);
    c += vec3(3.91,1.191,0.071)*light*(0.319*bell(dist*3.13)+1.31*bell(dist*11.731));
    c += vec3(0.711,0.177,0.013)*pow(sat(-n.y),2.0)*sq(0.371+amber);
    vec3 exitPoint = n-2.0*inside*dot(n,inside);
    vec3 outgoing = refract(inside,-exitPoint,1.447);
    if (id<9.5) {
        float stripe = 0.0;
        for (int i = 0; i<4; i++) {
            vec3 plane = texelFetch(frameTex,ivec2(2,i),0).xyz;
            float angle = dot(plane,outgoing+0.217*exitPoint);
            stripe += bell((abs(angle)-0.031)*69.1);
        }
        c = mix(c,c*0.19,sat(stripe*0.691));
        c += spark*(0.791*caustic+0.391*sq(sat(-n.y)))*light;
        c += vec3(0.791,0.419,0.117)*(0.319+0.481*amber)*fresnel;
    } else {
        c += vec3(4.13,1.131,0.137)*sq(sq(sat(dot(-ray,n))))*ember;
    }
    return c;
}

// Annular bronze ribs. The outer cylinder is clipped by the end faces
// before cutting the inner cylinder, preserving both sides of each band.
vec4 instrument(vec3 eye, vec3 ray, vec4 scene) {
    vec3 origin = eye-center();
    float nearT = sphereAt(origin,ray,2.191);
    if (nearT>scene.a || (nearT<0.0 && (brassView()<=0.0 || dot(origin,origin)>sq(2.191)))) { return scene; }
    float depth = scene.a;
    int id = -1;
    vec3 normal = vec3(0.0);
    float mark = 0.0;
    vec3 gem = vec3(0.0);
    float radius = 0.331;
    float glass = sphereAt(origin,ray,radius);
    if (glass<depth) { id=9; depth=glass; }
    for (int k = 0; k<6; k++) {
        vec4 az = texelFetch(frameTex,ivec2(0,k),0);
        vec4 up = texelFetch(frameTex,ivec2(1,k),0);
        vec4 axis = texelFetch(frameTex,ivec2(2,k),0);
        vec3 n = axis.xyz;
        float z = dot(origin,n);
        float dz = dot(ray,n);
        vec3 p = origin-z*n;
        vec3 d = ray-dz*n;
        float f = max(0.0000001,dot(d,d));
        float mid = -dot(p,d)/f;
        vec3 foot = p+mid*d;
        float r2 = dot(foot,foot);
        float ro = az.w+up.w;
        float ri = az.w-up.w;
        float os = ro*ro-r2;
        float hole = ri*ri-r2;
        if (os>0.0) {
            float span = sqrt(os/f);
            float gap = sqrt(max(0.0,hole)/f);
            float inv = (2.0*step(0.0,dz)-1.0)/max(0.00000001,abs(dz));
            float start = -z*inv-axis.w*abs(inv);
            float endT = -z*inv+axis.w*abs(inv);
            float t = max(mid-span,start);
            if (t>mid-gap && t<mid+gap) { t=mid+gap; }
            if (t<min(depth,min(endT,mid+span)) && t>0.0) {
                id=k;
                depth=t;
                vec3 q = origin+ray*t;
                float v = dot(q,n);
                vec3 u = q-v*n;
                float r = length(u);
                vec3 a = normalize(u)*(2.0*step(az.w,r)-1.0);
                float bevel = smoothstep(-0.011,0.011,abs(v)-axis.w-abs(r-az.w)+up.w);
                normal = normalize(mix(a,n*(2.0*step(0.0,v)-1.0),bevel)+vec3(0.000001));
                float phi = atan(dot(u,up.xyz),dot(u,az.xyz));
                float angle = phi/6.283185307+0.5;
                float divisions = angle*144.0;
                float tick = abs(fract(divisions+0.5)-0.5);
                float coord = sat(abs(r-az.w)/up.w);
                float edge = mix(sat(abs(v)/axis.w),coord,bevel);
                float footprint = clamp(t*11.11/resolution.y,0.01,0.411);
                float lateral = mix(v/axis.w,(r-az.w)/up.w,bevel);
                float major = 1.0-smoothstep(0.011,0.031,abs(fract(divisions/12.0+0.5)-0.5));
                float midTick = 1.0-smoothstep(0.031,0.071,abs(fract(divisions/3.0+0.5)-0.5));
                float reach = -0.37+0.39*midTick+0.711*major;
                float etch = (1.0-smoothstep(0.031,0.091+footprint,tick))*(1.0-smoothstep(reach-0.091,reach+0.091,lateral))*smoothstep(-1.0,-0.81,lateral);
                etch *= 0.131/(footprint+0.093);
                float rivet = length(vec2((edge-0.33)*1.31,(fract(angle*24.0+0.5)-0.5)*3.91));
                etch += 0.919*bell(rivet*4.71);
                mark = 0.931*etch+0.231*bell((edge-0.89)*17.3);
                if (k>=2) { mark *= 0.19; }
            }
        }
        if (k<4) {
            float a = tauTime()+1.217*float(k)+2.11*revolve;
            if (k==0) { a=0.193; }
            vec3 pin = (az.xyz*cos(a)+up.xyz*sin(a))*az.w;
            for (int j = 0; j<2; j++) {
                vec3 bead = pin*(2.0*float(j)-1.0);
                float size = 0.057-0.004*float(k);
                if (k==0) {
                    vec3 axisDir = normalize(bead);
                    vec3 seat = bead+axisDir*0.079;
                    float socket = sphereAt(origin-seat,ray,0.131);
                    if (socket<depth) {
                        id = 7;
                        depth = socket;
                        normal = normalize(origin+ray*socket-seat);
                        mark = 0.719*bell((dot(axisDir,normal)-0.431)*41.71);
                    }
                    bead += axisDir*0.141;
                    size = 0.081;
                }
                float t = sphereAt(origin-bead,ray,size);
                if (t<depth) { id=10+k; depth=t; gem=bead; radius=size; }
            }
        }
    }
    // Extend the pedestal through the globe. The rocking rings clear this axis.
    vec3 axis = normalize(vec3(-0.437,1.0,0.417));
    vec3 apex = axis*0.47;
    float collar = sphereAt(origin-apex,ray,0.107);
    if (collar<depth) {
        depth = collar;
        id = 7;
        normal = normalize(origin+ray*depth-apex);
        mark = 0.357*bell(dot(normal,axis)*7.11);
    }
    vec3 finial = axis*1.819;
    float capT = sphereAt(origin-finial,ray,0.083);
    if (capT<depth) {
        depth = capT;
        normal = normalize(origin+capT*ray-finial);
        id = 7;
        mark = 0.41;
    }
    vec3 foot = origin-axis*dot(origin,axis);
    vec3 delta = ray-axis*dot(ray,axis);
    float scale = max(0.00000001,dot(delta,delta));
    float m = -dot(foot,delta)/scale;
    vec3 radial = foot+delta*m;
    float disc = sq(0.019)-dot(radial,radial);
    if (disc>0.0) {
        float t = m-sqrt(disc/scale);
        float y = dot(origin+t*ray,axis);
        if (t>0.0 && t<depth && y<1.819 && y> -0.281) {
            id=7;
            normal=normalize(foot+t*delta);
            mark=0.21;
            depth=t;
        }
    }
    if (id<0) { return scene; }
    vec3 p = eye+depth*ray;
    if (id>=9) {
        vec3 n = normalize(p-center()-gem);
        return vec4(jewel(p,n,ray,float(id)),depth);
    }
    vec3 brass = oxide(p,normal,ray,mark);
    if (id>=4 && id<=5) { brass *= 0.59; }
    if (id<=1) {
        float side = abs(dot(normal,texelFetch(frameTex,ivec2(2,id),0).xyz));
        float burnish = 0.39+0.611*sat(0.31+normal.y-0.71*normal.x);
        brass += vec3(0.147,0.091,0.047)*side*burnish;
        brass += vec3(0.111,0.147,0.207)*side*sat(normal.y);
    }
    return vec4(brass,depth);
}
float spindle(vec3 p) {
    float y = p.y;
    float radial = length(p.xz);
    float r = 0.217+0.541*exp(-5.19*max(0.0,y-0.43));
    r += 0.021*cos(33.1*y)+0.097*bell((y-1.119)*27.0)+0.057*bell((y-1.31)*21.7);
    float angle = 0.0;
    if (radial>0.001) { angle=atan(p.x,p.z); }
    r += 0.11*sq(cos(angle*5.0))*bell((y-0.713)*4.13);
    float scroll = abs(sin(angle*5.0));
    r += 0.061*bell((scroll-0.37-0.23*sin(y*13.11))*9.71)*bell((y-0.791)*3.71);
    float under = max(radial-r,max(y-1.37,0.33-y));
    float flange = max(radial-0.931,abs(y-0.419)-0.107);
    float shaft = max(radial-0.057-0.091*bell((y-1.471)*9.71),abs(y-1.451)-0.471);
    float crown = max(radial-(0.141+0.041*cos(y*33.0)),abs(y-1.787)-0.131);
    return min(min(flange,under),min(crown,shaft));
}
vec4 baseAt(vec3 eye, vec3 ray, vec4 scene) {
    vec3 origin = eye-vec3(center().x,0.0,center().z);
    float t = sphereAt(origin-vec3(0.0,1.17,0.0),ray,1.39);
    if (brassView()>0.0 && t<0.0) { t = 0.001; }
    if (t<0.0 || t>scene.a) { return scene; }
    for (int i = 0; i<87; i++) {
        vec3 p = origin+t*ray;
        float f = spindle(p);
        if (f<0.0019) {
            vec3 h = vec3(0.0021,0.0,0.0);
            vec3 n = normalize(vec3(spindle(p+h)-spindle(p-h),spindle(p+h.yxz)-spindle(p-h.yxz),spindle(p+h.zyx)-spindle(p-h.zyx))+vec3(0.00001));
            float rib = sq(cos(p.y*37.71));
            vec3 metal = oxide(eye+t*ray,n,ray,0.039*rib);
            vec3 bronze = vec3(0.071,0.039,0.011)*sq(sat(-n.x*0.71+n.y*0.711));
            float age = fbm(vec2(p.x*17.71+p.y*4.311,p.z*11.311));
            metal *= vec3(1.311,1.19,0.939)*(0.59+0.53*age);
            metal += bronze+vec3(0.039,0.091,0.079)*smoothstep(0.57,0.83,age);
            return vec4(metal,t);
        }
        t += max(0.0011,0.247*f);
        if (t>=scene.a || t>14.0+30.0*brassView()) { break; }
    }
    return scene;
}

vec4 atlas(vec2 p) {
    vec2 cell = ((p+vec2(7.0,1.0))/vec2(14.0,15.0))*768.0-vec2(0.5);
    vec2 q = clamp(cell,vec2(0.0,-640.0*brassView()),vec2(766.991+256.0*brassView(),766.991));
    ivec2 a = ivec2(floor(q))+ivec2(0,640);
    vec2 f = fract(q);
    vec4 x = mix(texelFetch(bedTex,a,0),texelFetch(bedTex,a+ivec2(1,0),0),f.x);
    vec4 y = mix(texelFetch(bedTex,a+ivec2(0,1),0),texelFetch(bedTex,a+ivec2(1,1),0),f.x);
    return mix(x,y,f.y);
}
vec3 lava(vec3 p, vec3 n, vec3 ray, float depth) {
    float d = length(p-center());
    vec3 lamp = (center()-p)/max(0.001,d);
    vec2 q = p.xz+vec2(0.31*p.y,p.y*1.71);
    if (abs(n.x)>abs(n.y) && abs(n.x)>abs(n.z)) { q = p.zy; }
    else if (abs(n.z)>abs(n.y)) { q = p.xy; }
    float rock = fbm(q*17.0);
    float grit = mix(noise2(q*91.0),0.5,smoothstep(0.031,0.31,depth*17.31/resolution.y));
    vec3 normal = normalize(n+vec3(rock-0.49,grit-0.49,grit-0.49)*0.139);
    float fresnel = pow(sat(1.0+dot(ray,normal)),3.0);
    vec3 r = reflect(ray,normal);
    vec3 skyR = vec3(0.0);
    vec3 reflection = vec3(0.0);
    for (int si = 0; si < 2; si++) {
        vec3 sd = (si == 0) ? r : normalize(r+vec3(0.0,0.031,0.0));
        vec3 sc = sky(sd);
        if (si == 0) { skyR = sc; } else { reflection = sc; }
    }
    float wet = 1.0-smoothstep(0.071,0.711,p.y);
    vec3 c = vec3(0.011,0.017,0.023)*sq(rock+0.319);
    c += skyR*(0.031+0.113*fresnel)*(0.39+0.61*wet);
    float glint = pow(sat(dot(r,lamp)),41.0);
    float edge = pow(sat(dot(r,solar())),21.0);
    c += vec3(1.931,0.71,0.117)*(edge*0.039+glint*ember/(0.79+0.091*d*d));
    c += vec3(0.071,0.031,0.009)*sat(dot(normal,lamp))*ember/(0.79+0.171*d*d);
    float low = 1.0-smoothstep(0.031,0.231,p.y);
    float lichen = fbm(p.xz*13.31);
    c += vec3(0.013,0.029,0.041)*sq(rock+0.217)*sat(n.y);
    c += vec3(0.047,0.059,0.021)*low*sq(lichen);
    c += shoreCups(q,p,n,ray,depth);
    float skin = smoothstep(0.437,0.531,lichen+0.131*(grit-0.491)-0.191*(1.0-sat(n.y)));
    float streak = bell((r.y-0.39)*5.31);
    c += vec3(0.041,0.091,0.179)*streak*(0.191+skin)*wet;
    float amber = bell((r.x-lamp.x)*13.0)*bell((r.y-lamp.y)*4.71);
    c += vec3(0.511,0.219,0.041)*amber*wet*skin*ember;
    float gloss = smoothstep(0.27,0.71,noise2(q*2.419)+0.139*(rock-0.43));
    float exposed = smoothstep(0.811,0.991,n.y);
    c += reflection*sq(fresnel+0.57)*exposed*gloss*wet;
    float rim = bell((atlas(p.xz).w-0.371)*3.71);
    float gilding = rim*smoothstep(0.41,0.71,rock+0.31*(grit-0.5));
    c += vec3(0.491,0.171,0.021)*sat(n.y)*gilding*ember;
    float slit = bell((r.x+0.517)*6.17)*bell((r.y-0.411)*3.9);
    float sparkle = smoothstep(0.57,0.811,rock+0.291*(grit-0.5));
    c += vec3(0.571,0.217,0.031)*sparkle*(slit+0.319)*wet*exposed;
    float joint = abs(fract(2.071*q.x+0.79*q.y+0.079*rock)-0.51);
    c *= 0.33+0.67*smoothstep(0.0,0.017,joint);
    float shade = 0.0;
    if (depth<7.0) {
        for (int i = 0; i<13; i++) {
            vec2 v = (p.xz-shoal(float(i)))*vec2(5.13,4.131);
            shade += max(0.0,1.0-dot(v,v));
        }
        if (p.z< -1.0) {
            float coverage = brassView();
            for (int i = 14; i<32; i++) {
                vec2 v = (p.xz-shoal(float(i)))*vec2(5.13,4.131);
                shade += coverage*max(0.0,1.0-dot(v,v));
            }
        }
    }
    return c*(0.719+0.271*grit)*(1.0-0.817*sat(shade));
}
// A ray over a bilinear cell has a quadratic signed gap. Check the
// interior minimum too, so grazing rays see the near lip of the rock.
float levelAt(vec2 cell) {
    ivec2 p = ivec2(clamp(cell,vec2(0.0,-640.0),vec2(1023.0,767.0)))+ivec2(0,640);
    return texelFetch(bedTex,p,0).x;
}
float firstShelf(vec3 eye,vec3 ray,vec2 origin,vec2 speed,vec2 inv,vec2 dir,float start,float limit) {
    float t = start;
    vec2 cell = floor(origin+speed*t);
    vec2 side = cell+dir;
    vec2 along = dir*2.0-vec2(1.0);
    for (int i = 0; i<19; i++) {
        vec2 exitAt = (side-origin)*inv;
        float end = max(t,min(limit,min(exitAt.x,exitAt.y)));
        float a = levelAt(cell);
        float b = levelAt(cell+vec2(1.0,0.0));
        float c = levelAt(cell+vec2(0.0,1.0));
        float d = levelAt(cell+vec2(1.0));
        vec2 lo = clamp(origin+speed*t-cell,vec2(0.0),vec2(1.0));
        vec2 hi = clamp(origin+speed*end-cell,vec2(0.0),vec2(1.0));
        float g = eye.y+ray.y*t-mix(mix(a,b,lo.x),mix(c,d,lo.x),lo.y);
        float h = eye.y+ray.y*end-mix(mix(a,b,hi.x),mix(c,d,hi.x),hi.y);
        if (g<=0.0) { return t; }
        float curve = (b+c-a-d)*(hi.x-lo.x)*(hi.y-lo.y);
        float slope = h-g-curve;
        if (h<=0.0 || (curve>0.0 && slope<0.0 && slope> -2.0*curve)) {
            float disc = slope*slope-4.0*g*curve;
            if (disc>=0.0 || h<=0.0) {
                float fraction = 2.0*g/max(0.00000001,sqrt(max(0.0,disc))-slope);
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
float bedDepth(vec3 eye,vec3 ray,float limit) {
    if (ray.y>=0.0 && eye.y>=0.281) { return limit; }
    vec2 origin = (eye.xz+vec2(7.0,1.0))*vec2(768.0/14.0,768.0/15.0)-vec2(0.5);
    vec2 speed = ray.xz*vec2(768.0/14.0,768.0/15.0);
    vec2 dir = step(vec2(0.0),speed);
    vec2 along = dir*2.0-vec2(1.0);
    vec2 inv = along/max(vec2(0.00000001),abs(speed));
    // Intersect the entire patch before walking its signed tile grid.
    // A reflected ray enters at the water and rises towards the tallest rock.
    float reach = brassView();
    vec2 lowEdge = vec2(0.0,-640.0*reach);
    vec2 highEdge = vec2(767.0+256.0*reach,767.0);
    vec2 nearEdge = (mix(highEdge,lowEdge,dir)-origin)*inv;
    vec2 farEdge = (mix(lowEdge,highEdge,dir)-origin)*inv;
    float start = max(0.00031,max(nearEdge.x,nearEdge.y));
    float stop = min(limit,min(farEdge.x,farEdge.y));
    if (ray.y<0.0) {
        start = max(start,max(0.01,(0.281-eye.y)/ray.y));
    } else if (ray.y>0.0) {
        stop = min(stop,(0.281-eye.y)/ray.y);
    }
    if (start>=stop) { return limit; }
    vec2 tile = floor((origin+speed*start)/8.0);
    for (int i = 0; i<307; i++) {
        if (start>=stop) { break; }
        vec2 exitAt = ((tile+dir)*8.0-origin)*inv;
        float end = max(start,min(stop,min(exitAt.x,exitAt.y)));
        ivec2 key = ivec2(clamp(tile,vec2(0.0,-80.0),vec2(127.0,95.0)))+ivec2(0,80);
        float peak = texelFetch(roofTex,key,0).x;
        if (eye.y+min(ray.y*start,ray.y*end)<=peak+0.0001) {
            float hit = firstShelf(eye,ray,origin,speed,inv,dir,start,end);
            if (hit<end) { return hit; }
        }
        if (exitAt.x<=exitAt.y) { tile.x += along.x; }
        else { tile.y += along.y; }
        start = end;
    }
    return limit;
}
vec4 headland(vec3 eye,vec3 ray,vec4 scene) {
    float t = bedDepth(eye,ray,scene.a);
    if (t>=scene.a) { return scene; }
    vec3 p = eye+t*ray;
    vec2 e = vec2(0.011+0.0017*t,0.0);
    float dx = atlas(p.xz-e).x-atlas(p.xz+e).x;
    float dz = atlas(p.xz-e.yx).x-atlas(p.xz+e.yx).x;
    vec3 n = normalize(vec3(dx,2.0*e.x,dz));
    vec3 c = lava(p,n,ray,t);
    float gapY = p.y-seaLevel();
    float wash = 1.0-smoothstep(0.001,0.019,gapY);
    c += vec3(0.079,0.137,0.179)*wash*sq(noise2(p.xz*31.0));
    return vec4(c,t);
}

vec2 slab(vec3 eye,vec3 ray,vec3 p,vec3 extent) {
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.00000001));
    vec3 a = (p-eye-extent)*inv;
    vec3 b = (p-eye+extent)*inv;
    vec3 lo = min(a,b);
    vec3 hi = max(a,b);
    return vec2(max(lo.x,max(lo.y,lo.z)),min(hi.x,min(hi.y,hi.z)));
}
vec3 brick(vec3 p,vec3 n,vec3 ray,float t,float recess) {
    vec2 uv = p.zy;
    if (abs(n.z)>abs(n.x)) { uv = p.xy; }
    if (abs(n.y)>0.791) { uv = p.xz; }
    float rough = fbm(uv*11.91);
    vec2 tile = uv*vec2(1.791,3.71);
    tile.y += 0.039*(rough-0.5);
    tile.x += 0.49*floor(tile.y)+0.053*(rough-0.5);
    vec2 seam = abs(fract(tile)-vec2(0.5));
    float joint = max(seam.x,seam.y);
    float key = hashCell(ivec2(floor(tile)));
    float edge = smoothstep(0.37,0.491,joint);
    float wear = fbm(uv*vec2(13.71,3.191)+vec2(3.37*key));
    float shine = noise2(uv*64.11);
    vec3 face = normalize(n+vec3(rough-0.491,shine-0.47,wear-0.53)*(0.11+edge*0.37));
    vec3 g = normalize(center()-p);
    float ambient = 0.37+0.71*sat(dot(face,normalize(vec3(-0.317,0.79,-0.511))));
    float mask = (1.0-smoothstep(0.459,0.501,joint)*0.89)*(0.17+0.83*recess);
    float wet = 1.0-smoothstep(0.031,0.819,p.y);
    vec3 r = reflect(ray,face);
    float corrosion = smoothstep(0.49,0.71,wear+0.391*(rough-0.5));
    float sand = sat(0.19+0.47*shine+0.39*rough);
    vec3 c = vec3(0.051,0.073,0.119)*ambient*sq(sand)*(0.37+key)*(1.0-0.591*wet);
    c += vec3(0.061,0.047,0.011)*corrosion*(0.37+wet);
    float spec = pow(sat(dot(r,g)),39.71);
    float grazing = sat(dot(g,face));
    float hot = (0.027+0.37*edge*rough+0.41*wet*sq(wear))*sq(grazing);
    hot += (0.37+0.73*wet)*spec+0.591*sq(sat(n.y));
    c += vec3(1.119,0.417,0.071)*hot*ember*(0.37+0.63*shine);
    c += vec3(0.071,0.131,0.191)*bell((r.y-0.219)*5.11)*wet;
    if (p.y<0.43) { c += shoreCups(uv,p,face,ray,t); }
    return c*mask;
}

// Retain only the nearest face so neighbouring stones share one shade call.
vec4 quayBox(vec3 eye, vec3 ray, vec3 p, vec3 extent, vec4 nearest) {
    vec2 span = slab(eye,ray,p,extent);
    float t = span.x;
    if (span.y<=0.0 || span.y<=span.x) { return nearest; }
    if (t<=0.0 && brassView()>0.0) { t=span.y; }
    if (t<=0.0 || t>=nearest.a) { return nearest; }
    vec3 hit = eye+ray*t;
    vec3 q = hit-p;
    vec3 n = normalize((2.0*step(vec3(0.0),q)-vec3(1.0))*max(vec3(0.027)-extent+abs(q),vec3(0.0))+vec3(0.00001));
    return vec4(n,t);
}

// The broken return wall encloses the lee side of the tidal pool.
// Split coping stones step down from the surviving arch to the water.
vec4 breakwater(vec3 eye, vec3 ray, vec4 nearest) {
    vec4 h = nearest;
    h=quayBox(eye,ray,vec3(3.997,-0.233,-5.861),vec3(0.841,1.139,4.141),h);
    h=quayBox(eye,ray,vec3(4.571,3.131,-7.381),vec3(0.479,0.091,1.117),h);
    h=quayBox(eye,ray,vec3(4.571,3.117,-5.507),vec3(0.457,0.089,0.743),h);
    h=quayBox(eye,ray,vec3(4.571,1.257,-3.691),vec3(0.389,0.391,0.693),h);
    h=quayBox(eye,ray,vec3(4.571,1.903,-4.071),vec3(0.373,0.271,0.291),h);
    h=quayBox(eye,ray,vec3(4.579,1.021,-2.341),vec3(0.341,0.141,0.371),h);
    h=quayBox(eye,ray,vec3(4.421,1.539,-9.463),vec3(0.447,0.641,0.489),h);
    h=quayBox(eye,ray,vec3(4.341,2.303,-9.471),vec3(0.359,0.131,0.391),h);

    h=quayBox(eye,ray,vec3(1.471,-0.233,-10.691),vec3(3.367,1.139,0.691),h);
    h=quayBox(eye,ray,vec3(-2.811,-0.427,-10.691),vec3(0.917,0.991,0.639),h);
    h=quayBox(eye,ray,vec3(-4.709,-0.537,-10.771),vec3(0.981,0.877,0.571),h);
    h=quayBox(eye,ray,vec3(0.271,3.131,-10.811),vec3(1.051,0.091,0.479),h);
    h=quayBox(eye,ray,vec3(-1.183,1.411,-10.811),vec3(0.471,0.521,0.411),h);
    h=quayBox(eye,ray,vec3(-1.029,2.059,-10.799),vec3(0.309,0.139,0.391),h);
    h=quayBox(eye,ray,vec3(1.633,1.153,-10.817),vec3(0.379,0.267,0.381),h);
    h=quayBox(eye,ray,vec3(3.441,1.247,-10.743),vec3(0.457,0.351,0.431),h);
    h=quayBox(eye,ray,vec3(-3.099,0.787,-10.793),vec3(0.307,0.239,0.411),h);
    h=quayBox(eye,ray,vec3(-4.382,0.489,-10.671),vec3(0.391,0.167,0.311),h);
    return h;
}

// A convex opening terminates at its vertical jamb or its curved soffit.
// The local longitudinal coordinate also serves the transverse wall.
vec4 pier(vec3 origin, vec3 direction, vec4 c, int run) {
    vec3 eye = origin;
    vec3 ray = direction;
    vec3 pivot = vec3(4.571,1.971,5.637);
    float halfRun = 2.973;
    float front = 2.664;
    if (run==1) {
        pivot=vec3(4.571,1.971,-6.366);
        halfRun=1.982;
        front=-8.348;
    }
    if (run==2) {
        eye=origin.zyx;
        ray=direction.zyx;
        pivot=vec3(-10.811,1.971,0.271);
        halfRun=0.991;
        front=-0.720;
    }
    float m = brassView();
    if (m<=0.0 && ray.x<0.037) { return c; }
    vec2 span = slab(eye,ray,pivot,vec3(0.411,1.091,halfRun));
    float t = max(0.0,span.x);
    float end = min(span.y,c.a);
    if (t>=end || (m<=0.0 && t<=0.0)) { return c; }
    vec3 p = eye+t*ray;
    float z = (fract((p.z-front)/1.982)-0.5)*1.982;
    float spring = p.y-1.891;
    float radius = 0.639;
    float edge = length(vec2(z,max(0.0,spring)))-radius;
    vec3 n = vec3(-1.0,0.0,0.0);
    if (p.z<2.665) { n=vec3(0.0,0.0,-1.0); }
    if (p.y>3.061) { n=vec3(0.0,1.0,0.0); }
    if (m>0.0) {
        vec3 local = p-pivot;
        vec3 clearance = vec3(0.411,1.091,halfRun)-abs(local);
        vec3 face = vec3(sign(local.x),0.0,0.0);
        if (clearance.z<clearance.x) { face=vec3(0.0,0.0,sign(local.z)); }
        if (clearance.y<min(clearance.x,clearance.z)) { face=vec3(0.0,sign(local.y),0.0); }
        if (run>0) { n=face; }
        else { n=normalize(mix(n,face,m)+vec3(0.0000001)); }
    }
    if (edge<0.0) {
        vec2 q = vec2(z,spring);
        vec2 v = ray.zy;
        float jamb = (radius-(2.0*step(0.0,v.x)-1.0)*q.x)/max(0.000001,abs(v.x));
        if (m>0.0) {
            if (dot(v,v)<0.000000000000000001) { return c; }
            jamb=(radius-sign(v.x)*q.x)/max(0.000000000000001,abs(v.x));
        }
        float along = jamb;
        if (q.y+jamb*v.y>0.0) {
            float a = dot(v,v);
            float offset = dot(q,v);
            float disc = offset*offset+a*(radius*radius-dot(q,q));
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
        vec2 wall = q+v*along;
        n=normalize(vec3(0.0,-max(0.0,wall.y),-wall.x));
    } else if (t<=0.0) { return c; }
    float recess = 1.0-smoothstep(4.167,4.91,p.x);
    if (m>0.0) {
        float cavity = 1.0;
        if (edge<0.0) { cavity=0.33+0.67*smoothstep(0.0,0.407,abs(p.x-pivot.x)); }
        recess=mix(recess,cavity,m);
    }
    if (run==2) { n=n.zyx; p=p.zyx; }
    vec3 color = brick(p,n,direction,t,recess);
    if (edge>0.0 && edge<0.111) {
        float bevel = bell((edge-0.031)*39.0);
        color += vec3(0.271,0.117,0.031)*bevel*ember*(0.13+noise2(p.zy*31.0))*bell((p.z-center().z)*0.41);
    }
    if (m>0.0 && edge>0.0 && edge<0.219) {
        float az = atan(z,max(0.00001,spring));
        float mortar = bell((fract(az*3.5014+0.5)-0.5)*19.17);
        float rim = 1.0-smoothstep(0.159,0.219,edge);
        color*=1.0-0.61*m*rim*mortar*smoothstep(-0.019,0.031,spring);
        color+=vec3(0.111,0.073,0.039)*(0.29+0.71*ember)*bell((edge-0.041)*49.0)*m;
    }
    return vec4(color,t);
}
// A forged ring hangs out from each iron eye in the quay.
float mooring(vec3 p) {
    vec3 q = p-vec3(3.043,0.561,4.11);
    q.z -= 1.711*clamp(floor(q.z/1.711+0.5),0.0,2.0);
    float ring = length(vec2(length(q.yz)-0.147,q.x-0.149*q.y))-0.029;
    float eyelet = length(vec2(length(q.xy-vec2(0.077,0.149))-0.073,q.z))-0.023;
    float plate = max(length(q.yz-vec2(0.149,0.0))-0.111,abs(q.x-0.111)-0.029);
    return min(min(ring,eyelet),plate);
}

vec4 moor(vec3 eye, vec3 ray, vec4 c, float shift) {
    float m = brassView();
    if (ray.x<=0.0 && m<=0.0) { return c; }
    vec3 anchor = vec3(0.0,0.0,shift);
    vec2 clip = slab(eye,ray,vec3(3.079,0.593,5.821)+anchor,vec3(0.161,0.239,1.913));
    float start = max(0.011,clip.x);
    float end = min(c.w,clip.y);
    if (start>end) { return c; }
    // Along the wall, isolating each eye keeps a grazing ray from
    // exhausting its steps on the gap before the next ring.
    for (int k = 0; k<3; k++) {
        float t = start;
        float farT = end;
        int budget = 31;
        if (m>0.0) {
            float id = float(k);
            if (ray.z<0.0) { id=2.0-id; }
            vec3 pivot = vec3(3.079,0.593,4.11+1.711*id)+anchor;
            vec2 bounds = slab(eye,ray,pivot,vec3(0.161,0.239,0.179));
            t=max(start,bounds.x);
            farT=min(end,bounds.y);
            budget=47;
        }
        for (int i = 0; i<budget; i++) {
            if (t>farT) { break; }
            vec3 p = eye+t*ray;
            vec3 u = p-anchor;
            float d = mooring(u);
            if (d<0.0011) {
                vec3 e = vec3(0.0017,0.0,0.0);
                vec3 n = normalize(vec3(mooring(u+e)-mooring(u-e),mooring(u+e.yxz)-mooring(u-e.yxz),mooring(u+e.zyx)-mooring(u-e.zyx))+vec3(0.000001));
                float pit = fbm(p.zy*37.7);
                float rust = smoothstep(0.33,0.719,pit);
                vec3 iron = oxide(p,n,ray,0.0)*0.231;
                vec3 metal = mix(iron,vec3(0.171,0.049,0.023)*(0.23+0.731*sat(n.y)),rust*0.831);
                metal += vec3(0.17,0.231,0.417)*sq(sat(n.y))*(0.17+pit);
                return vec4(metal,t);
            }
            t+=0.81*d;
        }
        if (m<=0.0) { break; }
    }
    return c;
}

vec4 upper(vec3 eye, vec3 ray) {
    vec4 h = vec4(0.0,0.0,0.0,151.0);
    h=quayBox(eye,ray,vec3(center().x,-0.047,center().z),vec3(1.331,0.409,1.191),h);
    h=quayBox(eye,ray,vec3(3.997,0.159,5.711),vec3(0.841,0.747,4.11),h);
    h=quayBox(eye,ray,vec3(4.571,3.131,5.637),vec3(0.479,0.091,3.031),h);
    bool rear = false;
    if (brassView()>0.0) {
        vec2 gate = slab(eye,ray,vec3(-0.311,0.917,-6.571),vec3(5.491,2.411,4.911));
        rear=gate.y>0.0 && max(0.0,gate.x)<min(gate.y,h.a);
        if (rear) { h=breakwater(eye,ray,h); }
    }
    vec4 c = vec4(sky(ray),151.0);
    if (h.a<c.a) { c=vec4(brick(eye+h.a*ray,h.xyz,ray,h.a,1.0),h.a); }
    for (int mi = 0; mi < 2; mi++) {
        if (mi == 1 && !rear) { break; }
        c=moor(eye,ray,c,(mi == 0) ? 0.0 : -12.171);
    }
    for (int pi = 0; pi < 3; pi++) {
        if (pi > 0 && !rear) { break; }
        c=pier(eye,ray,c,pi);
    }
    c=baseAt(eye,ray,c);
    return instrument(eye,ray,c);
}

// Tilt the pool toward each passing swell. The quiet inlet shelters
// the capillary waves that race across the open sea.

float tideWave(vec2 p) {
    float t = tauTime();
    float shelter = smoothstep(3.31,11.31,p.y)+smoothstep(0.191,2.31,-p.x);
    float slope = sin(1.719*p.x+4.331*p.y-t*3.0);
    float chop = sin(7.11*p.y+3.13*p.x+0.47*slope+t*4.0);
    float grain = noise2(p*vec2(3.71,11.31)+vec2(0.771*sin(t),0.631*cos(t)));
    float fine = noise2(p*vec2(9.73,27.17)+vec2(0.291*grain+0.51*cos(3.0*t),0.711*sin(2.0*t)));
    float h = 0.00171*slope+0.00111*chop+0.0041*grain+0.00181*fine;
    return h*(0.217+2.19*min(1.0,shelter));
}
// Each impact is born and dies inside its cell. The launch key
// changes in the quiet interval between impacts.
vec3 ringsAt(vec2 p,float depth) {
    if (depth>7.0 || rain<0.001) { return vec3(0.0); }
    vec2 q = p*1.631;
    vec2 cell = floor(q);
    float tick = 3.0*fract(time)+hashCell(ivec2(cell));
    float age = fract(tick);
    float id = floor(tick)-3.0*floor(tick/3.0);
    vec2 key = cell+vec2(id*53.0,19.0);
    float a = hashCell(ivec2(key));
    float b = hashCell(ivec2(key+vec2(39.0,17.0)));
    vec2 offset = vec2(a,b)*0.291+vec2(0.351);
    vec2 delta = fract(q)-offset;
    float r = length(delta);
    float phase = r-(0.227+0.081*a)*sqrt(age);
    float strength = smoothstep(0.11,0.29,hashCell(ivec2(key+vec2(31.0,91.0))));
    float window = smoothstep(0.0,0.071,age)*(1.0-smoothstep(0.57,1.0,age));
    float packet = bell((phase+0.031)*14.91)*smoothstep(0.0,0.031,r)*(1.0-smoothstep(0.297,0.341,r));
    float wave = sin(121.0*phase-0.591);
    float fade = strength*window*rain*(1.0-smoothstep(3.41,6.7,depth));
    return vec3(delta/max(0.001,r)*packet*wave*0.159,packet*pow(sat(wave),3.0))*fade;
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float t = (eye.y-seaLevel())/max(0.00001,-ray.y);
    // Only the authored view keeps the near inlet clear of masonry.
    vec3 p = vec3(0.0);
    vec3 n = vec3(0.0);
    vec3 r = vec3(0.0);
    vec3 pulse = vec3(0.0);
    vec4 bounce = vec4(0.0);
    for (int dp = 0; dp < 2; dp++) {
        vec3 pe = (dp == 0) ? eye : p;
        vec3 pr = (dp == 0) ? ray : r;
        bool runUpper = (dp == 0) ? (t>=1.97 || brassView()>0.0) : true;
        vec4 scene = vec4(0.0,0.0,0.0,t);
        bool hitScene = false;
        if (runUpper) {
            scene = upper(pe,pr);
            if (dp == 0) { hitScene = (t>=scene.a); }
        }
        bool runHead = (dp == 0) ? true : (brassView()>0.0 && t<21.0);
        vec4 headBase = (dp == 0) ? (hitScene ? scene : vec4(0.0,0.0,0.0,t)) : scene;
        vec4 headRes = scene;
        if (runHead) { headRes = headland(pe,pr,headBase); }
        if (dp == 0) {
            if (hitScene) { return headRes; }
            if (headRes.a<t) { return headRes; }
            p = eye+t*ray;
            vec2 e = vec2(0.0037+0.00131*t,0.0);
            float h = tideWave(p.xz);
            float dx = (h-tideWave(p.xz+e))/e.x;
            float dz = (h-tideWave(p.xz+e.yx))/e.x;
            pulse = ringsAt(p.xz,t);
            n = normalize(vec3(dx+pulse.x,1.0,dz+pulse.y));
            r = reflect(ray,n);
            r.y = max(0.001,r.y);
            r = normalize(r);
        } else {
            bounce = scene;
            if (runHead) {
                float amount = (1.0-smoothstep(15.0,21.0,t))*brassView();
                bounce = mix(bounce,headRes,amount);
            }
        }
    }
    vec3 color = bounce.xyz;
    vec3 toLight = center()-p;
    float d = length(toLight);
    vec3 l = toLight/d;
    vec3 mirror = reflect(ray,vec3(0.0,1.0,0.0));
    float rim = atlas(p.xz+0.123*r.xz).x;
    float occlusion = (1.0-smoothstep(7.31,10.31,t))*smoothstep(0.0,0.157,rim-seaLevel());
    float rough = noise2(p.xz*vec2(21.13,57.71)+vec2(0.319*sin(3.0*tauTime()),0.31*cos(tauTime())));
    float f = sat(1.0+dot(ray,n));
    float fresnel = 0.231+0.611*sq(f);
    float glint = pow(sat(dot(r,l)),93.0);
    vec3 amber = vec3(1.0,0.307,0.031);
    float shaft = bell((l.x-r.x)*9.91)*bell((l.y-r.y)*1.731);
    float spot = bell((l.x-mirror.x)*23.91)*bell((l.y-mirror.y)*19.31);
    // Test the angular separation in the reflection hemisphere. A
    // projection onto the film plane alone also lights the opposite bay.
    float motion = brassView();
    if (motion>0.0) {
        float alignment = dot(l.xz,mirror.xz);
        float stretch = (l.x*mirror.z-l.z*mirror.x)/max(0.19,length(l.xz));
        float streak = bell(stretch*9.91)*bell((l.y-r.y)*1.731);
        float fleck = bell(stretch*23.91)*bell((l.y-mirror.y)*19.31);
        float beam = smoothstep(-0.101,0.119,alignment);
        shaft = mix(shaft,streak*beam,motion);
        spot = mix(spot,fleck*beam,motion);
    }
    vec3 shallow = vec3(0.019,0.039,0.063);
    if (t<7.31) {
        vec3 inside = refract(ray,n,0.749);
        float sink = max(0.0,seaLevel()-atlas(p.xz).x);
        vec2 floorPos = p.xz+inside.xz*min(0.29,sink/max(0.1,-inside.y));
        float pebbles = fbm(floorPos*19.17);
        float debris = noise2(floorPos*61.39+vec2(1.17*pebbles));
        float wet = sq(pebbles+0.17)*debris;
        vec3 floorColor = mix(vec3(0.037,0.071,0.109),vec3(0.091,0.117,0.137),debris)*wet;
        floorColor += vec3(0.261,0.207,0.139)*smoothstep(0.777,0.957,pebbles+0.397*(debris-0.5));
        floorColor += anemone(floorPos,vec2(0.631,2.571),0.113);
        floorColor += anemone(floorPos,vec2(1.591,2.471),0.113);
        floorColor += anemone(floorPos,vec2(1.291,4.171),0.119);
        floorColor += tidalPolyps(floorPos);
        shallow = mix(floorColor,shallow,smoothstep(3.19,7.31,t));
    }
    float reflected = mix(0.491,0.891,smoothstep(0.171,0.931,rough))+0.217*shaft;
    color = mix(shallow,color,fresnel*reflected);
    color += vec3(0.157,0.071,0.009)*pow(sat(dot(r,solar())),91.0);
    color += vec3(0.181,0.061,0.013)*pow(sat(dot(mirror,solar())),13.0)*rough;
    float z = 0.417*sq(rough)+1.97*smoothstep(0.711,0.931,rough);
    color += amber*ember*(0.137+z)*(0.317*shaft+0.411*glint+0.831*spot);
    color += pulse.z*(vec3(0.141,0.217,0.311)+amber*(0.371+4.117*shaft)*ember);
    color *= 1.0-0.771*occlusion;
    float gleam = bell((ray.x+0.53)*4.71);
    if (brassView()>0.0) {
        float margin = smoothstep(4.0,15.0,t)*brassView();
        float glintAz = (ray.x+0.649*ray.z)*0.839;
        float facing = smoothstep(0.0,0.91,dot(ray,solar()));
        gleam = mix(gleam,bell(glintAz*4.71)*facing,margin);
        float rainGrit = noise2(p.xz*vec2(0.39,0.67)+0.23*vec2(cos(tauTime()),sin(tauTime())));
        float white = smoothstep(0.691,0.848,rough+rainGrit*0.211);
        color += vec3(0.071,0.099,0.131)*margin*white*(0.21+0.49*storm);
    }
    color = mix(color,vec3(0.039,0.081,0.137)+vec3(0.137,0.057,0.011)*gleam,smoothstep(13.0,93.0,t)*0.91);
    return vec4(color,t);
}

void main() { fragColor = draw(v_texCoord); }
