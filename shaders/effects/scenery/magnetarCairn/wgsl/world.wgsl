// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    umbra: f32,
    storm: f32,
    corona: f32,
    current: f32,
    flux: f32,
    lift: f32,
    mercury: f32,
    roughness: f32,
    dustfall: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var bedTex: texture_2d<f32>;
@group(0) @binding(3) var debrisTex: texture_2d<f32>;
@group(0) @binding(4) var solidsTex: texture_2d<f32>;
@group(0) @binding(5) var nebulaTex: texture_2d<f32>;
@group(0) @binding(6) var mistTex: texture_2d<f32>;
@group(0) @binding(7) var rangeTex: texture_2d<f32>;
@group(0) @binding(8) var snowTex: texture_2d<f32>;
@group(0) @binding(9) var depthTex: texture_2d<f32>;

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
    for (var i: i32 = 0; i < 4; i++) {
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

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }

@group(0) @binding(10) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(11) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn magView() -> f32 {
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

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

fn atlasAngle() -> f32 {
    // Once a ray can cross a pole, sample the entire circumference.
    return mix(2.431,6.28318530718,magView());
}

fn shotEye() -> vec3f {
    var t: f32 = clockPhase();
    var x: f32 = 2.18*(uniforms.travel-0.5)+0.366*sin(2.0*t);
    var y: f32 = 1.614+0.761*(uniforms.altitude-0.5)+0.053*sin(t*3.0);
    var z: f32 = 2.99*(uniforms.approach-0.5);
    return vec3f(x,y,z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Follow the rising basalt beyond the river with a smooth lower bound.
    var radius: f32 = length(eye.xz);
    if (radius>20.0) {
        var scale: f32 = (20.0+10.0*(radius-20.0)/(radius-10.0))/radius;
        eye.x *= scale;
        eye.z *= scale;
    }
    var bank: f32 = abs(eye.x)+2.1;
    var clearance: f32 = 1.15+0.93*smoothstep(2.1,14.0,length(eye.xz))*smoothstep(2.21,11.71,bank)
        +2.78*smoothstep(3.1,19.0,bank)*smoothstep(7.71,27.17,abs(eye.z));
    if (eye.y<clearance+0.16) {
        var floorY: f32 = clearance+0.0256/(clearance+0.32-eye.y);
        eye.y = mix(eye.y,floorY,smoothstep(0.0,0.11,length(eye-shotEye())));
    }
    if (eye.y>7.0) { eye.y = 7.0+5.0*(eye.y-7.0)/(eye.y-2.0); }
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var up: f32 = 1.0-smoothstep(0.62,1.55,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.188);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.032*sin(2.0*t+0.451));
    var yz: vec2f = turn(vec2f(p.y,0.967-0.437*up-0.061*(uniforms.approach-0.5)),-0.003+0.064*(uniforms.altitude-0.5)+0.024*cos(t+0.17));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.127*(uniforms.travel-0.5)+0.079*up+0.056*sin(t));
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }

fn eclipseAxis(t: f32) -> vec3f {
    return normalize(vec3f(0.342+0.026*cos(t),0.332+0.019*sin(t),1.0));
}

fn clouds(p: vec2f) -> vec4f {
    var uv: vec2f = fract(p)*512.0-vec2f(0.5);
    var a: vec2i = (vec2i(floor(uv))+vec2i(512))%vec2i(512);
    var b: vec2i = (a+vec2i(1))%vec2i(512);
    var x: vec4f = textureLoad(mistTex,a,0);
    var y: vec4f = textureLoad(mistTex,vec2i(b.x,a.y),0);
    var z: vec4f = textureLoad(mistTex,vec2i(a.x,b.y),0);
    var w: vec4f = textureLoad(mistTex,b,0);
    var f: vec2f = fract(uv);
    return mix(mix(x,y,f.x),mix(z,w,f.x),f.y);
}

fn distanceAt(z: f32) -> f32 { return 0.191+z*(0.0131+0.000241*z); }
// A meander whose wavelength increases down-valley.
fn bend(z: f32) -> f32 {
    var arm: f32 = 1.417-0.411*exp(-sq((z-4.79)*1.161))+0.233*sin(2.49*z+0.78);
    var curve: f32 = 1.579*cos(0.951*z+0.511)+0.973*cos(0.417*z+0.417);
    return mix(arm,curve,smoothstep(4.879,7.271,z));
}

fn channel(p: vec2f) -> vec2f {
    var width: f32 = 1.011+0.131*cos(1.427*p.y)+0.12*sin(p.y*0.43)+0.022*p.y;
    return vec2f(p.x-bend(p.y),width);
}

// Magnetic poles bind the wet basalt pools to their spike clusters.
fn poleSite(k: i32) -> vec2f {
    if (k == 1) { return vec2f(4.73,7.17); }
    if (k == 2) { return vec2f(-6.935,10.754); }
    if (k == 3) { return vec2f(5.5,15.693); }
    if (k == 4) { return vec2f(-6.37,6.17); }
    if (k == 5) { return vec2f(2.613,11.12); }
    return vec2f(-1.477,5.793);
}

fn basin(x: vec2f) -> f32 {
    var depth: f32 = 4.0;
    for (var i: i32 = 0; i<6; i++) {
        var q: vec2f = (x-poleSite(i))*vec2f(1.21,1.771);
        depth = min(depth,dot(q,q));
    }
    return depth;
}
fn stormAt(coord: vec2f) -> vec3f {
    if (rigChanged() && atlasAngle() > 6.28) {
        let px = fract(coord.x) * 1024.0 - 0.5;
        let py = clamp(coord.y * 384.0 - 0.5, 0.0, 382.999);
        let xBase = i32(floor(px));
        let x0 = ((xBase % 1024) + 1024) % 1024;
        let x1 = (x0 + 1) % 1024;
        let y0 = i32(py);
        let y1 = min(y0 + 1, 383);
        let f = vec2f(fract(px), fract(py));
        let c = mix(textureLoad(nebulaTex, vec2i(x0, y0), 0).xyz, textureLoad(nebulaTex, vec2i(x1, y0), 0).xyz, f.x);
        let d = mix(textureLoad(nebulaTex, vec2i(x0, y1), 0).xyz, textureLoad(nebulaTex, vec2i(x1, y1), 0).xyz, f.x);
        return mix(c, d, f.y);
    }
    let p = clamp(coord * vec2f(1024.0, 384.0) - vec2f(0.5), vec2f(0.0), vec2f(1022.999, 382.999));
    let a = vec2i(p);
    let f = fract(p);
    let c = mix(textureLoad(nebulaTex, a, 0).xyz, textureLoad(nebulaTex, a + vec2i(1, 0), 0).xyz, f.x);
    let d = mix(textureLoad(nebulaTex, a + vec2i(0, 1), 0).xyz, textureLoad(nebulaTex, a + vec2i(1, 1), 0).xyz, f.x);
    return mix(c, d, f.y);
}

