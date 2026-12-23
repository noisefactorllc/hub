// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    alpenglow: f32,
    lamps: f32,
    mist: f32,
    pines: f32,
    dusk: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var gorgeTex: texture_2d<f32>;
@group(0) @binding(2) var standTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const BAY_Z: f32 = 6.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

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

fn hash21(p: vec2i) -> f32 {
    var uv: vec2f = vec2f((((p+vec2i(1000000000))%vec2i(1000000))*1031)%vec2i(1000000))*0.000001;
    var p3: vec3f = uv.xyx;
    // Bound each stage before reducing. A contracted dot product can
    // otherwise move a stone or a tree across the cell boundary.
    var term: vec3f = min(p3*(p3.yzx+vec3f(33.33)),vec3f(35.0));
    var pair: f32 = min(term.x+term.y,70.0);
    p3 += vec3f(min(pair+term.z,105.0));
    return fract((p3.x + p3.y) * p3.z);
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(mix(hash21(vec2i(round((i)*100.0))), hash21(vec2i(round((i + vec2f(1.0, 0.0))*100.0))), u.x),
               mix(hash21(vec2i(round((i + vec2f(0.0, 1.0))*100.0))), hash21(vec2i(round((i + vec2f(1.0, 1.0))*100.0))), u.x), u.y);
}

fn fbm4(coord: vec2f) -> f32 {
    var q: vec2f = coord;
    var s: f32 = 0.0;
    var a: f32 = 0.53;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80*q.x+0.60*q.y,0.80*q.y-0.60*q.x)*2.03+vec2f(13.7,9.3);
        a *= 0.48;
    }
    return s;
}

fn viaductX(z: f32) -> f32 {
    return 1.7 + 0.012 * z * z;
}

// Continuous filtering in world space keeps the same ledges under the firs
// and along the skyline at every camera elevation.
fn strata(tc: vec2f) -> vec4f {
    var pos: vec2f = clamp(tc*vec2f(0.80,0.75)-vec2f(0.5),vec2f(0.0,-96.0),vec2f(702.999,382.999));
    var ip: vec2i = vec2i(floor(pos))+vec2i(0,96);
    var f: vec2f = fract(pos);
    return mix(mix(textureLoad(gorgeTex,ip,0),textureLoad(gorgeTex,ip+vec2i(1,0),0),f.x),
               mix(textureLoad(gorgeTex,ip+vec2i(0,1),0),textureLoad(gorgeTex,ip+vec2i(1,1),0),f.x),f.y);
}

fn groundProfile(xz: vec2f) -> vec2f {
    return strata((xz+vec2f(66.0,40.0))*6.25).xy;
}

fn faceProfile(xy: vec2f) -> f32 {
    return strata((xy+vec2f(29.0,6.0))*vec2f(10.0,16.0)).z;
}

fn bore(p: vec3f) -> f32 {
    return max(length(vec2f(p.x-viaductX(p.z),max(0.0,p.y-10.56)))-1.18,9.43-p.y);
}

fn valleyField(p: vec3f) -> f32 {
    var shape: vec2f = groundProfile(p.xz);
    var floorD: f32 = p.y-shape.x;
    if (p.z < 10.0) { return min(floorD,max(14.0-p.z,p.y-26.0)); }
    var wall: f32 = max(faceProfile(p.xy)-p.z,p.y-shape.y);
    return min(floorD,max(wall,-bore(p)));
}

// A single height fetch guides long steps. Resolve close crossings and
// normals on the continuous surface, so no voxel faces reach the image.
fn terrainStep(p: vec3f) -> f32 {
    var tc: vec2f = (p.xz+vec2f(66.0,40.0))*vec2f(5.0,4.6875);
    var s: vec2f = textureLoad(gorgeTex,vec2i(clamp(tc,vec2f(0.0,-96.0),vec2f(703.0,383.0)))+vec2i(0,96),0).xy;
    var gap: f32 = p.y-s.x;
    if (p.z>10.0) {
        var uv: vec2f = (p.xy+vec2f(29.0,6.0))*vec2f(8.0,12.0);
        var z: f32 = textureLoad(gorgeTex,vec2i(clamp(uv,vec2f(0.0,-96.0),vec2f(703.0,383.0)))+vec2i(0,96),0).z;
        gap = min(gap,max(z-p.z,p.y-s.y));
    } else { gap = min(gap,max(14.0-p.z,p.y-26.0)); }
    if (gap<1.55) { return valleyField(p); }
    return gap-0.34;
}

fn traceGorge(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var d: f32 = 0.8;
    if (rigChanged()) { d = 0.035; }
    var prev: f32 = d;
    for (var i: i32 = 0; i < 112; i++) {
        var p: vec3f = eye + ray*d;
        if (d >= limit || (p.y>26.0 && ray.y>0.0)) { break; }
        var df: f32 = terrainStep(p);
        if (df < 0.0) {
            var a: f32 = prev;
            var b: f32 = d;
            for (var j: i32 = 0; j < 6; j++) {
                var m: f32 = (a+b)*0.5;
                if (valleyField(eye+ray*m) > 0.0) { a = m; } else { b = m; }
            }
            return b;
        }
        prev = d;
        d += max(0.12+d*0.0038, min(6.8,df*0.44));
    }
    return limit;
}

fn shadeGorge(p: vec3f, ray: vec3f, sunDir: vec3f) -> vec3f {
    var e: f32 = 0.063;
    var a: vec3f = vec3f(e,0.0,0.0);
    var grad: vec3f = vec3f(valleyField(p+a)-valleyField(p-a),valleyField(p+a.yxz)-valleyField(p-a.yxz),valleyField(p+a.yzx)-valleyField(p-a.yzx));
    var baseN: vec3f = normalize(grad+vec3f(1e-6));
    if (p.z>17.8 && bore(p)<0.12) { return vec3f(0.013,0.016,0.020)*exp(-max(0.0,p.z-18.0)); }
    var uv: vec2f = vec2f(p.x + p.y*0.22 + 0.41*p.z, p.y-0.14*p.x+0.43*p.z);
    if (p.x>36.0) {
        // Turn the strata onto the forest floor beyond the east bank.
        var w: f32 = smoothstep(36.0,46.0,p.x);
        uv += w*vec2f(0.17*p.z-0.15*p.y,0.67*p.z-0.87*p.y);
    }
    var fold: f32 = fbm4(uv*vec2f(0.75,0.24));
    var broken: vec2f = uv+vec2f(fold*0.43,0.32*fold+0.12*floor(uv.x*1.3+fold));
    var fissure: f32 = abs(2.0*fbm4(broken*vec2f(2.2,0.57))-1.0);
    var flake: f32 = fbm4(broken*vec2f(3.2,5.7));
    var tooth: f32 = noise2(broken*12.0);
    var ledge: f32 = abs(2.0*fract(0.82*broken.y+2.18*fold+flake*0.64)-1.0);
    var crack: f32 = smoothstep(0.018,0.17,fissure+0.11*flake)*smoothstep(0.02,0.10,ledge+0.04*tooth);
    var n: vec3f = normalize(baseN+vec3f(fissure-0.36,flake-0.48,tooth-0.5)*0.84);
    var sun: f32 = sat(dot(n,sunDir));
    var stone: vec3f = mix(vec3f(0.058,0.062,0.077),vec3f(0.43,0.391,0.351),sat(fold*1.8+flake*0.75-0.80));
    var tuft: f32 = smoothstep(0.43,0.84,baseN.y+0.83*(flake-0.40)+0.29*(fold-0.58));
    var humus: vec3f = mix(vec3f(0.012,0.023,0.016),vec3f(0.080,0.109,0.039),sat(0.45*tooth+0.48*fold));
    var rock: vec3f = mix(stone,humus,tuft*0.92);
    var cavity: f32 = 0.48+0.52*sat(0.52*valleyField(p+baseN*0.75)+0.20*valleyField(p+vec3f(0.0,1.95,-0.54)));
    var irradiance: vec3f = vec3f(0.28,0.33,0.42)*(0.76+0.32*n.y)+vec3f(0.66,0.42,0.24)*sun*sun*(0.4+0.6*uniforms.alpenglow);
    var penumbra: f32 = min(valleyField(p+sunDir*0.74)*2.25,valleyField(p+sunDir*1.94)*0.95);
    var seam: f32 = 1.0-smoothstep(0.07,0.35,abs(fold-0.48)+0.11*fissure);
    var seamOcclusion: f32 = seam*(1.0-smoothstep(0.04,0.18,ledge))*0.42;
    var greenery: f32 = smoothstep(0.54,0.82,fold+0.24*flake+0.12*n.y-0.22*ledge);
    rock = mix(rock,humus*0.74,greenery);
    var mouth: f32 = length(vec2f(p.x-5.59,p.y-10.0));
    var bounce: f32 = 0.54+0.46*smoothstep(1.0,3.3,mouth+0.38*abs(18.0-p.z));
    return rock*irradiance*cavity*bounce*(1.0-seamOcclusion)*(0.54+0.46*smoothstep(-0.24,0.54,penumbra))*(0.28+0.72*crack)*(0.36+0.74*flake+tooth*0.56+0.38*fissure)*mix(0.41,1.18,smoothstep(-2.0,13.0,p.y));
}

