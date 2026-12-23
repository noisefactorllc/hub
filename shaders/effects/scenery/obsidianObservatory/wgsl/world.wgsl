// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    orbit: f32,
    track: f32,
    altitude: f32,
    starlight: f32,
    lamps: f32,
    brass: f32,
    polish: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var hallTex: texture_2d<f32>;
@group(0) @binding(2) var moonTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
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

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }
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

fn clockPhase() -> f32 { return TAU*fract(uniforms.time); }

fn meridian() -> f32 { return 1.023-0.493*(uniforms.track-0.5); }
fn radial(az: f32) -> vec3f { return vec3f(sin(az),0.0,cos(az)); }
fn tangentAt(az: f32) -> vec3f { return vec3f(cos(az),0.0,-sin(az)); }
fn moonAxis() -> vec3f { return normalize(0.95*radial(meridian())+vec3f(0.0,1.0,0.0)); }
fn footprintAt(p: vec3f) -> vec2f {
    var a: vec3f = moonAxis();
    return p.xz-p.y*a.xz/a.y;
}
fn wallExit(eye: vec3f, ray: vec3f, r: f32) -> f32 {
    var a: f32 = max(0.0000001,dot(ray.xz,ray.xz));
    var b: f32 = dot(eye.xz,ray.xz);
    return (sqrt(max(0.0,b*b+a*(r*r-dot(eye.xz,eye.xz))))-b)/a;
}

// Both the wall lining and the furniture use the same wrapped bay index.

fn camera() -> vec3f {
    var ang: f32 = 0.74*(uniforms.orbit-0.5);
    return -6.52*radial(-ang)+vec3f(0.0,2.29+0.83*(uniforms.altitude-0.5)+0.051*sin(clockPhase()),0.0);
}

fn ahead(eye: vec3f) -> vec3f {
    return normalize(vec3f(0.0,3.294+0.24*(uniforms.altitude-0.5),0.0)-eye);
}
fn mount(eye: vec3f) -> vec3f {
    var facing: vec3f = normalize(ahead(eye)*vec3f(1.0,0.0,1.0));
    var x: vec3f = normalize(vec3f(facing.z,0.0,-facing.x));
    return rigOrigin(eye,x,cross(facing,x),facing,5.6);
}
fn rotateMount(v: vec3f, eye: vec3f) -> vec3f {
    var facing: vec3f = normalize(ahead(eye)*vec3f(1.0,0.0,1.0));
    var x: vec3f = normalize(vec3f(facing.z,0.0,-facing.x));
    return rigDirection(v,x,cross(facing,x),facing);
}


fn focalLength() -> f32 {
    return 0.61+0.077*smoothstep(0.62,1.46,uniforms.resolution.x/uniforms.resolution.y);
}

fn viewRay(uv: vec2f) -> vec3f {
    var forward: vec3f = ahead(camera());
    var right: vec3f = normalize(vec3f(forward.z,0.0,-forward.x));
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.17);
    return normalize(forward*focalLength()+right*film.x+cross(forward,right)*film.y);
}
fn departure() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var shift: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    shift += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,shift+abs(rigFov()-1.0));
}

fn skylightAt(p: vec3f) -> f32 {
    var q: vec2f = (footprintAt(p)*0.05+vec2f(0.5))*vec2f(640.0,384.0);
    var shaft: f32 = 1.0-smoothstep(0.713,1.561,abs(dot(p,tangentAt(meridian()))));
    var light: f32 = 0.0;
    for (var k: i32 = 0; k<5; k++) {
        var a: f32 = f32(k)*2.39996;
        var u: vec2f = q+vec2f(cos(a),sin(a))*sqrt(f32(k))*0.87;
        var top: f32 = textureLoad(moonTex,clamp(vec2i(u),vec2i(0),vec2i(639,383)),0).r;
        light += smoothstep(-0.126,-0.028,p.y-top);
    }
    return (0.296+0.704*shaft)*0.2*light;
}
fn lampSite(p: vec3f) -> vec3f {
    var a: f32 = atan2(p.x,p.z+0.00001);
    var az: f32 = (floor(a*16.0/TAU)+0.5)*TAU/16.0;
    return 7.093*radial(az)+vec3f(0.0,2.274,0.0);
}

fn skylight() -> vec3f {
    return normalize(radial(meridian())*0.79+vec3f(0.0,0.618,0.0));
}

fn lampPower() -> vec3f {
    return vec3f(1.0,0.581,0.289)*(0.31+0.74*uniforms.lamps);
}

