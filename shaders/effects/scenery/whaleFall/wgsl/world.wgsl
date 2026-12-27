// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    erosion: f32,
    vents: f32,
    current: f32,
    plumes: f32,
    sunlight: f32,
    focus: f32,
    snow: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;
@group(0) @binding(2) var faunaTex: texture_2d<f32>;
@group(0) @binding(3) var tilesTex: texture_2d<f32>;
@group(0) @binding(4) var waveTex: texture_2d<f32>;
@group(0) @binding(5) var fluxTex: texture_2d<f32>;
@group(0) @binding(6) var raysTex: texture_2d<f32>;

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

fn raysLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(raysTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(raysTex,a,0),textureLoad(raysTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(raysTex,a+vec2i(0,1),0),textureLoad(raysTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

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

fn whaleView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = tau();
    var z: f32 = 3.091*uniforms.approach-0.49;
    var x: f32 = 0.964*(uniforms.travel-0.29)+0.137*sin(2.0*t)-0.101*z;
    return vec3f(x,0.931+0.672*uniforms.altitude+0.057*sin(3.0*t),z);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.8);
    eye = clamp(eye,vec3f(-6.0,0.7,-10.0),vec3f(6.0,8.0,22.0));
    // Keep a low lens outside the port-side chimney.
    var abeam: f32 = (1.0-smoothstep(1.61,3.17,abs(eye.z-10.05)))*(1.0-smoothstep(5.57,6.77,eye.y));
    eye.x = max(eye.x,-6.0+1.04*abeam);
    var axis: f32 = 3.931*cos(0.143*eye.z+0.271)-2.031;
    var slope: f32 = -0.024*eye.z+0.127*sin(1.237*eye.z);
    var bank: f32 = smoothstep(1.59,4.31,abs(eye.x-axis+0.111*eye.z));
    eye.y = mix(eye.y,max(eye.y,slope+0.541+0.741*bank),whaleView());
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tau();
    var tall: f32 = 1.0-smoothstep(0.57,1.45,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.19);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.049*sin(t)-0.021*cos(2.0*t));
    var yz: vec2f = turn(vec2f(p.y,0.938-0.194*tall),0.118+0.058*uniforms.altitude-0.051*sin(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.011+0.103*uniforms.approach-0.069*sin(t));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn spine(z: f32) -> f32 {
    return 3.931*cos(0.143*z+0.271)-2.031;
}
fn trench(z: f32) -> f32 {
    return -0.024*z+0.127*sin(1.237*z);
}
fn smoothMin(a: f32, b: f32, r: f32) -> f32 {
    var h: f32 = max(r-abs(a-b),0.0);
    return min(a,b)-0.25*h*h/r;
}

fn sandSample(g: vec2f) -> vec4f {
    var a: vec2i = vec2i(floor(g))+vec2i(256,768);
    var f: vec2f = fract(g);
    var lo: vec4f = mix(textureLoad(bedTex,a,0),textureLoad(bedTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(bedTex,a+vec2i(0,1),0),textureLoad(bedTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}
fn seabed(p: vec2f) -> vec4f {
    var track: f32 = p.y;
    if (p.y< -1.1) { track = -p.y-2.2; }
    var g: vec2f = vec2f(383.5+p.x/(0.0123+0.0041*track),log(0.5*(track+3.1))/0.00489-0.5);
    var old: vec2f = clamp(g,vec2f(0.0),vec2f(766.99,702.99));
    if (p.y< -1.1) { old = vec2f(clamp(383.5+p.x/0.00779,0.0,766.99),0.0); }
    var live: f32 = whaleView();
    if (live<=0.0 || (p.y>=-1.1 && g.x==old.x && g.y==old.y)) { return sandSample(old); }
    if (p.y< -1.1) { g.y = -1.0-g.y; }
    var col: f32 = g.x-383.5;
    var side: f32 = max(0.0,abs(col)-383.5);
    g.x -= sign(col)*side*side/(261.0+side);
    var bed: vec4f = sandSample(clamp(g,vec2f(-256.0,-768.0),vec2f(1022.99,766.99)));
    if (live>=1.0) { return bed; }
    return mix(sandSample(old),bed,live);
}

fn hazeNoise(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn whaleHash3(p: vec3i) -> f32 {
    var h: u32 = (u32(p.x) * 1597334677u) ^ (u32(p.y) * 3812015801u) ^ (u32(p.z) * 2798796415u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn whaleNoise3(p: vec3f) -> f32 {
    var i: vec3f = floor(p);
    var f: vec3f = fract(p);
    f = f * f * (vec3f(3.0) - 2.0 * f);
    var n00: f32 = mix(whaleHash3(vec3i(i)), whaleHash3(vec3i(i + vec3f(1.0, 0.0, 0.0))), f.x);
    var n10: f32 = mix(whaleHash3(vec3i(i + vec3f(0.0, 1.0, 0.0))), whaleHash3(vec3i(i + vec3f(1.0, 1.0, 0.0))), f.x);
    var n01: f32 = mix(whaleHash3(vec3i(i + vec3f(0.0, 0.0, 1.0))), whaleHash3(vec3i(i + vec3f(1.0, 0.0, 1.0))), f.x);
    var n11: f32 = mix(whaleHash3(vec3i(i + vec3f(0.0, 1.0, 1.0))), whaleHash3(vec3i(i + vec3f(1.0, 1.0, 1.0))), f.x);
    return mix(mix(n00, n10, f.y), mix(n01, n11, f.y), f.z);
}

fn whaleFbm3(q: vec3f) -> f32 {
    var p: vec3f = q;
    var a: f32 = 0.52;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a * whaleNoise3(p);
        p = vec3f(
            1.62 * p.x - 1.18 * p.z,
            1.94 * p.y + 0.36 * p.x + 0.34 * p.z,
            1.18 * p.x + 1.62 * p.z
        ) + vec3f(5.31, 3.17, 7.13);
        a *= 0.5;
    }
    return v;
}

fn marine(c: vec3f, d: f32) -> vec3f {
    var absorption: vec3f = exp(-vec3f(0.147,0.091,0.059)*d);
    var haze: vec3f = vec3f(0.0007,0.081,0.177)*(1.0-exp(-0.16*d))*smoothstep(0.39,5.17,d);
    return c*absorption+haze;
}

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
fn airSun() -> vec3f { return normalize(vec3f(0.142,0.747,1.0)); }
fn subSun() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75); }
fn slopeSun() -> vec2f { return subSun().xz/subSun().y; }
fn seaUV(p: vec2f) -> vec2f {
    return (fract(p/vec2f(6.0,9.0))*vec2f(384.0,576.0)+vec2f(1.0))/vec2f(386.0,578.0);
}

fn waveAt(p: vec2f) -> vec4f { return waveLinear(seaUV(p)); }

fn causticAt(p: vec2f, depth: f32) -> f32 {
    var uv: vec2f = (fract(p/vec2f(6.0,9.0))*vec2f(240.0,360.0)+vec2f(1.0))/vec2f(242.0,362.0);
    var flux: vec2f = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.29,3.227,depth));
}

// Search across the visible displacement interval before refining the
// first crossing. A nearer crest can hide the underside of the next one.
fn seaHitRest(eye: vec3f, ray: vec3f) -> f32 {
    if (ray.y<0.035) { return 25.0; }
    var nearD: f32 = (3.456-0.322-eye.y)/ray.y;
    var farD: f32 = min(14.1,(3.456+0.322-eye.y)/ray.y);
    if (nearD>farD) { return 25.0; }
    var a: f32 = nearD;
    var b: f32 = nearD;
    var found: bool = false;
    for (var j: i32 = 1; j<=18; j++) {
        b = mix(nearD,farD,f32(j)/18.0);
        var p: vec3f = eye+ray*b;
        if (p.y>3.456+waveAt(p.xz).x) { found = true; break; }
        a = b;
    }
    if (!found) { return 25.0; }
    for (var j: i32 = 0; j<6; j++) {
        var mid: f32 = (a+b)*0.5;
        var p: vec3f = eye+ray*mid;
        if (p.y>3.456+waveAt(p.xz).x) { b = mid; } else { a = mid; }
    }
    return 0.5*(a+b);
}

fn seaHitWorld(eye: vec3f, ray: vec3f) -> f32 {
    if (ray.y <= 0.002) { return 25.0; }
    var nearD: f32 = max(0.01, (3.456 - 0.36 - eye.y) / ray.y);
    var farD: f32 = min(14.5, (3.456 + 0.36 - eye.y) / ray.y);
    if (nearD >= farD) { return 25.0; }
    var pStart: vec3f = eye + ray * nearD;
    if (pStart.y > 3.456 + waveAt(pStart.xz).x) { return nearD; }
    var a: f32 = nearD;
    var b: f32 = nearD;
    var found: bool = false;
    for (var j: i32 = 1; j <= 24; j++) {
        b = mix(nearD, farD, f32(j) / 24.0);
        var p: vec3f = eye + ray * b;
        if (p.y > 3.456 + waveAt(p.xz).x) { found = true; break; }
        a = b;
    }
    if (!found) { return 25.0; }
    for (var j: i32 = 0; j < 6; j++) {
        var mid: f32 = (a + b) * 0.5;
        var p: vec3f = eye + ray * mid;
        if (p.y > 3.456 + waveAt(p.xz).x) { b = mid; } else { a = mid; }
    }
    return 0.5 * (a + b);
}

fn seaHit(eye: vec3f, ray: vec3f) -> f32 {
    var view: f32 = whaleView();
    if (view <= 0.0) { return seaHitRest(eye, ray); }
    if (view >= 1.0) { return seaHitWorld(eye, ray); }
    return mix(seaHitRest(eye, ray), seaHitWorld(eye, ray), view);
}

// Distances in the wave field measure 2.75 scene units. Filter the
// capillary slopes as the footprint lengthens on a grazing line of sight.
fn undertowRest(p: vec3f, ray: vec3f) -> vec3f {
    var g: vec4f = waveAt(p.xz);
    var cap: vec4f = waveAt(3.0*p.xz+vec2f(1.27,0.17));
    var fine: vec4f = waveAt(9.0*p.xz);
    var slope: vec2f = g.yz+0.31*cap.yz+0.16*smoothstep(0.14,0.71,ray.y)*fine.yz;
    var n: vec3f = normalize(vec3f(slope.x,-1.0,slope.y));
    var outRay: vec3f = refract(ray,n,1.3333333);
    var reflection: vec3f = reflect(ray,n);
    var c: f32 = sat(-dot(ray,n));
    var k: f32 = 1.0-1.7777778*(1.0-c*c);
    var disk: f32 = smoothstep(0.0,0.077,k)*(0.98-0.98*pow(1.0-sqrt(max(0.0,k)),5.0));
    var flash: f32 = pow(sat(dot(outRay,airSun())),113.0);
    var mirror: f32 = bell(1.47*(reflection.y+0.15));
    var net: f32 = causticAt(p.xz+reflection.xz*2.18,2.81);
    var lace: f32 = bell((c-0.629)*12.13)*(0.37+2.63*cap.w);
    var clear: f32 = 0.178+1.27*bell(0.509*(p.x-0.49))*bell(0.38*(p.z-6.43));
    var light: f32 = (0.057+0.54*mirror)*(0.167+0.277*net)+1.817*lace+disk*(1.19+8.3*flash);
    return clear/(1.0+0.155*light)*(vec3f(0.047,1.51,2.91)*light+vec3f(0.36,1.06,1.29)*sq(light))*uniforms.sunlight;
}

fn undertowWorld(p: vec3f, ray: vec3f) -> vec3f {
    var t: f32 = tau();
    var g: vec4f = waveAt(p.xz);
    var cap: vec4f = waveAt(3.0 * p.xz + vec2f(1.27, 0.17));
    var fine: vec4f = waveAt(9.0 * p.xz);
    var slope: vec2f = g.yz + 0.31 * cap.yz + 0.16 * smoothstep(0.14, 0.71, ray.y) * fine.yz;
    var n: vec3f = normalize(vec3f(slope.x, -1.0, slope.y));
    var outRay: vec3f = refract(ray, n, 1.3333333);
    var reflection: vec3f = reflect(ray, n);
    var c: f32 = sat(-dot(ray, n));
    var k: f32 = 1.0 - 1.7777778 * (1.0 - c * c);
    var disk: f32 = smoothstep(0.0, 0.077, k) * (0.98 - 0.98 * pow(1.0 - sqrt(max(0.0, k)), 5.0));
    var skyWindow: f32 = 0.0;
    var sunFlash: f32 = 0.0;
    if (k > 0.001) {
        var skyP: vec2f = outRay.xz / (0.34 + max(0.0, outRay.y));
        var cloud: f32 = hazeNoise(skyP * 1.45 + vec2f(0.18 * sin(t), 0.14 * cos(t)));
        var wisp: f32 = hazeNoise(skyP * 3.6 + vec2f(0.45 * cloud - 0.12 * cos(t), 0.16 * sin(t)));
        var skyLift: f32 = 0.78 + 0.34 * smoothstep(0.28, 0.78, cloud * 0.65 + wisp * 0.35);
        var horizonGlow: f32 = 1.0 + 0.28 * (1.0 - smoothstep(0.08, 0.62, outRay.y));
        var sunDot: f32 = sat(dot(outRay, airSun()));
        var aureole: f32 = 0.62 * pow(sunDot, 7.0) + 1.45 * pow(sunDot, 26.0);
        sunFlash = pow(sunDot, 113.0);
        skyWindow = disk * (1.14 * skyLift * horizonGlow + aureole + 8.3 * sunFlash);
    }
    var mirror: f32 = bell(1.47 * (reflection.y + 0.15));
    var net: f32 = causticAt(p.xz + reflection.xz * 2.18, 2.81);
    var lace: f32 = bell((c - 0.629) * 12.13) * (0.37 + 2.63 * cap.w);
    var glint: f32 = 0.18 * pow(sat(dot(reflection, subSun()) * 0.5 + 0.5), 4.0) * (1.0 - disk);
    var hero: f32 = bell(0.509 * (p.x - 0.49)) * bell(0.38 * (p.z - 6.43));
    var openSea: f32 = 0.62 + 0.34 * hazeNoise(p.xz * 0.19 + vec2f(0.11 * sin(t), 0.09 * cos(t)));
    var clear: f32 = mix(openSea, 0.178 + 1.27 * hero, hero);
    var light: f32 = (0.057 + 0.54 * mirror) * (0.167 + 0.277 * net) + glint + 1.817 * lace + skyWindow;
    var col: vec3f = clear / (1.0 + 0.155 * light) * (vec3f(0.047, 1.51, 2.91) * light + vec3f(0.36, 1.06, 1.29) * sq(light)) * uniforms.sunlight;
    col += vec3f(0.42, 0.26, 0.11) * disk * sunFlash * clear * uniforms.sunlight;
    return col;
}

fn undertow(p: vec3f, ray: vec3f) -> vec3f {
    var view: f32 = whaleView();
    if (view <= 0.0) { return undertowRest(p, ray); }
    if (view >= 1.0) { return undertowWorld(p, ray); }
    return mix(undertowRest(p, ray), undertowWorld(p, ray), view);
}

fn caustic(p: vec3f) -> f32 {
    var depth: f32 = 3.456-p.y/2.75;
    var q: vec2f = p.xz/2.75+depth*slopeSun();
    var flux: f32 = causticAt(q,depth);
    return 0.438+0.293*flux+0.191*min(flux*flux,9.0);
}

fn deepRest(p: vec3f, ray: vec3f, top: f32) -> vec3f {
    var farWater: vec3f = mix(vec3f(0.001,0.027,0.061),vec3f(0.002,0.131,0.294),bell(3.1*ray.y));
    if (top>=38.63) { return farWater; }
    return farWater+undertowRest(p/2.75,ray)*(1.0-smoothstep(21.4,38.63,top));
}

fn deepWorld(p: vec3f, ray: vec3f, top: f32) -> vec3f {
    var t: f32 = tau();
    var turb: f32 = whaleFbm3(ray * 3.4 + vec3f(0.09 * sin(t), 0.04 * cos(t), 0.07 * sin(t)));
    var baseWater: vec3f = mix(vec3f(0.001, 0.027, 0.061), vec3f(0.002, 0.131, 0.294), bell(3.1 * ray.y));
    var upGlow: f32 = smoothstep(0.0, 0.65, ray.y);
    baseWater += vec3f(0.001, 0.042, 0.088) * upGlow * uniforms.sunlight;
    var sunScat: f32 = pow(sat(dot(ray, subSun()) * 0.5 + 0.5), 4.0);
    var farWater: vec3f = baseWater * (0.86 + 0.28 * turb) + vec3f(0.003, 0.068, 0.132) * sunScat * uniforms.sunlight * (0.55 + 0.45 * turb);
    farWater = mix(farWater, vec3f(0.0007, 0.081, 0.177), bell(ray.y * 5.2) * 0.28);
    if (top >= 39.2) { return farWater; }
    var surfFade: f32 = (1.0 - smoothstep(21.4, 38.63, top)) * smoothstep(0.006, 0.075, ray.y);
    return farWater + undertowWorld(p / 2.75, ray) * surfFade;
}

fn deep(p: vec3f, ray: vec3f, top: f32) -> vec3f {
    var view: f32 = whaleView();
    if (view <= 0.0) { return deepRest(p, ray, top); }
    if (view >= 1.0) { return deepWorld(p, ray, top); }
    return mix(deepRest(p, ray, top), deepWorld(p, ray, top), view);
}

fn daylight(uv: vec2f, dist: f32) -> vec3f {
    if (dist<1.58) { return vec3f(0.0); }
    var light: vec4f = raysLinear(uv);
    var visible: vec4f = smoothstep(vec4f(1.58,4.0,8.0,15.0),vec4f(7.0,13.0,22.0,33.0),vec4f(dist));
    var power: f32 = dot(light,visible);
    return vec3f(0.171,7.01,11.97)*power;
}

fn hitBed(eye: vec3f, ray: vec3f) -> f32 {
    var live: f32 = whaleView();
    if (ray.y > mix(0.351,1.01,live)) { return 99.0; }
    var rise: f32 = ray.y+0.024*ray.z;
    var alt: f32 = eye.y+0.024*eye.z;
    var cap: f32 = mix(1.261,2.071,live);
    if (rise>=0.0 && alt>cap) { return 99.0; }
    var d: f32 = mix(0.131,0.011,live);
    if (rise<0.0 && alt>cap) {
        d = max(d,live*(alt-cap)/max(0.00001,-rise));
    }
    var last: f32 = d;
    var count: i32 = 74+i32(131.0*live);
    for (var i: i32 = 0; i < 205; i++) {
        if (i>=count || d>=mix(99.0,58.0,live)) { break; }
        var p: vec3f = eye+ray*d;
        if (p.z >= mix(43.9,81.0,live) || (rise>=0.0 && p.y+0.024*p.z > cap)) { break; }
        var gap: f32 = p.y-seabed(p.xz).x;
        if (gap < 0.0) {
            for (var j: i32 = 0; j < 5; j++) {
                var m: f32 = 0.5*(last+d);
                var q: vec3f = eye+ray*m;
                if (q.y > seabed(q.xz).x) { last = m; } else { d = m; }
            }
            return d;
        }
        last = d;
        var pace: f32 = mix(0.021+0.0177*d,0.0087+0.0049*d+0.00137*d*d,live);
        d += max(pace,mix(0.431,0.223,live)*gap);
    }
    return 99.0;
}
// An intertidal colony, indexed on a staggered and sheared lattice.
// The hinge lifts one end out of the sand. Keep each valve inside its cell.
fn valve(q: vec2f) -> vec4f {
    var pos: vec2f = vec2f(7.31*q.x+1.93*q.y,4.139*q.y-0.531*q.x);
    pos.x += 0.5*floor(pos.y);
    var id: vec2f = floor(pos);
    var seed: f32 = hashCell(vec2i(id));
    var s: f32 = hashCell(vec2i(id+vec2f(31.0,171.0)));
    var f: vec2f = fract(pos)-vec2f(0.5);
    var v: f32 = (f.y-0.047*(s-0.5))*2.13;
    var u: f32 = (f.x+0.103*v*(seed-0.5)+0.111*(s-0.5))/(0.247+0.121*seed+0.053*v);
    var h: f32 = max(0.0,1.0-u*u-v*v);
    return vec4f(u,v,seed,sqrt(h)*(0.517+0.43*seed+0.237*v));
}

fn gravel(p: vec3f, ray: vec3f, t: f32, dist: f32) -> vec3f {
    var e: vec2f = vec2f(0.009+0.0017*dist,0.0);
    var g: vec4f = seabed(p.xz);
    var dx: f32 = seabed(p.xz-e).x-seabed(p.xz+e).x;
    var dz: f32 = seabed(p.xz-e.yx).x-seabed(p.xz+e.yx).x;
    var q: vec2f = p.xz+vec2f(0.49*p.y,-0.21*p.y);
    var grit: f32 = noise2(q*169.2);
    var crumbs: f32 = noise2(q*59.271);
    var live: f32 = whaleView();
    var footprint: f32 = live*smoothstep(3.73,14.91,dist);
    grit = mix(grit,0.5,footprint*0.81);
    crumbs = mix(crumbs,0.5,footprint*0.47);
    var n: vec3f = normalize(vec3f(dx,2.0*e.x,dz)+e.x*vec3f(grit-0.5,0.0,crumbs-0.5));
    var l: vec3f = subSun();
    var k: f32 = sat(dot(n,l));
    var gleam: f32 = pow(sat(dot(l,reflect(ray,n))),23.0);
    var dark: f32 = smoothstep(0.284,0.471,g.y);
    var fragment: f32 = smoothstep(0.679,0.89,crumbs)*sq(grit);
    var sand: vec3f = mix(vec3f(0.239,0.481,0.679),vec3f(0.031,0.041,0.047),dark);
    sand *= (0.53+0.519*grit+0.379*crumbs)*g.y*sq(k);
    sand += vec3f(0.173,0.317,0.541)*gleam*sq(crumbs)*(0.481+dark);
    sand += vec3f(1.13,0.831,0.41)*fragment*(0.061+0.937*k);
    sand *= (0.361+uniforms.sunlight*caustic(p))*mix(smoothstep(-0.121,0.411,abs(p.x-spine(p.z))),1.0,smoothstep(4.55,8.13,-p.z)*live);
    var shelf: f32 = smoothstep(1.21,3.734,abs(p.x-spine(p.z)+0.111*p.z));
    var wash: f32 = sq(1.0-shelf)*(0.176+0.95*fbm(p.xz*2.977))*(0.184+0.441*g.w+0.67*grit);
    sand += vec3f(0.111,0.231,0.319)*wash*(0.531+0.651*sq(k))*mix(smoothstep(0.551,1.331,abs(p.x-spine(p.z))),1.0,smoothstep(4.55,8.13,-p.z)*live);
    // A pale lip on a blue-black valve. Resolve the growth lines before
    // fading to the mean at the edge of the bed.
    if (g.z>0.013) {
        var pod: vec4f = valve(p.xz);
        var r: f32 = length(pod.xy);
        var outline: f32 = smoothstep(0.57,0.871,r)*(1.0-smoothstep(0.931,1.0,r));
        var halfLine: f32 = abs(pod.x+0.071*sin(4.0*pod.y+pod.z*16.1));
        var slit: f32 = bell(21.1*halfLine);
        var ridge: f32 = sin(47.1*(r-0.691*pod.y)+13.311*pod.z);
        var pearl: vec3f = vec3f(0.197,0.453,0.61)*smoothstep(0.03,0.79,k);
        var blue: vec3f = vec3f(0.014,0.019,0.037)+pearl*(0.147+0.063*ridge);
        var spec: f32 = pow(sat(dot(reflect(ray,n),normalize(vec3f(-0.219,0.71,0.811)))),33.0);
        var enamel: vec3f = vec3f(1.311,1.79,1.93)*(spec+gleam*0.371);
        var shell: vec3f = (blue+enamel)*(0.191+0.931*pod.w)*(1.0-0.87*slit);
        shell += vec3f(0.461,0.377,0.211)*outline*(0.09+0.581*grit)*k;
        var biofilm: f32 = smoothstep(0.417,0.739,g.y+0.311*(crumbs-0.471));
        var matting: vec3f = vec3f(0.711,0.297,0.037)*(0.091+0.871*sq(k))*biofilm;
        var exposed: f32 = smoothstep(0.031,0.171,pod.w)*smoothstep(0.021,0.17,pod.z);
        sand = mix(sand,mix(0.157*sand+matting,shell,exposed),g.z);
    }
    return sand;
}

fn calcite(p: vec3f) -> f32 {
    var offset: vec2f = vec2f(41.0,73.0)*floor(p.z);
    var h: f32 = fract(p.z);
    return mix(noise2(p.xy+offset),noise2(p.xy+offset+vec2f(41.0,73.0)),h*h*(3.0-2.0*h));
}

// Two offset lattices seed rounded cavities. The gradient points into
// the pore and turns the specular lobe along its exposed mineral rim.
fn cancellous(p: vec3f) -> vec4f {
    var best: vec4f = vec4f(0.0,0.0,0.0,1.0);
    for (var j: i32 = 0; j<2; j++) {
        var loc: vec3f = p+vec3f(0.5*f32(j));
        var cell: vec3f = floor(loc);
        var key: f32 = hashCell(vec2i(cell.xy+vec2f(cell.z*73.0+f32(j)*211.0,cell.z*13.0)));
        var delta: vec3f = fract(loc)-vec3f(0.5)-0.191*(fract(vec3f(31.31,73.77,15.23)*key)-vec3f(0.5));
        var r: f32 = 0.081+0.239*key*key;
        var t: f32 = length(delta)-r;
        if (t<best.w) { best = vec4f(-delta*(1.0-smoothstep(0.024,0.081,t)),t); }
    }
    return best;
}

// A curved blade with a wide outer lip and a shallow arc down the
// medullary face. The channel tapers toward each broken tip.
fn ribDistance(q: vec3f, shape: vec4f, side: f32) -> vec2f {
    var uv: vec2f = vec2f(side*q.x,q.y)/shape.xy;
    var r: vec2f = normalize(max(uv,vec2f(0.0001)));
    var end: vec2f = vec2f(shape.z,sqrt(1.0-sq(shape.z)));
    if (r.x < shape.z) { r = end; }
    var taper: f32 = 1.0-0.487*sq(r.y);
    var radius: f32 = shape.w*taper*(0.941+0.069*sin(21.4*r.y+side*4.3*r.x));
    var delta: vec2f = vec2f(q.x*side,q.y)-shape.xy*r;
    var u: f32 = dot(r,delta);
    var w: f32 = u/max(radius,0.053);
    var flute: f32 = max(0.0,1.0-5.91*sq(w+0.27));
    var z: f32 = q.z+0.139*u-0.173*radius*flute;
    var wall: f32 = 0.913*length(vec3f(delta*0.81,z*1.43))-radius;
    var cap: f32 = dot(shape.xy*end-vec2f(q.x*side,q.y),vec2f(end.y,-end.x));
    if (cap> -radius*1.11) {
        var chip: f32 = 0.317*sin(17.17*u+4.1*z)*sin(4.71*z-13.0*u)+1.43*sin(12.0*u+3.13*z);
        var hollow: f32 = 0.371*radius-length(vec2f(u*0.89,z*1.73));
        var split: f32 = min(hollow,cap+radius*0.821);
        wall = max(wall,max(cap-0.341*radius+0.023*chip,split));
    }
    return vec2f(wall,r.y);
}
// A long loss of cortex on the leading rib, measured along the arc.
// At the cut, preserve a web of trabeculae under the mineral lip.
fn breachEdge(loc: vec2f) -> f32 {
    var along: f32 = loc.y-1.853;
    var width: f32 = loc.x-0.141+0.027*sin(9.31*along)+0.049*along;
    var facet: f32 = 0.073*sin(47.1*width+7.31*along)+0.09*sin(25.7*along-11.39*width);
    var lower: f32 = length(vec2f(5.13*(loc.x+0.149),2.417*(loc.y-0.831)));
    var upper: f32 = length(vec2f(3.71*width,1.359*along));
    return min(upper,lower)+facet-1.0;
}

// Trabeculae form a connected, warped lattice. The same sheet cuts
// the recess and catches the light on its thin exposed strands.
fn marrowSheet(p: vec3f) -> f32 {
    var phase: vec3f = p*vec3f(31.71,26.711,39.17);
    var q: vec3f = phase+0.811*sin(0.691*phase.yzx+0.217*phase.zxy);
    var sheet: f32 = dot(sin(q),cos(q.yzx));
    var crossGrain: f32 = dot(cos(q.zxy*1.613),sin(q*1.413));
    return abs(sheet+0.397*crossGrain);
}
var<private> boneChart: vec4f;

// Intersect in the unsheared frame. Parallel, inside and rear-facing
// rays have the same interval test as an approach from the open end.
fn boneSpan(center: vec3f, halfSize: vec3f, reciprocal: vec3f, limit: f32) -> vec2f {
    var middle: vec3f = center*reciprocal;
    var radius: vec3f = halfSize*abs(reciprocal);
    var lo: vec3f = middle-radius;
    var hi: vec3f = middle+radius;
    return vec2f(max(0.0011,max(lo.x,max(lo.y,lo.z))),min(limit,min(hi.x,min(hi.y,hi.z))));
}
fn boneReciprocal(dir: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),dir)-vec3f(1.0))/max(abs(dir),vec3f(0.0000001));
}
// Broken, tapering sections of cortex settle into the silt. The flared
// ends expose a marrow opening with a scalloped edge.
fn splinter(p: vec3f, halfLength: f32, width: f32, seed: f32) -> f32 {
    var s: f32 = clamp(p.z/halfLength,-1.0,1.0);
    var tip: f32 = s*s;
    var radius: f32 = width*(0.87+0.177*s+0.17*tip*tip);
    var crosswise: f32 = p.x-0.191*halfLength*tip;
    var vertical: f32 = p.y+0.141*halfLength*s-0.09*tip;
    var bore: vec2f = vec2f(0.731*crosswise,vertical);
    var radial: f32 = length(bore);
    var crack: f32 = abs(p.z+0.281*crosswise+0.023*sin(37.11*p.x+seed+11.73*vertical))-halfLength;
    var mouth: f32 = 0.443*radius-length(bore+vec2f(0.017,0.0));
    return max(radial-radius,max(crack,min(mouth,crack+0.214)));
}
fn fragments(eye: vec3f, ray: vec3f, behind: vec4f) -> vec4f {
    var hit: vec4f = behind;
    var reciprocal: vec3f = boneReciprocal(ray);
    var reach: vec2f = boneSpan(vec3f(0.0,1.21,-7.51)-eye,vec3f(7.91,2.1,6.61),reciprocal,hit.a);
    if (reach.x>=reach.y) { return hit; }
    for (var i: i32 = 0; i<10; i++) {
        var id: f32 = f32(i);
        var seed: f32 = hashCell(vec2i(vec2f(id,19.0)));
        var spin: f32 = hashCell(vec2i(vec2f(id,71.0)));
        var side: f32 = 4.0*fract(id*0.5)-1.0;
        var site: vec2f = vec2f(side*(1.031+4.19*spin),-3.141-2.11*f32(i/2)-0.761*seed);
        var halfLength: f32 = 0.541+0.961*seed;
        var radius: f32 = 0.093+0.121*seed;
        var delta: vec2f = site-eye.xz;
        var nearest: vec2f = delta-ray.xz*clamp(dot(delta,ray.xz)/max(0.0000001,dot(ray.xz,ray.xz)),reach.x,reach.y);
        if (dot(nearest,nearest)>sq(halfLength+0.521)) { continue; }
        var angle: f32 = 9.41*spin+1.171*id;
        var axis: vec2f = vec2f(cos(angle),sin(angle));
        var across: vec2f = vec2f(-axis.y,axis.x);
        var o: vec3f = vec3f(-dot(delta,across),eye.y-seabed(site).x-0.029,-dot(delta,axis));
        var dir: vec3f = vec3f(dot(ray.xz,across),ray.y,dot(ray.xz,axis));
        var span: vec2f = boneSpan(-o,vec3f(0.763,0.617,halfLength+0.221),boneReciprocal(dir),hit.a);
        if (span.x>=span.y) { continue; }
        var d: f32 = span.x;
        var polarity: f32 = 1.0;
        for (var j: i32 = 0; j<56; j++) {
            var p: vec3f = o+dir*d;
            var gap: f32 = splinter(p,halfLength,radius,seed);
            if (j==0 && gap<0.0) { polarity = -1.0; }
            if (gap*polarity<0.0017+d*0.00027) {
                var e: vec3f = vec3f(0.0041,0.0,0.0);
                var g: vec3f = vec3f(splinter(p+e,halfLength,radius,seed),splinter(p+e.yxz,halfLength,radius,seed),splinter(p+e.yzx,halfLength,radius,seed))-vec3f(gap);
                var horizontal: vec2f = g.x*across+g.z*axis;
                var norm: vec3f = normalize(vec3f(horizontal.x,g.y,horizontal.y));
                boneChart = vec4f(p.x,p.z+id,p.y,0.0);
                hit = vec4f(norm*polarity,d);
                break;
            }
            d += 0.467*gap*polarity;
            if (d>=span.y) { break; }
        }
    }
    return hit;
}
fn ribs(eye: vec3f, ray: vec3f, limit: f32, motion: f32) -> vec4f {
    var result: vec4f = vec4f(0.0,0.0,0.0,limit);
    var bits: u32 = 16777215u;
    if (motion<=0.0 && ray.z>0.051) {
        var tile: vec2i = clamp(vec2i(floor(32.0*ray.xy/ray.z))+vec2i(48,40),vec2i(0),vec2i(95,79));
        bits = u32(textureLoad(tilesTex,tile+vec2i(576,0),0).x);
    }
    for (var slot: i32 = 0; slot < 24; slot++) {
        var i: i32 = slot;
        if (motion<=0.0) {
            if (bits == 0u) { break; }
            var first: u32 = bits & (~bits+1u);
            i = i32(bitcast<u32>(f32(first)) >> 23u)-127;
            bits = bits & (bits-1u);
        } else {
            if (ray.z<0.0) { i = 23-slot; }
            var row: f32 = 3.411+3.71*f32(i/2);
            var lastZ: f32 = eye.z+result.a*ray.z;
            if (row-1.93>max(eye.z,lastZ)) {
                if (ray.z>=0.0) { break; }
                continue;
            }
            if (row+5.91<min(eye.z,lastZ)) {
                if (ray.z<0.0) { break; }
                continue;
            }
        }
        var f: f32 = f32(i);
        var k: f32 = f32(i/2);
        var side: f32 = fract(f*0.5)*4.0-1.0;
        var a: f32 = hashCell(vec2i(vec2f(f,22.0)));
        var b: f32 = hashCell(vec2i(vec2f(f,32.0)));
        var z: f32 = 3.411+3.71*k+0.461*b;
        if (motion<=0.0 && z > eye.z+result.a*ray.z+1.54) { break; }
        if (i == 0) { z -= 0.547; }
        if (i == 1) { z += 1.439; }
        var bend: f32 = 0.114*(a-0.5);
        var lean: f32 = 0.269+0.264*b;
        var shrink: f32 = 1.0-0.029*k;
        var r: f32 = 0.274+0.136*a;
        if (i == 0) { r = 0.493; }
        var x: f32 = spine(z)*0.627;
        var shatter: f32 = 0.131+0.626*sq(a);
        if (i == 0) { shatter = 0.113; }
        if (i == 1) { shatter = 0.711; }
        if (i == 2) { shatter = 0.159; }
        if (i == 3) { shatter = 0.318; }
        var shape: vec4f = vec4f(shrink*(3.49+0.671*a),shrink*(3.861+0.416*b),shatter,r*shrink);
        var o: vec3f = eye-vec3f(x,trench(z)-0.231,z);
        var local: vec3f = vec3f(o.xy,o.z-lean*o.y-bend*o.x);
        var dir: vec3f = vec3f(ray.xy,ray.z-lean*ray.y-bend*ray.x);
        var d: f32 = 0.0;
        var farD: f32 = 0.0;
        if (motion<=0.0) {
            if (dir.z < 0.071) { continue; }
            var middle: f32 = -local.z/dir.z;
            var span: f32 = 1.117*r*shrink/dir.z;
            if (middle+span < 0.1 || middle-span >= result.a) { continue; }
            var close: vec3f = local+middle*dir;
            if (close.x*side < -0.141-span || close.y < -0.69-span || close.y>shape.y+span+1.49*r) { continue; }
            if (abs(length(close.xy/shape.xy)-1.0)*min(shape.x,shape.y) > span+1.49*r) { continue; }
            d = max(0.064,middle-span);
            farD = middle+span;
        } else {
            // Bound the surviving arc of the ellipse, including the flute
            // and the oblique front and back walls of the broken tip.
            var reach: vec2f = shape.xy*vec2f(1.0-shape.z,sqrt(1.0-sq(shape.z)));
            var center: vec3f = vec3f(side*(shape.x-0.5*reach.x),0.5*reach.y,0.0);
            var width: f32 = 1.397*shape.w+0.077;
            var halfSize: vec3f = vec3f(0.5*reach+vec2f(width),1.191*shape.w+0.067);
            var interval: vec2f = boneSpan(center-local,halfSize,boneReciprocal(dir),result.a);
            if (interval.x>=interval.y) { continue; }
            d = interval.x;
            farD = interval.y;
            var u: vec2f = (local.xy+d*dir.xy)/shape.xy;
            var v: vec2f = (local.xy+farD*dir.xy)/shape.xy;
            var ab: vec2f = v-u;
            var footprint: f32 = width/min(shape.x,shape.y);
            if (max(dot(u,u),dot(v,v))<sq(1.0-footprint)) { continue; }
            var nearest: vec2f = u+ab*sat(-dot(u,ab)/max(0.00000001,dot(ab,ab)));
            if (dot(nearest,nearest)>sq(1.0+footprint)) { continue; }
        }
        var polarity: f32 = 1.0;
        for (var j: i32 = 0; j < 84; j++) {
            if (motion<=0.0 && j>=44) { break; }
            var q: vec3f = local+d*dir;
            // Rays almost parallel to the fracture need longer to
            // converge on the thin lip at the end of the blade.
            if (motion<=0.0 && j>=18 && side*q.x-shape.z*shape.x>0.41) { break; }
            var gap: f32 = ribDistance(q,shape,side).x;
            if (i==0 && uniforms.erosion>0.0 && q.y>0.23 && q.y<3.47 && q.z<0.0 && gap<0.147) {
                var locus: vec2f = vec2f(side*q.x,q.y)/shape.xy;
                var arc: f32 = atan2(locus.y,abs(locus.x)+0.00001);
                var chip: f32 = breachEdge(vec2f(3.737*(length(locus)-1.0),3.913*arc));
                if (chip < 0.19) {
                    var spicule: f32 = marrowSheet(eye+d*ray);
                    var floorZ: f32 = -0.319+uniforms.erosion*(0.091+0.146*smoothstep(0.073,0.911,spicule));
                    gap = max(gap,min(-0.317*chip,floorZ-q.z));
                }
            }
            if (gap < 0.051 && i<8) {
                if (d<7.83 && uniforms.erosion>0.001) {
                    var pt: vec3f = eye+d*ray;
                    var pore: f32 = cancellous(pt*4.171).w;
                    gap += 0.049*uniforms.erosion*(1.0-smoothstep(-0.19,0.031,pore))*smoothstep(0.463,0.657,calcite(pt*2.47))*(1.0-smoothstep(5.1,7.83,d));
                }
                var rough: f32 = noise2(vec2f(q.x+q.z*0.371,q.y+q.z*0.75)*17.19);
                var tip: f32 = smoothstep(0.1,0.471,side*q.x-shape.x*shape.z);
                gap += 0.021*(rough-0.4)*tip;
            }
            if (motion>0.0 && j==0 && gap<0.0 && d<0.0012) { polarity = -1.0; }
            gap *= polarity;
            if (gap < 0.0017+d*0.00027) {
                var h: f32 = 0.0089;
                var e: vec3f = vec3f(h,0.0,0.0);
                var s: f32 = ribDistance(q,shape,side).x;
                var m: vec3f = vec3f(ribDistance(q+e,shape,side).x,ribDistance(q+e.yxz,shape,side).x,ribDistance(q+e.yzx,shape,side).x)-vec3f(s);
                var norm: vec3f = normalize(vec3f(m.x-bend*m.z,m.y-lean*m.z,m.z));
                var locus: vec2f = vec2f(side*q.x,q.y)/shape.xy;
                var arc: f32 = atan2(locus.y,abs(locus.x)+0.00001);
                boneChart = vec4f(3.737*(length(locus)-1.0),3.913*arc+f,q.z,1.0-step(0.5,f));
                result = vec4f(norm*polarity,d);
                break;
            }
            d += gap*(0.551-0.154*motion);
            if (d > farD || d >= result.a) { break; }
        }
    }
    if (motion>0.0) { return fragments(eye,ray,result); }
    return result;
}
// Sheared spinal processes have broad paired flanges around a through
// opening. The saddle and transverse processes land on separate feet.
fn vertebralFrame(p: vec3f) -> vec4f {
    var id: f32 = floor(p.z/1.138);
    var z: f32 = (id+0.5)*1.138;
    var q: vec3f = p-vec3f(spine(z),trench(z)+0.037,z);
    var seed: f32 = hashCell(vec2i(vec2f(id,31.0)));
    q.x += 0.31*q.z;
    q.y -= 0.057*cos(z*0.918);
    q.x += 0.053*sin(2.937*q.y+z*3.125)+0.149*q.y*(seed-0.47);
    return vec4f(q,seed);
}

