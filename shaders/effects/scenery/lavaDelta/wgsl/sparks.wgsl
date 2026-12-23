// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    surf: f32,
    sheen: f32,
    twilight: f32,
    incandescence: f32,
    steam: f32,
    ejecta: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var seaTex: texture_2d<f32>;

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

var<private> moved: bool;
var<private> viewShift: f32;
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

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

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cycle(s: f32) -> f32 { return 24.0*fract(s/24.0+0.5)-12.0; }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn camera() -> vec3f {
    var t: f32 = wave();
    var coast: f32 = fract(uniforms.travel);
    return vec3f(3.173+2.471*(uniforms.approach-0.5)+0.237*cos(2.0*t),3.321+1.421*uniforms.altitude,24.0*fract(coast+0.6041666667));
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    var place: vec3f = rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),8.0);
    place.z = 24.0*fract(place.z/24.0);
    return place;
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.61,1.51,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.217*uniforms.resolution.x);
    if (moved) { p *= rigFov(); }
    p = turn(p,0.0071*sin(t*2.0+1.61));
    var yz: vec2f = turn(vec2f(p.y,1.031-0.207*tall),0.217+0.071*tall+0.073*(uniforms.altitude-0.5)+0.019*sin(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.137+0.071*tall+0.271*(uniforms.approach-0.5)+0.071*sin(2.0*t));
    var axis: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!moved) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn impact(id: f32) -> vec2f {
    if (id < 0.5) { return vec2f(0.77,3.19); }
    if (id < 1.5) { return vec2f(3.671,5.89); }
    if (id < 2.5) { return vec2f(0.411,15.51); }
    return vec2f(3.511,18.11);
}
fn coastline(z: f32) -> f32 {
    var a: f32 = cp(z);
    return 2.237+2.291*cos(2.0*a-4.189)+0.319*sin(7.0*a+1.73)+0.139*cos(a*19.0+0.71);
}

// The spatter launches from the same mouths as the steam.
fn waveLevel(point: vec2f) -> f32 {
    var q: vec2f = fract(point/24.0)*640.0-vec2f(0.5);
    var a: vec2i = (vec2i(floor(q))+vec2i(640))%vec2i(640);
    var b: vec2i = (a+vec2i(1))%vec2i(640);
    var uv: vec2f = fract(q);
    var x: f32 = mix(textureLoad(seaTex,a,0).x,textureLoad(seaTex,vec2i(b.x,a.y),0).x,uv.x);
    var y: f32 = mix(textureLoad(seaTex,vec2i(a.x,b.y),0).x,textureLoad(seaTex,b,0).x,uv.x);
    return mix(x,y,uv.y);
}
// The bins and lookup share the rotating program frame.
fn binFrame(p: vec3f) -> vec3f {
    if (!moved) { return p; }
    var aligned: vec3f = (viewMatrix*vec4f(p.x,p.y,-p.z,0.0)).xyz;
    return vec3f(aligned.x,aligned.y,-aligned.z);
}
fn edgeFade(z: f32, heading: f32, spray: bool) -> f32 {
    var tail: f32 = z-9.0*heading+12.0;
    if (heading<0.0) { tail = 24.0-tail; }
    var head: f32 = 24.0-tail;
    var k: f32 = abs(heading);
    var nearFade: f32 = smoothstep(3.0,4.17,tail);
    var farFade: f32 = smoothstep(1.0,8.0,head);
    if (spray) {
        nearFade = smoothstep(3.23,4.617,tail);
        farFade = smoothstep(3.0,10.0,head);
    }
    return mix(smoothstep(0.0,3.0,tail),nearFade,k)*mix(smoothstep(0.0,3.0,head),farFade,k);
}
fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    var id: f32 = floor(pixel.x);
    var k: f32 = floor(id/160.0);
    var mouth: vec2f = impact(k);
    var eye: vec3f = station();
    if (eye.y<0.8 && eye.y<waveLevel(eye.xz)) { return vec4f(0.0); }
    var heading: f32 = clamp(viewMatrix[2].z,-1.0,1.0);
    var margin: f32 = 12.0-9.0*heading;
    var z: f32 = 24.0*fract((mouth.y-eye.z+margin)/24.0)-margin;
    var a: f32 = hashCell(vec2i(vec2f(id,17.0)));
    var b: f32 = hashCell(vec2i(vec2f(id,23.0)));
    var c: f32 = hashCell(vec2i(vec2f(id,61.0)));
    var angle: f32 = 6.2831853*c;
    var life: f32 = fract(a+(5.0+floor(5.0*b))*fract(uniforms.time));
    // The wind strips the crests. Each droplet follows its own arc
    // above a fixed patch of the breaking wave.
    if (id>=640.0) {
        var key: f32 = floor((id-640.0)/32.0);
        var az: f32 = 24.0*hashCell(vec2i(vec2f(key,7.0)));
        var ax: f32 = coastline(az)+0.521+3.773*sq(hashCell(vec2i(vec2f(key,213.0))));
        var samplePos: vec2f = vec2f(ax,az)+vec2f(0.491*(c-0.5),0.613*(b-0.5));
        var sea: vec4f = textureLoad(seaTex,vec2i(floor(fract(samplePos/24.0)*640.0)),0);
        var lift: f32 = (0.461+2.711*a*a)*(0.331+0.897*uniforms.surf);
        var rz: f32 = 24.0*fract((samplePos.y-eye.z+margin)/24.0)-margin;
        var breeze: f32 = 0.639-1.33*b;
        var drift: f32 = (0.211+0.63*uniforms.surf)*life;
        var seed: vec3f = vec3f(samplePos.x-eye.x,sea.x-eye.y,rz);
        var pos: vec3f = seed+vec3f(-drift,life*(1.0-life)*lift,drift*breeze);
        var cover: f32 = smoothstep(0.0,0.13,life)*(1.0-smoothstep(0.51,1.0,life));
        cover *= edgeFade(rz,heading,true);
        var crest: f32 = smoothstep(0.043,0.341,sea.r+0.193*sea.w);
        return vec4f(binFrame(pos),cover*crest);
    }
    var push: f32 = 0.61+0.317*cos(wave()*5.0+1.91*k);
    var reach: f32 = 0.411+1.311*b;
    var up: f32 = 2.11+6.317*sq(hashCell(vec2i(vec2f(id,71.0))))*push;
    var v: vec3f = vec3f(0.611+cos(angle)*reach,up,sin(angle)*reach-0.391);
    var p: vec3f = vec3f(mouth.x-eye.x+0.171+0.241*(a-0.5),0.11-eye.y,z-0.171);
    p += v*life-vec3f(0.0,(up+0.11)*life*life,0.0);
    var bright: f32 = smoothstep(0.0,0.071,life)*(1.0-smoothstep(0.53,1.0,life))*edgeFade(z,heading,false);
    return vec4f(binFrame(p),bright);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
