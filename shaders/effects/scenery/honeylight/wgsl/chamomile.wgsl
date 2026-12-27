// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    breeze: f32,
    opening: f32,
    sunlight: f32,
    hover: f32,
    flutter: f32,
    pollen: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sceneTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn rnd(j: f32) -> f32 {
    return hashCell(vec2i(vec2f(j,87.0)));
}

fn sat(a: f32) -> f32 {
    return clamp(a,0.0,1.0);
}

fn sq(x: f32) -> f32 {
    return x*x;
}

fn unit(a: f32) -> vec2f {
    return vec2f(cos(a),sin(a));
}

fn spin(p: vec2f, a: f32) -> vec2f {
    var cs: vec2f = unit(a);
    return vec2f(dot(vec2f(cs.x,-cs.y),p),dot(cs.yx,p));
}

fn sector(a: f32, n: f32) -> f32 {
    return (fract(a*n*0.159154943+0.5)-0.5)*(6.2831853/n);
}

fn oval(p: vec2f, r: vec2f) -> f32 {
    return (length(p/r)-1.0)*min(r.x,r.y);
}

fn lineDist(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    var v: vec2f = b-a;
    return length(p-a-v*sat(dot(p-a,v)/max(1e-9,dot(v,v))));
}

fn ink(d: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(-aa,aa,d);
}

fn glow(r: f32, s: f32) -> f32 {
    return 1.0/(1.0+sq(r/s));
}

fn angleOf(p: vec2f) -> f32 {
    return atan2(p.y,p.x+1e-8);
}

fn scaleView() -> f32 {
    return max(1.0/uniforms.resolution.y,1.12/uniforms.resolution.x);
}

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

fn rigDivide(d: f32) -> f32 {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

fn rigEye() -> vec3f {
    if (!rigChanged()) { return vec3f(0.0); }
    var p: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),0.9);
    // Keep the macro lens clear of the crown and swept wings on a dolly through the bloom.
    var corridor: f32 = (1.0-smoothstep(0.445,0.759,abs(p.z-1.037)))*(1.0-smoothstep(0.62,1.26,abs(p.x-0.061)));
    var moss: f32 = (1.0-smoothstep(0.36,0.67,abs(p.z-1.0)))*(1.0-smoothstep(0.35,0.71,abs(p.x+0.82)));
    p.y = max(p.y,max(-0.59+0.82*moss,-0.59+1.25*corridor));
    if (p.y > 1.52) { p.y = 1.52+1.65*(1.0-exp(-(p.y-1.52)/1.65)); }
    return p;
}

fn vistaMotion() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var offset: f32 = length(rigEye())/0.72;
    var turn: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))/0.765367;
    return smoothstep(0.0,1.0,max(offset,turn));
}

fn rigRay(screenPos: vec2f) -> vec3f {
    var right: vec3f = vec3f(1.0,0.0,0.0);
    var up: vec3f = vec3f(0.0,1.0,0.0);
    var forward: vec3f = vec3f(0.0,0.0,1.0);
    var ray: vec3f = rigDirection(vec3f(screenPos*rigFov(),1.0),right,up,forward);
    // When the lens rises to clear the petals, keep its uniforms.focus at the
    // original orbit distance. Rotate the full frame, including roll.
    var raw: vec3f = rigOrigin(vec3f(0.0),right,up,forward,0.9);
    var lift: f32 = max(0.0,rigEye().y-max(raw.y,-0.59));
    if (lift<=0.0) { return ray; }
    var aimed: vec3f = rigDirection(forward,right,up,forward);
    var axis: vec3f = cross(up,aimed);
    var span: f32 = length(axis);
    if (span<0.00001) { return ray; }
    axis /= span;
    var pitch: f32 = lift*span/0.9;
    var cs: f32 = inverseSqrt(1.0+pitch*pitch);
    return ray*cs+cross(axis,ray)*(pitch*cs)+axis*dot(axis,ray)*(1.0-cs);
}

fn rigAtDepth(screenPos: vec2f, distanceZ: f32) -> vec2f {
    if (!rigChanged()) { return screenPos; }
    var eyePos: vec3f = rigEye();
    var dir: vec3f = rigRay(screenPos);
    var travelZ: f32 = (distanceZ*1.0-eyePos.z)/rigDivide(dir.z);
    if (travelZ<=0.0) { return vec2f(8.0); }
    return (eyePos.xy+travelZ*dir.xy)/distanceZ-vec2f(0.0,0.0);
}



fn view(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)*scaleView();
}

fn sampleScene(pixel: vec2f) -> vec3f {
    var size: vec2i = vec2i(textureDimensions(sceneTex,0));
    var q: vec2f = pixel*vec2f(size)/uniforms.resolution-vec2f(0.5);
    var f: vec2f = fract(q);
    var i: vec2i = clamp(vec2i(floor(q)),vec2i(0),size-vec2i(1));
    var j: vec2i = clamp(vec2i(floor(q))+vec2i(1),vec2i(0),size-vec2i(1));
    return mix(mix(textureLoad(sceneTex,i,0).rgb,textureLoad(sceneTex,vec2i(j.x,i.y),0).rgb,f.x),
               mix(textureLoad(sceneTex,vec2i(i.x,j.y),0).rgb,textureLoad(sceneTex,j,0).rgb,f.x),f.y);
}

fn magnification() -> f32 {
    var ratio: f32 = uniforms.resolution.x/uniforms.resolution.y;
    var frame: f32 = min(max(1.12,ratio)/1.76,1.0);
    return frame*(0.92+0.17*uniforms.approach);
}

fn flower() -> vec2f {
    return vec2f(0.39+0.066*(uniforms.breeze-0.5),-0.231+0.017*sin(12.566371*fract(uniforms.time)));
}

fn thorax(t: f32) -> vec2f {
    return flower()+vec2f(-0.575-0.119*uniforms.hover,0.355+0.107*uniforms.hover+0.019*sin(8.0*t));
}

// Ease the camera into the swept envelope of the wings, independent
// of the current beat, so the framing follows the bee without jitter.
fn protect(x: f32, limit: f32) -> f32 {
    return min(x,limit)-0.045*sq(max(0.0,1.0-abs(x-limit)/0.18));
}

fn framing() -> vec2f {
    var t: f32 = 6.2831853*fract(uniforms.time);
    var mag: f32 = magnification();
    var track: vec2f = vec2f(0.149*(uniforms.travel-0.5),0.069*(uniforms.altitude-0.5));
    var anchor: vec2f = thorax(t);
    var lift: f32 = 0.345+0.064*uniforms.flutter-0.102*uniforms.hover+0.013*sin(7.0*t);
    track.x = anchor.x+protect(track.x-anchor.x,0.88/mag-0.548);
    track.y = anchor.y-protect(anchor.y-track.y,0.5/mag-lift);
    return track;
}

fn meadow(pix: vec2f, distanceZ: f32) -> vec2f {
    return rigAtDepth(view(pix),distanceZ)/magnification()+framing();
}

// Positions are in units of the blossom plane. The uniforms.opening composition
// follows the same anchor and magnification as the detailed line work.
fn studyPoint(p: vec2f, depth: f32) -> vec3f {
    return vec3f((p-framing())*depth*magnification(),depth);
}

fn depthMotion() -> f32 {
    return max(smoothstep(0.0001,0.083,length(rigEye())),smoothstep(1.05,1.35,rigFov()));
}

// The original contour study is orthographic within each subject.
// Shear the lens ray around the plane through its centre to let depth
// unfold with parallax, keeping the same silhouettes on the optical axis.
fn studyRay(eye: vec3f, ray: vec3f, rangeZ: f32) -> vec3f {
    if (ray.z<0.09 || eye.z>0.84*rangeZ) { return ray; }
    var approachView: f32 = smoothstep(0.0,0.84,length(eye)/rangeZ);
    var factor: f32 = (1.0-approachView)*smoothstep(0.09,0.43,ray.z);
    var baseline: f32 = smoothstep(0.04,0.22,length(eye));
    var lateral: vec2f = ray.xy+baseline*(eye.xy*ray.z-eye.z*ray.xy)/rangeZ;
    return vec3f(ray.xy-factor*lateral,ray.z);
}

fn dusting(base: vec3f, p: vec2f, pitch: f32, density: f32, light: f32, aa: f32) -> vec3f {
    if (density<0.001) { return base; }
    var st: vec2f = p/pitch;
    var corner: vec2f = floor(st-vec2f(0.5));
    var c: vec3f = base;
    for (var j: i32 = 0; j<4; j++) {
        var row: f32 = floor(f32(j)*0.5);
        var cell: vec2f = corner+vec2f(f32(j)-2.0*row,row);
        var h: f32 = hashCell(vec2i(cell));
        var keep: f32 = smoothstep(h,h+0.09,density);
        if (keep>0.0) {
            var seed: f32 = hashCell(vec2i(cell+vec2f(153.0,27.0)));
            var f: f32 = fract(seed*121.77);
            var shift: vec2f = vec2f(fract(seed*27.2),fract(seed*47.31));
            var w: vec2f = st-cell-vec2f(0.123)-0.754*shift;
            var size: f32 = 0.106+0.122*f;
            var a: f32 = min(0.14,0.68*aa/pitch);
            var g: vec2f = spin(w,6.2831853*seed);
            var d: f32 = length(g*vec2f(0.89,1.19))-size;
            var shadow: f32 = length(w+vec2f(0.066,0.097))-size;
            c *= 1.0-0.52*keep*ink(shadow,0.122);
            var sun: f32 = sat(0.49+dot(w,vec2f(0.46,0.74))/size);
            var shell: vec3f = mix(vec3f(0.33,0.044,0.002),vec3f(1.84,0.74,0.018),sun);
            shell += vec3f(2.75,2.11,0.59)*glow(length(w-size*vec2f(0.29,0.44)),0.44*size);
            shell += vec3f(0.57,0.221,0.036)*glow(d,0.026);
            c = mix(c,shell*light*(0.6+0.69*seed),keep*ink(d,a));
        }
    }
    return c;
}

// A bead magnifies the ribs behind it. The dark meniscus and displaced
// caustic sit on opposite sides of the sun's reflection.
fn dewPoint(v: vec2f, key: f32, radius: f32) -> vec2f {
    var center: vec2f = vec2f(0.44+0.36*rnd(key+116.0),0.045*sin(key*17.1));
    return (v-center)/radius;
}
fn nectar(base: vec3f, drop: vec2f, sun: vec2f, a: f32) -> vec3f {
    var r: f32 = length(drop);
    if (r>2.46) { return base; }
    var lens: vec2f = vec2f(dot(drop,vec2f(sun.y,-sun.x)),dot(drop,sun));
    var shadow: f32 = length(lens+vec2f(0.0,0.46));
    var fire: f32 = length(lens+vec2f(0.1,0.76));
    var c: vec3f = base*(1.0-0.66*ink(shadow-1.12,0.39));
    c += vec3f(1.84,0.96,0.24)*glow(fire,0.28)*ink(r-1.0,0.64);
    var refracted: vec3f = base*(0.57+0.33*sat(0.5-lens.y));
    refracted += vec3f(0.097,0.26,0.305)*sq(sat(lens.y+0.33));
    refracted += vec3f(1.81,1.08,0.51)*glow(fire,0.34);
    refracted *= 1.0-0.76*glow(r-0.89,0.108);
    refracted += vec3f(3.99,3.21,2.66)*glow(length(lens-vec2f(0.14,0.51)),0.155);
    refracted += vec3f(0.6,0.74,0.85)*glow(r-0.98,0.036);
    return mix(c,refracted,ink(r-1.0,a));
}