fn incident(p: vec3f, n: vec3f) -> vec3f {
    var toLamp: vec3f = lampSite(p)-p;
    var d: f32 = length(toLamp);
    var face: f32 = sat(dot(n,toLamp/max(d,0.0001)));
    var indirect: f32 = 0.138+0.087*n.y;
    var starlit: f32 = 0.49+0.51*dot(n,skylight());
    return vec3f(0.29,0.382,0.546)*starlit*(0.51+0.67*uniforms.starlight)
         + lampPower()*(indirect+(0.254+0.861*face)/(0.36+sq(d)));
}

// The broad copper reflection of the balcony and the slit in the dome
// move across the spun metal with the eye.

fn fbm4Clean(p: vec2f) -> f32 {
    var s: f32 = 0.0;
    var a: f32 = 0.50;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

fn compassFloor(pw: vec3f, ray: vec3f, reflCol: vec3f, t: f32) -> vec3f {
    var r: f32 = length(pw.xz)*1.239;
    var ang: f32 = atan2(pw.x, pw.z);
    var marble: f32 = fbm4Clean(pw.xz * 0.82);
    var vein1: f32 = pow(1.0 - sat(abs(fbm4Clean(pw.xz * 2.15 + vec2f(marble * 1.8, -marble * 1.1)) - 0.5) * 3.4), 8.0);
    var vein2: f32 = pow(1.0 - sat(abs(fbm4Clean(pw.xz * 4.4 - vec2f(marble * 1.4, marble * 1.6)) - 0.5) * 3.8), 6.0);

    var r1: f32 = abs(r - 1.28);
    var r2: f32 = abs(r - 2.68);
    var r3: f32 = abs(r - 3.35);
    var r4: f32 = abs(r - 5.45);
    var ringMask: f32 = 1.0 - smoothstep(0.018, 0.044, min(min(r1, r2), min(r3, r4)));

    var starAng8: f32 = wrapMod(ang + PI / 8.0, TAU / 8.0) - PI / 8.0;
    var starEdge8: f32 = 2.72 - abs(starAng8) * 5.0;
    var inStar8: f32 = step(1.28, r) * (1.0 - smoothstep(starEdge8 - 0.025, starEdge8 + 0.015, r));
    var starFacet: f32 = mix(0.52, 1.0, step(0.0, starAng8));

    var starAngSub: f32 = wrapMod(ang + PI / 8.0 + PI / 8.0, TAU / 8.0) - PI / 8.0;
    var starEdgeSub: f32 = 2.18 - abs(starAngSub) * 6.2;
    var inStarSub: f32 = step(1.28, r) * (1.0 - smoothstep(starEdgeSub - 0.02, starEdgeSub + 0.015, r)) * (1.0 - inStar8);
    var starOutline: f32 = (1.0 - smoothstep(0.0, 0.036, abs(r - starEdge8))) * step(1.28, r);
    var radTicks: f32 = step(2.68, r) * step(r, 3.35) * (1.0 - smoothstep(0.028, 0.042, abs(fract(ang * 48.0 / TAU) - 0.5)));
    var brassMask: f32 = sat(max(max(ringMask, starOutline * 0.92), max(max(inStar8 * starFacet * 0.80, inStarSub * 0.58), radTicks * 0.70)));

    var obsidian: vec3f = mix(vec3f(0.007, 0.009, 0.011), vec3f(0.029, 0.031, 0.034), marble * 0.55)
                  + vec3f(0.091, 0.089, 0.086) * (vein1 * 0.62 + vein2 * 0.34);
    var inlay: vec3f = vec3f(0.271, 0.171, 0.083) * (0.55 + 0.82 * sat(uniforms.brass));
    var floorCol: vec3f = mix(obsidian, inlay, brassMask);

    var floorNormal: vec3f = normalize(vec3f((marble - 0.5) * 0.012, 1.0, (vein1 - 0.5) * 0.012));
    var lit: vec3f = incident(pw, floorNormal);
    var reflected: vec3f = reflect(ray,floorNormal);
    var d: f32 = wallExit(pw,reflected,7.093);
    var toLamp: vec3f = normalize(lampSite(pw+reflected*d)-pw);
    var diff: vec2f = vec2f(dot(toLamp.xz,vec2f(-reflected.z,reflected.x)),toLamp.y-reflected.y);
    var spec: f32 = exp(-sq(diff.x*40.0)-sq(diff.y*3.36))*sat(dot(toLamp,reflected));
    var floorSpec: vec3f = lampPower()*(0.267+0.498*vein2)*spec;
    var fres: f32 = 0.261 + 0.51 * pow(1.0 - sat(dot(floorNormal, -ray)), 2.7);
    var pAmt: f32 = sat(uniforms.polish) * mix(0.84, 0.39, brassMask);
    var occlusion: f32 = smoothstep(0.756,1.201,r)*(1.0-0.47*smoothstep(6.51,7.58,r));
    return ((0.13+0.87*occlusion)*(0.739+0.538*skylightAt(pw)))*mix(floorCol * (lit + vec3f(0.026, 0.029, 0.032)), reflCol * 0.92, fres * pAmt) + floorSpec * sat(uniforms.polish) * 0.68;
}

// Dust is anchored on planes through the room and occluded by the nearest surface.
fn moteLayer(eye: vec3f, ray: vec3f, depth: f32, t: f32, wx: vec3f, wy: vec3f, wz: vec3f) -> vec3f {
    var color: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<6; i++) {
        var z: f32 = -3.821+f32(i)*2.043;
        if (abs(ray.z)<0.0001) { break; }
        var d: f32 = (z-eye.z)/ray.z;
        if (d<=0.0 || d>=depth) { continue; }
        var p: vec3f = eye+ray*d;
        var flow: vec2f = p.xy*2.11+vec2f(0.21*sin(t+z),0.33*cos(t+z))+vec2f(31.0*z);
        var cell: vec2f = floor(flow);
        var seed: f32 = hashCell(vec2i(cell));
        if (seed<0.835) { continue; }
        var spark: vec2f = fract(flow)-vec2f(0.5)-0.32*vec2f(cos(t+231.0*seed),sin(t*2.0+177.0*seed));
        var blur: f32 = abs(d-6.4)*0.0013;
        var r: f32 = dot(spark,spark)/sq(0.006+blur+0.00147*d);
        var beam: f32 = exp(-sq(0.69*dot(vec3f(dot(p,wx),dot(p,wy),dot(p,wz)),tangentAt(meridian()))));
        color += mix(vec3f(1.21,0.761,0.337),vec3f(0.374,0.567,0.781),beam)*(0.026+0.41*beam)*exp(-r)*smoothstep(0.0,0.21,depth-d);
    }
    return color;
}
fn air(eye: vec3f, ray: vec3f, depth: f32) -> vec3f {
    var t: f32 = clockPhase();
    var weight: vec3f = vec3f(0.0,0.0,1.0);
    if (rigChanged()) {
        var axis: vec3f = ray*ray;
        axis *= axis;
        weight = mix(weight,axis/(axis.x+axis.y+axis.z),departure());
    }
    var color: vec3f = vec3f(0.0);
    var x: vec3f = vec3f(1.0,0.0,0.0);
    var y: vec3f = vec3f(0.0,1.0,0.0);
    var z: vec3f = vec3f(0.0,0.0,1.0);
    if (weight.z>0.0001) { color += weight.z*moteLayer(eye,ray,depth,t,x,y,z); }
    if (weight.x>0.0001) { color += weight.x*moteLayer(eye.yzx,ray.yzx,depth,t,z,x,y); }
    if (weight.y>0.0001) { color += weight.y*moteLayer(eye.zxy,ray.zxy,depth,t,y,z,x); }
    var haze: f32 = 0.0;
    var span: f32 = min(depth,16.0);
    for (var k: i32 = 0; k<9; k++) {
        var range: f32 = (f32(k)+0.437)*span/9.0;
        var p: vec3f = eye+ray*range;
        var shaft: f32 = dot(p,tangentAt(meridian()));
        var band: f32 = exp(-sq(shaft*0.81));
        var fall: f32 = smoothstep(0.67,7.01,p.y)*smoothstep(0.38,3.61,p.z);
        haze += band*fall*(0.413+0.617*noise2(p.xz*0.63+vec2f(0.061*sin(t),0.074*cos(t))));
    }
    return color*uniforms.motes+vec3f(0.091,0.189,0.314)*haze*(span/119.0)*uniforms.starlight;
}
// Constrain the contact term to nearby pairs on the same side of the floor.
// A concavity must rise above the surface on both sides of a secant.
// Intersect the wall cylinder and the upper dome before tracing the interior.
fn roomEntry(eye: vec3f, ray: vec3f) -> f32 {
    var h: f32 = 4.972;
    var rel: vec3f = eye-vec3f(0.0,4.759,0.0);
    var dome: f32 = 7.72*7.72;
    var ring: f32 = 7.45*7.45;
    if (eye.y>=0.0 && eye.y<=h && dot(eye.xz,eye.xz)<=ring) { return 0.0; }
    if (eye.y>=h && dot(rel,rel)<=dome) { return 0.0; }
    var best: f32 = 1e5;
    var b: f32 = dot(rel,ray);
    var delta: f32 = b*b-dot(rel,rel)+dome;
    if (delta>0.0) {
        var nearSphere: f32 = -b-sqrt(delta);
        if (nearSphere>=0.0 && eye.y+nearSphere*ray.y>=h) { best = nearSphere; }
    }
    var a: f32 = dot(ray.xz,ray.xz);
    b = dot(eye.xz,ray.xz);
    delta = b*b+a*(ring-dot(eye.xz,eye.xz));
    if (a>0.00000001 && delta>0.0) {
        var nearWall: f32 = (-b-sqrt(delta))/a;
        var y: f32 = eye.y+nearWall*ray.y;
        if (nearWall>=0.0 && y>=0.0 && y<=h) { best = min(best,nearWall); }
    }
    if (ray.y>0.000001) {
        if (eye.y<0.0) {
            var bottom: f32 = -eye.y/ray.y;
            var q: vec2f = eye.xz+bottom*ray.xz;
            if (dot(q,q)<ring) { best = min(best,bottom); }
        }
        if (eye.y<h) {
            var lip: f32 = (h-eye.y)/ray.y;
            var q: vec3f = rel+lip*ray;
            if (dot(q,q)<=dome) { best = min(best,lip); }
        }
    }
    return best+0.0001;
}
fn resolve(uv: vec2f, eye: vec3f, ray: vec3f) -> vec3f {
    var size: vec2i = vec2i(textureDimensions(hallTex,0));
    var pixel: vec2i = vec2i(uv*vec2f(size));
    var hi: vec2i = size-vec2i(1);
    var center: vec4f = textureLoad(hallTex,pixel,0);
    var depth: f32 = abs(center.w);
    if (depth==0.0) { return vec3f(0.002,0.004,0.013); }
    var p: vec3f = eye+ray*depth;
    var visible: f32 = 1.0;
    var color: vec3f = center.rgb;
    if (center.w<0.0) {
        var total: f32 = 1.0;
        var sum: vec3f = color;
        var rough: f32 = (1.21-0.88*uniforms.polish)*(0.63+0.72*noise2(p.xz*8.0));
        var seed: f32 = hashCell(vec2i(vec2f(pixel)));
        var upright: vec2f = vec2f(0.0,1.0);
        var major: f32 = 10.63;
        var shift: f32 = departure();
        if (shift>0.0) {
            var axis: vec3f = ahead(camera());
            var right: vec3f = normalize(vec3f(axis.z,0.0,-axis.x));
            var up: vec3f = cross(axis,right);
            var vertical: vec2f = vec2f(rotateMount(right,camera()).y,rotateMount(up,camera()).y);
            if (dot(vertical,vertical)>0.00001) { upright = normalize(vertical); }
            major = mix(major,2.41/max(abs(ray.y),0.227),shift);
        }
        for (var i: i32 = 0; i<20; i++) {
            var ang: f32 = f32(i)*2.39996+0.319*seed;
            var offset: vec2f = vec2f(cos(ang),sin(ang))*vec2f(2.41,major)*rough;
            if (shift>0.0) {
                offset = offset.x*vec2f(upright.y,-upright.x)+offset.y*upright;
            }
            var u: f32 = (0.132+f32(i)/20.0)*uniforms.resolution.y/720.0;
            var tap: vec2i = clamp(pixel+vec2i(round(offset*u)),vec2i(0),hi);
            var glow: vec4f = textureLoad(hallTex,tap,0);
            if (glow.w<0.0) {
                total += 1.0;
                sum += glow.rgb;
            }
        }
        color = compassFloor(p,ray,sum/total,clockPhase());
    }
    if (depth<29.0) {
        var span: f32 = clamp(uniforms.resolution.y/(depth*12.3),1.94,21.0);
        var cap: f32 = 0.0;
        for (var i: i32 = 0; i<8; i++) {
            var a: f32 = f32(i)*1.202;
            var offset: vec2f = vec2f(cos(a),sin(a))*span*(0.29+f32(i)*0.186);
            var shift: vec2i = vec2i(round(offset));
            var atA: f32 = abs(textureLoad(hallTex,clamp(pixel-shift,vec2i(0),hi),0).w);
            var atB: f32 = abs(textureLoad(hallTex,clamp(pixel+shift,vec2i(0),hi),0).w);
            var rise: f32 = depth-0.5*(atA+atB);
            var front: f32 = max(abs(depth-atA),abs(depth-atB));
            var range: f32 = length(offset)*depth/uniforms.resolution.y;
            cap += smoothstep(0.041*range,0.57*range,rise)*(1.0-smoothstep(0.03+2.1*range,0.19+4.39*range,front));
        }
        visible = exp(-cap*0.129);
    }
    if (rigChanged()) {
        var entry: f32 = roomEntry(eye,ray);
        if (entry>0.0) {
            return visible*color+air(eye+ray*entry,ray,max(0.0,depth-entry));
        }
    }
    return visible*color+air(eye,ray,depth);
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    if (rigChanged()) {
        ray = rotateMount(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),eye);
        eye = mount(eye);
    }
    return vec4f(resolve(uv,eye,ray),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
