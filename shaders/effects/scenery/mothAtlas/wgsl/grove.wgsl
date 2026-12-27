// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    flight: f32,
    wingbeat: f32,
    silkTint: f32,
    lanterns: f32,
    mist: f32,
    ripples: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var vaporTex: texture_2d<f32>;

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

fn polarity(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }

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

fn mothView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.27,max(0.058*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    var a: f32 = phase();
    return vec3f(0.179*(uniforms.travel-0.5)+0.041*sin(2.0*a),0.304+0.091*(uniforms.altitude-0.5)+0.018*sin(a*3.0),0.413*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    var rawEye: vec3f = eye;
    if (abs(eye.x)>1.27) {
        var beyond: f32 = abs(eye.x)-1.27;
        eye.x = sign(eye.x)*(1.27+2.73*beyond/(2.73+beyond));
    }
    if (eye.z< -2.0) { eye.z = -2.0-3.0*(-eye.z-2.0)/(1.0-eye.z); }
    if (eye.z>6.0) { eye.z = 6.0+4.0*(eye.z-6.0)/(eye.z-2.0); }
    if (eye.y>3.61) { eye.y = 3.61+2.39*(eye.y-3.61)/(eye.y-1.22); }
    var distanceZ: f32 = max(eye.z,-eye.z-1.3125);
    var line: f32 = abs(eye.x)+0.409*smoothstep(1.21,5.97,distanceZ);
    var crown: f32 = smoothstep(0.39,1.19,line)*smoothstep(0.21,1.19,distanceZ);
    var slope: f32 = 0.481*max(0.0,line-0.359)+0.477*max(0.0,line-1.27);
    var floorY: f32 = 0.161+slope+0.711*crown+0.79*smoothstep(1.73,3.87,line)*smoothstep(2.01,6.19,distanceZ);
    var t: f32 = phase();
    var frame: f32 = smoothstep(0.59,1.56,uniforms.resolution.x/uniforms.resolution.y);
    var mothZ: f32 = 2.119+0.111*sin(t)+0.081*cos(2.0*t);
    var mothX: f32 = (-0.377+0.791*(uniforms.flight-0.51))*(0.21+0.79*frame);
    var mothY: f32 = 0.251-0.231*uniforms.approach+(0.391+0.063*frame)*mothZ+0.047*sin(2.0*t+0.011)+0.021*cos(t*7.0)+0.11*sin(t);
    var clearance: f32 = length(eye.xz-vec2f(mothX,mothZ));
    floorY = max(floorY,(mothY+0.247)*(1.0-smoothstep(0.189,0.519,clearance)));
    if (eye.y<floorY+0.07) { eye.y = floorY+0.0049/(floorY+0.14-eye.y); }
    return mix(rawEye,eye,mothView());
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = phase();
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.33);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.014*sin(t));
    var yz: vec2f = turn(vec2f(p.y,1.011),-0.231+0.023*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.051*(uniforms.travel-0.5)-0.017*sin(t));
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn fourth(a: f32) -> f32 { return sq(sq(a)); }
fn repeatAt(v: f32) -> f32 { return abs(fract(v+0.5)-0.5); }
fn orb(eye: vec3f, rd: vec3f, p: vec3f, rad: vec3f) -> vec4f {
    var o: vec3f = (eye-p)/rad;
    var r: vec3f = rd/rad;
    var a: f32 = dot(r,r);
    var b: f32 = -dot(o,r)/a;
    var u: vec3f = o+b*r;
    var disc: f32 = 1.0-dot(u,u);
    if (b < 0.0 || disc <= 0.0) { return vec4f(0.0,0.0,0.0,120.0); }
    var h: f32 = sqrt(disc/a);
    return vec4f(normalize((u-r*h)/rad),b-h);
}
fn nearest(eye: vec3f, rd: vec3f, root: vec3f, tip: vec3f) -> vec3f {
    var axis: vec3f = tip-root;
    var side: vec3f = axis-rd*dot(rd,axis);
    var u: f32 = sat(dot(eye-root,side)/max(0.00000001,dot(side,side)));
    var t: vec3f = mix(root,tip,u)-eye;
    var d: f32 = dot(t,rd);
    return vec3f(length(t-d*rd),u,d);
}

fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    let i = vec2i(coord);
    let u = fract(coord);
    let a = mix(textureLoad(vaporTex,i,0),textureLoad(vaporTex,i+vec2i(1,0),0),u.x);
    let b = mix(textureLoad(vaporTex,i+vec2i(0,1),0),textureLoad(vaporTex,i+vec2i(1,1),0),u.x);
    let f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
fn mothMoonBasis(dir: vec3f, moonDir: vec3f) -> vec3f {
    let mRight: vec3f = normalize(cross(vec3f(0.0, 1.0, 0.0), moonDir));
    let mUp: vec3f = cross(moonDir, mRight);
    return vec3f(dot(dir, mRight), dot(dir, mUp), dot(dir, moonDir));
}

