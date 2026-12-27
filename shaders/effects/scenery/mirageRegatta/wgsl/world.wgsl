// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    spray: f32,
    daylight: f32,
    caustics: f32,
    breakers: f32,
    cloudsHigh: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var seaTex: texture_2d<f32>;
@group(0) @binding(2) var coralTex: texture_2d<f32>;
@group(0) @binding(3) var peaksTex: texture_2d<f32>;
@group(0) @binding(4) var depthTex: texture_2d<f32>;
@group(0) @binding(5) var boatTex: texture_2d<f32>;
@group(0) @binding(6) var fieldTex: texture_2d<f32>;
@group(0) @binding(7) var lightTex: texture_2d<f32>;
@group(0) @binding(8) var skyTex: texture_2d<f32>;
@group(0) @binding(9) var shelfTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn tau() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }


@group(0) @binding(10) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(11) var<uniform> viewTanHalfFov: f32;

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

fn sailView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.241,max(0.29*displacement,max(direction,0.66*roll)+lens));
}

fn cayShape(i: i32) -> vec4f {
    if (i==0) { return vec4f(-25.0,39.0,9.0,30.0); }
    if (i==1) { return vec4f(-36.0,-8.0,6.7,15.9); }
    if (i==2) { return vec4f(-12.0,-41.0,6.8,23.1); }
    if (i==3) { return vec4f(25.0,-34.0,5.4,12.3); }
    return vec4f(44.0,4.0,7.7,20.3);
}

fn cayAngle(i: i32) -> f32 {
    if (i==0) { return 0.20; }
    if (i==1) { return -0.38; }
    if (i==2) { return 1.39; }
    if (i==3) { return -0.72; }
    return 0.27;
}

fn sailClear(eye: vec3f) -> vec3f {
    var floorY: f32 = eye.y;
    for (var i: i32 = 0; i<5; i++) {
        var cay: vec4f = cayShape(i);
        var rel: vec2f = eye.xz-cay.xy;
        var a: f32 = cayAngle(i);
        var local: vec2f = rel*cos(a)+vec2f(rel.y,-rel.x)*sin(a);
        var pad: vec2f = max(abs(local)-vec2f(5.17),vec2f(0.0));
        var r: f32 = length(pad/cay.zw);
        var crown: f32 = 1.0-smoothstep(0.97,1.69,r);
        floorY = max(floorY,10.53*crown);
    }
    var reach: f32 = length(eye.xz-vec2f(-9.40,15.71));
    var overhang: f32 = 1.0-smoothstep(4.41,9.37,reach);
    floorY = max(floorY,11.21*overhang);
    return vec3f(eye.x,floorY,eye.z);
}

fn shotEye() -> vec3f {
    var t: f32 = tau();
    return vec3f(1.917*(uniforms.travel-0.5),0.711+0.517*uniforms.altitude+0.117*sin(4.0*t),1.717*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.0);
    var radius: f32 = length(eye.xz);
    if (radius>36.0) {
        var factor: f32 = (36.0+18.0*(radius-36.0)/(radius-18.0))/radius;
        eye = vec3f(eye.x*factor,eye.y,eye.z*factor);
    }
    var crossing: f32 = (1.0-smoothstep(3.91,5.63,abs(eye.z-7.73)))*(1.0-smoothstep(4.37,6.91,abs(eye.x-1.69)));
    var freeboard: f32 = 0.511+0.56*crossing;
    if (eye.y<freeboard+0.08) { eye.y = freeboard+0.0064/(freeboard+0.16-eye.y); }
    if (eye.y>18.0) { eye.y = 18.0+8.0*(eye.y-18.0)/(eye.y-10.0); }
    return sailClear(eye);
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tau();
    var tall: f32 = 1.0-smoothstep(0.61,1.4,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.11);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.021*sin(3.0*t)+0.015*sin(t));
    var yz: vec2f = turn(vec2f(p.y,0.917-0.341*tall),0.009+0.013*sin(t)+0.009*sin(5.0*t)-0.142*tall);
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.111*(uniforms.travel-0.5)+0.039*sin(t)-0.251*tall);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn polarity(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }

fn reciprocal(ray: vec3f) -> vec3f {
    var direction: vec3f = 2.0*step(vec3f(0.0),ray)-vec3f(1.0);
    return direction/max(abs(ray),vec3f(0.0000001));
}

fn vessel(i: i32, t: f32) -> vec4f {
    var f: f32 = f32(i);
    var a: f32 = hashCell(vec2i(vec2f(3.0,f)));
    var b: f32 = hashCell(vec2i(vec2f(7.0,f)));
    var z: f32 = 39.7+10.71*(f-2.0)+16.0*a;
    var x: f32 = z*(0.537+0.081*(f-2.0))+5.1*sin(t*2.0+f);
    var yaw: f32 = 0.33+0.151*b;
    if (i == 0) {
        x = 1.691+0.337*sin(t)+0.314*sin(2.0*t);
        z = 8.031+0.311*sin(2.0*t)+0.261*cos(t);
        yaw = -0.233+0.053*sin(t+0.21);
    }
    if (i == 1) {
        x = -12.117+0.531*sin(t+0.39);
        z = 19.73+1.87*sin(t*2.0+1.7);
        yaw = -0.171+0.231*cos(t);
    }
    return vec4f(x,0.039*sin(4.0*t+f)+0.021*cos(7.0*t+3.0*f),z,yaw);
}
fn boatRay(p: vec3f, boat: vec4f, a: f32) -> vec3f {
    var q: vec2f = turn(p.xz,-boat.w);
    return vec3f(turn(vec2f(q.x,p.y),a),q.y);
}

// The luff and leech meet at a swept tip. The concave foot tightens in a gust.
fn edges(v: f32) -> vec2f {
    var curl: f32 = sq(sq(v));
    return vec2f(-2.717+4.717*v+0.973*curl,1.179+0.181*v+0.297*v*v+1.316*curl);
}
fn tension(u: f32, v: f32) -> f32 {
    return 0.443+0.874*(1.0-v)*u*(1.0-u);
}
fn panel(u: f32, v: f32, t: f32) -> f32 {
    var s: f32 = sin(3.14159265*u)*(1.0-v);
    return -s*(0.351+0.217*uniforms.wind+0.057*sin(t*4.0+v*7.419))-0.19*v;
}
fn boatSpan(o: vec3f, d: vec3f, lo: vec3f, hi: vec3f, limit: f32) -> vec2f {
    var inv: vec3f = reciprocal(d);
    var a: vec3f = (lo-o)*inv;
    var b: vec3f = (hi-o)*inv;
    var start: vec3f = min(a,b);
    var stop: vec3f = max(a,b);
    return vec2f(max(0.001,max(start.x,max(start.y,start.z))),min(limit,min(stop.x,min(stop.y,stop.z))));
}

// Invert the curved sail's height and width, then measure displacement
// from the billowing panel along the boat's transverse axis.
fn sailSample(p: vec3f, t: f32) -> vec4f {
    var v: f32 = sat((p.y-0.443)/3.84);
    var ab: vec2f = edges(v);
    var u: f32 = sat((p.x-ab.x)/max(0.00001,ab.y-ab.x));
    for (var j: i32 = 0; j<4; j++) {
        var bow: f32 = 0.874*u*(1.0-u);
        v = sat((p.y-0.443-bow)/(3.84-bow));
        ab = edges(v);
        var dv: f32 = -0.874*(1.0-2.0*u)*(1.0-v)/(3.84-bow);
        var cube: f32 = v*v*v;
        var sweep: f32 = mix(4.717+3.892*cube,0.181+0.594*v+5.264*cube,u);
        var dx: f32 = ab.y-ab.x+sweep*dv;
        u = sat(u+(p.x-mix(ab.x,ab.y,u))/max(0.00001,dx));
    }
    var lift: f32 = 0.874*u*(1.0-u);
    v = sat((p.y-0.443-lift)/(3.84-lift));
    ab = edges(v);
    var f: f32 = p.z-panel(u,v,t);
    var excess: f32 = max(ab.x-p.x,p.x-ab.y);
    var gap: f32 = max(abs(f),max(excess,abs(p.y-tension(u,v)-3.84*v)));
    return vec4f(f,u,v,gap);
}