// Unfold each petal about its own midrib. Adjacent sectors overlap,
// so evaluate the neighbouring blades at the seams as well.
fn corolla(base: vec3f, p: vec2f, a: f32, k: f32) -> vec3f {
    var t: f32 = 6.2831853 * fract(uniforms.time);
    var count: f32 = 17.0 - 4.0 * k;
    var offset: f32 = 0.026 + 0.246 * k + 0.039 * sin(t * 2.0);
    var q: vec2f = vec2f(p.x, (p.y + (0.126 - 0.065 * k) * p.x * p.x - 0.042 * k) * 2.06);
    q.y -= 0.073*sq(q.x)*ink(q.y+0.041,0.28);
    var radial: f32 = length(q);
    if (radial > 1.66 || radial < 0.183) { return base; }
    var sectorPos: f32 = (angleOf(q) - offset) * count * 0.15915494;
    var nearPetal: f32 = floor(sectorPos + 0.5);
    var c: vec3f = base;
    for (var j: i32 = 0; j < 3; j++) {
        var idx: f32 = nearPetal + f32(j) - 1.0;
        var key: f32 = floor(fract((idx + 0.25) / count) * count) + 87.0 * k;
        var seed: f32 = rnd(key + 27.0);
        var sway: f32 = sin(3.0 * t + seed * 21.0);
        var axis: vec2f = unit(6.2831853 * idx / count + offset + 0.047 * (seed - 0.5));
        var reach: f32 = 0.974 + 0.261 * seed + 0.184 * uniforms.opening - 0.229 * k + 0.044 * uniforms.breeze * sway + 0.09*max(0.0,-axis.x);
        var x: f32 = dot(q, axis);
        var u: f32 = (x - 0.189) / (reach - 0.189);
        if (u < 0.0 || u > 1.12) { continue; }
        var bend: f32 = sq(u) * (0.122 * (seed - 0.5) + 0.023 * sway) + 0.036 * sin(5.0 * u + seed * 12.0);
        var y: f32 = dot(q, vec2f(-axis.y, axis.x)) - bend;
        var tip: f32 = smoothstep(0.61, 1.0, u);
        var width: f32 = (0.166 + 0.044 * k + 0.025 * seed) * (0.52 + 0.68 * u);
        var split: f32 = 0.055 * glow(y - 0.007, 0.014) + 0.026 * glow(abs(y) - 0.083, 0.011);
        var petalEnd: f32 = 1.0 - tip * (split + 0.006 * sin(87.0 * y + key) + 0.002 * cos(159.0 * y));
        var arc: f32 = 2.0 * u / petalEnd - 1.0;
        var d: f32 = (length(vec2f(arc, y / width)) - 1.0) * width * (1.0 + 0.84 * tip);
        if (d > 0.091) { continue; }
        var dropRadius: f32 = 0.015 + 0.029 * sq(rnd(key + 314.0));
        var drop: vec2f = dewPoint(vec2f(u, y), key, dropRadius);
        var tiny: vec2f = (drop - vec2f(1.36, 0.67)) * 2.73;
        var condensation: f32 = k * step(0.32, rnd(key + 77.0));
        var side: f32 = y / width;
        side -= 0.31 * drop.y * sat(1.0 - dot(drop, drop)) * condensation;
        var creases: f32 = side + 0.032 * sin(9.0 * u + 9.0 * side + key) + 0.017 * sin(17.0 * u + 17.0 * side);
        var ribs: f32 = 16.1 * creases + 0.6 * sin(6.0 * u + key);
        var veil: f32 = noise2(vec2f(13.1 * creases + seed * 31.0, 7.7 * u));
        var gills: f32 = 0.42 * sin(ribs) + 0.27 * sin(2.37 * ribs + seed) + 0.17 * sin(4.73 * ribs + 11.0 * u);
        var fold: f32 = cos(4.0 * side) - 0.34 * cos(8.0 * side);
        var tilt: f32 = 0.51 * axis.y + 0.36 * axis.x + 0.14 * sway;
        var bounce: f32 = 0.38 + 0.25 * tilt + 0.16 * k + 0.07 * seed + 0.18 * tip;
        var scatter: f32 = sat(bounce + 0.088 * gills + 0.095 * fold - 0.12 * side * axis.x);
            var ivory: vec3f = mix(vec3f(0.201, 0.148, 0.079), vec3f(0.78, 0.676, 0.53), sq(scatter));
        ivory += vec3f(0.24, 0.215, 0.175) * scatter + vec3f(0.125, 0.092, 0.044) * veil;
        var tipLight: f32 = sat(0.48 + 0.66 * tilt + 0.34 * uniforms.sunlight);
        ivory += vec3f(0.36, 0.325, 0.23) * sq(tipLight) * smoothstep(0.24, 1.0, u);
        // Delicate warm honey-amber nectar guides near the golden capitulum throat.
        var guide: f32 = abs(creases) - 0.43 * smoothstep(0.05, 0.73, u);
        var branch: f32 = abs(fract(guide * 3.18 + 0.5) - 0.5);
        var vein: f32 = glow(branch, 0.081) + 0.71 * glow(creases, 0.062);
        var throat: f32 = sat(1.0 - 2.05 * u + 0.22 * veil + 0.08 * sin(ribs) + 0.06 * seed);
        var honeyThroat: vec3f = mix(vec3f(0.48, 0.24, 0.032), vec3f(0.92, 0.64, 0.18), sat(2.2 * u + 0.20 * gills));
        honeyThroat += vec3f(0.42, 0.28, 0.06) * sq(veil) * vein;
        var blade: vec3f = mix(ivory, honeyThroat, throat * 0.78);
        // Subtle warm translucent vein grooves and silky surface micro-striations.
        var occlusion: f32 = smoothstep(0.09,0.75,u+0.16*side);
        blade *= vec3f(0.728,0.596,0.428)*(0.398+0.602*occlusion)*(0.68+0.41*sat(0.65+fold-side*axis.x));
        blade *= 1.0 - 0.14 * vein * (0.35 + 0.65 * throat);
        blade += vec3f(0.26, 0.19, 0.07) * glow(guide, 0.116) * sq(sat(1.25 - u)) * (0.45 + 0.55 * uniforms.sunlight);
        blade += vec3f(0.32, 0.28, 0.18) * (0.25 + 0.65 * tipLight) * glow(creases, 0.034);
        var filament: f32 = 0.5 + 0.5 * cos(81.0 * creases + 0.4 * sin(ribs * 4.0));
        var skin: f32 = noise2(vec2f(63.0 * creases + 3.0 * sin(14.0 * u), 73.0 * u + key));
        blade *= 0.80 + 0.14 * filament + 0.08 * veil + 0.13 * skin;
        var rim: f32 = glow(d, 0.006)+0.44*glow(d+0.023,0.012)*sq(veil);
        blade += vec3f(1.62, 1.04, 0.46) * rim * (0.18 + 0.64 * tipLight) * sat(1.74 * u);
        var coc: f32 = a + 0.033 * uniforms.focus * sat(1.61 * q.y) + 0.012 * tip + (1.0 - k) * 0.012;
        blade *= 0.55 + 0.35 * k;
        if (k > 0.5 && d < 0.0) {
            var local: vec2f = vec2f(u * 0.93, y) + vec2f(1.79, 3.83) * seed;
            var amount: f32 = uniforms.pollen * sq(sat(1.18 - u)) * (0.28 + 1.08 * veil);
            blade = dusting(blade, local, 0.055, amount, 0.46 + 0.62 * tipLight, a);
        }
        if (condensation > 0.0 && d < 0.0) {
            var sunVec: vec2f = vec2f(0.471 * axis.x + 0.882 * axis.y, 0.882 * axis.x - 0.471 * axis.y);
            blade = nectar(blade, drop, sunVec, a / dropRadius);
            blade = nectar(blade, tiny, sunVec, 2.73 * a / dropRadius);
        }
        var shadow: f32 = glow(d, 0.026) * ink(d - 0.038, 0.032) * ink(u - 1.036, 0.079);
        var gate: f32 = ink(abs(idx-sectorPos)-1.391,0.107)*smoothstep(0.0,0.039,u)*ink(u-1.09,0.029);
        c *= 1.0 - 0.44 * shadow * gate;
        c = mix(c, blade, ink(d, coc)*gate);
    }
    return c;
}
fn filaments(base: vec3f, p: vec2f, a: f32, side: f32) -> vec3f {
    if (abs(p.x)>0.671 || abs(p.y)>0.536) { return base; }
    var t: f32 = 6.2831853*fract(uniforms.time);
    var c: vec3f = base;
    for (var j: i32 = 0; j<23; j++) {
        var id: f32 = f32(j)+31.0*side;
        var h: f32 = rnd(id+117.0);
        var dir: vec2f = unit(3.14159265*(f32(j)+0.12+0.67*h)/23.0);
        dir.y *= side;
        var root: vec2f = dir*vec2f(0.337,0.174)+vec2f(0.0,0.053);
        var d: vec2f = p-root;
        if (abs(d.x)>0.318 || abs(d.y)>0.316) { continue; }
        var pulse: f32 = sin(t*3.0+5.0*dir.x-4.0*dir.y+1.69*h);
        var span: vec2f = vec2f(0.136*dir.x+0.031*pulse,0.097+0.086*dir.y);
        span *= (0.31+0.52*h)*(0.78+0.37*uniforms.opening);
        var bend: vec2f = vec2f(0.042*dir.x+0.013*pulse,-0.069)*(0.6+0.45*h);
        var chord: vec2f = d-span*sat(dot(d,span)/dot(span,span));
        if (dot(chord,chord)>0.010609) { continue; }
        var arc: f32 = 1.0;
        var last: vec2f = vec2f(0.0);
        for (var i: i32 = 1; i<=6; i++) {
            var u: f32 = f32(i)/6.0;
            var knot: vec2f = u*span+2.0*u*(1.0-u)*bend;
            arc = min(arc,lineDist(d,last,knot));
            last = knot;
        }
        var fade: f32 = sat(dot(d,span)/dot(span,span));
        var stalk: vec3f = mix(vec3f(0.193,0.018,0.008),vec3f(1.44,0.623,0.051),fade);
        c = mix(c,stalk,ink(arc-0.0038+0.0016*fade,a));
        var width: f32 = 0.0057+0.0061*h;
        var cup: vec2f = spin(d-span,0.61*dir.x);
        var bud: f32 = length(cup*vec2f(0.87,1.07));
        var pearl: vec3f = mix(vec3f(0.621,0.118,0.003),vec3f(0.918,0.331,0.026),smoothstep(0.59,0.94,h));
        pearl *= 0.38+1.4*sat(cup.y/width+0.38);
        pearl += vec3f(1.58,0.96,0.14)*glow(length(cup-vec2f(0.23,0.46)*width),0.37*width);
        c = mix(c,pearl,ink(bud-width,a));
        c += vec3f(0.155,0.083,0.021)*glow(bud,width*1.7)*ink(bud-0.061,0.027)*uniforms.pollen*(1.0+0.77*pulse);
    }
    return c;
}

fn shadeFloretCrown(head: vec2f, xy: vec2f, key: f32, param: f32, dist: f32, edge: f32, width: f32, aspect: f32, a: f32) -> vec3f {
    var lift: f32 = 0.25 + 0.75 * sat(0.57 + xy.y * 0.45 + 0.27 * xy.x - 0.36 * dot(xy, xy));
    var sunlightGate: f32 = (0.38 + 0.51 * uniforms.sunlight) * (0.58 + 0.78 * key) * lift;
    var lobe: f32 = cos(5.0 * angleOf(head) + 21.0 * key);
    var rad: f32 = length(head) - 0.108 * lobe;
    var inner: f32 = glow(rad - 0.646, 0.185);
    var cap: f32 = ink(rad - 0.992, 0.75 * a / (width * aspect));
    var rib: f32 = 0.55 + 0.42 * glow(edge - 0.37, 0.23) + 0.23 * sq(cos(8.0 * edge));
    var stemShade: vec3f = mix(vec3f(0.068, 0.008, 0.003), vec3f(1.18, 0.32, 0.012), sq(param) * rib);
    stemShade += vec3f(1.48, 0.62, 0.08) * glow(dist, 0.004) * param;
    var textureLight: f32 = 0.51 + 0.64 * noise2(4.2 * head + vec2f(key * 11.0));
    var flare: f32 = sat(0.48 + 0.49 * lobe + 0.46 * head.y + 0.29 * head.x);
    var crown: vec3f = vec3f(0.055, 0.006, 0.002) + vec3f(1.67, 0.533, 0.012) * inner * (0.42 + 0.80 * flare);
    crown += vec3f(1.27, 0.431, 0.075) * glow(rad - 0.89, 0.101) * flare;
    var glint: f32 = length(head - vec2f(0.181, 0.16));
    crown += vec3f(3.15, 2.18, 0.44) * glow(glint, 0.175) * smoothstep(0.24, 0.88, key);
    // Glistening sunlit nectar dew bead perched on selected upper florets.
    var beadOn: f32 = step(0.39, key) * smoothstep(-0.69, 0.33, xy.y + 0.25 * xy.x);
    var beadP: vec2f = (head - vec2f(0.06, 0.28)) * 1.12;
    var beadR: f32 = length(beadP);
    var beadMask: f32 = ink(beadR - 0.56, 0.16) * beadOn;
    var beadCol: vec3f = vec3f(0.95, 0.52, 0.08) * (0.45 + 0.55 * sat(-beadP.y + 0.35));
    beadCol += vec3f(4.2, 3.3, 1.8) * glow(length(beadP - vec2f(0.16, 0.24)), 0.16);
    crown = mix(crown, beadCol, beadMask * 0.86);
    crown *= 0.68+0.19*sq(lobe)+0.19*glow(rad-0.78,0.09);
    var dew: vec3f = nectar(crown,head*1.18,vec2f(0.293,0.956),a/width);
    crown = mix(crown,dew,0.18+0.71*smoothstep(0.15,0.84,key))*vec3f(1.0,0.721,0.237);
    crown *= 0.73+0.73*noise2(13.0*head+vec2f(key*148.0));
    stemShade += vec3f(0.546,0.198,0.006)*textureLight*param;
    var gold: vec3f = mix(stemShade, crown, cap) * sunlightGate * textureLight;
    return dusting(gold, head * width + vec2f(key), 0.023, uniforms.pollen * 0.75, 0.36 + 0.82 * lift, a);
}