// A voussoir ring, impost course and battered pier share the vault cut.
// The portal is a continuation of the same track cut into the east wall.
fn bridge(p: vec3f) -> vec2f {
    var lx: f32 = p.x-viaductX(p.z);
    var x: f32 = abs(lx);
    var s: f32 = p.y-9.45;
    var bound: f32 = max(x-1.73,max(s-2.96,abs(p.z+1.0)-23.0));
    if (bound>0.4) { return vec2f(bound,1.0); }
    var bz: f32 = wrapMod(p.z,BAY_Z)-3.0;
    var y: f32 = p.y-6.75;
    var opening: f32 = length(vec2f(bz,max(y,0.0))) - 2.28 - 0.022*min(y,0.0);
    var halfWidth: f32 = 0.88+0.040*clamp(-s,0.0,19.0);
    var pier: f32 = max(x-halfWidth,s);
    var ring: f32 = max(max(x-halfWidth-0.064,opening-0.34),-y);
    var plinth: f32 = max(x-halfWidth-0.10,max(abs(y+0.13)-0.11,opening-0.43));
    var body: f32 = max(min(min(pier,ring),plinth),-opening);
    var stone: f32 = min(body,max(x-1.085,abs(s+0.02)-0.104));
    stone = min(stone,max(abs(x-1.0)-0.067,abs(s-0.158)-0.091));
    var portal: f32 = max(abs(p.z-18.13)-0.36,abs(bore(p)-0.17)-0.17);
    stone = min(stone,portal);
    var steel: f32 = max(abs(x-0.41)-0.033,abs(s-0.125)-0.062);
    steel = min(steel,max(abs(x-1.0)-0.022,abs(s-0.478)-0.024));
    var bal: f32 = abs(wrapMod(p.z,0.60)-0.30);
    steel = min(steel,max(max(abs(x-1.0)-0.022,abs(s-0.358)-0.14),bal-0.024));
    var dz: f32 = 3.0-abs(bz);
    var mast: f32 = max(abs(lx-0.98)-0.033,abs(s-1.31)-1.24);
    var arm: f32 = max(abs(lx-0.44)-0.67,abs(s-2.23+0.07*lx)-0.028);
    var brace: f32 = max(abs(lx-0.73)-0.27,abs(s+0.93*lx-2.64)-0.028);
    steel = min(steel,max(dz-0.031,min(min(arm,brace),mast)));
    var wire: f32 = max(abs(lx)-0.019,abs(s-2.14-0.013*bz*bz)-0.017);
    steel = min(steel,wire);
    if (steel < stone) { return vec2f(max(bound,steel),2.0); }
    return vec2f(max(bound,stone),1.0);
}

fn shadeViaduct(p: vec3f, nIn: vec3f, matId: f32, ray: vec3f, sunDir: vec3f, distanceToEye: f32) -> vec3f {
    var ag: f32 = 0.45 + 0.85*sat(uniforms.alpenglow);
    if (matId > 1.5) {
        var shine: f32 = pow(sat(dot(reflect(ray,nIn),sunDir)),16.0);
        var nearView: f32 = 1.0-smoothstep(8.0,14.0,distanceToEye);
        var iron: vec3f = vec3f(0.013,0.017,0.021)+vec3f(0.14,0.103,0.084)*shine;
        if (nearView>0.0) {
            var sky: f32 = smoothstep(-0.24,0.68,reflect(ray,nIn).y);
            var rim: f32 = sq(1.0-sat(-dot(nIn,ray)));
            var lampDistance2: f32 = sq(p.x-viaductX(p.z)-0.98)+sq(p.y-10.45)+sq(wrapMod(p.z+3.0,BAY_Z)-3.0);
            var cold: vec3f = vec3f(0.046,0.067,0.11)*sky*(0.26+0.74*rim);
            var warm: vec3f = vec3f(0.33,0.11,0.032)*uniforms.lamps/(0.42+lampDistance2*5.7);
            iron += nearView*(cold+warm)*(0.26+0.74*sat(nIn.y+0.5));
        }
        return iron;
    }
    var lx: f32 = p.x-viaductX(p.z);
    var bz: f32 = wrapMod(p.z,BAY_Z)-3.0;
    var y: f32 = p.y-6.75;
    var rad: f32 = length(vec2f(bz,y));
    var ring: f32 = step(-0.02,y)*step(2.21,rad)*step(rad,2.638)*step(0.48,abs(nIn.x));
    var course: f32 = p.y*6.5;
    var row: f32 = floor(course);
    var face: f32 = smoothstep(0.38,0.84,abs(nIn.x));
    var len: f32 = mix(lx,p.z,face)*3.5+0.5*wrapMod(row,2.0);
    var ang: f32 = atan2(max(y,0.0001),bz);
    var ashlar: vec2f = mix(vec2f(len,course),vec2f(ang*(25.0/PI),(rad-2.28)/0.34),ring);
    // Fade in track-aligned joints near the eye. Both patterns stay in
    // world space, so moving the camera cannot slide a course of stone.
    var track: f32 = 0.0;
    var slab: vec2f = ashlar;
    if (distanceToEye<14.0 && abs(nIn.y)>0.92 && abs(p.y-9.45)<0.30) {
        track = 1.0-smoothstep(9.0,14.0,distanceToEye);
        slab = vec2f(2.44*p.z+0.5*wrapMod(floor(5.4*lx),2.0),5.4*lx);
    }
    var seed: f32 = hash21(vec2i(round((floor(ashlar))*100.0)));
    var b: vec2f = fract(ashlar);
    var mortar: f32 = smoothstep(0.015,0.15,min(1.5*min(b.x,1.0-b.x),min(b.y,1.0-b.y)));
    if (track>0.0) {
        var tile: vec2f = vec2f(0.5)-abs(fract(slab)-vec2f(0.5));
        mortar = mix(mortar,smoothstep(0.016,0.094,min(1.5*tile.x,tile.y)),track);
        seed = mix(seed,hash21(vec2i(round((floor(slab))*100.0))),track);
    }
    var rain: f32 = fbm4(vec2f(p.z*5.5+lx*1.4,p.y*0.84));
    var grain: f32 = noise2(vec2f(p.z*16.0+lx*10.0,p.y*15.0+rain));
    var lichen: f32 = fbm4(vec2f(p.z*1.6+lx*2.8,p.y*2.6));
    var rock: vec3f = mix(vec3f(0.061,0.065,0.070),vec3f(0.273,0.256,0.236),sat(seed*0.55+grain*0.45+ring*0.20));
    rock *= (0.52+0.53*mortar)*(0.46+grain*0.54+lichen*0.72);
    var seep: f32 = smoothstep(0.40,0.75,rain-0.045*max(0.0,p.y-7.0));
    rock = mix(rock,vec3f(0.021,0.033,0.019),seep*(1.0-smoothstep(2.0,10.0,p.y))*0.64);
    var n: vec3f = normalize(nIn+vec3f(lichen-0.4,grain-0.5,(seed-0.5)*0.48)*0.44);
    var shelter: f32 = sat(0.21+0.79*face+0.30*n.y);
    var sun: f32 = sat(dot(n,sunDir));
    var lit: vec3f = vec3f(0.22,0.25,0.30)+vec3f(0.41,0.24,0.13)*sun*ag;
    var range2: f32 = sq(lx-0.98)+sq(10.45-p.y)+sq(3.0-abs(bz));
    var light: vec3f = vec3f(0.64,0.24,0.042)*uniforms.lamps/(0.15+range2*3.9);
    var crust: f32 = 1.0-smoothstep(0.0,0.23,abs(rad-2.6));
    var under: f32 = max(0.0,-n.y);
    var recess: f32 = 1.0-0.35*crust*step(0.0,y)-0.24*under;
    var reveal: f32 = 1.0-0.40*exp(-sq((p.y-9.25)*6.0));
    return rock*recess*reveal*(lit*shelter*(0.52+0.48*smoothstep(0.0,8.0,p.y))+light);
}

