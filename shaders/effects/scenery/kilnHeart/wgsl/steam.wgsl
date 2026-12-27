// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    incline: f32,
    lift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var ironSampler: sampler;
@group(0) @binding(2) var landTex: texture_2d<f32>;
@group(0) @binding(3) var worldTex: texture_2d<f32>;
@group(0) @binding(4) var solarTex: texture_2d<f32>;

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

fn turnTime() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(a: f32) -> f32 { return exp(-a*a); }
fn sideOf(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }
fn reciprocal(x: f32) -> f32 { return sideOf(x)/max(0.00000001,abs(x)); }
fn inverseRay(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.00000001));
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

fn shotEye() -> vec3f {
    return vec3f(2.717*(uniforms.travel-0.5),2.719+0.93*(uniforms.altitude-0.5),2.19*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    var origin: vec3f = shotEye();
    if (!rigChanged()) { return origin; }
    var shift: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.7);
    var span: vec3f = vec3f(2.22,4.13,7.3)-origin;
    if (shift.x<0.0) { span.x = origin.x+2.22; }
    if (shift.y<0.0) { span.y = origin.y-1.45; }
    if (shift.z<0.0) { span.z = origin.z+9.3; }
    var scaled: vec3f = shift/span;
    return origin+shift/sqrt(vec3f(1.0)+scaled*scaled);
}
fn sun() -> vec3f { return vec3f(-0.213,1.0,0.171); }
fn projectSun(p: vec3f) -> vec2f {
    return (p.xz-p.y*sun().xz-vec2f(0.0,14.31))/12.0;
}
fn viewRay(uv: vec2f) -> vec3f {
    var eye: vec3f = shotEye();
    var t: f32 = turnTime();
    var aspect: f32 = uniforms.resolution.x/uniforms.resolution.y;
    var narrow: f32 = 1.0-smoothstep(0.69,1.41,aspect);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.191);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.019*sin(t*2.0));
    var pitch: f32 = 0.233+0.021*eye.z-0.047*(eye.y-2.719)+0.013*cos(t);
    var yz: vec2f = turn(vec2f(film.y,1.141-0.311*narrow),-pitch);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.069*eye.x-0.013*sin(t));
    let axis = normalize(vec3f(xz.x,yz.x,max(0.001,xz.y)));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn ironAt(p: vec2f) -> vec4f {
    let q = abs(fract(p/9.0)*2.0-vec2f(1.0))*766.999;
    return textureSampleLevel(landTex,ironSampler,(q+vec2f(0.5))/768.0,0.0);
}
fn transmission(p: vec3f) -> f32 {
    var uv: vec2f = projectSun(p);
    var q: vec2f = clamp((uv+vec2f(1.0))*192.0-vec2f(0.5),vec2f(0.0),vec2f(382.999));
    var base: vec2i = vec2i(q);
    var f: vec2f = fract(q);
    var z: vec4f = vec4f(textureLoad(solarTex,base,0).x,textureLoad(solarTex,base+vec2i(1,0),0).x,
                  textureLoad(solarTex,base+vec2i(0,1),0).x,textureLoad(solarTex,base+vec2i(1,1),0).x);
    var amount: vec4f = smoothstep(vec4f(-0.087),vec4f(0.137),vec4f(p.y)-z+vec4f(0.13));
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    return mix(light,1.0,smoothstep(0.89,0.999,max(abs(uv.x),abs(uv.y))));
}
// Stratify slanted light shafts through drifting steam and incandescent
// spray. Each ray terminates at the nearest opaque piece of machinery.
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var t: f32 = turnTime();
    // Project the half-size steam texel onto the nearest depth texel.
    // On an even axis the center is a tie. Choose the upper index.
    let span = vec2i(textureDimensions(worldTex,0));
    let steamSize = max(span/vec2i(2),vec2i(1));
    let cell = vec2i(uv*vec2f(steamSize));
    let pixel = min(cell*2+vec2i(1),span-vec2i(1));
    var startT: f32 = 4.7;
    var farT: f32 = 24.1;
    if (rigChanged()) {
        // Include steam close to the catwalk and still reach the pool
        // when seen from the rear, at the authored sampling density.
        var shift: vec3f = eye-shotEye();
        var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
        startT *= 1.0-smoothstep(0.0,3.91,length(shift)+4.7*tilt);
        farT += max(-shift.z,0.0)*max(ray.z,0.0);
    }
    var stopT: f32 = min(farT,textureLoad(worldTex,pixel,0).w);
    if (stopT<=startT) { return vec4f(0.0,0.0,0.0,1.0); }
    var stepT: f32 = max(0.0,stopT-startT)/29.0;
    var count: i32 = 29;
    if (rigChanged() && stepT>0.67) {
        stepT = 0.67;
        count = i32(ceil((stopT-startT)/stepT));
    }
    var offset: f32 = 0.341+0.311*hashCell(vec2i(floor(uv*uniforms.resolution*0.5)));
    var tr: f32 = 1.0;
    var air: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<count; i++) {
        var ds: f32 = stepT;
        var dist: f32 = startT+(f32(i)+offset)*stepT;
        if (count>29 && i==count-1) {
            var nearT: f32 = startT+f32(i)*stepT;
            ds = max(0.0,stopT-nearT);
            dist = nearT+offset*ds;
        }
        var p: vec3f = eye+ray*dist;
        var rel: vec2f = p.xz-vec2f(0.0,14.31);
        var r: f32 = length(rel);
        var h: f32 = p.y-2.11;
        var pulse: f32 = 0.137*sin(3.0*t+0.77*p.z);
        var lens: vec2f = vec2f(0.217*p.x+0.117*p.z+pulse,0.191*h+0.091*p.z-9.0*fract(uniforms.time));
        var curl: vec4f = ironAt(lens+vec2f(0.131*cos(3.0*t+0.31*h),0.0));
        var drift: vec2f = vec2f(curl.x-0.491,0.491-curl.y);
        var mid: vec4f = ironAt(lens*1.0+0.417*drift+vec2f(p.z*0.091,0.0));
        var tail: vec4f = ironAt(lens*3.0+0.691*drift+vec2f(p.z*0.311,0.0)+0.191*(mid.xy-vec2f(0.5)));
        var density: f32 = smoothstep(0.511,0.841,0.691*mid.x+0.411*tail.x+0.31*curl.x-0.117*tail.y);
        var pool: f32 = bell(0.291*r)*bell(1.77*h);
        var lowGlow: f32 = bell(0.717*(r-4.17))*bell(0.69*(h-0.137));
        var jets: f32 = bell(0.591*(abs(rel.x)-3.711))*bell(0.731*rel.y)*bell(0.511*(h-1.71));
        var ceiling: f32 = bell(0.571*(r-4.61))*bell(0.691*(p.y-9.31));
        var high: f32 = smoothstep(5.91,11.91,p.y)*bell(0.57*(abs(rel.x)-5.91));
        var shadow: f32 = transmission(p);
        var steamVent: f32 = bell(1.31*(p.x+2.731-0.31*sin(t*3.0+h)))*bell(rel.y*0.591)*bell(0.671*(h-1.371));
        var fountain: f32 = bell(1.71*(rel.x-1.171))*bell(1.31*(rel.y+1.611))*bell(2.1*(h-0.231));
        var clouds: f32 = 0.043*lowGlow+0.97*jets+0.317*ceiling+0.17*high;
        var volume: f32 = (0.00071+0.039*pool+(0.006+clouds+1.117*steamVent+1.57*fountain)*density)*(0.37+uniforms.veil);
        var alpha: f32 = 1.0-exp(-ds*volume);
        var cool: vec3f = vec3f(0.117,0.139,0.163)*(0.31+0.79*density);
        var warm: vec3f = vec3f(1.571,0.371,0.031)*(0.211+1.11*mid.y);
        var fog: vec3f = mix(cool,warm,sat(0.051+lowGlow+0.811*ceiling+0.671*jets));
        var lightPlane: vec2f = p.xz-p.y*sun().xz;
        var shafts: f32 = bell(3.17*(fract(lightPlane.x*0.53)-0.5))*bell(0.817*(abs(lightPlane.x)-5.311));
        var aperture: f32 = bell(1.31*(abs(lightPlane.x)-3.11))*bell(0.53*rel.y);
        var shaft: f32 = shafts*(0.13+0.39*mid.y)+0.047+aperture*(0.59+0.17*cos(lightPlane.x*19.31));
        fog += vec3f(2.31,2.11,1.73)*shadow*shaft;
        fog += vec3f(9.11,1.571,0.093)*pool*(0.137+1.91*density);
        fog += vec3f(1.911,0.413,0.039)*lowGlow*bell(1.71*h);
        fog += vec3f(4.17,0.911,0.057)*ceiling*sq(mid.y);
        fog += vec3f(2.71,0.791,0.171)*steamVent*sq(mid.x+0.119);
        fog += vec3f(13.71,4.11,0.51)*fountain*mid.x;
        var apron: f32 = bell(1.371*(abs(p.x)-4.071))*bell(0.731*(rel.y+3.911))*bell(0.97*h);
        fog += vec3f(2.117,0.517,0.071)*apron*(0.417+0.671*mid.y);
        air += tr*alpha*fog;
        tr *= 1.0-alpha;
    }
    return vec4f(air,tr);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