// The unopened florets form a second, tighter spiral. Squared radius
// gives the index, so only a thin annulus can contribute to this pixel.
fn heart(base: vec3f, v: vec2f, a: f32) -> vec3f {
    var g: vec2f = (v-vec2f(0.0,0.132))*vec2f(1.0,1.662);
    g.y += 0.69*sq(g.x);
    var pitch: f32 = 0.0152;
    var st: vec2f = spin(g/pitch,0.36*length(g)+0.11*uniforms.opening);
    var r: f32 = length(st);
    if (r>16.67) { return base; }
    var start: f32 = floor(sq(max(0.0,r-1.35)));
    var ray: vec2f = unit(start*2.39996323);
    var best: f32 = 1.711;
    var hit: vec2f = vec2f(0.0);
    var id: f32 = 0.0;
    for (var i: i32 = 0; i<91; i++) {
        var m: f32 = start+f32(i);
        if (m>sq(r+1.35) || m>=237.0) { break; }
        var xy: vec2f = ray*sqrt(m+0.5);
        ray = vec2f(-0.73736888*ray.x-0.67549029*ray.y,0.67549029*ray.x-0.73736888*ray.y);
        var d: vec2f = st-xy;
        var z: f32 = dot(d,d);
        if (z<best) { hit = d; id = m; best = z; }
    }
    var key: f32 = rnd(id+91.0);
    var rad: f32 = sqrt(best);
    var lobe: f32 = cos(angleOf(hit)*5.0+6.16*key);
    var rim: f32 = rad-0.756-0.116*lobe;
    var incidence: f32 = sat(0.28+dot(hit,vec2f(0.77,0.81))+0.49*key);
    var recess: f32 = glow(rad,0.472);
    var husk: vec3f = mix(vec3f(0.262,0.066,0.001),vec3f(0.891,0.321,0.006),incidence);
    husk *= 1.0-0.72*recess;
    husk += vec3f(0.71,0.31,0.016)*glow(rim,0.152)*incidence;
    husk += vec3f(1.23,0.64,0.13)*sq(key)*glow(length(hit-vec2f(0.23,0.41)),0.17);
    husk *= (0.407+0.557*uniforms.sunlight+0.092*sin(r*0.866))*(0.55+0.66*key)*(0.56+0.72*noise2(st*3.3));
    var c: vec3f = mix(base,husk,ink(rim-0.23,a*1.09/pitch));
    return dusting(c,st*pitch,0.023,uniforms.pollen*0.54*ink(r-15.21,1.32),0.628,a);
}

fn capitulum(base: vec3f, p: vec2f, a: f32) -> vec3f {
    var v: vec2f = p-vec2f(0.0,0.024);
    // Let the soft shadow extend past the bounds of the florets.
    var dome: f32 = oval(v,vec2f(0.339,0.197));
    var occlusion: f32 = glow(dome+0.01,0.057)*ink(dome-0.161,0.086);
    var c: vec3f = base*(1.0-0.76*occlusion);
    if (abs(v.x)>0.493 || abs(v.y)>0.421) { return c; }
    var t: f32 = 6.2831853*fract(uniforms.time);
    c = mix(c,vec3f(0.065,0.008,0.002),ink(dome,0.022));
    var summit: vec2f = vec2f(v.x,v.y-0.132+0.69*sq(v.x));
    var capR: f32 = length(summit*vec2f(1.0,1.662));
    if (capR<0.265) { c = heart(c,v,a); }
    var ray: vec2f = vec2f(1.0,0.0);
    var best: f32 = -1.0;
    var dist: f32 = 1.0;
    var param: f32 = 0.0;
    var head: vec2f = vec2f(0.0);
    var xy: vec2f = vec2f(0.0);
    var key: f32 = 0.0;
    var width: f32 = 0.0;
    var edge: f32 = 0.0;
    var aspect: f32 = 1.0;
    for (var m: i32 = 0; m<111; m++) {
        var seed: f32 = f32(m);
        var r2: f32 = 0.218+0.782*(seed+0.5)/111.0;
        var uv: vec2f = ray*sqrt(r2);
        ray = vec2f(-0.73736888*ray.x-0.67549029*ray.y,0.67549029*ray.x-0.73736888*ray.y);
        var root: vec2f = vec2f(0.302*uv.x,0.162*uv.y+0.041*(1.0-r2));
        var d: vec2f = v-root;
        if (abs(d.x)>0.173 || abs(d.y)>0.213) { continue; }
        if (d.y< -0.071 || abs(d.x)>0.067+0.105*abs(uv.x)) { continue; }
        var h: f32 = rnd(seed+359.0);
        var axis: vec2f = vec2f(0.072*uv.x,0.064+0.052*uv.y-0.022*r2);
        var open: f32 = 0.845+0.34*uniforms.opening+0.26*h;
        var stem: vec2f = axis*open;
        stem.x += 0.007*sin(3.0*t+12.0*h+uv.x*4.0);
        var s: f32 = sat(dot(d,stem)/dot(stem,stem));
        var size: f32 = 0.013+0.0085*h+0.012*r2;
        var cup: vec2f = (d-stem)/size;
        var rim: f32 = 0.833-0.202*uv.y-0.103*r2;
        cup.y /= rim;
        var outside: f32 = length(d-stem*s)-size*(0.51+0.39*s);
        var top: f32 = length(cup);
        var border: f32 = (top-1.0)*size*rim;
        if (min(outside,border)>a+0.003) { continue; }
        var scallop: f32 = cos(5.0*angleOf(cup)+21.0*h);
        var silhouette: f32 = min(outside,border-0.003*scallop);
        var z: f32 = 0.48-0.26*uv.y-0.194*r2+0.081*s+0.034*h-0.36*smoothstep(-a,a,silhouette);
        var above: f32 = smoothstep(0.159,0.226,capR);
        z -= 0.49*(1.0-above)*smoothstep(-0.521,-0.119,uv.y);
        if (z>best) {
            best = z;
            dist = silhouette;
            param = s;
            edge = dot(d-stem*s,vec2f(stem.y,-stem.x))/(size*length(stem));
            head = cup;
            xy = uv;
            key = h;
            width = size;
            aspect = rim;
        }
    }
    if (best<0.0) { return c; }
    var gold: vec3f = shadeFloretCrown(head,xy,key,param,dist,edge,width,aspect,a);
    var cover: f32 = ink(dist,a)*smoothstep(0.0,0.124,best+0.024);
    var emergence: f32 = smoothstep(0.139,0.239,capR+0.012*key);
    cover *= mix(1.0,emergence,smoothstep(-0.67,-0.21,xy.y));
    gold += vec3f(0.82,0.352,0.035)*glow(dist,0.0021)*sq(param)*sat(0.44+xy.y);
    return mix(c,gold,cover);
}

fn daisy(under: vec3f, p: vec2f, a: f32) -> vec3f {
    var c: vec3f = under;
    var stem: f32 = abs(p.x-0.17*p.y-0.08*sin(2.0*p.y))-0.046;
    var green: vec3f = mix(vec3f(0.008,0.026,0.012),vec3f(0.118,0.15,0.029),smoothstep(-0.031,0.055,stem));
    c = mix(c,green,ink(max(p.y,stem),a+0.042*abs(p.y)));
    if (abs(p.x)>1.68 || abs(p.y)>1.19) { return c; }
    c = corolla(c,p,a,0.0);
    c = corolla(c,p,a,1.0);
    var disc: vec2f = p*vec2f(0.823,0.972);
    c = filaments(c,disc,0.87*a,1.0);
    c = capitulum(c,disc,0.87*a);
    return filaments(c,disc,0.87*a,-1.0);
}

// Moss grows on a set of rounded stones. Sample the same weathered
// surface for the silhouette, the local gradient and the damp hollows.
fn hummock(base: vec3f, coord: vec2f, t: f32) -> vec3f {
    if (coord.x>0.083 || coord.y>0.163) { return base; }
    var p: vec2f = coord+vec2f(0.82,-0.07)+vec2f(0.085*(uniforms.travel-0.5),0.047*(uniforms.altitude-0.5));
    var c: vec3f = base;
    for (var j: i32 = 0; j<7; j++) {
        var k: f32 = f32(j);
        var rand: f32 = hashCell(vec2i(vec2f(k,27.1)));
        var h: f32 = 0.143+0.214*rand;
        var lean: f32 = -0.08*rand+0.02*uniforms.breeze+0.009*sin(3.0*t+7.0*rand);
        var b: vec2f = vec2f(0.026*k-0.057,-0.423);
        var v: vec2f = p-b;
        var u: f32 = clamp(v.y/h,0.0,1.0);
        var shift: f32 = lean*u*u+0.063*u*(1.0-u);
        var width: f32 = (0.0051-0.0021*u)*(1.0+0.37*rand);
        var s: f32 = v.x-shift;
        var stem: f32 = length(vec2f(s,v.y-u*h))-width;
        if (stem>0.057) { continue; }
        var blur: f32 = 0.0019+0.0041*rand;
        var stemColor: vec3f = vec3f(0.043,0.019,0.004)+vec3f(1.29,0.582,0.113)*glow(s-width,0.0011+blur*0.29);
        c = mix(c,stemColor,ink(stem,blur));
        var bud: vec2f = (v-vec2f(lean,h))/(0.015+0.013*rand);
        bud.y += 0.26*bud.x;
        var g: f32 = noise2(bud*6.0);
        var d: f32 = length(bud*vec2f(1.0,1.5))-0.77-0.41*g;
        var cup: vec3f = vec3f(0.191,0.051,0.003)*(0.19+g)+vec3f(1.06,0.58,0.19)*glow(d,0.16)*sat(bud.y+0.51+0.52*bud.x);
        cup += vec3f(1.57,1.28,0.716)*sq(sq(g))*smoothstep(-0.52,0.48,bud.y);
        c = mix(c,cup,ink(d,blur*61.0));
    }
    if (p.x>0.516 && p.y> -0.481) { return c; }
    var coarse: f32 = 0.53*noise2(p*18.0)+0.31*noise2(p*46.0)+0.16*noise2(p*90.0);
    var medium: f32 = noise2(p*106.0);
    var grain: f32 = 0.36*medium+0.64*noise2(p*281.0);
    var cover: f32 = 0.065*(coarse-0.5)+0.016*medium+0.008*grain;
    // Extend the bank into damp leaf litter on tall frames.
    if (p.y< -0.46) {
        var rise: f32 = max(-p.y-0.49,0.0);
        var root: f32 = 0.16+0.236*smoothstep(0.0,0.44,rise)+0.083*sin(8.1*rise);
        var grade: f32 = p.x-root+0.32*(coarse-0.5)-0.042*(medium-0.5);
        var mask: f32 = ink(max(grade,p.y+0.545),0.021);
        var strata: f32 = noise2(vec2f((p.x+0.08*coarse)*35.0,13.0*p.y));
        var damp: f32 = smoothstep(0.28,0.85,coarse+0.44*medium-0.29*grain);
        var bed: vec3f = mix(vec3f(0.073,0.031,0.013),vec3f(0.102,0.136,0.012),damp);
        bed *= (0.28+grain)*sq(0.19+strata)*(0.22+0.75*glow(grade,0.127));
        bed += vec3f(0.78,0.417,0.084)*sq(medium)*sq(grain)*glow(grade+0.009,0.023);
        c = mix(c,bed,mask);
    }
    for (var j: i32 = 0; j<4; j++) {
        var k: f32 = f32(j);
        var b: vec2f = vec2f(0.072*k-0.064,-0.556-0.049*k+0.137*sin(1.1*k+0.39));
        var radii: vec2f = vec2f(0.224-0.004*k,0.146+0.025*cos(k*3.1));
        var q: vec2f = (p-b)/radii;
        var rd: f32 = length(q);
        var d: f32 = (rd-1.0)*radii.y-cover;
        if (d>0.023) { continue; }
        var normal: vec3f = normalize(vec3f(q,0.09+sqrt(sat(1.0-dot(q,q))))+vec3f(0.57*(grain-0.45),0.69*(medium-0.58),0.14*coarse));
        var crest: f32 = sat(dot(normal,vec3f(0.624,0.775,-0.076)));
        var leaf: f32 = smoothstep(0.35,0.77,coarse+0.43*q.y-0.22*medium);
        var rock: vec3f = mix(vec3f(0.008,0.004,0.002),vec3f(0.195,0.099,0.046),coarse*grain);
        rock += vec3f(0.46,0.349,0.26)*glow(normal.x-0.61,0.094)*sq(crest)*sq(grain);
        var moss: vec3f = vec3f(0.112,0.142,0.009)*sq(medium)+vec3f(0.241,0.136,0.011)*grain;
        var pebble: vec3f = mix(rock,moss,leaf)*(0.14+1.35*sq(crest))*(0.5+grain);
        pebble += vec3f(2.37,1.17,0.365)*sq(sq(grain))*crest*glow(d+0.014,0.031);
        var rim: f32 = glow(d,0.003)*crest;
        pebble += vec3f(0.85,0.375,0.022)*rim;
        c *= 1.0-0.56*glow(d,0.012)*ink(d-0.018,0.005);
        c = mix(c,pebble,ink(d,0.0024+0.0014*k));
        var phi: f32 = angleOf(q)+0.007*sin(46.0*q.x);
        var station: f32 = phi*109.0+4.9*grain+1.7*medium;
        var id: f32 = floor(station);
        var seed: f32 = hashCell(vec2i(vec2f(id,k)));
        var hair: f32 = abs(fract(station)-0.5)-0.169;
        var tips: f32 = ink(hair,0.31)*ink(d-0.019*seed,0.004)*smoothstep(-0.005,0.001,d);
        c = mix(c,vec3f(1.41,0.714,0.133)*sq(crest)*seed,tips*leaf);
    }
    return c;
}