// Isotropic overhead crimson plasma canopy eliminating nebulaTex zenith row compression & pole pinch.
fn zenithCanopy(ray: vec3f, t: f32) -> vec3f {
    let swell = vec2f(cos(t), sin(t));
    let uv = ray.xz / (0.34 + max(0.0, ray.y)) * 0.42 + 0.067 * swell;
    let a = clouds(uv);
    let knot = 0.139 * turn(a.xy - vec2f(0.5), a.z * 3.71 + 0.391);
    let b = clouds(uv + knot + vec2f(0.31, 0.041));
    let vortex = uv + 0.071 * (b.xz - vec2f(0.5)) + 0.021 * (a.wz - vec2f(0.5)) + 0.511 * knot;
    let flame = clouds(vortex * 2.33);
    let cirrus = clouds(vortex * 4.33 + 0.057 * flame.xw);
    let charge = 0.337 * uniforms.storm - 0.159 + 0.411 * (a.y - 0.5) + 0.271 * (b.z - 0.5);
    let energy = 0.691 + 0.417 * uniforms.storm;
    let d0 = 0.52 * a.x + 0.30 * b.z + 0.24 * (flame.z - 0.5) + charge;
    let tr = 1.0 - smoothstep(0.34, 0.78, d0) * 0.84;
    let stripe = abs(0.461 * b.z + 0.41 * a.x + 0.139 * flame.w - 0.537);
    let fBase = sat(flame.x + 0.387 * flame.z);
    let fork = bell(stripe * 96.0) * fBase * sq(fBase);
    let shadow = vec3f(0.011, 0.0023, 0.0067) * (0.463 + 1.39 * cirrus.x);
    let scatter = vec3f(0.531, 0.019, 0.027) * (0.14 + 0.55 * sq(b.x) + 0.093 * sq(flame.w));
    var plasma: vec3f = vec3f(1.623, 0.011, 0.017) * (0.147 + 0.911 * sq(b.y) + 1.093 * sq(flame.z));
    plasma += vec3f(3.911, 0.087, 0.031) * (0.173 + 0.827 * uniforms.storm) * fork;
    let jets = sq(sat(1.0 - abs(0.451 * flame.x + 0.371 * cirrus.w + 0.211 * b.y - 0.541) * 27.0));
    plasma += vec3f(1.771, 0.139, 0.073) * jets * sq(cirrus.w);
    var light: vec3f = (1.0 - tr) * (shadow + scatter) + tr * plasma + vec3f(1.173, 0.035, 0.016) * tr * sq(1.0 - tr) * sq(flame.w);
    light += vec3f(2.431, 0.073, 0.017) * sq(1.0 - tr) * fork * sq(cirrus.z);
    return light * energy;
}

fn polarSky(ray: vec3f) -> vec3f {
    let t = clockPhase();
    var x: f32 = atan2(ray.x, max(0.00001, ray.z));
    if (rigChanged()) {
        x = 0.0;
        if (dot(ray.xz, ray.xz) > 0.000001) { x = atan2(ray.x, ray.z); }
    }
    var y: f32 = ray.y / max(0.011, length(ray.xz));
    if (y > 0.5) { y = 1.0 - 0.5 * exp(1.0 - 2.0 * y); }
    var cloud: vec3f = stormAt(vec2f(0.5 + x / atlasAngle(), y));
    if (rigChanged() && ray.y > 0.50) {
        let zW = magView() * smoothstep(0.52, 0.84, ray.y);
        if (zW > 0.0001) {
            cloud = mix(cloud, zenithCanopy(ray, t), zW);
        }
    }
    let axis = eclipseAxis(t);
    if (dot(axis, ray) < 0.917) { return cloud; }
    let yaw = 0.127 * (uniforms.travel - 0.5) + 0.079 * (1.0 - smoothstep(0.62, 1.55, uniforms.resolution.x / uniforms.resolution.y)) + 0.056 * sin(t);
    let pitch = -0.003 + 0.064 * (uniforms.altitude - 0.5) + 0.024 * cos(t + 0.17);
    let u = turn(axis.xz, -yaw);
    let v = turn(ray.xz, -yaw);
    let a = turn(vec2f(axis.y, u.y), -pitch);
    let b = turn(vec2f(ray.y, v.y), -pitch);
    let q = vec2f(v.x, b.x) / max(0.12, b.y) - vec2f(u.x, a.x) / max(0.12, a.y);
    let r = length(q);
    let extent = 0.058 + 0.061 * uniforms.umbra;
    let d = r - extent;
    let polar = q / max(0.0001, r);
    let spin = turn(polar, t);
    let swell = vec2f(cos(t), sin(t));
    let fire = fbm(spin * 15.5 + 0.45 * swell + vec2f(d * 24.0));
    let shard = noise2(polar * 76.0 + 0.65 * swell);
    let streamer = pow(sat(0.35 + 0.65 * fire), 2.4) * (0.55 + 0.45 * shard);
    let rayBand = exp(-max(d, 0.0) * (38.0 + 135.0 * (1.0 - streamer)));
    var rim: vec3f = vec3f(3.6, 0.72, 0.42) * (0.12 + 2.2 * streamer) * rayBand;
    rim += vec3f(11.5, 8.2, 6.4) * exp(-abs(d) * 920.0);
    let inner = vec3f(0.0027, 0.0007, 0.0013) + vec3f(0.04, 0.003, 0.001) * exp(min(0.0, d) * 85.0);
    if (d < -0.003) { return inner; }

    let knot = bell((polar.x + 0.843) * 10.0) * sat(polar.y + 0.11);
    let feather = noise2(13.71 * polar + vec2f(d * 43.0, 0.171 * cos(t)));
    rim += vec3f(5.3, 2.17, 1.611) * knot * bell(d * 79.0);
    rim += vec3f(1.317, 0.441, 0.369) * exp(-abs(d) * 57.0) * (0.591 + 0.91 * sq(feather));
    let light = cloud + rim * (0.69 + 1.107 * uniforms.corona);
    return mix(inner, light, smoothstep(-0.00137, 0.00131, d));
}

fn ridgeHeight(column: i32, row: i32, f: f32) -> vec4f {
    let r0 = clamp(row, 0, 191);
    if (rigChanged() && atlasAngle() > 6.28) {
        let c0 = ((column % 1536) + 1536) % 1536;
        let c1 = (c0 + 1) % 1536;
        return mix(textureLoad(rangeTex, vec2i(c0, r0), 0), textureLoad(rangeTex, vec2i(c1, r0), 0), f);
    }
    let lo = vec2i(clamp(column, 0, 1534), r0);
    return mix(textureLoad(rangeTex, lo, 0), textureLoad(rangeTex, lo + vec2i(1, 0), 0), f);
}

