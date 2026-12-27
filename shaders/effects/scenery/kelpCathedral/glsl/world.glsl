#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float surge;
uniform float altitude;
uniform float sunrays;
uniform float kelpGlow;
uniform float clarity;
uniform float school;
uniform float plankton;
uniform sampler2D waveTex;
uniform sampler2D fluxTex;
uniform sampler2D reefTex;
uniform sampler2D shaftTex;
uniform sampler2D cellTex;
uniform sampler2D poseTex;
uniform sampler2D tileTex;
uniform sampler2D rootsTex;
uniform sampler2D nodeTex;
uniform sampler2D waterTex;
uniform sampler2D weaveTex;
uniform sampler2D shadowTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
const float SURF_Y = 9.4;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(
        mix(hash21(ivec2(i)), hash21(ivec2(i + vec2(1.0, 0.0))), u.x),
        mix(hash21(ivec2(i + vec2(0.0, 1.0))), hash21(ivec2(i + vec2(1.0, 1.0))), u.x),
        u.y
    );
}

// Seamless integer-periodic Y noise
float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(ivec2(vec2(i.x, y0))), hash21(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hash21(ivec2(vec2(i.x, y1))), hash21(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

float phase() { return TAU*fract(time); }
float shiftZ() { return PERIOD_Z*fract(travel); }
float reefCenterX(float z) {
    float a = z*0.2617993878;
    return 0.67*sin(a)-0.391*cos(2.0*a+0.5)+0.11*sin(3.0*a);
}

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

vec3 shotEye() {
    float t = phase();
    float yaw = (surge-0.5)*0.91+0.139*sin(t);
    float lift = 2.769+(altitude-0.5)*1.13+0.17*cos(t);
    return vec3(0.761*reefCenterX(shiftZ())+yaw,lift,0.0);
}
float diveZ(float z) {
    return z/sqrt(1.0+(z/24.0)*(z/24.0));
}

// Follow the winding channel. Keep unit travel near the authored camera
// and approach each bank, the rock floor and the surface continuously.
vec3 camera() {
    vec3 eye = shotEye();
    if (!rigChanged()) { return eye; }
    vec3 offset = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0);
    eye.z = diveZ(offset.z);
    float bend = reefCenterX(shiftZ()+eye.z);
    eye.x += 0.761*(bend-reefCenterX(shiftZ()));
    float width = 1.62-sign(offset.x)*(eye.x-bend);
    float strafe = offset.x/width;
    eye.x += offset.x/sqrt(1.0+strafe*strafe);

    // The envelope bounds the bilinear reef in the channel, including
    // the near ray interval. Rise gently as the shingle banks steepen.
    float bank = abs(eye.x-bend);
    float low = 1.35+1.10*smoothstep(0.20,3.03,bank);
    eye.y += 1.03*smoothstep(0.90,3.13,bank);
    float room = eye.y-low;
    if (offset.y>0.0) { room = 7.67-eye.y; }
    float lift = offset.y/room;
    eye.y += offset.y/sqrt(1.0+lift*lift);
    return eye;
}
vec3 viewRay(vec2 uv) {
    vec3 eye = shotEye();
    float t = phase();
    vec2 q = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.21);
    if (rigChanged()) { q *= rigFov(); }
    float a = 0.041*cos(2.0*t+0.37);
    q = q*cos(a)+vec2(-q.y,q.x)*sin(a);
    vec3 aim = vec3(reefCenterX(shiftZ()+9.71),3.01+0.17*sin(t),11.71);
    vec3 dir = normalize(aim-eye);
    vec3 lateral = normalize(cross(vec3(0.0,1.0,0.0),dir));
    vec3 axis = normalize(dir*0.821+lateral*q.x+cross(dir,lateral)*q.y);
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec4 waveLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(waveTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(waveTex,a,0),texelFetch(waveTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(waveTex,a+ivec2(0,1),0),texelFetch(waveTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

vec4 fluxLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(fluxTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(fluxTex,a,0),texelFetch(fluxTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(fluxTex,a+ivec2(0,1),0),texelFetch(fluxTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
vec3 airSun() { return normalize(vec3(-0.263,0.638,0.925)); }
vec3 sunlight() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75); }
vec2 slopeSun() { return sunlight().xz/sunlight().y; }
vec2 sunChart(vec3 p) {
    return p.xz+(SURF_Y-p.y)*slopeSun()+vec2(0.0,shiftZ());
}
vec2 seaUV(vec2 p) {
    return (fract(p/vec2(6.0,9.0))*vec2(384.0,576.0)+vec2(1.0))/vec2(386.0,578.0);
}

vec4 waveAt(vec2 p) { return waveLinear(seaUV(p)); }

float causticAt(vec2 p, float depth) {
    vec2 uv = (fract(p/vec2(6.0,9.0))*vec2(144.0,216.0)+vec2(1.0))/vec2(146.0,218.0);
    vec2 flux = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.29,3.227,depth));
}

vec4 attenuation(vec2 p) {
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(shadowTex,a,0),texelFetch(shadowTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(shadowTex,a+ivec2(0,1),0),texelFetch(shadowTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}
float transmission(vec3 p) {
    vec2 footprint = sunChart(p);
    vec2 q = vec2(clamp(16.0*footprint.x+143.5,0.0,286.99),384.0*fract(footprint.y/24.0)+0.5);
    vec4 v = attenuation(q);
    vec4 w = max(vec4(0.0),vec4(1.0)-abs(vec4(0.0,1.0,2.0,3.0)-vec4(max(0.0,p.y*0.411))));
    return exp(-1.31*dot(v,w));
}
float evalCausticScalarAt(vec2 uW, float focusD) {
    return sat((causticAt(uW*0.375,focusD)-0.664)*0.419);
}
vec3 evalJacobianCaustics(vec3 p, float zScroll, float t) {
    float depth = 9.4-p.y;
    vec2 at = (p.xz+vec2(0.0,zScroll)+depth*slopeSun())*0.375;
    float power = causticAt(at,0.375*depth);
    float spot = max(0.0,power-0.579);
    return vec3(0.899,1.0,0.919)*spot/(1.0+0.416*spot);
}
vec2 bedUV(vec2 p, float scroll) {
    return vec2(167.5,0.5)+21.0*(p+vec2(0.0,scroll));
}
ivec2 bedCell(vec2 lower) {
    vec2 extent = vec2(336.0,504.0);
    return ivec2(lower-extent*floor(lower/extent));
}
float evalReefHeight(vec2 p, float scroll) {
    vec2 q = bedUV(p,scroll);
    vec2 f = fract(q);
    vec4 s = texelFetch(cellTex,bedCell(floor(q)),0);
    return mix(mix(s.x,s.y,f.x),mix(s.z,s.w,f.x),f.y);
}
vec4 reefAt(vec2 p, float scroll) {
    vec2 q = bedUV(p,scroll);
    vec2 f = fract(q);
    ivec2 a = bedCell(floor(q));
    ivec2 b = ivec2((a.x+1)%336,a.y+1);
    vec4 nearRow = mix(texelFetch(reefTex,a,0),texelFetch(reefTex,ivec2(b.x,a.y),0),f.x);
    vec4 farRow = mix(texelFetch(reefTex,ivec2(a.x,b.y),0),texelFetch(reefTex,b,0),f.x);
    return mix(nearRow,farRow,f.y);
}
// Periodic volume noise follows inclined strata through the entire
// outcrop, so that encrustations don't stretch down its steep faces.
float rockGrain(vec3 p, float hz) {
    vec3 s = p*hz;
    vec3 i = floor(s);
    float z0 = wrapMod(i.z,24.0*hz);
    float z1 = wrapMod(i.z+1.0,24.0*hz);
    vec2 skew = vec2(107.0,191.0);
    return mix(noise2(s.xy+skew*z0),noise2(s.xy+skew*z1),smoothstep(0.0,1.0,s.z-i.z));
}
vec3 shadeReef(vec3 p, vec3 ray, float zScroll, float t, vec3 rock) {
    vec4 a = reefAt(p.xz, zScroll);
    vec2 e = vec2(0.041, 0.0);
    float x = evalReefHeight(p.xz - e, zScroll) - evalReefHeight(p.xz + e, zScroll);
    float z = evalReefHeight(p.xz - e.yx, zScroll) - evalReefHeight(p.xz + e.yx, zScroll);
    vec3 n = normalize(vec3(x, 0.082, z));
    float ledge = step(0.1,dot(rock,rock));
    n = mix(n,rock,ledge);
    float h = p.z + zScroll;
    vec3 soil = vec3(p.x,p.y,h);
    float pebble = rockGrain(soil,4.5);
    float ridge = rockGrain(soil,2.75);
    soil += (pebble-0.5)*vec3(0.107,0.131,0.19)+vec3(0.091*(ridge-0.5));
    float pebbles = rockGrain(soil,7.0);
    float ridges = rockGrain(soil,15.25);
    float barnacle = rockGrain(soil,22.5);
    float silt = rockGrain(soil,91.0);
    float pores = rockGrain(soil,47.0);
    float crust = smoothstep(0.54, 0.78, 0.68 * barnacle + 0.34 * silt);
    n = normalize(n+vec3(0.91*pebbles-0.455,0.71*ridges-0.355,0.91*barnacle-0.455));
    n = normalize(n + vec3(0.42 * (pores - 0.5), 0.58 * crust, 0.44 * (a.w - 0.5)));
    float bank = smoothstep(0.65, 2.05, abs(p.x - reefCenterX(h)) + 0.35 * a.y);
    n = normalize(mix(vec3(0.0, 1.0, 0.0), n, 0.55 + 0.45 * bank));

    vec3 troughRock = vec3(0.043,0.047,0.041) * (0.68 + 0.48 * silt);
    vec3 slate = mix(vec3(0.014, 0.024, 0.030), vec3(0.088, 0.058, 0.046), sat(a.y));
    float turf = smoothstep(0.36, 0.74, a.w * 0.48 + 0.52 * barnacle) * smoothstep(0.08, 0.75, n.y);
    vec3 turfCol = mix(vec3(0.038, 0.056, 0.014), vec3(0.171,0.191,0.059), silt);
    slate = mix(slate, turfCol, turf * 0.84);
    slate += vec3(0.191,0.097,0.113) * crust * (0.45 + 0.55 * bank);
    float lichen = 0.39*pebbles+0.61*rockGrain(soil,11.5);
    float fleck = rockGrain(soil,58.0);
    float red = smoothstep(0.539,0.701,0.59*lichen+0.41*fleck);
    slate *= 0.63+0.51*lichen;
    slate += vec3(0.211,0.067,0.041)*red*crust;
    vec3 color = mix(troughRock, slate, bank);

    float grain = 0.24 + 0.92 * silt + 0.36 * pores;
    float occlusion = (1.0 - 0.68 * (1.0 - a.z) * (0.35 + 0.65 * bank)) * (0.58 + 0.42 * sat(n.y));
    float sr = 0.46 + 1.05 * sunrays;
    vec3 light = sunlight();
    float nl = sat(dot(n, light));
    float sky = 0.28 + 0.72 * sat(n.y);
    float clear = smoothstep(-0.34, 0.24, p.y + 0.61 * light.y - evalReefHeight(p.xz + 0.61 * light.xz, zScroll));
    vec3 caust = evalJacobianCaustics(p, zScroll, t) * (0.48 + 0.52 * barnacle);
    float depthFade = exp(-max(0.0, p.z) * 0.055);
    float vis = transmission(p);
    float beam = (0.39+1.71*vis)*sr * (0.20 + 0.80 * clear) * (0.24 * sky + 0.76 * nl);
    vec3 illum = vec3(0.153,0.207,0.231) * (0.44 + sky) + beam * (vec3(0.16, 0.22, 0.18) + caust * vec3(0.591,0.793,0.613) * depthFade);
    // Feeding marks, encrusting algae and the pearly rim of a colony.
    float mat = 0.63*ridge+0.37*pebble;
    float edge = 0.69*mat+0.23*barnacle+0.079*silt;
    float bloom = smoothstep(0.55,0.71,edge);
    float circles = exp(-sq((edge-0.611)*71.3));
    color = mix(color,vec3(0.181,0.067,0.079)*(0.23+0.91*pores),bloom*bank);
    color += vec3(0.31,0.31,0.163)*circles*bank*(0.23+0.37*silt);
    float detail = 0.391+0.97*barnacle+0.31*sq(silt);
    color *= detail;
    float bounce = sat(0.17-0.49*n.z+0.47*n.y);
    illum += vec3(0.161,0.29,0.267)*bounce*(0.41+0.79*sat(a.y));
    float crevice = sat(0.5+(p.y-evalReefHeight(p.xz+0.21*n.xz,zScroll))*2.3);
    float life = smoothstep(0.37,0.67,0.61*lichen+0.391*fleck+0.11*n.y);
    vec3 grass = vec3(0.081,0.111,0.031)*sq(fleck);
    color = mix(color,grass,0.39*life*bank);
    illum += vec3(0.31,0.33,0.291)*vis*crevice*sq(sky);
    float contact = smoothstep(-0.04,0.33,p.y-a.x);
    float mineral = pebble;
    float mantle = smoothstep(0.43,0.73,0.391*mineral+0.471*lichen+0.211*fleck);
    float seam = exp(-sq((0.37+0.18*pores-mineral)*69.0));
    color *= (0.37+0.93*mineral)*(1.0-0.49*seam);
    color += vec3(0.193,0.031,0.051)*mantle*crust;
    occlusion *= (0.31+0.69*max(bank,ledge))*(1.0-ledge*0.77*(1.0-contact));
    float growth = smoothstep(0.461,0.69,0.37*pebbles+0.31*ridges+0.21*pores+0.191*barnacle+0.057*n.y);
    vec3 scrub = vec3(0.151,0.141,0.029)*(0.19+1.31*fleck);
    color = mix(color,scrub,0.59*growth*bank);
    illum += vec3(0.537,0.451,0.217)*sat(sky)*nl*growth*bank*min(1.0,vis+0.19);
    illum *= 0.491+0.707*sq(sky);
    float dark = smoothstep(0.277,0.771,0.57*pebbles+0.431*ridge);
    float surface = 0.471*pebbles+0.17*ridges+0.269*barnacle+0.09*pores;
    color *= 0.431+1.59*sq(sat(surface));
    color += vec3(0.039,0.017,0.021)*dark*sq(fleck);
    float glint = pow(sat(dot(reflect(ray, n), light)), 22.0);
    return color * illum * grain * occlusion + vec3(0.061,0.107,0.091) * glint * pores * beam * 0.65;
}

vec2 seascapeCapillaryGrad(vec2 xzW, float t) {
    vec2 g = vec2(0.0);
    vec2 k1 = vec2(3.7, 4.4505896);
    g += k1 * (cos(dot(k1, xzW) - 2.0 * t + 0.4) * (0.044 / 5.78756));
    vec2 k2 = vec2(-5.3, 6.0213859);
    g += k2 * (cos(dot(k2, xzW) + 3.0 * t + 1.3) * (0.036 / 8.02166));
    vec2 k3 = vec2(8.1, -7.5921822);
    g += k3 * (cos(dot(k3, xzW) - 4.0 * t + 2.5) * (0.028 / 11.10186));
    vec2 k4 = vec2(-11.2, -9.6865773);
    g += k4 * (cos(dot(k4, xzW) + 5.0 * t + 0.9) * (0.022 / 14.80776));
    return g;
}

vec3 seascape(vec3 eye, vec3 ray, float t, float zScroll, float st) {
    float sr = 0.52 + 0.82 * sat(sunrays);
    float clar = sat(clarity);

    vec3 deepCol = mix(vec3(0.003, 0.028, 0.048), vec3(0.007, 0.056, 0.084), clar);
    vec3 midCol = mix(vec3(0.016, 0.145, 0.195), vec3(0.036, 0.265, 0.315), clar);
    vec3 zenCol = vec3(0.105, 0.42, 0.49) * sr;
    vec3 col = mix(deepCol, midCol, smoothstep(-0.32, 0.14, ray.y));
    col = mix(col, zenCol, smoothstep(0.10, 0.68, ray.y));

    if (!rigChanged()) {
        if (st < 53.5) {
            vec3 sp = eye + ray * st;
            vec2 xzW = vec2(sp.x, sp.z + zScroll);
            vec3 hg = waveAt(xzW * 0.375).xyz;
            vec3 hgCap = waveAt(1.125 * xzW + vec2(0.41, 0.0)).xyz * 0.32;
            float microX = (noise2Z(vec2(sp.x * 8.5 - 0.3 * sin(t), xzW.y * 8.0), 192.0) - 0.5) * 0.30;
            float microZ = (noise2Z(vec2(sp.x * 8.5 + 0.3 * cos(t), xzW.y * 8.0), 192.0) - 0.5) * 0.30;
            vec3 nUp = normalize(vec3(-(hg.y * 1.08 + hgCap.y * 0.58 + microX), 1.0, -(hg.z * 1.08 + hgCap.z * 0.58 + microZ)));
            vec3 nUnder = -nUp;

            float eta = 1.3333;
            float cosI = sat(dot(-ray, nUnder));
            float c2 = 1.0 - eta * eta * max(0.0, 1.0 - cosI * cosI);
            vec3 sAir = airSun();

            vec3 reflRay = reflect(ray, nUnder);
            float kelpRefl = smoothstep(0.24, 0.76, noise2Z(vec2(sp.x * 1.0, xzW.y * 1.0), 24.0));
            float surfCaust = evalCausticScalarAt(xzW + reflRay.xz * 1.8, 2.0);
            vec3 tirBase = mix(vec3(0.005, 0.056, 0.092), vec3(0.036, 0.245, 0.295), sat(0.26 + 0.74 * sat(-reflRay.y)));
            tirBase = mix(tirBase, vec3(0.042, 0.145, 0.068), kelpRefl * 0.58 * (1.0 - smoothstep(0.18, 0.62, cosI)));
            float waveRelief = sat(dot(nUp, normalize(vec3(-0.32, 0.58, 0.74))));
            float silverCrest = pow(max(0.0001, waveRelief), 4.2) * (0.42 + 0.58 * surfCaust);
            tirBase += vec3(0.48, 0.84, 0.86) * silverCrest * 0.96 * sr + vec3(0.04, 0.24, 0.28) * surfCaust * 0.22 * sr;

            float cosT = sqrt(max(0.0, c2));
            vec3 airRay = normalize(eta * ray + (eta * cosI - cosT) * nUnder);
            float snellTrans = smoothstep(0.0, 0.11, c2) * (1.0 - pow(max(0.0001, 1.0 - cosT), 4.2));

            // Soft rippled sunlit Snell window (compressed peak eliminates clipped white blotch).
            float sunAlign = sat(dot(airRay, sAir));
            vec3 skyDome = mix(vec3(0.075, 0.38, 0.52), vec3(0.32, 0.78, 0.88), smoothstep(0.05, 0.82, airRay.y));
            float sunHalo = pow(max(0.0001, sunAlign), 8.0) * 0.88 + pow(max(0.0001, sunAlign), 42.0) * 1.85;
            float rippleMod = 0.68 + 0.32 * surfCaust;
            vec3 skyCol = (skyDome + vec3(1.06, 1.10, 0.98) * sunHalo * rippleMod) * (sr / (1.0 + 0.58 * sunHalo));
            float crestGlint = pow(max(0.0001, sat(dot(reflect(-sAir, nUp), -ray))), 38.0) * 0.68 * sr;

            vec3 surfCol = mix(tirBase, skyCol, sat(snellTrans)) + vec3(0.76, 0.92, 0.93) * crestGlint * 0.42;
            float distAtten = exp(-max(0.0, st - 5.0) * mix(0.042, 0.022, clar));
            float angleFade = smoothstep(0.022, 0.12, ray.y);
            col = mix(col, surfCol, sat(distAtten * angleFade));
        }
        return col;
    }

    float hitT = st;
    float hasHit = 0.0;
    if (hitT < 59.5) {
        hasHit = 1.0;
    } else if (ray.y > 0.012 && eye.y < SURF_Y) {
        hitT = (SURF_Y - eye.y) / ray.y;
        if (hitT < 59.5) { hasHit = 1.0; }
    }

    if (hasHit > 0.5) {
        vec3 sp = eye + ray * hitT;
        vec2 xzW = vec2(sp.x, sp.z + zScroll);
        vec3 hg = waveAt(xzW * 0.375).xyz;
        vec3 hgCap = waveAt(1.125 * xzW + vec2(0.41, 0.0)).xyz * 0.32;
        vec2 capGrad = seascapeCapillaryGrad(xzW, t);
        vec3 nUp = normalize(vec3(-(hg.y * 1.08 + hgCap.y * 0.58 + capGrad.x), 1.0, -(hg.z * 1.08 + hgCap.z * 0.58 + capGrad.y)));
        vec3 nUnder = -nUp;

        float eta = 1.3333;
        float cosI = sat(dot(-ray, nUnder));
        float c2 = 1.0 - eta * eta * max(0.0, 1.0 - cosI * cosI);
        vec3 sAir = airSun();

        vec3 reflRay = reflect(ray, nUnder);
        float kelpBase = 0.62 * noise2Z(xzW * 0.75, 18.0) + 0.38 * noise2Z(xzW * 1.5 + vec2(3.1, 1.7), 36.0);
        float kelpRefl = smoothstep(0.26, 0.74, kelpBase);
        float surfCaust = evalCausticScalarAt(xzW + reflRay.xz * 1.8, 2.0);
        vec3 tirBase = mix(vec3(0.006, 0.062, 0.098), vec3(0.042, 0.262, 0.312), sat(0.28 + 0.72 * sat(-reflRay.y)));
        tirBase = mix(tirBase, vec3(0.046, 0.152, 0.072), kelpRefl * 0.54 * (1.0 - smoothstep(0.18, 0.62, cosI)));
        float waveRelief = sat(dot(nUp, normalize(vec3(-0.32, 0.58, 0.74))));
        float silverCrest = pow(max(0.0001, waveRelief), 4.2) * (0.42 + 0.58 * surfCaust);
        float backRelief = sat(dot(nUp, normalize(vec3(0.26, 0.66, -0.70))));
        float backCrest = pow(max(0.0001, backRelief), 3.8) * (0.36 + 0.64 * surfCaust);
        tirBase += vec3(0.48, 0.84, 0.86) * silverCrest * 0.96 * sr;
        tirBase += vec3(0.24, 0.54, 0.58) * backCrest * 0.52 * sr;
        tirBase += vec3(0.04, 0.24, 0.28) * surfCaust * 0.24 * sr;

        float cosT = sqrt(max(0.0, c2));
        vec3 airRay = normalize(eta * ray + (eta * cosI - cosT) * nUnder);
        float snellTrans = smoothstep(0.0, 0.11, c2) * (1.0 - pow(max(0.0001, 1.0 - cosT), 4.2));
        float snellRing = smoothstep(0.0, 0.10, c2) * (1.0 - smoothstep(0.10, 0.36, c2));

        float sunAlign = sat(dot(airRay, sAir));
        vec2 cDome = airRay.xz / (max(airRay.y, 0.0) + 0.36);
        float cloud1 = noise2(cDome * 1.25 + vec2(0.12 * sin(t), 0.09 * cos(t)));
        vec2 cRot = vec2(0.8 * cDome.x - 0.6 * cDome.y, 0.6 * cDome.x + 0.8 * cDome.y);
        float cloud2 = noise2(cRot * 2.65 + vec2(-0.08 * cos(t), 0.11 * sin(t)));
        float cloud = smoothstep(0.42, 0.80, 0.64 * cloud1 + 0.36 * cloud2) * smoothstep(0.06, 0.38, airRay.y);

        vec3 skyHorizon = vec3(0.19, 0.56, 0.68);
        vec3 skyZenith = vec3(0.065, 0.28, 0.52);
        vec3 skyDome = mix(skyHorizon, skyZenith, smoothstep(0.12, 0.88, airRay.y));
        skyDome = mix(skyDome, vec3(0.56, 0.72, 0.78), cloud * 0.42);
        float slopeLens = 0.78 + 0.34 * surfCaust + 0.20 * sat(hg.y * 0.9 + hg.z * 0.9 + 0.45);
        float sunHalo = pow(max(0.0001, sunAlign), 8.0) * 0.88 + pow(max(0.0001, sunAlign), 42.0) * 1.85;
        float rippleMod = 0.68 + 0.32 * surfCaust;
        vec3 skyCol = (skyDome * slopeLens + vec3(1.06, 1.10, 0.98) * sunHalo * rippleMod) * (sr / (1.0 + 0.58 * sunHalo));
        float crestGlint = pow(max(0.0001, sat(dot(reflect(-sAir, nUp), -ray))), 38.0) * 0.68 * sr;

        vec3 surfCol = mix(tirBase, skyCol, sat(snellTrans));
        surfCol += vec3(0.18, 0.42, 0.46) * snellRing * (0.55 + 0.45 * surfCaust) * sr;
        surfCol += vec3(0.76, 0.92, 0.93) * crestGlint * 0.42;
        float distAtten = exp(-max(0.0, hitT - 5.0) * mix(0.042, 0.022, clar));
        float farFade = 1.0 - smoothstep(44.0, 59.0, hitT);
        float angleFade = smoothstep(0.015, 0.11, ray.y);
        col = mix(col, surfCol, sat(distAtten * farFade * angleFade));
    }
    return col;
}
vec3 canopy(vec3 p, vec3 ray, vec4 hit) {
    int id = int(hit.w);
    vec4 a = texelFetch(nodeTex,ivec2(id,0),0);
    vec4 b = texelFetch(nodeTex,ivec2(id,1),0);
    vec4 x = texelFetch(nodeTex,ivec2(id,2),0);
    vec4 y = texelFetch(nodeTex,ivec2(id,3),0);
    // Keep the stem and gas bladder in the same period as the blade hit.
    if (ray.z<0.0) {
        float period = 24.0*floor((p.z-a.z)/24.0+0.5);
        a.z += period;
        b.z += period;
    }
    float u = hit.y;
    float side = hit.z;
    float t = phase();
    float kg = 0.39+1.111*kelpGlow;
    float sr = 0.5+0.85*sunrays;
    float rise = smoothstep(0.39,8.37,p.y);
    vec3 light = sunlight();
    vec3 caust = evalJacobianCaustics(p,shiftZ(),t);
    if (side>1.5) {
        vec3 n = normalize(p-mix(a.xyz,b.xyz,u)+vec3(0.00001));
        vec3 color = vec3(0.051,0.039,0.009);
        if (side>2.5) {
            vec3 center = a.xyz+a.w*vec3(x.x*0.037,0.031,x.y*0.037);
            n = normalize((p-center)*vec3(1.0,0.411,1.0)+vec3(0.00001));
            color = vec3(0.39,0.249,0.019)*kg;
        }
        float edge = pow(1.0-sat(-dot(n,ray)),3.0);
        float reflection = pow(sat(dot(reflect(ray,n),light)),41.0);
        return color*(0.23+0.77*rise)*(0.103+1.17*sat(dot(light,n))+edge+0.29*caust.x)+vec3(0.91,0.83,0.57)*reflection;
    }
    vec3 along = normalize(vec3(x.x*x.z,y.x-2.0*y.y*u,x.y*x.z));
    vec3 across = normalize(vec3(-x.y,x.w,x.x));
    float ripple = 31.73*u+4.1*side+53.11*y.w+1.31*sin(2.0*t+u*6.17);
    float corrugation = 0.5+0.5*sin(ripple);
    vec3 n = normalize(cross(along,across));
    float g = sin(11.271*side+3.17*u);
    n = normalize(n+along*(0.39*cos(ripple)+0.19*g)+across*(0.59*side+0.31*g));
    n *= 1.0-2.0*step(0.0,dot(ray,n));
    float l = sat(dot(n,light));
    float through = sat(0.37-0.71*dot(n,light));
    float rib = exp(-sq(side*8.91));
    float speck = noise2(vec2(u*23.71+71.17*y.w,side*9.71));
    float lipid = noise2(vec2(u*107.0,side*29.0+53.0*y.w));
    float veins = pow(sat(0.5+0.5*cos(0.37*abs(side)-271.0*u+5.7*abs(side))),4.0);
    float visibility = transmission(p+0.141*light);
    float gap = sat(0.21+0.61*y.w+0.19*sin(0.91*p.y+17.0*y.w));
    gap *= 0.093+0.91*visibility;
    vec3 core = mix(vec3(0.007,0.017,0.005),vec3(0.081,0.067,0.009)*kg,sat(0.19+0.23*corrugation+0.41*l+0.31*rise));
    float back = (0.231+0.769*rise)*(0.39*abs(side)+0.71*through)*(0.49+0.51*corrugation);
    vec3 c = mix(core,vec3(0.631,0.493,0.063)*kg*sr,sat(back));
    c += vec3(0.157,0.17,0.11)*caust*(0.29+0.31*l)*sr;
    c *= (0.37+0.63*speck+0.39*lipid+0.11*veins)*(1.0-0.61*rib);
    c *= mix(vec3(0.017,0.041,0.021),vec3(1.17,1.049,0.831),gap);
    float glint = pow(sat(dot(reflect(ray,n),light)),28.0);
    c += vec3(0.11,0.109,0.067)*glint*(0.17+0.83*visibility)*(0.31+0.69*speck);
    float dew = smoothstep(0.79,0.937,lipid)*smoothstep(0.57,0.87,speck);
    float scatter = sat(0.19+0.81*abs(side));
    float sunward = sat(dot(-n,light));
    c += vec3(1.13,0.917,0.31)*(0.041*sq(scatter)*through+0.27*dew)*(0.19+visibility)*sr;
    c += vec3(0.29,0.217,0.061)*kg*visibility*sq(sunward)*rise;
    float line = hash21(ivec2(vec2(floor(hit.w/48.0),139.0)));
    c *= (0.631+0.411*line)*(0.81+0.41*sq(abs(side)))+0.41*sq(visibility)*rise;
    float amber = sq(sat(0.53+0.39*through+0.23*corrugation));
    c += vec3(0.071,0.051,0.0071)*amber*visibility*kg*sq(abs(side));
    float trim = smoothstep(0.87,0.991,abs(side));
    c += trim*vec3(0.091,0.059,0.011)*sat(visibility+rise)*through;
    if (id>=1920) { c *= vec3(2.71,2.31,1.371); }
    float pore = noise2(vec2(201.0*u+13.0*side,93.0*side+7.13*y.w));
    c *= 0.57+0.57*pore+0.27*sq(lipid);
    float wax = smoothstep(0.73,0.91,0.511*lipid+0.51*pore);
    c += vec3(0.37,0.35,0.29)*wax*(0.33+0.67*visibility)*rise;
    c += vec3(0.17,0.129,0.037)*sat(0.23+0.79*visibility)*sq(l)*kg*lipid;
    return c;
}
int firstBit(uint mask) {
    return int(floatBitsToUint(float(mask&(~mask+1u)))>>23u)-127;
}
ivec2 tileAt(vec3 ray) {
    if (rigChanged()) {
        vec2 slope = ray.xy/(abs(ray.xy)+vec2(max(0.0000001,abs(ray.z))));
        ivec2 tile = clamp(ivec2((slope+vec2(1.0))*vec2(24.0,36.0)),ivec2(0),ivec2(47,71));
        if (ray.z<0.0) { tile.x += 48; }
        return tile;
    }
    vec2 q = ray.xy/(abs(ray.xy)+vec2(max(0.0000001,ray.z)));
    return clamp(ivec2((q+vec2(1.0))*vec2(48.0,36.0)),ivec2(0),ivec2(95,71));
}
// Pack a fish's local frame and the ray in the same units as the body.
vec3 localFish(vec3 p, vec3 forward, vec3 up, vec3 side) {
    return vec3(dot(p,forward),dot(p,up),dot(p,side));
}
vec4 shoal(vec3 eye, vec3 ray, vec4 src) {
    bool around = rigChanged();
    if (school<=0.0 || (!around && src.w<3.31)) { return src; }
    float span = PERIOD_Z;
    if (ray.z<0.0) { span = -span; }
    vec4 tile = texelFetch(tileTex,tileAt(ray),0);
    vec4 nearest = src;
    vec3 light = sunlight();
    for (int k = 0; k<4; k++) {
        uint word = uint(tile[k]);
        for (int j = 0; j<24; j++) {
            if (word==0u) { break; }
            int index = k*24+firstBit(word);
            word = word&(word-1u);
            float id = float(index);
            vec4 fish = texelFetch(poseTex,ivec2(index,0),0);
            if (around) { fish.z -= span*floor((fish.z-eye.z)/span+3.3/PERIOD_Z); }
            vec3 q = (eye-fish.xyz)/fish.w;
            float d = -dot(q,ray);
            if (length(q+d*ray)>1.81 || (d-1.81)*fish.w>nearest.w) { continue; }
            vec4 head = texelFetch(poseTex,ivec2(index,1),0);
            vec3 side = normalize(cross(head.xyz,vec3(0.0,1.0,0.0)));
            vec3 up = cross(side,head.xyz);
            vec3 dir = localFish(ray,head.xyz,up,side);
            vec3 po = localFish(q,head.xyz,up,side);
            float size = 0.217+0.091*hash21(ivec2(vec2(id,79.0)));
            vec3 scale = vec3(1.0,1.0/size,6.73);
            vec3 v = dir*scale;
            vec3 p = po*scale;
            float u = 1.0/dot(v,v);
            float mid = -dot(v,p)*u;
            vec3 gap = p+mid*v;
            float discrim = 1.0-dot(gap,gap);
            float hit = 99.0/fish.w;
            vec3 col = vec3(0.0);
            if (discrim>0.0) {
                hit = mid-sqrt(discrim*u);
                vec3 h = p+hit*v;
                vec3 m = normalize(h*scale);
                vec3 n = head.xyz*m.x+up*m.y+side*m.z;
                float sun = sat(dot(light,n));
                float gleam = pow(sat(dot(reflect(ray,n),light)),23.0);
                float sheen = exp(-sq((h.y-0.039)*9.17));
                float gill = exp(-sq((h.x-0.37-0.139*h.y*h.y)*43.0));
                float eyeSpot = exp(-sq((h.x-0.69)*13.71)-sq((h.y-0.197)*4.71));
                vec3 back = vec3(0.009,0.041,0.057);
                vec3 belly = vec3(0.279,0.379,0.397);
                col = mix(belly,back,smoothstep(-0.43,0.73,h.y));
                col *= (0.17+0.73*sun+0.39*sheen)*(1.0-0.63*gill);
                col += vec3(1.47,1.97,2.231)*gleam+vec3(0.031,0.061,0.067)*sheen;
                col *= 1.0-0.991*eyeSpot;
            }
            if (around && hit<=0.0) { hit = 99.0/fish.w; }
            float flap = 0.57*head.w;
            float den = dir.z+flap*dir.x;
            if (abs(den)>0.0001) {
                float r = -(po.z+flap*(po.x+0.73))/den;
                vec3 w = po+r*dir;
                float fan = -w.x-0.73;
                if ((!around || r>0.0) && r<hit && fan>0.0 && fan<0.51+0.71*abs(w.y) && abs(w.y)<0.031+0.41*fan) {
                    hit = r;
                    col = vec3(0.013,0.041,0.057)*(0.79+0.39*abs(head.w));
                }
            }
            float depth = hit*fish.w;
            if (depth<nearest.w && depth>0.0) {
                nearest = vec4(col,depth);
            }
        }
    }
    float amount = smoothstep(0.0,0.19,school);
    return vec4(mix(src.rgb,nearest.rgb,amount),mix(src.w,nearest.w,amount));
}
// A reef outcrop is a main block and two smaller overlapping lobes.
// Clip each ellipsoid against its bedding plane before accepting depth.
vec4 outcrop(vec3 eye, vec3 ray, float stop) {
    bool around = rigChanged();
    float span = PERIOD_Z;
    if (ray.z<0.0) { span = -span; }
    float nearClip = 0.091;
    if (around) { nearClip = 0.0001; }
    vec4 tile = texelFetch(tileTex,tileAt(ray)+ivec2(0,72),0);
    vec4 hit = vec4(0.0,0.0,0.0,stop);
    for (int k = 0; k<4; k++) {
        uint word = uint(tile[k]);
        for (int j = 0; j<24; j++) {
            if (word==0u) { break; }
            int index = k*24+firstBit(word);
            word = word&(word-1u);
            vec4 block = texelFetch(rootsTex,ivec2(index,2),0);
            if (around) { block.z -= span*floor((block.z-eye.z)/span+3.3/PERIOD_Z); }
            vec3 p = (eye-block.xyz)/block.w;
            float along = -dot(p,ray);
            if (length(p+along*ray)>1.81 || (along-1.81)*block.w>hit.w) { continue; }
            vec4 h = texelFetch(rootsTex,ivec2(index,3),0);
            vec2 axis = vec2(cos(6.28*h.w),sin(6.28*h.w));
            vec3 plane = normalize(vec3(axis.x,0.69+1.73*h.x,axis.y));
            for (int i = 0; i<3; i++) {
                vec3 v = p;
                vec3 scale = vec3(1.13,1.271-0.47*h.x,1.17+0.231*h.w);
                if (i==1) {
                    v -= vec3(0.751*axis.x,0.19,0.751*axis.y);
                    scale = vec3(1.57,1.31+1.37*h.y,1.81);
                }
                if (i==2) {
                    v += vec3(0.531*axis.y,-0.491,-0.531*axis.x);
                    scale = vec3(2.37,1.29+0.537*h.z,1.71);
                }
                vec3 dir = ray*scale;
                vec3 o = v*scale;
                float s = 1.0/dot(dir,dir);
                float a = -dot(o,dir)*s;
                vec3 q = o+a*dir;
                float b = 1.0-dot(q,q);
                if (b<=0.0) { continue; }
                float r = sqrt(s*b);
                float d = a-r;
                vec3 u = o+d*dir;
                vec3 n = u;
                float gap = dot(u,plane)-(0.53+0.31*h.z);
                if (gap>0.0) {
                    float l = -dot(dir,plane);
                    if (l<=0.0 || gap>=2.0*r*l) { continue; }
                    d += gap/l;
                    n = plane;
                }
                vec3 chip = normalize(vec3(-axis.y,0.31+h.w,axis.x));
                float cut = dot(o+d*dir,chip)-(0.391+0.29*h.y);
                if (cut>0.0) {
                    float l = -dot(dir,chip);
                    if (l<=0.0 || cut>=(a+r-d)*l) { continue; }
                    d += cut/l;
                    n = chip;
                }
                if (dot(o+d*dir,plane)>0.531+0.31*h.z) { continue; }
                float depth = d*block.w;
                if (depth>nearClip && depth<hit.w) { hit = vec4(normalize(n*scale),depth); }
            }
        }
    }
    return hit;
}
float curtainProfile(vec2 q) {
    float qx = wrapMod(q.x + 8.0, 16.0) - 8.0;
    float band = causticAt(vec2(qx, q.y) * 0.375, 2.693);
    float iris = exp(-0.131 * sq(qx + 0.53));
    float cone = smoothstep(0.576, 3.374, band);
    float thin = causticAt(vec2(qx * 0.75, q.y * 0.375), 2.417);
    cone *= 0.274 + 1.341 * smoothstep(0.57, 2.271, thin);
    return (0.26 + 0.88 * iris) * (0.017 + cone);
}

vec3 curtains(vec3 eye, vec3 ray, float depth, float zScroll) {
    float endD = min(depth, 23.6);
    vec2 origin = eye.xz + vec2(0.0, zScroll) + (9.4 - eye.y) * slopeSun();
    vec2 slope = ray.xz - ray.y * slopeSun();

    if (!rigChanged()) {
        if (slope.y <= 0.0) { return vec3(0.0); }
        float radius = 0.733 / max(0.19, slope.y);
        float angular = smoothstep(0.0, 0.137, slope.y);
        float station = floor(origin.y / 1.2);
        float mieCos = sat(dot(ray, sunlight()));
        vec3 beams = vec3(0.0);
        for (int i = 1; i <= 15; i++) {
            float layer = (station + float(i)) * 1.2;
            float d = (layer - origin.y) / max(0.002, slope.y);
            if (d > endD + radius) { break; }
            float h = 9.4 - eye.y - d * ray.y;
            vec2 q = origin + d * slope;
            float u = clamp(q.x * (1024.0 / 24.0) + 512.0, 0.0, 1023.0);
            int row = int(wrapMod(station + float(i), 20.0));
            vec2 edge = texelFetch(shaftTex, ivec2(int(u), row), 0).xy;
            float cone = mix(edge.x, edge.y, fract(u));
            float gain = smoothstep(0.52, 2.21, d);
            gain *= 1.0 - smoothstep(endD - radius, endD + radius, d);
            gain *= (1.0 - smoothstep(14.7, 17.72, layer - origin.y)) * smoothstep(-1.116, 0.855, h);
            float power = gain * cone * exp(-0.081 * d - 0.197 * abs(h));
            beams += mix(vec3(0.271, 0.667, 0.751), vec3(1.11, 1.16, 0.952), exp(-abs(h) * 0.33)) * power;
        }
        return angular * beams * (0.191 + 0.831 * pow(mieCos, 4.0)) * sunrays;
    }

    float sx = abs(slope.x);
    float sy = abs(slope.y);
    float sLen = sqrt(sx * sx + sy * sy);
    float invSLen = 1.0 / max(0.001, sLen);
    float wZ = smoothstep(0.0, 0.14, sy) * (sy * invSLen);
    float wX = smoothstep(0.0, 0.14, sx) * (sx * invSLen);
    float wSun = 1.0 - smoothstep(0.08, 0.40, sLen);
    vec3 beams = vec3(0.0);

    if (wZ > 0.001) {
        float dirZ = 1.0;
        float stationZ = floor(origin.y / 1.2);
        if (slope.y < 0.0) {
            dirZ = -1.0;
            stationZ = ceil(origin.y / 1.2);
        }
        float radiusZ = 0.733 / max(0.19, sy);
        vec3 sumZ = vec3(0.0);
        for (int i = 1; i <= 15; i++) {
            float layer = (stationZ + dirZ * float(i)) * 1.2;
            float d = (layer - origin.y) / (dirZ * max(0.002, sy));
            if (d > endD + radiusZ) { break; }
            float h = 9.4 - eye.y - d * ray.y;
            vec2 q = origin + d * slope;
            float cone = curtainProfile(q);
            float gain = smoothstep(0.52, 2.21, d);
            gain *= 1.0 - smoothstep(endD - radiusZ, endD + radiusZ, d);
            gain *= (1.0 - smoothstep(14.7, 17.72, d * sLen)) * smoothstep(-1.116, 0.855, h);
            float power = gain * cone * exp(-0.081 * d - 0.197 * abs(h));
            sumZ += mix(vec3(0.271, 0.667, 0.751), vec3(1.11, 1.16, 0.952), exp(-abs(h) * 0.33)) * power;
        }
        beams += sumZ * wZ;
    }

    if (wX > 0.001) {
        float dirX = 1.0;
        float stationX = floor(origin.x / 1.2);
        if (slope.x < 0.0) {
            dirX = -1.0;
            stationX = ceil(origin.x / 1.2);
        }
        float radiusX = 0.733 / max(0.19, sx);
        vec3 sumX = vec3(0.0);
        for (int i = 1; i <= 15; i++) {
            float layer = (stationX + dirX * float(i)) * 1.2;
            float d = (layer - origin.x) / (dirX * max(0.002, sx));
            if (d > endD + radiusX) { break; }
            float h = 9.4 - eye.y - d * ray.y;
            vec2 q = origin + d * slope;
            float cone = curtainProfile(q);
            float gain = smoothstep(0.52, 2.21, d);
            gain *= 1.0 - smoothstep(endD - radiusX, endD + radiusX, d);
            gain *= (1.0 - smoothstep(14.7, 17.72, d * sLen)) * smoothstep(-1.116, 0.855, h);
            float power = gain * cone * exp(-0.081 * d - 0.197 * abs(h));
            sumX += mix(vec3(0.271, 0.667, 0.751), vec3(1.11, 1.16, 0.952), exp(-abs(h) * 0.33)) * power;
        }
        beams += sumX * wX;
    }

    if (wSun > 0.001) {
        float span = min(endD, 14.0);
        float stepD = span / 6.0;
        vec3 sumSun = vec3(0.0);
        for (int i = 0; i < 6; i++) {
            float d = (float(i) + 0.5) * stepD;
            float h = 9.4 - eye.y - d * ray.y;
            vec2 q = origin + d * slope;
            float cone = curtainProfile(q);
            float gain = smoothstep(0.52, 2.21, d);
            gain *= 1.0 - smoothstep(endD - 0.8, endD + 0.8, d);
            gain *= (1.0 - smoothstep(14.7, 17.72, d)) * smoothstep(-1.116, 0.855, h);
            float power = gain * cone * exp(-0.081 * d - 0.197 * abs(h)) * (stepD / 1.2);
            sumSun += mix(vec3(0.271, 0.667, 0.751), vec3(1.11, 1.16, 0.952), exp(-abs(h) * 0.33)) * power;
        }
        beams += sumSun * wSun * 0.85;
    }

    float rawCos = dot(ray, sunlight());
    float mieCos = sat(rawCos);
    float backCos = sat(-rawCos);
    float phaseGain = 0.36 + 0.66 * sq(sq(mieCos)) + 0.14 * sq(backCos);
    return beams * phaseGain * sunrays;
}
vec3 waterColor(vec3 eye, vec3 ray, vec3 col, float depth, float surfHitT) {
    float sr = sat(sunrays);
    float fogDepth = min(depth, 28.0);
    float fogRate = mix(0.091, 0.039, clarity);
    float fog = 1.0 - exp(-max(0.0, fogDepth - 1.5) * fogRate);

    if (!rigChanged()) {
        float isSurface = (1.0 - smoothstep(15.0, 39.0, surfHitT)) * smoothstep(surfHitT - 0.6, surfHitT - 0.05, depth) * smoothstep(0.03, 0.15, ray.y);
        float farHorizon = smoothstep(14.71, 17.81, depth) * (1.0 - isSurface * 0.83);
        vec3 waterFog = mix(vec3(0.003, 0.029, 0.034), vec3(0.043, 0.179, 0.149) * (0.51 + 0.51 * sr), sat(ray.y * 1.31 + 0.211));
        float scatter = sat(max(fog * (1.0 - isSurface * 0.73), farHorizon));
        waterFog += vec3(0.011, 0.021, 0.023) * smoothstep(0.031, 0.221, ray.y);
        vec3 c = mix(col, waterFog, scatter);
        float peak = exp(-sq((ray.x - 0.073) * 3.73));
        float aperture = (0.11 + 0.89 * peak) * smoothstep(0.11, 0.571, ray.y);
        vec3 light = vec3(0.571, 0.679, 0.63) * sr * aperture * sat((depth - 2.0) * 0.11);
        c += light * (0.19 + 0.17 * isSurface);
        c += vec3(0.011, 0.131, 0.143) * peak * sq(scatter) * exp(-sq((ray.y - 0.169) * 4.91));
        vec3 shafts = curtains(eye, ray, depth, shiftZ());
        float edge = smoothstep(0.15, 0.73, abs(ray.x));
        vec3 endPos = eye + ray * min(depth, 11.0);
        float canopy = transmission(endPos);
        float cover = 1.0 - 0.67 * edge * smoothstep(4.0, 13.0, depth) * sat(1.051 - 0.43 * canopy);
        return c * cover + shafts * (0.57 + 0.413 * canopy);
    }

    float isSurface = (1.0 - smoothstep(15.0, 44.0, surfHitT)) * smoothstep(surfHitT - 0.6, surfHitT - 0.05, depth) * smoothstep(0.015, 0.12, ray.y);
    float farHorizon = smoothstep(14.71, 17.81, depth) * (1.0 - isSurface * 0.83);
    vec3 waterFog = mix(vec3(0.003, 0.029, 0.034), vec3(0.043, 0.179, 0.149) * (0.51 + 0.51 * sr), sat(ray.y * 1.31 + 0.211));
    float scatter = sat(max(fog * (1.0 - isSurface * 0.73), farHorizon));
    waterFog += vec3(0.011, 0.021, 0.023) * smoothstep(0.031, 0.221, ray.y);
    vec3 c = mix(col, waterFog, scatter);

    float sunAlign = sat(dot(ray, sunlight()));
    float sunGlow = sunAlign * sq(sunAlign);
    float navePeak = exp(-sq((ray.x - 0.073) * 3.2)) * smoothstep(0.05, 0.55, abs(ray.z));
    float dirPeak = max(sunGlow, 0.68 * navePeak);
    float upBand = smoothstep(0.08, 0.52, ray.y) * (1.0 - 0.76 * smoothstep(0.56, 0.86, ray.y));
    float aperture = (0.24 + 0.62 * dirPeak) * upBand;
    vec3 light = vec3(0.52, 0.66, 0.64) * sr * aperture * sat((depth - 2.0) * 0.11);
    c += light * (0.20 + 0.10 * isSurface);
    float horizonGlow = 0.42 + 0.58 * dirPeak;
    c += vec3(0.011, 0.131, 0.143) * horizonGlow * sq(scatter) * exp(-sq((ray.y - 0.169) * 4.91));

    vec3 shafts = curtains(eye, ray, depth, shiftZ());
    vec3 endPos = eye + ray * min(depth, 11.0);
    float canopy = transmission(endPos);
    float cover = 1.0 - 0.26 * smoothstep(4.0, 13.0, depth) * sq(sat(1.0 - canopy)) * (1.0 - isSurface);
    return c * cover + shafts * (0.57 + 0.413 * canopy);
}
// The camera passes through finite layers of drifting marine snow.
vec3 driftingSnow(vec3 eye, vec3 ray, float depth, bool crosswise, float elevation) {
    float t = phase();
    float z = shiftZ()+eye.z;
    if (crosswise) { z = eye.z; }
    float sum = 0.0;
    for (int i = 0; i<7; i++) {
        float row = floor(z/1.5)+float(i)+1.0;
        if (ray.z<0.0) { row = ceil(z/1.5)-float(i)-1.0; }
        float k = wrapMod(row,16.0);
        float d = abs(1.5*row-z)/max(0.01,abs(ray.z));
        if (d>depth+0.19) { break; }
        vec2 p = (eye.xy+ray.xy*d)*3.37+vec2(0.21*sin(t+3.71*k),0.26*cos(t+4.71*k));
        vec2 seed = floor(p)+vec2(k*71.0,197.0);
        if (crosswise) {
            p.x = (eye.x+ray.x*d+shiftZ())*3.375+0.21*sin(t+3.71*k);
            seed = vec2(wrapMod(floor(p.x),81.0)+k*71.0,floor(p.y)+293.0);
        }
        float a = hash21(ivec2(seed));
        if (a<0.723) { continue; }
        vec2 pos = vec2(hash21(ivec2(seed+vec2(17.0))),hash21(ivec2(seed+vec2(33.0))));
        vec2 q = fract(p)-vec2(0.19)-0.62*pos;
        float appear = smoothstep(0.41,1.51,d);
        float edge = smoothstep(-0.19,0.11,depth-d)*(1.0-smoothstep(7.7,10.43,d));
        float r = 0.011+0.051*sq(1.0-appear)+0.00371*d;
        float lit = sat(0.43+0.39*sin(3.0*t+11.31*a)+0.27*elevation);
        sum += exp(-dot(q,q)/sq(r))*lit*appear*edge;
    }
    return vec3(0.511,0.779,0.63)*sum*plankton*(0.39+0.91*sunrays);
}
// Cross the transverse particle layers as the longitudinal layers turn edge-on.
vec3 snow(vec3 eye, vec3 ray, float depth) {
    vec3 drift = driftingSnow(eye,ray,depth,false,ray.y);
    if (rigChanged() && abs(ray.z)<0.42) {
        float turn = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
        float weight = smoothstep(0.0,0.27,turn+abs(rigFov()-1.0))*(1.0-smoothstep(0.16,0.42,abs(ray.z)));
        float lateral = smoothstep(0.41,0.81,abs(ray.x));
        vec3 crossDrift = vec3(0.0);
        if (lateral<1.0) { crossDrift += (1.0-lateral)*driftingSnow(eye.zxy,ray.zxy,depth,true,ray.y); }
        if (lateral>0.0) { crossDrift += lateral*driftingSnow(eye.zyx,ray.zyx,depth,true,ray.y); }
        drift = mix(drift,crossDrift,weight);
    }
    return drift;
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    ivec2 dims = ivec2(textureSize(waterTex,0));
    ivec2 ij = min(ivec2(uv*vec2(dims)),dims-ivec2(1));
    vec2 w = texelFetch(waterTex,ij,0).xy;
    vec4 leaf = texelFetch(weaveTex,ij,0);
    vec3 c = vec3(0.0);
    vec4 rock = outcrop(eye,ray,leaf.x);
    if (leaf.w>=0.0 && rock.w==leaf.x) { c = canopy(eye+ray*leaf.x,ray,leaf); }
    else if (rock.w<w.y) { c = shadeReef(eye+ray*rock.w,ray,shiftZ(),phase(),rock.xyz); }
    else { c = seascape(eye,ray,phase(),shiftZ(),w.y); }
    vec4 hit = shoal(eye,ray,vec4(c,rock.w));
    // When the kelp recedes into the haze, recover the liquid column
    // to the next interface before integrating the beams.
    if (hit.w>14.0 && leaf.w>=0.0 && hit.w==leaf.x) {
        float fade = smoothstep(14.0,17.73,hit.w);
        vec3 fog = vec3(0.0);
        if (w.y<=w.x) { fog = seascape(eye,ray,phase(),shiftZ(),w.y); }
        hit = mix(hit,vec4(fog,min(w.x,w.y)),fade);
    }
    vec3 col = waterColor(eye,ray,hit.rgb,hit.w,w.y);
    return vec4(max(col+snow(eye,ray,hit.w),vec3(0.0)),1.0);
}

void main() { fragColor = draw(v_texCoord); }
