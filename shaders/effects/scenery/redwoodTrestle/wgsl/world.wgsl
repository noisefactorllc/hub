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
@group(0) @binding(2) var frondsTex: texture_2d<f32>;
@group(0) @binding(3) var bowerTex: texture_2d<f32>;
@group(0) @binding(4) var visibilityTex: texture_2d<f32>;
@group(0) @binding(5) var airTex: texture_2d<f32>;
@group(0) @binding(6) var bounceTex: texture_2d<f32>;
@group(0) @binding(7) var landTex: texture_2d<f32>;
@group(0) @binding(8) var peakTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;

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

fn origApplyForestAtmosphere(uv: vec2f, eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32, sunDir: vec3f) -> vec3f {
    var dist: f32 = min(depth,34.0);
    var fog: f32 = 1.0-exp(-dist*(0.003+0.008*sat(uniforms.mist)));
    var fogColor: vec3f = mix(vec3f(0.067,0.084,0.093),vec3f(0.248,0.214,0.181),pow(sat(dot(ray,sunDir)),6.0));
    var color: vec3f = mix(col,fogColor,fog);
    var sz: vec2i = vec2i(textureDimensions(airTex,0));
    var adr: vec2f = uv*vec2f(sz)-vec2f(0.5);
    var px: vec2i = vec2i(floor(adr));
    var top: vec2i = sz-vec2i(1);
    var f: vec2f = fract(adr);
    var a: vec4f = textureLoad(airTex,clamp(px,vec2i(0),top),0);
    var b: vec4f = textureLoad(airTex,clamp(px+vec2i(1,0),vec2i(0),top),0);
    var c: vec4f = textureLoad(airTex,clamp(px+vec2i(0,1),vec2i(0),top),0);
    var d: vec4f = textureLoad(airTex,clamp(px+vec2i(1),vec2i(0),top),0);
    var prefix: vec4f = mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
    var ramp: vec4f = clamp(vec4f(dist/5.73)-vec4f(0.0,1.0,2.0,3.0),vec4f(0.0),vec4f(1.0));
    var scatter: f32 = dot(prefix-vec4f(0.0,prefix.xyz),ramp);
    return color+vec3f(1.0,0.794,0.52)*scatter*uniforms.sunbeams*(0.039+0.049*uniforms.mist)*(0.55+0.65*uniforms.warmth);
}

fn applyForestAtmosphere360(uv: vec2f, eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32, sunDir: vec3f) -> vec3f {
    let dir: vec3f = normalize(ray);
    let dist: f32 = min(depth, 34.0);
    let sunDot: f32 = sat(dot(dir, sunDir));
    let sunGlow: f32 = pow(sunDot, 6.0);
    let upLift: f32 = smoothstep(0.10, 0.68, dir.y);

    // Height-aware aerial perspective so upper canopy crowns blend cleanly into skylight.
    let fogRate: f32 = (0.003 + 0.008 * sat(uniforms.mist)) * (1.0 - 0.42 * upLift);
    let fog: f32 = 1.0 - exp(-dist * fogRate);
    let lowFog: vec3f = mix(vec3f(0.067, 0.084, 0.093), vec3f(0.248, 0.214, 0.181), sunGlow);
    let highFog: vec3f = mix(vec3f(0.16, 0.23, 0.28), vec3f(0.42, 0.37, 0.28), sunGlow);
    let fogColor: vec3f = mix(lowFog, highFog, upLift);
    let color: vec3f = mix(col, fogColor, fog);

    let sz: vec2i = vec2i(textureDimensions(airTex, 0));
    let adr: vec2f = uv * vec2f(sz) - vec2f(0.5);
    let px: vec2i = vec2i(floor(adr));
    let top: vec2i = sz - vec2i(1);
    let f: vec2f = fract(adr);
    let a: vec4f = textureLoad(airTex, clamp(px, vec2i(0), top), 0);
    let b: vec4f = textureLoad(airTex, clamp(px + vec2i(1, 0), vec2i(0), top), 0);
    let c: vec4f = textureLoad(airTex, clamp(px + vec2i(0, 1), vec2i(0), top), 0);
    let d: vec4f = textureLoad(airTex, clamp(px + vec2i(1), vec2i(0), top), 0);
    let prefix: vec4f = mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
    let ramp: vec4f = clamp(vec4f(dist / 5.73) - vec4f(0.0, 1.0, 2.0, 3.0), vec4f(0.0), vec4f(1.0));
    let scatter: f32 = dot(prefix - vec4f(0.0, prefix.xyz), ramp);

    // Forward-weighted Tyndall sunbeam phase + subtle sunlit canyon veil facing the sun.
    let phase: f32 = 0.56 + 0.56 * sq(sunDot);
    let beam: vec3f = vec3f(1.0, 0.794, 0.52) * scatter * phase * uniforms.sunbeams * (0.039 + 0.049 * uniforms.mist) * (0.55 + 0.65 * uniforms.warmth);
    let veilDist: f32 = smoothstep(8.0, 30.0, dist) * (1.0 - smoothstep(0.55, 0.90, dir.y));
    let sunVeil: vec3f = vec3f(0.28, 0.22, 0.12) * pow(sunDot, 8.0) * veilDist * uniforms.sunbeams * (0.25 + 0.55 * sat(uniforms.mist)) * (0.55 + 0.65 * uniforms.warmth);
    return color + beam + sunVeil;
}

