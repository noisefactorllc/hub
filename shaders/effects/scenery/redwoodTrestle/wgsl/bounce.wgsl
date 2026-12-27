// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    mist: f32,
    foliage: f32,
    water: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var groveTex: texture_2d<f32>;
@group(0) @binding(2) var landTex: texture_2d<f32>;
@group(0) @binding(3) var peakTex: texture_2d<f32>;
@group(0) @binding(4) var trunksTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn timberView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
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
        mix(hash21(vec2i(i)), hash21(vec2i(i + vec2f(1.0, 0.0))), u.x),
        mix(hash21(vec2i(i + vec2f(0.0, 1.0))), hash21(vec2i(i + vec2f(1.0, 1.0))), u.x),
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
        mix(hash21(vec2i(vec2f(i.x, y0))), hash21(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hash21(vec2i(vec2f(i.x, y1))), hash21(vec2i(vec2f(i.x + 1.0, y1))), u.x),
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
    var a: f32 = 0.50;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x + 0.60 * q.y, -0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

// Gently meandering coastal redwood ravine creek centerline.
fn creekCenterX(pzLin: f32) -> f32 {
    var a: f32 = pzLin * (TAU / PERIOD_Z);
    return 0.72 * sin(a) - 0.28 * cos(2.0 * a + 0.6);
}

// Extend the channel's rocky upper slopes with staggered strips
// outside the existing banks. The longitudinal wrap stays unchanged.
fn ravineVertex(cell: vec2i) -> vec4f {
    var y: i32 = (cell.y%768+768)%768;
    if (cell.x>=0 && cell.x<512) { return textureLoad(landTex,vec2i(cell.x,y),0); }
    var strip: i32 = i32(floor(f32(cell.x-64)/448.0));
    var x: i32 = cell.x-strip*448;
    var z: i32 = ((y+strip*288)%768+768)%768;
    var h: vec4f = textureLoad(landTex,vec2i(x,z),0);
    if (x>448) {
        var nextBank: vec4f = textureLoad(landTex,vec2i(x-448,(z+288)%768),0);
        h = mix(h,nextBank,smoothstep(448.0,511.0,f32(x)));
    }
    h.x = 3.29+0.53*h.x;
    var edge: i32 = clamp(cell.x,0,511);
    var reach: f32 = smoothstep(0.0,32.0,f32(abs(edge-cell.x)));
    return mix(textureLoad(landTex,vec2i(edge,y),0),h,reach);
}

fn channelAt(p: vec2f) -> vec4f {
    if (abs(p.x)>7.9843 && timberView()>0.0) {
        var raw: vec2f = p*32.0+vec2f(255.5,-0.5);
        var cell: vec2i = vec2i(floor(raw));
        var uv: vec2f = fract(raw);
        var lo: vec4f = mix(ravineVertex(cell),ravineVertex(cell+vec2i(1,0)),uv.x);
        var hi: vec4f = mix(ravineVertex(cell+vec2i(0,1)),ravineVertex(cell+vec2i(1)),uv.x);
        return mix(lo,hi,uv.y);
    }
    var grid: vec2f = vec2f(clamp(p.x*32.0+255.5,0.001,510.999),clamp(wrapMod(p.y*32.0-0.5,768.0),0.0,767.99994));
    var i: vec2i = vec2i(grid);
    var j: vec2i = vec2i(i.x,(i.y+1)%768);
    var f: vec2f = fract(grid);
    var a: vec4f = mix(textureLoad(landTex,i,0),textureLoad(landTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(landTex,j,0),textureLoad(landTex,j+vec2i(1,0),0),f.x);
    return mix(a,b,f.y);
}

fn ravinePeak(cell: vec2i, unit: i32, band: i32) -> f32 {
    var period: i32 = 768/unit;
    var y: i32 = (cell.y%period+period)%period;
    var scale: i32 = unit/8;
    var edge: i32 = clamp(cell.x,0,512/unit-1);
    var bank: f32 = textureLoad(peakTex,vec2i(edge,y)*scale,0)[band];
    if (cell.x>=0 && cell.x<512/unit-1) { return bank; }
    if (band==1 || band==3) { return 0.014; }
    var strip: i32 = i32(floor(f32(cell.x*unit-64)/448.0));
    var x: i32 = cell.x-strip*(448/unit);
    var z: i32 = ((y+strip*(288/unit))%period+period)%period;
    var h: f32 = textureLoad(peakTex,vec2i(x,z)*scale,0)[band];
    if (x>=448/unit) {
        h = max(h,textureLoad(peakTex,vec2i(x-448/unit,(z+288/unit)%period)*scale,0)[band]);
    }
    h = 3.29+0.53*h;
    if (cell.x*unit>= -32 && cell.x*unit<544) { h = max(h,bank); }
    return h;
}

fn terrain(eye: vec3f, ray: vec3f, limit: f32, layer: i32) -> f32 {
    var gridOrigin: vec2f = eye.xz*32.0+vec2f(255.5,-0.5);
    var velocity: vec2f = ray.xz*32.0;
    var dir: vec2f = step(vec2f(0.0),velocity);
    var inv: vec2f = (dir*2.0-vec2f(1.0))/max(abs(velocity),vec2f(0.0000001));
    var motion: f32 = timberView();
    var outside: bool = gridOrigin.x<0.001 || gridOrigin.x>510.999;
    if (outside && motion<=0.0) { return 180.0; }
    var span: f32 = min(limit,(mix(0.001,510.999,dir.x)-gridOrigin.x)*inv.x);
    if (motion>0.0) {
        if (outside) { span = 0.0; }
        span = mix(span,limit,motion);
    }
    var a: f32 = 0.0;
    if (layer==1 && eye.y>0.014) {
        if (ray.y>=0.0) { return 180.0; }
        a = (0.014-eye.y)/ray.y;
    }
    if (motion>0.0 && layer==0 && eye.y>7.71) {
        if (ray.y>=0.0) { return 180.0; }
        a = max(a,(7.71-eye.y)/ray.y);
    }
    var coarseTo: f32 = 0.0;
    var checkTo: f32 = 0.0;
    for (var k: i32 = 0; k<1650; k++) {
        if (a>=span) { break; }
        var h: f32 = eye.y+ray.y*a;
        if (ray.y>0.0 && h>7.71) { break; }
        var g: vec2f = gridOrigin+velocity*(a+0.000026);
        if (motion>0.0) { g += sign(velocity)*(0.00011*motion); }
        if (a>=checkTo-0.000001) {
            if (a>=coarseTo-0.000001) {
                var block: vec2f = floor(g*0.03125);
                var edge: vec2f = ((block+dir)*32.0-gridOrigin)*inv;
                if (velocity.x==0.0) { edge.x = span; }
                if (velocity.y==0.0) { edge.y = span; }
                coarseTo = min(span,min(edge.x,edge.y));
                var upper: f32 = ravinePeak(vec2i(block),32,layer+2);
                if (min(h,eye.y+ray.y*coarseTo)>upper) {
                    a = max(a+0.00001,coarseTo);
                    continue;
                }
            }
            var tile: vec2f = floor(g*0.125);
            var boundary: vec2f = ((tile+dir)*8.0-gridOrigin)*inv;
            if (velocity.x==0.0) { boundary.x = span; }
            if (velocity.y==0.0) { boundary.y = span; }
            checkTo = min(span,min(boundary.x,boundary.y));
            var ceiling: f32 = ravinePeak(vec2i(tile),8,layer);
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var next: vec2f = (cell+dir-gridOrigin)*inv;
        if (velocity.x==0.0) { next.x = span; }
        if (velocity.y==0.0) { next.y = span; }
        var b: f32 = min(span,min(next.x,next.y));
        var i: vec2i = vec2i(cell);
        var j: vec2i = i+vec2i(1);
        var h00: f32 = ravineVertex(i)[layer];
        var h10: f32 = ravineVertex(vec2i(j.x,i.y))[layer];
        var h01: f32 = ravineVertex(vec2i(i.x,j.y))[layer];
        var h11: f32 = ravineVertex(j)[layer];
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            var uv: vec2f = gridOrigin+velocity*a-cell;
            var sl: vec2f = vec2f(h10-h00,h01-h00);
            var twist: f32 = h00-h10-h01+h11;
            var c: f32 = h-h00-dot(uv,sl)-twist*uv.x*uv.y;
            if (c<=0.0) { return a; }
            var m: f32 = ray.y-dot(velocity,sl)-twist*dot(uv,velocity.yx);
            var q: f32 = -twist*velocity.x*velocity.y;
            var disc: f32 = m*m-4.0*q*c;
            if (disc>=0.0) {
                var denom: f32 = sqrt(disc)-m;
                if (denom>0.0000001) {
                    var root: f32 = a+2.0*c/denom;
                    if (root<=b) { return root; }
                }
            }
        }
        a = max(a+0.00001,b);
    }
    return 180.0;
}

fn dapple(p: vec3f, sunDir: vec3f) -> f32 {
    var a: vec2f = p.xz-sunDir.xz*(p.y/sunDir.y);
    var clear: f32 = noise2Z(a*0.625,15.0);
    var gaps: f32 = noise2Z(a*2.0,48.0);
    var leaf: f32 = noise2Z(a*8.75,210.0);
    return smoothstep(0.48,0.78,clear*0.58+0.25*gaps+0.17*leaf);
}

// Fixed tree lines beyond the ravine. Reproject the same canopy from
// the water hit so its reflected crowns track the moving viewpoint.
fn origEvalCanopySky(eye: vec3f, rd: vec3f, sunDir: vec3f, t: f32) -> vec3f {
    var sun: f32 = sat(dot(rd,sunDir));
    var glow: f32 = pow(sun,6.0);
    var clear: vec3f = mix(vec3f(0.339,0.503,0.717),vec3f(1.54,1.36,1.09),glow);
    clear += vec3f(2.2,1.95,1.39)*pow(sun,118.0);
    var heading: f32 = 1.0;
    if (rigChanged() && rd.z<0.0) { heading = -1.0; }
    var slope: vec2f = rd.xy/max(0.23,rd.z*heading);
    var col: vec3f = mix(vec3f(0.079,0.109,0.089),clear,smoothstep(0.019,0.361,slope.y));
    var base: f32 = floor(eye.z*heading/4.0)+7.0;
    var footprint: f32 = 0.93/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { footprint *= rigFov(); }
    var sunGap: f32 = smoothstep(0.89,0.999,sun);
    var scattered: vec3f = vec3f(0.0);
    var trans: f32 = 1.0;
    for (var j: i32 = 0; j<10; j++) {
        var row: f32 = (base+f32(j))*heading;
        var z: f32 = (4.0*row-eye.z)*heading;
        var k: f32 = wrapMod(row,6.0);
        var p: vec2f = eye.xy+slope*z;
        var w: f32 = footprint*z*sqrt(1.0+dot(slope,slope));
        var haze: f32 = smoothstep(29.0,79.0,z);
        var opacity: f32 = smoothstep(28.0,37.0,z)*(1.0-haze);
        if (opacity<=0.0) { continue; }
        var spacing: f32 = 4.173+1.617*hash21(vec2i(vec2f(k,29.0)));
        var topLean: f32 = 0.057*sin(4.31*k+0.31)+0.0057*sin(t+3.07*k);
        var axis: f32 = (p.x+topLean*p.y)/spacing+3.73*k;
        var id: f32 = floor(axis);
        var seed: f32 = hash21(vec2i(vec2f(id,k)));
        var tall: f32 = hash21(vec2i(vec2f(id,71.0+k)));
        var height: f32 = 13.31+18.711*tall+0.29*abs(p.x);
        var wave: f32 = sin(t+3.19*seed+0.251*p.y);
        var x: f32 = (fract(axis)-0.433-0.134*seed)*spacing+0.031*wave;
        var y: f32 = height-p.y;
        if (y< -0.37) { continue; }
        var needles: f32 = 1.0-smoothstep(0.027,0.113,w);
        var twig: f32 = noise2(vec2f(2.91*x,3.07*y)+vec2f(id,k));
        var fine: f32 = noise2(vec2f(9.93*x,13.17*y+0.011*wave));
        var strand: f32 = mix(0.5,fine,needles);
        var wind: f32 = sin(3.11*seed+t+0.37*y);
        var bough: f32 = noise2(vec2f(x*1.19+id*3.21,y*0.713+4.31*k));
        var dx: f32 = abs(x+0.039*(bough-0.5)+0.017*wind);
        var bole: f32 = 0.041+sat(y/height)*(0.173+0.137*seed);
        var trunk: f32 = (1.0-smoothstep(bole-w,bole+w,dx))*smoothstep(-w,w,y);
        // Bend boughs down under their weight and let sprays rise again
        // at the tips. Alternate the whorls on either side of the bole.
        var tier: f32 = (y-dx*(0.461+0.37*seed)+0.137*sin(3.17*dx+7.19*seed)+0.47*twig+0.21*strand+0.917*bough)*(1.311+0.637*seed);
        tier += 0.371*step(0.0,x)+7.19*seed;
        var branch: f32 = noise2(vec2f(tier-0.5,k+id*17.0+63.0*smoothstep(-0.091,0.091,x)));
        var spread: f32 = spacing*(0.093+0.179*branch+0.18*bough+0.037*seed);
        spread *= 0.057+0.943*smoothstep(-0.3,5.97+6.11*seed,y);
        var radial: f32 = dx/max(0.053,spread);
        var droop: f32 = abs(fract(tier)-0.5);
        var thickness: f32 = 0.379-0.231*radial+0.573*(twig-0.39)+0.533*(strand-0.49)+0.359*(bough-0.509);
        var reach: f32 = max(dx-spread,dx-0.387*spacing);
        var dist: f32 = max(reach,max(droop-thickness,-y));
        var softness: f32 = 0.033+1.69*w;
        var crown: f32 = 1.0-smoothstep(-softness,softness,dist);
        crown *= 1.0-smoothstep(0.33,0.401,dx/spacing);
        var under: f32 = 1.0-smoothstep(0.43,2.61,p.y-0.251*abs(p.x)-1.17*noise2(p*2.71));
        // Broken saplings and sunlit scrub beneath the lower canopy.
        var stem: f32 = 1.0-smoothstep(0.053,0.149+0.51*w,abs(fract(axis*2.0+0.37*seed)-0.5)*spacing);
        var clearing: f32 = p.y-0.16*abs(p.x);
        var scrub: f32 = smoothstep(0.3,0.81,0.61*strand+0.59*twig)*(1.0-smoothstep(1.1,3.7,clearing));
        stem *= 1.0-smoothstep(2.3,6.1,clearing-2.91*seed);
        var shade: f32 = max(max(under,max(trunk,crown)),max(stem,scrub));
        var rim: f32 = smoothstep(0.46,1.053,radial)*crown;
        var green: vec3f = mix(vec3f(0.009,0.013,0.007),vec3f(0.171,0.203,0.059),twig*twig);
        green *= (0.57+0.93*uniforms.foliage)*(0.58+0.81*strand)*(1.0-0.713*trunk);
        green += vec3f(0.71,0.61,0.153)*rim*sq(strand)*glow*(0.57+twig);
        var air: vec3f = mix(vec3f(0.113,0.171,0.199),vec3f(0.419,0.367,0.271),glow);
        green = mix(green,air,(0.031+0.74*haze)*(0.613+0.61*uniforms.mist));
        green *= 1.0-0.68*max(stem,trunk);
        green += vec3f(0.16,0.21,0.042)*scrub*(0.31+0.78*strand)*(1.0-stem);
        var alpha: f32 = shade*opacity*(1.0-sunGap*0.67);
        scattered += trans*alpha*green;
        trans *= 1.0-alpha;
        if (trans<0.001) { break; }
    }
    return scattered+trans*col;
}

fn evalCanopySky360(eye: vec3f, rd: vec3f, sunDir: vec3f, t: f32) -> vec3f {
    let dir: vec3f = normalize(rd);
    let horiz: f32 = length(dir.xz);
    let hz: vec2f = dir.xz / max(0.0001, horiz);
    let az: f32 = atan2(hz.y, hz.x);
    let uNorm: f32 = az / 6.28318530718 + 0.5;
    let sun: f32 = sat(dot(dir, sunDir));
    let glow: f32 = pow(sun, 6.0);
    let sunGap: f32 = smoothstep(0.89, 0.999, sun);

    var clear: vec3f = mix(vec3f(0.339, 0.503, 0.717), vec3f(1.54, 1.36, 1.09), glow);
    clear += vec3f(2.2, 1.95, 1.39) * pow(sun, 118.0);
    let zenithSky: vec3f = mix(vec3f(0.24, 0.43, 0.69), clear, 0.45 + 0.55 * glow);
    let skyVault: vec3f = mix(clear, zenithSky, smoothstep(0.35, 0.92, max(0.0, dir.y)));
    var col: vec3f = mix(vec3f(0.079, 0.109, 0.089), skyVault, smoothstep(0.019, 0.361, dir.y));

    // Pinch-free Cartesian overhead coastal redwood crown canopy for zenith & high views.
    let crownW: f32 = smoothstep(0.24, 0.62, dir.y);
    if (crownW > 0.0) {
        let topUV: vec2f = dir.xz / (0.18 + max(0.0, dir.y));
        let topSway: vec2f = vec2f(sin(t), cos(t)) * 0.055;
        let rotUV: vec2f = vec2f(0.76 * topUV.x - 0.65 * topUV.y, 0.65 * topUV.x + 0.76 * topUV.y);
        let boughA: f32 = fbm4(topUV * 3.8 + topSway + vec2f(1.7, -2.3));
        let boughB: f32 = fbm4(rotUV * 8.6 - topSway * 1.4 + vec2f(-3.1, 2.9));
        let spray: f32 = noise2(topUV * 22.0 + topSway * 1.8);
        let needle: f32 = noise2(rotUV * 46.0 - topSway * 2.1);
        let densA: f32 = smoothstep(0.36, 0.64, 0.62 * boughA + 0.24 * spray + 0.14 * needle);
        let densB: f32 = smoothstep(0.38, 0.68, 0.52 * boughB + 0.28 * spray + 0.20 * needle);
        let skyHole: f32 = 1.0 - smoothstep(0.45, 0.75, 0.58 * boughA + 0.42 * boughB);
        let rimLit: f32 = smoothstep(0.32, 0.72, densB) * (1.0 - smoothstep(0.62, 0.92, densA));
        var conifer: vec3f = mix(vec3f(0.009, 0.018, 0.009), vec3f(0.165, 0.215, 0.058), sq(spray));
        conifer *= (0.57 + 0.93 * uniforms.foliage) * (0.58 + 0.81 * needle);
        conifer += vec3f(0.71, 0.61, 0.153) * rimLit * sq(needle) * (0.28 + 0.95 * glow) * (0.57 + spray);
        let crownMist: vec3f = mix(vec3f(0.113, 0.171, 0.199), vec3f(0.419, 0.367, 0.271), glow);
        conifer = mix(conifer, crownMist, (0.14 + 0.26 * sat(uniforms.mist)) * (1.0 - 0.35 * densA));
        let cover: f32 = sat(max(densA * 0.90, densB * 0.78) * (1.0 - 0.64 * skyHole)) * (1.0 - sunGap * 0.62);
        col = mix(col, conifer, cover * crownW);
    }

    // Eight seam-free 360-degree cylindrical redwood forest rings around the ravine.
    let ringVis: f32 = (1.0 - smoothstep(0.58, 0.86, dir.y)) * smoothstep(-0.38, -0.04, dir.y);
    var scattered: vec3f = vec3f(0.0);
    var trans: f32 = 1.0;
    if (ringVis > 0.0) {
        let safeHoriz: f32 = max(0.26, horiz);
        var footprint: f32 = 0.93 / min(uniforms.resolution.y, uniforms.resolution.x * 1.24);
        if (rigChanged()) { footprint *= rigFov(); }
        let flank: f32 = sq(hz.x);
        let zPhase: f32 = sin(eye.z * 0.2617993878) * 0.08;
        for (var j: i32 = 0; j < 8; j++) {
            let f: f32 = f32(j);
            let rad: f32 = 31.0 + 4.8 * f;
            let slots: f32 = 54.0 + 8.0 * f;
            let spacing: f32 = 6.28318530718 * rad / slots;
            let py: f32 = eye.y + dir.y * (rad / safeHoriz);
            let w: f32 = footprint * rad / safeHoriz;
            let haze: f32 = smoothstep(29.0, 74.0, rad);
            let opacity: f32 = smoothstep(26.0, 35.0, rad) * (1.0 - haze) * ringVis;
            if (opacity <= 0.0) { continue; }

            let topLean: f32 = 0.018 * sin(4.31 * f + 0.31) + 0.0022 * sin(t + 3.07 * f);
            let axis: f32 = uNorm * slots + topLean * py + 0.31 * f + zPhase;
            let idRaw: f32 = floor(axis);
            let id: f32 = idRaw - slots * floor(idRaw / slots);
            let seed: f32 = hash21(vec2i(vec2f(id, f)));
            let tall: f32 = hash21(vec2i(vec2f(id, 71.0 + f)));
            let ridgeN: f32 = fbm4(hz * (2.2 + 0.4 * f) + vec2f(3.1 * f, -2.3 * f));
            let hillBoost: f32 = (2.8 + 4.2 * flank) * (0.65 + 0.70 * ridgeN);
            let bankRise: f32 = 5.2 * flank * (0.55 + 0.70 * ridgeN);
            let height: f32 = 13.5 + 17.5 * tall + hillBoost;
            let wave: f32 = sin(t + 3.19 * seed + 0.251 * py);
            let x: f32 = (fract(axis) - 0.42 - 0.16 * seed) * spacing + 0.031 * wave;
            let y: f32 = height - py;
            if (y < -0.37) { continue; }

            let ringC: vec2f = hz * (7.5 + 1.4 * f) + vec2f(3.7 * f, -2.9 * f);
            let needles: f32 = 1.0 - smoothstep(0.027, 0.113, w);
            let twig: f32 = noise2(ringC * 2.8 + vec2f(0.0, 2.85 * y) + vec2f(f));
            let fine: f32 = noise2(ringC * 9.2 + vec2f(0.0, 11.4 * y + 0.011 * wave));
            let strand: f32 = mix(0.5, fine, needles);
            let wind: f32 = sin(3.11 * seed + t + 0.37 * y);
            let bough: f32 = noise2(ringC * 1.3 + vec2f(0.0, y * 0.713 + 4.31 * f));
            let dx: f32 = abs(x + 0.039 * (bough - 0.5) + 0.017 * wind);
            let bole: f32 = 0.045 + sat(y / height) * (0.175 + 0.135 * seed);
            let trunk: f32 = (1.0 - smoothstep(0.0, 0.001 + 2.0 * w, dx - bole + w)) * smoothstep(0.0, 0.001 + 2.0 * w, y + w);

            var tier: f32 = (y - dx * (0.461 + 0.37 * seed) + 0.137 * sin(3.17 * dx + 7.19 * seed) + 0.47 * twig + 0.21 * strand + 0.917 * bough) * (1.311 + 0.637 * seed);
            tier += 0.371 * step(0.0, x) + 7.19 * seed;
            let branch: f32 = noise2(vec2f(tier - 0.5, f + id * 17.0 + 63.0 * smoothstep(-0.091, 0.091, x)));
            var spread: f32 = spacing * (0.095 + 0.165 * branch + 0.15 * bough + 0.035 * seed);
            spread *= 0.057 + 0.943 * smoothstep(0.0, 6.27 + 6.11 * seed, y + 0.3);
            let radial: f32 = dx / max(0.053, spread);
            let droop: f32 = abs(fract(tier) - 0.5);
            let thickness: f32 = 0.379 - 0.231 * radial + 0.573 * (twig - 0.39) + 0.533 * (strand - 0.49) + 0.359 * (bough - 0.509);
            let reach: f32 = max(dx - spread, dx - 0.36 * spacing);
            let dist: f32 = max(reach, max(droop - thickness, -y));
            let softness: f32 = 0.033 + 1.69 * w;
            var crown: f32 = 1.0 - smoothstep(0.0, 2.0 * softness, dist + softness);
            crown *= 1.0 - smoothstep(0.31, 0.39, dx / spacing);

            let bedLine: f32 = 0.25 + bankRise + 0.85 * noise2(ringC * 1.9 + vec2f(0.0, py * 0.45));
            let under: f32 = 1.0 - smoothstep(0.0, 1.85, py - bedLine);
            let scrub: f32 = smoothstep(0.34, 0.84, 0.61 * strand + 0.59 * twig) * (1.0 - smoothstep(0.0, 1.80, py - bedLine - 0.35));
            let shade: f32 = max(max(under, max(trunk, crown)), scrub);
            let rim: f32 = smoothstep(0.46, 1.053, radial) * crown;

            var green: vec3f = mix(vec3f(0.009, 0.013, 0.007), vec3f(0.171, 0.203, 0.059), twig * twig);
            green *= (0.57 + 0.93 * uniforms.foliage) * (0.58 + 0.81 * strand) * (1.0 - 0.713 * trunk);
            green += vec3f(0.71, 0.61, 0.153) * rim * sq(strand) * glow * (0.57 + twig);
            green += vec3f(0.10, 0.14, 0.036) * scrub * (0.31 + 0.78 * strand) * (1.0 - trunk);
            let air: vec3f = mix(vec3f(0.113, 0.171, 0.199), vec3f(0.419, 0.367, 0.271), glow);
            green = mix(green, air, (0.031 + 0.74 * haze) * (0.613 + 0.61 * uniforms.mist));
            green *= 1.0 - 0.52 * trunk;
            let alpha: f32 = shade * opacity * (1.0 - sunGap * 0.67);
            scattered += trans * alpha * green;
            trans *= 1.0 - alpha;
            if (trans < 0.001) { break; }
        }
    }
    var res: vec3f = scattered + trans * col;

    // Shadowed mossy ravine floor and distant river mist below the horizon.
    if (dir.y < 0.02) {
        let down: f32 = max(0.0, -dir.y);
        let floorUV: vec2f = dir.xz / (0.18 + down);
        let mossN: f32 = fbm4(floorUV * 0.85 + vec2f(2.1, -1.9));
        let fernN: f32 = noise2(floorUV * 4.5 + vec2f(-1.4, 3.2));
        let creekBand: f32 = exp(-48.0 * sq(hz.x)) * (0.50 + 0.50 * noise2(floorUV * vec2f(6.0, 2.2) + vec2f(0.0, sin(t) * 0.2)));
        var floorCol: vec3f = mix(vec3f(0.024, 0.038, 0.032), vec3f(0.068, 0.095, 0.056), sat(0.30 + 0.52 * mossN + 0.22 * fernN));
        floorCol = mix(floorCol, vec3f(0.085, 0.115, 0.118) + vec3f(0.12, 0.11, 0.08) * glow, creekBand * 0.55);
        let mistCol: vec3f = mix(vec3f(0.068, 0.092, 0.095), vec3f(0.19, 0.18, 0.15), glow);
        let bed: vec3f = mix(floorCol, mistCol, 0.34 + 0.50 * exp(-9.0 * down));
        res = mix(bed, res, smoothstep(-0.045, 0.018, dir.y));
    }
    return res;
}

fn evalCanopySky(eye: vec3f, rd: vec3f, sunDir: vec3f, t: f32) -> vec3f {
    let viewW: f32 = sat(timberView());
    if (viewW <= 0.0) { return origEvalCanopySky(eye, rd, sunDir, t); }
    if (viewW >= 1.0) { return evalCanopySky360(eye, rd, sunDir, t); }
    return mix(origEvalCanopySky(eye, rd, sunDir, t), evalCanopySky360(eye, rd, sunDir, t), viewW);
}

fn sdBox(p: vec3f, b: vec3f) -> f32 {
    var q: vec3f = abs(p) - b;
    return length(max(q, vec3f(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

fn trestleFrame(p: vec3f) -> vec3f {
    var z: f32 = (wrapMod(p.z-0.45*p.x-1.5,PERIOD_Z)-12.0)*0.9119215;
    return vec3f(p.x*1.0965856+0.45*z,p.y,z);
}

// Square timbers, through-bolted sway braces and low stone footings.
fn timberField(q: vec3f) -> vec2f {
    var slab: f32 = max(abs(q.z)-1.48,max(-0.34-q.y,q.y-6.78));
    if (slab>0.35) { return vec2f(slab,1.0); }
    var x: f32 = abs(q.x);
    var z: f32 = abs(q.z);
    var y: f32 = q.y;
    // Nothing occupies the nave below the low chord. Its nearest
    // possible contacts are the footings and the overhead bearer.
    var clearSpan: f32 = min(2.38-x,4.24-y);
    if (clearSpan>0.18) { return vec2f(clearSpan,1.0); }
    var post: f32 = min(abs(x-3.35),abs(x-7.88));
    var local: f32 = abs(post-0.74);
    var deck: f32 = max(abs(y-6.14)-0.176,abs(z-0.64)-0.15);
    var ties: f32 = sdBox(vec3f(wrapMod(q.x,0.36)-0.18,y-6.40,z),vec3f(0.107,0.083,1.065));
    var rails: f32 = max(abs(y-6.554)-0.077,abs(z-0.55)-0.045);
    var cap: f32 = sdBox(vec3f(local,y-5.86,z),vec3f(0.163,0.133,1.18));
    var bearer: f32 = max(abs(y-4.35)-0.095,abs(z-0.89)-0.093);
    var low: f32 = max(2.48-x,max(abs(y-2.35)-0.097,abs(z-1.04)-0.095));
    var beam: f32 = min(min(deck,ties),min(cap,min(low,bearer)));
    var offset: f32 = 1.245-y*0.086;
    var uprights: f32 = min(abs(z-0.32),abs(z-offset));
    var pier: f32 = sdBox(vec3f(post,y-0.085,z),vec3f(0.897,0.372,1.307))-0.024;
    var sill: f32 = sdBox(vec3f(post,y-0.505,z),vec3f(0.937,0.051,1.377))-0.021;
    pier = min(pier,sill);
    var braceDistance: f32 = 45.0;
    var cull: f32 = max(post-0.96,max(-y,y-6.13));
    if (cull<0.25) {
        var leg: f32 = sdBox(vec3f(local,y-3.05,uprights),vec3f(0.111,3.05,0.108));
        var yBrace: f32 = wrapMod(y-0.35,2.0)-1.0;
        var diagonal: f32 = abs(abs(yBrace)*0.74-post)*0.802;
        var brace: f32 = max(diagonal-0.067,abs(z-offset-0.132)-0.050);
        braceDistance = max(brace,max(max(0.38-y,y-5.97),post-0.82));
        beam = min(beam,leg);
        var crossCap: f32 = sdBox(vec3f(local,yBrace,z),vec3f(0.084,0.080,offset));
        beam = min(beam,max(crossCap,max(0.64-y,y-5.51)));
    } else {
        beam = min(beam,cull);
    }
    var panel: f32 = wrapMod(x+0.655,1.31)-0.655;
    var diagonal: f32 = abs(abs(y-5.21)*0.795-abs(panel))*0.782;
    var king: f32 = min(abs(x-1.31),abs(x-2.62));
    var truss: f32 = max(max(4.34-y,y-6.04),max(x-2.68,abs(z-0.804)-0.082));
    beam = min(beam,max(truss,king-0.076));
    var trussWood: f32 = max(truss,diagonal-0.066);
    var sideX: f32 = abs(x-5.61);
    var sideDiag: f32 = abs(sideX-abs(wrapMod(y-0.35,2.0)-1.0)*1.49)*0.555;
    var sideBrace: f32 = max(abs(z-offset)-0.081,max(sideDiag-0.063,sideX-1.54));
    var sideWood: f32 = max(sideBrace,max(0.43-y,y-5.82));
    var best: vec2f = vec2f(beam,1.0);
    if (braceDistance<best.x) { best = vec2f(braceDistance,1.1); }
    if (trussWood<best.x) { best = vec2f(trussWood,1.2); }
    if (sideWood<best.x) { best = vec2f(sideWood,1.3); }
    if (pier<best.x) { best = vec2f(pier,2.0); }
    if (rails<best.x) { best = vec2f(rails,3.0); }
    return best;
}

fn mapTrestle(p: vec3f) -> vec2f {
    return timberField(trestleFrame(p));
}

fn shadeTrestleTimber(p: vec3f, n: vec3f, ray: vec3f, matId: f32, sunDir: vec3f) -> vec3f {
    var wAmt: f32 = 0.58 + 0.68 * sat(uniforms.warmth);
    var fBoost: f32 = 0.58 + 0.85 * sat(uniforms.foliage);
    var pzLin: f32 = p.z;
    var q: vec3f = trestleFrame(p);
    var joint: f32 = min(min(abs(p.y-2.35),abs(p.y-4.35)),abs(p.y-6.05));
    var post: f32 = min(abs(abs(q.x)-3.35),abs(abs(q.x)-7.88));
    var panel: f32 = abs(post-0.74);
    var wood: vec2f = vec2f(q.x+p.y,12.0*q.z+p.y*17.0);
    if (panel<0.136 && joint>0.11 && p.y<5.84) { wood = vec2f(p.y,17.0*q.x+15.0*q.z); }
    // Follow the long fibers of each diagonal, including the slant of the bent.
    var deckZ: f32 = abs(q.z)-1.245+p.y*0.086;
    var braceY: f32 = abs(wrapMod(p.y-0.35,2.0)-1.0);
    if (matId>1.05 && matId<1.15) { wood = vec2f(p.y,(post-0.74*braceY)*25.0+deckZ*14.0); }
    if (matId>1.15 && matId<1.25) {
        var u: f32 = abs(wrapMod(abs(q.x)+0.655,1.31)-0.655);
        wood = vec2f(q.x,(u-0.795*abs(p.y-5.21))*20.0+abs(q.z)*18.0);
    }
    if (matId>1.25 && matId<1.35) { wood = vec2f(q.x,(abs(abs(q.x)-5.61)-braceY*1.49)*14.0+deckZ*16.0); }
    var plankGrain: f32 = fbm4(wood+vec2f(0.0,0.8*noise2(q.xy)));
    var pulp: f32 = noise2((q.xy+q.zy)*63.0);
    var fineFiber: f32 = noise2(wood*vec2f(2.6,4.1))*0.63+pulp*0.37;
    var mossPatch: f32 = smoothstep(0.28, 0.76, n.y) * smoothstep(0.34, 0.74, noise2Z(vec2f(p.x * 4.2, pzLin * 4.0), 96.0));

    // Iron gusset plate bolt heads spaced rhythmically near timber joints (y ~ 2.35, 4.35, 6.05)
    var heel: f32 = min(panel,abs(abs(q.x)-1.31));
    var boltCell: f32 = length(vec2f(heel,joint));
    var boltHead: f32 = 1.0-smoothstep(0.022,0.037,boltCell);
    var plate: f32 = 1.0-smoothstep(0.083,0.098,max(heel,joint));
    var albedo: vec3f = vec3f(0.14);
    if (matId < 1.5) {
        // Silvery weathered creosote-aged coastal redwood bridge timbers with deep bark-brown fissures
        var agedShadow: vec3f = vec3f(0.018, 0.015, 0.012);
        var silverTimber: vec3f = vec3f(0.185, 0.161, 0.135);
        albedo = mix(agedShadow, silverTimber, smoothstep(0.19,0.89,plankGrain * 0.65 + fineFiber * 0.35));
        albedo = mix(albedo, vec3f(0.055, 0.135, 0.026) * fBoost, mossPatch * 0.62);
        // Rusted dark iron tie-bolts at truss intersections
        albedo = mix(albedo, vec3f(0.027,0.025,0.022)+vec3f(0.22,0.165,0.11)*boltHead,plate);
    } else if (matId < 2.5) {
        // Damp mossy poured-concrete creek pier footing darkened near waterline
        var damp: f32 = 1.0 - smoothstep(0.0, 0.65, p.y);
        var field: vec2f = (q.xy+q.zy+vec2f(0.0,0.71*q.z))*6.5;
        var gravel: f32 = fbm4(field);
        albedo = mix(vec3f(0.059,0.064,0.063),vec3f(0.266,0.257,0.226),gravel);
        albedo *= 0.42+0.77*pulp+0.34*noise2(field*6.7);
        albedo = mix(albedo, vec3f(0.059,0.087,0.027)*(0.47+0.99*pulp) * fBoost, smoothstep(0.38,0.67,gravel+0.18*damp-0.092*pulp)*(0.75+0.23*mossPatch));
        albedo *= mix(1.0, 0.58, damp);
    } else {
        // Weathered rusted-flank steel railroad track with silver polished crown
        var crown: f32 = smoothstep(0.65, 0.95, n.y);
        albedo = mix(vec3f(0.11, 0.062, 0.034), vec3f(0.32, 0.34, 0.36), crown);
    }

    var ndl: f32 = sat(dot(n, sunDir));
    var rim: f32 = pow(1.0 - sat(dot(n, -ray)), 2.8) * smoothstep(-0.05, 0.88, dot(ray, sunDir) + 0.32);
    var amb: vec3f = mix(vec3f(0.078,0.091,0.108),vec3f(0.48,0.51,0.54), sat(n.y * 0.5 + 0.5));
    var occlusion: f32 = sat(mapTrestle(p+n*0.18).x*6.2);
    var sunPath: f32 = sat(mapTrestle(p+sunDir*0.28).x*6.4);
    if (rigChanged() && ndl>0.0 && sunPath>0.0) {
        // Track the light through the lattice to the sunward edge of the deck.
        var visibility: f32 = 1.0;
        var dist: f32 = 0.046;
        for (var k: i32 = 0; k<14; k++) {
            if (q.z+0.82*dist>1.43 || p.y+dist*sunDir.y>6.65) { break; }
            var gap: f32 = mapTrestle(p+n*0.012+sunDir*dist).x;
            visibility = min(visibility,sat(13.0*gap/dist));
            if (visibility<0.001) { break; }
            dist += max(0.012,0.91*gap);
        }
        sunPath *= mix(1.0,visibility,timberView());
    }
    amb *= 0.47+0.53*occlusion;
    var sunLit: vec3f = vec3f(1.85,1.38,0.74)*ndl*wAmt*sunPath*(0.22+1.27*dapple(p,sunDir));
    return albedo * (amb + sunLit) + vec3f(0.95, 0.72, 0.36) * rim * wAmt * 0.035;
}

fn traceTrestle(eye: vec3f, ray: vec3f, tMax: f32, sunDir: vec3f) -> vec4f {
    var tm: f32 = 0.025;
    // Clip against the repeating bridge in its skewed local frame.
    var vz: f32 = (ray.z-0.45*ray.x)*0.9119215;
    var period: f32 = PERIOD_Z*0.9119215;
    var vzSign: f32 = 2.0*step(0.0,vz)-1.0;
    var forward: f32 = abs(vz);
    var toBand: f32 = 0.0;
    var endBand: f32 = 0.0;
    var originZ: f32 = trestleFrame(eye).z*vzSign;
    var midZ: f32 = 0.0;
    if (forward<0.00001 && abs(originZ)>1.52) { return vec4f(0.0,0.0,0.0,180.0); }
    for (var i: i32 = 0; i < 180; i++) {
        if (i>=96+i32(84.0*timberView())) { break; }
        if (tm>=endBand) {
            var phaseZ: f32 = originZ+tm*forward;
            var center: f32 = period*floor((phaseZ+period-1.52)/period);
            if (phaseZ>=center+1.52) { center += period; }
            midZ = (originZ-center)*vzSign;
            toBand = (center-1.52-originZ)/max(forward,0.00001);
            endBand = (center+1.52-originZ)/max(forward,0.00001);
            tm = max(tm,toBand);
        }
        if (tm >= tMax) { break; }
        var p: vec3f = eye + ray * tm;
        if (p.y > 6.76 && ray.y > 0.0) { break; }
        var localZ: f32 = midZ+tm*vz;
        var coord: vec3f = vec3f(p.x*1.0965856+0.45*localZ,p.y,localZ);
        var res: vec2f = timberField(coord);
        var hitEps: f32 = 0.0018 + 0.00022 * tm;
        if (res.x < hitEps) {
            var e: f32 = 0.005;
            var d0: f32 = res.x;
            var n: vec3f = normalize(vec3f(
                mapTrestle(p + vec3f(e, 0.0, 0.0)).x - d0,
                mapTrestle(p + vec3f(0.0, e, 0.0)).x - d0,
                mapTrestle(p + vec3f(0.0, 0.0, e)).x - d0
           ) + vec3f(1e-6));
            return vec4f(shadeTrestleTimber(p,n,ray,res.y,sunDir),tm);
        }
        tm += max(0.002, res.x * 0.93);
    }
    return vec4f(0.0,0.0,0.0,180.0);
}

// A single stem position for bark and crown, including the deck clearing.

// Trace towering furrowed coastal redwood trunks flanking the ravine.
fn traceRedwoods(eye: vec3f, ray: vec3f, tMax: f32, sunDir: vec3f, isRefl: bool) -> vec4f {
    var outT: f32 = tMax;
    var outCol: vec3f = vec3f(0.0);
    var winner: vec4f = vec4f(0.0);
    var shape: vec2f = vec2f(0.0);
    if (ray.z<0.04 && !rigChanged()) { return vec4f(0.0,0.0,0.0,180.0); }
    var heading: f32 = 2.0*step(0.0,ray.z)-1.0;
    var depthRate: f32 = max(0.00001,abs(ray.z));

    var wAmt: f32 = 0.55 + 0.70 * sat(uniforms.warmth);
    var fBoost: f32 = 0.55 + 0.85 * sat(uniforms.foliage);
    var moved: bool = rigChanged();
    var movement: f32 = timberView();
    var rowStep: f32 = 4.0;
    var pzStart: f32 = eye.z;
    var r0: f32 = floor(pzStart / rowStep);
    var maxRows: i32 = 10;
    if (isRefl) { maxRows = 8; }
    if (moved) { maxRows = 11; }

    for (var rk: i32 = 0; rk < 11; rk++) {
        if (rk >= maxRows) { break; }
        var rIdx: f32 = r0+heading*f32(rk);
        if (moved) { rIdx -= heading; }
        var rowZ: f32 = (rIdx + 0.5) * rowStep;
        var rowDepth: f32 = (rowZ-eye.z)*heading;
        if (moved) {
            if (rowDepth< -2.95) { continue; }
        } else if (rowDepth< -1.2 || rowDepth>34.0) { continue; }
        if (rowDepth-2.95 > depthRate*outT) { break; }
        var approxT: f32 = rowDepth/depthRate;
        if (depthRate<0.04) { approxT = max(2.0,approxT); }

        var rMod: f32 = wrapMod(rIdx, 6.0);
        var rpz: f32 = rowZ;
        var cx: f32 = creekCenterX(rpz);
        var approxP: vec3f = eye + ray * approxT;
        var side: f32 = 2.0*step(cx,approxP.x)-1.0;

        for (var ci: i32 = 0; ci < 4; ci++) {
            if (!moved && (ci>=2 || (isRefl && ci>0))) { break; }
            if (ci==2) { side = -side; }
            var tree: vec4f = textureLoad(trunksTex,vec2i((ci%2)+i32(side+1.0),i32(rMod)),0);
            if (tree.w<=0.0) { continue; }
            var tx: f32 = tree.x;
            var tz: f32 = tree.z+(rIdx-rMod)*4.0;
            var h1: f32 = tree.y;
            var h2: f32 = (tz-rowZ)/2.1+0.5;
            var h3: f32 = (tree.w-0.44)/0.34;
            var rad: f32 = tree.w;
            if (isRefl && (ci%2)==1) {
                rad *= movement;
                if (rad<0.003) { continue; }
            }
            var radBound: f32 = rad * 1.69;
            if (isRefl) { radBound = rad; }
            if (moved) { radBound = mix(radBound,max(radBound,max(1.605*rad+0.07,0.865*rad+0.75)),movement); }
            var oc: vec2f = eye.xz - vec2f(tx, tz);
            var qa: f32 = dot(ray.xz, ray.xz);
            if (qa < 1e-5 && !moved) { continue; }
            var qb: f32 = dot(oc, ray.xz);
            var qc: f32 = dot(oc, oc) - radBound * radBound;
            var disc: f32 = qb * qb - qa * qc;
            var tNear: f32 = 0.025;
            var tFar: f32 = outT;
            if (qa>1e-10) {
                if (disc < 0.0) { continue; }
                var sDisc: f32 = sqrt(disc);
                tNear = max(0.25, (-qb - sDisc) / qa);
                if (moved) { tNear = max(mix(0.25,0.025,movement),(-qb-sDisc)/qa); }
                tFar = min(outT, (-qb + sDisc) / qa);
            } else if (qc>0.002) { continue; }
            if (tNear >= tFar) { continue; }

            var ht: f32 = -1.0;
            var leanSlope: f32 = (h2 - 0.5) * 0.042;
            var leanZ: f32 = (h1 - 0.5) * 0.024;
            if (isRefl && movement<0.00001) {
                ht = tNear;
            } else {
                // Refine intersection against organically leaning, buttress-flared coastal redwood trunk.
                var stepT: f32 = tNear;
                for (var k: i32 = 0; k < 42; k++) {
                    if (k>=13+i32(29.0*movement)) { break; }
                    if (stepT > tFar) { break; }
                    var sp: vec3f = eye + ray * stepT;
                    var py: f32 = max(0.0, sp.y - 0.15);
                    var center: vec2f = vec2f(tx + leanSlope * py + 0.06 * sin(py * 0.65 + h1 * 8.0), tz + leanZ * py);
                    if (isRefl) { center = mix(vec2f(tx,tz),center,movement); }
                    var rel: vec2f = sp.xz - center;
                    var angS: f32 = atan2(rel.y, rel.x);
                    var flare: f32 = 0.56 * exp(-py * 0.85) * (0.64 + 0.36 * cos(angS * 5.0 + h1 * 14.0));
                    var flute: f32 = 0.045 * sin(angS * 9.0 + py * 0.5 + h3 * 10.0);
                    var rEff: f32 = rad * (1.0 + flare + flute - 0.018 * min(py, 10.0));
                    if (isRefl) { rEff = mix(rad,rEff,movement); }
                    var dCyl: f32 = length(rel) - rEff;
                    if (moved) { dCyl = max(dCyl,max(-0.5-sp.y,sp.y-28.0)); }
                    if (dCyl <= 0.006) {
                        ht = stepT;
                        break;
                    }
                    if (moved) {
                        var speed: f32 = sqrt(qa) + abs(ray.y)*(0.11+0.4*exp(-0.85*py));
                        if (sp.y>28.0 || sp.y< -0.5) { speed = max(speed,abs(ray.y)); }
                        stepT += mix(max(0.012,dCyl*0.84),max(0.006,dCyl*0.78/speed),movement);
                    } else { stepT += max(0.012, dCyl * 0.84); }
                }
            }
            if (ht<0.0 || (!moved && ht <= 0.25) || ht >= outT) { continue; }

            var hp: vec3f = eye + ray * ht;
            if (!moved && (hp.y < -0.5 || hp.y > 28.0)) { continue; }

            winner = vec4f(tx,tz,leanSlope,leanZ);
            shape = vec2f(h1,rad);
            outT = ht;
        }
    }
    if (outT<tMax) {
        var hp: vec3f = eye + ray*outT;
        var tx: f32 = winner.x;
        var tz: f32 = winner.y;
        var leanSlope: f32 = winner.z;
        var leanZ: f32 = winner.w;
        var h1: f32 = shape.x;
        var rad: f32 = shape.y;
        var hpy: f32 = max(0.0,hp.y-0.15);
        var hCenter: vec2f = vec2f(tx + leanSlope * hpy + 0.06 * sin(hpy * 0.65 + h1 * 8.0), tz + leanZ * hpy);
        var buttressSlope: f32 = 0.48 * rad * exp(-hpy * 0.85);
        var n: vec3f = normalize(vec3f(hp.x - hCenter.x, buttressSlope, hp.z - hCenter.y));
        var ang: f32 = atan2(n.z, n.x);
        if (moved && hp.y>=27.994) { n = vec3f(0.0,1.0,0.0); }
        // Deep vertical fibrous redwood bark ridges and warm cinnamon furrows.
        var u: f32 = ang/TAU+0.5;
        var run: f32 = u+0.011*(noise2Z(vec2f(hp.y*0.67,u*26.0),26.0)-0.5);
        var furrow: f32 = fbm3Z(vec2f(hp.y*0.85+h1*123.0,run*51.0),51.0);
        var fineBark: f32 = noise2Z(vec2f(hp.y*7.8,run*258.0),258.0);
        var ridge: f32 = smoothstep(0.24,0.67,0.78*furrow+fineBark*0.22);
        var slope: f32 = noise2Z(vec2f(hp.y*0.85+h1*123.0,run*51.0+0.16),51.0);
        slope -= noise2Z(vec2f(hp.y*0.85+h1*123.0,run*51.0-0.16),51.0);
        var nBump: vec3f = normalize(n+vec3f(-n.z,0.0,n.x)*(slope*4.3+0.47*(fineBark-0.5)));
        var barkDark: vec3f = vec3f(0.023,0.014,0.011);
        var barkCinn: vec3f = vec3f(0.214,0.126,0.078);
        var barkCol: vec3f = mix(barkDark, barkCinn, ridge);
        var baseMoss: f32 = (1.0 - smoothstep(0.4, 2.8, hp.y)) * smoothstep(0.38, 0.76, fineBark);
        barkCol = mix(barkCol, vec3f(0.036, 0.095, 0.022) * fBoost, baseMoss * 0.72);

        var ndl: f32 = sat(dot(nBump,sunDir))*(0.12+1.36*dapple(hp,sunDir))*smoothstep(-0.46,0.28,dot(n,sunDir));
        var rim: f32 = pow(1.0 - sat(dot(nBump, -ray)), 2.5) * smoothstep(-0.1, 0.9, dot(ray, sunDir) + 0.3);
        var amb: vec3f = vec3f(0.23,0.24,0.23) * (0.45 + 0.55 * smoothstep(0.0, 5.0, hp.y));
        var sunLit: vec3f = vec3f(1.85, 1.24, 0.62) * ndl * wAmt * (0.45 + 0.55 * smoothstep(1.0, 6.0, hp.y));
        var col: vec3f = barkCol * (amb + sunLit) + vec3f(0.85, 0.54, 0.24) * rim * wAmt * 0.032;

        outCol = col;
    }
    return vec4f(outCol,outT);
}

// Sample both layers on the same footprint for the wet contact line.

fn shotOrigin() -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var zScroll: f32 = fract(uniforms.travel)*PERIOD_Z;
    var swayX: f32 = (sat(uniforms.drift)-0.5)*1.45+0.14*sin(t);
    var altY: f32 = 1.27+(sat(uniforms.altitude)-0.5)*0.75+0.04*cos(2.0*t);
    return vec3f(creekCenterX(zScroll)+swayX,altY,zScroll);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    var center: f32 = creekCenterX(eye.z);
    var lateral: f32 = eye.x-center;
    var beyond: f32 = max(0.0,abs(lateral)-1.85);
    var crossBank: f32 = min(1.85,abs(lateral))+beyond/(1.0+0.23*beyond);
    eye.x = center+sign(lateral)*crossBank;
    var floorY: f32 = 0.43+0.47*smoothstep(0.69,2.0,crossBank)+1.9*smoothstep(1.8,4.97,crossBank)+3.5*smoothstep(4.5,7.13,crossBank);
    eye.y = max(eye.y,mix(0.39,floorY,timberView()));
    return eye;
}

fn slopeAt(p: vec2f, layer: i32) -> vec3f {
    var e: vec2f = vec2f(0.017,0.0);
    var x: f32 = channelAt(p-e.xy)[layer]-channelAt(p+e.xy)[layer];
    var z: f32 = channelAt(p-e.yx)[layer]-channelAt(p+e.yx)[layer];
    return normalize(vec3f(x,2.0*e.x,z));
}

fn shadeRavine(p: vec3f, ray: vec3f, sunDir: vec3f) -> vec3f {
    var bed: vec4f = channelAt(p.xz);
    var n: vec3f = slopeAt(p.xz,0);
    var side: f32 = abs(p.x-creekCenterX(p.z));
    var q: vec2f = p.xz+vec2f(0.36,0.82)*p.y;
    var patches: f32 = fbm3Z(q*2.0,48.0);
    var ridges: f32 = noise2Z(q*17.0,408.0);
    var flecks: f32 = noise2Z(q*95.0,2280.0);
    var motion: f32 = timberView();
    if (motion>0.0) {
        var footprint: f32 = rigFov()*length(p-camera())/(min(uniforms.resolution.x,uniforms.resolution.y)*max(0.21,abs(dot(n,ray))));
        flecks = mix(flecks,0.5,0.87*motion*smoothstep(0.003,0.017,footprint));
        ridges = mix(ridges,0.5,0.51*motion*smoothstep(0.021,0.071,footprint));
    }
    var wet: f32 = 1.0-smoothstep(0.0,0.11,p.y-bed.y);
    var rock: f32 = smoothstep(0.016,0.067,bed.w);
    var moss: f32 = smoothstep(0.38,0.73,patches*0.65+0.19*ridges+0.19*flecks);
    moss *= smoothstep(0.12,0.83,n.y)*(1.0-wet)*smoothstep(1.4,2.33,side);
    var duff: f32 = (1.0-rock)*smoothstep(1.64,2.7,side);
    var stone: vec3f = mix(vec3f(0.044,0.053,0.063),vec3f(0.247,0.213,0.17),sq(bed.z));
    stone *= (0.53+0.72*patches+0.47*flecks);
    var base: vec3f = mix(stone,vec3f(0.106,0.065,0.032)*(0.28+1.32*flecks),duff);
    base = mix(base,vec3f(0.112,0.149,0.047)*(0.56+0.76*uniforms.foliage)*(0.28+1.18*flecks),moss);
    var gn: vec3f = normalize(n+0.37*vec3f(ridges-0.5,0.0,flecks-0.5));
    var lit: f32 = dapple(p,sunDir);
    var ao: f32 = (0.37+0.63*sat(n.y))*(0.56+0.44*smoothstep(0.0,0.081,bed.w));
    var diffuse: vec3f = vec3f(0.52,0.56,0.55)*ao+vec3f(2.52,1.91,1.05)*sat(dot(gn,sunDir))*(0.075+lit)*(0.46+uniforms.warmth);
    var refl: vec3f = reflect(ray,gn);
    var spec: f32 = pow(sat(dot(refl,sunDir)),27.0);
    var sky: f32 = sq(1.0-sat(dot(gn,-ray)))*sat(refl.y);
    return base*diffuse*(1.0-0.45*wet)+vec3f(0.49,0.62,0.81)*sky*wet+vec3f(0.98,0.77,0.51)*spec*(0.066+lit)*(wet+0.11);
}

fn structures(eye: vec3f, ray: vec3f, limit: f32, sunDir: vec3f, bounce: bool) -> vec4f {
    var trunks: vec4f = traceRedwoods(eye,ray,limit,sunDir,bounce);
    var bridge: vec4f = traceTrestle(eye,ray,trunks.a,sunDir);
    if (bridge.a<trunks.a) { return bridge; }
    return trunks;
}

fn shadeCreekWater(p: vec3f, ray: vec3f, t: f32, sunDir: vec3f) -> vec3f {
    var wn: vec3f = slopeAt(p.xz,1);
    var bounce: vec3f = reflect(ray,wn);
    bounce.y = max(0.02,bounce.y);
    bounce = normalize(bounce);
    var origin: vec3f = p+vec3f(0.0,0.023,0.0);
    var b: f32 = terrain(origin,bounce,24.0,0);
    var hit: vec4f = structures(origin,bounce,min(24.0,b),sunDir,true);
    var reflected: vec3f = hit.rgb;
    if (hit.a>=24.0) { reflected = evalCanopySky(origin,bounce,sunDir,t); }
    else {
        if (hit.a==b) { reflected = shadeRavine(origin+b*bounce,bounce,sunDir); }
    }
    var ripple: f32 = smoothstep(0.015,0.143,length(wn.xz));
    var decayed: vec3f = reflected/(vec3f(1.0)+0.59*reflected);
    reflected = mix(reflected,decayed,0.21+0.54*ripple);
    return reflected;
}

// Solve the rib curvature in the local frond frame. Invert the oblique
// leaflet pitch so the mask and venation track the very same pinna.

fn draw(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(groveTex,0));
    // Map the reduced ray to the center of one full-resolution sample.
    let raster = max((size*vec2i(345))/vec2i(1000),vec2i(1));
    let sampleCell = vec2i(uv*vec2f(raster));
    let px = ((sampleCell*vec2i(2)+vec2i(1))*size)/(raster*vec2i(2));
    var depth: f32 = textureLoad(groveTex,px,0).w;
    var pixelUv: vec2f = (vec2f(px)+vec2f(0.5))/vec2f(size);
    var res: vec2f = vec2f(textureDimensions(groveTex,0));
    var film: vec2f = (pixelUv - vec2f(0.5)) * res / min(res.y, res.x * 1.24);
    var t: f32 = fract(uniforms.time) * TAU;
    var zScroll: f32 = fract(uniforms.travel) * PERIOD_Z;

    var swayX: f32 = (sat(uniforms.drift) - 0.5) * 1.45 + 0.14 * sin(t);
    var eye: vec3f = camera();
    var lookAt: vec3f = vec3f(creekCenterX(zScroll + 14.0) + swayX * 0.25, 2.77 + (sat(uniforms.altitude) - 0.5) * 0.35, 16.0+zScroll);
    var fwd: vec3f = normalize(lookAt - shotOrigin());
    var right: vec3f = normalize(cross(vec3f(0.0, 1.0, 0.0), fwd));
    var up: vec3f = cross(fwd, right);
    var ray: vec3f = normalize(fwd * 1.084 + right * film.x + up * film.y);
    if (rigChanged()) {
        ray = rigDirection(normalize(fwd * 1.084 + rigFov() * (right * film.x + up * film.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
    }

    var sunDir: vec3f = normalize(vec3f(-0.34, 0.558, 0.79));

    if (depth<0.0) {
        return vec4f(shadeCreekWater(eye-ray*depth,ray,t,sunDir),-depth);
    }
    if (depth<=23.0) {
        var farD: f32 = 0.0;
        for (var i: i32 = 0; i<25; i++) {
            var tap: vec2i = px+vec2i(i%5-2,i/5-2);
            farD = max(farD,textureLoad(groveTex,clamp(tap,vec2i(0),size-vec2i(1)),0).w);
        }
        if (farD<=23.0) { return vec4f(0.0,0.0,0.0,-1.0); }
    }
    return vec4f(evalCanopySky(eye,ray,sunDir,t),0.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
