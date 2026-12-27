// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    turquoise: f32,
    sunlight: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var stoneTex: texture_2d<f32>;
@group(0) @binding(3) var poseTex: texture_2d<f32>;
@group(0) @binding(4) var tilesTex: texture_2d<f32>;
@group(0) @binding(5) var rigTex: texture_2d<f32>;
@group(0) @binding(6) var binsTex: texture_2d<f32>;
@group(0) @binding(7) var petalsTex: texture_2d<f32>;
@group(0) @binding(8) var groupsTex: texture_2d<f32>;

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
    for (var i: i32 = 0; i < 5; i++) {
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

fn phase() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }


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

fn goldView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    var t: f32 = phase();
    return vec3f(-1.111+0.779*(uniforms.travel-0.5),1.277+0.319*(uniforms.altitude-0.5),1.017*(uniforms.approach-0.5)-0.371+0.111*sin(t*2.0));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0);
    // Walk along the pool between the inner walls. Give the piers and
    // their stepped capitals room where the camera crosses the landing.
    if (eye.z>11.0) { eye.z = 11.0+4.0*(eye.z-11.0)/(eye.z-7.0); }
    if (eye.z< -4.0) { eye.z = -4.0+3.0*(eye.z+4.0)/(-1.0-eye.z); }
    var leftPier: f32 = 1.0-smoothstep(0.53,1.8,abs(eye.z-3.127));
    var rightPier: f32 = 1.0-smoothstep(0.65,2.2,abs(eye.z-4.931));
    var upper: f32 = smoothstep(2.41,3.03,eye.y);
    var limitX: f32 = 3.88;
    if (eye.x<0.0) { limitX -= (0.62+0.64*upper)*leftPier; }
    else { limitX -= (2.39+0.57*upper)*rightPier; }
    var overX: f32 = max(0.0,abs(eye.x)-limitX+0.61);
    eye.x = sign(eye.x)*(min(abs(eye.x),limitX-0.61)+0.61*overX/(0.61+overX));
    var landing: f32 = (1.0-smoothstep(1.68,2.59,abs(eye.z-2.941)))*(1.0-smoothstep(0.85,1.36,eye.x));
    var plinth: f32 = (1.0-smoothstep(0.751,1.56,abs(eye.z-4.931)))*smoothstep(1.03,1.61,eye.x);
    var floorY: f32 = 0.213+1.21*max(landing,plinth);
    if (eye.y<floorY+0.19) { eye.y = floorY+0.0361/(floorY+0.38-eye.y); }
    if (eye.y>9.0) { eye.y = 9.0+5.0*(eye.y-9.0)/(eye.y-4.0); }
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = phase();
    var portrait: f32 = 1.0-smoothstep(0.661,1.491,uniforms.resolution.x/uniforms.resolution.y);
    var gate: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.281);
    if (rigChanged()) { gate *= rigFov(); }
    var yz: vec2f = turn(vec2f(gate.y,1.131-0.377*portrait),-0.127+0.017*cos(t));
    var xz: vec2f = turn(vec2f(gate.x,yz.y),0.119+0.041*sin(t)-0.111*portrait);
    let axis = normalize(vec3f(xz.x,yz.x,max(0.001,xz.y)));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn polarity(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }

fn reciprocal(ray: vec3f) -> vec3f {
    var direction: vec3f = 2.0*step(vec3f(0.0),ray)-vec3f(1.0);
    return direction/max(abs(ray),vec3f(0.0000001));
}

fn mineral(p: vec2f) -> vec4f {
    let uv = abs(fract(p/14.0)*2.0-vec2f(1.0))*895.0;
    let a = min(vec2i(894),vec2i(uv));
    let f = uv-vec2f(a);
    let x = mix(textureLoad(stoneTex,a,0),textureLoad(stoneTex,a+vec2i(1,0),0),f.x);
    let y = mix(textureLoad(stoneTex,a+vec2i(0,1),0),textureLoad(stoneTex,a+vec2i(1),0),f.x);
    return mix(x,y,f.y);
}

fn sunshine() -> vec3f { return normalize(vec3f(-0.88,0.931,-0.41+0.073*cos(phase()))); }

fn petal(p: vec2f, variant: f32) -> vec4f {
    var block: vec2f = vec2f(variant-3.0*floor(variant/3.0),floor(variant/3.0));
    var uv: vec2f = clamp(p*0.497+vec2f(0.5),vec2f(0.007),vec2f(0.993));
    return textureLoad(petalsTex,vec2i((block+uv)*144.0),0);
}

fn garland(p: vec3f, n: vec3f, seed: f32, kind: i32, bud: vec4f) -> vec3f {
    var wrap: f32 = sat(0.5+0.5*dot(n,sunshine()));
    var glow: f32 = smoothstep(0.17,0.87,n.y+0.27*bud.z);
    var mood: f32 = 0.493*seed+0.53*sin(p.x*3.2+p.z*1.4+f32(kind)*1.7);
    var cluster: f32 = smoothstep(0.467,0.613,mood);
    if (kind==9) { cluster = step(0.537,seed); }
    var tint: vec3f = mix(vec3f(1.391,0.109,0.0017),vec3f(1.73,0.531,0.009),cluster);
    var ruffle: f32 = sat(0.811*bud.y+0.219*bud.z+0.113*bud.w);
    var outer: f32 = smoothstep(0.011,0.693,bud.x);
    tint *= (0.087+1.277*ruffle)*(0.717+0.281*outer);
    tint += vec3f(0.471,0.119,0.013)*sq(ruffle)*bud.w;
    return tint*(0.279+2.791*sq(wrap)+0.753*glow);
}

// Signed outline of a tapered, folded leaf with a fluted edge.
fn canopyLeaf(p: vec3f, id: f32) -> vec2f {
    var uv: vec2f = vec2f(p.x-0.67*p.z,p.y+0.17*p.z);
    uv = turn(uv,2.41*id)*vec2f(5.111,9.173);
    uv.x += 0.471*floor(uv.y);
    var seed: f32 = hashCell(vec2i(floor(uv)+vec2f(floor(id*53.1),39.0)));
    var q: vec2f = turn(fract(uv)-vec2f(0.5),0.77*(seed-0.5));
    q.y += 0.11*q.x*q.x+0.041*sin(9.11*q.x+seed*4.31);
    var width: f32 = (0.217+0.173*seed)*(1.0-sq(2.0*q.x));
    var edge: f32 = width-abs(q.y)-0.017*sin(63.1*q.x);
    var vein: f32 = 0.817*bell(q.y*43.0)+0.33*bell(8.71*sin(22.7*q.x-7.11*abs(q.y)));
    return vec2f(edge,vein+0.171*polarity(q.y));
}
fn limestone(p: vec3f, n: vec3f, ray: vec3f, tex: vec2f, ornament: f32) -> vec3f {
    var grain: vec4f = mineral(tex * 2.211);
    var vein: vec4f = mineral(tex * 0.611);
    var field: vec2f = tex * vec2f(1.337, 2.031);
    field.x += 0.431 * floor(field.y);
    var rim: vec2f = abs(fract(field) - vec2f(0.5));
    var crack: f32 = smoothstep(0.467, 0.497, max(rim.x, rim.y) + 0.091 * (grain.y - 0.5));
    var tone: f32 = hashCell(vec2i(floor(field)));
    var face: f32 = 1.0 - 0.571 * crack;
    var sandstone: vec3f = mix(vec3f(0.511, 0.211, 0.073), vec3f(1.02, 0.581, 0.243), 0.36 * tone + 0.80 * vein.x);
    if (ornament > 0.5) {
        var unit: vec2f = fract(tex * vec2f(3.85, 3.85)) - vec2f(0.5);
        var spike: f32 = atan2(unit.y, unit.x+0.000001);
        var rose: f32 = length(unit) + 0.044 * cos(8.0 * spike);
        var detail: f32 = 0.34 * bell((rose - 0.26) * 44.0) + 0.44 * bell((rose - 0.40) * 35.0);
        var innerBead: f32 = 0.28 * bell(rose * 18.0);
        face = 1.34 - detail + innerBead - 0.12 * crack;
    }
    var damp: f32 = 1.0 - smoothstep(-0.017, 0.617, p.y + 0.48 * (vein.y - 0.5));
    var trim: f32 = smoothstep(0.53,0.79,0.39*grain.x+0.34*vein.y+0.41*grain.z);
    var lichen: f32 = smoothstep(0.39,0.71,vein.x+0.411*(grain.y-0.5));
    damp = sat(damp+0.371*trim*damp+0.137*lichen*bell(p.y*2.11));
    var moss: vec3f = mix(vec3f(0.019,0.057,0.023),vec3f(0.107,0.179,0.037),lichen);
    var base: vec3f = mix(sandstone,moss,damp);
    base *= 0.891+0.217*trim+0.129*grain.z;
    base *= face * (0.42 + 0.56 * vein.y + 0.52 * grain.z) * (0.56 + 0.82 * grain.y);
    var tRef: vec3f = vec3f(0.0, 1.0, 0.0);
    if (abs(n.y) > 0.8) { tRef = vec3f(1.0, 0.0, 0.0); }
    var tangent: vec3f = normalize(cross(n, tRef));
    var b: vec3f = cross(n, tangent);
    var rough: vec3f = normalize(n + 0.69 * (grain.y - 0.5) * tangent + 0.40 * (grain.x - 0.5) * b + 0.18 * (grain.z - 0.5) * vec3f(1.0));
    var sun: vec3f = sunshine();
    var incident: f32 = sat(dot(rough, sun));
    var entry: vec3f = p + sun * ((9.711 - p.y) / sun.y);
    var canopy: vec4f = mineral(entry.xz*0.51 + vec2f(0.137 * sin(phase()), 0.119 * cos(phase())));
    var shaft: f32 = smoothstep(-13.71, -9.971, entry.x);
    var cover: f32 = (1.0-smoothstep(-3.91,-0.31,entry.x))*(1.0-smoothstep(0.17,4.311,p.x));
    var openSky: f32 = mix(0.179,1.0,smoothstep(0.31,0.669,canopy.x+0.211*canopy.y));
    shaft = mix(0.391,1.0,shaft)*mix(0.891,openSky,cover);
    var interior: f32 = 1.0 - smoothstep(16.1, 19.9, p.z);
    var eaveY: f32 = fract(max(0.0,p.y)/3.211)*3.211;
    var arcade: f32 = smoothstep(14.91,16.371,p.z);
    var shade: f32 = 1.0-0.84*arcade*smoothstep(2.111,3.091,eaveY);
    var shadeSteps: f32 = smoothstep(4.071,5.971,abs(p.x))*(1.0-smoothstep(14.7,16.7,p.z));
    shade *= 1.0-0.917*shadeSteps*bell((fract(p.y/2.691)-0.927)*5.3);
    var bounce: f32 = 0.34 + 0.60 * sat(0.59 + n.y);
    var sky: vec3f = vec3f(0.257, 0.293, 0.359) * bounce;
    var c: vec3f = base * (sky + vec3f(0.431, 0.211, 0.079)) * (0.263 + 0.811 * interior);
    c += base * vec3f(7.493, 4.311, 2.143) * incident * shaft * (0.24 + 1.32 * uniforms.sunlight) * interior;
    c += vec3f(0.84, 0.38, 0.06) * pow(sat(dot(reflect(ray, rough), sun)), 28.0) * shaft;

    c *= shade*(0.673+0.657*trim);
    if (p.z>16.1 || (p.y<0.55 && p.z>4.5)) {
        var lace: vec2f = tex * 0.54 + vec2f(0.16 * sin(phase()), 0.18 * cos(phase()));
        var whirl: vec4f = mineral(0.68 * lace);
        var caustA: f32 = mineral(lace + 0.22 * whirl.xy).w;
        var caustB: f32 = mineral(lace * 1.45 - 0.18 * whirl.yx).w;
        var caustic: f32 = pow(sat(caustA * 0.65 + caustB * 0.55), 1.65) * (0.45 + 1.15 * whirl.x);
        var low: f32 = (1.0 - smoothstep(0.08, 0.55, p.y)) * smoothstep(4.5, 8.3, p.z);
        var reach: f32 = exp(-max(0.0, p.y) * 0.981);
        var aquaCaust: vec3f = vec3f(0.041, 1.131, 0.693) * (0.073 + 2.317 * caustic) * reach * (0.16 + 0.95 * uniforms.turquoise);
        c += aquaCaust * (pow(1.0-interior,1.71)*smoothstep(0.291,0.717,whirl.x+0.083*whirl.y)+low*interior*0.063);
        if (p.z>16.71) {
            var bay: f32 = bell((p.y-0.51)*0.931)*smoothstep(16.71,20.11,p.z);
            c += vec3f(0.009,0.161,0.101)*bay*(0.479+0.617*whirl.y+1.741*caustic)*uniforms.turquoise;
        }
    }
    if (p.x<-3.11 && p.z<14.7) {
        var stoneSun: f32 = bell((p.y-0.413*p.z+1.13)*0.317);
        var fold: f32 = smoothstep(0.391,0.671,grain.x+0.217*vein.z);
        c += sandstone*stoneSun*fold*(0.153+1.111*uniforms.sunlight)*shade*face*(1.0-damp);
    }
    return c;
}

