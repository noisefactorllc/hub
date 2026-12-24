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
uniform float sunlight;
uniform float sunAngle;
uniform float cypress;
uniform float patina;
uniform float warmth;
uniform sampler2D aggregateTex;
uniform sampler2D lightTex;
uniform sampler2D faceTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float BAY_Z = 4.2;
const float PERIOD_Z = 25.2;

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
        mix(hash21(ivec2(floor(i))), hash21(ivec2(floor(i + vec2(1.0, 0.0)))), u.x),
        mix(hash21(ivec2(floor(i + vec2(0.0, 1.0)))), hash21(ivec2(floor(i + vec2(1.0, 1.0)))), u.x),
        u.y
    );
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(ivec2(floor(vec2(i.x, y0)))), hash21(ivec2(floor(vec2(i.x + 1.0, y0)))), u.x),
        mix(hash21(ivec2(floor(vec2(i.x, y1)))), hash21(ivec2(floor(vec2(i.x + 1.0, y1)))), u.x),
        u.y
    );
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

float fbm4(vec2 p) {
    float s = 0.0;
    float a = 0.5;
    vec2 q = p;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

float sdBox(vec3 p, vec3 b) {
    vec3 q = abs(p) - b;
    return length(max(q, vec3(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}



vec4 field(vec2 p) {
    vec2 g = fract(p)*512.0;
    ivec2 i = ivec2(floor(g));
    ivec2 j = (i+ivec2(1)) & ivec2(511);
    vec2 f = fract(g);
    return mix(mix(texelFetch(aggregateTex,i,0),texelFetch(aggregateTex,ivec2(j.x,i.y),0),f.x),
               mix(texelFetch(aggregateTex,ivec2(i.x,j.y),0),texelFetch(aggregateTex,j,0),f.x),f.y);
}


float ridge(float az) {
    // Distant sunlit misty Tuscan hillside dotted with slender cypress spires
    float hillBase = 0.135 + 0.058 * sin(az * 3.1 - 0.55) + 0.022 * cos(az * 7.2 + 0.75);
    float azW = az + 0.022 * (fbm4(vec2(az * 9.5, 1.7)) - 0.5);
    float spireNoise = noise2(vec2(azW * 48.0, 3.1)) * 0.65 + noise2(vec2(azW * 96.0, 7.4)) * 0.35;
    float cypSpires = 0.044 * pow(max(0.0, spireNoise - 0.46) * 1.95, 1.7) * sat(cypress);
    return hillBase + cypSpires;
}

vec3 evalTuscanSky(vec3 rd, vec3 sunDir) {
    float sBoost = 0.62 + 0.55 * sat(sunlight);
    float up = sat(rd.y);
    float sunDot = sat(dot(rd, sunDir));
    float az = atan(rd.x, max(rd.z, 0.001));
    if (rigChanged() && dot(rd.xz,rd.xz)>0.0000001) { az = atan(rd.x,rd.z); }

    vec3 zenCol = vec3(0.245, 0.52, 0.81);
    vec3 midCol = vec3(0.82, 0.84, 0.79);
    vec3 horCol = vec3(1.05, 0.88, 0.62) * sBoost;
    vec3 sky = mix(horCol, midCol, smoothstep(0.03, 0.34, up));
    sky = mix(sky, zenCol, smoothstep(0.071, 0.433, up));
    sky += vec3(1.12, 0.92, 0.56) * pow(max(1e-4, sunDot), 15.0) * 0.29 * sBoost;

    // Cross-fade two overlapping longitudes before testing the ridge silhouette.
    float ridgeH = ridge(az);
    float wrap = 0.0;
    if (az< -2.57) {
        wrap = 1.0-smoothstep(-3.14159265,-2.57,az);
        ridgeH = mix(ridgeH,ridge(az+TAU),wrap);
    }
    if (rd.y < ridgeH) {
        float hillTex = fbm4(vec2(az * 26.0, rd.y * 34.0));
        if (wrap>0.0) { hillTex = mix(hillTex,fbm4(vec2((az+TAU)*26.0,rd.y*34.0)),wrap); }
        vec3 hillCol = mix(vec3(0.24, 0.30, 0.18), vec3(0.56, 0.50, 0.34), sat(hillTex * 0.62 + 0.32));
        hillCol = mix(hillCol, vec3(0.88, 0.82, 0.66) * sBoost, 0.54);
        sky = mix(sky, hillCol, 1.0 - smoothstep(ridgeH - 0.004, ridgeH, rd.y));
    }

    return sky;
}

// Exit distance for a ray starting inside a barrel vault.
float barrel(vec2 q, vec2 d, float r) {
    float a = max(0.0000001,dot(d,d));
    float b = dot(q,d);
    float c = dot(q,q)-r*r;
    return (-b+sqrt(max(0.0,b*b-a*c)))/a;
}

// The ceiling is the union of the long barrel and the cross vaults.
float roofGap(vec3 p, float scroll) {
    float dz = wrapMod(p.z+scroll,BAY_Z)-0.5*BAY_Z;
    return 2.24-length(vec2(min(abs(p.x),abs(dz)),max(0.0,p.y-3.05)));
}

float walkEntry(vec3 eye, vec3 ray, float scroll) {
    vec2 inv = (2.0*step(vec2(0.0),ray.xy)-vec2(1.0))/max(abs(ray.xy),vec2(0.0000001));
    vec2 a = (vec2(-2.20,0.0)-eye.xy)*inv;
    vec2 b = (vec2(1.84,5.29)-eye.xy)*inv;
    vec2 lo = min(a,b);
    vec2 hi = max(a,b);
    float t = max(0.0,max(lo.x,lo.y));
    float endT = min(hi.x,hi.y);
    for (int i=0; i<48; i++) {
        if (t>=endT) { break; }
        vec3 p = eye+ray*t;
        float gap = roofGap(p,scroll);
        if (gap>0.0004) { return t+0.0001; }
        t += max(0.002,1.6*(0.001-gap));
    }
    return -1.0;
}

vec4 highVault(vec3 eye, vec3 rd, float scroll) {
    float d = 0.0002;
    for (int j=0; j<64; j++) {
        vec3 p = eye+rd*d;
        if (d>38.0 || p.y<3.05 || abs(p.x)>2.24) { break; }
        float gap = roofGap(p,scroll);
        if (gap<0.0004) {
            float dz = wrapMod(p.z+scroll,BAY_Z)-0.5*BAY_Z;
            vec3 axis = vec3(0.0,p.y-3.05,dz);
            if (abs(p.x)<abs(dz)) { axis = vec3(p.x,p.y-3.05,0.0); }
            if (dot(axis,rd)>0.0) { return vec4(d,-normalize(axis)); }
        }
        d += max(1.3*gap,0.0018);
    }
    return vec4(100.0,0.0,0.0,0.0);
}

vec4 vault(vec3 eye, vec3 rd, float z) {
    if ((BAY!=0 || rigChanged()) && eye.y>3.05) { return highVault(eye,rd,z); }
    if (rd.y<0.0001) { return vec4(100.0,0.0,0.0,0.0); }
    float t = (3.05-eye.y)/rd.y;
    if (t>48.0 || abs(eye.x+rd.x*t)>2.245) { return vec4(100.0,0.0,0.0,0.0); }
    vec2 a = vec2(eye.x+rd.x*t,0.0);
    // The groin is the union of the long barrel and the cross vault.
    // Start at the spring of the first gap between the cross vaults.
    float u = t+barrel(a,rd.xy,2.24);
    float shoulder = t+sqrt(2.24*2.24-0.25*BAY_Z*BAY_Z)/rd.y;
    float start = max(u,shoulder);
    vec3 p = eye+rd*start;
    float bz = wrapMod(p.z+z,BAY_Z)-0.5*BAY_Z;
    vec2 groove = vec2(bz,p.y-3.05);
    if (dot(groove,groove)<2.24*2.24 || u<shoulder) {
        float more = barrel(groove,rd.zy,2.24);
        vec2 n = -normalize(groove+rd.zy*more);
        return vec4(start+more,0.0,n.y,n.x);
    }
    return vec4(start,-normalize(vec2(p.x,p.y-3.05)),0.0);
}

vec4 aisle(vec3 eye, vec3 rd, float z) {
    if (rd.x>=-0.0001) { return vec4(100.0,0.0,0.0,0.0); }
    float t = (-2.2-eye.x)/rd.x;
    vec3 p = eye+t*rd;
    float bay = floor((p.z+z)/BAY_Z);
    float width = wrapMod(p.z+z,BAY_Z)-0.5*BAY_Z;
    float bottom = 1.06;
    float top = 2.33;
    float halfSpan = 0.43;
    if (wrapMod(bay,2.0)>0.5) {
        bottom = 0.0;
        halfSpan = 0.58;
    }
    float sideZ = 1.0;
    if ((BAY!=0 || rigChanged()) && rd.z<0.0) { sideZ = -1.0; }
    float offset = min(0.31/(-rd.x),(halfSpan-sideZ*width)/max(0.00001,abs(rd.z)));
    if (offset>0.0 && abs(width)<halfSpan && p.y>bottom && p.y<top) {
        if (rd.y<0.0 && (bottom-p.y)/rd.y<offset) { return vec4(t+(bottom-p.y)/rd.y,0.0,1.0,0.0); }
        if (rd.y>0.0 && (top-p.y)/rd.y<offset) { return vec4(t+(top-p.y)/rd.y,0.0,-1.0,0.0); }
        if (offset<0.31/(-rd.x)) { return vec4(t+offset,0.0,0.0,-sideZ); }
        return vec4(t+offset,1.0,0.0,0.0);
    }
    return vec4(t,1.0,0.0,0.0);
}

// Stone arch cutouts are bounded on both faces of the arcade. Exiting
// the arch between those faces hits the soffit, including its underside.
vec4 archHit(vec3 eye, vec3 rd, float z, float start, float endT) {
    float t = start;
    if (rd.y>0.0) { t = max(t,(3.17-eye.y)/rd.y); }
    float y = eye.y+rd.y*t;
    if (t>endT || y<3.16998) { return vec4(100.0,0.0,0.0,0.0); }
    float bz = wrapMod(z+rd.z*t,BAY_Z)-0.5*BAY_Z;
    vec2 ring = vec2(bz,y-3.17);
    if (dot(ring,ring)>=1.83*1.83) {
        if (t>start) { return vec4(t,0.0,-1.0,0.0); }
        return vec4(t,-1.0,0.0,0.0);
    }
    float exitT = barrel(ring,rd.zy,1.83);
    if (t+exitT>endT || ring.y+rd.y*exitT<0.0) { return vec4(100.0,0.0,0.0,0.0); }
    vec2 n = -normalize(ring+rd.zy*exitT);
    return vec4(t+exitT,0.0,n.y,n.x);
}

// The stepped surrounds and corbels project out from the recessed face.
float frameDistance(vec3 p, float z) {
    float mid = wrapMod(p.z+z,BAY_Z)-0.5*BAY_Z;
    float halfWidth = 0.43;
    float bottom = 1.06;
    if (wrapMod(floor((p.z+z)/BAY_Z),2.0)>0.5) { halfWidth = 0.58; bottom = 0.0; }
    float end = abs(mid)-halfWidth;
    float shaft = sdBox(vec3(p.x+2.136,p.y-0.5*(2.32+bottom),end-0.076),vec3(0.078,0.5*(2.32-bottom),0.073));
    float stepOut = sdBox(vec3(p.x+2.075,p.y-2.438,mid),vec3(0.133,0.066,halfWidth+0.23));
    float lip = sdBox(vec3(p.x+2.106,p.y-2.347,mid),vec3(0.119,0.042,halfWidth+0.164));
    float sill = sdBox(vec3(p.x+2.092,p.y-bottom+0.047,mid),vec3(0.186,0.056,halfWidth+0.24));
    float cap = min(lip,min(stepOut,sill));
    float pierZ = 0.5*BAY_Z-abs(mid);
    float column = sdBox(vec3(p.x+2.167,p.y-1.69,pierZ),vec3(0.071,1.72,0.16));
    float roll = sdBox(vec3(p.x+2.086,p.y-3.11,pierZ),vec3(0.15,0.097,0.278));
    float bell = max(length(vec2(p.x+2.246,pierZ))-0.15-0.16*smoothstep(2.86,3.17,p.y),abs(p.y-3.0)-0.19);
    float impost = sdBox(vec3(p.x+2.136,p.y-3.512,pierZ),vec3(0.14,0.399,0.231));
    float post = min(impost,min(min(roll,column),bell));
    return min(post,min(shaft,cap));
}

vec4 frameHit(vec3 eye, vec3 rd, float z, float limit) {
    float t = max(0.0,(-1.87-eye.x)/rd.x);
    float endT = min(limit,(-2.2-eye.x)/rd.x);
    for (int i = 0; i<24; i++) {
        if (t>endT) { break; }
        vec3 point = eye+rd*t;
        float d = frameDistance(point,z);
        if (d<0.001+t*0.00022) {
            float e = 0.003;
            vec3 gn = vec3(frameDistance(point+vec3(e,0.0,0.0),z),frameDistance(point+vec3(0.0,e,0.0),z),frameDistance(point+vec3(0.0,0.0,e),z));
            return vec4(t,normalize(gn-vec3(d)+vec3(0.000001)));
        }
        t += d*0.93;
    }
    return vec4(100.0,0.0,0.0,0.0);
}
float pier(vec3 p, float zScroll) {
    float pierZ = abs(wrapMod(p.z+zScroll+0.5*BAY_Z,BAY_Z)-0.5*BAY_Z);
    float colH = p.y - 0.98;
    vec2 colXZ = vec2(p.x - 2.15, pierZ);
    float colRadXZ = length(colXZ);
    float colAng = atan(max(0.00001,pierZ), p.x - 2.15);
    float colR = mix(0.205, 0.162, sat(colH / 2.02));
    float dShaft = max(colRadXZ - colR, max(-colH, colH - 1.94));
    float dPlinth = sdBox(vec3(p.x - 2.15, p.y - 1.02, pierZ), vec3(0.26, 0.06, 0.26));
    float dTorusBase = max(colRadXZ - (0.238 - 0.025 * abs(p.y - 1.11) / 0.055), abs(p.y - 1.11) - 0.055);
    float dNeckRing = max(colRadXZ - 0.186, abs(p.y - 2.86) - 0.032);
    // Sculpted Corinthian-flared capital with carved acanthus leaf flutes & volute corner swell
    float capT = sat((p.y - 2.88) / 0.25);
    float leafFlute = 0.022 * sin(colAng * 8.0) * sin(capT * PI);
    float capR = mix(0.165, 0.275, capT * capT * 0.7 + capT * 0.3) + leafFlute;
    float capBell = max(colRadXZ - capR, abs(p.y - 3.00) - 0.13);
    float capAbacus = sdBox(vec3(p.x - 2.15, p.y - 3.16, pierZ), vec3(0.31, 0.055, 0.31));


    float baseBead = length(vec2(colRadXZ-0.201,p.y-1.177))-0.019;
    float heel = length(vec2(colRadXZ-0.23,p.y-1.108))-0.033;
    float rim = length(vec2(colRadXZ-0.174,p.y-2.811))-0.016;
    float collar = min(min(baseBead,heel),min(dNeckRing,rim));
    float bead = length(vec2(colRadXZ-0.257,p.y-3.106))-0.024;
    vec3 scroll = vec3(abs(colXZ.x)-0.198,p.y-3.044,pierZ-0.191);
    float volute = max(length(scroll.yz)-0.069,abs(scroll.x)-0.069);
    float notch = 0.037-length(scroll.yz);
    volute = max(volute,min(notch,scroll.x-0.026));
    float drape = abs(sin(6.0*colAng+0.41*sin(capT*PI)));
    float hook = length(vec2(colRadXZ-capR+0.004,p.y-2.994+0.032*drape))-0.022;
    float crown = min(min(capBell,capAbacus),min(bead,min(volute,hook)));
    return min(min(dShaft,min(dPlinth,dTorusBase)),min(collar,crown));
}

vec4 colonnade(vec3 eye, vec3 rd, float z, float maxT) {
    float start = max(0.0,(1.84-eye.x)/rd.x);
    float edge = (2.46-eye.x)/rd.x;
    vec4 best = archHit(eye,rd,z,max(0.0,(1.89-eye.x)/rd.x),(2.41-eye.x)/rd.x);
    float endT = min(min(best.x,maxT),edge);
    float y = eye.y+start*rd.y;
    if (y<0.975) {
        if (y>=0.845) { return vec4(start,-1.0,0.0,0.0); }
        return vec4((1.91-eye.x)/rd.x,-1.0,0.0,0.0);
    }
    if (rd.y<0.0) {
        float cap = (0.975-eye.y)/rd.y;
        if (cap<endT) { best = vec4(cap,0.0,1.0,0.0); endT = cap; }
    } else if (y>=3.215) { return best; }
    float t = start;
    for (int i = 0; i<47; i++) {
        if (t>=endT) { break; }
        vec3 p = eye+rd*t;
        float d = pier(p,z);
        if (d<0.0008+t*0.00018) {
            float e = 0.002+0.00018*t;
            vec3 normal = vec3(pier(p+vec3(e,0.0,0.0),z)-d,pier(p+vec3(0.0,e,0.0),z)-d,pier(p+vec3(0.0,0.0,e),z)-d);
            return vec4(t,normalize(normal+vec3(0.000001)));
        }
        t += mix(0.839,0.428,smoothstep(2.72,2.91,p.y))*d;
    }
    return best;
}

// The nearest point of the ray and a tapering branch axis gives
// a tight thickness interval even when the fork is nearly end on.
float branchT(vec3 startPt, vec3 rd, vec3 a, vec3 b, float r0, float r1) {
    vec3 s = b-a;
    vec3 q = startPt-a;
    vec3 d = s-rd*dot(rd,s);
    float k = sat(dot(q,d)/max(0.00001,dot(d,d)));
    vec3 rel = q-k*s;
    float dist = -dot(rel,rd);
    vec3 across = rel+dist*rd;
    float disc = sq(mix(r0,r1,k))-dot(across,across);
    if (disc<0.0) { return 1000.0; }
    return dist-sqrt(disc);
}

// A hollow, lobed leaf envelope. Project the weathered clusters on
// different axes at successive depths so holes stay open to the sun.
vec4 leaves(vec3 offset, vec3 rd, vec3 axes, float seed, float species, vec3 sunDir, vec4 back) {
    vec3 origin = offset/axes;
    vec3 d = rd/axes;
    float along = -dot(origin,d)/dot(d,d);
    vec3 nearPt = origin+along*d;
    float root = 1.19-dot(nearPt,nearPt);
    if (root<0.0 || along<0.0) { return back; }
    float radius = sqrt(root/dot(d,d));
    if (along-radius>=back.w) { return back; }
    vec4 result = back;
    float phase = fract(time)*TAU;
    float twinkle = 0.018*sin(phase+17.0*seed);
    for (int layer = 0; layer<4; layer++) {
        float side = 0.48-float(layer)*0.473;
        float t = along+side*radius;
        if (t<0.0 || t>=back.w) { continue; }
        vec3 local = origin+t*d;
        vec3 p = offset+t*rd;
        vec2 uv = vec2(p.z-0.47*p.x,p.y+0.32*p.x+0.23*p.z)+vec2(3.72*seed+twinkle*local.y,twinkle);
        vec2 needle = vec2(p.x-0.68*p.z,p.y+0.74*p.x);
        vec4 tuft = field(uv*vec2(0.285,0.209)+vec2(0.1*local.y));
        vec4 fleck = field(needle*vec2(0.84,0.56)+uv*0.46);
        float viewFade = smoothstep(6.0,26.0,t);
        fleck = mix(fleck,vec4(0.5),0.60*viewFade);
        float coverage = 0.59*tuft.x+0.14*tuft.y+0.18*fleck.g+0.31*fleck.a+0.16*fleck.b-0.18;
        float threshold = 0.375+0.371*dot(local,local)-0.097*species;
        threshold += 0.031*local.y-0.093*tuft.g;
        float shell = 1.0-dot(local,local)+0.52*(tuft.r-0.5)+0.29*(fleck.g-0.5)+0.24*(tuft.w-0.5);
        float alpha = smoothstep(threshold-0.07,threshold+0.041,coverage);
        alpha *= smoothstep(-0.03,0.149,shell)*smoothstep(0.0,0.16,root);
        if (alpha<0.007) { continue; }
        vec3 n = normalize(local+vec3(tuft.a-0.5,fleck.y-0.32,fleck.a-0.5)*1.36);
        float sun = sat(0.092+0.61*dot(n,sunDir)+0.61*fleck.b);
        float rim = (0.07+0.93*sq(1.0-sat(dot(n,-rd))))*sat(dot(rd,sunDir)+0.15);
        float flecks = smoothstep(0.41,0.93,fleck.x*0.53+fleck.z*0.67);
        float direct = (rim*0.96+sun*sun*0.74)*flecks*(0.16+0.84*tuft.w);
        vec3 dark = mix(vec3(0.031,0.045,0.015),vec3(0.009,0.021,0.008),species);
        vec3 leaf = mix(vec3(0.42,0.456,0.238),vec3(0.168,0.22,0.063),species);
        vec3 light = dark+leaf*(0.03+0.33*sun+0.156*local.y)*(0.43+0.77*tuft.g);
        light += vec3(1.57,1.34,0.564)*direct*(1.0-0.58*species)*(0.11+0.89*sunlight);
        result = vec4(mix(result.rgb,max(vec3(0.004),light),alpha),result.w);
        result.w = min(result.w,t);
    }
    return result;
}

vec4 olive(vec3 rel, vec3 rd, float seed, vec3 sunDir, vec4 back) {
    vec3 way = rel-vec3(0.0,2.0,0.0);
    float t = -dot(way,rd);
    vec3 point = way+rd*t;
    if (abs(point.y)>3.42 || dot(point,point)>12.25 || t-3.50>back.w) { return back; }
    vec3 joint = vec3(0.63*(seed-0.45),1.14+seed*0.43,0.21);
    vec3 knee = joint*0.55+vec3(-0.17,0.0,0.026);
    float wood = min(branchT(rel,rd,vec3(0.0,-0.11,0.0),knee,0.114,0.077),branchT(rel,rd,knee,joint,0.082,0.075));
    vec4 result = back;
    for (int i = 0; i<6; i++) {
        float k = float(i);
        float turn = 2.399963*k+7.0*seed;
        float h = fract(0.471*k+seed);
        vec3 axis = vec3(cos(turn),0.0,sin(turn));
        vec3 side = vec3(-axis.z,0.0,axis.x);
        vec3 split = joint+axis*(0.46+0.31*h)+vec3(0.0,0.48+0.66*h,0.0);
        vec3 tip = split+(0.69-0.52*h)*axis+vec3(0.0,0.47+0.89*h,0.0);
        vec3 leaf = tip+side*0.33+vec3(0.0,0.21,0.0);
        wood = min(wood,branchT(rel,rd,joint,split,0.061,0.029));
        wood = min(wood,branchT(rel,rd,split,tip,0.03,0.011));
        wood = min(wood,branchT(rel,rd,split,leaf,0.03,0.006));
        vec3 twig = tip-0.33*side+axis*0.29;
        wood = min(wood,branchT(rel,rd,split,twig,0.024,0.006));
        wood = min(wood,branchT(rel,rd,leaf,leaf+side*0.65+0.23*axis,0.011,0.004));
        wood = min(wood,branchT(rel,rd,twig,twig-side*0.42+vec3(0.0,0.41,0.0),0.013,0.0035));
        result = leaves(rel-leaf,rd,vec3(0.84,0.849,0.865),h,0.0,sunDir,result);
        result = leaves(rel-tip+0.46*side,rd,vec3(0.735,0.636,0.62),h+0.24,0.0,sunDir,result);
    }
    if (wood<result.w && wood>0.0) {
        vec3 p = rel+rd*wood;
        vec3 grain = field(vec2(2.93*(p.x+0.78*p.z),0.36*p.y)).rgb;
        vec3 bark = vec3(0.43,0.328,0.21)*(0.11+0.65*grain.x*grain.y+0.14*grain.b);
        return vec4(bark,wood);
    }
    return result;
}

// The yard up to a distance. From the walk it reaches 70. Outdoors it
// reaches further and fades into the hills. Alpha is 0 before a building.
// Intersect the taper at the actual ray height on each part of the rolled rim.
float potSection(vec3 o, vec3 d, float origin, float bottom, float top, float lo, float hi) {
    float rise = (hi-lo)/(top-bottom);
    float r = 0.359+0.117*o.y+lo+(o.y-bottom)*rise;
    float slope = d.y*(0.117+rise);
    float a = dot(d.xz,d.xz)-slope*slope;
    float b = dot(o.xz,d.xz)-r*slope;
    float c = dot(o.xz,o.xz)-r*r;
    float delta = b*b-a*c;
    if (delta<=0.0) { return 10000.0; }
    float root = sqrt(delta);
    float q = -b-root;
    if (b<0.0) { q = -b+root; }
    float best = 10000.0;
    if (abs(a)>0.0000001) {
        float u = q/a;
        float y = o.y+d.y*u;
        if (origin+u>0.001 && y>=bottom && y<=top) { best = origin+u; }
    }
    if (abs(q)>0.0000001) {
        float u = c/q;
        float y = o.y+d.y*u;
        if (origin+u>0.001 && y>=bottom && y<=top) { best = min(best,origin+u); }
    }
    return best;
}

vec4 cloisterYard(vec3 eye, vec3 rd, vec3 sunDir, float zScroll, float limit, float reach) {
    vec3 sky = evalTuscanSky(rd,sunDir);
    vec4 result = vec4(sky,limit);
    if (limit<reach) { result = vec4(0.30,0.19,0.10,limit); }
    float farWall = 1000.0;
    if (rd.x>=0.0001) { farWall = (18.1-eye.x)/rd.x; }
    vec3 outer = eye+rd*farWall;
    if (outer.y<4.94 && farWall>0.0 && farWall<min(reach-8.0,limit)) {
        float z = outer.z+zScroll;
        float u = wrapMod(z,BAY_Z)-0.5*BAY_Z;
        float arch = length(vec2(u,max(0.0,outer.y-2.28)))-1.83;
        float openDoor = 1.0-smoothstep(-0.03,0.0,arch);
        vec3 mortar = field(vec2(z*9.0/PERIOD_Z,outer.y*0.47)).rgb;
        vec3 wall = vec3(0.716,0.472,0.247)*(0.67+0.47*mortar.r);
        vec3 shade = vec3(0.078,0.046,0.022)*(0.38+0.84*mortar.g);
        float shadow = smoothstep(0.0,0.47,abs(u-0.49));
        shade *= (0.31+0.69*shadow)*(0.29+0.71*smoothstep(-0.22,0.68,outer.y));
        wall *= (0.49+0.51*smoothstep(0.015,0.25,arch));
        float backZ = z+3.18*rd.z/rd.x;
        float inner = wrapMod(backZ,BAY_Z)-0.5*BAY_Z;
        float light = 0.29+0.67*smoothstep(0.69,1.99,abs(inner-0.31));
        float core = min(2.05,outer.y+rd.y*2.49/rd.x);
        vec3 alcove = vec3(0.36,0.194,0.086)*light*(0.54+0.43*mortar.x);
        alcove *= 0.28+0.72*smoothstep(-0.04,1.39,core);
        alcove *= 1.0-0.87*smoothstep(1.72,1.86,abs(inner));
        float sill = length(vec2(inner,max(0.0,core-1.76)));
        alcove *= 0.16+0.84*smoothstep(0.4,0.59,sill);
        shade += alcove;
        float reveal = smoothstep(-0.33,-0.06,arch);
        shade = mix(shade,vec3(0.41,0.226,0.105)*(0.48+0.45*mortar.x),reveal*smoothstep(0.32,1.33,-u));
        float theta = atan(u,max(0.0001,outer.y-2.28));
        float radial = smoothstep(0.39,0.49,abs(fract(theta*5.45)-0.5));
        float band = (1.0-smoothstep(0.15,0.24,arch))*smoothstep(2.1,2.28,outer.y);
        wall *= 1.0-band*(0.21+0.36*radial);
        if (outer.y<2.31) {
            float axis = abs(u)-2.1;
            wall *= 0.32+0.76*smoothstep(-0.27,-0.046,axis);
            wall += vec3(0.31,0.19,0.088)*smoothstep(2.06,2.21,outer.y);
        }
        wall *= 0.36+0.64*(1.0-smoothstep(4.02,4.28,outer.y));
        wall = mix(wall,shade,openDoor);
        if (outer.y>4.31) {
            float course = abs(fract(z*144.0/PERIOD_Z)-0.5);
            wall = vec3(0.49,0.216,0.101)*(0.53+0.81*course+0.34*mortar.b);
        }
        result = vec4(wall,farWall);
    }
    if (rd.y< -0.0001) {
        float t = (eye.y+0.075)/(-rd.y);
        if (t<result.w) {
            vec3 soil = eye+rd*t;
            float z = soil.z+zScroll;
            vec4 g = field(vec2(0.279*soil.x,z*7.0/PERIOD_Z));
            vec4 grit = field(vec2(soil.x,z*25.0/PERIOD_Z));
            float lawn = smoothstep(3.4,3.6,soil.x+0.27*(g.y-0.5));
            float patchy = smoothstep(0.39,0.61,0.51*g.r+0.32*g.a+0.16*grit.g);
            vec3 ground = mix(vec3(0.598,0.397,0.207),vec3(0.325,0.329,0.068),lawn);
            ground *= (0.175+0.87*patchy)*(0.351+0.69*grit.b+0.61*g.r);
            vec3 sunHit = soil+sunDir*((6.7-soil.x)/sunDir.x);
            float can = field(vec2(0.4*sunHit.y,(sunHit.z+zScroll)*(10.0/PERIOD_Z))).x;
            float path = smoothstep(0.28,0.39,abs(wrapMod(z,8.4)-4.2));
            ground = mix(vec3(0.56,0.408,0.254)*(0.74+0.56*grit.r),ground,path);
            ground *= 0.26+0.83*smoothstep(0.32,0.59,0.69*can+0.19*grit.a+0.14*g.r);
            result = vec4(ground,t);
        }
    }
    // Trace the projected depth interval of each orchard bay. Include
    // adjacent crowns across bay boundaries before selecting the first hit.
    float initial = 0.0;
    float stopT = min(result.w+3.5,reach-25.0);
    if (rd.x>=0.0001) {
        initial = max(0.0,(3.03-eye.x)/rd.x);
        stopT = min((14.5-eye.x)/rd.x,stopT);
    }
    if (reach>70.0) {
        // From outside, start where the ray enters the orchard.
        if (eye.x>14.5 && rd.x< -0.0001) { initial = (14.5-eye.x)/rd.x; }
        if (eye.y>11.0) {
            // Eleven bays show a whole tree up to about four eye heights.
            stopT = min(stopT,4.0*eye.y);
            if (rd.y< -0.0001) { initial = max(initial,(11.0-eye.y)/rd.y); }
            else { stopT = -1000.0; }
        }
    }
    // The shrubs of every bay stand in one row. A ray that passes it meets none.
    vec2 low = eye.xy-vec2(4.23,0.315);
    bool hedge = sq(low.x*rd.y-low.y*rd.x)<=0.85*dot(rd.xy,rd.xy);
    float way = 1.0;
    if (rigChanged() && rd.z<0.0) { way = -1.0; }
    float index = floor((eye.z+rd.z*initial+zScroll-way*2.7)/BAY_Z);
    vec3 camera = eye+vec3(0.0,0.0,zScroll);
    for (int j = 0; j<11; j++) {
        float bay = index+way*float(j);
        float id = wrapMod(bay,6.0);
        float z = (bay+0.5)*BAY_Z;
        if (way*(z-camera.z)>abs(rd.z)*stopT+4.6) { break; }
        float h = hash21(ivec2(floor(vec2(id,75.0))));
        float v = hash21(ivec2(floor(vec2(197.0,id))));
        vec3 center = vec3(5.65+2.14*h,0.0,z+1.65*(v-0.5));
        if (result.w<reach-5.0 && rd.y<0.0) {
            vec3 p = camera+rd*result.w;
            vec3 r = p-center;
            float d = length(r.xz);
            float nearShadow = smoothstep(0.018,0.649,d);
            float fall = length(r.xz+1.74*sunDir.xz);
            float leafShade = field(vec2(r.z*0.34,r.x*0.29)).r;
            float shadow = smoothstep(0.4,2.36,fall+2.45*(leafShade-0.5));
            float darken = (0.25+0.75*nearShadow)*(0.48+0.52*shadow);
            result = vec4(result.rgb*mix(1.0,darken,(1.0-smoothstep(0.0,0.48,p.y))*sat(cypress)),result.w);
        }
        if (cypress>0.01) {
            vec3 base = vec3(9.53+3.31*v,0.0,z-0.92*h);
            float rise = (6.8+2.52*h)*(0.65+0.48*cypress);
            vec3 diff = camera-base;
            float axial = -dot(diff.xz,rd.xz)/max(0.0000001,dot(rd.xz,rd.xz));
            vec3 aim = diff+rd*axial;
            if (dot(aim.xz,aim.xz)<1.89 && axial<result.w+2.9) {
                float trunkT = branchT(diff,rd,vec3(0.0,-0.11,0.0),vec3(0.0,rise*0.41,0.0),0.143,0.075);
                if (trunkT>0.0 && trunkT<result.w) {
                    vec3 bark = vec3(0.096,0.049,0.024)*(0.53+0.92*h);
                    result = vec4(bark,trunkT);
                }
                float fracY = sat(aim.y/rise);
                float radius = (0.98+0.17*v)*(1.0-0.694*pow(fracY,1.39));
                vec3 radii = vec3(radius,rise*0.468,radius);
                vec3 trunk = diff-vec3(0.0,rise*0.54,0.0);
                result = leaves(trunk,rd,radii,h,0.94,sunDir,result);
                vec3 apex = diff-vec3(0.04-0.08*h,rise*0.874,0.081);
                result = leaves(apex,rd,vec3(0.147,0.141*rise,0.16),h,1.0,sunDir,result);
                for (int i = 0; i<4; i++) {
                    float k = float(i);
                    float theta = h*TAU+2.39996*k;
                    vec3 skirt = diff-vec3(0.346*cos(theta),rise*(0.273+0.038*k),0.34*sin(theta));
                    result = leaves(skirt,rd,vec3(0.53,0.208*rise,0.52),fract(0.381*k+v),1.0,sunDir,result);
                }
                result = leaves(trunk+vec3(0.074,-0.12,0.102),rd,0.84*radii,v,1.0,sunDir,result);
            }
            if (id!=4.0) { result = olive(camera-center,rd,h,sunDir,result); }
        }
        if (hedge) {
            for (int border = 0; border<5; border++) {
                float tuft = float(border);
                vec3 shrub = vec3(4.14+0.18*h,0.23+0.17*h,z+0.75*(tuft-2.0));
                result = leaves(camera-shrub,rd,vec3(0.691,0.518,0.726),fract(0.69*tuft+h),0.72,sunDir,result);
            }
        }
        vec3 rim = vec3(3.89,0.5,z+0.41);
        vec3 box = camera-rim;
        if (id==1.0 || id==3.0 || id==4.0) {
            float axis = max(0.0,-dot(box,rd));
            vec3 nearPot = box+axis*rd;
            float weight = 0.0;
            if (rigChanged()) {
                float motion = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))
                    +0.2*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0);
                weight = smoothstep(0.0,0.12,motion);
            }
            if (weight<1.0 || (dot(nearPot,nearPot)<0.53 && axis<result.w+0.74)) {
                float tp = 10000.0;
                float level = 0.0;
                float radial = max(0.0000001,dot(rd.xz,rd.xz));
                float edge = -dot(box.xz,rd.xz)/radial;
                vec3 closest = box+edge*rd;
                if (weight==0.0) {
                    level = closest.y;
                    float r = 0.359+0.117*level;
                    r += 0.036*(smoothstep(0.399,0.442,level)*(1.0-smoothstep(0.478,0.517,level)));
                    float q = r*r-dot(closest.xz,closest.xz);
                    if (q>0.0 && edge>0.0 && abs(level)<0.545) { tp = edge-sqrt(q/radial); }
                } else {
                    // Shift the sampled height continuously from the shot's
                    // closest approach to the true intersection in a free view.
                    vec3 start = vec3(nearPot.x,mix(closest.y,nearPot.y,weight),nearPot.z);
                    vec3 slope = vec3(rd.x,rd.y*weight,rd.z);
                    tp = potSection(start,slope,axis,-0.545,0.399,0.0,0.0);
                    tp = min(tp,potSection(start,slope,axis,0.399,0.442,0.0,0.036));
                    tp = min(tp,potSection(start,slope,axis,0.442,0.478,0.036,0.036));
                    tp = min(tp,potSection(start,slope,axis,0.478,0.517,0.036,0.0));
                    tp = min(tp,potSection(start,slope,axis,0.517,0.545,0.0,0.0));
                    level = mix(closest.y,box.y+rd.y*tp,weight);
                }
                if (tp<result.w) {
                    vec3 atPot = box+rd*tp;
                    float lip = smoothstep(0.399,0.442,level)*(1.0-smoothstep(0.478,0.517,level));
                    float side = dot(atPot.xz/max(0.0001,length(atPot.xz)),sunDir.xz);
                    float facing = smoothstep(-0.97,0.1,side);
                    float band = 1.0-smoothstep(0.008,0.018,abs(level-0.31));
                    float rolled = smoothstep(0.427,0.482,level)*(1.0-smoothstep(0.488,0.521,level));
                    float clay = field(vec2(atPot.x+atPot.z,atPot.y*1.43)).r;
                    float weather = smoothstep(0.31,0.9,clay);
                    vec3 pot = mix(vec3(0.51,0.141,0.059),vec3(0.785,0.385,0.204),weather);
                    pot *= (0.143+0.49*rolled+0.72*facing+0.19*band)*(1.0-0.41*lip)*(0.59+0.45*clay);
                    result = vec4(pot,tp);
                }
            }
            // All sprigs lie in a sphere with a radius below 0.73.
            vec3 bush = box-vec3(0.0,0.7,0.0);
            float past = dot(bush,rd);
            if (dot(bush,bush)-past*past<0.6) {
                for (int i = 0; i<5; i++) {
                    float k = float(i);
                    float bud = fract(0.61*k+v);
                    vec3 sprig = vec3(0.195*cos(14.5*bud),0.58+bud*0.24,0.237*sin(16.2*bud));
                    result = leaves(box-sprig,rd,vec3(0.327,0.37,0.308),bud,0.32,sunDir,result);
                }
            }
        }
    }
    if (result.w>=min(limit,reach)) { return vec4(sky,step(reach,limit)); }
    float haze = (1.0-exp(-0.027*max(0.0,result.w-6.0)));
    vec3 seen = mix(result.rgb*(0.68+0.52*sunlight),vec3(0.923,0.76,0.52),0.29*haze);
    if (reach>70.0) { seen = mix(seen,sky,smoothstep(45.0,reach,result.w)); }
    return vec4(seen,1.0);
}
// A parallel light ray sees the union of the coping, the shaft and
// the arch at the two faces of the arcade. Filter at the penumbra.
float clearance(vec3 p, float zScroll) {
    float bz = wrapMod(p.z+zScroll,BAY_Z)-0.5*BAY_Z;
    float arch = 1.83-length(vec2(bz,max(0.0,p.y-3.17)));
    return min(p.y-0.975,max(arch,3.17-p.y));
}

float evalCloisterShadow(vec3 p, vec3 sunDir, float zScroll) {
    float t = max(0.0,(2.15-p.x)/sunDir.x);
    vec3 hit = p+sunDir*t;
    float filterWidth = 0.005+0.005*t;
    vec3 shift = sunDir*(0.265/sunDir.x);
    vec3 entry = p+sunDir*max(0.0,t-0.265/sunDir.x);
    float aperture = min(clearance(entry,zScroll),clearance(hit+shift,zScroll));
    float nearest = wrapMod(hit.z+zScroll+0.5*BAY_Z,BAY_Z)-0.5*BAY_Z;
    float closest = max(-t,-nearest*sunDir.z/dot(sunDir.xz,sunDir.xz));
    float height = hit.y+closest*sunDir.y;
    float radius = mix(0.205,0.162,sat((height-0.98)/2.02));
    radius += 0.11*smoothstep(2.85,3.16,height)+0.049*(1.0-smoothstep(1.05,1.2,height));
    radius += 0.04*smoothstep(1.08,1.21,height);
    float cylinder = length(vec2(0.0,nearest)+sunDir.xz*closest)-radius;
    float sh = smoothstep(-filterWidth,filterWidth,min(aperture,cylinder));
    if (p.x>2.39) { sh = 1.0; }
    // Project subtle organic olive-canopy leaf dappling onto sunlight entering from the courtyard
    if (sh > 0.05) {
        float tPlane = max(0.0, (4.8 - p.x) / max(0.2, sunDir.x));
        vec3 hitCanopy = p + sunDir * tPlane;
        float pzCan = hitCanopy.z + zScroll;
        float dappleA = fbm3Z(vec2(hitCanopy.y * 1.4, pzCan * (24.0 / PERIOD_Z)), 24.0);
        float dappleB = noise2Z(vec2(hitCanopy.y * 6.5, pzCan * (120.0 / PERIOD_Z)), 120.0);
        float leafMask = smoothstep(0.28, 0.66, dappleA * 0.62 + dappleB * 0.38);
        sh *= mix(0.69, 1.0, leafMask);
    }
    return sh;
}


// The guide is in stone space. It shows a doorway bay and its neighbours from
// the garden, with the arcade taken away. Its screen right is along the walk.
const float BAY_LENS = 1.25;
ivec2 nm_gi_size() { return textureSize(lightTex,0); }
vec4 nm_gi_texel(ivec2 p) { return texelFetch(lightTex,p,0); }
vec3 nm_gi_normal(ivec2 p) { return texelFetch(faceTex,p,0).xyz; }
bool nm_gi_parallel() { return false; }
vec3 nm_gi_forward() { return vec3(-1.0,0.0,0.0); }
vec3 nm_gi_right() { return vec3(0.0,0.0,BAY_LENS); }
vec3 nm_gi_up() { return vec3(0.0,BAY_LENS,0.0); }
#include "shared/gi.glsl"
const vec3 BAY_EYE = vec3(4.0,2.65,6.3);

// Light from the sunlit stone. Every bay takes it from the bay in the middle of
// the guide. Where two bays meet, the light of both ends is mixed.
vec3 bayLight(vec3 p, float z, vec3 n) {
    vec3 delta = vec3(p.xy-BAY_EYE.xy,wrapMod(z,BAY_Z)-0.5*BAY_Z);
    if (p.x< -1.9 && p.y<3.0 && n.x<0.87 && (n.y<0.5 || p.y>0.02) && abs(delta.z)<1.2) {
        // The sides and edges of the frames are too narrow for the guide. The
        // floor at the foot of the wall sees the same sunlit stone.
        delta = vec3(-1.9-BAY_EYE.x,-BAY_EYE.y,delta.z+0.5*n.z);
        n = vec3(0.0,1.0,0.0);
    }
    float share = 1.0-0.5*smoothstep(1.5,2.1,abs(delta.z));
    vec3 light = vec3(0.0);
    // Direct3D would write out a loop whose length it knows.
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        vec2 uv = delta.zy/(-delta.x*BAY_LENS)*0.5+vec2(0.5);
        light += share*nm_gi_upsample(uv,-delta.x,n);
        if (share>=1.0) { break; }
        share = 1.0-share;
        delta.z -= delta.z<0.0 ? -BAY_Z : BAY_Z;
    }
    return light;
}