fn applyForestAtmosphere(uv: vec2f, eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32, sunDir: vec3f) -> vec3f {
    let viewW: f32 = sat(timberView());
    if (viewW <= 0.0) { return origApplyForestAtmosphere(uv, eye, ray, col, depth, t, sunDir); }
    if (viewW >= 1.0) { return applyForestAtmosphere360(uv, eye, ray, col, depth, t, sunDir); }
    return mix(origApplyForestAtmosphere(uv, eye, ray, col, depth, t, sunDir), applyForestAtmosphere360(uv, eye, ray, col, depth, t, sunDir), viewW);
}

// Square timbers, through-bolted sway braces and low stone footings.

// A single stem position for bark and crown, including the deck clearing.

// Trace towering furrowed coastal redwood trunks flanking the ravine.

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

fn shadeCreekWater(p: vec3f, ray: vec3f, reflected: vec3f, sunDir: vec3f) -> vec3f {
    var wn: vec3f = slopeAt(p.xz,1);
    var bent: vec3f = refract(ray,wn,0.751);
    var deep: f32 = terrain(p,bent,1.35,0);
    var bed: vec3f = p+bent*min(1.35,deep);
    var floorColor: vec3f = shadeRavine(bed,bent,sunDir);
    var caustic: f32 = abs(noise2Z(bed.xz*6.0+wn.xz*3.81,144.0)-0.48);
    floorColor *= vec3f(0.92,0.776,0.51)*(1.0+0.85*exp(-caustic*22.0));
    floorColor = mix(vec3f(0.022,0.032,0.019),floorColor,exp(-min(deep,1.35)*(4.75-3.33*sat(uniforms.water))));
    var bounce: vec3f = reflect(ray,wn);
    bounce.y = max(0.02,bounce.y);
    bounce = normalize(bounce);
    var glint: f32 = pow(sat(dot(bounce,sunDir)),161.0)*(0.22+0.78*dapple(p,sunDir));
    var fres: f32 = 0.069+0.826*pow(1.0-sat(dot(wn,-ray)),4.28);
    return mix(floorColor,reflected,fres)+vec3f(2.5,2.1,1.56)*glint;
}