// Search front to back, including rays that cross a fold more than once.
fn sailCrossing(o: vec3f, d: vec3f, limit: f32, t: f32) -> vec3f {
    var span: vec2f = boatSpan(o,d,vec3f(-2.731,0.431,-0.67),vec3f(2.987,4.296,0.001),limit);
    if (span.x>span.y) { return vec3f(-1.0); }
    var y: vec2f = vec2f(o.y)+d.y*span;
    var left: f32 = edges(sat((min(y.x,y.y)-0.662)/3.621)).x;
    var right: f32 = edges(sat((max(y.x,y.y)-0.443)/3.84)).y;
    if (abs(d.x)>0.00001) {
        var ends: vec2f = (vec2f(left-0.014,right+0.014)-vec2f(o.x))/d.x;
        span = vec2f(max(span.x,min(ends.x,ends.y)),min(span.y,max(ends.x,ends.y)));
    } else if (o.x<left-0.014 || o.x>right+0.014) { return vec3f(-1.0); }
    if (span.x>span.y) { return vec3f(-1.0); }
    var count: f32 = min(24.0,4.0+ceil(3.0*(span.y-span.x)));
    var a: f32 = span.x;
    var startUV: vec4f = sailSample(o+d*a,t);
    var fa: f32 = startUV.x;
    var prevGap: f32 = 1.0;
    var gap: f32 = startUV.w;
    var minima: u32 = 0u;
    for (var k: i32 = 1; k<=24; k++) {
        var b: f32 = mix(span.x,span.y,f32(k)/count);
        var nextUV: vec4f = sailSample(o+d*b,t);
        var fb: f32 = nextUV.x;
        if (gap<0.16 && gap<=min(prevGap,nextUV.w)+0.002) {
            minima = minima | (1u<<u32(k-1));
        }
        prevGap = gap;
        gap = nextUV.w;
        if (fa*fb<=0.0) {
            var lo: f32 = a;
            var hi: f32 = b;
            var fl: f32 = fa;
            var fh: f32 = fb;
            for (var j: i32 = 0; j<6; j++) {
                var split: f32 = mix(lo,hi,clamp(abs(fl)/max(0.0000001,abs(fl)+abs(fh)),0.1,0.9));
                var f: f32 = sailSample(o+d*split,t).x;
                if (f*fl<=0.0) { hi = split; fh = f; }
                else { lo = split; fl = f; }
            }
            var dist: f32 = mix(lo,hi,abs(fl)/max(0.0000001,abs(fl)+abs(fh)));
            var p: vec3f = o+d*dist;
            var sampleUV: vec4f = sailSample(p,t);
            var bounds: vec2f = edges(sampleUV.z);
            var dy: f32 = p.y-tension(sampleUV.y,sampleUV.z)-3.84*sampleUV.z;
            if (abs(dy)<0.012 && p.x>=bounds.x-0.013 && p.x<=bounds.y+0.013) {
                return vec3f(dist,sampleUV.yz);
            }
        }
        if (f32(k)>=count) { break; }
        a = b;
        fa = fb;
    }
    // A grazing ray can cross a fold twice between samples. Search
    // the local minima in depth order so a distant fold cannot hide a hem.
    if (gap<0.16 && gap<=prevGap+0.002) { minima = minima | (1u<<u32(count)); }
    for (var j: i32 = 0; j<=24; j++) {
        if (minima==0u) { break; }
        var refine: bool = (minima & 1u)!=0u;
        minima = minima>>1u;
        if (!refine) { continue; }
        var bestT: f32 = mix(span.x,span.y,f32(j)/count);
        var closest: f32 = sailSample(o+d*bestT,t).w;
        var strideT: f32 = (span.y-span.x)/count;
        for (var k: i32 = 0; k<8; k++) {
            strideT *= 0.5;
            var aT: f32 = max(span.x,bestT-strideT);
            var bT: f32 = min(span.y,bestT+strideT);
            var ga: f32 = sailSample(o+d*aT,t).w;
            var gb: f32 = sailSample(o+d*bT,t).w;
            if (ga<closest && ga<gb) { bestT = aT; closest = ga; }
            else if (gb<closest) { bestT = bT; closest = gb; }
        }
        if (closest<0.008) { return vec3f(bestT,sailSample(o+d*bestT,t).yz); }
    }
    return vec3f(-1.0);
}

fn cloth(o: vec3f, d: vec3f, h: vec4f, i: i32, t: f32, mirror: bool) -> vec4f {
    var dist: f32 = 0.0;
    var p: vec2f = vec2f(0.0);
    var u: f32 = 0.5;
    var v: f32 = 0.0;
    if (sailView()>0.0 && (d.z<0.47+0.36*sailView() || o.z> -1.0 || abs(d.y)>0.58-0.21*sailView())) {
        var crossing: vec3f = sailCrossing(o,d,h.a,t);
        if (crossing.x<0.0) { return h; }
        dist = crossing.x;
        u = crossing.y;
        v = crossing.z;
        p = o.xy+d.xy*dist;
    } else {
        if (d.z < 0.051) { return h; }
        dist = -o.z / d.z;
        p = o.xy + d.xy * dist;
        if (p.y < -0.187 || p.y > 5.13 || abs(p.x) > 3.74 || dist > h.a + 1.84 || dist < 0.0) { return h; }
        v = sat((p.y - 0.51) * 0.26041667);
        u = 0.5;
        for (var k: i32 = 0; k < 5; k++) {
            var ab: vec2f = edges(v);
            u = sat((p.x - ab.x) / max(0.001, ab.y - ab.x));
            dist = (panel(u, v, t) - o.z) / d.z;
            p = o.xy + d.xy * dist;
            v = sat((p.y - tension(u, v)) * 0.26041667);
        }
    }
    var edge: vec2f = edges(v);
    var y: f32 = p.y - tension(u, v) - 3.84 * v;
    var margin: f32 = min(p.x - edge.x, edge.y - p.x);
    var trim: f32 = min(margin, 3.84 * v);
    if (y > 0.012 || y < -0.012 || margin < -0.013 || dist < 0.01 || dist >= h.a) { return h; }

    var a: f32 = v + 0.028 * sin(v * 6.283185 + 0.78 * u);
    var band: f32 = abs(a - 0.275);

    // Rich sunlit vermilion-tangerine hero sail, warm saffron-gold left canoe sail
    var base: vec3f = vec3f(4.31, 0.211, 0.007);
    if (i == 1) { base = vec3f(3.18, 1.32, 0.065); }
    if (i > 1) {
        base = mix(vec3f(2.25, 0.14, 0.025), vec3f(2.85, 1.18, 0.12), hashCell(vec2i(vec2f(f32(i), 9.0))));
    }
    var creamStripe: vec3f = vec3f(3.893, 3.011, 1.947);
    if ((u > 0.885 || abs(v - 0.845) < 0.032 || v > 0.942) && i != 1) {
        base = creamStripe;
    }

    if (mirror) {
        var folded: f32 = 0.77+0.17*sin(28.11*u+v*5.31)+0.11*cos(v*21.11);
        var tapa: f32 = 1.0-smoothstep(0.081,0.113,band);
        base = mix(base,vec3f(0.827,0.293,0.074),tapa*(1.0-smoothstep(0.83,0.93,u)));
        return vec4f(base*folded,dist);
    }
    var seam: f32 = abs(fract(12.0 * u) - 0.5);
    var batten: f32 = abs(fract(6.0 * v + 0.5) - 0.5);
    var weave: f32 = noise2(vec2f(480.0 * u, 340.0 * v));
    // Diagonal billow creases radiating from clew and tack
    var crease: f32 = 0.5 + 0.5 * sin(24.0 * (u * 0.65 - v * 0.85) + 2.4 * noise2(vec2f(u * 11.0, v * 9.0)));
    var fold: f32 = noise2(vec2f(u * 42.0 + v * 1.1, 6.2 * v));

    var translucency: f32 = 0.62 + 0.42 * sin(u * 3.14159) + 0.24 * fold + 0.16 * crease;
    translucency *= 0.84 + 0.24 * smoothstep(0.0, 0.43, seam);
    translucency *= 0.64 + 0.36 * (1.0 - smoothstep(0.435, 0.496, seam));

    var hem: f32 = bell((u-0.881)*137.0)+bell((v-0.812)*187.0);
    var seamLight: f32 = bell((seam-0.421)*53.1)+0.717*bell((seam-0.451)*87.3);
    var foldDark: f32 = cos(4.0*t+v*11.7+u*5.311);
    translucency *= 0.791+0.179*foldDark+0.313*seamLight+0.213*sin(u*75.39+0.619*fold);
    var paint: vec3f = base*(1.0-0.671*hem);
    if (band < 0.112 && u < 0.885) {
        // Intricate Polynesian bark-cloth (tapa) rosette & chevron geometric motif
        var tile: vec2f = vec2f(6.331*u-1.917*(a-0.275),(a-0.275)*6.13);
        if (band > 0.082) { tile *= 2.0; }
        var q: vec2f = abs(fract(tile + vec2f(0.0, 0.5)) - vec2f(0.5));
        var diamond: f32 = abs(q.x + q.y - 0.50);
        var rosette: f32 = abs(length(vec2f(min(q.x, q.y) * 2.55, max(q.x, q.y) - 0.24)) - 0.152);
        var chevron: f32 = abs(abs(q.x - q.y) - 0.163);
        var theta: f32 = atan2(q.y,q.x+0.000001);
        var ray: f32 = 0.5+0.5*cos(8.0*theta);
        var flower: f32 = abs(length(q)-0.081-0.291*ray);
        if (band<0.082) { chevron = min(flower,abs(q.x-q.y)*1.379); }
        var leaf: f32 = abs(q.x*q.x+q.y*q.y-0.071);
        var motif: f32 = 1.0 - smoothstep(0.011, 0.041, min(diamond, min(rosette, chevron)));
        motif = max(motif,(1.0-smoothstep(0.013,0.027,leaf))*sat(1.7-12.0*abs(q.x-q.y)));
        if (band > 0.103 || abs(band - 0.082) < 0.0065) { motif = 1.0; }
        var darkBark: vec3f = vec3f(0.183, 0.047, 0.011);
        var warmTapa: vec3f = vec3f(2.45, 1.56, 0.64);
        paint = mix(darkBark, warmTapa, motif);
    }

    var shirr: f32 = noise2(vec2f(215.0 * u, 6.5 * v + fold * 0.55));
    paint *= translucency * (0.72 + 0.38 * shirr + 0.14 * weave);
    // Warm sunlit subsurface orange glow near billowing center-lower belly
    paint += vec3f(1.18, 0.351, 0.041) * sq(1.0 - u) * sat(1.65 - 1.85 * v) * uniforms.daylight;
    paint *= 1.0 - 0.38 * bell(20.0 * (batten - 0.012));

    if (batten < 0.022 || trim < 0.026) {
        var m: f32 = min(trim * 32.0, batten * 34.0);
        paint = vec3f(0.24, 0.078, 0.022) * (0.45 + 0.65 * weave) + vec3f(1.15, 0.74, 0.36) * bell(4.2 * (m - 0.31));
        if (seam > 0.38) { paint = mix(paint, creamStripe, 0.52); }
    }
    return vec4f(paint, dist);
}

