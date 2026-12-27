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

fn polarity(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }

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
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = phase();
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.33);
    p = turn(p,0.014*sin(t));
    var yz: vec2f = turn(vec2f(p.y,1.011),-0.231+0.023*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.051*(uniforms.travel-0.5)-0.017*sin(t));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// Angular footprint of the gill lights seen in the stream. A wider
// vertical lobe accounts for the spread of slopes across the ripples.
fn draw(pixel: vec2f) -> vec4f {
    var eye: vec3f = camera();
    eye.y = -eye.y;
    var slopes: vec2f = (pixel-vec2f(256.0,0.0))/vec2f(213.33333,133.33333);
    var shine: f32 = 0.0;
    var fall: f32 = 0.0;
    var t: f32 = phase();
    for (var i: i32 = 0; i<64; i++) {
        var head: vec4f = textureLoad(bedTex,vec2i(1,i),0);
        var diff: vec3f = head.xyz-eye;
        var inv: f32 = 1.0/max(0.017,diff.z);
        var x: f32 = diff.x*inv-slopes.x;
        if (abs(x)>0.61) { continue; }
        var radius: f32 = textureLoad(bedTex,vec2i(0,i),0).w*inv;
        var y: f32 = diff.y*inv-slopes.y;
        var w: f32 = radius+0.029;
        var power: f32 = (0.851+0.149*sin(2.0*t+head.w*93.4))*radius/w;
        shine += power*exp(-sq(x/w)-sq(y/(0.093+radius)));
        fall += power*exp(-sq(x/(w*1.49))-sq(y/(0.231+radius)));
    }
    // Pack a directional map of both banks into the remaining channels.
    var field: vec2f = vec2f(0.0);
    if (mothView()>0.0) {
        var square: vec2f = pixel/vec2f(256.0,48.0)-vec2f(1.0);
        var axis: vec2f = vec2f(square.x-square.y,square.x+square.y)*0.5;
        var lightRay: vec3f = normalize(vec3f(axis.x,1.0-abs(axis.x)-abs(axis.y),axis.y));
        for (var i: i32 = 0; i<64; i++) {
            var lamp: vec4f = textureLoad(bedTex,vec2i(1,i),0);
            var capWidth: f32 = textureLoad(bedTex,vec2i(0,i),0).w;
            for (var j: i32 = 0; j<2; j++) {
                var center: vec3f = lamp.xyz;
                if (j==1) { center = vec3f(-center.x,center.y,-center.z-1.3125); }
                var delta: vec3f = center-eye;
                var rangeTo: f32 = max(0.031,length(delta));
                var axisLight: vec3f = delta/rangeTo;
                var cosine: f32 = dot(axisLight,lightRay);
                if (cosine<0.619) { continue; }
                var span: f32 = min(0.79,capWidth/rangeTo);
                var width: f32 = span+0.027;
                var blink: f32 = (0.851+0.149*sin(2.0*t+lamp.w*93.4))*span/width;
                var dist2: f32 = max(0.0,2.0-2.0*cosine);
                var dy2: f32 = sq(axisLight.y-lightRay.y);
                var dx2: f32 = max(0.0,dist2-dy2);
                var beam: f32 = exp(-dx2/sq(width)-dy2/sq(0.093+span));
                var halo: f32 = exp(-dx2/sq(width*1.49)-dy2/sq(0.231+span));
                field += vec2f(beam,halo)*blink*smoothstep(0.619,0.831,cosine);
            }
        }
    }
    return vec4f(shine,fall,field);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
