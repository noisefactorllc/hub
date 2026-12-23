// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    canopy: f32,
    ripples: f32,
    mist: f32,
    tannin: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var branchTex: texture_2d<f32>;
@group(0) @binding(2) var listTex: texture_2d<f32>;
@group(0) @binding(3) var standTex: texture_2d<f32>;
@group(0) @binding(4) var mirrorTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
fn sat(x: f32) -> f32 { return clamp(x,0.0,1.0); }
fn sq(x: f32) -> f32 { return x*x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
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

fn rigBlend() -> f32 {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
    var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var shift: f32 = 0.2*length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

fn lagoonCenterX(z: f32) -> f32 {
    var a: f32 = z*TAU/PERIOD_Z;
    return 1.13*sin(a)-0.38*cos(2.0*a+0.5)+0.086*cos(3.0*a-0.71);
}

fn boat() -> vec3f {
    var t: f32 = fract(uniforms.time)*TAU;
    var z: f32 = fract(uniforms.travel)*PERIOD_Z;
    var x: f32 = lagoonCenterX(z)+(uniforms.drift-0.5)*0.86+0.065*sin(t);
    var h: f32 = 1.24+(uniforms.altitude-0.5)*0.62+0.022*cos(2.0*t);
    return vec3f(x,h,z);
}

fn lagoonBasis() -> mat3x3f {
    var eye: vec3f = boat();
    var look: vec3f = vec3f(lagoonCenterX(eye.z+10.4),2.14+(uniforms.altitude-0.5)*0.24,eye.z+12.0);
    var front: vec3f = normalize(look-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),front));
    return mat3x3f(right,cross(front,right),front);
}
fn lagoonEye() -> vec3f {
    var eye: vec3f = boat();
    if (rigChanged()) {
        let axes = lagoonBasis();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],3.2);
    }
    return eye;
}
fn lagoonFrame() -> mat3x3f {
    let a = lagoonBasis();
    return mat3x3f(rigDirection(a[0],a[0],a[1],a[2]),rigDirection(a[1],a[0],a[1],a[2]),rigDirection(a[2],a[0],a[1],a[2]));
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(mix(hash21(vec2i(round((i)*100.0))), hash21(vec2i(round((i + vec2f(1.0, 0.0))*100.0))), u.x),
               mix(hash21(vec2i(round((i + vec2f(0.0, 1.0))*100.0))), hash21(vec2i(round((i + vec2f(1.0, 1.0))*100.0))), u.x), u.y);
}

fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(vec2i(round((vec2f(i.x,y0))*100.0))),hash21(vec2i(round((vec2f(i.x+1.0,y0))*100.0))),u.x),
               mix(hash21(vec2i(round((vec2f(i.x,y1))*100.0))),hash21(vec2i(round((vec2f(i.x+1.0,y1))*100.0))),u.x),u.y);
}

// Intersect a tapered circular frustum and close each end with a sphere.
// Keep the normal in world coordinates for grazing and wet-bark highlights.
fn limbHit(eye: vec3f, ray: vec3f, a: vec4f, b: vec4f, clipDepth: f32, limit: f32) -> vec4f {
    var axis: vec3f = b.xyz-a.xyz;
    var len: f32 = max(0.001,length(axis));
    axis /= len;
    var q: vec3f = eye-a.xyz;
    var w: f32 = dot(axis,ray);
    var s: f32 = dot(axis,q);
    var slope: f32 = (b.w-a.w)/len;
    var delta: vec3f = q-axis*s;
    var v: vec3f = ray-axis*w;
    var r: f32 = a.w+s*slope;
    var k: f32 = w*slope;
    var A: f32 = dot(v,v)-k*k;
    var B: f32 = dot(v,delta)-k*r;
    var C: f32 = dot(delta,delta)-r*r;
    var disc: f32 = B*B-A*C;
    var d: f32 = limit;
    var normal: vec3f = vec3f(0.0);
    if (disc>0.0 && abs(A)>1e-7) {
        var t: f32 = (-B-sqrt(disc))/A;
        var h: f32 = s+t*w;
        if (h>=0.0 && h<=len && t>clipDepth && t<d) {
            d = t;
            normal = (delta+t*v)-axis*(slope*(r+k*t));
        }
    }
    var nearT: f32 = -dot(q,ray);
    var da: vec3f = q+ray*nearT;
    var da2: f32 = a.w*a.w-dot(da,da);
    if (da2>0.0) {
        var t: f32 = nearT-sqrt(da2);
        if (t>clipDepth && t<d) { d = t; normal = q+t*ray; }
    }
    var db: vec3f = da-axis*len+ray*(w*len);
    var db2: f32 = b.w*b.w-dot(db,db);
    if (db2>0.0) {
        var t: f32 = nearT+w*len-sqrt(db2);
        if (t>clipDepth && t<d) { d = t; normal = q-axis*len+t*ray; }
    }
    return vec4f(normal,d);
}