fn applyAlpineFog(col: vec3f, depth: f32, ray: vec3f, mAmt: f32, ag: f32) -> vec3f {
    var optical: f32 = max(depth-14.0,0.0)*(0.0012+0.0018*mAmt);
    optical += mAmt*0.88*smoothstep(38.0,88.0,depth);
    optical += mAmt*0.34*smoothstep(20.0,58.0,depth)*(1.0-smoothstep(-0.4,-0.12,ray.y));
    var haze: vec3f = mix(vec3f(0.074,0.092,0.139),vec3f(0.31,0.23,0.25)*(0.72+0.33*ag),smoothstep(-0.18,0.30,ray.y));
    return mix(haze,col,exp(-optical));
}

// Sharp ridged multifractal noise for faceted alpine Dolomite limestone spires and knife-edge arêtes.
fn ridgeFbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var s: f32 = 0.0;
    var a: f32 = 0.52;
    var w: f32 = 1.0;
    for (var i: i32 = 0; i < 4; i++) {
        var n: f32 = 1.0 - abs(2.0 * noise2(p) - 1.0);
        n = n * n * w;
        w = clamp(n * 1.75, 0.20, 1.0);
        s += a * n;
        p = vec2f(1.66 * p.x - 1.22 * p.y, 1.22 * p.x + 1.66 * p.y) + vec2f(11.3, -7.7);
        a *= 0.48;
    }
    return s;
}

// Distant 3D Dolomite mountain range elevation in canyon-aligned coordinates (u = right, v = forward depth).
// Prebaked into gorgeTex.w over u in [-160, 160], v in [92, 284].
fn dolomiteHeight(uv: vec2f) -> f32 {
    return strata((uv+vec2f(160.0,-92.0))*vec2f(2.0,2.66666667)).w;
}

// Multi-scale irregular pointed conifer skyline profile for forested alpine mountain flanks.
fn spruceRidgeProfile(az: f32, freq: f32, seed: f32) -> f32 {
    var x: f32 = az * freq + seed * 17.3;
    var i0: f32 = floor(x);
    var f0: f32 = fract(x) - 0.5;
    var h0: f32 = hash21(vec2i(round((vec2f(i0, seed))*100.0)));
    var w0: f32 = 0.22 + 0.22 * hash21(vec2i(round((vec2f(i0 + 31.0, seed + 5.0))*100.0)));
    var tip0: f32 = max(0.0, 1.0 - abs(f0) / w0) * (0.38 + 0.62 * h0);

    var x1: f32 = az * freq * 1.71 + seed * 31.7 + 0.37;
    var i1: f32 = floor(x1);
    var f1: f32 = fract(x1) - 0.5;
    var h1: f32 = hash21(vec2i(round((vec2f(i1 + 73.0, seed + 11.0))*100.0)));
    var tip1: f32 = max(0.0, 1.0 - abs(f1) / 0.30) * (0.30 + 0.70 * h1);

    var cluster: f32 = 0.55 + 0.45 * noise2(vec2f(az * freq * 0.18 + seed * 4.1, seed * 2.3));
    return max(tip0, tip1 * 0.85) * cluster;
}

// Textured dark alpine conifer forest shading with organic hill folds and soft hollow mist (no flat cutoffs).
fn shadeForestedSpur(az: f32, rdy: f32, ridgeTop: f32, distFactor: f32, texScale: vec2f, seed: f32, pAmt: f32, ag: f32, mAmt: f32, t: f32) -> vec3f {
    var below: f32 = max(0.0, ridgeTop - rdy);
    // Undulating slope-fold lighting gives forested mountain shoulders real 3D topographic relief.
    var hillWarp: f32 = fbm4(vec2f(az * 7.5 + seed * 3.1, rdy * 9.5));
    var foldL: f32 = fbm4(vec2f((az - 0.022) * 10.5 + hillWarp * 0.7, rdy * 12.0 + seed));
    var foldR: f32 = fbm4(vec2f((az + 0.022) * 10.5 + hillWarp * 0.7, rdy * 12.0 + seed));
    var hillSun: f32 = smoothstep(-0.14, 0.16, (foldL - foldR) + (hillWarp - 0.48) * 0.18);

    // Individual vertical conifer texture rows breaking up the forested slope into lush trees.
    var canopyBroad: f32 = fbm4(vec2f(az * texScale.x + seed * 5.2, rdy * texScale.y));
    var treeStipple: f32 = noise2(vec2f(az * texScale.x * 2.8 + canopyBroad * 1.6, rdy * texScale.y * 1.9));
    var boughDark: f32 = smoothstep(0.18, 0.82, canopyBroad * 0.55 + treeStipple * 0.45);

    // Deep moody dark emerald-black alpine Norway spruce colors harmonizing with foreground 3D spruces.
    var pineShadow: vec3f = mix(vec3f(0.008, 0.018, 0.019), vec3f(0.018, 0.032, 0.042), distFactor);
    var pineMid: vec3f = mix(vec3f(0.024, 0.048, 0.030), vec3f(0.046, 0.068, 0.064), distFactor);
    var pineLit: vec3f = mix(vec3f(0.044, 0.072, 0.038), vec3f(0.072, 0.088, 0.082), distFactor);
    var col: vec3f = mix(pineShadow, pineMid, boughDark) * (0.72 + 0.42 * pAmt);
    col = mix(col, pineLit * (0.75 + 0.35 * pAmt), hillSun * 0.55);

    // Subtle warm dusk rim along the uppermost spruce tips catching twilight sky.
    var crestBand: f32 = (1.0 - smoothstep(0.004, 0.032, below)) * (0.45 + 0.55 * hillSun);
    col += vec3f(0.12, 0.065, 0.048) * crestBand * ag * (1.0 - 0.55 * distFactor);

    // Soft organic aerial haze by spur depth plus localized drifting hollow mist (never a flat horizontal curtain).
    var airTint: vec3f = mix(vec3f(0.11, 0.145, 0.225), vec3f(0.24, 0.275, 0.385), distFactor);
    var baseHaze: f32 = distFactor * (0.34 + 0.20 * mAmt);
    var hollowWisp: f32 = fbm4(vec2f(az * 8.5 + 0.18 * sin(t) + seed * 2.7, rdy * 22.0 - 0.10 * cos(t)));
    var hollowMist: f32 = smoothstep(0.42, 0.82, hollowWisp) * exp(-sq((rdy + 0.035) / (0.068 + 0.030 * mAmt))) * (0.20 + 0.34 * mAmt);
    col = mix(col, airTint, sat(baseHaze + hollowMist));
    return col;
}

