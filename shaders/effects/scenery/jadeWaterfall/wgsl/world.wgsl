// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    cascades: f32,
    emerald: f32,
    sunbeams: f32,
    moss: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;
@group(0) @binding(2) var contactTex: texture_2d<f32>;
@group(0) @binding(3) var mirrorTex: texture_2d<f32>;
@group(0) @binding(4) var stemTex: texture_2d<f32>;
@group(0) @binding(5) var tileTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const BAY_Z: f32 = 6.0;

@group(0) @binding(6) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(7) var<uniform> viewTanHalfFov: f32;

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

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

var<private> moved: bool;
var<private> viewShift: f32;
fn openArc() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var moveBy: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
}
fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// The four corners of a cell at once. Direct3D copies this into every
// place that calls it.
fn hashCorners(x: vec2i, y: vec2i) -> vec4f {
    var h: vec4u = (vec4u(x.xyxy)*1597334677u) ^ (vec4u(y.xxyy)*3812015801u);
    h = (h ^ (h >> vec4u(16u)))*2246822519u;
    h = (h ^ (h >> vec4u(13u)))*3266489917u;
    return vec4f(h ^ (h >> vec4u(16u))) * 2.32830643654e-10;
}
fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var v: vec4f = hashCorners(vec2i(vec2f(i.x,i.x+1.0)),vec2i(vec2f(i.y,i.y+1.0)));
    return mix(mix(v.x,v.y,u.x),mix(v.z,v.w,u.x),u.y);
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    var v: vec4f = hashCorners(vec2i(vec2f(i.x,i.x+1.0)),vec2i(vec2f(y0,y1)));
    return mix(mix(v.x,v.y,u.x),mix(v.z,v.w,u.x),u.y);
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