fn rootTunnel(eye: vec3f, ray: vec3f, limit: f32, layer: i32) -> vec4f {
    // A reflected ray only sees geometry above the water plane.
    var clipDepth: f32 = 0.025;
    if (layer==1) { clipDepth = -eye.y/max(0.0001,ray.y); }
    var uv: vec2f = ray.xy/max(ray.z,0.001)*vec2f(0.3125,0.45)+vec2f(0.5);
    if (rigChanged()) {
        var direction: vec3f = ray;
        if (layer==1) { direction.y = -direction.y; }
        var localDir: vec3f = transpose(lagoonFrame())*direction;
        uv = localDir.xy/max(localDir.z,0.001)*vec2f(0.3125,0.45)+vec2f(0.5);
    }
    var tile: vec2i = vec2i(clamp(uv,vec2f(0.0),vec2f(0.99999))*vec2f(72.0,48.0));
    var closest: vec4f = vec4f(0.0,0.0,0.0,limit);
    var jump: vec4f = textureLoad(standTex,tile+vec2i(0,48*layer),0);
    for (var block: i32 = 0; block<3; block++) {
        var activeSet: u32 = u32(jump[block]);
        for (var j: i32 = 0; j<18; j++) {
            if (activeSet==0u) { break; }
            var lowest: u32 = activeSet & (~activeSet+1u);
            var col: i32 = i32(bitcast<u32>(f32(lowest)) >> 23u)-127;
            activeSet = activeSet & (activeSet-1u);
            var groupId: i32 = block*18+col;
            // Include the two rear stands, cell phase and full root reach.
            if (!rigChanged() && f32(groupId/3)*2.0-10.0>closest.w*ray.z) { return closest; }
            var bits: vec4f = textureLoad(listTex,tile+vec2i(col*72,(block+3*layer)*48),0);
            var left: u32 = u32(bits.x) | (u32(bits.y)<<16u);
            var right: u32 = u32(bits.z) | (u32(bits.w)<<16u);
            for (var i: i32 = 0; i<64; i++) {
                var mask: u32 = left;
                var offset: i32 = 0;
                if (left==0u) { mask = right; offset = 32; }
                if (mask==0u) { break; }
                var lowBit: u32 = mask & (~mask+1u);
                var index: i32 = i32(bitcast<u32>(f32(lowBit)) >> 23u)-127;
                if (offset==0) { left = left & (left-1u); }
                else { right = right & (right-1u); }
                var id: i32 = (groupId%27)*64+offset+index;
                var row: i32 = 2*(groupId/27);
                var a: vec4f = textureLoad(branchTex,vec2i(id,row),0);
                var b: vec4f = textureLoad(branchTex,vec2i(id,row+1),0);
                var hit: vec4f = limbHit(eye,ray,a,b,clipDepth,closest.w);
                if (hit.w<closest.w) { closest = hit; }
            }
        }
    }
    return closest;
}