// Solve the rib curvature in the local frond frame. Invert the oblique
// leaflet pitch so the mask and venation track the very same pinna.
fn pinnae(pos: vec2f, kind: f32, width: f32) -> vec4f {
    var s: f32 = pos.x;
    var id: f32 = fract(kind);
    var y: f32 = pos.y;
    var side: f32 = 2.0*step(0.0,y)-1.0;
    var across: f32 = abs(y);
    var aa: f32 = clamp(width,0.00035,0.009);
    var midrib: f32 = 1.0-smoothstep(0.0011,0.0026+aa,across*(0.56+0.81*s));
    var count: f32 = 17.0+floor(id*11.0);
    var span: f32 = 0.113*pow(max(0.001,sin(3.14159*s)),0.57)*(1.09-0.56*s);
    var k: f32 = 0.48;
    if (kind > 1.0) { count = 13.0+floor(id*8.0); span *= 0.73; k = 0.71; }
    if (kind>2.0) {
        count = 44.0;
        span = (0.094+0.027*sin(25.0*s+id*11.0))*(1.0-s*s);
        k = 0.84;
    }
    if (across > span*1.25+aa && midrib <= 0.0) { return vec4f(0.0); }
    var u: f32 = (s-k*across-0.93*sq(across))*count+0.21*side+0.053*sin(s*94.0+id*47.0);
    var seed: f32 = hash21(vec2i(vec2f(floor(u),floor(kind*317.0)+side)));
    var reach: f32 = across/max(0.001,span*(0.68+0.41*seed));
    var rib: f32 = fract(u)-0.5;
    var halfWidth: f32 = (0.202+0.086*seed)*sqrt(sat(4.0*reach*(1.0-reach)));
    if (kind > 1.0 && kind < 2.0) { halfWidth *= 1.01; }
    var fall: f32 = 1.0-smoothstep(0.71,1.02,reach);
    var cut: f32 = max((abs(rib)-halfWidth)/count,(reach-1.0)*span);
    var blade: f32 = (1.0-smoothstep(-aa,aa,cut))*step(0.046,s)*fall;
    var vein: f32 = exp(-32.0*abs(rib))+0.44*sq(sin(46.0*reach+8.1*abs(rib)));
    if (kind>2.0) {
        var projected: f32 = smoothstep(0.137,0.691,width*count);
        blade = mix(blade,1.81*halfWidth*fall*smoothstep(0.0,0.051,s),projected);
        vein = mix(vein,0.317,projected);
        midrib = max(midrib,1.0-smoothstep(0.003,0.0043+aa,across*(0.55+0.73*s)));
    }
    var coverage: f32 = max(midrib,blade)*smoothstep(0.0,0.066,1.0-s);
    return vec4f(coverage,rib*side,seed,vein+midrib);
}


// Use the first repeat that can reach the ray. The edge of a frond
// may cross the eye plane while the rosette is still behind it.
fn frondShift(lo: f32, hi: f32, heading: f32) -> f32 {
    var farZ: f32 = max(lo*heading,hi*heading);
    return -heading*PERIOD_Z*floor(farZ/PERIOD_Z);
}