fn ridgeLightAuthored(ix: i32, iz: i32, u: f32, field: vec4f, rd: vec3f) -> vec3f {
    var r: f32 = 22.0+(f32(iz)+0.5)*0.57;
    var across: f32 = ridgeHeight(ix+1,iz,u).y-ridgeHeight(ix-1,iz,u).y;
    var along: f32 = ridgeHeight(ix,iz+1,u).y-ridgeHeight(ix,iz-1,u).y;
    var n: vec3f = normalize(vec3f(-across/(0.003166*(atlasAngle()/2.431)*r),1.0,-along/1.14));
    var x: f32 = (f32(ix)+0.5+u)/1536.0;
    if (rigChanged()) { x = 0.5+(x-0.5)*(atlasAngle()/2.431); }
    var strata: f32 = 0.073*sin(21.1*x+1.7)+0.039*sin(47.19*x);
    var face: vec2f = vec2f(x,rd.y)*vec2f(14.7,6.73);
    var fold: vec4f = clouds(face*0.41);
    var ice: vec4f = clouds(vec2f(face.x*0.937+face.y*0.27+0.086*fold.y,face.y*0.44));
    var fiss: f32 = (face.x+0.211*face.y+0.371*fold.z)*2.71;
    var wind: vec4f = clouds(vec2f(fiss*0.23,rd.y+1.17*strata));
    var gully: f32 = 1.0-abs(wind.y*2.0-1.0);
    var high: f32 = smoothstep(0.019,0.119,field.x);
    var deposits: f32 = (0.19*n.y+0.091*n.x+0.14*field.w+0.217*fold.z+0.227*gully+0.171*ice.w+0.173*wind.w);
    var snow: f32 = smoothstep(0.717,0.931,deposits)*field.z*high*(0.271+0.837*smoothstep(0.371,0.693,fold.x+0.33*ice.z));
    var rib: f32 = 0.613*face.x+face.y+0.137*fold.z+0.081*wind.z;
    var snowbank: f32 = smoothstep(0.717,0.937,0.919*clouds(vec2f(rib*0.717,0.197*face.x)).z+0.31*gully);
    snow = sat(snow+snowbank*field.z*high*smoothstep(0.337,0.651,x));
    var sun: f32 = sat(0.31+0.617*n.y-0.476*n.x);
    var fissure: f32 = sat(0.31*fold.y+0.33*ice.w+0.29*ice.z+0.19*gully);
    var crust: f32 = sat(0.27+0.551*n.y+0.387*n.x-0.317*n.z);
    var rock: vec3f = mix(vec3f(0.011,0.006,0.013),vec3f(0.107,0.057,0.073),fissure);
    rock *= (0.217+0.971*crust)*(0.111+0.891*ice.z+0.391*wind.w);
    var frost: vec3f = vec3f(0.573,0.481,0.533)*(0.117+0.813*ice.w);
    rock = mix(rock,frost,snow*(0.19+0.713*crust));
    rock += vec3f(0.481,0.119,0.047)*high*pow(sun,3.1)*sq(fissure);
    var atlas: vec2f = vec2f(x+0.000371*r,rd.y);
    var t: f32 = clockPhase();
    var mist: vec4f = clouds(atlas*vec2f(1.17,4.77)+vec2f(0.031*cos(t),0.007*sin(t)));
    var vapor: vec4f = clouds(atlas*vec2f(2.21,9.31)+0.071*mist.xy);
    var billow: f32 = 0.531*mist.x+0.387*vapor.z+0.101*mist.w;
    var horizon: f32 = 0.017+0.261*abs(x-0.427)+0.191*(billow-0.47);
    var optical: f32 = bell((rd.y-horizon)*16.9)*(0.33+1.157*billow);
    var pigment: f32 = sat(0.441+0.413*mist.w+0.381*vapor.z);
    var low: f32 = bell((rd.y+0.007+0.047*(billow-0.5))*21.3);
    var scatter: f32 = sat(0.00117*r+low*(0.097+0.231*billow)+optical*(0.161+0.291*uniforms.dustfall));
    var red: vec3f = vec3f(0.701,0.237,0.191)*(0.471+0.489*mist.z);
    var haze: vec3f = mix(red,vec3f(0.241,0.091,0.097),sat(1.073*high-0.291*pigment));
    var distanceFog: f32 = smoothstep(41.0,81.0,r);
    var lit: vec3f = rock+vec3f(0.121,0.061,0.073)*sq(distanceFog)*sq(ice.x+0.137);
    lit *= 0.71+0.37*distanceFog;
    return mix(lit,haze,scatter);
}

fn ridgeLightDome(ix: i32, iz: i32, u: f32, field: vec4f, rd: vec3f, az: f32) -> vec3f {
    let angle = atlasAngle();
    let r = 22.0 + (f32(iz) + 0.5) * 0.57;
    let across = ridgeHeight(ix + 1, iz, u).y - ridgeHeight(ix - 1, iz, u).y;
    let along = ridgeHeight(ix, iz + 1, u).y - ridgeHeight(ix, iz - 1, u).y;
    let n = normalize(vec3f(-across / (0.003166 * (angle / 2.431) * r), 1.0, -along / 1.14));
    let ca = cos(az);
    let sa = sin(az);
    let nW = vec3f(n.x * ca - n.z * sa, n.y, n.x * sa + n.z * ca);
    let turnU = az * 0.15915494309;
    let strata = 0.073 * sin(22.0 * az + 1.7) + 0.039 * sin(48.0 * az);
    // Exact integer multiples of turnU -> mathematically 0 seam at +-180 deg.
    let fold = clouds(vec2f(16.0 * turnU, rd.y * 2.76));
    let ice = clouds(vec2f(36.0 * turnU + 0.086 * fold.y, rd.y * 2.96));
    let wind = clouds(vec2f(24.0 * turnU + 0.12 * fold.z, rd.y + 1.17 * strata));
    let gully = 1.0 - abs(wind.y * 2.0 - 1.0);
    let high = smoothstep(0.019, 0.119, field.x);
    let deposits = (0.19 * n.y + 0.091 * n.x + 0.14 * field.w + 0.217 * fold.z + 0.227 * gully + 0.171 * ice.w + 0.173 * wind.w);
    var snow: f32 = smoothstep(0.717, 0.931, deposits) * field.z * high * (0.271 + 0.837 * smoothstep(0.371, 0.693, fold.x + 0.33 * ice.z));
    let snowbank = smoothstep(0.717, 0.937, 0.919 * clouds(vec2f(18.0 * turnU + 0.09 * fold.z, rd.y * 4.8 + 0.06 * wind.z)).z + 0.31 * gully);
    snow = sat(snow + snowbank * field.z * high * 0.55);
    let t = clockPhase();
    let eAxis = eclipseAxis(t);
    let sun = sat(0.26 + 0.52 * nW.y + 0.56 * dot(nW, eAxis));
    let fissure = sat(0.31 * fold.y + 0.33 * ice.w + 0.29 * ice.z + 0.19 * gully);
    let crust = sat(0.27 + 0.551 * n.y + 0.387 * n.x - 0.317 * n.z);
    var rock: vec3f = mix(vec3f(0.011, 0.006, 0.013), vec3f(0.107, 0.057, 0.073), fissure);
    rock *= (0.217 + 0.971 * crust) * (0.111 + 0.891 * ice.z + 0.391 * wind.w);
    let frost = vec3f(0.573, 0.481, 0.533) * (0.117 + 0.813 * ice.w);
    rock = mix(rock, frost, snow * (0.19 + 0.713 * crust));
    rock += vec3f(0.481, 0.119, 0.047) * high * sun * sq(sun) * sq(fissure);
    let mist = clouds(vec2f(3.0 * turnU + 0.00043 * r + 0.031 * cos(t), rd.y * 4.77 + 0.007 * sin(t)));
    let vapor = clouds(vec2f(6.0 * turnU + 0.00081 * r + 0.071 * mist.x, rd.y * 9.31 + 0.071 * mist.y));
    let billow = 0.531 * mist.x + 0.387 * vapor.z + 0.101 * mist.w;
    let eAz = atan2(eAxis.x, eAxis.z);
    let dE = abs(atan2(sin(az - eAz), cos(az - eAz)));
    let horizon = 0.017 + 0.085 * min(dE, 1.8) + 0.191 * (billow - 0.47);
    let optical = bell((rd.y - horizon) * 16.9) * (0.33 + 1.157 * billow);
    let pigment = sat(0.441 + 0.413 * mist.w + 0.381 * vapor.z);
    let low = bell((rd.y + 0.007 + 0.047 * (billow - 0.5)) * 21.3);
    let scatter = sat(0.00117 * r + low * (0.097 + 0.231 * billow) + optical * (0.161 + 0.291 * uniforms.dustfall));
    let red = vec3f(0.701, 0.237, 0.191) * (0.471 + 0.489 * mist.z);
    let haze = mix(red, vec3f(0.241, 0.091, 0.097), sat(1.073 * high - 0.291 * pigment));
    let distanceFog = smoothstep(41.0, 81.0, r);
    var lit: vec3f = rock + vec3f(0.121, 0.061, 0.073) * sq(distanceFog) * sq(ice.x + 0.137);
    lit *= 0.71 + 0.37 * distanceFog;
    return mix(lit, haze, scatter);
}

