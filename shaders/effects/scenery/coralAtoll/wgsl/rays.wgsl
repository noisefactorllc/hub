// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fluxTex: texture_2d<f32>;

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

fn fluxLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(fluxTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(fluxTex,a,0),textureLoad(fluxTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(fluxTex,a+vec2i(0,1),0),textureLoad(fluxTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}


fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bend(z: f32) -> f32 {
    var p: f32 = z*0.3490658504;
    return 0.303*sin(p)+0.188*cos(2.0*p+1.34)+0.043*sin(5.0*p);
}
fn rail() -> vec3f {
    var z: f32 = 18.0*fract(uniforms.travel);
    return vec3f(bend(z)+(uniforms.drift-0.5)*0.93,1.837+1.13*(uniforms.altitude-0.5),z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return rail(); }
    return rigOrigin(rail(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.32);
}
fn sight(uv: vec2f) -> vec3f {
    var aspect: f32 = uniforms.resolution.x/uniforms.resolution.y;
    var slope: vec2f = (uv-vec2f(0.5))*vec2f(aspect,1.0)*1.029*max(1.0,min(1.71,1.22/aspect));
    if (rigChanged()) { slope *= rigFov(); }
    var eye: vec3f = rail();
    return normalize(vec3f(turn(slope,0.019*sin(phase()+0.84))+vec2f((bend(eye.z+5.8)-eye.x)*0.147,-0.086+0.187*(1.84-eye.y)),1.0));
}

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
fn airSun() -> vec3f { return normalize(vec3f(0.527,0.807,1.0)); }
fn sunlight() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75); }
fn slopeSun() -> vec2f { return sunlight().xz/sunlight().y; }

fn causticAt(p: vec2f, depth: f32) -> f32 {
    var uv: vec2f = (fract(p/vec2f(6.0,9.0))*vec2f(192.0,288.0)+vec2f(1.0))/vec2f(194.0,290.0);
    var flux: vec2f = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.38,3.20,depth));
}

// Integrate the backlit water column in intervals. The receiver selects
// only the intervals between itself and the eye, including partial ones.
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = sight(uv);
    if (rigChanged()) { ray = rigDirection(ray,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0)); }
    var origin: vec2f = eye.xz + (3.456 - eye.y) * slopeSun();
    var slope: vec2f = ray.xz - ray.y * slopeSun();
    var result: vec4f = vec4f(0.0);
    var startD: f32 = 0.0;
    var shift: f32 = 0.5 + 0.392 * (fract(52.982 * fract(dot(floor(uv * uniforms.resolution), vec2f(0.06711, 0.00583)))) - 0.5);
    for (var i: i32 = 0; i < 4; i++) {
        var stepD: f32 = 0.15625 + 0.046875 * f32(i);
        for (var j: i32 = 0; j < 12; j++) {
            var d: f32 = startD + stepD * (f32(j) + shift);
            var h: f32 = 3.456 - eye.y - ray.y * d;
            if (h < -0.29) { break; }
            var q: vec2f = origin + d * slope;
            var light: f32 = causticAt(q, h);
            var power: f32 = min(0.301 * light * light, 4.7);
            var aperture: f32 = bell(0.62 * (q.x - 0.58));
            result[i] += (0.075 + aperture) * power * smoothstep(0.52, 1.38, d) * exp(-0.19 * d - 0.56 * abs(h)) * smoothstep(-0.29, 0.0, h) * stepD;
        }
        startD += 12.0 * stepD;
    }
    // Station spacing divides the swim loop, and both projected
    // frequencies cross an integer number of wave periods.
    var z: f32 = floor(origin.y / 0.9);
    var travelSign: f32 = sign(slope.y);
    if (travelSign<0.0) { z += 1.0; }
    for (var j: i32 = 1; j <= 11; j++) {
        var layer: f32 = (z + travelSign*f32(j)) * 0.9;
        var d: f32 = abs(layer - origin.y) / max(0.001, abs(slope.y));
        if (d > 11.4) { break; }
        var h: f32 = 3.456 - eye.y - ray.y * d;
        var q: vec2f = origin + d * slope;
        var power: f32 = causticAt(q, 2.15);
        var shaft: f32 = smoothstep(0.58, 3.15, power);
        var sunLineA: f32 = causticAt(vec2f(q.x * 2.1, layer), 2.75);
        var sunLineB: f32 = causticAt(vec2f(q.x * 3.8 + 0.45, layer * 1.5), 1.95);
        shaft *= 0.12 + 1.28 * smoothstep(0.38, 2.65, sunLineA * 0.65 + sunLineB * 0.35);
        var aperture: f32 = bell((q.x - 0.62) * 0.68);
        var glint: f32 = shaft * aperture * exp(-0.195 * d - 0.72 * abs(h)) * smoothstep(0.24, 1.48, d) * smoothstep(-0.36, 0.52, h);
        var weights: vec3f = smoothstep(vec3f(1.25, 3.4, 6.2), vec3f(2.5, 5.225, 8.425), vec3f(d));
        var fade: f32 = (1.0 - smoothstep(7.2, 11.2, d)) * (1.0 - smoothstep(6.6, 8.2, abs(layer - origin.y)));
        result += vec4f(1.0 - weights.x, weights.x - weights.y, weights.y - weights.z, weights.z) * 4.63 * glint * fade;
    }
    return result;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
