// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    surge: f32,
    altitude: f32,
    sunrays: f32,
    kelpGlow: f32,
    clarity: f32,
    school: f32,
    plankton: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var waveTex: texture_2d<f32>;
@group(0) @binding(2) var fluxTex: texture_2d<f32>;
@group(0) @binding(3) var reefTex: texture_2d<f32>;
@group(0) @binding(4) var shaftTex: texture_2d<f32>;
@group(0) @binding(5) var cellTex: texture_2d<f32>;
@group(0) @binding(6) var poseTex: texture_2d<f32>;
@group(0) @binding(7) var tileTex: texture_2d<f32>;
@group(0) @binding(8) var rootsTex: texture_2d<f32>;
@group(0) @binding(9) var nodeTex: texture_2d<f32>;
@group(0) @binding(10) var waterTex: texture_2d<f32>;
@group(0) @binding(11) var weaveTex: texture_2d<f32>;
@group(0) @binding(12) var shadowTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const SURF_Y: f32 = 9.4;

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

// Seamless integer-periodic Y noise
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

fn phase() -> f32 { return TAU*fract(uniforms.time); }
fn shiftZ() -> f32 { return PERIOD_Z*fract(uniforms.travel); }
fn reefCenterX(z: f32) -> f32 {
    var a: f32 = z*0.2617993878;
    return 0.67*sin(a)-0.391*cos(2.0*a+0.5)+0.11*sin(3.0*a);
}

@group(0) @binding(13) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(14) var<uniform> viewTanHalfFov: f32;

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

fn shotEye() -> vec3f {
    var t: f32 = phase();
    var yaw: f32 = (uniforms.surge-0.5)*0.91+0.139*sin(t);
    var lift: f32 = 2.769+(uniforms.altitude-0.5)*1.13+0.17*cos(t);
    return vec3f(0.761*reefCenterX(shiftZ())+yaw,lift,0.0);
}
fn diveZ(z: f32) -> f32 {
    return z/sqrt(1.0+(z/24.0)*(z/24.0));
}

