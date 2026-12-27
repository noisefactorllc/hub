// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    flight: f32,
    wingbeat: f32,
    silkTint: f32,
    lanterns: f32,
    mist: f32,
    ripples: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }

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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn mothView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.27,max(0.058*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    var a: f32 = phase();
    return vec3f(0.179*(uniforms.travel-0.5)+0.041*sin(2.0*a),0.304+0.091*(uniforms.altitude-0.5)+0.018*sin(a*3.0),0.413*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    var rawEye: vec3f = eye;
    if (abs(eye.x)>1.27) {
        var beyond: f32 = abs(eye.x)-1.27;
        eye.x = sign(eye.x)*(1.27+2.73*beyond/(2.73+beyond));
    }
    if (eye.z< -2.0) { eye.z = -2.0-3.0*(-eye.z-2.0)/(1.0-eye.z); }
    if (eye.z>6.0) { eye.z = 6.0+4.0*(eye.z-6.0)/(eye.z-2.0); }
    if (eye.y>3.61) { eye.y = 3.61+2.39*(eye.y-3.61)/(eye.y-1.22); }
    var distanceZ: f32 = max(eye.z,-eye.z-1.3125);
    var line: f32 = abs(eye.x)+0.409*smoothstep(1.21,5.97,distanceZ);
    var crown: f32 = smoothstep(0.39,1.19,line)*smoothstep(0.21,1.19,distanceZ);
    var slope: f32 = 0.481*max(0.0,line-0.359)+0.477*max(0.0,line-1.27);
    var floorY: f32 = 0.161+slope+0.711*crown+0.79*smoothstep(1.73,3.87,line)*smoothstep(2.01,6.19,distanceZ);
    var t: f32 = phase();
    var frame: f32 = smoothstep(0.59,1.56,uniforms.resolution.x/uniforms.resolution.y);
    var mothZ: f32 = 2.119+0.111*sin(t)+0.081*cos(2.0*t);
    var mothX: f32 = (-0.377+0.791*(uniforms.flight-0.51))*(0.21+0.79*frame);
    var mothY: f32 = 0.251-0.231*uniforms.approach+(0.391+0.063*frame)*mothZ+0.047*sin(2.0*t+0.011)+0.021*cos(t*7.0)+0.11*sin(t);
    var clearance: f32 = length(eye.xz-vec2f(mothX,mothZ));
    floorY = max(floorY,(mothY+0.247)*(1.0-smoothstep(0.189,0.519,clearance)));
    if (eye.y<floorY+0.07) { eye.y = floorY+0.0049/(floorY+0.14-eye.y); }
    return mix(rawEye,eye,mothView());
}
// Index fungi twice, from the eye and from its mirror below the waterline.
fn farBank(item: vec4f) -> vec4f {
    return vec4f(-item.x,item.y,-item.z-1.3125,item.w);
}

fn draw(pixel: vec2f) -> vec4f {
    var g: i32 = i32(floor(pixel.x/96.0));
    var above: f32 = floor(pixel.y/80.0);
    var lo: vec2f = (floor(pixel)-vec2f(f32(g)*96.0+48.0,80.0*above+24.0))*0.03125;
    var hi: vec2f = lo+vec2f(0.03125);
    if (lo.x < -1.499) { lo.x = -99.0; }
    if (hi.x > 1.499) { hi.x = 99.0; }
    if (lo.y < -0.749) { lo.y = -99.0; }
    if (hi.y > 1.749) { hi.y = 99.0; }
    var eye: vec3f = camera();
    eye.y *= 1.0-2.0*above;
    // Each row bank holds cube faces for either half of the creek.
    var moving: bool = rigChanged();
    var rear: bool = false;
    var face: i32 = 0;
    var left: vec2f = vec2f(0.0);
    var right: vec2f = vec2f(0.0);
    if (moving) {
        var tile: vec2f = floor(pixel)-vec2f(96.0*f32(g),80.0*above);
        var size: vec2f = vec2f(24.0,26.0);
        var origin: vec2f = floor(tile/size);
        var panel: i32 = i32(origin.x)+4*i32(origin.y);
        rear = panel>=6;
        face = panel%6;
        if (panel>=12 || (rear && g==4)) { return vec4f(0.0); }
        lo = 2.0*(tile-origin*size)/size-vec2f(1.0);
        hi = lo+vec2f(2.0)/size;
        left = sqrt(vec2f(1.0)+lo*lo);
        right = sqrt(vec2f(1.0)+hi*hi);
    }
    var mask: vec4f = vec4f(0.0);
    for (var k: i32 = 0; k < 4; k++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j < 24; j++) {
            var i: i32 = g*96+k*24+j;
            var stalk: vec4f = textureLoad(bedTex,vec2i(0,i),0);
            var cap: vec4f = textureLoad(bedTex,vec2i(1,i),0);
            if (rear) { stalk = farBank(stalk); cap = farBank(cap); }
            var a: vec3f = stalk.xyz-eye;
            var b: vec3f = cap.xyz-eye;
            if (moving) {
                if (face>=4) { a = a.xzy; b = b.xzy; }
                else if (face>=2) { a = a.zyx; b = b.zyx; }
                if (face%2==1) { a.z = -a.z; b.z = -b.z; }
                var radius: f32 = 1.331*stalk.w;
                if (g<2) { radius = 1.531*stalk.w; }
                if (max(a.z,b.z)< -radius) { continue; }
                var below: vec2f = max(a.xy-lo*a.z,b.xy-lo*b.z)+radius*left;
                var upper: vec2f = max(hi*a.z-a.xy,hi*b.z-b.xy)+radius*right;
                if (min(min(below.x,below.y),min(upper.x,upper.y))>= -0.00005) {
                    bits = bits | (1u << u32(j));
                }
                continue;
            }
            var u: vec2f = a.xy/max(0.0001,a.z);
            var w: vec2f = b.xy/max(0.0001,b.z);
            var r: f32 = 1.531*stalk.w;
            if (g>1) { r = 1.331*stalk.w; }
            var padding: vec2f = r*(vec2f(1.0)+abs(w))/max(0.031,b.z-r);
            var footWidth: f32 = r;
            if (g<2) { footWidth = 0.781*stalk.w; }
            var bark: vec2f = footWidth*(vec2f(1.0)+abs(u))/max(0.031,a.z-footWidth);
            var bot: vec2f = min(u-bark,w-padding);
            var top: vec2f = max(u+bark,w+padding);
            if (min(a.z-footWidth,b.z-r)<0.029) { bot = vec2f(-100.0); top = vec2f(100.0); }
            if (bot.x < hi.x && bot.y < hi.y && top.x >= lo.x && top.y >= lo.y) {
                bits = bits | (1u << u32(j));
            }
        }
        mask[k] = f32(bits);
    }
    return mask;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
