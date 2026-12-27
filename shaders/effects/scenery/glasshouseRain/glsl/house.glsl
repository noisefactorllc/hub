#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float rain;
uniform float lanterns;
uniform float humidity;
uniform float motes;
uniform float focus;
uniform sampler2D canopyTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float BAY_Z = 3.2;
const float PERIOD_Z = 9.6;

float hashCell(ivec2 p) {
    uint h = (uint(p.x) * 1597334677u) ^ (uint(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    return mix(mix(hashCell(ivec2(i)), hashCell(ivec2(i + vec2(1.0, 0.0))), f.x),
               mix(hashCell(ivec2(i + vec2(0.0, 1.0))), hashCell(ivec2(i + vec2(1.0))), f.x), f.y);
}

float fbm4(vec2 q) {
    vec2 p = q;
    float a = 0.5;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2(1.63 * p.x - 1.25 * p.y, 1.25 * p.x + 1.63 * p.y) + vec2(8.31, 3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
vec2 turn(vec2 p, float a) { return p * cos(a) + vec2(-p.y, p.x) * sin(a); }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), f.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), f.x),
        f.y
    );
}

float fbm4Z(vec2 q, float repY) {
    float v = 0.0;
    v += 0.500 * noise2Z(q, repY);
    v += 0.250 * noise2Z(q * 2.0 + vec2(7.13, 3.0), repY * 2.0);
    v += 0.125 * noise2Z(q * 4.0 + vec2(15.41, 7.0), repY * 4.0);
    v += 0.0625 * noise2Z(q * 8.0 + vec2(29.83, 13.0), repY * 8.0);
    return v * 1.0666667;
}

const float TAU = 6.28318530718;
const float END_Z = 28.73;
const float END_BACK = -30.0;
float bell(float x) { return exp(-x*x); }

vec3 apseCrown(float side) {
    return vec3(2.311*side,2.89-0.31*side,END_Z+PERIOD_Z*fract(time)-1.61+0.28*side);
}

vec3 palmCrown(float side, float b) {
    float grove = hashCell(ivec2(vec2(311.0,b+19.0*side)));
    float high = sin(2.094395*b+1.32*side);
    return vec3(2.86+0.26*high,1.43-0.61*high,2.21+0.78*cos(2.094395*b+2.78*grove+side*1.76));
}

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

float rigDivide(float d) {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

vec3 authoredEye(float t) {
    float stepBob = 0.028 * sin(4.0 * t);
    return vec3(0.48 * (travel - 0.5), 1.56 + 0.38 * (altitude - 0.5) + stepBob, 1.6 * (approach - 0.5) - 0.231 + 9.6 * fract(time));
}
vec3 aisleOffset() {
    return rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.8);
}

float vistaMotion() {
    if (!rigChanged()) { return 0.0; }
    float pan = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.89*length(aisleOffset())+2.1*max(pan,roll)+abs(rigFov()-1.0));
}

// The walk follows the paved aisle between the planter walls. Ease
// into the gallery overhead and keep the eye inside the glass vault.
vec3 camera(float t) {
    vec3 eye = authoredEye(t);
    if (!rigChanged()) { return eye; }
    vec3 drift = aisleOffset();
    float x = drift.x/sqrt(1.0+drift.x*drift.x/0.9025);
    float down = min(0.0,drift.y);
    float up = max(0.0,drift.y);
    float span = max(0.0,abs(drift.z)-9.6);
    float z = sign(drift.z)*(min(abs(drift.z),9.6)+span/(1.0+span/4.4));
    float lift = up/sqrt(1.0+up*up/33.64)+down/(1.0-down/(eye.y-0.32));
    return eye+vec3(x,lift,z);
}