fn ridgeLight(ix: i32, iz: i32, u: f32, field: vec4f, rd: vec3f) -> vec3f {
    if (!rigChanged()) {
        return ridgeLightAuthored(ix, iz, u, field, rd);
    }
    let angle = atlasAngle();
    let az = ((f32(ix) + 0.5 + u) / 1536.0 - 0.5) * angle;
    let fwdW = mix(1.0, 1.0 - smoothstep(0.82, 1.18, abs(az)), magView());
    if (fwdW >= 0.9999) {
        return ridgeLightAuthored(ix, iz, u, field, rd);
    }
    if (fwdW <= 0.0001) {
        return ridgeLightDome(ix, iz, u, field, rd, az);
    }
    return mix(ridgeLightDome(ix, iz, u, field, rd, az), ridgeLightAuthored(ix, iz, u, field, rd), fwdW);
}

fn valley(dir: vec3f) -> vec3f {
    let h = dir.y / max(0.31, length(dir.xz));
    var az: f32 = atan2(dir.x, max(0.0001, dir.z));
    if (rigChanged()) {
        az = 0.0;
        if (dot(dir.xz, dir.xz) > 0.000001) { az = atan2(dir.x, dir.z); }
    }
    var ceilH: f32 = 0.369;
    if (rigChanged()) { ceilH = mix(0.369, 0.58, magView()); }
    if (h > ceilH) { return polarSky(dir); }
    let angle = atlasAngle();
    let rawPx = (az / angle + 0.5) * 1536.0 - 0.5;
    var ix: i32 = 0;
    var ix1: i32 = 1;
    var f: f32 = 0.0;
    if (rigChanged() && angle > 6.28) {
        let iBase = i32(floor(rawPx));
        ix = ((iBase % 1536) + 1536) % 1536;
        ix1 = (ix + 1) % 1536;
        f = fract(rawPx);
    } else {
        let px = clamp(rawPx, 1.0, 1533.99);
        ix = i32(px);
        ix1 = ix + 1;
        f = fract(px);
    }
    for (var j: i32 = 0; j < 12; j++) {
        let high = max(textureLoad(snowTex, vec2i(ix, j), 0), textureLoad(snowTex, vec2i(ix1, j), 0));
        if (h > high.w) { continue; }
        for (var i: i32 = 0; i < 16; i++) {
            if (h > high[i / 4]) { continue; }
            let z = j * 16 + i;
            let p = ridgeHeight(ix, z, f);
            if (h > p.x) { continue; }
            return ridgeLight(ix, z, f, p, dir);
        }
    }
    if (rigChanged() && dir.y < -0.02) {
        let baseHaze = vec3f(0.28, 0.11, 0.10);
        return mix(polarSky(dir), baseHaze, magView() * (1.0 - smoothstep(-0.18, -0.02, dir.y)));
    }
    return polarSky(dir);
}

fn chrome(ray: vec3f, t: f32) -> vec3f {
    var y: f32 = ray.y;
    var h: f32 = y/max(length(ray.xz),0.031);
    var axis: vec3f = eclipseAxis(t);
    var alignment: f32 = sat(dot(ray,axis));
    var az: f32 = atan2(ray.x,ray.z+0.000001);
    var motion: f32 = magView();
    // Match the phase and slope of each metallic band across the rear meridian.
    var wrapPhase: f32 = az*smoothstep(1.79,3.08,abs(az))*smoothstep(0.0,0.23,motion);
    var curl: vec4f = clouds(ray.xy*0.317+vec2f(0.371*ray.z,0.053*sin(t)));
    var whorl: f32 = curl.x+0.237*(curl.z-0.5);
    var metal: f32 = 0.5+0.5*sin(21.71*h+7.43*whorl+0.317*sin(t));
    var soil: vec3f = mix(vec3f(0.002,0.002,0.007),vec3f(0.137,0.091,0.109),sq(whorl));
    var low: f32 = 0.073+0.087*sin(7.17*az-0.17*wrapPhase)+0.193*(curl.z-0.5);
    if (y<low-0.22) { return soil; }
    var plasma: vec3f = vec3f(0.317,0.019,0.023)*sq(whorl);
    var weight: f32 = (1.0-smoothstep(0.981,1.21,abs(az)))*(1.0-smoothstep(0.761,0.981,h));
    if (motion>0.0) {
        var edge: f32 = 0.5*atlasAngle()-0.006;
        var cover: f32 = 1.0-smoothstep(edge-0.23,edge,abs(az));
        cover *= smoothstep(-0.073,0.011,y)*(1.0-smoothstep(1.19,1.97,h));
        weight = mix(weight,cover,motion);
    }
    if (weight>0.0) { plasma = mix(plasma,polarSky(ray),weight); }
    var silver: f32 = smoothstep(0.141,0.53,y+0.417*(whorl-0.51));
    var band: vec3f = mix(vec3f(0.011,0.007,0.017),vec3f(0.681,0.653,0.731),silver);
    band *= 0.137+0.511*whorl;
    var strip: f32 = bell((h-0.261+0.097*sin(4.31*az-0.31*wrapPhase)-0.17*(curl.y-0.5))*27.0);
    var broad: f32 = bell((h-0.351+0.073*sin(4.71*az+0.29*wrapPhase))*7.31);
    var key: vec3f = vec3f(1.21,1.127,1.16);
    band += key*(2.431*strip+0.617*broad*metal)*pow(alignment,4.0);
    band += key*bell((h-0.487+0.137*cos(3.171*az-0.171*wrapPhase)+0.071*(curl.z-0.5))*47.0)*2.383;
    band += vec3f(0.751,0.039,0.017)*bell((y-low)*9.71)*(0.29+0.811*curl.z);
    band += plasma*(0.113+0.387*pow(alignment,9.0));
    band *= 0.397+0.737*smoothstep(0.217,0.419,abs(h-0.417+0.097*cos(6.53*az+0.47*wrapPhase))+0.569*whorl);
    return mix(soil,band,smoothstep(low-0.22,low+0.18,y));
}

