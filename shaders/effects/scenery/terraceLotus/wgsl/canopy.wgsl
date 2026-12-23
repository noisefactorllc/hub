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
@group(0) @binding(1) var sightTex: texture_2d<f32>;
@group(0) @binding(2) var orchardTex: texture_2d<f32>;
@group(0) @binding(3) var grovesTex: texture_2d<f32>;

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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn season() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(a: f32) -> f32 { return exp(-a*a); }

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

fn sunriseDir() -> vec3f {
    return normalize(vec3f(-0.226+0.017*cos(season()),0.031+0.057*uniforms.sunrise,1.0));
}

fn terrace() -> f32 { return 0.147; }

fn reflectedGrade(p: vec3f, bearing: vec2f) -> f32 {
    var wind: vec2f = vec2f(cos(season()),sin(season()));
    var grad: f32 = noise2(p.xz*vec2f(11.71,39.331)-wind*0.271)-0.5;
    var rip: f32 = (0.013+0.023*uniforms.ripples)/(1.0+mix(p.z,length(p.xz-station().xz),aperture)*0.081);
    return max(0.0001,-bearing.y+rip*grad);
}
// Intersect the whole arched blade rather than a card through its root.
// Split the edge into pinnae on alternating sides of the rachis.
fn palm(eye: vec3f, dir: vec3f, tree: vec4f, k: i32, lower: f32, under: vec4f) -> vec4f {
    var q: vec3f = eye-tree.xyz;
    var id: f32 = f32(k);
    var h: f32 = tree.w;
    var t: f32 = season();
    var sway: f32 = 0.031*sin(2.0*t+id);
    var bend: f32 = 0.087*cos(id*5.71)+sway;
    if (k>7) { bend += 0.071*sin(id*13.31); }
    var axis: vec3f = vec3f(bend,1.0,0.0);
    var trunk: vec2f = vec2f(q.x-q.y*bend,q.z);
    var d: vec2f = vec2f(dir.x-dir.y*bend,dir.z);
    var b: f32 = -dot(trunk,d)/max(0.0000001,dot(d,d));
    var radius: f32 = h*(0.029-0.013*sat((q.y+b*dir.y)/h));
    if (k>7) { radius *= 0.319; }
    var r: f32 = length(trunk+b*d)/radius;
    var hit: vec4f = under;
    if (b>lower && b<hit.w && r<1.0 && q.y+b*dir.y> -0.139 && q.y+b*dir.y<h*0.893) {
        var wood: f32 = 0.37+0.17*sin(93.0*(q.y+b*dir.y)/h)+0.41*r;
        hit = vec4f(vec3f(0.027,0.017,0.011)*wood,b);
    }
    // Clip the complete crown before solving individual leaf pairs.
    var broad: bool = rigChanged();
    var cy: f32 = q.y-q.z*dir.y;
    var spread: f32 = 0.491*h*abs(dir.y);
    if (!broad && (cy>1.339*h+spread || cy<0.031*h-spread)) { return hit; }
    if (!broad && (k<=7 && cy<0.371*h-spread)) { return hit; }
    var total: f32 = 19.0;
    if (k>7) { total = 13.0; }
    for (var j: i32 = 0; j<19; j++) {
        if (f32(j)>=total) { break; }
        var leaf: f32 = f32(j);
        var u0: f32 = leaf/total;
        var az: f32 = id+2.39996*leaf+sway*2.91;
        var major: vec2f = vec2f(cos(az),sin(az));
        var minor: vec2f = vec2f(-major.y,major.x);
        var stroke: f32 = 0.321+0.151*hashCell(vec2i(vec2f(id,leaf)));
        var rise: f32 = 0.819+0.973*u0+0.071*sin(t+az);
        var start: f32 = 0.89+0.111*u0;
        if (k>7) { start = 0.321+0.631*u0; rise += 0.391; stroke *= 0.791; }
        var len: f32 = h*stroke;
        var at: vec3f = q-h*start*axis;
        if (broad) {
            var sideAxis: vec2f = vec2f(dir.z,-dir.x);
            var origin: f32 = dot(at.xz,sideAxis);
            var endShift: f32 = len*dot(major,sideAxis);
            if (abs(origin-endShift*0.5)>abs(endShift)*0.5+0.24*len*length(sideAxis)) { continue; }
        }
        var central: vec2f = at.xy-at.z*dir.xy;
        if (!broad && (abs(central.x-len*0.5*major.x)>len*(0.761+abs(dir.x)*1.041))) { continue; }
        // The projected quadratic is inside the convex hull of its
        // root, tangent intersection and tip. Expand by the leaf half-width.
        var driftY: f32 = rise-dir.y*major.y;
        var sag: f32 = 1.691+0.117*cos(az*5.0);
        var roll: f32 = 0.391*sin(az+id);
        var spanY: f32 = abs(roll-dir.y*minor.y)*0.234;
        if (!broad && (central.y<len*(min(0.0,driftY-sag)-spanY))) { continue; }
        if (!broad && (central.y>len*(max(0.0,max(0.5*driftY,driftY-sag))+spanY))) { continue; }
        var along: f32 = dot(dir.xz,major);
        var root: f32 = dot(at.xz,major);
        var m: f32 = sag/len;
        var A: f32 = m*along*along;
        var B: f32 = dir.y-rise*along+2.0*m*along*root-roll*dot(dir.xz,minor);
        var C: f32 = at.y-rise*root+m*root*root-roll*dot(at.xz,minor);
        var disc: f32 = B*B-4.0*A*C;
        if (disc<0.0) { continue; }
        var D: f32 = -0.5*(B+(2.0*step(0.0,B)-1.0)*sqrt(disc));
        var roots: vec2f = vec2f(D/max(A,0.0000001),C/(D+0.0000001));
        for (var m0: i32 = 0; m0<2; m0++) {
            var z: f32 = roots[m0];
            if (z<=lower || z>=hit.w) { continue; }
            var u: f32 = (root+along*z)/len;
            if (u<=0.0 || u>=1.0) { continue; }
            var side: f32 = dot(at.xz+z*dir.xz,minor)/len;
            var span: f32 = 0.233*sqrt(max(0.0,4.0*u*(1.0-u)))*(1.0-0.451*u);
            var v: f32 = abs(side)/max(span,0.00001);
            if (v>1.0) { continue; }
            var phase: f32 = u*15.0-abs(side)*(6.7+2.31*u)+0.231*(2.0*step(0.0,side)-1.0);
            var tooth: f32 = abs(fract(phase+0.5)-0.5);
            if (tooth>0.489-0.231*v && abs(side)>0.011) { continue; }
            var slope: vec2f = (2.0*m*len*u-rise)*major-(roll+0.53*(2.0*step(0.0,side)-1.0)+0.59*sin(phase*6.28318))*minor;
            var normal: vec3f = normalize(vec3f(slope.x,1.0,slope.y));
            var key: f32 = abs(dot(normal,sunriseDir()));
            var lit: f32 = (0.211+0.91*key)*(0.311+0.93*u0)*(0.63+0.631*u);
            var green: vec3f = mix(vec3f(0.013,0.019,0.003),vec3f(0.089,0.111,0.018),lit);
            green *= 0.471+0.371*v+0.37*bell(tooth*11.0);
            hit = vec4f(green,z);
        }
    }
    return hit;
}
fn beam(q: vec3f, h: vec3f) -> f32 {
    var d: vec3f = abs(q)-h;
    return max(d.x,max(d.y,d.z));
}
// The ridge beam, upturned hip, eaves and open railing are carved out
// in the same local frame on both the direct and reflected rays.
fn shelter(p: vec3f) -> vec2f {
    var xz: vec2f = turn(p.xz,0.431);
    var a: vec3f = vec3f(abs(xz.x),p.y,abs(xz.y));
    var post: f32 = beam(a-vec3f(0.307,0.241,0.239),vec3f(0.017,0.249,0.017));
    var deck: f32 = beam(a-vec3f(0.0,0.037,0.0),vec3f(0.391,0.047,0.301));
    var fence: f32 = max(a.x-0.311,a.z-0.241);
    var rail: f32 = max(abs(fence)-0.011,abs(a.y-0.187)-0.013);
    var slat: f32 = max(abs(fence)-0.009,max(abs(a.y-0.137)-0.057,abs(fract((a.x+a.z)*12.17)-0.5)*0.082-0.007));
    var brace: f32 = max(abs(fence)-0.013,max(abs(0.97-a.x-a.z-a.y)-0.017,a.x+a.z-0.549));
    var board: f32 = min(min(post,deck),min(min(rail,slat),brace));
    var hip: f32 = max(a.x-0.131,a.z);
    var roof: f32 = 0.717-0.931*hip+0.761*hip*hip+0.237*a.x*a.x*hip;
    var tile: f32 = max((abs(a.y-roof)-0.027)*0.69,hip-0.399);
    var ridge: f32 = beam(a-vec3f(0.0,0.737,0.0),vec3f(0.169,0.029,0.021));
    var thatch: f32 = min(tile,ridge);
    return vec2f(min(board,thatch),step(thatch,board));
}
fn hut(eye: vec3f, dir: vec3f, lower: f32, under: vec4f) -> vec4f {
    var q: vec3f = eye-vec3f(3.97,29.0*terrace(),14.3);
    var b: f32 = -dot(dir,q)/dot(dir,dir);
    var mid: vec3f = q+dir*b;
    if (dot(mid,mid)>1.0 || b<lower-1.0 || b>under.w+1.0) { return under; }
    var dz: f32 = 1.0/length(dir);
    var t: f32 = max(lower,b-dz);
    for (var i: i32 = 0; i<56; i++) {
        if (t>min(b+dz,under.w)) { break; }
        var v: vec3f = q+dir*t;
        var test: vec2f = shelter(v);
        if (test.x<0.0027) {
            var d: vec3f = vec3f(0.004,0.0,0.0);
            var n: vec3f = vec3f(shelter(v+d.xyz).x-shelter(v-d.xyz).x,shelter(v+d.yxz).x-shelter(v-d.yxz).x,shelter(v+d.zyx).x-shelter(v-d.zyx).x);
            n = n/max(length(n),0.00001);
            var sun: f32 = sat(dot(n,sunriseDir()));
            var wood: vec3f = vec3f(0.029,0.019,0.009)*(0.31+0.61*noise2(v.xy*61.713));
            var tile: f32 = fract(23.0*turn(v.xz,0.431).x);
            var roof: vec3f = vec3f(0.031,0.021,0.017)*(0.53+0.9*tile);
            var c: vec3f = mix(wood,roof,test.y)*(0.491+1.71*sat(n.y)+sun*3.71);
            c += vec3f(0.139,0.089,0.033)*sun*sun;
            return vec4f(c,t);
        }
        t += test.x*0.731*dz;
    }
    return under;
}
// Low shrubs and crown clusters intersect the same rays as the palms. Small
// interior cuts break the silhouette between overlapping sprays.
fn leafCut(uv: vec2f) -> f32 {
    var toss: f32 = hashCell(vec2i(floor(uv)));
    var bend: vec2f = vec2f(fract(toss*7.13),fract(toss*3.91))-vec2f(0.5);
    var blade: vec2f = turn(fract(uv)-vec2f(0.5)+0.371*bend,toss*5.711);
    var disk: f32 = 1.0-smoothstep(0.081,0.231,abs(blade.y)+0.961*sq(blade.x));
    return disk*(0.411+0.71*toss);
}
fn copse(eye: vec3f, dir: vec3f, lower: f32, under: vec4f) -> vec4f {
    var cell: i32 = clamp(i32(floor(96.0+dir.x*(96.0/1.51))),0,191);
    var polar: bool = rigChanged();
    var stepXZ: f32 = max(0.00001,length(dir.xz));
    var slice: i32 = 0;
    if (polar) {
        cell = clamp(i32(floor(96.0+azimuth(dir.xz)*(192.0/6.28318530718))),0,191);
    }
    if (lower==2.93 && dir.y>= -1.0 && dir.y<0.312) { slice = min(32,1+i32(floor((dir.y+1.0)/0.041))); }
    var bounce: i32 = -1;
    if (lower!=2.93 && dir.y>=0.0 && dir.y<1.344 && eye.y>= -10.0 && eye.y<4.0) {
        bounce = min(27,i32(floor(2.0*(eye.y+10.0))));
    }
    if (polar) {
        bounce = -1;
        slice = 0;
        var m: f32 = dir.y/stepXZ;
        if (eye.y==station().y && m>= -1.0 && m<0.312) { slice = min(32,1+i32(floor((m+1.0)/0.041))); }
    }
    var hit: vec4f = under;
    var stretch: f32 = dot(dir,dir);
    for (var group: i32 = 0; group<6; group++) {
        if (!polar && (group>=3 || (group>0 && hit.w<15.0))) { break; }
        if (!polar && group>1 && hit.w<45.0) { break; }
        if (!polar && dir.y>0.0 && group>0 && eye.y+dir.y*15.0>9.0) { break; }
        var words: vec4f = textureLoad(grovesTex,vec2i(cell,group%3+3*slice+183*(group/3)),0);
        if (dot(words,vec4f(1.0))<0.5) { continue; }
        var mask: vec4f = vec4f(1048575.0);
        if (bounce>=0) { mask = textureLoad(grovesTex,vec2i(min(191,i32(dir.y/0.007)),99+group+3*bounce),0); }
        for (var lane: i32 = 0; lane<4; lane++) {
            var bits: u32 = u32(words[lane]) & u32(mask[lane]);
            for (var j: i32 = 0; j<20; j++) {
                if (bits==0u) { break; }
                var k: i32 = 80*group+20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var a: vec4f = textureLoad(orchardTex,vec2i(k,0),0);
                k = k%240;
                var q: vec3f = eye-a.xyz;
                var h: f32 = a.w;
                if (polar) {
                    var distXZ: f32 = length(q.xz);
                    var closest: f32 = -dot(q.xz,dir.xz)/stepXZ;
                    var reach: f32 = 0.591*h;
                    var mid: f32 = 0.341*h;
                    var height: f32 = 0.571*h;
                    if (k<20) {
                        reach = 0.633*h;
                        mid = 0.671*h;
                        height = 0.677*h+0.139;
                    }
                    if (abs((q.y-mid)*stepXZ+dir.y*closest)>height*stepXZ+reach*abs(dir.y)) { continue; }
                    if (distXZ-h>hit.w*stepXZ || distXZ+h<lower*stepXZ) { continue; }
                    if (abs(q.x*dir.z-q.z*dir.x)>0.68*h*stepXZ) { continue; }
                } else if (a.z-h>hit.w || a.z+h<lower) { continue; }
                var center: vec2f = q.xy+dir.xy*a.z;
                if (k<20) {
                    if (!polar && abs(center.x)>0.633*h*length(dir.xz)) { continue; }
                    if (!polar && abs(center.y-0.641*h)>0.717*h+0.139+0.511*h*abs(dir.y)) { continue; }
                    hit = palm(eye,dir,a,k,lower,hit);
                    continue;
                }
                if (!polar && abs(center.x)>0.591*h*length(dir.xz)) { continue; }
                if (!polar && abs(center.y-0.341*h)>0.571*h+0.591*h*abs(dir.y)) { continue; }
                var id: f32 = f32(k);
                for (var lobe: i32 = 0; lobe<5; lobe++) {
                    if (group%3>0 && lobe>=3) { break; }
                    var s: f32 = f32(lobe);
                    var theta: f32 = id*2.171+s*2.3999;
                    var reach: f32 = 0.261*min(1.0,s);
                    var root: vec3f = vec3f(cos(theta)*reach,0.554-0.131*s,sin(theta)*reach);
                    var w: f32 = (0.311-0.021*s)*(0.811+0.317*hashCell(vec2i(vec2f(id,s))));
                    var delta: vec3f = q-h*root;
                    var t: f32 = -dot(delta,dir)/stretch;
                    var dist: f32 = h*w;
                    var mid: vec3f = (delta+t*dir)/dist;
                    var r2: f32 = dot(mid,mid);
                    if (r2>=1.0) { continue; }
                    var offset: f32 = sqrt(max(0.0,(1.0-r2)/stretch));
                    var depth: f32 = t-dist*offset;
                    if (depth<=lower || depth>=hit.w) { continue; }
                    var n: vec3f = mid-dir*offset;
                    var uv: vec2f = n.xy/max(0.001,abs(n.x)+abs(n.y)+abs(n.z));
                    if (n.z>0.0) { uv = (vec2f(1.0)-abs(uv.yx))*(2.0*step(vec2f(0.0),uv)-vec2f(1.0)); }
                    uv += vec2f(0.0,id);
                    var tuft: f32 = noise2(uv*4.711);
                    var leaf: f32 = noise2(uv*18.71);
                    if (r2>0.792+0.761*tuft) { continue; }
                    var tips: f32 = 0.0;
                    if (group%3==0) {
                        tips = 0.551*leafCut(uv*7.81)+0.449*leafCut(turn(uv,0.731)*12.731);
                        leaf = 0.391*leaf+tips*(0.391+0.761*tuft);
                    }
                    if (r2>0.091+0.761*tuft+0.491*leaf) { continue; }
                    var sun: f32 = sat(dot(n,sunriseDir())+0.391*tuft);
                    var lit: f32 = (0.103+1.211*tuft+0.991*leaf)*(1.0-0.137*s);
                    var c: vec3f = mix(vec3f(0.0023,0.0061,0.003),vec3f(0.037,0.043,0.011),sat(n.y*0.73+0.371));
                    c += vec3f(0.117,0.101,0.027)*(sun*sun+0.37*tips*sat(n.y+0.17));
                    hit = vec4f(c*lit*(0.31+0.69*smoothstep(-0.151,0.71,(q.y+depth*dir.y)/h)),depth);
                }
            }
        }
    }
    return hit;
}
fn garden(eye: vec3f, dir: vec3f, lower: f32, upper: f32) -> vec4f {
    var hit: vec4f = vec4f(0.0,0.0,0.0,upper);
    if (rigChanged() || (lower<15.3 && upper>13.3 && abs(eye.x+dir.x*14.3-3.97)<1.21)) {
        hit = hut(eye,dir,lower,hit);
    }
    if (rigChanged() || (lower<73.0 && upper>5.3)) { hit = copse(eye,dir,lower,hit); }
    return hit;
}
// Direct and reflected foliage never need to be returned together.
// Positive depth means a foreground hit, negative a reflection.
fn draw(pixel: vec2f) -> vec4f {
    aperture = leaving();
    var eye: vec3f = station();
    var ray: vec3f = gaze(pixel/uniforms.resolution);
    var b: vec2f = section(ray).xy;
    var data: vec4f = textureLoad(sightTex,vec2i(pixel),0);
    var z: f32 = data.x;
    var ro: vec3f = eye;
    var dir: vec3f = section(ray);
    var nearZ: f32 = mix(2.93,0.00001,aperture);
    var endZ: f32 = z;
    for (var path: i32 = 0; path<2; path++) {
        var trees: vec4f = garden(ro,dir,nearZ,endZ);
        if (trees.w<endZ) { return vec4f(trees.rgb,trees.w*(1.0-2.0*f32(path))); }
        if (path>0 || data.y!=0.0 || z>=31.0*horizonScale(eye.y)) { break; }
        var p: vec3f = eye+dir*z;
        dir.y = reflectedGrade(p,b);
        ro.y = floor(p.y/terrace()+0.5)*terrace()-z*dir.y;
        nearZ = z+max(0.0017,z*0.00007);
        endZ = data.w;
        if (nearZ>=endZ) { break; }
    }
    return vec4f(0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