fn skyHazeColor(dir: vec3f, sun: vec3f) -> vec3f {
    let hDir: vec2f = normalize(dir.xz + vec2f(0.00001, 0.0));
    let sDir: vec2f = normalize(sun.xz + vec2f(0.00001, 0.0));
    let align: f32 = sat(0.5 + 0.5 * dot(hDir, sDir));
    let warm: f32 = smoothstep(0.14, 0.86, align);
    let coolHaze: vec3f = vec3f(0.491, 0.813, 1.071);
    let warmHaze: vec3f = vec3f(1.193, 0.871, 0.579);
    return mix(coolHaze, warmHaze, warm) * (0.76 + 0.34 * uniforms.sunlight);
}

fn skyAt(ray: vec3f) -> vec3f {
    let sun: vec3f = sunshine();
    let wisps: f32 = fbm(ray.xy * vec2f(3.91, 11.17));
    let orig: vec3f = vec3f(0.173, 0.891, 1.51) * (0.631 + 0.491 * wisps) + vec3f(0.311, 0.331, 0.241) * pow(sat(dot(ray, sun)), 3.7);
    let viewW: f32 = sat(goldView());
    if (viewW <= 0.0) { return orig; }

    let d: vec3f = normalize(ray);
    let el: f32 = max(d.y, 0.0);
    let sunCos: f32 = sat(dot(d, sun));
    let sunScale: f32 = 0.68 + 0.44 * uniforms.sunlight;
    let haze: vec3f = skyHazeColor(d, sun);

    let midSky: vec3f = vec3f(0.168, 0.805, 1.395);
    let zenithSky: vec3f = vec3f(0.078, 0.455, 1.155);
    var sky: vec3f = mix(midSky, zenithSky, smoothstep(0.14, 0.88, el));
    let horzBand: f32 = 1.0 - smoothstep(0.0, 0.42, el);
    sky = mix(sky, haze, horzBand * 0.76);

    let tCloud: f32 = sqrt(196.0 * el * el + 29.0) - 14.0 * el;
    let shellUV: vec2f = d.xz * tCloud;
    let t: f32 = phase();
    let drift: vec2f = vec2f(0.065 * cos(t), 0.045 * sin(t));
    let warp: f32 = fbm(shellUV * 0.62 - drift * 0.6);
    let cUV: vec2f = turn(shellUV, 0.42) * vec2f(0.46, 1.38) + drift;
    let cirrusN: f32 = fbm(cUV + vec2f(0.42 * warp, -0.26 * warp));
    let cirrus: f32 = smoothstep(0.44, 0.82, cirrusN) * smoothstep(0.02, 0.22, el);
    let puffN: f32 = fbm(shellUV * 0.92 + vec2f(3.71, -2.13) - drift * 0.5 + vec2f(0.28 * warp));
    let puff: f32 = smoothstep(0.56, 0.84, puffN) * smoothstep(0.05, 0.30, el) * (1.0 - 0.35 * smoothstep(0.75, 0.98, el));

    let cloudLit: vec3f = mix(vec3f(1.18, 1.12, 1.04), vec3f(1.78, 1.32, 0.82), smoothstep(0.15, 0.85, sunCos)) * (0.78 + 0.34 * uniforms.sunlight);
    let cloudShade: vec3f = mix(vec3f(0.42, 0.55, 0.76), vec3f(0.76, 0.62, 0.56), smoothstep(0.20, 0.85, sunCos));
    let rim: f32 = smoothstep(0.48, 0.80, cirrusN + 0.22 * puffN);
    let cloudCol: vec3f = mix(cloudShade, cloudLit, 0.55 + 0.45 * rim);
    sky = mix(sky, cloudCol, sat(cirrus * 0.34 + puff * 0.36));

    let aboveH: f32 = smoothstep(-0.04, 0.14, d.y);
    let solar: vec3f = vec3f(0.36, 0.31, 0.20) * pow(sunCos, 3.6)
                     + vec3f(1.35, 0.88, 0.42) * pow(sunCos, 24.0)
                     + vec3f(2.40, 1.72, 0.92) * pow(sunCos, 220.0);
    sky += solar * aboveH * sunScale;

    if (d.y < 0.09) {
        let hz: vec2f = normalize(d.xz + vec2f(0.00001, 0.0));
        let h1: f32 = 0.024 + 0.013 * sin(hz.x * 3.11 + hz.y * 2.37) + 0.010 * cos(hz.x * 5.73 - hz.y * 4.19);
        let h2: f32 = 0.017 * fbm(hz * 2.83 + vec2f(4.21, -1.93));
        let ridgeH: f32 = max(0.008, h1 + h2);
        let hillMask: f32 = 1.0 - smoothstep(ridgeH - 0.007, ridgeH + 0.007, d.y);
        let sunSide: f32 = sat(0.5 + 0.5 * dot(hz, normalize(sun.xz + vec2f(0.00001, 0.0))));
        var hillCol: vec3f = mix(vec3f(0.46, 0.30, 0.21), vec3f(0.84, 0.53, 0.31), sunSide) * (0.72 + 0.42 * uniforms.sunlight);
        hillCol *= 0.86 + 0.28 * noise2(hz * 7.51 + vec2f(d.y * 18.0, 2.31));
        let hillHazed: vec3f = mix(hillCol, haze * 0.90, 0.44 + 0.24 * smoothstep(-0.04, ridgeH, d.y));
        let desertBelow: vec3f = vec3f(0.56, 0.37, 0.22) * (0.74 + 0.38 * uniforms.sunlight);
        let groundFinal: vec3f = mix(hillHazed, desertBelow, smoothstep(0.0, 0.16, -d.y));
        sky = mix(sky, groundFinal, hillMask);
    }

    return mix(orig, sky, viewW);
}

