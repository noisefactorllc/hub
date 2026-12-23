// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    glide: f32,
    altitude: f32,
    sunrise: f32,
    mist: f32,
    ripples: f32,
    foliage: f32,
    clouds: f32,
    shimmer: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var orchardTex: texture_2d<f32>;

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

fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

fn season() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn camera() -> vec3f {
    var t: f32 = season();
    return vec3f(3.71*(uniforms.glide-0.5)+0.27*sin(t),7.231+1.97*(uniforms.altitude-0.5)+0.107*cos(t),0.0);
}
fn station() -> vec3f {
    if (!rigChanged()) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),10.0);
}


// A horizontal mirror preserves azimuth. One set of angular bins covers
// both paths, even where the eye is reflected about a different level.
fn draw(pixel: vec2f) -> vec4f {
    var slope: f32 = (pixel.x-96.0)*(1.51/96.0);
    var g: i32 = i32(pixel.y)%3;
    var slice: i32 = (i32(pixel.y)%183)/3;
    var angle: f32 = (f32(slice)-0.5)*0.041-1.0;
    var eye: vec3f = station();
    var polar: bool = rigChanged();
    if (!polar && pixel.y>=183.0) { return vec4f(0.0); }
    if (polar && slice>=33) { return vec4f(0.0); }
    var phi: f32 = (pixel.x-96.0)*(6.28318530718/192.0);
    var axis: vec2f = vec2f(sin(phi),cos(phi));
    // Mirror rows index the virtual eye height and rising ray slope.
    // Intersect those bits with the all-elevations azimuth mask.
    if (slice>=33) {
        angle = pixel.x*0.007;
        eye.y = (f32(slice-33)+0.5)*0.5-10.0;
    }
    var result: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<20; j++) {
            var k: i32 = g*80+lane*20+j;
            if (pixel.y>=183.0) { k += 240; }
            var plant: vec4f = textureLoad(orchardTex,vec2i(k,0),0);
            var radius: f32 = plant.w*0.591;
            var mid: f32 = 0.341*plant.w;
            var tall: f32 = 0.571*plant.w;
            if (k%240<20) {
                radius = plant.w*0.633;
                mid = 0.671*plant.w;
                tall = 0.677*plant.w+0.139;
            }
            if (polar) {
                var delta: vec2f = plant.xz-eye.xz;
                var along: f32 = dot(axis,delta);
                var norm: f32 = length(delta);
                var reach: f32 = radius+0.017*norm;
                if (along< -reach || abs(dot(delta,vec2f(axis.y,-axis.x)))>reach) { continue; }
                var low: f32 = (plant.y+mid)-eye.y;
                var pad: f32 = tall+radius*abs(angle)+0.021*(norm+radius);
                if (slice==0 || abs(low-norm*angle)<=pad) { bits = bits | (1u<<u32(j)); }
                continue;
            }
            var d: f32 = plant.x-eye.x-plant.z*slope;
            var dy: f32 = plant.y+mid-eye.y-plant.z*angle;
            var band: f32 = tall+radius*(abs(angle)+0.021)+plant.z*0.021+0.001;
            if (slice>=33) {
                var r: f32 = tall+0.251+plant.z*0.00351+radius*(angle+0.00351);
                if (abs(dy)<r) { bits = bits | (1u<<u32(j)); }
                continue;
            }
            if ((slice==0 || abs(dy)<band) && abs(d)<=radius*(0.009+sqrt(1.0+slope*slope))+plant.z*0.008) { bits = bits | (1u<<u32(j)); }
        }
        result[lane] = f32(bits);
    }
    return result;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
