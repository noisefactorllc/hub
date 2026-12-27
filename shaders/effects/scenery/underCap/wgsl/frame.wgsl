// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    filaments: f32,
    fluting: f32,
    spread: f32,
    undulation: f32,
    transmission: f32,
    dew: f32,
    veil: f32,
    focus: f32,
    aperture: f32,
    drift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var barkTex: texture_2d<f32>;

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

fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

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

fn sporeView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = phase();
    var z: f32 = (uniforms.approach-0.5)*1.131;
    return vec3f(-0.133+0.761*(uniforms.travel-0.5)+0.117*sin(2.0*t),0.611+0.381*uniforms.altitude-0.091*cos(t),z);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    eye = clamp(eye,vec3f(-4.0,0.3,-9.0),vec3f(4.0,9.0,9.0));
    // Follow the stream banks and the moss cushion around the main stalk.
    var z: f32 = eye.z;
    var channel: f32 = -0.67+0.331*sin(z*1.471-2.311)+0.159*cos(z*3.319+0.197)+0.151*sin(z*0.473);
    var bank: f32 = abs(eye.x-channel)-0.093-0.077*sin(3.137*z)-0.091*cos(1.731*z);
    var mound: vec2f = (eye.xz-vec2f(1.61,4.43))*vec2f(1.091,1.37);
    var floorY: f32 = 0.66+0.481*smoothstep(-0.26,1.211,bank)
        +0.147*sin(1.317*z)*smoothstep(-0.131,1.711,bank)
        +0.19*exp(-dot(mound,mound))
        -0.471*(1.0-smoothstep(0.93,2.47,z)-smoothstep(1.071,2.84,-z));
    eye.y = mix(eye.y,max(eye.y,floorY),sporeView());
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = phase();
    var tall: f32 = 1.0-smoothstep(0.67,1.439,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.271*uniforms.resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.033*sin(t+0.171)+0.013*cos(2.0*t));
    var yz: vec2f = turn(vec2f(p.y,0.891-0.151*tall),-0.177+0.077*(uniforms.altitude-0.5)-0.041*cos(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.043-0.171*tall-0.091*(0.5-uniforms.travel));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn mainSun() -> vec3f { return normalize(vec3f(-0.617,0.641,0.997)); }
fn stand(p: vec2f) -> vec4f {
    var q: vec2f = clamp(p*24.0+vec2f(479.5,210.5),vec2f(0.0),vec2f(958.999,638.999));
    var f: vec2f = fract(q);
    var i: vec2i = vec2i(q);
    var a: vec4f = mix(textureLoad(barkTex,i,0),textureLoad(barkTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(barkTex,i+vec2i(0,1),0),textureLoad(barkTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn sporeFrameRest(eye: vec3f, ray: vec3f) -> vec4f {
    var sun: vec3f = mainSun();
    var slope: vec2f = sun.xy/sun.z;
    var start: vec2f = eye.xy+(17.91-eye.z)*slope;
    var delta: vec2f = ray.xy-ray.z*slope;
    var density: f32 = 0.0;
    var weights: vec4f = vec4f(0.0);
    for (var j: i32 = 0; j<4; j++) {
        for (var i: i32 = 0; i<5; i++) {
            var d: f32 = (f32(5*j+i)+0.5)*1.071;
            var p: vec2f = start+d*delta;
            var branch: vec4f = stand(p);
            var mist: f32 = noise2(0.517*p+vec2f(0.271*sin(phase()),d*0.171));
            var openAir: f32 = 1.0-branch.w;
            density += openAir*(0.013+0.067*mist)*exp(-0.037*d);
        }
        weights[j] = density;
    }
    return weights;
}
fn sporeFrameWorld(eye: vec3f, ray: vec3f) -> vec4f {
    var sun: vec3f = mainSun();
    var t: f32 = phase();
    var slope: vec2f = sun.xy/sun.z;
    var start: vec2f = eye.xy+(17.91-eye.z)*slope;
    var delta: vec2f = ray.xy-ray.z*slope;
    var sunRight: vec3f = normalize(vec3f(sun.z,0.0,-sun.x));
    var sunUp: vec3f = cross(sun,sunRight);
    var mu: f32 = dot(ray,sun);
    var dirLit: f32 = mix(0.24,1.0,smoothstep(-0.55,0.18,mu));
    var density: f32 = 0.0;
    var weights: vec4f = vec4f(0.0);
    for (var j: i32 = 0; j<4; j++) {
        for (var i: i32 = 0; i<5; i++) {
            var d: f32 = (f32(5*j+i)+0.5)*1.071;
            var pos: vec3f = eye+d*ray;
            var sPlane: f32 = (17.91-pos.z)/sun.z;
            var p: vec2f = start+d*delta;
            var win: f32 = smoothstep(0.0,2.6,sPlane)*(1.0-smoothstep(14.5,19.2,abs(p.x)))*smoothstep(-7.5,-4.5,p.y)*(1.0-smoothstep(13.0,17.2,p.y));
            var openPlane: f32 = 1.0;
            var mistPlane: f32 = 0.5;
            if (win > 0.001) {
                var branch: vec4f = stand(p);
                openPlane = 1.0-branch.w;
                mistPlane = noise2(0.517*p+vec2f(0.271*sin(t),d*0.171));
            }
            var open3D: f32 = 1.0;
            var mist3D: f32 = 0.5;
            if (win < 0.999) {
                var sp: vec2f = vec2f(dot(pos,sunRight),dot(pos,sunUp));
                var colSlot: f32 = sp.x*0.21+0.04*sp.y;
                var colCell: f32 = floor(colSlot);
                var colShift: f32 = hashCell(vec2i(vec2f(colCell,19.0)));
                var colX: f32 = fract(colSlot)-(0.31+0.38*colShift);
                var trunkBlock: f32 = 1.0-smoothstep(0.08+0.07*colShift,0.16+0.09*colShift,abs(colX));
                var dapple: f32 = noise2(sp*0.37+vec2f(0.11*sin(t),0.07*cos(t)));
                var leafBlock: f32 = smoothstep(0.46,0.78,dapple)*smoothstep(1.2,6.5,sp.y+4.0);
                open3D = (1.0-0.82*trunkBlock)*(1.0-0.62*leafBlock);
                mist3D = noise2(0.43*sp+vec2f(0.271*sin(t),0.15*dot(pos,sun)));
            }
            var openAir: f32 = mix(open3D,openPlane,win);
            var mist: f32 = mix(mist3D,mistPlane,win);
            density += openAir*(0.013+0.067*mist)*exp(-0.037*d)*dirLit;
        }
        weights[j] = density;
    }
    return weights;
}
// Prefix integrals at increasing depths. For each sample project toward
// the sun through the same stand used by the camera.
fn draw(pixel: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(pixel/vec2f(448.0,288.0));
    var view: f32 = sporeView();
    if (view <= 0.0) { return sporeFrameRest(eye,ray); }
    if (view >= 1.0) { return sporeFrameWorld(eye,ray); }
    return mix(sporeFrameRest(eye,ray),sporeFrameWorld(eye,ray),view);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
