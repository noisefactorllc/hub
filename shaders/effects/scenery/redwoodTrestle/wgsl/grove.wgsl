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
@group(0) @binding(1) var landTex: texture_2d<f32>;
@group(0) @binding(2) var trunksTex: texture_2d<f32>;
@group(0) @binding(3) var frustumTex: texture_2d<f32>;
@group(0) @binding(4) var riverTex: texture_2d<f32>;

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

fn dapple(p: vec3f, sunDir: vec3f) -> f32 {
    var a: vec2f = p.xz-sunDir.xz*(p.y/sunDir.y);
    var clear: f32 = noise2Z(a*0.625,15.0);
    var gaps: f32 = noise2Z(a*2.0,48.0);
    var leaf: f32 = noise2Z(a*8.75,210.0);
    return smoothstep(0.48,0.78,clear*0.58+0.25*gaps+0.17*leaf);
}

// Fixed tree lines beyond the ravine. Reproject the same canopy from
// the water hit so its reflected crowns track the moving viewpoint.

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

fn traceTrestle(eye: vec3f, ray: vec3f, tMax: f32, sunDir: vec3f, startAt: f32) -> vec4f {
    var tm: f32 = startAt;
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
    var slopeX: f32 = ray.x/depthRate;
    var column: i32 = i32(floor(128.0*slopeX+256.0));
    var mask: u32 = 1048575u;
    if (moved) { mask = 4194303u; }
    if (column>=0 && column<512 && depthRate>=0.04) { mask = u32(textureLoad(trunksTex,vec2i(column,6),0)[i32(step(0.0,-heading))]); }
    for (var pick: i32 = 0; pick<22; pick++) {
        if (mask==0u) { break; }
        var index: i32 = i32(bitcast<u32>(f32(mask & (~mask+1u)))>>23u)-127;
        mask &= mask-1u;
        var rIdx: f32 = r0+heading*f32(index/2);
        if (moved) { rIdx -= heading; }
        var rowZ: f32 = (rIdx+0.5)*rowStep;
        var rowDepth: f32 = (rowZ-eye.z)*heading;
        if (moved) {
            if (rowDepth< -2.95) { continue; }
        } else if (rowDepth< -1.2 || rowDepth>34.0) { continue; }
        if (rowDepth-2.95 > depthRate*outT) { break; }
        var approxT: f32 = rowDepth/depthRate;
        if (depthRate<0.04) { approxT = max(2.0,approxT); }
        var rMod: f32 = wrapMod(rIdx,6.0);
        var side: f32 = 2.0*step(creekCenterX(rowZ),eye.x+ray.x*approxT)-1.0;
        var ci: i32 = index%2;
        // The ray can cross the channel within a single row at grazing angles.
        for (var bank: i32 = 0; bank<2; bank++) {
            if (bank!=0) {
                if (!moved) { break; }
                side = -side;
            }
            var tree: vec4f = textureLoad(trunksTex,vec2i(ci+i32(side+1.0),i32(rMod)),0);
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

// Solve the rib curvature in the local frond frame. Invert the oblique
// leaflet pitch so the mask and venation track the very same pinna.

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

    var entry: f32 = textureLoad(frustumTex,vec2i(uv*vec2f(textureDimensions(frustumTex,0))),0).x;
    var stream: vec2f = textureLoad(riverTex,vec2i(uv*vec2f(textureDimensions(riverTex,0))),0).xy;
    var ground: f32 = stream.x;
    var lake: f32 = stream.y;
    var hit: vec4f = traceRedwoods(eye,ray,min(34.0,min(ground,lake)),sunDir,false);
    if (entry<hit.a) {
        var timbers: vec4f = traceTrestle(eye,ray,hit.a,sunDir,entry);
        if (timbers.w<hit.a) { return timbers; }
    }
    if (hit.a==ground) {
        hit = vec4f(shadeRavine(eye+ray*ground,ray,sunDir),ground);
    } else if (hit.a==lake) {
        return vec4f(0.0,0.0,0.0,-lake);
    }
    return hit;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