fn overlayBankFerns(eye: vec3f, ray: vec3f, scene: vec4f, t: f32, sunDir: vec3f) -> vec4f {
    var hit: vec4f = scene;
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    var coord: vec2f = ray.xy/max(abs(ray.z),0.001)/vec2f(0.04,0.05)+vec2f(64.0,32.0);
    var motion: f32 = timberView();
    var heading: f32 = 2.0*step(0.0,ray.z)-1.0;
    var nearClip: f32 = 0.16;
    var footprint: f32 = 0.64;
    var inAtlas: bool = coord.x>=0.0 && coord.x<128.0 && coord.y>=0.0 && coord.y<64.0 && abs(ray.z)>0.001;
    if (motion>0.0) {
        var slope: vec2f = ray.xy/max(vec2f(0.0000001),abs(ray.xy)+vec2f(abs(ray.z)));
        coord = clamp(vec2f(32.0)+32.0*slope,vec2f(0.0),vec2f(63.999));
        if (heading<0.0) { coord.x += 64.0; }
        inAtlas = true;
        nearClip = mix(0.16,0.005,motion);
        footprint *= rigFov();
    }
    var mask: vec4f = vec4f(4194303.0);
    if (inAtlas) { mask = textureLoad(visibilityTex,vec2i(coord),0); }
    for (var blockId: i32 = 0; blockId < 4; blockId++) {
        var bits: u32 = u32(mask[blockId]);
        for (var member: i32 = 0; member < 22; member++) {
            if (bits==0u) { break; }
            var g: i32 = blockId*22+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
            bits = bits & (bits-1u);
            var leaves: u32 = 32767u;
            if (inAtlas) {
                leaves = u32(textureLoad(visibilityTex,vec2i(coord)+vec2i(0,64*(1+g/4)),0)[g%4]);
            }
            if (leaves==0u) { continue; }
            var lo: vec4f = textureLoad(bowerTex,vec2i(0,g),0);
            var hi: vec4f = textureLoad(bowerTex,vec2i(1,g),0);
            var shiftZ: f32 = 0.0;
            if (motion>0.0) { shiftZ = frondShift(lo.z-eye.z,hi.z-eye.z,heading); }
            lo.z += shiftZ;
            hi.z += shiftZ;
            var originalBits: u32 = leaves;
            for (var copyId: i32 = 0; copyId<2; copyId++) {
                if (copyId>0) {
                    var nearZ: f32 = min((lo.z-eye.z)*heading,(hi.z-eye.z)*heading);
                    if (motion<=0.0 || nearZ+PERIOD_Z>=18.5) { break; }
                    shiftZ += heading*PERIOD_Z;
                    lo.z += heading*PERIOD_Z;
                    hi.z += heading*PERIOD_Z;
                    leaves = originalBits;
                }
                var a: vec3f = (lo.xyz-eye)*inv;
                var b: vec3f = (hi.xyz-eye)*inv;
                var nearD: vec3f = min(a,b);
                var farD: vec3f = max(a,b);
                var start: f32 = max(0.0,max(nearD.x,max(nearD.y,nearD.z)));
                if (start >= hit.a || start > min(farD.x,min(farD.y,farD.z))) { continue; }
                for (var j: i32 = 0; j<15; j++) {
                    if (leaves==0u) { break; }
                    var i: i32 = i32(lo.w)+i32(bitcast<u32>(f32(leaves & (~leaves+1u)))>>23u)-127;
                    leaves = leaves & (leaves-1u);
                    var root: vec4f = textureLoad(frondsTex,vec2i(0,i),0);
                    var bend: vec4f = textureLoad(frondsTex,vec2i(3,i),0);
                    root.z += shiftZ;
                    var normal: vec3f = bend.xyz;
                    var spine: vec4f = textureLoad(frondsTex,vec2i(1,i),0);
                    var across: vec4f = textureLoad(frondsTex,vec2i(2,i),0);
                    var scale: f32 = 2.0*spine.w;
                    var along: vec3f = spine.xyz;
                    // Exact intersection with a drooping parabolic ribbon.
                    // Anchor both ends and tilt the normal with its tangent.
                    var offset: vec3f = (eye-root.xyz)/scale;
                    var arch: f32 = bend.w;
                    // A ray outside the projected width and bend cannot hit
                    // either root of the arch.
                    var lateral: vec3f = cross(ray,along);
                    var sideSpan: f32 = 0.14*abs(dot(lateral,across.xyz));
                    var extent: f32 = arch*dot(lateral,normal);
                    if (abs(dot(lateral,offset)-0.5*extent)>sideSpan+0.5*abs(extent)+0.0001) { continue; }
                    var z: f32 = dot(ray,normal);
                    var b0: f32 = dot(ray,along);
                    var x0: f32 = dot(offset,along);
                    var qa: f32 = 4.0*arch*b0*b0;
                    var qb: f32 = z+8.0*arch*x0*b0;
                    var qc: f32 = dot(offset,normal)-arch*(1.0-4.0*x0*x0);
                    var disc: f32 = qb*qb-4.0*qa*qc;
                    if (disc<0.0) { continue; }
                    var rootQ: f32 = -0.5*(qb+(2.0*step(0.0,qb)-1.0)*sqrt(disc));
                    for (var side: i32 = 0; side<2; side++) {
                        var depth: f32 = 0.0;
                        if (side==0) {
                            if (abs(rootQ)<0.0000001) { continue; }
                            depth = scale*qc/rootQ;
                        } else {
                            if (abs(qa)<0.0000001) { continue; }
                            depth = scale*rootQ/qa;
                        }
                        if (depth<=nearClip || depth>=hit.a) { continue; }
                        var point: vec3f = eye+ray*depth;
                        var rel: vec3f = point-root.xyz;
                        var pos: vec2f = vec2f(dot(rel,spine.xyz),dot(rel,across.xyz))/scale+vec2f(0.5,0.0);
                        if (pos.x < 0.0 || pos.x > 1.0 || abs(pos.y) > 0.14) { continue; }
                        var leaf: vec4f = pinnae(pos,root.w,footprint*depth/(min(uniforms.resolution.y,uniforms.resolution.x*1.24)*scale*max(0.37,abs(dot(normal,ray)))));
                        if (shiftZ!=0.0) { leaf.x *= motion; }
                        if (leaf.x < 0.028) { continue; }
                        var n: vec3f = normalize(normal+across.xyz*leaf.y*1.17+spine.xyz*(pos.x-0.5)*(8.0*arch));
                        var lit: f32 = dapple(point,sunDir);
                        var glint: f32 = abs(dot(n,sunDir));
                        var spec: f32 = pow(max(0.0,dot(reflect(ray,n),sunDir)),28.0);
                        var base: f32 = 0.15+0.61*leaf.z+0.18*leaf.w;
                        var blade: vec3f = mix(vec3f(0.014,0.042,0.006),vec3f(0.121,0.314,0.036),sq(base));
                        var opening: f32 = smoothstep(0.0,0.72,pos.x);
                        var mottling: f32 = noise2(pos*vec2f(187.0,91.0)+vec2f(root.w*31.0));
                        var green: vec3f = blade*(0.32+0.58*glint)*(0.43+0.57*opening);
                        green += vec3f(0.542,0.435,0.088)*lit*glint*base*opening;
                        green += vec3f(0.14,0.17,0.22)*spec*(0.36+1.12*lit);
                        green *= 0.54+0.64*mottling+0.23*leaf.w;
                        green *= vec3f(0.85,0.731,0.86)*(0.52+0.74*sat(uniforms.foliage));
                        if (root.w>2.0) {
                            green *= vec3f(0.59,0.52,0.61);
                            green += vec3f(0.042,0.073,0.007)*lit*glint;
                        }
                        leaf.x *= 1.0-smoothstep(12.5,18.5,depth);
                        hit = vec4f(mix(hit.rgb,green,leaf.x),mix(hit.a,depth,smoothstep(0.0,0.77,leaf.x)));
                    }
                }
            }
        }
    }
    return hit;
}