// Lenticels soften with distance and a band of moss follows the tide mark.
fn bark(p: vec3f, n: vec3f, d: vec3f, depth: f32, t: f32) -> vec3f {
    var y: f32 = p.y;
    var mottle: f32 = mappedNoise(vec2f(p.x * 3.8 + p.y * 0.65, p.z * 3.5 + p.y * 0.45), 84.0);
    var grain: f32 = mappedNoise(vec2f(p.x * 11.5 + mottle * 1.6, p.z * 11.0 + p.y * 4.2), 264.0);
    var lenticel: f32 = mappedNoise(vec2f(p.x * 26.0 + p.y * 14.0, p.z * 24.0 - p.y * 9.0), 576.0);
    var footprint: f32 = smoothstep(6.5, 17.0, depth);
    lenticel = mix(lenticel, 0.5, 0.80 * footprint);
    var fissure: f32 = smoothstep(0.04, 0.24, abs(grain - 0.52));
    var dry: f32 = smoothstep(0.08, 0.56, y + 0.22 * (mottle - 0.5));
    var canopyShade: f32 = mappedNoise(vec2f(p.x * 1.65 - 0.45 * y + 0.12 * cos(t), p.z * (32.0/PERIOD_Z) - 0.22 * y), 32.0);
    var sun: f32 = smoothstep(0.30, 0.72, canopyShade + 0.22 * (mottle - 0.50));
    var light: vec3f = normalize(vec3f(0.35, 0.56, 0.63));
    var perturbed: vec3f = normalize(n + vec3f(grain - 0.5, (lenticel - 0.5) * 0.65, mottle - 0.5) * (0.28 + 0.14 * mottle));
    var lambert: f32 = sat(dot(perturbed, light));
    var rim: f32 = pow(1.0 - sat(dot(-d, perturbed)), 2.8);
    var moist: f32 = pow(sat(dot(reflect(d, perturbed), light)), 22.0);
    var darkBark: vec3f = vec3f(0.068, 0.048, 0.034);
    var warmBark: vec3f = vec3f(0.245, 0.178, 0.122);
    var lichenGrey: vec3f = vec3f(0.311, 0.318, 0.294);
    var wood: vec3f = mix(darkBark, warmBark, sat(0.45 * mottle + 0.35 * grain + 0.20 * lenticel));
    var shell: vec3f = mix(wood, lichenGrey, smoothstep(0.56, 0.79, mottle * 0.65 + lenticel * 0.35) * dry);
    var mossBand: f32 = smoothstep(0.16, 0.52, y) * (1.0 - smoothstep(0.62, 1.45, y)) * smoothstep(0.56, 0.84, grain);
    shell = mix(shell, vec3f(0.062, 0.088, 0.032), mossBand * 0.45);
    var base: vec3f = shell * (0.68 + 0.32 * fissure) * (0.22 + 0.78 * dry);
    var indirect: vec3f = vec3f(0.128, 0.152, 0.177) * (0.52 + 0.48 * perturbed.y);
    var key: vec3f = vec3f(1.14, 0.96, 0.794) * (0.14 + 1.18 * sun * uniforms.sunbeams) * (lambert * 0.78 + 0.68 * rim);
    var sideFill: vec3f = vec3f(0.185, 0.155, 0.115) * sat(dot(perturbed, normalize(vec3f(lagoonCenterX(p.z) - p.x, 1.6, 1.6)))) * dry;
    var wet: vec3f = vec3f(0.92, 0.72, 0.48) * (sun + 0.14) * (0.015 * rim + moist * (0.125 - 0.105 * dry));
    var caustic: f32 = sq(sat(0.65 - 0.5 * cos(9.0 * y + 1.45 * sin(3.6 * p.x + t) + 0.65 * mottle)));
    var bounce: f32 = smoothstep(0.32, 0.90, mottle + 0.38 * lenticel) * caustic;
    var waterFill: vec3f = vec3f(0.125, 0.072, 0.018) * bounce * sat(1.30 - y) * sat(0.42 - perturbed.y);
    var cavity: f32 = smoothstep(0.02, 0.68, y) * 0.46 + 0.54;
    var glint: vec3f = vec3f(0.061,0.082,0.099) * dry * rim * (0.2 + 0.8 * fissure);
    return glint + base * (indirect + key + sideFill) * cavity + wet + waterFill;
}