fn moonlight(rd: vec3f, t: f32) -> vec3f {
    let u: vec2f = rd.xy / max(0.031, rd.z);
    let q: vec2f = u - vec2f(0.231, 0.704);
    let r: f32 = length(q);
    var orig: vec3f = mix(vec3f(0.014, 0.094, 0.139), vec3f(0.089, 0.51, 0.63), exp(-4.11 * r));
    let veil: f32 = fbm(u * vec2f(4.27, 7.61) + vec2f(sin(t), cos(t)) * 0.17);
    orig *= 0.61 + 0.76 * veil;
    orig += vec3f(0.817, 1.916, 2.461) * (1.0 - smoothstep(0.041, 0.0435, r)) * (0.131 + 1.27 * sq(fbm(q * 109.0)));

    let viewW: f32 = sat(mothView());
    if (viewW <= 0.0) { return orig; }

    let dir: vec3f = normalize(rd);
    let moonDir: vec3f = normalize(vec3f(0.231, 0.704, 1.0));
    let mCoord: vec3f = mothMoonBasis(dir, moonDir);
    let moonDot: f32 = mCoord.z;
    let ang: f32 = acos(clamp(moonDot, -1.0, 1.0));
    let el: f32 = max(dir.y, 0.0);

    let deepSky: vec3f = mix(vec3f(0.014, 0.094, 0.139), vec3f(0.005, 0.038, 0.068), smoothstep(0.08, 0.88, el));
    var c: vec3f = mix(deepSky, vec3f(0.089, 0.51, 0.63), exp(-3.45 * ang));

    // Pinch-free curved planetary cloud veil (isotropic across zenith, seamless across 180 deg).
    let tCloud: f32 = sqrt(196.0 * el * el + 29.0) - 14.0 * el;
    let shellUV: vec2f = dir.xz * tCloud;
    let drift: vec2f = vec2f(0.075 * sin(t), 0.055 * cos(t));
    let cloudA: f32 = fbm(turn(shellUV, 0.31) * vec2f(0.68, 1.24) + drift);
    let cloudB: f32 = fbm(shellUV * 1.48 - drift * 0.75 + vec2f(0.36 * cloudA));
    let veil360: f32 = 0.64 * cloudA + 0.36 * cloudB;
    c *= 0.59 + 0.78 * veil360;
    c += vec3f(0.042, 0.205, 0.255) * exp(-2.35 * ang) * smoothstep(0.42, 0.78, cloudB);

    // Subtle crisp stars peeking through thin overhead cloud breaks.
    let sGrid: vec2f = shellUV * 46.0;
    let sCell: vec2f = floor(sGrid);
    let sFrac: vec2f = fract(sGrid) - vec2f(0.5);
    let sHash: f32 = hashCell(vec2i(sCell));
    let sOff: vec2f = (vec2f(hashCell(vec2i(sCell + vec2f(17.0, 3.0))), hashCell(vec2i(sCell + vec2f(5.0, 29.0)))) - vec2f(0.5)) * 0.36;
    let star: f32 = smoothstep(0.955, 0.999, sHash) * exp(-42.0 * dot(sFrac - sOff, sFrac - sOff));
    let clearSky: f32 = smoothstep(0.16, 0.52, el) * (1.0 - smoothstep(0.44, 0.74, veil360)) * smoothstep(0.16, 0.44, ang);
    c += vec3f(0.32, 0.68, 0.78) * star * clearSky;

    // Circular full moon disk with lunar maria detail in 3D moon tangent plane.
    if (moonDot > 0.80) {
        let mq: vec2f = mCoord.xy / max(0.01, moonDot);
        let mr: f32 = length(mq);
        let disk: f32 = (1.0 - smoothstep(0.0325, 0.0348, mr)) * smoothstep(0.80, 0.95, moonDot);
        c += vec3f(0.817, 1.916, 2.461) * disk * (0.131 + 1.27 * sq(fbm(mq * 135.0)));
    }

    return mix(orig, c, viewW);
}