// Follow the bark atlas's wrapped root, deck clearing and high stem lean.
fn upperBoughs(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32) -> vec3f {
    var view: f32 = timberView()*smoothstep(0.12,0.37,ray.y);
    if (view<=0.0 || eye.y+ray.y*depth<11.9 || eye.y>30.1) { return col; }
    var cover: f32 = 0.0;
    var canopy: vec3f = vec3f(0.0);
    var leafColor: f32 = 0.55+0.85*sat(uniforms.foliage);
    var pixel: f32 = rigFov()/max(1.0,min(uniforms.resolution.y,uniforms.resolution.x*1.24));
    for (var tier: i32 = 0; tier<9; tier++) {
        var k: f32 = f32(tier);
        var y: f32 = 12.0+2.1*k+0.43*sin(k*2.37);
        var dist: f32 = (y-eye.y)/ray.y;
        if (dist>=depth || cover>0.994) { break; }
        if (dist<=0.025) { continue; }
        var p: vec2f = eye.xz+dist*ray.xz;
        var aa: f32 = clamp(pixel*dist*0.64,0.012,0.18);
        var taper: f32 = 1.0-0.71*smoothstep(3.8,8.5,k);
        var py: f32 = min(y,28.0)-0.15;
        var baseRow: f32 = floor(p.y*0.25);
        for (var j: i32 = 0; j<4; j++) {
            var side: f32 = 2.0*step(2.0,f32(j))-1.0;
            var fc: f32 = f32(j%2);
            if (abs(p.x*side-4.71-fc*2.23)>2.31+4.1*taper) { continue; }
            for (var i: i32 = -1; i<=1; i++) {
                var row: f32 = baseRow+f32(i);
                var rowZ: f32 = (row+0.5)*4.0;
                if (abs(p.y-rowZ)>1.4+4.1*taper) { continue; }
                var r: f32 = wrapMod(row,6.0);
                var seed: f32 = hash21(vec2i(vec2f(r*73.0+fc*31.0,side*190.0+50.0)));
                var b: f32 = hash21(vec2i(vec2f(r*117.0+fc*59.0,side*290.0+130.0)));
                var z: f32 = (r+0.5)*4.0;
                var x: f32 = creekCenterX(z)+side*(4.71+fc*2.23+1.15*(seed-0.5));
                z += (b-0.5)*2.1;
                if (abs(wrapMod(z-0.45*x-1.5,PERIOD_Z)-12.0)*0.9119215<1.94) { continue; }
                var center: vec2f = vec2f(x+(b-0.5)*0.042*py+0.06*sin(py*0.65+seed*8.0),
                    z+(row-r)*4.0+(seed-0.5)*0.024*py);
                var delta: vec2f = p-center;
                var rho: f32 = length(delta);
                var reach: f32 = (2.91+1.19*b)*taper;
                if (rho>reach) { continue; }
                var phase: f32 = seed*TAU+2.4*k+0.32*sin(k*3.7+13.0*b);
                var whorl: f32 = 5.0+floor(3.0*fract(seed*8.5+0.367*k));
                var turn: f32 = (atan2(delta.y,delta.x+1e-7)+phase)*whorl/TAU;
                var twig: f32 = floor(turn+0.5);
                var bud: f32 = hash21(vec2i(vec2f(wrapMod(twig,whorl)+k*13.0,r*4.0+f32(j))));
                var a: f32 = (turn-twig)*TAU/whorl;
                var u: f32 = rho*cos(a);
                var d: f32 = rho*sin(a)+u*(0.15*(bud-0.5)+0.025*sin(t+phase+bud*11.0+u));
                var len: f32 = reach*(0.67+0.33*bud);
                var s: f32 = sat(u/len);
                var branch: f32 = (1.0-smoothstep(0.045*(1.0-s),0.045*(1.0-s)+aa,abs(d)))*(1.0-smoothstep(0.85,1.0,s));
                var width: f32 = taper*(0.12+0.51*sqrt(max(0.0,s*(1.0-s)*4.0)));
                if (abs(d)>width+aa && rho>0.61) { continue; }
                var spray: vec2f = vec2f(u-0.65*abs(d),d)+vec2f(12.0*bud,9.0*seed+k);
                var gaps: f32 = noise2(spray*vec2f(4.7,2.1));
                var fleck: f32 = noise2(spray*vec2f(18.0,8.2));
                var edge: f32 = width*(0.21+0.51*gaps+0.28*fleck);
                var leaves: f32 = (1.0-smoothstep(edge-aa,edge+aa,abs(d)))*(1.0-smoothstep(0.69,1.0,s));
                leaves *= smoothstep(0.2,0.46,0.67*gaps+0.33*fleck);
                var heart: f32 = 1.0-smoothstep(0.34,0.57+0.13*gaps,rho);
                var alpha: f32 = max(heart,max(branch,leaves));
                alpha *= smoothstep(0.03,0.54,dist)*(1.0-smoothstep(31.5,34.0,dist));
                var shine: f32 = smoothstep(0.45,0.92,0.51*fleck+0.32*gaps+0.17*bud);
                var tint: vec3f = mix(vec3f(0.014,0.031,0.013),vec3f(0.153,0.22,0.045),shine)*leafColor;
                tint += vec3f(0.35,0.26,0.08)*sq(shine)*(0.45+sat(uniforms.warmth));
                tint = mix(tint,vec3f(0.035,0.021,0.012),0.87*branch);
                canopy += (1.0-cover)*alpha*tint;
                cover += (1.0-cover)*alpha;
            }
        }
    }
    return mix(col,canopy+(1.0-cover)*col,view);
}

