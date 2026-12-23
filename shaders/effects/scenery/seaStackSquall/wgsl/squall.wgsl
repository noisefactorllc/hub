// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    swell: f32,
    squall: f32,
    horizonBreak: f32,
    spray: f32,
    basalt: f32,
    drift: f32,
    exposure: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var vaporTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 36.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn centerX(z: f32) -> f32 {
    var a: f32 = z*(TAU/36.0);
    return 0.57*sin(a)-0.23*cos(2.0*a+0.5);
}
fn camera(z: f32, t: f32) -> vec3f {
    var sway: f32 = (uniforms.drift-0.5)*1.67+0.217*sin(t);
    return vec3f(centerX(z)+sway,3.57+0.181*sin(2.0*t),z);
}
fn viewRay(uv: vec2f, t: f32, eye: vec3f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.31);
    var ahead: vec3f = vec3f(centerX(eye.z+16.0)+0.16*eye.x,-0.611+0.37*sin(t),eye.z+16.0);
    var fwd: vec3f = normalize(ahead-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    return normalize(0.731*fwd+film.x*right+film.y*up);
}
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

// The program view turns about a level frame at the heading of the shot.
// The tilt of the shot belongs to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station(t: f32) -> vec3f {
    var eye: vec3f = camera(fract(uniforms.travel)*PERIOD_Z,t);
    if (rigChanged()) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5),t,eye));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],4.0);
    }
    return eye;
}

fn gaze(uv: vec2f, t: f32) -> vec3f {
    var eye: vec3f = camera(fract(uniforms.travel)*PERIOD_Z,t);
    if (!rigChanged()) { return viewRay(uv,t,eye); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5),t,eye));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5),t,eye),axes[0],axes[1],axes[2]);
}

fn skyTone(d: vec3f) -> vec3f {
    var up: f32 = max(d.y,0.0);
    var gap: f32 = bell(2.11*(d.x-0.14))*exp(-6.3*up);
    // The storm breaks ahead only.
    if (rigChanged()) { gap *= smoothstep(-0.35,0.25,d.z); }
    var cloud: vec3f = mix(vec3f(0.081,0.117,0.19),vec3f(0.42,0.411,0.39),exp(-5.31*up));
    return cloud+vec3f(0.91,0.59,0.31)*gap*uniforms.horizonBreak;
}
fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    let f = textureSampleLevel(vaporTex,fieldSampler,(coord+vec2f(0.5))/520.0,0.0);
    return mix(f.xz,f.yw,fract(q.z));
}
fn draw(uv: vec2f) -> vec4f {
    var t: f32 = TAU*fract(uniforms.time);
    var d: vec3f = gaze(uv,t);
    var sky: vec3f = skyTone(d);
    var haze: f32 = smoothstep(0.017,0.119,d.y);
    if (d.y < 0.011) { return vec4f(sky,0.0); }
    var motion: vec3f = vec3f(0.13*sin(t),0.026*cos(t*2.0),0.13*cos(t));
    var low: f32 = 0.109/max(0.041,d.y);
    var high: f32 = min(4.19,1.46/max(0.041,d.y));
    var stride: f32 = (high-low)/22.0;
    var beam: f32 = 1.0;
    var color: vec3f = vec3f(0.0);
    var sun: vec3f = normalize(vec3f(0.21,0.14,1.0));
    for (var k: i32 = 0; k<22; k++) {
        var r: f32 = low+stride*(f32(k)+0.5);
        var p: vec3f = r*d;
        var q: vec3f = (p+motion)*vec3f(0.57,1.21,0.53);
        var coarse: vec2f = volumeAt(q);
        var fine: vec2f = volumeAt(3.81*q+vec3f(0.037*coarse.x,0.17,0.03));
        var swellAmt: f32 = coarse.x+0.53*fine.x;
        var base: f32 = 0.211+0.26*bell(2.81*(p.x-0.53))+0.057*sin(q.x*7.31+q.z*3.3);
        var altitude: f32 = p.y-base+0.43*(swellAmt-0.71);
        var fog: f32 = smoothstep(-0.057,0.127,altitude)*smoothstep(0.29,0.69,swellAmt+0.61*(uniforms.squall-0.57));
        if (fog<0.003) { continue; }
        var mask: f32 = volumeAt(q+sun*0.13).x;
        var light: f32 = sat(0.37+1.23*(swellAmt-mask)-0.11*altitude);
        var cover: f32 = 1.0-exp(-fog*stride*(4.19+6.31*uniforms.squall));
        var silver: f32 = sat(0.19+0.054*coarse.y+0.027*fine.y);
        var scatter: vec3f = vec3f(0.013,0.017,0.029)+vec3f(0.069,0.091,0.131)*silver;
        scatter += vec3f(0.131,0.141,0.146)*light*light;
        scatter += vec3f(0.431,0.32,0.18)*exp(-5.7*length(sun-d))*light*uniforms.horizonBreak;
        color += beam*cover*scatter;
        beam *= 1.0-cover;
        if (beam<0.009) { break; }
    }
    return vec4f(mix(sky,color+sky*beam,haze),1.0-beam);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