// Integrate backlit leaves across the dome and denser bank vegetation.
fn crown(eye: vec3f, ray: vec3f, extent: f32, bg: vec3f, t: f32) -> vec3f {
    var v: f32 = length(vec2f(0.54 * ray.x, max(0.0, ray.y)));
    var A: f32 = max(0.00001, v * v);
    var B: f32 = ray.y * eye.y + 0.54 * 0.54 * eye.x * ray.x;
    var C: f32 = eye.y * eye.y + sq(0.54 * eye.x);
    if (v * extent + sqrt(C) < 2.50) { return bg; }
    var sun: vec3f = normalize(vec3f(0.285, 0.42, 0.88));
    var halo: f32 = pow(sat(dot(sun, ray)), 12.0);
    var col: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    for (var i: i32 = 0; i < 11; i++) {
        var h: f32 = f32(i) * 0.46 + 2.66;
        if (rigChanged() && C>=h*h) { continue; }
        var path: f32 = (sqrt(max(0.001, B * B - A * (C - h * h))) - B) / A;
        if (path >= extent || through < 0.020) { break; }
        var p: vec3f = eye + ray * path;
        var x: f32 = p.x - lagoonCenterX(p.z);
        var u: f32 = h * atan2(0.54 * p.x, p.y + 0.0001);
        var air: f32 = 1.0 - smoothstep(9.0, 24.5, path);
        var warp: f32 = mappedNoise(vec2f(u * 0.42 + h * 0.37, p.z * (8.0/PERIOD_Z) + h * 0.29), 8.0);
        var a: f32 = mappedNoise(vec2f(u * 0.56 + 0.48 * warp + 0.25 * h, p.z * (10.0/PERIOD_Z) + 0.35 * h), 10.0);
        if (i==0 && a+0.52*warp<0.88) { continue; }
        var b: f32 = mappedNoise(vec2f(1.42 * u + 1.05 * h, (38.0/PERIOD_Z) * p.z + 0.65 * warp), 38.0);
        var c: f32 = mappedNoise(vec2f(u * 4.85 + h * 5.7, p.z * (118.0/PERIOD_Z)), 118.0);
        var flankWall: f32 = smoothstep(1.35, 3.85, abs(x)) * smoothstep(0.65, 3.2, p.y);
        var density: f32 = 0.42 * a + 0.33 * b + 0.25 * c + 0.14 * uniforms.canopy + 0.14 * flankWall;
        var edge: f32 = 0.785 - 0.115 * flankWall - 0.115 * smoothstep(4.1, 7.6, h);
        edge += (1.0-smoothstep(2.86,4.64,h)) * (0.215-0.34*warp);
        if (density < edge - 0.15) { continue; }
        var q: vec2f = vec2f(u * 9.8 + h * 3.4 + 0.20 * sin(t + h + 2.8 * u), p.z * (268.0/PERIOD_Z) + 1.25 * h);
        var leaf: f32 = mappedNoise(q, 268.0);
        var vein: f32 = mix(mappedNoise((590.0/268.0)*q, 590.0), 0.50, smoothstep(8.5, 18.5, path));
        var clump: f32 = smoothstep(edge - 0.042, edge + 0.028, density + 0.44 * (leaf - 0.50) + 0.24 * (vein - 0.50));
        var sunPass: f32 = sat(0.28 + 0.72 * (c - 0.46) + 0.52 * (vein - 0.42) + 0.36 * halo + 0.32 * (a - 0.48));
        var deepGreen: vec3f = vec3f(0.008, 0.018, 0.006);
        var midGreen: vec3f = vec3f(0.068, 0.128, 0.024);
        var goldenLeaf: vec3f = vec3f(0.341, 0.393, 0.079);
        var lit: vec3f = mix(deepGreen, midGreen, sat(sunPass * 1.15));
        lit *= 0.36 + 0.64 * smoothstep(0.18, 0.80, a);
        var backlit: f32 = smoothstep(0.56, 0.90, leaf * 0.48 + vein * 0.52) * (0.55 + 1.35 * halo + 0.45 * uniforms.sunbeams);
        lit += goldenLeaf * backlit * (1.0 - 0.45 * flankWall);
        lit = mix(vec3f(0.115, 0.118, 0.058) * (0.70 + 0.45 * uniforms.sunbeams), lit, air);
        clump *= smoothstep(0.0, 0.42, extent - path);
        col += lit * through * clump;
        through *= 1.0 - clump;
    }
    return col + bg * through;
}