fn modStep(z: f32) -> f32 { return 24.0*fract(z/24.0); }
// Clip the finite stone wings before visiting individual treads. Carry
// the signed tread index forward so either direction crosses each riser
// once, including nearly parallel rays and the view from above.
fn stairwell(eye: vec3f, ray: vec3f, prior: vec4f) -> vec4f {
    var hit: vec4f = prior;
    var normal: vec3f = vec3f(0.0);
    var reach: f32 = hit.w;
    var bevel: f32 = 0.0;
    var side: f32 = polarity(ray.x);
    var forwardZ: f32 = polarity(ray.z);
    var vx: f32 = max(abs(ray.x),0.0000001);
    var vz: f32 = max(abs(ray.z),0.0000001);
    var offset: f32 = 3.211;
    if (side>0.0) { offset = -1.673; }
    var rearZ: f32 = -14.919;
    var frontZ: f32 = 21.117;
    var beginZ: f32 = (rearZ-eye.z)/vz;
    var endZ: f32 = (frontZ-eye.z)/vz;
    if (ray.z<0.0) {
        beginZ = (eye.z-frontZ)/vz;
        endZ = (eye.z-rearZ)/vz;
    }
    var spread: f32 = goldView();
    var hitTier: f32 = -1.0;
    var treadIndex: f32 = 0.0;
    var hitTop: f32 = 0.0;
    for (var wing: i32 = 0; wing<2; wing++) {
        var bank: f32 = side;
        if (wing==1) {
            if (abs(eye.x)<4.211 || side*eye.x>0.0) { break; }
            bank = -side;
        }
        var phaseZ: f32 = 3.211;
        if (bank>0.0) { phaseZ = -1.673; }
        for (var i: i32 = 0; i<4; i++) {
            var id: f32 = f32(i);
            if (wing==1) { id = 3.0-id; }
            var front: f32 = 4.211+1.191*id;
            var enter: f32 = (front-bank*eye.x)/vx;
            if (wing==1) { enter = (bank*eye.x-front-1.191)/vx; }
            var t: f32 = max(0.0001,max(enter,beginZ));
            var stopT: f32 = min(min(reach,enter+1.191/vx),endZ);
            if (t>=stopT) { continue; }
            var ht: f32 = 2.691*id;
            var roof: f32 = ht+0.379+0.211*12.0;
            var deck: bool = id>2.5;
            if (deck) { roof = 9.471; }
            if (eye.y+min(t*ray.y,stopT*ray.y)>roof) { continue; }
            var atZ: f32 = (eye.z+t*ray.z+phaseZ)/0.407;
            var index: f32 = floor(atZ);
            if (ray.z<0.0) { index = ceil(atZ)-1.0; }
            for (var j: i32 = 0; j<90; j++) {
                if (t>=stopT) { break; }
                var unit: f32 = modStep(index+12.0*id);
                var stepN: f32 = min(unit,24.0-unit);
                var y: f32 = ht+0.379+0.211*stepN;
                var next: f32 = stopT;
                if (deck) {
                    y = roof;
                } else if (abs(ray.z)>0.0000001) {
                    if (ray.z>0.0) { next = min(stopT,((index+1.0)*0.407-phaseZ-eye.z)/vz); }
                    if (ray.z<0.0) { next = min(stopT,(eye.z+phaseZ-index*0.407)/vz); }
                }
                var top: f32 = (eye.y-y)/max(-ray.y,0.0000001);
                var n: vec3f = vec3f(-side,0.0,0.0);
                if (j!=0 || beginZ>enter) { n = vec3f(0.0,0.0,-forwardZ); }
                var d: f32 = t;
                if (eye.y+t*ray.y>y) {
                    if (ray.y<0.0 && top>=t && top<next) {
                        d = top;
                        n = vec3f(0.0,1.0,0.0);
                    } else {
                        t = next+0.000031*(1.0-spread);
                        index += forwardZ;
                        continue;
                    }
                }
                normal = n;
                reach = d;
                hitTier = id;
                treadIndex = index;
                hitTop = y;
                offset = phaseZ;
                var at: vec3f = eye+d*ray;
                var corner: f32 = abs(y-at.y);
                if (n.y>0.5) {
                    var lip: f32 = abs(abs(at.x)-front);
                    var edge: f32 = abs(at.z+offset-index*0.407);
                    var other: f32 = min(abs(1.191-lip),abs((index+1.0)*0.407-offset-at.z));
                    corner = min(edge,lip);
                    if (deck) {
                        other = min(abs(1.191-lip),min(at.z-rearZ,frontZ-at.z));
                        corner = lip;
                    }
                    corner = mix(corner,min(corner,other),spread);
                }
                bevel = 1.0-smoothstep(0.002,0.021,corner);
                break;
            }
        }
    }
    // Broad landing descending from the viewer's left.
    for (var j: i32 = 0; j<6; j++) {
        var k: f32 = f32(j);
        var hi: vec3f = vec3f(-3.211+k*0.791,1.047-0.199*k,4.571-0.11*k-0.527*max(0.0,k-1.0));
        var lo: vec3f = vec3f(-4.271,-0.291,1.311);
        var inv: vec3f = reciprocal(ray);
        var a: vec3f = (lo-eye)*inv;
        var b: vec3f = (hi-eye)*inv;
        var nearP: vec3f = min(a,b);
        var farP: vec3f = max(a,b);
        var d: f32 = max(max(nearP.x,nearP.y),nearP.z);
        if (d<=0.0 || d>=reach || d>min(min(farP.x,farP.y),farP.z)) { continue; }
        reach = d;
        hitTier = -1.0;
        normal = vec3f(0.0,-polarity(ray.y),0.0);
        if (d==nearP.x) { normal = vec3f(-polarity(ray.x),0.0,0.0); }
        if (d==nearP.z) { normal = vec3f(0.0,0.0,-forwardZ); }
        var q: vec3f = eye+ray*d;
        bevel = (1.0-smoothstep(0.003,0.037,hi.x-q.x))*(1.0-smoothstep(0.003,0.027,hi.y-q.y));
    }
    if (reach>=hit.w) { return hit; }
    var p: vec3f = eye+reach*ray;
    var uv: vec2f = p.zy;
    if (normal.y>0.5) { uv = p.zx; }
    if (abs(normal.z)>0.5) { uv = p.xy; }
    var grit: vec4f = mineral(uv*3.71);
    var micro: vec3f = vec3f(grit.x-0.5,grit.z-0.5,grit.y-0.5);
    var chamfer: vec3f = normalize(normal+0.427*bevel*(vec3f(0.271,0.511,-0.497)+micro));
    var c: vec3f = limestone(p,chamfer,ray,uv,0.0);
    var moss: f32 = smoothstep(0.47,0.69,grit.y+0.381*(grit.z-0.5));
    c *= 1.0-0.327*moss;
    if (abs(p.x)>4.18 && abs(normal.x)>0.1) {
        var level: f32 = floor((abs(p.x)-4.189)/1.191);
        var lip: f32 = smoothstep(0.0,0.119,fract((abs(p.x)-4.191)/1.191));
        var band: f32 = fract((p.y-0.379)/2.691);
        var niche: f32 = fract((p.z+3.21)/2.441)-0.5;
        var crown: f32 = length(vec2f(niche,max(0.0,band-0.47)));
        crown += 0.037*abs(cos(8.0*atan2(max(0.0,band-0.47),abs(niche)+0.00001)))*smoothstep(0.43,0.571,band);
        var arch: f32 = smoothstep(0.407,0.411,crown);
        var post: f32 = bell((abs(niche)-0.339)*63.0);
        var inset: f32 = 0.51+0.49*smoothstep(0.047,0.217,band);
        var surround: f32 = bell((crown-0.361)*51.7)+0.67*bell((crown-0.423)*83.1);
        var rib: f32 = bell((band-0.061)*131.0)+0.47*bell((band-0.941)*193.0);
        var shadow: f32 = bell((crown-0.329)*31.1)*smoothstep(0.293,0.79,band);
        var framing: f32 = smoothstep(0.13,0.27,band)*(1.0-smoothstep(0.87,0.97,band));
        var treatment: f32 = 0.86+0.14*lip+1.31*rib;
        treatment += framing*(0.41*arch+0.137*post+0.831*surround-0.57*shadow-0.33);
        c *= mix(1.0,treatment*inset,0.611+0.39*smoothstep(0.0,1.0,level));
    }
    var unshadowed: vec3f = c;
    if ((hitTier<0.0 || spread<1.0) && p.z<=4.471 && normal.y>0.5 && p.x<0.8) {
        var j: f32 = round((1.047-p.y)/0.199)-1.0;
        if (j<0.0) {
            var radial: f32 = length(p.xz-vec2f(-3.917,3.127));
            c *= 0.211+0.791*smoothstep(0.369,0.541,radial);
        }
        if (j>=0.0 && j<4.0) {
            var shadow: f32 = 0.0;
            for (var i: i32 = 0; i<20; i++) {
                var bead: vec4f = textureLoad(rigTex,vec2i(20*i32(j)+i,18),0);
                var shift: vec2f = vec2f(0.877,0.421)*bead.w;
                var d: vec2f = p.xz-bead.xz-shift;
                shadow = max(shadow,exp(-dot(d,d)*0.819/(bead.w*bead.w)));
            }
            var ao: f32 = smoothstep(0.0,0.111,p.x-(-3.211+j*0.791));
            var spill: f32 = smoothstep(0.47,0.69,grit.x+0.217*grit.z);
            var shaft: f32 = smoothstep(-0.371,0.271,p.z+0.717*p.x-1.471+0.039*grit.y);
            var sheen: f32 = pow(sat(0.79+0.277*grit.z-0.117*grit.x),21.3);
            c *= (0.21+0.791*ao)*(0.139+0.861*shaft+0.207*spill)*(1.0-0.907*shadow);
            c += vec3f(3.73,2.691,1.731)*sheen*(0.27+spill)*shaft*uniforms.sunlight;
            if (j==0.0) {
                var d: f32 = min(length(p.xz-vec2f(-2.937,2.903)),length(p.xz-vec2f(-2.577,2.811)));
                c *= 0.371+0.629*smoothstep(0.051,0.191,d);
                var spotA: vec2f = p.xz-vec2f(-2.92,2.823);
                var spotB: vec2f = p.xz-vec2f(-2.561,2.711);
                var a: f32 = length(spotA*vec2f(2.131,0.719));
                var b: f32 = length(spotB*vec2f(2.131,0.719));
                var spark: f32 = 0.891+0.117*sin(13.0*phase());
                var shine: f32 = bell(min(a,b)*4.83)*spark;
                c += vec3f(1.711,0.611,0.091)*shine*(0.37+1.97*sq(grit.z));
                c += vec3f(0.371,0.143,0.019)*bell(d*3.87)*spark;
                c *= 0.073+0.927*smoothstep(0.037,0.147,d);
            }
        }
    }
    if (hitTier>=0.0) { c = mix(c,unshadowed,spread); }
    if (p.x>4.19 && normal.y<0.31) {
        var z: f32 = floor((p.z+offset)/0.407);
        if (hitTier>=0.0) { z = mix(z,treadIndex,spread); }
        var top: f32 = 0.379+0.211*min(modStep(z),24.0-modStep(z));
        c *= 1.0-0.637*bell((p.y-top+0.151)*11.9);
    }
    if (abs(p.x)>4.191) {
        var z: f32 = floor((p.z+offset)/0.407);
        if (hitTier>=0.0) { z = mix(z,treadIndex,spread); }
        var level: f32 = floor((abs(p.x)-4.189)/1.191);
        var index: f32 = z+level*12.0;
        var top: f32 = 0.379+2.691*level+0.211*min(modStep(index),24.0-modStep(index));
        if (hitTier>=0.0) {
            level = mix(level,hitTier,spread);
            top = mix(top,hitTop,spread);
        }
        var drop: f32 = bell((top-p.y-0.141)*6.91);
        var lip: f32 = bell((top-p.y-0.027)*37.71);
        var flight: f32 = smoothstep(0.193,0.731,(p.y-2.691*level)*0.417);
        var light: f32 = smoothstep(0.211,0.623,grit.y+0.17*grit.x);
        c *= 1.0-0.52*drop+0.51*lip;
        c += vec3f(1.917,1.281,0.57)*(0.171+0.83*light)*uniforms.sunlight*flight*(0.179+0.931*lip+0.731*normal.y);
    }
    if (hitTier>2.5 && normal.y>0.5) {
        // Narrow sandstone paving, a double fillet at the inner rim and
        // weathered quatrefoils along the top walk.
        var inset: f32 = abs(p.x)-7.784;
        var border: f32 = min(inset,1.191-inset);
        var fillet: f32 = bell((border-0.087)*131.0)+0.57*bell((border-0.137)*83.0);
        var bay: f32 = fract((p.z+offset)/1.221)-0.5;
        var tile: vec2f = vec2f(inset-0.5955,bay*1.221);
        var petal: f32 = length(abs(tile)-vec2f(0.119))-0.131;
        var motif: f32 = bell(petal*69.0)+0.77*bell((length(tile)-0.317)*97.1);
        var joint: f32 = smoothstep(0.479,0.499,abs(bay));
        var stain: f32 = smoothstep(0.211,0.817,grit.x+0.341*grit.z);
        var ochre: vec3f = vec3f(0.411,0.163,0.031)*(0.37+0.83*stain);
        c = mix(c,c*(0.857-0.37*joint-0.311*motif)+ochre*(fillet+0.417*motif),spread);
    }
    if (normal.y<0.5) { c *= 0.681; }
    return vec4f(c*(1.0+0.713*bevel),reach);
}

fn drum(p: vec3f) -> f32 {
    var y: f32 = p.y-1.031;
    var h: f32 = fract(y/2.117)*2.117;
    var angle: f32 = atan2(p.z,p.x+0.000001);
    var flute: f32 = 0.5+0.5*cos(14.0*angle+0.73*h);
    var skirt: f32 = 1.0-smoothstep(0.117,0.339,h);
    var crown: f32 = smoothstep(1.44,1.971,h);
    var lotus: f32 = bell((h-1.81+0.137*flute)*7.91);
    var radius: f32 = 0.207+0.021*flute+0.103*skirt+0.087*crown+0.063*lotus;
    radius += 0.033*bell((h-0.411)*47.3)+0.039*bell((h-1.441)*33.7);
    var stone: f32 = length(p.xz)-radius;
    var stepR: f32 = max(abs(p.x),abs(p.z));
    var plate: f32 = min(abs(h-0.097)-0.093,abs(h-2.031)-0.091);
    return min(stone,max(stepR-0.357,plate));
}

fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var motion: f32 = goldView();

    var q: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.00001,abs(ray.z))));
    var cell: vec2i = clamp(vec2i(floor((q+vec2f(1.0))*vec2f(40.0,32.0))),vec2i(0),vec2i(79,63));
    if (eye.y<0.001) { cell.y += 64; }
    for (var g: i32 = 0; g<3; g++) {
        var words: vec4f = textureLoad(tilesTex,cell+vec2i(80*g,0),0);
        if (dot(vec4f(1.0),words)<0.5) { continue; }
        for (var lane: i32 = 0; lane < 4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j < 20; j++) {
                if (bits==0u) { break; }
                var i: i32 = 80*g+20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var rel: vec3f = eye-textureLoad(poseTex,vec2i(0,i),0).xyz;
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                var extent: vec3f = vec3f(u.w,v.w,w.w);
                var invLocal: vec3f = reciprocal(d);
                var m: vec3f = -o*invLocal;
                var r: vec3f = abs(invLocal)*extent;
                var a: vec3f = m-r;
                var b: vec3f = m+r;
                var nearT: f32 = max(a.x,max(a.y,a.z));
                var farT: f32 = min(b.x,min(b.y,b.z));
                if (nearT<=0.0 && motion<=0.0) { continue; }
                if (max(0.0,nearT) < min(farT,best.x)) {
                    if (i==192 || i==225) {
                        var depth: f32 = max(0.0,nearT);
                        var anchor: f32 = textureLoad(poseTex,vec2i(0,i),0).y;
                        // The camera may lie in the air between the column and its box.
                        var sense: f32 = 1.0;
                        if (nearT<=0.0 && drum(o+vec3f(0.0,anchor,0.0))<0.0) { sense = -1.0; }
                        for (var stepIndex: i32 = 0; stepIndex<160; stepIndex++) {
                            if (stepIndex>=27+i32(133.0*motion)) { break; }
                            var local: vec3f = o+depth*d;
                            var gap: f32 = sense*drum(local+vec3f(0.0,anchor,0.0));
                            if (gap<0.0019) {
                                best = vec3f(max(0.00001,depth),f32(i),farT-depth);
                                break;
                            }
                            depth += gap*0.579;
                            if (depth>min(farT,best.x)) {
                                if (sense<0.0 && farT<best.x) { best = vec3f(farT,f32(i),0.0); }
                                break;
                            }
                        }
                    } else {
                        var faceT: f32 = nearT;
                        if (faceT<=0.0) { faceT = farT; }
                        if (faceT<best.x) { best = vec3f(faceT,f32(i),farT-nearT); }
                    }
                }
            }
        }
    }
    return best;
}

