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
    scan: f32,
    ion: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var landTex: texture_2d<f32>;
@group(0) @binding(3) var rangeTex: texture_2d<f32>;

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

fn fbm4(q: vec2f) -> f32 {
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
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn loopTime() -> f32 { return 6.28318530718*fract(uniforms.time); }


@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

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
    var t: f32 = loopTime();
    return vec3f(-0.27+1.713*(uniforms.travel-0.5),1.113+0.484*(uniforms.altitude-0.5)+0.051*sin(t),-2.01+1.71*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Keep the moving eye clear of the bog and its rising outer ridges.
    var front: f32 = max(0.0,eye.z);
    var side: f32 = max(0.0,abs(eye.x)-4.77-1.13*front);
    var reach: f32 = front+length(vec2f(max(0.0,-eye.z-2.9),0.88*side));
    var clearance: f32 = 0.71+0.81*smoothstep(0.0,2.1,reach)+6.67*smoothstep(11.0,54.0,reach);
    if (eye.y<clearance+0.1) { eye.y = clearance+0.01/(clearance+0.2-eye.y); }
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var portrait: f32 = 1.0-smoothstep(0.711,1.493,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.211);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.0063*sin(2.0*loopTime()+0.13));
    var yz: vec2f = turn(vec2f(film.y,1.011-0.061*portrait),-0.191+0.027*(uniforms.altitude-0.5)-0.039*portrait);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.072*(uniforms.travel-0.5)+0.317*portrait);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn surveyedLand(p: vec2f) -> vec4f {
    let uv = vec2f(p.x/(2.619*max(0.0001,p.y+4.0))+0.5,log(max(0.0001,1.0+p.y/4.0))/2.917);
    let q = clamp(uv*vec2f(1024.0,704.0)-vec2f(0.5),vec2f(0.0),vec2f(1022.999,702.999));
    let i = vec2i(q);
    let f = fract(q);
    return mix(mix(textureLoad(landTex,i,0),textureLoad(landTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0),textureLoad(landTex,i+vec2i(1,1),0),f.x),f.y);
}

// Return the projected marsh relief to either side of the basin. Keep
// the surveyed station pads and the whole forward runway in atlas space.
fn marshAt(p: vec2f, extent: f32) -> vec4f {
    if (extent<=0.0) { return surveyedLand(p); }
    var front: f32 = max(0.0,p.y);
    var side: f32 = max(0.0,abs(p.x)-4.77-1.13*front);
    var rear: f32 = max(0.0,-p.y-2.9);
    var run: f32 = length(vec2f(rear,0.88*side));
    if (run<=0.0 && p.y>=0.0 && p.y<=60.0) { return surveyedLand(p); }

    var reach: f32 = front+run;
    var bend: f32 = smoothstep(0.0,3.1,run);
    var x: f32 = p.x-0.61*flank(p.x)*side-0.307*rear+1.113*bend*sin(0.419*p.x+0.553*p.y);
    var z: f32 = reach-0.41*bend*(1.0+sin(0.321*p.x-0.41*p.y));
    var bed: vec4f = surveyedLand(vec2f(x,z));
    if (side>0.0) {
        // Turn the material frame along the side banks. Across the level
        // forecourt this keeps both axes of the eroded blocks in relief.
        var wing: f32 = smoothstep(0.0,3.31+0.47*abs(p.y),side);
        var across: f32 = 0.173*side-0.94*p.y+0.717*sin(0.31*p.x+0.617*p.y);
        var bank: vec2f = vec2f(flank(p.x)*across,reach-0.391*bend*(1.0+cos(0.391*p.x-0.29*p.y)));
        bed = mix(bed,surveyedLand(bank),wing);
    }
    if (p.y<0.0 && run<1.47) {
        var cover: f32 = smoothstep(0.0,0.67,-p.y)*(1.0-smoothstep(0.06,1.47,run));
        var turf: vec4f = surveyedLand(vec2f(0.837*p.x-0.41*p.y,9.57-p.y));
        bed = mix(bed,vec4f(bed.x,turf.y,turf.z,turf.w),cover);
    }
    if (side>0.0 && reach<18.0) {
        // Water gathers in the peaty cuts between basalt shoulders.
        var line: f32 = abs(p.x)-9.771+1.379*sin(0.41*p.y+0.231*p.x);
        var hollow: f32 = 1.0-smoothstep(0.57,2.541,abs(line)+0.56*bed.z+0.141*bed.w);
        var wet: f32 = hollow*smoothstep(0.0,3.21,side)*(1.0-smoothstep(4.0,18.0,reach));
        bed.x -= 0.661*wet*(1.0-0.43*bed.y);
    }
    if (reach>60.0) {
        // Beyond the atlas keep a world-space ridge instead of stretching
        // the last row along the horizon.
        var swell: f32 = noise2(p*0.103);
        var stone: f32 = noise2(p*0.417);
        var height: f32 = 3.21+0.971*sin(0.137*p.x-0.091*p.y)+1.891*swell+0.619*stone;
        bed = mix(bed,vec4f(height,0.0,swell,stone),smoothstep(60.0,68.0,reach));
    }
    if (extent>=1.0) { return bed; }
    return mix(surveyedLand(p),bed,extent);
}

fn relayView() -> f32 {
    var shift: f32 = max(length(camera()-shotEye()),abs(rigFov()-1.0));
    var angle: f32 = max(length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0)));
    return smoothstep(0.0,0.50,max(shift,angle));
}

fn landAt(p: vec2f) -> vec4f {
    return marshAt(p,relayView());
}