fn illustration(pixel: vec2f) -> vec4f {
    var p: vec2f = meadow(pixel,1.0);
    var t: f32 = 6.2831853*fract(uniforms.time);
    var c: vec3f = sampleScene(pixel);
    for (var j: i32 = 0; j<5; j++) {
        if (rigChanged()) { p = meadow(pixel,1.83-0.17*f32(j)); }
        if (j>=3 && p.y> -0.47) { break; }
        var l: f32 = f32(j);
        var freq: f32 = 4.4-0.85*min(2.71,l)+0.157*sin(l*8.1);
        var q: vec2f = p*vec2f(freq,1.0)+vec2f(0.71*l-0.32*uniforms.travel,0.08*l);
        var id: f32 = floor(q.x);
        var h: f32 = hashCell(vec2i(vec2f(id*3.0+19.0,l+28.0)));
        var scatter: f32 = hashCell(vec2i(vec2f(id+214.0,l+75.0)));
        var s: f32 = 0.058+0.03*h+0.028*l;
        var v: vec2f = vec2f((fract(q.x)-0.5)/freq,q.y+0.088+0.21*l-0.31*h+0.17*step(2.5,l)+0.256*(scatter-0.5));
        v.x += 0.018*sin(2.0*t+15.0*h+v.y*3.0)+0.012*uniforms.breeze;
        var haze: f32 = (0.19+0.093*l)*ink(p.y+0.66*step(2.5,l)-0.49*(1.0-step(2.5,l)),0.138);
        var head: vec2f = spin(v/(s*(0.72+0.39*scatter)),0.648-h*1.237);
        var rim: f32 = oval(head,vec2f(0.723,0.364));
        var soft: f32 = 0.29+0.54*uniforms.focus;
        var bud: vec3f = mix(c,vec3f(0.026,0.066,0.018),ink(max(head.y,abs(head.x)-0.052),0.32));
        var lobe: f32 = sin(9.0*angleOf(head)+h*43.0);
        bud = mix(bud,vec3f(0.287,0.227,0.104)*(0.49+0.86*scatter),ink(rim-0.066*lobe,soft));
        bud = mix(bud,vec3f(0.29,0.109,0.014),ink(length(head)-0.31,soft));
        c = mix(c,bud,haze*(1.0-smoothstep(0.39,0.5,abs(fract(q.x)-0.5))));
    }
    p = meadow(pixel,1.0);
    c = hummock(c,p,t);
    var v: vec2f = spin(p-flower(),-0.43+0.135*uniforms.breeze);
    c = daisy(c,v/0.674,0.83*rigFov()*scaleView()/(magnification()*0.674)+0.0011*uniforms.focus);
    var shade: vec2f = (p-thorax(t)+vec2f(0.101,0.35))*vec2f(3.47,6.2);
    c *= 1.0-0.53*exp(-dot(shade,shade))*(1.0-uniforms.hover);
    p = meadow(pixel,0.77);
    if (p.y< -0.572) {
        var fall: f32 = smoothstep(0.598,1.34,-p.y);
        var shadeLeaf: vec3f = vec3f(0.005,0.014,0.001);
        for (var i: i32 = 0; i<8; i++) {
            var k: f32 = f32(i);
            var h: f32 = rnd(17.0+k);
            var start: vec2f = vec2f(0.83-0.17*k,-1.27+0.19*h);
            var axis: vec2f = unit(0.61+1.74*h+0.047*sin(2.0*t+k));
            var delta: vec2f = p-start;
            var w: f32 = dot(delta,axis);
            var s: f32 = dot(delta,vec2f(-axis.y,axis.x))-0.124*sin(w*4.0+12.0*h);
            var edge: f32 = oval(vec2f(w,s),vec2f(0.723,0.041+0.063*h));
            var blade: vec3f = shadeLeaf+vec3f(0.129,0.157,0.016)*glow(s-0.024,0.034)*(0.51+0.42*cos(s*63.0));
            blade += vec3f(0.254,0.175,0.035)*glow(edge,0.013)*sat(0.43+8.0*s);
            c = mix(c,blade,ink(edge,0.026+0.032*h)*fall);
        }
        c *= 1.0-0.42*fall;
    }
    return vec4f(c,1.0);
}

// Long folds of turf carry the grass roots and the broken islands of moss.
fn turfPhase(p: vec2f) -> vec3f {
    return vec3f(dot(p,vec2f(1.24,0.816)),dot(p,vec2f(-2.61,2.294)),dot(p,vec2f(5.29,3.713)));
}

fn turfLevel(xz: vec2f) -> f32 {
    return -1.04+dot(vec3f(0.063,0.036,0.018),sin(turfPhase(xz-vec2f(0.39,1.0))));
}

fn turfLight(p: vec2f, t: f32) -> f32 {
    var wind: vec2f = vec2f(0.058*uniforms.breeze*sin(2.0*t),0.041*uniforms.breeze*cos(t));
    var shade: f32 = noise2(1.73*p+wind)+0.36*noise2(5.91*p+wind*2.11);
    var shaft: f32 = smoothstep(0.42,0.982,shade);
    // The broad head and the hummock cast soft pools of shade into the grass.
    var shadow: f32 = glow(length((p-vec2f(0.047,0.568))*vec2f(0.91,1.23)),0.365);
    shadow += 0.84*glow(length(p-vec2f(-0.97,0.82)),0.33);
    return (0.18+uniforms.sunlight*0.17+(0.24+1.09*uniforms.sunlight)*shaft)*(1.0-0.61*sat(shadow));
}

// Sample a volume through the grass and pebbles. A rotated lattice keeps
// the fine fibres continuous around the shoulders of the stones.
fn turfFrame(p: vec3f) -> vec3f {
    return vec3f(dot(p,vec3f(0.36,0.48,-0.8)),dot(p,vec3f(-0.8,0.6,0.0)),dot(p,vec3f(0.48,0.64,0.6)));
}

fn turfGrain(p: vec3f, span: f32) -> f32 {
    if (span >= 0.79) { return 0.5; }
    var i: vec3f = floor(p);
    var f: vec3f = fract(p);
    f = f*f*(vec3f(3.0)-2.0*f);
    var cellStep: vec2f = vec2f(97.0,151.0);
    var cell: vec2f = i.xz+cellStep*i.y;
    var ex: vec2f = vec2f(1.0,0.0);
    var ez: vec2f = vec2f(0.0,1.0);
    var low: f32 = mix(mix(hashCell(vec2i(cell)),hashCell(vec2i(cell+ex)),f.x),
                    mix(hashCell(vec2i(cell+ez)),hashCell(vec2i(cell+ex+ez)),f.x),f.z);
    cell += cellStep;
    var high: f32 = mix(mix(hashCell(vec2i(cell)),hashCell(vec2i(cell+ex)),f.x),
                     mix(hashCell(vec2i(cell+ez)),hashCell(vec2i(cell+ex+ez)),f.x),f.z);
    var detail: f32 = 1.14*(1.0-smoothstep(0.143,0.79,span));
    return sat(0.5+detail*(mix(low,high,f.y)-0.5));
}

fn turfMoss(p: vec3f, n: vec3f, d: vec3f, t: f32, width: f32, stone: f32) -> vec3f {
    var q: vec3f = turfFrame(p);
    var r: vec3f = turfFrame(q.zxy);
    var footprint: f32 = width/max(0.236,abs(dot(n,d)));
    var light: f32 = turfLight(p.xz,t);
    var coarse: f32 = turfGrain(6.11*q,6.11*footprint)+0.52*turfGrain(15.34*r+vec3f(0.32),15.34*footprint);
    var medium: f32 = turfGrain(39.91*q+vec3f(coarse),39.91*footprint);
    var fuzz: f32 = turfGrain(83.71*r+vec3f(0.48*medium),83.71*footprint);
    var grit: f32 = turfGrain(165.83*q,165.83*footprint);
    var damp: f32 = smoothstep(0.41,1.16,coarse+0.51*medium-0.24*fuzz);
    var nn: vec3f = normalize(n+vec3f(0.67*(fuzz-0.5),0.19*(grit-0.5),0.69*(medium-0.5)));
    var crest: f32 = sat(dot(nn,vec3f(0.547,0.719,0.427)));
    var rim: f32 = sq(1.0-sat(dot(nn,-d)));
    var earth: vec3f = mix(vec3f(0.021,0.009,0.003),vec3f(0.085,0.051,0.018),medium);
    var lichen: vec3f = mix(vec3f(0.019,0.033,0.004),vec3f(0.169,0.147,0.011),sq(fuzz));
    var moss: f32 = sat(damp+stone*(0.42*n.y-0.251));
    var bed: vec3f = mix(earth,lichen,moss)*(0.46+0.77*medium+0.57*grit);
    var fibre: f32 = turfGrain(r*vec3f(21.41,63.7,16.27)+vec3f(coarse),63.7*footprint);
    bed *= 0.54+0.73*fibre+0.82*sq(fuzz);
    bed *= (0.29+1.06*sq(crest))*(0.62+0.55*stone);
    var dew: f32 = smoothstep(0.685,0.956,0.61*fuzz+0.39*grit);
    bed += vec3f(1.41,0.643,0.119)*sq(dew)*sq(crest)*(0.33+0.82*rim);
    bed += vec3f(0.63,0.289,0.021)*stone*rim*crest*(0.26+sq(grit));
    return bed*light;
}

// Petals share a slightly tilted disc with a shallow, raised honey centre.
// The ray is measured in the disc's flattened metric, including at its edge.
fn turfBud(q: vec2f, h: f32, aa: f32, light: f32) -> vec4f {
    var r: f32 = length(q);
    var petal: f32 = 6.0+floor(6.0*h);
    var angle: f32 = angleOf(q)+h*13.0;
    var lobe: f32 = cos(petal*angle);
    var vein: f32 = sq(sat(0.5+0.5*lobe));
    var cut: f32 = r-0.851-0.183*lobe-0.032*sin(3.0*angle);
    var cover: f32 = ink(cut,aa+0.026);
    var throat: f32 = ink(r-0.346-0.024*lobe,aa+0.023);
    var tilt: f32 = sat(0.55+0.35*q.x+0.43*q.y);
    var pearl: vec3f = mix(vec3f(0.969,0.782,0.497),vec3f(1.027,0.383,0.014),smoothstep(0.51,0.64,h));
    pearl *= (0.48+0.37*vein+0.38*tilt)*(0.39+0.77*sat(r));
    pearl += vec3f(1.29,0.815,0.294)*glow(cut,0.059+0.44*aa)*tilt;
    var pin: f32 = noise2(q*12.6+vec2f(38.2*h));
    var honey: vec3f = mix(vec3f(0.214,0.051,0.002),vec3f(1.131,0.526,0.011),pin);
    honey += vec3f(2.09,1.267,0.238)*glow(length(q-vec2f(0.087,0.127)),0.102)*uniforms.pollen;
    return vec4f(mix(pearl,honey,throat)*light,cover);
}

