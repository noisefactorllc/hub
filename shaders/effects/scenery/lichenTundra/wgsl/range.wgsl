// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    aurora: f32,
    lichen: f32,
    foliage: f32,
    ripples: f32,
    stars: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var mistTex: texture_2d<f32>;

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

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor((l+vec2f(0.5))/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor((b+vec2f(0.5))/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn braid(z: f32) -> f32 {
    var a: f32 = cp(z);
    return 0.497*sin(a*2.0-0.97)+0.307*cos(a*3.0+0.913)-0.533*sin(a-0.56);
}

fn camera() -> vec3f {
    var t: f32 = wave();
    var z: f32 = fract(uniforms.travel)*24.0;
    var x: f32 = 0.617*braid(z+1.33)+2.511*(uniforms.drift-0.5)+0.147*sin(t);
    var h: f32 = 1.313+0.719*(uniforms.altitude-0.5)+0.079*cos(cp(z)*2.0-1.681);
    return vec3f(x,h,z);
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.67,1.537,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.211*uniforms.resolution.x);
    p = turn(p,0.0091*sin(t*2.0+0.37));
    var yz: vec2f = turn(vec2f(p.y,1.031-0.193*tall),0.073+0.097*(uniforms.altitude-0.51)+0.014*sin(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.026+0.057*tall-0.039*sin(t+0.71)+0.101*(uniforms.drift-0.5));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
fn anchor() -> f32 { return floor(camera().z*32.0); }
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (rigChanged()) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],5.0);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!rigChanged()) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

// The mountains stand around the valley. An eye that leaves the shot sees them
// shift, but it never reaches them.
fn astray(way: vec2f) -> vec2f { return way*22.0/sqrt(484.0+dot(way,way)); }

// The map of the mountains follows the heading, in steps that close after a
// full turn. x is one step, y the step in the middle.
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
fn compass() -> vec2f {
    if (!rigChanged()) { return vec2f(2.431/1536.0,0.0); }
    var aim: vec3f = gaze(vec2f(0.5));
    var wide: f32 = atan2(0.5*uniforms.resolution.x*rigFov()/min(uniforms.resolution.y,1.211*uniforms.resolution.x),1.031)+0.12;
    var grain: f32 = mix(2.431/1536.0,6.28318530718/floor(3970.0/max(1.0,wide/1.2155)),leaving());
    return vec2f(grain,floor(atan2(aim.x,aim.z+0.00001)/grain+0.5));
}

fn clouds(p: vec2f) -> vec4f {
    var uv: vec2f = fract(p)*640.0-vec2f(0.5);
    if (min(uv.x,uv.y)>=0.0 && max(uv.x,uv.y)<639.0) { return textureSampleLevel(mistTex,fieldSampler,fract(p),0.0); }
    var a: vec2i = (vec2i(floor(uv))+vec2i(640))%vec2i(640);
    var b: vec2i = (a+vec2i(1))%vec2i(640);
    var x: vec4f = textureLoad(mistTex,a,0);
    var y: vec4f = textureLoad(mistTex,vec2i(b.x,a.y),0);
    var z: vec4f = textureLoad(mistTex,vec2i(a.x,b.y),0);
    var w: vec4f = textureLoad(mistTex,b,0);
    var f: vec2f = fract(uv);
    return mix(mix(x,y,f.x),mix(z,w,f.x),f.y);
}

fn arete(p: vec2f, summit: vec2f, span: vec2f, height: f32) -> f32 {
    var q: vec2f = (p-summit)/span;
    q.x += 0.277*q.y+0.093*sin(q.y*6.21);
    q.y += 0.193*sin(2.91*q.x);
    var cone: f32 = length(q)*0.47+(abs(q.x)+abs(q.y))*0.439+0.137*q.x+0.059*sin(q.x*7.41)*cos(q.y*8.31);
    return height*max(0.0,1.0-cone);
}