fn eaves(eye: vec3f, ray: vec3f, prior: vec4f) -> vec4f {
    var hit: vec3f = trace(eye,ray,prior.w);
    if (hit.y<0.0) { return prior; }
    var p: vec3f = eye+ray*hit.x;

    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var rel: vec3f = p-origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    var size: vec3f = vec3f(u.w,v.w,w.w);
    var st: vec3f = q/size;
    var key: f32 = origin.w;

    var edge: vec3f = size-abs(q);
    var normal: vec3f = u.xyz*polarity(q.x);
    if (edge.y < edge.x) { normal = v.xyz*polarity(q.y); }
    if (edge.z < min(edge.x,edge.y)) { normal = w.xyz*polarity(q.z); }

    var tex: vec2f = p.xy;
    if (edge.x<min(edge.y,edge.z)) { tex = p.zy; }
    if (edge.y<min(edge.x,edge.z)) { tex = p.xz; }
    var seam: f32 = 0.0;
    var endFace: f32 = 0.0;
    var fret: f32 = 0.0;
    var rebate: f32 = 0.0;
    var raised: f32 = 0.0;
    if (i==192 || i==225) {
        var local: vec3f = vec3f(q.x,p.y,q.z);
        var s: vec2f = vec2f(0.002,-0.002);
        var grad: vec3f = s.xyy*drum(local+s.xyy)+s.yyx*drum(local+s.yyx)+s.yxy*drum(local+s.yxy)+s.xxx*drum(local+s.xxx);
        normal = normalize(u.xyz*grad.x+v.xyz*grad.y+w.xyz*grad.z+vec3f(0.0,0.0,0.0000001));
        tex = vec2f(atan2(q.z,q.x+0.000001)*0.397,p.y);
        var y: f32 = p.y-1.031;
        var h: f32 = fract(y/2.117)*2.117;
        var az: f32 = atan2(q.z,q.x+0.00001);
        var ridge: f32 = 0.5+0.5*cos(13.0*az+1.37*sin(3.17*h));
        var flute: f32 = smoothstep(0.239,0.37,h)*(1.0-smoothstep(1.389,1.531,h));
        var petal: f32 = bell((h-1.77+0.117*ridge)*10.11);
        rebate = flute*ridge*0.391+0.391*petal;
        raised = bell((h-1.53)*61.1)+bell((h-1.47)*41.7)+bell((h-0.171)*37.3);
        fret = sin(14.0*az)*flute+2.0*petal;
        var motion: f32 = goldView();
        if (motion>0.0) {
            // Continue the carved band across its angular texture cut.
            seam = 0.5*motion*smoothstep(2.671,3.14159265,abs(az));
            endFace = motion*(1.0-smoothstep(0.0001,0.0019,edge.y));
            raised *= 1.0-endFace;
            rebate *= 1.0-endFace;
            fret *= 1.0-endFace;
        }
    } else {
        var curb: f32 = max(abs(st.x),abs(st.z));
        var nearEdge: f32 = 1.0-smoothstep(0.013,0.031,min(edge.y,max(edge.x,edge.z)));
        var trim: f32 = min(1.0,abs(st.y));
        var bead: f32 = bell((trim-0.713)*9.11);
        var k: f32 = tex.x*5.43+0.113;
        var leaf: f32 = abs(fract(k)-0.5);
        var profile: f32 = 0.617+0.279*cos(leaf*6.283);
        fret = (0.27+0.69*trim)*cos(6.283*k);
        rebate = bell((st.y+profile)*12.1)*0.811;
        raised = bead+0.391*nearEdge*curb;
    }
    var carved: vec3f = normalize(normal+vec3f(0.317*fret,-0.491*rebate+0.373*raised,0.057*fret));
    var c: vec3f = limestone(p,carved,ray,tex,1.0);
    if (seam>0.0 || endFace>0.0) {
        var across: vec2f = tex-vec2f(polarity(tex.x)*6.28318530718*0.397,0.0);
        var face: vec3f = carved;
        var weight: f32 = seam;
        if (endFace>0.0) {
            face = v.xyz*polarity(q.y);
            across = q.xz;
            weight = endFace;
            normal = mix(normal,face,endFace);
        }
        c = mix(c,limestone(p,face,ray,across,1.0),weight);
    }
    var trim: f32 = smoothstep(0.81,0.951,max(abs(st.x*st.z),max(abs(st.y*st.z),abs(st.x*st.y))));
    c *= (0.717+0.831*trim+0.731*raised)*(0.943+0.117*normal.y)*(1.0-0.619*rebate);
    if (key==3.0) { c *= 1.291; }
    if (key==4.0) {
        c = limestone(p,normal,ray,tex,0.0);
        var base: f32 = length(p.xz-vec2f(2.155,4.931));
        c *= 0.459+0.541*smoothstep(0.311,0.537,base);
        c *= 0.681+0.831*bell((q.y-0.439)*44.1)-0.51*bell((q.y-0.397)*27.1);
    }
    return vec4f(c,hit.x);
}

// Use the endpoints and the conical tangent surface of a swept ball.
// All distances here are relative to the first centre's projection.
fn branchHit(a: vec4f, b: vec4f, ray: vec3f, clipT: f32) -> vec2f {
    var axis: vec3f = b.xyz-a.xyz;
    var dz: f32 = dot(ray,axis);
    var at: f32 = dot(ray,a.xyz);
    var delta: vec3f = a.xyz-ray*at;
    var across: vec3f = axis-ray*dz;
    var dr: f32 = b.w-a.w;
    var ca: f32 = dot(across,across)-dr*dr;
    var cb: f32 = a.w*dr-dot(delta,across);
    var ha: f32 = a.w*a.w-dot(delta,delta);
    var hb: f32 = b.w*b.w-dot(delta+across,delta+across);
    var firstHit: vec2f = vec2f(1000.0,0.0);
    var lastHit: vec2f = vec2f(-1000.0,0.0);
    if (ha>=0.0) {
        firstHit.x = -sqrt(ha);
        lastHit.x = -firstHit.x;
    }
    if (hb>=0.0) {
        var radius: f32 = sqrt(hb);
        if (dz-radius<firstHit.x) { firstHit = vec2f(dz-radius,1.0); }
        if (dz+radius>lastHit.x) { lastHit = vec2f(dz+radius,1.0); }
    }
    var len: f32 = ca+dz*dz;
    var disc: f32 = cb*cb+ca*ha;
    if (len>0.0000001 && disc>=0.0) {
        // Use the product of the roots to avoid cancellation near a generator.
        var q: f32 = cb*dz+polarity(cb*dz)*sqrt(len*disc);
        var roots: vec2f = vec2f(q/(polarity(ca)*max(abs(ca),0.000000001)),
                          -(len*ha+cb*cb)/(polarity(q)*max(abs(q),0.00000000001)));
        for (var j: i32 = 0; j<2; j++) {
            var depth: f32 = roots[j];
            var u: f32 = (cb+dz*depth)/len;
            if (u<=0.0 || u>=1.0) { continue; }
            if (depth<firstHit.x) { firstHit = vec2f(depth,u); }
            if (depth>lastHit.x) { lastHit = vec2f(depth,u); }
        }
    }
    firstHit.x += at;
    lastHit.x += at;
    if (lastHit.x<=clipT) { return vec2f(1000.0,0.0); }
    if (firstHit.x<=clipT) { return lastHit; }
    return firstHit;
}

fn rigging(ray: vec3f, bg: vec4f, mirror: i32, clipT: f32) -> vec4f {
    var q: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.00001,abs(ray.z))));
    var cell: vec2i = clamp(vec2i(floor((q+vec2f(1.0))*vec2f(28.0,23.0))),vec2i(0),vec2i(55,45));
    var moving: bool = rigChanged();
    var motion: f32 = 0.0;
    if (moving) {
        motion = goldView();
        var facing: vec3f = ray;
        var mag: vec3f = abs(ray);
        var face: i32 = 0;
        if (mag.x>mag.z && mag.x>=mag.y) {
            facing = ray.zyx;
            face = 2;
        } else if (mag.y>mag.z) {
            facing = ray.xzy;
            face = 4;
        }
        if (facing.z<0.0) { face++; }
        var size: vec2f = vec2f(18.0,23.0);
        var uv: vec2f = (0.5*facing.xy/abs(facing.z)+vec2f(0.5))*size;
        cell = vec2i(clamp(floor(uv),vec2f(0.0),size-vec2f(1.0)))+vec2i(18*(face%3),23*(face/3));
    }
    var nearest: f32 = bg.a+clipT;
    var eye: vec3f = camera();
    if (mirror>0) { eye.y = -eye.y; cell.y += 46; }
    var normal: vec3f = vec3f(0.0,1.0,0.0);
    var point: vec3f = vec3f(0.0);
    var seed: f32 = 0.0;
    var kind: i32 = -1;
    var floret: vec4f = vec4f(0.0);
    var leafLight: f32 = 0.0;
    var axisX: vec3f = vec3f(ray.z,0.0,-ray.x);
    if (dot(axisX,axisX)<0.0000001) { axisX = vec3f(1.0,0.0,0.0); }
    axisX = normalize(axisX);
    var axisY: vec3f = cross(ray,axisX);
    // At the poles the horizon frame spins about the optical axis.
    // Carry the same floret relief onto a tangent frame fixed to world X.
    var pole: f32 = motion*smoothstep(0.69,0.94,abs(ray.y));
    var polarX: vec3f = axisX;
    var polarY: vec3f = axisY;
    if (pole>0.0) {
        polarX = normalize(vec3f(1.0,0.0,0.0)-ray*ray.x);
        polarY = cross(ray,polarX);
    }
    var groups: u32 = u32(textureLoad(groupsTex,cell,0).x);
    for (var groupIndex: i32 = 0; groupIndex<21; groupIndex++) {
        if (groups==0u) { break; }
        var i: i32 = i32(bitcast<u32>(f32(groups & (~groups+1u)))>>23u)-127;
        groups = groups & (groups-1u);
        var words: vec4f = textureLoad(binsTex,cell+vec2i(56*i,0),0);
        for (var lane: i32 = 0; lane < 4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j < 20; j++) {
                if (bits == 0u) { break; }
                var k: i32 = 20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var a: vec4f = textureLoad(rigTex,vec2i(k,2*i),0);
                var b: vec4f = textureLoad(rigTex,vec2i(k,2*i+1),0);
                a -= vec4f(eye,0.0);
                b -= vec4f(eye,0.0);
                var tip: f32 = b.w;
                if (i<8) {
                    var f: f32 = 0.147;
                    if (i==1) { f = 0.317; }
                    var centre: vec4f = 0.5*(a+b);
                    a = mix(centre,a,f);
                    b = mix(centre,b,f);
                }

                var axis: vec3f = b.xyz-a.xyz;
                var proj: vec3f = axis-ray*dot(ray,axis);
                var s: f32 = sat(-dot(proj,a.xyz)/max(0.000001,dot(proj,proj)));
                var c: vec3f = a.xyz+s*axis;
                var d: f32 = dot(ray,c);
                var w: f32 = mix(a.w,tip,s);
                if (i>=2 && i<8) { w *= 1.0-0.217*sq(2.0*s-1.0); }
                var delta: vec3f = ray*d-c;
                var h: f32 = w*w-dot(delta,delta);
                var visible: bool = h>0.0 && d-w<nearest && d>0.1;
                var surface: f32 = d-sqrt(max(0.0,h));
                if (moving && i>=10 && i<18 && (k<=1 || (k-2)%13==0 || (k-2)%13==2)) {
                    // The nearest projected point alone cannot distinguish
                    // the caps of a branch seen along its length.
                    var bound: f32 = max(a.w,b.w)+0.0011;
                    if (dot(delta,delta)>bound*bound) { continue; }
                    var stem: vec2f = branchHit(a,b,ray,clipT);
                    if (stem.x>=nearest) { continue; }
                    var amount: f32 = motion;
                    if (!visible || surface<=clipT) { amount = 1.0; }
                    surface = mix(surface,stem.x,amount);
                    s = mix(s,stem.y,amount);
                    c = a.xyz+s*axis;
                    w = mix(a.w,b.w,s);
                    visible = true;
                } else if (moving) {
                    visible = h>0.0 && d-w<nearest && d+w>clipT;
                }
                if (visible) {
                    var identity: f32 = hashCell(vec2i(vec2f(f32(i),f32(k))));
                    var relief: vec4f = vec4f(0.0);
                    var flesh: f32 = 0.0;
                    var hit: f32 = surface;
                    if (i<10 || i>=18) {
                        var uv: vec2f = vec2f(dot(delta,axisX),dot(delta,axisY))/max(w,0.00001);
                        var turnA: f32 = identity*6.28;
                        if (i==8) { uv.y *= 1.77; }
                        if (i==9 && k>=2) {
                            var shard: vec2f = turn(uv,0.931*(identity-0.5));
                            uv = vec2f(shard.x,shard.y*3.173);
                        }
                        var local: vec2f = turn(uv,turnA);
                        var variant: f32 = min(8.0,floor(identity*9.0));
                        relief = vec4f(-1.0,0.0,0.0,0.0);
                        if (dot(uv,uv)<=1.0 && pole<1.0) { relief = petal(local,variant); }
                        if (pole>0.0) {
                            var top: vec2f = vec2f(dot(delta,polarX),dot(delta,polarY))/max(w,0.00001);
                            if (i==9 && k>=2) {
                                var shard: vec2f = turn(top,0.931*(identity-0.5));
                                top = vec2f(shard.x,shard.y*2.311);
                            }
                            var upper: vec4f = vec4f(-1.0,0.0,0.0,0.0);
                            if (dot(top,top)<=1.0) { upper = petal(turn(top,turnA),variant); }
                            relief = mix(relief,upper,pole);
                        }
                        if (relief.x<0.0) { continue; }
                        hit = d-w*min(1.0,relief.x);
                        if (i==8 || (i==9 && k>=2)) { hit = mix(d,hit,0.417); }
                        if (moving && hit<=clipT) { hit = 2.0*d-hit; }
                    } else if (k>1 && (k-2)%13>0 && (k-2)%13!=2) {
                        var leafy: vec3f = eye+ray*hit;
                        var leaf: vec2f = canopyLeaf(leafy,identity);
                        if (leaf.x<0.0) { continue; }
                        flesh = leaf.y;
                        var offset: f32 = w*(0.13-0.27*leaf.x);
                        if (moving && dot(ray,ray*hit-c)>0.0) {
                            offset = mix(offset,-min(offset,max(0.0,(hit-clipT)*0.5)),motion);
                        }
                        hit += offset;
                    }
                    if (hit < nearest && hit>clipT) {
                        nearest = hit;
                        normal = normalize(ray*hit-c+vec3f(0.0,0.000001,0.0));
                        if (moving && dot(normal,ray)>0.0) { normal = mix(normal,-normal,motion); }
                        point = eye+ray*hit;
                        seed = identity;
                        floret = relief;
                        if (i==9 && k==0) { seed = 0.17; }
                        if (i==9 && k==1) { seed = 0.97; }
                        leafLight = flesh;
                        kind = i;
                        if (i>=18) { kind = 2; }
                        if (i>=10 && i<18 && (k<=1 || (k-2)%13==0 || (k-2)%13==2)) { kind = 20; }
                    }
                }
            }
        }
    }
    if (kind<0) { return bg; }
    if (kind<10) { return vec4f(garland(point,normal,seed,kind,floret),nearest-clipT); }
    var grain: vec4f = mineral(point.xy*8.0+point.z*vec2f(0.47,3.711));
    var wrap: f32 = sat(0.5+0.5*dot(normal,sunshine()));
    var glow: f32 = smoothstep(0.19,0.79,normal.y+0.317*grain.y);
    var tint: vec3f = vec3f(0.431,0.279,0.091);
    if (kind==20) {
        tint *= (0.191+grain.x)*vec3f(0.691,0.541,0.411);
        tint *= 0.67+0.59*cos(67.13*point.x+31.7*point.z+2.71*grain.x+3.11*sin(point.y*2.73));
    } else {
        tint = mix(vec3f(0.019,0.051,0.003),vec3f(0.117,0.253,0.017),sat(0.719*seed+grain.x-0.371));
        tint *= (0.477+glow*1.337)*(0.319+grain.y*grain.y*3.51);
        tint *= 0.871+0.489*leafLight;
        tint += vec3f(0.139,0.129,0.017)*sq(glow)*leafLight;
    }
    var c: vec3f = tint*(0.371+3.211*wrap*wrap+1.171*glow);
    return vec4f(c,nearest-clipT);
}

