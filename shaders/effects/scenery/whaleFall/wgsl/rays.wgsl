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
@group(0) @binding(1) var fluxTex: texture_2d<f32>;

fn fluxLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(fluxTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(fluxTex,a,0),textureLoad(fluxTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(fluxTex,a+vec2i(0,1),0),textureLoad(fluxTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}


fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }

fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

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

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
fn airSun() -> vec3f { return normalize(vec3f(0.142,0.747,1.0)); }
fn subSun() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75); }
fn slopeSun() -> vec2f { return subSun().xz/subSun().y; }

fn causticAt(p: vec2f, depth: f32) -> f32 {
    var uv: vec2f = (fract(p/vec2f(6.0,9.0))*vec2f(240.0,360.0)+vec2f(1.0))/vec2f(242.0,362.0);
    var flux: vec2f = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.29,3.227,depth));
}

fn raysRest(eye: vec3f, ray: vec3f) -> vec4f {
    if (ray.y< -0.248) { return vec4f(0.0); }
    var origin: vec2f = (eye.xz+(9.504-eye.y)*slopeSun())/2.75;
    var slope: vec2f = (ray.xz-ray.y*slopeSun())/2.75;
    var sum: vec4f = vec4f(0.0);
    for (var j: i32 = 0; j<18; j++) {
        var z: f32 = 3.18+0.321*f32(j);
        var d: f32 = (z-origin.y)/max(0.0001,slope.y);
        if (d>33.0) { break; }
        if (d<=0.0) { continue; }
        var q: vec2f = origin+d*slope;
        var h: f32 = (9.504-eye.y-d*ray.y)/2.75;
        var pool: f32 = bell(1.061*(q.x-0.533))*bell(0.403*(q.y-6.31));
        var flux: f32 = causticAt(q,2.56);
        var veil: f32 = smoothstep(0.494,3.52,flux);
        var fog: f32 = smoothstep(1.58,7.58,d)*smoothstep(-0.097,0.241,h)*exp(-0.057*d-1.14*abs(h));
        var v: vec3f = smoothstep(vec3f(4.0,8.0,15.0),vec3f(7.0,13.0,22.0),vec3f(d));
        sum += vec4f(1.0-v.x,v.x-v.y,v.y-v.z,v.z)*pool*(0.151+veil)*fog*(1.0-smoothstep(27.0,33.0,d));
    }
    var hg: f32 = pow(sat(dot(ray,subSun())),3.0);
    return sum*(0.269+uniforms.sunlight)*(0.391+hg)*smoothstep(-0.248,0.017,ray.y);
}

fn raysWorld(eye: vec3f, ray: vec3f) -> vec4f {
    var downFade: f32 = smoothstep(-0.78,0.02,ray.y);
    if (downFade <= 0.001) { return vec4f(0.0); }
    var sun: vec3f = subSun();
    var sSlope: vec2f = slopeSun();
    var sum: vec4f = vec4f(0.0);
    for (var j: i32 = 0; j<18; j++) {
        var d: f32 = 1.65+(f32(j)+0.5)*1.714;
        var pos: vec3f = eye+d*ray;
        var h: f32 = (9.504-pos.y)/2.75;
        if (h < -0.10) { break; }
        var q: vec2f = pos.xz/2.75+h*sSlope;
        var heroPool: f32 = bell(1.061*(q.x-0.533))*bell(0.403*(q.y-6.31));
        var seaPatch: f32 = 0.22+0.14*(0.5+0.5*sin(q.x*0.41+0.73)*cos(q.y*0.33-0.51));
        var pool: f32 = max(heroPool,seaPatch);
        var flux: f32 = causticAt(q,clamp(h,0.4,3.4));
        var veil: f32 = smoothstep(0.494,3.52,flux);
        var fog: f32 = smoothstep(1.58,7.58,d)*smoothstep(-0.097,0.241,h)*exp(-0.057*d-1.05*max(0.0,h));
        var v: vec3f = smoothstep(vec3f(4.0,8.0,15.0),vec3f(7.0,13.0,22.0),vec3f(d));
        sum += vec4f(1.0-v.x,v.x-v.y,v.y-v.z,v.z)*pool*(0.151+veil)*fog*(1.0-smoothstep(27.0,33.0,d));
    }
    var mu: f32 = dot(ray,sun);
    var hg: f32 = pow(sat(mu),3.0);
    var phaseScale: f32 = mix(0.22,0.391,smoothstep(-0.85,0.0,mu))+hg;
    return sum*1.04*(0.269+uniforms.sunlight)*phaseScale*downFade;
}

// Integrate each shaft into overlapping distance intervals. Keep sharp
// silhouettes for nearby bones by weighting those intervals at the hit.
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var view: f32 = whaleView();
    if (view <= 0.0) { return raysRest(eye,ray); }
    if (view >= 1.0) { return raysWorld(eye,ray); }
    return mix(raysRest(eye,ray),raysWorld(eye,ray),view);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