fn fbm4Clean(st: vec2f) -> f32 {
    var p: vec2f = st;
    var s: f32 = 0.0;
    var a: f32 = 0.5;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(p);
        p = vec2f(0.80 * p.x - 0.60 * p.y, 0.60 * p.x + 0.80 * p.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

fn gorgeCenterX(pzLin: f32) -> f32 {
    var a: f32 = pzLin * (TAU / PERIOD_Z);
    return 0.381 * sin(a) - 0.147 * cos(2.0 * a + 0.5);
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn springZ(id: f32) -> f32 { return 5.971+12.0*id; }
fn springY(id: f32) -> f32 { return 3.13+0.31*id; }
fn springX(id: f32) -> f32 { return -2.817+gorgeCenterX(springZ(id)); }
fn halfLight(delta: vec3f) -> vec3f { return delta*inverseSqrt(max(dot(delta,delta),0.00000001)); }
fn season() -> f32 { return fract(uniforms.time)*TAU; }
fn scroll() -> f32 { return fract(uniforms.travel)*PERIOD_Z; }
fn period(s: f32) -> f32 { return (fract(s/24.0+0.5)-0.5)*24.0; }

fn sun() -> vec3f { return normalize(vec3f(-0.191,0.489,1.0)); }
fn camera() -> vec3f {
    var t: f32 = season();
    var swayX: f32 = (sat(uniforms.drift)-0.5)*1.371+0.117*sin(t);
    return vec3f(gorgeCenterX(scroll())+swayX,1.201+0.061*cos(2.0*t),0.0);
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
}
fn gorgeAxis(v: vec3f) -> vec3f {
    if (!moved) { return v; }
    return rigDirection(v,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn inFilm(v: vec3f) -> vec3f {
    if (!moved) { return v; }
    var q: vec3f = viewMatrix[0].xyz*v.x+viewMatrix[1].xyz*v.y-viewMatrix[2].xyz*v.z;
    return vec3f(q.xy,-q.z);
}

fn viewRay(coord: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var uv: vec2f = (coord-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.25);
    var look: vec3f = vec3f(gorgeCenterX(scroll()+12.0)*0.73,2.31,12.0);
    var forward: vec3f = normalize(look-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),forward));
    var up: vec3f = cross(forward,right);
    if (moved) { uv *= rigFov(); }
    return gorgeAxis(normalize(forward*0.971+right*uv.x+up*uv.y));
}
fn chartSample(addr: vec2f) -> vec4f {
    var addr2: vec2f = vec2f(clamp(addr.x,0.0,1182.999),addr.y);
    var p: vec2i = vec2i(floor(addr2));
    p.y -= 576*i32(floor((f32(p.y)+0.5)/576.0));
    var nextRow: i32 = (p.y+1)%576;
    var a: vec2f = fract(addr2);
    var x0: vec4f = mix(textureLoad(landTex,p,0),textureLoad(landTex,p+vec2i(1,0),0),a.x);
    var x1: vec4f = mix(textureLoad(landTex,vec2i(p.x,nextRow),0),textureLoad(landTex,vec2i(p.x+1,nextRow),0),a.x);
    return mix(x0,x1,a.y);
}
fn bedAt(p: vec2f) -> vec4f { return chartSample(vec2f(144.0,0.0)+24.0*p); }

fn crownLight(rd: vec3f, uv: vec2f, bearing: f32) -> vec3f {
    var t: f32 = season();
    var sb: f32 = 0.58+0.68*uniforms.sunbeams;
    var sunDir: vec3f = sun();
    var hot: f32 = length(rd-sunDir);
    var up: f32 = sat(rd.y);
    var skyWarm: vec3f = vec3f(0.76,0.78,0.56)*sb;
    var skyPale: vec3f = vec3f(0.42,0.64,0.64);
    var sky: vec3f = mix(skyWarm,skyPale,smoothstep(0.12,0.62,up));
    var az: f32 = uv.x;
    var gap: f32 = fbm4Clean(uv*18.71)+0.17*bell(hot*13.31);
    var leaf: f32 = noise2(uv*341.11+vec2f(1.41*sin(t+az),0.77*cos(2.0*t)));
    var cluster: f32 = fbm4Clean(uv*74.391);
    var mask: f32 = smoothstep(0.559,0.717,0.461*gap+0.311*cluster+0.231*leaf);
    var rim: f32 = bell(hot*3.31);
    var c: vec3f = mix(vec3f(0.009,0.019,0.011),vec3f(0.129,0.231,0.051),sq(cluster));
    c += vec3f(0.41,0.451,0.051)*leaf*cluster*rim*sb;
    sky += vec3f(0.891,0.911,0.761)*sb*rim;
    var wood: f32 = 0.0;
    var bloom: f32 = 0.0;
    for (var i: i32 = 0; i < 7; i++) {
        var k: f32 = f32(i);
        var side: f32 = 2.0*f32(i%2)-1.0;
        var u: f32 = bearing*side+0.117+0.231*sin(k*3.73);
        var v: f32 = rd.y-0.48+0.19*cos(11.29*k)-u*(u+0.21);
        var bend: f32 = v+0.031*sin(u*39.0+k*15.37)+0.179*cluster;
        var trunk: f32 = bearing-0.103*(k-3.0)-0.081*(rd.y-0.31)*sin(k*11.19)-0.017*sin(13.1*rd.y+k);
        var branch: f32 = abs(trunk+0.19*(rd.y-0.41)*side)-0.19*(rd.y-0.41);
        var pole: f32 = bell(trunk*(133.0+111.0*up))*(1.0-smoothstep(0.41,0.63,rd.y));
        var fork: f32 = bell(branch*511.71)*smoothstep(0.381,0.491,rd.y);
        wood = max(wood,max(pole,fork));
        var thick: f32 = 0.017*sat(u*1.711)+0.0007;
        wood = max(wood,bell(bend/thick)*smoothstep(-0.013,0.11,u));
        bloom = max(bloom,bell(bend*11.73)*bell(u*7.137));
    }
    c *= 0.39+0.791*cluster+0.531*bloom*leaf;
    c = mix(c,sky,mask);
    c = mix(c,vec3f(0.0191,0.013,0.009),wood);
    c += vec3f(0.141,0.121,0.011)*sq(leaf)*bloom*rim;
    var xy: vec2f = rd.xy-sunDir.xy;
    var spike: f32 = bell((xy.x+0.471*xy.y)*439.0)+bell((xy.y-0.471*xy.x)*419.0);
    var star: f32 = 5.31*bell(hot*119.0)+0.419*spike*bell(hot*17.31);
    var sunVis: f32 = mix(0.119,1.0,mask)*(1.0-0.961*wood);
    c += vec3f(1.37,1.091,0.671)*uniforms.sunbeams*(sunVis*star+0.117*bell(hot*11.0));
    return c;
}
fn canopyLight(rd: vec3f) -> vec3f {
    var az: f32 = atan2(rd.x,max(0.001,rd.z));
    var trees: f32 = az;
    var pole: f32 = 0.0;
    if (viewShift>0.0) {
        pole = smoothstep(0.81915,0.93969,rd.y)*viewShift;
        if (pole<1.0 && dot(rd.xz,rd.xz)>0.0000001) { az = atan2(rd.x,rd.z); }
        trees = az-3.14159265*floor(az/3.14159265+0.5);
    }
    // The trees around, once more across the seam at the back, then those
    // overhead, by one call. Direct3D would write out a loop whose length it knows.
    var c: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<3; i++) {
        var place: vec2f = vec2f(az,rd.y);
        var bearing: f32 = trees;
        var share: f32 = 1.0;
        if (i==0) {
            if (pole>=1.0) { continue; }
        } else if (i==1) {
            if (viewShift==0.0) { break; }
            if (pole>=1.0 || abs(az)<=2.94) { continue; }
            place.x = az-sign(az)*6.28318531;
            share = 0.5*smoothstep(2.94,3.14159265,abs(az));
        } else {
            if (pole<=0.0) { break; }
            place = vec2f(rd.x,rd.z)+vec2f(2.61,1.39);
            bearing = rd.x;
            share = pole;
        }
        c = mix(c,crownLight(rd,place,bearing),share);
    }
    return c;
}

fn shadeRock(p: vec3f, nIn: vec3f, matId: f32, ray: vec3f, zScroll: f32, sunDir: vec3f) -> vec3f {
    // Projected world-space footprint grows down-valley and on grazing faces.
    var depth: f32 = p.z/max(0.0001,ray.z);
    if (moved) {
        var observer: vec3f = station();
        depth = length(p-observer)*rigFov();
    }
    var pixel: f32 = depth/(min(uniforms.resolution.y,1.25*uniforms.resolution.x)*max(0.59,abs(dot(nIn,ray))));
    var coarse: f32 = 1.0/(1.0+sq(21.0*pixel));
    var mid: f32 = 1.0/(1.0+sq(43.0*pixel));
    var pore: f32 = 1.0/(1.0+sq(101.0*pixel));
    var pzLin: f32 = p.z + zScroll;
    var cx: f32 = gorgeCenterX(pzLin);
    var dx: f32 = p.x - cx;
    var ax: f32 = abs(dx);
    var mAmt: f32 = 0.52 + 0.85 * sat(uniforms.moss);
    var sb: f32 = 0.58 + 0.68 * sat(uniforms.sunbeams);

    var tex: f32 = fbm3Z(vec2f((ax - p.y * 0.5) * 1.8, pzLin * 1.5), 36.0);
    var fine: f32 = noise2Z(vec2f(ax * 11.0 + p.y * 8.0, pzLin * 10.0), 240.0);
    var micro: f32 = noise2Z(vec2f(ax * 26.0 - p.y * 22.0, pzLin * 24.0), 576.0);

    fine = mix(0.5,fine,coarse);
    micro = mix(0.5,micro,mid);
    var warpN: f32 = fbm3Z(vec2f(ax * 0.55 + p.y * 0.28, pzLin * 0.5), 12.0);
    var yWarp: f32 = p.y + (warpN - 0.5) * 0.90 + 0.26 * sin(pzLin * (TAU / 12.0) + ax * 0.45);
    var bedW: f32 = sin(yWarp * 2.45 + 0.95 * sin(yWarp * 0.85) + 0.40 * cos(yWarp * 4.8));
    var bedJoint: f32 = 1.0 - smoothstep(0.74, 0.96, abs(bedW)) * (0.48 + 0.52 * fine);
    var vertJoint: f32 = smoothstep(0.08, 0.48, 1.0 - abs(noise2Z(vec2f(p.y * 1.4 + ax * 2.2, pzLin * 2.5), 60.0) * 2.0 - 1.0));
    var blockAO: f32 = mix(0.31, 1.06, bedJoint * mix(0.58, 1.0, vertJoint));

    var wetBand: f32 = 1.0 - smoothstep(-0.15, 0.72, p.y);
    var splashWet: f32 = smoothstep(0.40, 0.80, tex) * (1.0 - smoothstep(0.6, 3.6, p.y)) * 0.56;
    var wetTot: f32 = sat(max(wetBand, splashWet)+0.29*step(3.5,matId));

    var ledgeBump: f32 = cos(yWarp * 2.45 + 0.95 * sin(yWarp * 0.85)) * 0.26;
    var n: vec3f = normalize(nIn + vec3f((fine - 0.5) * 0.42 + (micro - 0.5) * 0.22, (tex - 0.5) * 0.26 + ledgeBump, (fine - 0.5) * 0.42));

    var limeDark: vec3f = vec3f(0.032, 0.030, 0.024);
    var limeWarm: vec3f = vec3f(0.28, 0.235, 0.165);
    var limestone: vec3f = mix(limeDark, limeWarm, sat(tex * 0.46 + fine * 0.34 + micro * 0.20));
    limestone *= blockAO;
    limestone = mix(limestone, limestone * 0.46, wetBand);

    // Thick velvety moss pillows carpeting karst ledges & boulder tops.
    var mossUp: f32 = smoothstep(0.28, 0.74, n.y + (tex - 0.46) * 0.40 + (1.0 - bedJoint) * 0.24)*smoothstep(0.0,0.47,nIn.y);
    var mossHeight: f32 = smoothstep(0.08, 0.36, p.y);
    var mossMask: f32 = sat(mossUp * mossHeight * (0.44 + 0.56 * fine) * sat(uniforms.moss) * 1.32);
    var mossCol: vec3f = mix(vec3f(0.017, 0.041, 0.009), vec3f(0.117, 0.151, 0.021), sat(fine * 0.54 + micro * 0.46)) * mAmt;

    // Arching pinnate fern sprays clinging thickly to cliff crevices.
    var fCellZ: f32 = wrapMod(pzLin, 1.5) - 0.75;
    var fStemY: f32 = fract(p.y * 0.85 + 0.35 * sin(pzLin * (TAU / 6.0))) - 0.5;
    var fArch: f32 = fStemY + 0.32 * sq(fCellZ);
    var fLeaf: f32 = sin(fCellZ * 26.0 - abs(fArch) * 22.0) * 0.5 + 0.5;
    var fernBlade: f32 = exp(-sq(fArch * 4.0)) * smoothstep(0.26, 0.76, fLeaf) * (1.0 - smoothstep(0.34, 0.70, abs(fCellZ)));
    var fernFrond: f32 = sat(fernBlade * 0.82 + smoothstep(0.48, 0.84, noise2Z(vec2f(p.y * 16.0 - ax * 8.0, pzLin * 14.0), 336.0)) * 0.46);
    var fernZone: f32 = smoothstep(0.75, 2.2, p.y) * smoothstep(0.22, 0.64, tex * 0.46 + fernFrond * 0.54) * sat(uniforms.moss);
    var fernCol: vec3f = mix(vec3f(0.011, 0.041, 0.009), vec3f(0.19, 0.36, 0.042), sat(fernBlade * 0.72 + fine * 0.28));

    var albedo: vec3f = mix(limestone, mossCol, mossMask * 0.90);
    albedo = mix(albedo, fernCol, fernZone * 0.86);
    n = normalize(n + vec3f((fernBlade - 0.35) * 0.34, (fernFrond - 0.5) * 0.30, (fLeaf - 0.5) * 0.30) * fernZone);
    blockAO *= (1.0 - fernZone * 0.22 * (1.0 - fernBlade));

    var dap: f32 = fbm3Z(vec2f((ax - p.y * 0.45) * 1.4, pzLin * 1.25), 30.0);
    var sunPatch: f32 = smoothstep(0.30, 0.70, dap);
    // Warm golden morning light grazing the sunlit right canyon wall & mossy ledges.
    var rightSun: f32 = smoothstep(-0.2, 2.4, dx) * smoothstep(0.2, 3.2, p.y);
    var ndl: f32 = sat(dot(n, sunDir));
    var soft: f32 = smoothstep(-0.71,0.29,n.y)*0.043;
    var hVec: vec3f = halfLight(sunDir - ray);
    var specAmt: f32 = 0.42 * (1.0 - mossMask * 0.62);
    var wetSpec: f32 = pow(max(1e-4, sat(dot(n, hVec))), 13.0+23.0*mid) * wetTot * specAmt * (0.17+0.83*mid);
    var wetRim: f32 = pow(max(1e-4, 1.0 - sat(dot(n, -ray))), 3.2) * wetTot * smoothstep(0.15, 0.85, n.y * 0.5 + 0.5) * 0.18;
    var amb: vec3f = mix(vec3f(0.041, 0.051, 0.057), vec3f(0.151, 0.171, 0.197), sat(n.y * 0.5 + 0.5)) * mix(0.52, 1.0, blockAO);
    var sunLit: vec3f = vec3f(1.52, 1.34, 0.78) * (ndl + 0.28 * rightSun * sat(0.4 - n.x)) * (0.141 + 0.871 * sunPatch) * sb * mix(0.50, 1.0, blockAO);
    var chipUV: vec2f = vec2f(p.y,pzLin);
    var chip: f32 = noise2Z(chipUV*vec2f(37.13,41.0),984.0);
    var microGrain: f32 = noise2Z(vec2f(p.y,pzLin)*vec2f(97.17,111.0),2664.0);
    var finePlane: f32 = noise2(p.xy*vec2f(38.71,41.71));
    var coarsePlane: f32 = noise2Z(p.xz*vec2f(17.13,24.0)+vec2f(0.0,zScroll*24.0),576.0);
    chip = mix(chip,finePlane,sq(nIn.z));
    microGrain = mix(microGrain,coarsePlane,sq(nIn.y));
    chip = mix(0.5,chip,mid);
    finePlane = mix(0.5,finePlane,mid);
    coarsePlane = mix(0.5,coarsePlane,coarse);
    microGrain = mix(0.5,microGrain,pore);
    var heel: f32 = smoothstep(0.39,0.74,0.31*chip+0.23*microGrain+0.21*finePlane+0.25*coarsePlane);
    var crevice: f32 = smoothstep(0.041,0.27,abs(2.0*tex-1.0)+0.113*chip);
    var shale: vec3f = albedo*(0.59+0.637*chip+0.517*heel)*(0.491+0.509*crevice);
    var shallows: f32 = sat(1.0-0.31*p.y);
    var polished: f32 = 0.19+0.691*sq(microGrain)+0.411*heel;
    // Damp walls grow in vertical streamers, interrupted by the bedding.
    var tuft: f32 = noise2Z(vec2f(p.y*1.39+0.97*fine,pzLin*11.0+0.63*chip),264.0);
    var beard: f32 = smoothstep(0.432,0.71,0.51*tuft+0.37*tex+0.33*chip-0.079);
    var drape: f32 = sat((beard+0.411*fernZone)*uniforms.moss*1.63)*(1.0-step(3.5,matId))*smoothstep(0.21,2.17,p.y);
    var tuftCol: vec3f = mix(vec3f(0.011,0.029,0.006),vec3f(0.143,0.217,0.033),heel*microGrain);
    shale = mix(shale,tuftCol*(0.41+0.93*fine),drape);
    shale *= 0.53+0.87*microGrain+0.21*heel;
    var grainLight: f32 = wetTot*sat(nIn.y+0.17)*pow(heel,3.67)*0.051;
    var coat: vec3f = vec3f(0.791,0.873,0.921)*((wetSpec+wetRim)*polished+grainLight);
    var lightPatch: f32 = smoothstep(-1.13,2.79,p.x)*smoothstep(0.11,4.0,p.y);
    var gold: f32 = bell((p.x+0.451*p.y-3.731)*0.57)*(0.41+0.59*sunPatch);
    sunLit *= vec3f(0.671,0.801,0.851)+lightPatch*vec3f(1.671,1.251,0.731);
    sunLit += vec3f(1.971,1.461,0.817)*gold*uniforms.sunbeams*sat(n.y-0.231*n.x+0.251);
    var portal: f32 = bell((p.x-3.13+(p.y-2.417)*0.167)*1.69)*bell((p.z-7.41)*0.341);
    sunLit += vec3f(5.19,3.91,1.41)*portal*uniforms.sunbeams*sat(-nIn.x+0.71*n.y+0.291)*(0.39+1.071*sunPatch);
    var terrace: f32 = step(3.5,matId)*smoothstep(0.071,0.671,n.y);
    var rim: f32 = 0.017+0.831*bell((p.y-2.051)*2.41)*bell((p.x-0.57)*0.611)
              +0.57*bell((p.y-3.711)*2.391)*bell((p.x-2.51)*0.831);
    terrace *= rim;
    sunLit += vec3f(1.731,1.491,1.07)*terrace*uniforms.sunbeams*(0.47+heel);
    sunLit *= 0.77+0.47*heel;
    coat += vec3f(0.121,0.137,0.141)*terrace*polished*heel;
    var mantle: f32 = smoothstep(3.211,5.111,p.y)*(1.0-step(3.5,matId));
    var green: vec3f = vec3f(0.081,0.163,0.019)*(0.19+0.791*heel+0.43*chip);
    shale = mix(shale,green,0.93*mantle*uniforms.moss);
    var rear: f32 = step(3.5,matId);
    var cleft: f32 = bell((p.x+1.117)*0.971)*bell((p.y-1.631)*4.711)*rear;
    sunLit += vec3f(1.617,1.171,0.741)*cleft*uniforms.sunbeams*sat(n.y+0.31);
    var bounce: vec3f = vec3f(0.111,0.149,0.121)*bell((p.x+2.971)*0.631)*bell((p.y-1.51)*0.69);
    amb += bounce*(0.71+0.391*heel);
    coat *= (0.37+0.63*coarse)*(1.0-0.61*rear);
    sunLit *= 1.0-0.53*rear*(1.0-rim);
    return shale * (amb+vec3f(soft)+sunLit)+coat+vec3f(0.031,0.033,0.034)*shallows*polished*sat(n.y);
}

fn bankLight(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    var farWall: f32 = step(32.0,-hit.w);
    var d: f32 = -hit.w-32.0*farWall;
    var c: vec3f = shadeRock(eye+d*ray,hit.xyz,1.0+3.0*farWall,ray,(1.0-farWall)*scroll(),sun());
    return vec4f(c,d);
}
// A ballistic arc meets the viewing ray at the root of a quadratic.
// Wet filaments accelerate in world space with the time of flight.
fn chute(eye: vec3f, ray: vec3f, head: vec3f, landing: vec3f, width: f32, depth: f32, bg: vec3f) -> vec3f {
    if (viewShift>0.0 && abs(ray.z)<=0.10) { return bg; }
    var slope: f32 = ray.y/max(0.001,ray.z);
    if (viewShift>0.0) { slope = ray.y/ray.z; }
    var span: vec3f = landing-head;
    var h: f32 = -span.y;
    var b: f32 = slope*span.z*0.5;
    var c: f32 = eye.y+slope*(head.z-eye.z)-head.y;
    var disc: f32 = b*b-h*c;
    if (disc<0.0) { return bg; }
    var u: f32 = (sqrt(disc)-b)/h;
    if (u<0.0 || u>1.0) { return bg; }
    var p: vec3f = head+span*vec3f(u,u*u,u);
    var d: f32 = (p.z-eye.z)/ray.z;
    if (d<=0.0 || d>depth+0.117) { return bg; }
    var t: f32 = fract(uniforms.time);
    var gust: f32 = noise2Z(vec2f(3.91*head.x,u*3.97-3.0*t),3.0);
    var bias: f32 = 0.151*sin(17.13*head.x)*u*u;
    bias += 0.069*(gust-0.5)*u;
    var radius: f32 = width*(1.0+u*u*(0.11+0.47*smoothstep(0.53,1.79,p.x)));
    var crossX: f32 = (eye.x+ray.x*d-p.x+bias)/radius+u*(gust-0.5)*0.267;
    if (abs(crossX)>2.11) { return bg; }
    var bow: f32 = 0.117*sin(4.33*crossX+head.x*2.71)*u*u;
    var driftNoise: f32 = noise2Z(vec2f(3.91*crossX+head.z,u*3.7-5.0*t),5.0);
    crossX += bow+0.43*(driftNoise-0.5)*u;
    var line: f32 = noise2(vec2f(6.71*crossX,head.y*1.731));
    var split: f32 = noise2Z(vec2f(5.411*crossX+driftNoise,11.7*u-37.0*t),37.0);
    var jitter: f32 = 0.31*line+0.39*driftNoise+0.30*split;
    var scrollY: f32 = u*sqrt(h);
    var band: f32 = noise2Z(vec2f(4.391*crossX+head.z,scrollY*2.17-13.0*t),13.0);
    var silk: f32 = noise2Z(vec2f(16.31*crossX+1.13*band,scrollY*4.91-29.0*t),29.0);
    var beads: f32 = noise2Z(vec2f(31.13*crossX+1.41*silk,scrollY*15.7-92.0*t),92.0);
    var surges: f32 = noise2Z(vec2f(9.1*crossX,scrollY*6.31-41.0*t),41.0);
    var density: f32 = width*min(uniforms.resolution.y,uniforms.resolution.x*1.25)/max(1.0,d);
    beads = mix(0.5,beads,smoothstep(7.0,37.0,density));
    silk = mix(0.5,silk,smoothstep(3.0,23.0,density));
    var flow: f32 = 0.31*band+0.439*silk+0.251*beads;
    var flare: f32 = 0.13+0.377*smoothstep(0.411,1.39,p.x);
    var spread: f32 = width*(0.531+flare*u+0.231*band);
    var center: f32 = bell(crossX*width/(spread*(0.81+0.51*band)));
    flow += 0.37*(surges-0.5)+0.137*(split-0.5);
    var broken: f32 = smoothstep(0.237,0.791,0.47*surges+0.331*silk+0.199*split);
    var alpha: f32 = (0.191+0.721*uniforms.cascades)*center*(0.44+0.617*jitter+0.37*flow);
    alpha *= 0.23+0.59*broken+0.57*smoothstep(0.191,0.81,jitter);
    alpha *= smoothstep(0.0,0.083,u)*(1.0-smoothstep(0.891,1.0,u));
    alpha *= 1.0-smoothstep(1.31,1.77,abs(crossX));
    if (viewShift>0.0) { alpha *= smoothstep(0.10,0.25,abs(ray.z)); }
    var wet: f32 = smoothstep(0.291,0.719,0.29*jitter+0.71*flow);
    var white: vec3f = mix(vec3f(0.153,0.219,0.237),vec3f(1.171,1.291,1.337),wet);
    var light: f32 = 0.193+0.513*uniforms.sunbeams+0.27*bell((u-0.923+0.081*(line-0.5))*6.91)*(0.31+0.77*flow);
    return mix(bg,white*light,sat(alpha*(0.317+0.767*wet))*smoothstep(-0.117,0.041,depth-d));
}
// The spray occupies the volume from impact point to lip. Integrate
// a Gaussian chord clipped against the first solid, with no near-plane cut.
fn mistCloud(eye: vec3f, ray: vec3f, p: vec3f, size: vec3f, depth: f32, bg: vec3f) -> vec3f {
    var v: vec3f = ray/size;
    var delta: vec3f = (p-eye)/size;
    var t: f32 = dot(v,delta)/dot(v,v);
    var q: vec3f = t*v-delta;
    var a: f32 = dot(q,q);
    if (a>6.0 || t<0.0) { return bg; }
    var visibility: f32 = smoothstep(-0.83,0.731,(depth-t)*length(v));
    var plane: vec2f = vec2f(q.x-0.71*q.z,q.y);
    var gust: f32 = noise2Z(plane*vec2f(4.33,3.7)+vec2f(3.71*p.x,-4.0*fract(uniforms.time)),4.0);
    var plume: f32 = noise2Z(plane*vec2f(9.3,11.7)+vec2f(1.91*gust,-13.0*fract(uniforms.time)),13.0);
    var jets: f32 = smoothstep(0.17,0.73,0.51*gust+0.49*plume);
    var a1: f32 = visibility*exp(-a)*(0.39+0.831*jets)*(0.191+0.451*uniforms.mist+0.219*uniforms.cascades);
    var c: vec3f = vec3f(0.713,0.797,0.811)*(0.571+0.91*uniforms.sunbeams+0.31*jets);
    return mix(bg,c,sat(a1));
}

// Lip and width of each fall, and where it lands.
const FALL_LIP = array<vec4f,9>(
    vec4f(-0.251,6.81,16.97,0.411),
    vec4f(-1.137,1.69,11.49,0.419),
    vec4f(-1.23,1.701,11.611,0.139),
    vec4f(2.837,7.319,16.551,0.237),
    vec4f(2.451,5.077,14.53,0.291),
    vec4f(1.711,3.811,12.93,0.233),
    vec4f(1.419,2.251,11.671,0.423),
    vec4f(1.09,2.223,11.691,0.131),
    vec4f(1.79,2.137,11.731,0.091)
);
const FALL_POOL = array<vec3f,9>(
    vec3f(-1.131,1.59,12.43),
    vec3f(-0.611,-0.091,10.671),
    vec3f(-0.851,-0.131,10.667),
    vec3f(2.41,4.91,14.831),
    vec3f(1.86,3.63,13.137),
    vec3f(1.311,1.991,11.817),
    vec3f(1.37,-0.139,11.159),
    vec3f(0.59,-0.119,10.931),
    vec3f(1.983,-0.109,11.211)
);
// The clouds of spray, and their size.
const SPRAY_AT = array<vec3f,5>(
    vec3f(1.37,2.161,11.73),
    vec3f(-1.041,1.673,11.87),
    vec3f(-0.627,0.137,10.73),
    vec3f(1.169,0.077,11.169),
    vec3f(1.91,3.691,13.31)
);
const SPRAY_SIZE = array<vec3f,5>(
    vec3f(0.317,0.277,0.37),
    vec3f(0.71,0.179,1.29),
    vec3f(0.93,0.319,0.79),
    vec3f(0.461,0.287,0.571),
    vec3f(0.291,0.27,0.39)
);
fn cataracts(eye: vec3f, ray: vec3f, depth: f32, bg: vec3f) -> vec3f {
    if (viewShift>0.0) {
        // Test the entire spray volume before intersecting individual sheets.
        var invRay: vec3f = (step(vec3f(0.0),ray)*2.0-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
        var a: vec3f = (vec3f(-2.04,-0.43,10.17)-eye)*invRay;
        var b: vec3f = (vec3f(3.67,7.61,17.28)-eye)*invRay;
        var nearT: vec3f = min(a,b);
        var farT: vec3f = max(a,b);
        if (max(0.0,max(nearT.x,max(nearT.y,nearT.z)))>min(depth+0.38,min(farT.x,min(farT.y,farT.z)))) { return bg; }
    } else if (ray.z<0.65 || depth*ray.z<8.81 || abs(ray.x)>0.61) { return bg; }
    var c: vec3f = bg;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<9; i++) { c = chute(eye,ray,FALL_LIP[i].xyz,FALL_POOL[i],FALL_LIP[i].w,depth,c); }
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<5; i++) { c = mistCloud(eye,ray,SPRAY_AT[i],SPRAY_SIZE[i],depth,c); }
    return c;
}
fn ribbons(eye: vec3f, ray: vec3f, depth: f32, bg: vec3f) -> vec3f {
    if (viewShift==0.0 && (ray.x>0.0 || depth<1.37)) { return bg; }
    var c: vec3f = bg;
    for (var j: i32 = 0; j<2; j++) {
        var z: f32 = springZ(f32(j));
        var dz: f32 = 24.0*fract((z-scroll()+1.11)/24.0)-1.11;
        var rangeToSpring: f32 = dz;
        var weight: f32 = 1.0;
        var facing: vec2f = vec2f(0.0,1.0);
        if (viewShift>0.0) {
            var oldZ: f32 = dz;
            dz = eye.z+period(z-scroll()-eye.z);
            var bank: vec2f = vec2f(springX(f32(j))+0.25,dz)-eye.xz;
            var distanceToBank: f32 = max(0.0001,length(bank));
            facing = mix(facing,bank/distanceToBank,viewShift);
            var norm: f32 = length(facing);
            if (norm<0.0001) { continue; }
            facing /= norm;
            rangeToSpring = mix(oldZ,distanceToBank,viewShift);
            // Repeated springs change period at the opposite reach.
            weight = 1.0-smoothstep(10.17,11.95,abs(dz-eye.z));
            if (abs(oldZ-dz)>12.0) { weight *= viewShift; }
        }
        if (rangeToSpring<0.03 || rangeToSpring>15.51) { continue; }
        var start: f32 = springY(f32(j));
        var d: f32 = 0.0;
        if (viewShift>0.0) {
            var denom: f32 = dot(ray.xz,facing);
            if (abs(denom)<0.0001) { continue; }
            d = dot(vec2f(springX(f32(j))+0.25,dz)-eye.xz,facing)/denom;
            if (d<=0.0) { continue; }
        } else { d = dz/ray.z; }
        var y: f32 = eye.y+ray.y*d;
        var plume: f32 = smoothstep(1.71,3.51,rangeToSpring)*(1.0-smoothstep(12.0,15.51,rangeToSpring));
        if (viewShift>0.0) { plume = mix(plume,weight*smoothstep(0.03,0.41,rangeToSpring),viewShift); }
        var spray: vec3f = mistCloud(eye,ray,vec3f(springX(f32(j))+0.51,0.07,dz),vec3f(0.449,0.171,0.417),depth,c);
        c = mix(c,spray,plume);
        if (y< -0.09 || y>start || depth<d-0.09) { continue; }
        var u: f32 = sqrt(max(0.0,1.0-y/start));
        var x: f32 = springX(f32(j))+0.51*u;
        var wind: f32 = 0.03*sin(13.0*u+0.67*sin(season()))*u;
        var wx: f32 = (eye.x+d*ray.x-x+wind)*2.681;
        if (viewShift>0.0) {
            var offset: vec2f = eye.xz+d*ray.xz-vec2f(x,dz);
            wx = (dot(offset,vec2f(facing.y,-facing.x))+wind)*2.681;
        }
        if (abs(wx)>1.5) { continue; }
        var t: f32 = fract(uniforms.time);
        var fx: f32 = noise2Z(vec2f(21.117*wx,11.73*u-23.0*t),23.0);
        var drip: f32 = noise2Z(vec2f(51.13*wx+fx,31.73*u-62.0*t),62.0);
        var opacity: f32 = smoothstep(0.39,0.797,0.411*fx+0.37*drip+0.219*noise2(vec2f(wx*4.31,z)));
        var fade: f32 = plume*(1.0-smoothstep(8.0,10.17,rangeToSpring))*smoothstep(0.0,0.11,u)*(1.0-smoothstep(0.94,1.0,u));
        var hue: vec3f = mix(vec3f(0.171,0.189,0.231),vec3f(0.691,0.791,0.831),drip);
        c = mix(c,hue,opacity*bell(1.61*wx)*fade*uniforms.cascades*0.81*smoothstep(-0.091,0.19,depth-d));
    }
    return c;
}
// Blend the three orthogonal cuts of the stone across sloping faces.
// A broken rind collects moisture below the porous, tufted cap.
fn mineral(p: vec3f, weights: vec3f, f: f32) -> f32 {
    var q: vec3f = p*f;
    var slices: vec3f = vec3f(noise2Z(q.yz+vec2f(13.0,5.0),24.0*f),
                       noise2Z(q.xz,24.0*f),noise2(q.xy+vec2f(3.0,71.0)));
    return dot(weights,slices);
}
fn granite(p: vec3f, normalIn: vec3f, ray: vec3f) -> vec3f {
    var w: vec3f = normalIn*normalIn;
    var q: vec3f = p+vec3f(0.0,0.0,scroll());
    var face: f32 = mineral(q,w,5.0);
    var crust: f32 = mineral(q,w,17.0);
    var chip: f32 = mineral(q,w,43.0);
    var grit: f32 = mineral(q,w,131.0);
    var fp: f32 = p.z/(max(0.001,ray.z)*min(uniforms.resolution.y,uniforms.resolution.x*1.25)*max(0.691,abs(dot(normalIn,ray))));
    if (moved) {
        fp = length(p-station())*rigFov()/(min(uniforms.resolution.y,uniforms.resolution.x*1.25)*max(0.691,abs(dot(normalIn,ray))));
    }
    var detail: f32 = 1.0/(1.0+sq(78.0*fp));
    var mid: f32 = 1.0/(1.0+sq(31.0*fp));
    grit = mix(0.5,grit,detail);
    chip = mix(0.5,chip,mid);
    var lichen: f32 = smoothstep(0.491,0.721,0.471*face+0.341*crust+0.241*grit);
    var seam: f32 = abs(0.691*face+0.221*crust+0.088*chip-0.391);
    var fissure: f32 = bell(seam*46.0)*mid;
    var flakes: f32 = smoothstep(0.621,0.891,0.73*grit+0.27*chip);
    var wet: f32 = 1.0-smoothstep(0.057,0.41,p.y+0.141*(face-0.5));
    var pad: f32 = smoothstep(0.413,0.791,normalIn.y+0.361*(chip-0.5)+0.41*(face-0.5));
    var velvet: f32 = sat(1.41*uniforms.moss*(0.23*lichen+pad)*smoothstep(0.033,0.181,p.y));
    var rough: f32 = sat(0.891-0.37*wet+0.311*velvet+0.37*(crust-0.5));
    var grain: vec3f = vec3f(grit+0.63*crust-0.815,chip-0.5,0.61*face-grit+0.195);
    var n: vec3f = normalize(normalIn+grain*(0.21+0.41*rough));
    var speck: vec3f = mix(vec3f(0.016,0.021,0.023),vec3f(0.277,0.221,0.139),face*crust);
    speck += vec3f(0.171,0.169,0.143)*flakes;
    var cushion: vec3f = mix(vec3f(0.009,0.031,0.011),vec3f(0.127,0.179,0.031),lichen*chip+0.19*grit);
    var body: vec3f = mix(speck*(1.0-0.731*wet),cushion,velvet)*(0.47+0.89*chip+0.231*grit);
    var s: vec3f = sun();
    var ndl: f32 = sat(dot(n,s));
    var sky: f32 = smoothstep(-0.53,0.913,n.y);
    var shade: f32 = 0.21+0.61*noise2Z(vec2f(p.x*1.119,q.z*1.25),30.0);
    var light: vec3f = vec3f(0.257,0.319,0.371)*(0.41+sky)+vec3f(1.371,1.139,0.817)*uniforms.sunbeams*shade*ndl;
    var refl: vec3f = reflect(ray,n);
    var sheen: f32 = smoothstep(-0.11,0.59,refl.y)*smoothstep(-0.21,0.81,n.y);
    var fresnel: f32 = 0.031+0.391*pow(1.0-sat(dot(-ray,n)),5.0);
    var glint: f32 = pow(sat(dot(refl,s)),87.0-73.0*rough)*uniforms.sunbeams;
    var film: vec3f = vec3f(0.537,0.639,0.731)*(0.41*sheen+0.097*flakes)*fresnel+vec3f(1.27,1.21,1.11)*glint*(0.19+0.81*detail);
    var cover: f32 = (0.57+0.891*wet)*(1.0-0.67*velvet)*(0.37+1.07*grit);
    return (body*light+film*cover)*(1.0-0.711*fissure)*(0.691+0.31*smoothstep(0.0,0.083,p.y));
}
// Tiny rounded cobbles are resolved through the slope of the water
// surface. Every stone has its own crown, contact ring and mineral color.
fn shingle(p: vec2f) -> vec3f {
    var q: vec2f = p*vec2f(6.271,7.0);
    q.x += 0.37*sin(2.11*p.x+TAU*p.y/6.0);
    var base: vec2f = floor(q);
    var nearD: f32 = 19.0;
    var point: vec2f = vec2f(0.0);
    var id: f32 = 0.0;
    for (var k: i32 = 0; k < 9; k++) {
        var offset: vec2f = vec2f(f32(k%3),f32(k/3))-vec2f(1.0);
        var cell: vec2f = base+offset;
        cell.y = wrapMod(cell.y,168.0);
        var seed: f32 = hashCell(vec2i(cell));
        var delta: vec2f = fract(q)-offset-vec2f(0.231)-0.538*vec2f(seed,hashCell(vec2i(cell+vec2f(13.0,19.0))));
        var r: f32 = dot(delta,delta)/(0.63+0.491*seed);
        if (r<nearD) {
            nearD = r;
            point = delta;
            id = seed;
        }
    }
    var lift: f32 = sqrt(sat(1.0-4.37*nearD));
    var n: vec3f = normalize(vec3f(1.77*point.x,lift,1.77*point.y)+vec3f(0.0001));
    var grit: f32 = noise2Z(p*vec2f(41.0,46.0),1104.0);
    var pebble: vec3f = mix(vec3f(0.027,0.043,0.033),vec3f(0.221,0.161,0.097),id*id);
    var chlorite: f32 = smoothstep(0.471,0.717,noise2Z(p*vec2f(1.131,2.0),48.0));
    pebble = mix(pebble,vec3f(0.041,0.063,0.033),chlorite*0.67);
    return pebble*(0.109+lift*sat(dot(n,sun())))*(0.49+1.19*grit);
}
fn jade(uv: vec2f, p: vec3f, ray: vec3f, nIn: vec3f, water: vec4f) -> vec3f {
    var t: f32 = season();
    var point: vec2f = vec2f(p.x,p.z+scroll());
    var drop: vec2f = p.xz-vec2f(-0.51,10.97);
    var r: f32 = length(drop);
    var plungeWave: f32 = sin(r*22.0-t*7.0)*bell(r*0.471)*uniforms.cascades;
    var travelUV: vec2f = point+vec2f(0.0,6.0*fract(uniforms.time));
    var a: f32 = noise2Z(travelUV*vec2f(13.131,23.0),138.0);
    var b: f32 = noise2Z(travelUV*vec2f(51.117,71.0),426.0);
    var ripple: vec2f = (a-0.5)*vec2f(0.139,0.071)+(b-0.5)*vec2f(-0.093,0.141);
    ripple += 0.119*plungeWave*drop/max(r,0.031);
    var n: vec3f = normalize(mix(vec3f(0.0,1.0,0.0),nIn,0.471)+vec3f(ripple.x,0.0,ripple.y));
    var into: vec3f = refract(ray,n,0.752);
    var h: f32 = max(0.0,water.w);
    var d: f32 = h/max(0.431,-into.y);
    var st: vec2f = point+d*into.xz;
    var trueDepth: f32 = max(0.0,p.y-bedAt(st).y);
    d = mix(d,trueDepth/max(0.431,-into.y),0.671);
    st = point+d*into.xz;
    var shore: f32 = sat(smoothstep(0.041,0.311,h)+0.79*smoothstep(3.7,7.0,p.z));
    var trans: f32 = exp(-d*1.491)*(1.0-smoothstep(3.971,8.111,p.z));
    var base: vec3f = mix(vec3f(0.019,0.053,0.053),vec3f(0.0067,0.071,0.054),uniforms.emerald);
    base += vec3f(0.019,0.341,0.173)*bell((p.z-8.1)*0.351)*bell((p.x-1.491)*0.717)*uniforms.emerald*uniforms.sunbeams;
    var sunFleck: f32 = noise2Z(st*vec2f(6.71,7.0),168.0);
    // Brighten converging columns of the refracted sun path using the
    // local area change of a wave patch at the depth of the riverbed.
    var entry: vec2f = st+0.571*d*sun().xz;
    var stepX: vec2f = vec2f(0.047,0.0);
    var stepZ: vec2f = stepX.yx;
    var h0: f32 = bedAt(entry).z;
    var dx: f32 = bedAt(entry+stepX).z+bedAt(entry-stepX).z-2.0*h0;
    var dz: f32 = bedAt(entry+stepZ).z+bedAt(entry-stepZ).z-2.0*h0;
    var hxy: f32 = bedAt(entry+stepX+stepZ).z+bedAt(entry-stepX-stepZ).z-2.0*h0;
    var focal: f32 = 117.0*min(0.67,d);
    var area: f32 = (1.0+dx*focal)*(1.0+dz*focal)-sq((hxy-dx-dz)*0.5*focal);
    var caustic: f32 = sat(0.253/(0.191+abs(area)));
    var bed: vec3f = shingle(st)*(0.931+1.671*caustic*uniforms.sunbeams);
    var waterBody: vec3f = mix(base*(0.39+0.61*shore),bed+vec3f(0.004,0.019,0.011),trans);
    var dim: vec2f = vec2f(textureDimensions(mirrorTex,0));
    var offset: vec2f = vec2f(n.x-0.33*n.z,-n.z)*vec2f(0.141,0.177);
    if (moved) {
        var wave: vec3f = inFilm(vec3f(n.x,0.0,n.z));
        offset = mix(offset,vec2f(wave.x-0.33*wave.z,-wave.z+wave.y)*vec2f(0.141,0.177),viewShift);
    }
    var v: vec2f = clamp((uv+offset)*dim-vec2f(0.5),vec2f(0.0),dim-vec2f(1.01));
    var i: vec2i = vec2i(v);
    var f: vec2f = fract(v);
    var reflCol: vec3f = mix(mix(textureLoad(mirrorTex,i,0).rgb,textureLoad(mirrorTex,i+vec2i(1,0),0).rgb,f.x),
                       mix(textureLoad(mirrorTex,i+vec2i(0,1),0).rgb,textureLoad(mirrorTex,i+vec2i(1),0).rgb,f.x),f.y);
    var fres: f32 = mix(0.069,0.817,pow(max(0.0001,1.0-sat(dot(n,-ray))),3.91));
    var col: vec3f = mix(waterBody,reflCol*vec3f(0.741,0.841,0.719),fres);
    var hVec: vec3f = halfLight(sun()-ray);
    var glint: f32 = (0.027+0.163*sunFleck)*pow(max(0.0001,sat(dot(n,hVec))),127.0)*uniforms.sunbeams;
    col += vec3f(1.43,1.211,0.91)*glint;
    var landing: f32 = bell((p.x-2.231-0.71*n.x)*2.91)*bell((p.z-7.49)*0.397);
    var bounce: f32 = smoothstep(-0.39,0.37,n.z*2.77-0.59*n.x)*uniforms.sunbeams;
    col += vec3f(0.39,0.291,0.091)*landing*bounce*(0.49+1.13*sunFleck);
    var foamLace: f32 = smoothstep(0.427,0.847,0.53*a+0.471*b);
    var riffle: f32 = smoothstep(0.71,0.94,0.5+0.5*sin(p.x*9.11+5.0*a-3.0*t));
    var wash: f32 = bell((p.z-11.0)*2.7)*bell((p.x-0.31)*0.841)*uniforms.cascades;
    var foam: f32 = sat(0.371*riffle*bell(h*3.71)+wash+0.611*bell(h*19.1)+0.47*sat(plungeWave));
    var curl: vec2f = vec2f(0.041*sin(49.0*h+4.0*t),0.17+0.11*a);
    var above: f32 = bedAt(point+curl).y;
    var trace: f32 = smoothstep(-0.031,0.121,above)*bell(h*3.7);
    foam += 0.891*trace*sq(0.5+0.5*sin(61.0*h+6.0*t+7.31*b));
    foam = sat(foam);
    return mix(col,vec3f(0.69,0.761,0.779),foam*smoothstep(0.031,0.84,foamLace));
}
// Integrate a broken canopy aperture along the visible segment. A
// common sun axis controls the rock lighting, mist and specular path.
fn veil(eye: vec3f, ray: vec3f, color: vec3f, depth: f32) -> vec3f {
    var s: vec3f = sun();
    var end: f32 = min(19.0,depth);
    var glow: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<10; i++) {
        var d: f32 = end*(f32(i)+0.5)/10.0;
        var p: vec3f = eye+ray*d;
        var uv: vec2f = p.xz+s.xz*(6.91-p.y)/s.y;
        var shaft: f32 = bell((uv.x+1.97)*1.041)*bell((uv.y-16.51)*0.139);
        shaft += 0.693*bell((uv.x-0.191)*1.471)*bell((uv.y-19.71)*0.31);
        var shade: f32 = noise2(uv*vec2f(4.27,0.31)+vec2f(0.169*sin(season()),0.0));
        var veilA: f32 = smoothstep(0.37,0.791,shade);
        var light: f32 = 0.171+0.841*veilA;
        var wisps: f32 = bell((p.z-11.13)*0.57)*bell((p.y-0.431)*0.89)*bell(p.x*0.71);
        glow += vec3f(1.15,0.971,0.67)*shaft*light*(0.023+0.033*uniforms.mist);
        glow += vec3f(0.223,0.239,0.199)*wisps*uniforms.cascades*uniforms.mist;
    }
    var aerial: f32 = (0.0041+0.0141*uniforms.mist)*smoothstep(3.31,18.0,depth);
    return mix(color,vec3f(0.451,0.571,0.487),aerial)+glow*uniforms.sunbeams*end*0.063*smoothstep(1.31,8.41,depth);
}
fn thicket(direction: vec3f, back: vec4f) -> vec4f {
    var ray: vec3f = inFilm(direction);
    var sunlight: vec3f = inFilm(sun());
    var dir: vec2f = ray.xy/(abs(ray.xy)+vec2f(ray.z));
    var cell: vec2i = clamp(vec2i(floor((vec2f(1.0)+dir)*vec2f(28.0,21.0))),vec2i(0),vec2i(55,41));
    var nearest: f32 = min(back.w,22.0);
    var shade: f32 = 0.0;
    var vein: f32 = 0.0;
    var color: f32 = 0.0;
    var broad: f32 = 0.0;
    var gloss: f32 = 0.0;
    var visible: f32 = 0.0;
    for (var page: i32 = 0; page<16; page++) {
        var mask: vec4f = textureLoad(tileTex,cell+vec2i(56*page,0),0);
        if (dot(mask,vec4f(1.0))<0.5) { continue; }
        for (var lane: i32 = 0; lane<4; lane++) {
            var bits: u32 = u32(mask[lane]);
            for (var j: i32 = 0; j < 24; j++) {
                if (bits==0u) { break; }
                var k: i32 = page*96+24*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var start: vec4f = textureLoad(stemTex,vec2i(k,0),0);
                var end: vec3f = textureLoad(stemTex,vec2i(k,1),0).xyz;
                var upstream: bool = k>=1152 && k<1344;
                if (start.z<=0.05 || (!upstream && start.z>=18.0) || min(start.z,end.z)-start.w>nearest*ray.z) { continue; }
                var axis: vec3f = end-start.xyz;
                var frame: vec4f = textureLoad(stemTex,vec2i(k,2),0);
                var across: vec3f = frame.xyz;
                var inv: f32 = frame.w;
                var lengthwise: vec3f = inv*axis;
                var n: vec3f = cross(lengthwise,across);
                var facing: f32 = dot(n,ray);
                if (abs(facing)<0.0001) { continue; }
                var d: f32 = dot(start.xyz,n)/facing;
                if (d<0.01 || d>=nearest) { continue; }
                var rel: vec3f = (ray*d-start.xyz)*inv;
                var ax: f32 = dot(rel,lengthwise);
                if (ax<0.0 || ax>1.0) { continue; }
                var s: f32 = 4.0*ax*(1.0-ax);
                var curl: f32 = 0.139+0.037*sin(f32(k));
                var vine: bool = (k%6==5 && gorgeAxis(start.xyz).y+station().y>1.79);
                var arc: f32 = curl*s;
                if (vine) { arc = 0.081*sin(11.0*ax+0.611*sin(season()))*s; }
                var side: f32 = dot(rel,across)-arc;
                var q: f32 = abs(side);
                var shape: f32 = hashCell(vec2i(vec2f(f32(k/6),13.0)))+0.089*f32(k%6);
                var span: f32 = (0.107+0.031*sat(shape))*sqrt(s)*(1.0-0.37*ax);
                if (q>span) { continue; }
                var leaflet: f32 = ax*(11.0+7.0*fract(0.311*f32(k)))-q*(4.71+5.51*ax)+0.39*step(0.0,side);
                var leaf: f32 = 2.0*abs(fract(leaflet)-0.5);
                var spine: f32 = bell(213.0*q);
                var blade: f32 = 0.0;
                if (vine) {
                    var offset: f32 = fract(6.0*ax-0.51*step(0.0,side));
                    var bud: f32 = abs(offset-0.57-1.73*q);
                    var mid: f32 = (0.071+0.021*shape)*sq(sin(3.14159*offset));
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
                color = hashCell(vec2i(vec2f(f32(k),137.0)));
                var edge: f32 = q/max(0.0001,span);
                var foldLight: f32 = 0.41+0.711*leaf+0.33*step(0.0,side);
                var pin: f32 = abs(dot(n+0.337*across*(2.0*step(0.0,side)-1.0),halfLight(sunlight-ray)));
                gloss = pow(sat(pin),19.0)*foldLight*(1.0-edge);
                shade = (0.19+0.73*foldLight)*sat(0.11+0.31*ax+0.43*abs(dot(n,sunlight))+0.37*leaf)*smoothstep(0.0,0.441,ax);
                visible = smoothstep(0.05,0.37,start.z)*(1.0-smoothstep(14.0,18.0,start.z));
                if (upstream) { visible = 1.0; }
            }
        }
    }
    if (visible<=0.0) { return back; }
    var rim: f32 = bell(length(direction-sun())*4.131);
    var sideLight: f32 = smoothstep(-0.781,0.61,direction.x);
    var lime: vec3f = mix(vec3f(0.009,0.043,0.021),vec3f(0.071,0.139,0.041),color);
    var c: vec3f = lime*sq(shade)*(0.43+1.31*sideLight+5.77*rim)*uniforms.sunbeams;
    c += vec3f(0.047,0.093,0.027)*vein*(0.31+0.91*shade);
    c += vec3f(0.021,0.047,0.006)*broad*(0.11+shade);
    c *= vec3f(1.0)+vec3f(0.61,0.31,0.017)*sideLight*uniforms.sunbeams;
    c += vec3f(0.111,0.149,0.051)*gloss*(0.37+1.131*sideLight);
    return mix(back,vec4f(c,nearest),visible);
}
fn inRock(eye: vec3f) -> bool {
    if (eye.y< -0.66) { return true; }
    var rolledZ: f32 = eye.z+scroll();
    if (eye.y<0.83 && abs(eye.x)<5.95 && eye.y<bedAt(vec2f(eye.x,rolledZ)).x) { return true; }
    if (eye.y<9.31 && abs(eye.x)>1.651) {
        var face: f32 = 312.0+248.0*step(0.0,eye.x);
        var cliff: f32 = chartSample(vec2f(face,0.0)+vec2f(eye.y,rolledZ)*24.0).x;
        if (-abs(eye.x)<cliff) { return true; }
    }
    if (eye.z>9.917 && eye.y<11.3 && abs(eye.x)<7.98) {
        var shelf: f32 = chartSample(vec2f(984.0,16.0)+eye.xy*24.0).x;
        if (-eye.z<shelf) { return true; }
    }
    return false;
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = openArc();
    var eye: vec3f = station();
    if (moved && inRock(eye)) { return vec4f(0.0007,0.0013,0.0009,0.0); }
    var ray: vec3f = viewRay(uv);
    var size: vec2i = vec2i(textureDimensions(contactTex,0));
    var ground: vec4f = textureLoad(contactTex,min(vec2i(uv*vec2f(size)),size-vec2i(1)),0);
    var depth: f32 = ground.w;
    var c: vec3f = vec3f(0.0);
    // How much of the open canopy shows: all of it, or the far fade.
    var open: f32 = 0.0;
    if (depth>=31.0) {
        depth = 31.0;
        open = 1.0;
    } else if (depth<0.0) {
        var bank: vec4f = bankLight(eye,ray,ground);
        c = bank.rgb;
        depth = bank.w;
    } else {
        var p: vec3f = eye+ray*depth;
        var soil: vec4f = bedAt(vec2f(p.x,p.z+scroll()));
        if (soil.w>0.0) { c = jade(uv,p,ray,ground.xyz,soil); }
        else { c = granite(p,ground.xyz,ray); }
        if (viewShift>0.0 && depth>16.0) { open = smoothstep(16.0,23.71,depth)*viewShift; }
    }
    if (open>0.0) { c = mix(c,canopyLight(ray),open); }
    c = cataracts(eye,ray,depth,c);
    c = ribbons(eye,ray,depth,c);
    var ferns: vec4f = thicket(ray,vec4f(c,depth));
    depth = ferns.w;
    c = veil(eye,ray,ferns.rgb,depth);
    return vec4f(max(c,vec3f(0.0)),depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