// Recessed courts and cusped sandstone openings. A column has a flared foot,
// incised shaft, bell capital and springing, repeated on deeper galleries.

fn pierRadius(y: f32) -> f32 {
    var radius: f32 = 0.127+0.017*cos(y*2.731);
    radius += 0.071*(1.0-smoothstep(0.47,0.611,y));
    radius += 0.093*(1.0-smoothstep(0.113,0.211,y));
    radius += 0.097*smoothstep(1.371,1.717,y);
    radius += 0.039*bell((y-0.51)*44.1)+0.057*bell((y-1.651)*29.11);
    return radius;
}
fn opening(q: vec2f) -> f32 {
    var x: f32 = abs(q.x);
    var y: f32 = q.y;
    var col: f32 = 1.263-x-pierRadius(y);
    var rise: f32 = max(y-1.891,0.0);
    if (rise<=0.0) { return col; }
    var a: f32 = atan2(rise,x+0.000001);
    var crown: f32 = 1.027-0.103*abs(cos(9.0*a))+0.037*bell((a-1.571)*14.3);
    return min(col,crown-length(vec2f(x,rise)));
}

// A pierced sandstone screen between the pilasters. Test the front
// and rear of each angled aperture to preserve the thickness of the cut.
fn aperture(q: vec2f) -> f32 {
    var a: vec2f = abs(fract(q)-vec2f(0.5));
    var diamond: f32 = a.x+a.y-0.371;
    var circle: f32 = abs(length(a)-0.263)-0.041;
    var petal: f32 = abs(length(a-vec2f(0.211))-0.153)-0.047;
    return min(diamond,max(circle,petal));
}

fn fretwork(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    var t: f32 = (16.317-eye.z)*polarity(ray.z)/max(abs(ray.z),0.00001);
    if (t<=0.0 || t>=hit.w) { return hit; }
    var p: vec3f = eye+ray*t;
    if (abs(p.x)>3.97 || p.y<3.311 || p.y>10.141) { return hit; }
    var tier: f32 = floor((p.y-0.131)/3.211);
    var h: f32 = p.y-3.211*tier;
    if (h<0.131 || h>0.493) { return hit; }
    var scale: vec2f = vec2f(3.839,5.649);
    var x: vec2f = vec2f(p.x,h-0.127)*scale;
    var f: f32 = aperture(x);
    var g: f32 = aperture(x+ray.xy*scale*0.059/max(ray.z,0.001));
    if (f<0.0 && g<0.0) { return hit; }
    var n: vec3f = normalize(vec3f(0.517*cos(6.283*x.x),0.611*sin(6.283*x.y),-1.0));
    var c: vec3f = limestone(p,n,ray,p.xy,1.0);
    c *= (0.417+0.681*smoothstep(-0.03,0.019,f))*(0.639+1.137*bell((f-0.041)*29.7));
    return vec4f(c,t);
}

fn court(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    var depth: f32 = limit;
    var c: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<5; i++) {
        var k: f32 = f32(i);
        var z: f32 = 16.731+2.141*k;
        var t: f32 = (z-eye.z)/max(0.00001,ray.z);
        if (t>=limit) { break; }
        if (t<0.0) { continue; }
        var p: vec3f = eye+ray*t;
        var width: f32 = 3.911;
        if (i>=1) { width = 9.311; }
        var merlon: f32 = 0.231*sqrt(max(0.0,1.0-sq((fract(p.x*1.617)-0.5)*2.211)));
        if (abs(p.x)>width || p.y>9.711+(0.317+merlon)*smoothstep(0.0,1.0,k)) { continue; }
        var ly: f32 = max(0.0,p.y);
        var tier: f32 = min(2.0,floor(ly/3.211));
        var y: f32 = ly-tier*3.211;
        var col: f32 = clamp(floor(p.x/2.526+0.5),-1.0,1.0);
        if (i>=1) { col = floor(p.x/2.526+0.5); }
        var q: vec2f = vec2f(p.x-col*2.526,y);
        var arch: f32 = opening(q);
        var n: vec3f = vec3f(0.0,0.0,-1.0);
        var carved: f32 = 0.0;
        var wing: bool = abs(p.x)>3.91 && i>=1;
        if (wing) {
            q = vec2f(q.x*1.417,y-0.31);
            arch = opening(q);
            if (y<0.291) { arch = -0.37; }
        } else if (i>=2 && tier==2.0) { arch = -0.51; }
        if (i==4) { arch = -0.51; }
        if (arch>0.0) {
            var walk: vec2f = ray.xy;
            var stretch: vec2f = vec2f(1.0);
            if (wing) { stretch.x = 1.417; }
            walk *= stretch;
            var farP: vec2f = q+walk*(0.491/ray.z);
            if (opening(farP)>0.0) { continue; }
            var lo: f32 = 0.0;
            var hi: f32 = 0.491/ray.z;
            for (var j: i32 = 0; j<5; j++) {
                var s: f32 = (lo+hi)*0.5;
                if (opening(q+s*walk)>0.0) { lo=s; } else { hi=s; }
            }
            t += hi;
            p = eye+ray*t;
            var at: vec2f = q+hi*walk;
            var h: f32 = opening(at);
            var grad: vec2f = vec2f(opening(at+vec2f(0.011,0.0))-h,opening(at+vec2f(0.0,0.011))-h);
            n = normalize(vec3f(grad*stretch,-0.00031));
            carved = 1.0;
        } else if (i<4) {
            var offset: f32 = abs(q.x)-1.263;
            if (y<1.891) {
                n = normalize(vec3f(polarity(q.x)*offset/pierRadius(y),0.0,-1.0));
            }
            var band: f32 = abs(arch+0.119);
            var relief: f32 = bell(band*41.11)+0.619*bell((band-0.069)*87.1);
            n = normalize(n+vec3f(0.39*relief*polarity(q.x),0.417*bell((y-1.571)*24.0)*(0.5+0.5*cos(q.x*26.0))-0.31*relief,0.0));
            if (y>1.431 || y<0.411) { carved = 1.0; }
        }
        if (t>=limit) { continue; }
        var tex: vec2f = p.xy+vec2f(0.61,0.047)*p.z;
        c = limestone(p,n,ray,tex,carved);
        if (i>0) { c *= 0.711; }
        var shaft: f32 = 0.571+0.431*bell((abs(q.x)-1.263)*11.71);
        var upper: f32 = smoothstep(1.57,2.111,y);
        c *= mix(shaft,1.0,upper);
        var flower: f32 = bell((length(vec2f(abs(q.x)-0.817,y-2.671))-0.097)*53.1);
        var ribs: f32 = bell((abs(q.x)-1.173)*87.1)+0.617*bell((abs(q.x)-1.279)*49.1);
        c *= 0.717+0.311*flower+0.619*ribs;
        if (i>1) { c += vec3f(0.003,0.091,0.073)*uniforms.turquoise*bell((p.y-0.971)*0.971); }
        var rim: f32 = bell((arch+0.037)*73.17)+0.591*bell((arch+0.131)*81.17);
        c *= 1.0+rim*0.931;
        c *= 1.0-0.61*bell((y-2.931)*13.111);
        if (i==0) { c *= 1.417; }
        if (wing) {
            var niche: f32 = 0.477+0.523*smoothstep(0.031,0.217,abs(arch));
            var small: f32 = abs(fract(3.11*p.x)-0.5);
            var bead: f32 = bell((y-0.177)*27.11)+bell((y-2.971)*41.3);
            var chip: vec4f = mineral(tex*2.311);
            var flare: f32 = 0.31+0.691*smoothstep(0.31,0.71,chip.x+0.19*chip.z);
            var masonry: f32 = hashCell(vec2i(floor(tex*vec2f(1.17,2.31))));
            var buff: vec3f = vec3f(0.581,0.297,0.117)*(0.391+0.611*flare)*niche*(0.311+0.691*chip.z+0.31*masonry);
            if (i==1) {
                var molding: f32 = bell((abs(arch)-0.161)*24.3);
                var rosette: f32 = cos(37.31*p.x+17.3*p.y);
                var rimLight: f32 = 0.53+0.479*rosette;
                var screen: f32 = bell((y-2.573)*3.73);
                c += buff*(0.86+bead*(1.43+2.11*small)+molding*(0.71+0.93*rimLight));
                c *= 1.0-0.51*screen*rimLight;
            }
            if (i>1) { c += buff*0.217; }
            c *= 0.641+0.361*mineral(tex*1.71).y+0.413*bell((y-0.311)*23.17);
        }
        depth = t;
        break;
    }
    if (depth>=limit) { c = skyAt(ray); }
    return vec4f(c,depth);
}

fn boxHit(eye: vec3f, ray: vec3f, lo: vec3f, hi: vec3f, limit: f32) -> vec4f {
    let inv: vec3f = reciprocal(ray);
    let a: vec3f = (lo - eye) * inv;
    let b: vec3f = (hi - eye) * inv;
    let nearP: vec3f = min(a, b);
    let farP: vec3f = max(a, b);
    let tNear: f32 = max(nearP.x, max(nearP.y, nearP.z));
    let tFar: f32 = min(farP.x, min(farP.y, farP.z));
    if (tNear <= 0.0001 || tNear >= limit || tNear > tFar) {
        return vec4f(0.0, 0.0, 0.0, limit);
    }
    var n: vec3f = vec3f(0.0, -polarity(ray.y), 0.0);
    if (tNear == nearP.x) { n = vec3f(-polarity(ray.x), 0.0, 0.0); }
    else if (tNear == nearP.z) { n = vec3f(0.0, 0.0, -polarity(ray.z)); }
    return vec4f(n, tNear);
}

