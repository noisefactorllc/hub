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
uniform float erosion;
uniform float vents;
uniform float current;
uniform float plumes;
uniform float sunlight;
uniform float focus;
uniform float snow;
uniform sampler2D bedTex;
uniform sampler2D faunaTex;
uniform sampler2D tilesTex;
uniform sampler2D waveTex;
uniform sampler2D fluxTex;
uniform sampler2D raysTex;
in vec2 v_texCoord;
out vec4 fragColor;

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

vec4 raysLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(raysTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(raysTex,a,0),texelFetch(raysTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(raysTex,a+ivec2(0,1),0),texelFetch(raysTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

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

float tau() { return 6.28318530718*fract(time); }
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

float whaleView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = tau();
    float z = 3.091*approach-0.49;
    float x = 0.964*(travel-0.29)+0.137*sin(2.0*t)-0.101*z;
    return vec3(x,0.931+0.672*altitude+0.057*sin(3.0*t),z);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.8);
    eye = clamp(eye,vec3(-6.0,0.7,-10.0),vec3(6.0,8.0,22.0));
    // Keep a low lens outside the port-side chimney.
    float abeam = (1.0-smoothstep(1.61,3.17,abs(eye.z-10.05)))*(1.0-smoothstep(5.57,6.77,eye.y));
    eye.x = max(eye.x,-6.0+1.04*abeam);
    float axis = 3.931*cos(0.143*eye.z+0.271)-2.031;
    float slope = -0.024*eye.z+0.127*sin(1.237*eye.z);
    float bank = smoothstep(1.59,4.31,abs(eye.x-axis+0.111*eye.z));
    eye.y = mix(eye.y,max(eye.y,slope+0.541+0.741*bank),whaleView());
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = tau();
    float tall = 1.0-smoothstep(0.57,1.45,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.19);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.049*sin(t)-0.021*cos(2.0*t));
    vec2 yz = turn(vec2(p.y,0.938-0.194*tall),0.118+0.058*altitude-0.051*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.011+0.103*approach-0.069*sin(t));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float spine(float z) {
    return 3.931*cos(0.143*z+0.271)-2.031;
}
float trench(float z) {
    return -0.024*z+0.127*sin(1.237*z);
}
float smoothMin(float a, float b, float r) {
    float h = max(r-abs(a-b),0.0);
    return min(a,b)-0.25*h*h/r;
}

vec4 sandSample(vec2 g) {
    ivec2 a = ivec2(floor(g))+ivec2(256,768);
    vec2 f = fract(g);
    vec4 lo = mix(texelFetch(bedTex,a,0),texelFetch(bedTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(bedTex,a+ivec2(0,1),0),texelFetch(bedTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}
vec4 seabed(vec2 p) {
    float track = p.y;
    if (p.y< -1.1) { track = -p.y-2.2; }
    vec2 g = vec2(383.5+p.x/(0.0123+0.0041*track),log(0.5*(track+3.1))/0.00489-0.5);
    vec2 old = clamp(g,vec2(0.0),vec2(766.99,702.99));
    if (p.y< -1.1) { old = vec2(clamp(383.5+p.x/0.00779,0.0,766.99),0.0); }
    float live = whaleView();
    if (live<=0.0 || (p.y>=-1.1 && g.x==old.x && g.y==old.y)) { return sandSample(old); }
    if (p.y< -1.1) { g.y = -1.0-g.y; }
    float col = g.x-383.5;
    float side = max(0.0,abs(col)-383.5);
    g.x -= sign(col)*side*side/(261.0+side);
    vec4 bed = sandSample(clamp(g,vec2(-256.0,-768.0),vec2(1022.99,766.99)));
    if (live>=1.0) { return bed; }
    return mix(sandSample(old),bed,live);
}

float hazeNoise(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float whaleHash3(ivec3 p) {
    uint h = (uint(p.x) * 1597334677u) ^ (uint(p.y) * 3812015801u) ^ (uint(p.z) * 2798796415u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float whaleNoise3(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f * f * (vec3(3.0) - 2.0 * f);
    float n00 = mix(whaleHash3(ivec3(i)), whaleHash3(ivec3(i + vec3(1.0, 0.0, 0.0))), f.x);
    float n10 = mix(whaleHash3(ivec3(i + vec3(0.0, 1.0, 0.0))), whaleHash3(ivec3(i + vec3(1.0, 1.0, 0.0))), f.x);
    float n01 = mix(whaleHash3(ivec3(i + vec3(0.0, 0.0, 1.0))), whaleHash3(ivec3(i + vec3(1.0, 0.0, 1.0))), f.x);
    float n11 = mix(whaleHash3(ivec3(i + vec3(0.0, 1.0, 1.0))), whaleHash3(ivec3(i + vec3(1.0, 1.0, 1.0))), f.x);
    return mix(mix(n00, n10, f.y), mix(n01, n11, f.y), f.z);
}

float whaleFbm3(vec3 q) {
    vec3 p = q;
    float a = 0.52;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a * whaleNoise3(p);
        p = vec3(
            1.62 * p.x - 1.18 * p.z,
            1.94 * p.y + 0.36 * p.x + 0.34 * p.z,
            1.18 * p.x + 1.62 * p.z
        ) + vec3(5.31, 3.17, 7.13);
        a *= 0.5;
    }
    return v;
}

vec3 marine(vec3 c, float d) {
    vec3 absorption = exp(-vec3(0.147,0.091,0.059)*d);
    vec3 haze = vec3(0.0007,0.081,0.177)*(1.0-exp(-0.16*d))*smoothstep(0.39,5.17,d);
    return c*absorption+haze;
}

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
vec3 airSun() { return normalize(vec3(0.142,0.747,1.0)); }
vec3 subSun() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75); }
vec2 slopeSun() { return subSun().xz/subSun().y; }
vec2 seaUV(vec2 p) {
    return (fract(p/vec2(6.0,9.0))*vec2(384.0,576.0)+vec2(1.0))/vec2(386.0,578.0);
}

vec4 waveAt(vec2 p) { return waveLinear(seaUV(p)); }

float causticAt(vec2 p, float depth) {
    vec2 uv = (fract(p/vec2(6.0,9.0))*vec2(240.0,360.0)+vec2(1.0))/vec2(242.0,362.0);
    vec2 flux = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.29,3.227,depth));
}

// Search across the visible displacement interval before refining the
// first crossing. A nearer crest can hide the underside of the next one.
float seaHitRest(vec3 eye, vec3 ray) {
    if (ray.y<0.035) { return 25.0; }
    float nearD = (3.456-0.322-eye.y)/ray.y;
    float farD = min(14.1,(3.456+0.322-eye.y)/ray.y);
    if (nearD>farD) { return 25.0; }
    float a = nearD;
    float b = nearD;
    bool found = false;
    for (int j = 1; j<=18; j++) {
        b = mix(nearD,farD,float(j)/18.0);
        vec3 p = eye+ray*b;
        if (p.y>3.456+waveAt(p.xz).x) { found = true; break; }
        a = b;
    }
    if (!found) { return 25.0; }
    for (int j = 0; j<6; j++) {
        float mid = (a+b)*0.5;
        vec3 p = eye+ray*mid;
        if (p.y>3.456+waveAt(p.xz).x) { b = mid; } else { a = mid; }
    }
    return 0.5*(a+b);
}

float seaHitWorld(vec3 eye, vec3 ray) {
    if (ray.y <= 0.002) { return 25.0; }
    float nearD = max(0.01, (3.456 - 0.36 - eye.y) / ray.y);
    float farD = min(14.5, (3.456 + 0.36 - eye.y) / ray.y);
    if (nearD >= farD) { return 25.0; }
    vec3 pStart = eye + ray * nearD;
    if (pStart.y > 3.456 + waveAt(pStart.xz).x) { return nearD; }
    float a = nearD;
    float b = nearD;
    bool found = false;
    for (int j = 1; j <= 24; j++) {
        b = mix(nearD, farD, float(j) / 24.0);
        vec3 p = eye + ray * b;
        if (p.y > 3.456 + waveAt(p.xz).x) { found = true; break; }
        a = b;
    }
    if (!found) { return 25.0; }
    for (int j = 0; j < 6; j++) {
        float mid = (a + b) * 0.5;
        vec3 p = eye + ray * mid;
        if (p.y > 3.456 + waveAt(p.xz).x) { b = mid; } else { a = mid; }
    }
    return 0.5 * (a + b);
}

float seaHit(vec3 eye, vec3 ray) {
    float view = whaleView();
    if (view <= 0.0) { return seaHitRest(eye, ray); }
    if (view >= 1.0) { return seaHitWorld(eye, ray); }
    return mix(seaHitRest(eye, ray), seaHitWorld(eye, ray), view);
}

// Distances in the wave field measure 2.75 scene units. Filter the
// capillary slopes as the footprint lengthens on a grazing line of sight.
vec3 undertowRest(vec3 p, vec3 ray) {
    vec4 g = waveAt(p.xz);
    vec4 cap = waveAt(3.0*p.xz+vec2(1.27,0.17));
    vec4 fine = waveAt(9.0*p.xz);
    vec2 slope = g.yz+0.31*cap.yz+0.16*smoothstep(0.14,0.71,ray.y)*fine.yz;
    vec3 n = normalize(vec3(slope.x,-1.0,slope.y));
    vec3 outRay = refract(ray,n,1.3333333);
    vec3 reflection = reflect(ray,n);
    float c = sat(-dot(ray,n));
    float k = 1.0-1.7777778*(1.0-c*c);
    float disk = smoothstep(0.0,0.077,k)*(0.98-0.98*pow(1.0-sqrt(max(0.0,k)),5.0));
    float flash = pow(sat(dot(outRay,airSun())),113.0);
    float mirror = bell(1.47*(reflection.y+0.15));
    float net = causticAt(p.xz+reflection.xz*2.18,2.81);
    float lace = bell((c-0.629)*12.13)*(0.37+2.63*cap.w);
    float clear = 0.178+1.27*bell(0.509*(p.x-0.49))*bell(0.38*(p.z-6.43));
    float light = (0.057+0.54*mirror)*(0.167+0.277*net)+1.817*lace+disk*(1.19+8.3*flash);
    return clear/(1.0+0.155*light)*(vec3(0.047,1.51,2.91)*light+vec3(0.36,1.06,1.29)*sq(light))*sunlight;
}

vec3 undertowWorld(vec3 p, vec3 ray) {
    float t = tau();
    vec4 g = waveAt(p.xz);
    vec4 cap = waveAt(3.0 * p.xz + vec2(1.27, 0.17));
    vec4 fine = waveAt(9.0 * p.xz);
    vec2 slope = g.yz + 0.31 * cap.yz + 0.16 * smoothstep(0.14, 0.71, ray.y) * fine.yz;
    vec3 n = normalize(vec3(slope.x, -1.0, slope.y));
    vec3 outRay = refract(ray, n, 1.3333333);
    vec3 reflection = reflect(ray, n);
    float c = sat(-dot(ray, n));
    float k = 1.0 - 1.7777778 * (1.0 - c * c);
    float disk = smoothstep(0.0, 0.077, k) * (0.98 - 0.98 * pow(1.0 - sqrt(max(0.0, k)), 5.0));
    float skyWindow = 0.0;
    float sunFlash = 0.0;
    if (k > 0.001) {
        vec2 skyP = outRay.xz / (0.34 + max(0.0, outRay.y));
        float cloud = hazeNoise(skyP * 1.45 + vec2(0.18 * sin(t), 0.14 * cos(t)));
        float wisp = hazeNoise(skyP * 3.6 + vec2(0.45 * cloud - 0.12 * cos(t), 0.16 * sin(t)));
        float skyLift = 0.78 + 0.34 * smoothstep(0.28, 0.78, cloud * 0.65 + wisp * 0.35);
        float horizonGlow = 1.0 + 0.28 * (1.0 - smoothstep(0.08, 0.62, outRay.y));
        float sunDot = sat(dot(outRay, airSun()));
        float aureole = 0.62 * pow(sunDot, 7.0) + 1.45 * pow(sunDot, 26.0);
        sunFlash = pow(sunDot, 113.0);
        skyWindow = disk * (1.14 * skyLift * horizonGlow + aureole + 8.3 * sunFlash);
    }
    float mirror = bell(1.47 * (reflection.y + 0.15));
    float net = causticAt(p.xz + reflection.xz * 2.18, 2.81);
    float lace = bell((c - 0.629) * 12.13) * (0.37 + 2.63 * cap.w);
    float glint = 0.18 * pow(sat(dot(reflection, subSun()) * 0.5 + 0.5), 4.0) * (1.0 - disk);
    float hero = bell(0.509 * (p.x - 0.49)) * bell(0.38 * (p.z - 6.43));
    float openSea = 0.62 + 0.34 * hazeNoise(p.xz * 0.19 + vec2(0.11 * sin(t), 0.09 * cos(t)));
    float clear = mix(openSea, 0.178 + 1.27 * hero, hero);
    float light = (0.057 + 0.54 * mirror) * (0.167 + 0.277 * net) + glint + 1.817 * lace + skyWindow;
    vec3 col = clear / (1.0 + 0.155 * light) * (vec3(0.047, 1.51, 2.91) * light + vec3(0.36, 1.06, 1.29) * sq(light)) * sunlight;
    col += vec3(0.42, 0.26, 0.11) * disk * sunFlash * clear * sunlight;
    return col;
}

vec3 undertow(vec3 p, vec3 ray) {
    float view = whaleView();
    if (view <= 0.0) { return undertowRest(p, ray); }
    if (view >= 1.0) { return undertowWorld(p, ray); }
    return mix(undertowRest(p, ray), undertowWorld(p, ray), view);
}

float caustic(vec3 p) {
    float depth = 3.456-p.y/2.75;
    vec2 q = p.xz/2.75+depth*slopeSun();
    float flux = causticAt(q,depth);
    return 0.438+0.293*flux+0.191*min(flux*flux,9.0);
}

vec3 deepRest(vec3 p, vec3 ray, float top) {
    vec3 farWater = mix(vec3(0.001,0.027,0.061),vec3(0.002,0.131,0.294),bell(3.1*ray.y));
    if (top>=38.63) { return farWater; }
    return farWater+undertowRest(p/2.75,ray)*(1.0-smoothstep(21.4,38.63,top));
}

vec3 deepWorld(vec3 p, vec3 ray, float top) {
    float t = tau();
    float turb = whaleFbm3(ray * 3.4 + vec3(0.09 * sin(t), 0.04 * cos(t), 0.07 * sin(t)));
    vec3 baseWater = mix(vec3(0.001, 0.027, 0.061), vec3(0.002, 0.131, 0.294), bell(3.1 * ray.y));
    float upGlow = smoothstep(0.0, 0.65, ray.y);
    baseWater += vec3(0.001, 0.042, 0.088) * upGlow * sunlight;
    float sunScat = pow(sat(dot(ray, subSun()) * 0.5 + 0.5), 4.0);
    vec3 farWater = baseWater * (0.86 + 0.28 * turb) + vec3(0.003, 0.068, 0.132) * sunScat * sunlight * (0.55 + 0.45 * turb);
    farWater = mix(farWater, vec3(0.0007, 0.081, 0.177), bell(ray.y * 5.2) * 0.28);
    if (top >= 39.2) { return farWater; }
    float surfFade = (1.0 - smoothstep(21.4, 38.63, top)) * smoothstep(0.006, 0.075, ray.y);
    return farWater + undertowWorld(p / 2.75, ray) * surfFade;
}

vec3 deep(vec3 p, vec3 ray, float top) {
    float view = whaleView();
    if (view <= 0.0) { return deepRest(p, ray, top); }
    if (view >= 1.0) { return deepWorld(p, ray, top); }
    return mix(deepRest(p, ray, top), deepWorld(p, ray, top), view);
}

vec3 daylight(vec2 uv, float dist) {
    if (dist<1.58) { return vec3(0.0); }
    vec4 light = raysLinear(uv);
    vec4 visible = smoothstep(vec4(1.58,4.0,8.0,15.0),vec4(7.0,13.0,22.0,33.0),vec4(dist));
    float power = dot(light,visible);
    return vec3(0.171,7.01,11.97)*power;
}

float hitBed(vec3 eye, vec3 ray) {
    float live = whaleView();
    if (ray.y > mix(0.351,1.01,live)) { return 99.0; }
    float rise = ray.y+0.024*ray.z;
    float alt = eye.y+0.024*eye.z;
    float cap = mix(1.261,2.071,live);
    if (rise>=0.0 && alt>cap) { return 99.0; }
    float d = mix(0.131,0.011,live);
    if (rise<0.0 && alt>cap) {
        d = max(d,live*(alt-cap)/max(0.00001,-rise));
    }
    float last = d;
    int count = 74+int(131.0*live);
    for (int i = 0; i < 205; i++) {
        if (i>=count || d>=mix(99.0,58.0,live)) { break; }
        vec3 p = eye+ray*d;
        if (p.z >= mix(43.9,81.0,live) || (rise>=0.0 && p.y+0.024*p.z > cap)) { break; }
        float gap = p.y-seabed(p.xz).x;
        if (gap < 0.0) {
            for (int j = 0; j < 5; j++) {
                float m = 0.5*(last+d);
                vec3 q = eye+ray*m;
                if (q.y > seabed(q.xz).x) { last = m; } else { d = m; }
            }
            return d;
        }
        last = d;
        float pace = mix(0.021+0.0177*d,0.0087+0.0049*d+0.00137*d*d,live);
        d += max(pace,mix(0.431,0.223,live)*gap);
    }
    return 99.0;
}
// An intertidal colony, indexed on a staggered and sheared lattice.
// The hinge lifts one end out of the sand. Keep each valve inside its cell.
vec4 valve(vec2 q) {
    vec2 pos = vec2(7.31*q.x+1.93*q.y,4.139*q.y-0.531*q.x);
    pos.x += 0.5*floor(pos.y);
    vec2 id = floor(pos);
    float seed = hashCell(ivec2(id));
    float s = hashCell(ivec2(id+vec2(31.0,171.0)));
    vec2 f = fract(pos)-vec2(0.5);
    float v = (f.y-0.047*(s-0.5))*2.13;
    float u = (f.x+0.103*v*(seed-0.5)+0.111*(s-0.5))/(0.247+0.121*seed+0.053*v);
    float h = max(0.0,1.0-u*u-v*v);
    return vec4(u,v,seed,sqrt(h)*(0.517+0.43*seed+0.237*v));
}

vec3 gravel(vec3 p, vec3 ray, float t, float dist) {
    vec2 e = vec2(0.009+0.0017*dist,0.0);
    vec4 g = seabed(p.xz);
    float dx = seabed(p.xz-e).x-seabed(p.xz+e).x;
    float dz = seabed(p.xz-e.yx).x-seabed(p.xz+e.yx).x;
    vec2 q = p.xz+vec2(0.49*p.y,-0.21*p.y);
    float grit = noise2(q*169.2);
    float crumbs = noise2(q*59.271);
    float live = whaleView();
    float footprint = live*smoothstep(3.73,14.91,dist);
    grit = mix(grit,0.5,footprint*0.81);
    crumbs = mix(crumbs,0.5,footprint*0.47);
    vec3 n = normalize(vec3(dx,2.0*e.x,dz)+e.x*vec3(grit-0.5,0.0,crumbs-0.5));
    vec3 l = subSun();
    float k = sat(dot(n,l));
    float gleam = pow(sat(dot(l,reflect(ray,n))),23.0);
    float dark = smoothstep(0.284,0.471,g.y);
    float fragment = smoothstep(0.679,0.89,crumbs)*sq(grit);
    vec3 sand = mix(vec3(0.239,0.481,0.679),vec3(0.031,0.041,0.047),dark);
    sand *= (0.53+0.519*grit+0.379*crumbs)*g.y*sq(k);
    sand += vec3(0.173,0.317,0.541)*gleam*sq(crumbs)*(0.481+dark);
    sand += vec3(1.13,0.831,0.41)*fragment*(0.061+0.937*k);
    sand *= (0.361+sunlight*caustic(p))*mix(smoothstep(-0.121,0.411,abs(p.x-spine(p.z))),1.0,smoothstep(4.55,8.13,-p.z)*live);
    float shelf = smoothstep(1.21,3.734,abs(p.x-spine(p.z)+0.111*p.z));
    float wash = sq(1.0-shelf)*(0.176+0.95*fbm(p.xz*2.977))*(0.184+0.441*g.w+0.67*grit);
    sand += vec3(0.111,0.231,0.319)*wash*(0.531+0.651*sq(k))*mix(smoothstep(0.551,1.331,abs(p.x-spine(p.z))),1.0,smoothstep(4.55,8.13,-p.z)*live);
    // A pale lip on a blue-black valve. Resolve the growth lines before
    // fading to the mean at the edge of the bed.
    if (g.z>0.013) {
        vec4 pod = valve(p.xz);
        float r = length(pod.xy);
        float outline = smoothstep(0.57,0.871,r)*(1.0-smoothstep(0.931,1.0,r));
        float halfLine = abs(pod.x+0.071*sin(4.0*pod.y+pod.z*16.1));
        float slit = bell(21.1*halfLine);
        float ridge = sin(47.1*(r-0.691*pod.y)+13.311*pod.z);
        vec3 pearl = vec3(0.197,0.453,0.61)*smoothstep(0.03,0.79,k);
        vec3 blue = vec3(0.014,0.019,0.037)+pearl*(0.147+0.063*ridge);
        float spec = pow(sat(dot(reflect(ray,n),normalize(vec3(-0.219,0.71,0.811)))),33.0);
        vec3 enamel = vec3(1.311,1.79,1.93)*(spec+gleam*0.371);
        vec3 shell = (blue+enamel)*(0.191+0.931*pod.w)*(1.0-0.87*slit);
        shell += vec3(0.461,0.377,0.211)*outline*(0.09+0.581*grit)*k;
        float biofilm = smoothstep(0.417,0.739,g.y+0.311*(crumbs-0.471));
        vec3 matting = vec3(0.711,0.297,0.037)*(0.091+0.871*sq(k))*biofilm;
        float exposed = smoothstep(0.031,0.171,pod.w)*smoothstep(0.021,0.17,pod.z);
        sand = mix(sand,mix(0.157*sand+matting,shell,exposed),g.z);
    }
    return sand;
}

float calcite(vec3 p) {
    vec2 offset = vec2(41.0,73.0)*floor(p.z);
    float h = fract(p.z);
    return mix(noise2(p.xy+offset),noise2(p.xy+offset+vec2(41.0,73.0)),h*h*(3.0-2.0*h));
}

// Two offset lattices seed rounded cavities. The gradient points into
// the pore and turns the specular lobe along its exposed mineral rim.
vec4 cancellous(vec3 p) {
    vec4 best = vec4(0.0,0.0,0.0,1.0);
    for (int j = 0; j<2; j++) {
        vec3 loc = p+vec3(0.5*float(j));
        vec3 cell = floor(loc);
        float key = hashCell(ivec2(cell.xy+vec2(cell.z*73.0+float(j)*211.0,cell.z*13.0)));
        vec3 delta = fract(loc)-vec3(0.5)-0.191*(fract(vec3(31.31,73.77,15.23)*key)-vec3(0.5));
        float r = 0.081+0.239*key*key;
        float t = length(delta)-r;
        if (t<best.w) { best = vec4(-delta*(1.0-smoothstep(0.024,0.081,t)),t); }
    }
    return best;
}

// A curved blade with a wide outer lip and a shallow arc down the
// medullary face. The channel tapers toward each broken tip.
vec2 ribDistance(vec3 q, vec4 shape, float side) {
    vec2 uv = vec2(side*q.x,q.y)/shape.xy;
    vec2 r = normalize(max(uv,vec2(0.0001)));
    vec2 end = vec2(shape.z,sqrt(1.0-sq(shape.z)));
    if (r.x < shape.z) { r = end; }
    float taper = 1.0-0.487*sq(r.y);
    float radius = shape.w*taper*(0.941+0.069*sin(21.4*r.y+side*4.3*r.x));
    vec2 delta = vec2(q.x*side,q.y)-shape.xy*r;
    float u = dot(r,delta);
    float w = u/max(radius,0.053);
    float flute = max(0.0,1.0-5.91*sq(w+0.27));
    float z = q.z+0.139*u-0.173*radius*flute;
    float wall = 0.913*length(vec3(delta*0.81,z*1.43))-radius;
    float cap = dot(shape.xy*end-vec2(q.x*side,q.y),vec2(end.y,-end.x));
    if (cap> -radius*1.11) {
        float chip = 0.317*sin(17.17*u+4.1*z)*sin(4.71*z-13.0*u)+1.43*sin(12.0*u+3.13*z);
        float hollow = 0.371*radius-length(vec2(u*0.89,z*1.73));
        float split = min(hollow,cap+radius*0.821);
        wall = max(wall,max(cap-0.341*radius+0.023*chip,split));
    }
    return vec2(wall,r.y);
}
// A long loss of cortex on the leading rib, measured along the arc.
// At the cut, preserve a web of trabeculae under the mineral lip.
float breachEdge(vec2 loc) {
    float along = loc.y-1.853;
    float width = loc.x-0.141+0.027*sin(9.31*along)+0.049*along;
    float facet = 0.073*sin(47.1*width+7.31*along)+0.09*sin(25.7*along-11.39*width);
    float lower = length(vec2(5.13*(loc.x+0.149),2.417*(loc.y-0.831)));
    float upper = length(vec2(3.71*width,1.359*along));
    return min(upper,lower)+facet-1.0;
}

// Trabeculae form a connected, warped lattice. The same sheet cuts
// the recess and catches the light on its thin exposed strands.
float marrowSheet(vec3 p) {
    vec3 phase = p*vec3(31.71,26.711,39.17);
    vec3 q = phase+0.811*sin(0.691*phase.yzx+0.217*phase.zxy);
    float sheet = dot(sin(q),cos(q.yzx));
    float crossGrain = dot(cos(q.zxy*1.613),sin(q*1.413));
    return abs(sheet+0.397*crossGrain);
}
vec4 boneChart;

// Intersect in the unsheared frame. Parallel, inside and rear-facing
// rays have the same interval test as an approach from the open end.
vec2 boneSpan(vec3 center, vec3 halfSize, vec3 reciprocal, float limit) {
    vec3 middle = center*reciprocal;
    vec3 radius = halfSize*abs(reciprocal);
    vec3 lo = middle-radius;
    vec3 hi = middle+radius;
    return vec2(max(0.0011,max(lo.x,max(lo.y,lo.z))),min(limit,min(hi.x,min(hi.y,hi.z))));
}
vec3 boneReciprocal(vec3 dir) {
    return (2.0*step(vec3(0.0),dir)-vec3(1.0))/max(abs(dir),vec3(0.0000001));
}
// Broken, tapering sections of cortex settle into the silt. The flared
// ends expose a marrow opening with a scalloped edge.
float splinter(vec3 p, float halfLength, float width, float seed) {
    float s = clamp(p.z/halfLength,-1.0,1.0);
    float tip = s*s;
    float radius = width*(0.87+0.177*s+0.17*tip*tip);
    float crosswise = p.x-0.191*halfLength*tip;
    float vertical = p.y+0.141*halfLength*s-0.09*tip;
    vec2 bore = vec2(0.731*crosswise,vertical);
    float radial = length(bore);
    float crack = abs(p.z+0.281*crosswise+0.023*sin(37.11*p.x+seed+11.73*vertical))-halfLength;
    float mouth = 0.443*radius-length(bore+vec2(0.017,0.0));
    return max(radial-radius,max(crack,min(mouth,crack+0.214)));
}
vec4 fragments(vec3 eye, vec3 ray, vec4 behind) {
    vec4 hit = behind;
    vec3 reciprocal = boneReciprocal(ray);
    vec2 reach = boneSpan(vec3(0.0,1.21,-7.51)-eye,vec3(7.91,2.1,6.61),reciprocal,hit.a);
    if (reach.x>=reach.y) { return hit; }
    for (int i = 0; i<10; i++) {
        float id = float(i);
        float seed = hashCell(ivec2(vec2(id,19.0)));
        float spin = hashCell(ivec2(vec2(id,71.0)));
        float side = 4.0*fract(id*0.5)-1.0;
        vec2 site = vec2(side*(1.031+4.19*spin),-3.141-2.11*float(i/2)-0.761*seed);
        float halfLength = 0.541+0.961*seed;
        float radius = 0.093+0.121*seed;
        vec2 delta = site-eye.xz;
        vec2 nearest = delta-ray.xz*clamp(dot(delta,ray.xz)/max(0.0000001,dot(ray.xz,ray.xz)),reach.x,reach.y);
        if (dot(nearest,nearest)>sq(halfLength+0.521)) { continue; }
        float angle = 9.41*spin+1.171*id;
        vec2 axis = vec2(cos(angle),sin(angle));
        vec2 across = vec2(-axis.y,axis.x);
        vec3 o = vec3(-dot(delta,across),eye.y-seabed(site).x-0.029,-dot(delta,axis));
        vec3 dir = vec3(dot(ray.xz,across),ray.y,dot(ray.xz,axis));
        vec2 span = boneSpan(-o,vec3(0.763,0.617,halfLength+0.221),boneReciprocal(dir),hit.a);
        if (span.x>=span.y) { continue; }
        float d = span.x;
        float polarity = 1.0;
        for (int j = 0; j<56; j++) {
            vec3 p = o+dir*d;
            float gap = splinter(p,halfLength,radius,seed);
            if (j==0 && gap<0.0) { polarity = -1.0; }
            if (gap*polarity<0.0017+d*0.00027) {
                vec3 e = vec3(0.0041,0.0,0.0);
                vec3 g = vec3(splinter(p+e,halfLength,radius,seed),splinter(p+e.yxz,halfLength,radius,seed),splinter(p+e.yzx,halfLength,radius,seed))-vec3(gap);
                vec2 horizontal = g.x*across+g.z*axis;
                vec3 norm = normalize(vec3(horizontal.x,g.y,horizontal.y));
                boneChart = vec4(p.x,p.z+id,p.y,0.0);
                hit = vec4(norm*polarity,d);
                break;
            }
            d += 0.467*gap*polarity;
            if (d>=span.y) { break; }
        }
    }
    return hit;
}
vec4 ribs(vec3 eye, vec3 ray, float limit, float motion) {
    vec4 result = vec4(0.0,0.0,0.0,limit);
    uint bits = 16777215u;
    if (motion<=0.0 && ray.z>0.051) {
        ivec2 tile = clamp(ivec2(floor(32.0*ray.xy/ray.z))+ivec2(48,40),ivec2(0),ivec2(95,79));
        bits = uint(texelFetch(tilesTex,tile+ivec2(576,0),0).x);
    }
    for (int slot = 0; slot < 24; slot++) {
        int i = slot;
        if (motion<=0.0) {
            if (bits == 0u) { break; }
            uint first = bits & (~bits+1u);
            i = int(floatBitsToUint(float(first)) >> 23u)-127;
            bits = bits & (bits-1u);
        } else {
            if (ray.z<0.0) { i = 23-slot; }
            float row = 3.411+3.71*float(i/2);
            float lastZ = eye.z+result.a*ray.z;
            if (row-1.93>max(eye.z,lastZ)) {
                if (ray.z>=0.0) { break; }
                continue;
            }
            if (row+5.91<min(eye.z,lastZ)) {
                if (ray.z<0.0) { break; }
                continue;
            }
        }
        float f = float(i);
        float k = float(i/2);
        float side = fract(f*0.5)*4.0-1.0;
        float a = hashCell(ivec2(vec2(f,22.0)));
        float b = hashCell(ivec2(vec2(f,32.0)));
        float z = 3.411+3.71*k+0.461*b;
        if (motion<=0.0 && z > eye.z+result.a*ray.z+1.54) { break; }
        if (i == 0) { z -= 0.547; }
        if (i == 1) { z += 1.439; }
        float bend = 0.114*(a-0.5);
        float lean = 0.269+0.264*b;
        float shrink = 1.0-0.029*k;
        float r = 0.274+0.136*a;
        if (i == 0) { r = 0.493; }
        float x = spine(z)*0.627;
        float shatter = 0.131+0.626*sq(a);
        if (i == 0) { shatter = 0.113; }
        if (i == 1) { shatter = 0.711; }
        if (i == 2) { shatter = 0.159; }
        if (i == 3) { shatter = 0.318; }
        vec4 shape = vec4(shrink*(3.49+0.671*a),shrink*(3.861+0.416*b),shatter,r*shrink);
        vec3 o = eye-vec3(x,trench(z)-0.231,z);
        vec3 local = vec3(o.xy,o.z-lean*o.y-bend*o.x);
        vec3 dir = vec3(ray.xy,ray.z-lean*ray.y-bend*ray.x);
        float d = 0.0;
        float farD = 0.0;
        if (motion<=0.0) {
            if (dir.z < 0.071) { continue; }
            float middle = -local.z/dir.z;
            float span = 1.117*r*shrink/dir.z;
            if (middle+span < 0.1 || middle-span >= result.a) { continue; }
            vec3 close = local+middle*dir;
            if (close.x*side < -0.141-span || close.y < -0.69-span || close.y>shape.y+span+1.49*r) { continue; }
            if (abs(length(close.xy/shape.xy)-1.0)*min(shape.x,shape.y) > span+1.49*r) { continue; }
            d = max(0.064,middle-span);
            farD = middle+span;
        } else {
            // Bound the surviving arc of the ellipse, including the flute
            // and the oblique front and back walls of the broken tip.
            vec2 reach = shape.xy*vec2(1.0-shape.z,sqrt(1.0-sq(shape.z)));
            vec3 center = vec3(side*(shape.x-0.5*reach.x),0.5*reach.y,0.0);
            float width = 1.397*shape.w+0.077;
            vec3 halfSize = vec3(0.5*reach+vec2(width),1.191*shape.w+0.067);
            vec2 interval = boneSpan(center-local,halfSize,boneReciprocal(dir),result.a);
            if (interval.x>=interval.y) { continue; }
            d = interval.x;
            farD = interval.y;
            vec2 u = (local.xy+d*dir.xy)/shape.xy;
            vec2 v = (local.xy+farD*dir.xy)/shape.xy;
            vec2 ab = v-u;
            float footprint = width/min(shape.x,shape.y);
            if (max(dot(u,u),dot(v,v))<sq(1.0-footprint)) { continue; }
            vec2 nearest = u+ab*sat(-dot(u,ab)/max(0.00000001,dot(ab,ab)));
            if (dot(nearest,nearest)>sq(1.0+footprint)) { continue; }
        }
        float polarity = 1.0;
        for (int j = 0; j < 84; j++) {
            if (motion<=0.0 && j>=44) { break; }
            vec3 q = local+d*dir;
            // Rays almost parallel to the fracture need longer to
            // converge on the thin lip at the end of the blade.
            if (motion<=0.0 && j>=18 && side*q.x-shape.z*shape.x>0.41) { break; }
            float gap = ribDistance(q,shape,side).x;
            if (i==0 && erosion>0.0 && q.y>0.23 && q.y<3.47 && q.z<0.0 && gap<0.147) {
                vec2 locus = vec2(side*q.x,q.y)/shape.xy;
                float arc = atan(locus.y,abs(locus.x)+0.00001);
                float chip = breachEdge(vec2(3.737*(length(locus)-1.0),3.913*arc));
                if (chip < 0.19) {
                    float spicule = marrowSheet(eye+d*ray);
                    float floorZ = -0.319+erosion*(0.091+0.146*smoothstep(0.073,0.911,spicule));
                    gap = max(gap,min(-0.317*chip,floorZ-q.z));
                }
            }
            if (gap < 0.051 && i<8) {
                if (d<7.83 && erosion>0.001) {
                    vec3 pt = eye+d*ray;
                    float pore = cancellous(pt*4.171).w;
                    gap += 0.049*erosion*(1.0-smoothstep(-0.19,0.031,pore))*smoothstep(0.463,0.657,calcite(pt*2.47))*(1.0-smoothstep(5.1,7.83,d));
                }
                float rough = noise2(vec2(q.x+q.z*0.371,q.y+q.z*0.75)*17.19);
                float tip = smoothstep(0.1,0.471,side*q.x-shape.x*shape.z);
                gap += 0.021*(rough-0.4)*tip;
            }
            if (motion>0.0 && j==0 && gap<0.0 && d<0.0012) { polarity = -1.0; }
            gap *= polarity;
            if (gap < 0.0017+d*0.00027) {
                float h = 0.0089;
                vec3 e = vec3(h,0.0,0.0);
                float s = ribDistance(q,shape,side).x;
                vec3 m = vec3(ribDistance(q+e,shape,side).x,ribDistance(q+e.yxz,shape,side).x,ribDistance(q+e.yzx,shape,side).x)-vec3(s);
                vec3 norm = normalize(vec3(m.x-bend*m.z,m.y-lean*m.z,m.z));
                vec2 locus = vec2(side*q.x,q.y)/shape.xy;
                float arc = atan(locus.y,abs(locus.x)+0.00001);
                boneChart = vec4(3.737*(length(locus)-1.0),3.913*arc+f,q.z,1.0-step(0.5,f));
                result = vec4(norm*polarity,d);
                break;
            }
            d += gap*(0.551-0.154*motion);
            if (d > farD || d >= result.a) { break; }
        }
    }
    if (motion>0.0) { return fragments(eye,ray,result); }
    return result;
}
// Sheared spinal processes have broad paired flanges around a through
// opening. The saddle and transverse processes land on separate feet.
vec4 vertebralFrame(vec3 p) {
    float id = floor(p.z/1.138);
    float z = (id+0.5)*1.138;
    vec3 q = p-vec3(spine(z),trench(z)+0.037,z);
    float seed = hashCell(ivec2(vec2(id,31.0)));
    q.x += 0.31*q.z;
    q.y -= 0.057*cos(z*0.918);
    q.x += 0.053*sin(2.937*q.y+z*3.125)+0.149*q.y*(seed-0.47);
    return vec4(q,seed);
}

float vertebra(vec3 p) {
    vec4 coord = vertebralFrame(p);
    vec3 q = coord.xyz;
    float seed = coord.w;
    float id = floor(p.z/1.138);
    float z = (id+0.5)*1.138;
    float farSide = sqrt(q.x*q.x+0.0013);
    float skew = q.z-0.247*q.y;
    float y = q.y;
    float h = 0.817+0.193*seed;
    float disc = length(vec3(q.x*0.89,y+0.041,q.z*0.781))-0.341;
    disc += 0.023*bell((q.z+0.231*farSide+0.091*y+0.331)*37.1);
    float flare = 0.037*smoothstep(0.811*h,h,y)+0.197*sq(sat(1.0-1.37*y));
    float ledge = 0.014*sin(q.x*34.1+id)+0.011*sin(q.z*31.1+z);
    float height = y-h+ledge+0.37*skew+0.13*q.x;
    float edge = farSide-0.059-flare+0.041*skew+0.013*sin(y*9.71+seed*12.31);
    float face = abs(skew)-0.161-0.073*seed-0.041*(1.0-smoothstep(0.431,0.711,y));
    float tower = -smoothMin(-edge,-face,0.091+0.081*flare);
    tower = -smoothMin(-tower,min(y,-height),0.057);
    float saddle = sq(min(farSide,1.0));
    float reach = 0.847+0.073*sin(3.21*z+q.x);
    float top = 0.439-0.771*saddle-0.131*smoothstep(0.521,0.861,farSide);
    vec3 local = vec3(max(farSide-reach,0.0),y-top,skew+0.091*farSide);
    float wing = length(local*vec3(1.0,1.0,0.579))-0.129+0.089*farSide;
    float lamina = smoothMin(tower,wing,0.157);
    float bone = smoothMin(disc,lamina,0.134);
    if (bone>0.079) { return bone; }
    float hollow = length(vec2(farSide-0.581,1.23*y-0.064))-0.196;
    float canal = length(vec2(q.x,y-0.397))-0.107;
    float pocket = min(hollow,canal);
    float pore = length(vec2((skew+0.031)*0.817,y-h+0.119))-0.051;
    float cut = -smoothMin(-bone,min(pore,pocket),0.031);
    return max(cut,abs(q.z)-0.543);
}
vec4 spire(vec3 eye, vec3 ray, vec4 back, float motion) {
    vec4 hit = back;
    float slope = ray.y+0.024*ray.z;
    float high = eye.y+eye.z*0.024-1.327-0.191*motion;
    if (slope >= 0.0 && high >= 0.0) { return hit; }
    vec2 zLimits = vec2(-1.0,100.0);
    if (motion<=0.0) {
        if (ray.z>0.051) {
            ivec2 tile = clamp(ivec2(floor(32.0*ray.xy/ray.z))+ivec2(48,40),ivec2(0),ivec2(95,79));
            zLimits = texelFetch(tilesTex,tile+ivec2(576,0),0).yz;
        }
        if (hit.a*ray.z<zLimits.x || zLimits.y<0.0) { return hit; }
    }
    float d = mix(0.09,0.0011,motion);
    if (high > 0.0) { d = max(d,-high/slope); }
    float farD = hit.a;
    if (motion>0.0) {
        // Follow the trench in height. Bound the chain by the outside
        // faces of its terminal centra rather than by a forward depth.
        vec3 origin = vec3(eye.x,eye.y+eye.z*0.024,eye.z);
        vec3 tangent = vec3(ray.x,slope,ray.z);
        vec2 span = boneSpan(vec3(-2.031,0.281,14.794)-origin,vec3(5.57,1.25,19.346),boneReciprocal(tangent),hit.a);
        if (span.x>=span.y) { return hit; }
        d = max(d,span.x);
        farD = span.y;
    }
    float polarity = 1.0;
    for (int i = 0; i < 239; i++) {
        vec3 p = eye+ray*d;
        if (motion<=0.0 && (i>=91 || d*ray.z>zLimits.y || p.z>34.1)) { break; }
        if (d>farD || (slope>0.0 && high+d*slope>0.0)) { break; }
        float lateral = abs(p.x-spine(p.z));
        float bound = max(lateral-1.39-0.431*motion,p.y-trench(p.z)-1.361);
        if (bound>0.21) { d += bound*0.667; continue; }
        float s = vertebra(p);
        if (s < 0.061) { s += 0.029*erosion*(noise2(vec2(p.x+0.361*p.z,p.y-0.517*p.z)*10.91)-0.467); }
        if (motion>0.0 && i==0 && s<0.0) { polarity = -1.0; }
        s *= polarity;
        if (s < 0.003+d*0.00039) {
            vec3 e = vec3(0.004,0.0,0.0);
            s = vertebra(p);
            vec3 norm = normalize(vec3(vertebra(p+e),vertebra(p+e.yxz),vertebra(p+e.yzx))-vec3(s));
            boneChart = vec4(vertebralFrame(p).xyz,-1.0);
            hit = vec4(norm*polarity,d);
            break;
        }
        float advance = (0.713-0.181*motion)*min(s,0.876);
        if (motion>0.0 && abs(ray.z)>0.000001) {
            // A neighbour has another centre, seed and tilt. Re-evaluate
            // on its side of the gap before stepping past its processes.
            float edge = fract(p.z/1.138);
            if (ray.z>0.0) { edge = 1.0-edge; }
            float crossing = (1.138*edge+0.001)/abs(ray.z);
            advance = mix(advance,min(advance,crossing),motion);
        }
        d += advance;
    }
    return hit;
}
vec3 ivory(vec3 p, vec3 normal, vec3 ray, float d, float t) {

    // Use arc length, radial offset and depth in the bone, so bundles
    // turn around the rib instead of stretching across the bend.
    vec3 uvw = boneChart.xyz;
    float web = 0.0;
    float collar = 0.0;
    float shadow = 0.0;
    if (boneChart.w > 0.5) {
        float cut = breachEdge(uvw.xy);
        web = erosion*(1.0-smoothstep(-0.241,0.131,cut+0.109*(calcite(p*7.341)-0.5)));
        collar = erosion*bell((cut-0.071)*7.13);
        shadow = erosion*bell((cut+0.13)*13.79)*smoothstep(0.711,2.551,uvw.y);
    }
    float low = calcite(p*2.47);
    float mid = calcite(p*9.71);
    float patches = 0.591*low+0.297*mid+0.112*calcite(p*34.1);
    float drift = 0.079*(mid-0.5)+0.173*(low-0.5);
    vec3 band = uvw+vec3(drift,0.0,0.711*drift);
    float fibers = calcite(band*vec3(59.71,3.37,51.431));
    float fine = 1.0-smoothstep(4.1,12.21,d);
    float grainLine = 0.491;
    float grit = 0.49;
    vec4 rimPit = vec4(0.0,0.0,0.0,1.0);
    vec4 finePit = rimPit;
    if (fine>0.0) {
        grainLine = mix(0.491,calcite(band*vec3(131.73,9.51,109.1)),fine);
        grit = mix(0.49,calcite(p*191.71),fine);
        rimPit = cancellous(p*4.171);
        finePit = cancellous(p*mix(16.87,11.391,max(0.0,boneChart.w)));
    }
    float c = calcite(p*19.73+vec3(0.11*fibers));
    float pit = smoothstep(0.719,0.841,c+0.17*(mid-0.47));
    float dent = smoothstep(0.581,0.761,fibers*0.51+0.491*grit);
    float striation = 0.49*fibers+0.331*grainLine+0.179*grit;
    vec3 grain = vec3(c-0.5,grit-0.5,striation-0.5);
    // Porous marrow exposed through large windows in the cortex.

    float boneMask = erosion*(1.0-smoothstep(5.1,12.21,d));
    float worn = max(web,smoothstep(0.477,0.667,low+0.131*(c-0.49)));
    float socket = boneMask*worn*(1.0-smoothstep(-0.119,0.031,rimPit.w));
    float shell = bell((rimPit.w+0.019)*17.3)*boneMask*worn;
    float cellular = 1.0-smoothstep(-0.149,0.037,finePit.w);
    float honey = cellular*boneMask*max(worn,socket);
    vec3 gradient = 3.13*shell*rimPit.xyz+2.21*boneMask*worn*bell(finePit.w*11.03)*finePit.xyz;
    vec3 n = normalize(normal+gradient-normal*dot(normal,gradient)+grain*(0.11+0.23*dent+0.33*pit)*erosion);
    float lower = 1.0-smoothstep(0.043,1.17,p.y+0.013*p.z);
    float crust = smoothstep(0.614,0.831,patches+0.059*lower+0.061*grit);
    vec3 material = mix(vec3(0.957,0.867,0.693),vec3(0.126,0.061,0.021),crust);
    float cavity = max(max(pit*0.29,dent*0.491)*erosion,max(socket,0.81*honey));
    float rust = smoothstep(0.481,0.697,patches+0.113*lower+0.059*shell);
    material *= mix(vec3(1.19,1.044,0.939),vec3(0.611,0.271,0.087),rust*erosion);
    float marrow = 1.0-smoothstep(-0.091,0.251,finePit.w);
    float voids = 0.127+0.873*max(cellular,marrow);
    material = mix(material,vec3(0.341,0.167,0.047)*(1.0-0.911*voids),web);
    material += vec3(1.347,1.031,0.761)*web*bell((finePit.w-0.201)*16.41);
    material += vec3(0.831,0.769,0.637)*(shell+collar);
    float crack = abs(uvw.x+0.049*low+0.019*mid-0.193*sin(1.47*uvw.y));
    material *= 1.0-0.817*bell(crack*113.1)*fine*erosion;
    material *= 1.0-0.39*bell((crack-0.023)*171.79)*erosion*striation;
    float porous = smoothstep(0.581,0.797,low+0.071*fibers);
    float hairline = bell(51.0*(fibers-0.417))*smoothstep(0.491,0.691,mid);
    material *= 1.0-erosion*(0.23*porous+0.71*hairline)*fine;
    material *= (0.469+0.393*grit+0.61*striation)*(1.0-0.81*cavity);
    vec3 l = subSun();
    float light = sat(dot(n,l));
    float rim = sq(1.0-sat(-dot(n,ray)));
    float ao = smoothstep(0.0,0.417,p.y-trench(p.z)+0.057);
    float encrust = smoothstep(0.11,0.641,lower*(0.47+1.21*patches))*smoothstep(0.43,1.37,abs(p.x-spine(p.z)));
    material = mix(material,vec3(0.076,0.041,0.013)*(0.39+2.47*grainLine),encrust);
    float weave = min(1.71,caustic(p))*(0.203+0.73*striation);
    vec3 spec = vec3(0.017,0.651,1.734)*(rim*light+0.33*sq(light))*weave;
    vec3 lamp = normalize(vec3(-0.291,0.431,-0.85));
    vec3 col = material*(vec3(0.138,0.211,0.281)*(0.41+sq(light))+vec3(0.411,1.861,2.819)*light*sunlight*weave);
    col += material*vec3(1.43,1.06,0.711)*sq(sat(dot(lamp,n)))*exp(-0.187*d);
    col += vec3(0.113,0.731,1.211)*material*sat(n.y+0.29)*bell((p.y-2.3)*0.87);
    col += vec3(0.087,1.297,2.71)*rim*sat(n.y+0.41)*grit;
    col += spec*(1.0-cavity)*(0.411+0.491*sunlight);
    col += vec3(0.837,1.197,1.76)*pow(sat(dot(l,reflect(ray,n))),16.0)*fibers;
    float shine = pow(sat(dot(n,normalize(l-ray))),mix(98.0,14.0,sat(0.53*porous+cavity)));
    col += vec3(0.637,1.28,1.65)*shine*shell*weave;
    float shade = 1.0;
    if (boneChart.w < -0.5) {
        // Measure the skylight lost inside each opening in vertebral
        // coordinates, including the side and upper foramina.
        float id = floor(p.z/1.138);
        float high = 0.817+0.193*hashCell(ivec2(vec2(id,31.0)));
        float axis = uvw.z-0.247*uvw.y;
        float hole = length(vec2((axis+0.031)*0.817,uvw.y-high+0.119));
        float side = length(vec2(abs(uvw.x)-0.581,1.23*uvw.y-0.064));
        float canal = length(vec2(uvw.x,uvw.y-0.397));
        float below = min(side-0.196,canal-0.107);
        float inside = 1.0-smoothstep(0.009,0.067,min(hole-0.051,below));
        shade = 1.0-0.819*inside;
        float line = uvw.x-0.73*uvw.y+0.241*axis+0.111*mid+0.031*c;
        float crackle = bell(161.1*(line-0.097))+0.741*bell(141.7*(line-0.079+0.021*fibers));
        float lip = 1.0-smoothstep(0.091,0.317,uvw.y);
        float stained = smoothstep(0.467,0.683,0.51*low+0.317*mid+0.173*grit+0.077*lip);
        col = mix(col,vec3(0.219,0.107,0.041)*(0.17+grainLine+dent)*ao,stained*lip*erosion);
        col *= 1.0-0.873*min(1.0,crackle)*erosion*fine;
    }
    float trabecula = 0.0;
    if (web>0.0) {
        float bridge = marrowSheet(p);
        trabecula = 1.0-smoothstep(0.017,0.347+0.091*fibers,bridge);
    }
    vec3 marrowLight = vec3(3.381,2.591,1.671)*trabecula*(0.141+0.91*striation)*(0.211+0.91*low);
    col = mix(col,0.067*col+vec3(0.091,0.029,0.007)*striation+marrowLight*(0.241+0.83*low+0.417*mid),web);
    return col*shade*(1.0-0.87*shadow)*(0.081+0.919*ao)*(1.0-0.793*cavity);
}


ivec2 lifeTile(vec3 ray) {
    vec3 axis = abs(ray);
    vec3 p = ray;
    int row = 0;
    if (axis.x>axis.z && axis.x>=axis.y) { p=ray.yzx; row=1; }
    if (axis.y>axis.z && axis.y>axis.x) { p=ray.zxy; row=2; }
    int side = 0;
    if (p.z<0.0) { side=1; }
    vec2 uv = (p.xy/abs(p.z)+vec2(1.0))*12.0;
    return clamp(ivec2(uv),ivec2(0),ivec2(23))+ivec2(672+side*24,row*24);
}

// The chimney tapers between rounded ends. Solve its sloped wall
// directly, including the exit when the eye crosses the mineral crust.
vec4 chimney(vec3 p, vec3 ray, vec3 axis, float r, float s, float limit) {
    float h = length(axis);
    vec3 up = axis/h;
    float base = -dot(p,up);
    float slope = dot(ray,up);
    vec3 x = -p-up*base;
    vec3 v = ray-up*slope;
    float dr = (s-r)/h;
    float radius = r+dr*base;
    float a = dot(v,v)-sq(dr*slope);
    float b = dot(v,x)-radius*dr*slope;
    float c = dot(x,x)-sq(radius);
    float disc = b*b-a*c;
    vec4 best = vec4(0.0,0.0,0.0,limit);
    if (disc>=0.0) {
        float q = -b-sqrt(disc);
        if (b<0.0) { q=-b+sqrt(disc); }
        for (int j = 0; j<2; j++) {
            float d = 0.0;
            if (j==0) {
                if (abs(q)<0.0000001) { continue; }
                d=c/q;
            } else {
                if (abs(a)<0.0000001) { continue; }
                d=q/a;
            }
            float u = base+d*slope;
            if (d<=0.001 || d>=best.a || u<0.0 || u>h) { continue; }
            vec3 n = normalize(x+v*d-up*dr*(r+dr*u));
            best=vec4(n,d);
        }
    }
    for (int j = 0; j<2; j++) {
        vec3 origin = p+float(j)*axis;
        float size = mix(r,s,float(j));
        float mid = dot(origin,ray);
        vec3 gap = mid*ray-origin;
        float delta = size*size-dot(gap,gap);
        if (delta<0.0) { continue; }
        for (int k = 0; k<2; k++) {
            float d = mid+(2.0*float(k)-1.0)*sqrt(delta);
            if (d<=0.001 || d>=best.a) { continue; }
            float u = base+d*slope;
            if ((j==0 && u<=0.0) || (j==1 && u>=h)) { best=vec4(normalize(ray*d-origin),d); }
        }
    }
    return best;
}

vec4 fish(vec3 eye, vec3 ray, vec4 a, vec4 b, vec4 hit, float i, float t, bool spatial) {
    vec3 center = 0.5*(a.xyz+b.xyz);
    vec3 dir = normalize(b.xyz-a.xyz);
    vec3 right = normalize(cross(dir,vec3(0.0,1.0,0.0)));
    vec3 up = cross(right,dir);
    vec3 v = center-eye;
    vec3 o = vec3(dot(v,dir),dot(v,up),dot(v,right));
    vec3 d = vec3(dot(ray,dir),dot(ray,up),dot(ray,right));
    float mid = dot(o,d);
    if ((!spatial && mid<0.0) || mid< -1.71*a.w || mid > hit.a+2.0*a.w || length(o-d*mid) > a.w*1.71) { return hit; }
    vec3 scale = vec3(1.0,3.817,5.891);
    vec3 rd = scale*d;
    vec3 ro = scale*o;
    float depth = dot(ro,rd)/dot(rd,rd);
    vec3 q = rd*depth-ro;
    float gap = sq(a.w)-dot(q,q);
    if (gap > 0.0) {
        float z = depth-sqrt(gap/dot(rd,rd));
        if (spatial && z<=0.001) { z=depth+sqrt(gap/dot(rd,rd)); }
        if (z < hit.a && (!spatial || z>0.001)) {
            vec3 n = (rd*z-ro)/a.w;
            float shimmer = pow(sat(0.81*n.y+0.51*sin(i+3.0*t)),6.0);
            vec3 silver = vec3(0.011,0.197,0.441)*(0.31+sq(n.y)+0.671*n.y);
            silver += vec3(1.413,2.981,4.631)*shimmer;
            float flank = bell((n.y+0.147)*7.13)*(1.0-sq(n.x));
            silver += vec3(0.521,1.317,1.437)*(0.53+shimmer)*flank;
            silver += vec3(0.241,0.431,0.471)*sat(-n.y-0.21);
            silver *= 1.0-0.94*bell(13.71*length(n.xy-vec2(0.711,0.217)));
            return vec4(mix(hit.rgb,marine(silver,z),0.88),z);
        }
    }
    float flap = 0.451*sin(7.0*t+i);
    if (abs(d.z+d.x*flap) < 0.001) { return hit; }
    float z = (o.z+flap*(o.x-a.w*0.831))/(d.z+d.x*flap);
    vec2 tail = (d.xy*z-o.xy)/a.w;
    float x = -tail.x-0.838;
    if ((!spatial || z>0.001) && x > 0.0 && x < 0.477+0.47*abs(tail.y) && abs(tail.y) < 0.661*x+0.031 && z < hit.a) {
        return vec4(mix(hit.rgb,vec3(0.079,0.319,0.591),0.63),z);
    }
    return hit;
}
vec4 traceColonies(vec3 eye, vec3 ray, vec4 behind, float t, bool spatial) {
    vec4 hit = behind;
    ivec2 tile = lifeTile(ray);
    int pages = 12;
    if (!spatial) {
        tile=clamp(ivec2(floor(32.0*ray.xy/ray.z))+ivec2(48,40),ivec2(0),ivec2(95,79));
        pages=6;
    }
    for (int g = pages-1; g>=0; g--) {
        int kind = g%6;
        ivec2 cell = tile+ivec2(48*g,0);
        if (!spatial) {
            float farZ = eye.z+hit.a*ray.z;
            if (g == 5 && farZ < 7.24) { continue; }
            if (g >= 2 && g < 5 && (farZ < 10.27 || ray.y < 0.0 || ray.x < 0.0)) { continue; }
            cell=tile+ivec2(96*g,0);
        }
        vec4 mask = texelFetch(tilesTex,cell,0);
        if (dot(mask,vec4(1.0)) < 0.5) { continue; }
        for (int k = 0; k < 4; k++) {
            uint bits = uint(mask[k]);
            for (int j = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                uint first = bits & (~bits+1u);
                int slot = int(floatBitsToUint(float(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                int i = g*96+k*24+slot;
                vec4 a = texelFetch(faunaTex,ivec2(0,i),0);
                vec4 b = texelFetch(faunaTex,ivec2(1,i),0);
                float f = float(i);
                if (kind >= 2 && kind < 5) {
                    hit = fish(eye,ray,a,b,hit,f,t,spatial);
                    continue;
                }
                if (!spatial && a.z-eye.z > hit.a*ray.z+1.747) { continue; }
                vec3 p = a.xyz-eye;
                vec3 axis = b.xyz-a.xyz;
                vec3 tangent = axis-ray*dot(ray,axis);
                float u = sat(-dot(p,tangent)/max(dot(tangent,tangent),0.00001));
                vec3 v = p+axis*u;
                if (kind < 2 && u < 0.99 && length(v-ray*dot(ray,v)) > 2.93*b.w) { continue; }
                if (kind < 2 && u > 0.99 && length(v-ray*dot(ray,v)) > 2.56*b.w) { continue; }
                if (kind < 2) {
                    vec3 bend = vec3(0.027*sin(3.18*f+t),0.014,0.037*cos(4.211*f+t));
                    vec3 curve = tangent+(bend-ray*dot(ray,bend))*(4.0-8.0*u);
                    vec3 start = v+4.0*u*(1.0-u)*bend;
                    u = sat(u-dot(curve,start)/max(0.0001,dot(curve,curve)));
                    v = p+axis*u+4.0*u*(1.0-u)*bend;
                }
                float z = dot(v,ray);
                vec3 gap = z*ray-v;
                float radius = length(gap);
                if (kind == 5) {
                    if (spatial) {
                        float extent = max(a.w,b.w)*1.36;
                        if (radius>extent || max(dot(p,ray),dot(p+axis,ray))< -extent || min(dot(p,ray),dot(p+axis,ray))>hit.a+extent) { continue; }
                    } else if (z < 0.0 || z > hit.a+a.w || radius > a.w*1.29) { continue; }
                    vec3 pt = eye+z*ray;
                    vec2 mineral = vec2(pt.x+0.41*pt.z,u*length(axis));
                    float shell = fbm(mineral*vec2(4.71,2.913));
                    float grain = noise2(mineral*31.37);
                    float ledge = bell(5.33*sin(7.11*mineral.y+1.71*shell+f));
                    float width = mix(a.w,b.w,u)*(0.217+0.691*shell+0.231*grain+0.18*ledge);
                    if (spatial || radius < width) {
                        float dist = z-sqrt(max(0.0,sq(width)-sq(radius)));
                        vec3 n = vec3(0.0);
                        if (spatial) {
                            float taper = width/mix(a.w,b.w,u);
                            vec4 wall = chimney(p,ray,axis,a.w*taper,b.w*taper,hit.a);
                            dist=wall.w;
                            n=wall.xyz;
                        } else { n=normalize(dist*ray-v); }
                        if (dist < hit.a) {
                            float rim = sq(1.0-sat(-dot(n,ray)));
                            vec3 stone = vec3(0.071,0.063,0.047)*grain*shell*sat(n.y+0.71);
                            stone += vec3(1.17,1.19,1.39)*grain*ledge*sat(n.y+0.71)*sq(shell);
                            stone += vec3(1.131,4.69,7.61)*rim*grain*sq(shell);
                            stone += vec3(0.151,0.431,0.711)*sq(grain)*shell;
                            hit = vec4(marine(stone,dist)*0.906,dist);
                        }
                    }
                    continue;
                }
                if (!spatial && (z < -0.131 || z > hit.a+0.43 || radius > b.w*2.51)) { continue; }
                float wrinkle = noise2(vec2(39.71*u,f));
                float girth = a.w*(0.519+0.276*wrinkle+0.23*sq(1.0-u));
                if (radius < girth) {
                    float dist = z-sqrt(max(0.0,sq(girth)-sq(radius)));
                    if (spatial && dist<=0.001) { dist=z+sqrt(max(0.0,sq(girth)-sq(radius))); }
                    if (dist < hit.a && (dist>0.09 || (spatial && dist>0.001))) {
                        vec3 n = normalize(dist*ray-v);
                        float fold = noise2(vec2(n.x*13.741+n.z*11.471,u*123.61));
                        float rib = (0.51+0.211*sin(u*171.0+1.871*sin(u*91.1)+2.37*n.x))*(0.417+0.37*wrinkle+0.841*fold);
                        float lit = sat(dot(n,vec3(-0.61,0.54,-0.361)));
                        vec3 shade = vec3(0.819,0.613,0.413)*(0.317+1.37*lit)*rib;
                        shade += vec3(0.083,0.101,0.141)*sat(n.y+0.21);
                        shade *= 0.17+0.83*smoothstep(0.0,0.49,u);
                        hit = vec4(marine(shade,dist),dist);
                    }
                }
                vec3 center = b.xyz-eye;
                float mid = dot(center,ray);
                if (spatial) {
                    if (mid< -2.19*b.w || mid>hit.a+2.19*b.w || length(center-mid*ray)>2.19*b.w) { continue; }
                } else if (mid < 0.04 || mid > hit.a+0.319 || length(center-mid*ray) > 2.14*b.w) { continue; }
                vec3 up = normalize(axis);
                vec3 right = normalize(cross(up,vec3(0.0,0.0,1.0)));
                vec3 lateral = cross(right,up);
                for (int l = 0; l < 13; l++) {
                    if (l>=8 && ((!spatial && a.z>6.917) || (spatial && mid>=12.0))) { break; }
                    float m = float(l);
                    float phi = m*2.399963+f+sin(t)*0.074;
                    vec3 side = right*cos(phi)+lateral*sin(phi);
                    float wave = current*0.33*sin(3.0*t+f+m);
                    vec3 stem = normalize(up*(1.061+0.511*sin(m+f))+side*(0.913+wave+0.229*cos(m*4.31+f)));
                    float s = dot(stem,ray);
                    float v0 = sat((s*mid-dot(stem,center))/(max(0.0001,1.0-s*s)*b.w*1.831));
                    vec3 arch = up*1.79;
                    for (int it = 0; it < 2; it++) {
                        vec3 branch = center+b.w*(stem*1.831*v0+arch*v0*(1.0-v0));
                        vec3 grad = stem*1.831+arch*(1.0-2.0*v0);
                        grad -= ray*dot(grad,ray);
                        v0 = sat(v0-dot(grad,branch)/(b.w*max(0.001,dot(grad,grad))));
                    }
                    vec3 pos = center+b.w*(stem*1.831*v0+arch*v0*(1.0-v0));
                    float depth = dot(pos,ray);
                    if (depth >= hit.a || depth <= 0.023) { continue; }
                    vec3 q = (depth*ray-pos)/b.w;
                    float spread = sin(3.1415926*v0);
                    float radial = length(q);
                    if (radial > 0.127+0.348*spread) { continue; }
                    // Draw alternating barbules from each side of the rachis.
                    // Integrate fine gaps into a translucent wash at distance.
                    float radiusB = (0.031+0.181*spread*(1.0-v0*0.47))*(1.0+0.37*step(6.917,a.z));
                    if (spatial) { radiusB=(0.031+0.181*spread*(1.0-v0*0.47))*(1.0+0.37*smoothstep(5.0,9.0,mid)); }
                    float rim = radial/radiusB;
                    if (rim > 1.19) { continue; }
                    float barb = noise2(vec2(19.73*rim+v0*1.97,f+m*7.11+v0*4.23));
                    float foot = sat(14.93*depth/(b.w*resolution.y));
                    float line = 4.17*rim-0.97*rim*rim+v0*(6.131+1.71*sin(m+f))+0.41*barb;
                    float fiber = abs(fract(line)-0.5);
                    float edge = 0.411-rim*0.251;
                    float hair = abs(fract(v0*39.71-3.74*rim+1.27*barb)-0.5);
                    float alpha = 1.0-smoothstep(edge-0.103,edge+0.109,fiber);
                    float vein = bell(14.73*rim);
                    alpha = max(vein,alpha*(0.931-0.511*smoothstep(0.16,0.47,hair)));
                    float coverage = mix(alpha,0.613-0.291*rim,foot)*(1.0-smoothstep(0.711,1.177,rim));
                    if (spatial && l>=8) { coverage*=1.0-smoothstep(6.91,12.0,mid); }
                    float glint = pow(sat(barb*1.14),7.0);
                    vec3 plume = vec3(4.71,0.014,0.007)*(0.129+0.693*barb)*(0.021+sq(v0+0.109))*plumes;
                    plume += vec3(0.977,0.241,0.099)*sq(rim)*glint;
                    plume += vec3(0.23,0.121,0.197)*(sq(rim)+vein)*v0*0.611;
                    hit = vec4(mix(hit.rgb,marine(plume,depth),coverage),mix(hit.a,depth,step(0.579,coverage)));
                }
            }
        }
    }
    return hit;
}

vec4 colonies(vec3 eye, vec3 ray, vec4 behind, float t) {
    float m = whaleView();
    if (m<=0.0) { return traceColonies(eye,ray,behind,t,false); }
    vec4 moved = traceColonies(eye,ray,behind,t,true);
    if (m>=1.0) { return moved; }
    return mix(traceColonies(eye,ray,behind,t,false),moved,m);
}

vec3 shotInk(vec3 eye, vec3 ray, vec4 hit, float t) {
    vec3 col = hit.rgb;
    float farZ = eye.z+hit.a*ray.z;
    if (farZ < 8.50 || ray.y < -0.323) { return col; }
    for (int i = 15; i >= 0; i--) {
        if (8.5+2.67*float(i) > farZ) { continue; }
        vec4 tip = texelFetch(faunaTex,ivec2(1,480+6*i),0);
        float z = (tip.z-eye.z)/ray.z;
        if (z > hit.a) { continue; }
        vec3 p = eye+z*ray-tip.xyz;
        if (p.y < -0.191) { continue; }
        float lift = max(0.0,p.y);
        float turn = log(1.1+lift);
        float width = 0.131+0.197*lift;
        float f = float(i);
        float x = p.x+0.071*lift+0.171*sin(3.61*turn+t+f)*smoothstep(0.0,0.791,lift);
        if (abs(x)>2.19*width) { continue; }
        // A widening train of overlapping sulphide clouds. The centre
        // moves upward by a whole number of repeated lobes per circuit.
        float flow = 5.71*turn-0.541-6.0*fract(time);
        float id = floor(flow);
        vec2 uv = vec2(x/width,flow-id);
        float rim = 1.0;
        float pair = 0.0;
        for (int j = 0; j < 4; j++) {
            float k = float(j)-1.0;
            float slot = id+k;
            float tag = slot-6.0*floor(slot/6.0);
            float rand = hashCell(ivec2(vec2(f+53.0,tag)));
            float offset = 0.671*(rand-0.5)+0.11*sin(t*2.0+tag*3.14159265);
            float d = length(vec2(uv.x-offset,(uv.y-k)*0.977))-0.64-0.27*rand;
            float fade = 1.0-smoothstep(1.11,1.91,abs(uv.y-k));
            rim = mix(rim,smoothMin(rim,d,0.31),fade);
            pair += fade*exp(-2.17*sq(d+0.79));
        }
        vec2 shift = vec2(0.741*sin(t),0.691*cos(t));
        vec2 q = vec2(0.871*uv.x+3.71*f,5.511*turn);
        float eddy = hazeNoise(q*1.37+shift);
        float plume = hazeNoise(q*3.17+vec2(1.93*eddy)+shift*2.0);
        float density = rim+0.931*(eddy-0.53)+0.537*(plume-0.51);
        float depth = 1.0-smoothstep(-0.271,0.371,density);
        float strength = smoothstep(-0.074,0.171,p.y)*depth*smoothstep(0.0,1.28,hit.a-z);
        vec3 cloud = vec3(0.0009,0.011,0.029)*(0.11+0.79*plume);
        float light = bell(3.671*(density+0.091))*smoothstep(0.21,0.817,eddy)*sat(0.63-0.47*uv.x);
        cloud += vec3(0.021,0.191,0.347)*light*sunlight;
        col = mix(col,cloud,strength*(0.741+0.241*sat(pair)));
    }
    return col;
}


// Each lobe follows the same rising logarithmic train as the authored
// spray. Its depth and thickness come from a finite ellipsoid, so it
// can be seen from above and through gaps between the chimneys.
vec3 ventClouds(vec3 eye, vec3 ray, vec4 hit, float t) {
    if (vents<=0.0) { return hit.rgb; }
    vec4 bins = texelFetch(tilesTex,lifeTile(ray)+ivec2(576,0),0);
    if (dot(bins,vec4(1.0))<0.5) { return hit.rgb; }
    float flow = 6.0*fract(time);
    float mass = 0.0;
    vec3 color = vec3(0.0);
    for (int lane = 0; lane<4; lane++) {
        uint bits = uint(bins[lane]);
        for (int b = 0; b<8; b++) {
            if (bits==0u) { break; }
            uint first = bits & (~bits+1u);
            bits=bits & (bits-1u);
            int i = 8*lane+int(floatBitsToUint(float(first)) >> 23u)-127;
            int index = 480+6*(i%16)+576*(i/16);
            vec3 tip = texelFetch(faunaTex,ivec2(1,index),0).xyz;
            vec3 origin = tip-eye;
            float f = float(i);
            float top = min(10.7,9.71-tip.y);
            float endY = hit.a*ray.y;
            if (max(0.0,endY)<origin.y-0.31 || min(0.0,endY)>origin.y+top+1.71) { continue; }
            for (int j = 0; j<16; j++) {
                float slot = float(j)-1.0-floor(flow);
                float angle = (slot+0.541+flow)/5.71;
                float lift = exp(angle)-1.1;
                if (lift<=0.0 || lift>=top) { continue; }
                float tag = slot-6.0*floor(slot/6.0);
                float rand = hashCell(ivec2(vec2(f+53.0,tag)));
                float width = 0.131+0.197*lift;
                float offset = 0.671*(rand-0.5)+0.11*sin(t*2.0+tag*3.14159265);
                float curl = 0.171*sin(3.61*angle+t+f)*smoothstep(0.0,0.791,lift);
                vec3 center = origin+vec3(width*offset-0.071*lift-curl,lift,width*0.37*sin(f+tag*3.17+t));
                float radius = width*(0.941+0.531*rand);
                vec3 scale = vec3(radius,0.221*(1.1+lift),radius);
                vec3 d = ray/scale;
                vec3 p = center/scale;
                float a = dot(d,d);
                float mid = dot(p,d)/a;
                vec3 radial = d*mid-p;
                float gap = 1.0-dot(radial,radial);
                if (gap<=0.0) { continue; }
                float halfLen = sqrt(gap/a);
                float lo = max(0.0,mid-halfLen);
                float hi = min(hit.a,mid+halfLen);
                if (hi<=lo) { continue; }
                vec3 q = d*(lo+0.371*(hi-lo))-p;
                vec2 uv = vec2(q.x+0.471*q.z+3.71*f,5.511*angle+q.y-0.73*q.z);
                vec2 shift = vec2(0.741*sin(t),0.691*cos(t));
                float eddy = hazeNoise(uv*1.37+shift);
                float plume = noise2(uv*4.17+vec2(1.93*eddy)+shift*2.0);
                float density = sqrt(1.0-gap)-0.731+0.931*(eddy-0.53)+0.537*(plume-0.51);
                float opacity = 1.0-smoothstep(-0.271,0.371,density);
                float fade = smoothstep(0.0,0.197,lift)*(1.0-smoothstep(0.77*top,top,lift));
                float weight = min(2.0,(hi-lo)/width)*opacity*fade*smoothstep(0.0,0.39,gap);
                vec3 cloud = vec3(0.0009,0.011,0.029)*(0.11+0.79*plume);
                float light = bell(3.671*(density+0.091))*smoothstep(0.21,0.817,eddy)*sat(0.63-0.47*q.x);
                cloud += vec3(0.021,0.191,0.347)*light*sunlight;
                mass+=weight;
                color+=cloud*weight;
            }
        }
    }
    return mix(hit.rgb,color/max(0.00001,mass),1.0-exp(-0.731*mass*smoothstep(0.0,0.141,vents)));
}

vec3 ink(vec3 eye, vec3 ray, vec4 hit, float t) {
    float m = whaleView();
    if (m<=0.0) { return shotInk(eye,ray,hit,t); }
    vec3 moved = ventClouds(eye,ray,hit,t);
    if (m>=1.0) { return moved; }
    return mix(shotInk(eye,ray,hit,t),moved,m);
}

// Follow the projected ray back from the bed through a line of shells.
// Each blue mussel is an inclined ellipsoid inside its own cell. Use
// its analytic gradient for the long reflection along the hinge.

vec4 shellBed(vec3 eye, vec3 ray, vec4 surface) {
    float live = whaleView();
    float stopT = surface.a;
    if (live<=0.0 && (stopT>8.71 || ray.y>0.131)) { return surface; }
    stopT = min(stopT,8.71);
    float vertical = ray.y+0.024*ray.z;
    if (live>0.0 && vertical>0.0) {
        float above = eye.y+0.024*eye.z;
        float maxT = (2.17-above)/max(0.00001,vertical);
        if (maxT<=0.0) { return surface; }
        stopT = mix(stopT,min(stopT,maxT),live);
    }
    vec3 foot = eye+stopT*ray;
    if (live<=0.0 && (foot.y>1.351 || foot.z>7.27)) { return surface; }
    float band = min(stopT,mix(0.713,8.71,live));
    vec3 entry = eye+(stopT-band)*ray;
    if (min(foot.z,entry.z)>7.27 || max(foot.z,entry.z)< -15.71) { return surface; }
    float endY = foot.y+0.024*foot.z;
    float entryY = entry.y+0.024*entry.z;
    if (live>0.0 && min(endY,entryY)>2.17) { return surface; }
    vec2 across = vec2(0.9510565,0.309017);
    vec2 along = vec2(-across.y,across.x);
    vec2 grid = vec2(4.77,3.21);
    vec2 uv = grid*vec2(dot(across,foot.xz),dot(along,foot.xz));
    vec2 dv = -grid*vec2(dot(across,ray.xz),dot(along,ray.xz));
    vec2 stepDir = vec2(1.0);
    if (dv.x < 0.0) { stepDir.x = -1.0; }
    if (dv.y < 0.0) { stepDir.y = -1.0; }
    vec2 cell = floor(uv);
    vec2 invD = vec2(1.0)/max(abs(dv),vec2(0.00001));
    vec2 wall = invD*(vec2(0.5)+stepDir*(cell+vec2(0.5)-uv));
    float nearT = stopT;
    vec3 point = vec3(0.0);
    vec3 normal = vec3(0.0);
    float coat = 0.0;
    int checks = 6+int(48.0*live);
    for (int j = 0; j < 54; j++) {
        if (j>=checks) { break; }
        vec2 id = cell;
        float next = min(wall.x,wall.y);
        if (wall.x < wall.y) { cell.x += stepDir.x; wall.x += invD.x; }
        else { cell.y += stepDir.y; wall.y += invD.y; }
        float seed = hashCell(ivec2(id));
        float rand = hashCell(ivec2(id+vec2(17.0,91.0)));
        vec2 center = (id+vec2(0.5)+0.073*(vec2(rand,seed)-vec2(0.5)))/grid;
        vec2 place = across*center.x+along*center.y;
        vec4 ground = seabed(place);
        float growth = smoothstep(0.041,0.637,ground.z+0.217*seed)*smoothstep(0.041,0.103,ground.z)*(1.0-smoothstep(4.369,6.31,place.y));
        if (ground.z > 0.041 && growth > 0.041) {
            float roll = hashCell(ivec2(id+vec2(43.0,113.0)));
            float shear = 0.819*(roll-0.5);
            float tilt = 0.857*(rand-0.5);
            vec3 r = vec3((0.049+0.023*rand)*growth,0.033+0.051*seed,0.101+0.041*seed);
            vec3 o = vec3((uv-center*grid)/grid,foot.y-ground.x+0.063-0.071*growth);
            vec3 origin = vec3(o.x-o.y*shear,o.z-o.y*tilt,o.y)/r;
            vec2 slope = -dv/grid;
            vec3 dir = vec3(slope.x-shear*slope.y,ray.y-tilt*slope.y,slope.y)/r;
            float a = dot(dir,dir);
            float b = dot(dir,origin);
            float dd = b*b-a*(dot(origin,origin)-1.0);
            if (live>0.0) {
                vec3 closePt = origin-dir*(b/a);
                dd = mix(dd,a*(1.0-dot(closePt,closePt)),live);
            }
            if (dd>0.0) {
                float t = (-b-sqrt(dd))/a;
                float at = stopT+t;
                if (at<nearT && at>mix(0.073,0.006,live) && t>-band) {
                    vec3 p = origin+dir*t;
                    vec3 m = p/r;
                    vec2 xz = across*m.x+along*(m.z-tilt*m.y-shear*m.x);
                    nearT = at;
                    normal = normalize(vec3(xz.x,m.y,xz.y));
                    point = p;
                    coat = roll;
                }
            }
        }
        if (next>band) { break; }
    }
    if (nearT >= stopT) { return surface; }
    float striae = noise2(vec2(19.31*point.z+7.11*point.y,point.x*12.711+61.11*coat));
    float flange = abs(point.x+0.17*point.z+0.811*(coat-0.5));
    float hinge = bell(27.1*flange);
    float ring = length(vec2(point.x,point.z+1.47));
    float grain = sin(56.71*ring+2.41*coat+2.17*striae);
    float rim = 1.0-sat(-dot(ray,normal));
    vec3 mirror = reflect(ray,normalize(normal+vec3(striae-0.5,0.0,grain)*0.097));
    float strip = bell((dot(mirror.xz,across)+0.17)*5.91)*sat(mirror.y+0.317);
    float flash = pow(sat(dot(mirror,subSun())),41.0);
    vec3 gloss = vec3(0.089,0.319,0.617)*strip*(0.631+0.127*grain)+vec3(0.739,1.211,1.991)*flash;
    vec3 nacre = vec3(0.024,0.047,0.079)*(0.517+0.079*grain+0.627*coat);
    nacre += vec3(0.331,0.171,0.073)*bell((ring-0.541)*11.71);
    nacre += vec3(0.091,0.241,0.411)*rim*rim;
    vec3 enamel = (gloss+nacre)*(0.371+0.793*striae)*(1.0-0.817*hinge)*sat(normal.y+0.581);
    float opacity = (1.0-smoothstep(0.451,0.697,stopT-nearT))*(1.0-smoothstep(7.31,8.67,stopT))*smoothstep(0.0,0.033,stopT-nearT);
    if (live>0.0) {
        float line = smoothstep(0.0,0.033,surface.a-nearT);
        float visible = line*(1.0-smoothstep(7.31,8.67,nearT));
        if (surface.a>8.71 || ray.y>0.131 || foot.y>1.351 || foot.z>7.27) { opacity = 0.0; }
        float boundary = smoothstep(0.0,0.081,band-(stopT-nearT));
        opacity = mix(opacity,visible*boundary,live);
    }
    return mix(surface,vec4(marine(enamel,nearT),nearT),opacity);
}

vec4 skeleton(vec3 eye, vec3 ray, float floorT, float t, float motion) {
    vec4 hit = ribs(eye,ray,floorT,motion);
    hit = spire(eye,ray,hit,motion);
    vec3 p = eye+hit.a*ray;
    vec3 color = vec3(0.0);
    if (hit.a < floorT) {
        color = marine(ivory(p,hit.xyz,ray,hit.a,t),hit.a);
    } else if (floorT < 98.0) {
        color = marine(gravel(p,ray,t,floorT),floorT);
        if (floorT>39.71 && whaleView()>0.0) {
            color = mix(color,deep(p,ray,99.0),whaleView()*smoothstep(39.71,57.71,floorT));
        }
    } else {
        float top = seaHit(eye/2.75,ray)*2.75;
        color = deep(eye+ray*top,ray,top);
        hit.a = min(hit.a,mix(top,min(99.0,(9.504-eye.y)/max(0.02,ray.y)),smoothstep(32.73,38.63,top)));
    }
    return vec4(color,hit.a);
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float t = tau();
    float floorT = hitBed(eye,ray);
    // Blend the two surface evaluations only while leaving the authored
    // framing, where the accelerated rib mask clips a few grazing rays.
    float sweep = whaleView();
    vec4 sediment = vec4(0.0);
    if (sweep<1.0) { sediment = skeleton(eye,ray,floorT,t,0.0); }
    if (sweep>0.0) {
        vec4 freeView = skeleton(eye,ray,floorT,t,1.0);
        sediment = mix(sediment,freeView,sweep);
    }
    vec4 valves = shellBed(eye,ray,sediment);
    vec4 object = colonies(eye,ray,valves,t);
    vec3 ambient = ink(eye,ray,object,t);
    return vec4(ambient+daylight(uv,object.a),object.a);
}

void main() { fragColor = draw(v_texCoord); }