vec3 shadeCloister(vec3 p, vec3 nIn, float matId, vec3 ray, float zScroll, vec3 sunDir) {
    float pzLin = p.z + zScroll;
    float bz = wrapMod(pzLin, BAY_Z) - 0.5 * BAY_Z;
    float sBoost = 0.60 + 0.65 * sat(sunlight);
    float patAmt = sat(patina);
    float warmAmt = 0.62 + 0.62 * sat(warmth);

    float sh = 1.0;
    if (matId < 3.5 && p.x < 2.55) {
        sh = evalCloisterShadow(p + nIn * 0.028, sunDir, zScroll);
    }

    vec3 n = nIn;
    vec3 albedo = vec3(0.5);
    float spec = 0.0;

    if (matId < 1.5) {
        // Diagonal hand-laid clay. Course counts close on the same garden period.
        vec2 tile = vec2(1.36*p.x+34.0*pzLin/PERIOD_Z,-1.36*p.x+34.0*pzLin/PERIOD_Z);
        vec4 fine = field(vec2(0.91*p.x,23.0*pzLin/PERIOD_Z));
        vec4 wear = field(vec2(0.17*p.x,4.0*pzLin/PERIOD_Z));
        vec4 rough = field(vec2(2.55*p.x,64.0*pzLin/PERIOD_Z));
        tile += patAmt*(0.029*(fine.rg-vec2(0.5))+0.013*(rough.rg-vec2(0.5)));
        vec2 cell = floor(tile);
        vec2 f = fract(tile);
        float parity = wrapMod(cell.x+cell.y,2.0);
        vec2 bUV = mix(vec2(f.y*2.0,f.x),vec2(f.x*2.0,f.y),parity);
        vec2 pair = abs(fract(bUV)-vec2(0.5));
        float edge = min((0.5-pair.x)*0.5,0.5-pair.y);
        vec2 id = vec2(2.0*wrapMod(cell.x,34.0)+floor(bUV.x),wrapMod(cell.y,34.0));
        float salt = hash21(ivec2(floor(id+vec2(47.0,93.0))));
        float sag = hash21(ivec2(floor(id+vec2(121.0,6.0))));
        float filterWidth = clamp(0.00037*dot(p,p),0.003,0.077);
        float joint = (1.0-smoothstep(0.0,0.011+filterWidth,edge))*0.018/(0.017+filterWidth);
        float polish = sat(0.29+0.8*wear.r+0.49*(fine.r-0.5));
        float cavity = smoothstep(0.62,0.78,0.55*fine.a+0.45*rough.g);
        float pebble = rough.a+0.74*fine.b-0.83;
        albedo = mix(vec3(0.281,0.154,0.092),vec3(0.862,0.559,0.318),0.36*salt+0.18*sag+0.46*wear.r);
        albedo = mix(albedo,vec3(0.81,0.564,0.356),0.30*smoothstep(0.34,0.75,fine.x));
        albedo *= 1.0+patAmt*(0.47*pebble-0.72*cavity+0.32*(fine.g-0.5));
        albedo = mix(albedo,vec3(0.136,0.089,0.058),joint);
        vec2 tilt = vec2(salt-0.5,sag-0.5)*0.088+0.114*(fine.rg-vec2(0.5))+0.123*(rough.rg-vec2(0.5));
        float bevel = exp(-68.0*edge);
        tilt += 0.11*bevel*(fract(bUV)-vec2(0.5));
        n = normalize(vec3(tilt.x,1.0,tilt.y));
        vec3 hVec = normalize(sunDir-ray);
        float fres = pow(1.0-sat(dot(n,-ray)),3.2);
        float gloss = sat(dot(n,hVec));
        float sparkle = pow(gloss,mix(45.0,111.0,polish))*4.83+0.54*pow(gloss,16.0);
        spec = (sparkle*(0.42+0.93*sh)+0.053*fres)*(1.0-joint)*polish*(0.78+0.68*pebble);
    } else if (matId < 2.5) {
        // Warm sun-baked aged Tuscan ochre lime plaster with trowel patina, hairline crazing & groin arris shading
        float blotch = fbm3Z(vec2((p.x + p.y) * 1.05, pzLin * (12.0 / PERIOD_Z)), 12.0);
        float trowel = fbm3Z(vec2(p.y * 4.2 + p.x * 3.6, pzLin * (54.0 / PERIOD_Z)), 54.0);
        float grain = noise2Z(vec2(p.y * 12.0 + p.x * 10.0, pzLin * (162.0 / PERIOD_Z)), 162.0);
        float dampBase = 1.0 - smoothstep(0.0, 0.95, p.y);
        // Crisp diagonal groin-vault arris seam highlighting where intersecting vaults meet
        float arris = 1.0 - smoothstep(0.03, 0.24, abs(abs(p.x) - abs(bz)));
        float vaultMask = smoothstep(2.95, 3.60, p.y);
        vec3 plasterLight = vec3(0.762, 0.636, 0.481);
        vec3 plasterAged = vec3(0.40, 0.29, 0.19);
        albedo = mix(plasterLight, plasterAged, sat((blotch * 0.52 + trowel * 0.28 + grain * 0.20) * (0.40 + 0.56 * patAmt)));
        albedo = mix(albedo, vec3(0.32, 0.24, 0.16), dampBase * 0.32 * patAmt);
        albedo *= (1.0 - arris * vaultMask * 0.14);
        n = normalize(nIn + vec3((trowel - 0.5) * 0.24 + (grain - 0.5) * 0.14, (blotch - 0.5) * 0.20, (trowel - 0.5) * 0.22));
    } else if (matId < 3.5) {
        // Warm pitted cream-ochre Roman travertine columns, parapet blocks & carved capitals
        float courseY = fract(p.y * 2.5);
        float courseJoint = (1.0 - smoothstep(0.015, 0.055, min(courseY, 1.0 - courseY))) * (1.0 - smoothstep(0.88, 1.15, p.y));
        float blockZ = fract(pzLin * (30.0 / PERIOD_Z) + 0.5 * floor(p.y * 2.5));
        float vertJoint = (1.0 - smoothstep(0.015, 0.048, min(blockZ, 1.0 - blockZ))) * (1.0 - smoothstep(0.88, 1.05, p.y));
        float pore = fbm3Z(vec2(p.y * 6.1 + p.x * 0.092, pzLin * (35.0 / PERIOD_Z)), 35.0);
        float pit = smoothstep(0.66, 0.86, noise2Z(vec2(p.y * 23.0 + p.x * 1.6, pzLin * (288.0 / PERIOD_Z)), 288.0));
        vec3 travPale = vec3(0.81, 0.703, 0.528);
        vec3 travWeath = vec3(0.38, 0.31, 0.22);
        albedo = mix(travWeath, travPale, sat(0.46 + 0.42 * pore - 0.28 * pit - 0.28 * patAmt * (1.0 - pore)));
        // Subtle olive-moss patina hugging the damp low parapet crevices
        float mossBase = (1.0 - smoothstep(0.02, 0.42, p.y)) * smoothstep(0.45, 0.78, pore) * patAmt;
        albedo = mix(albedo, vec3(0.20, 0.22, 0.11), mossBase * 0.36);
        albedo *= (1.0 - max(courseJoint, vertJoint) * 0.34);
        n = normalize(nIn + vec3((pore - 0.5) * 0.24 - pit * 0.18, (pore - 0.5) * 0.20, (pore - 0.5) * 0.22 - pit * 0.14));
    } else {
        float wGrain = noise2Z(vec2(p.y * 20.0 + p.x * 12.0, pzLin * (240.0 / PERIOD_Z)), 240.0);
        float plank = 1.0 - smoothstep(0.02, 0.07, abs(fract(pzLin * (60.0 / PERIOD_Z)) - 0.5));
        albedo = mix(vec3(0.075, 0.052, 0.036), vec3(0.12, 0.076, 0.049), wGrain) * (1.0 - plank * 0.22);
        n = normalize(nIn + vec3(0.0, (wGrain - 0.5) * 0.18, (wGrain - 0.5) * 0.22));
    }

    vec2 grainUV = vec2(0.83*p.y+0.034*p.x,pzLin*(7.0/PERIOD_Z));
    vec3 mixRock = field(grainUV).rgb;
    vec4 poreStone = field(grainUV*4.0);
    float sandy = (mixRock.r-0.48)+0.67*(poreStone.x-0.48)+0.36*(mixRock.b-0.5);
    float pits = smoothstep(0.64,0.84,0.33*poreStone.g+0.32*poreStone.b+0.35*mixRock.g);
    float wearMask = smoothstep(0.37,0.66,poreStone.x+0.29*(mixRock.r-0.5)+0.24*(mixRock.b-0.5));
    float grainAmt = patAmt*(1.0-smoothstep(6.0,35.0,abs(p.z)));
    if (matId>1.5 && matId<3.5) {
        albedo *= max(0.17,1.0+grainAmt*(0.19*sandy-0.51*pits+0.084*(wearMask-0.56)));
        albedo *= vec3(1.0,0.96,0.93)+vec3(-0.007,0.043,0.087)*sandy;
        n = normalize(n+grainAmt*vec3(0.36*(mixRock.b-0.5),0.38*sandy,0.24*(poreStone.g-0.5)));
    }
    if (matId>1.5 && matId<3.5) {
        vec2 wallUV = vec2(0.67*p.y+0.044*p.x,13.0*pzLin/PERIOD_Z+0.32*p.x);
        vec4 plaster = field(wallUV);
        vec4 grit = field(wallUV*3.0);
        float dry = patAmt*(0.94-0.61*smoothstep(7.0,23.0,abs(p.z)));
        float craters = smoothstep(0.59,0.81,0.31*grit.a+0.23*plaster.r+0.29*plaster.b+0.17*grit.b);
        float grain = 0.23*(plaster.x-0.5)+0.32*(plaster.a-0.5)+0.53*(plaster.b-0.5)+0.43*(grit.w-0.5);
        albedo *= 1.0+dry*(1.09*grain-0.86*craters);
        n = normalize(n+dry*vec3(0.36*(grit.r-0.51),0.46*grain,0.22*(plaster.w-0.42)));
        if (p.x< -1.6 || p.y>3.21) {
            // Worn plaster discloses a thin, irregular bed of red brick.
            float brickY = 6.3*(p.y+0.41*p.x);
            vec2 courses = vec2(73.0*pzLin/PERIOD_Z+0.5*floor(brickY),brickY);
            vec2 edge = abs(fract(courses)-vec2(0.5));
            float grout = smoothstep(0.39,0.51,max(edge.x,edge.y));
            float peeled = smoothstep(0.538,0.646,mixRock.g*0.47+poreStone.a*0.27+plaster.x*0.22+0.14*grain);
            vec3 brick = vec3(0.41,0.209,0.113)*(0.62+0.61*poreStone.g);
            albedo = mix(albedo,mix(brick,vec3(0.63,0.48,0.34),grout),peeled*dry);
        }
        if (p.y>3.16) {
            vec2 ring = vec2(bz,p.y-3.17);
            float rim = length(ring)-1.83;
            float angle = atan(ring.x,max(0.0001,ring.y));
            float joint = abs(fract(19.0*angle/PI+0.5)-0.5);
            float key = (1.0-smoothstep(0.124,0.236,rim))*smoothstep(1.65,1.89,p.x);
            albedo *= 1.0-key*(0.05+0.29*smoothstep(0.41,0.51,joint)+0.32*exp(-133.0*abs(rim-0.17)));
            float vaultRib = abs(abs(p.x)-abs(bz));
            albedo *= 1.0+0.19*exp(-68.0*vaultRib)-0.28*exp(-46.0*abs(vaultRib-0.041));
            float rib = 0.5*BAY_Z-abs(bz);
            albedo *= 1.0-0.25*(1.0-smoothstep(0.073,0.09,rib));
        }
        if (p.x< -1.69) {
            float bay = floor(pzLin/BAY_Z);
            float doorway = wrapMod(bay,2.0);
            float base = 1.06*(1.0-doorway);
            float portal = max(abs(bz)-0.43-0.15*doorway,max(base-p.y,p.y-2.33));
            albedo *= 0.54+0.46*smoothstep(-0.012,0.084,portal);
            if (p.x< -2.204 && portal<0.04) {
                vec2 shutter = vec2(4.5*p.y,23.0*p.x);
                float slat = abs(fract(shutter.y)-0.5);
                float steel = max(0.0,1.0-abs(fract(shutter.x*0.24)-0.45)*12.0);
                albedo = vec3(0.145,0.084,0.042)*(0.28+0.77*plaster.x)*(1.0-0.77*smoothstep(0.36,0.49,slat))*(1.0-0.61*steel);
            }
        }
    }
    float ndl = sat(dot(n,sunDir));
    float floorHeight = smoothstep(0.0,0.63,p.y);
    float lateral = smoothstep(-2.2,2.3,p.x);
    float vault = smoothstep(2.7,4.8,p.y);
    float upward = sat(0.5+0.5*n.y);
    float cavity = smoothstep(-0.45,0.96,n.x);
    float bounce = (0.27+0.48*cavity+0.24*lateral)*(0.31+0.69*floorHeight);
    float dim = min(smoothstep(-2.24,-1.8,p.x),1.0-smoothstep(1.47,1.96,p.x));
    float skirt = smoothstep(0.0,0.22,p.y);
    float baseOcclusion = 0.49+0.51*max(dim,skirt);
    vec3 skyAmb = vec3(0.159,0.173,0.19)*(0.26+0.42*upward+0.61*lateral);
    vec3 warmBounce = vec3(0.83,0.516,0.292)*bounce*warmAmt*sBoost;
    warmBounce *= (0.61+0.27*max(0.0,-n.y))*(0.48+0.54*lateral);
    warmBounce += vec3(0.139,0.077,0.051)*vault*(0.36+0.98*cavity);
    vec3 sunCol = vec3(2.25,1.84,1.30)*warmAmt*sBoost;
    // The arcade keeps its painted light. The rest of the stone keeps a part,
    // for the light from the arcade, which the guide does not show.
    bool within = matId<2.5 || p.x<0.0;
    if (within) { warmBounce *= 0.45; }
    vec3 lit = albedo*((skyAmb+warmBounce)*baseOcclusion+sunCol*ndl*sh);
    if (BAY==0 && within) { lit += albedo*1.3*bayLight(p,pzLin,nIn); }
    if (p.x>1.72 && p.x<2.47 && matId>2.5 && matId<3.5) {
        float pierZ = 0.5*BAY_Z-abs(bz);
        float band = smoothstep(0.898,1.19,p.y)*(1.0-smoothstep(2.72,3.23,p.y));
        lit *= 0.47+0.53*max(smoothstep(0.12,0.55,pierZ),band);
        lit += albedo*vec3(0.238,0.19,0.146)*band*smoothstep(-0.83,0.53,n.x-0.43*n.z);
        float g = length(vec2(p.x-2.15,pierZ));
        if (p.y>2.74 && p.y<3.214) {
            float theta = atan(pierZ+0.00001,p.x-2.15);
            float curl = 0.5+0.5*cos(theta*15.0+2.24*smoothstep(2.86,3.127,p.y));
            vec2 eye = vec2(pierZ-0.191,p.y-3.044);
            float carving = cos(151.0*length(eye)-atan(eye.y,eye.x+0.000001)*1.9);
            float scroll = 1.0-smoothstep(0.052,0.069,length(eye));
            float litLeaf = (0.55+0.72*curl)*(0.55+0.62*smoothstep(-0.68,0.54,n.y));
            lit *= mix(litLeaf,0.84+0.46*carving,scroll);
            lit += vec3(0.146,0.11,0.068)*(0.73+0.35*curl)*smoothstep(0.0,0.67,n.y);
        }
        float capShade = 0.46*exp(-55.0*abs(p.y-2.786))+0.45*exp(-47.0*abs(p.y-1.186));
        float postShade = exp(-61.0*abs(p.y-0.969))*exp(-11.0*max(0.0,g-0.26));
        lit *= 1.0-0.83*postShade-capShade;
        float mineral = smoothstep(0.53,0.68,poreStone.g+0.25*(mixRock.g-0.5));
        lit *= 0.81+0.26*mineral;
    }
    if (p.x< -1.81 && p.y>0.12 && p.y<3.58) {
        float vertical = abs(abs(bz)-0.688);
        float dint = exp(-19.0*vertical)*smoothstep(0.0,0.1,p.x+2.25);
        lit *= 1.0-0.39*dint*(1.0-smoothstep(2.05,2.47,p.y));
    }
    if (matId<1.5) {
        float wallDist = min(p.x+2.2,1.91-p.x);
        lit *= 0.54+0.46*smoothstep(-0.03,0.39,wallDist);
    }
    if (BAY!=0) { return lit; }
    return lit+vec3(1.54,1.23,0.94)*spec*sBoost;
}
// Recessed sanctuary at the far end of the barrel, seen in indirect light.
vec3 sanctuary(vec2 p) {
    vec4 stone = field(p*vec2(0.48,0.78));
    float joint = abs(fract(4.2*p.y)-0.5);
    float niche = length(vec2(p.x,max(0.0,p.y-2.26)))-0.59;
    float arc = abs(niche-0.105);
    float shelf = abs(p.y-1.22);
    float rel = max(niche,1.22-p.y);
    float fade = smoothstep(0.0,1.2,p.y)*(1.0-0.65*smoothstep(2.6,5.0,p.y));
    vec3 wall = vec3(0.13,0.077,0.036)*(0.3+0.7*fade)*(0.34+0.65*stone.x+0.51*stone.w);
    wall *= 1.0-0.27*smoothstep(0.39,0.48,joint);
    wall *= 0.44+0.56*smoothstep(0.0,0.57,2.12-abs(p.x));
    float carve = min(max(arc,1.17-p.y),max(shelf,abs(p.x)-0.79));
    vec3 shade = mix(vec3(0.011,0.005,0.003),vec3(0.061,0.021,0.009),stone.r);
    float grille = smoothstep(0.04,0.16,abs(fract(6.2*p.x+0.5)-0.5))*smoothstep(0.03,0.14,abs(fract(4.6*p.y)-0.5));
    shade += vec3(0.22,0.081,0.014)*sunlight*grille*exp(-1.6*length(p-vec2(-0.08,1.98)));
    vec3 result = mix(shade,wall,smoothstep(-0.014,0.023,rel));
    result += wall*0.75*exp(-31.0*max(0.0,carve));
    float rail = max(abs(p.x)-1.04,abs(p.y-0.57)-0.071);
    float legs = max(abs(abs(p.x)-0.77)-0.07,p.y-0.56);
    result *= 0.26+0.74*smoothstep(-0.021,0.021,min(rail,legs));
    return result;
}

