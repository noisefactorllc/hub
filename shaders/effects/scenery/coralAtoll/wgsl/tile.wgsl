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
@group(0) @binding(1) var spanTex: texture_2d<f32>;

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

fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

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

// Each channel holds an exact integer bit mask for nearby colonies.
fn draw(pixel: vec2f) -> vec4f {
    var size: vec2f = vec2f(192.0,112.0);
    var bank: i32 = i32(pixel.y/size.y);
    if (bank>0 && !rigChanged()) { return vec4f(0.0); }
    var d: vec3f = sight((pixel-vec2f(0.0,f32(bank)*size.y))/size);
    var q: vec2f = d.xy/d.z;
    var tol: vec2f = (vec2f(uniforms.resolution.x/uniforms.resolution.y,1.0)+vec2f(0.11))/size;
    if (rigChanged()) {
        var aspect: f32 = uniforms.resolution.x/uniforms.resolution.y;
        var extent: vec2f = 0.515*rigFov()*max(1.0,min(1.71,1.22/aspect))*vec2f(aspect,1.0)/size;
        tol = extent+0.019*extent.yx+vec2f(0.00001);
    }
    var bits: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<96; i++) {
        var b: vec4f = textureLoad(spanTex,vec2i(0,i+96*bank),0);
        if (q.x+tol.x>=b.x && q.y+tol.y>=b.y && q.x-tol.x<=b.z && q.y-tol.y<=b.w) {
            bits[i/24] += f32(1u<<u32(i%24));
        }
    }
    return bits;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