// Traverse the projected strips in depth order. Only a strip above
// the actual ray needs fine samples and a waterline intersection.
fn terrain(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var stop: f32 = min(60.0,limit);
    // The forward strip index cannot bound a ray entering the marsh
    // from the far side. Intersect the same height surface in ray order.
    if (ray.z<=0.0001 || eye.z>0.0) {
        var lastT: f32 = 0.0;
        for (var j: i32 = 1; j<=192; j++) {
            var t: f32 = stop*f32(j)*f32(j)/36864.0;
            var p: vec3f = eye+ray*t;
            if (p.y<surveyedLand(p.xz).x) {
                for (var b: i32 = 0; b<5; b++) {
                    var q: f32 = 0.5*(lastT+t);
                    var m: vec3f = eye+ray*q;
                    if (m.y>surveyedLand(m.xz).x) { lastT = q; } else { t = q; }
                }
                return t;
            }
            lastT = t;
        }
        return limit;
    }
    var inv: f32 = 1.0/max(0.0001,ray.z);
    var near: f32 = (0.008295-eye.z)*inv;
    var ground: f32 = (eye.y-0.071)/max(0.0001,-ray.y);
    if (ground<=near && ground<stop) { return ground; }
    if (near>=stop || ray.y>0.311) { return limit; }
    var x: f32 = floor(320.0*ray.x*inv+512.0);
    var sy: f32 = ray.y*inv;
    for (var i: i32 = 0; i<22; i++) {
        var envelope: vec4f = vec4f(1000.0);
        if (x>=0.0 && x<1024.0) { envelope = textureLoad(rangeTex,vec2i(i32(x),i),0); }
        if (sy>max(max(envelope.x,envelope.y),max(envelope.z,envelope.w))) {
            continue;
        }
        var start: f32 = 4.0*exp((f32(i)*32.0+0.5)*(2.917/704.0));
        for (var lane: i32 = 0; lane<4; lane++) {
            var first: f32 = (start-4.0-eye.z)*inv;
            if (first>=stop) { return limit; }
            if (sy<=envelope[lane]) {
                var last: f32 = first;
                var width: f32 = start;
                for (var j: i32 = 0; j<=24; j++) {
                    var t: f32 = min(stop,(width-4.0-eye.z)*inv);
                    var p: vec3f = eye+ray*t;
                    if (p.y<surveyedLand(p.xz).x) {
                        for (var b: i32 = 0; b<5; b++) {
                            var q: f32 = 0.5*(last+t);
                            var m: vec3f = eye+ray*q;
                            if (m.y>surveyedLand(m.xz).x) { last = q; } else { t = q; }
                        }
                        return t;
                    }
                    if (t>=stop) { return limit; }
                    last = t;
                    width *= 1.001382110;
                }
            }
            start *= 1.033703234;
        }
    }
    return limit;
}
// A reverse or cross-slope ray can enter and leave several peat banks.
// Traverse by increasing distance, stopping at the first solid surface
// or the water plane. Refine the crossing against the same filtered bed.
fn marshTrace(eye: vec3f, ray: vec3f, start: f32, stop: f32, extent: f32) -> f32 {
    var first: f32 = start;
    var last: f32 = stop;
    if (eye.y>8.41) {
        if (ray.y>=-0.00001) { return stop; }
        first = max(start,(eye.y-8.41)/(-ray.y));
    } else if (ray.y>0.00001) {
        last = min(stop,(8.41-eye.y)/ray.y);
    }
    if (first>=last) { return stop; }
    var t: f32 = first;
    var prior: f32 = first;
    for (var j: i32 = 0; j<896; j++) {
        var p: vec3f = eye+ray*t;
        var gap: f32 = p.y-marshAt(p.xz,extent).x;
        if (gap<0.0) {
            for (var b: i32 = 0; b<9; b++) {
                var q: f32 = 0.5*(prior+t);
                var m: vec3f = eye+ray*q;
                if (m.y>marshAt(m.xz,extent).x) { prior = q; } else { t = q; }
            }
            return t;
        }
        if (t>=last) { break; }
        prior = t;
        var advanceT: f32 = 0.005+0.00046*(t-first)+0.126*gap;
        if (j>=704) { advanceT = max(advanceT,0.72); }
        t = min(last,t+advanceT);
    }
    return stop;
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var extent: f32 = relayView();
    var water: f32 = min(140.0,eye.y/max(0.0001,-ray.y));
    var land: f32 = water;
    var stop: f32 = min(water,60.0+76.0*extent);

    // Strip bounds are valid only inside the original projection. A ray
    // that stays there uses the authored traversal through the near hills.
    var runway: bool = ray.z>0.0001 && eye.z<=0.0 && eye.z>=-2.9 && abs(eye.x)<=4.77;
    runway = runway && abs(ray.x)<=1.13*ray.z && abs(eye.x-eye.z*ray.x/max(0.0001,ray.z))<=4.77;
    var first: f32 = 0.0;
    if (runway || extent<=0.0) {
        land = terrain(eye,ray,water);
        first = 60.0;
    }
    if (extent>0.0 && land==water && first<stop) {
        var hit: f32 = marshTrace(eye,ray,first,stop,extent);
        if (hit<stop) { return vec4f(hit,0.0,1.0,1.0); }
    }
    if (land==water && water<62.0+74.0*extent && marshAt(eye.xz+ray.xz*water,extent).x<0.002) {
        return vec4f(water,1.0,0.0,1.0);
    }
    return vec4f(land,0.0,0.0,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