// Integrate moonlight through suspended moisture. Overhead gaps in
// the crown project diagonal shafts through the opening over the brook.
fn scattering(eye: vec3f, rd: vec3f, depth: f32, t: f32) -> vec3f {
    let farD: f32 = min(21.0, depth);
    let axis: vec3f = normalize(vec3f(0.417, 0.811, 0.31));
    let wind: vec3f = vec3f(0.093 * sin(t), 0.043 * cos(t), 0.061 * cos(2.0 * t));
    let viewW: f32 = sat(mothView());
    var total: f32 = 0.0;
    var beam: f32 = 0.0;
    for (var i: i32 = 0; i < 11; i++) {
        let z: f32 = 1.29 + 1.61 * f32(i);
        if (z > farD) { break; }
        let p: vec3f = eye + rd * (z + 0.59 * sat((farD - z) / 1.61));
        let gap: vec2f = p.xz - p.y * axis.xz / axis.y;
        let n: vec2f = volumeAt(p * vec3f(0.081, 0.119, 0.079) + wind);
        let vapor: f32 = sat(0.37 + 1.27 * (n.x - 0.39) + 0.019 * n.y);
        let shafts: f32 = noise2(gap * vec2f(1.941, 0.437) + 0.41 * wind.xz);
        let spill: f32 = smoothstep(0.51, 0.81, shafts + 0.207 * (noise2(gap * vec2f(7.97, 1.171)) - 0.5));
        var center: f32 = exp(-0.169 * sq(p.x - 0.57) - 0.077 * sq(p.z - 7.29));
        if (viewW > 0.0) {
            let rearBeam: f32 = 0.54 * exp(-0.14 * sq(p.x + 0.32) - 0.062 * sq(p.z + 5.6));
            center += rearBeam * viewW;
        }
        let width: f32 = smoothstep(0.0, 1.61, farD - z);
        total += width * vapor * (0.311 + 0.67 * exp(-abs(p.y) * 1.17));
        beam += center * width * vapor * spill;
    }
    return (vec3f(0.002, 0.0097, 0.011) * total + vec3f(0.057, 0.159, 0.137) * beam) * (0.31 + uniforms.mist);
}

fn shadeTrunk(eye: vec3f, rd: vec3f, root: vec3f, end: vec3f, a: vec3f, middle: vec3f, b: vec3f,
              top: f32, id: f32, side: f32, k: f32, t: f32, vapor: f32, streak: f32, prior: vec4f) -> vec4f {
    let stem: vec3f = nearest(eye, rd, root, end);
    var radius: f32 = (0.169 + 0.271 * id + 0.27 * exp(-1.31 * stem.y * top));
    let knot: f32 = 0.079 * sin(18.0 * stem.y + 91.7 * id) + 0.097 * cos(11.13 * stem.y + 11.91 * k) + 0.143 * noise2(vec2f(6.1 * stem.y, k));
    radius += knot;
    var gap: f32 = stem.x - radius;
    var center: vec3f = mix(root, end, stem.y);
    var at: f32 = stem.z;
    var amount: f32 = 1.0;

    let first: vec3f = nearest(eye, rd, a, middle);
    let second: vec3f = nearest(eye, rd, middle, b);
    var fork: vec3f = first;
    var branch: vec3f = mix(a, middle, first.y);
    fork.y *= 0.53;
    if (second.x < first.x) {
        fork = second;
        branch = mix(middle, b, second.y);
        fork.y = 0.53 + 0.47 * second.y;
    }
    let arm: f32 = (0.099 + 0.075 * id) * (1.0 - 0.83 * fork.y);
    if (fork.x - arm < gap) {
        center = branch;
        gap = fork.x - arm;
        radius = arm;
        at = fork.z;
        amount = 0.341;
    }
    if (at <= 0.14 || gap > 0.919 || at - (radius + 0.92) >= prior.a) { return prior; }

    let p: vec3f = eye + rd * at;
    let q: vec2f = vec2f(p.x + p.z * 0.413, p.y);
    let moss: f32 = noise2(q * vec2f(5.37, 3.817));
    let tuft: f32 = noise2(q * vec2f(21.7, 14.31));
    var cover: f32 = (0.119 + 0.141 * (1.0 - amount)) * tuft * (0.29 + 1.19 * sq(moss));
    let tendril: f32 = noise2(vec2f(q.x * 33.7 + 1.179 * sin(q.y * 3.71 + side + t), q.y * 0.67));
    cover += (1.0 - amount) * smoothstep(0.0, 0.139, center.y - p.y) * 0.931 * fourth(tendril);
    cover += 0.093 * noise2(q * vec2f(2.71, 5.413)) * amount;
    if (gap > cover) { return prior; }

    let edge: f32 = gap - cover;
    let d: f32 = at - sqrt(max(0.0, -edge * (2.0 * (radius + cover) + edge)));
    if (d <= 0.12 || d >= prior.a) { return prior; }

    let n: vec3f = normalize(eye + d * rd - center + vec3f(0.001));
    let key: f32 = sat(dot(n, normalize(vec3f(-side * 0.65 + 0.23, 0.70, 0.92))) + 0.15);
    let grit: f32 = fbm(q * vec2f(19.7, 2.471));
    var foliage: vec3f = mix(vec3f(0.004, 0.009, 0.007), vec3f(0.211, 0.287, 0.036), sq(moss));
    let fissure: f32 = noise2(q * vec2f(53.11, 4.151) + vec2f(1.841 * grit));
    foliage *= (0.131 + 0.981 * sq(tuft) + 0.721 * grit) * (0.51 + 1.137 * fissure) * (0.191 + 2.19 * sq(key));
    foliage += vec3f(0.319, 0.659, 0.311) * exp(33.0 * edge) * sq(tuft) * (0.181 + key);
    let leaves: f32 = noise2(q * 17.1 + vec2f(0.37 * grit));
    foliage += vec3f(0.457, 0.617, 0.193) * sq(tuft) * pow(sat(leaves), 4.0) * (0.27 + key);

    let bark: vec2f = vec2f(q.x + 0.067 * grit + 0.033 * sin(4.1 * q.y + id), q.y);
    let seam: f32 = noise2(bark * vec2f(17.71, 1.73));
    let lift: f32 = noise2(bark * vec2f(73.19, 16.33) + vec2f(1.37 * seam));
    let split: f32 = smoothstep(0.041, 0.29, abs(seam - 0.48) + 0.11 * (lift - 0.5));
    let raised: f32 = sq(smoothstep(0.17, 0.63, lift + 0.21 * tuft));
    let rind: vec3f = vec3f(0.063, 0.049, 0.019) * raised * (0.27 + 1.37 * key);
    foliage = mix(rind, foliage, 0.27 + 0.73 * smoothstep(0.21, 0.47, moss + 0.18 * lift));
    foliage *= (0.27 + 1.19 * split) * (0.37 + 1.17 * lift);
    foliage += vec3f(0.27, 0.319, 0.071) * smoothstep(0.51, 0.97, moss + 0.19 * key) * sq(lift) * split;

    let haze: f32 = 1.0 - exp(-0.069 * max(0.0, d - 1.41));
    let fog: vec3f = vec3f(0.031, 0.123, 0.127) * (0.39 + 0.73 * vapor + 0.71 * streak);
    return vec4f(mix(foliage, fog, haze), d);
}