fn vertebra(p: vec3f) -> f32 {
    var coord: vec4f = vertebralFrame(p);
    var q: vec3f = coord.xyz;
    var seed: f32 = coord.w;
    var id: f32 = floor(p.z/1.138);
    var z: f32 = (id+0.5)*1.138;
    var farSide: f32 = sqrt(q.x*q.x+0.0013);
    var skew: f32 = q.z-0.247*q.y;
    var y: f32 = q.y;
    var h: f32 = 0.817+0.193*seed;
    var disc: f32 = length(vec3f(q.x*0.89,y+0.041,q.z*0.781))-0.341;
    disc += 0.023*bell((q.z+0.231*farSide+0.091*y+0.331)*37.1);
    var flare: f32 = 0.037*smoothstep(0.811*h,h,y)+0.197*sq(sat(1.0-1.37*y));
    var ledge: f32 = 0.014*sin(q.x*34.1+id)+0.011*sin(q.z*31.1+z);
    var height: f32 = y-h+ledge+0.37*skew+0.13*q.x;
    var edge: f32 = farSide-0.059-flare+0.041*skew+0.013*sin(y*9.71+seed*12.31);
    var face: f32 = abs(skew)-0.161-0.073*seed-0.041*(1.0-smoothstep(0.431,0.711,y));
    var tower: f32 = -smoothMin(-edge,-face,0.091+0.081*flare);
    tower = -smoothMin(-tower,min(y,-height),0.057);
    var saddle: f32 = sq(min(farSide,1.0));
    var reach: f32 = 0.847+0.073*sin(3.21*z+q.x);
    var top: f32 = 0.439-0.771*saddle-0.131*smoothstep(0.521,0.861,farSide);
    var local: vec3f = vec3f(max(farSide-reach,0.0),y-top,skew+0.091*farSide);
    var wing: f32 = length(local*vec3f(1.0,1.0,0.579))-0.129+0.089*farSide;
    var lamina: f32 = smoothMin(tower,wing,0.157);
    var bone: f32 = smoothMin(disc,lamina,0.134);
    if (bone>0.079) { return bone; }
    var hollow: f32 = length(vec2f(farSide-0.581,1.23*y-0.064))-0.196;
    var canal: f32 = length(vec2f(q.x,y-0.397))-0.107;
    var pocket: f32 = min(hollow,canal);
    var pore: f32 = length(vec2f((skew+0.031)*0.817,y-h+0.119))-0.051;
    var cut: f32 = -smoothMin(-bone,min(pore,pocket),0.031);
    return max(cut,abs(q.z)-0.543);
}
fn spire(eye: vec3f, ray: vec3f, back: vec4f, motion: f32) -> vec4f {
    var hit: vec4f = back;
    var slope: f32 = ray.y+0.024*ray.z;
    var high: f32 = eye.y+eye.z*0.024-1.327-0.191*motion;
    if (slope >= 0.0 && high >= 0.0) { return hit; }
    var zLimits: vec2f = vec2f(-1.0,100.0);
    if (motion<=0.0) {
        if (ray.z>0.051) {
            var tile: vec2i = clamp(vec2i(floor(32.0*ray.xy/ray.z))+vec2i(48,40),vec2i(0),vec2i(95,79));
            zLimits = textureLoad(tilesTex,tile+vec2i(576,0),0).yz;
        }
        if (hit.a*ray.z<zLimits.x || zLimits.y<0.0) { return hit; }
    }
    var d: f32 = mix(0.09,0.0011,motion);
    if (high > 0.0) { d = max(d,-high/slope); }
    var farD: f32 = hit.a;
    if (motion>0.0) {
        // Follow the trench in height. Bound the chain by the outside
        // faces of its terminal centra rather than by a forward depth.
        var origin: vec3f = vec3f(eye.x,eye.y+eye.z*0.024,eye.z);
        var tangent: vec3f = vec3f(ray.x,slope,ray.z);
        var span: vec2f = boneSpan(vec3f(-2.031,0.281,14.794)-origin,vec3f(5.57,1.25,19.346),boneReciprocal(tangent),hit.a);
        if (span.x>=span.y) { return hit; }
        d = max(d,span.x);
        farD = span.y;
    }
    var polarity: f32 = 1.0;
    for (var i: i32 = 0; i < 239; i++) {
        var p: vec3f = eye+ray*d;
        if (motion<=0.0 && (i>=91 || d*ray.z>zLimits.y || p.z>34.1)) { break; }
        if (d>farD || (slope>0.0 && high+d*slope>0.0)) { break; }
        var lateral: f32 = abs(p.x-spine(p.z));
        var bound: f32 = max(lateral-1.39-0.431*motion,p.y-trench(p.z)-1.361);
        if (bound>0.21) { d += bound*0.667; continue; }
        var s: f32 = vertebra(p);
        if (s < 0.061) { s += 0.029*uniforms.erosion*(noise2(vec2f(p.x+0.361*p.z,p.y-0.517*p.z)*10.91)-0.467); }
        if (motion>0.0 && i==0 && s<0.0) { polarity = -1.0; }
        s *= polarity;
        if (s < 0.003+d*0.00039) {
            var e: vec3f = vec3f(0.004,0.0,0.0);
            s = vertebra(p);
            var norm: vec3f = normalize(vec3f(vertebra(p+e),vertebra(p+e.yxz),vertebra(p+e.yzx))-vec3f(s));
            boneChart = vec4f(vertebralFrame(p).xyz,-1.0);
            hit = vec4f(norm*polarity,d);
            break;
        }
        var advance: f32 = (0.713-0.181*motion)*min(s,0.876);
        if (motion>0.0 && abs(ray.z)>0.000001) {
            // A neighbour has another centre, seed and tilt. Re-evaluate
            // on its side of the gap before stepping past its processes.
            var edge: f32 = fract(p.z/1.138);
            if (ray.z>0.0) { edge = 1.0-edge; }
            var crossing: f32 = (1.138*edge+0.001)/abs(ray.z);
            advance = mix(advance,min(advance,crossing),motion);
        }
        d += advance;
    }
    return hit;
}
fn ivory(p: vec3f, normal: vec3f, ray: vec3f, d: f32, t: f32) -> vec3f {

    // Use arc length, radial offset and depth in the bone, so bundles
    // turn around the rib instead of stretching across the bend.
    var uvw: vec3f = boneChart.xyz;
    var web: f32 = 0.0;
    var collar: f32 = 0.0;
    var shadow: f32 = 0.0;
    if (boneChart.w > 0.5) {
        var cut: f32 = breachEdge(uvw.xy);
        web = uniforms.erosion*(1.0-smoothstep(-0.241,0.131,cut+0.109*(calcite(p*7.341)-0.5)));
        collar = uniforms.erosion*bell((cut-0.071)*7.13);
        shadow = uniforms.erosion*bell((cut+0.13)*13.79)*smoothstep(0.711,2.551,uvw.y);
    }
    var low: f32 = calcite(p*2.47);
    var mid: f32 = calcite(p*9.71);
    var patches: f32 = 0.591*low+0.297*mid+0.112*calcite(p*34.1);
    var drift: f32 = 0.079*(mid-0.5)+0.173*(low-0.5);
    var band: vec3f = uvw+vec3f(drift,0.0,0.711*drift);
    var fibers: f32 = calcite(band*vec3f(59.71,3.37,51.431));
    var fine: f32 = 1.0-smoothstep(4.1,12.21,d);
    var grainLine: f32 = 0.491;
    var grit: f32 = 0.49;
    var rimPit: vec4f = vec4f(0.0,0.0,0.0,1.0);
    var finePit: vec4f = rimPit;
    if (fine>0.0) {
        grainLine = mix(0.491,calcite(band*vec3f(131.73,9.51,109.1)),fine);
        grit = mix(0.49,calcite(p*191.71),fine);
        rimPit = cancellous(p*4.171);
        finePit = cancellous(p*mix(16.87,11.391,max(0.0,boneChart.w)));
    }
    var c: f32 = calcite(p*19.73+vec3f(0.11*fibers));
    var pit: f32 = smoothstep(0.719,0.841,c+0.17*(mid-0.47));
    var dent: f32 = smoothstep(0.581,0.761,fibers*0.51+0.491*grit);
    var striation: f32 = 0.49*fibers+0.331*grainLine+0.179*grit;
    var grain: vec3f = vec3f(c-0.5,grit-0.5,striation-0.5);
    // Porous marrow exposed through large windows in the cortex.

    var boneMask: f32 = uniforms.erosion*(1.0-smoothstep(5.1,12.21,d));
    var worn: f32 = max(web,smoothstep(0.477,0.667,low+0.131*(c-0.49)));
    var socket: f32 = boneMask*worn*(1.0-smoothstep(-0.119,0.031,rimPit.w));
    var shell: f32 = bell((rimPit.w+0.019)*17.3)*boneMask*worn;
    var cellular: f32 = 1.0-smoothstep(-0.149,0.037,finePit.w);
    var honey: f32 = cellular*boneMask*max(worn,socket);
    var gradient: vec3f = 3.13*shell*rimPit.xyz+2.21*boneMask*worn*bell(finePit.w*11.03)*finePit.xyz;
    var n: vec3f = normalize(normal+gradient-normal*dot(normal,gradient)+grain*(0.11+0.23*dent+0.33*pit)*uniforms.erosion);
    var lower: f32 = 1.0-smoothstep(0.043,1.17,p.y+0.013*p.z);
    var crust: f32 = smoothstep(0.614,0.831,patches+0.059*lower+0.061*grit);
    var material: vec3f = mix(vec3f(0.957,0.867,0.693),vec3f(0.126,0.061,0.021),crust);
    var cavity: f32 = max(max(pit*0.29,dent*0.491)*uniforms.erosion,max(socket,0.81*honey));
    var rust: f32 = smoothstep(0.481,0.697,patches+0.113*lower+0.059*shell);
    material *= mix(vec3f(1.19,1.044,0.939),vec3f(0.611,0.271,0.087),rust*uniforms.erosion);
    var marrow: f32 = 1.0-smoothstep(-0.091,0.251,finePit.w);
    var voids: f32 = 0.127+0.873*max(cellular,marrow);
    material = mix(material,vec3f(0.341,0.167,0.047)*(1.0-0.911*voids),web);
    material += vec3f(1.347,1.031,0.761)*web*bell((finePit.w-0.201)*16.41);
    material += vec3f(0.831,0.769,0.637)*(shell+collar);
    var crack: f32 = abs(uvw.x+0.049*low+0.019*mid-0.193*sin(1.47*uvw.y));
    material *= 1.0-0.817*bell(crack*113.1)*fine*uniforms.erosion;
    material *= 1.0-0.39*bell((crack-0.023)*171.79)*uniforms.erosion*striation;
    var porous: f32 = smoothstep(0.581,0.797,low+0.071*fibers);
    var hairline: f32 = bell(51.0*(fibers-0.417))*smoothstep(0.491,0.691,mid);
    material *= 1.0-uniforms.erosion*(0.23*porous+0.71*hairline)*fine;
    material *= (0.469+0.393*grit+0.61*striation)*(1.0-0.81*cavity);
    var l: vec3f = subSun();
    var light: f32 = sat(dot(n,l));
    var rim: f32 = sq(1.0-sat(-dot(n,ray)));
    var ao: f32 = smoothstep(0.0,0.417,p.y-trench(p.z)+0.057);
    var encrust: f32 = smoothstep(0.11,0.641,lower*(0.47+1.21*patches))*smoothstep(0.43,1.37,abs(p.x-spine(p.z)));
    material = mix(material,vec3f(0.076,0.041,0.013)*(0.39+2.47*grainLine),encrust);
    var weave: f32 = min(1.71,caustic(p))*(0.203+0.73*striation);
    var spec: vec3f = vec3f(0.017,0.651,1.734)*(rim*light+0.33*sq(light))*weave;
    var lamp: vec3f = normalize(vec3f(-0.291,0.431,-0.85));
    var col: vec3f = material*(vec3f(0.138,0.211,0.281)*(0.41+sq(light))+vec3f(0.411,1.861,2.819)*light*uniforms.sunlight*weave);
    col += material*vec3f(1.43,1.06,0.711)*sq(sat(dot(lamp,n)))*exp(-0.187*d);
    col += vec3f(0.113,0.731,1.211)*material*sat(n.y+0.29)*bell((p.y-2.3)*0.87);
    col += vec3f(0.087,1.297,2.71)*rim*sat(n.y+0.41)*grit;
    col += spec*(1.0-cavity)*(0.411+0.491*uniforms.sunlight);
    col += vec3f(0.837,1.197,1.76)*pow(sat(dot(l,reflect(ray,n))),16.0)*fibers;
    var shine: f32 = pow(sat(dot(n,normalize(l-ray))),mix(98.0,14.0,sat(0.53*porous+cavity)));
    col += vec3f(0.637,1.28,1.65)*shine*shell*weave;
    var shade: f32 = 1.0;
    if (boneChart.w < -0.5) {
        // Measure the skylight lost inside each opening in vertebral
        // coordinates, including the side and upper foramina.
        var id: f32 = floor(p.z/1.138);
        var high: f32 = 0.817+0.193*hashCell(vec2i(vec2f(id,31.0)));
        var axis: f32 = uvw.z-0.247*uvw.y;
        var hole: f32 = length(vec2f((axis+0.031)*0.817,uvw.y-high+0.119));
        var side: f32 = length(vec2f(abs(uvw.x)-0.581,1.23*uvw.y-0.064));
        var canal: f32 = length(vec2f(uvw.x,uvw.y-0.397));
        var below: f32 = min(side-0.196,canal-0.107);
        var inside: f32 = 1.0-smoothstep(0.009,0.067,min(hole-0.051,below));
        shade = 1.0-0.819*inside;
        var line: f32 = uvw.x-0.73*uvw.y+0.241*axis+0.111*mid+0.031*c;
        var crackle: f32 = bell(161.1*(line-0.097))+0.741*bell(141.7*(line-0.079+0.021*fibers));
        var lip: f32 = 1.0-smoothstep(0.091,0.317,uvw.y);
        var stained: f32 = smoothstep(0.467,0.683,0.51*low+0.317*mid+0.173*grit+0.077*lip);
        col = mix(col,vec3f(0.219,0.107,0.041)*(0.17+grainLine+dent)*ao,stained*lip*uniforms.erosion);
        col *= 1.0-0.873*min(1.0,crackle)*uniforms.erosion*fine;
    }
    var trabecula: f32 = 0.0;
    if (web>0.0) {
        var bridge: f32 = marrowSheet(p);
        trabecula = 1.0-smoothstep(0.017,0.347+0.091*fibers,bridge);
    }
    var marrowLight: vec3f = vec3f(3.381,2.591,1.671)*trabecula*(0.141+0.91*striation)*(0.211+0.91*low);
    col = mix(col,0.067*col+vec3f(0.091,0.029,0.007)*striation+marrowLight*(0.241+0.83*low+0.417*mid),web);
    return col*shade*(1.0-0.87*shadow)*(0.081+0.919*ao)*(1.0-0.793*cavity);
}