fn palaceStone(p: vec3f, n: vec3f, ray: vec3f, ornament: f32, bounceBoost: f32, keepDamp: f32) -> vec3f {
    var tex: vec2f = p.xy;
    if (abs(n.y) > 0.5) { tex = p.xz; }
    else if (abs(n.x) > 0.5) { tex = p.zy; }
    let litY: f32 = mix(max(p.y, 2.0), p.y, keepDamp);
    let pLit: vec3f = vec3f(4.0, litY, 10.0);
    var c: vec3f = limestone(pLit, n, ray, tex, ornament);
    let southFace: f32 = sat(n.z);
    c += vec3f(0.41, 0.21, 0.078) * southFace * bounceBoost * (0.34 + 0.66 * uniforms.sunlight);
    return c;
}

fn domeHit(eye: vec3f, ray: vec3f, center: vec3f, radii: vec3f, baseY: f32, prior: vec4f) -> vec4f {
    let o: vec3f = (eye - center) / radii;
    let d: vec3f = ray / radii;
    let a: f32 = dot(d, d);
    let b: f32 = dot(o, d);
    let disc: f32 = b * b - a * (dot(o, o) - 1.0);
    if (disc < 0.0) { return prior; }
    let sqD: f32 = sqrt(disc);
    let t: f32 = (-b - sqD) / a;
    if (t <= 0.0001 || t >= prior.w) { return prior; }
    let p: vec3f = eye + ray * t;
    if (p.y < baseY) { return prior; }
    let local: vec3f = (p - center) / radii;
    let az: f32 = atan2(local.z, local.x + 0.000001);
    let flute: f32 = cos(16.0 * az);
    let n: vec3f = normalize((p - center) / (radii * radii) + vec3f(-sin(az), 0.0, cos(az)) * (0.09 * sin(16.0 * az)));
    let tex: vec2f = vec2f((p.x - center.x) * 0.85 + (p.z - center.z) * 0.55, (p.y - baseY) * 1.25);
    var c: vec3f = limestone(vec3f(4.0, max(p.y, 2.0), 10.0), n, ray, tex, 1.0);
    let collar: f32 = bell((p.y - baseY - 0.14) * 12.0) + bell((p.y - (center.y + radii.y) + 0.14) * 11.0);
    c *= 0.88 + 0.16 * flute + 0.34 * collar;
    let finial: f32 = smoothstep(center.y + radii.y - 0.18, center.y + radii.y, p.y);
    c = mix(c, vec3f(1.65, 1.04, 0.32) * (0.55 + 0.85 * uniforms.sunlight), finial * 0.72);
    return vec4f(c, t);
}

fn southFretwork(eye: vec3f, ray: vec3f, prior: vec4f) -> vec4f {
    if (ray.z >= -0.00001) { return prior; }
    let t: f32 = (-10.119 - eye.z) / ray.z;
    if (t <= 0.0001 || t >= prior.w) { return prior; }
    let p: vec3f = eye + ray * t;
    if (abs(p.x) > 4.18 || p.y < 3.311 || p.y > 10.141) { return prior; }
    let tier: f32 = floor((p.y - 0.131) / 3.211);
    let h: f32 = p.y - 3.211 * tier;
    if (h < 0.131 || h > 0.493) { return prior; }
    let scale: vec2f = vec2f(3.839, 5.649);
    let x: vec2f = vec2f(p.x, h - 0.127) * scale;
    let f: f32 = aperture(x);
    let g: f32 = aperture(x + ray.xy * scale * 0.059 / max(-ray.z, 0.001));
    if (f < 0.0 && g < 0.0) { return prior; }
    let n: vec3f = normalize(vec3f(0.517 * cos(6.283 * x.x), 0.611 * sin(6.283 * x.y), 1.0));
    var c: vec3f = palaceStone(p, n, ray, 1.0, 0.78, 0.0);
    c *= (0.417 + 0.681 * smoothstep(-0.03, 0.019, f)) * (0.639 + 1.137 * bell((f - 0.041) * 29.7));
    return vec4f(c, t);
}

fn southCourt(eye: vec3f, ray: vec3f, prior: vec4f) -> vec4f {
    var hit: vec4f = prior;

    // 5 layered Rajasthani closing-palace arcades facing +z at z = -10.533..-19.097.
    if (ray.z < -0.00001) {
        let negRz: f32 = -ray.z;
        for (var i: i32 = 0; i < 5; i++) {
            let k: f32 = f32(i);
            let z: f32 = -10.533 - 2.141 * k;
            var t: f32 = (eye.z - z) / negRz;
            if (t >= hit.w) { break; }
            if (t <= 0.0001) { continue; }
            var p: vec3f = eye + ray * t;
            var width: f32 = 4.211;
            if (i >= 1) { width = 9.311; }
            let merlon: f32 = 0.231 * sqrt(max(0.0, 1.0 - sq((fract(p.x * 1.617) - 0.5) * 2.211)));
            if (abs(p.x) > width || p.y > 9.711 + (0.317 + merlon) * smoothstep(0.0, 1.0, k)) { continue; }
            let ly: f32 = max(0.0, p.y);
            let tier: f32 = min(2.0, floor(ly / 3.211));
            let y: f32 = ly - tier * 3.211;
            var col: f32 = clamp(floor(p.x / 2.526 + 0.5), -1.0, 1.0);
            if (i >= 1) { col = floor(p.x / 2.526 + 0.5); }
            var q: vec2f = vec2f(p.x - col * 2.526, y);
            var arch: f32 = opening(q);
            var n: vec3f = vec3f(0.0, 0.0, 1.0);
            var carved: f32 = 0.0;
            let wing: bool = abs(p.x) > 4.21 && i >= 1;
            if (wing) {
                q = vec2f(q.x * 1.417, y - 0.31);
                arch = opening(q);
                if (y < 0.291) { arch = -0.37; }
            } else if (i >= 2 && tier == 2.0) { arch = -0.51; }
            if (i == 4) { arch = -0.51; }
            if (arch > 0.0) {
                var walk: vec2f = ray.xy;
                var stretch: vec2f = vec2f(1.0);
                if (wing) { stretch.x = 1.417; }
                walk *= stretch;
                let farP: vec2f = q + walk * (0.491 / negRz);
                if (opening(farP) > 0.0) { continue; }
                var lo: f32 = 0.0;
                var hi: f32 = 0.491 / negRz;
                for (var j: i32 = 0; j < 5; j++) {
                    let s: f32 = (lo + hi) * 0.5;
                    if (opening(q + s * walk) > 0.0) { lo = s; } else { hi = s; }
                }
                t += hi;
                p = eye + ray * t;
                let at: vec2f = q + hi * walk;
                let h: f32 = opening(at);
                let grad: vec2f = vec2f(opening(at + vec2f(0.011, 0.0)) - h, opening(at + vec2f(0.0, 0.011)) - h);
                n = normalize(vec3f(grad * stretch, 0.00031));
                carved = 1.0;
            } else if (i < 4) {
                let offset: f32 = abs(q.x) - 1.263;
                if (y < 1.891) {
                    n = normalize(vec3f(polarity(q.x) * offset / pierRadius(y), 0.0, 1.0));
                }
                let band: f32 = abs(arch + 0.119);
                let relief: f32 = bell(band * 41.11) + 0.619 * bell((band - 0.069) * 87.1);
                n = normalize(n + vec3f(0.39 * relief * polarity(q.x), 0.417 * bell((y - 1.571) * 24.0) * (0.5 + 0.5 * cos(q.x * 26.0)) - 0.31 * relief, 0.0));
                if (y > 1.431 || y < 0.411) { carved = 1.0; }
            }
            if (t >= hit.w) { continue; }
            let tex: vec2f = p.xy + vec2f(0.61, 0.047) * (-p.z);
            let southInt: f32 = 1.0 - smoothstep(10.3, 15.2, -p.z);
            let eaveShade: f32 = 1.0 - 0.72 * smoothstep(2.15, 3.09, y);
            var c: vec3f = limestone(vec3f(4.0, p.y, 10.0), n, ray, tex, carved);
            c *= (0.34 + 0.66 * southInt) * eaveShade;
            c += vec3f(0.46, 0.23, 0.088) * (0.26 + 0.74 * southInt) * (0.34 + 0.66 * uniforms.sunlight) * sat(0.25 + 0.75 * n.z);
            if (i > 0) { c *= 0.741; }
            let shaft: f32 = 0.571 + 0.431 * bell((abs(q.x) - 1.263) * 11.71);
            let upper: f32 = smoothstep(1.57, 2.111, y);
            c *= mix(shaft, 1.0, upper);
            let flower: f32 = bell((length(vec2f(abs(q.x) - 0.817, y - 2.671)) - 0.097) * 53.1);
            let ribs: f32 = bell((abs(q.x) - 1.173) * 87.1) + 0.617 * bell((abs(q.x) - 1.279) * 49.1);
            c *= 0.717 + 0.311 * flower + 0.619 * ribs;
            let rim: f32 = bell((arch + 0.037) * 73.17) + 0.591 * bell((arch + 0.131) * 81.17);
            c *= 1.0 + rim * 0.88;
            c *= 1.0 - 0.56 * bell((y - 2.931) * 13.111);
            if (i == 0) { c *= 1.26; }

            // Jade pool caustics dancing on the lower shaded south arches.
            if (p.y < 3.4) {
                let lace: vec2f = tex * 0.54 + vec2f(0.16 * sin(phase()), 0.18 * cos(phase()));
                let whirl: vec4f = mineral(0.68 * lace);
                let caustA: f32 = mineral(lace + 0.22 * whirl.xy).w;
                let caustB: f32 = mineral(lace * 1.45 - 0.18 * whirl.yx).w;
                let caustic: f32 = pow(sat(caustA * 0.65 + caustB * 0.55), 1.65) * (0.45 + 1.15 * whirl.x);
                let reach: f32 = exp(-max(0.0, p.y) * 0.92);
                let aqua: vec3f = vec3f(0.041, 1.131, 0.693) * (0.08 + 2.15 * caustic) * reach * (0.16 + 0.95 * uniforms.turquoise);
                c += aqua * (0.28 + 0.65 * (1.0 - southInt)) * smoothstep(0.26, 0.74, whirl.x + 0.09 * whirl.y);
            }
            if (wing) {
                let niche: f32 = 0.477 + 0.523 * smoothstep(0.031, 0.217, abs(arch));
                let small: f32 = abs(fract(3.11 * p.x) - 0.5);
                let bead: f32 = bell((y - 0.177) * 27.11) + bell((y - 2.971) * 41.3);
                let chip: vec4f = mineral(tex * 2.311);
                let flare: f32 = 0.31 + 0.691 * smoothstep(0.31, 0.71, chip.x + 0.19 * chip.z);
                let masonry: f32 = hashCell(vec2i(floor(tex * vec2f(1.17, 2.31))));
                let buff: vec3f = vec3f(0.581, 0.297, 0.117) * (0.391 + 0.611 * flare) * niche * (0.311 + 0.691 * chip.z + 0.31 * masonry);
                if (i == 1) {
                    let molding: f32 = bell((abs(arch) - 0.161) * 24.3);
                    let rosette: f32 = cos(37.31 * p.x + 17.3 * p.y);
                    let rimLight: f32 = 0.53 + 0.479 * rosette;
                    let screen: f32 = bell((y - 2.573) * 3.73);
                    c += buff * (0.72 + bead * (1.28 + 1.85 * small) + molding * (0.64 + 0.85 * rimLight));
                    c *= 1.0 - 0.48 * screen * rimLight;
                }
                if (i > 1) { c += buff * 0.217; }
                c *= 0.641 + 0.361 * mineral(tex * 1.71).y + 0.413 * bell((y - 0.311) * 23.17);
            }
            hit = vec4f(c, t);
            break;
        }
    }

    // Lower south waterline ghat landing steps anchoring the arcade in the jade pool.
    var bh: vec4f = boxHit(eye, ray, vec3f(-4.211, -0.05, -10.533), vec3f(4.211, 0.42, -9.85), hit.w);
    if (bh.w < hit.w) {
        let p: vec3f = eye + ray * bh.w;
        hit = vec4f(palaceStone(p, bh.xyz, ray, 0.0, 0.65, 1.0), bh.w);
    }
    bh = boxHit(eye, ray, vec3f(-4.211, -0.05, -9.85), vec3f(4.211, 0.21, -9.28), hit.w);
    if (bh.w < hit.w) {
        let p: vec3f = eye + ray * bh.w;
        hit = vec4f(palaceStone(p, bh.xyz, ray, 0.0, 0.65, 1.0), bh.w);
    }

    // Gallery floor slabs, projecting chhajja cornices, and south palace roof deck.
    for (var tIdx: i32 = 0; tIdx < 3; tIdx++) {
        let fy: f32 = 3.111 + 3.211 * f32(tIdx);
        var topY: f32 = fy + 0.11;
        if (tIdx == 2) { topY = 9.711; }
        bh = boxHit(eye, ray, vec3f(-4.211, fy - 0.11, -12.674), vec3f(4.211, topY, -10.02), hit.w);
        if (bh.w < hit.w) {
            let p: vec3f = eye + ray * bh.w;
            hit = vec4f(palaceStone(p, bh.xyz, ray, 1.0, 0.72, 0.0), bh.w);
        }
        bh = boxHit(eye, ray, vec3f(-9.311, fy - 0.11, -19.097), vec3f(9.311, topY, -12.674), hit.w);
        if (bh.w < hit.w) {
            let p: vec3f = eye + ray * bh.w;
            hit = vec4f(palaceStone(p, bh.xyz, ray, 0.0, 0.55, 0.0), bh.w);
        }
    }

    // Central rooftop Rajasthani chhatri pavilion crowning the south palace roof.
    let chC: vec3f = vec3f(0.0, 9.711, -14.815);
    bh = boxHit(eye, ray, chC + vec3f(-2.35, 0.0, -2.35), chC + vec3f(2.35, 0.44, 2.35), hit.w);
    if (bh.w < hit.w) {
        let p: vec3f = eye + ray * bh.w;
        hit = vec4f(palaceStone(p, bh.xyz, ray, 1.0, 0.62, 0.0), bh.w);
    }
    for (var pIdx: i32 = 0; pIdx < 4; pIdx++) {
        var sx: f32 = 1.72;
        if (pIdx == 0 || pIdx == 2) { sx = -1.72; }
        var sz: f32 = 1.72;
        if (pIdx < 2) { sz = -1.72; }
        bh = boxHit(eye, ray, chC + vec3f(sx - 0.18, 0.44, sz - 0.18), chC + vec3f(sx + 0.18, 2.44, sz + 0.18), hit.w);
        if (bh.w < hit.w) {
            let p: vec3f = eye + ray * bh.w;
            hit = vec4f(palaceStone(p, bh.xyz, ray, 1.0, 0.68, 0.0), bh.w);
        }
    }
    bh = boxHit(eye, ray, chC + vec3f(-2.44, 2.44, -2.44), chC + vec3f(2.44, 2.71, 2.44), hit.w);
    if (bh.w < hit.w) {
        let p: vec3f = eye + ray * bh.w;
        hit = vec4f(palaceStone(p, bh.xyz, ray, 1.0, 0.68, 0.0), bh.w);
    }
    hit = domeHit(eye, ray, vec3f(0.0, 12.38, -14.815), vec3f(1.88, 1.52, 1.88), 12.38, hit);

    return hit;
}