fn wetSpike(local: vec3f, rd: vec3f, t: f32) -> vec3f {
    var r: f32 = length(local.xz);
    var v: f32 = sat((0.769-local.y)/1.427);
    var az: f32 = atan2(local.z,local.x+0.000001);
    var slope: f32 = 0.513*v+0.411*pow(v,5.0);
    var plane: vec3f = vec3f(local.x,r*slope,local.z);
    plane += vec3f(-local.z,0.0,local.x)*0.071*sin(6.0*az+0.763*local.y);
    var n: vec3f = normalize(plane+vec3f(0.0,0.000001,0.0));
    var refl: vec3f = reflect(rd,n);
    var fres: f32 = pow(1.0-sat(dot(-rd,n)),2.2);
    var spec: f32 = pow(sat(dot(refl,eclipseAxis(t))),57.0);
    var tip: f32 = smoothstep(0.031,0.73,local.y);
    var mirror: vec3f = chrome(refl,t)*(0.231+0.617*fres);
    mirror = mix(mirror,vec3f(dot(mirror,vec3f(0.237,0.679,0.084))),0.461);
    var strip: f32 = bell((refl.x+0.311+0.163*refl.z)*17.31);
    mirror += vec3f(1.77,1.63,1.91)*(spec+0.781*strip)*(0.41+0.619*tip);
    mirror += vec3f(0.193,0.091,0.107)*fres*(0.157+0.41*(1.0-tip));
    return vec3f(0.003,0.003,0.007)+mirror;
}
fn mineral(q: vec3f, normal: vec3f, view: vec3f, t: f32, seed: f32) -> vec3f {
    var p: vec2f = vec2f(q.x+0.563*q.y+seed,q.z+1.072*q.y);
    var nick: f32 = fbm(p*6.89);
    var chip: f32 = noise2((p+q.yz*0.793)*86.37+vec2f(nick*5.31));
    var foil: f32 = fbm(vec2f(28.46*q.x+7.37*q.z,26.79*q.y-4.93*q.z)+vec2f(nick*3.59));
    var face: f32 = noise2(p*13.51+vec2f(nick*2.0));
    var flake: vec3f = vec3f(chip-0.5,nick-0.42,foil-0.467);
    var n: vec3f = normalize(normal+flake*(0.197+0.621*uniforms.roughness));
    var axis: vec3f = eclipseAxis(t);
    var r: vec3f = reflect(view,n);
    var day: f32 = sat(dot(axis,n));
    var fres: f32 = pow(1.0-sat(dot(-view,n)),3.8);
    var light: f32 = smoothstep(0.36,0.697,nick*0.52+foil*0.64);
    var gleam: f32 = pow(sat(dot(axis,r)),28.0);
    var paper: f32 = pow(sat(dot(normalize(vec3f(-0.37,0.71,-0.282)),r)),10.0);
    var base: vec3f = mix(vec3f(0.008,0.006,0.008),vec3f(0.071,0.049,0.044),light);
    var color: vec3f = base*(0.36+0.336*n.y+0.56*face);
    color += vec3f(0.691,0.031,0.009)*day*day*(0.24+0.86*chip)*(0.24+0.65*light);
    color += vec3f(0.173,0.047,0.031)*fres*(0.34+0.7*face);
    color += vec3f(0.601,0.557,0.64)*(0.107*paper+0.831*gleam)*(0.058+light*0.819)*sq(chip*1.23);
    color += vec3f(0.448,0.072,0.041)*ridge(nick-0.594,0.018)*ridge(foil-0.426,0.045)*chip;
    var cleavage: f32 = abs(foil+0.19*nick-0.593);
    var fissure: f32 = 1.0-smoothstep(0.001,0.027,cleavage);
    var scratch: f32 = bell((cleavage-0.027)*97.0);
    var quartz: f32 = pow(sat(0.217+0.617*chip+0.331*foil),7.1);
    var source: vec3f = normalize(vec3f(0.593,0.693,0.417));
    var flash: f32 = pow(sat(dot(source,r)),16.11);
    color *= 0.87-0.57*fissure;
    color += vec3f(0.419,0.371,0.421)*quartz*(0.033+0.717*scratch+0.19*sq(day));
    color += vec3f(1.823,1.713,1.769)*flash*(0.059+quartz*1.971);
    color += vec3f(0.931,0.071,0.019)*scratch*sq(foil)*sq(day);
    return color;
}

fn ash(color: vec3f, depth: f32, h: f32, plume: f32) -> vec3f {
    var optical: f32 = max(0.0,depth-4.4)*(0.0079+0.014*uniforms.dustfall);
    optical *= (0.347+plume*1.17)*exp(-max(0.0,h)*0.33);
    return mix(color,vec3f(0.613,0.237,0.211)*(0.72+0.48*plume),sat(optical));
}

// A half turn carries the stones and mercury to the rear basin.
// Its channel and magnetic poles use this same world transform.
fn rearStone(item: vec4f) -> vec4f {
    return vec4f(-item.x,item.y,-item.z-2.27,item.w);
}
fn rockYaw(i: i32, seed: f32, t: f32) -> f32 {
    if (i<15) {
        var angle: f32 = f32(i)*1.911-0.52+0.271*sin(t+seed*4.6);
        if (i%3==1) { angle += 0.641; }
        return angle;
    }
    if (i>=144) { return seed*5.1+t; }
    return seed*5.1;
}

// Oblique joint planes intersect a narrowed base. Several sizes of
// fracture break their silhouette before the finer ore is shaded.
fn intoRock(p: vec3f, id: f32) -> vec3f {
    var q: vec3f = p;
    var turnB: f32 = 0.41*id-0.177;
    q = vec3f(turn(p.xy,turnB),p.z);
    q = vec3f(q.x,turn(q.yz,0.44*id-0.295));
    return q;
}