fn endStand(eye: vec3f, dir: vec3f, distanceZ: f32) -> vec3f {
    // An irregular stand on the outside of the bend, behind the near trees.
    var p: vec3f = eye+dir*(distanceZ/max(0.56,abs(dir.z)));
    var x: f32 = p.x-lagoonCenterX(p.z);
    var y: f32 = p.y-0.91;
    var twist: f32 = p.z*TAU/24.0;
    var tilt: f32 = sin(twist);
    var a: f32 = mappedNoise(vec2f(1.37*x+0.76*y,p.z*0.375+1.63*y),9.0);
    var b: f32 = mappedNoise(vec2f(x*4.9+1.81*y,p.z*0.5+5.73*y),12.0);
    var c: f32 = mappedNoise(vec2f(x*18.6-4.83*y,p.z+16.80*y),24.0);
    var d: f32 = mappedNoise(vec2f(x*34.8+4.68*y,p.z*2.5+37.0*y),60.0);
    var height: f32 = y+0.39*abs(x)+0.9*a;
    var light: f32 = smoothstep(0.18,0.93,a*0.65+0.31*b+0.19*c);
    var floorCol: vec3f = vec3f(0.051,0.031,0.024)*(0.14+0.88*b+0.67*c);
    var distant: vec3f = mix(vec3f(0.009,0.025,0.024),vec3f(0.119,0.160,0.032),light);
    var shade: vec3f = mix(floorCol,distant,smoothstep(-0.25,1.81,height));
    shade *= (0.17+c*0.96+d*0.81);
    var sapling: f32 = x*1.03-0.11*y+0.11*sin(1.47*y+1.19*x+tilt)+0.27*tilt;
    var stem: f32 = abs(fract(sapling)-0.5);
    var small: f32 = 1.0-smoothstep(0.025,0.066,stem);
    shade *= 1.0-small*(0.76-0.23*c);
    var sky: f32 = smoothstep(7.3,12.2,height+2.8*b+3.20*d);
    var halo: f32 = pow(sat(dot(dir,normalize(vec3f(0.25,0.52,0.87)))),17.0);
    var sun: vec3f = vec3f(0.49,0.60,0.72)+vec3f(1.13,0.93,0.70)*halo;
    return mix(shade,sun,sky);
}
// Cross the far bank continuously as the boat advances into a new stand.
fn distantGrove(eye: vec3f, dir: vec3f, t: f32) -> vec3f {
    var phase: f32 = fract(eye.z*sign(dir.z)/8.0);
    var a: vec3f = endStand(eye,dir,30.0-8.0*phase);
    var b: vec3f = endStand(eye,dir,38.0-8.0*phase);
    if (rigChanged() && abs(dir.z)<0.50) {
        var bank: vec3f = endStand(eye,dir,30.0);
        return mix(bank,mix(a,b,smoothstep(0.22,0.95,phase)),1.0-rigBlend()*(1.0-smoothstep(0.0,0.50,abs(dir.z))));
    }
    return mix(a,b,smoothstep(0.22,0.95,phase));
}

fn humidAir(eye: vec3f, dir: vec3f, dist: f32, t: f32, col: vec3f) -> vec3f {
    var haze: f32 = 1.0-exp(-max(0.0,dist-2.6)*(0.017+0.028*uniforms.mist));
    var result: vec3f = mix(col,vec3f(0.216,0.197,0.173),haze*haze);
    var amount: f32 = 0.0;
    for (var i: i32 = 0; i<7; i++) {
        var worldZ: f32 = (floor(eye.z/4.0)+sign(dir.z)*f32(i)+0.52)*4.0;
        var s: f32 = (worldZ-eye.z)*sign(dir.z)/max(0.001,abs(dir.z));
        if (s>=dist+1.35) { break; }
        if (s<0.2) { continue; }
        var p: vec3f = eye+s*dir;
        var key: f32 = wrapMod(floor(worldZ/4.0),6.0);
        var u: f32 = p.x-lagoonCenterX(worldZ)-((0.64+0.14*cos(4.7*key))*p.y-1.69+2.68*cos(key*4.7));
        var width: f32 = 0.34+0.27*smoothstep(2.72,6.21,p.y);
        var streak: f32 = 0.41+0.59*noise2(vec2f(39.0*u+0.33*sin(t),key*6.2));
        var band: f32 = exp(-sq(u/width))+0.52*exp(-sq((u-width)*6.35));
        var fade: f32 = smoothstep(0.8,3.68,s)*(1.0-smoothstep(14.0,25.0,s));
        fade *= smoothstep(-1.3,1.3,dist-s)*smoothstep(0.1,2.6,p.y)*(1.0-smoothstep(4.8,7.0,p.y));
        amount += fade*band*streak;
    }
    return result+vec3f(0.276,0.222,0.139)*amount*uniforms.sunbeams*(0.31+1.12*uniforms.mist);
}

fn viewForest(eye: vec3f, dir: vec3f, hit: vec4f, t: f32) -> vec3f {
    var col: vec3f = vec3f(0.0);
    var depth: f32 = min(26.0,hit.w);
    if (dot(hit.xyz,hit.xyz)>0.0 && hit.w<26.0) {
        var p: vec3f = eye+dir*depth;
        col = bark(p,normalize(hit.xyz),dir,depth,t);
        if (depth>20.5) { col = mix(col,distantGrove(eye,dir,t),smoothstep(20.5,26.0,depth)); }
    } else {
        col = distantGrove(eye,dir,t);
    }
    var bg: vec3f = crown(eye,dir,depth,col,t);
    var nearLeaf: f32 = max(0.0,4.41-eye.y)/max(0.001,dir.y);
    return humidAir(eye,dir,min(depth,nearLeaf+2.14),t,bg);
}

