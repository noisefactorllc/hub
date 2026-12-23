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
@group(0) @binding(1) var landTex: texture_2d<f32>;
@group(0) @binding(2) var ridgeTex: texture_2d<f32>;
@group(0) @binding(3) var rangeTex: texture_2d<f32>;

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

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

var<private> aperture: f32;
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

fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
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

fn viewRay(uv: vec2f) -> vec3f {
    var mobile: f32 = 1.0-smoothstep(0.571,1.57,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/max(min(uniforms.resolution.y,uniforms.resolution.x*1.21),uniforms.resolution.x*0.513);
    var yz: vec2f = turn(vec2f(film.y,0.981-0.119*mobile),0.221+0.173*(uniforms.altitude-0.5)+0.061*mobile);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.174*(uniforms.glide-0.5)-0.037*mobile);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
fn gaze(uv: vec2f) -> vec3f {
    if (!rigChanged()) { return viewRay(uv); }
    var local: vec3f = viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5));
    return rigDirection(local,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
// The length unit of a section is forward depth in the shot and
// horizontal distance as the view opens to a full circle.
fn section(ray: vec3f) -> vec3f {
    if (!rigChanged()) { return vec3f(ray.xy/ray.z,1.0); }
    var lengthXZ: f32 = max(0.00001,length(ray.xz));
    return ray/mix(max(ray.z,0.001),lengthXZ,aperture);
}
// Keep the terraces resolved over a larger area as the eye climbs.
fn horizonScale(height: f32) -> f32 {
    return mix(1.0,max(1.0,(height-4.33)*0.25),aperture);
}
fn azimuth(u: vec2f) -> f32 {
    if (dot(u,u)<0.00000001) { return 0.0; }
    return atan2(u.x,u.y);
}


// The original tangent grid opens into a ring. Its inverse uses
// the same angular scale, including during the first camera motion.
fn chart(blend: f32) -> vec2f {
    var k: f32 = mix(639.0*(1.497/638.0),0.001,blend);
    var span: f32 = mix(0.9825925533,3.141592654,blend);
    return vec2f(k,span/atan2(k,1.0));
}
fn terrace() -> f32 { return 0.147; }

fn columnOf(d: vec3f) -> f32 {
    var f: f32 = aperture;
    if (f==0.0) { return clamp(639.5+d.x*(638.0/1.497),0.0,1278.999); }
    var c: vec2f = chart(f);
    var phi: f32 = clamp(azimuth(d.xz)/c.y,-1.49,1.49);
    return clamp(639.5+tan(phi)*(639.0/c.x),0.0,1278.999);
}
fn spacing(column: f32) -> f32 {
    var f: f32 = aperture;
    if (f==0.0) { return 638.0/1.497; }
    var c: vec2f = chart(f);
    var w: f32 = (column-639.5)*(c.x/639.0);
    var inv: f32 = (1.0+w*w)*(639.0/c.x)/c.y;
    return mix(638.0/1.497,inv,f);
}
fn profile(i: i32, f: f32, row: i32, density: f32) -> vec4f {
    var a: vec3f = textureLoad(landTex,vec2i(i,row),0).xyz;
    var b: vec3f = textureLoad(landTex,vec2i(i+1,row),0).xyz;
    return vec4f(mix(a.xy,b.xy,f),(b.x-a.x)*density/max(a.y,0.09),mix(a.z,b.z,f));
}
// In each interval g is affine in z. Clip against the water level and
// the raised outer edge separately. Crossing a boundary under the cap
// gives the vertical face, even if it is thinner than a texel.
fn cutStep(a: vec4f, b: vec4f, angle: f32, h: f32, slope: f32, lower: f32, finish: f32) -> vec4f {
    var y: f32 = h+slope*a.y;
    var dy: f32 = slope*(b.y-a.y);
    var reach: f32 = (lower-a.y)/(b.y-a.y);
    var lo: f32 = max(0.0,reach);
    var best: f32 = min(1.0,(finish-a.y)/(b.y-a.y));
    var dg: f32 = b.x-a.x;
    var gx: f32 = (a.z+b.z)*0.5;
    var gz: f32 = dg/(b.y-a.y)-gx*angle;
    var tufts: f32 = a.w+b.w;
    var width: f32 = clamp((0.027+0.034*tufts)*length(vec2f(gx,gz)),0.0121,0.287);
    var rim: f32 = 0.081+0.047*tufts;
    var init: f32 = floor(a.x+dg*lo);
    var last: f32 = floor(b.x);
    var side: f32 = 2.0*step(0.0,dg)-1.0;
    var inv: f32 = side/max(abs(dg),0.000001);
    var hit: vec4f = vec4f(finish,0.0,0.0,0.0);
    var count: i32 = i32(abs(last-init))+1;
    for (var j: i32 = 0; j<count; j++) {
        var lev: f32 = init+side*f32(j);
        var wall: f32 = (lev-a.x)*inv;
        var nextWall: f32 = wall+inv;
        var crest: f32 = wall+width*inv;
        var start: f32 = max(lo,min(wall,nextWall));
        var stop: f32 = min(best,max(wall,nextWall));
        if (start>=best) { break; }
        if (stop<start) { continue; }
        var drop: f32 = max(0.0000001,-dy);
        var crossAt: f32 = max(start,(y-lev)/drop);
        if (crossAt<=stop && y+dy*crossAt<=lev+0.00003) {
            var kind: f32 = 0.0;
            if (y+dy*crossAt<lev-0.0001) { kind = 2.0; }
            hit = vec4f(mix(a.y,b.y,crossAt),kind,a.x+crossAt*dg-lev-width,lev);
            best = crossAt;
        }
        var r: f32 = max(max(lo,min(wall,crest)),(y-lev-rim)/drop);
        if (r<=min(best,max(wall,crest)) && y+dy*r<=lev+rim+0.00003) {
            var kind: f32 = 1.0;
            if (y+dy*r<lev+rim-0.0001) { kind = 2.0; }
            hit = vec4f(mix(a.y,b.y,r),kind,a.x+r*dg-lev,lev);
            best = r;
        }
    }
    return hit;
}

fn traceSection(path: vec3f, height: f32, slope: f32, lower: f32, finish: f32) -> vec4f {
    var column: f32 = columnOf(path);
    var density: f32 = spacing(column);
    var angle: f32 = path.x*(1.0-aperture);
    var i: i32 = i32(column);
    var f: f32 = fract(column);
    var h: f32 = height/terrace();
    var v: f32 = slope/terrace();
    var begin: i32 = 3+max(0,i32(log2(lower/2.93)*1.5-0.0001));
    if (lower<2.93) { begin = 0; }
    for (var group: i32 = begin; group<15; group++) {
        var big: vec4f = textureLoad(rangeTex,vec2i(i,group),0);
        var endZ: f32 = big.z*1.58741;
        if (group<3) { endZ = big.z*2.5199; }
        if (group==0) { endZ = 0.462; }
        if (endZ<lower) { continue; }
        if (v+min(0.0,h/max(big.z,lower))>big.w) { break; }
        if (big.z>finish) { break; }
        var top: f32 = mix(big.x,big.y,f);
        if (top+0.251<h+min(v*max(lower,big.z),v*endZ)) { continue; }
        for (var j: i32 = 0; j<8; j++) {
            var row: i32 = group*8+j;
            var box: vec4f = textureLoad(ridgeTex,vec2i(i,row),0);
            if (box.w<lower || box.z>finish) { continue; }
            var high: f32 = mix(box.x,box.y,f);
            if (high+0.251<h+min(v*max(lower,box.z),v*box.w)) { continue; }
            var a: vec4f = profile(i,f,row*8,density);
            for (var k: i32 = 1; k<=8; k++) {
                var b: vec4f = profile(i,f,row*8+k,density);
                if (b.y>=lower && a.y<finish && floor(max(a.x,b.x))+0.176>=h+min(v*a.y,v*b.y)) {
                    var hit: vec4f = cutStep(a,b,angle,h,v,lower,finish);
                    if (hit.x<finish) { return hit; }
                }
                a = b;
            }
        }
    }
    return vec4f(finish,-1.0,0.0,0.0);
}
fn reflectedGrade(p: vec3f, bearing: vec2f) -> f32 {
    var wind: vec2f = vec2f(cos(season()),sin(season()));
    var grad: f32 = noise2(p.xz*vec2f(11.71,39.331)-wind*0.271)-0.5;
    var rip: f32 = (0.013+0.023*uniforms.ripples)/(1.0+mix(p.z,length(p.xz-station().xz),aperture)*0.081);
    return max(0.0001,-bearing.y+rip*grad);
}
// Store the two geometric depths at output resolution. A water hit
// encodes shore distance in z. On the bank z is the level index.
fn draw(pixel: vec2f) -> vec4f {
    aperture = leaving();
    var eye: vec3f = station();
    var ray: vec3f = gaze(pixel/uniforms.resolution);
    var dir: vec3f = section(ray);
    var b: vec2f = dir.xy;
    var lower: f32 = mix(2.93,0.00001,aperture);
    var hit: vec4f = traceSection(dir,eye.y,b.y,lower,729.0);
    var across: f32 = 387.0;
    var aux: f32 = hit.w;
    if (hit.y==0.0) {
        aux = hit.z;
        if (hit.x<31.0*horizonScale(eye.y)) {
            var p: vec3f = eye+dir*hit.x;
            var up: f32 = reflectedGrade(p,b);
            var origin: f32 = terrace()*hit.w-hit.x*up;
            across = traceSection(dir,origin,up,hit.x+max(0.0017,hit.x*0.00007),387.0).x;
        }
    }
    return vec4f(hit.x,hit.y,aux,across);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
