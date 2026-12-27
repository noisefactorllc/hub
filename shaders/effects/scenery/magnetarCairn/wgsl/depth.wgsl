// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    umbra: f32,
    storm: f32,
    corona: f32,
    current: f32,
    flux: f32,
    lift: f32,
    mercury: f32,
    roughness: f32,
    dustfall: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;
@group(0) @binding(2) var crestTex: texture_2d<f32>;
@group(0) @binding(3) var spanTex: texture_2d<f32>;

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
    for (var i: i32 = 0; i < 4; i++) {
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

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn magView() -> f32 {
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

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

fn atlasAngle() -> f32 {
    // Once a ray can cross a pole, sample the entire circumference.
    return mix(2.431,6.28318530718,magView());
}

fn shotEye() -> vec3f {
    var t: f32 = clockPhase();
    var x: f32 = 2.18*(uniforms.travel-0.5)+0.366*sin(2.0*t);
    var y: f32 = 1.614+0.761*(uniforms.altitude-0.5)+0.053*sin(t*3.0);
    var z: f32 = 2.99*(uniforms.approach-0.5);
    return vec3f(x,y,z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Follow the rising basalt beyond the river with a smooth lower bound.
    var radius: f32 = length(eye.xz);
    if (radius>20.0) {
        var scale: f32 = (20.0+10.0*(radius-20.0)/(radius-10.0))/radius;
        eye.x *= scale;
        eye.z *= scale;
    }
    var bank: f32 = abs(eye.x)+2.1;
    var clearance: f32 = 1.15+0.93*smoothstep(2.1,14.0,length(eye.xz))*smoothstep(2.21,11.71,bank)
        +2.78*smoothstep(3.1,19.0,bank)*smoothstep(7.71,27.17,abs(eye.z));
    if (eye.y<clearance+0.16) {
        var floorY: f32 = clearance+0.0256/(clearance+0.32-eye.y);
        eye.y = mix(eye.y,floorY,smoothstep(0.0,0.11,length(eye-shotEye())));
    }
    if (eye.y>7.0) { eye.y = 7.0+5.0*(eye.y-7.0)/(eye.y-2.0); }
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var up: f32 = 1.0-smoothstep(0.62,1.55,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.188);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.032*sin(2.0*t+0.451));
    var yz: vec2f = turn(vec2f(p.y,0.967-0.437*up-0.061*(uniforms.approach-0.5)),-0.003+0.064*(uniforms.altitude-0.5)+0.024*cos(t+0.17));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.127*(uniforms.travel-0.5)+0.079*up+0.056*sin(t));
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }

fn eclipseAxis(t: f32) -> vec3f {
    return normalize(vec3f(0.342+0.026*cos(t),0.332+0.019*sin(t),1.0));
}

fn distanceAt(z: f32) -> f32 { return 0.191+z*(0.0131+0.000241*z); }
// Distribute the innermost samples down to the point beneath the eye.
// Outside this short interval the authored radial spacing is unchanged.
fn bedRadius(z: f32) -> f32 {
    var spread: f32 = magView();
    if (spread<=0.0) { return distanceAt(z); }
    if (z<=0.5) { return 0.0; }
    return distanceAt(z)-distanceAt(0.5)*spread*(1.0-smoothstep(0.5,31.5,z));
}

fn sampleBed(ix: i32, iz: i32, u: f32) -> vec4f {
    var x: i32 = (ix+1536)%1536;
    var z: i32 = clamp(iz,0,511);
    return mix(textureLoad(bedTex,vec2i(x,z),0),textureLoad(bedTex,vec2i((x+1)%1536,z),0),u);
}

// Angular bounds let empty slabs pass without touching the fine sections.
// Once a crossing is found, intersect the height chord in world space.
fn draw(uv: vec2f) -> vec4f {
    var rd: vec3f = viewRay(uv);
    var eye: vec3f = camera();
    var flatLen: f32 = length(rd.xz);
    var slope: f32 = rd.y/max(flatLen,0.00001);
    var theta: f32 = 0.0;
    if (flatLen>0.0000001) { theta = atan2(rd.x,rd.z); }
    var aperture: f32 = atlasAngle();
    var x: f32 = 1536.0*(theta/aperture+0.5)-0.5;
    if (aperture>=6.28318) {
        if (x<0.0) { x += 1536.0; }
        if (x>=1536.0) { x -= 1536.0; }
    } else {
        x = clamp(x,1.0,1533.999);
    }
    var ix: i32 = i32(x);
    var u: f32 = fract(x);
    var bound: vec4f = textureLoad(spanTex,vec2i(ix,0),0);
    if (slope>bound.w) { return vec4f(202.0,x,0.0,0.0); }
    var first: i32 = 0;
    if (slope>bound.x) { first = 8; }
    if (slope>bound.y) { first = 16; }
    if (slope>bound.z) { first = 24; }
    for (var j: i32 = first; j<32; j++) {
        var high: vec4f = max(textureLoad(crestTex,vec2i(ix,j),0),textureLoad(crestTex,vec2i((ix+1)%1536,j),0));
        if (slope>high.w) { continue; }
        for (var i: i32 = 0; i<16; i++) {
            if (slope>high[i/4]) { continue; }
            var z: i32 = j*16+i;
            if (z==0 && magView()>0.0) { continue; }
            var p: vec4f = sampleBed(ix,z,u);
            if (slope>p.x) { continue; }
            var r: f32 = bedRadius(f32(z)+0.5);
            var r0: f32 = bedRadius(f32(z)-0.5);
            var prev: vec4f = sampleBed(ix,z-1,u);
            if (z==1 && r0==0.0) {
                // Intersect the radial chord parametrically. The vertical
                // ray reaches the common centre without a polar division.
                var fall: f32 = flatLen*(p.w-prev.w)/r-rd.y;
                var d: f32 = (eye.y-prev.w)/max(fall,0.000001);
                var u0: f32 = sat(d*flatLen/r);
                return vec4f(d,x,u0,mix(prev.y,p.y,u0));
            }
            var y0: f32 = eye.y+slope*r0-prev.w;
            var y1: f32 = eye.y+slope*r-p.w;
            var k: f32 = sat(y0/max(0.000001,y0-y1));
            return vec4f(mix(r0,r,k)/max(flatLen,0.0000001),x,f32(z)-1.0+k,mix(prev.y,p.y,k));
        }
    }
    return vec4f(202.0,x,0.0,0.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
