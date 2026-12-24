// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunlight: f32,
    sunAngle: f32,
    cypress: f32,
    patina: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var aggregateTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const BAY_Z: f32 = 4.2;
const PERIOD_Z: f32 = 25.2;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(4) var lightTex: texture_2d<f32>;
@group(0) @binding(5) var faceTex: texture_2d<f32>;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(
        mix(hash21(vec2i(floor(i))), hash21(vec2i(floor(i + vec2f(1.0, 0.0)))), u.x),
        mix(hash21(vec2i(floor(i + vec2f(0.0, 1.0)))), hash21(vec2i(floor(i + vec2f(1.0, 1.0)))), u.x),
        u.y
    );
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(vec2i(floor(vec2f(i.x, y0)))), hash21(vec2i(floor(vec2f(i.x + 1.0, y0)))), u.x),
        mix(hash21(vec2i(floor(vec2f(i.x, y1)))), hash21(vec2i(floor(vec2f(i.x + 1.0, y1)))), u.x),
        u.y
    );
}

fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    var q: vec2f = p;
    var r: f32 = repY;
    for (var i: i32 = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2f(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

fn fbm4(p: vec2f) -> f32 {
    var s: f32 = 0.0;
    var a: f32 = 0.5;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

fn sdBox(p: vec3f, b: vec3f) -> f32 {
    var q: vec3f = abs(p) - b;
    return length(max(q, vec3f(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}



fn field(p: vec2f) -> vec4f {
    var g: vec2f = fract(p)*512.0;
    var i: vec2i = vec2i(floor(g));
    var j: vec2i = (i+vec2i(1)) & vec2i(511);
    var f: vec2f = fract(g);
    return mix(mix(textureLoad(aggregateTex,i,0),textureLoad(aggregateTex,vec2i(j.x,i.y),0),f.x),
               mix(textureLoad(aggregateTex,vec2i(i.x,j.y),0),textureLoad(aggregateTex,j,0),f.x),f.y);
}


fn ridge(az: f32) -> f32 {
    // Distant sunlit misty Tuscan hillside dotted with slender cypress spires
    var hillBase: f32 = 0.135 + 0.058 * sin(az * 3.1 - 0.55) + 0.022 * cos(az * 7.2 + 0.75);
    var azW: f32 = az + 0.022 * (fbm4(vec2f(az * 9.5, 1.7)) - 0.5);
    var spireNoise: f32 = noise2(vec2f(azW * 48.0, 3.1)) * 0.65 + noise2(vec2f(azW * 96.0, 7.4)) * 0.35;
    var cypSpires: f32 = 0.044 * pow(max(0.0, spireNoise - 0.46) * 1.95, 1.7) * sat(uniforms.cypress);
    return hillBase + cypSpires;
}

fn evalTuscanSky(rd: vec3f, sunDir: vec3f) -> vec3f {
    var sBoost: f32 = 0.62 + 0.55 * sat(uniforms.sunlight);
    var up: f32 = sat(rd.y);
    var sunDot: f32 = sat(dot(rd, sunDir));
    var az: f32 = atan2(rd.x, max(rd.z, 0.001));
    if (rigChanged() && dot(rd.xz,rd.xz)>0.0000001) { az = atan2(rd.x,rd.z); }

    var zenCol: vec3f = vec3f(0.245, 0.52, 0.81);
    var midCol: vec3f = vec3f(0.82, 0.84, 0.79);
    var horCol: vec3f = vec3f(1.05, 0.88, 0.62) * sBoost;
    var sky: vec3f = mix(horCol, midCol, smoothstep(0.03, 0.34, up));
    sky = mix(sky, zenCol, smoothstep(0.071, 0.433, up));
    sky += vec3f(1.12, 0.92, 0.56) * pow(max(1e-4, sunDot), 15.0) * 0.29 * sBoost;

    // Cross-fade two overlapping longitudes before testing the ridge silhouette.
    var ridgeH: f32 = ridge(az);
    var wrap: f32 = 0.0;
    if (az< -2.57) {
        wrap = 1.0-smoothstep(-3.14159265,-2.57,az);
        ridgeH = mix(ridgeH,ridge(az+TAU),wrap);
    }
    if (rd.y < ridgeH) {
        var hillTex: f32 = fbm4(vec2f(az * 26.0, rd.y * 34.0));
        if (wrap>0.0) { hillTex = mix(hillTex,fbm4(vec2f((az+TAU)*26.0,rd.y*34.0)),wrap); }
        var hillCol: vec3f = mix(vec3f(0.24, 0.30, 0.18), vec3f(0.56, 0.50, 0.34), sat(hillTex * 0.62 + 0.32));
        hillCol = mix(hillCol, vec3f(0.88, 0.82, 0.66) * sBoost, 0.54);
        sky = mix(sky, hillCol, 1.0 - smoothstep(ridgeH - 0.004, ridgeH, rd.y));
    }

    return sky;
}

// Exit distance for a ray starting inside a barrel vault.
fn barrel(q: vec2f, d: vec2f, r: f32) -> f32 {
    var a: f32 = max(0.0000001,dot(d,d));
    var b: f32 = dot(q,d);
    var c: f32 = dot(q,q)-r*r;
    return (-b+sqrt(max(0.0,b*b-a*c)))/a;
}

// The ceiling is the union of the long barrel and the cross vaults.
fn roofGap(p: vec3f, scroll: f32) -> f32 {
    var dz = wrapMod(p.z+scroll,BAY_Z)-0.5*BAY_Z;
    return 2.24-length(vec2f(min(abs(p.x),abs(dz)),max(0.0,p.y-3.05)));
}

fn walkEntry(eye: vec3f, ray: vec3f, scroll: f32) -> f32 {
    var inv = (2.0*step(vec2f(0.0),ray.xy)-vec2f(1.0))/max(abs(ray.xy),vec2f(0.0000001));
    var a = (vec2f(-2.20,0.0)-eye.xy)*inv;
    var b = (vec2f(1.84,5.29)-eye.xy)*inv;
    var lo = min(a,b);
    var hi = max(a,b);
    var t = max(0.0,max(lo.x,lo.y));
    var endT = min(hi.x,hi.y);
    for (var i =0; i<48; i++) {
        if (t>=endT) { break; }
        var p = eye+ray*t;
        var gap = roofGap(p,scroll);
        if (gap>0.0004) { return t+0.0001; }
        t += max(0.002,1.6*(0.001-gap));
    }
    return -1.0;
}

fn highVault(eye: vec3f, rd: vec3f, scroll: f32) -> vec4f {
    var d = 0.0002;
    for (var j =0; j<64; j++) {
        var p = eye+rd*d;
        if (d>38.0 || p.y<3.05 || abs(p.x)>2.24) { break; }
        var gap = roofGap(p,scroll);
        if (gap<0.0004) {
            var dz = wrapMod(p.z+scroll,BAY_Z)-0.5*BAY_Z;
            var axis = vec3f(0.0,p.y-3.05,dz);
            if (abs(p.x)<abs(dz)) { axis = vec3f(p.x,p.y-3.05,0.0); }
            if (dot(axis,rd)>0.0) { return vec4f(d,-normalize(axis)); }
        }
        d += max(1.3*gap,0.0018);
    }
    return vec4f(100.0,0.0,0.0,0.0);
}

fn vault(eye: vec3f, rd: vec3f, z: f32) -> vec4f {
    if ((BAY!=0 || rigChanged()) && eye.y>3.05) { return highVault(eye,rd,z); }
    if (rd.y<0.0001) { return vec4f(100.0,0.0,0.0,0.0); }
    var t: f32 = (3.05-eye.y)/rd.y;
    if (t>48.0 || abs(eye.x+rd.x*t)>2.245) { return vec4f(100.0,0.0,0.0,0.0); }
    var a: vec2f = vec2f(eye.x+rd.x*t,0.0);
    // The groin is the union of the long barrel and the cross vault.
    // Start at the spring of the first gap between the cross vaults.
    var u: f32 = t+barrel(a,rd.xy,2.24);
    var shoulder: f32 = t+sqrt(2.24*2.24-0.25*BAY_Z*BAY_Z)/rd.y;
    var start: f32 = max(u,shoulder);
    var p: vec3f = eye+rd*start;
    var bz: f32 = wrapMod(p.z+z,BAY_Z)-0.5*BAY_Z;
    var groove: vec2f = vec2f(bz,p.y-3.05);
    if (dot(groove,groove)<2.24*2.24 || u<shoulder) {
        var more: f32 = barrel(groove,rd.zy,2.24);
        var n: vec2f = -normalize(groove+rd.zy*more);
        return vec4f(start+more,0.0,n.y,n.x);
    }
    return vec4f(start,-normalize(vec2f(p.x,p.y-3.05)),0.0);
}

fn aisle(eye: vec3f, rd: vec3f, z: f32) -> vec4f {
    if (rd.x>=-0.0001) { return vec4f(100.0,0.0,0.0,0.0); }
    var t: f32 = (-2.2-eye.x)/rd.x;
    var p: vec3f = eye+t*rd;
    var bay: f32 = floor((p.z+z)/BAY_Z);
    var width: f32 = wrapMod(p.z+z,BAY_Z)-0.5*BAY_Z;
    var bottom: f32 = 1.06;
    var top: f32 = 2.33;
    var halfSpan: f32 = 0.43;
    if (wrapMod(bay,2.0)>0.5) {
        bottom = 0.0;
        halfSpan = 0.58;
    }
    var sideZ = 1.0;
    if ((BAY!=0 || rigChanged()) && rd.z<0.0) { sideZ = -1.0; }
    var offset: f32 = min(0.31/(-rd.x),(halfSpan-sideZ*width)/max(0.00001,abs(rd.z)));
    if (offset>0.0 && abs(width)<halfSpan && p.y>bottom && p.y<top) {
        if (rd.y<0.0 && (bottom-p.y)/rd.y<offset) { return vec4f(t+(bottom-p.y)/rd.y,0.0,1.0,0.0); }
        if (rd.y>0.0 && (top-p.y)/rd.y<offset) { return vec4f(t+(top-p.y)/rd.y,0.0,-1.0,0.0); }
        if (offset<0.31/(-rd.x)) { return vec4f(t+offset,0.0,0.0,-sideZ); }
        return vec4f(t+offset,1.0,0.0,0.0);
    }
    return vec4f(t,1.0,0.0,0.0);
}

// Stone arch cutouts are bounded on both faces of the arcade. Exiting
// the arch between those faces hits the soffit, including its underside.
fn archHit(eye: vec3f, rd: vec3f, z: f32, start: f32, endT: f32) -> vec4f {
    var t: f32 = start;
    if (rd.y>0.0) { t = max(t,(3.17-eye.y)/rd.y); }
    var y: f32 = eye.y+rd.y*t;
    if (t>endT || y<3.16998) { return vec4f(100.0,0.0,0.0,0.0); }
    var bz: f32 = wrapMod(z+rd.z*t,BAY_Z)-0.5*BAY_Z;
    var ring: vec2f = vec2f(bz,y-3.17);
    if (dot(ring,ring)>=1.83*1.83) {
        if (t>start) { return vec4f(t,0.0,-1.0,0.0); }
        return vec4f(t,-1.0,0.0,0.0);
    }
    var exitT: f32 = barrel(ring,rd.zy,1.83);
    if (t+exitT>endT || ring.y+rd.y*exitT<0.0) { return vec4f(100.0,0.0,0.0,0.0); }
    var n: vec2f = -normalize(ring+rd.zy*exitT);
    return vec4f(t+exitT,0.0,n.y,n.x);
}

// The stepped surrounds and corbels project out from the recessed face.
fn frameDistance(p: vec3f, z: f32) -> f32 {
    var mid: f32 = wrapMod(p.z+z,BAY_Z)-0.5*BAY_Z;
    var halfWidth: f32 = 0.43;
    var bottom: f32 = 1.06;
    if (wrapMod(floor((p.z+z)/BAY_Z),2.0)>0.5) { halfWidth = 0.58; bottom = 0.0; }
    var end: f32 = abs(mid)-halfWidth;
    var shaft: f32 = sdBox(vec3f(p.x+2.136,p.y-0.5*(2.32+bottom),end-0.076),vec3f(0.078,0.5*(2.32-bottom),0.073));
    var stepOut: f32 = sdBox(vec3f(p.x+2.075,p.y-2.438,mid),vec3f(0.133,0.066,halfWidth+0.23));
    var lip: f32 = sdBox(vec3f(p.x+2.106,p.y-2.347,mid),vec3f(0.119,0.042,halfWidth+0.164));
    var sill: f32 = sdBox(vec3f(p.x+2.092,p.y-bottom+0.047,mid),vec3f(0.186,0.056,halfWidth+0.24));
    var cap: f32 = min(lip,min(stepOut,sill));
    var pierZ: f32 = 0.5*BAY_Z-abs(mid);
    var column: f32 = sdBox(vec3f(p.x+2.167,p.y-1.69,pierZ),vec3f(0.071,1.72,0.16));
    var roll: f32 = sdBox(vec3f(p.x+2.086,p.y-3.11,pierZ),vec3f(0.15,0.097,0.278));
    var bell: f32 = max(length(vec2f(p.x+2.246,pierZ))-0.15-0.16*smoothstep(2.86,3.17,p.y),abs(p.y-3.0)-0.19);
    var impost: f32 = sdBox(vec3f(p.x+2.136,p.y-3.512,pierZ),vec3f(0.14,0.399,0.231));
    var post: f32 = min(impost,min(min(roll,column),bell));
    return min(post,min(shaft,cap));
}

fn frameHit(eye: vec3f, rd: vec3f, z: f32, limit: f32) -> vec4f {
    var t: f32 = max(0.0,(-1.87-eye.x)/rd.x);
    var endT: f32 = min(limit,(-2.2-eye.x)/rd.x);
    for (var i: i32 = 0; i<24; i++) {
        if (t>endT) { break; }
        var point: vec3f = eye+rd*t;
        var d: f32 = frameDistance(point,z);
        if (d<0.001+t*0.00022) {
            var e: f32 = 0.003;
            var gn: vec3f = vec3f(frameDistance(point+vec3f(e,0.0,0.0),z),frameDistance(point+vec3f(0.0,e,0.0),z),frameDistance(point+vec3f(0.0,0.0,e),z));
            return vec4f(t,normalize(gn-vec3f(d)+vec3f(0.000001)));
        }
        t += d*0.93;
    }
    return vec4f(100.0,0.0,0.0,0.0);
}
fn pier(p: vec3f, zScroll: f32) -> f32 {
    var pierZ: f32 = abs(wrapMod(p.z+zScroll+0.5*BAY_Z,BAY_Z)-0.5*BAY_Z);
    var colH: f32 = p.y - 0.98;
    var colXZ: vec2f = vec2f(p.x - 2.15, pierZ);
    var colRadXZ: f32 = length(colXZ);
    var colAng: f32 = atan2(max(0.00001,pierZ), p.x - 2.15);
    var colR: f32 = mix(0.205, 0.162, sat(colH / 2.02));
    var dShaft: f32 = max(colRadXZ - colR, max(-colH, colH - 1.94));
    var dPlinth: f32 = sdBox(vec3f(p.x - 2.15, p.y - 1.02, pierZ), vec3f(0.26, 0.06, 0.26));
    var dTorusBase: f32 = max(colRadXZ - (0.238 - 0.025 * abs(p.y - 1.11) / 0.055), abs(p.y - 1.11) - 0.055);
    var dNeckRing: f32 = max(colRadXZ - 0.186, abs(p.y - 2.86) - 0.032);
    // Sculpted Corinthian-flared capital with carved acanthus leaf flutes & volute corner swell
    var capT: f32 = sat((p.y - 2.88) / 0.25);
    var leafFlute: f32 = 0.022 * sin(colAng * 8.0) * sin(capT * PI);
    var capR: f32 = mix(0.165, 0.275, capT * capT * 0.7 + capT * 0.3) + leafFlute;
    var capBell: f32 = max(colRadXZ - capR, abs(p.y - 3.00) - 0.13);
    var capAbacus: f32 = sdBox(vec3f(p.x - 2.15, p.y - 3.16, pierZ), vec3f(0.31, 0.055, 0.31));


    var baseBead: f32 = length(vec2f(colRadXZ-0.201,p.y-1.177))-0.019;
    var heel: f32 = length(vec2f(colRadXZ-0.23,p.y-1.108))-0.033;
    var rim: f32 = length(vec2f(colRadXZ-0.174,p.y-2.811))-0.016;
    var collar: f32 = min(min(baseBead,heel),min(dNeckRing,rim));
    var bead: f32 = length(vec2f(colRadXZ-0.257,p.y-3.106))-0.024;
    var scroll: vec3f = vec3f(abs(colXZ.x)-0.198,p.y-3.044,pierZ-0.191);
    var volute: f32 = max(length(scroll.yz)-0.069,abs(scroll.x)-0.069);
    var notch: f32 = 0.037-length(scroll.yz);
    volute = max(volute,min(notch,scroll.x-0.026));
    var drape: f32 = abs(sin(6.0*colAng+0.41*sin(capT*PI)));
    var hook: f32 = length(vec2f(colRadXZ-capR+0.004,p.y-2.994+0.032*drape))-0.022;
    var crown: f32 = min(min(capBell,capAbacus),min(bead,min(volute,hook)));
    return min(min(dShaft,min(dPlinth,dTorusBase)),min(collar,crown));
}

fn colonnade(eye: vec3f, rd: vec3f, z: f32, maxT: f32) -> vec4f {
    var start: f32 = max(0.0,(1.84-eye.x)/rd.x);
    var edge: f32 = (2.46-eye.x)/rd.x;
    var best: vec4f = archHit(eye,rd,z,max(0.0,(1.89-eye.x)/rd.x),(2.41-eye.x)/rd.x);
    var endT: f32 = min(min(best.x,maxT),edge);
    var y: f32 = eye.y+start*rd.y;
    if (y<0.975) {
        if (y>=0.845) { return vec4f(start,-1.0,0.0,0.0); }
        return vec4f((1.91-eye.x)/rd.x,-1.0,0.0,0.0);
    }
    if (rd.y<0.0) {
        var cap: f32 = (0.975-eye.y)/rd.y;
        if (cap<endT) { best = vec4f(cap,0.0,1.0,0.0); endT = cap; }
    } else if (y>=3.215) { return best; }
    var t: f32 = start;
    for (var i: i32 = 0; i<47; i++) {
        if (t>=endT) { break; }
        var p: vec3f = eye+rd*t;
        var d: f32 = pier(p,z);
        if (d<0.0008+t*0.00018) {
            var e: f32 = 0.002+0.00018*t;
            var normal: vec3f = vec3f(pier(p+vec3f(e,0.0,0.0),z)-d,pier(p+vec3f(0.0,e,0.0),z)-d,pier(p+vec3f(0.0,0.0,e),z)-d);
            return vec4f(t,normalize(normal+vec3f(0.000001)));
        }
        t += mix(0.839,0.428,smoothstep(2.72,2.91,p.y))*d;
    }
    return best;
}

// The nearest point of the ray and a tapering branch axis gives
// a tight thickness interval even when the fork is nearly end on.
fn branchT(startPt: vec3f, rd: vec3f, a: vec3f, b: vec3f, r0: f32, r1: f32) -> f32 {
    var s: vec3f = b-a;
    var q: vec3f = startPt-a;
    var d: vec3f = s-rd*dot(rd,s);
    var k: f32 = sat(dot(q,d)/max(0.00001,dot(d,d)));
    var rel: vec3f = q-k*s;
    var dist: f32 = -dot(rel,rd);
    var across: vec3f = rel+dist*rd;
    var disc: f32 = sq(mix(r0,r1,k))-dot(across,across);
    if (disc<0.0) { return 1000.0; }
    return dist-sqrt(disc);
}

// A hollow, lobed leaf envelope. Project the weathered clusters on
// different axes at successive depths so holes stay open to the sun.
fn leaves(offset: vec3f, rd: vec3f, axes: vec3f, seed: f32, species: f32, sunDir: vec3f, back: vec4f) -> vec4f {
    var origin: vec3f = offset/axes;
    var d: vec3f = rd/axes;
    var along: f32 = -dot(origin,d)/dot(d,d);
    var nearPt: vec3f = origin+along*d;
    var root: f32 = 1.19-dot(nearPt,nearPt);
    if (root<0.0 || along<0.0) { return back; }
    var radius: f32 = sqrt(root/dot(d,d));
    if (along-radius>=back.w) { return back; }
    var result: vec4f = back;
    var phase: f32 = fract(uniforms.time)*TAU;
    var twinkle: f32 = 0.018*sin(phase+17.0*seed);
    for (var layer: i32 = 0; layer<4; layer++) {
        var side: f32 = 0.48-f32(layer)*0.473;
        var t: f32 = along+side*radius;
        if (t<0.0 || t>=back.w) { continue; }
        var local: vec3f = origin+t*d;
        var p: vec3f = offset+t*rd;
        var uv: vec2f = vec2f(p.z-0.47*p.x,p.y+0.32*p.x+0.23*p.z)+vec2f(3.72*seed+twinkle*local.y,twinkle);
        var needle: vec2f = vec2f(p.x-0.68*p.z,p.y+0.74*p.x);
        var tuft: vec4f = field(uv*vec2f(0.285,0.209)+vec2f(0.1*local.y));
        var fleck: vec4f = field(needle*vec2f(0.84,0.56)+uv*0.46);
        var viewFade: f32 = smoothstep(6.0,26.0,t);
        fleck = mix(fleck,vec4f(0.5),0.60*viewFade);
        var coverage: f32 = 0.59*tuft.x+0.14*tuft.y+0.18*fleck.g+0.31*fleck.a+0.16*fleck.b-0.18;
        var threshold: f32 = 0.375+0.371*dot(local,local)-0.097*species;
        threshold += 0.031*local.y-0.093*tuft.g;
        var shell: f32 = 1.0-dot(local,local)+0.52*(tuft.r-0.5)+0.29*(fleck.g-0.5)+0.24*(tuft.w-0.5);
        var alpha: f32 = smoothstep(threshold-0.07,threshold+0.041,coverage);
        alpha *= smoothstep(-0.03,0.149,shell)*smoothstep(0.0,0.16,root);
        if (alpha<0.007) { continue; }
        var n: vec3f = normalize(local+vec3f(tuft.a-0.5,fleck.y-0.32,fleck.a-0.5)*1.36);
        var sun: f32 = sat(0.092+0.61*dot(n,sunDir)+0.61*fleck.b);
        var rim: f32 = (0.07+0.93*sq(1.0-sat(dot(n,-rd))))*sat(dot(rd,sunDir)+0.15);
        var flecks: f32 = smoothstep(0.41,0.93,fleck.x*0.53+fleck.z*0.67);
        var direct: f32 = (rim*0.96+sun*sun*0.74)*flecks*(0.16+0.84*tuft.w);
        var dark: vec3f = mix(vec3f(0.031,0.045,0.015),vec3f(0.009,0.021,0.008),species);
        var leaf: vec3f = mix(vec3f(0.42,0.456,0.238),vec3f(0.168,0.22,0.063),species);
        var light: vec3f = dark+leaf*(0.03+0.33*sun+0.156*local.y)*(0.43+0.77*tuft.g);
        light += vec3f(1.57,1.34,0.564)*direct*(1.0-0.58*species)*(0.11+0.89*uniforms.sunlight);
        result = vec4f(mix(result.rgb,max(vec3f(0.004),light),alpha),result.w);
        result.w = min(result.w,t);
    }
    return result;
}

fn olive(rel: vec3f, rd: vec3f, seed: f32, sunDir: vec3f, back: vec4f) -> vec4f {
    var way: vec3f = rel-vec3f(0.0,2.0,0.0);
    var t: f32 = -dot(way,rd);
    var point: vec3f = way+rd*t;
    if (abs(point.y)>3.42 || dot(point,point)>12.25 || t-3.50>back.w) { return back; }
    var joint: vec3f = vec3f(0.63*(seed-0.45),1.14+seed*0.43,0.21);
    var knee: vec3f = joint*0.55+vec3f(-0.17,0.0,0.026);
    var wood: f32 = min(branchT(rel,rd,vec3f(0.0,-0.11,0.0),knee,0.114,0.077),branchT(rel,rd,knee,joint,0.082,0.075));
    var result: vec4f = back;
    for (var i: i32 = 0; i<6; i++) {
        var k: f32 = f32(i);
        var turn: f32 = 2.399963*k+7.0*seed;
        var h: f32 = fract(0.471*k+seed);
        var axis: vec3f = vec3f(cos(turn),0.0,sin(turn));
        var side: vec3f = vec3f(-axis.z,0.0,axis.x);
        var split: vec3f = joint+axis*(0.46+0.31*h)+vec3f(0.0,0.48+0.66*h,0.0);
        var tip: vec3f = split+(0.69-0.52*h)*axis+vec3f(0.0,0.47+0.89*h,0.0);
        var leaf: vec3f = tip+side*0.33+vec3f(0.0,0.21,0.0);
        wood = min(wood,branchT(rel,rd,joint,split,0.061,0.029));
        wood = min(wood,branchT(rel,rd,split,tip,0.03,0.011));
        wood = min(wood,branchT(rel,rd,split,leaf,0.03,0.006));
        var twig: vec3f = tip-0.33*side+axis*0.29;
        wood = min(wood,branchT(rel,rd,split,twig,0.024,0.006));
        wood = min(wood,branchT(rel,rd,leaf,leaf+side*0.65+0.23*axis,0.011,0.004));
        wood = min(wood,branchT(rel,rd,twig,twig-side*0.42+vec3f(0.0,0.41,0.0),0.013,0.0035));
        result = leaves(rel-leaf,rd,vec3f(0.84,0.849,0.865),h,0.0,sunDir,result);
        result = leaves(rel-tip+0.46*side,rd,vec3f(0.735,0.636,0.62),h+0.24,0.0,sunDir,result);
    }
    if (wood<result.w && wood>0.0) {
        var p: vec3f = rel+rd*wood;
        var grain: vec3f = field(vec2f(2.93*(p.x+0.78*p.z),0.36*p.y)).rgb;
        var bark: vec3f = vec3f(0.43,0.328,0.21)*(0.11+0.65*grain.x*grain.y+0.14*grain.b);
        return vec4f(bark,wood);
    }
    return result;
}

// The yard up to a distance. From the walk it reaches 70. Outdoors it
// reaches further and fades into the hills. Alpha is 0 before a building.
// Intersect the taper at the actual ray height on each part of the rolled rim.
fn potSection(o: vec3f, d: vec3f, origin: f32, bottom: f32, top: f32, lo: f32, hi: f32) -> f32 {
    var rise: f32 = (hi-lo)/(top-bottom);
    var r: f32 = 0.359+0.117*o.y+lo+(o.y-bottom)*rise;
    var slope: f32 = d.y*(0.117+rise);
    var a: f32 = dot(d.xz,d.xz)-slope*slope;
    var b: f32 = dot(o.xz,d.xz)-r*slope;
    var c: f32 = dot(o.xz,o.xz)-r*r;
    var delta: f32 = b*b-a*c;
    if (delta<=0.0) { return 10000.0; }
    var root: f32 = sqrt(delta);
    var q: f32 = -b-root;
    if (b<0.0) { q = -b+root; }
    var best: f32 = 10000.0;
    if (abs(a)>0.0000001) {
        var u: f32 = q/a;
        var y: f32 = o.y+d.y*u;
        if (origin+u>0.001 && y>=bottom && y<=top) { best = origin+u; }
    }
    if (abs(q)>0.0000001) {
        var u: f32 = c/q;
        var y: f32 = o.y+d.y*u;
        if (origin+u>0.001 && y>=bottom && y<=top) { best = min(best,origin+u); }
    }
    return best;
}

fn cloisterYard(eye: vec3f, rd: vec3f, sunDir: vec3f, zScroll: f32, limit: f32, reach: f32) -> vec4f {
    var sky: vec3f = evalTuscanSky(rd,sunDir);
    var result: vec4f = vec4f(sky,limit);
    if (limit<reach) { result = vec4f(0.30,0.19,0.10,limit); }
    var farWall: f32 = 1000.0;
    if (rd.x>=0.0001) { farWall = (18.1-eye.x)/rd.x; }
    var outer: vec3f = eye+rd*farWall;
    if (outer.y<4.94 && farWall>0.0 && farWall<min(reach-8.0,limit)) {
        var z: f32 = outer.z+zScroll;
        var u: f32 = wrapMod(z,BAY_Z)-0.5*BAY_Z;
        var arch: f32 = length(vec2f(u,max(0.0,outer.y-2.28)))-1.83;
        var openDoor: f32 = 1.0-smoothstep(-0.03,0.0,arch);
        var mortar: vec3f = field(vec2f(z*9.0/PERIOD_Z,outer.y*0.47)).rgb;
        var wall: vec3f = vec3f(0.716,0.472,0.247)*(0.67+0.47*mortar.r);
        var shade: vec3f = vec3f(0.078,0.046,0.022)*(0.38+0.84*mortar.g);
        var shadow: f32 = smoothstep(0.0,0.47,abs(u-0.49));
        shade *= (0.31+0.69*shadow)*(0.29+0.71*smoothstep(-0.22,0.68,outer.y));
        wall *= (0.49+0.51*smoothstep(0.015,0.25,arch));
        var backZ: f32 = z+3.18*rd.z/rd.x;
        var inner: f32 = wrapMod(backZ,BAY_Z)-0.5*BAY_Z;
        var light: f32 = 0.29+0.67*smoothstep(0.69,1.99,abs(inner-0.31));
        var core: f32 = min(2.05,outer.y+rd.y*2.49/rd.x);
        var alcove: vec3f = vec3f(0.36,0.194,0.086)*light*(0.54+0.43*mortar.x);
        alcove *= 0.28+0.72*smoothstep(-0.04,1.39,core);
        alcove *= 1.0-0.87*smoothstep(1.72,1.86,abs(inner));
        var sill: f32 = length(vec2f(inner,max(0.0,core-1.76)));
        alcove *= 0.16+0.84*smoothstep(0.4,0.59,sill);
        shade += alcove;
        var reveal: f32 = smoothstep(-0.33,-0.06,arch);
        shade = mix(shade,vec3f(0.41,0.226,0.105)*(0.48+0.45*mortar.x),reveal*smoothstep(0.32,1.33,-u));
        var theta: f32 = atan2(u,max(0.0001,outer.y-2.28));
        var radial: f32 = smoothstep(0.39,0.49,abs(fract(theta*5.45)-0.5));
        var band: f32 = (1.0-smoothstep(0.15,0.24,arch))*smoothstep(2.1,2.28,outer.y);
        wall *= 1.0-band*(0.21+0.36*radial);
        if (outer.y<2.31) {
            var axis: f32 = abs(u)-2.1;
            wall *= 0.32+0.76*smoothstep(-0.27,-0.046,axis);
            wall += vec3f(0.31,0.19,0.088)*smoothstep(2.06,2.21,outer.y);
        }
        wall *= 0.36+0.64*(1.0-smoothstep(4.02,4.28,outer.y));
        wall = mix(wall,shade,openDoor);
        if (outer.y>4.31) {
            var course: f32 = abs(fract(z*144.0/PERIOD_Z)-0.5);
            wall = vec3f(0.49,0.216,0.101)*(0.53+0.81*course+0.34*mortar.b);
        }
        result = vec4f(wall,farWall);
    }
    if (rd.y< -0.0001) {
        var t: f32 = (eye.y+0.075)/(-rd.y);
        if (t<result.w) {
            var soil: vec3f = eye+rd*t;
            var z: f32 = soil.z+zScroll;
            var g: vec4f = field(vec2f(0.279*soil.x,z*7.0/PERIOD_Z));
            var grit: vec4f = field(vec2f(soil.x,z*25.0/PERIOD_Z));
            var lawn: f32 = smoothstep(3.4,3.6,soil.x+0.27*(g.y-0.5));
            var patchy: f32 = smoothstep(0.39,0.61,0.51*g.r+0.32*g.a+0.16*grit.g);
            var ground: vec3f = mix(vec3f(0.598,0.397,0.207),vec3f(0.325,0.329,0.068),lawn);
            ground *= (0.175+0.87*patchy)*(0.351+0.69*grit.b+0.61*g.r);
            var sunHit: vec3f = soil+sunDir*((6.7-soil.x)/sunDir.x);
            var can: f32 = field(vec2f(0.4*sunHit.y,(sunHit.z+zScroll)*(10.0/PERIOD_Z))).x;
            var path: f32 = smoothstep(0.28,0.39,abs(wrapMod(z,8.4)-4.2));
            ground = mix(vec3f(0.56,0.408,0.254)*(0.74+0.56*grit.r),ground,path);
            ground *= 0.26+0.83*smoothstep(0.32,0.59,0.69*can+0.19*grit.a+0.14*g.r);
            result = vec4f(ground,t);
        }
    }
    // Trace the projected depth interval of each orchard bay. Include
    // adjacent crowns across bay boundaries before selecting the first hit.
    var initial = 0.0;
    var stopT = min(result.w+3.5,reach-25.0);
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
    let low = eye.xy-vec2f(4.23,0.315);
    let hedge = sq(low.x*rd.y-low.y*rd.x)<=0.85*dot(rd.xy,rd.xy);
    var way = 1.0;
    if (rigChanged() && rd.z<0.0) { way = -1.0; }
    var index: f32 = floor((eye.z+rd.z*initial+zScroll-way*2.7)/BAY_Z);
    var camera: vec3f = eye+vec3f(0.0,0.0,zScroll);
    for (var j: i32 = 0; j<11; j++) {
        var bay: f32 = index+way*f32(j);
        var id: f32 = wrapMod(bay,6.0);
        var z: f32 = (bay+0.5)*BAY_Z;
        if (way*(z-camera.z)>abs(rd.z)*stopT+4.6) { break; }
        var h: f32 = hash21(vec2i(floor(vec2f(id,75.0))));
        var v: f32 = hash21(vec2i(floor(vec2f(197.0,id))));
        var center: vec3f = vec3f(5.65+2.14*h,0.0,z+1.65*(v-0.5));
        if (result.w<reach-5.0 && rd.y<0.0) {
            var p: vec3f = camera+rd*result.w;
            var r: vec3f = p-center;
            var d: f32 = length(r.xz);
            var nearShadow: f32 = smoothstep(0.018,0.649,d);
            var fall: f32 = length(r.xz+1.74*sunDir.xz);
            var leafShade: f32 = field(vec2f(r.z*0.34,r.x*0.29)).r;
            var shadow: f32 = smoothstep(0.4,2.36,fall+2.45*(leafShade-0.5));
            var darken: f32 = (0.25+0.75*nearShadow)*(0.48+0.52*shadow);
            result = vec4f(result.rgb*mix(1.0,darken,(1.0-smoothstep(0.0,0.48,p.y))*sat(uniforms.cypress)),result.w);
        }
        if (uniforms.cypress>0.01) {
            var base: vec3f = vec3f(9.53+3.31*v,0.0,z-0.92*h);
            var rise: f32 = (6.8+2.52*h)*(0.65+0.48*uniforms.cypress);
            var diff: vec3f = camera-base;
            var axial: f32 = -dot(diff.xz,rd.xz)/max(0.0000001,dot(rd.xz,rd.xz));
            var aim: vec3f = diff+rd*axial;
            if (dot(aim.xz,aim.xz)<1.89 && axial<result.w+2.9) {
                var trunkT: f32 = branchT(diff,rd,vec3f(0.0,-0.11,0.0),vec3f(0.0,rise*0.41,0.0),0.143,0.075);
                if (trunkT>0.0 && trunkT<result.w) {
                    var bark: vec3f = vec3f(0.096,0.049,0.024)*(0.53+0.92*h);
                    result = vec4f(bark,trunkT);
                }
                var fracY: f32 = sat(aim.y/rise);
                var radius: f32 = (0.98+0.17*v)*(1.0-0.694*pow(fracY,1.39));
                var radii: vec3f = vec3f(radius,rise*0.468,radius);
                var trunk: vec3f = diff-vec3f(0.0,rise*0.54,0.0);
                result = leaves(trunk,rd,radii,h,0.94,sunDir,result);
                var apex: vec3f = diff-vec3f(0.04-0.08*h,rise*0.874,0.081);
                result = leaves(apex,rd,vec3f(0.147,0.141*rise,0.16),h,1.0,sunDir,result);
                for (var i: i32 = 0; i<4; i++) {
                    var k: f32 = f32(i);
                    var theta: f32 = h*TAU+2.39996*k;
                    var skirt: vec3f = diff-vec3f(0.346*cos(theta),rise*(0.273+0.038*k),0.34*sin(theta));
                    result = leaves(skirt,rd,vec3f(0.53,0.208*rise,0.52),fract(0.381*k+v),1.0,sunDir,result);
                }
                result = leaves(trunk+vec3f(0.074,-0.12,0.102),rd,0.84*radii,v,1.0,sunDir,result);
            }
            if (id!=4.0) { result = olive(camera-center,rd,h,sunDir,result); }
        }
        if (hedge) {
            for (var border: i32 = 0; border<5; border++) {
                var tuft: f32 = f32(border);
                var shrub: vec3f = vec3f(4.14+0.18*h,0.23+0.17*h,z+0.75*(tuft-2.0));
                result = leaves(camera-shrub,rd,vec3f(0.691,0.518,0.726),fract(0.69*tuft+h),0.72,sunDir,result);
            }
        }
        var rim: vec3f = vec3f(3.89,0.5,z+0.41);
        var box: vec3f = camera-rim;
        if (id==1.0 || id==3.0 || id==4.0) {
            var axis: f32 = max(0.0,-dot(box,rd));
            var nearPot: vec3f = box+axis*rd;
            var weight: f32 = 0.0;
            if (rigChanged()) {
                var motion: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))
                    +0.2*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0);
                weight = smoothstep(0.0,0.12,motion);
            }
            if (weight<1.0 || (dot(nearPot,nearPot)<0.53 && axis<result.w+0.74)) {
                var tp: f32 = 10000.0;
                var level: f32 = 0.0;
                var radial: f32 = max(0.0000001,dot(rd.xz,rd.xz));
                var edge: f32 = -dot(box.xz,rd.xz)/radial;
                var closest: vec3f = box+edge*rd;
                if (weight==0.0) {
                    level = closest.y;
                    var r: f32 = 0.359+0.117*level;
                    r += 0.036*(smoothstep(0.399,0.442,level)*(1.0-smoothstep(0.478,0.517,level)));
                    var q: f32 = r*r-dot(closest.xz,closest.xz);
                    if (q>0.0 && edge>0.0 && abs(level)<0.545) { tp = edge-sqrt(q/radial); }
                } else {
                    // Shift the sampled height continuously from the shot's
                    // closest approach to the true intersection in a free view.
                    var start: vec3f = vec3f(nearPot.x,mix(closest.y,nearPot.y,weight),nearPot.z);
                    var slope: vec3f = vec3f(rd.x,rd.y*weight,rd.z);
                    tp = potSection(start,slope,axis,-0.545,0.399,0.0,0.0);
                    tp = min(tp,potSection(start,slope,axis,0.399,0.442,0.0,0.036));
                    tp = min(tp,potSection(start,slope,axis,0.442,0.478,0.036,0.036));
                    tp = min(tp,potSection(start,slope,axis,0.478,0.517,0.036,0.0));
                    tp = min(tp,potSection(start,slope,axis,0.517,0.545,0.0,0.0));
                    level = mix(closest.y,box.y+rd.y*tp,weight);
                }
                if (tp<result.w) {
                    var atPot: vec3f = box+rd*tp;
                    var lip: f32 = smoothstep(0.399,0.442,level)*(1.0-smoothstep(0.478,0.517,level));
                    var side: f32 = dot(atPot.xz/max(0.0001,length(atPot.xz)),sunDir.xz);
                    var facing: f32 = smoothstep(-0.97,0.1,side);
                    var band: f32 = 1.0-smoothstep(0.008,0.018,abs(level-0.31));
                    var rolled: f32 = smoothstep(0.427,0.482,level)*(1.0-smoothstep(0.488,0.521,level));
                    var clay: f32 = field(vec2f(atPot.x+atPot.z,atPot.y*1.43)).r;
                    var weather: f32 = smoothstep(0.31,0.9,clay);
                    var pot: vec3f = mix(vec3f(0.51,0.141,0.059),vec3f(0.785,0.385,0.204),weather);
                    pot *= (0.143+0.49*rolled+0.72*facing+0.19*band)*(1.0-0.41*lip)*(0.59+0.45*clay);
                    result = vec4f(pot,tp);
                }
            }
            // All sprigs lie in a sphere with a radius below 0.73.
            let bush = box-vec3f(0.0,0.7,0.0);
            let past = dot(bush,rd);
            if (dot(bush,bush)-past*past<0.6) {
                for (var i: i32 = 0; i<5; i++) {
                    var k: f32 = f32(i);
                    var bud: f32 = fract(0.61*k+v);
                    var sprig: vec3f = vec3f(0.195*cos(14.5*bud),0.58+bud*0.24,0.237*sin(16.2*bud));
                    result = leaves(box-sprig,rd,vec3f(0.327,0.37,0.308),bud,0.32,sunDir,result);
                }
            }
        }
    }
    if (result.w>=min(limit,reach)) { return vec4f(sky,step(reach,limit)); }
    var haze: f32 = (1.0-exp(-0.027*max(0.0,result.w-6.0)));
    var seen = mix(result.rgb*(0.68+0.52*uniforms.sunlight),vec3f(0.923,0.76,0.52),0.29*haze);
    if (reach>70.0) { seen = mix(seen,sky,smoothstep(45.0,reach,result.w)); }
    return vec4f(seen,1.0);
}
// A parallel light ray sees the union of the coping, the shaft and
// the arch at the two faces of the arcade. Filter at the penumbra.
fn clearance(p: vec3f, zScroll: f32) -> f32 {
    var bz: f32 = wrapMod(p.z+zScroll,BAY_Z)-0.5*BAY_Z;
    var arch: f32 = 1.83-length(vec2f(bz,max(0.0,p.y-3.17)));
    return min(p.y-0.975,max(arch,3.17-p.y));
}

fn evalCloisterShadow(p: vec3f, sunDir: vec3f, zScroll: f32) -> f32 {
    var t: f32 = max(0.0,(2.15-p.x)/sunDir.x);
    var hit: vec3f = p+sunDir*t;
    var filterWidth: f32 = 0.005+0.005*t;
    var shift: vec3f = sunDir*(0.265/sunDir.x);
    var entry: vec3f = p+sunDir*max(0.0,t-0.265/sunDir.x);
    var aperture: f32 = min(clearance(entry,zScroll),clearance(hit+shift,zScroll));
    var nearest: f32 = wrapMod(hit.z+zScroll+0.5*BAY_Z,BAY_Z)-0.5*BAY_Z;
    var closest: f32 = max(-t,-nearest*sunDir.z/dot(sunDir.xz,sunDir.xz));
    var height: f32 = hit.y+closest*sunDir.y;
    var radius: f32 = mix(0.205,0.162,sat((height-0.98)/2.02));
    radius += 0.11*smoothstep(2.85,3.16,height)+0.049*(1.0-smoothstep(1.05,1.2,height));
    radius += 0.04*smoothstep(1.08,1.21,height);
    var cylinder: f32 = length(vec2f(0.0,nearest)+sunDir.xz*closest)-radius;
    var sh: f32 = smoothstep(-filterWidth,filterWidth,min(aperture,cylinder));
    if (p.x>2.39) { sh = 1.0; }
    // Project subtle organic olive-canopy leaf dappling onto sunlight entering from the courtyard
    if (sh > 0.05) {
        var tPlane: f32 = max(0.0, (4.8 - p.x) / max(0.2, sunDir.x));
        var hitCanopy: vec3f = p + sunDir * tPlane;
        var pzCan: f32 = hitCanopy.z + zScroll;
        var dappleA: f32 = fbm3Z(vec2f(hitCanopy.y * 1.4, pzCan * (24.0 / PERIOD_Z)), 24.0);
        var dappleB: f32 = noise2Z(vec2f(hitCanopy.y * 6.5, pzCan * (120.0 / PERIOD_Z)), 120.0);
        var leafMask: f32 = smoothstep(0.28, 0.66, dappleA * 0.62 + dappleB * 0.38);
        sh *= mix(0.69, 1.0, leafMask);
    }
    return sh;
}


// The guide is in stone space. It shows a doorway bay and its neighbours from
// the garden, with the arcade taken away. Its screen right is along the walk.
const BAY_LENS: f32 = 1.25;
fn nm_gi_size() -> vec2i { return vec2i(textureDimensions(lightTex,0)); }
fn nm_gi_texel(p: vec2i) -> vec4f { return textureLoad(lightTex,p,0); }
fn nm_gi_normal(p: vec2i) -> vec3f { return textureLoad(faceTex,p,0).xyz; }
fn nm_gi_parallel() -> bool { return false; }
fn nm_gi_forward() -> vec3f { return vec3f(-1.0,0.0,0.0); }
fn nm_gi_right() -> vec3f { return vec3f(0.0,0.0,BAY_LENS); }
fn nm_gi_up() -> vec3f { return vec3f(0.0,BAY_LENS,0.0); }
#include "shared/gi.wgsl"
const BAY_EYE: vec3f = vec3f(4.0,2.65,6.3);

// Light from the sunlit stone. Every bay takes it from the bay in the middle of
// the guide. Where two bays meet, the light of both ends is mixed.
fn bayLight(p: vec3f, z: f32, face: vec3f) -> vec3f {
    var delta: vec3f = vec3f(p.xy-BAY_EYE.xy,wrapMod(z,BAY_Z)-0.5*BAY_Z);
    var n: vec3f = face;
    if (p.x< -1.9 && p.y<3.0 && n.x<0.87 && (n.y<0.5 || p.y>0.02) && abs(delta.z)<1.2) {
        // The sides and edges of the frames are too narrow for the guide. The
        // floor at the foot of the wall sees the same sunlit stone.
        delta = vec3f(-1.9-BAY_EYE.x,-BAY_EYE.y,delta.z+0.5*n.z);
        n = vec3f(0.0,1.0,0.0);
    }
    var share: f32 = 1.0-0.5*smoothstep(1.5,2.1,abs(delta.z));
    var light: vec3f = vec3f(0.0);
    // Direct3D would write out a loop whose length it knows.
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        var uv: vec2f = delta.zy/(-delta.x*BAY_LENS)*0.5+vec2f(0.5);
        light += share*nm_gi_upsample(uv,-delta.x,n);
        if (share>=1.0) { break; }
        share = 1.0-share;
        delta.z -= select(BAY_Z,-BAY_Z,delta.z<0.0);
    }
    return light;
}

fn shadeCloister(p: vec3f, nIn: vec3f, matId: f32, ray: vec3f, zScroll: f32, sunDir: vec3f) -> vec3f {
    var pzLin: f32 = p.z + zScroll;
    var bz: f32 = wrapMod(pzLin, BAY_Z) - 0.5 * BAY_Z;
    var sBoost: f32 = 0.60 + 0.65 * sat(uniforms.sunlight);
    var patAmt: f32 = sat(uniforms.patina);
    var warmAmt: f32 = 0.62 + 0.62 * sat(uniforms.warmth);

    var sh: f32 = 1.0;
    if (matId < 3.5 && p.x < 2.55) {
        sh = evalCloisterShadow(p + nIn * 0.028, sunDir, zScroll);
    }

    var n: vec3f = nIn;
    var albedo: vec3f = vec3f(0.5);
    var spec: f32 = 0.0;

    if (matId < 1.5) {
        // Diagonal hand-laid clay. Course counts close on the same garden period.
        var tile: vec2f = vec2f(1.36*p.x+34.0*pzLin/PERIOD_Z,-1.36*p.x+34.0*pzLin/PERIOD_Z);
        var fine: vec4f = field(vec2f(0.91*p.x,23.0*pzLin/PERIOD_Z));
        var wear: vec4f = field(vec2f(0.17*p.x,4.0*pzLin/PERIOD_Z));
        var rough: vec4f = field(vec2f(2.55*p.x,64.0*pzLin/PERIOD_Z));
        tile += patAmt*(0.029*(fine.rg-vec2f(0.5))+0.013*(rough.rg-vec2f(0.5)));
        var cell: vec2f = floor(tile);
        var f: vec2f = fract(tile);
        var parity: f32 = wrapMod(cell.x+cell.y,2.0);
        var bUV: vec2f = mix(vec2f(f.y*2.0,f.x),vec2f(f.x*2.0,f.y),parity);
        var pair: vec2f = abs(fract(bUV)-vec2f(0.5));
        var edge: f32 = min((0.5-pair.x)*0.5,0.5-pair.y);
        var id: vec2f = vec2f(2.0*wrapMod(cell.x,34.0)+floor(bUV.x),wrapMod(cell.y,34.0));
        var salt: f32 = hash21(vec2i(floor(id+vec2f(47.0,93.0))));
        var sag: f32 = hash21(vec2i(floor(id+vec2f(121.0,6.0))));
        var filterWidth: f32 = clamp(0.00037*dot(p,p),0.003,0.077);
        var joint: f32 = (1.0-smoothstep(0.0,0.011+filterWidth,edge))*0.018/(0.017+filterWidth);
        var polish: f32 = sat(0.29+0.8*wear.r+0.49*(fine.r-0.5));
        var cavity: f32 = smoothstep(0.62,0.78,0.55*fine.a+0.45*rough.g);
        var pebble: f32 = rough.a+0.74*fine.b-0.83;
        albedo = mix(vec3f(0.281,0.154,0.092),vec3f(0.862,0.559,0.318),0.36*salt+0.18*sag+0.46*wear.r);
        albedo = mix(albedo,vec3f(0.81,0.564,0.356),0.30*smoothstep(0.34,0.75,fine.x));
        albedo *= 1.0+patAmt*(0.47*pebble-0.72*cavity+0.32*(fine.g-0.5));
        albedo = mix(albedo,vec3f(0.136,0.089,0.058),joint);
        var tilt: vec2f = vec2f(salt-0.5,sag-0.5)*0.088+0.114*(fine.rg-vec2f(0.5))+0.123*(rough.rg-vec2f(0.5));
        var bevel: f32 = exp(-68.0*edge);
        tilt += 0.11*bevel*(fract(bUV)-vec2f(0.5));
        n = normalize(vec3f(tilt.x,1.0,tilt.y));
        var hVec: vec3f = normalize(sunDir-ray);
        var fres: f32 = pow(1.0-sat(dot(n,-ray)),3.2);
        var gloss: f32 = sat(dot(n,hVec));
        var sparkle: f32 = pow(gloss,mix(45.0,111.0,polish))*4.83+0.54*pow(gloss,16.0);
        spec = (sparkle*(0.42+0.93*sh)+0.053*fres)*(1.0-joint)*polish*(0.78+0.68*pebble);
    } else if (matId < 2.5) {
        // Warm sun-baked aged Tuscan ochre lime plaster with trowel patina, hairline crazing & groin arris shading
        var blotch: f32 = fbm3Z(vec2f((p.x + p.y) * 1.05, pzLin * (12.0 / PERIOD_Z)), 12.0);
        var trowel: f32 = fbm3Z(vec2f(p.y * 4.2 + p.x * 3.6, pzLin * (54.0 / PERIOD_Z)), 54.0);
        var grain: f32 = noise2Z(vec2f(p.y * 12.0 + p.x * 10.0, pzLin * (162.0 / PERIOD_Z)), 162.0);
        var dampBase: f32 = 1.0 - smoothstep(0.0, 0.95, p.y);
        // Crisp diagonal groin-vault arris seam highlighting where intersecting vaults meet
        var arris: f32 = 1.0 - smoothstep(0.03, 0.24, abs(abs(p.x) - abs(bz)));
        var vaultMask: f32 = smoothstep(2.95, 3.60, p.y);
        var plasterLight: vec3f = vec3f(0.762, 0.636, 0.481);
        var plasterAged: vec3f = vec3f(0.40, 0.29, 0.19);
        albedo = mix(plasterLight, plasterAged, sat((blotch * 0.52 + trowel * 0.28 + grain * 0.20) * (0.40 + 0.56 * patAmt)));
        albedo = mix(albedo, vec3f(0.32, 0.24, 0.16), dampBase * 0.32 * patAmt);
        albedo *= (1.0 - arris * vaultMask * 0.14);
        n = normalize(nIn + vec3f((trowel - 0.5) * 0.24 + (grain - 0.5) * 0.14, (blotch - 0.5) * 0.20, (trowel - 0.5) * 0.22));
    } else if (matId < 3.5) {
        // Warm pitted cream-ochre Roman travertine columns, parapet blocks & carved capitals
        var courseY: f32 = fract(p.y * 2.5);
        var courseJoint: f32 = (1.0 - smoothstep(0.015, 0.055, min(courseY, 1.0 - courseY))) * (1.0 - smoothstep(0.88, 1.15, p.y));
        var blockZ: f32 = fract(pzLin * (30.0 / PERIOD_Z) + 0.5 * floor(p.y * 2.5));
        var vertJoint: f32 = (1.0 - smoothstep(0.015, 0.048, min(blockZ, 1.0 - blockZ))) * (1.0 - smoothstep(0.88, 1.05, p.y));
        var pore: f32 = fbm3Z(vec2f(p.y * 6.1 + p.x * 0.092, pzLin * (35.0 / PERIOD_Z)), 35.0);
        var pit: f32 = smoothstep(0.66, 0.86, noise2Z(vec2f(p.y * 23.0 + p.x * 1.6, pzLin * (288.0 / PERIOD_Z)), 288.0));
        var travPale: vec3f = vec3f(0.81, 0.703, 0.528);
        var travWeath: vec3f = vec3f(0.38, 0.31, 0.22);
        albedo = mix(travWeath, travPale, sat(0.46 + 0.42 * pore - 0.28 * pit - 0.28 * patAmt * (1.0 - pore)));
        // Subtle olive-moss patina hugging the damp low parapet crevices
        var mossBase: f32 = (1.0 - smoothstep(0.02, 0.42, p.y)) * smoothstep(0.45, 0.78, pore) * patAmt;
        albedo = mix(albedo, vec3f(0.20, 0.22, 0.11), mossBase * 0.36);
        albedo *= (1.0 - max(courseJoint, vertJoint) * 0.34);
        n = normalize(nIn + vec3f((pore - 0.5) * 0.24 - pit * 0.18, (pore - 0.5) * 0.20, (pore - 0.5) * 0.22 - pit * 0.14));
    } else {
        var wGrain: f32 = noise2Z(vec2f(p.y * 20.0 + p.x * 12.0, pzLin * (240.0 / PERIOD_Z)), 240.0);
        var plank: f32 = 1.0 - smoothstep(0.02, 0.07, abs(fract(pzLin * (60.0 / PERIOD_Z)) - 0.5));
        albedo = mix(vec3f(0.075, 0.052, 0.036), vec3f(0.12, 0.076, 0.049), wGrain) * (1.0 - plank * 0.22);
        n = normalize(nIn + vec3f(0.0, (wGrain - 0.5) * 0.18, (wGrain - 0.5) * 0.22));
    }

    var grainUV: vec2f = vec2f(0.83*p.y+0.034*p.x,pzLin*(7.0/PERIOD_Z));
    var mixRock: vec3f = field(grainUV).rgb;
    var poreStone: vec4f = field(grainUV*4.0);
    var sandy: f32 = (mixRock.r-0.48)+0.67*(poreStone.x-0.48)+0.36*(mixRock.b-0.5);
    var pits: f32 = smoothstep(0.64,0.84,0.33*poreStone.g+0.32*poreStone.b+0.35*mixRock.g);
    var wearMask: f32 = smoothstep(0.37,0.66,poreStone.x+0.29*(mixRock.r-0.5)+0.24*(mixRock.b-0.5));
    var grainAmt: f32 = patAmt*(1.0-smoothstep(6.0,35.0,abs(p.z)));
    if (matId>1.5 && matId<3.5) {
        albedo *= max(0.17,1.0+grainAmt*(0.19*sandy-0.51*pits+0.084*(wearMask-0.56)));
        albedo *= vec3f(1.0,0.96,0.93)+vec3f(-0.007,0.043,0.087)*sandy;
        n = normalize(n+grainAmt*vec3f(0.36*(mixRock.b-0.5),0.38*sandy,0.24*(poreStone.g-0.5)));
    }
    if (matId>1.5 && matId<3.5) {
        var wallUV: vec2f = vec2f(0.67*p.y+0.044*p.x,13.0*pzLin/PERIOD_Z+0.32*p.x);
        var plaster: vec4f = field(wallUV);
        var grit: vec4f = field(wallUV*3.0);
        var dry: f32 = patAmt*(0.94-0.61*smoothstep(7.0,23.0,abs(p.z)));
        var craters: f32 = smoothstep(0.59,0.81,0.31*grit.a+0.23*plaster.r+0.29*plaster.b+0.17*grit.b);
        var grain: f32 = 0.23*(plaster.x-0.5)+0.32*(plaster.a-0.5)+0.53*(plaster.b-0.5)+0.43*(grit.w-0.5);
        albedo *= 1.0+dry*(1.09*grain-0.86*craters);
        n = normalize(n+dry*vec3f(0.36*(grit.r-0.51),0.46*grain,0.22*(plaster.w-0.42)));
        if (p.x< -1.6 || p.y>3.21) {
            // Worn plaster discloses a thin, irregular bed of red brick.
            var brickY: f32 = 6.3*(p.y+0.41*p.x);
            var courses: vec2f = vec2f(73.0*pzLin/PERIOD_Z+0.5*floor(brickY),brickY);
            var edge: vec2f = abs(fract(courses)-vec2f(0.5));
            var grout: f32 = smoothstep(0.39,0.51,max(edge.x,edge.y));
            var peeled: f32 = smoothstep(0.538,0.646,mixRock.g*0.47+poreStone.a*0.27+plaster.x*0.22+0.14*grain);
            var brick: vec3f = vec3f(0.41,0.209,0.113)*(0.62+0.61*poreStone.g);
            albedo = mix(albedo,mix(brick,vec3f(0.63,0.48,0.34),grout),peeled*dry);
        }
        if (p.y>3.16) {
            var ring: vec2f = vec2f(bz,p.y-3.17);
            var rim: f32 = length(ring)-1.83;
            var angle: f32 = atan2(ring.x,max(0.0001,ring.y));
            var joint: f32 = abs(fract(19.0*angle/PI+0.5)-0.5);
            var key: f32 = (1.0-smoothstep(0.124,0.236,rim))*smoothstep(1.65,1.89,p.x);
            albedo *= 1.0-key*(0.05+0.29*smoothstep(0.41,0.51,joint)+0.32*exp(-133.0*abs(rim-0.17)));
            var vaultRib: f32 = abs(abs(p.x)-abs(bz));
            albedo *= 1.0+0.19*exp(-68.0*vaultRib)-0.28*exp(-46.0*abs(vaultRib-0.041));
            var rib: f32 = 0.5*BAY_Z-abs(bz);
            albedo *= 1.0-0.25*(1.0-smoothstep(0.073,0.09,rib));
        }
        if (p.x< -1.69) {
            var bay: f32 = floor(pzLin/BAY_Z);
            var doorway: f32 = wrapMod(bay,2.0);
            var base: f32 = 1.06*(1.0-doorway);
            var portal: f32 = max(abs(bz)-0.43-0.15*doorway,max(base-p.y,p.y-2.33));
            albedo *= 0.54+0.46*smoothstep(-0.012,0.084,portal);
            if (p.x< -2.204 && portal<0.04) {
                var shutter: vec2f = vec2f(4.5*p.y,23.0*p.x);
                var slat: f32 = abs(fract(shutter.y)-0.5);
                var steel: f32 = max(0.0,1.0-abs(fract(shutter.x*0.24)-0.45)*12.0);
                albedo = vec3f(0.145,0.084,0.042)*(0.28+0.77*plaster.x)*(1.0-0.77*smoothstep(0.36,0.49,slat))*(1.0-0.61*steel);
            }
        }
    }
    var ndl: f32 = sat(dot(n,sunDir));
    var floorHeight: f32 = smoothstep(0.0,0.63,p.y);
    var lateral: f32 = smoothstep(-2.2,2.3,p.x);
    var vault: f32 = smoothstep(2.7,4.8,p.y);
    var upward: f32 = sat(0.5+0.5*n.y);
    var cavity: f32 = smoothstep(-0.45,0.96,n.x);
    var bounce: f32 = (0.27+0.48*cavity+0.24*lateral)*(0.31+0.69*floorHeight);
    var dim: f32 = min(smoothstep(-2.24,-1.8,p.x),1.0-smoothstep(1.47,1.96,p.x));
    var skirt: f32 = smoothstep(0.0,0.22,p.y);
    var baseOcclusion: f32 = 0.49+0.51*max(dim,skirt);
    var skyAmb: vec3f = vec3f(0.159,0.173,0.19)*(0.26+0.42*upward+0.61*lateral);
    var warmBounce: vec3f = vec3f(0.83,0.516,0.292)*bounce*warmAmt*sBoost;
    warmBounce *= (0.61+0.27*max(0.0,-n.y))*(0.48+0.54*lateral);
    warmBounce += vec3f(0.139,0.077,0.051)*vault*(0.36+0.98*cavity);
    var sunCol: vec3f = vec3f(2.25,1.84,1.30)*warmAmt*sBoost;
    // The arcade keeps its painted light. The rest of the stone keeps a part,
    // for the light from the arcade, which the guide does not show.
    var within: bool = matId<2.5 || p.x<0.0;
    if (within) { warmBounce *= 0.45; }
    var lit: vec3f = albedo*((skyAmb+warmBounce)*baseOcclusion+sunCol*ndl*sh);
    if (BAY==0 && within) { lit += albedo*1.3*bayLight(p,pzLin,nIn); }
    if (p.x>1.72 && p.x<2.47 && matId>2.5 && matId<3.5) {
        var pierZ: f32 = 0.5*BAY_Z-abs(bz);
        var band: f32 = smoothstep(0.898,1.19,p.y)*(1.0-smoothstep(2.72,3.23,p.y));
        lit *= 0.47+0.53*max(smoothstep(0.12,0.55,pierZ),band);
        lit += albedo*vec3f(0.238,0.19,0.146)*band*smoothstep(-0.83,0.53,n.x-0.43*n.z);
        var g: f32 = length(vec2f(p.x-2.15,pierZ));
        if (p.y>2.74 && p.y<3.214) {
            var theta: f32 = atan2(pierZ+0.00001,p.x-2.15);
            var curl: f32 = 0.5+0.5*cos(theta*15.0+2.24*smoothstep(2.86,3.127,p.y));
            var eye: vec2f = vec2f(pierZ-0.191,p.y-3.044);
            var carving: f32 = cos(151.0*length(eye)-atan2(eye.y,eye.x+0.000001)*1.9);
            var scroll: f32 = 1.0-smoothstep(0.052,0.069,length(eye));
            var litLeaf: f32 = (0.55+0.72*curl)*(0.55+0.62*smoothstep(-0.68,0.54,n.y));
            lit *= mix(litLeaf,0.84+0.46*carving,scroll);
            lit += vec3f(0.146,0.11,0.068)*(0.73+0.35*curl)*smoothstep(0.0,0.67,n.y);
        }
        var capShade: f32 = 0.46*exp(-55.0*abs(p.y-2.786))+0.45*exp(-47.0*abs(p.y-1.186));
        var postShade: f32 = exp(-61.0*abs(p.y-0.969))*exp(-11.0*max(0.0,g-0.26));
        lit *= 1.0-0.83*postShade-capShade;
        var mineral: f32 = smoothstep(0.53,0.68,poreStone.g+0.25*(mixRock.g-0.5));
        lit *= 0.81+0.26*mineral;
    }
    if (p.x< -1.81 && p.y>0.12 && p.y<3.58) {
        var vertical: f32 = abs(abs(bz)-0.688);
        var dint: f32 = exp(-19.0*vertical)*smoothstep(0.0,0.1,p.x+2.25);
        lit *= 1.0-0.39*dint*(1.0-smoothstep(2.05,2.47,p.y));
    }
    if (matId<1.5) {
        var wallDist: f32 = min(p.x+2.2,1.91-p.x);
        lit *= 0.54+0.46*smoothstep(-0.03,0.39,wallDist);
    }
    if (BAY!=0) { return lit; }
    return lit+vec3f(1.54,1.23,0.94)*spec*sBoost;
}
// Recessed sanctuary at the far end of the barrel, seen in indirect light.
fn sanctuary(p: vec2f) -> vec3f {
    var stone: vec4f = field(p*vec2f(0.48,0.78));
    var joint: f32 = abs(fract(4.2*p.y)-0.5);
    var niche: f32 = length(vec2f(p.x,max(0.0,p.y-2.26)))-0.59;
    var arc: f32 = abs(niche-0.105);
    var shelf: f32 = abs(p.y-1.22);
    var rel: f32 = max(niche,1.22-p.y);
    var fade: f32 = smoothstep(0.0,1.2,p.y)*(1.0-0.65*smoothstep(2.6,5.0,p.y));
    var wall: vec3f = vec3f(0.13,0.077,0.036)*(0.3+0.7*fade)*(0.34+0.65*stone.x+0.51*stone.w);
    wall *= 1.0-0.27*smoothstep(0.39,0.48,joint);
    wall *= 0.44+0.56*smoothstep(0.0,0.57,2.12-abs(p.x));
    var carve: f32 = min(max(arc,1.17-p.y),max(shelf,abs(p.x)-0.79));
    var shade: vec3f = mix(vec3f(0.011,0.005,0.003),vec3f(0.061,0.021,0.009),stone.r);
    var grille: f32 = smoothstep(0.04,0.16,abs(fract(6.2*p.x+0.5)-0.5))*smoothstep(0.03,0.14,abs(fract(4.6*p.y)-0.5));
    shade += vec3f(0.22,0.081,0.014)*uniforms.sunlight*grille*exp(-1.6*length(p-vec2f(-0.08,1.98)));
    var result: vec3f = mix(shade,wall,smoothstep(-0.014,0.023,rel));
    result += wall*0.75*exp(-31.0*max(0.0,carve));
    var rail: f32 = max(abs(p.x)-1.04,abs(p.y-0.57)-0.071);
    var legs: f32 = max(abs(abs(p.x)-0.77)-0.07,p.y-0.56);
    result *= 0.26+0.74*smoothstep(-0.021,0.021,min(rail,legs));
    return result;
}

fn outerFace(p: vec3f, n: vec3f, tone: vec3f, sunDir: vec3f) -> vec3f {
    var light = 0.34+0.92*sat(dot(n,sunDir))*(0.4+0.6*uniforms.sunlight);
    return tone*light*(0.84+0.32*field(vec2f(p.z*(5.0/PERIOD_Z),(p.x+p.y)*0.21)).r);
}

// The guide asks the same functions as the picture. BAY 1 is the light and the
// depth, BAY 2 the direction of each surface.
fn guide(uv: vec2f) -> vec4f {
    var film: vec2f = (uv*2.0-vec2f(1.0))*BAY_LENS;
    var ray: vec3f = normalize(vec3f(-1.0,film.y,film.x));
    var enter: f32 = walkEntry(vec3f(BAY_EYE.xy,0.0),ray,BAY_EYE.z);
    if (enter<0.0) { return vec4f(0.0); }
    var eye: vec3f = BAY_EYE+ray*enter;
    var scroll: f32 = eye.z;
    eye.z = 0.0;
    var best: vec4f = vault(eye,ray,scroll);
    var matId: f32 = 2.0;
    if (ray.y< -0.0001 && -eye.y/ray.y<best.x) { best = vec4f(-eye.y/ray.y,0.0,1.0,0.0); matId = 1.0; }
    var west: vec4f = aisle(eye,ray,scroll);
    if (west.x<best.x) {
        best = west;
        matId = 2.0;
        if (eye.x+west.x*ray.x< -2.508) { matId = 8.0; }
    }
    var surround: vec4f = frameHit(eye,ray,scroll,min(best.x,38.0));
    if (surround.x<best.x) { best = surround; matId = 3.0; }
    if (best.x>=38.0) { return vec4f(0.0); }
    if (BAY==2) { return vec4f(best.yzw,0.0); }
    var sunDir: vec3f = normalize(vec3f(0.826,mix(0.304,0.772,sat(uniforms.sunAngle)),0.873));
    var light: vec3f = shadeCloister(eye+ray*best.x,best.yzw,matId,ray,scroll,sunDir);
    return vec4f(max(light,vec3f(0.0)),-(enter+best.x)*ray.x);
}

fn draw(coord: vec2f) -> vec4f {
    var res: vec2f = max(uniforms.resolution, vec2f(1.0));
    var uv: vec2f = (coord - vec2f(0.5)) * res / min(res.y, res.x * 1.24);
    var t: f32 = fract(uniforms.time) * TAU;
    var zScroll: f32 = fract(fract(uniforms.travel)+0.971) * PERIOD_Z;

    var swayX: f32 = (sat(uniforms.drift) - 0.5) * 0.85 + 0.055 * sin(t);
    var altY: f32 = 1.71 + (sat(uniforms.altitude) - 0.5) * 0.62 + 0.025 * cos(2.0 * t);
    var eye: vec3f = vec3f(-0.61 + swayX, altY, 0.0);
    var lookAt: vec3f = vec3f(5.64 + swayX * 0.25, 2.27 + (sat(uniforms.altitude) - 0.5) * 0.28, 12.0);
    var fwd: vec3f = normalize(lookAt - eye);
    var right: vec3f = normalize(cross(vec3f(0.0, 1.0, 0.0), fwd));
    var up: vec3f = cross(fwd, right);
    var ray: vec3f = normalize(fwd * 0.879 + right * uv.x + up * uv.y);
    var sAng: f32 = mix(0.304, 0.772, sat(uniforms.sunAngle));
    var sunDir: vec3f = normalize(vec3f(0.826, sAng, 0.873));

    // The garden and the stone are each asked at one place below, for a ray
    // from the open air as well as for one from inside the walk.
    var air: vec3f = vec3f(0.0);
    var veil: f32 = 0.0;
    var col: vec3f = vec3f(0.0);
    var dark: vec3f = vec3f(0.042,0.027,0.018);
    var best: vec4f = vec4f(0.0);
    var matId: f32 = 0.0;
    var walk: bool = true;
    var garden: bool = false;
    var gate: vec3f = eye;
    var gateScroll: f32 = zScroll;
    var limit: f32 = 100.0;
    var reach: f32 = 70.0;
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,4.8);
        ray = rigDirection(normalize(fwd*0.879+rigFov()*(right*uv.x+up*uv.y)),right,up,fwd);
        // Rebase the periodic walk on the eye and then on the visible entry.
        // Bay indices, the arches, the orchard, plaster grain and cast
        // shadows use the same phase. The arches need eye.z = 0.
        zScroll = wrapMod(zScroll+eye.z,PERIOD_Z);
        eye.z = 0.0;
        var indoors: bool = eye.y>0.0 && eye.x> -2.2 && eye.x<1.84 && roofGap(eye,zScroll)>0.0;
        if (!indoors) {
            if (eye.y<=0.0) { return vec4f(0.014,0.010,0.007,1.0); }
            // The open air shows the outer masonry, the shafts and the garden,
            // or the walk behind an arch.
            walk = false;
            garden = true;
            gate = eye;
            gateScroll = zScroll;
            reach = 110.0+2.0*eye.y;
            limit = reach;
            var inv: vec2f = (2.0*step(vec2f(0.0),ray.xy)-vec2f(1.0))/max(abs(ray.xy),vec2f(0.0000001));
            var a: vec2f = (vec2f(-2.86,-1.0)-eye.xy)*inv;
            var b: vec2f = (vec2f(2.46,5.31)-eye.xy)*inv;
            var lo: vec2f = min(a,b);
            var hi: vec2f = max(a,b);
            var enter: f32 = max(lo.x,lo.y);
            var leave: f32 = min(hi.x,hi.y);
            var arcade: bool = eye.x>1.84 && eye.x<2.46 && clearance(eye,zScroll)>0.0;
            if (!arcade && enter<=0.0 && leave>0.0) {
                // The eye stands in the masonry. It sees the walk, or the open air.
                var entry: f32 = walkEntry(eye,ray,zScroll);
                if (entry>=0.0) {
                    limit = entry;
                    walk = true;
                    garden = false;
                }
            } else if (!arcade && enter>0.0 && enter<min(leave,reach)) {
                limit = enter;
                var p: vec3f = eye+ray*enter;
                p.z += zScroll;
                if (lo.y>lo.x) { col = outerFace(p,vec3f(0.0,1.0,0.0),vec3f(0.49,0.216,0.101),sunDir); }
                else if (ray.x>0.0) { col = outerFace(p,vec3f(-1.0,0.0,0.0),vec3f(0.62,0.42,0.23),sunDir); }
                else { arcade = true; }
            }
            if (arcade) {
                // Shafts, coping and arches are the same from both sides of x = 2.15.
                var side: f32 = 2.0*step(0.0,ray.x)-1.0;
                var hit: vec4f = colonnade(vec3f(2.15+side*(eye.x-2.15),eye.yz),vec3f(side*ray.x,ray.yz),zScroll,100.0);
                if (hit.x<99.0) {
                    limit = hit.x;
                    best = vec4f(hit.x,side*hit.y,hit.zw);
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
        var maxDist: f32 = 38.0;
        best = vault(eye,ray,zScroll);
        matId = 2.0;
        if (ray.y< -0.0001) {
            var tFloor: f32 = -eye.y/ray.y;
            if (tFloor<best.x) { best = vec4f(tFloor,0.0,1.0,0.0); matId = 1.0; }
        }
        if (ray.x< -0.0001) {
            var west: vec4f = aisle(eye,ray,zScroll);
            // At an open doorway the sill and the walk share one plane.
            var onWalk: bool = matId==1.0 && west.z>0.5 && west.x>best.x-0.0001 && rigChanged();
            if (west.x<best.x && !onWalk) {
                best = west;
                matId = 2.0;
                if (eye.x+west.x*ray.x< -2.508) { matId = 8.0; }
            }
            var surround: vec4f = frameHit(eye,ray,zScroll,min(best.x,maxDist));
            if (surround.x<best.x) { best = surround; matId = 3.0; }
        }
        var outlook: bool = false;
        if (ray.x>0.0001 && eye.x+min(maxDist,best.x)*ray.x>1.84) {
            var east: vec4f = colonnade(eye,ray,zScroll,min(maxDist,best.x));
            if (east.x<best.x) { best = east; matId = 3.0; }
            if (eye.x+min(maxDist,best.x)*ray.x>2.46 && east.x>=99.0) { outlook = true; }
        }
        var deep: f32 = (20.88+1.2*cos(t))/max(0.01,abs(ray.z));
        var nave: vec3f = eye+ray*deep;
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
        var yard: vec4f = cloisterYard(gate,ray,sunDir,gateScroll,limit,reach);
        if (yard.a>0.5) { return vec4f(yard.rgb,1.0); }
        air = yard.rgb;
    }
    if (matId>0.0) {
        var hp: vec3f = eye+ray*best.x;
        col = shadeCloister(hp,best.yzw,matId,ray,zScroll,sunDir);
        if (walk) { col = max(mix(col,dark,smoothstep(8.34,24.0,abs(hp.z))),vec3f(0.0)); }
    }
    return vec4f(mix(col,air,veil),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    if (BAY!=0) { return guide(vec2f(uv.x,1.0-uv.y)); }
    return draw(vec2f(uv.x,1.0-uv.y));
}