fn lifeTile(ray: vec3f) -> vec2i {
    var axis: vec3f = abs(ray);
    var p: vec3f = ray;
    var row: i32 = 0;
    if (axis.x>axis.z && axis.x>=axis.y) { p=ray.yzx; row=1; }
    if (axis.y>axis.z && axis.y>axis.x) { p=ray.zxy; row=2; }
    var side: i32 = 0;
    if (p.z<0.0) { side=1; }
    var uv: vec2f = (p.xy/abs(p.z)+vec2f(1.0))*12.0;
    return clamp(vec2i(uv),vec2i(0),vec2i(23))+vec2i(672+side*24,row*24);
}

// The chimney tapers between rounded ends. Solve its sloped wall
// directly, including the exit when the eye crosses the mineral crust.
fn chimney(p: vec3f, ray: vec3f, axis: vec3f, r: f32, s: f32, limit: f32) -> vec4f {
    var h: f32 = length(axis);
    var up: vec3f = axis/h;
    var base: f32 = -dot(p,up);
    var slope: f32 = dot(ray,up);
    var x: vec3f = -p-up*base;
    var v: vec3f = ray-up*slope;
    var dr: f32 = (s-r)/h;
    var radius: f32 = r+dr*base;
    var a: f32 = dot(v,v)-sq(dr*slope);
    var b: f32 = dot(v,x)-radius*dr*slope;
    var c: f32 = dot(x,x)-sq(radius);
    var disc: f32 = b*b-a*c;
    var best: vec4f = vec4f(0.0,0.0,0.0,limit);
    if (disc>=0.0) {
        var q: f32 = -b-sqrt(disc);
        if (b<0.0) { q=-b+sqrt(disc); }
        for (var j: i32 = 0; j<2; j++) {
            var d: f32 = 0.0;
            if (j==0) {
                if (abs(q)<0.0000001) { continue; }
                d=c/q;
            } else {
                if (abs(a)<0.0000001) { continue; }
                d=q/a;
            }
            var u: f32 = base+d*slope;
            if (d<=0.001 || d>=best.a || u<0.0 || u>h) { continue; }
            var n: vec3f = normalize(x+v*d-up*dr*(r+dr*u));
            best=vec4f(n,d);
        }
    }
    for (var j: i32 = 0; j<2; j++) {
        var origin: vec3f = p+f32(j)*axis;
        var size: f32 = mix(r,s,f32(j));
        var mid: f32 = dot(origin,ray);
        var gap: vec3f = mid*ray-origin;
        var delta: f32 = size*size-dot(gap,gap);
        if (delta<0.0) { continue; }
        for (var k: i32 = 0; k<2; k++) {
            var d: f32 = mid+(2.0*f32(k)-1.0)*sqrt(delta);
            if (d<=0.001 || d>=best.a) { continue; }
            var u: f32 = base+d*slope;
            if ((j==0 && u<=0.0) || (j==1 && u>=h)) { best=vec4f(normalize(ray*d-origin),d); }
        }
    }
    return best;
}