// Serene indigo-lavender twilight sky, sculpted coral-peach backlit clouds, 3D alpenglow Dolomite massifs,
// and 4 interlocking rolling forested alpine V-valley spurs descending cleanly down to rd.y = -0.28.
fn duskCloud(rd: vec3f, t: f32, az: f32, dsk: f32, ag: f32, sky: vec3f) -> vec3f {
    var cuv: vec2f = vec2f(az * 4.4, 4.0 / (rd.y + 0.18)+0.38*az);
    var driftC: vec2f = vec2f(0.14 * sin(t), 0.08 * cos(t));
    var broad: f32 = fbm4(cuv * vec2f(0.58, 0.42) + driftC + vec2f(1.4, 2.7));
    var wisp: f32 = fbm4(cuv * vec2f(1.45, 0.98) - driftC * 0.55 + vec2f(broad * 1.4, -broad * 0.85));
    var edge: f32 = fbm4(cuv * vec2f(2.8, 2.0) + vec2f(wisp * 0.95, driftC.x));
    // Concentrate graceful cloud plumes near center-top and right-of-center above the Dolomite spires.
    var plumeBias: f32 = 0.65 + 0.45 * exp(-sq((az - 0.10) * 2.2)) + 0.30 * exp(-sq((az + 0.18) * 2.8));
    var cloudDens: f32 = smoothstep(0.51, 0.85, (broad * 0.52 + wisp * 0.34 + edge * 0.14) * plumeBias);
    cloudDens *= smoothstep(0.05, 0.14, rd.y) * (1.0 - smoothstep(0.46, 0.78, rd.y));

    // Sun-offset sample produces warm luminous peach-coral undersides against cool lilac cloud shadows.
    var litSample: f32 = fbm4((cuv + vec2f(-0.16, 0.11)) * vec2f(1.45, 0.98) - driftC * 0.55 + vec2f(broad * 1.4, -broad * 0.85));
    var sunlitEdge: f32 = sat(0.28 + 1.65 * (wisp - litSample) + 0.30 * (1.0 - broad));
    var cloudShade: vec3f = mix(vec3f(0.18, 0.175, 0.30), vec3f(0.28, 0.21, 0.33), 1.0 - dsk * 0.45);
    var cloudCoral: vec3f = vec3f(1.08, 0.48, 0.32) * (0.72 + 0.42 * ag);
    var cloudGold: vec3f = vec3f(1.24, 0.66, 0.42) * (0.68 + 0.42 * ag);
    var litTint: vec3f = mix(cloudCoral, cloudGold, smoothstep(0.52, 0.92, sunlitEdge));
    var cloudCol: vec3f = mix(cloudShade, litTint, smoothstep(0.27, 0.85, sunlitEdge));
    return mix(sky, cloudCol, cloudDens * 0.82);
}