fn block(q: vec3f, id: f32, i: i32) -> f32 {
    if (i < 15) {
        var taper: f32 = 0.652;
        if (i%3 == 0) { taper = 0.868; }
        var side: f32 = max(abs(q.x)-0.957,abs(q.z+0.211*q.x)-0.684);
        var end: f32 = max(abs(0.798*q.x+0.621*q.z)-0.793,abs(0.65*q.x-0.76*q.z)-0.78);
        var y: f32 = q.y+0.037*q.x+0.141*q.z;
        y -= 0.039*(0.5-abs(q.x))*sin(7.0*q.z+3.7*q.y);
        var heel: f32 = max(0.0,abs(q.x)-0.476);
        y += 0.17*heel;
        side = max(side,0.531*q.x-0.947*q.z-0.723);
        side = max(side,-0.361*q.x-0.892*q.z-0.631);
        var cap: f32 = max(y-0.244,-y-0.273);
        if (i%3 == 1) { cap = max(y-0.279,-y-0.371); }
        if (i%3 == 0) { cap = max(y-0.361,-y-0.673); }
        var d: f32 = max(max(side,end)-taper*y,cap);
        if (d > 0.161) { return d-0.061; }
        var u: vec2f = vec2f(q.x-0.317*q.y,q.z+q.y*0.511)+vec2f(22.0*id);
        var fissure: f32 = abs(noise2(vec2f(q.x+0.911*q.z,q.y-0.31*q.z)*3.34)-0.427);
        var splinter: f32 = 1.0-smoothstep(0.003,0.113,fissure);
        var joint: f32 = abs(noise2(u*3.7)-0.56);
        d += 0.174*joint+0.031*noise2(u*9.43)+0.027*splinter-0.043;
        d = max(d,0.837*q.x-0.461*q.y+0.341*q.z-0.747);
        d = max(d,-0.674*q.x+0.391*q.y-0.877*q.z-0.797);
        d = max(d,abs(0.524*q.x+0.664*q.y+0.536*q.z)-0.794);
        return d;
    }
    var d: f32 = max(abs(q.y+(0.62*id-0.269)*q.x-0.142*q.z)-0.543,max(abs(q.x)-0.856,abs(q.z)-0.685));
    d = max(d,abs(0.601*q.x-0.797*q.z+0.294*q.y)-0.783);
    d = max(d,abs(0.627*q.z+0.537*q.x+0.537*q.y)-0.692);
    d = max(d,abs(-0.426*q.y+0.824*q.z+0.367*q.x)-0.648);
    if (d > 0.209) { return d-0.093; }
    if (i < 144) {
        var u: vec2f = vec2f(q.x-0.316*q.y,q.z+0.789*q.y);
        var crack: f32 = abs(noise2(u*3.49+vec2f(id*57.5))-0.497);
        var groove: f32 = 1.0-smoothstep(0.003,0.121,crack);
        d += 0.113*groove+0.093*noise2((q.xy+q.yz*0.58)*6.45)-0.067;
        d = max(d,abs(0.67*q.y+0.614*q.z-0.777*q.x)-0.727);
    }
    return d;
}

fn planeDistance(p: vec3f, id: f32, i: i32) -> f32 { return block(intoRock(p,id),id,i); }

fn facet(q: vec3f, id: f32, i: i32) -> vec3f {
    var k: vec2f = vec2f(0.004,-0.004);
    return normalize(vec3f(0.0,0.0000001,0.0)+k.xyy*planeDistance(q+k.xyy,id,i)+k.yyx*planeDistance(q+k.yyx,id,i)+k.yxy*planeDistance(q+k.yxy,id,i)+k.xxx*planeDistance(q+k.xxx,id,i));
}

fn polish(ro: vec3f, rd: vec3f, t: f32, stone: vec4f) -> vec4f {
    var slot: i32 = i32(stone.w)-1;
    var rear: bool = slot>=576;
    var which: i32 = slot%576;
    var local: vec3f = stone.xyz;
    var item: vec4f = textureLoad(debrisTex,vec2i(0,which),0);
    if (rear) { item = rearStone(item); }
    var depth: f32 = dot(item.xyz-ro+local*item.w,rd);
    var id: f32 = hashCell(vec2i(vec2f(f32(which),1.0)));
    var angle: f32 = rockYaw(which,id,t);
    if (rear) { angle += 3.14159265359; }
    var p: vec3f = ro+rd*depth;
    var color: vec3f = vec3f(0.0);
    if (which >= 384) {
        var n: vec3f = normalize(local+vec3f(0.0,0.000001,0.0));
        if (rigChanged() && dot(n,rd)>0.0) { n = -n; }
        var r: vec3f = reflect(rd,n);
        color = chrome(r,t)*vec3f(0.93,0.971,1.091);
        color += vec3f(0.671,0.673,0.731)*smoothstep(0.0,0.819,n.y)*sq(1.0-0.371*n.x);
        color += vec3f(1.073,0.049,0.017)*bell((n.y-0.073)*21.7)*(0.163+0.771*abs(n.x));
        color += vec3f(4.1,3.45,2.93)*pow(sat(dot(r,normalize(vec3f(0.141,0.87,-0.45)))),17.0);
        color += vec3f(0.224,0.115,0.116)*pow(1.0-sat(dot(-rd,n)),3.0);
    } else if (which >= 288) {
        color = wetSpike(local,rd,t);
    } else {
        var q: vec3f = vec3f(turn(local.xz,angle),local.y).xzy;
        var face: vec3f = facet(q,id,which);
        var n: vec3f = vec3f(turn(face.xz,-angle),face.y).xzy;
        if (rigChanged() && dot(n,rd)>0.0) { n = -n; }
        color = mineral(q*1.86,n,rd,t,id*31.4);
        var sheen: f32 = fbm(vec2f(4.17*q.y-2.84*q.z,2.63*q.x+1.68*q.y)+vec2f(id));
        color += vec3f(0.047,0.045,0.051)*sq(sheen)*sat(n.y+0.187);
        color += vec3f(0.276,0.031,0.019)*sq(sat(n.x))*sq(sheen)*smoothstep(0.21,0.28,id);
        var grain: vec2f = vec2f(q.x-0.44*q.z,q.y+0.478*q.z)+vec2f(0.057*sheen);
        var plate: f32 = fbm(grain*9.81);
        var glint: f32 = noise2(grain*109.77);
        var spec: f32 = smoothstep(0.49,0.95,dot(n,normalize(vec3f(0.554,0.613,-0.381))));
        var top: f32 = smoothstep(0.15,0.91,n.y);
        color += vec3f(0.249,0.093,0.061)*spec*(0.12+sq(plate))*(0.13+glint);
        color += vec3f(0.023,0.031,0.051)*top*plate;
        color += vec3f(0.583,0.061,0.027)*sq(sat(-0.92*n.x+0.272*n.y))*sq(plate);
        color += vec3f(0.197,0.165,0.159)*smoothstep(0.785,1.0,glint)*sq(sat(n.x+n.y));
        if (which < 15) {
            var cleavage: f32 = noise2(vec2f(q.z+0.384*q.x,q.y)*18.21);
            var fleck: f32 = noise2(vec2f(q.x-0.324*q.y,q.z+q.y)*121.53);
            var silver: vec3f = vec3f(0.813,0.703,0.677)*sq(fleck)*sq(cleavage);
            color += silver*(0.093+3.371*sat(n.y+n.x*0.873));
            color += vec3f(0.377,0.074,0.026)*sat(-n.y)*(0.092+0.793*sq(cleavage))*sat(n.z+0.817);
            var broken: f32 = abs(noise2(vec2f(q.x+q.y,q.z-q.y)*3.34)-0.37);
            var crack: f32 = 1.0-smoothstep(0.001,0.028,broken);
            color *= 1.0-0.692*crack;
            var planar: f32 = sat(dot(n,normalize(vec3f(0.711,0.517,-0.671))));
            color += vec3f(0.743,0.527,0.477)*sq(sq(planar))*cleavage*(0.071+1.73*sq(fleck));
        } else if (which < 144) {
            var cuts: vec3f = intoRock(q,id);
            var veinPlane: vec2f = vec2f(cuts.x-0.437*cuts.y,cuts.z-0.397*cuts.y);
            var metal: f32 = noise2(veinPlane*69.37+vec2f(3.13*sheen));
            var split: f32 = abs(noise2(veinPlane*8.341+vec2f(0.119*metal))-0.631);
            color *= (0.411+0.491*metal)*(0.317+0.71*smoothstep(0.173,0.441,p.y));
            var vein: f32 = abs(0.677*metal+0.373*sheen-0.423);
            color *= (0.73+0.391*smoothstep(0.003,0.13,vein))*smoothstep(0.0,0.061,split);
            color += vec3f(1.091,0.073,0.027)*sat(n.x+0.107)*sq(metal)*sq(sheen);
            color += vec3f(1.171,0.971,0.913)*sq(sq(metal))*sq(sat(n.y))*sq(sheen);
        }
    }
    return vec4f(ash(color,depth,p.y,0.42),depth);
}