vec3 outerFace(vec3 p, vec3 n, vec3 tone, vec3 sunDir) {
    float light = 0.34+0.92*sat(dot(n,sunDir))*(0.4+0.6*sunlight);
    return tone*light*(0.84+0.32*field(vec2(p.z*(5.0/PERIOD_Z),(p.x+p.y)*0.21)).r);
}

// The guide asks the same functions as the picture. BAY 1 is the light and the
// depth, BAY 2 the direction of each surface.
vec4 guide(vec2 uv) {
    vec2 film = (uv*2.0-vec2(1.0))*BAY_LENS;
    vec3 ray = normalize(vec3(-1.0,film.y,film.x));
    float enter = walkEntry(vec3(BAY_EYE.xy,0.0),ray,BAY_EYE.z);
    if (enter<0.0) { return vec4(0.0); }
    vec3 eye = BAY_EYE+ray*enter;
    float scroll = eye.z;
    eye.z = 0.0;
    vec4 best = vault(eye,ray,scroll);
    float matId = 2.0;
    if (ray.y< -0.0001 && -eye.y/ray.y<best.x) { best = vec4(-eye.y/ray.y,0.0,1.0,0.0); matId = 1.0; }
    vec4 west = aisle(eye,ray,scroll);
    if (west.x<best.x) {
        best = west;
        matId = 2.0;
        if (eye.x+west.x*ray.x< -2.508) { matId = 8.0; }
    }
    vec4 surround = frameHit(eye,ray,scroll,min(best.x,38.0));
    if (surround.x<best.x) { best = surround; matId = 3.0; }
    if (best.x>=38.0) { return vec4(0.0); }
    if (BAY==2) { return vec4(best.yzw,0.0); }
    vec3 sunDir = normalize(vec3(0.826,mix(0.304,0.772,sat(sunAngle)),0.873));
    vec3 light = shadeCloister(eye+ray*best.x,best.yzw,matId,ray,scroll,sunDir);
    return vec4(max(light,vec3(0.0)),-(enter+best.x)*ray.x);
}