vec3 viewRay(vec2 uv, float t) {
    vec2 film = (uv - vec2(0.5)) * resolution / min(resolution.y, resolution.x * 1.24);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y, 0.914), -(0.109 - 0.03 * (altitude - 0.5)));
    vec2 xz = turn(vec2(film.x, yz.y), -0.06 * (travel - 0.5));
    if (!rigChanged()) { return normalize(vec3(xz.x, yz.x, xz.y)); }
    return rigDirection(normalize(vec3(xz.x, yz.x, xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 lanternCenter(float side, float bay) {
    return vec3(side*2.68,3.16,(bay+0.5)*BAY_Z);
}
float wick(float bay, float t) {
    float phase = wrapMod(bay,3.0)*2.0943951;
    return (0.27+1.03*lanterns)*(0.93+0.05*sin(3.0*t+phase)+0.021*sin(11.0*t-phase));
}
vec3 lampLight(vec3 p, vec3 n, float t) {
    vec3 acc = vec3(0.0);
    float side = 2.0*step(0.0,p.x)-1.0;
    for (int j = -1; j <= 1; j++) {
        float bay = floor(p.z/BAY_Z)+float(j);
        vec3 l = lanternCenter(side,bay)-p;
        float d2 = dot(l,l);
        float facing = sat(dot(n,l)*inversesqrt(max(d2,0.00001)));
        acc += vec3(2.43,1.28,0.491)*(0.139+0.861*facing)*wick(bay,t)*(1.0-smoothstep(3.26,4.79,abs(l.z)))/(0.35+d2);
    }
    return acc;
}
// A broad skylight softens contact as the receiver drops below a frond.
float coverAt(ivec2 cell, float side, float height) {
    ivec2 i = ivec2(clamp(cell.x,0,127)+128*int(side),(cell.y+324)%324);
    float top = texelFetch(canopyTex,i,0).x;
    return smoothstep(0.035,0.27,top-height)*(1.0-0.55*smoothstep(0.68,2.91,top-height));
}
float skyCover(vec3 p, float t) {
    float side = step(0.0,p.x);
    float x = (abs(p.x)-0.24*p.y+0.6)*(128.0/6.0);
    float z = wrapMod(p.z+0.13*p.y-floor(camera(t).z/BAY_Z)*BAY_Z,PERIOD_Z)*(324.0/PERIOD_Z);
    vec2 at = vec2(x,z)-vec2(0.5);
    vec2 f = fract(at);
    ivec2 i = ivec2(floor(at));
    float a = mix(coverAt(i,side,p.y),coverAt(i+ivec2(1,0),side,p.y),f.x);
    float b = mix(coverAt(i+ivec2(0,1),side,p.y),coverAt(i+ivec2(1,1),side,p.y),f.x);
    float soft = coverAt(i+ivec2(-1,0),side,p.y)+coverAt(i+ivec2(2,1),side,p.y);
    soft += coverAt(i+ivec2(0,2),side,p.y)+coverAt(i+ivec2(1,-1),side,p.y);
    return (0.61*mix(a,b,f.y)+0.0975*soft)*smoothstep(0.12,0.61,abs(p.x));
}
// Pixel coverage of a narrow iron bar across an oblique pane.
float barCoverage(float d, float radius, float footprint) {
    return min(sat(2.0*radius/footprint),sat(0.5+(radius-abs(d))/footprint));
}
vec3 shadeGlassAndMullions(vec3 p, vec3 ray, vec3 n, float arcPos, float pz, float t, float dist) {
    float bayZ = wrapMod(pz, BAY_Z);
    float bayMod = wrapMod(floor(pz / BAY_Z), 3.0);
    float dMainRib = min(bayZ, BAY_Z - bayZ);
    float subBar = abs(fract(bayZ / (BAY_Z * 0.25)) - 0.5) * (BAY_Z * 0.25);
    float purlin = abs(fract(arcPos / 0.54) - 0.5) * 0.54;
    float mainPurlin = abs(fract(arcPos / 2.16) - 0.5) * 2.16;

    float pixel = dist/(0.914*min(resolution.y,1.24*resolution.x));
    if (rigChanged()) { pixel *= rigFov(); }
    float track = max(0.002,pixel/max(0.06,abs(dot(n,ray))));
    float stepArc = max(0.002,1.17*pixel);
    float band = barCoverage(dMainRib,0.052,track);
    if (p.y > 4.1) {
        float ring = length(vec2(dMainRib-0.102,abs(fract(arcPos*2.87)-0.5)/2.87));
        band = max(band,barCoverage(ring-0.073,0.011,track*0.67+0.33*stepArc));
        band = max(band,barCoverage(dMainRib-0.187,0.031,track));
    }
    band = max(band,barCoverage(mainPurlin,0.041,stepArc));
    band = max(band,barCoverage(p.y-4.08,0.14,stepArc));
    band = max(band,barCoverage(p.y-1.95,0.034,stepArc));
    float line = max(barCoverage(subBar,0.019,track),barCoverage(purlin,0.016,stepArc));
    float cover = 1.0-(1.0-band)*(1.0-line);
    float ironGrain = noise2Z(vec2(arcPos*14.0,pz*(134.0/PERIOD_Z)),134.0);
    vec3 ironBase = mix(vec3(0.014,0.033,0.039),vec3(0.039,0.066,0.061),ironGrain);
    vec3 skyFill = vec3(0.18,0.34,0.52)*(0.42+0.58*smoothstep(2.0,8.5,p.y));
    vec3 lLit = lampLight(p,n,t);
    float rivet = band*0.17*bell((fract(arcPos*4.5)-0.5)*13.0);
    vec3 iron = ironBase*(skyFill+lLit*0.42)+vec3(0.08,0.16,0.2)*rivet;
    if (cover >= 1.0) { return iron; }
    float elev = sat((p.y - 0.4) / 8.8);
    vec3 skyLow = vec3(0.32, 0.54, 0.74);
    vec3 skyMid = vec3(0.192, 0.393, 0.641);
    vec3 skyZenith = vec3(0.179, 0.354, 0.589);
    vec3 cloudMix = mix(mix(skyLow, skyMid, smoothstep(0.0, 0.52, elev)), skyZenith, smoothstep(0.42, 1.0, elev));
    float cl = fbm4Z(vec2(arcPos*0.34+0.16*cos(t),pz*(2.0/PERIOD_Z)+0.14*sin(t)),2.0);
    float gm = 0.0;
    float smoothArc = arcPos;
    if (rigChanged()) {
        gm = vistaMotion();
        float sideSign = mix(-1.0, 1.0, step(0.0, p.x));
        float sArc = sideSign * (7.932521 + (4.1 - p.y));
        if (p.y > 4.1) { sArc = 5.05 * atan(p.x, max(0.00001, p.y - 4.1)); }
        smoothArc = 12.032521 - sArc;
        float clSmooth = fbm4Z(vec2(smoothArc*0.34+0.16*cos(t),pz*(2.0/PERIOD_Z)+0.14*sin(t)),2.0);
        cl = mix(cl, clSmooth, gm);
    }
    vec3 outside = cloudMix * (0.79 + 0.61 * cl);

    float sideOff = mix(-3.7, 5.1, step(0.0, p.x));
    float treeLine = 2.583 + 2.45 * fbm4Z(vec2(sideOff,pz*(4.0/PERIOD_Z)),4.0);
    if (p.y < treeLine) {
        float tMask = smoothstep(0.0, 0.60, treeLine - p.y);
        float canopy = noise2Z(vec2(p.y*3.6,pz*(41.0/PERIOD_Z)),41.0);
        vec3 woods = vec3(0.036, 0.092, 0.135) * (0.65 + 0.58 * canopy);
        outside = mix(outside, woods, tMask * 0.795);
    }

    float rAmp = 0.32 + 1.04 * rain;
    vec2 gUV = vec2(wrapMod(pz, PERIOD_Z) * (96.0/PERIOD_Z), arcPos * 4.8);
    float colSide = mix(0.0, 3.0, step(0.0, p.x));
    float colId = hashCell(ivec2(vec2(floor(gUV.x), bayMod * 7.0 + colSide)));
    float dropY = fract(gUV.y * 0.55 + fract(time) * 2.0 + colId * 7.0);
    float dropX = fract(gUV.x) - 0.5 - 0.14 * sin(gUV.y * 4.2 + colId * 19.0);
    float head = exp(-sq(dropX * 14.0) - sq((dropY - 0.16) * 20.0));
    float trail = exp(-sq(dropX * 20.0)) * smoothstep(0.14, 0.22, dropY) * (1.0 - smoothstep(0.22, 0.88, dropY)) * 0.38;
    float microBead = smoothstep(0.64, 0.90, noise2Z(gUV.yx*vec2(6.0,7.0)+vec2(0.25*sin(t),0.0),672.0));
    float crownMask = 0.0;
    if (rigChanged()) {
        crownMask = gm * smoothstep(7.2, 8.9, p.y);
        if (crownMask > 0.0) {
            head *= 1.0 - crownMask;
            trail *= 1.0 - crownMask;
            float crownMicro = smoothstep(0.64, 0.90, noise2Z(vec2(smoothArc * 28.8 + 0.25 * sin(t), pz * (672.0 / PERIOD_Z)), 672.0));
            microBead = mix(microBead, crownMicro, crownMask);
        }
    }
    float wetGlass = sat((head + trail + microBead * 0.34) * rAmp);

    float fogPane = (1.0 - smoothstep(0.015, 0.20, min(subBar, purlin))) * (0.24 + 0.48 * humidity);
    vec3 warmRefl = lLit * (0.022 + 0.095 * wetGlass + 0.065 * fogPane) * (1.0 - smoothstep(3.8, 5.8, p.y));
    vec3 rainGlint = (vec3(0.42, 0.59, 0.84) * 0.32 + lLit * 0.20) * (head * 0.52 + trail * 0.23 + microBead * 0.053) * rAmp;

    vec3 col = mix(outside, outside * 0.84 + vec3(0.08, 0.17, 0.26), fogPane * 0.45);
    col += warmRefl + rainGlint;
    float runs = noise2Z(vec2(p.y*1.74+sin(t),pz*(128.0/PERIOD_Z)),128.0);
    float beads = noise2Z(vec2(p.y*31.7+0.18*cos(t),pz*(305.0/PERIOD_Z)),305.0);
    if (crownMask > 0.0) {
        float crownRuns = noise2Z(vec2(smoothArc * 1.74 + sin(t), pz * (128.0 / PERIOD_Z)), 128.0);
        float crownBeads = noise2Z(vec2(smoothArc * 19.5 + 0.18 * cos(t), pz * (305.0 / PERIOD_Z)), 305.0);
        runs = mix(runs, crownRuns, crownMask);
        beads = mix(beads, crownBeads, crownMask);
    }
    float streak = (0.126*(runs-0.5)+0.26*(beads-0.5))*rAmp;
    col *= 1.0+streak;
    col += (vec3(0.061,0.091,0.13)+lLit*0.145)*bell((beads-0.84)*27.0)*rAmp;
    return mix(col,iron,cover);
}

vec3 shadeEndWall(vec3 p, float dist) {
    float ax = abs(p.x);
    float rArch = length(vec2(p.x, max(0.0, p.y - 4.10)));
    bool inVault = (p.y < 4.10 && ax < 5.05) || (p.y >= 4.10 && rArch < 5.05);
    if (!inVault) { return vec3(0.02, 0.04, 0.06); }

    float vMull = abs(fract(p.x / 0.84) - 0.5) * 0.84;
    float hMull = abs(fract(p.y / 0.72) - 0.5) * 0.72;
    bool mainFrame = (abs(p.y - 4.08) < 0.11) || (abs(p.y - 2.45) < 0.07) || (abs(ax - 1.65) < 0.07) || (abs(rArch - 4.95) < 0.09);
    float distScale = dist;
    if (rigChanged()) { distScale *= rigFov(); }
    float footprint = max(0.002,distScale/(0.914*min(resolution.y,1.24*resolution.x)));
    float frame = max(barCoverage(vMull,0.025,footprint),barCoverage(hMull,0.022,footprint));

    bool doorFrame = (ax < 1.05 && p.y < 2.45) && ((ax < 0.04) || (abs(ax - 1.0) < 0.05) || (abs(p.y - 0.85) < 0.04));

    if (mainFrame || doorFrame) {
        return vec3(0.007,0.017,0.024);
    }
    float elev = sat(p.y / 8.8);
    vec3 skyEnd = mix(vec3(0.43, 0.69, 0.946), vec3(0.11, 0.24, 0.42), pow(elev, 0.75));
    float trees = 3.1 + 2.5 * fbm4(vec2(p.x * 0.46, 2.3)) + 0.82 * fbm4(p.xy*2.91);
    if (p.y < trees) {
        float tm = smoothstep(0.0, 0.8, trees - p.y);
        skyEnd = mix(skyEnd, vec3(0.027, 0.079, 0.113) * (0.63 + 0.77 * noise2(p.xy * 6.4)), tm * 0.83);
    }
    float bars = abs(fract(p.x*3.56)-0.5);
    float grate = abs(fract(p.y*3.2)-0.5);
    if (ax < 0.99 && p.y < 2.45 && min(grate,bars) < 0.053) { return vec3(0.051,0.072,0.069); }
    float pane = fbm4(p.xy*vec2(3.2,1.73));
    if (ax < 0.95 && p.y < 0.82) { return vec3(0.018,0.028,0.028); }
    return mix(skyEnd*(0.49+0.75*pane),vec3(0.007,0.017,0.024),frame);
}

// Victorian conservatory rear entrance gable: radial spoked fanlight arch,
// matching planter masonry plinth, double entrance doors and wet twilight glass.
vec3 shadeRearWall(vec3 p, float dist) {
    float ax = abs(p.x);
    float rArch = length(vec2(p.x, max(0.0, p.y - 4.10)));
    bool inVault = (p.y < 4.10 && ax < 5.05) || (p.y >= 4.10 && rArch < 5.05);
    if (!inVault) { return vec3(0.015, 0.032, 0.048); }

    float t = TAU * fract(time);
    float distScale = dist;
    if (rigChanged()) { distScale *= rigFov(); }
    float footprint = max(0.002, distScale / (0.914 * min(resolution.y, 1.24 * resolution.x)));
    vec3 n = vec3(0.0, 0.0, 1.0);
    vec3 lLit = lampLight(p, n, t);

    float ironGrain = noise2(vec2(p.x * 14.0, p.y * 14.0));
    vec3 ironBase = mix(vec3(0.014, 0.033, 0.039), vec3(0.039, 0.066, 0.061), ironGrain);
    vec3 skyFill = vec3(0.18, 0.34, 0.52) * (0.42 + 0.58 * smoothstep(2.0, 8.5, p.y));
    vec3 ironCol = ironBase * (skyFill + lLit * 0.42);

    // Brick-and-iron plinth terminating the flanking side planters.
    if (p.y < 0.605 && ax >= 1.62) {
        float pilaster = min(abs(ax - 1.65), min(abs(ax - 3.39), abs(ax - 4.98)));
        float ironTrim = max(barCoverage(p.y - 0.59, 0.024, footprint), barCoverage(p.y - 0.435, 0.016, footprint));
        ironTrim = max(ironTrim, barCoverage(pilaster, 0.064, footprint));
        vec2 tile = vec2(p.y * 9.1, p.x * (40.0 / PERIOD_Z));
        tile = tile + vec2(0.0, 0.5 * floor(tile.x));
        vec2 cell = abs(fract(tile) - vec2(0.5));
        float mortar = smoothstep(0.417, 0.49, max(cell.x, cell.y));
        float rough = noise2(tile * 9.0 + vec2(17.0, 5.0));
        float tone = hashCell(ivec2(vec2(floor(tile.x), floor(tile.y) + 61.0)));
        float stain = fbm4(vec2(p.y * 6.2 + 3.1, p.x * 1.35 + 9.7));
        vec3 clay = mix(vec3(0.105, 0.068, 0.046), vec3(0.417, 0.269, 0.136), tone);
        vec3 brick = mix(clay, vec3(0.092, 0.089, 0.071), mortar) * (0.66 + 0.74 * rough);
        brick = mix(brick, vec3(0.033, 0.068, 0.027) * rough, smoothstep(0.54, 0.86, stain));
        vec3 plinth = brick * (vec3(0.379, 0.481, 0.51) + 1.49 * lLit) * (1.0 - 0.41 * smoothstep(0.31, 0.57, p.y));
        return mix(plinth, ironCol * 1.15, ironTrim);
    }

    // Structural ironwork: perimeter arch, gallery tie-beam, radial lunette,
    // doorway pilasters and subdivided glass mullions.
    float band = barCoverage(p.y - 4.08, 0.125, footprint);
    float line = 0.0;
    float mullDist = 1.0;

    if (p.y >= 4.10) {
        float ang = atan(p.x, max(0.0001, p.y - 4.10));
        float majorAng = abs(fract(ang / 0.52359878 + 0.5) - 0.5) * 0.52359878;
        float minorAng = abs(fract(ang / 0.26179939 + 0.5) - 0.5) * 0.26179939;
        float dOuter = abs(rArch - 4.97);
        float dRingA = abs(rArch - 3.44);
        float dRingB = abs(rArch - 1.78);
        float dRingC = abs(rArch - 4.62);
        float dHubRing = abs(rArch - 0.72);
        band = max(band, barCoverage(dOuter, 0.085, footprint));
        band = max(band, barCoverage(dRingA, 0.044, footprint));
        band = max(band, barCoverage(dRingB, 0.036, footprint));
        band = max(band, 1.0 - smoothstep(0.40, 0.44 + footprint, rArch));
        float majorSpoke = rArch * majorAng;
        float minorSpoke = rArch * minorAng;
        if (rArch >= 0.40) {
            band = max(band, barCoverage(majorSpoke, 0.032, footprint));
            line = max(line, barCoverage(dHubRing, 0.022, footprint));
        }
        if (rArch >= 1.78) {
            line = max(line, barCoverage(minorSpoke, 0.018, footprint));
        }
        line = max(line, barCoverage(dRingC, 0.022, footprint));
        float ringAng = abs(fract(ang / 0.13089969) - 0.5) * 0.13089969;
        float eyelet = length(vec2(rArch - 4.79, ringAng * 4.79)) - 0.112;
        line = max(line, barCoverage(eyelet, 0.015, footprint));
        mullDist = min(min(dRingA, dRingB), min(majorSpoke, minorSpoke));
    } else {
        band = max(band, barCoverage(ax - 4.98, 0.075, footprint));
        band = max(band, barCoverage(ax - 3.39, 0.062, footprint));
        band = max(band, barCoverage(ax - 1.65, 0.068, footprint));
        band = max(band, barCoverage(p.y - 2.68, 0.065, footprint));
        if (ax >= 1.65) {
            band = max(band, barCoverage(p.y - 1.95, 0.032, footprint));
            float vMull = abs(fract((ax - 1.65) / 0.58) - 0.5) * 0.58;
            float hMull = abs(fract((p.y - 0.605) / 0.68) - 0.5) * 0.68;
            line = max(barCoverage(vMull, 0.020, footprint), barCoverage(hMull, 0.018, footprint));
            mullDist = min(vMull, hMull);
        } else if (p.y >= 2.68) {
            float vTop = abs(fract(p.x / 0.55) - 0.5) * 0.55;
            float hTop = abs(fract((p.y - 2.68) / 0.70) - 0.5) * 0.70;
            line = max(barCoverage(vTop, 0.022, footprint), barCoverage(hTop, 0.020, footprint));
            mullDist = min(vTop, hTop);
        } else {
            band = max(band, barCoverage(ax - 1.16, 0.056, footprint));
            if (ax < 1.16) {
                band = max(band, barCoverage(ax, 0.042, footprint));
                band = max(band, barCoverage(p.y - 0.92, 0.044, footprint));
                band = max(band, barCoverage(p.y - 0.08, 0.065, footprint));
                if (p.y < 0.92) {
                    float panelX = abs(ax - 0.58);
                    float panelY = abs(p.y - 0.50);
                    float recess = max(barCoverage(panelX - 0.36, 0.018, footprint), barCoverage(panelY - 0.28, 0.018, footprint));
                    float inset = (1.0 - smoothstep(0.35, 0.38, panelX)) * (1.0 - smoothstep(0.27, 0.30, panelY));
                    vec3 wainscot = ironCol * (0.78 + 0.24 * inset) + vec3(0.045, 0.072, 0.088) * recess;
                    return mix(wainscot, ironCol * 1.12, band);
                }
                float dMullX = abs(fract(ax / 0.58) - 0.5) * 0.58;
                float dMullY = abs(fract((p.y - 0.92) / 0.585) - 0.5) * 0.585;
                line = max(barCoverage(dMullX, 0.018, footprint), barCoverage(dMullY, 0.016, footprint));
                mullDist = min(dMullX, dMullY);
            } else {
                band = max(band, barCoverage(p.y - 0.92, 0.036, footprint));
                if (p.y < 0.92) {
                    return mix(ironCol * 0.86, ironCol * 1.12, band);
                }
                float sMullY = abs(fract((p.y - 0.92) / 0.585) - 0.5) * 0.585;
                line = barCoverage(sMullY, 0.018, footprint);
                mullDist = min(abs(ax - 1.405), sMullY);
            }
        }
    }

    float cover = 1.0 - (1.0 - band) * (1.0 - line);
    float rivet = band * 0.14 * bell((fract((ax + p.y) * 4.5) - 0.5) * 13.0);
    vec3 iron = ironCol + vec3(0.08, 0.16, 0.20) * rivet;
    if (ax < 0.16 && abs(p.y - 1.08) < 0.11) {
        float handle = bell(length(vec2(ax - 0.105, (p.y - 1.08) * 0.45)) * 28.0);
        iron += vec3(0.46, 0.32, 0.14) * handle * (0.35 + 0.65 * sat(lLit.r));
        cover = max(cover, smoothstep(0.35, 0.75, handle));
    }
    if (cover >= 1.0) { return iron; }

    float elev = sat((p.y - 0.4) / 8.8);
    vec3 skyLow = vec3(0.285, 0.495, 0.715);
    vec3 skyMid = vec3(0.174, 0.365, 0.612);
    vec3 skyZenith = vec3(0.162, 0.328, 0.560);
    vec3 cloudMix = mix(mix(skyLow, skyMid, smoothstep(0.0, 0.52, elev)), skyZenith, smoothstep(0.42, 1.0, elev));
    float cl = fbm4(vec2(p.x * 0.31 + 0.16 * cos(t) + 7.4, p.y * 0.28 + 0.14 * sin(t) - 3.1));
    vec3 outside = cloudMix * (0.76 + 0.58 * cl);

    float trees = 2.75 + 2.15 * fbm4(vec2(p.x * 0.42 + 11.7, 5.1)) + 0.68 * fbm4(p.xy * 2.4 + vec2(9.3, 1.7));
    if (p.y < trees) {
        float tm = smoothstep(0.0, 0.75, trees - p.y);
        float foliage = noise2(p.xy * 5.8 + vec2(13.4, 2.1));
        vec3 woods = vec3(0.032, 0.084, 0.126) * (0.64 + 0.68 * foliage);
        outside = mix(outside, woods, tm * 0.82);
    }

    float rAmp = 0.32 + 1.04 * rain;
    vec2 gUV = vec2(p.x * 7.5 + 19.0, p.y * 4.4);
    float colId = hashCell(ivec2(vec2(floor(gUV.x), 29.0)));
    float dropY = fract(gUV.y * 0.55 + fract(time) * 2.0 + colId * 7.0);
    float dropX = fract(gUV.x) - 0.5 - 0.14 * sin(gUV.y * 4.2 + colId * 19.0);
    float head = exp(-sq(dropX * 14.0) - sq((dropY - 0.16) * 20.0));
    float trail = exp(-sq(dropX * 20.0)) * smoothstep(0.14, 0.22, dropY) * (1.0 - smoothstep(0.22, 0.88, dropY)) * 0.38;
    float microBead = smoothstep(0.64, 0.90, noise2(gUV * vec2(6.5, 5.5) + vec2(0.25 * sin(t), 0.18 * cos(t))));
    float wetGlass = sat((head + trail + microBead * 0.34) * rAmp);

    float paneFog = (1.0 - smoothstep(0.02, 0.24, mullDist)) * (0.24 + 0.48 * humidity);
    float glassCloud = fbm4(p.xy * vec2(2.6, 1.6) + vec2(4.1, 2.3));
    vec3 warmRefl = lLit * (0.025 + 0.095 * wetGlass + 0.070 * paneFog) * (1.0 - smoothstep(3.8, 6.2, p.y));
    vec3 rainGlint = (vec3(0.42, 0.59, 0.84) * 0.30 + lLit * 0.20) * (head * 0.52 + trail * 0.23 + microBead * 0.053) * rAmp;

    vec3 col = mix(outside, outside * 0.84 + vec3(0.075, 0.165, 0.255), paneFog * 0.45);
    col *= 0.84 + 0.28 * glassCloud;
    col += warmRefl + rainGlint;
    float runs = noise2(vec2(p.x * 11.2, p.y * 1.74 + sin(t)));
    float beads = noise2(vec2(p.x * 29.0, p.y * 31.7 + 0.18 * cos(t)));
    float streak = (0.115 * (runs - 0.5) + 0.24 * (beads - 0.5)) * rAmp;
    col *= 1.0 + streak;
    col += (vec3(0.058, 0.088, 0.128) + lLit * 0.14) * bell((beads - 0.84) * 27.0) * rAmp;
    return mix(col, iron, cover);
}

vec4 lantern(vec3 eye, vec3 ray, vec3 center, vec4 best) {
    float tMax = best.x;
    vec3 ro = eye - center;

    float b = dot(ro, ray);
    float c = dot(ro, ro) - 0.261;
    float disc = b * b - c;
    if (disc < 0.0) { return best; }
    float tNear = -b - sqrt(disc);
    if (tNear >= tMax || (-b + sqrt(disc)) <= 0.05) { return best; }

    float t0 = 0.05;
    float t1 = tMax;
    vec3 nNear = vec3(0.0, 1.0, 0.0);

    for (int k = 0; k < 2; k++) {
        float s = mix(-1.0, 1.0, float(k));
        float planeD = mix(0.24, 0.471, float(k));
        float num = planeD - s * ro.y;
        float den = s * ray.y;
        if (abs(den) < 0.00001) {
            if (num < 0.0) { return best; }
        } else {
            float t = num / den;
            if (den > 0.0) {
                t1 = min(t1, t);
            } else if (t > t0) {
                t0 = t;
                nNear = vec3(0.0, s, 0.0);
            }
        }
    }

    // The cap shares the eaves with the splayed glazed panels.
    for (int i = 0; i < 12; i++) {
        float kTilt = -0.22;
        float kInvLen = 0.976645;
        float extent = 0.168;
        if (i >= 6) {
            kTilt = 0.91;
            kInvLen = 0.739605;
            extent = 0.4505;
        }
        float ang = float(i%6) * 1.04719755 + 0.52359878;
        vec3 pn = vec3(cos(ang), kTilt, sin(ang)) * kInvLen;
        float pd = extent * kInvLen;
        float num = pd - dot(pn, ro);
        float den = dot(pn, ray);
        if (abs(den) < 0.00001) {
            if (num < 0.0) { return best; }
        } else {
            float t = num / den;
            if (den > 0.0) {
                t1 = min(t1, t);
            } else if (t > t0) {
                t0 = t;
                nNear = pn;
            }
        }
    }
    if (t0 >= t1 || t0 >= tMax) { return best; }

    vec3 hp = ro + ray * t0;

    float angH = atan(hp.z,hp.x+0.000001);
    float sector = abs(fract((angH + 3.14159265) / 1.04719755) - 0.5);
    bool isIron = (hp.y > 0.166) || (hp.y < -0.200) || (sector > 0.401 || abs(hp.y+0.086) < 0.012);
    if (isIron) {
        float trim = bell(48.0*(hp.y-0.24))+bell(89.0*(hp.y-0.18))+bell(44.0*(hp.y+0.217));
        return vec4(t0,7.0,abs(dot(ray,nNear)),trim);
    }

    vec3 toCore = -hp + vec3(0.0, 0.01, 0.0);
    float perpD = length(toCore - ray * dot(toCore, ray));
    float coreGlow = exp(-perpD * perpD * 198.0) * 0.934 + exp(-hp.y * hp.y * 47.0) * 0.11;
    return vec4(t0,8.0,coreGlow,abs(dot(ray,nNear)));
}

// Depth, material and local coordinates. The gallery overhang, wall
// and barrel are intersected in world space even on the reflected ray.
vec4 enclosure(vec3 origin, vec3 ray) {
    bool changed = rigChanged();
    vec3 eye = origin;
    float entry = 0.0;
    if (changed && origin.y < 0.0 && ray.y > 0.0) {
        // Start the virtual ray on the wet paving, then restore mirror depth.
        entry = -origin.y/ray.y;
        eye = vec3(origin.x+entry*ray.x,0.0,origin.z+entry*ray.z);
    }
    float side = 2.0*step(0.0,ray.x)-1.0;
    float endZ = END_Z+fract(time)*PERIOD_Z;
    float inv = 1.0/max(0.000001,abs(ray.x));
    vec4 hit = vec4((endZ-eye.z)/rigDivide(ray.z),0.0,0.0,0.0);
    if (changed) {
        if (ray.z < 0.0) {
            hit = vec4((eye.z-END_BACK-fract(time)*PERIOD_Z)/max(0.00000001,-ray.z),0.0,0.0,1.0);
        } else {
            hit.x = (endZ-eye.z)/max(0.00000001,ray.z);
        }
    } else if (ray.z<=0.00001 || hit.x<=0.0) { hit.x = 30.0/max(abs(ray.z),0.00001); }
    float wall = (5.05-eye.x*side)*inv;
    float height = eye.y+ray.y*wall;
    if (wall > 0.0 && wall < hit.x && height <= 4.1) { hit = vec4(wall,1.0,0.0,0.0); }
    // A camera above the spring line can see the barrel on a descending ray.
    if (ray.y > 0.0001 || (changed && (eye.y > 4.1 || ray.y > 0.0) && dot(ray.xy,ray.xy) > 1e-14)) {
        vec2 start = eye.xy-vec2(0.0,4.1);
        float a = dot(ray.xy,ray.xy);
        float b = dot(start,ray.xy);
        float c = dot(start,start)-sq(5.05);
        float d = (-b+sqrt(max(0.0,b*b-a*c)))/a;
        vec3 p = eye+ray*d;
        if (p.y >= 4.1 && d>0.0 && d < hit.x) { hit = vec4(d,1.0,1.0,0.0); }
    }
    if (ray.y > 0.0001 || (changed && abs(ray.y) > 0.0000001)) {
        float deck = (4.06-eye.y)/ray.y;
        if (deck > 0.0 && deck < hit.x) {
            vec3 q = eye+ray*deck;
            float x = abs(q.x);
            float z = wrapMod(q.z,BAY_Z);
            float beam = min(min(abs(x-3.48),abs(x-4.31)),min(z,BAY_Z-z));
            if (x >= 3.386 && beam < 0.071) {
                hit = vec4(deck,2.0,1.0,0.0);
            }
        }
    }

    float post = (3.399-side*eye.x)*inv;
    if (post > 0.0 && post < hit.x) {
        vec3 p = eye+ray*post;
        float z = wrapMod(p.z,BAY_Z);
        float rib = min(z,BAY_Z-z);
        float y = p.y-4.06;
        float baluster = abs(fract(z*5.0)-0.5);
        bool rail = abs(y-0.937) < 0.037 || abs(y) < 0.101 || abs(y-0.194) < 0.021;
        bool pillar = rib < 0.058 && y < 1.007;
        float corner = length(vec2(rib-0.72,y+0.81));
        float scroll = length(vec2(rib-0.207,y+0.265));
        bool fret = rib < 0.73 && y > -0.84 && y < 0.0 && (abs(corner-0.688) < 0.038 || abs(scroll-0.107) < 0.021);
        if (rail || pillar || fret || (baluster < 0.125+0.142*bell((y-0.51)*14.0) && y > 0.0 && y < 0.94)) {
            hit = vec4(post,2.0,0.0,0.0);
        }
    }

    float planter = (1.62-side*eye.x)*inv;
    float py = eye.y+ray.y*planter;
    if (planter > 0.0 && planter < hit.x && py <= 0.605) { hit = vec4(planter,3.0,0.0,0.0); }
    if (ray.y < -0.0001 || (changed && ray.y < -0.0000001)) {
        float top = (0.605-eye.y)/ray.y;
        if (top > 0.0 && top < hit.x && abs(eye.x+top*ray.x) >= 1.62) { hit = vec4(top,3.0,1.0,0.0); }
    }
    if (entry > 0.0) { hit.x += entry; }
    return hit;
}

// Intersect a beam in coordinates centred near the ray, including
// steep rays directed down onto a planter or up to the gallery.
vec4 beamHit(vec3 eye, vec3 ray, vec3 a, vec3 b, float radius, float code, vec4 best) {
    vec3 ab = b-a;
    float extent = length(ab);
    vec3 dir = ab/extent;
    float mid = dot(a-eye+0.5*ab,ray);
    vec3 v = eye+mid*ray-a;
    float h = dot(dir,v);
    float k = dot(dir,ray);
    vec3 o = v-h*dir;
    vec3 d = ray-k*dir;
    // The near cap is visible when looking into a hanging basket or
    // sighting along a rod. The opposite cap is hidden by the barrel.
    if (rigChanged() && abs(k) > 0.000001) {
        float tip = 1.0-step(0.0,k);
        float cap = (tip*extent-h)/k;
        vec3 offset = o+cap*d;
        if (mid+cap > 0.001 && mid+cap < best.x && dot(offset,offset) < radius*radius) {
            return vec4(mid+cap,code,tip,abs(k));
        }
    }
    float den = dot(d,d);
    float f = dot(o,d);
    float disc = f*f-den*(dot(o,o)-radius*radius);
    if (disc < 0.0 || den < 0.0000001) { return best; }
    float t = -(f+sqrt(disc))/den;
    float s = h+t*k;
    if (s < 0.0 || s > extent || mid+t >= best.x || mid+t < 0.001) { return best; }
    return vec4(mid+t,code,s/extent,sqrt(disc)/radius);
}

// Cull against the whole fixture, including its bracket and chain.
// Projecting a centre onto the bay plane fails for rays across the aisle.
bool fixtureVisible(vec3 delta, vec3 reach, vec3 invRay, float depth) {
    vec3 a = (delta-reach)*invRay;
    vec3 b = (delta+reach)*invRay;
    vec3 lo = min(a,b);
    vec3 hi = max(a,b);
    return max(0.0,max(lo.x,max(lo.y,lo.z))) < min(depth,min(hi.x,min(hi.y,hi.z)));
}

vec4 fixtures(vec3 origin, vec3 ray, vec4 base) {
    bool changed = rigChanged();
    vec3 eye = origin;
    float entry = 0.0;
    if (changed && origin.y < 0.0 && ray.y > 0.0) {
        // Start the virtual ray on the wet paving, then restore mirror depth.
        entry = -origin.y/ray.y;
        eye = vec3(origin.x+entry*ray.x,0.0,origin.z+entry*ray.z);
    }
    vec4 hit = base;
    if (entry > 0.0) { hit.x -= entry; }
    float side = 2.0*step(0.0,ray.x)-1.0;
    vec3 invRay = vec3(0.0);
    float first = floor(eye.z/BAY_Z);
    int count = 11;
    if (changed) {
        invRay = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(1e-8));
        float start = (2.1-eye.x*side)*abs(invRay.x);
        if (start >= hit.x) { return base; }
        float startY = eye.y+start*ray.y;
        if ((startY > 4.14 && ray.y >= 0.0) || (startY < 0.39 && ray.y <= 0.0)) { return base; }
        // Include a basket straddling the first bay boundary in either direction.
        first = floor((eye.z+start*ray.z-0.14*(2.0*step(0.0,ray.z)-1.0))/BAY_Z);
        count = 21;
    }
    vec3 trunk = apseCrown(side);
    if (hit.x*ray.z > trunk.z-eye.z-0.3) {
        vec3 root = vec3(side*2.62,0.55,trunk.z);
        hit = beamHit(eye,ray,root,trunk,0.138,4.0,hit);
    }
    for (int j = 0; j < count; j++) {
        float bay = first+float(j);
        if (ray.z < 0.0) {
            bay = first-float(j);
            if ((bay+1.0)*BAY_Z < eye.z+hit.x*ray.z-0.14) { break; }
        } else if (bay*BAY_Z > eye.z+hit.x*ray.z+0.14) { break; }
        vec3 cen = lanternCenter(side,bay);
        bool light = false;
        if (changed) {
            light = fixtureVisible(cen+vec3(0.27*side,0.32,0.0)-eye,vec3(0.56,0.67,0.27),invRay,hit.x);
        } else {
            float plane = (cen.z-eye.z)/rigDivide(ray.z);
            vec3 q = eye+ray*plane;
            light = abs(q.x*side-2.98) < 0.57+0.269*abs(ray.x)/max(abs(ray.z),0.00001) && abs(q.y-3.51) < 0.713+0.269*abs(ray.y)/max(abs(ray.z),0.00001);
        }
        if (light) {
            hit = lantern(eye,ray,cen,hit);
            vec3 elbow = cen+vec3(0.0,0.73,0.0);
            hit = beamHit(eye,ray,cen+vec3(0.0,-0.325,0.0),elbow,0.013,7.0,hit);
            hit = beamHit(eye,ray,elbow,elbow+vec3(0.769*side,0.151,0.0),0.025,7.0,hit);
            hit = beamHit(eye,ray,cen+vec3(0.0,0.423,0.0),cen+vec3(0.0,0.546,0.0),0.035,7.0,hit);
            hit = beamHit(eye,ray,cen+vec3(0.0,-0.289,0.0),cen+vec3(0.0,-0.22,0.0),0.047,7.0,hit);
            vec3 strut = cen+vec3(0.719*side,0.19,0.0);
            hit = beamHit(eye,ray,strut,strut+vec3(0.0,0.73,0.0),0.027,7.0,hit);
            vec3 last = elbow+vec3(0.148*side,0.032,0.0);
            for (int u = 1; u <= 5; u++) {
                float ang = 0.314159*float(u);
                vec3 next = strut+vec3(-0.571*side*(1.0-sin(ang)),0.572*cos(ang),0.0);
                hit = beamHit(eye,ray,last,next,0.019,7.0,hit);
                last = next;
            }
        }
        vec3 point = palmCrown(side,wrapMod(bay,3.0));
        vec3 crown = vec3(side*point.x,point.y,bay*BAY_Z+point.z);
        bool palm = false;
        bool sockets = false;
        if (changed) {
            float halfStem = 0.5*(crown.y-0.51);
            palm = fixtureVisible(crown+vec3(0.11*side,-halfStem,0.0)-eye,vec3(0.33,halfStem+0.22,0.23),invRay,hit.x);
            sockets = palm && fixtureVisible(crown+vec3(0.08*side,-0.04,0.0)-eye,vec3(0.3,0.25,0.23),invRay,hit.x);
        } else {
            vec3 cp = eye+ray*((crown.z-eye.z)/rigDivide(ray.z));
            palm = abs(cp.x-crown.x) < 0.49+0.26*abs(ray.x)/max(abs(ray.z),0.00001) && cp.y < crown.y+0.22+0.26*abs(ray.y)/max(abs(ray.z),0.00001);
            sockets = abs(cp.x-crown.x) < 0.25+0.26*abs(ray.x)/max(abs(ray.z),0.00001) && cp.y > crown.y-0.38-0.26*abs(ray.y)/max(abs(ray.z),0.00001);
        }
        if (palm) {
            vec3 foot = crown+vec3(0.27*side,0.51-crown.y,0.053);
            hit = beamHit(eye,ray,foot,crown,0.091,4.0,hit);
            if (sockets) {
                // Old petiole bases radiate around the growing tip.
                for (int k = 0; k < 14; k++) {
                    float f = float(k);
                    float phase = f*2.399963+point.y;
                    float z = 0.032+0.21*f/14.0;
                    vec3 socket = crown+normalize(foot-crown)*z;
                    vec3 end = socket+vec3(0.141*cos(phase),0.16-z*0.43,0.141*sin(phase));
                    hit = beamHit(eye,ray,socket,end,0.026,4.0,hit);
                }
            }
        }
        vec3 pot = vec3(3.12*side,2.929,bay*BAY_Z+3.04);
        bool basket = false;
        if (changed) {
            basket = fixtureVisible(pot+vec3(0.065*side,0.488,0.0)-eye,vec3(0.271,0.70,0.184),invRay,hit.x);
        } else {
            vec3 pp = eye+ray*((pot.z-eye.z)/rigDivide(ray.z));
            basket = abs(pp.x*side-3.12) < 0.74 && abs(pp.y-3.33) < 1.133;
        }
        if (basket) {
            hit = beamHit(eye,ray,pot-vec3(0.0,0.184,0.0),pot,0.18,5.0,hit);
            for (int k = 0; k < 3; k++) {
                float phi = TAU*float(k)/3.0;
                vec3 basePoint = pot+vec3(0.17*cos(phi),-0.028,0.17*sin(phi));
                hit = beamHit(eye,ray,basePoint,pot+vec3(0.31*side,1.162,0.0),0.008,7.0,hit);
            }
        }
    }
    if (entry > 0.0) { hit.x += entry; }
    return hit;
}
vec3 castIron(vec3 p, vec3 n, float t, float gloss) {
    float spot = noise2Z(vec2(24.0*(p.y+0.38*p.x),p.z*(240.0/PERIOD_Z)),240.0);
    vec3 metal = mix(vec3(0.014,0.022,0.023),vec3(0.041,0.068,0.062),spot);
    return metal*1.31*(vec3(0.22,0.36,0.48)+0.72*lampLight(p,n,t))*(0.54+1.94*gloss);
}
// Integrate the open fraction across the projected footprint. The
// glass beyond the grating can stay visible through subpixel slots.
float slotRun(float x) {
    return floor(x)*0.214+min(0.214,fract(x));
}
float slotCover(float center, float width) {
    float a = center-0.5*width;
    return sat((slotRun(a+width)-slotRun(a))/width);
}

vec3 surfaceLight(vec3 eye, vec3 ray, vec4 hit, float t) {
    vec3 p = eye+ray*hit.x;
    if (hit.y < 0.5) {
        if (hit.w>0.5) { return shadeRearWall(p,hit.x); }
        return shadeEndWall(p,hit.x);
    }
    vec3 wallN = vec3(-sign(p.x),0.0,0.0);
    if (hit.y < 1.5) {
        float arc = p.y;
        vec3 n = wallN;
        if (hit.z > 0.5) {
            n = normalize(vec3(-p.x,4.1-p.y,0.0));
            arc = 4.1+5.05*atan(p.y-4.1,abs(p.x));
        }
        vec3 pane = shadeGlassAndMullions(p,ray,n,arc,p.z,t,hit.x);
        return pane;
    }
    if (hit.y < 2.5) {
        vec3 n = mix(wallN,vec3(0.0,-sign(ray.y),0.0),hit.z);
        float bead = bell(17.0*(fract(p.z*5.0)-0.41));
        return castIron(p,n,t,0.13+bead);
    }
    if (hit.y < 3.5) {
        float x = abs(p.x);
        float id = wrapMod(p.z,1.6);
        float post = min(id,1.6-id);
        float edge = min(post,min(p.y,0.598-p.y));
        if (hit.z > 0.5 && x > 1.743) {
            float moss = fbm4Z(vec2(12.0*x,p.z*(127.0/PERIOD_Z)),127.0);
            return vec3(0.021,0.053,0.014)*sq(moss)*(0.52+0.21*lampLight(p,vec3(0.0,1.0,0.0),t).r);
        }
        if (hit.z > 0.5 || edge < 0.042 || abs(p.y-0.435) < 0.016) {
            float bead = bell((edge-0.036)*182.0);
            return castIron(p,wallN,t,bead+0.43*hit.z);
        }
        vec2 tile = vec2(p.y*9.1,p.z*(40.0/PERIOD_Z));
        tile = tile+vec2(0.0,0.5*floor(tile.x));
        vec2 cell = abs(fract(tile)-vec2(0.5));
        float mortar = smoothstep(0.417,0.49,max(cell.x,cell.y));
        float rough = noise2Z(tile*9.0,360.0);
        float tone = hashCell(ivec2(vec2(floor(tile.x),wrapMod(floor(tile.y),40.0))));
        float stain = fbm4Z(vec2(p.y*6.2,p.z*(13.0/PERIOD_Z)),13.0);
        vec3 clay = mix(vec3(0.105,0.068,0.046),vec3(0.417,0.269,0.136),tone);
        vec3 wet = mix(clay,vec3(0.092,0.089,0.071),mortar)*(0.66+0.74*rough);
        wet = mix(wet,vec3(0.033,0.068,0.027)*rough,smoothstep(0.54,0.86,stain));
        return wet*(1.0-0.47*skyCover(p,t))*(vec3(0.379,0.481,0.51)+1.49*lampLight(p,wallN,t))*(1.0-0.41*smoothstep(0.31,0.57,p.y));
    }
    if (hit.y < 4.5) {
        vec2 uv = vec2(8.0*p.x,wrapMod(p.z,PERIOD_Z)*(74.0/PERIOD_Z));
        float grain = noise2Z(9.0*uv+vec2(2.0*p.y),666.0);
        float scar = hit.z*15.31+0.321*grain;
        float twist = uv.x*0.91-sign(p.x)*uv.y;
        vec2 scales = fract(vec2(scar+twist,scar-twist));
        float line = min(scales.x,scales.y);
        float recess = smoothstep(0.0,0.24,line);
        float bark = (0.157+0.94*recess+0.62*bell((line-0.787)*11.0))*(0.27+1.22*grain);
        vec3 husk = mix(vec3(0.076,0.042,0.019),vec3(0.225,0.137,0.077),sat(hit.z*0.91+grain*0.29));
        return husk*bark*(0.29+0.89*hit.w)*(vec3(0.19,0.25,0.324)+0.56*lampLight(p,wallN,t));
    }
    if (hit.y < 5.5) {
        float wicker = cos(hit.z*78.0+1.2*cos(p.z*(614.0*TAU/PERIOD_Z)));
        return vec3(0.081,0.037,0.012)*(0.71+0.37*wicker)*hit.w;
    }
    if (hit.y < 7.5) {
        return castIron(p,wallN,t,0.17+0.28*hit.w)+vec3(0.018,0.010,0.004)*sat(hit.w)*lanterns;
    }
    float flame = hit.z;
    vec3 pane = mix(vec3(0.59,0.287,0.089),vec3(4.1,2.39,0.974),sat(flame));
    return pane*(0.38+0.71*hit.w)*wick(floor(p.z/BAY_Z),t);
}
// A ripple changes direction at the wet slab. The negative-depth ray
// starts below the floor, reaching that same point after the direct leg.
vec3 architecture(vec3 eye, vec3 ray, vec4 hit, float t) {
    vec3 behind = surfaceLight(eye,ray,hit,t);
    if (abs(ray.y)<=0.0001) { return behind; }
    if (!rigChanged() && (hit.y<0.5 || hit.y>=1.5 || ray.y<0.0 || eye.y+ray.y*hit.x<=4.06)) { return behind; }
    float deck = (4.06-eye.y)/ray.y;
    if (deck<=0.0 || deck>=hit.x) { return behind; }
    vec3 q = eye+ray*deck;
    if (abs(q.x)<3.386) { return behind; }
    vec2 rates = vec2(8.0,21.0/BAY_Z);
    vec2 cell = vec2(q.x,wrapMod(q.z,BAY_Z))*rates+vec2(0.107);
    float footprint = deck*rigFov()/(0.914*min(resolution.y,1.24*resolution.x));
    vec2 reach = ray.xz/ray.y;
    vec2 size = rates*footprint*vec2(sqrt(1.0+sq(reach.x)),sqrt(1.0+sq(reach.y)));
    float openArea = slotCover(cell.x,max(0.02,size.x))*slotCover(cell.y,max(0.02,size.y));
    vec3 grate = castIron(q,vec3(0.0,-sign(ray.y),0.0),t,0.11);
    return mix(grate,behind,openArea);
}

vec3 mirrorStart(vec3 eye, vec3 ray, vec3 p, vec3 bounce, float floorT) {
    vec3 original = vec3(eye.x,-eye.y,eye.z);
    if (!rigChanged()) { return original; }
    vec3 projected = p-bounce*floorT;
    float span = length(projected-original);
    float amount = vistaMotion()*min(1.0,0.119/max(0.000001,span));
    return mix(original,projected,amount);
}

vec3 floorBounce(vec3 p, vec3 ray, float t) {
    vec2 wobble = vec2(0.11*cos(t),0.19*sin(t));
    float basin = fbm4Z(vec2(2.41*p.x,p.z*(24.0/PERIOD_Z)),24.0);
    float grain = noise2Z(vec2(11.0*p.x,p.z*(105.0/PERIOD_Z))+wobble,105.0);
    float strike = noise2Z(vec2(28.0*p.x,p.z*(251.0/PERIOD_Z))-wobble,251.0);
    float ripple = 0.0039+(0.041+0.009*rain)*smoothstep(0.39,0.72,basin);
    ripple *= 1.0-smoothstep(1.39,1.62,abs(p.x));
    vec2 slope = vec2(grain+0.41*strike-0.705,strike+0.44*grain-0.72)*ripple;
    // Irregular slab fall and bevels interrupt the reflection in the
    // joints. A standing film masks the tilt of the stone beneath.
    if (abs(p.x) < 0.86) {
        float rowZ = wrapMod(p.z,PERIOD_Z)*(11.0/PERIOD_Z);
        vec2 slab = vec2(1.45*p.x+0.35*floor(rowZ),rowZ);
        vec2 f = fract(slab)-vec2(0.5);
        vec2 edge = vec2(bell(52.0*(abs(f.x)-0.453)),bell(52.0*(abs(f.y)-0.453)));
        vec2 tilt = vec2(hashCell(ivec2(floor(slab))),hashCell(ivec2(floor(slab)+vec2(17.0,93.0))))-vec2(0.5);
        slope += (0.042*tilt+0.137*f*edge)*smoothstep(0.29,0.615,basin);
    }
    vec3 bounce = normalize(vec3(ray.x+slope.x,max(-0.58*ray.y,-ray.y+slope.y),ray.z));
    if (!rigChanged()) { return bounce; }
    vec3 flatRay = vec3(ray.x,-ray.y,ray.z);
    float floorT = camera(t).y/max(0.000001,-ray.y);
    float shift = length(bounce-flatRay)*floorT;
    float limit = min(1.0,0.118/max(0.000001,shift));
    return normalize(mix(bounce,flatRay,vistaMotion()*(1.0-limit)));
}

// The wet paving uses the same shell and lamps seen from below.
// A negative distance distinguishes the mirror from the direct path.
vec4 housing(vec3 eye, vec3 ray, float t) {
    float floorT = eye.y/max(0.000001,-ray.y);
    vec3 p = eye+ray*floorT;
    vec3 start = eye;
    vec3 dir = ray;
    float branch = 1.0;
    float phaseZ = PERIOD_Z*fract(time);
    if (ray.y < -0.000001 && p.z > END_BACK+phaseZ && p.z < END_Z+phaseZ && abs(p.x)<1.62) {
        dir = floorBounce(p,ray,t);
        start = mirrorStart(eye,ray,p,dir,floorT);
        branch = -1.0;
    }
    vec4 hit = fixtures(start,dir,enclosure(start,dir));
    return vec4(architecture(start,dir,hit,t),branch*hit.x);
}
vec4 draw(vec2 uv) {
    float t = TAU*fract(time);
    vec3 eye = camera(t);
    vec3 ray = viewRay(uv,t);
    return housing(eye,ray,t);
}

void main() { fragColor = draw(v_texCoord); }