fn timber(p: vec3f, n: vec3f, ray: vec3f) -> vec3f {
    var seam: f32 = p.y+0.11*p.z-0.017*p.x*p.x;
    var grain: f32 = noise2(vec2f(3.71*p.x,331.73*seam));
    var rib: f32 = noise2(vec2f(11.31*p.x,97.11*seam+0.61*grain));
    var v: vec3f = normalize(n+vec3f(0.037*(grain-0.5),0.071*(rib-0.5),0.01));
    var r: vec3f = reflect(ray,v);
    var sky: f32 = smoothstep(-0.19,0.71,r.y);
    var fres: f32 = 0.037+0.791*pow(sat(1.0+dot(v,ray)),4.0);
    var sun: f32 = pow(sat(dot(r,normalize(vec3f(0.791,0.511,0.317)))),83.31);
    var top: f32 = sat(dot(v,vec3f(0.71,0.63,-0.286)));
    var varnish: vec3f = vec3f(0.071,0.023,0.009)*(0.17+0.63*sq(grain)+0.591*sq(rib));
    var glint: vec3f = mix(vec3f(0.019,0.147,0.173),vec3f(0.617,1.071,1.511),sky);
    return varnish*(0.137+top)+glint*(fres+0.027*grain)+vec3f(8.71,6.11,3.171)*sun;
}
fn hull(eye: vec3f, d: vec3f, h: vec4f, i: i32) -> vec4f {
    var o: vec3f = eye;
    var scale: vec3f = vec3f(3.891,0.327,0.461);
    if (i == 1) {
        o += vec3f(1.319,0.071,2.107);
        scale = vec3f(1.89,0.211,0.181);
    }
    var inv: vec3f = reciprocal(d);
    var ta: vec3f = (-scale*vec3f(1.0,2.46,1.0)-o)*inv;
    var tb: vec3f = (scale*vec3f(1.0,2.46,1.0)-o)*inv;
    var front: vec3f = min(ta,tb);
    var back: vec3f = max(ta,tb);
    var z: f32 = max(0.001,max(front.x,max(front.y,front.z)));
    var end: f32 = min(h.a,min(back.x,min(back.y,back.z)));
    for (var k: i32 = 0; k < 96; k++) {
        if (k>=18+i32(78.0*sailView())) { break; }
        if (z > end) { break; }
        var p: vec3f = o+z*d;
        var f: f32 = clamp(p.x/scale.x,-1.0,1.0);
        var up: f32 = 0.377*f*f+0.967*sq(f*f);
        var y: f32 = p.y/scale.y-up;
        var taper: f32 = 1.0-0.903*sq(f);
        var q: vec2f = vec2f(y,p.z/scale.z/taper);
        var r: f32 = length(q);
        var tip: f32 = 1.0-smoothstep(0.803,1.0,abs(f));
        var gap: f32 = max(r-1.0,max(y-0.85,0.81-y-1.93*tip));
        if (gap < 0.012) {
            var du: f32 = (0.754+3.868*f*f)*f;
            var dx: f32 = (-q.x*du+1.806*f*sq(q.y)/taper)/scale.x;
            var n: vec3f = normalize(vec3f(dx,q.x/scale.y,q.y/(taper*scale.z)));
            if (y > 0.831) { n = normalize(vec3f(-0.29*f,1.0,0.0)); }
            var c: vec3f = timber(p,n,d);
            var rail: f32 = bell((y-0.661)*17.3)+0.591*bell((y-0.79)*43.71);
            var carve: f32 = bell((y-0.417-0.031*cos(51.17*p.x))*41.71);
            var gild: f32 = 0.37+0.611*noise2(vec2f(p.x*10.73,y*47.9));
            c += vec3f(0.791,0.281,0.053)*gild*(rail+0.31*carve);
            c += vec3f(1.131,0.391,0.071)*smoothstep(0.71,0.85,y)*(0.11+1.39*sat(n.y));
            if (y > 0.819) { c = mix(c,vec3f(0.051,0.023,0.011),1.0-smoothstep(0.267,0.419,abs(q.y))); }
            return vec4f(c,z);
        }
        z += max(0.003,0.631*gap*min(scale.y,taper*scale.z));
    }
    return h;
}

// The reflection keeps the curved sail, hull and float. The high
// frequency fabric pattern is integrated into its mean dye color.
fn reflectedBoat(origin: vec3f, ray: vec3f, prior: vec4f, t: f32) -> vec4f {
    var hit: vec4f = prior;
    for (var i: i32 = 0; i<2; i++) {
        var boat: vec4f = vessel(i,t);
        var w: vec3f = boat.xyz-origin;
        var mid: f32 = dot(w,ray);
        if (mid>hit.a+5.81 || (mid< -3.911 && (sailView()<=0.0 || mid< -5.81)) || dot(w,w)-mid*mid>29.11) { continue; }
        var rock: f32 = 0.026*sin(t*4.0+f32(i)*2.311)+0.019*sin(2.0*t);
        var o: vec3f = boatRay(-w,boat,rock);
        var d: vec3f = boatRay(ray,boat,rock);
        hit = cloth(o,d,hit,i,t,true);
        if (o.y<1.11 || sailView()>0.0) {
            hit = hull(o,d,hit,0);
            hit = hull(o,d,hit,1);
        }
    }
    return hit;
}

fn seaDepth(uv: vec2f) -> f32 {
    var cell: vec2i = vec2i(uv*vec2f(textureDimensions(depthTex,0)));
    return textureLoad(depthTex,cell,0).x;
}
// A flight of white terns, each banking on a different beat above the lagoon.
fn terns(p: vec2f, skyColor: vec3f, t: f32) -> vec3f {
    var col: vec3f = skyColor;
    if (p.y < 0.133 || p.x < 0.249) { return col; }
    for (var i: i32 = 0; i < 4; i++) {
        var f: f32 = f32(i);
        var a: f32 = hashCell(vec2i(vec2f(f,6.0)));
        var b: f32 = hashCell(vec2i(vec2f(f,14.0)));
        var phase: f32 = t+f*0.57;
        var center: vec2f = vec2f(0.597+0.247*sin(phase)+0.126*b,0.269+0.051*cos(phase)+0.131*a);
        var q: vec2f = turn(p-center,0.411*cos(phase)+0.31*sin(phase*2.0));
        var size: f32 = 0.014+0.009*b;
        q /= size;
        var flap: f32 = 0.18+0.26*sin(6.0*t+13.1*b);
        var w: f32 = abs(q.x);
        var ridge: f32 = w*flap+0.171*sin(3.27*w);
        var d: f32 = abs(q.y-ridge)-0.083*(1.0-w*w);
        d = min(d,length(q*vec2f(1.0,0.46))-0.097);
        var alpha: f32 = (1.0-smoothstep(-0.033,0.027,d))*(1.0-smoothstep(0.931,1.0,w));
        var wing: vec3f = mix(vec3f(0.039,0.079,0.146),vec3f(3.071,3.231,2.97),smoothstep(-0.052,0.011,q.y-ridge+0.057));
        col = mix(col,wing,alpha);
    }
    return col;
}

fn weather(p: vec2f) -> vec4f {
    var uv: vec2f = fract(p/512.0)*512.0;
    var a: vec2i = vec2i(floor(uv))%vec2i(512);
    var b: vec2i = (a+vec2i(1))%vec2i(512);
    var f: vec2f = fract(uv);
    var r: vec4f = mix(textureLoad(fieldTex,a,0),textureLoad(fieldTex,vec2i(b.x,a.y),0),f.x);
    var s: vec4f = mix(textureLoad(fieldTex,vec2i(a.x,b.y),0),textureLoad(fieldTex,b,0),f.x);
    return mix(r,s,f.y);
}

fn sky(p: vec2f, t: f32) -> vec3f {
    var wing: f32 = max(0.0,abs(p.x)-0.811);
    var offset: f32 = wing-wing/(1.0+2.861*wing);
    var domain: vec2f = p+vec2f(1.125-polarity(p.x)*offset,0.0);
    var q: vec2f = clamp(domain*384.0-vec2f(0.5),vec2f(0.0),vec2f(862.997,222.997));
    var b: vec2i = vec2i(q);
    var uv: vec2f = fract(q);
    var x: vec3f = mix(textureLoad(skyTex,b,0).xyz,textureLoad(skyTex,b+vec2i(1,0),0).xyz,uv.x);
    var y: vec3f = mix(textureLoad(skyTex,b+vec2i(0,1),0).xyz,textureLoad(skyTex,b+vec2i(1),0).xyz,uv.x);
    var c: vec3f = mix(x,y,uv.y);
    var fine: f32 = weather(p*1191.0+vec2f(17.1*sin(t),13.1*cos(t))).w;
    c *= 1.0+0.231*(fine-0.5)*smoothstep(0.111,0.819,c.x);
    var clear: vec3f = vec3f(0.031,0.277,0.839)+vec3f(0.287,0.711,0.917)*exp(-max(0.0,p.y)*5.9);
    return mix(c,clear,max(smoothstep(0.509,0.577,p.y),smoothstep(2.13,3.49,abs(p.x))));
}

fn sailBankDensity(hz: vec2f, qy: f32, t: f32) -> f32 {
    let drift: vec2f = vec2f(0.031 * cos(t), 0.025 * sin(t));
    // Continuous trade-wind horizon bank plus four sculpted Pacific cumulus towers around E/SE/SW/W.
    let baseTop: f32 = 0.088 + 0.024 * cos(hz.x * 3.71 + hz.y * 2.83) + 0.018 * sin(hz.x * 6.41 - hz.y * 5.13);
    let tE: f32  = 0.195 * exp(-sq(length(hz - normalize(vec2f( 0.94, -0.34))) * 3.35));
    let tSE: f32 = 0.245 * exp(-sq(length(hz - normalize(vec2f( 0.42, -0.91))) * 3.10));
    let tSW: f32 = 0.265 * exp(-sq(length(hz - normalize(vec2f(-0.56, -0.83))) * 2.95));
    let tW: f32  = 0.185 * exp(-sq(length(hz - normalize(vec2f(-0.96,  0.28))) * 3.55));
    let tower: f32 = max(max(tE, tSE), max(tSW, tW));
    let crestH: f32 = baseTop + tower;
    let wA: vec4f = weather(vec2f(hz.x * 168.0 + hz.y * 94.0, qy * 292.0 + hz.y * 58.0) + drift * 155.0);
    let wB: vec4f = weather(vec2f(-hz.y * 214.0 + hz.x * 78.0, qy * 418.0 - hz.x * 46.0) - drift * 110.0);
    let billow: f32 = 0.068 * (wA.z - 0.46) + 0.036 * (wB.w - 0.48) + 0.022 * (wA.w - 0.5);
    let body: f32 = (crestH + billow * (0.55 + 2.2 * tower)) - qy;
    let baseCut: f32 = smoothstep(0.006, 0.058, qy);
    return smoothstep(-0.012, 0.062, body) * baseCut;
}

