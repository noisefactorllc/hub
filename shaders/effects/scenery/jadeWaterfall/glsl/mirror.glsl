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
uniform sampler2D quadTex;
uniform sampler2D peakTex;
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
// Parametrize each chart as (u, v, elevation). Stride whole empty tiles,
// then solve the quadratic against the bilinear patch over each crossed cell.
vec4 intersectChart(vec3 o, vec3 dir, vec2 start, vec2 range, float gate, float cap) {
    float d = max(gate,0.017);
    vec2 inv = vec2(1.0)/max(abs(dir.xy),vec2(0.000001));
    vec2 edges = step(vec2(0.0),dir.xy);
    vec2 v = dir.xy*24.0;
    for (int k = 0; k<1024; k++) {
        if (d>=cap) { break; }
        vec3 pos = o+d*dir;
        vec2 uv = pos.xy*24.0+start;
        // Negative rays own the cell just below an exact lattice boundary.
        vec2 lower = mix(ceil(uv)-vec2(1.0),floor(uv),edges);
        if (lower.x<range.x || lower.x>=range.y) { break; }
        ivec2 cell = ivec2(lower);
        cell.y -= 576*int(floor((lower.y+0.5)/576.0));
        float high = texelFetch(peakTex,cell/8,0).x;
        vec2 tileSpan = abs(floor(lower*0.125)+edges-uv*0.125)*inv;
        float skip = min(tileSpan.x,tileSpan.y)/3.0;
        if (min(pos.z,pos.z+skip*dir.z)>high) {
            d += skip+0.000004;
            continue;
        }
        vec2 a = uv-lower;
        vec2 nextCell = abs(edges-a)*inv;
        float span = min(nextCell.x,nextCell.y)/24.0;
        vec4 h = texelFetch(quadTex,cell,0);
        float bend = h.w-h.z-h.y+h.x;
        vec2 grad = vec2(h.y-h.x,h.z-h.x);
        float c = pos.z-h.x-dot(a,grad)-bend*a.x*a.y;
        float b = dir.z-dot(v,grad)-bend*(v.x*a.y+v.y*a.x);
        float disc = b*b+4.0*bend*v.x*v.y*c;
        float denom = sqrt(max(disc,0.0))-b;
        if (c<=0.0 || (disc>=0.0 && denom*span>=2.0*c)) {
            float dt = max(0.0,2.0*c)/max(0.0000001,denom);
            float x = start.x+24.0*(o.x+dir.x*(d+dt));
            if (x<range.x || x>=range.y) { break; }
            vec2 slope = grad+bend*(a+v*dt).yx;
            return vec4(normalize(vec3(-24.0*slope,1.0)),d+dt);
        }
        d += span+0.000004;
    }
    return vec4(0.0,0.0,1.0,51.0);
}
vec4 abutmentHit(vec3 eye, vec3 ray, float limit) {
    float side = 2.0*step(0.0,ray.x)-1.0;
    float gate = max(0.0,(1.651-eye.x*side)/max(0.00001,abs(ray.x)));
    // The virtual eye can begin below the side chart.
    if (eye.y< -0.6666) {
        if (ray.y<=0.0) { return vec4(0.0,0.0,1.0,51.0); }
        gate = max(gate,(-0.6666-eye.y)/ray.y);
    }
    if (gate>=limit) { return vec4(0.0,0.0,1.0,51.0); }
    float first = 296.0+248.0*step(0.0,ray.x);
    vec3 origin = vec3(eye.y,eye.z+scroll(),-side*eye.x);
    vec4 a = intersectChart(origin,vec3(ray.y,ray.z,-abs(ray.x)),vec2(first+16.0,0.0),vec2(first,first+240.0),gate,limit);
    return vec4(-side*a.z,a.x,a.y,a.w);
}
vec4 fallHit(vec3 eye, vec3 ray, float limit) {
    if (ray.z<=0.0) { return vec4(0.0,0.0,1.0,51.0); }
    float start = max(0.0,(9.917-eye.z)/max(ray.z,0.00001));
    if (start>=limit || abs(eye.x+ray.x*start)>=7.987) { return vec4(0.0,0.0,1.0,51.0); }
    vec4 a = intersectChart(vec3(eye.xy,-eye.z),vec3(ray.xy,-ray.z),vec2(984.0,16.0),vec2(792.0,1176.0),start,limit);
    return vec4(a.xy,-a.z,a.w);
}
vec4 channelHit(vec3 eye, vec3 ray, float limit) {
    if (ray.y>=0.0) { return vec4(0.0,1.0,0.0,51.0); }
    vec3 origin = vec3(eye.x,eye.z+scroll(),eye.y);
    // Include the highest exposed block and the lowest wave trough.
    float first = max(0.017,(eye.y-0.821)/(-ray.y));
    float last = min(limit,(eye.y+0.061)/(-ray.y));
    vec4 a = intersectChart(origin,ray.xzy,vec2(144.0,0.0),vec2(0.0,288.0),first,last);
    return a.xzyw;
}
// Signed distances distinguish the two walls and the far staircase
// from the riverbed. All rays reuse the same normal and visibility.
vec4 firstBank(vec3 eye, vec3 ray, vec4 bed) {
    vec4 wall = abutmentHit(eye,ray,min(27.0,bed.w));
    vec4 ledge = fallHit(eye,ray,min(25.0,min(wall.w,bed.w)));
    if (wall.w<min(27.0,bed.w) && wall.w<ledge.w) { return vec4(wall.xyz,-wall.w); }
    if (ledge.w<min(25.0,bed.w)) { return vec4(ledge.xyz,-32.0-ledge.w); }
    return bed;
}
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
        observer.y = -observer.y;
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
    if (hit.w>=31.0) { return vec4(canopyLight(ray),31.0); }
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
vec4 wildBank(vec3 eye, vec3 ray) {
    vec4 hit = firstBank(eye,ray,vec4(0.0,0.0,0.0,31.0));
    vec4 base = bankLight(eye,ray,hit);
    vec3 c = cataracts(eye,ray,base.w,base.rgb);
    c = ribbons(eye,ray,base.w,c);
    return vec4(c,base.w);
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = openArc();
    vec3 flipY = vec3(1.0,-1.0,1.0);
    vec3 ray = viewRay(uv)*flipY;
    if (ray.y< -0.119) { return vec4(0.0); }
    return wildBank(station()*flipY,ray);
}

void main() { fragColor = draw(v_texCoord); }