fn turfView(under: vec3f, o: vec3f, d: vec3f, t: f32, a: f32) -> vec4f {
    var down: f32 = -d.y;
    var lift: f32 = max(0.0,o.y);
    var farT: f32 = 10.8+lift;
    if (down*farT <= o.y+0.638) { return vec4f(under,1000.0); }
    var reach: f32 = min(farT,(o.y+1.16)/down);
    var depth: f32 = 1000.0;
    var color: vec3f = under;
    var ground: f32 = (o.y+0.922)/down;
    var amplitudes: vec3f = vec3f(0.063,0.036,0.018);
    var freq: vec3f = turfPhase(d.xz);
    var bend: f32 = dot(amplitudes,freq*freq);
    var gap: f32 = 1.0;
    // Bound the curvature along this ray. A quadratic step approaches
    // the first contact even when looking along a fold in the meadow.
    for (var i: i32 = 0; i < 14; i++) {
        if (ground >= reach) { break; }
        var p: vec3f = o+d*ground;
        var phase: vec3f = turfPhase(p.xz-vec2f(0.39,1.0));
        gap = p.y+1.04-dot(amplitudes,sin(phase));
        if (gap < 0.00031) { break; }
        var closing: f32 = down+dot(amplitudes*freq,cos(phase));
        ground += 1.996*gap/max(0.0001,closing+sqrt(closing*closing+2.0*bend*gap));
    }
    if (ground < reach && gap < 0.021) {
        var p: vec3f = o+d*ground;
        var e: vec2f = vec2f(0.013,0.0);
        var n: vec3f = normalize(vec3f(turfLevel(p.xz-e)-turfLevel(p.xz+e),0.026,turfLevel(p.xz-e.yx)-turfLevel(p.xz+e.yx)));
        var fade: f32 = (1.0-smoothstep(3.61+lift,farT,ground))*(1.0-smoothstep(0.0,0.021,gap));
        var bed: vec3f = turfMoss(p,n,d,t,a*ground,0.0);
        color = mix(color,bed,fade);
        if (fade>0.02) { depth = ground; }
    }

    // Rounded pebbles skirt the base of the tall moss mound.
    var mound: vec3f = vec3f(-0.82,-0.967,1.0)-o;
    var chord: vec3f = mound-d*clamp(dot(mound,d),0.0,min(depth,reach));
    if (dot(chord,chord) < 1.12) {
        for (var i: i32 = 0; i < 6; i++) {
            var c: vec3f = vec3f(-1.481,-0.954,1.048);
            var r: vec3f = vec3f(0.206,0.203,0.244);
            if (i == 1) { c = vec3f(-1.572,-0.994,0.823); r = vec3f(0.141,0.12,0.125); }
            if (i == 2) { c = vec3f(-1.374,-1.02,1.256); r = vec3f(0.116,0.151,0.146); }
            if (i == 3) { c = vec3f(-0.924,-1.019,1.634); r = vec3f(0.251,0.197,0.182); }
            if (i == 4) { c = vec3f(-0.649,-1.015,1.561); r = vec3f(0.117,0.127,0.108); }
            if (i == 5) { c = vec3f(-0.692,-1.026,0.414); r = vec3f(0.24,0.135,0.142); }
            var v: vec3f = d/r;
            var b: vec3f = (o-c)/r;
            var k: f32 = -dot(v,b)/dot(v,v);
            var off: vec3f = b+v*k;
            var disc: f32 = 1.0-dot(off,off);
            if (disc < -0.41 || k <= 0.0) { continue; }
            var aa: f32 = min(0.019,0.00037+0.92*a*k);
            var border: f32 = disc/max(1.0,2.0*length(off/r));
            if (border < -aa-0.003) { continue; }
            var nearT: f32 = k-sqrt(max(0.0,disc)/dot(v,v));
            if (nearT <= 0.0 || nearT >= depth) { continue; }
            var p: vec3f = o+nearT*d;
            var n: vec3f = normalize((p-c)/(r*r));
            var fuzz: f32 = turfGrain(turfFrame(p)*92.8,92.8*a*nearT);
            var edge: f32 = smoothstep(-aa,aa,border+0.0051*(fuzz-0.5));
            var pebble: vec3f = turfMoss(p,n,d,t,a*nearT,1.0);
            color = mix(color,pebble,edge);
            if (edge > 0.31) { depth = nearT; }
        }
    }

    // Sweep the ray's footprint across the grass roots. The interval expands
    // by the reach of a bent blade so tufts overlap across cell boundaries.
    var front: f32 = (o.y+0.638)/down;
    var endT: f32 = min(min(reach,depth),6.61+lift);
    if (front >= endT) { return vec4f(color,depth); }
    var start: vec2f = o.xz+d.xz*front;
    var finish: vec2f = o.xz+d.xz*endT;
    var swapAxes: bool = abs(d.z)>abs(d.x);
    if (swapAxes) { start = start.yx; finish = finish.yx; }
    var slope: f32 = 0.0;
    if (abs(finish.x-start.x)>0.000001) { slope = (finish.y-start.y)/(finish.x-start.x); }
    var lo: f32 = min(start.x,finish.x);
    var hi: f32 = max(start.x,finish.x);
    var pitch: f32 = 0.171;
    var pad: f32 = 0.151;
    var row: f32 = floor((lo-pad)/pitch);
    var nearer: vec4f = vec4f(0.0);
    var behind: vec4f = vec4f(0.0);
    var nearS: f32 = 1000.0;
    var backS: f32 = 1000.0;
    var flatInv: f32 = 1.0/max(1e-8,dot(d.xz,d.xz));
    for (var ix: i32 = 0; ix < 39; ix++) {
        var x: f32 = row+f32(ix);
        if (x*pitch > hi+pad) { break; }
        var y0: f32 = start.y+(max(lo,x*pitch-pad)-start.x)*slope;
        var y1: f32 = start.y+(min(hi,x*pitch+pitch+pad)-start.x)*slope;
        var col: f32 = floor((min(y0,y1)-pad)/pitch);
        for (var iy: i32 = 0; iy < 7; iy++) {
            var y: f32 = col+f32(iy);
            if (y*pitch > max(y0,y1)+pad) { break; }
            var cell: vec2f = vec2f(x,y);
            if (swapAxes) { cell = cell.yx; }
            var h: f32 = hashCell(vec2i(cell));
            var seed: f32 = hashCell(vec2i(cell+vec2f(131.0,77.0)));
            var xz: vec2f = (cell+vec2f(0.026)+0.948*vec2f(h,seed))*pitch;
            var delta: vec2f = xz-o.xz;
            var ahead: vec2f = delta-d.xz*clamp(dot(delta,d.xz)*flatInv,front,endT);
            if (dot(ahead,ahead) > sq(pad)) { continue; }
            var root: vec3f = vec3f(xz.x,turfLevel(xz)-0.008,xz.y)-o;
            var mid: vec3f = root+vec3f(0.0,0.111,0.0);
            var at: f32 = dot(mid,d);
            var rel: vec3f = mid-d*at;
            if (dot(rel,rel)>0.0289 || at>backS+0.166) { continue; }
            var tuft: f32 = hashCell(vec2i(cell+vec2f(59.0,103.0)));
            var patchLight: f32 = turfLight(xz,t);
            var cluster: f32 = noise2(xz*1.57+vec2f(8.1,0.14));
            var gust: f32 = sin(2.0*t+dot(xz,vec2f(2.8,-2.19))+0.83*seed);
            var wind: vec2f = vec2f(0.018*gust+0.011,0.008*cos(3.0*t-2.7*xz.x))*uniforms.breeze;
            var reachY: f32 = 0.12+0.085*seed+0.018*h;
            var lean: vec2f = wind+0.037*(vec2f(seed,tuft)-vec2f(0.5));
            var stem: vec3f = vec3f(lean.x,reachY,lean.y);
            var bud: bool = tuft < 0.051+0.488*smoothstep(0.29,0.86,cluster);
            var tall: f32 = 0.54+0.53*tuft+0.19*cluster;
            var axis: vec2f = unit(6.2831853*h);
            var rootQ: vec3f = root-d*dot(d,root);
            for (var j: i32 = 0; j < 7; j++) {
                if (j>=5 && !bud) { break; }
                var id: f32 = f32(j);
                var key: f32 = fract(7.89*tuft+id*(0.694+0.171*seed));
                var paint: vec3f = vec3f(0.0);
                var alpha: f32 = 0.0;
                var s: f32 = 0.0;
                if (j == 6) {
                    var crown: vec3f = root+stem;
                    var up: vec3f = normalize(vec3f(0.82*(h-0.39),1.0,0.91*(seed-0.42)));
                    var tangent: vec3f = normalize(vec3f(up.y,-up.x,0.0));
                    var dn: f32 = dot(up,d);
                    s = (dot(crown,d)+28.0*dot(crown,up)*dn)/(1.0+28.0*dn*dn);
                    var q: vec3f = d*s-crown;
                    var radius: f32 = (0.027+0.033*key)*(0.68+0.43*uniforms.opening);
                    var aa: f32 = min(0.89,(0.76*a*s+0.0037*uniforms.focus*abs(s-1.0))/radius);
                    var budQ: vec2f = vec2f(dot(q,tangent),dot(q,cross(tangent,up)))/radius;
                    var thick: f32 = 5.29*dot(q,up)/radius;
                    var rr: f32 = sqrt(dot(budQ,budQ)+sq(thick));
                    if (rr > 1.12+aa) { continue; }
                    var flowerHead: vec4f = turfBud(budQ,h,aa,patchLight*(0.71+0.4*seed));
                    alpha = flowerHead.a*ink(rr-1.02,0.19+aa);
                    paint = flowerHead.rgb;
                } else {
                    var lengthY: f32 = (0.049+0.089*key)*tall;
                    var spill: vec2f = axis*(0.024+0.071*(1.0-key))+wind;
                    axis = vec2f(-0.73736888*axis.x-0.67549029*axis.y,0.67549029*axis.x-0.73736888*axis.y);
                    var tip: vec3f = vec3f(spill.x,lengthY,spill.y);
                    if (j == 5) { tip = stem; }
                    var knee: vec3f = tip*vec3f(0.263,0.691,0.263);
                    var ab: vec3f = knee-d*dot(knee,d);
                    var bc: vec3f = tip-d*dot(tip,d)-ab;
                    var u0: f32 = sat(-dot(rootQ,ab)/max(1e-9,dot(ab,ab)));
                    var u1: f32 = sat(-dot(rootQ+ab,bc)/max(1e-9,dot(bc,bc)));
                    var q0: vec3f = rootQ+ab*u0;
                    var q1: vec3f = rootQ+ab+bc*u1;
                    var u: f32 = 0.5*u0;
                    var arc: vec3f = knee*u0;
                    var offset: vec3f = q0;
                    if (dot(q1,q1)<dot(q0,q0)) { u = 0.5+0.5*u1; arc = mix(knee,tip,u1); offset = q1; }
                    s = dot(root+arc,d);
                    var width: f32 = (0.0061+0.0096*key)*(0.55+2.25*u)*(1.0-0.989*u);
                    if (j == 5) { width = 0.0032; }
                    var aa: f32 = 0.00054+0.71*a*s+0.0047*uniforms.focus*abs(s-1.0);
                    var dist: f32 = length(offset);
                    if (dist >= width+aa) { continue; }
                    alpha = ink(dist-width,aa)*min(1.0,1.61*width/aa);
                    var rib: f32 = glow(dist,0.218*width+0.23*aa);
                    var silver: f32 = glow(dist-width,0.153*width+0.21*aa);
                    var warm: f32 = sat(0.48*cluster+0.59*key+0.33*tuft-0.31);
                    paint = mix(vec3f(0.009,0.035,0.003),vec3f(0.132,0.151,0.009),warm);
                    paint = mix(paint,vec3f(0.317,0.137,0.012),smoothstep(0.73,0.97,warm));
                    paint *= (0.18+1.57*u)*(0.69+0.76*rib+0.35*silver);
                    paint += vec3f(0.339,0.234,0.028)*silver*sq(u)*(0.26+0.74*seed);
                    paint += vec3f(1.49,0.986,0.351)*glow(u-0.927,0.037)*sq(sq(tuft))*rib;
                    paint *= patchLight;
                }
                if (s<front || s>=endT || s>=backS) { continue; }
                alpha *= 1.0-smoothstep(2.67+lift,6.61+lift,s);
                if (alpha < 0.015) { continue; }
                if (s<nearS) {
                    backS = nearS;
                    behind = nearer;
                    nearS = s;
                    nearer = vec4f(paint,alpha);
                } else {
                    backS = s;
                    behind = vec4f(paint,alpha);
                }
            }
        }
    }
    color = mix(color,behind.rgb,behind.a);
    color = mix(color,nearer.rgb,nearer.a);
    if (behind.a>0.31) { depth = backS; }
    if (nearer.a>0.31) { depth = nearS; }
    return vec4f(color,depth);
}