vec4 draw(vec2 coord) {
    vec2 res = max(resolution, vec2(1.0));
    vec2 uv = (coord - vec2(0.5)) * res / min(res.y, res.x * 1.24);
    float t = fract(time) * TAU;
    float zScroll = fract(fract(travel)+0.971) * PERIOD_Z;

    float swayX = (sat(drift) - 0.5) * 0.85 + 0.055 * sin(t);
    float altY = 1.71 + (sat(altitude) - 0.5) * 0.62 + 0.025 * cos(2.0 * t);
    vec3 eye = vec3(-0.61 + swayX, altY, 0.0);
    vec3 lookAt = vec3(5.64 + swayX * 0.25, 2.27 + (sat(altitude) - 0.5) * 0.28, 12.0);
    vec3 fwd = normalize(lookAt - eye);
    vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
    vec3 up = cross(fwd, right);
    vec3 ray = normalize(fwd * 0.879 + right * uv.x + up * uv.y);
    float sAng = mix(0.304, 0.772, sat(sunAngle));
    vec3 sunDir = normalize(vec3(0.826, sAng, 0.873));

    // The garden and the stone are each asked at one place below, for a ray
    // from the open air as well as for one from inside the walk.
    vec3 air = vec3(0.0);
    float veil = 0.0;
    vec3 col = vec3(0.0);
    vec3 dark = vec3(0.042,0.027,0.018);
    vec4 best = vec4(0.0);
    float matId = 0.0;
    bool walk = true;
    bool garden = false;
    vec3 gate = eye;
    float gateScroll = zScroll;
    float limit = 100.0;
    float reach = 70.0;
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,4.8);
        ray = rigDirection(normalize(fwd*0.879+rigFov()*(right*uv.x+up*uv.y)),right,up,fwd);
        // Rebase the periodic walk on the eye and then on the visible entry.
        // Bay indices, the arches, the orchard, plaster grain and cast
        // shadows use the same phase. The arches need eye.z = 0.
        zScroll = wrapMod(zScroll+eye.z,PERIOD_Z);
        eye.z = 0.0;
        bool indoors = eye.y>0.0 && eye.x> -2.2 && eye.x<1.84 && roofGap(eye,zScroll)>0.0;
        if (!indoors) {
            if (eye.y<=0.0) { return vec4(0.014,0.010,0.007,1.0); }
            // The open air shows the outer masonry, the shafts and the garden,
            // or the walk behind an arch.
            walk = false;
            garden = true;
            gate = eye;
            gateScroll = zScroll;
            reach = 110.0+2.0*eye.y;
            limit = reach;
            vec2 inv = (2.0*step(vec2(0.0),ray.xy)-vec2(1.0))/max(abs(ray.xy),vec2(0.0000001));
            vec2 a = (vec2(-2.86,-1.0)-eye.xy)*inv;
            vec2 b = (vec2(2.46,5.31)-eye.xy)*inv;
            vec2 lo = min(a,b);
            vec2 hi = max(a,b);
            float enter = max(lo.x,lo.y);
            float leave = min(hi.x,hi.y);
            bool arcade = eye.x>1.84 && eye.x<2.46 && clearance(eye,zScroll)>0.0;
            if (!arcade && enter<=0.0 && leave>0.0) {
                // The eye stands in the masonry. It sees the walk, or the open air.
                float entry = walkEntry(eye,ray,zScroll);
                if (entry>=0.0) {
                    limit = entry;
                    walk = true;
                    garden = false;
                }
            } else if (!arcade && enter>0.0 && enter<min(leave,reach)) {
                limit = enter;
                vec3 p = eye+ray*enter;
                p.z += zScroll;
                if (lo.y>lo.x) { col = outerFace(p,vec3(0.0,1.0,0.0),vec3(0.49,0.216,0.101),sunDir); }
                else if (ray.x>0.0) { col = outerFace(p,vec3(-1.0,0.0,0.0),vec3(0.62,0.42,0.23),sunDir); }
                else { arcade = true; }
            }
            if (arcade) {
                // Shafts, coping and arches are the same from both sides of x = 2.15.
                float side = 2.0*step(0.0,ray.x)-1.0;
                vec4 hit = colonnade(vec3(2.15+side*(eye.x-2.15),eye.yz),vec3(side*ray.x,ray.yz),zScroll,100.0);
                if (hit.x<99.0) {
                    limit = hit.x;
                    best = vec4(hit.x,side*hit.y,hit.zw);
                    matId = 3.0;
                } else if (side<0.0) {
                    limit = (1.839-eye.x)/ray.x;
                    walk = true;
                }
            }
            veil = smoothstep(45.0,reach,limit);
            if (walk) {
                eye += ray*limit;
                zScroll = wrapMod(zScroll+eye.z,PERIOD_Z);
                eye.z = 0.0;
            }
        }
    }
    if (walk) {
        float maxDist = 38.0;
        best = vault(eye,ray,zScroll);
        matId = 2.0;
        if (ray.y< -0.0001) {
            float tFloor = -eye.y/ray.y;
            if (tFloor<best.x) { best = vec4(tFloor,0.0,1.0,0.0); matId = 1.0; }
        }
        if (ray.x< -0.0001) {
            vec4 west = aisle(eye,ray,zScroll);
            // At an open doorway the sill and the walk share one plane.
            bool onWalk = matId==1.0 && west.z>0.5 && west.x>best.x-0.0001 && rigChanged();
            if (west.x<best.x && !onWalk) {
                best = west;
                matId = 2.0;
                if (eye.x+west.x*ray.x< -2.508) { matId = 8.0; }
            }
            vec4 surround = frameHit(eye,ray,zScroll,min(best.x,maxDist));
            if (surround.x<best.x) { best = surround; matId = 3.0; }
        }
        bool outlook = false;
        if (ray.x>0.0001 && eye.x+min(maxDist,best.x)*ray.x>1.84) {
            vec4 east = colonnade(eye,ray,zScroll,min(maxDist,best.x));
            if (east.x<best.x) { best = east; matId = 3.0; }
            if (eye.x+min(maxDist,best.x)*ray.x>2.46 && east.x>=99.0) { outlook = true; }
        }
        float deep = (20.88+1.2*cos(t))/max(0.01,abs(ray.z));
        vec3 nave = eye+ray*deep;
        if (deep<best.x && nave.x<2.23) {
            col = sanctuary(nave.xy);
            matId = 0.0;
        } else if (outlook) {
            garden = true;
            gate = eye;
            gateScroll = zScroll;
            limit = 100.0;
            reach = 70.0;
        } else if (best.x>=maxDist) {
            col = dark;
            matId = 0.0;
        }
    }
    if (garden) {
        vec4 yard = cloisterYard(gate,ray,sunDir,gateScroll,limit,reach);
        if (yard.a>0.5) { return vec4(yard.rgb,1.0); }
        air = yard.rgb;
    }
    if (matId>0.0) {
        vec3 hp = eye+ray*best.x;
        col = shadeCloister(hp,best.yzw,matId,ray,zScroll,sunDir);
        if (walk) { col = max(mix(col,dark,smoothstep(8.34,24.0,abs(hp.z))),vec3(0.0)); }
    }
    return vec4(mix(col,air,veil),1.0);
}

void main() {
    if (BAY!=0) { fragColor = guide(v_texCoord); }
    else { fragColor = draw(v_texCoord); }
}
