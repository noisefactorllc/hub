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
@group(0) @binding(2) var sightTex: texture_2d<f32>;
@group(0) @binding(3) var canopyTex: texture_2d<f32>;
@group(0) @binding(4) var riceTex: texture_2d<f32>;

@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;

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

fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn season() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(a: f32) -> f32 { return exp(-a*a); }
fn hills(q: vec2f) -> f32 {
    var a: f32 = noise2(q);
    var v: vec2f = vec2f(q.x*1.623+q.y*1.217,q.x*1.217-q.y*1.623);
    var b: f32 = noise2(v+vec2f(7.1,11.9));
    var c: f32 = noise2(q*4.139+vec2f(3.81,2.93));
    var d: f32 = noise2(v*4.133+vec2f(17.73,3.71));
    return 0.521*a+0.271*b+0.139*c+0.069*d;
}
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

// The original tangent grid opens into a ring. Its inverse uses
// the same angular scale, including during the first camera motion.
fn chart(blend: f32) -> vec2f {
    var k: f32 = mix(639.0*(1.497/638.0),0.001,blend);
    var span: f32 = mix(0.9825925533,3.141592654,blend);
    return vec2f(k,span/atan2(k,1.0));
}
fn terrace() -> f32 { return 0.147; }
fn fold(z: f32) -> f32 {
    if (z>=2.4) { return z; }
    var back: f32 = abs(z);
    if (back<2.4) { back = 1.2+back*back/4.8; }
    return mix(z,back,aperture);
}
fn orchard(p: vec2f) -> f32 {
    var bank: vec2f = vec2f(p.x,fold(p.y));
    var shoulder: f32 = length((bank-vec2f(-8.189,9.359))*vec2f(0.269,0.371));
    var divide: f32 = length((bank-vec2f(-4.511,15.931))*vec2f(0.531,0.401));
    var ridge: f32 = length((bank-vec2f(10.119,14.171))*vec2f(0.351,0.459));
    var c: f32 = min(shoulder,min(divide,ridge));
    var forest: f32 = abs(bank.y-53.27-3.37*sin(0.371*p.x))*0.379;
    forest = min(forest,abs(bank.y-34.11-0.17*p.x)*0.419);
    var v: f32 = noise2(p*1.81)-0.5;
    return 1.0-smoothstep(0.911,1.037,min(c,forest)+0.219*v);
}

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