fn origCanopy(eye: vec3f, rd: vec3f, t: f32) -> vec4f {
    var color: vec3f = moonlight(rd, t);
    let plane: vec2f = rd.xy / max(0.051, rd.z);
    var depth: f32 = 91.0;
    let delta: vec2f = plane - vec2f(0.231, 0.704);
    let angle: f32 = atan2(delta.y, delta.x);
    let shaft: f32 = noise2(vec2f(17.1 * angle, 2.73 + 0.271 * sin(t)));
    let vapor: f32 = fbm(plane * vec2f(7.13, 9.76) + vec2f(0.179 * sin(t), 0.131 * cos(t)));
    let streak: f32 = exp(-2.07 * length(delta)) * smoothstep(-0.1, 0.44, -delta.x - 0.41 * delta.y);
    for (var j: i32 = 0; j < 11; j++) {
        let k: f32 = f32(j);
        let z: f32 = 2.771 + 1.41 * k + 0.091 * k * k;
        let side: f32 = polarity(eye.x + rd.x * z / max(0.001, rd.z));
        let id: f32 = hashCell(vec2i(vec2f(k, 11.0 * side)));
        var span: f32 = 1.986 + 0.19 * k + 0.79 * id;
        let yaw: f32 = -0.039 + 0.141 * sin(k * 2.73);
        let top: f32 = 2.91 + 1.11 * k;
        if (side > 0.0) { span += smoothstep(0.71, 3.0, k) * 0.619; }
        if (side > 0.0) {
            let toLight: f32 = 0.231 * z - yaw * (0.704 * z + 0.981);
            let gap: f32 = 0.754 + 0.077 * z;
            if (span > toLight - 0.411) { span = max(span, toLight + gap); }
            else { span = min(span, toLight - gap); }
        }
        let root: vec3f = vec3f(side * span, -0.71, z);
        let crown: f32 = max(top + 2.91, 1.419 * z + 2.0);
        let end: vec3f = root + vec3f(side * crown * yaw, crown, 0.471 * cos(2.1 * k));
        let stem: vec3f = nearest(eye, rd, root, end);
        var radius: f32 = (0.169 + 0.271 * id + 0.27 * exp(-1.31 * stem.y * top));
        let knot: f32 = 0.079 * sin(18.0 * stem.y + 91.7 * id) + 0.097 * cos(11.13 * stem.y + 11.91 * k) + 0.143 * noise2(vec2f(6.1 * stem.y, k));
        radius += knot;
        var gap: f32 = stem.x - radius;
        var center: vec3f = mix(root, end, stem.y);
        var at: f32 = stem.z;
        var amount: f32 = 1.0;
        let a: vec3f = mix(root, end, (top + 2.91) / crown * (0.241 + 0.143 * id + 0.139 * cos(k * 2.147 + side)));
        var b: vec3f = a + vec3f(-side * span * (0.296 + 0.571 * id), -0.411 + id * 1.793 + 0.731 * sin(k + side * 1.81), 0.619 + id);
        b.x = side * max(0.197, side * b.x);
        if (side > 0.0) { b.y -= 0.89; b.x += 0.191; }
        let middle: vec3f = mix(a, b, 0.53) + vec3f(0.0, 0.461 + 0.341 * sin(4.1 * k + side), 0.227);
        let first: vec3f = nearest(eye, rd, a, middle);
        let second: vec3f = nearest(eye, rd, middle, b);
        var fork: vec3f = first;
        var branch: vec3f = mix(a, middle, first.y);
        fork.y *= 0.53;
        if (second.x < first.x) {
            fork = second;
            branch = mix(middle, b, second.y);
            fork.y = 0.53 + 0.47 * second.y;
        }
        let arm: f32 = (0.099 + 0.075 * id) * (1.0 - 0.83 * fork.y);
        if (fork.x - arm < gap) {
            center = branch;
            gap = fork.x - arm;
            radius = arm;
            at = fork.z;
            amount = 0.341;
        }
        if (gap > 0.919) { continue; }
        let p: vec3f = eye + rd * at;
        let q: vec2f = vec2f(p.x + p.z * 0.413, p.y);
        let moss: f32 = noise2(q * vec2f(5.37, 3.817));
        let tuft: f32 = noise2(q * vec2f(21.7, 14.31));
        var cover: f32 = (0.119 + 0.141 * (1.0 - amount)) * tuft * (0.29 + 1.19 * sq(moss));
        let tendril: f32 = noise2(vec2f(q.x * 33.7 + 1.179 * sin(q.y * 3.71 + side + t), q.y * 0.67));
        cover += (1.0 - amount) * smoothstep(0.0, 0.139, center.y - p.y) * 0.931 * fourth(tendril);
        cover += 0.093 * noise2(q * vec2f(2.71, 5.413)) * amount;
        if (gap > cover) { continue; }
        let edge: f32 = gap - cover;
        let d: f32 = at - sqrt(max(0.0, -edge * (2.0 * (radius + cover) + edge)));
        if (d >= depth) { continue; }
        let n: vec3f = normalize(eye + d * rd - center + vec3f(0.001));
        let key: f32 = sat(dot(n, normalize(vec3f(-side, 0.631, 1.391))) + 0.13);
        let grit: f32 = fbm(q * vec2f(19.7, 2.471));
        var foliage: vec3f = mix(vec3f(0.004, 0.009, 0.007), vec3f(0.211, 0.287, 0.036), sq(moss));
        let fissure: f32 = noise2(q * vec2f(53.11, 4.151) + vec2f(1.841 * grit));
        foliage *= (0.131 + 0.981 * sq(tuft) + 0.721 * grit) * (0.51 + 1.137 * fissure) * (0.191 + 2.19 * sq(key));
        foliage += vec3f(0.319, 0.659, 0.311) * exp(33.0 * edge) * sq(tuft) * (0.181 + key);
        let leaves: f32 = noise2(q * 17.1 + vec2f(0.37 * grit));
        foliage += vec3f(0.457, 0.617, 0.193) * sq(tuft) * pow(sat(leaves), 4.0) * (0.27 + key);
        let bark: vec2f = vec2f(q.x + 0.067 * grit + 0.033 * sin(4.1 * q.y + id), q.y);
        let seam: f32 = noise2(bark * vec2f(17.71, 1.73));
        let lift: f32 = noise2(bark * vec2f(73.19, 16.33) + vec2f(1.37 * seam));
        let split: f32 = smoothstep(0.041, 0.29, abs(seam - 0.48) + 0.11 * (lift - 0.5));
        let raised: f32 = sq(smoothstep(0.17, 0.63, lift + 0.21 * tuft));
        let rind: vec3f = vec3f(0.063, 0.049, 0.019) * raised * (0.27 + 1.37 * key);
        foliage = mix(rind, foliage, 0.27 + 0.73 * smoothstep(0.21, 0.47, moss + 0.18 * lift));
        foliage *= (0.27 + 1.19 * split) * (0.37 + 1.17 * lift);
        foliage += vec3f(0.27, 0.319, 0.071) * smoothstep(0.51, 0.97, moss + 0.19 * key) * sq(lift) * split;
        let haze: f32 = 1.0 - exp(-0.069 * (d - 1.41));
        let fog: vec3f = vec3f(0.031, 0.123, 0.127) * (0.39 + 0.73 * vapor + 0.71 * streak);
        depth = d;
        color = mix(foliage, fog, haze);
        if (gap < -0.13) { break; }
    }
    let fog: f32 = smoothstep(1.61, 19.41, depth);
    let light: f32 = exp(-5.1 * length(delta)) * fog;
    color += vec3f(0.111, 0.317, 0.341) * light * (0.34 + 0.89 * vapor);
    color += vec3f(0.117, 0.551, 0.581) * fog * (0.081 + 0.411 * sq(shaft)) * streak;
    color += vec3f(0.116, 0.314, 0.301) * uniforms.mist * sq(vapor) * exp(-4.71 * abs(plane.y - 0.151));
    return vec4f(color, depth);
}