// Cushion moss hugs the pebbles. Trace its slender sporophytes along
// their actual stalks so they open up when viewed from behind.
fn stoneMoss(bg: vec4f, o: vec3f, d: vec3f, t: f32, px: f32) -> vec4f {
    var m: f32 = magnification();
    var centre: vec3f = studyPoint(vec2f(-0.82,0.07)-vec2f(0.085*(uniforms.travel-0.5),0.047*(uniforms.altitude-0.5)),1.0);
    var ro: vec3f = (o-centre)/m;
    var mid: vec3f = ro+vec3f(-0.07,0.55,0.0);
    var closest: f32 = max(0.0,-dot(mid,d));
    if (length(mid+d*closest)>1.28) { return bg; }
    var c: vec3f = bg.rgb;
    var depth: f32 = bg.a/m;
    var light: vec3f = normalize(vec3f(0.59,0.78,-0.29));
    for (var j: i32 = 0; j<9; j++) {
        var k: f32 = f32(j);
        var root: vec3f = vec3f(0.072*k-0.064,-0.556-0.049*k+0.137*sin(1.1*k+0.39),0.086*sin(k*3.79));
        var radius: vec3f = vec3f(0.224-0.004*k,0.146+0.025*cos(k*3.1),0.207+0.047*cos(k*5.1));
        if (j>=4) {
            root = vec3f(0.13*cos(k*3.1),-1.39,0.13*sin(k*2.4));
            radius = vec3f(0.235,0.745,0.241);
        }
        var origin: vec3f = (ro-root)/radius;
        var dir: vec3f = d/radius;
        var b: f32 = dot(origin,dir);
        var det: f32 = b*b-dot(dir,dir)*(dot(origin,origin)-1.0);
        if (det<=0.0) { continue; }
        var h: f32 = (-b-sqrt(det))/dot(dir,dir);
        if (h<0.0 || h>=depth) { continue; }
        var p: vec3f = ro+h*d;
        var n: vec3f = normalize((p-root)/(radius*radius));
        var u: vec3f = turfFrame(p);
        // Filter the fine filaments independently of the broad turf. Their
        // highest tips stay visible even along the grazing silhouette.
        var footprint: f32 = 0.18*h*px/max(0.48,abs(dot(n,d)));
        var tufts: f32 = 0.53*turfGrain(u*18.0,18.0*footprint)+0.31*turfGrain(u*46.0,46.0*footprint)+0.16*turfGrain(u*90.0,90.0*footprint);
        var grain: f32 = 0.37*turfGrain(u*81.0,81.0*footprint)+0.63*turfGrain(u*191.0,191.0*footprint);
        var hairs: f32 = turfGrain(u*237.0,237.0*footprint);
        grain = sat(0.5+1.36*(grain-0.5)+0.79*(hairs-0.5));
        var tips: f32 = sq(grain)*smoothstep(-0.16,0.41,n.y);
        var normal: vec3f = normalize(n+vec3f(0.61*(grain-0.46),0.5*(tufts-0.45),0.11));
        var crest: f32 = sat(dot(normal,light));
        var moss: vec3f = vec3f(0.128,0.172,0.017)*sq(tufts)+vec3f(0.216,0.165,0.009)*grain;
        var rock: vec3f = mix(vec3f(0.009,0.005,0.003),vec3f(0.184,0.091,0.041),tufts*grain);
        var cover: f32 = smoothstep(0.19,0.77,tufts+0.41*n.y-0.22*grain);
        var pebble: vec3f = mix(rock,moss,cover)*(0.12+1.72*sq(crest))*(0.41+grain);
        pebble += vec3f(1.91,0.93,0.27)*sq(tips)*crest*sq(1.0-sat(-dot(n,d)));
        pebble += vec3f(0.94,0.63,0.092)*cover*sq(crest)*smoothstep(0.65,0.97,hairs);
        c = pebble;
        depth = h;
    }
    for (var j: i32 = 0; j<7; j++) {
        var k: f32 = f32(j);
        var mossSeed: f32 = hashCell(vec2i(vec2f(k,27.1)));
        var height: f32 = 0.143+0.214*mossSeed;
        var lean: f32 = -0.08*mossSeed+0.02*uniforms.breeze+0.009*sin(3.0*t+7.0*mossSeed);
        var base: vec3f = vec3f(0.026*k-0.057,-0.444,0.047*sin(11.74*k));
        var axis: vec3f = vec3f(lean,height+0.021,0.027*cos(12.37*k));
        var v: vec3f = ro-base;
        var w: f32 = dot(axis,d);
        var u: f32 = sat((dot(v,axis)-dot(v,d)*w)/max(0.000001,dot(axis,axis)-w*w));
        var h: f32 = dot(axis*u-v,d);
        if (h>0.0 && h<depth) {
            var width: f32 = (0.0051-0.0021*u)*(1.0+0.37*mossSeed);
            var r: f32 = length(v+d*h-axis*u)-width;
            var a: f32 = 0.002+0.006*mossSeed+h*px;
            c = mix(c,vec3f(0.057,0.026,0.002)+vec3f(0.71,0.341,0.081)*glow(r,0.52*a),ink(r,a));
            if (r<0.0) { depth = h; }
        }
        var head: f32 = -dot(v-axis,d);
        if (head>0.0 && head<depth+0.017) {
            var q: vec3f = (v+d*head-axis)/(0.015+0.013*mossSeed);
            var g: f32 = noise2(q.xy*6.0+vec2f(k));
            var r: f32 = length(q*vec3f(1.0,1.48,1.0))-0.77-0.41*g;
            var cup: vec3f = vec3f(0.191,0.051,0.003)*(0.19+g)+vec3f(1.06,0.58,0.19)*glow(r,0.16)*sat(q.y+0.51+0.52*q.x);
            cup += vec3f(1.57,1.28,0.716)*sq(sq(g))*smoothstep(-0.52,0.48,q.y);
            c = mix(c,cup,ink(r,0.16+29.0*head*px));
            if (r<0.0) { depth = min(depth,head); }
        }
    }
    return vec4f(c,depth*m);
}

struct BloomLayers {
    solid: vec4f,
    nearEdge: vec4f,
    midEdge: vec4f,
    farEdge: vec4f,
    order: vec3f,
}

// Keep partial coverage separate from opaque depth. An antialiased edge
// can transmit another petal, bract or stamen behind it at the same pixel.
fn bloomCover(stack: BloomLayers, color: vec3f, depth: f32, alpha: f32) -> BloomLayers {
    var s: BloomLayers = stack;
    if (depth>=s.solid.w || alpha<=0.0001) { return s; }
    if (alpha>=0.9999) {
        s.solid = vec4f(color,depth);
        return s;
    }
    var layer: vec4f = vec4f(color,alpha);
    if (depth<s.order.x) {
        s.farEdge = s.midEdge;
        s.midEdge = s.nearEdge;
        s.nearEdge = layer;
        s.order = vec3f(depth,s.order.xy);
    } else if (depth<s.order.y) {
        s.farEdge = s.midEdge;
        s.midEdge = layer;
        s.order = vec3f(s.order.x,depth,s.order.y);
    } else if (depth<s.order.z) {
        s.farEdge = layer;
        s.order = vec3f(s.order.xy,depth);
    }
    return s;
}

fn bloomComposite(s: BloomLayers) -> vec4f {
    var result: vec4f = s.solid;
    for (var i: i32 = 2; i>=0; i--) {
        var dist: f32 = s.order[i];
        if (dist>=s.solid.w) { continue; }
        var layer: vec4f = s.nearEdge;
        if (i==1) { layer = s.midEdge; }
        if (i==2) { layer = s.farEdge; }
        var depth: f32 = result.w;
        if (depth>=1000.0 || layer.w>=0.5) { depth = dist; }
        result = vec4f(mix(result.rgb,layer.rgb,layer.w),depth);
    }
    return result;
}

// The lifted face points upward and toward the original eye. Work in
// radial coordinates on that face, leaving the ray parameter unchanged.
fn bloomSpace(p: vec3f) -> vec3f {
    var det: f32 = 0.52+0.68/2.06;
    return vec3f(p.x,(p.z+0.68*p.y)/det,(0.52*p.y-p.z/2.06)/det);
}
fn bloomPoint(p: vec3f) -> vec3f {
    return vec3f(p.x,p.y/2.06+p.z,0.52*p.y-0.68*p.z);
}
fn bloomNormal(v: vec3f) -> vec3f {
    var det: f32 = 0.52+0.68/2.06;
    return normalize(vec3f(v.x,(0.68*v.y+0.52*v.z)/det,(v.y-v.z/2.06)/det));
}

// The second component is signed distance to the silhouette.
fn bloomSphere(p: vec3f, d: vec3f, r: f32) -> vec2f {
    var inv: f32 = 1.0/max(1e-9,dot(d,d));
    var mid: f32 = -dot(p,d)*inv;
    var gap: f32 = length(p+d*mid);
    var h: f32 = sqrt(max(0.0,(r-gap)*(r+gap))*inv);
    var t: f32 = mid-h;
    if (t<=0.0001) { t = mid+h; }
    if (t<=0.0001) { return vec2f(1000.0); }
    return vec2f(t,gap-r);
}

fn bloomTube(p: vec3f, d: vec3f, span: vec3f, r: f32) -> vec3f {
    var inv: f32 = 1.0/max(1e-9,dot(span,span));
    var along: f32 = dot(p,span)*inv;
    var speed: f32 = dot(d,span)*inv;
    var v: vec3f = d-span*speed;
    var hit: vec2f = bloomSphere(p-span*along,v,r);
    var u: f32 = along+hit.x*speed;
    if (dot(v,v)<1e-8 || u<0.0 || u>1.0) {
        var lo: vec2f = bloomSphere(p,d,r);
        var hi: vec2f = bloomSphere(p-span,d,r);
        if ((lo.y<=0.0 && hi.y<=0.0 && lo.x<hi.x) || (max(lo.y,hi.y)>0.0 && lo.y<hi.y)) {
            return vec3f(lo,0.0);
        }
        return vec3f(hi,1.0);
    }
    return vec3f(hit,u);
}

// A continuous curved stem enters the green receptacle behind the disc.
fn bloomStem(bg: BloomLayers, o: vec3f, d: vec3f, a: f32) -> BloomLayers {
    var best: BloomLayers = bg;
    var p: vec3f = vec3f(0.0,0.0,0.015);
    for (var i: i32 = 1; i<=13; i++) {
        var y: f32 = -2.22*f32(i)/13.0;
        var endP: vec3f = vec3f(0.17*y+0.08*sin(2.0*y),y,0.015-0.066*sin(2.2*y));
        var radius: f32 = 0.046-0.005*y;
        var hit: vec3f = bloomTube(o-p,d,endP-p,radius);
        var blur: f32 = min(0.047,a*hit.x+0.014*abs(y)*uniforms.focus);
        if (hit.x<best.solid.w && hit.y<blur) {
            var point: vec3f = o+hit.x*d;
            var n: vec3f = normalize(point-mix(p,endP,hit.z));
            var angle: f32 = angleOf(n.xz);
            var veins: f32 = 0.5+0.5*cos(19.0*angle+0.77*sin(2.1*point.y+angle));
            var seed: f32 = noise2(vec2f(14.0*angle,6.8*point.y));
            var sun: f32 = sat(0.43+0.57*dot(n,vec3f(0.62,0.49,0.61)));
            var green: vec3f = mix(vec3f(0.008,0.026,0.012),vec3f(0.118,0.15,0.029),sun);
            green *= (0.68+0.35*seed+0.17*veins)*(0.57+0.43*smoothstep(0.0,0.55,-point.y));
            green += vec3f(0.22,0.14,0.028)*glow(hit.y,0.007)*sun*(0.31+uniforms.sunlight);
            best = bloomCover(best,green,hit.x,ink(hit.y,blur));
        }
        p = endP;
    }
    return best;
}

// Separate overlapping bracts run from the stem into the bases of the rays.
fn bloomCalyx(bg: BloomLayers, o: vec3f, d: vec3f, a: f32) -> BloomLayers {
    var best: BloomLayers = bg;
    var radii: vec3f = vec3f(0.337,0.336,0.123);
    var core: vec3f = vec3f(0.0,0.0,-0.052);
    var contact: vec2f = bloomSphere((o-core)/radii,d/radii,1.0);
    if (contact.x<best.solid.w && contact.y<0.0) {
        var p: vec3f = o+d*contact.x-core;
        var n: vec3f = bloomNormal(p/(radii*radii));
        var seed: f32 = noise2(p.xy*84.0);
        var sun: f32 = sat(0.38+0.62*dot(n,vec3f(0.47,0.78,0.41)));
        var green: vec3f = mix(vec3f(0.013,0.027,0.004),vec3f(0.212,0.192,0.039),sun);
        best = bloomCover(best,green*(0.65+0.56*seed),contact.x,1.0);
    }
    for (var i: i32 = 0; i<17; i++) {
        var j: f32 = f32(i);
        var key: f32 = rnd(j+179.0);
        var axis: vec2f = unit(6.2831853*j/17.0+0.029*key);
        var lengthwise: vec3f = vec3f(axis*0.917,0.399);
        var crosswise: vec3f = vec3f(-axis.y,axis.x,0.0);
        var up: vec3f = vec3f(axis*(-0.399),0.917);
        var rel: vec3f = o-vec3f(0.218*axis,-0.116+0.009*key);
        var size: vec3f = vec3f(0.178+0.081*key,0.069+0.011*key,0.024);
        var r: vec3f = vec3f(dot(rel,lengthwise),dot(rel,crosswise),dot(rel,up))/size;
        var v: vec3f = vec3f(dot(d,lengthwise),dot(d,crosswise),dot(d,up))/size;
        var hit: vec2f = bloomSphere(r,v,1.0);
        var blur: f32 = min(0.39,a*hit.x/0.047);
        if (hit.x>=best.solid.w || hit.y>blur) { continue; }
        var p: vec3f = r+v*hit.x;
        var g: vec3f = p/size;
        var n: vec3f = bloomNormal(lengthwise*g.x+crosswise*g.y+up*g.z);
        var sun: f32 = sat(0.47+0.51*dot(n,vec3f(0.41,0.73,0.55)));
        var rib: f32 = glow(p.y-0.12*sin(3.1*p.x),0.061);
        var vein: f32 = 0.5+0.5*cos(37.0*p.y+2.1*p.x);
        var seed: f32 = noise2(vec2f(8.71*p.x,18.91*p.y)+vec2f(j));
        var color: vec3f = mix(vec3f(0.021,0.041,0.007),vec3f(0.29,0.27,0.047),sun);
        color *= (0.51+0.23*vein+0.41*seed)*(0.65+0.28*p.x);
        color += vec3f(0.37,0.237,0.044)*(0.27+0.73*sun)*(0.56*rib+glow(hit.y,0.093));
        best = bloomCover(best,color,hit.x,ink(hit.y,blur));
    }
    return best;
}

