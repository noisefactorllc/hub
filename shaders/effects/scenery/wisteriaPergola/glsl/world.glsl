#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float blossom;
uniform float sunbeams;
uniform float breeze;
uniform float moss;
uniform float petals;
uniform float drift;
uniform float warmth;
uniform sampler2D gardenTex;
uniform sampler2D bedTex;
uniform sampler2D sprigsTex;
uniform sampler2D latticeTex;
uniform sampler2D occlusionTex;
uniform sampler2D lightTex;
uniform sampler2D softTex;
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

float clockPhase() { return 6.28318530718*fract(time); }
float residue(float x, float p) { return x-p*floor(x/p); }
// Only integral row names come through here. Division followed by
// fract can round a row down by one after the walk wraps.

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


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
float vineView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

float walk() {
    if (!rigChanged()) { return 24.0*fract(travel); }
    float advance = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5).z;
    return 24.0*fract(travel+advance/24.0);
}

float bendX(float z) {
    float a = z*0.2617993878;
    return 1.117*sin(a)-0.351*cos(2.0*a+0.45);
}

vec3 shotOrigin() {
    float t = clockPhase();
    return vec3(bendX(walk())+0.72*(drift-0.5)+0.055*sin(t),1.48+0.032*cos(2.0*t),0.0);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    float spine = bendX(walk());
    float lateral = eye.x-spine;
    float reach = 0.82+0.77*smoothstep(4.0,5.9,eye.y);
    float edge = max(0.0,abs(lateral)-0.62);
    eye.x = spine+sign(lateral)*(min(0.62,abs(lateral))+edge*reach/(reach+edge));
    eye.y = clamp(eye.y+1.18*smoothstep(2.31,3.89,eye.y),0.4,10.0);
    eye.z = 0.0;
    return eye;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    vec3 eye = shotOrigin();
    vec3 aim = vec3(bendX(walk()+10.0)+0.2*(eye.x-bendX(walk())),1.54,11.5);
    vec3 fwd = normalize(aim-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 localRay = normalize(0.82*fwd+film.x*right+film.y*cross(fwd,right));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 sun() { return normalize(vec3(0.883,1.0,0.937)); }

float field(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    float y = i.y-period*floor(i.y/period);
    float z = y+1.0;
    if (z>=period) { z=0.0; }
    return mix(mix(hashCell(ivec2(vec2(i.x,y))),hashCell(ivec2(vec2(i.x+1.0,y))),f.x),
               mix(hashCell(ivec2(vec2(i.x,z))),hashCell(ivec2(vec2(i.x+1.0,z))),f.x),f.y);
}
float periodic(vec2 p, float freq) { return field(p*freq,24.0*freq); }

vec4 filterbed(vec2 uv) {
    vec2 q = uv*vec2(512.0,768.0)-vec2(0.5);
    float col = q.x-255.5;
    float wing = max(0.0,abs(col)-319.5);
    if (wing>0.0) {
        q.x = 255.5+sign(col)*(319.5+2.0*wing/(1.0+sqrt(1.0+0.112*wing)));
    }
    q.x = clamp(q.x,-256.0,766.999);
    ivec2 a = ivec2(floor(q))+ivec2(256,0);
    vec2 f = fract(q);
    int y = a.y;
    int z = a.y+1;
    if (y<0) { y=767; }
    if (z>=768) { z=0; }
    vec4 l = texelFetch(bedTex,ivec2(a.x,y),0);
    vec4 r = texelFetch(bedTex,ivec2(a.x+1,y),0);
    vec4 s = texelFetch(bedTex,ivec2(a.x,z),0);
    vec4 t = texelFetch(bedTex,ivec2(a.x+1,z),0);
    return mix(mix(l,r,f.x),mix(s,t,f.x),f.y);
}
vec4 underfoot(vec2 xz) {
    vec2 st = vec2(clamp(xz.x/16.0+0.5,0.0011,0.9989),fract(xz.y/24.0));
    float u = xz.x/16.0+0.5;
    if (u==st.x) { return filterbed(st); }
    float live = vineView();
    if (live<=0.0) { return filterbed(st); }
    vec4 earth = filterbed(vec2(u,st.y));
    if (live>=1.0) { return earth; }
    return mix(filterbed(st),earth,live);
}

vec4 filtersoft(vec2 uv) {
    vec2 q = uv*vec2(512.0,160.0)-vec2(0.5);
    ivec2 a = ivec2(floor(q));
    vec2 f = fract(q);
    int y = a.y;
    int z = a.y+1;

    vec4 l = texelFetch(softTex,ivec2(a.x,y),0);
    vec4 r = texelFetch(softTex,ivec2(a.x+1,y),0);
    vec4 s = texelFetch(softTex,ivec2(a.x,z),0);
    vec4 t = texelFetch(softTex,ivec2(a.x+1,z),0);
    return mix(mix(l,r,f.x),mix(s,t,f.x),f.y);
}
vec4 filtergarden(vec2 uv) {
    vec2 q = uv*vec2(1024.0,320.0)-vec2(0.5);
    ivec2 a = ivec2(floor(q));
    vec2 f = fract(q);
    int y = a.y;
    int z = a.y+1;

    vec4 l = texelFetch(gardenTex,ivec2(a.x,y),0);
    vec4 r = texelFetch(gardenTex,ivec2(a.x+1,y),0);
    vec4 s = texelFetch(gardenTex,ivec2(a.x,z),0);
    vec4 t = texelFetch(gardenTex,ivec2(a.x+1,z),0);
    return mix(mix(l,r,f.x),mix(s,t,f.x),f.y);
}
vec4 atlas(float kind, vec2 uv, float footprint) {
    vec2 coord = vec2(96.0*kind,0.0)+uv*vec2(96.0,320.0);
    if (kind>=6.0) {
        float i = kind-6.0;
        vec2 cell = vec2(residue(i,2.0),floor(i*0.5));
        coord = vec2(576.0,0.0)+(cell+vec2(uv.x,1.0-uv.y))*vec2(224.0,160.0);
    }
    vec2 st = clamp(coord,vec2(1.01),vec2(1022.99,318.99))/vec2(1024.0,320.0);
    if (footprint<0.91) { return filtergarden(st); }
    if (footprint>1.97) { return filtersoft(st); }
    return mix(filtergarden(st),filtersoft(st),smoothstep(0.91,1.97,footprint));
}
vec4 filterlight(vec2 uv) {
    vec2 q = uv*vec2(432.0,864.0)-vec2(0.5);
    ivec2 a = ivec2(floor(q));
    vec2 f = fract(q);
    int y = a.y;
    int z = a.y+1;
    a.x += 296;
    if (y<0) { y=863; }
    if (z>=864) { z=0; }
    vec4 l = texelFetch(lightTex,ivec2(a.x,y),0);
    vec4 r = texelFetch(lightTex,ivec2(a.x+1,y),0);
    vec4 s = texelFetch(lightTex,ivec2(a.x,z),0);
    vec4 t = texelFetch(lightTex,ivec2(a.x+1,z),0);
    return mix(mix(l,r,f.x),mix(s,t,f.x),f.y);
}
vec4 shaft(vec3 p) {
    vec2 floorPoint = p.xz-sun().xz*(p.y/sun().y);
    vec2 st = vec2(clamp(floorPoint.x/12.0+0.5,0.0012,0.9988),fract(floorPoint.y/24.0));
    float movement = vineView();
    if (movement<=0.0 || abs(floorPoint.x)<5.97) { return filterlight(st); }
    // Invert the coarser spacing outside the original garden strip.
    float flank = max(0.0,abs(floorPoint.x)-7.0);
    float x = min(7.0,abs(floorPoint.x))+2.0*flank/(1.0+sqrt(1.0+2.92*flank));
    vec4 dapple = filterlight(vec2(0.5+sign(floorPoint.x)*min(14.20,x)/12.0,st.y));
    if (movement>=1.0) { return dapple; }
    return mix(filterlight(st),dapple,movement);
}

ivec2 tileFor(vec3 ray) {
    if (vineView()>0.0) {
        // Pack signed Z, X and Y sectors in each page. Divide only
        // by the largest ray component, even at a transverse seam.
        vec3 a = abs(ray);
        vec3 q = ray;
        int face = 0;
        if (a.x>a.z && a.x>=a.y) { q=ray.yzx; face=1; }
        if (a.y>a.z && a.y>a.x) { q=ray.zxy; face=2; }
        int row = 0;
        if (q.z<0.0) { row=24; }
        vec2 uv = (q.xy/abs(q.z)+vec2(1.0))*vec2(13.0,12.0);
        return ivec2(face*26,row)+clamp(ivec2(floor(uv)),ivec2(0),ivec2(25,23));
    }

    vec2 slope = ray.xy/max(0.0001,abs(ray.z));
    return clamp(ivec2(floor(slope*vec2(16.0,16.0)))+ivec2(40,24),ivec2(0),ivec2(79,47));
}

float vineHash3(ivec3 p) {
    uint h = (uint(p.x) * 1597334677u) ^ (uint(p.y) * 3812015801u) ^ (uint(p.z) * 2798796415u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float vineNoise3(vec3 p) {
    ivec3 i = ivec3(floor(p));
    vec3 f = fract(p);
    f = f * f * (vec3(3.0) - 2.0 * f);
    float n00 = mix(vineHash3(i), vineHash3(i + ivec3(1, 0, 0)), f.x);
    float n10 = mix(vineHash3(i + ivec3(0, 1, 0)), vineHash3(i + ivec3(1, 1, 0)), f.x);
    float n01 = mix(vineHash3(i + ivec3(0, 0, 1)), vineHash3(i + ivec3(1, 0, 1)), f.x);
    float n11 = mix(vineHash3(i + ivec3(0, 1, 1)), vineHash3(i + ivec3(1, 1, 1)), f.x);
    return mix(mix(n00, n10, f.y), mix(n01, n11, f.y), f.z);
}

float vineFbm3(vec3 q) {
    vec3 p = q;
    float a = 0.52;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a * vineNoise3(p);
        p = vec3(
            1.62 * p.x - 1.18 * p.z,
            1.94 * p.y + 0.36 * p.x + 0.34 * p.z,
            1.18 * p.x + 1.62 * p.z
        ) + vec3(5.31, 3.17, 7.13);
        a *= 0.5;
    }
    return v;
}

float vineCylDist(vec2 oc, vec2 dirXZ, float rad) {
    float lenOc = length(oc);
    vec2 safeOc = oc;
    if (lenOc > rad * 0.86) { safeOc = oc * (rad * 0.86 / max(lenOc, 0.0001)); }
    float b = dot(safeOc, dirXZ);
    float c2 = dot(safeOc, safeOc) - rad * rad;
    return max(0.5, -b + sqrt(max(0.0, b * b - c2)));
}

vec3 vineHazeCol(vec3 ray) {
    vec3 sunDir = sun();
    float warm = pow(sat(dot(ray, sunDir)), 6.0);
    float halo = exp(-14.5 * sq(ray.y - 0.085));
    float t = clockPhase();
    vec3 sway = vec3(0.09 * sin(t), 0.0, 0.09 * cos(t));
    float foliage = 0.24 + 0.48 * vineFbm3(ray * 6.4 + sway);
    vec3 sunLow = normalize(vec3(0.283, 0.143, 0.948));
    float disk = exp(-36.0 * dot(ray - sunLow, ray - sunLow));
    vec3 grove = mix(vec3(0.024, 0.041, 0.015), vec3(0.235, 0.242, 0.132), halo * foliage);
    return grove + vec3(0.49, 0.371, 0.231) * (warm + 0.57 * disk);
}

vec3 skyRest(vec3 ray) {
    float lift = smoothstep(-0.07,0.39,ray.y);
    float v = noise2(ray.xy*3.17)+0.61*noise2(ray.xy*11.7)+0.42*noise2(ray.xy*43.1)+0.27*noise2(ray.xy*117.0);
    float hole = smoothstep(1.37,1.76,v);
    float flare = pow(sat(dot(ray,sun())),8.0);
    return vec3(0.023,0.029,0.009)*(0.57+0.61*v)+vec3(0.731,0.69,0.39)*(0.51+2.7*flare)*lift*hole;
}

vec3 skyWorld(vec3 ray) {
    vec3 eye = camera();
    vec3 sunDir = sun();
    float t = clockPhase();
    float sunDot = dot(ray, sunDir);
    float sunDist = length(ray - sunDir);
    float flare = pow(sat(sunDot), 8.0);
    vec3 mistSway = vec3(0.08 * sin(t), 0.03 * cos(t), 0.08 * cos(t));
    float skyMist = vineFbm3(ray * 3.1 + mistSway);
    vec3 zenithAir = mix(vec3(0.42, 0.49, 0.31), vec3(0.34, 0.47, 0.54), smoothstep(0.18, 0.92, ray.y));
    vec3 springSky = mix(vec3(0.56, 0.54, 0.34), zenithAir, smoothstep(0.04, 0.55, ray.y));
    springSky *= 0.82 + 0.34 * skyMist;
    springSky += vec3(0.88, 0.72, 0.38) * (0.38 * pow(sat(sunDot * 0.5 + 0.5), 4.0) + 1.35 * exp(-14.0 * sunDist) + 2.1 * exp(-1800.0 * sq(sunDist)));
    vec3 c = springSky;

    // Surrounding 360 Japanese cedar and garden hillside grove (exact integer azimuth rings).
    float rh = length(ray.xz);
    vec2 dirXZ = vec2(0.0, 1.0);
    if (rh > 0.0001) { dirXZ = ray.xz / rh; }
    vec2 sunXZ = normalize(sunDir.xz);
    float ringElev = 1.0 - smoothstep(0.48, 0.82, ray.y);
    float ringLow = smoothstep(-0.55, -0.08, ray.y);
    if (ringElev > 0.001 && ringLow > 0.001 && rh > 0.04) {
        for (int i = 0; i < 3; i++) {
            float id = float(i);
            float rDist = 44.0 - 10.0 * id;
            float rCount = 48.0 - 10.0 * id;
            float rArc = 6.28318530718 * rDist / rCount;
            float distXZ = vineCylDist(eye.xz, dirXZ, rDist);
            vec2 hitXZ = eye.xz + dirXZ * distXZ;
            float py = eye.y + distXZ * (ray.y / rh);
            float ang = atan(hitXZ.x, hitXZ.y);
            float leanFrac = (0.045 * sin(id * 9.7) * py + 4.31 * id) / (rCount * rArc);
            float rSlot = fract(ang * 0.15915494309 + leanFrac) * rCount;
            float rk = floor(rSlot);
            float rShift = vineHash3(ivec3(int(rk), i, 7));
            float rLocal = (rSlot - rk - 0.5) * rArc;
            float rEnv = 1.0 - smoothstep(0.36 * rArc, 0.48 * rArc, abs(rLocal));
            float rx = rLocal - (rShift - 0.5) * 1.35 + 0.12 * sin(0.41 * py + id);
            float trunkW = (0.28 + 0.36 * rShift) * (1.0 - 0.22 * smoothstep(2.0, 18.0, py));
            float bark = vineNoise3(vec3(rx * 5.8 + rk * 4.7, py * 0.65, id * 3.1));
            float trunkMask = (1.0 - smoothstep(trunkW - 0.08, trunkW + 0.09, abs(rx) + 0.16 * (bark - 0.5))) * rEnv;
            float topCut = 1.0 - smoothstep(14.5 + 4.5 * rShift, 20.5 + 4.5 * rShift, py);
            trunkMask *= topCut;
            float leafNoise = vineFbm3(vec3(hitXZ * 0.16, py * 0.22) + mistSway * 0.6);
            float crownShift = vineNoise3(vec3(hitXZ * 0.09, id * 3.7 + 1.3));
            float crownBand = smoothstep(2.4 + 1.8 * crownShift, 6.5 + 2.0 * crownShift, py) * (1.0 - smoothstep(16.0, 23.0, py));
            float crownCov = smoothstep(0.36, 0.68, leafNoise + 0.22 * (1.0 - id * 0.25)) * crownBand;
            float bushCov = smoothstep(0.34, 0.66, leafNoise + 0.18) * (1.0 - smoothstep(1.8, 5.2, py)) * smoothstep(-5.5, -0.5, py);
            float sunSide = sat(dot(-normalize(hitXZ), sunXZ) * 0.5 + 0.5);
            vec3 trunkCol = mix(vec3(0.032, 0.025, 0.015), vec3(0.088, 0.067, 0.035), bark);
            trunkCol += vec3(0.11, 0.082, 0.034) * sunSide * bark;
            vec3 leafCol = mix(vec3(0.021, 0.036, 0.010), vec3(0.125, 0.158, 0.032), leafNoise);
            leafCol += vec3(0.18, 0.165, 0.048) * (0.25 + 0.75 * sunSide) * smoothstep(0.45, 0.78, leafNoise);
            float fogMix = mix(0.58, 0.16, id * 0.5);
            vec3 hazeTint = mix(vec3(0.14, 0.17, 0.09), vec3(0.34, 0.31, 0.18), sat(sunDot * 0.5 + 0.5));
            vec3 layerCol = mix(leafCol, trunkCol, sat(trunkMask * 0.92));
            layerCol = mix(layerCol, hazeTint, fogMix);
            float cov = max(trunkMask, max(crownCov * (0.72 + 0.12 * id), bushCov * 0.85)) * ringElev * ringLow;
            c = mix(c, layerCol, cov * (0.58 + 0.16 * id));
        }
    }

    // Pinch-free overhead leafy canopy lattice for upper and zenith views.
    float topMask = smoothstep(0.16, 0.52, ray.y);
    if (topMask > 0.001) {
        vec2 domeP = ray.xz / (0.42 + max(0.0, ray.y));
        vec2 leafShift = vec2(0.06 * sin(t), 0.06 * cos(t));
        float v = vineNoise3(ray * 3.8 + mistSway) + 0.61 * vineNoise3(vec3(domeP * 6.8 + leafShift, 1.7)) + 0.42 * vineNoise3(vec3(domeP * 19.5 - leafShift, 3.3)) + 0.27 * vineNoise3(vec3(domeP * 47.0, 5.1));
        float hole = smoothstep(1.24, 1.72, v);
        vec3 canopyLeaf = vec3(0.026, 0.038, 0.011) * (0.58 + 0.68 * v) + vec3(0.16, 0.17, 0.045) * smoothstep(0.95, 1.45, v) * (0.4 + 0.6 * flare);
        vec3 canopySky = mix(c, vec3(0.731, 0.69, 0.39) * (0.55 + 1.85 * flare), 0.45);
        vec3 overhead = mix(canopyLeaf, canopySky, hole);
        c = mix(c, overhead, topMask * 0.88);
    }

    // Continuous mossy garden floor undergrowth below horizon (prevents void on high/side views).
    float belowMask = smoothstep(-0.02, 0.26, -ray.y);
    if (belowMask > 0.001) {
        float underN = vineFbm3(ray * 8.5 + vec3(1.7, 0.0, 2.3));
        vec3 mossFloor = mix(vec3(0.024, 0.036, 0.012), vec3(0.095, 0.118, 0.032), underN);
        mossFloor += vec3(0.14, 0.12, 0.042) * smoothstep(0.55, 0.85, underN);
        c = mix(c, mossFloor, belowMask * 0.86);
    }

    // Soft horizon mist weld matching airWorld() haze.
    float horMist = exp(-20.0 * sq(ray.y - 0.03));
    c = mix(c, vineHazeCol(ray), horMist * 0.56);
    return c;
}

vec3 sky(vec3 ray) {
    float view = vineView();
    if (view <= 0.0) { return skyRest(ray); }
    if (view >= 1.0) { return skyWorld(ray); }
    return mix(skyRest(ray), skyWorld(ray), view);
}

vec3 airRest(vec3 color, float z, vec3 ray) {
    float f = smoothstep(3.91,21.0,z);
    float warm = pow(sat(dot(ray,sun())),6.0);
    float halo = exp(-19.1*sq(ray.y-0.091));
    vec2 slope = ray.xy/max(0.19,abs(ray.z));
    vec2 leaves = vec2(slope.x*11.73+camera().x*0.37,slope.y*17.0);
    float foliage = 0.191+0.331*noise2(leaves)+0.17*noise2(leaves*5.31)+0.091*noise2(leaves*11.7);
    float disk = exp(-43.0*dot(ray.xy-vec2(0.283,0.143),ray.xy-vec2(0.283,0.143)));
    vec3 grove = mix(vec3(0.021,0.037,0.014),vec3(0.227,0.231,0.129),halo*foliage);
    vec3 fog = grove+vec3(0.49,0.371,0.231)*(warm+0.57*disk);
    return mix(color,fog,f);
}

vec3 airWorld(vec3 color, float z, vec3 ray) {
    float f = smoothstep(4.5, 25.5, z) * (1.0 - 0.55 * smoothstep(0.28, 0.85, ray.y));
    vec3 fog = vineHazeCol(ray);
    return mix(color, fog, f);
}

vec3 air(vec3 color, float z, vec3 ray) {
    float view = vineView();
    if (view <= 0.0) { return airRest(color, z, ray); }
    if (view >= 1.0) { return airWorld(color, z, ray); }
    return mix(airRest(color, z, ray), airWorld(color, z, ray), view);
}


// Clip timber at the near plane as the camera rises through the trellis.
float timberHit(vec3 o, vec3 d, vec3 e, float shape, float limit) {
    vec3 inv = (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.00000001));
    vec3 a = (-e-o)*inv;
    vec3 b = (e-o)*inv;
    vec3 lo = min(a,b);
    vec3 hi = max(a,b);
    float entry = max(max(lo.x,lo.y),lo.z);
    float exitT = min(min(hi.x,hi.y),hi.z);
    if (entry>exitT || exitT<=0.001 || entry>=limit) { return limit; }
    if (shape!=1.0) {
        float radial = dot(d.xy,d.xy);
        if (radial<0.000000000001) {
            if (dot(o.xy,o.xy)>e.x*e.x) { return limit; }
            entry=lo.z;
            exitT=hi.z;
        } else {
            float t = -dot(o.xy,d.xy)/radial;
            vec2 q = o.xy+t*d.xy;
            float disc = (e.x*e.x-dot(q,q))/radial;
            if (disc<0.0) { return limit; }
            entry=max(t-sqrt(disc),lo.z);
            exitT=min(t+sqrt(disc),hi.z);
        }
        if (entry>exitT || exitT<=0.001 || entry>=limit) { return limit; }
    }
    float result = entry;
    if (result<=0.001) { return limit; }
    if (shape==2.0 && abs(o.z+result*d.z)>e.z-e.x) {
        float endZ = clamp(o.z+result*d.z,-e.z+e.x,e.z-e.x);
        vec3 off = o-vec3(0.0,0.0,endZ);
        float at = -dot(off,d);
        vec3 q = off+d*at;
        float chord = e.x*e.x-dot(q,q);
        if (chord<0.0) { return limit; }
        result=at-sqrt(chord);
        if (result<=0.001) { result=at+sqrt(chord); }
    }
    if (result<=0.001) { return limit; }
    return min(result,limit);
}

// The branch plane follows the trunk grain so its orientation persists
// across row index changes at the end of a bay.
vec3 branchSpread(vec4 u, vec4 w) {
    float angle = 31.73*u.w+6.41*w.w;
    return vec3(cos(angle),0.0,sin(angle));
}
vec3 limbOffset(vec3 spread, float limb) {
    if (limb<0.5) { return vec3(0.0,0.317,0.0); }
    if (limb<1.5) { return 1.121*spread+vec3(0.0,-0.391,0.0); }
    return -0.953*spread+vec3(-0.373*spread.z,-0.711,0.373*spread.x);
}

// Return distance and part of the crown. Matte cutouts break up the
// exterior of each clump, with a second surface behind its thin edge.
vec2 treeTop(vec3 origin, vec3 ray, vec4 u, vec4 w, float size, float limit) {
    vec3 spread = branchSpread(u,w);
    vec2 best = vec2(limit,0.0);
    for (int k = 0; k<3; k++) {
        float limb = float(k);
        vec3 tip = limbOffset(spread,limb)*size;
        if (k>0) {
            vec3 base = -w.xyz*((1.391+0.173*limb)*size);
            vec3 line = tip-base;
            vec3 axis = normalize(line);
            vec3 rel = origin-base;
            vec3 left = normalize(cross(spread,vec3(0.0,1.0,0.0)));
            vec3 side = normalize(cross(axis,left));
            left=cross(side,axis);
            float halfLen = 0.5*length(line);
            vec3 o = vec3(dot(rel,left),dot(rel,side),dot(rel,axis)-halfLen);
            vec3 d = vec3(dot(ray,left),dot(ray,side),dot(ray,axis));
            float width = u.w*size*0.531;
            float hit = timberHit(o,d,vec3(width,width,halfLen+width),2.0,best.x);
            if (hit<best.x) { best=vec2(hit,3.0+limb); }
        }
        vec3 r = vec3(0.811+u.w,0.931+u.w,0.827+u.w)*size;
        vec3 v = (origin-tip)/r;
        vec3 d = ray/r;
        float inv = 1.0/dot(d,d);
        float mid = -dot(v,d)*inv;
        vec3 q = v+mid*d;
        float ellipse = dot(q,q);
        if (ellipse>=1.0) { continue; }
        float chord = sqrt((1.0-ellipse)*inv);
        if (mid+chord<=0.001 || mid-chord>=best.x) { continue; }
        for (int j = 0; j<2; j++) {
            float hit = mid+(float(j)*2.0-1.0)*chord;
            if (hit<=0.001 || hit>=best.x) { continue; }
            vec3 p = v+hit*d;
            vec2 uv = p.xy+vec2(0.61,-0.77)*p.z+vec2(7.63*w.w,limb);
            float gap = 0.41*noise2(uv*3.77)+0.27*noise2(uv*23.1)+0.32*noise2(uv*89.1);
            if (gap<0.271+0.33*ellipse*ellipse) { continue; }
            best=vec2(hit,6.0+limb);
            break;
        }
    }
    return best;
}
vec3 carpentry(vec3 eye, vec3 ray, float limit) {
    float motion = vineView();
    vec3 best = vec3(limit,-1.0,0.0);
    ivec2 tile = tileFor(ray);
    for (int g = 0; g < 4; g++) {
        vec4 data = texelFetch(occlusionTex,tile+ivec2(0,1152+48*g),0);
        for (int k = 0; k < 4; k++) {
            uint bits = uint(data[k]);
            for (int l = 0; l < 24; l++) {
                if (bits==0u) { break; }
                uint first = bits & (~bits+1u);
                int slot = int(floatBitsToUint(float(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                int i = 96*g+24*k+slot;
                vec4 center = texelFetch(latticeTex,ivec2(0,i),0);
                vec4 u = texelFetch(latticeTex,ivec2(1,i),0);
                vec4 v = texelFetch(latticeTex,ivec2(2,i),0);
                vec4 w = texelFetch(latticeTex,ivec2(3,i),0);

                if (motion>0.0) {
                    vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                    vec3 extent = vec3(u.w,v.w,w.w);
                    float reach = abs(u.z)*u.w+abs(v.z)*v.w+abs(w.z)*w.w+0.003;
                    if (center.w==3.0) { reach+=2.31*motion; }
                    float farZ = ray.z*min(24.0,best.x);
                    float lowZ = min(0.0,farZ)-reach;
                    float highZ = max(0.0,farZ)+reach;
                    float z = center.z+24.0*ceil((lowZ-center.z)/24.0);
                    for (int copyID = 0; copyID<2; copyID++) {
                        if (z>highZ) { break; }
                        vec3 rel = eye-vec3(center.xy,z);
                        vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                        float hit = timberHit(o,d,extent,center.w,min(best.x,24.0));
                        if (hit>0.28*motion && hit<min(best.x,24.0)) { best=vec3(hit,float(i),center.w); }
                        if (center.w==3.0 && motion>0.0001) {
                            vec3 top = rel-w.xyz*w.w;
                            float nearT = clamp(-dot(top,ray),0.0,min(best.x,24.0));
                            vec3 nearP = top+ray*nearT;
                            if (dot(nearP,nearP)<6.25*motion*motion) {
                                vec2 twig = treeTop(top,ray,u,w,motion,min(best.x,24.0));
                                if (twig.x<min(best.x,24.0)) { best=vec3(twig.x,float(i),twig.y); }
                            }
                        }
                        z+=24.0;
                    }
                    continue;
                }
                if (ray.z<0.0 && center.z>=0.0) { center.z -= 24.0; }
                vec3 rel = eye-center.xyz;
                vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                vec3 extent = vec3(u.w,v.w,w.w);
                vec3 inv = (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.000001));
                vec3 l1 = (-extent-o)*inv;
                vec3 l2 = (extent-o)*inv;
                vec3 lo = min(l1,l2);
                vec3 hi = max(l1,l2);
                float fromT = max(lo.x,lo.y);
                float toT = min(hi.x,hi.y);
                if (center.w!=1.0) {
                    float f = max(0.0000001,dot(d.xy,d.xy));
                    float t = -dot(o.xy,d.xy)/f;
                    vec2 q = o.xy+t*d.xy;
                    float disc = (u.w*u.w-dot(q,q))/f;
                    if (disc<0.0) { continue; }
                    fromT = t-sqrt(disc);
                    toT = t+sqrt(disc);
                }
                float hit = max(fromT,lo.z);
                if (center.w==2.0 && abs(o.z+hit*d.z)>extent.z-extent.x) {
                    float endZ = clamp(o.z+hit*d.z,-extent.z+extent.x,extent.z-extent.x);
                    vec3 off = o-vec3(0.0,0.0,endZ);
                    float at = -dot(off,d);
                    vec3 q = off+d*at;
                    float chord = extent.x*extent.x-dot(q,q);
                    if (chord<0.0) { continue; }
                    hit = at-sqrt(chord);
                }
                if (hit>0.001 && hit<min(best.x,min(toT,hi.z))) {
                    best = vec3(hit,float(i),center.w);
                }
            }
        }
    }
    return best;
}

vec3 cedar(vec3 hit, vec3 p) {
    int i = int(hit.y);
    vec3 rel = p-texelFetch(latticeTex,ivec2(0,i),0).xyz;
    vec4 u = texelFetch(latticeTex,ivec2(1,i),0);
    vec4 v = texelFetch(latticeTex,ivec2(2,i),0);
    vec4 w = texelFetch(latticeTex,ivec2(3,i),0);
    if (rel.z< -12.0) { rel.z += 24.0; }
    if (rel.z>12.0) { rel.z-=24.0; }
    if (hit.z>=6.0) {
        float size = max(0.0001,vineView());
        vec3 tip = limbOffset(branchSpread(u,w),hit.z-6.0)*size;
        vec3 r = vec3(0.811+u.w,0.931+u.w,0.827+u.w)*size;
        vec3 oak = (rel-w.xyz*w.w-tip)/r;
        vec2 uv = oak.xy+vec2(0.61,-0.77)*oak.z+vec2(7.63*w.w,hit.z-6.0);
        float clump = noise2(uv*3.77);
        float grain = noise2(uv*23.1);
        float tipLight = noise2(uv*89.1);
        vec2 coords = vec2(0.037)+0.926*fract(uv*vec2(0.77,0.58));
        vec4 leaf = atlas(8.0,coords,hit.x*121.0*rigFov()/resolution.y);
        float shade = sat(-0.337+0.391*clump+0.47*grain+0.57*tipLight);
        vec3 pigment = mix(vec3(0.021,0.039,0.007),vec3(0.23,0.249,0.031),shade);
        pigment=pigment*(1.0-0.69*leaf.w)+0.69*leaf.rgb;
        vec4 skyLeaf = shaft(p+vec3(0.0,0.0,walk()));
        float sunward = sat(0.391+0.61*dot(oak,sun()));
        vec3 light = vec3(0.39+0.57*skyLeaf.w+0.47*skyLeaf.y)+vec3(3.71,2.79,1.71)*skyLeaf.x*sunward;
        return pigment*light*(0.237+0.339*sunward);
    }
    vec3 q = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    vec3 n = u.xyz*q.x+v.xyz*q.y;
    if (hit.z==2.0) { n += w.xyz*(q.z-clamp(q.z,-w.w+u.w,w.w-u.w)); }
    if (hit.z==1.0) {
        vec3 d = abs(q)/vec3(u.w,v.w,w.w);
        n = u.xyz*q.x;
        if (d.y>d.x) { n=v.xyz*q.y; }
        if (d.z>max(d.x,d.y)) { n=w.xyz*q.z; }
    }

    if (hit.z==4.0 || hit.z==5.0) {
        float size = vineView();
        float limb = hit.z-3.0;
        vec3 base = -w.xyz*((1.391+0.173*limb)*size);
        vec3 line = limbOffset(branchSpread(u,w),limb)*size-base;
        vec3 branch = rel-w.xyz*w.w-base;
        n=branch-line*clamp(dot(branch,line)/dot(line,line),0.0,1.0);
    }
    if ((hit.z==0.0 || hit.z==3.0) && abs(q.z)>w.w-0.0001) {
        n=mix(n,sign(q.z)*w.xyz*u.w,vineView());
    }
    n = normalize(n+vec3(0.00001));
    vec2 st = vec2((q.x+q.y)*19.0,q.z*1.41);
    float t = fbm(st);
    float grain = noise2(vec2(st.x*9.73+2.11*t,st.y*3.71));
    float scar = smoothstep(0.17,0.23,grain+0.23*t);
    float bark = 0.24+0.893*sq(t)+0.83*grain+0.17*scar;
    float rind = smoothstep(0.53,0.77,0.41*t+0.59*noise2(st*vec2(0.23,1.31))-0.17*p.y);
    vec3 wood = mix(vec3(0.047,0.037,0.023),vec3(0.053,0.071,0.017),moss*rind);
    float side = sat(dot(n,sun()));
    float light = shaft(p+vec3(0.0,0.0,walk())).x;
    float ao = 0.21+0.79*smoothstep(0.071,0.47,p.y);
    if (hit.z>=2.0) { wood *= vec3(0.417,0.469,0.293); }
    return wood*ao*bark*(0.41+0.24*n.y+side*0.77+vec3(8.71,6.31,3.13)*light*(0.17+0.83*side));
}

float traceBed(vec3 eye, vec3 ray, float limit) {
    float live = vineView();
    float t = mix(0.73,0.011,live);
    if (ray.y>mix(0.52,1.01,live)) { return limit; }
    if (eye.y>3.39 && ray.y<0.0) {
        t = max(t,live*(eye.y-3.39)/max(0.00001,-ray.y));
    }
    float last = 0.0;
    float boundX = mix(7.97,48.17,live);
    int steps = 71+int(157.0*live);
    for (int i = 0; i<228; i++) {
        if (i>=steps) { break; }
        if (t>=limit) {
            if (live<=0.0 || last>=limit || t-limit>live*(t-last)) { break; }
            t = limit;
        }
        vec3 p = eye+t*ray;
        if ((p.y>3.39 && ray.y>=0.0) || (abs(p.x)>boundX && p.x*ray.x>=0.0)) { break; }
        float h = p.y-underfoot(p.xz).x;
        if (h<0.0) {
            for (int k = 0; k < 6; k++) {
                float m = 0.5*(t+last);
                vec3 q = eye+m*ray;
                if (q.y>underfoot(q.xz).x) { last=m; } else { t=m; }
            }
            return t;
        }
        last=t;
        float pace = mix(0.057+0.014*t,0.014+0.006*t+0.0017*t*t,live);
        float advance = mix(0.47,0.171+0.137*smoothstep(0.77,2.97,h),live);
        t += max(pace,h*advance);
    }
    return limit;
}

vec3 flagstone(vec3 p) {
    vec2 q = p.xz;
    vec4 bed = underfoot(q);
    vec2 e = vec2(0.023,0.0);
    vec3 n = normalize(vec3(underfoot(q-e).x-underfoot(q+e).x,2.0*e.x,underfoot(q-e.yx).x-underfoot(q+e.yx).x));
    float fine = periodic(q+vec2(p.y*0.713,0.0),111.0);
    float grain = periodic(q+vec2(0.0,p.y*0.871),29.0);
    float live = vineView();
    float footprint = 0.0;
    if (live>0.0) {
        vec3 delta = p-camera()-vec3(0.0,0.0,walk());
        float dist = max(0.001,length(delta));
        float tilt = max(0.271,abs(dot(delta,n))/dist);
        float pitch = dist/(tilt*max(1.0,resolution.y));
        footprint = live*smoothstep(0.002,0.033,pitch);
        fine = mix(fine,0.5,footprint*0.917);
        grain = mix(grain,0.5,footprint*0.419);
    }
    float edges = abs(q.x-bendX(q.y));
    float patches = periodic(q,5.0)+0.63*periodic(q,11.0);
    float green = sat((1.0-bed.y)*moss+bed.z+0.67*smoothstep(1.19,1.51,patches));
    vec3 rock = mix(vec3(0.041,0.027,0.019),vec3(0.131,0.113,0.087),bed.y*bed.w+0.211*grain);
    vec3 turf = vec3(0.037,0.039,0.017)*(0.47+1.69*moss*sq(patches));
    vec3 base = mix(rock,turf,green);
    if (live>0.0 && edges>1.511) {
        float verge = live*smoothstep(1.511,3.971,edges);
        float tuft = smoothstep(0.361,0.841,patches+0.371*(grain-0.5));
        vec3 fern = mix(vec3(0.027,0.039,0.009),vec3(0.119,0.167,0.039),tuft);
        float lichen = smoothstep(0.71,1.17,patches)*smoothstep(0.371,0.911,n.y);
        vec3 slate = mix(rock*vec3(0.83,0.97,1.29),fern,lichen*0.61);
        vec3 fieldColor = mix(slate,mix(turf,fern,0.411),bed.z);
        base = mix(base,fieldColor,verge*(0.79+0.21*n.y));
    }
    vec2 r = q*27.0;
    vec2 j = floor(r);
    j.y = residue(j.y,648.0);
    float b = hashCell(ivec2(j));
    vec2 petal = turn(fract(r)-vec2(0.5),b*41.0);
    float drop = length(petal*vec2(1.39,2.27));
    float drifted = 0.069+0.477*exp(-7.91*abs(edges-1.17))+0.097*smoothstep(1.47,2.11,edges);
    float fallen = smoothstep(0.49,0.89,n.y)*(1.0-smoothstep(0.31,0.63,drop))*step(b,petals*drifted);
    fallen = mix(fallen,0.211*drifted*petals*smoothstep(0.49,0.89,n.y),footprint*0.731);
    base = mix(base,vec3(0.387,0.207,0.317),fallen);
    float spot = shaft(p).x;
    float light = sat(dot(n,sun()));
    float contact = smoothstep(0.101,0.437,length(vec2(edges-2.18,3.0*fract(p.z/3.0+0.5)-1.5)));
    float ao = 0.19+0.81*contact;
    if (live>0.0 && edges>1.47) {
        vec2 crossSlope = vec2(0.173,0.073);
        float lip = underfoot(q+crossSlope).x+underfoot(q-crossSlope).x;
        float gap = underfoot(q+crossSlope.yx).x+underfoot(q-crossSlope.yx).x;
        float hollow = smoothstep(0.031,0.411,0.5*(lip+gap)-2.0*p.y);
        ao *= 1.0-0.51*live*hollow*smoothstep(1.47,2.13,edges);
    }
    return base*(0.39+0.69*grain+0.51*fine)*ao*(0.57+0.471*n.y+vec3(8.17,6.39,3.71)*light*spot);
}

// A shrub has a rounded crown, including a lit top. Attach the leaf
// pattern to the surface with three projections so it holds at the poles.
vec4 shrubLeaves(vec3 q, float footprint) {
    vec3 w = q*q;
    w = w*w*w;
    w /= max(0.0001,w.x+w.y+w.z);
    vec2 origin = vec2(0.5,0.41);
    vec2 spread = vec2(0.489,0.401);
    vec4 leaf = vec4(0.0);
    if (w.x>0.001) { leaf += w.x*atlas(8.0,origin+spread*q.zy,footprint); }
    if (w.y>0.001) { leaf += w.y*atlas(8.0,origin+spread*q.xz,footprint); }
    if (w.z>0.001) { leaf += w.z*atlas(8.0,origin+spread*q.xy,footprint); }
    return leaf;
}
vec4 arborLayer(vec3 eye, vec3 ray, vec3 back, float limit, bool volume) {
    ivec2 tile = tileFor(ray);
    vec3 color = vec3(0.0);
    float remaining = 1.0;
    float depth = 0.0;
    vec4 depths = vec4(limit);
    vec4 nearLeaf = vec4(0.0);
    vec4 midLeaf = vec4(0.0);
    vec4 farLeaf = vec4(0.0);
    vec4 lastLeaf = vec4(0.0);
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    for (int g = 0; g < 24; g++) {
        int row = g;
        if (volume) {
            if (float(g)-4.51>=depths.w*abs(ray.z)) { break; }
            row = (22+g)%24;
            if (ray.z<0.0) { row = (26-g)%24; }
        } else {
            if (remaining<0.013 || float(g)-1.717>=limit*abs(ray.z)) { break; }
            if (ray.z<0.0) { row = (24-g)%24; }
        }
        vec4 data = texelFetch(occlusionTex,tile+ivec2(0,row*48),0);
        for (int k = 0; k < 4; k++) {
            uint bits = uint(data[k]);
            for (int j = 0; j<24; j++) {
                if (bits==0u || remaining<0.013) { break; }
                uint first = bits & (~bits+1u);
                int slot = int(floatBitsToUint(float(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                int i = row*96+24*k+slot;
                vec4 root = texelFetch(sprigsTex,ivec2(0,i),0);
                vec4 axis = texelFetch(sprigsTex,ivec2(1,i),0);
                vec4 tint = texelFetch(sprigsTex,ivec2(2,i),0);
                if (volume) {
                    if (ray.z>=0.0 && root.z>22.51) { root.z -= 24.0; }
                    if (ray.z<0.0 && root.z>1.49) { root.z -= 24.0; }
                    float tie = 0.5*tint.z;
                    float width = 0.5*axis.x;
                    float spread = abs(tie)+abs(axis.w)+0.019;
                    vec3 mid = root.xyz-eye+vec3(tie,0.5*axis.y,tie*axis.z);
                    vec3 radius = vec3(width+spread,0.5*abs(axis.y),width+spread*abs(axis.z));
                    vec3 enter = mid*inv-radius*abs(inv);
                    vec3 exitD = mid*inv+radius*abs(inv);
                    if (max(0.0,max(enter.x,max(enter.y,enter.z)))>=min(depths.w,min(exitD.x,min(exitD.y,exitD.z)))) { continue; }
                } else if (ray.z<0.0 && root.z>=0.0) { root.z -= 24.0; }
                vec3 rel = root.xyz-eye;
                float lead = min(0.211,0.41*abs(tint.z));
                bool rounded = volume && root.w==8.0;
                for (int fan = 0; fan<3; fan++) {
                    if (fan>0 && (!volume || rounded)) { break; }
                    float d = 0.0;
                    float u = 0.0;
                    float v = 0.0;
                    float join = 0.0;
                    float coverage = 1.0;
                    float kind = root.w;
                    float startV = lead;
                    vec3 crown = vec3(0.0);
                    if (rounded) {
                        vec3 size = vec3(0.489*axis.x,0.443*axis.y,0.489*axis.x);
                        vec3 q = (-rel-vec3(0.27*axis.w,0.443*axis.y,0.0))/size;
                        vec3 dir = ray/size;
                        float scale = 1.0/dot(dir,dir);
                        float mid = -dot(q,dir)*scale;
                        vec3 chord = q+dir*mid;
                        float disc = 1.0-dot(chord,chord);
                        if (disc<=0.0) { continue; }
                        float halfD = sqrt(disc*scale);
                        d = mid-halfD;
                        if (d<=0.001) { d = mid+halfD; }
                        if (d<=0.001 || d>=depths.w) { continue; }
                        crown = q+dir*d;
                        u = 0.5+0.47*crown.x;
                        v = 0.443+0.443*crown.y;
                        coverage = smoothstep(0.0,0.087,disc);
                    } else if (fan==0) {
                        float denom = ray.z-axis.z*ray.x;
                        if (abs(denom)<=0.012 || (denom<0.0 && !rigChanged())) { continue; }
                        d = (rel.z-axis.z*rel.x)/denom;
                        if (d<=0.017 || d>=depths.w) { continue; }
                        vec2 delta = d*ray.xy-rel.xy;
                        v = delta.y/axis.y;
                        if (v<=0.0 || v>=1.0) { continue; }
                        float flex = axis.w*v*v+0.019*sin(tint.w+4.71*v)*v;
                        join = smoothstep(0.0,0.039+lead,v);
                        flex += tint.z*(1.0-join);
                        u = 0.5+(delta.x-flex)/axis.x;
                        if (volume) { coverage = smoothstep(0.012,0.19,abs(denom)); }
                    } else {
                        // The secondary sprays diverge from the hanging stem
                        // below its tie. Give each its own tilt and azimuth.
                        float hand = 2.0*float(fan)-3.0;
                        float yaw = 1.031*hand+axis.z+0.371*(tint.y-0.5);
                        vec2 wide = vec2(cos(yaw),sin(yaw));
                        vec2 side = vec2(-wide.y,wide.x);
                        startV = lead+0.039;
                        float base = axis.w*startV*startV+0.019*sin(tint.w+4.71*startV)*startV;
                        float spread = axis.w+0.019*sin(tint.w+4.71)-base;
                        vec2 hinge = vec2(1.0,axis.z);
                        vec2 swing = spread*hinge+side*(axis.x*hand*0.263);
                        vec2 foot = rel.xz+base*hinge;
                        float height = axis.y*(1.0-startV);
                        float pitch = dot(side,swing)/height;
                        float denom = dot(side,ray.xz)-pitch*ray.y;
                        if (abs(denom)<0.001) { continue; }
                        d = (dot(side,foot)-pitch*(rel.y+startV*axis.y))/denom;
                        if (d<=0.003 || d>=depths.w) { continue; }
                        v = (ray.y*d-rel.y)/axis.y;
                        if (v<=startV || v>=1.0) { continue; }
                        float f = (v-startV)/(1.0-startV);
                        vec2 delta = ray.xz*d-foot-f*swing;
                        u = 0.5+dot(delta,wide)/(axis.x*0.789);
                        coverage = smoothstep(0.001,0.119,abs(denom))*0.911;
                        if (kind<6.0) { kind = residue(kind+float(fan),6.0); }
                    }
                    if (u<=0.0 || u>=1.0) { continue; }
                    float density = 160.0;
                    if (root.w<6.0) { density=320.0; }
                    float footprint = d*density/(max(0.071,abs(axis.y))*0.82*min(resolution.y,resolution.x*1.24));
                    if (rigChanged()) { footprint *= rigFov(); }
                    float flowerV = max(0.0,v-startV)/(1.0-startV);
                    vec4 leaf = vec4(0.0);
                    if (rounded) { leaf = shrubLeaves(crown,footprint); }
                    else { leaf = atlas(kind,vec2(u,flowerV),footprint); }
                    if (v<lead) {
                        float width = 0.0051+0.003*join;
                        float cover = min(0.017,0.0011*d);
                        float stem = 1.0-smoothstep(width-cover,width+cover,abs(u-0.5)*axis.x);
                        leaf = vec4(0.041,0.032,0.011,1.0)*stem;
                    }
                    if (leaf.w<=0.001) { continue; }
                    vec3 p = eye+ray*d;
                    p.z += walk();
                    vec4 light = shaft(p);
                    float skyLight = 0.39+0.57*light.w+0.47*light.y;
                    float wax = 0.61+0.47*u+0.29*tint.y;
                    float gain = 0.421;
                    if (root.w<6.0) { gain=0.673*(0.671+0.329*smoothstep(1.87,2.73,root.y)); }
                    vec3 lit = leaf.rgb*gain*tint.x*(skyLight+vec3(3.71,2.79,1.71)*light.x*wax);
                    lit += leaf.rgb*sq(v)*vec3(0.291,0.289,0.227)*sunbeams;
                    float fade = 1.0-smoothstep(17.0,22.91,abs(root.z));
                    if (!volume) {
                        color += remaining*fade*air(lit/leaf.w,d,ray)*leaf.w;
                        depth += d*remaining*leaf.w*fade;
                        remaining *= 1.0-leaf.w*fade;
                        continue;
                    }
                    float alpha = leaf.w*coverage*smoothstep(0.37,0.91,d)*(1.0-smoothstep(17.0,22.51,abs(root.z)));
                    if (alpha<0.009) { continue; }
                    // At the poles the order of the beds need not be the
                    // order of the hits. Preserve the nearest transparent layers.
                    vec4 sampleLeaf = vec4(air(lit/leaf.w,d,ray)*alpha,alpha);
                    if (d<depths.x) {
                        depths = vec4(d,depths.xyz);
                        lastLeaf = farLeaf;
                        farLeaf = midLeaf;
                        midLeaf = nearLeaf;
                        nearLeaf = sampleLeaf;
                    } else if (d<depths.y) {
                        depths = vec4(depths.x,d,depths.yz);
                        lastLeaf = farLeaf;
                        farLeaf = midLeaf;
                        midLeaf = sampleLeaf;
                    } else if (d<depths.z) {
                        depths = vec4(depths.xy,d,depths.z);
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
    return vec4(color+remaining*back,depth+limit*remaining);
}
vec4 arbor(vec3 eye, vec3 ray, vec3 back, float limit) {
    float motion = vineView();
    if (motion<=0.0) { return arborLayer(eye,ray,back,limit,false); }
    vec4 around = arborLayer(eye,ray,back,limit,true);
    if (motion>=1.0) { return around; }
    return mix(arborLayer(eye,ray,back,limit,false),around,motion);
}
// Integrate the illuminated gaps over the depth actually visible
// between leaves. The shaft cross section is fixed in light space.

// Integrate the illuminated gaps over the depth actually visible
// between leaves. The shaft cross section is fixed in light space.
// Integrate the illuminated gaps over the depth actually visible
// between leaves. The shaft cross section is fixed in light space.
vec3 sunDustRest(vec3 eye, vec3 ray, float limit, float jitter) {
    float sum = 0.0;
    vec2 slope = sun().xz/sun().y;
    vec2 origin = eye.xz-eye.y*slope;
    vec2 dir = ray.xz-ray.y*slope;
    for (int j = 0; j < 34; j++) {
        float u = float(j)+0.047*jitter;
        float d = 0.731+u*(0.141+0.00771*u);
        if (d>=limit) { break; }
        vec2 uv = origin+d*dir;
        float h = eye.y+d*ray.y;
        if (h>3.71 || h<0.0) { break; }
        float density = smoothstep(1.89,4.39,d)*(1.0-smoothstep(8.91,13.0,d));
        vec4 lit = shaft(eye+ray*d);
        float dx = uv.x-bendX(uv.y)-0.031;
        float beam = exp(-1.231*dx*dx);
        float w = (0.141+0.01542*u)*density*smoothstep(0.0,0.83,limit-d);
        sum += w*beam*(lit.x+0.037*lit.z)*(0.417+0.83*lit.y);
    }
    float lobe = 0.27+1.741*pow(sat(dot(ray,sun())),3.0);
    return vec3(1.0,0.693,0.411)*sum*sq(sunbeams)*lobe*0.487;
}

vec3 sunDustWorld(vec3 eye, vec3 ray, float limit, float jitter) {
    vec3 sunDir = sun();
    float sum = 0.0;
    vec2 slope = sunDir.xz / sunDir.y;
    vec2 origin = eye.xz - eye.y * slope;
    vec2 dir = ray.xz - ray.y * slope;
    float dStart = 0.0;
    if (eye.y > 4.2) {
        if (ray.y >= -0.002) { return vec3(0.0); }
        dStart = max(0.0, (4.2 - eye.y) / ray.y);
    }
    for (int j = 0; j < 34; j++) {
        float u = float(j) + 0.047 * jitter;
        float dRel = 0.731 + u * (0.141 + 0.00771 * u);
        float d = dStart + dRel;
        if (d >= limit) { break; }
        float h = eye.y + d * ray.y;
        if ((h > 4.2 && ray.y >= 0.0) || (h < 0.0 && ray.y <= 0.0)) { break; }
        if (h > 4.2 || h < 0.0) { continue; }
        vec2 uv = origin + d * dir;
        float ceilFade = 1.0 - smoothstep(3.15, 4.2, h);
        float density = smoothstep(1.89, 4.39, dRel) * (1.0 - smoothstep(8.91, 13.0, dRel)) * (1.0 - smoothstep(16.0, 24.0, d)) * ceilFade;
        vec4 lit = shaft(eye + ray * d);
        float dx = uv.x - bendX(uv.y) - 0.031;
        float beam = max(exp(-1.231 * dx * dx), 0.24 * exp(-0.055 * dx * dx));
        float w = (0.141 + 0.01542 * u) * density * smoothstep(0.0, 0.83, limit - d);
        sum += w * beam * (lit.x + 0.037 * lit.z) * (0.417 + 0.83 * lit.y);
    }
    float mu = dot(ray, sunDir);
    float lobe = mix(0.16, 0.27, smoothstep(-0.8, 0.0, mu)) + 1.741 * pow(sat(mu), 3.0);
    return vec3(1.0, 0.693, 0.411) * sum * sq(sunbeams) * lobe * 0.487;
}

vec3 sunDust(vec3 eye, vec3 ray, float limit, float jitter) {
    float view = vineView();
    if (view <= 0.0) { return sunDustRest(eye, ray, limit, jitter); }
    if (view >= 1.0) { return sunDustWorld(eye, ray, limit, jitter); }
    return mix(sunDustRest(eye, ray, limit, jitter), sunDustWorld(eye, ray, limit, jitter), view);
}

vec3 shotPetals(vec3 origin, vec3 ray, float limit, vec3 back) {
    vec3 color = back;
    if (abs(ray.z)<0.00001) { return color; }
    float t = clockPhase();
    for (int k = 0; k<11; k++) {
        float row = floor(origin.z*0.5)+float(k);
        if (ray.z<0.0) { row -= 2.0*float(k); }
        float id = residue(row,12.0);
        float z = 2.0*(row+0.5)+0.31*sin(t+id);
        float d = (z-origin.z)/ray.z;
        if (d<0.54 || d>limit) { continue; }
        vec3 p = origin+ray*d;
        float x = p.x-bendX(z);
        vec2 st = vec2(2.09*x+0.73*sin(2.0*t+id),1.71*p.y+6.0*fract(time)+0.27*sin(t+id));
        vec2 cell = floor(st);
        cell.y = residue(cell.y,6.0);
        float a = hashCell(ivec2(cell+vec2(47.0*id,0.0)));
        if (a>0.173*petals) { continue; }
        vec2 q = fract(st)-vec2(0.5)-0.29*sin(vec2(613.0,473.0)*a+vec2(t,2.0*t));
        vec2 pt = turn(q,a*317.0+t*2.0);
        float span = length(vec2(pt.x,pt.y*(1.21+1.47*sq(cos(3.0*t+id)))));
        float edge = 0.011+0.0017*d;
        float petal = 1.0-smoothstep(0.029-edge,0.029+edge,span);
        float alpha = petal*smoothstep(0.81,1.91,d)*(1.0-smoothstep(13.7,18.7,d));
        alpha *= smoothstep(0.1,0.57,p.y)*(1.0-smoothstep(2.83,3.17,p.y));
        if (alpha>0.0) {
            color=mix(color,vec3(0.54,0.29,0.413)*(0.67+1.79*shaft(p).x),alpha);
        }
    }
    return color;
}
// March the repeating garden in depth order. Each drifting petal
// tumbles around its own stem axis and catches light from the trellis.
vec3 falling(vec3 origin, vec3 ray, float limit, vec3 back) {
    float movement = vineView();
    if (movement<=0.0) { return shotPetals(origin,ray,limit,back); }
    float t = clockPhase();
    vec3 size = vec3(0.75,0.6,0.75);
    vec3 sway = vec3(0.317*sin(t*2.0),0.073*sin(t),0.19*cos(2.0*t))*breeze;
    vec3 start = (origin-sway)/size+vec3(0.0,6.0*fract(time),0.0);
    vec3 cell = floor(start);
    vec3 positive = step(vec3(0.0),ray);
    vec3 direction = 2.0*positive-vec3(1.0);
    vec3 period = size/max(abs(ray),vec3(0.000001));
    vec3 edge = (cell+positive-start)*direction*period;
    float bound = min(18.7,limit);
    vec3 sum = vec3(0.0);
    float through = 1.0;
    for (int k = 0; k < 60; k++) {
        float layer = residue(cell.z,32.0);
        vec2 key = vec2(cell.x+47.0*layer,residue(cell.y,6.0));
        float odds = hashCell(ivec2(key));
        if (odds<0.107*petals) {
            float a = hashCell(ivec2(key+vec2(11.0,23.0)));
            float b = hashCell(ivec2(key+vec2(9.0,47.0)));
            float c = hashCell(ivec2(key+vec2(31.0,13.0)));
            vec3 delta = (cell+vec3(0.207)+0.586*vec3(a,b,c)-start)*size;
            delta += vec3(0.079*sin(2.0*t+47.0*a),0.029*cos(t+17.0*b),0.053*cos(t+39.0*c))*breeze;
            float d = dot(delta,ray);
            vec3 gap = delta-d*ray;
            if (d>0.34 && d<bound && dot(gap,gap)<0.0049) {
                vec3 p = origin+delta;
                float ang = 317.0*a+2.0*t;
                float roll = t+31.1*b;
                vec3 normal = vec3(cos(ang)*cos(roll),sin(roll),sin(ang)*cos(roll));
                vec3 plane = normal-ray*dot(normal,ray);
                float lengthP = length(plane);
                float y = dot(plane,gap)/max(0.00001,lengthP);
                float aspect = 1.0+1.91*lengthP*lengthP;
                float radial = sqrt(dot(gap,gap)+y*y*(aspect*aspect-1.0));
                float blur = 0.0031+0.00107*d;
                float alpha = 1.0-smoothstep(0.013-blur,0.013+blur,radial);
                alpha *= smoothstep(0.34,1.19,d)*(1.0-smoothstep(13.7,18.7,d));
                alpha *= smoothstep(0.0,0.17,limit-d)*smoothstep(0.127,0.55,p.y)*(1.0-smoothstep(2.87,3.49,p.y));
                alpha *= 1.0-smoothstep(2.19,4.53,abs(p.x-bendX(p.z)));
                vec3 color = mix(vec3(0.347,0.151,0.331),vec3(0.653,0.371,0.531),c);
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
    vec3 flurry = sum+through*back;
    if (movement>=1.0) { return flurry; }
    return mix(shotPetals(origin,ray,limit,back),flurry,movement);
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec3 hit = carpentry(eye,ray,27.0);
    float ground = traceBed(eye+vec3(0.0,0.0,walk()),ray,hit.x);
    vec3 p = eye+ground*ray;
    vec3 base = vec3(0.0);
    if (ground<hit.x) { base=flagstone(p+vec3(0.0,0.0,walk())); }
    else if (hit.y>=0.0) { base=cedar(hit,p); }
    else { base=sky(ray); }
    if (ground<hit.x || hit.y>=0.0 || vineView()<=0.0) {
        base = air(base,ground,ray);
    } else if (vineView()<1.0) {
        base = mix(air(base,ground,ray),base,vineView());
    }
    vec4 leaves = arbor(eye,ray,base,ground);
    vec3 worldEye = eye+vec3(0.0,0.0,walk());
    vec3 col = falling(worldEye,ray,leaves.w,leaves.rgb);
    col += sunDust(worldEye,ray,leaves.w,fract(52.982*fract(dot(floor(uv*resolution),vec2(0.06711056,0.00583715)))));
    return vec4(col,1.0);
}

void main() { fragColor = draw(v_texCoord); }