// Carry narrow sprays and bark past the coarse reflection buffer at long focal lengths.
fn forestEdge(eye: vec3f, ray: vec3f, light: vec3f, t: f32) -> vec3f {
    var zoom: f32 = 1.0-smoothstep(0.18,0.86,rigFov());
    var weight: f32 = zoom*timberView()*(1.0-smoothstep(0.23,0.45,abs(ray.y)));
    if (weight<=0.0) { return light; }
    var col: vec3f = light;
    var sunlit: f32 = sat(dot(ray,normalize(vec3f(-0.34,0.558,0.79))));
    var width: f32 = 45.0*rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    for (var j: i32 = 0; j<3; j++) {
        var tier: f32 = f32(j);
        var p: vec3f = eye+(39.0-tier*3.0)*ray;
        var uv: vec2f = vec2f(p.x+0.032*sin(0.9*p.y+tier),p.z);
        var seed: vec2f = floor(uv*0.5)+vec2f(tier*9.0,0.0);
        var id: f32 = hash21(vec2i(vec2f(seed.x,wrapMod(seed.y,12.0))));
        var delta: vec2f = 2.0*fract(uv*0.5)-vec2f(0.68+0.64*id,1.03+0.24*sin(19.0*id));
        var x: f32 = dot(delta,normalize(vec2f(ray.z,-ray.x)));
        var reach: f32 = length(delta);
        var radial: f32 = abs(x);
        var span: f32 = 1.0-smoothstep(0.50,0.84,reach);
        var bark: f32 = noise2(vec2f(62.0*x,p.y*2.3+47.0*id));
        var bole: f32 = 1.0-smoothstep(0.0,0.001+2.0*width,radial-0.108-0.082*id+width+0.025*bark);
        var sway: f32 = 0.021*sin(2.0*t+37.0*id+4.7*p.y);
        var y: f32 = p.y+(0.3+0.2*id)*radial+sway+7.9*id;
        var base: f32 = noise2(vec2f(x*3.8,y*6.2));
        var needles: f32 = noise2(vec2f(39.0*x,y*57.0+7.0*base));
        var rib: f32 = abs(fract(1.73*y+0.04*base)-0.5);
        var sprays: f32 = smoothstep(0.4,0.74,0.57*base+0.49*needles+0.28-0.71*rib-0.2*radial);
        var leaf: f32 = sprays*smoothstep(0.61,1.74,p.y);
        var stem: vec3f = vec3f(0.036,0.028,0.019)*(0.6+0.94*bark);
        var tips: vec3f = vec3f(0.063,0.091,0.032)*(0.43+needles)*(0.6+0.65*uniforms.foliage);
        tips += vec3f(0.28,0.237,0.096)*sunlit*sq(needles)*smoothstep(0.45,0.9,base);
        var matter: vec3f = mix(tips,stem,bole);
        col = mix(col,0.75*matter+0.25*light,span*max(bole,leaf)*0.86);
    }
    return mix(light,col,weight);
}

