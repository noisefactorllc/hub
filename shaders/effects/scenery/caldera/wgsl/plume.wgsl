// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    eruption: f32,
    wind: f32,
    charge: f32,
    river: f32,
    shimmer: f32,
    embers: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var lightTex: texture_2d<f32>;
@group(0) @binding(2) var rimTex: texture_2d<f32>;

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

var<private> moved: bool;
var<private> lensRatio: f32;
var<private> rimOrigin: vec3f;
var<private> sweep: f32;
var<private> observer: vec3f;

fn openArc() -> f32 {
    if (!moved) { return 0.0; }
    var moveBy: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(lensRatio-1.0));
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

fn fbm(p: vec2f) -> f32 {
    var q: vec2f = p;
    var a: f32 = 0.52;
    var h: f32 = 0.0;
    for (var i: i32 = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2f(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2f(3.75);
        a *= 0.5;
    }
    return h;
}

fn sat(a: f32) -> f32 {
    return clamp(a,0.0,1.0);
}

fn sq(x: f32) -> f32 {
    return x*x;
}

fn unit(a: f32) -> vec2f {
    return vec2f(cos(a),sin(a));
}

fn ink(d: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(-aa,aa,d);
}

fn glow(r: f32, s: f32) -> f32 {
    return 1.0/(1.0+sq(r/s));
}

fn scaleView() -> f32 {
    return max(1.0/uniforms.resolution.y,1.12/uniforms.resolution.x);
}

fn view(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)*scaleView();
}

fn summit(pixel: vec2f) -> vec2f {
    var lens: f32 = 1.0;
    if (moved) { lens = lensRatio; }
    return view(pixel)*lens/(0.85+0.34*uniforms.approach)+vec2f(0.279*(uniforms.travel-0.5),0.091*(uniforms.altitude-0.5)+0.076);
}
fn blast(t: f32) -> f32 {
    return 0.31+0.39*uniforms.eruption+0.45*sq(sq(0.5+0.5*cos(3.0*t-0.24)));
}

fn rimEye() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.178*(uniforms.travel-0.5)+0.026*sin(phase),0.244+0.057*(uniforms.altitude-0.5),0.147*(uniforms.approach-0.5));
}
fn station() -> vec3f {
    if (!moved) { return rimOrigin; }
    return rigOrigin(rimOrigin,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.0);
}
// One depth coordinate serves both the vent plane and the full panorama.
fn depthAxis(d: vec3f, turn: f32) -> f32 {
    return mix(max(0.0001,d.z),max(0.00001,length(d.xz)),turn);
}
fn distanceScale(eye: vec3f) -> f32 {
    return 1.0+max(0.0,eye.y-0.4)*2.5;
}
fn horizonGrid(turn: f32) -> vec3f {
    var baseEye: vec3f = rimOrigin;
    var k: f32 = mix(1.0/(1.0-baseEye.z),0.001,turn);
    var spread: f32 = mix(1.0,3.14159265359/atan2(703.5*k/493.0,1.0),turn);
    return vec3f(baseEye.x*(1.0-turn),k,spread);
}
fn radialRay(x: f32, turn: f32) -> vec2f {
    var chart: vec3f = horizonGrid(turn);
    var phi: f32 = atan2((x-chart.x)*chart.y,1.0)*chart.z;
    return vec2f(sin(phi),cos(phi));
}