fn canopy360(eye: vec3f, rd: vec3f, t: f32) -> vec4f {
    let dir: vec3f = normalize(rd);
    let moonDir: vec3f = normalize(vec3f(0.231, 0.704, 1.0));
    let mCoord: vec3f = mothMoonBasis(dir, moonDir);
    let moonDot: f32 = mCoord.z;
    let moonAng: f32 = acos(clamp(moonDot, -1.0, 1.0));
    let mUnit: vec2f = normalize(mCoord.xy + vec2f(0.00001, 0.0));
    let shaft: f32 = noise2(mUnit * 3.85 + vec2f(2.73 + 0.271 * sin(t), 1.41));
    let vapor: f32 = volumeAt(dir * 0.92 + vec3f(0.032 * sin(t), 0.021 * cos(t), 0.027 * cos(t))).x;
    let moonFwd: f32 = smoothstep(0.18, 0.65, moonDot);
    let streak: f32 = exp(-2.35 * moonAng) * smoothstep(-0.1, 0.44, -mCoord.x - 0.41 * mCoord.y) * moonFwd;

    var hit: vec4f = vec4f(moonlight(dir, t), 91.0);

    // 1. Distant surrounding misty woodland wall cylinder (R = 25.0 around brook center (0, 2.5))
    // so side, rear and aerial views have continuous deep-woods depth and never expose bare sky below the horizon.
    let relC: vec2f = eye.xz - vec2f(0.0, 2.5);
    let aCyl: f32 = dot(dir.xz, dir.xz);
    if (aCyl > 0.00001) {
        let bCyl: f32 = dot(relC, dir.xz);
        let cCyl: f32 = dot(relC, relC) - 625.0;
        let disc: f32 = bCyl * bCyl - aCyl * cCyl;
        if (disc > 0.0) {
            let tCyl: f32 = (-bCyl + sqrt(disc)) / aCyl;
            if (tCyl > 0.2 && tCyl < hit.a) {
                let pW: vec3f = eye + dir * tCyl;
                let hz: vec2f = normalize(pW.xz - vec2f(0.0, 2.5) + vec2f(0.00001, 0.0));
                let nWave: f32 = fbm(hz * 4.7 + vec2f(1.9, -2.3));
                let brookNotchN: f32 = exp(-sq(length(hz - vec2f(0.12, 0.99)) * 4.2));
                let brookNotchS: f32 = exp(-sq(length(hz - vec2f(-0.08, -0.99)) * 3.6));
                let rimH: f32 = 10.6 + 3.4 * nWave - 5.2 * brookNotchN - 4.1 * brookNotchS;
                if (pW.y < rimH) {
                    let trunks: f32 = noise2(vec2f(hz.x * 42.0 - hz.y * 37.0, pW.y * 0.65));
                    let foliage: f32 = fbm(vec2f(hz.x * 16.0 + hz.y * 19.0, pW.y * 1.45));
                    let crownEdge: f32 = 1.0 - smoothstep(rimH - 1.8, rimH, pW.y + 0.9 * (foliage - 0.5));
                    let deepWood: vec3f = mix(vec3f(0.005, 0.019, 0.018), vec3f(0.036, 0.088, 0.044), sat(0.45 * trunks + 0.55 * foliage));
                    let mistH: f32 = exp(-max(0.0, pW.y + 0.4) * 0.24);
                    let fogCol: vec3f = vec3f(0.031, 0.123, 0.127) * (0.42 + 0.68 * vapor + 0.65 * streak);
                    let wallCol: vec3f = mix(deepWood, fogCol, sat(0.62 + 0.32 * mistH));
                    hit = vec4f(mix(hit.rgb, wallCol, crownEdge), mix(hit.a, tCyl, step(0.5, crownEdge)));
                }
            }
        }
    }

    // 2. Overhead leafy forest canopy layers (y = 8.4 and y = 11.4, well above max camera y = 6.0)
    // framing a moonlit glade above the stream so up/zenith views look through mossy boughs into the night sky.
    if (dir.y > 0.06 && eye.y < 8.1) {
        for (var li: i32 = 0; li < 2; li++) {
            let layerY: f32 = 8.4 + 3.0 * f32(li);
            let tL: f32 = (layerY - eye.y) / dir.y;
            if (tL <= 0.2 || tL >= hit.a) { continue; }
            let pL: vec3f = eye + dir * tL;
            let sway: f32 = 0.08 * sin(t + pL.x * 0.4 + pL.z * 0.3);
            let lUV: vec2f = pL.xz * (0.28 + 0.11 * f32(li)) + vec2f(sway, -sway * 0.7);
            let bough: f32 = fbm(lUV * 1.7 + vec2f(3.1 * f32(li), -2.4));
            let leaf: f32 = noise2(pL.xz * (2.6 + 1.1 * f32(li)) + vec2f(bough * 1.6));
            // Keep an organic glade clearing over the stream & around the moon direction.
            let streamOpen: f32 = exp(-sq((pL.x - 0.18 * pL.z) * 0.29)) * smoothstep(-14.0, 22.0, pL.z + 18.0);
            let moonOpen: f32 = exp(-sq(moonAng * 3.1));
            let density: f32 = bough * 0.72 + leaf * 0.34 - 0.38 * streamOpen - 0.58 * moonOpen;
            let alpha: f32 = smoothstep(0.46, 0.68, density) * (1.0 - 0.28 * f32(li));
            if (alpha > 0.01) {
                let rimMoon: f32 = smoothstep(0.44, 0.62, density) * (1.0 - smoothstep(0.62, 0.80, density));
                var leafBase: vec3f = mix(vec3f(0.005, 0.016, 0.012), vec3f(0.042, 0.118, 0.056), sat(leaf + 0.3 * bough));
                leafBase += vec3f(0.095, 0.34, 0.31) * rimMoon * (0.35 + 0.85 * exp(-1.8 * moonAng));
                let hazeL: f32 = 1.0 - exp(-0.052 * max(0.0, tL - 1.4));
                let fogL: vec3f = vec3f(0.031, 0.123, 0.127) * (0.39 + 0.73 * vapor + 0.71 * streak);
                let cL: vec3f = mix(leafBase, fogL, hazeL);
                hit = vec4f(mix(hit.rgb, cL, alpha), mix(hit.a, tL, step(0.45, alpha)));
            }
        }
    }

    // 3. Original 11 forward mossy tree pairs (both left & right banks) with strict positive-depth guard.
    for (var j: i32 = 0; j < 11; j++) {
        let k: f32 = f32(j);
        let z: f32 = 2.771 + 1.41 * k + 0.091 * k * k;
        for (var si: i32 = 0; si < 2; si++) {
            let side: f32 = -1.0 + 2.0 * f32(si);
            let id: f32 = hashCell(vec2i(vec2f(k, 11.0 * side)));
            var span: f32 = 1.986 + 0.19 * k + 0.79 * id;
            let yaw: f32 = -0.039 + 0.141 * sin(k * 2.73);
            let top: f32 = 2.91 + 1.11 * k;
            if (side > 0.0) { span += smoothstep(0.71, 3.0, k) * 0.619; }
            if (side > 0.0) {
                let toLight: f32 = 0.231 * z - yaw * (0.704 * z + 0.981);
                let gapL: f32 = 0.754 + 0.077 * z;
                if (span > toLight - 0.411) { span = max(span, toLight + gapL); }
                else { span = min(span, toLight - gapL); }
            }
            let root: vec3f = vec3f(side * span, -0.71, z);
            let crown: f32 = max(top + 2.91, 1.419 * z + 2.0);
            let end: vec3f = root + vec3f(side * crown * yaw, crown, 0.471 * cos(2.1 * k));
            let a: vec3f = mix(root, end, (top + 2.91) / crown * (0.241 + 0.143 * id + 0.139 * cos(k * 2.147 + side)));
            var b: vec3f = a + vec3f(-side * span * (0.296 + 0.571 * id), -0.411 + id * 1.793 + 0.731 * sin(k + side * 1.81), 0.619 + id);
            b.x = side * max(0.197, side * b.x);
            if (side > 0.0) { b.y -= 0.89; b.x += 0.191; }
            let middle: vec3f = mix(a, b, 0.53) + vec3f(0.0, 0.461 + 0.341 * sin(4.1 * k + side), 0.227);
            hit = shadeTrunk(eye, dir, root, end, a, middle, b, top, id, side, k, t, vapor, streak, hit);
        }
    }

    // 4. Mid-flank mossy trunks strictly outside camera x in [-4, 4] (placed at |x| = 5.4..7.4) for side/orbit views.
    for (var j: i32 = 0; j < 6; j++) {
        let k: f32 = f32(j);
        let z: f32 = -4.2 + 2.65 * k;
        for (var si: i32 = 0; si < 2; si++) {
            let side: f32 = -1.0 + 2.0 * f32(si);
            let id: f32 = hashCell(vec2i(vec2f(k + 31.0, 17.0 * side)));
            let span: f32 = 5.55 + 1.65 * id;
            let yaw: f32 = -0.045 + 0.11 * sin(k * 2.1 + side);
            let top: f32 = 4.6 + 0.85 * id;
            let root: vec3f = vec3f(side * span, -0.75, z);
            let crown: f32 = 11.2 + 2.4 * id;
            let end: vec3f = root + vec3f(side * crown * yaw, crown, 0.42 * cos(1.9 * k + side));
            let a: vec3f = mix(root, end, 0.36 + 0.16 * id);
            let b: vec3f = a + vec3f(-side * (1.8 + 1.1 * id), 0.55 + 0.85 * id, 0.55 * sin(k + side));
            let middle: vec3f = mix(a, b, 0.52) + vec3f(0.0, 0.52, 0.18);
            hit = shadeTrunk(eye, dir, root, end, a, middle, b, top, id, side, k + 20.0, t, vapor, streak, hit);
        }
    }

    // 5. South/rear stream-corridor mossy trunks behind camera z = -5 limit (z = -6.8..-17.5).
    for (var j: i32 = 0; j < 5; j++) {
        let k: f32 = f32(j);
        let z: f32 = -6.75 - 2.15 * k - 0.14 * k * k;
        for (var si: i32 = 0; si < 2; si++) {
            let side: f32 = -1.0 + 2.0 * f32(si);
            let id: f32 = hashCell(vec2i(vec2f(k + 61.0, 23.0 * side)));
            let span: f32 = 2.65 + 0.34 * k + 1.05 * id;
            let yaw: f32 = -0.055 + 0.12 * sin(k * 2.4 - side);
            let top: f32 = 4.2 + 1.05 * k;
            let root: vec3f = vec3f(side * span, -0.72, z);
            let crown: f32 = 10.8 + 1.6 * k;
            let end: vec3f = root + vec3f(side * crown * yaw, crown, -0.45 * cos(2.2 * k));
            let a: vec3f = mix(root, end, 0.34 + 0.15 * id);
            let b: vec3f = a + vec3f(-side * span * (0.34 + 0.38 * id), 0.35 + 1.1 * id, -0.65 - 0.5 * id);
            let middle: vec3f = mix(a, b, 0.52) + vec3f(0.0, 0.48 + 0.25 * sin(3.4 * k + side), -0.22);
            hit = shadeTrunk(eye, dir, root, end, a, middle, b, top, id, side, k + 40.0, t, vapor, streak, hit);
        }
    }

    // 6. Outer deep-woods ancient redwood ring (R = 13.5..17.5 around center (0, 2.5)).
    for (var j: i32 = 0; j < 10; j++) {
        let k: f32 = f32(j);
        let az: f32 = (k + 0.35) * 0.62831853;
        let id: f32 = hashCell(vec2i(vec2f(k + 89.0, 7.0)));
        let radR: f32 = 13.5 + 3.6 * id;
        let root: vec3f = vec3f(cos(az) * radR, -0.85, 2.5 + sin(az) * radR);
        let side: f32 = polarity(root.x);
        let crown: f32 = 13.5 + 3.2 * id;
        let end: vec3f = root + vec3f(-cos(az) * 0.9, crown, -sin(az) * 0.9);
        let a: vec3f = mix(root, end, 0.42 + 0.14 * id);
        let b: vec3f = a + vec3f(-cos(az) * 2.8, 0.9 + 0.9 * id, -sin(az) * 2.8);
        let middle: vec3f = mix(a, b, 0.52) + vec3f(0.0, 0.65, 0.0);
        hit = shadeTrunk(eye, dir, root, end, a, middle, b, 5.8, id, side, k + 70.0, t, vapor, streak, hit);
    }

    let fog: f32 = smoothstep(1.61, 19.41, hit.a);
    let light: f32 = exp(-4.8 * moonAng) * fog * moonFwd;
    var color: vec3f = hit.rgb;
    color += vec3f(0.111, 0.317, 0.341) * light * (0.34 + 0.89 * vapor);
    color += vec3f(0.117, 0.551, 0.581) * fog * (0.081 + 0.411 * sq(shaft)) * streak;
    color += vec3f(0.116, 0.314, 0.301) * uniforms.mist * sq(vapor) * exp(-4.71 * abs(dir.y - 0.12));
    return vec4f(color, hit.a);
}

// Depth-ordered, tapered boughs growing toward the light.
fn canopy(eye: vec3f, rd: vec3f, t: f32) -> vec4f {
    let viewW: f32 = sat(mothView());
    if (viewW <= 0.0) { return origCanopy(eye, rd, t); }
    if (viewW >= 1.0) { return canopy360(eye, rd, t); }
    return mix(origCanopy(eye, rd, t), canopy360(eye, rd, t), viewW);
}

fn draw(uv: vec2f) -> vec4f {
    var ray: vec3f = viewRay(uv);
    var eye: vec3f = camera();
    var t: f32 = phase();
    var woods: vec4f = canopy(eye,ray,t);
    return vec4f(woods.rgb+scattering(eye,ray,woods.a,t),woods.a);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
