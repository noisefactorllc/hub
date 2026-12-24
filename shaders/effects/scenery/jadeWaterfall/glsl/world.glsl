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
uniform float cascades;
uniform float emerald;
uniform float sunbeams;
uniform float moss;
uniform float mist;
uniform float warmth;
uniform sampler2D landTex;
uniform sampler2D contactTex;
uniform sampler2D mirrorTex;
uniform sampler2D stemTex;
uniform sampler2D tileTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
const float BAY_Z = 6.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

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

bool moved;
float viewShift;
float openArc() {
    if (!rigChanged()) { return 0.0; }
    float moveBy = length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
}
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// The four corners of a cell at once. Direct3D copies this into every
// place that calls it.
vec4 hashCorners(ivec2 x, ivec2 y) {
    uvec4 h = (uvec4(x.xyxy)*1597334677u) ^ (uvec4(y.xxyy)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return vec4(h ^ (h >> 16u)) * 2.32830643654e-10;
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    vec4 v = hashCorners(ivec2(vec2(i.x,i.x+1.0)),ivec2(vec2(i.y,i.y+1.0)));
    return mix(mix(v.x,v.y,u.x),mix(v.z,v.w,u.x),u.y);
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    vec4 v = hashCorners(ivec2(vec2(i.x,i.x+1.0)),ivec2(vec2(y0,y1)));
    return mix(mix(v.x,v.y,u.x),mix(v.z,v.w,u.x),u.y);
}

float fbm3Z(vec2 p, float repY) {
    float v = 0.0;
    float a = 0.52;
    vec2 q = p;
    float r = repY;
    for (int i = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

float fbm4Clean(vec2 st) {
    vec2 p = st;
    float s = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(p);
        p = vec2(0.80 * p.x - 0.60 * p.y, 0.60 * p.x + 0.80 * p.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

float gorgeCenterX(float pzLin) {
    float a = pzLin * (TAU / PERIOD_Z);
    return 0.381 * sin(a) - 0.147 * cos(2.0 * a + 0.5);
}

float bell(float x) { return exp(-x*x); }
float springZ(float id) { return 5.971+12.0*id; }
float springY(float id) { return 3.13+0.31*id; }
float springX(float id) { return -2.817+gorgeCenterX(springZ(id)); }
vec3 halfLight(vec3 delta) { return delta*inversesqrt(max(dot(delta,delta),0.00000001)); }
float season() { return fract(time)*TAU; }
float scroll() { return fract(travel)*PERIOD_Z; }
float period(float s) { return (fract(s/24.0+0.5)-0.5)*24.0; }

vec3 sun() { return normalize(vec3(-0.191,0.489,1.0)); }
vec3 camera() {
    float t = season();
    float swayX = (sat(drift)-0.5)*1.371+0.117*sin(t);
    return vec3(gorgeCenterX(scroll())+swayX,1.201+0.061*cos(2.0*t),0.0);
}
vec3 station() {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
}
vec3 gorgeAxis(vec3 v) {
    if (!moved) { return v; }
    return rigDirection(v,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 inFilm(vec3 v) {
    if (!moved) { return v; }
    vec3 q = viewMatrix[0].xyz*v.x+viewMatrix[1].xyz*v.y-viewMatrix[2].xyz*v.z;
    return vec3(q.xy,-q.z);
}

vec3 viewRay(vec2 coord) {
    vec3 eye = camera();
    vec2 uv = (coord-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.25);
    vec3 look = vec3(gorgeCenterX(scroll()+12.0)*0.73,2.31,12.0);
    vec3 forward = normalize(look-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),forward));
    vec3 up = cross(forward,right);
    if (moved) { uv *= rigFov(); }
    return gorgeAxis(normalize(forward*0.971+right*uv.x+up*uv.y));
}
vec4 chartSample(vec2 addr) {
    vec2 addr2 = vec2(clamp(addr.x,0.0,1182.999),addr.y);
    ivec2 p = ivec2(floor(addr2));
    p.y -= 576*int(floor((float(p.y)+0.5)/576.0));
    int nextRow = (p.y+1)%576;
    vec2 a = fract(addr2);
    vec4 x0 = mix(texelFetch(landTex,p,0),texelFetch(landTex,p+ivec2(1,0),0),a.x);
    vec4 x1 = mix(texelFetch(landTex,ivec2(p.x,nextRow),0),texelFetch(landTex,ivec2(p.x+1,nextRow),0),a.x);
    return mix(x0,x1,a.y);
}
vec4 bedAt(vec2 p) { return chartSample(vec2(144.0,0.0)+24.0*p); }

vec3 crownLight(vec3 rd, vec2 uv, float bearing) {
    float t = season();
    float sb = 0.58+0.68*sunbeams;
    vec3 sunDir = sun();
    float hot = length(rd-sunDir);
    float up = sat(rd.y);
    vec3 skyWarm = vec3(0.76,0.78,0.56)*sb;
    vec3 skyPale = vec3(0.42,0.64,0.64);
    vec3 sky = mix(skyWarm,skyPale,smoothstep(0.12,0.62,up));
    float az = uv.x;
    float gap = fbm4Clean(uv*18.71)+0.17*bell(hot*13.31);
    float leaf = noise2(uv*341.11+vec2(1.41*sin(t+az),0.77*cos(2.0*t)));
    float cluster = fbm4Clean(uv*74.391);
    float mask = smoothstep(0.559,0.717,0.461*gap+0.311*cluster+0.231*leaf);
    float rim = bell(hot*3.31);
    vec3 c = mix(vec3(0.009,0.019,0.011),vec3(0.129,0.231,0.051),sq(cluster));
    c += vec3(0.41,0.451,0.051)*leaf*cluster*rim*sb;
    sky += vec3(0.891,0.911,0.761)*sb*rim;
    float wood = 0.0;
    float bloom = 0.0;
    for (int i = 0; i < 7; i++) {
        float k = float(i);
        float side = 2.0*float(i%2)-1.0;
        float u = bearing*side+0.117+0.231*sin(k*3.73);
        float v = rd.y-0.48+0.19*cos(11.29*k)-u*(u+0.21);
        float bend = v+0.031*sin(u*39.0+k*15.37)+0.179*cluster;
        float trunk = bearing-0.103*(k-3.0)-0.081*(rd.y-0.31)*sin(k*11.19)-0.017*sin(13.1*rd.y+k);
        float branch = abs(trunk+0.19*(rd.y-0.41)*side)-0.19*(rd.y-0.41);
        float pole = bell(trunk*(133.0+111.0*up))*(1.0-smoothstep(0.41,0.63,rd.y));
        float fork = bell(branch*511.71)*smoothstep(0.381,0.491,rd.y);
        wood = max(wood,max(pole,fork));
        float thick = 0.017*sat(u*1.711)+0.0007;
        wood = max(wood,bell(bend/thick)*smoothstep(-0.013,0.11,u));
        bloom = max(bloom,bell(bend*11.73)*bell(u*7.137));
    }
    c *= 0.39+0.791*cluster+0.531*bloom*leaf;
    c = mix(c,sky,mask);
    c = mix(c,vec3(0.0191,0.013,0.009),wood);
    c += vec3(0.141,0.121,0.011)*sq(leaf)*bloom*rim;
    vec2 xy = rd.xy-sunDir.xy;
    float spike = bell((xy.x+0.471*xy.y)*439.0)+bell((xy.y-0.471*xy.x)*419.0);
    float star = 5.31*bell(hot*119.0)+0.419*spike*bell(hot*17.31);
    float sunVis = mix(0.119,1.0,mask)*(1.0-0.961*wood);
    c += vec3(1.37,1.091,0.671)*sunbeams*(sunVis*star+0.117*bell(hot*11.0));
    return c;
}
vec3 canopyLight(vec3 rd) {
    float az = atan(rd.x,max(0.001,rd.z));
    float trees = az;
    float pole = 0.0;
    if (viewShift>0.0) {
        pole = smoothstep(0.81915,0.93969,rd.y)*viewShift;
        if (pole<1.0 && dot(rd.xz,rd.xz)>0.0000001) { az = atan(rd.x,rd.z); }
        trees = az-3.14159265*floor(az/3.14159265+0.5);
    }
    // The trees around, once more across the seam at the back, then those
    // overhead, by one call. Direct3D would write out a loop whose length it knows.
    vec3 c = vec3(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<3; i++) {
        vec2 place = vec2(az,rd.y);
        float bearing = trees;
        float share = 1.0;
        if (i==0) {
            if (pole>=1.0) { continue; }
        } else if (i==1) {
            if (viewShift==0.0) { break; }
            if (pole>=1.0 || abs(az)<=2.94) { continue; }
            place.x = az-sign(az)*6.28318531;
            share = 0.5*smoothstep(2.94,3.14159265,abs(az));
        } else {
            if (pole<=0.0) { break; }
            place = vec2(rd.x,rd.z)+vec2(2.61,1.39);
            bearing = rd.x;
            share = pole;
        }
        c = mix(c,crownLight(rd,place,bearing),share);
    }
    return c;
}

vec3 shadeRock(vec3 p, vec3 nIn, float matId, vec3 ray, float zScroll, vec3 sunDir) {
    // Projected world-space footprint grows down-valley and on grazing faces.
    float depth = p.z/max(0.0001,ray.z);
    if (moved) {
        vec3 observer = station();
        depth = length(p-observer)*rigFov();
    }
    float pixel = depth/(min(resolution.y,1.25*resolution.x)*max(0.59,abs(dot(nIn,ray))));
    float coarse = 1.0/(1.0+sq(21.0*pixel));
    float mid = 1.0/(1.0+sq(43.0*pixel));
    float pore = 1.0/(1.0+sq(101.0*pixel));
    float pzLin = p.z + zScroll;
    float cx = gorgeCenterX(pzLin);
    float dx = p.x - cx;
    float ax = abs(dx);
    float mAmt = 0.52 + 0.85 * sat(moss);
    float sb = 0.58 + 0.68 * sat(sunbeams);

    float tex = fbm3Z(vec2((ax - p.y * 0.5) * 1.8, pzLin * 1.5), 36.0);
    float fine = noise2Z(vec2(ax * 11.0 + p.y * 8.0, pzLin * 10.0), 240.0);
    float micro = noise2Z(vec2(ax * 26.0 - p.y * 22.0, pzLin * 24.0), 576.0);

    fine = mix(0.5,fine,coarse);
    micro = mix(0.5,micro,mid);
    float warpN = fbm3Z(vec2(ax * 0.55 + p.y * 0.28, pzLin * 0.5), 12.0);
    float yWarp = p.y + (warpN - 0.5) * 0.90 + 0.26 * sin(pzLin * (TAU / 12.0) + ax * 0.45);
    float bedW = sin(yWarp * 2.45 + 0.95 * sin(yWarp * 0.85) + 0.40 * cos(yWarp * 4.8));
    float bedJoint = 1.0 - smoothstep(0.74, 0.96, abs(bedW)) * (0.48 + 0.52 * fine);
    float vertJoint = smoothstep(0.08, 0.48, 1.0 - abs(noise2Z(vec2(p.y * 1.4 + ax * 2.2, pzLin * 2.5), 60.0) * 2.0 - 1.0));
    float blockAO = mix(0.31, 1.06, bedJoint * mix(0.58, 1.0, vertJoint));

    float wetBand = 1.0 - smoothstep(-0.15, 0.72, p.y);
    float splashWet = smoothstep(0.40, 0.80, tex) * (1.0 - smoothstep(0.6, 3.6, p.y)) * 0.56;
    float wetTot = sat(max(wetBand, splashWet)+0.29*step(3.5,matId));

    float ledgeBump = cos(yWarp * 2.45 + 0.95 * sin(yWarp * 0.85)) * 0.26;
    vec3 n = normalize(nIn + vec3((fine - 0.5) * 0.42 + (micro - 0.5) * 0.22, (tex - 0.5) * 0.26 + ledgeBump, (fine - 0.5) * 0.42));

    vec3 limeDark = vec3(0.032, 0.030, 0.024);
    vec3 limeWarm = vec3(0.28, 0.235, 0.165);
    vec3 limestone = mix(limeDark, limeWarm, sat(tex * 0.46 + fine * 0.34 + micro * 0.20));
    limestone *= blockAO;
    limestone = mix(limestone, limestone * 0.46, wetBand);

    // Thick velvety moss pillows carpeting karst ledges & boulder tops.
    float mossUp = smoothstep(0.28, 0.74, n.y + (tex - 0.46) * 0.40 + (1.0 - bedJoint) * 0.24)*smoothstep(0.0,0.47,nIn.y);
    float mossHeight = smoothstep(0.08, 0.36, p.y);
    float mossMask = sat(mossUp * mossHeight * (0.44 + 0.56 * fine) * sat(moss) * 1.32);
    vec3 mossCol = mix(vec3(0.017, 0.041, 0.009), vec3(0.117, 0.151, 0.021), sat(fine * 0.54 + micro * 0.46)) * mAmt;

    // Arching pinnate fern sprays clinging thickly to cliff crevices.
    float fCellZ = wrapMod(pzLin, 1.5) - 0.75;
    float fStemY = fract(p.y * 0.85 + 0.35 * sin(pzLin * (TAU / 6.0))) - 0.5;
    float fArch = fStemY + 0.32 * sq(fCellZ);
    float fLeaf = sin(fCellZ * 26.0 - abs(fArch) * 22.0) * 0.5 + 0.5;
    float fernBlade = exp(-sq(fArch * 4.0)) * smoothstep(0.26, 0.76, fLeaf) * (1.0 - smoothstep(0.34, 0.70, abs(fCellZ)));
    float fernFrond = sat(fernBlade * 0.82 + smoothstep(0.48, 0.84, noise2Z(vec2(p.y * 16.0 - ax * 8.0, pzLin * 14.0), 336.0)) * 0.46);
    float fernZone = smoothstep(0.75, 2.2, p.y) * smoothstep(0.22, 0.64, tex * 0.46 + fernFrond * 0.54) * sat(moss);
    vec3 fernCol = mix(vec3(0.011, 0.041, 0.009), vec3(0.19, 0.36, 0.042), sat(fernBlade * 0.72 + fine * 0.28));

    vec3 albedo = mix(limestone, mossCol, mossMask * 0.90);
    albedo = mix(albedo, fernCol, fernZone * 0.86);
    n = normalize(n + vec3((fernBlade - 0.35) * 0.34, (fernFrond - 0.5) * 0.30, (fLeaf - 0.5) * 0.30) * fernZone);
    blockAO *= (1.0 - fernZone * 0.22 * (1.0 - fernBlade));

    float dap = fbm3Z(vec2((ax - p.y * 0.45) * 1.4, pzLin * 1.25), 30.0);
    float sunPatch = smoothstep(0.30, 0.70, dap);
    // Warm golden morning light grazing the sunlit right canyon wall & mossy ledges.
    float rightSun = smoothstep(-0.2, 2.4, dx) * smoothstep(0.2, 3.2, p.y);
    float ndl = sat(dot(n, sunDir));
    float soft = smoothstep(-0.71,0.29,n.y)*0.043;
    vec3 hVec = halfLight(sunDir - ray);
    float specAmt = 0.42 * (1.0 - mossMask * 0.62);
    float wetSpec = pow(max(1e-4, sat(dot(n, hVec))), 13.0+23.0*mid) * wetTot * specAmt * (0.17+0.83*mid);
    float wetRim = pow(max(1e-4, 1.0 - sat(dot(n, -ray))), 3.2) * wetTot * smoothstep(0.15, 0.85, n.y * 0.5 + 0.5) * 0.18;
    vec3 amb = mix(vec3(0.041, 0.051, 0.057), vec3(0.151, 0.171, 0.197), sat(n.y * 0.5 + 0.5)) * mix(0.52, 1.0, blockAO);
    vec3 sunLit = vec3(1.52, 1.34, 0.78) * (ndl + 0.28 * rightSun * sat(0.4 - n.x)) * (0.141 + 0.871 * sunPatch) * sb * mix(0.50, 1.0, blockAO);
    vec2 chipUV = vec2(p.y,pzLin);
    float chip = noise2Z(chipUV*vec2(37.13,41.0),984.0);
    float microGrain = noise2Z(vec2(p.y,pzLin)*vec2(97.17,111.0),2664.0);
    float finePlane = noise2(p.xy*vec2(38.71,41.71));
    float coarsePlane = noise2Z(p.xz*vec2(17.13,24.0)+vec2(0.0,zScroll*24.0),576.0);
    chip = mix(chip,finePlane,sq(nIn.z));
    microGrain = mix(microGrain,coarsePlane,sq(nIn.y));
    chip = mix(0.5,chip,mid);
    finePlane = mix(0.5,finePlane,mid);
    coarsePlane = mix(0.5,coarsePlane,coarse);
    microGrain = mix(0.5,microGrain,pore);
    float heel = smoothstep(0.39,0.74,0.31*chip+0.23*microGrain+0.21*finePlane+0.25*coarsePlane);
    float crevice = smoothstep(0.041,0.27,abs(2.0*tex-1.0)+0.113*chip);
    vec3 shale = albedo*(0.59+0.637*chip+0.517*heel)*(0.491+0.509*crevice);
    float shallows = sat(1.0-0.31*p.y);
    float polished = 0.19+0.691*sq(microGrain)+0.411*heel;
    // Damp walls grow in vertical streamers, interrupted by the bedding.
    float tuft = noise2Z(vec2(p.y*1.39+0.97*fine,pzLin*11.0+0.63*chip),264.0);
    float beard = smoothstep(0.432,0.71,0.51*tuft+0.37*tex+0.33*chip-0.079);
    float drape = sat((beard+0.411*fernZone)*moss*1.63)*(1.0-step(3.5,matId))*smoothstep(0.21,2.17,p.y);
    vec3 tuftCol = mix(vec3(0.011,0.029,0.006),vec3(0.143,0.217,0.033),heel*microGrain);
    shale = mix(shale,tuftCol*(0.41+0.93*fine),drape);
    shale *= 0.53+0.87*microGrain+0.21*heel;
    float grainLight = wetTot*sat(nIn.y+0.17)*pow(heel,3.67)*0.051;
    vec3 coat = vec3(0.791,0.873,0.921)*((wetSpec+wetRim)*polished+grainLight);
    float lightPatch = smoothstep(-1.13,2.79,p.x)*smoothstep(0.11,4.0,p.y);
    float gold = bell((p.x+0.451*p.y-3.731)*0.57)*(0.41+0.59*sunPatch);
    sunLit *= vec3(0.671,0.801,0.851)+lightPatch*vec3(1.671,1.251,0.731);
    sunLit += vec3(1.971,1.461,0.817)*gold*sunbeams*sat(n.y-0.231*n.x+0.251);
    float portal = bell((p.x-3.13+(p.y-2.417)*0.167)*1.69)*bell((p.z-7.41)*0.341);
    sunLit += vec3(5.19,3.91,1.41)*portal*sunbeams*sat(-nIn.x+0.71*n.y+0.291)*(0.39+1.071*sunPatch);
    float terrace = step(3.5,matId)*smoothstep(0.071,0.671,n.y);
    float rim = 0.017+0.831*bell((p.y-2.051)*2.41)*bell((p.x-0.57)*0.611)
              +0.57*bell((p.y-3.711)*2.391)*bell((p.x-2.51)*0.831);
    terrace *= rim;
    sunLit += vec3(1.731,1.491,1.07)*terrace*sunbeams*(0.47+heel);
    sunLit *= 0.77+0.47*heel;
    coat += vec3(0.121,0.137,0.141)*terrace*polished*heel;
    float mantle = smoothstep(3.211,5.111,p.y)*(1.0-step(3.5,matId));
    vec3 green = vec3(0.081,0.163,0.019)*(0.19+0.791*heel+0.43*chip);
    shale = mix(shale,green,0.93*mantle*moss);
    float rear = step(3.5,matId);
    float cleft = bell((p.x+1.117)*0.971)*bell((p.y-1.631)*4.711)*rear;
    sunLit += vec3(1.617,1.171,0.741)*cleft*sunbeams*sat(n.y+0.31);
    vec3 bounce = vec3(0.111,0.149,0.121)*bell((p.x+2.971)*0.631)*bell((p.y-1.51)*0.69);
    amb += bounce*(0.71+0.391*heel);
    coat *= (0.37+0.63*coarse)*(1.0-0.61*rear);
    sunLit *= 1.0-0.53*rear*(1.0-rim);
    return shale * (amb+vec3(soft)+sunLit)+coat+vec3(0.031,0.033,0.034)*shallows*polished*sat(n.y);
}

vec4 bankLight(vec3 eye, vec3 ray, vec4 hit) {
    float farWall = step(32.0,-hit.w);
    float d = -hit.w-32.0*farWall;
    vec3 c = shadeRock(eye+d*ray,hit.xyz,1.0+3.0*farWall,ray,(1.0-farWall)*scroll(),sun());
    return vec4(c,d);
}
// A ballistic arc meets the viewing ray at the root of a quadratic.
// Wet filaments accelerate in world space with the time of flight.
vec3 chute(vec3 eye, vec3 ray, vec3 head, vec3 landing, float width, float depth, vec3 bg) {
    if (viewShift>0.0 && abs(ray.z)<=0.10) { return bg; }
    float slope = ray.y/max(0.001,ray.z);
    if (viewShift>0.0) { slope = ray.y/ray.z; }
    vec3 span = landing-head;
    float h = -span.y;
    float b = slope*span.z*0.5;
    float c = eye.y+slope*(head.z-eye.z)-head.y;
    float disc = b*b-h*c;
    if (disc<0.0) { return bg; }
    float u = (sqrt(disc)-b)/h;
    if (u<0.0 || u>1.0) { return bg; }
    vec3 p = head+span*vec3(u,u*u,u);
    float d = (p.z-eye.z)/ray.z;
    if (d<=0.0 || d>depth+0.117) { return bg; }
    float t = fract(time);
    float gust = noise2Z(vec2(3.91*head.x,u*3.97-3.0*t),3.0);
    float bias = 0.151*sin(17.13*head.x)*u*u;
    bias += 0.069*(gust-0.5)*u;
    float radius = width*(1.0+u*u*(0.11+0.47*smoothstep(0.53,1.79,p.x)));
    float crossX = (eye.x+ray.x*d-p.x+bias)/radius+u*(gust-0.5)*0.267;
    if (abs(crossX)>2.11) { return bg; }
    float bow = 0.117*sin(4.33*crossX+head.x*2.71)*u*u;
    float driftNoise = noise2Z(vec2(3.91*crossX+head.z,u*3.7-5.0*t),5.0);
    crossX += bow+0.43*(driftNoise-0.5)*u;
    float line = noise2(vec2(6.71*crossX,head.y*1.731));
    float split = noise2Z(vec2(5.411*crossX+driftNoise,11.7*u-37.0*t),37.0);
    float jitter = 0.31*line+0.39*driftNoise+0.30*split;
    float scrollY = u*sqrt(h);
    float band = noise2Z(vec2(4.391*crossX+head.z,scrollY*2.17-13.0*t),13.0);
    float silk = noise2Z(vec2(16.31*crossX+1.13*band,scrollY*4.91-29.0*t),29.0);
    float beads = noise2Z(vec2(31.13*crossX+1.41*silk,scrollY*15.7-92.0*t),92.0);
    float surges = noise2Z(vec2(9.1*crossX,scrollY*6.31-41.0*t),41.0);
    float density = width*min(resolution.y,resolution.x*1.25)/max(1.0,d);
    beads = mix(0.5,beads,smoothstep(7.0,37.0,density));
    silk = mix(0.5,silk,smoothstep(3.0,23.0,density));
    float flow = 0.31*band+0.439*silk+0.251*beads;
    float flare = 0.13+0.377*smoothstep(0.411,1.39,p.x);
    float spread = width*(0.531+flare*u+0.231*band);
    float center = bell(crossX*width/(spread*(0.81+0.51*band)));
    flow += 0.37*(surges-0.5)+0.137*(split-0.5);
    float broken = smoothstep(0.237,0.791,0.47*surges+0.331*silk+0.199*split);
    float alpha = (0.191+0.721*cascades)*center*(0.44+0.617*jitter+0.37*flow);
    alpha *= 0.23+0.59*broken+0.57*smoothstep(0.191,0.81,jitter);
    alpha *= smoothstep(0.0,0.083,u)*(1.0-smoothstep(0.891,1.0,u));
    alpha *= 1.0-smoothstep(1.31,1.77,abs(crossX));
    if (viewShift>0.0) { alpha *= smoothstep(0.10,0.25,abs(ray.z)); }
    float wet = smoothstep(0.291,0.719,0.29*jitter+0.71*flow);
    vec3 white = mix(vec3(0.153,0.219,0.237),vec3(1.171,1.291,1.337),wet);
    float light = 0.193+0.513*sunbeams+0.27*bell((u-0.923+0.081*(line-0.5))*6.91)*(0.31+0.77*flow);
    return mix(bg,white*light,sat(alpha*(0.317+0.767*wet))*smoothstep(-0.117,0.041,depth-d));
}
// The spray occupies the volume from impact point to lip. Integrate
// a Gaussian chord clipped against the first solid, with no near-plane cut.
vec3 mistCloud(vec3 eye, vec3 ray, vec3 p, vec3 size, float depth, vec3 bg) {
    vec3 v = ray/size;
    vec3 delta = (p-eye)/size;
    float t = dot(v,delta)/dot(v,v);
    vec3 q = t*v-delta;
    float a = dot(q,q);
    if (a>6.0 || t<0.0) { return bg; }
    float visibility = smoothstep(-0.83,0.731,(depth-t)*length(v));
    vec2 plane = vec2(q.x-0.71*q.z,q.y);
    float gust = noise2Z(plane*vec2(4.33,3.7)+vec2(3.71*p.x,-4.0*fract(time)),4.0);
    float plume = noise2Z(plane*vec2(9.3,11.7)+vec2(1.91*gust,-13.0*fract(time)),13.0);
    float jets = smoothstep(0.17,0.73,0.51*gust+0.49*plume);
    float a1 = visibility*exp(-a)*(0.39+0.831*jets)*(0.191+0.451*mist+0.219*cascades);
    vec3 c = vec3(0.713,0.797,0.811)*(0.571+0.91*sunbeams+0.31*jets);
    return mix(bg,c,sat(a1));
}

// Lip and width of each fall, and where it lands.
const vec4 FALL_LIP[9] = vec4[9](
    vec4(-0.251,6.81,16.97,0.411),
    vec4(-1.137,1.69,11.49,0.419),
    vec4(-1.23,1.701,11.611,0.139),
    vec4(2.837,7.319,16.551,0.237),
    vec4(2.451,5.077,14.53,0.291),
    vec4(1.711,3.811,12.93,0.233),
    vec4(1.419,2.251,11.671,0.423),
    vec4(1.09,2.223,11.691,0.131),
    vec4(1.79,2.137,11.731,0.091)
);
const vec3 FALL_POOL[9] = vec3[9](
    vec3(-1.131,1.59,12.43),
    vec3(-0.611,-0.091,10.671),
    vec3(-0.851,-0.131,10.667),
    vec3(2.41,4.91,14.831),
    vec3(1.86,3.63,13.137),
    vec3(1.311,1.991,11.817),
    vec3(1.37,-0.139,11.159),
    vec3(0.59,-0.119,10.931),
    vec3(1.983,-0.109,11.211)
);
// The clouds of spray, and their size.
const vec3 SPRAY_AT[5] = vec3[5](
    vec3(1.37,2.161,11.73),
    vec3(-1.041,1.673,11.87),
    vec3(-0.627,0.137,10.73),
    vec3(1.169,0.077,11.169),
    vec3(1.91,3.691,13.31)
);
const vec3 SPRAY_SIZE[5] = vec3[5](
    vec3(0.317,0.277,0.37),
    vec3(0.71,0.179,1.29),
    vec3(0.93,0.319,0.79),
    vec3(0.461,0.287,0.571),
    vec3(0.291,0.27,0.39)
);
vec3 cataracts(vec3 eye, vec3 ray, float depth, vec3 bg) {
    if (viewShift>0.0) {
        // Test the entire spray volume before intersecting individual sheets.
        vec3 invRay = (step(vec3(0.0),ray)*2.0-vec3(1.0))/max(abs(ray),vec3(0.000001));
        vec3 a = (vec3(-2.04,-0.43,10.17)-eye)*invRay;
        vec3 b = (vec3(3.67,7.61,17.28)-eye)*invRay;
        vec3 nearT = min(a,b);
        vec3 farT = max(a,b);
        if (max(0.0,max(nearT.x,max(nearT.y,nearT.z)))>min(depth+0.38,min(farT.x,min(farT.y,farT.z)))) { return bg; }
    } else if (ray.z<0.65 || depth*ray.z<8.81 || abs(ray.x)>0.61) { return bg; }
    vec3 c = bg;
    for (int i = resolution.x<0.0 ? 1 : 0; i<9; i++) { c = chute(eye,ray,FALL_LIP[i].xyz,FALL_POOL[i],FALL_LIP[i].w,depth,c); }
    for (int i = resolution.x<0.0 ? 1 : 0; i<5; i++) { c = mistCloud(eye,ray,SPRAY_AT[i],SPRAY_SIZE[i],depth,c); }
    return c;
}
vec3 ribbons(vec3 eye, vec3 ray, float depth, vec3 bg) {
    if (viewShift==0.0 && (ray.x>0.0 || depth<1.37)) { return bg; }
    vec3 c = bg;
    for (int j = 0; j<2; j++) {
        float z = springZ(float(j));
        float dz = 24.0*fract((z-scroll()+1.11)/24.0)-1.11;
        float rangeToSpring = dz;
        float weight = 1.0;
        vec2 facing = vec2(0.0,1.0);
        if (viewShift>0.0) {
            float oldZ = dz;
            dz = eye.z+period(z-scroll()-eye.z);
            vec2 bank = vec2(springX(float(j))+0.25,dz)-eye.xz;
            float distanceToBank = max(0.0001,length(bank));
            facing = mix(facing,bank/distanceToBank,viewShift);
            float norm = length(facing);
            if (norm<0.0001) { continue; }
            facing /= norm;
            rangeToSpring = mix(oldZ,distanceToBank,viewShift);
            // Repeated springs change period at the opposite reach.
            weight = 1.0-smoothstep(10.17,11.95,abs(dz-eye.z));
            if (abs(oldZ-dz)>12.0) { weight *= viewShift; }
        }
        if (rangeToSpring<0.03 || rangeToSpring>15.51) { continue; }
        float start = springY(float(j));
        float d = 0.0;
        if (viewShift>0.0) {
            float denom = dot(ray.xz,facing);
            if (abs(denom)<0.0001) { continue; }
            d = dot(vec2(springX(float(j))+0.25,dz)-eye.xz,facing)/denom;
            if (d<=0.0) { continue; }
        } else { d = dz/ray.z; }
        float y = eye.y+ray.y*d;
        float plume = smoothstep(1.71,3.51,rangeToSpring)*(1.0-smoothstep(12.0,15.51,rangeToSpring));
        if (viewShift>0.0) { plume = mix(plume,weight*smoothstep(0.03,0.41,rangeToSpring),viewShift); }
        vec3 spray = mistCloud(eye,ray,vec3(springX(float(j))+0.51,0.07,dz),vec3(0.449,0.171,0.417),depth,c);
        c = mix(c,spray,plume);
        if (y< -0.09 || y>start || depth<d-0.09) { continue; }
        float u = sqrt(max(0.0,1.0-y/start));
        float x = springX(float(j))+0.51*u;
        float wind = 0.03*sin(13.0*u+0.67*sin(season()))*u;
        float wx = (eye.x+d*ray.x-x+wind)*2.681;
        if (viewShift>0.0) {
            vec2 offset = eye.xz+d*ray.xz-vec2(x,dz);
            wx = (dot(offset,vec2(facing.y,-facing.x))+wind)*2.681;
        }
        if (abs(wx)>1.5) { continue; }
        float t = fract(time);
        float fx = noise2Z(vec2(21.117*wx,11.73*u-23.0*t),23.0);
        float drip = noise2Z(vec2(51.13*wx+fx,31.73*u-62.0*t),62.0);
        float opacity = smoothstep(0.39,0.797,0.411*fx+0.37*drip+0.219*noise2(vec2(wx*4.31,z)));
        float fade = plume*(1.0-smoothstep(8.0,10.17,rangeToSpring))*smoothstep(0.0,0.11,u)*(1.0-smoothstep(0.94,1.0,u));
        vec3 hue = mix(vec3(0.171,0.189,0.231),vec3(0.691,0.791,0.831),drip);
        c = mix(c,hue,opacity*bell(1.61*wx)*fade*cascades*0.81*smoothstep(-0.091,0.19,depth-d));
    }
    return c;
}
// Blend the three orthogonal cuts of the stone across sloping faces.
// A broken rind collects moisture below the porous, tufted cap.
float mineral(vec3 p, vec3 weights, float f) {
    vec3 q = p*f;
    vec3 slices = vec3(noise2Z(q.yz+vec2(13.0,5.0),24.0*f),
                       noise2Z(q.xz,24.0*f),noise2(q.xy+vec2(3.0,71.0)));
    return dot(weights,slices);
}
vec3 granite(vec3 p, vec3 normalIn, vec3 ray) {
    vec3 w = normalIn*normalIn;
    vec3 q = p+vec3(0.0,0.0,scroll());
    float face = mineral(q,w,5.0);
    float crust = mineral(q,w,17.0);
    float chip = mineral(q,w,43.0);
    float grit = mineral(q,w,131.0);
    float fp = p.z/(max(0.001,ray.z)*min(resolution.y,resolution.x*1.25)*max(0.691,abs(dot(normalIn,ray))));
    if (moved) {
        fp = length(p-station())*rigFov()/(min(resolution.y,resolution.x*1.25)*max(0.691,abs(dot(normalIn,ray))));
    }
    float detail = 1.0/(1.0+sq(78.0*fp));
    float mid = 1.0/(1.0+sq(31.0*fp));
    grit = mix(0.5,grit,detail);
    chip = mix(0.5,chip,mid);
    float lichen = smoothstep(0.491,0.721,0.471*face+0.341*crust+0.241*grit);
    float seam = abs(0.691*face+0.221*crust+0.088*chip-0.391);
    float fissure = bell(seam*46.0)*mid;
    float flakes = smoothstep(0.621,0.891,0.73*grit+0.27*chip);
    float wet = 1.0-smoothstep(0.057,0.41,p.y+0.141*(face-0.5));
    float pad = smoothstep(0.413,0.791,normalIn.y+0.361*(chip-0.5)+0.41*(face-0.5));
    float velvet = sat(1.41*moss*(0.23*lichen+pad)*smoothstep(0.033,0.181,p.y));
    float rough = sat(0.891-0.37*wet+0.311*velvet+0.37*(crust-0.5));
    vec3 grain = vec3(grit+0.63*crust-0.815,chip-0.5,0.61*face-grit+0.195);
    vec3 n = normalize(normalIn+grain*(0.21+0.41*rough));
    vec3 speck = mix(vec3(0.016,0.021,0.023),vec3(0.277,0.221,0.139),face*crust);
    speck += vec3(0.171,0.169,0.143)*flakes;
    vec3 cushion = mix(vec3(0.009,0.031,0.011),vec3(0.127,0.179,0.031),lichen*chip+0.19*grit);
    vec3 body = mix(speck*(1.0-0.731*wet),cushion,velvet)*(0.47+0.89*chip+0.231*grit);
    vec3 s = sun();
    float ndl = sat(dot(n,s));
    float sky = smoothstep(-0.53,0.913,n.y);
    float shade = 0.21+0.61*noise2Z(vec2(p.x*1.119,q.z*1.25),30.0);
    vec3 light = vec3(0.257,0.319,0.371)*(0.41+sky)+vec3(1.371,1.139,0.817)*sunbeams*shade*ndl;
    vec3 refl = reflect(ray,n);
    float sheen = smoothstep(-0.11,0.59,refl.y)*smoothstep(-0.21,0.81,n.y);
    float fresnel = 0.031+0.391*pow(1.0-sat(dot(-ray,n)),5.0);
    float glint = pow(sat(dot(refl,s)),87.0-73.0*rough)*sunbeams;
    vec3 film = vec3(0.537,0.639,0.731)*(0.41*sheen+0.097*flakes)*fresnel+vec3(1.27,1.21,1.11)*glint*(0.19+0.81*detail);
    float cover = (0.57+0.891*wet)*(1.0-0.67*velvet)*(0.37+1.07*grit);
    return (body*light+film*cover)*(1.0-0.711*fissure)*(0.691+0.31*smoothstep(0.0,0.083,p.y));
}
// Tiny rounded cobbles are resolved through the slope of the water
// surface. Every stone has its own crown, contact ring and mineral color.
vec3 shingle(vec2 p) {
    vec2 q = p*vec2(6.271,7.0);
    q.x += 0.37*sin(2.11*p.x+TAU*p.y/6.0);
    vec2 base = floor(q);
    float nearD = 19.0;
    vec2 point = vec2(0.0);
    float id = 0.0;
    for (int k = 0; k < 9; k++) {
        vec2 offset = vec2(float(k%3),float(k/3))-vec2(1.0);
        vec2 cell = base+offset;
        cell.y = wrapMod(cell.y,168.0);
        float seed = hashCell(ivec2(cell));
        vec2 delta = fract(q)-offset-vec2(0.231)-0.538*vec2(seed,hashCell(ivec2(cell+vec2(13.0,19.0))));
        float r = dot(delta,delta)/(0.63+0.491*seed);
        if (r<nearD) {
            nearD = r;
            point = delta;
            id = seed;
        }
    }
    float lift = sqrt(sat(1.0-4.37*nearD));
    vec3 n = normalize(vec3(1.77*point.x,lift,1.77*point.y)+vec3(0.0001));
    float grit = noise2Z(p*vec2(41.0,46.0),1104.0);
    vec3 pebble = mix(vec3(0.027,0.043,0.033),vec3(0.221,0.161,0.097),id*id);
    float chlorite = smoothstep(0.471,0.717,noise2Z(p*vec2(1.131,2.0),48.0));
    pebble = mix(pebble,vec3(0.041,0.063,0.033),chlorite*0.67);
    return pebble*(0.109+lift*sat(dot(n,sun())))*(0.49+1.19*grit);
}
vec3 jade(vec2 uv, vec3 p, vec3 ray, vec3 nIn, vec4 water) {
    float t = season();
    vec2 point = vec2(p.x,p.z+scroll());
    vec2 drop = p.xz-vec2(-0.51,10.97);
    float r = length(drop);
    float plungeWave = sin(r*22.0-t*7.0)*bell(r*0.471)*cascades;
    vec2 travelUV = point+vec2(0.0,6.0*fract(time));
    float a = noise2Z(travelUV*vec2(13.131,23.0),138.0);
    float b = noise2Z(travelUV*vec2(51.117,71.0),426.0);
    vec2 ripple = (a-0.5)*vec2(0.139,0.071)+(b-0.5)*vec2(-0.093,0.141);
    ripple += 0.119*plungeWave*drop/max(r,0.031);
    vec3 n = normalize(mix(vec3(0.0,1.0,0.0),nIn,0.471)+vec3(ripple.x,0.0,ripple.y));
    vec3 into = refract(ray,n,0.752);
    float h = max(0.0,water.w);
    float d = h/max(0.431,-into.y);
    vec2 st = point+d*into.xz;
    float trueDepth = max(0.0,p.y-bedAt(st).y);
    d = mix(d,trueDepth/max(0.431,-into.y),0.671);
    st = point+d*into.xz;
    float shore = sat(smoothstep(0.041,0.311,h)+0.79*smoothstep(3.7,7.0,p.z));
    float trans = exp(-d*1.491)*(1.0-smoothstep(3.971,8.111,p.z));
    vec3 base = mix(vec3(0.019,0.053,0.053),vec3(0.0067,0.071,0.054),emerald);
    base += vec3(0.019,0.341,0.173)*bell((p.z-8.1)*0.351)*bell((p.x-1.491)*0.717)*emerald*sunbeams;
    float sunFleck = noise2Z(st*vec2(6.71,7.0),168.0);
    // Brighten converging columns of the refracted sun path using the
    // local area change of a wave patch at the depth of the riverbed.
    vec2 entry = st+0.571*d*sun().xz;
    vec2 stepX = vec2(0.047,0.0);
    vec2 stepZ = stepX.yx;
    float h0 = bedAt(entry).z;
    float dx = bedAt(entry+stepX).z+bedAt(entry-stepX).z-2.0*h0;
    float dz = bedAt(entry+stepZ).z+bedAt(entry-stepZ).z-2.0*h0;
    float hxy = bedAt(entry+stepX+stepZ).z+bedAt(entry-stepX-stepZ).z-2.0*h0;
    float focal = 117.0*min(0.67,d);
    float area = (1.0+dx*focal)*(1.0+dz*focal)-sq((hxy-dx-dz)*0.5*focal);
    float caustic = sat(0.253/(0.191+abs(area)));
    vec3 bed = shingle(st)*(0.931+1.671*caustic*sunbeams);
    vec3 waterBody = mix(base*(0.39+0.61*shore),bed+vec3(0.004,0.019,0.011),trans);
    vec2 dim = vec2(textureSize(mirrorTex,0));
    vec2 offset = vec2(n.x-0.33*n.z,-n.z)*vec2(0.141,0.177);
    if (moved) {
        vec3 wave = inFilm(vec3(n.x,0.0,n.z));
        offset = mix(offset,vec2(wave.x-0.33*wave.z,-wave.z+wave.y)*vec2(0.141,0.177),viewShift);
    }
    vec2 v = clamp((uv+offset)*dim-vec2(0.5),vec2(0.0),dim-vec2(1.01));
    ivec2 i = ivec2(v);
    vec2 f = fract(v);
    vec3 reflCol = mix(mix(texelFetch(mirrorTex,i,0).rgb,texelFetch(mirrorTex,i+ivec2(1,0),0).rgb,f.x),
                       mix(texelFetch(mirrorTex,i+ivec2(0,1),0).rgb,texelFetch(mirrorTex,i+ivec2(1),0).rgb,f.x),f.y);
    float fres = mix(0.069,0.817,pow(max(0.0001,1.0-sat(dot(n,-ray))),3.91));
    vec3 col = mix(waterBody,reflCol*vec3(0.741,0.841,0.719),fres);
    vec3 hVec = halfLight(sun()-ray);
    float glint = (0.027+0.163*sunFleck)*pow(max(0.0001,sat(dot(n,hVec))),127.0)*sunbeams;
    col += vec3(1.43,1.211,0.91)*glint;
    float landing = bell((p.x-2.231-0.71*n.x)*2.91)*bell((p.z-7.49)*0.397);
    float bounce = smoothstep(-0.39,0.37,n.z*2.77-0.59*n.x)*sunbeams;
    col += vec3(0.39,0.291,0.091)*landing*bounce*(0.49+1.13*sunFleck);
    float foamLace = smoothstep(0.427,0.847,0.53*a+0.471*b);
    float riffle = smoothstep(0.71,0.94,0.5+0.5*sin(p.x*9.11+5.0*a-3.0*t));
    float wash = bell((p.z-11.0)*2.7)*bell((p.x-0.31)*0.841)*cascades;
    float foam = sat(0.371*riffle*bell(h*3.71)+wash+0.611*bell(h*19.1)+0.47*sat(plungeWave));
    vec2 curl = vec2(0.041*sin(49.0*h+4.0*t),0.17+0.11*a);
    float above = bedAt(point+curl).y;
    float trace = smoothstep(-0.031,0.121,above)*bell(h*3.7);
    foam += 0.891*trace*sq(0.5+0.5*sin(61.0*h+6.0*t+7.31*b));
    foam = sat(foam);
    return mix(col,vec3(0.69,0.761,0.779),foam*smoothstep(0.031,0.84,foamLace));
}
// Integrate a broken canopy aperture along the visible segment. A
// common sun axis controls the rock lighting, mist and specular path.
vec3 veil(vec3 eye, vec3 ray, vec3 color, float depth) {
    vec3 s = sun();
    float end = min(19.0,depth);
    vec3 glow = vec3(0.0);
    for (int i = 0; i<10; i++) {
        float d = end*(float(i)+0.5)/10.0;
        vec3 p = eye+ray*d;
        vec2 uv = p.xz+s.xz*(6.91-p.y)/s.y;
        float shaft = bell((uv.x+1.97)*1.041)*bell((uv.y-16.51)*0.139);
        shaft += 0.693*bell((uv.x-0.191)*1.471)*bell((uv.y-19.71)*0.31);
        float shade = noise2(uv*vec2(4.27,0.31)+vec2(0.169*sin(season()),0.0));
        float veilA = smoothstep(0.37,0.791,shade);
        float light = 0.171+0.841*veilA;
        float wisps = bell((p.z-11.13)*0.57)*bell((p.y-0.431)*0.89)*bell(p.x*0.71);
        glow += vec3(1.15,0.971,0.67)*shaft*light*(0.023+0.033*mist);
        glow += vec3(0.223,0.239,0.199)*wisps*cascades*mist;
    }
    float aerial = (0.0041+0.0141*mist)*smoothstep(3.31,18.0,depth);
    return mix(color,vec3(0.451,0.571,0.487),aerial)+glow*sunbeams*end*0.063*smoothstep(1.31,8.41,depth);
}
vec4 thicket(vec3 direction, vec4 back) {
    vec3 ray = inFilm(direction);
    vec3 sunlight = inFilm(sun());
    vec2 dir = ray.xy/(abs(ray.xy)+vec2(ray.z));
    ivec2 cell = clamp(ivec2(floor((vec2(1.0)+dir)*vec2(28.0,21.0))),ivec2(0),ivec2(55,41));
    float nearest = min(back.w,22.0);
    float shade = 0.0;
    float vein = 0.0;
    float color = 0.0;
    float broad = 0.0;
    float gloss = 0.0;
    float visible = 0.0;
    for (int page = 0; page<16; page++) {
        vec4 mask = texelFetch(tileTex,cell+ivec2(56*page,0),0);
        if (dot(mask,vec4(1.0))<0.5) { continue; }
        for (int lane = 0; lane<4; lane++) {
            uint bits = uint(mask[lane]);
            for (int j = 0; j < 24; j++) {
                if (bits==0u) { break; }
                int k = page*96+24*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 start = texelFetch(stemTex,ivec2(k,0),0);
                vec3 end = texelFetch(stemTex,ivec2(k,1),0).xyz;
                bool upstream = k>=1152 && k<1344;
                if (start.z<=0.05 || (!upstream && start.z>=18.0) || min(start.z,end.z)-start.w>nearest*ray.z) { continue; }
                vec3 axis = end-start.xyz;
                vec4 frame = texelFetch(stemTex,ivec2(k,2),0);
                vec3 across = frame.xyz;
                float inv = frame.w;
                vec3 lengthwise = inv*axis;
                vec3 n = cross(lengthwise,across);
                float facing = dot(n,ray);
                if (abs(facing)<0.0001) { continue; }
                float d = dot(start.xyz,n)/facing;
                if (d<0.01 || d>=nearest) { continue; }
                vec3 rel = (ray*d-start.xyz)*inv;
                float ax = dot(rel,lengthwise);
                if (ax<0.0 || ax>1.0) { continue; }
                float s = 4.0*ax*(1.0-ax);
                float curl = 0.139+0.037*sin(float(k));
                bool vine = (k%6==5 && gorgeAxis(start.xyz).y+station().y>1.79);
                float arc = curl*s;
                if (vine) { arc = 0.081*sin(11.0*ax+0.611*sin(season()))*s; }
                float side = dot(rel,across)-arc;
                float q = abs(side);
                float shape = hashCell(ivec2(vec2(float(k/6),13.0)))+0.089*float(k%6);
                float span = (0.107+0.031*sat(shape))*sqrt(s)*(1.0-0.37*ax);
                if (q>span) { continue; }
                float leaflet = ax*(11.0+7.0*fract(0.311*float(k)))-q*(4.71+5.51*ax)+0.39*step(0.0,side);
                float leaf = 2.0*abs(fract(leaflet)-0.5);
                float spine = bell(213.0*q);
                float blade = 0.0;
                if (vine) {
                    float offset = fract(6.0*ax-0.51*step(0.0,side));
                    float bud = abs(offset-0.57-1.73*q);
                    float mid = (0.071+0.021*shape)*sq(sin(3.14159*offset));
                    if (q>min(0.014,0.003+d*inv*0.00057) && (bud>0.213 || q>mid)) { continue; }
                    spine += 0.43*bell(bud*39.0);
                    blade = 1.0;
                } else if (shape<0.431) {
                    if (q>span*(0.91+0.061*sin(113.0*ax))) { continue; }
                    blade = 1.0;
                } else {
                    if (q>0.007 && leaf>0.941-0.711*q/max(0.0001,span)) { continue; }
                }
                broad = blade;
                nearest = d;
                vein = 0.31*spine+0.21*bell(7.91*leaf)+0.073*s;
                color = hashCell(ivec2(vec2(float(k),137.0)));
                float edge = q/max(0.0001,span);
                float foldLight = 0.41+0.711*leaf+0.33*step(0.0,side);
                float pin = abs(dot(n+0.337*across*(2.0*step(0.0,side)-1.0),halfLight(sunlight-ray)));
                gloss = pow(sat(pin),19.0)*foldLight*(1.0-edge);
                shade = (0.19+0.73*foldLight)*sat(0.11+0.31*ax+0.43*abs(dot(n,sunlight))+0.37*leaf)*smoothstep(0.0,0.441,ax);
                visible = smoothstep(0.05,0.37,start.z)*(1.0-smoothstep(14.0,18.0,start.z));
                if (upstream) { visible = 1.0; }
            }
        }
    }
    if (visible<=0.0) { return back; }
    float rim = bell(length(direction-sun())*4.131);
    float sideLight = smoothstep(-0.781,0.61,direction.x);
    vec3 lime = mix(vec3(0.009,0.043,0.021),vec3(0.071,0.139,0.041),color);
    vec3 c = lime*sq(shade)*(0.43+1.31*sideLight+5.77*rim)*sunbeams;
    c += vec3(0.047,0.093,0.027)*vein*(0.31+0.91*shade);
    c += vec3(0.021,0.047,0.006)*broad*(0.11+shade);
    c *= vec3(1.0)+vec3(0.61,0.31,0.017)*sideLight*sunbeams;
    c += vec3(0.111,0.149,0.051)*gloss*(0.37+1.131*sideLight);
    return mix(back,vec4(c,nearest),visible);
}
bool inRock(vec3 eye) {
    if (eye.y< -0.66) { return true; }
    float rolledZ = eye.z+scroll();
    if (eye.y<0.83 && abs(eye.x)<5.95 && eye.y<bedAt(vec2(eye.x,rolledZ)).x) { return true; }
    if (eye.y<9.31 && abs(eye.x)>1.651) {
        float face = 312.0+248.0*step(0.0,eye.x);
        float cliff = chartSample(vec2(face,0.0)+vec2(eye.y,rolledZ)*24.0).x;
        if (-abs(eye.x)<cliff) { return true; }
    }
    if (eye.z>9.917 && eye.y<11.3 && abs(eye.x)<7.98) {
        float shelf = chartSample(vec2(984.0,16.0)+eye.xy*24.0).x;
        if (-eye.z<shelf) { return true; }
    }
    return false;
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = openArc();
    vec3 eye = station();
    if (moved && inRock(eye)) { return vec4(0.0007,0.0013,0.0009,0.0); }
    vec3 ray = viewRay(uv);
    ivec2 size = ivec2(textureSize(contactTex,0));
    vec4 ground = texelFetch(contactTex,min(ivec2(uv*vec2(size)),size-ivec2(1)),0);
    float depth = ground.w;
    vec3 c = vec3(0.0);
    // How much of the open canopy shows: all of it, or the far fade.
    float open = 0.0;
    if (depth>=31.0) {
        depth = 31.0;
        open = 1.0;
    } else if (depth<0.0) {
        vec4 bank = bankLight(eye,ray,ground);
        c = bank.rgb;
        depth = bank.w;
    } else {
        vec3 p = eye+ray*depth;
        vec4 soil = bedAt(vec2(p.x,p.z+scroll()));
        if (soil.w>0.0) { c = jade(uv,p,ray,ground.xyz,soil); }
        else { c = granite(p,ground.xyz,ray); }
        if (viewShift>0.0 && depth>16.0) { open = smoothstep(16.0,23.71,depth)*viewShift; }
    }
    if (open>0.0) { c = mix(c,canopyLight(ray),open); }
    c = cataracts(eye,ray,depth,c);
    c = ribbons(eye,ray,depth,c);
    vec4 ferns = thicket(ray,vec4(c,depth));
    depth = ferns.w;
    c = veil(eye,ray,ferns.rgb,depth);
    return vec4(max(c,vec3(0.0)),depth);
}

void main() { fragColor = draw(v_texCoord); }