// Distribute the innermost samples down to the point beneath the eye.
// Outside this short interval the authored radial spacing is unchanged.
fn bedRadius(z: f32) -> f32 {
    var spread: f32 = magView();
    if (spread<=0.0) { return distanceAt(z); }
    if (z<=0.5) { return 0.0; }
    return distanceAt(z)-distanceAt(0.5)*spread*(1.0-smoothstep(0.5,31.5,z));
}

fn sampleBed(ix: i32, iz: i32, u: f32) -> vec4f {
    var x: i32 = (ix+1536)%1536;
    var z: i32 = clamp(iz,0,511);
    return mix(textureLoad(bedTex,vec2i(x,z),0),textureLoad(bedTex,vec2i((x+1)%1536,z),0),u);
}

fn section(x: f32, z: f32) -> vec4f {
    var ix: i32 = i32(floor(x));
    var iz: i32 = i32(floor(z));
    return mix(sampleBed(ix,iz,fract(x)),sampleBed(ix,iz+1,fract(x)),fract(z));
}

// The river bank folds over itself in a plan view. Sample the same
// packed stone at three angles, suppressing the edge-on projections.
fn aggregate(p: vec3f, axes: vec3f) -> vec4f {
    var sx: vec4f = clouds(p.zy+vec2f(0.131,0.97));
    var sy: vec4f = clouds(p.xz+vec2f(0.571,0.23));
    var sz: vec4f = clouds(p.xy+vec2f(0.73,0.117));
    return axes.x*sx+axes.y*sy+axes.z*sz;
}

fn scree(n: vec3f, rd: vec3f, chips: vec4f, dust: vec4f, wet: f32, width: f32, t: f32) -> vec3f {
    var grain: f32 = smoothstep(0.37,0.739,0.419*dust.w+0.581*dust.y);
    var nick: f32 = sat(2.371*(chips.w-0.491)+0.517);
    var facet: f32 = smoothstep(0.281,0.813,0.351*chips.y+0.713*chips.z);
    var wetEdge: f32 = sat(wet+0.171*facet);
    var clear: f32 = 1.0-smoothstep(0.0057,0.031,width);
    var cleavage: f32 = chips.z+0.213*dust.y+0.091*dust.w-0.583;
    var seam: f32 = smoothstep(0.013,0.051+width,abs(cleavage));
    var lip: f32 = bell(28.71*(cleavage-0.043));
    var cut: f32 = sat(0.73*nick+0.427*facet);
    var offset: vec3f = (chips.xwy-vec3f(0.5))*0.877+(dust.zyw-vec3f(0.5))*clear;
    var face: vec3f = normalize(n+offset*(0.29+0.67*uniforms.roughness));
    var r: vec3f = reflect(rd,face);
    var day: f32 = sat(dot(face,eclipseAxis(t)));
    var fresnel: f32 = 1.0-sat(dot(-rd,face));
    var shale: vec3f = mix(vec3f(0.007,0.004,0.006),vec3f(0.097,0.059,0.051),cut);
    var albedo: f32 = 0.891+0.531*clear*(grain-0.5);
    var color: vec3f = shale*albedo*(0.43+0.31*face.y+0.39*facet);
    color += vec3f(0.673,0.063,0.021)*sq(day)*(0.21+0.57*nick)*(0.271+0.71*facet);
    color += vec3f(0.187,0.039,0.023)*sq(sq(fresnel))*(0.27+0.57*facet);
    var hot: f32 = pow(sat(dot(eclipseAxis(t),r)),19.0);
    var reflection: f32 = pow(sat(dot(normalize(vec3f(0.593,0.693,0.417)),r)),21.0);
    var quartz: f32 = smoothstep(0.69,0.89,0.571*chips.w+0.59*dust.z);
    var flash: f32 = (hot+0.73*reflection)*(0.061+0.27*nick+0.37*wetEdge);
    color += vec3f(0.93,0.857,0.891)*flash*(0.417+0.719*quartz*clear);
    color += vec3f(0.31,0.191,0.173)*sq(grain)*quartz*clear*(0.21+wet);
    var glint: f32 = smoothstep(0.457,0.729,dust.w)*smoothstep(0.31,0.77,nick);
    var lobe: f32 = pow(sat(dot(normalize(vec3f(0.317,0.711,-0.517)),r)),5.0);
    var broken: f32 = clear*(0.113+0.871*sq(glint))*(0.49+0.79*wetEdge);
    color *= 1.0-0.719*(1.0-seam)*clear;
    color += vec3f(0.931,0.233,0.107)*lip*sq(day)*broken;
    color += vec3f(0.811,0.711,0.637)*broken*(0.061+0.51*lip+0.49*lobe+0.291*quartz);
    return color;
}