fn draw(uv: vec2f) -> vec4f {
    var res: vec2f = max(uniforms.resolution, vec2f(1.0));
    var film: vec2f = (uv - vec2f(0.5)) * res / min(res.y, res.x * 1.24);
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

    var px: vec2i = vec2i(uv*vec2f(textureDimensions(groveTex,0)));
    var hit: vec4f = textureLoad(groveTex,px,0);
    if (hit.w<0.0 || hit.w>23.0) {
        var size: vec2i = vec2i(textureDimensions(bounceTex,0));
        var pos: vec2f = uv*vec2f(size)-vec2f(0.5);
        var f: vec2f = fract(pos);
        var ij: vec2i = vec2i(floor(pos));
        var acc: vec3f = vec3f(0.0);
        var total: f32 = 0.0;
        for (var i: i32 = 0; i<4; i++) {
            var cell: vec2i = vec2i(i%2,i/2);
            var sampleRay: vec4f = textureLoad(bounceTex,clamp(ij+cell,vec2i(0),size-vec2i(1)),0);
            if (sampleRay.w<0.0 || (sampleRay.w>0.0)!=(hit.w<0.0)) { continue; }
            var d: vec2f = abs(f-vec2f(cell));
            var slope: f32 = (sampleRay.w+min(hit.w,0.0))/(0.035+0.016*abs(hit.w));
            var weight: f32 = (1.0-d.x)*(1.0-d.y)/(1.0+slope*slope);
            acc += sampleRay.rgb*weight;
            total += weight;
        }
        var radiance: vec3f = (acc+0.0001*vec3f(0.062,0.081,0.071))/(total+0.0001);
        if (hit.w<0.0) {
            hit = vec4f(shadeCreekWater(eye-ray*hit.w,ray,radiance,sunDir),-hit.w);
        } else {
            radiance = forestEdge(eye,ray,radiance,t);
            hit = vec4f(mix(hit.rgb,radiance,smoothstep(23.0,33.4,hit.w)),min(hit.w,34.0));
        }
    }
    if (ray.y>0.0 && timberView()>0.0) {
        hit = vec4f(upperBoughs(eye,ray,hit.rgb,hit.a,t),hit.a);
    }
    hit = overlayBankFerns(eye,ray,hit,t,sunDir);
    var col: vec3f = applyForestAtmosphere(uv,eye,ray,hit.rgb,hit.a,t,sunDir);
    return vec4f(max(col,vec3f(0.0)),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