fn surroundings(eye: vec3f, ray: vec3f, prior: vec4f) -> vec4f {
    var hit: vec4f = prior;
    let sun: vec3f = sunshine();
    let haze: vec3f = skyHazeColor(ray, sun);

    // North palace wing and rear roof cap (visible only from above y = 9.711).
    if (eye.y > 9.711 && ray.y < -0.0001) {
        let tRoof: f32 = (9.711 - eye.y) / ray.y;
        if (tRoof > 0.0001 && tRoof < hit.w) {
            let p: vec3f = eye + ray * tRoof;
            if (p.z >= 18.87 && p.z <= 25.30 && abs(p.x) <= 9.315 && (abs(p.x) >= 4.17 || p.z >= 21.11)) {
                var c: vec3f = limestone(vec3f(4.0, 9.711, 10.0), vec3f(0.0, 1.0, 0.0), ray, p.xz * 0.48, 0.0);
                let edgeLine: f32 = min(abs(abs(p.x) - 9.311), abs(p.z - 25.295));
                c *= 0.82 + 0.24 * smoothstep(0.0, 0.55, edgeLine);
                hit = vec4f(c, tRoof);
            }
        }
    }

    // Outer courtyard compound parapet walls & 4 corner chhatri bastions.
    // All 4 walls and corner domes are geometrically occluded from the rest eye inside the pit.
    var wh: vec4f = boxHit(eye, ray, vec3f(-19.25, 9.471, -27.25), vec3f(-18.45, 11.15, 33.25), hit.w);
    if (wh.w < hit.w) {
        let p: vec3f = eye + ray * wh.w;
        var c: vec3f = palaceStone(p, wh.xyz, ray, 0.0, 0.45, 0.0);
        let merl: f32 = 0.88 + 0.18 * cos(p.z * 5.2);
        c *= merl * (0.76 + 0.24 * smoothstep(9.47, 10.65, p.y));
        hit = vec4f(mix(c, haze, 1.0 - exp(-wh.w * 0.007)), wh.w);
    }
    wh = boxHit(eye, ray, vec3f(18.45, 9.471, -27.25), vec3f(19.25, 11.15, 33.25), hit.w);
    if (wh.w < hit.w) {
        let p: vec3f = eye + ray * wh.w;
        var c: vec3f = palaceStone(p, wh.xyz, ray, 0.0, 0.45, 0.0);
        let merl: f32 = 0.88 + 0.18 * cos(p.z * 5.2);
        c *= merl * (0.76 + 0.24 * smoothstep(9.47, 10.65, p.y));
        hit = vec4f(mix(c, haze, 1.0 - exp(-wh.w * 0.007)), wh.w);
    }
    wh = boxHit(eye, ray, vec3f(-19.25, 9.471, -27.25), vec3f(19.25, 11.15, -26.45), hit.w);
    if (wh.w < hit.w) {
        let p: vec3f = eye + ray * wh.w;
        var c: vec3f = palaceStone(p, wh.xyz, ray, 0.0, 0.52, 0.0);
        let merl: f32 = 0.88 + 0.18 * cos(p.x * 5.2);
        c *= merl * (0.76 + 0.24 * smoothstep(9.47, 10.65, p.y));
        hit = vec4f(mix(c, haze, 1.0 - exp(-wh.w * 0.007)), wh.w);
    }
    wh = boxHit(eye, ray, vec3f(-19.25, 9.471, 32.45), vec3f(19.25, 11.15, 33.25), hit.w);
    if (wh.w < hit.w) {
        let p: vec3f = eye + ray * wh.w;
        var c: vec3f = palaceStone(p, wh.xyz, ray, 0.0, 0.45, 0.0);
        let merl: f32 = 0.88 + 0.18 * cos(p.x * 5.2);
        c *= merl * (0.76 + 0.24 * smoothstep(9.47, 10.65, p.y));
        hit = vec4f(mix(c, haze, 1.0 - exp(-wh.w * 0.007)), wh.w);
    }

    for (var ci: i32 = 0; ci < 4; ci++) {
        var cx: f32 = 18.65;
        if (ci == 0 || ci == 2) { cx = -18.65; }
        var cz: f32 = 32.65;
        if (ci < 2) { cz = -26.65; }
        wh = boxHit(eye, ray, vec3f(cx - 1.65, 9.471, cz - 1.65), vec3f(cx + 1.65, 11.48, cz + 1.65), hit.w);
        if (wh.w < hit.w) {
            let p: vec3f = eye + ray * wh.w;
            let c: vec3f = palaceStone(p, wh.xyz, ray, 1.0, 0.48, 0.0);
            hit = vec4f(mix(c, haze, 1.0 - exp(-wh.w * 0.007)), wh.w);
        }
        let dh: vec4f = domeHit(eye, ray, vec3f(cx, 11.46, cz), vec3f(1.42, 1.22, 1.42), 11.46, hit);
        if (dh.w < hit.w) {
            hit = vec4f(mix(dh.rgb, haze, 1.0 - exp(-dh.w * 0.007)), dh.w);
        }
    }

    // Upper sandstone courtyard promenade and outer sunlit Rajasthani plains at y = 9.471.
    if (eye.y > 9.471 && ray.y < -0.0001) {
        let tDeck: f32 = (9.471 - eye.y) / ray.y;
        if (tDeck > 0.0001 && tDeck < hit.w) {
            let p: vec3f = eye + ray * tDeck;
            let inPit: bool = (abs(p.x) < 8.96) && (p.z > -14.91) && (p.z < 21.11);
            if (!inPit) {
                let inCourt: bool = (abs(p.x) <= 18.6) && (p.z >= -26.6) && (p.z <= 32.6);
                var c: vec3f = vec3f(0.0);
                if (inCourt) {
                    c = limestone(vec3f(4.0, 9.471, 10.0), vec3f(0.0, 1.0, 0.0), ray, p.xz * 0.42, 0.0);
                    let pavers: vec2f = abs(fract(p.xz * 0.55) - vec2f(0.5));
                    let joint: f32 = smoothstep(0.455, 0.495, max(pavers.x, pavers.y));
                    let rimDist: f32 = min(abs(abs(p.x) - 8.975), min(abs(p.z + 14.919), abs(p.z - 21.117)));
                    let coping: f32 = 1.0 - smoothstep(0.32, 0.62, rimDist);
                    let wallDist: f32 = min(18.45 - abs(p.x), min(p.z + 26.45, 32.45 - p.z));
                    let wallAO: f32 = 0.62 + 0.38 * smoothstep(0.0, 1.55, wallDist);
                    c *= (1.0 - 0.24 * joint) * (1.0 + 0.22 * coping) * wallAO;
                    c = mix(c, haze, 1.0 - exp(-tDeck * 0.007));
                } else {
                    let earth: vec4f = mineral(p.xz * 0.16);
                    let dune: f32 = fbm(p.xz * 0.055 + vec2f(2.3, -1.7));
                    let sand: vec3f = mix(vec3f(0.68, 0.44, 0.24), vec3f(1.06, 0.72, 0.42), sat(0.45 * earth.x + 0.65 * dune));
                    let scrub: f32 = smoothstep(0.62, 0.84, earth.y * 0.65 + dune * 0.55);
                    let bush: vec3f = vec3f(0.24, 0.31, 0.15);
                    let base: vec3f = mix(sand, bush, scrub * 0.45);
                    let nGround: vec3f = normalize(vec3f(0.24 * (earth.x - 0.5), 1.0, 0.24 * (earth.z - 0.5)));
                    let ndl: f32 = sat(dot(nGround, sun));
                    c = base * (vec3f(0.31, 0.26, 0.22) + vec3f(1.62, 1.12, 0.64) * ndl * (0.36 + 0.92 * uniforms.sunlight));
                    let fog: f32 = 1.0 - exp(-max(0.0, tDeck - 14.0) * 0.032);
                    let farFade: f32 = smoothstep(50.0, 70.5, tDeck);
                    c = mix(c, haze * 0.90, sat(max(fog, farFade)));
                }
                hit = vec4f(c, tDeck);
            }
        }
    }

    return hit;
}

fn vista(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    var hit: vec4f = stairwell(eye, ray, vec4f(vec3f(0.0), limit));
    hit = eaves(eye, ray, hit);
    if (eye.z + ray.z * hit.w >= 16.731) {
        var wall: vec4f = court(eye, ray, hit.w);
        if (wall.w < hit.w || hit.w >= limit) { hit = wall; }
    } else if (hit.w >= limit) {
        hit = vec4f(skyAt(ray), limit);
    }
    hit = fretwork(eye, ray, hit);
    hit = southCourt(eye, ray, hit);
    hit = southFretwork(eye, ray, hit);
    hit = surroundings(eye, ray, hit);
    return hit;
}