fn reflectedGrade(p: vec3f, bearing: vec2f) -> f32 {
    var wind: vec2f = vec2f(cos(season()),sin(season()));
    var grad: f32 = noise2(p.xz*vec2f(11.71,39.331)-wind*0.271)-0.5;
    var rip: f32 = (0.013+0.023*uniforms.ripples)/(1.0+mix(p.z,length(p.xz-station().xz),aperture)*0.081);
    return max(0.0001,-bearing.y+rip*grad);
}
fn morning(ray: vec3f) -> vec3f {
    var sun: vec3f = sunriseDir();
    var t: f32 = season();
    var y: f32 = max(0.0,ray.y);
    var v: f32 = sat(dot(ray,sun));
    var heat: f32 = 0.47+0.71*uniforms.sunrise;
    var rose: vec3f = mix(vec3f(0.319,0.311,0.313),vec3f(0.939,0.371,0.139)*heat,pow(v,13.0));
    var sky: vec3f = mix(rose,vec3f(0.139,0.137,0.251),smoothstep(0.053,0.489,y));
    var p: vec2f = ray.xz/(0.117+y);
    p += vec2f(0.113*sin(t),0.189*cos(t));
    var a: f32 = hills(p*vec2f(0.913,1.791));
    var b: f32 = hills(p*vec2f(3.37,5.631)+0.537*vec2f(a));
    var cover: f32 = smoothstep(0.497,0.623,a*0.693+b*0.307+0.091*(uniforms.clouds-0.6))*smoothstep(0.033,0.213,y);
    var vapor: vec3f = mix(vec3f(0.061,0.041,0.071),vec3f(0.493,0.211,0.139),pow(v,11.0));
    sky = mix(sky,vapor*(1.53-b),cover*0.811);
    sky += vec3f(0.583,0.341,0.169)*pow(v,97.0)*(1.0-cover*0.81);
    sky += vec3f(9.71,4.31,1.31)*exp(-max(0.0,1.0-v)*37391.0);
    return sky;
}
fn tint(c: vec3f, ray: vec3f, z: f32) -> vec3f {
    var v: f32 = sat(dot(ray,sunriseDir()));
    var veil: f32 = 1.0-exp(-z*(0.00317+0.00467*uniforms.mist));
    var haze: vec3f = mix(vec3f(0.117,0.157,0.241),vec3f(0.273,0.173,0.171),pow(v,13.0));
    return mix(c,haze,veil)+vec3f(0.23,0.071,0.021)*pow(v,427.0)*veil;
}
// The humidity field moves in world space. Integrate up to the nearest
// solid, weighting the last slice by the length actually in view.
fn valley(color: vec3f, eye: vec3f, ray: vec3f, depth: f32) -> vec3f {
    if (depth<20.1 || ray.y>0.073 || ray.y< -0.391) { return color; }
    var bearing: vec2f = section(ray).xy;
    var column: f32 = columnOf(section(ray));
    var ix: i32 = i32(column);
    var path: f32 = 0.0;
    var light: f32 = 0.0;
    var t: f32 = season();
    var trans: f32 = 1.0;
    for (var j: i32 = 0; j<12; j++) {
        var row: i32 = 470+17*j;
        var a: vec4f = textureLoad(landTex,vec2i(ix,row),0);
        var b: vec4f = textureLoad(landTex,vec2i(ix+1,row),0);
        var h: vec4f = mix(a,b,fract(column));
        var z: f32 = h.y;
        var part: f32 = sat(0.5+(depth-z)/(0.123*z));
        if (part<=0.0) { break; }
        var p: vec2f = eye.xy+bearing*z;
        var g: f32 = p.x-0.117*z;
        var height: f32 = 3.613-0.067*z+0.049*abs(g)+0.431*sin(0.211*g-0.171*z);
        height += 1.713*(h.w-0.5);
        var thin: f32 = mix(0.141,0.939,h.w);
        var curl: vec2f = vec2f(p.x*0.917+0.571*sin(t),p.y*2.911+0.119*z+cos(t));
        if (abs(p.y-height)>thin*2.71+0.211) { continue; }
        var tuft: f32 = noise2(curl+vec2f(h.w*2.31));
        var dy: f32 = (p.y-height+0.411*(tuft-0.5))/thin;
        var amount: f32 = bell(dy)*part*smoothstep(0.417,0.741,h.w+0.31*(tuft-0.5));
        var ground: f32 = smoothstep(-0.139,1.19,p.y-h.x*terrace());
        var ribbon: f32 = bell((p.x+8.31+0.107*z)/7.17)+0.81*bell((p.x-0.431*z)/7.31);
        amount *= (0.037+1.11*ribbon)*(0.771+0.21*sin(0.311*z+0.571*g));
        var absorb: f32 = amount*(0.063+0.511*uniforms.mist)*ground;
        path += trans*absorb;
        light += trans*absorb*sat(0.571+0.271*dy+0.511*(tuft-0.5));
        trans *= 1.0-absorb;
    }
    var forward: f32 = pow(sat(dot(ray,sunriseDir())),19.0);
    var scatter: vec3f = mix(vec3f(0.17,0.167,0.207),vec3f(0.581,0.331,0.209),forward);
    return color*trans+scatter*(0.63*path+light);
}
// Follow the dominant axis of the furrows. Each seed stays in
// the same world cell when the square of near plants moves.
fn bladeRow(col: vec3f, eye: vec3f, dir: vec3f, hit: vec4f, alongX: bool) -> vec3f {
    var axis: f32 = dir.z;
    var stepSize: f32 = 0.063;
    var origin: f32 = 3.81;
    var offset: f32 = eye.z;
    if (alongX) { axis = dir.x; stepSize = 0.061; origin = 0.0305; offset = eye.x; }
    if (abs(axis)<0.00001 || hit.x>=14.97 || dir.y> -0.117) { return col; }
    var first: f32 = (offset+axis*hit.x-origin)/stepSize;
    var way: i32 = 1;
    if (axis<0.0) { way = -1; }
    var endRow: i32 = i32(floor(first*f32(way)))*way;
    var lod: f32 = 1.0-smoothstep(8.31,14.97,hit.x);
    var shift: vec2f = floor((eye.xz-vec2f(0.0,3.81))/vec2f(0.061,0.063))-vec2f(0.0,256.0);
    var outColor: vec3f = col;
    for (var j: i32 = -2; j<6; j++) {
        if (j<0 && hit.y>0.5) { continue; }
        var row: f32 = f32(endRow-j*way);
        var d: f32 = (origin+stepSize*row-offset)/axis;
        if (d<=0.0001) { continue; }
        var p: vec3f = eye+dir*d;
        var slot: f32 = (p.x-0.013*sin(row*31.713))/0.061+256.0;
        var key: vec2f = vec2f(floor(slot),row);
        if (alongX) {
            slot = (p.z-3.81)/0.063+0.5;
            key = vec2f(row+256.0,floor(slot));
        }
        var cell: vec2f = key-shift;
        if (min(cell.x,cell.y)<0.0 || max(cell.x,cell.y)>=512.0) { continue; }
        var stalk: vec4f = textureLoad(riceTex,vec2i(cell),0);
        if (stalk.y<0.001) { continue; }
        var y: f32 = p.y-stalk.x;
        var opacity: f32 = 1.0;
        if (j<0) { y = 2.0*hit.w*terrace()-p.y-stalk.x; opacity = 0.287; }
        var u: f32 = y/stalk.y;
        if (u<0.0 || u>=1.0) { continue; }
        var side: f32 = min(0.019,stalk.y*0.411)*u*(1.59-0.59*u);
        var bend: f32 = (fract(slot)-0.5)*0.061-stalk.z*u*u;
        var gap: f32 = min(abs(bend),abs(abs(bend)-side));
        var foot: f32 = max(0.001,mix(d,length(p-eye),aperture)*rigFov()/uniforms.resolution.y);
        var radius: f32 = (0.0051+0.0041*stalk.w)*(1.0-u);
        var alpha: f32 = sat((radius-gap)/foot+0.5)*sat(2.0*radius/foot);
        alpha *= smoothstep(0.0,0.931,stalk.y/foot)*lod*opacity;
        if (key.y<0.0) { alpha *= aperture; }
        alpha *= 1.0-smoothstep(4.51,5.99,(first-row)*f32(way));
        var leaf: vec3f = mix(vec3f(0.009,0.013,0.003),vec3f(0.279,0.233,0.071),u*stalk.w);
        outColor = mix(outColor,leaf,alpha);
    }
    return outColor;
}
fn sedges(col: vec3f, eye: vec3f, dir: vec2f, hit: vec4f) -> vec3f {
    var outColor: vec3f = col;
    if (hit.x>=14.97 || dir.y> -0.117) { return col; }
    var first: f32 = (hit.x-3.81)/0.063;
    var endRow: i32 = i32(floor(first));
    var lod: f32 = 1.0-smoothstep(8.31,14.97,hit.x);
    for (var j: i32 = -2; j<6; j++) {
        var row: i32 = endRow-j;
        if (row<0 || row>=192 || (j<0 && hit.y>0.5)) { continue; }
        var z: f32 = 3.81+0.063*f32(row);
        var p: vec2f = eye.xy+z*dir;
        var slot: f32 = (p.x-0.013*sin(f32(row)*31.713))/0.061+256.0;
        var ix: i32 = i32(floor(slot));
        if (ix<0 || ix>=512) { continue; }
        var stalk: vec4f = textureLoad(riceTex,vec2i(ix,row),0);
        if (stalk.y<0.001) { continue; }
        var y: f32 = p.y-stalk.x;
        var opacity: f32 = 1.0;
        if (j<0) {
            y = 2.0*hit.w*terrace()-p.y-stalk.x;
            opacity = 0.287;
        }
        var u: f32 = y/stalk.y;
        if (u<0.0 || u>=1.0) { continue; }
        var s: f32 = (fract(slot)-0.5)*0.061-stalk.z*u*u;
        var side: f32 = min(0.019,stalk.y*0.411)*u*(1.59-0.59*u);
        var d: f32 = min(abs(s),abs(abs(s)-side));
        var foot: f32 = max(0.001,z/uniforms.resolution.y);
        var r: f32 = (0.0051+0.0041*stalk.w)*(1.0-u);
        var alpha: f32 = sat((r-d)/foot+0.5)*sat(2.0*r/foot);
        alpha *= smoothstep(0.0,0.931,stalk.y/foot)*lod*opacity;
        alpha *= 1.0-smoothstep(4.51,5.99,first-f32(row));
        var leaf: vec3f = mix(vec3f(0.009,0.013,0.003),vec3f(0.279,0.233,0.071),u*stalk.w);
        outColor = mix(outColor,leaf,alpha);
    }
    return outColor;
}
fn paddies(eye: vec3f, ray: vec3f, bearing: vec2f, hit: vec4f, across: f32, tree: vec4f) -> vec3f {
    var dir: vec3f = section(ray);
    var p: vec3f = eye+dir*hit.x;
    var sun: vec3f = sunriseDir();
    var z: f32 = hit.x;
    var rough: f32 = hills(p.xz*vec2f(6.731,5.17));
    var foot: f32 = z/max(1.0,-ray.y*uniforms.resolution.y);
    var blade: f32 = mix(noise2(p.xz*61.97+p.y*vec2f(33.21,77.1)),0.5,smoothstep(0.011,0.071,foot));
    rough = mix(rough,0.5,smoothstep(0.07,0.41,foot));
    var green: f32 = sat(0.19+0.93*rough+0.731*(blade-0.5));
    var moss: vec3f = mix(vec3f(0.007,0.006,0.003),vec3f(0.089,0.081,0.031),green)*(0.551+0.801*uniforms.foliage);
    if (hit.y>1.5) { moss *= vec3f(0.611,0.431,0.461); }
    moss *= 0.469+0.831*blade;
    moss += vec3f(0.009,0.006,0.006);
    var land: f32 = smoothstep(0.21,0.671,orchard(p.xz)+0.53*(blade-0.5));
    var knoll: f32 = length((p.xz-vec2f(3.97,14.3))*vec2f(0.87,1.19));
    var damp: f32 = noise2(p.xz*vec2f(3.31,4.17)+vec2f(p.y*19.0));
    if (hit.y>1.5) {
        var rim: f32 = smoothstep(0.81,1.19,p.y/terrace()-hit.w+0.437*damp);
        moss *= (0.63+0.791*damp);
        moss += vec3f(0.037,0.051,0.011)*rim;
    }
    var color: vec3f = moss;
    if (hit.y<0.5 && z<31.0*horizonScale(eye.y) && land<0.997) {
        var t: f32 = season();
        var wind: vec2f = vec2f(cos(t),sin(t));
        var wave: f32 = noise2(p.xz*7.713+wind*0.49)-0.5;
        var up: f32 = reflectedGrade(p,bearing);
        var rip: f32 = (0.013+0.023*uniforms.ripples)/(1.0+z*0.081);
        var refl: vec3f = normalize(vec3f(dir.x+rip*wave,up,dir.z));
        var env: vec3f = vec3f(0.0);
        if (across<387.0) {
            var range: f32 = across-z;
            env = mix(vec3f(0.041,0.031,0.023),tint(vec3f(0.021,0.017,0.019),refl,range),smoothstep(0.0,3.1,range));
        }
        if (tree.w<0.0) {
            env = tint(tree.rgb,refl,max(0.0,-tree.w-z));
        } else if (across>=387.0) {
            env = morning(refl);
        }
        var f: f32 = 0.447+0.517*pow(sat(1.0+ray.y),3.17);
        var rim: f32 = 0.761+0.239*smoothstep(0.0,0.071,hit.z);
        var silt: vec3f = vec3f(0.041,0.021,0.019)*(0.49+rough);
        var water: vec3f = mix(silt,env,f)*(0.753+0.33*uniforms.shimmer);
        water = mix(water,vec3f(0.051,0.057,0.061),0.033);
        water += vec3f(0.007,0.006,0.004)*(0.73+0.5*rough);
        water *= mix(vec3f(1.051,1.0,0.971),vec3f(1.079,1.0,0.881),sat(-ray.y));
        var forward: f32 = pow(sat(dot(refl,sun)),13.0);
        var sunpath: f32 = bell((bearing.x+0.23)*3.71)*smoothstep(0.0,0.4,dir.z);
        water += vec3f(0.497,0.289,0.109)*forward+vec3f(0.239,0.127,0.067)*sunpath*smoothstep(6.9,14.3,z);
        var d: f32 = hit.w;
        var line: f32 = p.x+0.631*p.z+0.211*sin(1.317*p.z)+hashCell(vec2i(vec2f(d,71.1)))*3.81;
        var div: f32 = abs(fract(line*0.219)-0.5)*4.566;
        var split: f32 = (1.0-smoothstep(0.039,0.039+0.91*foot,div))*step(0.17,hashCell(vec2i(vec2f(d,47.1))))*(1.0-smoothstep(16.7,23.0,z));
        color = mix(moss*0.59,water,rim*(1.0-split));
    }
    if (z>17.0) {
        var v: f32 = hills(p.xz*vec2f(0.307,0.291));
        var c: f32 = hills(p.xz*0.091);
        var plants: vec3f = mix(vec3f(0.007,0.013,0.009),vec3f(0.061,0.039,0.023),v);
        var column: f32 = min(1278.99,columnOf(dir));
        var i: i32 = i32(column);
        var row: f32 = log2(z/2.93)*96.0;
        var j: i32 = min(i32(row),767)+192;
        var a: vec4f = profile(i,fract(column),j,spacing(column));
        var b: vec4f = profile(i,fract(column),j+1,spacing(column));
        var slope: f32 = terrace()*(b.x-a.x)/(b.y-a.y);
        var descent: f32 = max(0.001,-bearing.y);
        var share: f32 = descent/(descent+max(0.0,slope));
        var track: f32 = pow(sat(dot(vec3f(ray.x,-ray.y,ray.z),sun)),27.0);
        // The local slope projects each level onto a fraction of a
        // pixel in the distance. Average over its projected width.
        var slopeX: f32 = mix(a.z,b.z,fract(row))*terrace();
        var divisor: f32 = max(0.041,descent+slope);
        var projected: f32 = z/(uniforms.resolution.y*terrace())*length(vec2f(slopeX*descent,slope))/divisor;
        var value: f32 = mix(a.x,b.x,fract(row));
        var phase: f32 = value+(p.y/terrace()-value)*slope/divisor;
        var ratio: f32 = 0.51*share;
        var thin: f32 = max(0.09,projected*0.67);
        var wavelet: f32 = abs(fract(phase-0.259)-0.5);
        var strip: f32 = 1.0-smoothstep(0.5*ratio-thin,0.5*ratio+thin,wavelet);
        strip = mix(strip,ratio,smoothstep(0.123,0.511,projected));
        var gleam: f32 = 0.011+(0.091+0.067*v+0.157*track)*strip;
        var avg: vec3f = plants+vec3f(1.0,0.641,0.41)*gleam;
        var rangeDepth: f32 = z/horizonScale(eye.y);
        var distant: f32 = max(smoothstep(0.13,0.46,projected),smoothstep(19.0,31.0,rangeDepth));
        color = mix(color,avg,distant);
        color = mix(color,plants,smoothstep(19.0,37.0,rangeDepth)*smoothstep(0.539,0.697,c));
        color = mix(color,plants,smoothstep(55.0,109.0,rangeDepth));
    }
    var scrub: vec3f = mix(vec3f(0.004,0.009,0.003),vec3f(0.061,0.057,0.013),rough*blade*2.0);
    if (hit.y>1.5) {
        var soil: f32 = noise2(vec2f(p.x*21.71+p.z*31.71,p.y*63.1));
        scrub = mix(scrub,vec3f(0.069,0.049,0.023)*(0.231+0.721*soil),0.79);
    }
    var lineZ: f32 = fold(p.z);
    var track: f32 = p.x+7.49-0.53*(lineZ-9.1)+0.351*sin(lineZ*1.97);
    var path: f32 = (1.0-smoothstep(0.097,0.179,abs(track)+0.047*blade))*(1.0-smoothstep(11.37,12.3,z));
    scrub = mix(scrub,vec3f(0.099,0.063,0.031)*(0.571+0.819*rough),path);
    color = mix(color,scrub,land*(0.911+0.089*rough)*(1.0-0.63*smoothstep(24.1,39.7,z)));
    color *= 0.491+0.509*smoothstep(0.31,0.79,knoll);
    if (rigChanged()) {
        var steep: f32 = abs(dir.x)/max(0.0001,length(dir.xz));
        var acrossRows: f32 = smoothstep(0.64,0.79,steep)*aperture;
        var cover: vec3f = color;
        if (acrossRows<1.0) { cover = bladeRow(color,eye,dir,hit,false); }
        if (acrossRows>0.0) { cover = mix(cover,bladeRow(color,eye,dir,hit,true),acrossRows); }
        return tint(cover,ray,z);
    }
    return tint(sedges(color,eye,bearing,hit),ray,z);
}

fn draw(uv: vec2f) -> vec4f {
    aperture = leaving();
    var eye: vec3f = station();
    var ray: vec3f = gaze(uv);
    var bearing: vec2f = section(ray).xy;
    var data: vec4f = textureLoad(sightTex,vec2i(uv*vec2f(textureDimensions(sightTex,0))),0);
    var hit: vec4f = vec4f(data.xyz,data.z);
    if (data.y==0.0) { hit.w = floor((eye.y+bearing.y*hit.x)/terrace()+0.5); }
    var trees: vec4f = textureLoad(canopyTex,vec2i(uv*vec2f(textureDimensions(canopyTex,0))),0);
    if (trees.w>0.0) { return vec4f(valley(tint(trees.rgb,ray,trees.w),eye,ray,trees.w),1.0); }
    if (hit.y<0.0) { return vec4f(morning(ray),1.0); }
    return vec4f(valley(paddies(eye,ray,bearing,hit,data.w,trees),eye,ray,hit.x),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