// Evaluate the same midrib, veins, pollen and nectar as the authored face
// at the actual intersection, with transmitted light on the reverse.
fn bloomSilk(axis: vec2f, key: f32, seed: f32, sway: f32, k: f32, u: f32, y: f32, width: f32, tip: f32, d: f32, a: f32, top: f32, n: vec3f) -> vec3f {
    var dropRadius: f32 = 0.015 + 0.029 * sq(rnd(key + 314.0));
    var drop: vec2f = dewPoint(vec2f(u, y), key, dropRadius);
    var tiny: vec2f = (drop - vec2f(1.36, 0.67)) * 2.73;
    var condensation: f32 = top * k * step(0.32, rnd(key + 77.0));
    var side: f32 = y / width;
    side -= 0.31 * drop.y * sat(1.0 - dot(drop, drop)) * condensation;
    var creases: f32 = side + 0.032 * sin(9.0 * u + 9.0 * side + key) + 0.017 * sin(17.0 * u + 17.0 * side);
    var ribs: f32 = 16.1 * creases + 0.6 * sin(6.0 * u + key);
    var veil: f32 = noise2(vec2f(13.1 * creases + seed * 31.0, 7.7 * u));
    var gills: f32 = 0.42 * sin(ribs) + 0.27 * sin(2.37 * ribs + seed) + 0.17 * sin(4.73 * ribs + 11.0 * u);
    var fold: f32 = cos(4.0 * side) - 0.34 * cos(8.0 * side);
    var tilt: f32 = 0.51 * axis.y + 0.36 * axis.x + 0.14 * sway;
    var bounce: f32 = 0.38 + 0.25 * tilt + 0.16 * k + 0.07 * seed + 0.18 * tip;
    var scatter: f32 = sat(bounce + 0.088 * gills + 0.095 * fold - 0.12 * side * axis.x);
    var ivory: vec3f = mix(vec3f(0.201, 0.148, 0.079), vec3f(0.78, 0.676, 0.53), sq(scatter));
    ivory += vec3f(0.24, 0.215, 0.175) * scatter + vec3f(0.125, 0.092, 0.044) * veil;
    var tipLight: f32 = sat(0.48 + 0.66 * tilt + 0.34 * uniforms.sunlight);
    ivory += vec3f(0.36, 0.325, 0.23) * sq(tipLight) * smoothstep(0.24, 1.0, u);
    // Delicate warm honey-amber nectar guides near the golden capitulum throat.
    var guide: f32 = abs(creases) - 0.43 * smoothstep(0.05, 0.73, u);
    var branch: f32 = abs(fract(guide * 3.18 + 0.5) - 0.5);
    var vein: f32 = glow(branch, 0.081) + 0.71 * glow(creases, 0.062);
    var throat: f32 = sat(1.0 - 2.05 * u + 0.22 * veil + 0.08 * sin(ribs) + 0.06 * seed);
    var honeyThroat: vec3f = mix(vec3f(0.48, 0.24, 0.032), vec3f(0.92, 0.64, 0.18), sat(2.2 * u + 0.20 * gills));
    honeyThroat += vec3f(0.42, 0.28, 0.06) * sq(veil) * vein;
    var blade: vec3f = mix(ivory, honeyThroat, throat * 0.78);
    // Subtle warm translucent vein grooves and silky surface micro-striations.
    var occlusion: f32 = smoothstep(0.09,0.75,u+0.16*side);
    blade *= vec3f(0.728,0.596,0.428)*(0.398+0.602*occlusion)*(0.68+0.41*sat(0.65+fold-side*axis.x));
    blade *= 1.0 - 0.14 * vein * (0.35 + 0.65 * throat);
    blade += vec3f(0.26, 0.19, 0.07) * glow(guide, 0.116) * sq(sat(1.25 - u)) * (0.45 + 0.55 * uniforms.sunlight);
    blade += vec3f(0.32, 0.28, 0.18) * (0.25 + 0.65 * tipLight) * glow(creases, 0.034);
    var filament: f32 = 0.5 + 0.5 * cos(81.0 * creases + 0.4 * sin(ribs * 4.0));
    var skin: f32 = noise2(vec2f(63.0 * creases + 3.0 * sin(14.0 * u), 73.0 * u + key));
    blade *= 0.80 + 0.14 * filament + 0.08 * veil + 0.13 * skin;
    var rim: f32 = glow(d, 0.006)+0.44*glow(d+0.023,0.012)*sq(veil);
    blade += vec3f(1.62, 1.04, 0.46) * rim * (0.18 + 0.64 * tipLight) * sat(1.74 * u);
    blade *= 0.55 + 0.35 * k;
    if (top > 0.5 && k > 0.5 && d < 0.0) {
        var local: vec2f = vec2f(u * 0.93, y) + vec2f(1.79, 3.83) * seed;
        var amount: f32 = uniforms.pollen * sq(sat(1.18 - u)) * (0.28 + 1.08 * veil);
        blade = dusting(blade, local, 0.055, amount, 0.46 + 0.62 * tipLight, a);
    }
    if (condensation > 0.0 && d < 0.0) {
        var sunVec: vec2f = vec2f(0.471 * axis.x + 0.882 * axis.y, 0.882 * axis.x - 0.471 * axis.y);
        blade = nectar(blade, drop, sunVec, a / dropRadius);
        blade = nectar(blade, tiny, sunVec, 2.73 * a / dropRadius);
    }
    var sun: f32 = sat(0.47+0.53*dot(n,vec3f(0.49,0.82,0.28)));
    var back: vec3f = blade*vec3f(0.76,0.69,0.61)*(0.72+0.36*sun);
    back += vec3f(0.23,0.16,0.054)*(0.13+0.29*vein+0.55*glow(creases,0.098))*sat(1.39-u);
    return mix(back,blade*(0.84+0.27*sun),top);
}

fn bloomRoots(qa: f32, qb: f32, qc: f32) -> vec2f {
    if (abs(qa)<1e-7) {
        if (abs(qb)<1e-7) { return vec2f(10000.0); }
        return vec2f(-qc/qb,10000.0);
    }
    var disc: f32 = qb*qb-4.0*qa*qc;
    if (disc<0.0) { return vec2f(10000.0); }
    var r: f32 = sqrt(disc);
    if (qb<0.0) { r = -r; }
    var q: f32 = -0.5*(qb+r);
    if (abs(q)<1e-8) { return vec2f(-0.5*qb/qa,10000.0); }
    return vec2f(q/qa,qc/q);
}

// Intersect a curled, cupped quadratic patch for each blade. Both
// crossings matter when a petal folds back in front of its own tip.
fn bloomRays(bg: BloomLayers, o: vec3f, d: vec3f, mid: f32, a: f32, t: f32) -> BloomLayers {
    var best: BloomLayers = bg;
    var start: vec3f = o+mid*d;
    for (var j: i32 = 0; j<30; j++) {
        var k: f32 = step(16.5,f32(j));
        var count: f32 = 17.0-4.0*k;
        var offset: f32 = 0.026+0.246*k+0.039*sin(t*2.0);
        var idx: f32 = f32(j)-17.0*k;
        var key: f32 = idx+87.0*k;
        var seed: f32 = rnd(key+27.0);
        var sway: f32 = sin(3.0*t+seed*21.0);
        var axis: vec2f = unit(6.2831853*idx/count+offset+0.047*(seed-0.5));
        var tangent: vec2f = vec2f(-axis.y,axis.x);
        var reach: f32 = 0.974+0.261*seed+0.184*uniforms.opening-0.229*k+0.044*uniforms.breeze*sway+0.09*max(0.0,-axis.x);
        var inv: f32 = 1.0/(reach-0.189);
        var u0: f32 = (dot(start.xy,axis)-0.189)*inv;
        var du: f32 = dot(d.xy,axis)*inv;
        var lean: f32 = 0.122*(seed-0.5)+0.023*sway;
        var v0: f32 = dot(start.xy,tangent)-lean*u0;
        var dv: f32 = dot(d.xy,tangent)-lean*du;
        var lift: f32 = -0.024+0.062*k+0.012*(seed-0.5);
        var rise: f32 = 0.089+0.071*(seed-0.5)+0.037*sway;
        var curl: f32 = -0.127+0.094*(seed-0.5)+0.053*k+0.021*uniforms.breeze*sway;
        var sag: f32 = 0.126-0.065*k-0.0354*ink(axis.y+0.041,0.28);
        var cup: f32 = 0.68+0.73*seed;
        var qa: f32 = sag*sq(d.x)-curl*sq(du)-cup*sq(dv);
        var qb: f32 = d.z+2.0*sag*start.x*d.x-(rise+2.0*curl*u0)*du-2.0*cup*v0*dv;
        var qc: f32 = start.z-lift+sag*sq(start.x)-u0*(rise+curl*u0)-cup*sq(v0);
        var roots: vec2f = bloomRoots(qa,qb,qc);
        for (var face: i32 = 0; face<2; face++) {
            var stepT: f32 = roots[face];
            var dist: f32 = mid+stepT;
            if (dist<=0.0001 || dist>=best.solid.w) { continue; }
            var u: f32 = u0+du*stepT;
            if (u<0.0 || u>1.06) { continue; }
            var q: vec3f = start+stepT*d;
            var bend: f32 = sq(u)*lean+0.036*sin(5.0*u+seed*12.0);
            var y: f32 = dot(q.xy,tangent)-bend;
            var tip: f32 = smoothstep(0.61,1.0,u);
            var width: f32 = (0.166+0.044*k+0.025*seed)*(0.52+0.68*u);
            if (abs(y)>width+0.063) { continue; }
            var split: f32 = 0.055*glow(y-0.007,0.014)+0.026*glow(abs(y)-0.083,0.011);
            var endU: f32 = 1.0-tip*(split+0.006*sin(87.0*y+key)+0.002*cos(159.0*y));
            var arc: f32 = 2.0*u/endU-1.0;
            var edge: f32 = (length(vec2f(arc,y/width))-1.0)*width*(1.0+0.84*tip);
            var aa: f32 = min(0.037,a*dist);
            var blur: f32 = aa+0.033*uniforms.focus*sat(1.61*q.y)+0.012*tip+(1.0-k)*0.012;
            if (edge>=blur) { continue; }
            var lateral: f32 = 2.0*cup*(v0+dv*stepT);
            var grad: vec2f = vec2f(2.0*sag*q.x,0.0)-axis*inv*(rise+2.0*curl*u-lean*lateral)-tangent*lateral;
            var normal: vec3f = vec3f(grad,1.0);
            var top: f32 = 1.0-step(0.0,dot(normal,d));
            var n: vec3f = bloomNormal(normal);
            var silk: vec3f = bloomSilk(axis,key,seed,sway,k,u,y,width,tip,edge,aa,top,n);
            silk *= 1.0-0.39*glow(length(q.xy)-0.331,0.12);
            var opacity: f32 = ink(edge,blur);
            best = bloomCover(best,silk,dist,opacity);
        }
    }
    return best;
}

// The unopened spiral wraps the convex centre, with the receptacle and
// overlapping bracts visible below instead of a second yellow face.
fn bloomHeart(bg: BloomLayers, o: vec3f, d: vec3f, a: f32) -> BloomLayers {
    var radii: vec3f = vec3f(0.396,0.379,0.112);
    var center: vec3f = vec3f(0.0,0.0,0.048);
    var hit: vec2f = bloomSphere((o-center)/radii,d/radii,1.0);
    if (hit.x>=bg.solid.w || hit.y>0.0) { return bg; }
    var p: vec3f = o+d*hit.x-center;
    var n: vec3f = bloomNormal(p/(radii*radii));
    var sun: f32 = sat(0.47+0.64*dot(n,vec3f(0.49,0.82,0.28)));
    var grain: f32 = noise2(p.xy*117.0);
    var color: vec3f = vec3f(0.086,0.018,0.003)*(0.43+0.78*grain+0.64*sun);
    if (p.z>0.0) {
        var g: vec2f = 0.823*p.xy;
        var v: vec2f = vec2f(g.x,0.132+(g.y-0.69*sq(g.x))/1.662);
        color = heart(color,v,0.87*a*hit.x)*(0.71+0.49*sun);
    } else {
        color = mix(vec3f(0.018,0.036,0.004),vec3f(0.221,0.171,0.021),sun)*(0.49+0.47*grain);
    }
    return bloomCover(bg,color,hit.x,1.0);
}