// The water and the mirrored camera share a horizontal projection.
// Overscan admits rays bent past the film edge by the ripple normals.
fn bankAxis(eye: vec3f) -> vec3f {
    return normalize(vec3f(lagoonCenterX(eye.z+10.4)-eye.x,0.0,12.0));
}

fn lakeFilm() -> vec2f {
    var size: vec2f = uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    return size*vec2f(0.566,0.545)+vec2f(0.032,0.021);
}

// Mirror and resolve share the viewport aspect even though the mirror
// stores fewer rows. Ease the authored upper half into the reflected lens.
fn reflectedFilm(w: f32) -> vec2f {
    var viewSize: vec2f = uniforms.resolution;
    var filmSize: vec2f = viewSize/min(viewSize.y,viewSize.x*1.24);
    return mix(lakeFilm()*vec2f(1.0,0.5),filmSize*(0.52*rigFov()/0.98)+vec2f(0.086),w);
}

fn reflectedBias(w: f32) -> vec2f {
    return vec2f(0.0,0.5*(1.0-w)*lakeFilm().y);
}

fn reflectedFrame(w: f32) -> mat3x3f {
    let axes = lagoonFrame();
    var flip: vec3f = vec3f(1.0,-1.0,1.0);
    var front: vec3f = normalize(mix(bankAxis(boat()),flip*axes[2],w));
    var pole: vec3f = mix(vec3f(0.0,1.0,0.0),-flip*axes[1],w);
    var right: vec3f = normalize(cross(pole,front));
    return mat3x3f(right,cross(front,right),front);
}

fn inWater(eye: vec3f, reflected: vec3f) -> vec3f {
    var front: vec3f = bankAxis(eye);
    var side: vec3f = vec3f(front.z,0.0,-front.x);
    var q: vec2f = vec2f(dot(reflected,side),reflected.y)/max(0.01,dot(reflected,front))/lakeFilm();
    var uv: vec2f = vec2f(q.x*0.5+0.5,q.y);
    if (rigChanged()) {
        var w: f32 = rigBlend();
        var projected: vec3f = transpose(reflectedFrame(w))*reflected;
        uv = 0.5*((projected.xy/max(0.001,projected.z)-reflectedBias(w))/reflectedFilm(w)+vec2f(1.0));
    }
    var dims: vec2f = vec2f(textureDimensions(mirrorTex,0));
    var pos: vec2f = clamp(uv*dims-vec2f(0.5),vec2f(0.0),max(vec2f(0.0),dims-vec2f(1.0)));
    var a: vec2i = vec2i(floor(pos));
    var b: vec2i = vec2i(ceil(pos));
    var f: vec2f = fract(pos);
    var lo: vec3f = mix(textureLoad(mirrorTex,a,0).rgb,textureLoad(mirrorTex,vec2i(b.x,a.y),0).rgb,f.x);
    var hi: vec3f = mix(textureLoad(mirrorTex,vec2i(a.x,b.y),0).rgb,textureLoad(mirrorTex,b,0).rgb,f.x);
    return mix(lo,hi,f.y);
}

