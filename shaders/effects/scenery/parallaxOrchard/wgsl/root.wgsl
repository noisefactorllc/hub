// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunset: f32,
    storm: f32,
    curl: f32,
    ferrous: f32,
    sway: f32,
    charge: f32,
    buoyancy: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sandTex: texture_2d<f32>;
@group(0) @binding(2) var seedTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn sweep() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn origin() -> f32 { return 42.0*fract(uniforms.travel); }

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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn podView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    var t: f32 = sweep();
    return vec3f(1.471*(uniforms.approach-0.5)+0.419*cos(t),0.917+1.171*uniforms.altitude+0.117*sin(2.0*t),origin());
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var place: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.0);
    place.z = 42.0*fract(place.z/42.0);
    // Let the rig uniforms.approach the tips without crossing the magnetic sand.
    var freeY: f32 = max(0.0,shotEye().y-place.y);
    var clearance: f32 = max(podView(),smoothstep(0.0,0.41,freeY));
    if (place.y<1.69) { place.y = mix(place.y,1.54+0.0225/(1.84-place.y),clearance); }
    if (place.y>24.0) { place.y = 38.0-196.0/(place.y-10.0); }
    return place;
}

fn relief(p: vec2f) -> vec4f {
    var q: vec2f = fract(p/42.0+vec2f(0.5,0.0))*768.0-vec2f(0.5);
    var f: vec2f = fract(q);
    var a: vec2i = (vec2i(floor(q))+vec2i(768))%vec2i(768);
    var b: vec2i = (a+vec2i(1))%vec2i(768);
    return mix(mix(textureLoad(sandTex,a,0),textureLoad(sandTex,vec2i(b.x,a.y),0),f.x),
               mix(textureLoad(sandTex,vec2i(a.x,b.y),0),textureLoad(sandTex,b,0),f.x),f.y);
}

// Connect the tips to actual points of the moving sand surface.
// Every segment is expressed relative to the camera.
fn draw(pixel: vec2f) -> vec4f {
    var id: i32 = (i32(pixel.y)/2)%8;
    var j: i32 = i32(pixel.x);
    var tree: i32 = i32(pixel.y)/2;
    var seedId: i32 = id+80*(tree/16);
    var center: vec4f = textureLoad(seedTex,vec2i(seedId,0),0);
    var prop: vec4f = textureLoad(seedTex,vec2i(seedId,1),0);
    var away: f32 = podView();
    // The upper stem is shared by both bundles. Its unused second
    // slot carries the bundle's signed extent and visibility to bins.
    if (j>=72 && tree%16>=8) {
        var reach: f32 = 2.61*center.w+0.17+0.013*length(center.xyz);
        return vec4f(center.z,reach,prop.x,away);
    }
    if (prop.x<0.001 || (tree>=16 && away<=0.0)) { return vec4f(0.0); }
    var t: f32 = sweep();
    // Pull both copies of each wrapped seed from the same wind phase.
    var k: f32 = f32(j/12)+f32((tree%16)/8)*6.0;
    var u: f32 = (f32(j%12)+f32(i32(pixel.y)%2))/12.0;
    if (j>=72) { u = (f32(j%8)+f32(i32(pixel.y)%2))*0.125; }
    var a: f32 = hashCell(vec2i(vec2f(k,f32(id))));
    var b: f32 = hashCell(vec2i(vec2f(k,f32(id)+51.0)));
    var phase: f32 = a*6.28318531+2.0*t;
    var az: f32 = k*2.397+0.53*sin(phase)+prop.w;
    var axis: vec2f = vec2f(cos(az),sin(az));
    var scale: f32 = mix(max(0.011,center.w),center.w,away);
    var amp: f32 = 0.431+0.57*b;
    if (j>=72) {
        var x: f32 = (0.331+0.331*uniforms.curl)-0.131;
        var stem: vec3f = vec3f(x-0.063+u*(0.499+0.391*uniforms.curl),1.023+0.091*u+0.117*sin(2.71*u)-0.19*sq(u),0.19+0.061*u);
        return vec4f(center.xyz+vec3f(turn(stem.xy,-prop.z),stem.z)*scale,(0.081*sq(1.0-u)+0.0041)*scale);
    }
    var eye: vec3f = camera();
    var foot: vec3f = center.xyz+vec3f(turn(vec2f(0.21*axis.x,-0.829),-prop.z),0.21*axis.y)*scale;
    var drift: vec2f = scale*((amp+0.57)*axis+vec2f(0.31+0.91*b,-0.311+0.471*a));
    var curve: vec2f = sin(3.14159265*u)*vec2f(0.14*sin(phase+u*3.19)+axis.x*0.11-0.211,0.179*cos(phase*2.0+u*2.71));
    var endXZ: vec2f = foot.xz+drift;
    var level: f32 = relief(eye.xz+endXZ).x-eye.y;
    var drop: f32 = min(2.911*scale,max(0.11,foot.y-level+0.019));
    // Let the tail reach its sampled patch of sand on high floating pods.
    drop = mix(drop,max(0.11,foot.y-level+0.019),away);
    var xz: vec2f = foot.xz+drift*u*u*(1.33-0.33*u)+curve*scale;
    var y: f32 = foot.y-drop*u+0.021*scale*sin(u*6.28318531)*sin(phase);
    var size: f32 = (0.0039+0.0091*a)*(1.0-0.69*u);
    return vec4f(xz.x,y,xz.y,scale*size);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