// Each open cup belongs to its own stalk on the golden-angle spiral.
// Store the nearest intersection before evaluating the crown material.
fn bloomFlorets(bg: BloomLayers, o: vec3f, d: vec3f, a: f32, t: f32) -> BloomLayers {
    var nearest: f32 = bg.solid.w;
    var head: vec2f = vec2f(0.0);
    var xy: vec2f = vec2f(0.0);
    var key: f32 = 0.0;
    var param: f32 = 0.0;
    var width: f32 = 0.0;
    var edge: f32 = 0.0;
    var aspect: f32 = 1.0;
    var border: f32 = 1.0;
    var sun: f32 = 0.0;
    var spiral: vec2f = vec2f(1.0,0.0);
    for (var i: i32 = 0; i<111; i++) {
        var seed: f32 = f32(i);
        var r2: f32 = 0.218+0.782*(seed+0.5)/111.0;
        var uv: vec2f = spiral*sqrt(r2);
        spiral = vec2f(-0.73736888*spiral.x-0.67549029*spiral.y,0.67549029*spiral.x-0.73736888*spiral.y);
        var root: vec3f = bloomPoint(vec3f(0.302*uv.x/0.823,0.162*uv.y*2.06/0.972,(0.024+0.041*(1.0-r2))/0.972));
        var p: vec3f = o-root;
        var off: vec3f = p-d*dot(p,d);
        if (dot(off,off)>0.068) { continue; }
        var h: f32 = rnd(seed+359.0);
        var unfold: f32 = 0.845+0.34*uniforms.opening+0.26*h;
        var sway: f32 = 0.007*sin(3.0*t+12.0*h+uv.x*4.0);
        var stem: vec3f = bloomPoint(vec3f((0.072*uv.x*unfold+sway)/0.823,0.052*uv.y*2.06*unfold/0.972,(0.064-0.022*r2)*unfold/0.972+0.012*h));
        var size: f32 = 0.013+0.0085*h+0.012*r2;
        var rim: f32 = 0.833-0.202*uv.y-0.103*r2;
        var axis: vec3f = normalize(bloomNormal(vec3f(1.12*uv,1.0)));
        var across: vec3f = normalize(cross(axis,vec3f(0.0,1.0,0.51)));
        var up: vec3f = cross(across,axis);
        var center: vec3f = p-stem;
        var q: vec3f = vec3f(dot(center,across),dot(center,up),1.36*dot(center,axis));
        var v: vec3f = vec3f(dot(d,across),dot(d,up),1.36*dot(d,axis));
        var cup: vec2f = bloomSphere(q,v,size);
        var stalk: vec3f = bloomTube(p,d,stem,0.62*size);
        var aa: f32 = min(0.013,0.87*a*max(0.0,-dot(center,d)));
        var dist: f32 = cup.x;
        var silhouette: f32 = cup.y;
        var loc: vec3f = (q+v*dist)/size;
        var pattern: vec2f = loc.xy;
        var scallop: f32 = cos(5.0*angleOf(pattern)+21.0*h);
        silhouette -= 0.0023*scallop;
        var along: f32 = 1.0;
        var lateral: f32 = pattern.x;
        var n: vec3f = normalize(across*loc.x+up*loc.y+axis*(1.36*loc.z)+vec3f(1e-7));
        if (loc.z<0.0) { pattern = vec2f(1.25+0.24*abs(loc.z),loc.y); }
        if (stalk.y<aa && (stalk.x<dist || silhouette>=aa)) {
            dist = stalk.x;
            silhouette = stalk.y;
            along = stalk.z;
            n = normalize(p+d*dist-stem*along+vec3f(1e-7));
            lateral = dot(n,across);
            pattern = vec2f(1.23+lateral*0.12,along-1.0);
        }
        if (dist>=nearest || silhouette>=aa) { continue; }
        nearest = dist;
        head = pattern;
        xy = uv;
        key = h;
        param = along;
        width = size;
        aspect = rim;
        edge = lateral;
        border = silhouette;
        sun = sat(0.45+0.57*dot(n,vec3f(0.48,0.79,0.35)));
    }
    if (nearest>=bg.solid.w) { return bg; }
    var aa: f32 = min(0.013,0.87*a*nearest);
    var gold: vec3f = shadeFloretCrown(head,xy,key,param,border,edge,width,aspect,aa);
    gold *= 0.72+0.46*sun;
    gold += vec3f(0.82,0.352,0.035)*glow(border,0.0021)*sq(param)*sat(0.44+xy.y);
    return bloomCover(bg,gold,nearest,ink(border,aa));
}

fn bloomStamens(bg: BloomLayers, o: vec3f, d: vec3f, a: f32, t: f32) -> BloomLayers {
    var best: BloomLayers = bg;
    for (var j: i32 = 0; j<46; j++) {
        var side: f32 = 1.0;
        var index: f32 = f32(j);
        if (j>=23) { side = -1.0; index -= 23.0; }
        var h: f32 = rnd(index+31.0*side+117.0);
        var dir: vec2f = unit(3.14159265*(index+0.12+0.67*h)/23.0)*vec2f(1.0,side);
        var anchor: vec3f = vec3f(0.337*dir.x/0.823,0.174*dir.y*2.06/0.972,0.053/0.972);
        var root: vec3f = bloomPoint(anchor*vec3f(0.916,0.916,1.0));
        var p: vec3f = o-root;
        var off: vec3f = p-d*dot(p,d);
        if (dot(off,off)>0.083) { continue; }
        var pulse: f32 = sin(t*3.0+5.0*dir.x-4.0*dir.y+1.69*h);
        var extend: f32 = (0.31+0.52*h)*(0.78+0.37*uniforms.opening);
        var span: vec3f = bloomPoint(vec3f((0.136*dir.x+0.031*pulse)/0.823,0.086*dir.y*2.06/0.972,0.097/0.972))*extend+bloomPoint(anchor)-root;
        var bend: vec3f = vec3f((0.042*dir.x+0.013*pulse)/0.823,-0.069/0.972,0.035)*(0.6+0.45*h);
        var last: vec3f = vec3f(0.0);
        for (var i: i32 = 1; i<=4; i++) {
            var u: f32 = f32(i)/4.0;
            var knot: vec3f = span*u+2.0*u*(1.0-u)*bend;
            var hit: vec3f = bloomTube(p-last,d,knot-last,0.0041-0.0016*u);
            var aa: f32 = min(0.011,0.77*a*hit.x);
            if (hit.x<best.solid.w && hit.y<aa) {
                var f: f32 = u-0.25+0.25*hit.z;
                var gold: vec3f = mix(vec3f(0.193,0.018,0.008),vec3f(1.44,0.623,0.051),f);
                var cover: f32 = ink(hit.y,aa)*sat(0.0073/aa);
                best = bloomCover(best,gold,hit.x,cover);
            }
            last = knot;
        }
        var size: f32 = 0.0057+0.0061*h;
        var bud: vec2f = bloomSphere(p-span,d,size);
        var aa: f32 = min(0.012,0.86*a*bud.x);
        if (bud.x<best.solid.w && bud.y<aa) {
            var n: vec3f = normalize(p-span+d*bud.x+vec3f(1e-7));
            var pearl: vec3f = mix(vec3f(0.621,0.118,0.003),vec3f(0.918,0.331,0.026),smoothstep(0.59,0.94,h));
            var sun: vec3f = normalize(vec3f(0.47,0.88,0.41));
            pearl *= 0.38+1.4*sat(dot(n,sun)+0.38);
            pearl += vec3f(1.58,0.96,0.14)*glow(length(n-normalize(sun-d*0.87)),0.37);
            pearl += vec3f(0.155,0.083,0.021)*uniforms.pollen*(1.0+0.77*pulse);
            best = bloomCover(best,pearl,bud.x,ink(bud.y,aa));
        }
    }
    return best;
}

fn bloomView(under: vec3f, o: vec3f, d: vec3f, a: f32) -> vec4f {
    var aa: f32 = max(0.00001,a*0.674*magnification());
    var best: BloomLayers = BloomLayers(vec4f(under,1000.0),vec4f(0.0),vec4f(0.0),vec4f(0.0),vec3f(1000.0));
    var mid: f32 = -dot(o,d);
    var nearP: vec3f = o+d*max(0.0,mid);
    var radial: f32 = dot(nearP,nearP);
    if (radial>5.29) { return bloomComposite(best); }
    best = bloomStem(best,o,d,aa);
    if (radial>2.89) { return bloomComposite(best); }
    var origin: vec3f = bloomSpace(o);
    var ray: vec3f = bloomSpace(d);
    var t: f32 = 6.2831853*fract(uniforms.time);
    if (radial<0.275) {
        best = bloomCalyx(best,origin,ray,aa);
        best = bloomHeart(best,origin,ray,aa);
    }
    best = bloomRays(best,origin,ray,mid,aa,t);
    if (radial<0.529) {
        best = bloomFlorets(best,o,d,aa,t);
        best = bloomStamens(best,o,d,aa,t);
    }
    return bloomComposite(best);
}

// The leaf blades curl away from alternating nodes of the same bent stem.
// The quadratic in the stalk frame yields both crossings of a curled tip.
fn leafSpray(bg: vec4f, eye: vec3f, dir: vec3f, t: f32, a: f32) -> vec4f {
    var c: vec3f = bg.rgb;
    var nearest: f32 = bg.a;
    for (var i: i32 = 0; i<8; i++) {
        var k: f32 = f32(i);
        var seed: f32 = hashCell(vec2i(vec2f(17.0+k,22.0)));
        var y: f32 = -0.67-0.159*k;
        var root: vec3f = vec3f(0.17*y+0.08*sin(2.0*y),y,0.015-0.066*sin(2.2*y));
        var yaw: f32 = 2.39996*k+1.42+0.14*uniforms.breeze+0.064*sin(2.0*t+k);
        var basis: vec2f = unit(yaw);
        var midrib: vec3f = normalize(vec3f(basis.x,0.45+0.52*seed,basis.y));
        var side: vec3f = vec3f(-basis.y,0.0,basis.x);
        var up: vec3f = cross(side,midrib);
        var rel: vec3f = eye-root;
        var reach: f32 = 0.74+0.49*seed;
        var arch: f32 = 0.54+0.21*seed;
        var u: f32 = dot(rel,midrib)/reach;
        var v: f32 = dot(dir,midrib)/reach;
        var qa: f32 = arch*v*v;
        var qb: f32 = dot(dir,up)-arch*v*(1.0-2.0*u);
        var qc: f32 = dot(rel,up)-arch*u*(1.0-u);
        var disc: f32 = qb*qb-4.0*qa*qc;
        if (disc<=0.0) { continue; }
        var q: f32 = -0.5*(qb+(2.0*step(0.0,qb)-1.0)*sqrt(disc));
        if (abs(q)<0.0000001) { continue; }
        for (var j: i32 = 0; j<2; j++) {
            var h: f32 = qc/q;
            if (j==1) { h = q/max(0.0000001,qa); }
            var f: f32 = u+v*h;
            if (h<=0.0 || h>=nearest || f<0.0 || f>1.0) { continue; }
            var sway: f32 = sin(3.14159265*f);
            var w: f32 = dot(rel+dir*h,side)-0.031*sin(5.0*f+seed)*sway;
            var width: f32 = 0.013*(1.0-f)+(0.07+0.071*seed)*sway*(1.0+0.14*sin(37.0*f));
            var edge: f32 = abs(w)-width;
            var aa: f32 = max(0.002,0.49*a*h+0.011*abs(uniforms.focus-h*0.39));
            if (edge>aa) { continue; }
            var normal: vec3f = normalize(up-midrib*(arch/reach)*(1.0-2.0*f)+0.35*sign(w)*side);
            var light: f32 = abs(dot(normal,normalize(vec3f(0.44,0.81,0.37))));
            var vein: f32 = 0.5+0.5*sin(66.0*f-52.0*abs(w)+0.21*sin(83.0*f));
            var leaf: vec3f = mix(vec3f(0.008,0.019,0.002),vec3f(0.127,0.183,0.018),light*(0.22+0.78*seed));
            leaf *= 0.67+0.37*vein+0.38*glow(w,0.011);
            leaf += vec3f(0.36,0.201,0.028)*light*glow(edge,0.004+aa)*uniforms.sunlight;
            c = mix(c,leaf,ink(edge,aa));
            if (edge<0.0) { nearest = h; }
        }
    }
    return vec4f(c,nearest);
}

// Carry the nearest opaque surface in the intermediate target so legs
// disappear behind petals and grass when the lens crosses the flower.
fn wildflowers(pixel: vec2f) -> vec4f {
    var t: f32 = 6.2831853*fract(uniforms.time);
    var o: vec3f = rigEye();
    var d: vec3f = normalize(rigRay(view(pixel)));
    var px: f32 = rigFov()*scaleView();
    var floorHit: vec4f = turfView(sampleScene(pixel),o,d,t,px);
    var hit: vec4f = stoneMoss(floorHit,o,d,t,px);
    var size: f32 = 0.674*magnification();
    var relative: vec3f = (o-studyPoint(flower(),1.0))/size;
    var adjusted: vec3f = studyRay(o,d,1.0);
    if (d.z>0.09) { relative = vec3f(relative.xy+(adjusted.xy-d.xy)*(relative.z/d.z),relative.z); }
    var unitLength: f32 = length(adjusted);
    var beam: vec3f = adjusted/unitLength;
    var tilt: f32 = -0.43+0.135*uniforms.breeze;
    var eye: vec3f = vec3f(spin(relative.xy,tilt),relative.z);
    var dir: vec3f = vec3f(spin(beam.xy,tilt),beam.z);
    var leaf: vec4f = leafSpray(vec4f(hit.rgb,hit.a*unitLength/size),eye,dir,t,px);
    hit = vec4f(leaf.rgb,leaf.a*size/unitLength);
    var bloom: vec4f = bloomView(hit.rgb,eye,dir,px/(size*unitLength));
    if (bloom.a*size/unitLength<hit.a) {
        var p: vec3f = o+d*bloom.a*size/unitLength;
        var body: vec3f = studyPoint(thorax(t),0.94);
        var toBee: vec3f = body-p;
        var lamp: vec3f = normalize(vec3f(0.289,0.589,1.0));
        var height: f32 = max(dot(toBee,lamp),0.0);
        var shade: f32 = glow(length(toBee-lamp*height),0.11+height*0.14);
        var lit: vec3f = bloom.rgb*(1.0-0.47*shade*(1.0-uniforms.hover)*smoothstep(0.0,0.12,height));
        hit = vec4f(lit,bloom.a*size/unitLength);
    }
    return hit;
}

fn draw(pixel: vec2f) -> vec4f {
    if (!rigChanged()) { return illustration(pixel); }
    var depth: f32 = depthMotion();
    var garden: vec4f = wildflowers(pixel);
    if (depth>=1.0) { return garden; }
    var art: vec3f = illustration(pixel).rgb;
    var layer: f32 = max(depth,vistaMotion()*(1.0-smoothstep(0.23,0.74,normalize(rigRay(view(pixel))).z)));
    return vec4f(mix(art,garden.rgb,layer),garden.a);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