fn alpineChart(rd: vec3f, t: f32, eye: vec3f, az: f32) -> vec3f {
    // Join the ridge profiles before the horizon test so the rear view
    // has one treeline even when the slopes on either side disagree.
    var otherAz: f32 = az - sign(az)*TAU;
    var seam: f32 = 0.5*smoothstep(2.52,3.14159265,abs(az));
    var ag: f32 = 0.45 + 0.85 * sat(uniforms.alpenglow);
    var dsk: f32 = sat(uniforms.dusk);
    var mAmt: f32 = sat(uniforms.mist);
    var pAmt: f32 = 0.55 + 0.85 * sat(uniforms.pines);

    // World-locked canyon horizontal basis matching camera look (-0.86, -0.10, 0.50).
    var vFwd: vec2f = normalize(vec2f(-0.86, 0.50));
    var vRight: vec2f = vec2f(vFwd.y, -vFwd.x);
    var fwdComp: f32 = dot(rd.xz, vFwd);
    var rightComp: f32 = dot(rd.xz, vRight);

    var up: f32 = sat(rd.y);

    // Cool serene twilight periwinkle-indigo zenith warming through dusty violet into soft apricot-rose horizon.
    var zenCol: vec3f = mix(vec3f(0.095, 0.135, 0.265), vec3f(0.048, 0.070, 0.175), dsk);
    var midCol: vec3f = mix(vec3f(0.32, 0.275, 0.425), vec3f(0.21, 0.175, 0.335), dsk);
    var horCol: vec3f = mix(vec3f(0.72, 0.45, 0.38), vec3f(0.58, 0.33, 0.32), dsk) * (0.74 + 0.32 * ag);
    var sky: vec3f = mix(horCol, midCol, smoothstep(0.01, 0.19, up));
    sky = mix(sky, zenCol, smoothstep(0.16, 0.54, up));

    // Soft rose-peach horizon afterglow centered behind the V-valley notch.
    var sunGlow: f32 = exp(-sq((az - 0.02) * 2.2) - sq(max(0.0, rd.y - 0.04) * 5.2));
    sky += vec3f(0.31, 0.19, 0.12) * sunGlow * (0.42 + 0.58 * ag);

    // Distinct sculpted coral-rose alpine dusk clouds floating against the cool twilight lavender-blue sky.
    if (rd.y > 0.04) {
        var plume: vec3f = duskCloud(rd,t,az,dsk,ag,sky);
        if (seam > 0.0) { plume = mix(plume,duskCloud(rd,t,otherAz,dsk,ag,sky),seam); }
        sky = plume;
    }

    // 3D raymarched distant Dolomite limestone peaks (reads prebaked gorgeTex.w via dolomiteHeight).
    if (fwdComp > 0.25 && rd.y > -0.04 && rd.y < 0.30) {
        // Samples on the same bearing follow a common horizontal line,
        // independent of elevation. Only the first crossing needs refinement.
        var rayUV: vec2f = normalize(vec2f(rightComp,fwdComp));
        var slope: f32 = rd.y/max(length(rd.xz),0.001);
        var hitD: f32 = -1.0;
        var eyeY: f32 = eye.y;
        var localOrigin: vec2f = eye.xz-vec2f(30.0,-14.0);
        var origin: vec2f = vec2f(dot(localOrigin,vRight),dot(localOrigin,vFwd));
        for (var k: i32 = 0; k < 80; k++) {
            var d: f32 = 114.0+f32(k)*2.0;
            if (eyeY+slope*d < dolomiteHeight(origin+rayUV*d)) {
                var lo: f32 = d-2.0;
                var hi: f32 = d;
                for (var b: i32 = 0; b < 5; b++) {
                    var mid: f32 = 0.5*(lo+hi);
                    if (eyeY+slope*mid < dolomiteHeight(origin+rayUV*mid)) { hi = mid; } else { lo = mid; }
                }
                hitD = hi;
                break;
            }
        }
        if (hitD > 0.0) {
            var hp: vec2f = origin+rayUV*hitD;
            var hy: f32 = eyeY + slope * hitD;
            var ep: f32 = 0.63;
            var hL: f32 = dolomiteHeight(hp - vec2f(ep, 0.0));
            var hR: f32 = dolomiteHeight(hp + vec2f(ep, 0.0));
            var hD: f32 = dolomiteHeight(hp - vec2f(0.0, ep));
            var hU: f32 = dolomiteHeight(hp + vec2f(0.0, ep));
            var n: vec3f = normalize(vec3f(hL - hR, 2.0 * ep, hD - hU));

            // Sharp fractured limestone strata, vertical rock cleavage, and diagonal scree chutes.
            var strata: f32 = noise2(vec2f(hp.x * 0.28 + hp.y * 0.10, hy * 0.55));
            var fineCrag: f32 = ridgeFbm4(vec2f(hp.x * 0.16 + hp.y * 0.04, hy * 0.22));
            var fissure: f32 = 1.0 - smoothstep(0.02, 0.14, abs(noise2(vec2f(hp.x * 0.42 + fineCrag * 1.4, hy * 0.18)) - 0.5));
            n = normalize(n + vec3f((strata - 0.5) * 0.34, (fineCrag - 0.5) * 0.18, (strata - 0.5) * 0.26));

            // Low sunset light from left-back rakes warm coral-orange alpenglow across jagged upper limestone crests.
            var sunAlpine: vec3f = normalize(vec3f(-0.74, 0.22, -0.63));
            var ndl: f32 = sat(dot(n, sunAlpine));
            var sunFacet: f32 = smoothstep(0.22, 0.80, ndl);
            var summitBand: f32 = smoothstep(22.0, 42.0, hy);

            // Ragged narrow snow couloirs & high saddle drifts ONLY (no uniform snow on sunlit rock).
            var concavity: f32 = sat((0.25 * (hL + hR + hD + hU) - hy) * 0.42);
            var couloirNoise: f32 = ridgeFbm4(vec2f(hp.x * 0.24 + 3.1, hp.y * 0.12 - hy * 0.08));
            var snowDrift: f32 = smoothstep(0.23, 0.58, n.y + 0.54 * concavity + 0.22 * (couloirNoise - 0.45));
            var steepCutoff: f32 = smoothstep(0.08, 0.32, n.y);
            var snowMask: f32 = sat(snowDrift * steepCutoff * smoothstep(20.0, 36.0, hy) * (1.0 - 0.65 * fissure));
            var screeStreak: f32 = smoothstep(0.58, 0.88, strata) * (1.0 - smoothstep(18.0, 32.0, hy)) * smoothstep(0.34, 0.68, n.y);

            // Rich dark-slate fractured limestone base with saturated warm peach-coral alpenglow (never blown white).
            var limestoneShade: vec3f = vec3f(0.058, 0.074, 0.132);
            var limestoneMid: vec3f = vec3f(0.195, 0.180, 0.200);
            var rockAlb: vec3f = mix(limestoneShade, limestoneMid, 0.28 + 0.72 * sunFacet);
            rockAlb *= (0.72 + 0.38 * fineCrag) * (1.0 - 0.38 * fissure);
            rockAlb = mix(rockAlb, vec3f(0.28, 0.27, 0.29), screeStreak * 0.42);

            var snowShade: vec3f = vec3f(0.42, 0.48, 0.62);
            var snowWarm: vec3f = vec3f(0.76, 0.56, 0.50);
            var snowCol: vec3f = mix(snowShade, snowWarm, sunFacet * (0.45 + 0.55 * summitBand));

            var ambPeak: vec3f = mix(vec3f(0.22, 0.26, 0.42), vec3f(0.36, 0.33, 0.46), sat(n.y * 0.5 + 0.5));
            // Saturated coral-peach-amber alpenglow strictly on sun-facing upper facets.
            var alpenLight: vec3f = vec3f(1.58, 0.46, 0.19) * ag * sunFacet * (0.22 + 0.96 * summitBand);
            var rockShaded: vec3f = rockAlb * (ambPeak + alpenLight) + vec3f(0.32, 0.095, 0.042) * sunFacet * summitBand * ag * 0.55;
            var peakCol: vec3f = mix(rockShaded, snowCol, snowMask * 0.82);

            // Real depth aerial perspective separating closer left massif from further sunlit right spire.
            var farHaze: f32 = sat((hitD - 114.0) / 168.0);
            var hazeTint: vec3f = mix(vec3f(0.20, 0.24, 0.37), vec3f(0.40, 0.32, 0.42), 0.35 + 0.45 * smoothstep(0.02, 0.20, rd.y));
            var lowMist: f32 = (1.0 - smoothstep(9.0, 25.0, hy)) * (0.42 + 0.34 * mAmt);
            peakCol = mix(peakCol, hazeTint, sat(farHaze * 0.44 + lowMist * 0.62));
            sky = peakCol;
        }
    }

    // 4 interlocking hilly dark-forested alpine V-valley ridges descending all the way down to rd.y = -0.28
    // so lush wooded canyon slopes completely replace any flat void behind the viaduct arches.

    // Hillside (farthest distant right-and-center forested valley wall tucked below the Dolomite spires).
    var hill1: f32 = 0.018 * sin(az * 5.2 + 0.9) + 0.014 * (fbm4(vec2f(az * 3.8 + 1.4, 2.1)) - 0.5);
    var sp1: f32 = spruceRidgeProfile(az, 86.0, 3.1);
    var ridge1: f32 = 0.022 + hill1 + 0.135 * smoothstep(-0.04, 0.56, az) + 0.095 * (1.0 - smoothstep(-0.62, -0.06, az));
    ridge1 += (0.008 + 0.012 * sp1) * (0.65 + 0.35 * sat(uniforms.pines));
    if (seam > 0.0) {
        var altHill: f32 = 0.018 * sin(otherAz * 5.2 + 0.9) + 0.014 * (fbm4(vec2f(otherAz * 3.8 + 1.4, 2.1)) - 0.5);
        var altTips: f32 = spruceRidgeProfile(otherAz, 86.0, 3.1);
        var altRidge: f32 = 0.022 + altHill + 0.135 * smoothstep(-0.04, 0.56, otherAz) + 0.095 * (1.0 - smoothstep(-0.62, -0.06, otherAz));
        altRidge += (0.008 + 0.012 * altTips) * (0.65 + 0.35 * sat(uniforms.pines));
        ridge1 = mix(ridge1,altRidge,seam);
    }
    if (rd.y < ridge1) {
        var col1: vec3f = shadeForestedSpur(az, rd.y, ridge1, 0.88, vec2f(84.0, 105.0), 3.1, pAmt, ag, mAmt, t);
        if (seam > 0.0) { col1 = mix(col1,shadeForestedSpur(otherAz, rd.y, ridge1, 0.88, vec2f(84.0, 105.0), 3.1, pAmt, ag, mAmt, t),seam); }
        sky = mix(sky, col1, 1.0 - smoothstep(ridge1 - 0.0022, ridge1, rd.y));
    }

    // Delicate silver-blue valley mist ribbon curving inside the distant alpine V-valley fold.
    var mistY1: f32 = 0.002 + 0.012 * sin(az * 6.0 - 0.4);
    if (seam > 0.0) { mistY1 = mix(mistY1,0.002 + 0.012 * sin(otherAz * 6.0 - 0.4),seam); }
    var vMist1: f32 = exp(-sq((az - 0.02) * 3.8)) * exp(-sq((rd.y - mistY1) / (0.022 + 0.016 * mAmt)));
    var wisp1: f32 = fbm4(vec2f(az * 13.0 + 0.20 * sin(t), rd.y * 36.0 - 0.12 * cos(t)));
    if (seam > 0.0) { wisp1 = mix(wisp1,fbm4(vec2f(otherAz * 13.0 + 0.20 * sin(t), rd.y * 36.0 - 0.12 * cos(t))),seam); }
    sky = mix(sky, vec3f(0.34, 0.40, 0.52), sat(vMist1 * smoothstep(0.28, 0.76, wisp1) * (0.40 + 0.45 * mAmt)));

    // Hillside (mid-left rolling forested mountain ridge sloping organically down-right behind the left arches,
    // kept low enough that the grand left Dolomite massif rises boldly above the treeline!).
    var hill2: f32 = 0.022 * sin(az * 4.4 - 0.7) + 0.018 * (fbm4(vec2f(az * 4.2 + 6.3, 4.7)) - 0.5);
    var sp2: f32 = spruceRidgeProfile(az, 68.0, 7.7);
    var ridge2: f32 = -0.018 + hill2 + 0.165 * (1.0 - smoothstep(-0.68, 0.08, az));
    ridge2 += (0.010 + 0.015 * sp2) * (0.65 + 0.35 * sat(uniforms.pines));
    if (seam > 0.0) {
        var altHill: f32 = 0.022 * sin(otherAz * 4.4 - 0.7) + 0.018 * (fbm4(vec2f(otherAz * 4.2 + 6.3, 4.7)) - 0.5);
        var altTips: f32 = spruceRidgeProfile(otherAz, 68.0, 7.7);
        var altRidge: f32 = -0.018 + altHill + 0.165 * (1.0 - smoothstep(-0.68, 0.08, otherAz));
        altRidge += (0.010 + 0.015 * altTips) * (0.65 + 0.35 * sat(uniforms.pines));
        ridge2 = mix(ridge2,altRidge,seam);
    }
    if (rd.y < ridge2) {
        var col2: vec3f = shadeForestedSpur(az, rd.y, ridge2, 0.56, vec2f(66.0, 88.0), 7.7, pAmt, ag, mAmt, t);
        if (seam > 0.0) { col2 = mix(col2,shadeForestedSpur(otherAz, rd.y, ridge2, 0.56, vec2f(66.0, 88.0), 7.7, pAmt, ag, mAmt, t),seam); }
        sky = mix(sky, col2*0.78, 1.0 - smoothstep(ridge2 - 0.0020, ridge2, rd.y));
    }

    // Hillside (interlocking mid-right forested mountain flank descending down-left into the valley crease).
    var hill3: f32 = 0.019 * sin(az * 5.0 + 1.8) + 0.015 * (fbm4(vec2f(az * 4.8 + 11.2, 8.3)) - 0.5);
    var sp3: f32 = spruceRidgeProfile(az, 62.0, 12.4);
    var ridge3: f32 = -0.048 + hill3 + 0.205 * smoothstep(-0.08, 0.58, az);
    ridge3 += (0.011 + 0.016 * sp3) * (0.65 + 0.35 * sat(uniforms.pines));
    if (seam > 0.0) {
        var altHill: f32 = 0.019 * sin(otherAz * 5.0 + 1.8) + 0.015 * (fbm4(vec2f(otherAz * 4.8 + 11.2, 8.3)) - 0.5);
        var altTips: f32 = spruceRidgeProfile(otherAz, 62.0, 12.4);
        var altRidge: f32 = -0.048 + altHill + 0.205 * smoothstep(-0.08, 0.58, otherAz);
        altRidge += (0.011 + 0.016 * altTips) * (0.65 + 0.35 * sat(uniforms.pines));
        ridge3 = mix(ridge3,altRidge,seam);
    }
    if (rd.y < ridge3) {
        var col3: vec3f = shadeForestedSpur(az, rd.y, ridge3, 0.38, vec2f(58.0, 78.0), 12.4, pAmt, ag, mAmt, t);
        if (seam > 0.0) { col3 = mix(col3,shadeForestedSpur(otherAz, rd.y, ridge3, 0.38, vec2f(58.0, 78.0), 12.4, pAmt, ag, mAmt, t),seam); }
        sky = mix(sky, col3, 1.0 - smoothstep(ridge3 - 0.0020, ridge3, rd.y));
    }

    // Second drifting valley mist streamer tucked lower between Spur 2 and Spur 3 right above the gorge river.
    var mistY2: f32 = -0.048 + 0.014 * sin(az * 5.2 + 0.8);
    if (seam > 0.0) { mistY2 = mix(mistY2,-0.048 + 0.014 * sin(otherAz * 5.2 + 0.8),seam); }
    var vMist2: f32 = exp(-sq((az + 0.03) * 3.1)) * exp(-sq((rd.y - mistY2) / (0.026 + 0.018 * mAmt)));
    var wisp2: f32 = fbm4(vec2f(az * 11.0 - 0.16 * sin(t), rd.y * 30.0 + 0.10 * cos(t) + 3.4));
    if (seam > 0.0) { wisp2 = mix(wisp2,fbm4(vec2f(otherAz * 11.0 - 0.16 * sin(t), rd.y * 30.0 + 0.10 * cos(t) + 3.4)),seam); }
    sky = mix(sky, vec3f(0.28, 0.34, 0.45), sat(vMist2 * smoothstep(0.30, 0.78, wisp2) * (0.35 + 0.44 * mAmt)));

    // Lower forested spur seen through the arches.
    var hill4: f32 = 0.016 * sin(az * 6.4 - 1.2) + 0.014 * (fbm4(vec2f(az * 5.6 + 19.5, 13.1)) - 0.5);
    var sp4: f32 = spruceRidgeProfile(az, 54.0, 19.3);
    var ridge4: f32 = -0.082 + hill4 + 0.095 * (1.0 - smoothstep(-0.65, -0.05, az)) + 0.075 * smoothstep(0.05, 0.52, az);
    ridge4 += (0.011 + 0.016 * sp4) * (0.65 + 0.35 * sat(uniforms.pines));
    if (seam > 0.0) {
        var altHill: f32 = 0.016 * sin(otherAz * 6.4 - 1.2) + 0.014 * (fbm4(vec2f(otherAz * 5.6 + 19.5, 13.1)) - 0.5);
        var altTips: f32 = spruceRidgeProfile(otherAz, 54.0, 19.3);
        var altRidge: f32 = -0.082 + altHill + 0.095 * (1.0 - smoothstep(-0.65, -0.05, otherAz)) + 0.075 * smoothstep(0.05, 0.52, otherAz);
        altRidge += (0.011 + 0.016 * altTips) * (0.65 + 0.35 * sat(uniforms.pines));
        ridge4 = mix(ridge4,altRidge,seam);
    }
    if (rd.y < ridge4) {
        var col4: vec3f = shadeForestedSpur(az, rd.y, ridge4, 0.18, vec2f(48.0, 68.0), 19.3, pAmt, ag, mAmt, t);
        if (seam > 0.0) { col4 = mix(col4,shadeForestedSpur(otherAz, rd.y, ridge4, 0.18, vec2f(48.0, 68.0), 19.3, pAmt, ag, mAmt, t),seam); }
        // Darken deep valley bottom organically toward the misty river canyon floor without washing into flat grey.
        var deepShade: f32 = mix(0.68, 1.0, smoothstep(-0.26, -0.06, rd.y));
        sky = mix(sky, col4 * deepShade, 1.0 - smoothstep(ridge4 - 0.0020, ridge4, rd.y));
    }

    return sky*vec3f(0.62,0.71,0.78);
}