fn sailSky(d: vec3f, t: f32) -> vec3f {
    let dir: vec3f = normalize(d);
    let viewW: f32 = sat(sailView());
    if (viewW <= 0.0 && dir.z > 0.0001) {
        return sky(dir.xy / dir.z, t);
    }

    let el: f32 = max(dir.y, 0.0);
    let sun: vec3f = normalize(vec3f(0.831, 0.371, 0.491));
    let sunCos: f32 = sat(dot(dir, sun));
    var dome: vec3f = mix(vec3f(0.491, 1.671, 2.997), vec3f(0.011, 0.291, 0.797), 1.0 - exp(-6.11 * el));

    // Pinch-free curved planetary cloud shell coordinates (isotropic at zenith, bounded at horizon).
    let tCloud: f32 = sqrt(196.0 * el * el + 29.0) - 14.0 * el;
    let shellUV: vec2f = dir.xz * tCloud;
    let drift: vec2f = vec2f(0.052 * cos(t), 0.039 * sin(t));

    // Soft horizon mist wisps matching cloud.glsl's horizon glow.
    let horizon: f32 = 1.0 - smoothstep(0.0, 0.193, el);
    let wHoriz: vec4f = weather(shellUV * 74.0 + drift * 220.0);
    dome += vec3f(0.317, 0.351, 0.493) * horizon * smoothstep(0.41, 0.713, wHoriz.z + 0.251 * wHoriz.w);

    // High windswept trade-wind cirrus across the zenith and upper sky.
    let ciUV: vec2f = turn(shellUV, 0.52) * vec2f(0.44, 1.48) + drift * 0.75;
    let wCirrus: vec4f = weather(ciUV * 88.0 + vec2f(17.3, -29.1));
    let cirrusMask: f32 = smoothstep(0.51, 0.84, wCirrus.z + 0.28 * (wCirrus.w - 0.5)) * smoothstep(0.11, 0.42, el);
    let cirrusCol: vec3f = vec3f(1.58, 1.88, 2.32) * (0.56 + 0.54 * uniforms.daylight);
    dome = mix(dome, cirrusCol, cirrusMask * 0.34);

    // Scattered overhead trade-wind cumulus puffs on the curved shell (zero pole pinch).
    let puffUV: vec2f = shellUV * 0.68 + drift;
    let pField: f32 = fbm(puffUV * 0.82 + vec2f(2.31, -1.73));
    let pSunField: f32 = fbm((puffUV + sun.xz * 0.085) * 0.82 + vec2f(2.31, -1.73));
    let wPuff: vec4f = weather(shellUV * 126.0 + drift * 195.0);
    let puffRaw: f32 = pField + 0.22 * (wPuff.z - 0.5) + 0.11 * (wPuff.w - 0.5);
    let puffAlpha: f32 = smoothstep(0.51, 0.82, puffRaw) * smoothstep(0.07, 0.29, el);
    if (puffAlpha > 0.001) {
        let sunLit: f32 = sat(0.52 + 2.4 * (pField - pSunField) + 0.32 * sunCos);
        let pShade: vec3f = mix(vec3f(0.42, 0.63, 0.98), vec3f(1.06, 1.38, 1.78), 0.35 + 0.65 * el);
        let pLit: vec3f = vec3f(2.92, 2.46, 1.96) * (0.42 + 0.74 * uniforms.daylight);
        var pCol: vec3f = mix(pShade, pLit, sunLit);
        pCol += vec3f(0.85, 0.64, 0.38) * pow(sunCos, 5.0) * (1.0 - smoothstep(0.45, 0.92, puffAlpha));
        dome = mix(dome, pCol, puffAlpha * 0.72);
    }

    // 360-degree sculpted horizon cumulus cloud banks (unit-circle hz: zero atan seam).
    let yScale: f32 = 1.421 - 0.531 * uniforms.cloudsHigh;
    let qy: f32 = el * yScale;
    var bankAlpha: f32 = 0.0;
    if (qy < 0.48) {
        let hz: vec2f = normalize(dir.xz + vec2f(0.00001, 0.0));
        let dens: f32 = sailBankDensity(hz, qy, t);
        if (dens > 0.001) {
            let sunStepH: vec2f = normalize(hz + sun.xz * 0.055);
            let densSun: f32 = sailBankDensity(sunStepH, qy + sun.y * 0.055, t);
            let thick: f32 = sat(densSun * 0.85 + 0.15 * dens);
            let through: f32 = exp(-2.35 * thick);
            let micro: vec4f = weather(vec2f(hz.x * 380.0 - hz.y * 190.0, qy * 610.0) + drift * 240.0);
            let bounce: f32 = sat(0.28 + 0.52 * (micro.z - 0.35) + 0.82 * (el - 0.05) + 0.35 * sunCos);
            let shade: vec3f = mix(vec3f(0.323, 0.493, 0.771), vec3f(1.07, 1.417, 1.817), bounce);
            var lit: vec3f = shade * (0.46 + 0.42 * el) + vec3f(3.17, 2.41, 1.711) * through * (0.74 + 0.42 * micro.w) * (0.273 + 0.839 * uniforms.daylight + 0.52 * bounce);
            let haze: f32 = 1.0 - smoothstep(0.047, 0.157, el);
            lit = mix(lit, vec3f(0.839, 1.419, 2.517), 0.69 * haze);
            lit += vec3f(1.12, 0.78, 0.38) * smoothstep(0.14, 0.38, qy) * through * sat(0.45 + 0.55 * sunCos);
            bankAlpha = dens;
            dome = mix(dome, lit, bankAlpha);
        }
    }

    // Subtle tropical solar aureole aligned with cloud.glsl's sun vector.
    let aboveH: f32 = smoothstep(-0.02, 0.14, dir.y);
    let cloudCover: f32 = sat(max(bankAlpha, puffAlpha * 0.72));
    let solar: vec3f = vec3f(0.24, 0.28, 0.25) * pow(sunCos, 6.0)
                     + vec3f(0.95, 0.82, 0.61) * pow(sunCos, 42.0)
                     + vec3f(2.20, 1.92, 1.48) * pow(sunCos, 240.0);
    dome += solar * aboveH * (0.58 + 0.52 * uniforms.daylight) * (1.0 - 0.65 * cloudCover);

    // Blend smoothly into the authored forward skyTex hero cumulus tower without dark-clear cliffs.
    var full360: vec3f = dome;
    if (dir.z > 0.22) {
        let p: vec2f = dir.xy / dir.z;
        let wing: f32 = max(0.0, abs(p.x) - 0.811);
        let offset: f32 = wing - wing / (1.0 + 2.861 * wing);
        let domain: vec2f = p + vec2f(1.125 - polarity(p.x) * offset, 0.0);
        let q: vec2f = clamp(domain * 384.0 - vec2f(0.5), vec2f(0.0), vec2f(862.997, 222.997));
        let b: vec2i = vec2i(q);
        let uv: vec2f = fract(q);
        let x: vec3f = mix(textureLoad(skyTex, b, 0).xyz, textureLoad(skyTex, b + vec2i(1, 0), 0).xyz, uv.x);
        let y: vec3f = mix(textureLoad(skyTex, b + vec2i(0, 1), 0).xyz, textureLoad(skyTex, b + vec2i(1), 0).xyz, uv.x);
        var cTex: vec3f = mix(x, y, uv.y);
        let fine: f32 = weather(p * 1191.0 + vec2f(17.1 * sin(t), 13.1 * cos(t))).w;
        cTex *= 1.0 + 0.231 * (fine - 0.5) * smoothstep(0.111, 0.819, cTex.x);
        let coneX: f32 = 1.0 - smoothstep(0.82, 1.48, abs(p.x));
        let coneY: f32 = 1.0 - smoothstep(0.40, 0.53, p.y);
        let coneZ: f32 = smoothstep(0.35, 0.58, dir.z);
        let fwdW: f32 = coneX * coneY * coneZ;
        full360 = mix(dome, cTex, fwdW);
    }

    if (dir.z > 0.0001 && viewW < 1.0) {
        return mix(sky(dir.xy / dir.z, t), full360, viewW);
    }
    return full360;
}

// Segment the curved trunk along its growth axis. Closest approach is
// measured on the ray, so the end and back views share the same bark.
fn palmWood(eye: vec3f, d: vec3f, prior: vec4f, base: vec3f, height: f32, lean: f32) -> vec4f {
    var hit: vec4f = prior;
    var a: vec3f = base-eye;
    for (var j: i32 = 1; j<=7; j++) {
        var u: f32 = f32(j)/7.0;
        var b: vec3f = base-eye+vec3f(lean*u*(1.673-0.673*u),height*u,0.0);
        var v: vec3f = b-a;
        var proj: vec3f = v-d*dot(v,d);
        var f: f32 = sat(-dot(a,proj)/max(0.0000001,dot(proj,proj)));
        var center: vec3f = a+v*f;
        var t: f32 = dot(center,d);
        var g: f32 = (f32(j)-1.0+f)/7.0;
        var width: f32 = height*(0.029-0.016*g+0.011*bell(g*17.1));
        var side: vec3f = d*t-center;
        var h: f32 = width*width-dot(side,side);
        if (h>0.0 && t>0.0 && t-width<hit.a) {
            var stepD: f32 = sqrt(h);
            var depth: f32 = t-stepD;
            if (depth>0.0 && depth<hit.a) {
                var n: vec3f = (side-stepD*d)/width;
                var x: f32 = n.x-0.221*n.z;
                var bark: f32 = (eye.y+d.y*depth-base.y)*6.71+0.19*x+0.17*sq(x);
                var lip: f32 = bell((fract(bark)-0.17)*9.317);
                var rings: f32 = 0.391+0.931*fract(bark)+0.173*noise2(vec2f(47.1*x,bark));
                var trunk: vec3f = mix(vec3f(0.079,0.047,0.029),vec3f(2.031,1.371,0.761),sq(sat(0.391+0.67*x)));
                hit = vec4f(trunk*rings*(1.0-0.69*lip),depth);
            }
        }
        a = b;
    }
    return hit;
}

