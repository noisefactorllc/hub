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
@group(0) @binding(1) var quadTex: texture_2d<f32>;
@group(0) @binding(2) var peakTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const BAY_Z: f32 = 6.0;

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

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
// Parametrize each chart as (u, v, elevation). Stride whole empty tiles,
// then solve the quadratic against the bilinear patch over each crossed cell.
fn intersectChart(o: vec3f, dir: vec3f, start: vec2f, range: vec2f, gate: f32, cap: f32) -> vec4f {
    var d: f32 = max(gate,0.017);
    var inv: vec2f = vec2f(1.0)/max(abs(dir.xy),vec2f(0.000001));
    var edges: vec2f = step(vec2f(0.0),dir.xy);
    var v: vec2f = dir.xy*24.0;
    for (var k: i32 = 0; k<1024; k++) {
        if (d>=cap) { break; }
        var pos: vec3f = o+d*dir;
        var uv: vec2f = pos.xy*24.0+start;
        // Negative rays own the cell just below an exact lattice boundary.
        var lower: vec2f = mix(ceil(uv)-vec2f(1.0),floor(uv),edges);
        if (lower.x<range.x || lower.x>=range.y) { break; }
        var cell: vec2i = vec2i(lower);
        cell.y -= 576*i32(floor((lower.y+0.5)/576.0));
        var high: f32 = textureLoad(peakTex,cell/8,0).x;
        var tileSpan: vec2f = abs(floor(lower*0.125)+edges-uv*0.125)*inv;
        var skip: f32 = min(tileSpan.x,tileSpan.y)/3.0;
        if (min(pos.z,pos.z+skip*dir.z)>high) {
            d += skip+0.000004;
            continue;
        }
        var a: vec2f = uv-lower;
        var nextCell: vec2f = abs(edges-a)*inv;
        var span: f32 = min(nextCell.x,nextCell.y)/24.0;
        var h: vec4f = textureLoad(quadTex,cell,0);
        var bend: f32 = h.w-h.z-h.y+h.x;
        var grad: vec2f = vec2f(h.y-h.x,h.z-h.x);
        var c: f32 = pos.z-h.x-dot(a,grad)-bend*a.x*a.y;
        var b: f32 = dir.z-dot(v,grad)-bend*(v.x*a.y+v.y*a.x);
        var disc: f32 = b*b+4.0*bend*v.x*v.y*c;
        var denom: f32 = sqrt(max(disc,0.0))-b;
        if (c<=0.0 || (disc>=0.0 && denom*span>=2.0*c)) {
            var dt: f32 = max(0.0,2.0*c)/max(0.0000001,denom);
            var x: f32 = start.x+24.0*(o.x+dir.x*(d+dt));
            if (x<range.x || x>=range.y) { break; }
            var slope: vec2f = grad+bend*(a+v*dt).yx;
            return vec4f(normalize(vec3f(-24.0*slope,1.0)),d+dt);
        }
        d += span+0.000004;
    }
    return vec4f(0.0,0.0,1.0,51.0);
}
fn abutmentHit(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    var side: f32 = 2.0*step(0.0,ray.x)-1.0;
    var gate: f32 = max(0.0,(1.651-eye.x*side)/max(0.00001,abs(ray.x)));
    // The virtual eye can begin below the side chart.
    if (eye.y< -0.6666) {
        if (ray.y<=0.0) { return vec4f(0.0,0.0,1.0,51.0); }
        gate = max(gate,(-0.6666-eye.y)/ray.y);
    }
    if (gate>=limit) { return vec4f(0.0,0.0,1.0,51.0); }
    var first: f32 = 296.0+248.0*step(0.0,ray.x);
    var origin: vec3f = vec3f(eye.y,eye.z+scroll(),-side*eye.x);
    var a: vec4f = intersectChart(origin,vec3f(ray.y,ray.z,-abs(ray.x)),vec2f(first+16.0,0.0),vec2f(first,first+240.0),gate,limit);
    return vec4f(-side*a.z,a.x,a.y,a.w);
}
fn fallHit(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    if (ray.z<=0.0) { return vec4f(0.0,0.0,1.0,51.0); }
    var start: f32 = max(0.0,(9.917-eye.z)/max(ray.z,0.00001));
    if (start>=limit || abs(eye.x+ray.x*start)>=7.987) { return vec4f(0.0,0.0,1.0,51.0); }
    var a: vec4f = intersectChart(vec3f(eye.xy,-eye.z),vec3f(ray.xy,-ray.z),vec2f(984.0,16.0),vec2f(792.0,1176.0),start,limit);
    return vec4f(a.xy,-a.z,a.w);
}
fn channelHit(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    if (ray.y>=0.0) { return vec4f(0.0,1.0,0.0,51.0); }
    var origin: vec3f = vec3f(eye.x,eye.z+scroll(),eye.y);
    // Include the highest exposed block and the lowest wave trough.
    var first: f32 = max(0.017,(eye.y-0.821)/(-ray.y));
    var last: f32 = min(limit,(eye.y+0.061)/(-ray.y));
    var a: vec4f = intersectChart(origin,ray.xzy,vec2f(144.0,0.0),vec2f(0.0,288.0),first,last);
    return a.xzyw;
}
// Signed distances distinguish the two walls and the far staircase
// from the riverbed. All rays reuse the same normal and visibility.
fn firstBank(eye: vec3f, ray: vec3f, bed: vec4f) -> vec4f {
    var wall: vec4f = abutmentHit(eye,ray,min(27.0,bed.w));
    var ledge: vec4f = fallHit(eye,ray,min(25.0,min(wall.w,bed.w)));
    if (wall.w<min(27.0,bed.w) && wall.w<ledge.w) { return vec4f(wall.xyz,-wall.w); }
    if (ledge.w<min(25.0,bed.w)) { return vec4f(ledge.xyz,-32.0-ledge.w); }
    return bed;
}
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
        observer.y = -observer.y;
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
    if (hit.w>=31.0) { return vec4f(canopyLight(ray),31.0); }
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
fn wildBank(eye: vec3f, ray: vec3f) -> vec4f {
    var hit: vec4f = firstBank(eye,ray,vec4f(0.0,0.0,0.0,31.0));
    var base: vec4f = bankLight(eye,ray,hit);
    var c: vec3f = cataracts(eye,ray,base.w,base.rgb);
    c = ribbons(eye,ray,base.w,c);
    return vec4f(c,base.w);
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = openArc();
    var flipY: vec3f = vec3f(1.0,-1.0,1.0);
    var ray: vec3f = viewRay(uv)*flipY;
    if (ray.y< -0.119) { return vec4f(0.0); }
    return wildBank(station()*flipY,ray);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