// Radial sections through the mountains in world metres. Store
// angular elevation along the ray, keeping occlusion in depth order.
fn draw(pixel: vec2f) -> vec4f {
    var theta: f32 = (pixel.x/1536.0-0.5)*2.431;
    var r: f32 = 22.0+pixel.y*0.57;
    var eye: vec3f = camera();
    var seat: vec2f = vec2f(eye.x,2.937*sin(cp(eye.z)));
    var p: vec2f = seat+r*vec2f(sin(theta),cos(theta));
    var ring: f32 = r;
    var warp: vec4f = clouds(p*0.0113);
    if (rigChanged()) {
        var grid: vec2f = compass();
        var at: vec3f = station();
        theta = (pixel.x-768.0+grid.y)*grid.x;
        p = seat+astray(at.xz-eye.xz)+r*vec2f(sin(theta),cos(theta));
        ring = length(p-seat);
        warp = clouds(p*0.0113);
        // The valley closes behind the shot as it does ahead.
        p.y = abs(p.y);
        eye = at;
    }
    var q: vec2f = p+3.713*(warp.xy-vec2f(0.5));
    var summit: f32 = arete(q,vec2f(-55.1,71.0),vec2f(31.1,23.1),10.93);
    summit = max(summit,arete(q,vec2f(-34.1,76.7),vec2f(21.67,19.1),10.18));
    summit = max(summit,arete(q,vec2f(-21.911,113.3),vec2f(16.73,21.0),8.281));
    summit = max(summit,arete(q,vec2f(-3.717,71.3),vec2f(16.71,17.91),6.33));
    summit = max(summit,arete(q,vec2f(11.7,71.07),vec2f(23.11,23.97),14.93));
    summit = max(summit,arete(q,vec2f(25.3,81.7),vec2f(21.57,21.93),15.77));
    summit = max(summit,arete(q,vec2f(51.11,82.1),vec2f(31.11,27.3),21.19));
    summit = max(summit,arete(q,vec2f(-29.1,111.3),vec2f(11.113,17.0),6.833));
    summit = max(summit,arete(q,vec2f(-11.03,103.3),vec2f(11.11,15.0),7.783));
    var valley: f32 = 0.063*abs(p.x+0.213*p.y)+0.011*p.y;
    var ridge: f32 = 0.067*abs(q.x+0.173*q.y)+1.137*abs(sin(q.x*0.291));
    summit = max(summit,arete(q,vec2f(-45.1,69.3),vec2f(16.31,23.17),11.717));
    summit = max(summit,arete(q,vec2f(19.4,69.7),vec2f(16.71,28.1),12.31));
    summit = max(summit,arete(q,vec2f(34.1,72.1),vec2f(23.1,26.4),13.0));
    var slope: f32 = max(valley,0.297*abs(p.x+0.112*p.y)-0.137*p.y);
    slope += 0.387*ridge*smoothstep(19.0,36.0,ring);
    var flanks: f32 = abs(p.x+0.153*p.y);
    var bank: f32 = max(0.0,flanks-5.17)*(0.243+0.029*cos(p.y*0.739));
    var lip: f32 = smoothstep(22.0,33.71,ring)*(1.0-smoothstep(41.717,53.177,ring));
    if (rigChanged()) {
        // The shot cannot look behind the banks. A raised eye finds a low
        // shoulder there, up to the foot of the mountains.
        var shoulder: f32 = min(bank,4.3)*(smoothstep(22.0,33.71,ring)-lip)*smoothstep(2.5,7.0,eye.y);
        bank = bank*lip+shoulder;
        lip = 1.0;
    }
    var hill: f32 = bank*lip + smoothstep(22.0,38.0,ring)*(0.71+0.389*ridge);
    summit = max(summit,arete(q,vec2f(46.1,68.0),vec2f(32.3,27.4),15.177));
    var terrain: f32 = max(summit,max(hill,0.77*slope*smoothstep(21.0,41.0,ring)));
    var rock: vec4f = clouds(q*0.0531+0.021*warp.xy);
    var crest: f32 = 1.0-abs(rock.x*2.0-1.0);
    var detail: f32 = 0.869*(warp.z-0.5)+0.53*(warp.w-0.5)+0.61*(crest-0.69)+0.373*(rock.z-0.5)+0.291*(rock.w-0.5);
    var snow: f32 = smoothstep(0.173,0.519,ring/113.0)*smoothstep(0.0,0.217,summit/21.0);
    terrain += (0.111+sqrt(max(0.0,terrain))*0.381)*detail*(0.37+0.61*snow);
    return vec4f((terrain-eye.y)/r,terrain,snow,crest);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