fn ventRay(film: vec2f) -> vec3f {
    var local: vec3f = normalize(vec3f(film,1.0)-rimOrigin);
    if (!moved) { return local; }
    return rigDirection(local,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}


// Track the vent in the moving view, keeping the blast upright at the rim.
fn ventPlane(eye: vec3f, d: vec3f, p: vec2f, turn: f32) -> vec3f {
    if (turn==0.0) { return vec3f(p,1.0); }
    var delta: vec3f = vec3f(0.0,0.0,1.0)-eye;
    var pitch: f32 = smoothstep(0.56,0.96,abs(delta.y)/max(0.0001,length(delta)));
    var normal: vec3f = normalize(mix(vec3f(0.0,0.0,1.0),delta*vec3f(1.0,pitch,1.0),turn)+vec3f(0.000001,0.0,0.0));
    var face: f32 = dot(normal,d);
    var range: f32 = dot(delta,normal)/max(0.0001,face);
    if (face<0.0001 || range<0.0 || range>500.0) { return vec3f(2.0,2.0,0.0); }
    var east: vec3f = normalize(vec3f(normal.z,0.0,-normal.x)+vec3f(0.00001,0.0,0.0));
    var offset: vec3f = d*range-delta;
    return vec3f(dot(offset,east),dot(offset,cross(normal,east)),range);
}
fn rockRange(hit: f32, d: vec3f, turn: f32) -> f32 {
    if (hit>2.2*(1.0+max(0.0,observer.y-0.4)*2.5)) { return 600.0; }
    return (hit-rimOrigin.z)/depthAxis(d,turn);
}
fn ashLayer(f: vec2f, layer: i32) -> vec4f {
    var i: vec2i = vec2i(f)+vec2i(layer%8,layer/8)*128;
    var w: vec2f = fract(f);
    var a: vec4f = mix(textureLoad(lightTex,i,0),textureLoad(lightTex,i+vec2i(1,0),0),w.x);
    var b: vec4f = mix(textureLoad(lightTex,i+vec2i(0,1),0),textureLoad(lightTex,i+vec2i(1),0),w.x);
    return mix(a,b,w.y);
}
// Clip against the sheared volume. Samples are equally spaced along the
// most rapidly changing atlas axis, with a continuous optical path length.
fn plumeRay(eye: vec3f, d: vec3f, bend: vec2f, shear: f32, limit: f32, turn: f32) -> vec4f {
    var origin: vec3f = vec3f(eye.x+bend.x-shear*(eye.y+bend.y),eye.y+bend.y,eye.z);
    var v: vec3f = vec3f(d.x-shear*d.y,d.y,d.z);
    var inv: vec3f = (2.0*step(vec3f(0.0),v)-vec3f(1.0))/max(abs(v),vec3f(0.000001));
    var a: vec3f = (vec3f(-0.509,-0.067,0.68008)-origin)*inv;
    var b: vec3f = (vec3f(0.509,0.937,1.31992)-origin)*inv;
    var lo: vec3f = min(a,b);
    var hi: vec3f = max(a,b);
    var begin: f32 = max(0.0,max(max(lo.x,lo.y),lo.z));
    var endT: f32 = min(limit,min(min(hi.x,hi.y),hi.z));
    var sum: vec3f = vec3f(0.0);
    var trans: f32 = 1.0;
    if (endT<=begin) { return vec4f(sum,trans); }
    var steps: f32 = max(abs(v.z)/0.01333,max(abs(v.x)/0.016,abs(v.y)/0.01581));
    var dt: f32 = 1.0/steps;
    var power: f32 = mix(1.0,dt/0.01333,turn);
    for (var i: i32 = 0; i<65; i++) {
        var t: f32 = begin+(f32(i)+0.5)*dt;
        if (t>endT+0.5*dt || trans<0.008) { break; }
        var pt: vec3f = origin+v*t;
        var slot: f32 = clamp((pt.z-0.686745)/0.01333,0.0,47.0);
        var layer: i32 = i32(slot);
        var xy: vec2f = clamp((pt.xy+vec2f(0.512,0.071))*vec2f(125.0,126.48221344)-vec2f(0.5),vec2f(0.0),vec2f(126.999));
        var cloud: vec4f = ashLayer(xy,layer);
        if (fract(slot)>0.0001) { cloud = mix(cloud,ashLayer(xy,min(layer+1,47)),fract(slot)); }
        if (cloud.a<0.00001) { continue; }
        var opacity: f32 = (1.0-pow(max(0.0,1.0-cloud.a),power))*sat(0.5+(endT-t)/dt);
        sum += cloud.rgb*(trans*opacity/cloud.a);
        trans *= 1.0-opacity;
    }
    return vec4f(sum,trans);
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    lensRatio = rigFov();
    rimOrigin = rimEye();
    sweep = openArc();
    observer = station();
    var p: vec2f = summit(uv*uniforms.resolution);
    var t: f32 = 6.2831853*fract(uniforms.time);
    var power: f32 = blast(t);
    var eye: vec3f = rimOrigin;
    var slope: vec3f = (vec3f(p,1.0)-eye)/(1.0-eye.z);
    var through: f32 = 1.0;
    var c: vec3f = vec3f(0.0);
    var shear: f32 = 0.469*(uniforms.wind-0.43)-0.161;
    var bend: vec2f = 0.00591*(vec2f(fbm(131.0*p+unit(t)),fbm(76.0*p+unit(3.0*t)))-vec2f(0.5));
    var size: vec2i = vec2i(textureDimensions(rimTex,0));
    var clipZ: f32 = textureLoad(rimTex,clamp(vec2i(uv*vec2f(size)),vec2i(0),size-vec2i(1)),0).a;
    var turn: f32 = sweep;
    if (moved && turn>0.0) {
        var ray: vec3f = ventRay(p);
        var origin: vec3f = observer;
        var stop: f32 = rockRange(clipZ,ray,turn);
        var projected: vec3f = ventPlane(origin,ray,p,turn);
        var ash: vec4f = plumeRay(origin,ray,bend,shear,stop,turn);
        c = ash.rgb;
        through = ash.w;
        p = projected.xy;
        clipZ = 1.0+stop-projected.z;
        if (projected.z<=0.0) { clipZ = 0.0; }
    } else if (p.y> -0.223 && abs(p.x)<1.124) {
        for (var i: i32 = 0; i<48; i++) {
            var z: f32 = 0.686745+f32(i)*0.01333;
            if (z>clipZ+0.006665) { break; }
            var pt: vec2f = eye.xy+slope.xy*(z-eye.z)+bend;
            var uvw: vec2f = vec2f((pt.x-shear*pt.y)/1.024+0.5,(pt.y+0.071)/1.012);
            if (uvw.x<=0.0041 || uvw.y<=0.0041 || uvw.x>=0.9959 || uvw.y>=0.9959) { continue; }
            var f: vec2f = uvw*128.0-vec2f(0.5);
            var lo: vec2i = vec2i(f)+vec2i(i%8,i/8)*128;
            var fr: vec2f = fract(f);
            var a: vec4f = mix(textureLoad(lightTex,lo,0),textureLoad(lightTex,lo+vec2i(1,0),0),fr.x);
            var b: vec4f = mix(textureLoad(lightTex,lo+vec2i(0,1),0),textureLoad(lightTex,lo+vec2i(1),0),fr.x);
            var cloud: vec4f = mix(a,b,fr.y)*sat(0.5+(clipZ-z)/0.01333);
            c += through*cloud.rgb;
            through *= 1.0-cloud.w;
            if (through<0.008) { break; }
        }
    }
    if (through<0.99) {
        var q: vec2f = p*vec2f(31.7,41.1)+vec2f(0.71*sin(p.y*16.1-2.0*t),0.661*cos(t+21.3*p.x));
        var a: f32 = fbm(q);
        var b: f32 = fbm(q+vec2f(0.163,-0.21));
        var ridge: f32 = sat(0.411+3.17*(a-b));
        var lit: f32 = sat((c.x-c.z)*1.27);
        c *= (0.801+0.42*ridge)*(0.851+0.37*a);
        c += vec3f(0.491,0.059,0.012)*lit*sq(1.0-ridge);
    }
    var y: f32 = max(0.0,p.y);
    var roll: f32 = 0.5+0.5*sin(t*5.0+4.0*uniforms.wind);
    var discharge: f32 = 0.5+0.5*cos(5.0*t+1.27*sin(3.0*t)+0.26);
    var flash: f32 = sq(sq(sq(sq(discharge))))*uniforms.charge;
    var flicker: f32 = 0.37+0.63*sq(sq(0.5+0.5*sin(41.0*t)));
    var surge: f32 = flash*flicker;
    c += vec3f(0.913,0.066,0.017)*power*smoothstep(0.86,0.99,clipZ)*glow(length(p*vec2f(1.0,0.869)),0.063);
    // A fork propagates through the charged plume.
    if (p.y>0.024 && p.y<0.612 && flash>0.001) {
        var bend: f32 = 0.39*sin(2.0*t+0.71);
        var path: f32 = 0.051+shear*y+bend*(0.39-y);
        var strike: f32 = floor((5.0*t+1.27*sin(3.0*t)+3.40159)*0.15915494);
        var r: f32 = 7.03+5.0*fract(strike*0.2);
        var jitter: f32 = fbm(vec2f(11.6*y,r))-0.478;
        var split: f32 = fbm(vec2f(51.0*y,2.1*r))-0.49;
        var x: f32 = path+0.221*jitter+0.046*split;
        var d: f32 = abs(p.x-x);
        var leader: f32 = glow(d,0.0016)+0.28*glow(d,0.009);
        for (var j: i32 = 0; j<5; j++) {
            var id: f32 = f32(j);
            var dir: f32 = cos(3.14159265*id);
            var drop: f32 = 0.487-0.061*id-y;
            var tip: f32 = 0.147+0.094*sin(id*12.0+1.82);
            var crawl: f32 = noise2(vec2f(48.0*drop,19.0*id+r))-0.51;
            var crooked: f32 = 0.031*crawl+0.021*sin(drop*76.0+id*2.49)+0.063*split;
            var spread: f32 = drop*(0.37+0.51*roll+0.18*id+1.03*sin(id*9.0+roll));
            spread += crooked*smoothstep(0.0,0.041,drop)+2.1*drop*drop;
            var branch: f32 = abs(p.x-x+dir*spread);
            var envelope: f32 = smoothstep(-0.003,0.006,drop)*(1.0-smoothstep(0.066,0.125+tip,drop));
            leader += envelope*((0.73-0.089*id)*glow(branch,0.00221)+0.07*glow(branch,0.011));
        }
        var energy: f32 = surge*smoothstep(0.033,0.167,y)*ink(y-0.495,0.103);
        if (moved) { energy *= mix(1.0,smoothstep(0.83,0.99,clipZ),turn); }
        c += vec3f(0.967,0.873,1.39)*energy*(2.89*leader+0.19*glow(d,0.058));
    }
    return vec4f(c,through);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