// Follow the winding channel. Keep unit travel near the authored camera
// and approach each bank, the rock floor and the surface continuously.
fn camera() -> vec3f {
    var eye: vec3f = shotEye();
    if (!rigChanged()) { return eye; }
    var offset: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.0);
    eye.z = diveZ(offset.z);
    var bend: f32 = reefCenterX(shiftZ()+eye.z);
    eye.x += 0.761*(bend-reefCenterX(shiftZ()));
    var width: f32 = 1.62-sign(offset.x)*(eye.x-bend);
    var strafe: f32 = offset.x/width;
    eye.x += offset.x/sqrt(1.0+strafe*strafe);

    // The envelope bounds the bilinear reef in the channel, including
    // the near ray interval. Rise gently as the shingle banks steepen.
    var bank: f32 = abs(eye.x-bend);
    var low: f32 = 1.35+1.10*smoothstep(0.20,3.03,bank);
    eye.y += 1.03*smoothstep(0.90,3.13,bank);
    var room: f32 = eye.y-low;
    if (offset.y>0.0) { room = 7.67-eye.y; }
    var lift: f32 = offset.y/room;
    eye.y += offset.y/sqrt(1.0+lift*lift);
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var eye: vec3f = shotEye();
    var t: f32 = phase();
    var q: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.21);
    if (rigChanged()) { q *= rigFov(); }
    var a: f32 = 0.041*cos(2.0*t+0.37);
    q = q*cos(a)+vec2f(-q.y,q.x)*sin(a);
    var aim: vec3f = vec3f(reefCenterX(shiftZ()+9.71),3.01+0.17*sin(t),11.71);
    var dir: vec3f = normalize(aim-eye);
    var lateral: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),dir));
    let axis = normalize(dir*0.821+lateral*q.x+cross(dir,lateral)*q.y);
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn waveLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(waveTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(waveTex,a,0),textureLoad(waveTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(waveTex,a+vec2i(0,1),0),textureLoad(waveTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

fn fluxLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(fluxTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(fluxTex,a,0),textureLoad(fluxTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(fluxTex,a+vec2i(0,1),0),textureLoad(fluxTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
fn airSun() -> vec3f { return normalize(vec3f(-0.263,0.638,0.925)); }
fn sunlight() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75); }
fn slopeSun() -> vec2f { return sunlight().xz/sunlight().y; }
fn sunChart(p: vec3f) -> vec2f {
    return p.xz+(SURF_Y-p.y)*slopeSun()+vec2f(0.0,shiftZ());
}
fn seaUV(p: vec2f) -> vec2f {
    return (fract(p/vec2f(6.0,9.0))*vec2f(384.0,576.0)+vec2f(1.0))/vec2f(386.0,578.0);
}

fn waveAt(p: vec2f) -> vec4f { return waveLinear(seaUV(p)); }

fn causticAt(p: vec2f, depth: f32) -> f32 {
    var uv: vec2f = (fract(p/vec2f(6.0,9.0))*vec2f(144.0,216.0)+vec2f(1.0))/vec2f(146.0,218.0);
    var flux: vec2f = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.29,3.227,depth));
}

fn attenuation(p: vec2f) -> vec4f {
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(shadowTex,a,0),textureLoad(shadowTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(shadowTex,a+vec2i(0,1),0),textureLoad(shadowTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}
fn transmission(p: vec3f) -> f32 {
    var footprint: vec2f = sunChart(p);
    var q: vec2f = vec2f(clamp(16.0*footprint.x+143.5,0.0,286.99),384.0*fract(footprint.y/24.0)+0.5);
    var v: vec4f = attenuation(q);
    var w: vec4f = max(vec4f(0.0),vec4f(1.0)-abs(vec4f(0.0,1.0,2.0,3.0)-vec4f(max(0.0,p.y*0.411))));
    return exp(-1.31*dot(v,w));
}
fn evalCausticScalarAt(uW: vec2f, focusD: f32) -> f32 {
    return sat((causticAt(uW*0.375,focusD)-0.664)*0.419);
}
fn evalJacobianCaustics(p: vec3f, zScroll: f32, t: f32) -> vec3f {
    var depth: f32 = 9.4-p.y;
    var at: vec2f = (p.xz+vec2f(0.0,zScroll)+depth*slopeSun())*0.375;
    var power: f32 = causticAt(at,0.375*depth);
    var spot: f32 = max(0.0,power-0.579);
    return vec3f(0.899,1.0,0.919)*spot/(1.0+0.416*spot);
}
fn bedUV(p: vec2f, scroll: f32) -> vec2f {
    return vec2f(167.5,0.5)+21.0*(p+vec2f(0.0,scroll));
}
fn bedCell(lower: vec2f) -> vec2i {
    var extent: vec2f = vec2f(336.0,504.0);
    return vec2i(lower-extent*floor(lower/extent));
}
fn evalReefHeight(p: vec2f, scroll: f32) -> f32 {
    var q: vec2f = bedUV(p,scroll);
    var f: vec2f = fract(q);
    var s: vec4f = textureLoad(cellTex,bedCell(floor(q)),0);
    return mix(mix(s.x,s.y,f.x),mix(s.z,s.w,f.x),f.y);
}
fn reefAt(p: vec2f, scroll: f32) -> vec4f {
    var q: vec2f = bedUV(p,scroll);
    var f: vec2f = fract(q);
    var a: vec2i = bedCell(floor(q));
    var b: vec2i = vec2i((a.x+1)%336,a.y+1);
    var nearRow: vec4f = mix(textureLoad(reefTex,a,0),textureLoad(reefTex,vec2i(b.x,a.y),0),f.x);
    var farRow: vec4f = mix(textureLoad(reefTex,vec2i(a.x,b.y),0),textureLoad(reefTex,b,0),f.x);
    return mix(nearRow,farRow,f.y);
}
// Periodic volume noise follows inclined strata through the entire
// outcrop, so that encrustations don't stretch down its steep faces.
fn rockGrain(p: vec3f, hz: f32) -> f32 {
    var s: vec3f = p*hz;
    var i: vec3f = floor(s);
    var z0: f32 = wrapMod(i.z,24.0*hz);
    var z1: f32 = wrapMod(i.z+1.0,24.0*hz);
    var skew: vec2f = vec2f(107.0,191.0);
    return mix(noise2(s.xy+skew*z0),noise2(s.xy+skew*z1),smoothstep(0.0,1.0,s.z-i.z));
}
fn shadeReef(p: vec3f, ray: vec3f, zScroll: f32, t: f32, rock: vec3f) -> vec3f {
    var a: vec4f = reefAt(p.xz, zScroll);
    var e: vec2f = vec2f(0.041, 0.0);
    var x: f32 = evalReefHeight(p.xz - e, zScroll) - evalReefHeight(p.xz + e, zScroll);
    var z: f32 = evalReefHeight(p.xz - e.yx, zScroll) - evalReefHeight(p.xz + e.yx, zScroll);
    var n: vec3f = normalize(vec3f(x, 0.082, z));
    var ledge: f32 = step(0.1,dot(rock,rock));
    n = mix(n,rock,ledge);
    var h: f32 = p.z + zScroll;
    var soil: vec3f = vec3f(p.x,p.y,h);
    var pebble: f32 = rockGrain(soil,4.5);
    var ridge: f32 = rockGrain(soil,2.75);
    soil += (pebble-0.5)*vec3f(0.107,0.131,0.19)+vec3f(0.091*(ridge-0.5));
    var pebbles: f32 = rockGrain(soil,7.0);
    var ridges: f32 = rockGrain(soil,15.25);
    var barnacle: f32 = rockGrain(soil,22.5);
    var silt: f32 = rockGrain(soil,91.0);
    var pores: f32 = rockGrain(soil,47.0);
    var crust: f32 = smoothstep(0.54, 0.78, 0.68 * barnacle + 0.34 * silt);
    n = normalize(n+vec3f(0.91*pebbles-0.455,0.71*ridges-0.355,0.91*barnacle-0.455));
    n = normalize(n + vec3f(0.42 * (pores - 0.5), 0.58 * crust, 0.44 * (a.w - 0.5)));
    var bank: f32 = smoothstep(0.65, 2.05, abs(p.x - reefCenterX(h)) + 0.35 * a.y);
    n = normalize(mix(vec3f(0.0, 1.0, 0.0), n, 0.55 + 0.45 * bank));

    var troughRock: vec3f = vec3f(0.043,0.047,0.041) * (0.68 + 0.48 * silt);
    var slate: vec3f = mix(vec3f(0.014, 0.024, 0.030), vec3f(0.088, 0.058, 0.046), sat(a.y));
    var turf: f32 = smoothstep(0.36, 0.74, a.w * 0.48 + 0.52 * barnacle) * smoothstep(0.08, 0.75, n.y);
    var turfCol: vec3f = mix(vec3f(0.038, 0.056, 0.014), vec3f(0.171,0.191,0.059), silt);
    slate = mix(slate, turfCol, turf * 0.84);
    slate += vec3f(0.191,0.097,0.113) * crust * (0.45 + 0.55 * bank);
    var lichen: f32 = 0.39*pebbles+0.61*rockGrain(soil,11.5);
    var fleck: f32 = rockGrain(soil,58.0);
    var red: f32 = smoothstep(0.539,0.701,0.59*lichen+0.41*fleck);
    slate *= 0.63+0.51*lichen;
    slate += vec3f(0.211,0.067,0.041)*red*crust;
    var color: vec3f = mix(troughRock, slate, bank);

    var grain: f32 = 0.24 + 0.92 * silt + 0.36 * pores;
    var occlusion: f32 = (1.0 - 0.68 * (1.0 - a.z) * (0.35 + 0.65 * bank)) * (0.58 + 0.42 * sat(n.y));
    var sr: f32 = 0.46 + 1.05 * uniforms.sunrays;
    var light: vec3f = sunlight();
    var nl: f32 = sat(dot(n, light));
    var sky: f32 = 0.28 + 0.72 * sat(n.y);
    var clear: f32 = smoothstep(-0.34, 0.24, p.y + 0.61 * light.y - evalReefHeight(p.xz + 0.61 * light.xz, zScroll));
    var caust: vec3f = evalJacobianCaustics(p, zScroll, t) * (0.48 + 0.52 * barnacle);
    var depthFade: f32 = exp(-max(0.0, p.z) * 0.055);
    var vis: f32 = transmission(p);
    var beam: f32 = (0.39+1.71*vis)*sr * (0.20 + 0.80 * clear) * (0.24 * sky + 0.76 * nl);
    var illum: vec3f = vec3f(0.153,0.207,0.231) * (0.44 + sky) + beam * (vec3f(0.16, 0.22, 0.18) + caust * vec3f(0.591,0.793,0.613) * depthFade);
    // Feeding marks, encrusting algae and the pearly rim of a colony.
    var mat: f32 = 0.63*ridge+0.37*pebble;
    var edge: f32 = 0.69*mat+0.23*barnacle+0.079*silt;
    var bloom: f32 = smoothstep(0.55,0.71,edge);
    var circles: f32 = exp(-sq((edge-0.611)*71.3));
    color = mix(color,vec3f(0.181,0.067,0.079)*(0.23+0.91*pores),bloom*bank);
    color += vec3f(0.31,0.31,0.163)*circles*bank*(0.23+0.37*silt);
    var detail: f32 = 0.391+0.97*barnacle+0.31*sq(silt);
    color *= detail;
    var bounce: f32 = sat(0.17-0.49*n.z+0.47*n.y);
    illum += vec3f(0.161,0.29,0.267)*bounce*(0.41+0.79*sat(a.y));
    var crevice: f32 = sat(0.5+(p.y-evalReefHeight(p.xz+0.21*n.xz,zScroll))*2.3);
    var life: f32 = smoothstep(0.37,0.67,0.61*lichen+0.391*fleck+0.11*n.y);
    var grass: vec3f = vec3f(0.081,0.111,0.031)*sq(fleck);
    color = mix(color,grass,0.39*life*bank);
    illum += vec3f(0.31,0.33,0.291)*vis*crevice*sq(sky);
    var contact: f32 = smoothstep(-0.04,0.33,p.y-a.x);
    var mineral: f32 = pebble;
    var mantle: f32 = smoothstep(0.43,0.73,0.391*mineral+0.471*lichen+0.211*fleck);
    var seam: f32 = exp(-sq((0.37+0.18*pores-mineral)*69.0));
    color *= (0.37+0.93*mineral)*(1.0-0.49*seam);
    color += vec3f(0.193,0.031,0.051)*mantle*crust;
    occlusion *= (0.31+0.69*max(bank,ledge))*(1.0-ledge*0.77*(1.0-contact));
    var growth: f32 = smoothstep(0.461,0.69,0.37*pebbles+0.31*ridges+0.21*pores+0.191*barnacle+0.057*n.y);
    var scrub: vec3f = vec3f(0.151,0.141,0.029)*(0.19+1.31*fleck);
    color = mix(color,scrub,0.59*growth*bank);
    illum += vec3f(0.537,0.451,0.217)*sat(sky)*nl*growth*bank*min(1.0,vis+0.19);
    illum *= 0.491+0.707*sq(sky);
    var dark: f32 = smoothstep(0.277,0.771,0.57*pebbles+0.431*ridge);
    var surface: f32 = 0.471*pebbles+0.17*ridges+0.269*barnacle+0.09*pores;
    color *= 0.431+1.59*sq(sat(surface));
    color += vec3f(0.039,0.017,0.021)*dark*sq(fleck);
    var glint: f32 = pow(sat(dot(reflect(ray, n), light)), 22.0);
    return color * illum * grain * occlusion + vec3f(0.061,0.107,0.091) * glint * pores * beam * 0.65;
}

fn seascapeCapillaryGrad(xzW: vec2f, t: f32) -> vec2f {
    var g: vec2f = vec2f(0.0);
    var k1: vec2f = vec2f(3.7, 4.4505896);
    g += k1 * (cos(dot(k1, xzW) - 2.0 * t + 0.4) * (0.044 / 5.78756));
    var k2: vec2f = vec2f(-5.3, 6.0213859);
    g += k2 * (cos(dot(k2, xzW) + 3.0 * t + 1.3) * (0.036 / 8.02166));
    var k3: vec2f = vec2f(8.1, -7.5921822);
    g += k3 * (cos(dot(k3, xzW) - 4.0 * t + 2.5) * (0.028 / 11.10186));
    var k4: vec2f = vec2f(-11.2, -9.6865773);
    g += k4 * (cos(dot(k4, xzW) + 5.0 * t + 0.9) * (0.022 / 14.80776));
    return g;
}

fn seascape(eye: vec3f, ray: vec3f, t: f32, zScroll: f32, st: f32) -> vec3f {
    var sr: f32 = 0.52 + 0.82 * sat(uniforms.sunrays);
    var clar: f32 = sat(uniforms.clarity);

    var deepCol: vec3f = mix(vec3f(0.003, 0.028, 0.048), vec3f(0.007, 0.056, 0.084), clar);
    var midCol: vec3f = mix(vec3f(0.016, 0.145, 0.195), vec3f(0.036, 0.265, 0.315), clar);
    var zenCol: vec3f = vec3f(0.105, 0.42, 0.49) * sr;
    var col: vec3f = mix(deepCol, midCol, smoothstep(-0.32, 0.14, ray.y));
    col = mix(col, zenCol, smoothstep(0.10, 0.68, ray.y));

    if (!rigChanged()) {
        if (st < 53.5) {
            var sp: vec3f = eye + ray * st;
            var xzW: vec2f = vec2f(sp.x, sp.z + zScroll);
            var hg: vec3f = waveAt(xzW * 0.375).xyz;
            var hgCap: vec3f = waveAt(1.125 * xzW + vec2f(0.41, 0.0)).xyz * 0.32;
            var microX: f32 = (noise2Z(vec2f(sp.x * 8.5 - 0.3 * sin(t), xzW.y * 8.0), 192.0) - 0.5) * 0.30;
            var microZ: f32 = (noise2Z(vec2f(sp.x * 8.5 + 0.3 * cos(t), xzW.y * 8.0), 192.0) - 0.5) * 0.30;
            var nUp: vec3f = normalize(vec3f(-(hg.y * 1.08 + hgCap.y * 0.58 + microX), 1.0, -(hg.z * 1.08 + hgCap.z * 0.58 + microZ)));
            var nUnder: vec3f = -nUp;

            var eta: f32 = 1.3333;
            var cosI: f32 = sat(dot(-ray, nUnder));
            var c2: f32 = 1.0 - eta * eta * max(0.0, 1.0 - cosI * cosI);
            var sAir: vec3f = airSun();

            var reflRay: vec3f = reflect(ray, nUnder);
            var kelpRefl: f32 = smoothstep(0.24, 0.76, noise2Z(vec2f(sp.x * 1.0, xzW.y * 1.0), 24.0));
            var surfCaust: f32 = evalCausticScalarAt(xzW + reflRay.xz * 1.8, 2.0);
            var tirBase: vec3f = mix(vec3f(0.005, 0.056, 0.092), vec3f(0.036, 0.245, 0.295), sat(0.26 + 0.74 * sat(-reflRay.y)));
            tirBase = mix(tirBase, vec3f(0.042, 0.145, 0.068), kelpRefl * 0.58 * (1.0 - smoothstep(0.18, 0.62, cosI)));
            var waveRelief: f32 = sat(dot(nUp, normalize(vec3f(-0.32, 0.58, 0.74))));
            var silverCrest: f32 = pow(max(0.0001, waveRelief), 4.2) * (0.42 + 0.58 * surfCaust);
            tirBase += vec3f(0.48, 0.84, 0.86) * silverCrest * 0.96 * sr + vec3f(0.04, 0.24, 0.28) * surfCaust * 0.22 * sr;

            var cosT: f32 = sqrt(max(0.0, c2));
            var airRay: vec3f = normalize(eta * ray + (eta * cosI - cosT) * nUnder);
            var snellTrans: f32 = smoothstep(0.0, 0.11, c2) * (1.0 - pow(max(0.0001, 1.0 - cosT), 4.2));

            // Soft rippled sunlit Snell window (compressed peak eliminates clipped white blotch).
            var sunAlign: f32 = sat(dot(airRay, sAir));
            var skyDome: vec3f = mix(vec3f(0.075, 0.38, 0.52), vec3f(0.32, 0.78, 0.88), smoothstep(0.05, 0.82, airRay.y));
            var sunHalo: f32 = pow(max(0.0001, sunAlign), 8.0) * 0.88 + pow(max(0.0001, sunAlign), 42.0) * 1.85;
            var rippleMod: f32 = 0.68 + 0.32 * surfCaust;
            var skyCol: vec3f = (skyDome + vec3f(1.06, 1.10, 0.98) * sunHalo * rippleMod) * (sr / (1.0 + 0.58 * sunHalo));
            var crestGlint: f32 = pow(max(0.0001, sat(dot(reflect(-sAir, nUp), -ray))), 38.0) * 0.68 * sr;

            var surfCol: vec3f = mix(tirBase, skyCol, sat(snellTrans)) + vec3f(0.76, 0.92, 0.93) * crestGlint * 0.42;
            var distAtten: f32 = exp(-max(0.0, st - 5.0) * mix(0.042, 0.022, clar));
            var angleFade: f32 = smoothstep(0.022, 0.12, ray.y);
            col = mix(col, surfCol, sat(distAtten * angleFade));
        }
        return col;
    }

    var hitT: f32 = st;
    var hasHit: f32 = 0.0;
    if (hitT < 59.5) {
        hasHit = 1.0;
    } else if (ray.y > 0.012 && eye.y < SURF_Y) {
        hitT = (SURF_Y - eye.y) / ray.y;
        if (hitT < 59.5) { hasHit = 1.0; }
    }

    if (hasHit > 0.5) {
        var sp: vec3f = eye + ray * hitT;
        var xzW: vec2f = vec2f(sp.x, sp.z + zScroll);
        var hg: vec3f = waveAt(xzW * 0.375).xyz;
        var hgCap: vec3f = waveAt(1.125 * xzW + vec2f(0.41, 0.0)).xyz * 0.32;
        var capGrad: vec2f = seascapeCapillaryGrad(xzW, t);
        var nUp: vec3f = normalize(vec3f(-(hg.y * 1.08 + hgCap.y * 0.58 + capGrad.x), 1.0, -(hg.z * 1.08 + hgCap.z * 0.58 + capGrad.y)));
        var nUnder: vec3f = -nUp;

        var eta: f32 = 1.3333;
        var cosI: f32 = sat(dot(-ray, nUnder));
        var c2: f32 = 1.0 - eta * eta * max(0.0, 1.0 - cosI * cosI);
        var sAir: vec3f = airSun();

        var reflRay: vec3f = reflect(ray, nUnder);
        var kelpBase: f32 = 0.62 * noise2Z(xzW * 0.75, 18.0) + 0.38 * noise2Z(xzW * 1.5 + vec2f(3.1, 1.7), 36.0);
        var kelpRefl: f32 = smoothstep(0.26, 0.74, kelpBase);
        var surfCaust: f32 = evalCausticScalarAt(xzW + reflRay.xz * 1.8, 2.0);
        var tirBase: vec3f = mix(vec3f(0.006, 0.062, 0.098), vec3f(0.042, 0.262, 0.312), sat(0.28 + 0.72 * sat(-reflRay.y)));
        tirBase = mix(tirBase, vec3f(0.046, 0.152, 0.072), kelpRefl * 0.54 * (1.0 - smoothstep(0.18, 0.62, cosI)));
        var waveRelief: f32 = sat(dot(nUp, normalize(vec3f(-0.32, 0.58, 0.74))));
        var silverCrest: f32 = pow(max(0.0001, waveRelief), 4.2) * (0.42 + 0.58 * surfCaust);
        var backRelief: f32 = sat(dot(nUp, normalize(vec3f(0.26, 0.66, -0.70))));
        var backCrest: f32 = pow(max(0.0001, backRelief), 3.8) * (0.36 + 0.64 * surfCaust);
        tirBase += vec3f(0.48, 0.84, 0.86) * silverCrest * 0.96 * sr;
        tirBase += vec3f(0.24, 0.54, 0.58) * backCrest * 0.52 * sr;
        tirBase += vec3f(0.04, 0.24, 0.28) * surfCaust * 0.24 * sr;

        var cosT: f32 = sqrt(max(0.0, c2));
        var airRay: vec3f = normalize(eta * ray + (eta * cosI - cosT) * nUnder);
        var snellTrans: f32 = smoothstep(0.0, 0.11, c2) * (1.0 - pow(max(0.0001, 1.0 - cosT), 4.2));
        var snellRing: f32 = smoothstep(0.0, 0.10, c2) * (1.0 - smoothstep(0.10, 0.36, c2));

        var sunAlign: f32 = sat(dot(airRay, sAir));
        var cDome: vec2f = airRay.xz / (max(airRay.y, 0.0) + 0.36);
        var cloud1: f32 = noise2(cDome * 1.25 + vec2f(0.12 * sin(t), 0.09 * cos(t)));
        var cRot: vec2f = vec2f(0.8 * cDome.x - 0.6 * cDome.y, 0.6 * cDome.x + 0.8 * cDome.y);
        var cloud2: f32 = noise2(cRot * 2.65 + vec2f(-0.08 * cos(t), 0.11 * sin(t)));
        var cloud: f32 = smoothstep(0.42, 0.80, 0.64 * cloud1 + 0.36 * cloud2) * smoothstep(0.06, 0.38, airRay.y);

        var skyHorizon: vec3f = vec3f(0.19, 0.56, 0.68);
        var skyZenith: vec3f = vec3f(0.065, 0.28, 0.52);
        var skyDome: vec3f = mix(skyHorizon, skyZenith, smoothstep(0.12, 0.88, airRay.y));
        skyDome = mix(skyDome, vec3f(0.56, 0.72, 0.78), cloud * 0.42);
        var slopeLens: f32 = 0.78 + 0.34 * surfCaust + 0.20 * sat(hg.y * 0.9 + hg.z * 0.9 + 0.45);
        var sunHalo: f32 = pow(max(0.0001, sunAlign), 8.0) * 0.88 + pow(max(0.0001, sunAlign), 42.0) * 1.85;
        var rippleMod: f32 = 0.68 + 0.32 * surfCaust;
        var skyCol: vec3f = (skyDome * slopeLens + vec3f(1.06, 1.10, 0.98) * sunHalo * rippleMod) * (sr / (1.0 + 0.58 * sunHalo));
        var crestGlint: f32 = pow(max(0.0001, sat(dot(reflect(-sAir, nUp), -ray))), 38.0) * 0.68 * sr;

        var surfCol: vec3f = mix(tirBase, skyCol, sat(snellTrans));
        surfCol += vec3f(0.18, 0.42, 0.46) * snellRing * (0.55 + 0.45 * surfCaust) * sr;
        surfCol += vec3f(0.76, 0.92, 0.93) * crestGlint * 0.42;
        var distAtten: f32 = exp(-max(0.0, hitT - 5.0) * mix(0.042, 0.022, clar));
        var farFade: f32 = 1.0 - smoothstep(44.0, 59.0, hitT);
        var angleFade: f32 = smoothstep(0.015, 0.11, ray.y);
        col = mix(col, surfCol, sat(distAtten * farFade * angleFade));
    }
    return col;
}
fn canopy(p: vec3f, ray: vec3f, hit: vec4f) -> vec3f {
    var id: i32 = i32(hit.w);
    var a: vec4f = textureLoad(nodeTex,vec2i(id,0),0);
    var b: vec4f = textureLoad(nodeTex,vec2i(id,1),0);
    var x: vec4f = textureLoad(nodeTex,vec2i(id,2),0);
    var y: vec4f = textureLoad(nodeTex,vec2i(id,3),0);
    // Keep the stem and gas bladder in the same period as the blade hit.
    if (ray.z<0.0) {
        var period: f32 = 24.0*floor((p.z-a.z)/24.0+0.5);
        a.z += period;
        b.z += period;
    }
    var u: f32 = hit.y;
    var side: f32 = hit.z;
    var t: f32 = phase();
    var kg: f32 = 0.39+1.111*uniforms.kelpGlow;
    var sr: f32 = 0.5+0.85*uniforms.sunrays;
    var rise: f32 = smoothstep(0.39,8.37,p.y);
    var light: vec3f = sunlight();
    var caust: vec3f = evalJacobianCaustics(p,shiftZ(),t);
    if (side>1.5) {
        var n: vec3f = normalize(p-mix(a.xyz,b.xyz,u)+vec3f(0.00001));
        var color: vec3f = vec3f(0.051,0.039,0.009);
        if (side>2.5) {
            var center: vec3f = a.xyz+a.w*vec3f(x.x*0.037,0.031,x.y*0.037);
            n = normalize((p-center)*vec3f(1.0,0.411,1.0)+vec3f(0.00001));
            color = vec3f(0.39,0.249,0.019)*kg;
        }
        var edge: f32 = pow(1.0-sat(-dot(n,ray)),3.0);
        var reflection: f32 = pow(sat(dot(reflect(ray,n),light)),41.0);
        return color*(0.23+0.77*rise)*(0.103+1.17*sat(dot(light,n))+edge+0.29*caust.x)+vec3f(0.91,0.83,0.57)*reflection;
    }
    var along: vec3f = normalize(vec3f(x.x*x.z,y.x-2.0*y.y*u,x.y*x.z));
    var across: vec3f = normalize(vec3f(-x.y,x.w,x.x));
    var ripple: f32 = 31.73*u+4.1*side+53.11*y.w+1.31*sin(2.0*t+u*6.17);
    var corrugation: f32 = 0.5+0.5*sin(ripple);
    var n: vec3f = normalize(cross(along,across));
    var g: f32 = sin(11.271*side+3.17*u);
    n = normalize(n+along*(0.39*cos(ripple)+0.19*g)+across*(0.59*side+0.31*g));
    n *= 1.0-2.0*step(0.0,dot(ray,n));
    var l: f32 = sat(dot(n,light));
    var through: f32 = sat(0.37-0.71*dot(n,light));
    var rib: f32 = exp(-sq(side*8.91));
    var speck: f32 = noise2(vec2f(u*23.71+71.17*y.w,side*9.71));
    var lipid: f32 = noise2(vec2f(u*107.0,side*29.0+53.0*y.w));
    var veins: f32 = pow(sat(0.5+0.5*cos(0.37*abs(side)-271.0*u+5.7*abs(side))),4.0);
    var visibility: f32 = transmission(p+0.141*light);
    var gap: f32 = sat(0.21+0.61*y.w+0.19*sin(0.91*p.y+17.0*y.w));
    gap *= 0.093+0.91*visibility;
    var core: vec3f = mix(vec3f(0.007,0.017,0.005),vec3f(0.081,0.067,0.009)*kg,sat(0.19+0.23*corrugation+0.41*l+0.31*rise));
    var back: f32 = (0.231+0.769*rise)*(0.39*abs(side)+0.71*through)*(0.49+0.51*corrugation);
    var c: vec3f = mix(core,vec3f(0.631,0.493,0.063)*kg*sr,sat(back));
    c += vec3f(0.157,0.17,0.11)*caust*(0.29+0.31*l)*sr;
    c *= (0.37+0.63*speck+0.39*lipid+0.11*veins)*(1.0-0.61*rib);
    c *= mix(vec3f(0.017,0.041,0.021),vec3f(1.17,1.049,0.831),gap);
    var glint: f32 = pow(sat(dot(reflect(ray,n),light)),28.0);
    c += vec3f(0.11,0.109,0.067)*glint*(0.17+0.83*visibility)*(0.31+0.69*speck);
    var dew: f32 = smoothstep(0.79,0.937,lipid)*smoothstep(0.57,0.87,speck);
    var scatter: f32 = sat(0.19+0.81*abs(side));
    var sunward: f32 = sat(dot(-n,light));
    c += vec3f(1.13,0.917,0.31)*(0.041*sq(scatter)*through+0.27*dew)*(0.19+visibility)*sr;
    c += vec3f(0.29,0.217,0.061)*kg*visibility*sq(sunward)*rise;
    var line: f32 = hash21(vec2i(vec2f(floor(hit.w/48.0),139.0)));
    c *= (0.631+0.411*line)*(0.81+0.41*sq(abs(side)))+0.41*sq(visibility)*rise;
    var amber: f32 = sq(sat(0.53+0.39*through+0.23*corrugation));
    c += vec3f(0.071,0.051,0.0071)*amber*visibility*kg*sq(abs(side));
    var trim: f32 = smoothstep(0.87,0.991,abs(side));
    c += trim*vec3f(0.091,0.059,0.011)*sat(visibility+rise)*through;
    if (id>=1920) { c *= vec3f(2.71,2.31,1.371); }
    var pore: f32 = noise2(vec2f(201.0*u+13.0*side,93.0*side+7.13*y.w));
    c *= 0.57+0.57*pore+0.27*sq(lipid);
    var wax: f32 = smoothstep(0.73,0.91,0.511*lipid+0.51*pore);
    c += vec3f(0.37,0.35,0.29)*wax*(0.33+0.67*visibility)*rise;
    c += vec3f(0.17,0.129,0.037)*sat(0.23+0.79*visibility)*sq(l)*kg*lipid;
    return c;
}
fn firstBit(mask: u32) -> i32 {
    return i32(bitcast<u32>(f32(mask&(~mask+1u)))>>23u)-127;
}
fn tileAt(ray: vec3f) -> vec2i {
    if (rigChanged()) {
        let slope = ray.xy/(abs(ray.xy)+vec2f(max(0.0000001,abs(ray.z))));
        var tile = clamp(vec2i((slope+vec2f(1.0))*vec2f(24.0,36.0)),vec2i(0),vec2i(47,71));
        if (ray.z<0.0) { tile.x += 48; }
        return tile;
    }
    var q: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.0000001,ray.z)));
    return clamp(vec2i((q+vec2f(1.0))*vec2f(48.0,36.0)),vec2i(0),vec2i(95,71));
}
// Pack a fish's local frame and the ray in the same units as the body.
fn localFish(p: vec3f, forward: vec3f, up: vec3f, side: vec3f) -> vec3f {
    return vec3f(dot(p,forward),dot(p,up),dot(p,side));
}
fn shoal(eye: vec3f, ray: vec3f, src: vec4f) -> vec4f {
    var around: bool = rigChanged();
    if (uniforms.school<=0.0 || (!around && src.w<3.31)) { return src; }
    var span: f32 = PERIOD_Z;
    if (ray.z<0.0) { span = -span; }
    var tile: vec4f = textureLoad(tileTex,tileAt(ray),0);
    var nearest: vec4f = src;
    var light: vec3f = sunlight();
    for (var k: i32 = 0; k<4; k++) {
        var word: u32 = u32(tile[k]);
        for (var j: i32 = 0; j<24; j++) {
            if (word==0u) { break; }
            var index: i32 = k*24+firstBit(word);
            word = word&(word-1u);
            var id: f32 = f32(index);
            var fish: vec4f = textureLoad(poseTex,vec2i(index,0),0);
            if (around) { fish.z -= span*floor((fish.z-eye.z)/span+3.3/PERIOD_Z); }
            var q: vec3f = (eye-fish.xyz)/fish.w;
            var d: f32 = -dot(q,ray);
            if (length(q+d*ray)>1.81 || (d-1.81)*fish.w>nearest.w) { continue; }
            var head: vec4f = textureLoad(poseTex,vec2i(index,1),0);
            var side: vec3f = normalize(cross(head.xyz,vec3f(0.0,1.0,0.0)));
            var up: vec3f = cross(side,head.xyz);
            var dir: vec3f = localFish(ray,head.xyz,up,side);
            var po: vec3f = localFish(q,head.xyz,up,side);
            var size: f32 = 0.217+0.091*hash21(vec2i(vec2f(id,79.0)));
            var scale: vec3f = vec3f(1.0,1.0/size,6.73);
            var v: vec3f = dir*scale;
            var p: vec3f = po*scale;
            var u: f32 = 1.0/dot(v,v);
            var mid: f32 = -dot(v,p)*u;
            var gap: vec3f = p+mid*v;
            var discrim: f32 = 1.0-dot(gap,gap);
            var hit: f32 = 99.0/fish.w;
            var col: vec3f = vec3f(0.0);
            if (discrim>0.0) {
                hit = mid-sqrt(discrim*u);
                var h: vec3f = p+hit*v;
                var m: vec3f = normalize(h*scale);
                var n: vec3f = head.xyz*m.x+up*m.y+side*m.z;
                var sun: f32 = sat(dot(light,n));
                var gleam: f32 = pow(sat(dot(reflect(ray,n),light)),23.0);
                var sheen: f32 = exp(-sq((h.y-0.039)*9.17));
                var gill: f32 = exp(-sq((h.x-0.37-0.139*h.y*h.y)*43.0));
                var eyeSpot: f32 = exp(-sq((h.x-0.69)*13.71)-sq((h.y-0.197)*4.71));
                var back: vec3f = vec3f(0.009,0.041,0.057);
                var belly: vec3f = vec3f(0.279,0.379,0.397);
                col = mix(belly,back,smoothstep(-0.43,0.73,h.y));
                col *= (0.17+0.73*sun+0.39*sheen)*(1.0-0.63*gill);
                col += vec3f(1.47,1.97,2.231)*gleam+vec3f(0.031,0.061,0.067)*sheen;
                col *= 1.0-0.991*eyeSpot;
            }
            if (around && hit<=0.0) { hit = 99.0/fish.w; }
            var flap: f32 = 0.57*head.w;
            var den: f32 = dir.z+flap*dir.x;
            if (abs(den)>0.0001) {
                var r: f32 = -(po.z+flap*(po.x+0.73))/den;
                var w: vec3f = po+r*dir;
                var fan: f32 = -w.x-0.73;
                if ((!around || r>0.0) && r<hit && fan>0.0 && fan<0.51+0.71*abs(w.y) && abs(w.y)<0.031+0.41*fan) {
                    hit = r;
                    col = vec3f(0.013,0.041,0.057)*(0.79+0.39*abs(head.w));
                }
            }
            var depth: f32 = hit*fish.w;
            if (depth<nearest.w && depth>0.0) {
                nearest = vec4f(col,depth);
            }
        }
    }
    var amount: f32 = smoothstep(0.0,0.19,uniforms.school);
    return vec4f(mix(src.rgb,nearest.rgb,amount),mix(src.w,nearest.w,amount));
}
// A reef outcrop is a main block and two smaller overlapping lobes.
// Clip each ellipsoid against its bedding plane before accepting depth.
fn outcrop(eye: vec3f, ray: vec3f, stop: f32) -> vec4f {
    var around: bool = rigChanged();
    var span: f32 = PERIOD_Z;
    if (ray.z<0.0) { span = -span; }
    var nearClip: f32 = 0.091;
    if (around) { nearClip = 0.0001; }
    var tile: vec4f = textureLoad(tileTex,tileAt(ray)+vec2i(0,72),0);
    var hit: vec4f = vec4f(0.0,0.0,0.0,stop);
    for (var k: i32 = 0; k<4; k++) {
        var word: u32 = u32(tile[k]);
        for (var j: i32 = 0; j<24; j++) {
            if (word==0u) { break; }
            var index: i32 = k*24+firstBit(word);
            word = word&(word-1u);
            var block: vec4f = textureLoad(rootsTex,vec2i(index,2),0);
            if (around) { block.z -= span*floor((block.z-eye.z)/span+3.3/PERIOD_Z); }
            var p: vec3f = (eye-block.xyz)/block.w;
            var along: f32 = -dot(p,ray);
            if (length(p+along*ray)>1.81 || (along-1.81)*block.w>hit.w) { continue; }
            var h: vec4f = textureLoad(rootsTex,vec2i(index,3),0);
            var axis: vec2f = vec2f(cos(6.28*h.w),sin(6.28*h.w));
            var plane: vec3f = normalize(vec3f(axis.x,0.69+1.73*h.x,axis.y));
            for (var i: i32 = 0; i<3; i++) {
                var v: vec3f = p;
                var scale: vec3f = vec3f(1.13,1.271-0.47*h.x,1.17+0.231*h.w);
                if (i==1) {
                    v -= vec3f(0.751*axis.x,0.19,0.751*axis.y);
                    scale = vec3f(1.57,1.31+1.37*h.y,1.81);
                }
                if (i==2) {
                    v += vec3f(0.531*axis.y,-0.491,-0.531*axis.x);
                    scale = vec3f(2.37,1.29+0.537*h.z,1.71);
                }
                var dir: vec3f = ray*scale;
                var o: vec3f = v*scale;
                var s: f32 = 1.0/dot(dir,dir);
                var a: f32 = -dot(o,dir)*s;
                var q: vec3f = o+a*dir;
                var b: f32 = 1.0-dot(q,q);
                if (b<=0.0) { continue; }
                var r: f32 = sqrt(s*b);
                var d: f32 = a-r;
                var u: vec3f = o+d*dir;
                var n: vec3f = u;
                var gap: f32 = dot(u,plane)-(0.53+0.31*h.z);
                if (gap>0.0) {
                    var l: f32 = -dot(dir,plane);
                    if (l<=0.0 || gap>=2.0*r*l) { continue; }
                    d += gap/l;
                    n = plane;
                }
                var chip: vec3f = normalize(vec3f(-axis.y,0.31+h.w,axis.x));
                var cut: f32 = dot(o+d*dir,chip)-(0.391+0.29*h.y);
                if (cut>0.0) {
                    var l: f32 = -dot(dir,chip);
                    if (l<=0.0 || cut>=(a+r-d)*l) { continue; }
                    d += cut/l;
                    n = chip;
                }
                if (dot(o+d*dir,plane)>0.531+0.31*h.z) { continue; }
                var depth: f32 = d*block.w;
                if (depth>nearClip && depth<hit.w) { hit = vec4f(normalize(n*scale),depth); }
            }
        }
    }
    return hit;
}
fn curtainProfile(q: vec2f) -> f32 {
    var qx: f32 = wrapMod(q.x + 8.0, 16.0) - 8.0;
    var band: f32 = causticAt(vec2f(qx, q.y) * 0.375, 2.693);
    var iris: f32 = exp(-0.131 * sq(qx + 0.53));
    var cone: f32 = smoothstep(0.576, 3.374, band);
    var thin: f32 = causticAt(vec2f(qx * 0.75, q.y * 0.375), 2.417);
    cone *= 0.274 + 1.341 * smoothstep(0.57, 2.271, thin);
    return (0.26 + 0.88 * iris) * (0.017 + cone);
}

fn curtains(eye: vec3f, ray: vec3f, depth: f32, zScroll: f32) -> vec3f {
    var endD: f32 = min(depth, 23.6);
    var origin: vec2f = eye.xz + vec2f(0.0, zScroll) + (9.4 - eye.y) * slopeSun();
    var slope: vec2f = ray.xz - ray.y * slopeSun();

    if (!rigChanged()) {
        if (slope.y <= 0.0) { return vec3f(0.0); }
        var radius: f32 = 0.733 / max(0.19, slope.y);
        var angular: f32 = smoothstep(0.0, 0.137, slope.y);
        var station: f32 = floor(origin.y / 1.2);
        var mieCos: f32 = sat(dot(ray, sunlight()));
        var beams: vec3f = vec3f(0.0);
        for (var i: i32 = 1; i <= 15; i++) {
            var layer: f32 = (station + f32(i)) * 1.2;
            var d: f32 = (layer - origin.y) / max(0.002, slope.y);
            if (d > endD + radius) { break; }
            var h: f32 = 9.4 - eye.y - d * ray.y;
            var q: vec2f = origin + d * slope;
            var u: f32 = clamp(q.x * (1024.0 / 24.0) + 512.0, 0.0, 1023.0);
            var row: i32 = i32(wrapMod(station + f32(i), 20.0));
            var edge: vec2f = textureLoad(shaftTex, vec2i(i32(u), row), 0).xy;
            var cone: f32 = mix(edge.x, edge.y, fract(u));
            var gain: f32 = smoothstep(0.52, 2.21, d);
            gain *= 1.0 - smoothstep(endD - radius, endD + radius, d);
            gain *= (1.0 - smoothstep(14.7, 17.72, layer - origin.y)) * smoothstep(-1.116, 0.855, h);
            var power: f32 = gain * cone * exp(-0.081 * d - 0.197 * abs(h));
            beams += mix(vec3f(0.271, 0.667, 0.751), vec3f(1.11, 1.16, 0.952), exp(-abs(h) * 0.33)) * power;
        }
        return angular * beams * (0.191 + 0.831 * pow(mieCos, 4.0)) * uniforms.sunrays;
    }

    var sx: f32 = abs(slope.x);
    var sy: f32 = abs(slope.y);
    var sLen: f32 = sqrt(sx * sx + sy * sy);
    var invSLen: f32 = 1.0 / max(0.001, sLen);
    var wZ: f32 = smoothstep(0.0, 0.14, sy) * (sy * invSLen);
    var wX: f32 = smoothstep(0.0, 0.14, sx) * (sx * invSLen);
    var wSun: f32 = 1.0 - smoothstep(0.08, 0.40, sLen);
    var beams: vec3f = vec3f(0.0);

    if (wZ > 0.001) {
        var dirZ: f32 = 1.0;
        var stationZ: f32 = floor(origin.y / 1.2);
        if (slope.y < 0.0) {
            dirZ = -1.0;
            stationZ = ceil(origin.y / 1.2);
        }
        var radiusZ: f32 = 0.733 / max(0.19, sy);
        var sumZ: vec3f = vec3f(0.0);
        for (var i: i32 = 1; i <= 15; i++) {
            var layer: f32 = (stationZ + dirZ * f32(i)) * 1.2;
            var d: f32 = (layer - origin.y) / (dirZ * max(0.002, sy));
            if (d > endD + radiusZ) { break; }
            var h: f32 = 9.4 - eye.y - d * ray.y;
            var q: vec2f = origin + d * slope;
            var cone: f32 = curtainProfile(q);
            var gain: f32 = smoothstep(0.52, 2.21, d);
            gain *= 1.0 - smoothstep(endD - radiusZ, endD + radiusZ, d);
            gain *= (1.0 - smoothstep(14.7, 17.72, d * sLen)) * smoothstep(-1.116, 0.855, h);
            var power: f32 = gain * cone * exp(-0.081 * d - 0.197 * abs(h));
            sumZ += mix(vec3f(0.271, 0.667, 0.751), vec3f(1.11, 1.16, 0.952), exp(-abs(h) * 0.33)) * power;
        }
        beams += sumZ * wZ;
    }

    if (wX > 0.001) {
        var dirX: f32 = 1.0;
        var stationX: f32 = floor(origin.x / 1.2);
        if (slope.x < 0.0) {
            dirX = -1.0;
            stationX = ceil(origin.x / 1.2);
        }
        var radiusX: f32 = 0.733 / max(0.19, sx);
        var sumX: vec3f = vec3f(0.0);
        for (var i: i32 = 1; i <= 15; i++) {
            var layer: f32 = (stationX + dirX * f32(i)) * 1.2;
            var d: f32 = (layer - origin.x) / (dirX * max(0.002, sx));
            if (d > endD + radiusX) { break; }
            var h: f32 = 9.4 - eye.y - d * ray.y;
            var q: vec2f = origin + d * slope;
            var cone: f32 = curtainProfile(q);
            var gain: f32 = smoothstep(0.52, 2.21, d);
            gain *= 1.0 - smoothstep(endD - radiusX, endD + radiusX, d);
            gain *= (1.0 - smoothstep(14.7, 17.72, d * sLen)) * smoothstep(-1.116, 0.855, h);
            var power: f32 = gain * cone * exp(-0.081 * d - 0.197 * abs(h));
            sumX += mix(vec3f(0.271, 0.667, 0.751), vec3f(1.11, 1.16, 0.952), exp(-abs(h) * 0.33)) * power;
        }
        beams += sumX * wX;
    }

    if (wSun > 0.001) {
        var span: f32 = min(endD, 14.0);
        var stepD: f32 = span / 6.0;
        var sumSun: vec3f = vec3f(0.0);
        for (var i: i32 = 0; i < 6; i++) {
            var d: f32 = (f32(i) + 0.5) * stepD;
            var h: f32 = 9.4 - eye.y - d * ray.y;
            var q: vec2f = origin + d * slope;
            var cone: f32 = curtainProfile(q);
            var gain: f32 = smoothstep(0.52, 2.21, d);
            gain *= 1.0 - smoothstep(endD - 0.8, endD + 0.8, d);
            gain *= (1.0 - smoothstep(14.7, 17.72, d)) * smoothstep(-1.116, 0.855, h);
            var power: f32 = gain * cone * exp(-0.081 * d - 0.197 * abs(h)) * (stepD / 1.2);
            sumSun += mix(vec3f(0.271, 0.667, 0.751), vec3f(1.11, 1.16, 0.952), exp(-abs(h) * 0.33)) * power;
        }
        beams += sumSun * wSun * 0.85;
    }

    var rawCos: f32 = dot(ray, sunlight());
    var mieCos: f32 = sat(rawCos);
    var backCos: f32 = sat(-rawCos);
    var phaseGain: f32 = 0.36 + 0.66 * sq(sq(mieCos)) + 0.14 * sq(backCos);
    return beams * phaseGain * uniforms.sunrays;
}
fn waterColor(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, surfHitT: f32) -> vec3f {
    var sr: f32 = sat(uniforms.sunrays);
    var fogDepth: f32 = min(depth, 28.0);
    var fogRate: f32 = mix(0.091, 0.039, uniforms.clarity);
    var fog: f32 = 1.0 - exp(-max(0.0, fogDepth - 1.5) * fogRate);

    if (!rigChanged()) {
        var isSurface: f32 = (1.0 - smoothstep(15.0, 39.0, surfHitT)) * smoothstep(surfHitT - 0.6, surfHitT - 0.05, depth) * smoothstep(0.03, 0.15, ray.y);
        var farHorizon: f32 = smoothstep(14.71, 17.81, depth) * (1.0 - isSurface * 0.83);
        var waterFog: vec3f = mix(vec3f(0.003, 0.029, 0.034), vec3f(0.043, 0.179, 0.149) * (0.51 + 0.51 * sr), sat(ray.y * 1.31 + 0.211));
        var scatter: f32 = sat(max(fog * (1.0 - isSurface * 0.73), farHorizon));
        waterFog += vec3f(0.011, 0.021, 0.023) * smoothstep(0.031, 0.221, ray.y);
        var c: vec3f = mix(col, waterFog, scatter);
        var peak: f32 = exp(-sq((ray.x - 0.073) * 3.73));
        var aperture: f32 = (0.11 + 0.89 * peak) * smoothstep(0.11, 0.571, ray.y);
        var light: vec3f = vec3f(0.571, 0.679, 0.63) * sr * aperture * sat((depth - 2.0) * 0.11);
        c += light * (0.19 + 0.17 * isSurface);
        c += vec3f(0.011, 0.131, 0.143) * peak * sq(scatter) * exp(-sq((ray.y - 0.169) * 4.91));
        var shafts: vec3f = curtains(eye, ray, depth, shiftZ());
        var edge: f32 = smoothstep(0.15, 0.73, abs(ray.x));
        var endPos: vec3f = eye + ray * min(depth, 11.0);
        var canopy: f32 = transmission(endPos);
        var cover: f32 = 1.0 - 0.67 * edge * smoothstep(4.0, 13.0, depth) * sat(1.051 - 0.43 * canopy);
        return c * cover + shafts * (0.57 + 0.413 * canopy);
    }

    var isSurface: f32 = (1.0 - smoothstep(15.0, 44.0, surfHitT)) * smoothstep(surfHitT - 0.6, surfHitT - 0.05, depth) * smoothstep(0.015, 0.12, ray.y);
    var farHorizon: f32 = smoothstep(14.71, 17.81, depth) * (1.0 - isSurface * 0.83);
    var waterFog: vec3f = mix(vec3f(0.003, 0.029, 0.034), vec3f(0.043, 0.179, 0.149) * (0.51 + 0.51 * sr), sat(ray.y * 1.31 + 0.211));
    var scatter: f32 = sat(max(fog * (1.0 - isSurface * 0.73), farHorizon));
    waterFog += vec3f(0.011, 0.021, 0.023) * smoothstep(0.031, 0.221, ray.y);
    var c: vec3f = mix(col, waterFog, scatter);

    var sunAlign: f32 = sat(dot(ray, sunlight()));
    var sunGlow: f32 = sunAlign * sq(sunAlign);
    var navePeak: f32 = exp(-sq((ray.x - 0.073) * 3.2)) * smoothstep(0.05, 0.55, abs(ray.z));
    var dirPeak: f32 = max(sunGlow, 0.68 * navePeak);
    var upBand: f32 = smoothstep(0.08, 0.52, ray.y) * (1.0 - 0.76 * smoothstep(0.56, 0.86, ray.y));
    var aperture: f32 = (0.24 + 0.62 * dirPeak) * upBand;
    var light: vec3f = vec3f(0.52, 0.66, 0.64) * sr * aperture * sat((depth - 2.0) * 0.11);
    c += light * (0.20 + 0.10 * isSurface);
    var horizonGlow: f32 = 0.42 + 0.58 * dirPeak;
    c += vec3f(0.011, 0.131, 0.143) * horizonGlow * sq(scatter) * exp(-sq((ray.y - 0.169) * 4.91));

    var shafts: vec3f = curtains(eye, ray, depth, shiftZ());
    var endPos: vec3f = eye + ray * min(depth, 11.0);
    var canopy: f32 = transmission(endPos);
    var cover: f32 = 1.0 - 0.26 * smoothstep(4.0, 13.0, depth) * sq(sat(1.0 - canopy)) * (1.0 - isSurface);
    return c * cover + shafts * (0.57 + 0.413 * canopy);
}
// The camera passes through finite layers of drifting marine snow.
fn driftingSnow(eye: vec3f, ray: vec3f, depth: f32, crosswise: bool, elevation: f32) -> vec3f {
    var t: f32 = phase();
    var z: f32 = shiftZ()+eye.z;
    if (crosswise) { z = eye.z; }
    var sum: f32 = 0.0;
    for (var i: i32 = 0; i<7; i++) {
        var row: f32 = floor(z/1.5)+f32(i)+1.0;
        if (ray.z<0.0) { row = ceil(z/1.5)-f32(i)-1.0; }
        var k: f32 = wrapMod(row,16.0);
        var d: f32 = abs(1.5*row-z)/max(0.01,abs(ray.z));
        if (d>depth+0.19) { break; }
        var p: vec2f = (eye.xy+ray.xy*d)*3.37+vec2f(0.21*sin(t+3.71*k),0.26*cos(t+4.71*k));
        var seed: vec2f = floor(p)+vec2f(k*71.0,197.0);
        if (crosswise) {
            p.x = (eye.x+ray.x*d+shiftZ())*3.375+0.21*sin(t+3.71*k);
            seed = vec2f(wrapMod(floor(p.x),81.0)+k*71.0,floor(p.y)+293.0);
        }
        var a: f32 = hash21(vec2i(seed));
        if (a<0.723) { continue; }
        var pos: vec2f = vec2f(hash21(vec2i(seed+vec2f(17.0))),hash21(vec2i(seed+vec2f(33.0))));
        var q: vec2f = fract(p)-vec2f(0.19)-0.62*pos;
        var appear: f32 = smoothstep(0.41,1.51,d);
        var edge: f32 = smoothstep(-0.19,0.11,depth-d)*(1.0-smoothstep(7.7,10.43,d));
        var r: f32 = 0.011+0.051*sq(1.0-appear)+0.00371*d;
        var lit: f32 = sat(0.43+0.39*sin(3.0*t+11.31*a)+0.27*elevation);
        sum += exp(-dot(q,q)/sq(r))*lit*appear*edge;
    }
    return vec3f(0.511,0.779,0.63)*sum*uniforms.plankton*(0.39+0.91*uniforms.sunrays);
}
// Cross the transverse particle layers as the longitudinal layers turn edge-on.
fn snow(eye: vec3f, ray: vec3f, depth: f32) -> vec3f {
    var drift: vec3f = driftingSnow(eye,ray,depth,false,ray.y);
    if (rigChanged() && abs(ray.z)<0.42) {
        var turn: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
        var weight: f32 = smoothstep(0.0,0.27,turn+abs(rigFov()-1.0))*(1.0-smoothstep(0.16,0.42,abs(ray.z)));
        var lateral: f32 = smoothstep(0.41,0.81,abs(ray.x));
        var crossDrift: vec3f = vec3f(0.0);
        if (lateral<1.0) { crossDrift += (1.0-lateral)*driftingSnow(eye.zxy,ray.zxy,depth,true,ray.y); }
        if (lateral>0.0) { crossDrift += lateral*driftingSnow(eye.zyx,ray.zyx,depth,true,ray.y); }
        drift = mix(drift,crossDrift,weight);
    }
    return drift;
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var dims: vec2i = vec2i(textureDimensions(waterTex,0));
    var ij: vec2i = min(vec2i(uv*vec2f(dims)),dims-vec2i(1));
    var w: vec2f = textureLoad(waterTex,ij,0).xy;
    var leaf: vec4f = textureLoad(weaveTex,ij,0);
    var c: vec3f = vec3f(0.0);
    var rock: vec4f = outcrop(eye,ray,leaf.x);
    if (leaf.w>=0.0 && rock.w==leaf.x) { c = canopy(eye+ray*leaf.x,ray,leaf); }
    else if (rock.w<w.y) { c = shadeReef(eye+ray*rock.w,ray,shiftZ(),phase(),rock.xyz); }
    else { c = seascape(eye,ray,phase(),shiftZ(),w.y); }
    var hit: vec4f = shoal(eye,ray,vec4f(c,rock.w));
    // When the kelp recedes into the haze, recover the liquid column
    // to the next interface before integrating the beams.
    if (hit.w>14.0 && leaf.w>=0.0 && hit.w==leaf.x) {
        var fade: f32 = smoothstep(14.0,17.73,hit.w);
        var fog: vec3f = vec3f(0.0);
        if (w.y<=w.x) { fog = seascape(eye,ray,phase(),shiftZ(),w.y); }
        hit = mix(hit,vec4f(fog,min(w.x,w.y)),fade);
    }
    var col: vec3f = waterColor(eye,ray,hit.rgb,hit.w,w.y);
    return vec4f(max(col+snow(eye,ray,hit.w),vec3f(0.0)),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