fn surface(p: vec3f, rd: vec3f, hit: vec4f, t: f32) -> vec3f {
    var x: f32 = hit.y;
    var z: f32 = hit.z;
    var r: f32 = hit.x*length(rd.xz);
    var cell: vec4f = section(x,z);
    var arc: f32 = atlasAngle();
    var spread: f32 = magView();
    var span: f32 = 1.0;
    if (arc>=6.28318) {
        span = clamp(0.0061*1536.0/(arc*max(0.001,r)),1.0,57.0);
    }
    var across: f32 = (section(x+span,z).w-section(x-span,z).w)/(0.00316536*(arc/2.431)*max(0.0001,r)*span);
    var along: f32 = (section(x,z+1.0).w-section(x,z-1.0).w)/(bedRadius(z+1.5)-bedRadius(z-0.5));
    var dir: vec2f = vec2f(0.0,1.0);
    if (length(rd.xz)>0.0000001) { dir = normalize(rd.xz); }
    var grad: vec2f = along*dir+across*vec2f(dir.y,-dir.x);
    if (arc>=6.28318 && r<0.081 && spread>0.0) {
        // At the pole use the same world-space gradient for every azimuth.
        var dx: f32 = section(1151.5,1.0).w-section(383.5,1.0).w;
        var dz: f32 = section(767.5,1.0).w-section(1535.5,1.0).w;
        grad = mix(vec2f(dx,dz)/(2.0*bedRadius(1.5)),grad,smoothstep(0.013,0.081,r));
    }
    var n: vec3f = normalize(vec3f(-grad.x,1.0,-grad.y));
    var g: vec2f = p.xz;
    var color: vec3f = vec3f(0.0);
    if (hit.w < 0.0) {
        var lateral: f32 = g.x-bend(g.y);
        if (g.y< -1.55) { lateral = mix(lateral,g.x+bend(-g.y-2.27),smoothstep(1.55,4.71,-g.y)); }
        var curl: f32 = 0.741*sin(2.381*lateral+g.y-2.0*t);
        var stream: vec2f = vec2f(lateral+0.361*curl,0.376*g.y-0.083*cos(t));
        var film: vec4f = clouds(stream*0.061);
        var ripple: vec4f = clouds(stream*0.191+0.046*film.xy);
        var edge: f32 = exp(9.71*hit.w);
        var drag: f32 = 0.113*cos(2.73*g.y+3.51*lateral+2.13*film.y-t*3.0);
        var bias: vec2f = (film.xy-vec2f(0.5))*0.201+(ripple.wz-vec2f(0.5))*0.079;
        bias += vec2f(0.171*curl,drag);
        var slope: vec2f = bias-grad*(1.043+0.141*edge);
        var normal: vec3f = normalize(vec3f(slope.x,1.0,slope.y));
        var reflection: vec3f = reflect(rd,normal);
        var caul: f32 = 0.121*sin(3.53*g.y+4.31*lateral+1.691*film.z-2.0*t);
        var coil: f32 = bell((reflection.y-0.731+caul+0.217*reflection.x)*13.9);
        color = chrome(reflection,t)*(0.181+0.891*uniforms.mercury);
        color += vec3f(0.931,0.871,0.891)*coil*(0.317+0.771*uniforms.mercury);
        var distant: f32 = smoothstep(3.1,12.1,r);
        var streak: f32 = bell((reflection.y-0.11-0.12*film.y)*7.31);
        color += vec3f(0.711,0.617,0.579)*distant*(0.117+streak*(0.093+1.217*sq(ripple.x)));
        var bead: f32 = bell((hit.w+0.031)*31.0);
        var glint: f32 = sat(dot(reflection,eclipseAxis(t)));
        color += vec3f(1.182,1.071,1.107)*bead*(0.041+0.341*glint*glint)*(0.163+0.939*film.z);
        color += vec3f(0.561,0.079,0.013)*edge*(0.181+0.231*ripple.z);
        color *= 0.917+0.083*cos(38.7*lateral+3.11*g.y+4.073*film.x+3.0*t);
    } else {
        var wet: f32 = exp(-4.371*hit.w);
        var cavity: f32 = 1.0-smoothstep(0.183,0.471,cell.w);
        var soft: vec3f = n*n;
        var weights: vec3f = soft*soft;
        var axes: vec3f = weights/dot(weights,vec3f(1.0));
        var broken: vec4f = aggregate(p*0.853,axes);
        var fine: vec4f = aggregate(p*2.17+0.011*broken.xyz,axes);
        var width: f32 = hit.x*rigFov()/(min(uniforms.resolution.y,1.188*uniforms.resolution.x)*max(0.17,abs(dot(n,rd))));
        var grit: f32 = fine.w;
        color = scree(n,rd,broken,fine,wet,width,t)*(0.847-0.317*cavity);
        color += vec3f(0.173,0.037,0.023)*wet*sat(n.y);
        var shard: f32 = smoothstep(0.319,0.447,broken.y+0.417*(broken.z-0.5));
        var facet: f32 = smoothstep(0.617,0.853,broken.w+0.371*broken.x);
        color *= 0.171+0.811*shard;
        color += vec3f(0.491,0.417,0.39)*facet*sq(grit)*exp(-0.085*r)*(0.241+0.617*wet);
        var fall: f32 = smoothstep(5.0,24.0,r);
        color *= 1.0-0.773*fall;
        if (hit.w>0.141 && cell.z<1.11) {
            var rise: f32 = 0.09+0.251*cell.z;
            var dome: vec3f = normalize(n+rise*vec3f(broken.x-0.5,0.0,broken.y-0.5));
            var metal: vec3f = chrome(reflect(rd,dome),t);
            var ink: vec3f = (vec3f(0.003,0.001,0.003)+metal*vec3f(0.081,0.071,0.073))*smoothstep(0.0,0.471,cell.z);
            ink += vec3f(0.511,0.177,0.103)*bell((cell.z-0.643)*12.7)*sq(broken.y);
            color = mix(ink,color,smoothstep(0.421,1.081,cell.z+0.11*broken.z));
        }
    }
    var shore: f32 = bell(hit.w*21.9);
    color = mix(color,vec3f(0.141,0.051,0.043),0.891*shore);
    var shadow: f32 = exp(-sq((p.x+5.74)*0.294)-sq((p.z-12.11)*0.237));
    var mist: vec4f = clouds(g*0.017+vec2f(0.031*cos(t),0.017*sin(t)));
    return ash(color*(1.0-0.471*shadow),hit.x,max(0.0,p.y-0.573),0.31*mist.x+0.631*mist.z);
}

fn driftMist(color: vec3f, ro: vec3f, rd: vec3f, depth: f32, t: f32) -> vec3f {
    if (rd.y>0.181 || depth<11.71) { return color; }
    var wind: vec3f = vec3f(1.73*cos(t),0.33*sin(2.0*t),1.17*sin(t));
    var tr: f32 = 1.0;
    var glow: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j<4; j++) {
        var span: f32 = 12.73+f32(j)*7.17;
        var enter: f32 = smoothstep(span,span+7.17,depth);
        if (enter<=0.0) { break; }
        var p: vec3f = ro+rd*span+wind;
        var f: vec4f = clouds(vec2f(p.x*0.0091+p.z*0.0173,p.y*0.027+p.z*0.011));
        var w: vec4f = clouds(vec2f(p.x*0.0193,p.y*0.0473)+0.071*f.zw);
        var lint: f32 = 0.51*f.y+0.313*f.z+0.197*w.z;
        var v: f32 = (p.y-1.391-3.19*(f.y-0.457)-0.057*abs(p.x));
        var density: f32 = smoothstep(0.421,0.637,lint)*bell(v*0.617)*enter*(1.0-smoothstep(0.101,0.181,rd.y));
        var opacity: f32 = (0.167+0.641*uniforms.dustfall)*density;
        glow += tr*opacity*vec3f(0.741,0.231,0.183)*(0.317+0.891*w.z);
        tr *= 1.0-opacity;
    }
    return color*tr+glow;
}

fn draw(uv: vec2f) -> vec4f {
    var ro: vec3f = camera();
    var rd: vec3f = viewRay(uv);
    var t: f32 = clockPhase();
    var hit: vec4f = textureLoad(depthTex,vec2i(uv*vec2f(textureDimensions(depthTex,0))),0);
    var d: f32 = hit.x;
    var stone: vec4f = textureLoad(solidsTex,vec2i(uv*vec2f(textureDimensions(solidsTex,0))),0);
    if (stone.a > 0.0) {
        var polished: vec4f = polish(ro,rd,t,stone);
        if (polished.a>12.73 && rigChanged()) {
            var fogged: vec3f = driftMist(polished.rgb,ro,rd,polished.a,t);
            return vec4f(mix(polished.rgb,fogged,magView()),polished.a);
        }
        return polished;
    }
    if (d > 190.0) { return vec4f(driftMist(valley(rd),ro,rd,d,t),d); }
    var p: vec3f = ro+rd*d;
    var ground: vec3f = surface(p,rd,hit,t);
    if (d > 34.0) {
        ground = mix(ground,valley(rd),smoothstep(34.0,61.0,d));
    }
    return vec4f(driftMist(ground,ro,rd,d,t),d);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