fn relief(p: vec2f) -> vec4f {
    var a: vec2f = p*768.0+vec2f(407.5,200.5);
    var b: vec2i = vec2i(floor(a));
    if (b.x < 0 || b.y < 0 || b.x >= 767 || b.y >= 383) { return vec4f(-0.1); }
    var f: vec2f = fract(a);
    var lo: vec4f = mix(textureLoad(peaksTex,b,0),textureLoad(peaksTex,b+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(peaksTex,b+vec2i(0,1),0),textureLoad(peaksTex,b+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

fn jungle(eye: vec3f, p: vec2f, c: vec3f, t: f32, spatial: bool) -> vec4f {
    if (spatial) {
        if (p.y>0.59 || p.x>0.71 || p.x< -1.31) { return vec4f(c,500.0); }
    } else if (p.y > 0.391 || p.x > 0.33 || p.x < -0.901) { return vec4f(c,500.0); }
    var origin: vec3f = eye*0.0021+vec3f(0.161,0.0,-1.0);
    var d: vec3f = vec3f(p,1.0);
    var z: f32 = 0.741;
    if (spatial) { z = -0.26-origin.z; }
    for (var i: i32 = 0; i < 79; i++) {
        var v: vec3f = origin+d*z;
        if (v.z > 0.236 || (spatial && v.y<0.0)) { break; }
        var a: vec4f = relief(v.xz);
        var delta: f32 = v.y-a.x;
        if (delta <= 0.0) {
            var low: f32 = z-0.009;
            for (var j: i32 = 0; j < 4; j++) {
                var mid: f32 = 0.5*(z+low);
                var q: vec3f = origin+d*mid;
                if (q.y < relief(q.xz).x) { z = mid; } else { low = mid; }
            }
            v = origin+d*z;
            a = relief(v.xz);
            var e: vec2f = vec2f(0.0027,0.0);
            var slope: vec2f = vec2f(relief(v.xz-e).x-relief(v.xz+e).x,relief(v.xz-e.yx).x-relief(v.xz+e.yx).x);
            var n: vec3f = normalize(vec3f(slope.x,0.0063,slope.y));
            var lit: f32 = sat(dot(n,vec3f(0.771,0.63,-0.069)));
            var shadow: f32 = 1.0;
            var radius: f32 = 0.0031;
            for (var j: i32 = 0; j < 8; j++) {
                var caster: f32 = relief(v.xz+radius*vec2f(0.914,-0.19)).x;
                shadow = min(shadow,smoothstep(-0.166,0.29,0.741+(v.y-caster)/radius));
                radius *= 1.649;
            }
            var foliage: f32 = noise2(943.0*vec2f(v.x+0.19*v.z,v.y-0.53*v.z));
            var forest: vec3f = mix(vec3f(0.009,0.113,0.037),vec3f(0.277,0.481,0.037),sat(a.z+foliage*0.661-0.48));
            var rock: vec3f = vec3f(0.173,0.151,0.133)*(0.38+a.w);
            var land: vec3f = mix(forest,rock,smoothstep(0.131,0.211,v.y-0.096*n.y+0.069*(foliage-0.5)));
            land *= (0.147+2.397*lit*(0.071+0.887*shadow))*(0.57+0.651*foliage);
            land += vec3f(0.017,0.093,0.181)*(0.49+1.72*(z-0.73)+0.71*a.z);
            var reliefEdge: f32 = 0.093+0.051*bell((p.x+0.161)*5.71)+0.139*(p.x+0.31);
            var moisture: f32 = weather(p*vec2f(469.0,717.0)+vec2f(17.37*cos(t),14.71*sin(t))).z;
            var roll: f32 = p.y-reliefEdge+0.071*(z-0.83)+0.051*(moisture-0.5);
            var stream: vec2f = vec2f(p.x+0.029*sin(t),roll+0.007*cos(t));
            var belt: f32 = fbm(stream*vec2f(17.7,64.7));
            var flank: f32 = bell((p.x+0.267)*6.13);
            var bank: f32 = 0.239+0.761*flank;
            var fog: f32 = smoothstep(0.377,0.811,belt+0.271*(moisture-0.5))*bell(roll*(29.1-11.1*flank))*smoothstep(0.69,0.91,z);
            fog *= bank*(1.0-smoothstep(-0.311,-0.071,p.x));
            return vec4f(mix(land,vec3f(1.36,1.913,2.171),fog),min(499.0,z*length(d)/0.0021));
        }
        z += clamp(delta*0.156,0.0037,0.0171);
    }
    return vec4f(c,500.0);
}

// Each frond occupies its own tilted plane through the crown.
// Opposed ranks of individual folded leaflets droop away from the midrib.
fn palm(eye: vec3f, d: vec3f, prior: vec4f, base: vec3f, height: f32, lean: f32, key: f32, t: f32, spatial: bool) -> vec4f {
    var hit: vec4f = prior;
    var crown: vec3f = base+vec3f(lean,height,0.0);
    var dist: f32 = (crown.z-eye.z)/max(0.011,d.z);
    var off3: vec3f = vec3f(0.0);
    if (spatial) {
        var rel: vec3f = crown-eye;
        dist = dot(rel,d);
        off3 = d*dist-rel;
        if (dist < -2.0*height || dist>prior.w+2.0*height) { return hit; }
        var r2: f32 = dot(off3,off3);
        if (r2>sq(1.59*height)) { return hit; }
        hit = palmWood(eye,d,hit,base,height,lean);
        if (r2>sq(height*1.071)) { return hit; }
    } else {
        if (dist>prior.w+height) { return hit; }
        var delta: vec2f = eye.xy+d.xy*dist-base.xy;
        var u: f32 = delta.y/height;
        if (u>0.0 && u<=1.031) {
            var bend: f32 = lean*u*(1.673-0.673*u);
            var width: f32 = height*(0.029-0.016*u+0.011*bell(u*17.1));
            var x: f32 = (delta.x-bend)/width;
            if (abs(x)<1.0) {
                var bark: f32 = delta.y*6.71+0.19*x+0.17*sq(x);
                var lip: f32 = bell((fract(bark)-0.17)*9.317);
                var rings: f32 = 0.391+0.931*fract(bark)+0.173*noise2(vec2f(47.1*x,bark));
                var light: f32 = sq(sat(0.391+0.67*x));
                var trunk: vec3f = mix(vec3f(0.079,0.047,0.029),vec3f(2.031,1.371,0.761),light);
                hit = vec4f(trunk*rings*(1.0-0.69*lip),dist-width*sqrt(1.0-x*x));
            }
        }
        var off: vec2f = delta-vec2f(lean,height);
        if (dot(off,off)>sq(height*0.917)) { return hit; }
        off3 = vec3f(off,0.0);
    }
    for (var j: i32 = 0; j<17; j++) {
        var k: f32 = f32(j);
        var seed: f32 = hashCell(vec2i(vec2f(k,key)));
        var az: f32 = k*2.39996+1.713*key+0.21*seed;
        var swing: f32 = 0.071*uniforms.wind*sin(2.0*t+az+key);
        var axis: vec3f = vec3f(cos(az+swing),0.0,sin(az+swing));
        var side: vec3f = vec3f(-axis.z,0.0,axis.x);
        var bank: f32 = 0.51+0.69*seed;
        var lengthF: f32 = height*(0.309+0.171*seed);
        var rise: f32 = 1.341-0.097*k+0.21*seed;
        var curve: f32 = 0.911+0.211*seed+swing;
        var offset: vec3f = off3/lengthF;
        var s0: f32 = dot(offset,axis);
        var ds: f32 = dot(d,axis);
        var rise0: f32 = offset.y+dot(offset,side)/bank;
        var dr: f32 = d.y+dot(d,side)/bank;
        var aa: f32 = curve*ds*ds;
        var bb: f32 = dr+(2.0*curve*s0-rise)*ds;
        var cc: f32 = rise0+(curve*s0-rise)*s0;
        var disc: f32 = bb*bb-4.0*aa*cc;
        if (disc<0.0) { continue; }
        var root: f32 = -0.5*(bb+polarity(bb)*sqrt(disc));
        var x1: f32 = root/max(aa,0.000001);
        var x2: f32 = cc*polarity(root)/max(0.000001,abs(root));
        for (var choice: i32 = 0; choice<2; choice++) {
            var w: f32 = x2;
            if (choice==1) { w = x1; }
            var s: f32 = s0+w*ds;
            var depth: f32 = dist+w*lengthF;
            if (s<0.0 || s>=1.0 || depth>hit.a || depth<0.0) { continue; }
            var y: f32 = -dot(offset+d*w,side)/bank;
            if (abs(y)>0.31) { continue; }
            var signY: f32 = polarity(y);
            var arc: f32 = s-abs(y)*(0.331+0.91*s)-1.17*y*y;
            var rank: f32 = arc*(29.0+11.0*seed)+0.311*signY+0.131*sin(37.7*s+4.11*y);
            var id: f32 = hashCell(vec2i(vec2f(floor(rank)+key*41.0,k+37.0*signY)));
            var sub: f32 = abs(fract(rank)-0.51);
            var width: f32 = (0.171+0.109*id)*sqrt(4.0*s*(1.0-s));
            if (y>0.0) { width *= 0.639; }
            var blade: f32 = abs(y)/max(0.00001,width);
            var fold: f32 = 0.501-0.277*sq(blade);
            var midrib: f32 = 0.013*(1.0-0.861*s);
            if ((blade>1.0 || sub>fold) && abs(y)>midrib) { continue; }
            var sun: f32 = sat(0.311+0.371*axis.x-0.191*axis.z+0.231*signY+0.317*id);
            var ribs: f32 = 0.47+0.873*bell((sub-0.171)*7.1)+0.417*bell((sub-fold)*17.3);
            var bright: f32 = sat(0.31+0.71*seed+0.31*id+0.141*signY);
            var leaf: vec3f = mix(vec3f(0.011,0.057,0.009),vec3f(0.251,0.361,0.019),bright*bright);
            leaf *= (0.237+1.97*sq(sun))*ribs*(0.37+0.63*smoothstep(0.0,0.417,s));
            leaf += vec3f(1.391,0.879,0.119)*sq(sq(sun))*bell((sub-fold)*14.1);
            if (abs(y)<midrib) { leaf = vec3f(1.413,0.791,0.097)*(0.317+sun); }
            hit = vec4f(leaf,depth);
        }
    }
    return hit;
}
fn coast(eye: vec3f, d: vec3f, back: vec4f, t: f32, spatial: bool) -> vec4f {
    var hit: vec4f = back;
    for (var i: i32 = 0; i<13; i++) {
        var k: f32 = f32(i);
        var a: f32 = hashCell(vec2i(vec2f(k,5.0)));
        var b: f32 = hashCell(vec2i(vec2f(k,42.0)));
        var z: f32 = 22.1+k*3.37;
        var x: f32 = -25.91-0.079*z+4.21*a;
        var height: f32 = 2.51+4.37*b-0.11*k;
        var lean: f32 = 1.33+3.97*a;
        if (i==0) { z = 15.71; x = -17.471; height = 7.691; lean = 8.071; }
        if (i==1) { z = 16.731; x = -19.13; height = 7.371; lean = 4.871; }
        if (i==2) { x = -24.71; height = 6.471; lean = 3.441; }
        var y: f32 = 0.003;
        if (spatial) {
            y = -0.18;
            if (i>=3) { height = max(height,4.19+1.31*b); }
        }
        hit = palm(eye,d,hit,vec3f(x,y,z),height,lean,k,t,spatial);
    }
    return hit;
}
fn originalIsland(eye: vec3f, d: vec3f, t: f32) -> vec4f {
    if (d.z<=0.001) {
        return vec4f(sky(vec2f(d.x,max(0.0,d.y)/max(0.01,length(d.xz))),t),500.0);
    }
    var p: vec2f = d.xy/d.z;
    var c: vec3f = vec3f(0.009,0.194,0.317);
    if (p.y > -0.004) { c = jungle(eye,p,terns(p,sky(p,t),t),t,false).rgb; }
    var hit: vec4f = vec4f(c,500.0);
    if (p.x < -0.216 && p.y < 0.176) {
        var h: f32 = -0.081*sat(-p.x-0.329)-0.011*noise2(vec2f(19.13*p.x,1.73));
        if (p.y > h && p.y < 0.047+0.236*(-p.x-0.26)) {
            var a: f32 = fbm(p*91.7);
            var depth: f32 = smoothstep(-0.819,-0.371,p.x);

            if (p.y < h+0.039*sat(-p.x-0.341)+0.001*sin(p.x*23.73)) { hit = vec4f(vec3f(3.741,2.311,1.09)*(0.593+1.711*a+0.261*noise2(p*397.7)),27.0); }
            else if (p.y < h+smoothstep(0.311,0.791,-p.x)*(0.093+0.051*noise2(vec2f(p.x*27.61,1.0))+0.019*noise2(vec2f(p.x*93.71,1.0))+0.014*noise2(vec2f(p.x*281.7,2.0)))) { hit = vec4f(mix(vec3f(0.021,0.113,0.007),vec3f(0.391,0.641,0.019),sq(sat(2.37*a+0.516*noise2(p*597.0)-0.81)))*(0.63+0.97*noise2(p*329.7)),39.0); }
            if (hit.a<45.0) {
                var bank: f32 = smoothstep(0.0,0.021,p.y-h);
                hit = vec4f(hit.rgb*(0.817+0.681*bank)+vec3f(0.013,0.091,0.157)*depth,hit.a);
            }
        }
    }
    if (p.x < -0.117) { hit = coast(eye,d,hit,t,false); }
    return hit;
}

// A sloping bank of wet coral sand gives way to broken scrub inland.
fn cayHeight(local: vec2f, radii: vec2f, site: vec2f) -> f32 {
    var p: vec2f = local+site;
    var q: vec2f = local/radii;
    var ridge: f32 = noise2(p*0.211);
    var leaf: f32 = noise2(p*1.371);
    var edge: f32 = 1.0-length(q)+0.173*(ridge-0.5)+0.039*(leaf-0.5);
    var bush: f32 = smoothstep(0.173,0.39,edge+0.069*(leaf-0.5));
    return edge*1.17+bush*(0.41+1.97*ridge+0.69*leaf);
}

fn sandCay(eye: vec3f, d: vec3f, prior: vec4f, i: i32, t: f32) -> vec4f {
    var site: vec4f = cayShape(i);
    var yaw: f32 = cayAngle(i);
    var o: vec2f = turn(eye.xz-site.xy,-yaw);
    var v: vec2f = turn(d.xz,-yaw);
    var inv: vec3f = reciprocal(vec3f(v.x,d.y,v.y));
    var center: vec3f = vec3f(-o.x,5.51-eye.y,-o.y)*inv;
    var ext: vec3f = vec3f(site.z+13.7,5.81,site.w+13.7)*abs(inv);
    var a: vec3f = center-ext;
    var b: vec3f = center+ext;
    var enter: f32 = max(0.001,max(a.x,max(a.y,a.z)));
    var leave: f32 = min(prior.a,min(b.x,min(b.y,b.z)));
    if (enter>=leave) { return prior; }
    var hit: vec4f = prior;
    var mid: vec3f = vec3f(-o.x,2.19-eye.y,-o.y)*inv;
    var r: vec3f = vec3f(1.121*site.z,2.49,1.121*site.w)*abs(inv);
    a = mid-r;
    b = mid+r;
    var z: f32 = max(enter,max(a.x,max(a.y,a.z)));
    var stop: f32 = min(leave,min(b.x,min(b.y,b.z)));
    var low: f32 = z;
    for (var j: i32 = 0; j<86; j++) {
        if (z>stop) { break; }
        var q: vec2f = o+v*z;
        var gap: f32 = eye.y+z*d.y-cayHeight(q,site.zw,site.xy);
        if (gap<=0.0) {
            for (var k: i32 = 0; k<6; k++) {
                var m: f32 = (z+low)*0.5;
                if (eye.y+d.y*m<cayHeight(o+v*m,site.zw,site.xy)) { z = m; }
                else { low = m; }
            }
            var p: vec3f = eye+d*z;
            q = o+v*z;
            var e: vec2f = vec2f(0.117,0.0);
            var sx: f32 = cayHeight(q-e,site.zw,site.xy)-cayHeight(q+e,site.zw,site.xy);
            var sz: f32 = cayHeight(q-e.yx,site.zw,site.xy)-cayHeight(q+e.yx,site.zw,site.xy);
            var slope: vec2f = turn(vec2f(sx,sz),yaw);
            var n: vec3f = normalize(vec3f(slope.x,0.234,slope.y));
            var light: f32 = sat(dot(n,vec3f(0.771,0.63,-0.069)));
            var tex: vec2f = vec2f(p.x-0.317*p.z,p.y+0.781*p.z);
            var grove: f32 = fbm(tex*3.91);
            var fleck: f32 = noise2(tex*23.9);
            var shade: f32 = 0.279+1.291*light;
            var sand: vec3f = vec3f(3.741,2.311,1.09)*(0.61+0.81*grove+0.21*fleck);
            sand *= 0.413+0.587*smoothstep(0.01,0.21,p.y);
            var scrub: vec3f = mix(vec3f(0.021,0.113,0.007),vec3f(0.391,0.641,0.019),sq(sat(2.37*grove+0.516*fleck-0.81)));
            scrub *= 0.63+0.97*noise2(tex*13.77);
            var cover: f32 = smoothstep(0.32,0.53,p.y+0.291*(grove-0.5));
            var c: vec3f = mix(sand,scrub,cover)*shade;
            c += vec3f(0.013,0.091,0.157)*smoothstep(17.0,71.0,z);
            hit = vec4f(c,z);
            break;
        }
        low = z;
        z += clamp(0.53*gap,0.213,2.19);
    }
    if (i==0) { return coast(eye,d,hit,t,true); }
    for (var j: i32 = 0; j<9; j++) {
        var key: f32 = f32(i*17+j);
        var seed: f32 = hashCell(vec2i(vec2f(key,5.0)));
        var h: f32 = hashCell(vec2i(vec2f(key,42.0)));
        var side: f32 = polarity(seed-0.5);
        var local: vec2f = vec2f(side*(0.371+0.219*h),(f32(j)-4.0)*0.174+0.127*(seed-0.5));
        var base: vec2f = site.xy+turn(site.zw*local,yaw);
        var height: f32 = 3.81+3.31*h;
        var lean: f32 = side*(0.771+3.71*abs(seed-0.5));
        hit = palm(eye,d,hit,vec3f(base.x,-0.19,base.y),height,lean,key,t,true);
    }
    return hit;
}

fn island(eye: vec3f, d: vec3f, t: f32) -> vec4f {
    if (!rigChanged()) { return originalIsland(eye,d,t); }
    var c: vec3f = sailSky(d,t);
    var hit: vec4f = vec4f(c,500.0);
    if (d.z>0.431 && d.y> -0.117) {
        var p: vec2f = d.xy/d.z;
        hit = jungle(eye,p,terns(p,c,t),t,true);
    }
    for (var i: i32 = 0; i<5; i++) { hit = sandCay(eye,d,hit,i,t); }
    var amount: f32 = sailView();
    if (amount<1.0) {
        var old: vec4f = originalIsland(eye,d,t);
        hit = mix(old,hit,amount);
    }
    return hit;
}

fn wave(p: vec2f) -> vec4f {
    var g: vec2f = fract(p/vec2f(12.0,8.0))*vec2f(768.0,512.0);
    var a: vec2i = vec2i(floor(g))%vec2i(768,512);
    var b: vec2i = (a+vec2i(1))%vec2i(768,512);
    var f: vec2f = fract(g);
    var u: vec4f = mix(textureLoad(seaTex,a,0),textureLoad(seaTex,vec2i(b.x,a.y),0),f.x);
    var v: vec4f = mix(textureLoad(seaTex,vec2i(a.x,b.y),0),textureLoad(seaTex,b,0),f.x);
    return mix(u,v,f.y);
}

fn swell(p: vec2f) -> vec3f { return wave(p).xyz; }

fn roller(p: vec2f, t: f32) -> f32 {
    var local: vec2f = p-shotEye().xz;
    var s: f32 = local.x+1.113+0.31*sin(2.0*t);
    var z: f32 = local.y-1.719+0.591*s+0.037*sq(s)-0.137*cos(t);
    z -= 0.071*sin(6.93*s+3.0*t)+0.031*sin(11.73*s-5.0*t);
    if (abs(z)>1.37 || abs(s)>5.71) { return 0.0; }
    var width: f32 = 4.31+2.31*smoothstep(-0.071,0.191,z);
    var lip: f32 = bell(z*width)+0.311*bell((z-0.231)*7.73);
    return lip*bell((s-0.311)*0.689)*uniforms.breakers;
}

fn periodic(p: vec2f, n: f32) -> f32 {
    var q: vec2f = p*n/12.0;
    var x: f32 = fract(q.x/n);
    var s: f32 = smoothstep(0.29,0.71,x);
    q.x = 1.0+x*n;
    return mix(noise2(q),noise2(q-vec2f(n,0.0)),s);
}

fn outcrop(p: vec2f) -> vec4f {
    var g: vec2f = fract(p/vec2f(12.0,8.0))*vec2f(864.0,576.0);
    var a: vec2i = vec2i(floor(g))%vec2i(864,576);
    var b: vec2i = (a+vec2i(1))%vec2i(864,576);
    var f: vec2f = fract(g);
    var u: vec4f = mix(textureLoad(coralTex,a,0),textureLoad(coralTex,vec2i(b.x,a.y),0),f.x);
    var v: vec4f = mix(textureLoad(coralTex,vec2i(a.x,b.y),0),textureLoad(coralTex,b,0),f.x);
    return mix(u,v,f.y);
}

fn bed(p: vec2f) -> f32 {
    var g: vec2f = fract(p/vec2f(12.0,8.0))*vec2f(864.0,576.0);
    var h: vec4f = textureLoad(shelfTex,vec2i(g)%vec2i(864,576),0);
    var f: vec2f = fract(g);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

fn lace(p: vec2f) -> vec2f {
    var g: vec2f = fract(p/vec2f(12.0,8.0))*vec2f(768.0,512.0);
    var a: vec2i = vec2i(floor(g))%vec2i(768,512);
    var b: vec2i = (a+vec2i(1))%vec2i(768,512);
    var f: vec2f = fract(g);
    var u: vec2f = mix(textureLoad(lightTex,a,0),textureLoad(lightTex,vec2i(b.x,a.y),0),f.x).xy;
    var v: vec2f = mix(textureLoad(lightTex,vec2i(a.x,b.y),0),textureLoad(lightTex,b,0),f.x).xy;
    return mix(u,v,f.y);
}

fn shallows(start: vec3f, bent: vec3f, t: f32) -> vec3f {
    var d: vec3f = bent / (-min(-0.30, bent.y));
    var z: f32 = start.y + 0.271;
    var p: vec3f = start;
    for (var k: i32 = 0; k < 17; k++) {
        p = start + z * d;
        var gap: f32 = p.y - bed(p.xz);
        if (gap < 0.002) { break; }
        z += clamp(gap * 0.501, 0.003, 0.094);
    }
    var reef: vec4f = outcrop(p.xz);
    var e: f32 = 0.014;
    var n: vec3f = normalize(vec3f(
        reef.x - bed(p.xz + vec2f(e, 0.0)),
        e,
        reef.x - bed(p.xz + vec2f(0.0, e))
    ));
    var sun: f32 = sat(dot(n, vec3f(0.62, 0.74, 0.25)));
    var shade: f32 = smoothstep(-0.14, 0.04, p.y - bed(p.xz + vec2f(0.09, 0.03)));
    var grain: f32 = periodic(p.xz, 473.0);
    var polyp: f32 = periodic(p.xz + vec2f(0.05 * grain), 211.0);

    // Bright tropical sunlit turquoise-aqua coral sand
    var sand: vec3f = vec3f(0.017, 0.651, 0.517) * (0.64 + 0.38 * reef.z + 0.22 * grain);

    // Sculpted brain/staghorn coral heads: deep emerald-teal, warm golden-ochre & subtle mauve-coral tips
    var coralEmerald: vec3f = vec3f(0.037, 0.253, 0.109);
    var coralGold: vec3f = vec3f(1.63, 0.991, 0.191);
    var coralMauve: vec3f = vec3f(1.271, 0.417, 0.831);
    var coral: vec3f = mix(coralEmerald, coralGold, smoothstep(0.46, 0.80, reef.w));
    coral = mix(coral, coralMauve, smoothstep(0.64, 0.821, reef.w+0.17*(polyp-0.5))*0.91);
    coral *= sq(0.42 + 0.72 * reef.z + 0.42 * polyp);

    // Vivid double-layer dancing sunlight caustic filigree across sand and coral tops
    var lens: vec2f = lace(p.xz+vec2f(0.311,0.077)*p.y);
    var density: f32 = mix(lens.x,lens.y,smoothstep(0.49,1.07,-p.y));
    var web: f32 = pow(max(0.0,density-0.79),1.481);
    var flow: vec2f = p.xz+vec2f(0.037*sin(t),0.033*cos(t));
    var net: f32 = periodic(flow*vec2f(1.0,1.311)+vec2f(0.017*reef.z),41.0);
    web += 1.037*bell((net-0.511)*17.3)*smoothstep(0.491,1.391,density);
    var cap: f32 = smoothstep(0.151,0.511,reef.y);
    var rim: f32 = smoothstep(0.311,0.821,reef.z)*bell((polyp-0.719)*5.1);
    coral += vec3f(1.741,0.931,0.147)*rim*cap*(0.47+0.531*reef.w);
    var caustCol: vec3f = vec3f(1.931,1.371,0.451)*web*(0.17+0.83*sun);

    var base: vec3f = mix(sand, coral, smoothstep(0.045, 0.38, reef.y));
    var lit: vec3f = base*(0.371+shade*sun*(1.147+uniforms.caustics*2.93*caustCol));
    lit += vec3f(1.471,1.231,0.239)*web*shade*sun*uniforms.caustics;
    // Subtle sunlit aquamarine water absorption glow
    return lit + vec3f(0.007, 0.079, 0.093);
}

fn wake(p: vec3f, t: f32, g: f32) -> f32 {
    var s: f32 = 0.0;
    for (var i: i32 = 0; i < 2; i++) {
        var b: vec4f = vessel(i,t);
        var k: vec2f = turn(p.xz-b.xz,-b.w);
        for (var j: i32 = 0; j < 2; j++) {
            var q: vec2f = k;
            var w: f32 = 0.41;
            var l: f32 = 3.431;
            if (j == 1) { q += vec2f(1.319,2.107); w = 0.19; l = 1.89; }
            var d: f32 = l-q.x;
            var ridge: f32 = abs(q.y)-w*sat(d*1.07)-0.289*d;
            var f: f32 = 0.941*bell((ridge+g*0.13)/(0.106+0.109*abs(d)))*exp(-abs(d)*0.107);
            f += 1.61*bell(q.y*1.417)*bell((d-0.64)*1.161);
            f += 0.81*bell(abs(q.y)*1.233)*bell((d-2.0*l)*0.327);
            s = max(s,f*smoothstep(-0.39,0.241,d));
        }
    }
    return s;
}

fn lagoon(eye: vec3f, ray: vec3f, dist: f32, t: f32) -> vec3f {
    var away: f32 = sailView();
    var p: vec3f = eye + ray * dist;
    // Offshore the coarse wave energy and water clarity vary across
    // deep channels and submerged shelves. Offset the finer caustic
    // and coral pattern in world space, leaving physical crests in place.
    var openSea: f32 = away*max(smoothstep(5.1,17.1,dist),smoothstep(7.1,21.7,length(p.xz)));
    var bank: f32 = 0.5;
    var current: vec2f = vec2f(0.0);
    if (away>0.0) {
        var basin: vec2f = vec2f(dot(p.xz,vec2f(0.053,0.031)),dot(p.xz,vec2f(-0.037,0.069)));
        current = vec2f(noise2(basin+vec2f(4.71,2.3)),noise2(basin.yx*1.49-vec2f(2.17,7.13)))-vec2f(0.5);
        bank = smoothstep(0.19,0.89,noise2(basin*1.31+current*0.91)+0.297*current.y);
    }
    var q: vec2f = p.xz + vec2f(t * 1.909859317, 0.0);
    var h: vec3f = swell(q);
    var slope: vec2f = 0.419 * h.yz + 0.093 * swell(q * 3.0).yz;
    if (openSea>0.0) {
        var ripple: vec2f = vec2f(0.819*p.x+0.571*p.z,0.819*p.z-0.571*p.x);
        var crossSea: vec3f = swell(ripple*1.373+current*2.19+vec2f(t*1.909859317,0.0));
        var crossSlope: vec2f = vec2f(0.819*crossSea.y-0.571*crossSea.z,0.571*crossSea.y+0.819*crossSea.z);
        slope = mix(slope,0.242*slope+0.36*crossSlope,openSea);
        h.x = mix(h.x,0.17*h.x+0.43*crossSea.x+0.079*(bank-0.5),openSea);
    }
    var channel: f32 = roller(p.xz, t);
    if (channel > 0.0001) {
        var e: vec2f = vec2f(0.009, 0.0);
        slope += 29.7 * (vec2f(roller(p.xz + e, t), roller(p.xz + e.yx, t)) - vec2f(channel));
    }
    var n: vec3f = normalize(vec3f(-slope.x, 1.0, -slope.y));
    var r: vec3f = reflect(ray, n);

    var deepWater: vec3f = vec3f(0.017, 0.597, 0.691);
    var reach: f32 = mix(dist,length(vec3f(p.x-eye.x,0.39*(p.y-eye.y),p.z-eye.z)),openSea);
    if (openSea>0.0) {
        var shoal: vec3f = mix(vec3f(0.013,0.269,0.487),vec3f(0.033,0.891,0.723),bank);
        deepWater = mix(deepWater,shoal,openSea);
    }
    var col: vec3f = deepWater;
    if (reach < 18.5) {
        var bent: vec3f = refract(ray, n, 0.751);
        var shelf: vec2f = q+3.71*current*away*smoothstep(3.1,11.1,length(p.xz));
        var reef: vec3f = shallows(vec3f(shelf.x, p.y, shelf.y), bent, t);
        var clarity: f32 = mix(1.0,0.111+0.771*bank,openSea);
        var blend: f32 = smoothstep(3.4,18.5,reach);
        col = mix(reef,deepWater,blend+(1.0-blend)*(1.0-clarity));
    }

    var fres: f32 = 0.038 + 0.68 * pow(1.0 - sat(-dot(n, ray)), 4.0);
    var skyRefl: vec3f = mix(vec3f(0.08, 0.36, 0.82), vec3f(0.717, 1.131, 1.573), sat(0.55 - r.y + 0.48 * r.x));
    if (away>0.0) {
        var skyDir: vec3f = normalize(vec3f(r.x,max(0.011,abs(r.y)),r.z));
        var reflectedSky: vec3f = min(sailSky(skyDir,t),vec3f(3.47));
        skyRefl = mix(skyRefl,reflectedSky,away*(0.29+0.147*openSea));
    }
    var reflectance: vec3f = skyRefl;

    // A lower frequency normal preserves the reflected sail across capillary waves.
    var frontSail: bool = r.y>0.0 && r.z>0.12;
    var reflectionRange: f32 = 13.5+away*17.5;
    if (dist < reflectionRange && (frontSail || away>0.0)) {
        var smoothN: vec3f = normalize(vec3f(-slope.x * 0.48, 1.0, -slope.y * 0.48));
        var smoothR: vec3f = reflect(ray, smoothN);
        var reflection: vec4f = vec4f(skyRefl, 200.0);
        if (frontSail || smoothR.y>0.0) {
            reflection = reflectedBoat(p,smoothR,reflection,t);
        }
        if (reflection.a > 0.0 && reflection.a < 199.0) {
            var refFade: f32 = 1.0-smoothstep(4.0,reflectionRange,dist);
            var original: f32 = 0.0;
            if (frontSail) { original = 1.0; }
            refFade *= mix(original,smoothstep(0.0,0.037,smoothR.y),away);
            reflectance = mix(skyRefl, reflection.rgb * vec3f(1.32,0.72,0.28), 0.673 * refFade);
            fres = mix(fres, 0.643 + 0.239 * fres, refFade);
        }
    }

    var b: vec4f = vessel(0, t);
    var shadow: vec2f = turn(p.xz - b.xz, -b.w);
    col *= 1.0 - 0.48 * bell((shadow.x + 0.75) * 0.40) * bell((shadow.y + 0.52) * 1.08);
    col = mix(col, reflectance, fres);
    col += vec3f(0.011,0.091,0.093)*bell((dist-10.31)*0.181);

    // Translucent emerald-aquamarine sunlight scattering inside curling foreground breaker crest
    col *= vec3f(0.711,0.831,0.879)*(0.719+0.431*smoothstep(-0.103,0.071,h.x));
    col += vec3f(0.009, 0.293, 0.237) * channel * (0.45 + 0.55 * sat(-dot(n, ray))) * uniforms.daylight;

    var m: f32 = periodic(q, 61.0);
    var g: f32 = periodic(q + vec2f(0.117 * h.x), 183.0);
    var w: f32 = wake(p, t, m);
    var churn: vec4f = weather((q+vec2f(0.0131*m,0.071*h.x))*vec2f(512.0*14.0/12.0,1671.0));
    var tissue: f32 = abs(g+0.14*m-0.571+0.167*(churn.z-0.5));
    var crestFoam: f32 = smoothstep(0.54, 0.68, 0.40 * w + 0.24 * m + 0.30 * g + 1.08 * h.x + (0.14 + 0.61 * channel) * bell(tissue * 24.0) + 0.233 * channel+channel*(0.819*(churn.z-0.43)+0.711*(churn.w-0.43)));
    col = mix(col, vec3f(2.95, 3.18, 3.28) * (0.54 + 0.62 * g), sat(uniforms.spray*crestFoam*(0.079+1.113*churn.w+0.271*g)));

    var glint: f32 = pow(sat(dot(r, normalize(vec3f(0.71, 0.294, 0.71)))), 360.0);
    col += vec3f(3.7, 3.3, 3.1) * glint;
    col += vec3f(0.17, 0.83, 0.81) * sat(w) * sq(m) * uniforms.spray;
    var horizon: vec3f = vec3f(0.018,0.165,0.42);
    if (openSea>0.0) {
        var haze: f32 = smoothstep(62.0,149.0,dist);
        horizon = mix(horizon,vec3f(0.093,0.377,0.597),haze*openSea);
    }
    return mix(col,horizon,smoothstep(20.0,74.0,reach));
}

fn spindrift(eye: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    var glow: vec3f = vec3f(0.0);
    if (abs(ray.z)<0.00001 || ray.y>0.1 || ray.y< -0.44) { return glow; }
    var b: vec4f = vessel(0,t);
    for (var i: i32 = 0; i < 3; i++) {
        var f: f32 = f32(i);
        var source: vec2f = vec2f(3.071,-0.391);
        if (i == 1) { source = vec2f(-3.27,-0.143); }
        if (i == 2) { source = vec2f(-2.921,-2.107); }
        var base: vec2f = b.xz+turn(source,b.w);
        var nearT: f32 = (base.y-eye.z)/ray.z;
        var proj: vec2f = eye.xy+nearT*ray.xy;
        if (abs(proj.x-base.x+0.397) > 2.13 || proj.y > 1.034 || proj.y < -0.311) { continue; }
        for (var k: i32 = 0; k < 4; k++) {
            var m: f32 = f32(k);
            var z: f32 = base.y-0.076-0.177*m;
            var depth: f32 = (z-eye.z)/ray.z;
            if (depth<=0.0 || depth > hit.a+0.014) { continue; }
            var p: vec2f = eye.xy+ray.xy*depth-vec2f(base.x,0.0);
            var x: f32 = p.x+0.124+0.133*m;
            var s: f32 = 0.131+0.117*sin(4.0*t+f+2.31*x)+0.067*m;
            var crest: f32 = s*bell((x-0.137)*1.416);
            var q: vec2f = vec2f(x,p.y-crest);
            var weight: f32 = bell(q.y*6.711)*bell(x*1.371)*smoothstep(-0.079,0.069,p.y);
            var uv: vec2f = q*vec2f(38.0,47.0)+vec2f(43.0*f+72.0*m+3.31*sin(3.0*t+m),11.27*m-1.91*cos(t*4.0+f));
            uv += vec2f(noise2(q*6.913),noise2(7.17*q))*1.71;
            var cell: vec2f = floor(uv);
            var a: f32 = hashCell(vec2i(cell));
            var delta: vec2f = fract(uv)-vec2f(0.5)-(vec2f(a,hashCell(vec2i(cell+vec2f(4.0))))-vec2f(0.5))*0.841;
            var flicker: f32 = 0.201+0.811*sin(t*5.0+a*31.3+f);
            var gleam: f32 = exp(-dot(delta,delta)*(10.31+29.0*a))*sat(flicker);
            var mist: f32 = noise2(uv*0.127+vec2f(0.137*m));
            var jet: f32 = smoothstep(0.391,0.871,mist+0.171*a-0.791*p.y);
            glow += vec3f(1.071,1.531,1.711)*weight*(jet+0.117*mist);
            glow += vec3f(8.39,9.71,11.136)*gleam*weight;
        }
    }
    return glow;
}

// Follow a rising sheet of spray just ahead of the moving lip.
// Project each layer against the water depth before adding defocused glints.
fn droplets(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var offset: vec2f = eye.xz-shotEye().xz;
    var angle: f32 = ray.z+0.591*ray.x;
    if (abs(angle)<0.107 || (sailView()==0.0 && (angle<0.107 || ray.y> -0.031 || ray.x>0.311))) { return vec3f(0.0); }
    var base: f32 = 1.113+0.31*sin(2.0*t);
    var z: f32 = (1.719-0.591*base+0.137*cos(t)-offset.y-0.591*offset.x)/angle;
    if (z<0.37 || z>5.51+length(offset)) { return vec3f(0.0); }
    var s: f32 = z*ray.x+base+offset.x;
    z += (-0.037*s*s+0.071*sin(6.93*s+3.0*t)+0.031*sin(11.73*s-5.0*t))/angle;
    var foot: vec3f = eye+z*ray;
    var along: f32 = exp(-sq((s-0.311)*0.841));
    var sea: f32 = swell(foot.xz+vec2f(t*1.909859317,0.0)).x;
    var level: f32 = sea+0.277*along*uniforms.breakers;
    if (abs(foot.y-level)>0.461 || z>depth+0.617) { return vec3f(0.0); }
    var light: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j<5; j++) {
        var k: f32 = f32(j);
        var dist: f32 = z-0.031-0.047*k;
        var fade: f32 = smoothstep(0.0,0.071,depth-dist);
        var p: vec3f = eye+dist*ray;
        var x: f32 = p.x-shotEye().x;
        var y: f32 = p.y-level;
        var lift: f32 = 0.063+0.071*sin(17.71*x+t*5.0+k);
        var density: f32 = bell((y-lift)*14.71)*along;
        var uv: vec2f = vec2f(x,y)*vec2f(43.1+5.17*k,39.13+4.37*k)+vec2f(13.11*k+1.39*sin(t*3.0+k),k*19.11);
        uv += vec2f(0.83*noise2(uv*0.231),1.17*noise2(uv*0.173));
        var bounce: f32 = 0.5+0.5*sin(5.0*t+hashCell(vec2i(vec2f(floor(uv.x),k)))*43.41);
        uv.y -= 7.11*bounce;
        var cell: vec2f = floor(uv);
        var a: f32 = hashCell(vec2i(cell));
        var b: f32 = hashCell(vec2i(cell+vec2f(51.0)));
        var delta: vec2f = fract(uv)-vec2f(0.5)-0.711*(vec2f(a,b)-vec2f(0.5));
        var radius: f32 = 0.031+0.061*b+0.297*uniforms.focus*sq(sq(a));
        var q: f32 = dot(delta,delta)/sq(radius);
        var disk: f32 = 0.911*exp(-q)+0.261*bell((q-1.0)*2.091);
        var glow: f32 = disk*(0.131+sq(sq(a))*3.41)*(0.29+1.31*bounce);
        light += vec3f(3.73,4.31,4.79)*fade*density*glow;
    }
    return light*uniforms.breakers*smoothstep(0.107,0.371,abs(angle));
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var t: f32 = tau();
    var z: f32 = seaDepth(uv);
    var boat: vec4f = textureLoad(boatTex,vec2i(uv*vec2f(textureDimensions(boatTex,0))),0);
    var hit: vec4f = vec4f(0.0,0.0,0.0,z);
    if (rigChanged() || (ray.y > -0.091 && (boat.a<=0.0 || boat.a>=10.31))) {
        var shore: vec4f = island(eye,ray,t);
        if (shore.a < hit.a && (shore.a < 500.0 || ray.y>= -0.0013 || !rigChanged())) { hit = shore; }
    }
    if (boat.a>0.0 && (hit.a==z || boat.a<hit.a)) { hit = boat; }
    else if (hit.a == z) { hit = vec4f(lagoon(eye,ray,z,t),z); }
    return vec4f(hit.rgb+uniforms.spray*(spindrift(eye,ray,hit,t)+droplets(eye,ray,hit.a,t)),hit.a);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