fn fish(eye: vec3f, ray: vec3f, a: vec4f, b: vec4f, hit: vec4f, i: f32, t: f32, spatial: bool) -> vec4f {
    var center: vec3f = 0.5*(a.xyz+b.xyz);
    var dir: vec3f = normalize(b.xyz-a.xyz);
    var right: vec3f = normalize(cross(dir,vec3f(0.0,1.0,0.0)));
    var up: vec3f = cross(right,dir);
    var v: vec3f = center-eye;
    var o: vec3f = vec3f(dot(v,dir),dot(v,up),dot(v,right));
    var d: vec3f = vec3f(dot(ray,dir),dot(ray,up),dot(ray,right));
    var mid: f32 = dot(o,d);
    if ((!spatial && mid<0.0) || mid< -1.71*a.w || mid > hit.a+2.0*a.w || length(o-d*mid) > a.w*1.71) { return hit; }
    var scale: vec3f = vec3f(1.0,3.817,5.891);
    var rd: vec3f = scale*d;
    var ro: vec3f = scale*o;
    var depth: f32 = dot(ro,rd)/dot(rd,rd);
    var q: vec3f = rd*depth-ro;
    var gap: f32 = sq(a.w)-dot(q,q);
    if (gap > 0.0) {
        var z: f32 = depth-sqrt(gap/dot(rd,rd));
        if (spatial && z<=0.001) { z=depth+sqrt(gap/dot(rd,rd)); }
        if (z < hit.a && (!spatial || z>0.001)) {
            var n: vec3f = (rd*z-ro)/a.w;
            var shimmer: f32 = pow(sat(0.81*n.y+0.51*sin(i+3.0*t)),6.0);
            var silver: vec3f = vec3f(0.011,0.197,0.441)*(0.31+sq(n.y)+0.671*n.y);
            silver += vec3f(1.413,2.981,4.631)*shimmer;
            var flank: f32 = bell((n.y+0.147)*7.13)*(1.0-sq(n.x));
            silver += vec3f(0.521,1.317,1.437)*(0.53+shimmer)*flank;
            silver += vec3f(0.241,0.431,0.471)*sat(-n.y-0.21);
            silver *= 1.0-0.94*bell(13.71*length(n.xy-vec2f(0.711,0.217)));
            return vec4f(mix(hit.rgb,marine(silver,z),0.88),z);
        }
    }
    var flap: f32 = 0.451*sin(7.0*t+i);
    if (abs(d.z+d.x*flap) < 0.001) { return hit; }
    var z: f32 = (o.z+flap*(o.x-a.w*0.831))/(d.z+d.x*flap);
    var tail: vec2f = (d.xy*z-o.xy)/a.w;
    var x: f32 = -tail.x-0.838;
    if ((!spatial || z>0.001) && x > 0.0 && x < 0.477+0.47*abs(tail.y) && abs(tail.y) < 0.661*x+0.031 && z < hit.a) {
        return vec4f(mix(hit.rgb,vec3f(0.079,0.319,0.591),0.63),z);
    }
    return hit;
}
fn traceColonies(eye: vec3f, ray: vec3f, behind: vec4f, t: f32, spatial: bool) -> vec4f {
    var hit: vec4f = behind;
    var tile: vec2i = lifeTile(ray);
    var pages: i32 = 12;
    if (!spatial) {
        tile=clamp(vec2i(floor(32.0*ray.xy/ray.z))+vec2i(48,40),vec2i(0),vec2i(95,79));
        pages=6;
    }
    for (var g: i32 = pages-1; g>=0; g--) {
        var kind: i32 = g%6;
        var cell: vec2i = tile+vec2i(48*g,0);
        if (!spatial) {
            var farZ: f32 = eye.z+hit.a*ray.z;
            if (g == 5 && farZ < 7.24) { continue; }
            if (g >= 2 && g < 5 && (farZ < 10.27 || ray.y < 0.0 || ray.x < 0.0)) { continue; }
            cell=tile+vec2i(96*g,0);
        }
        var mask: vec4f = textureLoad(tilesTex,cell,0);
        if (dot(mask,vec4f(1.0)) < 0.5) { continue; }
        for (var k: i32 = 0; k < 4; k++) {
            var bits: u32 = u32(mask[k]);
            for (var j: i32 = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                var first: u32 = bits & (~bits+1u);
                var slot: i32 = i32(bitcast<u32>(f32(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                var i: i32 = g*96+k*24+slot;
                var a: vec4f = textureLoad(faunaTex,vec2i(0,i),0);
                var b: vec4f = textureLoad(faunaTex,vec2i(1,i),0);
                var f: f32 = f32(i);
                if (kind >= 2 && kind < 5) {
                    hit = fish(eye,ray,a,b,hit,f,t,spatial);
                    continue;
                }
                if (!spatial && a.z-eye.z > hit.a*ray.z+1.747) { continue; }
                var p: vec3f = a.xyz-eye;
                var axis: vec3f = b.xyz-a.xyz;
                var tangent: vec3f = axis-ray*dot(ray,axis);
                var u: f32 = sat(-dot(p,tangent)/max(dot(tangent,tangent),0.00001));
                var v: vec3f = p+axis*u;
                if (kind < 2 && u < 0.99 && length(v-ray*dot(ray,v)) > 2.93*b.w) { continue; }
                if (kind < 2 && u > 0.99 && length(v-ray*dot(ray,v)) > 2.56*b.w) { continue; }
                if (kind < 2) {
                    var bend: vec3f = vec3f(0.027*sin(3.18*f+t),0.014,0.037*cos(4.211*f+t));
                    var curve: vec3f = tangent+(bend-ray*dot(ray,bend))*(4.0-8.0*u);
                    var start: vec3f = v+4.0*u*(1.0-u)*bend;
                    u = sat(u-dot(curve,start)/max(0.0001,dot(curve,curve)));
                    v = p+axis*u+4.0*u*(1.0-u)*bend;
                }
                var z: f32 = dot(v,ray);
                var gap: vec3f = z*ray-v;
                var radius: f32 = length(gap);
                if (kind == 5) {
                    if (spatial) {
                        var extent: f32 = max(a.w,b.w)*1.36;
                        if (radius>extent || max(dot(p,ray),dot(p+axis,ray))< -extent || min(dot(p,ray),dot(p+axis,ray))>hit.a+extent) { continue; }
                    } else if (z < 0.0 || z > hit.a+a.w || radius > a.w*1.29) { continue; }
                    var pt: vec3f = eye+z*ray;
                    var mineral: vec2f = vec2f(pt.x+0.41*pt.z,u*length(axis));
                    var shell: f32 = fbm(mineral*vec2f(4.71,2.913));
                    var grain: f32 = noise2(mineral*31.37);
                    var ledge: f32 = bell(5.33*sin(7.11*mineral.y+1.71*shell+f));
                    var width: f32 = mix(a.w,b.w,u)*(0.217+0.691*shell+0.231*grain+0.18*ledge);
                    if (spatial || radius < width) {
                        var dist: f32 = z-sqrt(max(0.0,sq(width)-sq(radius)));
                        var n: vec3f = vec3f(0.0);
                        if (spatial) {
                            var taper: f32 = width/mix(a.w,b.w,u);
                            var wall: vec4f = chimney(p,ray,axis,a.w*taper,b.w*taper,hit.a);
                            dist=wall.w;
                            n=wall.xyz;
                        } else { n=normalize(dist*ray-v); }
                        if (dist < hit.a) {
                            var rim: f32 = sq(1.0-sat(-dot(n,ray)));
                            var stone: vec3f = vec3f(0.071,0.063,0.047)*grain*shell*sat(n.y+0.71);
                            stone += vec3f(1.17,1.19,1.39)*grain*ledge*sat(n.y+0.71)*sq(shell);
                            stone += vec3f(1.131,4.69,7.61)*rim*grain*sq(shell);
                            stone += vec3f(0.151,0.431,0.711)*sq(grain)*shell;
                            hit = vec4f(marine(stone,dist)*0.906,dist);
                        }
                    }
                    continue;
                }
                if (!spatial && (z < -0.131 || z > hit.a+0.43 || radius > b.w*2.51)) { continue; }
                var wrinkle: f32 = noise2(vec2f(39.71*u,f));
                var girth: f32 = a.w*(0.519+0.276*wrinkle+0.23*sq(1.0-u));
                if (radius < girth) {
                    var dist: f32 = z-sqrt(max(0.0,sq(girth)-sq(radius)));
                    if (spatial && dist<=0.001) { dist=z+sqrt(max(0.0,sq(girth)-sq(radius))); }
                    if (dist < hit.a && (dist>0.09 || (spatial && dist>0.001))) {
                        var n: vec3f = normalize(dist*ray-v);
                        var fold: f32 = noise2(vec2f(n.x*13.741+n.z*11.471,u*123.61));
                        var rib: f32 = (0.51+0.211*sin(u*171.0+1.871*sin(u*91.1)+2.37*n.x))*(0.417+0.37*wrinkle+0.841*fold);
                        var lit: f32 = sat(dot(n,vec3f(-0.61,0.54,-0.361)));
                        var shade: vec3f = vec3f(0.819,0.613,0.413)*(0.317+1.37*lit)*rib;
                        shade += vec3f(0.083,0.101,0.141)*sat(n.y+0.21);
                        shade *= 0.17+0.83*smoothstep(0.0,0.49,u);
                        hit = vec4f(marine(shade,dist),dist);
                    }
                }
                var center: vec3f = b.xyz-eye;
                var mid: f32 = dot(center,ray);
                if (spatial) {
                    if (mid< -2.19*b.w || mid>hit.a+2.19*b.w || length(center-mid*ray)>2.19*b.w) { continue; }
                } else if (mid < 0.04 || mid > hit.a+0.319 || length(center-mid*ray) > 2.14*b.w) { continue; }
                var up: vec3f = normalize(axis);
                var right: vec3f = normalize(cross(up,vec3f(0.0,0.0,1.0)));
                var lateral: vec3f = cross(right,up);
                for (var l: i32 = 0; l < 13; l++) {
                    if (l>=8 && ((!spatial && a.z>6.917) || (spatial && mid>=12.0))) { break; }
                    var m: f32 = f32(l);
                    var phi: f32 = m*2.399963+f+sin(t)*0.074;
                    var side: vec3f = right*cos(phi)+lateral*sin(phi);
                    var wave: f32 = uniforms.current*0.33*sin(3.0*t+f+m);
                    var stem: vec3f = normalize(up*(1.061+0.511*sin(m+f))+side*(0.913+wave+0.229*cos(m*4.31+f)));
                    var s: f32 = dot(stem,ray);
                    var v0: f32 = sat((s*mid-dot(stem,center))/(max(0.0001,1.0-s*s)*b.w*1.831));
                    var arch: vec3f = up*1.79;
                    for (var it: i32 = 0; it < 2; it++) {
                        var branch: vec3f = center+b.w*(stem*1.831*v0+arch*v0*(1.0-v0));
                        var grad: vec3f = stem*1.831+arch*(1.0-2.0*v0);
                        grad -= ray*dot(grad,ray);
                        v0 = sat(v0-dot(grad,branch)/(b.w*max(0.001,dot(grad,grad))));
                    }
                    var pos: vec3f = center+b.w*(stem*1.831*v0+arch*v0*(1.0-v0));
                    var depth: f32 = dot(pos,ray);
                    if (depth >= hit.a || depth <= 0.023) { continue; }
                    var q: vec3f = (depth*ray-pos)/b.w;
                    var spread: f32 = sin(3.1415926*v0);
                    var radial: f32 = length(q);
                    if (radial > 0.127+0.348*spread) { continue; }
                    // Draw alternating barbules from each side of the rachis.
                    // Integrate fine gaps into a translucent wash at distance.
                    var radiusB: f32 = (0.031+0.181*spread*(1.0-v0*0.47))*(1.0+0.37*step(6.917,a.z));
                    if (spatial) { radiusB=(0.031+0.181*spread*(1.0-v0*0.47))*(1.0+0.37*smoothstep(5.0,9.0,mid)); }
                    var rim: f32 = radial/radiusB;
                    if (rim > 1.19) { continue; }
                    var barb: f32 = noise2(vec2f(19.73*rim+v0*1.97,f+m*7.11+v0*4.23));
                    var foot: f32 = sat(14.93*depth/(b.w*uniforms.resolution.y));
                    var line: f32 = 4.17*rim-0.97*rim*rim+v0*(6.131+1.71*sin(m+f))+0.41*barb;
                    var fiber: f32 = abs(fract(line)-0.5);
                    var edge: f32 = 0.411-rim*0.251;
                    var hair: f32 = abs(fract(v0*39.71-3.74*rim+1.27*barb)-0.5);
                    var alpha: f32 = 1.0-smoothstep(edge-0.103,edge+0.109,fiber);
                    var vein: f32 = bell(14.73*rim);
                    alpha = max(vein,alpha*(0.931-0.511*smoothstep(0.16,0.47,hair)));
                    var coverage: f32 = mix(alpha,0.613-0.291*rim,foot)*(1.0-smoothstep(0.711,1.177,rim));
                    if (spatial && l>=8) { coverage*=1.0-smoothstep(6.91,12.0,mid); }
                    var glint: f32 = pow(sat(barb*1.14),7.0);
                    var plume: vec3f = vec3f(4.71,0.014,0.007)*(0.129+0.693*barb)*(0.021+sq(v0+0.109))*uniforms.plumes;
                    plume += vec3f(0.977,0.241,0.099)*sq(rim)*glint;
                    plume += vec3f(0.23,0.121,0.197)*(sq(rim)+vein)*v0*0.611;
                    hit = vec4f(mix(hit.rgb,marine(plume,depth),coverage),mix(hit.a,depth,step(0.579,coverage)));
                }
            }
        }
    }
    return hit;
}

fn colonies(eye: vec3f, ray: vec3f, behind: vec4f, t: f32) -> vec4f {
    var m: f32 = whaleView();
    if (m<=0.0) { return traceColonies(eye,ray,behind,t,false); }
    var moved: vec4f = traceColonies(eye,ray,behind,t,true);
    if (m>=1.0) { return moved; }
    return mix(traceColonies(eye,ray,behind,t,false),moved,m);
}

fn shotInk(eye: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    var col: vec3f = hit.rgb;
    var farZ: f32 = eye.z+hit.a*ray.z;
    if (farZ < 8.50 || ray.y < -0.323) { return col; }
    for (var i: i32 = 15; i >= 0; i--) {
        if (8.5+2.67*f32(i) > farZ) { continue; }
        var tip: vec4f = textureLoad(faunaTex,vec2i(1,480+6*i),0);
        var z: f32 = (tip.z-eye.z)/ray.z;
        if (z > hit.a) { continue; }
        var p: vec3f = eye+z*ray-tip.xyz;
        if (p.y < -0.191) { continue; }
        var lift: f32 = max(0.0,p.y);
        var turn: f32 = log(1.1+lift);
        var width: f32 = 0.131+0.197*lift;
        var f: f32 = f32(i);
        var x: f32 = p.x+0.071*lift+0.171*sin(3.61*turn+t+f)*smoothstep(0.0,0.791,lift);
        if (abs(x)>2.19*width) { continue; }
        // A widening train of overlapping sulphide clouds. The centre
        // moves upward by a whole number of repeated lobes per circuit.
        var flow: f32 = 5.71*turn-0.541-6.0*fract(uniforms.time);
        var id: f32 = floor(flow);
        var uv: vec2f = vec2f(x/width,flow-id);
        var rim: f32 = 1.0;
        var pair: f32 = 0.0;
        for (var j: i32 = 0; j < 4; j++) {
            var k: f32 = f32(j)-1.0;
            var slot: f32 = id+k;
            var tag: f32 = slot-6.0*floor(slot/6.0);
            var rand: f32 = hashCell(vec2i(vec2f(f+53.0,tag)));
            var offset: f32 = 0.671*(rand-0.5)+0.11*sin(t*2.0+tag*3.14159265);
            var d: f32 = length(vec2f(uv.x-offset,(uv.y-k)*0.977))-0.64-0.27*rand;
            var fade: f32 = 1.0-smoothstep(1.11,1.91,abs(uv.y-k));
            rim = mix(rim,smoothMin(rim,d,0.31),fade);
            pair += fade*exp(-2.17*sq(d+0.79));
        }
        var shift: vec2f = vec2f(0.741*sin(t),0.691*cos(t));
        var q: vec2f = vec2f(0.871*uv.x+3.71*f,5.511*turn);
        var eddy: f32 = hazeNoise(q*1.37+shift);
        var plume: f32 = hazeNoise(q*3.17+vec2f(1.93*eddy)+shift*2.0);
        var density: f32 = rim+0.931*(eddy-0.53)+0.537*(plume-0.51);
        var depth: f32 = 1.0-smoothstep(-0.271,0.371,density);
        var strength: f32 = smoothstep(-0.074,0.171,p.y)*depth*smoothstep(0.0,1.28,hit.a-z);
        var cloud: vec3f = vec3f(0.0009,0.011,0.029)*(0.11+0.79*plume);
        var light: f32 = bell(3.671*(density+0.091))*smoothstep(0.21,0.817,eddy)*sat(0.63-0.47*uv.x);
        cloud += vec3f(0.021,0.191,0.347)*light*uniforms.sunlight;
        col = mix(col,cloud,strength*(0.741+0.241*sat(pair)));
    }
    return col;
}


// Each lobe follows the same rising logarithmic train as the authored
// spray. Its depth and thickness come from a finite ellipsoid, so it
// can be seen from above and through gaps between the chimneys.
fn ventClouds(eye: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    if (uniforms.vents<=0.0) { return hit.rgb; }
    var bins: vec4f = textureLoad(tilesTex,lifeTile(ray)+vec2i(576,0),0);
    if (dot(bins,vec4f(1.0))<0.5) { return hit.rgb; }
    var flow: f32 = 6.0*fract(uniforms.time);
    var mass: f32 = 0.0;
    var color: vec3f = vec3f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var bits: u32 = u32(bins[lane]);
        for (var b: i32 = 0; b<8; b++) {
            if (bits==0u) { break; }
            var first: u32 = bits & (~bits+1u);
            bits=bits & (bits-1u);
            var i: i32 = 8*lane+i32(bitcast<u32>(f32(first)) >> 23u)-127;
            var index: i32 = 480+6*(i%16)+576*(i/16);
            var tip: vec3f = textureLoad(faunaTex,vec2i(1,index),0).xyz;
            var origin: vec3f = tip-eye;
            var f: f32 = f32(i);
            var top: f32 = min(10.7,9.71-tip.y);
            var endY: f32 = hit.a*ray.y;
            if (max(0.0,endY)<origin.y-0.31 || min(0.0,endY)>origin.y+top+1.71) { continue; }
            for (var j: i32 = 0; j<16; j++) {
                var slot: f32 = f32(j)-1.0-floor(flow);
                var angle: f32 = (slot+0.541+flow)/5.71;
                var lift: f32 = exp(angle)-1.1;
                if (lift<=0.0 || lift>=top) { continue; }
                var tag: f32 = slot-6.0*floor(slot/6.0);
                var rand: f32 = hashCell(vec2i(vec2f(f+53.0,tag)));
                var width: f32 = 0.131+0.197*lift;
                var offset: f32 = 0.671*(rand-0.5)+0.11*sin(t*2.0+tag*3.14159265);
                var curl: f32 = 0.171*sin(3.61*angle+t+f)*smoothstep(0.0,0.791,lift);
                var center: vec3f = origin+vec3f(width*offset-0.071*lift-curl,lift,width*0.37*sin(f+tag*3.17+t));
                var radius: f32 = width*(0.941+0.531*rand);
                var scale: vec3f = vec3f(radius,0.221*(1.1+lift),radius);
                var d: vec3f = ray/scale;
                var p: vec3f = center/scale;
                var a: f32 = dot(d,d);
                var mid: f32 = dot(p,d)/a;
                var radial: vec3f = d*mid-p;
                var gap: f32 = 1.0-dot(radial,radial);
                if (gap<=0.0) { continue; }
                var halfLen: f32 = sqrt(gap/a);
                var lo: f32 = max(0.0,mid-halfLen);
                var hi: f32 = min(hit.a,mid+halfLen);
                if (hi<=lo) { continue; }
                var q: vec3f = d*(lo+0.371*(hi-lo))-p;
                var uv: vec2f = vec2f(q.x+0.471*q.z+3.71*f,5.511*angle+q.y-0.73*q.z);
                var shift: vec2f = vec2f(0.741*sin(t),0.691*cos(t));
                var eddy: f32 = hazeNoise(uv*1.37+shift);
                var plume: f32 = noise2(uv*4.17+vec2f(1.93*eddy)+shift*2.0);
                var density: f32 = sqrt(1.0-gap)-0.731+0.931*(eddy-0.53)+0.537*(plume-0.51);
                var opacity: f32 = 1.0-smoothstep(-0.271,0.371,density);
                var fade: f32 = smoothstep(0.0,0.197,lift)*(1.0-smoothstep(0.77*top,top,lift));
                var weight: f32 = min(2.0,(hi-lo)/width)*opacity*fade*smoothstep(0.0,0.39,gap);
                var cloud: vec3f = vec3f(0.0009,0.011,0.029)*(0.11+0.79*plume);
                var light: f32 = bell(3.671*(density+0.091))*smoothstep(0.21,0.817,eddy)*sat(0.63-0.47*q.x);
                cloud += vec3f(0.021,0.191,0.347)*light*uniforms.sunlight;
                mass+=weight;
                color+=cloud*weight;
            }
        }
    }
    return mix(hit.rgb,color/max(0.00001,mass),1.0-exp(-0.731*mass*smoothstep(0.0,0.141,uniforms.vents)));
}

fn ink(eye: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    var m: f32 = whaleView();
    if (m<=0.0) { return shotInk(eye,ray,hit,t); }
    var moved: vec3f = ventClouds(eye,ray,hit,t);
    if (m>=1.0) { return moved; }
    return mix(shotInk(eye,ray,hit,t),moved,m);
}

// Follow the projected ray back from the bed through a line of shells.
// Each blue mussel is an inclined ellipsoid inside its own cell. Use
// its analytic gradient for the long reflection along the hinge.

fn shellBed(eye: vec3f, ray: vec3f, surface: vec4f) -> vec4f {
    var live: f32 = whaleView();
    var stopT: f32 = surface.a;
    if (live<=0.0 && (stopT>8.71 || ray.y>0.131)) { return surface; }
    stopT = min(stopT,8.71);
    var vertical: f32 = ray.y+0.024*ray.z;
    if (live>0.0 && vertical>0.0) {
        var above: f32 = eye.y+0.024*eye.z;
        var maxT: f32 = (2.17-above)/max(0.00001,vertical);
        if (maxT<=0.0) { return surface; }
        stopT = mix(stopT,min(stopT,maxT),live);
    }
    var foot: vec3f = eye+stopT*ray;
    if (live<=0.0 && (foot.y>1.351 || foot.z>7.27)) { return surface; }
    var band: f32 = min(stopT,mix(0.713,8.71,live));
    var entry: vec3f = eye+(stopT-band)*ray;
    if (min(foot.z,entry.z)>7.27 || max(foot.z,entry.z)< -15.71) { return surface; }
    var endY: f32 = foot.y+0.024*foot.z;
    var entryY: f32 = entry.y+0.024*entry.z;
    if (live>0.0 && min(endY,entryY)>2.17) { return surface; }
    var across: vec2f = vec2f(0.9510565,0.309017);
    var along: vec2f = vec2f(-across.y,across.x);
    var grid: vec2f = vec2f(4.77,3.21);
    var uv: vec2f = grid*vec2f(dot(across,foot.xz),dot(along,foot.xz));
    var dv: vec2f = -grid*vec2f(dot(across,ray.xz),dot(along,ray.xz));
    var stepDir: vec2f = vec2f(1.0);
    if (dv.x < 0.0) { stepDir.x = -1.0; }
    if (dv.y < 0.0) { stepDir.y = -1.0; }
    var cell: vec2f = floor(uv);
    var invD: vec2f = vec2f(1.0)/max(abs(dv),vec2f(0.00001));
    var wall: vec2f = invD*(vec2f(0.5)+stepDir*(cell+vec2f(0.5)-uv));
    var nearT: f32 = stopT;
    var point: vec3f = vec3f(0.0);
    var normal: vec3f = vec3f(0.0);
    var coat: f32 = 0.0;
    var checks: i32 = 6+i32(48.0*live);
    for (var j: i32 = 0; j < 54; j++) {
        if (j>=checks) { break; }
        var id: vec2f = cell;
        var next: f32 = min(wall.x,wall.y);
        if (wall.x < wall.y) { cell.x += stepDir.x; wall.x += invD.x; }
        else { cell.y += stepDir.y; wall.y += invD.y; }
        var seed: f32 = hashCell(vec2i(id));
        var rand: f32 = hashCell(vec2i(id+vec2f(17.0,91.0)));
        var center: vec2f = (id+vec2f(0.5)+0.073*(vec2f(rand,seed)-vec2f(0.5)))/grid;
        var place: vec2f = across*center.x+along*center.y;
        var ground: vec4f = seabed(place);
        var growth: f32 = smoothstep(0.041,0.637,ground.z+0.217*seed)*smoothstep(0.041,0.103,ground.z)*(1.0-smoothstep(4.369,6.31,place.y));
        if (ground.z > 0.041 && growth > 0.041) {
            var roll: f32 = hashCell(vec2i(id+vec2f(43.0,113.0)));
            var shear: f32 = 0.819*(roll-0.5);
            var tilt: f32 = 0.857*(rand-0.5);
            var r: vec3f = vec3f((0.049+0.023*rand)*growth,0.033+0.051*seed,0.101+0.041*seed);
            var o: vec3f = vec3f((uv-center*grid)/grid,foot.y-ground.x+0.063-0.071*growth);
            var origin: vec3f = vec3f(o.x-o.y*shear,o.z-o.y*tilt,o.y)/r;
            var slope: vec2f = -dv/grid;
            var dir: vec3f = vec3f(slope.x-shear*slope.y,ray.y-tilt*slope.y,slope.y)/r;
            var a: f32 = dot(dir,dir);
            var b: f32 = dot(dir,origin);
            var dd: f32 = b*b-a*(dot(origin,origin)-1.0);
            if (live>0.0) {
                var closePt: vec3f = origin-dir*(b/a);
                dd = mix(dd,a*(1.0-dot(closePt,closePt)),live);
            }
            if (dd>0.0) {
                var t: f32 = (-b-sqrt(dd))/a;
                var at: f32 = stopT+t;
                if (at<nearT && at>mix(0.073,0.006,live) && t>-band) {
                    var p: vec3f = origin+dir*t;
                    var m: vec3f = p/r;
                    var xz: vec2f = across*m.x+along*(m.z-tilt*m.y-shear*m.x);
                    nearT = at;
                    normal = normalize(vec3f(xz.x,m.y,xz.y));
                    point = p;
                    coat = roll;
                }
            }
        }
        if (next>band) { break; }
    }
    if (nearT >= stopT) { return surface; }
    var striae: f32 = noise2(vec2f(19.31*point.z+7.11*point.y,point.x*12.711+61.11*coat));
    var flange: f32 = abs(point.x+0.17*point.z+0.811*(coat-0.5));
    var hinge: f32 = bell(27.1*flange);
    var ring: f32 = length(vec2f(point.x,point.z+1.47));
    var grain: f32 = sin(56.71*ring+2.41*coat+2.17*striae);
    var rim: f32 = 1.0-sat(-dot(ray,normal));
    var mirror: vec3f = reflect(ray,normalize(normal+vec3f(striae-0.5,0.0,grain)*0.097));
    var strip: f32 = bell((dot(mirror.xz,across)+0.17)*5.91)*sat(mirror.y+0.317);
    var flash: f32 = pow(sat(dot(mirror,subSun())),41.0);
    var gloss: vec3f = vec3f(0.089,0.319,0.617)*strip*(0.631+0.127*grain)+vec3f(0.739,1.211,1.991)*flash;
    var nacre: vec3f = vec3f(0.024,0.047,0.079)*(0.517+0.079*grain+0.627*coat);
    nacre += vec3f(0.331,0.171,0.073)*bell((ring-0.541)*11.71);
    nacre += vec3f(0.091,0.241,0.411)*rim*rim;
    var enamel: vec3f = (gloss+nacre)*(0.371+0.793*striae)*(1.0-0.817*hinge)*sat(normal.y+0.581);
    var opacity: f32 = (1.0-smoothstep(0.451,0.697,stopT-nearT))*(1.0-smoothstep(7.31,8.67,stopT))*smoothstep(0.0,0.033,stopT-nearT);
    if (live>0.0) {
        var line: f32 = smoothstep(0.0,0.033,surface.a-nearT);
        var visible: f32 = line*(1.0-smoothstep(7.31,8.67,nearT));
        if (surface.a>8.71 || ray.y>0.131 || foot.y>1.351 || foot.z>7.27) { opacity = 0.0; }
        var boundary: f32 = smoothstep(0.0,0.081,band-(stopT-nearT));
        opacity = mix(opacity,visible*boundary,live);
    }
    return mix(surface,vec4f(marine(enamel,nearT),nearT),opacity);
}

fn skeleton(eye: vec3f, ray: vec3f, floorT: f32, t: f32, motion: f32) -> vec4f {
    var hit: vec4f = ribs(eye,ray,floorT,motion);
    hit = spire(eye,ray,hit,motion);
    var p: vec3f = eye+hit.a*ray;
    var color: vec3f = vec3f(0.0);
    if (hit.a < floorT) {
        color = marine(ivory(p,hit.xyz,ray,hit.a,t),hit.a);
    } else if (floorT < 98.0) {
        color = marine(gravel(p,ray,t,floorT),floorT);
        if (floorT>39.71 && whaleView()>0.0) {
            color = mix(color,deep(p,ray,99.0),whaleView()*smoothstep(39.71,57.71,floorT));
        }
    } else {
        var top: f32 = seaHit(eye/2.75,ray)*2.75;
        color = deep(eye+ray*top,ray,top);
        hit.a = min(hit.a,mix(top,min(99.0,(9.504-eye.y)/max(0.02,ray.y)),smoothstep(32.73,38.63,top)));
    }
    return vec4f(color,hit.a);
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var t: f32 = tau();
    var floorT: f32 = hitBed(eye,ray);
    // Blend the two surface evaluations only while leaving the authored
    // framing, where the accelerated rib mask clips a few grazing rays.
    var sweep: f32 = whaleView();
    var sediment: vec4f = vec4f(0.0);
    if (sweep<1.0) { sediment = skeleton(eye,ray,floorT,t,0.0); }
    if (sweep>0.0) {
        var freeView: vec4f = skeleton(eye,ray,floorT,t,1.0);
        sediment = mix(sediment,freeView,sweep);
    }
    var valves: vec4f = shellBed(eye,ray,sediment);
    var object: vec4f = colonies(eye,ray,valves,t);
    var ambient: vec3f = ink(eye,ray,object,t);
    return vec4f(ambient+daylight(uv,object.a),object.a);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