fn evalAlpenglowSky(rd: vec3f, t: f32, eye: vec3f) -> vec3f {
    var axis: vec2f = normalize(vec2f(-0.86,0.50));
    var side: f32 = dot(rd.xz,vec2f(axis.y,-axis.x));
    var ahead: f32 = dot(rd.xz,axis);
    if (abs(side)+abs(ahead)<0.000001) { ahead = 0.000001; }
    var angle: f32 = atan2(side,ahead);
    return alpineChart(rd,t,eye,angle);
}

// Evaluate one 3D drooping-whorl alpine spruce along chord [t0, t1] inside its bounding cylinder.
// Returns vec4(premultipliedColor.rgb, opacity).
fn evalSingleSpruce(eye: vec3f, ray: vec3f, t0: f32, t1: f32, basePos: vec3f, treeH: f32, treeR: f32, h1: f32, h2: f32, h3: f32, sunDir: vec3f, pAmt: f32, ag: f32, mAmt: f32) -> vec4f {
    var acc: vec3f = vec3f(0.0);
    var trans: f32 = 1.0;
    var span: f32 = t1 - t0;
    var dt: f32 = span * 0.25;
    for (var s: i32 = 0; s < 4; s++) {
        if (trans < 0.04) { break; }
        var ts: f32 = t0 + (f32(s) + 0.5) * dt;
        var sp: vec3f = eye + ray * ts;
        var ly: f32 = sp.y - basePos.y;
        if (ly < -0.2 || ly > treeH) { continue; }
        var u: f32 = sat(ly / treeH);
        var relXZ: vec2f = sp.xz - basePos.xz;
        var r: f32 = length(relXZ);

        // Tapered dark trunk core subtly visible near the lower skirt and through outer bough gaps.
        var trunkR: f32 = 0.095 * (1.0 - 0.72 * u) * (0.75 + 0.35 * h3);
        var trunkHit: f32 = (1.0 - smoothstep(trunkR * 0.7, trunkR * 1.25, r)) * (1.0 - smoothstep(0.32, 0.75, u));

        // Multi-tiered drooping spruce bough whorls with star-shaped azimuthal branch lobes.
        var envR: f32 = treeR * pow(max(0.0, 1.0 - u), 0.74) * (0.48 + 0.52 * smoothstep(0.0, 0.13, u));
        var wFreq: f32 = 2.25 + 1.05 * h2;
        var wp: f32 = (ly + 0.42 * r) * wFreq + h1 * 6.0;
        var wFrac: f32 = fract(wp);
        var wTierId: f32 = floor(wp);
        var tierSkirt: f32 = 0.75 + 0.35 * pow(max(0.0, 1.0 - wFrac), 0.72);

        var ang: f32 = atan2(relXZ.y, relXZ.x + 1e-6);
        var lobes: f32 = 5.0 + floor(h3 * 2.99);
        var branchLobe: f32 = 0.81 + 0.22 * cos(ang * lobes + wTierId * 2.399 + h1 * 6.283);

        // Organic 3D needle-cluster breakup carving jagged branch tips and tiny sky gaps.
        var needle: f32 = noise2(vec2f(ang * 3.6 + ly * 2.4 + h2 * 13.7, r * 4.8 + ly * 2.9 + h1 * 9.1));
        var fineN: f32 = noise2(vec2f(sp.x * 5.2 + sp.z * 3.7, sp.y * 6.1 + h3 * 7.0));
        var boughR: f32 = envR * tierSkirt * branchLobe + (needle - 0.46) * 0.28 * treeR * (1.0 - 0.55 * u);
        var radialFrac: f32 = r / max(0.08, boughR);
        var crownMask: f32 = (1.0 - smoothstep(boughR - 0.22, boughR + 0.08, r)) * smoothstep(0.02, 0.10, u);
        var gapMask: f32 = smoothstep(0.20, 0.64, needle * 0.62 + fineN * 0.38 + 0.46 * (1.0 - sat(radialFrac)));
        var foliage: f32 = crownMask * gapMask;

        var stepAlpha: f32 = sat(max(foliage * 0.86, trunkHit * 0.94));
        if (stepAlpha < 0.02) { continue; }

        // Volumetric 3D bough shading: deep dark interior AO, alpine spruce/larch species tint, dusk + alpenglow rim.
        var dirXZ: vec2f = relXZ / max(0.05, r);
        var bn: vec3f = normalize(vec3f(dirXZ.x * 0.78, 0.48 + 0.40 * (1.0 - wFrac), dirXZ.y * 0.78));
        var outer: f32 = sat(radialFrac * 0.85 + u * 0.32);
        var coreAO: f32 = mix(0.22, 1.0, smoothstep(0.15, 0.92, outer));
        var ndl: f32 = sat(dot(bn, sunDir));
        var skyFill: f32 = 0.30 + 0.70 * sat(bn.y * 0.55 + 0.45);

        // Varied conifer palette: deep blue-black Norway spruce, rich emerald pine, subtle olive-larch highlights.
        var deepSpruce: vec3f = mix(vec3f(0.008, 0.022, 0.016), vec3f(0.012, 0.028, 0.014), h3) * pAmt;
        var tipSpruce: vec3f = mix(vec3f(0.036, 0.074, 0.036), vec3f(0.068, 0.102, 0.042), h2) * pAmt;
        var leafAlb: vec3f = mix(deepSpruce, tipSpruce, sat(0.45 * outer + 0.35 * fineN + 0.20 * u));

        var sCol: vec3f = leafAlb * coreAO * (
            vec3f(0.32, 0.42, 0.56) * skyFill +
            vec3f(1.15, 0.62, 0.44) * ndl * (0.45 + 0.55 * ag) * smoothstep(-1.0, 14.0, sp.y)
        );
        // Subtle rosy coral alpenglow grazing high cliff-top and ridge-crest spruce boughs.
        var highCrown: f32 = smoothstep(10.0, 23.0, sp.y) * smoothstep(0.38, 0.96, u);
        sCol += vec3f(0.078, 0.040, 0.024) * ag * highCrown * (0.35 + 0.65 * ndl) * coreAO;

        if (trunkHit > foliage) {
            sCol = vec3f(0.034, 0.026, 0.020) * (0.35 + 0.65 * skyFill);
        }
        sCol = applyAlpineFog(sCol, ts, ray, mAmt, ag);
        acc += sCol * stepAlpha * trans;
        trans *= (1.0 - stepAlpha);
    }
    return vec4f(acc, 1.0 - trans);
}