// Leaves ride the displaced water. Rotate the blade around its midrib,
// taper the tip and keep the edge soft at grazing angles.
fn floatingLeaves(p: vec3f, t: f32, depth: f32, base: vec3f) -> vec3f {
    if (depth>10.0) { return base; }
    var q: vec2f = p.xz*vec2f(2.2,2.0);
    var id: vec2f = vec2f(floor(q.x),wrapMod(floor(q.y),48.0));
    var h: f32 = hash21(vec2i(round((id+vec2f(31.0,17.0))*100.0)));
    if (h<0.86) { return base; }
    var k: f32 = hash21(vec2i(round((id+vec2f(9.0))*100.0)));
    var jitter: vec2f = vec2f(hash21(vec2i(round((id+vec2f(3.0))*100.0))),k)-vec2f(0.5);
    var d: vec2f = fract(q)-vec2f(0.5)-0.54*jitter-0.063*vec2f(sin(t+6.0*h),cos(t+6.0*k));
    var angle: f32 = 5.1*k+0.31*sin(t+3.26*h);
    var axis: vec2f = vec2f(cos(angle),sin(angle));
    var u: f32 = dot(d,axis);
    var v: f32 = dot(d,vec2f(-axis.y,axis.x))+0.65*u*u;
    var len: f32 = 0.087+0.052*k;
    var aa: f32 = 0.0021*depth;
    var edgeD: f32 = max(abs(u)-len,abs(v)-0.042*(1.0-sq(u/len)));
    var cover: f32 = (1.0-smoothstep(-aa,aa,edgeD))*(1.0-smoothstep(5.6,10.0,depth));
    var rib: f32 = 1.0-smoothstep(0.001,0.006+aa,abs(v));
    var blade: vec3f = mix(vec3f(0.045,0.026,0.008),vec3f(0.38,0.23,0.025),k);
    return mix(base,blade*(0.59+0.58*uniforms.sunbeams)*(0.76+0.28*rib+1.78*v),cover);
}

// Intersect a periodic capillary wave field before tracing the reflected bank
// and the refracted gravel. Derivatives come from the same displaced surface.
fn rippleField(p: vec2f, t: f32) -> vec3f {
    var t1: f32 = dot(vec2f(1.43,TAU*0.5),p)-t;
    var t2: f32 = dot(vec2f(-5.81,TAU*1.25),p)+t*2.0;
    var t3: f32 = dot(vec2f(14.6,TAU*2.125),p)+t*3.0;
    var t4: f32 = dot(vec2f(-9.2,TAU*3.625),p)-t*4.0;
    var phase: vec4f = vec4f(t1,t2,t3,t4);
    var a: vec4f = vec4f(0.0035,0.00081,0.00034,0.00029)*(0.18+1.00*uniforms.ripples);
    var grad: vec4f = a*cos(phase);
    return vec3f(dot(a,sin(phase)),dot(grad,vec4f(1.43,-5.81,14.6,-9.2)),dot(grad,TAU*vec4f(0.5,1.25,2.125,3.625)));
}

fn shadeMangroveWater(eye: vec3f, dir: vec3f, water: f32, ripple: vec3f, t: f32) -> vec3f {
    var lake: vec3f = eye + dir * water;
    var turbulence: f32 = 0.22 + 0.52 * (1.0 - smoothstep(2.2, 14.0, water));
    var swellA: f32 = mappedNoise(lake.xz * vec2f(1.85, 3.25) + vec2f(0.18 * cos(t), 0.26 * sin(t)), 78.0);
    var swellB: f32 = mappedNoise(lake.xz * vec2f(4.20, 164.0/PERIOD_Z) - vec2f(0.24 * sin(t), 0.18 * cos(t)), 164.0);
    var nx: f32 = -ripple.y * turbulence * 0.72 + (swellA - 0.5) * 0.022 * turbulence;
    var nz: f32 = (-ripple.z * 0.82 + (swellB - 0.5) * 0.036) * turbulence;
    var normal: vec3f = normalize(vec3f(nx, 1.0, nz));
    var reflected: vec3f = reflect(dir, normal);
    var env: vec3f = inWater(eye,reflected);
    var angular: f32 = pow(1.0 - sat(dot(-dir, normal)), 4.6);
    var body: vec3f = mix(vec3f(0.008, 0.005, 0.002), vec3f(0.034, 0.019, 0.006), uniforms.tannin);
    var pool: f32 = exp(-sq((lake.x - lagoonCenterX(lake.z)) * 0.42)) * smoothstep(3.0, 14.0, water);
    var sunSpot: f32 = mappedNoise(vec2f(0.85 * lake.x + 0.35 * cos(t), (16.0/PERIOD_Z) * lake.z), 16.0);
    var amberPool: vec3f = vec3f(0.147, 0.098, 0.034) * smoothstep(0.45, 0.86, sunSpot) * pool * uniforms.sunbeams;
    var c: vec3f = amberPool + body * (0.90 - angular * 0.58) + env * vec3f(0.84, 0.74, 0.56) * (0.62 + 0.52 * angular);
    var flare: f32 = pow(sat(dot(reflected, normalize(vec3f(0.28, 0.44, 0.87)))), 54.0);
    c += vec3f(0.62, 0.46, 0.24) * flare * uniforms.sunbeams * (0.35 + 0.65 * smoothstep(0.08, 0.32, env.g));
    var shadow: f32 = smoothstep(0.63,3.92,abs(lake.x-lagoonCenterX(lake.z)));
    c *= 0.90-0.58*shadow;
    c = floatingLeaves(lake, t, water, c);
    if (water > 20.0) {
        var shore: vec3f = viewForest(eye, dir, vec4f(0.0, 0.0, 0.0, 26.0), t);
        c = mix(c, shore, smoothstep(20.0, 25.9, water));
    }
    return max(c, vec3f(0.0));
}