fn lamp(k: f32) -> vec3f {
    return vec3f(-2.937+0.360*k,0.848,2.903-0.092*k);
}
fn lamps(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    var motion: f32 = goldView();
    var mirror: bool = eye.y<0.001;
    if (motion<=0.0 && (mirror || ray.x>=0.0)) { return hit; }
    var nearest: vec4f = hit;
    var limits: vec2f = vec2f(-1.0);
    for (var j: i32 = 0; j<2; j++) {
        var id: f32 = f32(j);
        var base: vec3f = lamp(id);
        var o: vec3f = eye-base;
        var nearT: f32 = dot(-o,ray);
        if (nearT< -0.391 || nearT>nearest.w+0.43 || length(o+ray*nearT)>0.391) { continue; }
        var centre: vec3f = vec3f(0.0,0.091,0.0);
        var scale: vec3f = vec3f(1.0,1.381,1.0);
        var d: vec3f = scale*ray;
        var v: vec3f = scale*(o-centre);
        var a: f32 = dot(d,d);
        var b: f32 = dot(d,v);
        var disc: f32 = b*b-a*(dot(v,v)-0.134*0.134);
        if (motion>0.0) {
            var offset: vec3f = cross(d,v);
            disc = mix(disc,a*0.134*0.134-dot(offset,offset),motion);
        }
        if (disc>=0.0) {
            var t: f32 = (-b-sqrt(disc))/a;
            var t1: f32 = (sqrt(disc)-b)/a;
            // Intersect the lower half of the bowl, including the oil plane.
            var inside: bool = false;
            var oilExit: bool = false;
            if (ray.y< -0.0000001) {
                var cap: f32 = (centre.y-o.y)/ray.y;
                inside = t<cap;
                t = max(t,cap);
            } else if (ray.y>0.0000001) {
                var cap: f32 = (centre.y-o.y)/ray.y;
                oilExit = cap<t1;
                t1 = min(t1,cap);
            } else if (o.y>centre.y) {
                t1 = -1.0;
            }
            var crosses: bool = t<t1 && t1>0.0;
            if (crosses && t<=0.0) {
                t = t1;
                inside = oilExit;
            }
            if (crosses && t<nearest.w) {
                var pt: vec3f = o+ray*t;
                var n: vec3f = vec3f(0.0,1.0,0.0);
                if (!inside) { n = normalize((pt-centre)*scale*scale); }
                var lip: f32 = bell((pt.y-0.081)*157.0)+bell((pt.y-0.031)*219.0);
                var patina: vec3f = vec3f(0.641,0.191,0.053)*(0.121+lip*1.317+1.317*pow(sat(dot(n,sunshine())),11.0));
                if (inside) { patina = vec3f(0.117,0.031,0.009)+vec3f(2.111,0.651,0.191)*smoothstep(0.113,0.124,length(pt.xz)); }
                var angle: f32 = atan2(pt.x,pt.z+0.000001);
                var dotwork: f32 = bell((pt.y-0.061-0.005*cos(19.0*angle))*291.0);
                patina += vec3f(0.791,0.271,0.063)*dotwork;
                if (!inside) {
                    var reflected: vec3f = reflect(ray,n);
                    var glint: f32 = bell(5.711*(reflected.x+0.37))*bell(3.971*(reflected.y+0.27));
                    patina *= (0.111+1.091*mineral(pt.xy*17.11+pt.zy*11.31).y)*(0.173+0.591*lip+2.53*glint);
                    patina += vec3f(7.931,3.47,0.93)*glint*(0.47+lip);
                }
                nearest = vec4f(patina,t);
            }
        }
        limits[j] = nearest.w;
    }

    // Resolve both opaque bowls before adding light from either wick.
    var light: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j<2; j++) {
        if (limits[j]<0.0) { continue; }
        var id: f32 = f32(j);
        var fire: vec3f = eye-lamp(id)-vec3f(0.011,0.137,-0.011);
        var depth: f32 = dot(-fire,ray);
        if (depth<=0.0 || depth>=limits[j]+0.219) { continue; }
        var flicker: f32 = sin(13.0*phase()+id*4.21)+0.57*sin(19.0*phase());
        var height: f32 = 0.057+0.007*flicker;
        var coreT: f32 = depth;
        var visibility: f32 = smoothstep(-0.219,0.027,limits[j]-depth);
        var halo: f32 = visibility;
        if (motion>0.0) {
            // Find the closest point in the tilted, tapered flame's local metric.
            var wick: vec3f = fire;
            var axis: vec3f = ray;
            wick.x -= 0.111*wick.y*flicker;
            axis.x -= 0.111*axis.y*flicker;
            var width: f32 = 0.011;
            for (var k: i32 = 0; k<2; k++) {
                var metric: vec3f = vec3f(1.0,width/height,1.0);
                var d: vec3f = axis*metric;
                coreT = -dot(wick*metric,d)/dot(d,d);
                width = clamp(0.011-0.131*(fire.y+ray.y*coreT),0.003,0.017);
            }
            var visible: f32 = smoothstep(0.0,0.017,coreT)*smoothstep(-0.005,0.013,nearest.w-coreT);
            var warmth: f32 = smoothstep(0.0,0.051,depth)*smoothstep(-0.097,0.027,nearest.w-depth);
            visibility = mix(visibility,visible,motion);
            halo = mix(halo,warmth,motion);
            coreT = mix(depth,coreT,motion);
        }
        var rel: vec3f = fire+coreT*ray;
        rel.x -= 0.111*rel.y*flicker;
        var radius: f32 = max(0.003,0.011-0.131*rel.y);
        var hot: f32 = dot(rel.xz,rel.xz)/(radius*radius)+sq(rel.y/height);
        light += vec3f(13.771,7.711,2.911)*exp(-hot*0.719)*smoothstep(-0.046,-0.027,rel.y)*visibility;
        var glow: vec3f = fire+depth*ray;
        glow.x -= 0.111*glow.y*flicker;
        light += vec3f(0.797,0.131,0.007)*exp(-dot(glow,glow)*101.91)*halo;
    }
    var color: vec3f = nearest.rgb+light;
    if (mirror) { color = mix(hit.rgb,color,motion); }
    return vec4f(color,nearest.w);
}

fn trough(p: vec3f, ray: vec3f, n: vec3f, m: vec4f, t: f32) -> vec3f {
    var d: vec3f = refract(ray,n,0.7502);
    var limit: f32 = 3.713/max(0.061,-d.y);
    var ledge: f32 = 0.0;
    var up: f32 = 0.0;
    var inv: vec3f = reciprocal(d);
    for (var j: i32 = 0; j<7; j++) {
        var k: f32 = f32(j);
        var lo: vec3f = vec3f(-4.31,-3.9,-0.67);
        var hi: vec3f = vec3f(1.171+0.391*k,-0.163-0.241*k,4.237+0.831*k);
        var a: vec3f = (lo-p)*inv;
        var b: vec3f = (hi-p)*inv;
        var front: vec3f = min(a,b);
        var back: vec3f = max(a,b);
        var nearT: f32 = max(front.x,max(front.y,front.z));
        if (nearT>0.0 && nearT<limit && nearT<min(back.x,min(back.y,back.z))) {
            ledge = 1.0;
            limit = nearT;
            up = step(max(front.x,front.z),front.y);
        }
    }
    var q: vec3f = p+limit*d;
    var clear: f32 = exp(-0.351*limit);
    var grain: vec4f = mineral(q.xz*2.41+vec2f(q.y));
    var coord: vec2f = q.xz+q.y*vec2f(-0.419,0.371);
    var uv: vec2f = coord*0.673+0.069*m.xy+vec2f(0.18*sin(t),0.14*cos(t));
    var backwash: vec2f = coord*0.973-m.yx*0.079+vec2f(-0.14*cos(t),0.16*sin(t));
    var web: f32 = pow(sat(mineral(uv).w*1.543+mineral(backwash).w*0.419),1.41);
    var sky: f32 = 0.297+0.703*smoothstep(0.117,0.779,m.x+0.317*grain.x);
    var sand: f32 = 0.317+0.641*grain.x+0.357*grain.z;
    var seep: f32 = 0.291+0.709*up;
    var reach: f32 = exp(-0.149*max(q.z-3.37,0.0));
    ledge *= 1.0-smoothstep(4.61,8.97,q.z+0.719*(m.x-0.5));
    var abyss: vec3f = mix(vec3f(0.007,0.051,0.057),vec3f(0.003,0.431,0.373),uniforms.turquoise);
    var stone: vec3f = vec3f(0.067,0.271,0.163)*sand*seep;
    stone += vec3f(1.63,4.717,1.379)*web*seep*sky*(0.571+0.611*uniforms.turquoise);
    stone *= mix(vec3f(1.0),vec3f(0.271,1.291,1.131),uniforms.turquoise);
    // Through the deeper water the lower flagstones catch a weaker
    // version of the same caustic pattern as the submerged steps.
    if (rigChanged() && ledge<1.0) {
        var joint: vec2f = abs(fract(q.xz*vec2f(1.21,1.93)+0.033*grain.xy)-vec2f(0.5));
        var mortar: f32 = smoothstep(0.45,0.49,max(joint.x,joint.y));
        var seam: f32 = 1.0-0.43*mortar;
        abyss += goldView()*(1.0-ledge)*vec3f(0.031,0.149,0.107)*seam*(0.17+grain.y)*(0.16+1.37*web)*sky;
    }
    return abyss*(0.371+0.571*reach+0.093*web)+clear*ledge*reach*stone;
}
fn airy(color: vec3f, eye: vec3f, ray: vec3f, depth: f32) -> vec3f {
    var t: f32 = phase();
    var light: vec3f = sunshine();
    var span: f32 = min(depth,21.7);
    var shafts: f32 = 0.0;
    var diffuse: f32 = 0.0;
    var wind: vec2f = vec2f(0.071*sin(t),0.031*cos(t));
    var start: vec2f = eye.xz+light.xz*((9.71-eye.y)/light.y);
    var walk: vec2f = ray.xz-light.xz*(ray.y/light.y);
    for (var j: i32 = 0; j<13; j++) {
        var d: f32 = span*(f32(j)+0.5)/13.0;
        var h: f32 = eye.y+ray.y*d;
        if (h<=0.51) { break; }
        var entry: vec2f = start+walk*d;
        var height: f32 = smoothstep(0.51,5.11,h);
        diffuse += height*smoothstep(-6.11,-2.17,-abs(entry.x+9.471));
        var weight: f32 = bell((entry.x+9.071)*0.413)*bell((entry.y-7.913)*0.331);
        if (weight<0.000071) { continue; }
        var a: vec4f = mineral(0.411*entry+wind);
        var gap: f32 = smoothstep(0.51,0.719,0.841*a.x+0.257*a.y+0.037*a.z);
        shafts += weight*gap*height;
    }
    var lightPath: vec3f = vec3f(1.611,1.017,0.419)*shafts+vec3f(0.073,0.057,0.041)*diffuse;
    return color+lightPath*uniforms.sunlight*span*0.01871;
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var level: f32 = min(71.0,eye.y/max(0.00001,-ray.y));
    var hit: vec4f = vec4f(0.0);
    var c: vec3f = vec3f(0.0);
    var p: vec3f = vec3f(0.0);
    var t: f32 = 0.0;
    var m: vec4f = vec4f(0.0);
    var n: vec3f = vec3f(0.0);
    var r: vec3f = vec3f(0.0);
    var cut: f32 = 0.0;
    var src: vec3f = vec3f(0.0);
    var reflected: vec3f = vec3f(0.019,0.217,0.183);
    var hitPool: bool = false;
    var runRefl: bool = false;
    for (var dp: i32 = 0; dp < 2; dp++) {
        if (dp == 1 && !runRefl) { break; }
        var pe: vec3f = select(src, eye, dp == 0);
        var pr: vec3f = select(r, ray, dp == 0);
        var plim: f32 = select(71.0-cut, level, dp == 0);
        var pcut: f32 = select(cut, 0.0, dp == 0);
        var res: vec4f = vista(pe,pr,plim);
        res = rigging(pr,res,dp,pcut);
        res = lamps(pe,pr,res);
        if (dp == 0) {
            hit = res;
            c = hit.rgb;
            if (hit.w>=level && level<71.0) {
                hitPool = true;
                p = eye+level*ray;
                t = phase();
                m = mineral(p.xz*0.711+vec2f(0.171*cos(t),0.111*sin(t)));
                var s: vec4f = mineral(p.xz*vec2f(0.311,2.317)-vec2f(0.071*cos(t),0.137*sin(t)));
                n = normalize(vec3f(0.013*(m.x-0.5),1.0,0.023*(s.x-0.5)));
                r = reflect(ray,n);
                r.y = max(0.001,r.y);
                r.z = mix(max(0.0001,r.z),r.z,goldView());
                r = normalize(r);
                cut = eye.y/r.y;
                src = vec3f(eye.x,-eye.y,eye.z)+r*cut+vec3f(0.0,0.0001,0.0);
                runRefl = (cut<71.0 && src.z> -19.103 && src.z<25.301);
            }
        } else {
            reflected = res.rgb;
        }
    }
    if (hitPool) {
        var fresnel: f32 = 0.017+0.811*pow(sat(1.0+dot(n,ray)),3.937);
        var pool: vec3f = trough(p,ray,n,m,t);
        c = mix(pool,reflected*vec3f(0.633,0.917,1.091),fresnel);
    }
    return vec4f(airy(c,eye,ray,hit.w),hit.w);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