// Traverse the support cells front to back. Sample branch structure only
// along the portion of the ray inside the tapered crown.
fn compositeConifers(eye: vec3f, ray: vec3f, bgCol: vec3f, depth: f32, sunDir: vec3f) -> vec4f {
    var pAmt: f32 = 0.55+0.85*sat(uniforms.pines);
    var ag: f32 = 0.45+0.85*sat(uniforms.alpenglow);
    var cellSize: f32 = 1.86;
    var farT: f32 = min(64.0,depth);
    var tCur: f32 = max(1.0,min((eye.x-18.2)/max(-ray.x,0.01),(eye.y-10.5)/max(-ray.y,0.01)));
    tCur = min(tCur,(eye.z+24.0)/max(-ray.z,0.01));
    tCur = min(tCur,(-6.0-eye.z)/max(ray.z,0.01));
    if (rigChanged()) {
        var invTree: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
        var standA: vec3f = (vec3f(-66.959,-5.099,-59.519)-eye)*invTree;
        var standB: vec3f = (vec3f(74.399,32.999,44.639)-eye)*invTree;
        var startOn: vec3f = min(standA,standB);
        var endOn: vec3f = max(standA,standB);
        tCur = max(0.01,max(startOn.x,max(startOn.y,startOn.z)));
        farT = min(farT,min(endOn.x,min(endOn.y,endOn.z)));
    }
    var invA: f32 = 1.0/max(0.00001,dot(ray.xz,ray.xz));
    var cell: vec2f = floor((eye.xz+ray.xz*tCur)/cellSize);
    var stepDir: vec2f = 2.0*step(vec2f(0.0),ray.xz)-vec2f(1.0);
    var absDir: vec2f = max(abs(ray.xz),vec2f(1e-5));
    var tDelta: vec2f = vec2f(cellSize)/absDir;
    var nextBound: vec2f = (cell+max(stepDir,vec2f(0.0)))*cellSize;
    var tMax: vec2f = (nextBound-eye.xz)/(absDir*stepDir);
    var trans: f32 = 1.0;
    var opticalDepth: f32 = 0.0;
    var col: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i < 51; i++) {
        if (trans < 0.035 || tCur >= farT) { break; }
        var y: f32 = eye.y+ray.y*tCur;
        if (y > 33.0 || y < -5.1) { break; }
        var id: vec2i = vec2i(cell)+vec2i(36,32);
        if (!rigChanged() && (id.x >= 56 || id.y < 8)) { break; }
        if (id.x < 0 || id.x >= 76 || id.y < 0 || id.y >= 56) { break; }
        var root: vec4f = textureLoad(standTex,id,0);
        if (root.w>0.0 && y < root.z+root.w+2.7*abs(ray.y) && y>root.z-0.31-2.7*abs(ray.y)) {
            var axis: vec2f = root.xy-eye.xz;
            var mid: f32 = dot(axis,ray.xz)*invA;
            var perp: vec2f = axis-mid*ray.xz;
            var hitY: f32 = eye.y+ray.y*mid-root.z;
            var margin: vec2f = abs(root.xy-(cell+vec2f(0.5))*cellSize);
            var radius: f32 = min(0.92-max(margin.x,margin.y),0.226*root.w);
            var disc: f32 = sq(radius)-dot(perp,perp);
            if (disc>0.0 && hitY<root.w+radius*sqrt(invA)*abs(ray.y) && hitY> -radius*sqrt(invA)*abs(ray.y)) {
                var halfChord: f32 = sqrt(disc*invA);
                var lo: f32 = max(0.01,mid-halfChord);
                var hi: f32 = min(farT,mid+halfChord);
                if (lo<hi) {
                    var a: f32 = hash21(vec2i(round((cell+vec2f(4.21,1.67))*100.0)));
                    var b: f32 = hash21(vec2i(round((cell.yx+vec2f(1.92,13.0))*100.0)));
                    var c: f32 = fract(9.14*a+3.2*b);
                    var tree: vec4f = evalSingleSpruce(eye,ray,lo,hi,vec3f(root.x,root.z,root.y),root.w,radius,a,b,c,sunDir,pAmt,ag,uniforms.mist);
                    col += tree.rgb*trans;
                    opticalDepth += mid*tree.a*trans;
                    trans *= 1.0-tree.a;
                }
            }
        }
        if (tMax.x < tMax.y) {
            tCur = tMax.x;
            tMax.x += tDelta.x;
            cell.x += stepDir.x;
        } else {
            tCur = tMax.y;
            tMax.y += tDelta.y;
            cell.y += stepDir.y;
        }
    }
    return vec4f(col+trans*bgCol,opticalDepth+trans*depth);
}
fn renderPass(uv: vec2f) -> vec3f {
    var res: vec2f = max(uniforms.resolution,vec2f(1.0));
    var film: vec2f = (uv-vec2f(0.5))*res/min(res.y,res.x*1.24);
    var t: f32 = fract(uniforms.time)*TAU;
    var phase: f32 = fract(uniforms.travel)*TAU-2.19911486;
    var swing: f32 = sin(phase);
    var boom: f32 = cos(phase);
    var eye: vec3f = vec3f(28.8+3.6*boom+(uniforms.drift-0.5)*4.0,14.2+1.45*sin(phase+0.45)+(uniforms.altitude-0.5)*4.6,-14.0+5.2*swing);
    var targetPoint: vec3f = vec3f(2.5,11.55+0.88*swing,0.88+1.35*swing);
    var fwd: vec3f = normalize(targetPoint-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    var ray: vec3f = normalize(fwd*1.14+right*film.x+up*film.y);
    if (rigChanged()) {
        eye = rigOrigin(eye,right,up,fwd,12.0);
        ray = normalize(rigDirection(fwd*1.14+rigFov()*(right*film.x+up*film.y),right,up,fwd));
        if (eye.y<groundProfile(eye.xz).x ||
            (eye.z>10.0 && eye.z>faceProfile(eye.xy) && eye.y<groundProfile(eye.xz).y && bore(eye)>0.0)) {
            return vec3f(0.007,0.006,0.009);
        }
    }
    var sunDir: vec3f = normalize(vec3f(0.29,0.29,-0.92));
    var bestT: f32 = 84.0;
    var material: f32 = 0.0;
    var entry: f32 = max(0.2,(eye.x-9.75)/max(0.01,-ray.x));
    var exitT: f32 = (eye.x+0.12)/max(0.01,-ray.x);
    // Clip from either bank, along the tracks and from inside a bay.
    // Include the curve of the outer pier near the south end.
    if (rigChanged()) {
        var invRay: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
        var aabbA: vec3f = (vec3f(-0.12,-7.0,-24.05)-eye)*invRay;
        var aabbB: vec3f = (vec3f(10.41,12.51,22.05)-eye)*invRay;
        var first: vec3f = min(aabbA,aabbB);
        var last: vec3f = max(aabbA,aabbB);
        entry = max(0.018,max(first.x,max(first.y,first.z)));
        exitT = min(last.x,min(last.y,last.z));
    }
    var d: f32 = entry;
    if (entry<=exitT && (rigChanged() || (ray.x < -0.10 && (ray.y < 0.0 || eye.y+ray.y*entry<12.6)))) {
        for (var i: i32 = 0; i < 112; i++) {
            if (d > min(65.0,exitT)) { break; }
            if (i>=62 && !rigChanged()) { break; }
            var p: vec3f = eye+ray*d;
            var hit: vec2f = bridge(p);
            if (hit.x < 0.00047*d) {
                bestT = d;
                material = hit.y;
                break;
            }
            d += max(0.014,hit.x*0.77);
        }
    }
    var gT: f32 = traceGorge(eye,ray,bestT);
    var col: vec3f = vec3f(0.0);
    if (gT < bestT) {
        bestT = gT;
        col = shadeGorge(eye+ray*gT,ray,sunDir);
    } else if (material > 0.0) {
        var p: vec3f = eye+ray*bestT;
        var v: vec3f = vec3f(0.017,0.0,0.0);
        var n: vec3f = normalize(vec3f(bridge(p+v).x-bridge(p-v).x,
                                bridge(p+v.yxz).x-bridge(p-v.yxz).x,
                                bridge(p+v.yzx).x-bridge(p-v.yzx).x)+vec3f(1e-6));
        col = shadeViaduct(p,n,material,ray,sunDir,bestT);
    } else {
        col = evalAlpenglowSky(ray,t,eye);
    }
    if (ray.y < -0.10 || (rigChanged() && ray.y < -0.0001)) {
        var waterT: f32 = (-3.58-eye.y)/ray.y;
        var wp: vec3f = eye+ray*waterT;
        var bank: f32 = abs(wp.z-3.0*sin(0.14*wp.x+0.8));
        if (waterT<bestT && bank<3.8) {
            var curl: f32 = noise2(vec2f(wp.x*3.8+0.15*sin(t),wp.z*11.0+0.19*cos(t)));
            var foam: f32 = smoothstep(0.52,0.91,curl)*smoothstep(0.5,1.82,bank);
            var shade: f32 = smoothstep(1.1,4.2,abs(wp.x-viaductX(wp.z)));
            col = (0.41+0.59*shade)*mix(vec3f(0.008,0.026,0.035),vec3f(0.068,0.12,0.16),0.34*curl+0.47*foam);
            bestT = waterT;
        }
    }
    if (bestT < 84.0) { col = applyAlpineFog(col,bestT,ray,uniforms.mist,0.45+0.85*uniforms.alpenglow); }
    for (var i: i32 = 0; i < 6; i++) {
        var z: f32 = f32(i)*6.0-12.0;
        var offset: vec3f = vec3f(viaductX(z)+1.015,10.45,z)-eye;
        var l: f32 = dot(offset,ray);
        if (l<=0.0 || l>bestT+0.20) { continue; }
        var delta: vec3f = offset-l*ray;
        var r2: f32 = dot(delta,delta);
        var lampColor: vec3f = mix(vec3f(2.6,1.05,0.21),vec3f(2.8,0.11,0.02),step(4.5,f32(i)));
        col += uniforms.lamps*lampColor*(exp(-r2*170.0)*1.85+exp(-r2*9.0)*0.062);
    }
    var covered: vec4f = compositeConifers(eye,ray,col,bestT,sunDir);
    col = covered.rgb;
    // Integrate valley mist along the visible ray, held low in the river
    // trough. Use the canopy opacity to weight the path length.
    if (uniforms.mist>0.01 && ray.y < -0.035) {
        var start: f32 = max(0.0,(eye.y-9.0)/(-ray.y));
        var endT: f32 = min(covered.w,(eye.y+2.0)/(-ray.y));
        var dw: f32 = max(0.0,endT-start)/8.0;
        var tau: f32 = 0.0;
        for (var k: i32 = 0; k < 8; k++) {
            if (dw < 0.001) { break; }
            var p: vec3f = eye+ray*(start+(f32(k)+0.5)*dw);
            var field: vec2f = vec2f(0.142*p.x+0.085*p.z,0.45*p.y-0.035*p.z);
            var air: f32 = noise2(field+vec2f(sin(t),0.43*cos(t)));
            var eddy: f32 = noise2(field*2.64+vec2f(air+0.8*cos(t),air+0.30*sin(t)));
            var fall: f32 = exp(-sq((p.y-2.5-2.0*air)*0.54)-sq((p.z-1.5)*0.12));
            tau += fall*smoothstep(0.31,0.75,air*0.55+0.45*eddy)*(1.0-smoothstep(9.0,24.0,p.x));
        }
        col = mix(col,vec3f(0.105,0.136,0.187),1.0-exp(-tau*dw*uniforms.mist*0.054));
    }
    return max(col,vec3f(0.0));
}
fn draw(uv: vec2f) -> vec4f { return vec4f(renderPass(uv),1.0); }

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
