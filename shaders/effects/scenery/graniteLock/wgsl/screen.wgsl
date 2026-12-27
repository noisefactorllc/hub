// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fill: f32,
    pressure: f32,
    lamps: f32,
    weather: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;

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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn tide() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn level() -> f32 { return -0.291+0.761*uniforms.fill+0.037*sin(2.0*tide()); }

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

fn rigFrame(p: vec3f) -> vec3f {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3f(1.0,1.0,-1.0);
}

fn authoredEye() -> vec3f {
    var t: f32 = tide();
    return vec3f(-2.465+0.876*(uniforms.travel-0.5)+0.171*cos(t),1.916+0.487*(uniforms.altitude-0.5),0.43+1.549*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var p: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),7.0);
    // Follow the channel at water level, lifting over the steps, gates and parapets.
    if (abs(p.x)>16.0) { p.x = sign(p.x)*(16.0+23.0*(1.0-exp(-(abs(p.x)-16.0)/23.0))); }
    var along: f32 = p.z-6.0;
    if (abs(along)>18.0) { p.z = 6.0+sign(along)*(18.0+15.0*(1.0-exp(-(abs(along)-18.0)/15.0))); }
    var bank: f32 = smoothstep(2.88,4.08,abs(p.x));
    var quay: f32 = (1.0-smoothstep(-2.06,-1.47,p.x))*smoothstep(-12.5,-10.5,p.z)*(1.0-smoothstep(8.1,10.2,p.z));
    var corridor: f32 = smoothstep(-5.1,-2.95,p.z)*(1.0-smoothstep(13.8,17.1,p.z));
    var crest: f32 = smoothstep(2.97,3.91,abs(p.x))*corridor;
    var sill: f32 = 1.0-smoothstep(2.4,5.4,abs(p.z-12.0));
    var landing: f32 = 1.0-smoothstep(2.1,4.9,abs(p.z+12.0));
    var floorY: f32 = max(level()+0.57,(1.41+0.73*smoothstep(3.91,9.27,p.z))*quay);
    floorY = max(floorY,bank*(3.09+3.91*smoothstep(4.13,7.22,abs(p.x))));
    floorY = max(floorY,max(6.34*crest,6.23*sill));
    floorY = max(floorY,3.38*landing);
    var grove: f32 = (1.0-smoothstep(3.6,7.9,abs(p.z-12.0)))*smoothstep(3.3,5.7,abs(p.x));
    floorY = max(floorY,8.96*grove);
    p.y = max(p.y,floorY);
    return p;
}

fn viewRay(uv: vec2f) -> vec3f {
    var narrow: f32 = 1.0-smoothstep(0.69,1.31,uniforms.resolution.x/uniforms.resolution.y);
    var screen: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.271);
    if (rigChanged()) { screen *= rigFov(); }
    var yz: vec2f = turn(vec2f(screen.y,1.024-0.031*narrow),-0.004+0.031*sin(tide()));
    var xz: vec2f = turn(vec2f(screen.x,yz.y),-0.216-0.059*narrow+0.091*(uniforms.travel-0.5));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,max(0.01,xz.y))); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// Classify primary rays by horizontal and vertical projective angle.
// Testing against each wedge plane works across the near plane too.
fn draw(pixel: vec2f) -> vec4f {
    var row: i32 = i32(pixel.y);
    var axis: i32 = row/2;
    var left: f32 = floor(pixel.x)/384.0-1.0;
    var right: f32 = left+1.0/384.0;
    var a: f32 = 1.0-abs(left);
    var b: f32 = 1.0-abs(right);
    var lanes: vec4f = vec4f(0.0);
    var eye: vec3f = camera();
    for (var j: i32 = 0; j < 3; j++) {
        var word: u32 = 0u;
        for (var k: i32 = 0; k < 21; k++) {
            var i: i32 = (row%2)*63+j*21+k;
            var p: vec3f = textureLoad(poseTex,vec2i(0,i),0).xyz-eye;
            var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
            var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
            var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
            p = rigFrame(p);
            u = vec4f(rigFrame(u.xyz),u.w);
            v = vec4f(rigFrame(v.xyz),v.w);
            w = vec4f(rigFrame(w.xyz),w.w);
            var high: f32 = p[axis]*a-p.z*left+abs(u[axis]*a-u.z*left)*u.w+abs(v[axis]*a-v.z*left)*v.w+abs(w[axis]*a-w.z*left)*w.w;
            var low: f32 = p[axis]*b-p.z*right-abs(u[axis]*b-u.z*right)*u.w-abs(v[axis]*b-v.z*right)*v.w-abs(w[axis]*b-w.z*right)*w.w;
            if (high >= -0.0001 && low <= 0.0001) { word = word | (1u<<u32(k)); }
        }
        lanes[j] = f32(word);
    }
    return lanes;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