// Follow the outer arc of the leaf vault from above. The wet upper
// crowns split at different heights and fade into the same humid air.
fn overstory(eye: vec3f, dir: vec3f, t: f32) -> vec3f {
    var haze: vec3f = vec3f(0.216,0.197,0.173);
    var halo: f32 = pow(sat(dot(dir,normalize(vec3f(0.25,0.52,0.87)))),17.0);
    var sky: vec3f = vec3f(0.49,0.60,0.72)+vec3f(1.13,0.93,0.70)*halo;
    var col: vec3f = mix(haze,sky,smoothstep(0.0,0.25,dir.y));
    if (dir.y>=0.0) { return col; }
    var dist: f32 = (eye.y-5.0)/max(0.0001,-dir.y);
    if (dist>165.0) { return haze; }
    for (var layer: i32 = 0; layer < 4; layer++) {
        var i: f32 = f32(layer);
        var s: f32 = max(0.0,(eye.y-5.0-0.47*i)/max(0.0001,-dir.y));
        if (s>164.0 || eye.y<=5.0+0.47*i) { continue; }
        var p: vec3f = eye+s*dir;
        var u: f32 = p.x+0.057*sin(t+p.x*2.4)+3.65*i;
        var clump: f32 = mappedNoise(vec2f(0.56*u,p.z*(10.0/PERIOD_Z)),10.0);
        var cut: f32 = mappedNoise(vec2f(2.64*u,p.z*(71.0/PERIOD_Z)),71.0);
        var leaf: f32 = mappedNoise(vec2f(9.8*u,p.z*(268.0/PERIOD_Z)),268.0);
        var lit: f32 = sat(0.54*clump+0.28*cut+0.18*leaf);
        var branch: vec3f = mix(vec3f(0.008,0.018,0.006),vec3f(0.068,0.128,0.024),sat(0.30+0.70*clump))*(0.36+0.64*leaf);
        branch += vec3f(0.341,0.393,0.079)*smoothstep(0.52,0.82,lit)*(0.55+0.45*uniforms.sunbeams+halo);
        var fog: f32 = 1.0-exp(-max(0.0,s-2.6)*(0.017+0.028*uniforms.mist));
        var cover: f32 = smoothstep(0.30+0.077*i,0.42+0.077*i,lit)*smoothstep(0.0,0.71,s);
        if (layer==0) { cover = 1.0; }
        col = mix(col,mix(branch,haze,max(fog*fog,smoothstep(90.0,164.0,s))),cover);
    }
    return col;
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = boat();
    var t: f32 = fract(uniforms.time)*TAU;
    var look: vec3f = vec3f(lagoonCenterX(eye.z+10.4),2.14+(uniforms.altitude-0.5)*0.24,eye.z+12.0);
    var front: vec3f = normalize(look-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),front));
    var up: vec3f = cross(front,right);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    var dir: vec3f = normalize(front*0.98+film.x*right+film.y*up);
    if (rigChanged()) {
        eye = lagoonEye();
        dir = normalize(lagoonFrame()*vec3f(film*rigFov(),0.98));
    }
    if (rigChanged()) {
        if (eye.y<=0.0) { return vec4f(0.002,0.006,0.004,1.0); }
        if (eye.y>5.0) {
            return vec4f(overstory(eye,dir,t),1.0);
        }
    }
    var water: f32 = eye.y/max(0.0001,-dir.y);
    var ripple: vec3f = vec3f(0.0);
    if (water<29.0) {
        ripple = rippleField(eye.xz+dir.xz*water,t);
        water = (eye.y-ripple.x)/max(-dir.y,0.001);
    }
    var primary: vec4f = rootTunnel(eye,dir,min(water,26.0),0);
    if (primary.w<water || water>25.99) {
        return vec4f(viewForest(eye,dir,primary,t),1.0);
    }
    return vec4f(shadeMangroveWater(eye,dir,water,ripple,t),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
