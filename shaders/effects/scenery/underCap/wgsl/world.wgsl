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
@group(0) @binding(1) var tissueTex: texture_2d<f32>;
@group(0) @binding(2) var bedTex: texture_2d<f32>;
@group(0) @binding(3) var barkTex: texture_2d<f32>;
@group(0) @binding(4) var frameTex: texture_2d<f32>;
@group(0) @binding(5) var reliefTex: texture_2d<f32>;
@group(0) @binding(6) var linksTex: texture_2d<f32>;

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

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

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

fn azimuth(v: vec2f) -> f32 { return atan2(v.y,v.x+0.0000001); }
fn rise(r: f32, radius: f32, wave: f32) -> f32 {
    var s: f32 = sat((r-0.43)/(radius-0.43));
    return s*(0.19+0.81*s)*wave+0.091*bell((s-0.889)*11.1)-0.139*bell((s-1.017)*15.11);
}
fn folds(angle: f32, h: f32) -> vec4f {
    var q: vec2f = vec2f(fract(angle*0.15915494309)*1536.0-0.5,clamp(h*256.0-0.5,0.0,254.9));
    var f: vec2f = fract(q);
    var i: vec2i = vec2i(floor(q));
    var k: i32 = (i.x+1536)%1536;
    var j: i32 = (k+1)%1536;
    var a: vec4f = mix(textureLoad(tissueTex,vec2i(k,i.y),0),textureLoad(tissueTex,vec2i(j,i.y),0),f.x);
    var b: vec4f = mix(textureLoad(tissueTex,vec2i(k,i.y+1),0),textureLoad(tissueTex,vec2i(j,i.y+1),0),f.x);
    return mix(a,b,f.y);
}
fn relief(angle: f32, h: f32) -> vec3f {
    var q: vec2f = vec2f(fract(angle*0.15915494309)*1536.0+0.5,clamp(h*256.0-0.5,0.0,254.9));
    var f: vec2f = fract(q);
    var i: vec2i = vec2i(q);
    var a: vec4f = mix(textureLoad(reliefTex,i,0),textureLoad(reliefTex,i+vec2i(1,0),0),f.x);
    return vec3f(mix(a.x,a.y,f.y),a.z,a.w);
}
fn cluster(i: i32) -> vec4f {
    if (i == 0) { return vec4f(1.591,0.0,4.371,1.0); }
    if (i == 1) { return vec4f(-4.871,0.417,8.511,0.751); }
    if (i == 2) { return vec4f(-2.771,0.131,9.971,0.651); }
    if (i == 3) { return vec4f(-1.61,0.0,13.761,0.391); }
    if (i == 4) { return vec4f(1.91,0.0,16.671,0.681); }
    if (i == 5) { return vec4f(5.131,0.0,11.11,0.561); }
    if (i == 6) { return vec4f(-2.217,0.19,-5.301,1.119); }
    if (i == 7) { return vec4f(-6.29,0.359,-3.611,0.579); }
    if (i == 8) { return vec4f(4.891,0.381,-3.731,0.781); }
    if (i == 9) { return vec4f(-5.11,0.317,-10.27,0.731); }
    if (i == 10) { return vec4f(1.713,0.233,-9.571,0.89); }
    if (i == 11) { return vec4f(6.431,0.311,-8.917,0.571); }
    if (i == 12) { return vec4f(-2.631,0.297,-13.319,0.617); }
    return vec4f(3.811,0.383,-15.171,0.681);
}
fn curved(p: vec3f, id: f32, t: f32) -> vec3f {
    var u: f32 = smoothstep(0.0,2.53,p.y);
    var s: f32 = 1.0-2.0*step(0.5,id);
    var lean: f32 = u*(0.039*s+0.107*sin(t+id)+0.173*sin(2.117*p.y+id));
    lean += step(0.5,id)*0.417*sin(1.831*id)*u;
    return vec3f(p.x+lean,p.y,p.z-0.111*u*sin(t+id));
}
// A rounded flare meets a depressed centre and rolls into a thin lip.
// The rib relief follows the underside only.
fn cap(local: vec3f, id: f32, t: f32) -> vec4f {
    var p: vec3f = curved(local,id,t);
    var r: f32 = length(p.xz);
    var angle: f32 = azimuth(p.xz)+id*2.13;
    var a: f32 = sat(0.227*(p.y-0.191)+0.213*(r-0.301));
    var leaf: vec3f = relief(angle,a);
    var radius: f32 = leaf.z*(0.851+0.257*uniforms.spread);
    var wave: f32 = leaf.y*(0.47+0.81*uniforms.undulation)+0.151*cos(angle+1.13);
    var y: f32 = p.y-rise(r,radius,wave);
    var width: f32 = 0.441+0.217*sq(sat(1.19-y))+0.017*sin(6.0*angle+2.0*y);
    var span: f32 = radius-width;
    var h: f32 = 1.451;
    var radial: vec2f = vec2f(max(0.0,radius-r)/span,max(y-0.991,0.0)/h);
    var gills: f32 = min(span,h)*(1.0-length(radial))-leaf.x;
    var thin: f32 = 0.099+0.179*sq(sat((radius-r)/span));
    var skin: f32 = y-2.442-thin+0.681*bell(r*1.37);
    var brim: f32 = r-radius;
    var edge: f32 = max(skin,gills);
    var roundLip: f32 = length(max(vec2f(edge,brim)+vec2f(0.031),vec2f(0.0)))-0.031;
    var d: f32 = max(edge,brim);
    if (d > -0.031) { d = max(d,roundLip); }
    return vec4f(d,a,angle,brim);
}
fn traceCap(eye: vec3f, ray: vec3f, limit: f32, t: f32) -> vec3f {
    var hit: vec3f = vec3f(limit,-1.0,0.0);
    var motion: f32 = sporeView();
    for (var i: i32 = 0; i < 14; i++) {
        if (i==6 && motion<=0.0) { break; }
        var seed: vec4f = cluster(i);
        var origin: vec3f = (eye-seed.xyz)/seed.w;
        var high: f32 = min(hit.x/seed.w,22.0/seed.w);
        var low: f32 = 0.071;
        if (motion>0.0) {
            low = mix(low,0.0011,motion);
            high = min(hit.x/seed.w,(22.0+8.0*motion)/seed.w);
        }
        if (abs(ray.y)>0.00001) {
            var top: f32 = (3.971-origin.y)/ray.y;
            var foot: f32 = (-0.671-origin.y)/ray.y;
            low = max(low,min(top,foot));
            high = min(high,max(top,foot));
        }
        if (motion>0.0 && (high<low || (abs(ray.y)<=0.00001 && (origin.y< -0.672 || origin.y>3.972)))) { continue; }
        var b: f32 = dot(origin.xz,ray.xz);
        var a: f32 = max(0.000001,dot(ray.xz,ray.xz));
        if (motion>0.0 && a<=0.000001) { a = max(0.0000000001,dot(ray.xz,ray.xz)); }
        var c: f32 = dot(origin.xz,origin.xz)-sq(0.347+2.837*(0.851+0.257*uniforms.spread)+0.417*step(0.5,f32(i)));
        var disc: f32 = b*b-a*c;
        if (disc < 0.0) { continue; }
        var d: f32 = max(low,(-b-sqrt(disc))/a);
        high = min(high,(-b+sqrt(disc))/a);
        var pre: f32 = d;
        var side: f32 = 1.0;
        for (var j: i32 = 0; j < 96; j++) {
            if (d > high) { break; }
            var p: vec3f = origin+d*ray;
            var h: f32 = cap(p,f32(i),t).x;
            // The eye can cross both the stem and the rolled brim. Look
            // for the outgoing surface when the near point lies inside.
            if (motion>0.0 && j==0 && h<0.0 && d==low) { side = -1.0; }
            h *= side;
            if (h < 0.0011+0.00033*d) {
                for (var k: i32 = 0; k < 5; k++) {
                    var mid: f32 = 0.5*(d+pre);
                    if (cap(origin+mid*ray,f32(i),t).x*side < 0.0011+0.00033*mid) { d = mid; } else { pre = mid; }
                }
                hit = vec3f(d*seed.w,f32(i),h);
                break;
            }
            pre = d;
            var advance: f32 = mix(0.281,0.561,smoothstep(0.047,0.191,h));
            if (motion>0.0 && p.y>1.31) { advance *= 1.0-0.31*motion; }
            d += max(h*advance,0.0021+0.00051*d);
        }
        // Grazing the rolled brim can exhaust the march while the ray
        // still lies inside. Bracket its exit against the outer bound.
        if (side<0.0 && hit.y!=f32(i) && high>pre && cap(origin+high*ray,f32(i),t).x>=0.0) {
            var endT: f32 = high;
            for (var j: i32 = 0; j < 13; j++) {
                var mid: f32 = 0.5*(endT+pre);
                if (cap(origin+mid*ray,f32(i),t).x<0.0) { pre = mid; } else { endT = mid; }
            }
            hit = vec3f(pre*seed.w,f32(i),0.0);
        }
    }
    return hit;
}
fn mainSun() -> vec3f { return normalize(vec3f(-0.617,0.641,0.997)); }
fn flesh(p: vec3f, ray: vec3f, id: f32, t: f32) -> vec3f {
    var local: vec3f = curved(p,id,t);
    var e: f32 = 0.0117+0.00171*min(id,5.0);
    var dx: vec3f = vec3f(e,0.0,0.0);
    var h: vec4f = cap(p,id,t);
    var n: vec3f = vec3f(cap(p+dx,id,t).x,cap(p+dx.yxy,id,t).x,cap(p+dx.yyx,id,t).x)-vec3f(h.x);
    var opposite: vec3f = vec3f(cap(p-dx,id,t).x,cap(p-dx.yxy,id,t).x,cap(p-dx.yyx,id,t).x);
    n = normalize(n+vec3f(h.x)-opposite+vec3f(0.000001));
    if (sporeView()>0.0 && dot(n,ray)>0.0 && h.x<0.0) { n = -n; }
    var rad: f32 = length(local.xz);
    var angle: f32 = h.z;
    var along: f32 = local.y*0.41+rad;
    var veinUV: vec2f = vec2f(local.x+0.417*local.z,local.z-0.197*local.x);
    var pigment: f32 = fbm(veinUV*2.51+vec2f(0.17*local.y));
    var paper: f32 = noise2(veinUV*31.71+vec2f(local.y*7.11));
    var micro: f32 = noise2(veinUV*113.0+vec2f(local.y*61.1));
    var pore: f32 = smoothstep(0.917,0.999,micro+0.171*(paper-0.5));
    var lit: f32 = sat(dot(n,mainSun()));
    var grazing: f32 = pow(1.0-sat(abs(dot(n,ray))),3.0);
    var radial: vec2f = local.xz/max(rad,0.00001);
    var source: f32 = sat(dot(radial,normalize(mainSun().xz)));
    var fleck: f32 = noise2(37.11*radial+vec2f(2.17*along));
    var strand: f32 = sq(sq(sat(0.5+0.5*sin(113.0*angle+1.11*along+4.11*fleck))));
    var gill: f32 = sat(folds(angle,h.y).y+0.17*(paper-0.5));
    var reach: f32 = smoothstep(0.371,0.937,h.y);
    var thin: f32 = smoothstep(0.41,1.31,rad);
    var rim: f32 = bell(h.w*8.17);
    var depth: f32 = 0.073+0.211*sq(sat(-h.w/max(rad-h.w-0.441,0.1)));
    depth += 0.319*gill+0.017*(paper-0.5)+0.031*(pigment-0.5);
    var path: f32 = depth/max(0.35,0.81-0.31*abs(dot(n,mainSun())));
    var veilLight: f32 = exp(-3.117*path);
    var sunlight: f32 = 0.171+0.67*source+0.291*sq(fleck)+0.213*lit;
    var parallel: f32 = sq(dot(normalize(ray.xz+vec2f(0.0001)),radial));
    var breast: f32 = bell((rad-1.091)*2.89);
    var rib: f32 = (1.0-0.539*gill)*(1.0-0.081*strand);
    sunlight += (0.511*breast+0.791*rim)*(0.317+0.81*parallel);
    sunlight *= 1.217-0.711*grazing;
    var wing: f32 = smoothstep(1.191,2.19,rad);
    var aurora: f32 = wing*(0.61+0.691*source);
    sunlight += 0.731*aurora;
    var transmitted: f32 = uniforms.transmission*(0.173+0.891*reach)*sunlight*veilLight*max(0.0,rib);
    var honey: vec3f = mix(vec3f(3.711,0.317,0.029),vec3f(4.971,1.113,0.119),sat(pigment+0.431*rim));
    honey *= vec3f(1.0,0.731+0.19*wing,0.731);
    var scatter: vec3f = honey*transmitted*(1.373+0.411*rim);
    scatter += vec3f(1.71,1.731,0.417)*sq(transmitted)*0.711;
    var material: vec3f = mix(vec3f(0.291,0.093,0.039),vec3f(1.071,0.491,0.211),pigment);
    var root: f32 = smoothstep(0.431,1.031,local.y+0.241*(paper-0.5));
    var bounce: vec3f = mix(vec3f(0.311,0.391,0.241),vec3f(0.311,0.337,0.771),sat(0.731+n.y));
    var vellum: vec3f = mix(vec3f(0.917,0.317,0.073),vec3f(1.417,0.617,0.211),pigment);
    var stalk: vec3f = 1.37*vellum*(0.231+0.271*root+0.417*lit+0.513*source);
    var c: vec3f = mix(stalk,material*(bounce+vec3f(0.371,0.177,0.071)*lit)*(0.49+0.37*grazing),smoothstep(0.271,0.6,h.y));
    c *= (1.0-0.131*strand)*(0.917+0.131*fleck);
    c += scatter*(0.411+0.67*thin);
    c += vec3f(1.091,0.331,0.037)*(0.33+0.671*root)*sq(source)*(0.211+grazing)*uniforms.transmission;
    c += vec3f(1.411,0.441,0.073)*rim*sat(0.91-0.711*lit)*(0.191+source);
    c += vec3f(0.917,0.271,0.011)*aurora*(0.617+0.291*pigment)*uniforms.transmission;
    var fineVein: f32 = bell((fract(along*13.7+0.491*fleck+0.117*strand)-0.5)*8.711);
    c = mix(c,vec3f(1.411,0.431,0.071)*(0.7+0.417*pigment),0.247*wing*source);
    c *= 1.0-0.139*wing*fineVein;
    var edge: f32 = exp(-sq((gill-0.371)*5.11));
    c *= 1.0-0.317*edge*reach;
    c += vec3f(0.917,0.271,0.017)*reach*sq(gill)*(0.731+0.61*lit)*(1.0-0.311*wing);
    var seed: f32 = noise2(veinUV*59.11+vec2f(local.y*31.17));
    var soil: f32 = smoothstep(0.841,0.949,seed+0.131*(paper-0.5));
    c *= (0.911+0.171*micro)*(1.0-0.191*pore)*(1.0-(0.931-0.867*root)*soil);
    var farEdge: f32 = smoothstep(-0.13,0.231,dot(radial,ray.xz));
    c *= 1.0-reach*(0.377*(1.0-wing)+0.531*wing*farEdge);
    var roll: f32 = smoothstep(-0.163,-0.021,h.w+0.061*(paper-0.5))*smoothstep(-0.071,0.337,dot(n.xz,radial)+n.y);
    var wax: vec3f = vec3f(1.517,0.613,0.271)*(0.217+0.67*paper+0.291*micro+0.431*lit);
    wax += vec3f(1.417,1.31,1.147)*grazing*(0.57+micro);
    wax += vec3f(4.91,3.91,2.79)*smoothstep(0.716,0.853,micro)*sq(seed)*uniforms.dew;
    c = mix(c,wax,roll);
    var reflected: vec3f = reflect(ray,n);
    c += vec3f(0.211,0.131,0.111)*pow(sat(dot(reflected,mainSun())),33.71)*(0.471+seed)*uniforms.dew;
    return c;
}

fn bedPile(pixel: vec2f) -> vec4f {
    var i: vec2i = vec2i(floor(pixel))+vec2i(128,768);
    var w: vec2f = fract(pixel);
    var a: vec4f = mix(textureLoad(bedTex,i,0),textureLoad(bedTex,i+vec2i(1,0),0),w.x);
    var b: vec4f = mix(textureLoad(bedTex,i+vec2i(0,1),0),textureLoad(bedTex,i+vec2i(1,1),0),w.x);
    return mix(a,b,w.y);
}
fn humus(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(p.x/0.0167+447.5,(p.y+1.07)/0.0247-0.5);
    var old: vec2f = clamp(q,vec2f(0.0),vec2f(894.99,718.99));
    var live: f32 = sporeView();
    if (live<=0.0 || (q.x==old.x && q.y==old.y)) { return bedPile(old); }
    var side: f32 = max(0.0,abs(q.x-447.5)-447.5);
    var front: f32 = max(0.0,q.y-719.0);
    var rear: f32 = max(0.0,-512.0-q.y);
    var sx: f32 = 2.0*side/(1.0+sqrt(1.0+0.548*side));
    var sz: f32 = 2.0*front/(1.0+sqrt(1.0+2.308*front))-2.0*rear/(1.0+sqrt(1.0+0.076*rear));
    var pixel: vec2f = clamp(q,vec2f(0.0,-512.0),vec2f(895.0,719.0))+vec2f(sign(q.x-447.5)*sx,sz);
    var bank: vec4f = bedPile(clamp(pixel,vec2f(-128.0,-768.0),vec2f(1022.99,766.99)));
    if (live>=1.0) { return bank; }
    return mix(bedPile(old),bank,live);
}
fn waterDepth(eye: vec3f, ray: vec3f, level: f32) -> f32 {
    var water: f32 = (eye.y-level)/max(0.00001,-ray.y);
    if (eye.z+water*ray.z>=mix(16.47,51.0,sporeView())) { return 53.0; }
    return water;
}
fn traceBed(eye: vec3f, ray: vec3f) -> f32 {
    var live: f32 = sporeView();
    var top: f32 = mix(1.471,1.71,live);
    if (ray.y>mix(0.491,1.01,live) || (ray.y>=0.0 && eye.y>top)) { return 47.0; }
    var d: f32 = mix(0.17,0.009,live);
    if (eye.y>top) { d = max(d,(eye.y-top)/max(0.00001,-ray.y)); }
    var pre: f32 = d;
    var count: i32 = 83+i32(101.0*live);
    for (var i: i32 = 0; i < 184; i++) {
        if (i>=count || d>=40.0) { break; }
        var p: vec3f = eye+d*ray;
        if (p.z > mix(16.47,51.0,live) || p.y > top+0.00001*live) { break; }
        var h: f32 = p.y-humus(p.xz).x;
        if (h < 0.0) {
            for (var j: i32 = 0; j < 5; j++) {
                var mid: f32 = 0.5*(pre+d);
                var v: vec3f = eye+ray*mid;
                if (v.y > humus(v.xz).x) { pre = mid; } else { d = mid; }
            }
            return d;
        }
        pre = d;
        var pace: f32 = mix(0.016+0.0091*d,0.0087+0.0039*d+0.00121*d*d,live);
        d += clamp(mix(0.37,0.233,live)*h,min(0.671,pace),0.671);
    }
    return 47.0;
}

// A folded beech leaf is a section of a parabolic cylinder. Intersect
// both sides of its curl before cutting the serrations and side veins.
fn litter(eye: vec3f, ray: vec3f, src: vec4f) -> vec4f {
    var live: f32 = sporeView();
    if (ray.y>mix(0.117,1.01,live) || src.a<mix(0.711,0.009,live)) { return src; }
    var nearLeaf: vec4f = src;
    for (var j: i32 = 0; j < 20; j++) {
        if (j==5 && (live<=0.0 || (eye.z>=-1.13 && ray.z>=0.0))) { break; }
        var root: vec3f = vec3f(-1.297,0.541,2.117);
        var angle: f32 = -0.49;
        var reach: f32 = 0.691;
        var rise: f32 = -0.397;
        if (j==1) {
            root=vec3f(-0.827,0.191,2.319);
            angle=0.37;
            reach=0.489;
            rise=0.011;
        }
        if (j==2) {
            root=vec3f(-0.971,0.331,2.957);
            angle=-0.517;
            reach=0.497;
            rise=-0.251;
        }
        if (j==3) {
            root=vec3f(0.331,0.381,2.691);
            angle=-2.419;
            reach=0.433;
            rise=-0.277;
        }
        if (j==4) {
            root=vec3f(0.531,0.671,3.311);
            angle=2.79;
            reach=0.373;
            rise=-0.173;
        }
        if (j>=5) {
            var k: f32 = f32(j-5);
            var z: f32 = -1.73-0.917*k;
            var signX: f32 = 1.0-2.0*f32((j-5)%2);
            var x: f32 = -0.67+0.331*sin(z*1.471-2.311)+0.159*cos(z*3.319+0.197)+0.151*sin(z*0.473);
            x += signX*(0.53+0.177*sin(3.157*k));
            angle = 0.49+0.83*sin(3.91*k)+1.5707963*(1.0+signX);
            reach = 0.39+0.241*abs(cos(2.17*k));
            if (j>=16) {
                x = signX*(2.11+0.781*sin(k*2.91));
                z = -1.87-(k-11.0)*1.71;
                angle += 1.37;
            }
            var tip: vec2f = reach*vec2f(cos(angle),sin(angle));
            var delta: vec2f = vec2f(x,z)+0.5*tip-eye.xz;
            var lineT: f32 = clamp(dot(delta,ray.xz)/max(0.000001,dot(ray.xz,ray.xz)),0.0,nearLeaf.a);
            var errorXZ: vec2f = delta-lineT*ray.xz;
            if (dot(errorXZ,errorXZ)>0.31*reach*reach) { continue; }
            var water: f32 = 0.111+0.007*sin(2.0*phase());
            var stem: f32 = max(water,humus(vec2f(x,z)).x)-0.007;
            root = vec3f(x,stem,z);
            rise = max(water,humus(vec2f(x,z)+tip).x)-stem-0.003;
        }
        var axis: vec2f = vec2f(cos(angle),sin(angle));
        var side: vec2f = vec2f(-axis.y,axis.x);
        var origin: vec3f = eye-root;
        var u: f32 = dot(axis,origin.xz)/reach;
        var v: f32 = dot(axis,ray.xz)/reach;
        var slope: f32 = 0.471*sin(f32(j)*3.71+1.971);
        var arch: f32 = 0.311*reach;
        var a: f32 = arch*v*v;
        var b: f32 = ray.y-slope*dot(side,ray.xz)+(2.0*arch*u-rise-arch)*v;
        var c: f32 = origin.y-slope*dot(side,origin.xz)+u*(arch*u-rise-arch);
        var disc: f32 = b*b-4.0*a*c;
        if (disc<0.0) { continue; }
        var stable: f32 = -0.5*(b+(2.0*step(0.0,b)-1.0)*sqrt(disc));
        for (var k: i32 = 0; k < 2; k++) {
            var d: f32 = stable/max(0.0000001,a);
            if (k==0 && a<0.0000001 && live>0.0) { continue; }
            if (k==1) {
                if (abs(stable)<0.000001) { continue; }
                d=c/stable;
            }
            if (d<mix(0.111,0.009,live) || d>nearLeaf.a) { continue; }
            var x: f32 = u+v*d;
            if (x<0.0 || x>1.0) { continue; }
            var y: f32 = dot(side,origin.xz+d*ray.xz)/reach;
            var ribs: f32 = 13.0*x-17.11*abs(y)+0.071*sin(y*23.0);
            var tooth: f32 = abs(fract(ribs)-0.5);
            var w: f32 = (0.531+0.157*sin(11.71*x))*x*(1.0-x)+0.031*tooth;
            if (abs(y)>w) { continue; }
            var vein: f32 = bell((y-0.011*sin(5.0*x))*131.0);
            var cord: f32 = sq(1.0-smoothstep(0.031,0.171,tooth));
            var edge: f32 = bell((abs(y)-w)*187.0);
            var fleck: f32 = noise2(vec2f(x,y)*89.13);
            var fold: f32 = (rise+arch-2.0*arch*x)/reach;
            var pitch: vec2f = fold*axis+(slope+0.231*sin(ribs*6.2831)+0.271*y)*side;
            var n: vec3f = normalize(vec3f(-pitch.x,1.0,-pitch.y));
            var light: f32 = sat(dot(n,mainSun()));
            var spec: f32 = pow(sat(dot(reflect(ray,n),mainSun())),43.0);
            var color: vec3f = mix(vec3f(0.039,0.009,0.003),vec3f(0.913,0.317,0.091),fleck);
            color *= (0.617+light)*(1.0-0.311*cord);
            color += vec3f(1.491,0.611,0.113)*(0.511*vein+1.191*edge)*(0.411+light);
            color += vec3f(1.73,1.117,0.711)*spec*uniforms.dew;
            nearLeaf=vec4f(color,d);
        }
    }
    return nearLeaf;
}
fn streamWave(p: vec2f, t: f32) -> f32 {
    var flow: vec2f = turn(vec2f(0.139,0.037),t);
    var bend: f32 = noise2(11.13*p+flow);
    var q: vec2f = p*vec2f(23.11,27.11)+vec2f(2.71*bend+sin(t+p.x*17.0),2.17*cos(t)+1.79*bend);
    return 0.51*bend+0.279*noise2(q)+0.147*noise2(1.37*q+flow)+0.064*sin(47.11*p.y+3.0*t+4.17*bend);
}
fn trickle(p: vec3f, ray: vec3f, t: f32) -> vec3f {
    var q: vec2f = p.xz;
    var x: vec2f = vec2f(0.007,0.0);
    var h: f32 = streamWave(q,t);
    var n: vec3f = normalize(vec3f(h-streamWave(q+x,t),0.711,h-streamWave(q+x.yx,t)));
    var r: vec3f = reflect(ray,n);
    var live: f32 = sporeView();
    if (live>0.0) {
        var upRay: vec3f = normalize(vec3f(r.x,max(0.007,r.y),r.z));
        r = mix(r,upRay,live);
    }
    var sky: f32 = smoothstep(0.0,0.371,r.y);
    var c: vec3f = mix(vec3f(0.007,0.003,0.011),vec3f(0.041,0.019,0.079),sky);
    var sparkle: f32 = noise2(q*vec2f(15.7,69.1)+vec2f(h*0.71));
    var imagePos: vec2f = p.xz+r.xz*(2.331/max(0.031,r.y));
    var radial: f32 = length(imagePos-vec2f(1.591,4.371));
    var lantern: f32 = bell((radial-2.237)*2.171);
    var windowLight: f32 = bell((r.x+0.19)*7.311)*bell((r.y-0.63)*7.17);
    c += vec3f(1.391,0.331,0.019)*lantern*sat(0.317+0.91*h);
    c += vec3f(2.191,2.117,3.917)*windowLight;
    var clearing: f32 = bell((r.x+0.031)*11.091)*bell((r.y-0.471)*5.7);
    c += vec3f(0.591,0.511,1.071)*clearing*sat(0.37+0.831*sparkle);
    var light: f32 = pow(sat(dot(r,mainSun())),24.0);
    var bank: f32 = 1.0-smoothstep(0.051,0.219,humus(q+0.31*r.xz).x);
    c += vec3f(7.17,4.33,1.711)*light*(0.211+sq(sparkle));
    // A clear ripple carries the reflected gills across the whole channel.
    if (live>0.0 && r.y>0.13 && bank>0.017) {
        var bounce: vec3f = normalize(r);
        var echoHit: vec3f = traceCap(p,bounce,6.71,t);
        if (echoHit.y>=0.0) {
            var seed: vec4f = cluster(i32(echoHit.y));
            var local: vec3f = (p+bounce*echoHit.x-seed.xyz)/seed.w;
            var capLight: vec3f = flesh(local,bounce,echoHit.y,t);
            var weight: f32 = live*smoothstep(0.13,0.31,r.y)*(1.0-smoothstep(4.19,6.71,echoHit.x));
            c = mix(c,capLight*(0.73+0.39*h),weight*0.871);
        }
    }
    var froth: f32 = smoothstep(0.831,0.961,sparkle+0.319*(h-0.47));
    c += vec3f(1.47,1.231,0.811)*froth*sq(sat(r.y+0.311));
    var sink: f32 = sat((p.y-humus(q).x)*6.7);
    var bed: vec2f = q+refract(ray,n,0.749).xz*0.111*sink;
    var grit: f32 = noise2(bed*91.71);
    var chip: f32 = noise2(bed*25.17);
    var stones: vec3f = vec3f(0.057,0.019,0.009)*chip*(0.311+grit);
    var fresnel: f32 = 0.19+0.731*pow(1.0-sat(dot(-ray,n)),3.0);
    return mix(stones,c*(0.291+0.711*bank),fresnel);
}
fn moss(p: vec3f, ray: vec3f, t: f32) -> vec3f {
    var s: vec2f = p.xz;
    var f: vec4f = humus(s);
    var a: f32 = humus(s+vec2f(0.021,0.0)).x;
    var b: f32 = humus(s+vec2f(0.0,0.021)).x;
    var fuzz: f32 = fbm(s*59.13);
    var n: vec3f = normalize(vec3f(f.x-a,0.021,f.x-b));
    var light: f32 = sat(dot(n,mainSun()));
    var grit: f32 = noise2(s*191.0);
    var glint: f32 = pow(sat(dot(reflect(ray,n),mainSun())),37.0);
    var rim: f32 = pow(1.0-sat(dot(n,-ray)),2.1);
    var fringe: f32 = smoothstep(0.23,0.631,f.z+0.21*f.y+0.217*(fuzz-0.491));
    var green: vec3f = mix(vec3f(0.069,0.091,0.013),vec3f(0.391,0.519,0.037),sat(f.y*0.53+fringe*0.291+fuzz-0.47));
    var soil: f32 = smoothstep(0.151,0.811,f.w+0.391*(fuzz-0.5));
    var humic: vec3f = mix(vec3f(0.071,0.019,0.009),vec3f(0.517,0.139,0.033),sq(grit));
    green = mix(humic,green,soil);
    var shade: f32 = smoothstep(0.391,0.831,length(s-vec2f(1.591,4.371)));
    var live: f32 = sporeView();
    if (live>0.0 && s.y< -1.0) {
        for (var i: i32 = 6; i<14; i++) {
            var seed: vec4f = cluster(i);
            var delta: vec2f = s-seed.xz;
            var cover: f32 = smoothstep(0.12,0.87,dot(delta,delta)/sq(seed.w));
            shade *= mix(1.0,cover,live);
        }
    }
    var dapple: f32 = smoothstep(0.31,0.631,fbm(s*1.91+vec2f(0.111*sin(t))));
    var pool: f32 = bell(1.731*(s.x-0.71-0.191*s.y+0.59));
    var shadow: f32 = 0.211+0.79*smoothstep(0.11,0.613,fringe+0.317*(fuzz-0.51));
    var sun: f32 = shadow*(0.011+0.247*pool+0.371*dapple)*shade;
    var sky: vec3f = vec3f(0.131,0.127,0.217)*(0.611+fringe);
    var lit: vec3f = sky+vec3f(2.491,1.531,0.511)*sun*(0.091+light);
    var c: vec3f = green*lit*(0.311+0.879*grit)*(0.49+fuzz);
    var velvet: f32 = (0.111+0.891*fringe)*rim*sq(fuzz)*sat(0.317+0.891*light);
    c += vec3f(2.771,1.311,0.071)*sun*velvet;
    var sparks: f32 = glint*sq(grit)+rim*smoothstep(0.811,0.939,grit+0.191*(fuzz-0.5));
    c += vec3f(11.11,7.13,2.471)*sparks*uniforms.dew*sun;
    var front: f32 = 1.0-smoothstep(1.97,3.17,s.y);
    front *= 1.0-0.711*live*smoothstep(0.71,3.17,-s.y);
    var left: f32 = 1.0-smoothstep(-1.371,-0.37,s.x);
    var glintColor: vec3f = mix(vec3f(0.731,0.531,0.131),vec3f(1.071,0.431,0.137),left);
    c += glintColor*front*(0.041*fringe+0.371*velvet+2.17*sparks*uniforms.dew);
    return c*(1.0-front*(0.431-0.791*left));
}

fn stand(p: vec2f) -> vec4f {
    var q: vec2f = clamp(p*24.0+vec2f(479.5,210.5),vec2f(0.0),vec2f(958.999,638.999));
    var f: vec2f = fract(q);
    var i: vec2i = vec2i(q);
    var a: vec4f = mix(textureLoad(barkTex,i,0),textureLoad(barkTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(barkTex,i+vec2i(0,1),0),textureLoad(barkTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn sporeHash3(p: vec3i) -> f32 {
    var h: u32 = (u32(p.x) * 1597334677u) ^ (u32(p.y) * 3812015801u) ^ (u32(p.z) * 2798796415u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sporeNoise3(p: vec3f) -> f32 {
    var i: vec3f = floor(p);
    var f: vec3f = fract(p);
    f = f * f * (vec3f(3.0) - 2.0 * f);
    var n00: f32 = mix(sporeHash3(vec3i(i)), sporeHash3(vec3i(i + vec3f(1.0, 0.0, 0.0))), f.x);
    var n10: f32 = mix(sporeHash3(vec3i(i + vec3f(0.0, 1.0, 0.0))), sporeHash3(vec3i(i + vec3f(1.0, 1.0, 0.0))), f.x);
    var n01: f32 = mix(sporeHash3(vec3i(i + vec3f(0.0, 0.0, 1.0))), sporeHash3(vec3i(i + vec3f(1.0, 0.0, 1.0))), f.x);
    var n11: f32 = mix(sporeHash3(vec3i(i + vec3f(0.0, 1.0, 1.0))), sporeHash3(vec3i(i + vec3f(1.0, 1.0, 1.0))), f.x);
    return mix(mix(n00, n10, f.y), mix(n01, n11, f.y), f.z);
}

fn sporeFbm3(q: vec3f) -> f32 {
    var p: vec3f = q;
    var a: f32 = 0.52;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a * sporeNoise3(p);
        p = vec3f(
            1.62 * p.x - 1.18 * p.z,
            1.94 * p.y + 0.36 * p.x + 0.34 * p.z,
            1.18 * p.x + 1.62 * p.z
        ) + vec3f(5.31, 3.17, 7.13);
        a *= 0.5;
    }
    return v;
}

fn sporeCylDist(oc: vec2f, dirXZ: vec2f, rad: f32) -> f32 {
    var lenOc: f32 = length(oc);
    var safeOc: vec2f = select(oc, oc * (rad * 0.88 / max(lenOc, 0.0001)), lenOc > rad * 0.88);
    var b: f32 = dot(safeOc, dirXZ);
    var c2: f32 = dot(safeOc, safeOc) - rad * rad;
    return max(0.5, -b + sqrt(max(0.0, b * b - c2)));
}

fn sporeNearStand(eye: vec3f, ray: vec3f, t: f32, sunDir: vec3f) -> vec4f {
    var rh: f32 = length(ray.xz);
    var elevFade: f32 = 1.0 - smoothstep(0.46, 0.78, ray.y);
    var lowFade: f32 = smoothstep(-0.42, -0.06, ray.y);
    if (elevFade <= 0.001 || lowFade <= 0.001 || rh < 0.05) { return vec4f(0.0); }
    var center: vec2f = vec2f(0.0, 1.2);
    var rad: f32 = 17.8;
    var dirXZ: vec2f = ray.xz / rh;
    var distXZ: f32 = sporeCylDist(eye.xz - center, dirXZ, rad);
    var hitXZ: vec2f = (eye.xz - center) + dirXZ * distXZ;
    var py: f32 = eye.y + distXZ * (ray.y / rh);
    var ang: f32 = atan2(hitXZ.x, hitXZ.y);
    var count: f32 = 14.0;
    var arcW: f32 = 7.98862;
    var leanFrac: f32 = (-0.131 * py - 0.133 * sin(py * 0.67)) / (count * arcW);
    var uSlot: f32 = fract(ang * 0.15915494309 + leanFrac + 0.037) * count;
    var k: f32 = floor(uSlot);
    var seed: f32 = hashCell(vec2i(vec2f(k, 31.0)));
    var localU: f32 = (uSlot - k - 0.5) * arcW;
    var cellEnv: f32 = 1.0 - smoothstep(0.34 * arcW, 0.47 * arcW, abs(localU));
    if (cellEnv <= 0.001) { return vec4f(0.0); }
    var x: f32 = localU - (seed - 0.5) * 1.15;
    var barkP: vec2f = vec2f(x + k * 7.91, py);
    var grain: f32 = noise2(barkP * vec2f(6.31, 0.91));
    var bark: f32 = fbm(barkP * vec2f(14.17, 1.97) + vec2f(1.431 * grain, 0.0));
    var width: f32 = 0.56 + 0.48 * seed + 0.68 * bell(py * 0.37) - 0.015 * max(0.0, py);
    var trunk: f32 = abs(x) - width + 0.179 * (bark - 0.5);
    var side: f32 = 2.0 * step(0.0, x) - 1.0;
    var span: f32 = abs(x) - width + 0.27;
    var branchY: f32 = py - 3.73 * seed - 1.37 * side - 0.531 * span;
    var level: f32 = floor(branchY / 3.731);
    var brRand: f32 = hashCell(vec2i(vec2f(k + 0.3 * side, level)));
    var along: f32 = fract(branchY / 3.731) * 3.731 - 1.831 + 0.371 * sin(x * 2.1 + 31.1 * brRand) + 0.13 * grain;
    var reach: f32 = span / (1.37 + 1.65 * brRand);
    var wood: f32 = abs(along) - 0.159 * sat(1.0 - reach);
    var cover: f32 = smoothstep(1.1, 5.1, py);
    var leaf: f32 = sporeFbm3(vec3f(hitXZ * 0.19, py * 0.24) + vec3f(0.08 * sin(t + py * 0.3), 0.06 * cos(2.0 * t), 0.0));
    var tip: f32 = smoothstep(0.091, 0.911, reach);
    var needles: f32 = abs(along) + 0.531 * grain + 1.32 * leaf - 0.78 - tip * 0.84;
    var spray: f32 = (1.0 - smoothstep(0.74, 1.32, reach)) * cellEnv;
    var hard: f32 = (1.0 - smoothstep(-0.041, 0.041, trunk)) * cellEnv;
    var arm: f32 = (1.0 - smoothstep(-0.03, 0.03, wood)) * spray;
    var pad: f32 = (1.0 - smoothstep(-0.17, 0.19, needles)) * spray;
    var twigs: f32 = (1.0 - smoothstep(0.031, 0.113, abs(along))) * spray;
    pad = min(pad, max(twigs, 1.0 - smoothstep(0.13, 0.531, abs(along))));
    var floorFade: f32 = smoothstep(-2.4, -0.35, py);
    var coverage: f32 = max(hard, max(max(arm, twigs), pad) * cover) * elevFade * lowFade * floorFade;
    var tang: vec2f = normalize(vec2f(hitXZ.y, -hitXZ.x));
    var sunXZ: vec2f = normalize(sunDir.xz);
    var rimSide: f32 = clamp(dot(tang, sunXZ) * 1.45, -1.0, 1.0);
    var frontSun: f32 = sat(dot(-normalize(hitXZ), sunXZ) * 0.5 + 0.5);
    var rimLit: f32 = sat((rimSide * x) / max(0.17, width) + 1.17 * grain - 0.713);
    var pigment: vec3f = mix(vec3f(0.037, 0.027, 0.041), vec3f(0.147, 0.097, 0.127), bark);
    pigment += vec3f(0.491, 0.411, 0.131) * rimLit * sq(bark) * (0.65 + 0.55 * (1.0 - frontSun));
    pigment += vec3f(0.21, 0.155, 0.068) * frontSun * bark * (0.45 + 0.55 * grain);
    var foliage: vec3f = vec3f(0.039, 0.071, 0.009) * (0.471 + grain) + vec3f(0.048, 0.062, 0.012) * frontSun * grain;
    pigment = mix(pigment, foliage, pad * (1.0 - hard));
    return vec4f(pigment * coverage, coverage);
}

fn sporeCanopyDome(eye: vec3f, ray: vec3f, t: f32, sunDir: vec3f) -> vec4f {
    var upFade: f32 = smoothstep(0.14, 0.42, ray.y);
    if (upFade <= 0.001) { return vec4f(0.0); }
    var domeCol: vec3f = vec3f(0.0);
    var domeAlpha: f32 = 0.0;
    var center: vec3f = vec3f(0.0, 0.5, 2.0);
    var sunBack: f32 = pow(sat(dot(ray, sunDir) * 0.5 + 0.5), 2.5);
    var clearBias: f32 = 0.16 * smoothstep(0.45, 0.85, ray.z) * (1.0 - smoothstep(0.32, 0.68, ray.y));
    for (var i: i32 = 0; i < 2; i++) {
        var lid: f32 = f32(i);
        var rHoriz: f32 = mix(46.0, 34.0, lid);
        var rVert: f32 = mix(20.5, 13.8, lid);
        var invR: vec3f = vec3f(1.0 / rHoriz, 1.0 / rVert, 1.0 / rHoriz);
        var o: vec3f = (eye - center) * invR;
        var lenO: f32 = length(o);
        if (lenO > 0.85) { o *= 0.85 / lenO; }
        var dRay: vec3f = ray * invR;
        var a: f32 = dot(dRay, dRay);
        var b: f32 = dot(o, dRay);
        var c2: f32 = dot(o, o) - 1.0;
        var dHit: f32 = (-b + sqrt(max(0.0, b * b - a * c2))) / max(a, 0.00001);
        var hitP: vec3f = eye + dHit * ray;
        var sway: vec2f = vec2f(0.14 * sin(t + 0.17 * hitP.z + lid), 0.12 * cos(t + 0.19 * hitP.x - lid));
        var q: vec2f = hitP.xz + sway;
        var macroN: f32 = fbm(q * 0.085 + vec2f(3.1 * lid, 7.3 * lid));
        var boughWave: f32 = fbm(q * 0.16 + vec2f(11.3, 4.7) * lid);
        var limbRib: f32 = 1.0 - smoothstep(0.025, 0.095, abs(boughWave - 0.51));
        var twigWave: f32 = fbm(q * 0.42 + vec2f(2.7 * boughWave, -1.9 * boughWave));
        var twigMask: f32 = (1.0 - smoothstep(0.015, 0.055, abs(twigWave - 0.49))) * smoothstep(0.36, 0.64, macroN);
        var leafCluster: f32 = fbm(q * 0.34 + vec2f(0.85 * boughWave, -0.65 * boughWave));
        var fineLeaf: f32 = noise2(q * 1.85 + vec2f(1.4 * leafCluster, 0.25 * sin(t)));
        var foliageDens: f32 = macroN * 0.62 + leafCluster * 0.48 + (fineLeaf - 0.5) * 0.24 - clearBias;
        var leafAlpha: f32 = smoothstep(0.49, 0.72, foliageDens);
        var layerUp: f32 = smoothstep(0.14 + 0.08 * lid, 0.44 + 0.1 * lid, ray.y);
        var cov: f32 = max(leafAlpha, max(limbRib * 0.82, twigMask * 0.62)) * upFade * layerUp;
        var shadeLeaf: vec3f = mix(vec3f(0.036, 0.052, 0.028), vec3f(0.088, 0.128, 0.042), fineLeaf);
        var thinEdge: f32 = smoothstep(0.45, 0.56, foliageDens) * (1.0 - smoothstep(0.58, 0.74, foliageDens));
        var backlit: vec3f = vec3f(0.48, 0.42, 0.11) * thinEdge * (0.28 + 1.15 * sunBack);
        var boughCol: vec3f = mix(vec3f(0.034, 0.026, 0.044), vec3f(0.078, 0.062, 0.084), fineLeaf);
        var layerCol: vec3f = mix(shadeLeaf + backlit, boughCol, sat(limbRib * 0.9));
        var layerFog: f32 = mix(0.42, 0.18, lid);
        layerCol = mix(layerCol, vec3f(0.24, 0.175, 0.34), layerFog);
        var w: f32 = cov * (1.0 - domeAlpha);
        domeCol = domeCol * (1.0 - cov) + layerCol * cov;
        domeAlpha = domeAlpha + w;
    }
    return vec4f(domeCol, sat(domeAlpha));
}

fn canopyRest(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var q: vec2f = ray.xy/max(0.09,ray.z);
    var fog: f32 = fbm(q*4.17+vec2f(0.117*sin(t)));
    var crown: f32 = smoothstep(0.17,0.591,q.y);
    var leaf: f32 = fbm(q*31.1+vec2f(0.073*cos(t),0.071*sin(t)));
    var air: vec3f = mix(vec3f(0.21,0.147,0.311),vec3f(0.511,0.391,0.717),fog);
    var c: vec3f = air+vec3f(0.517,0.437,0.771)*crown*smoothstep(0.311,0.617,leaf);
    for (var i: i32 = 0; i < 4; i++) {
        var id: f32 = f32(i);
        var z: f32 = 47.31-7.311*id;
        var p: vec2f = eye.xy+(z-eye.z)*q;
        var u: f32 = p.x+(0.123*sin(id*11.37)-0.019)*p.y+7.131*id;
        var k: f32 = floor(u/5.071);
        var shift: f32 = hashCell(vec2i(vec2f(k,id)));
        var x: f32 = u-(k+0.331+0.29*shift)*5.071;
        x += 0.19*sin(0.471*p.y+id);
        var size: f32 = 0.311+0.611*shift+0.29*bell(p.y*0.391);
        var bark: f32 = noise2(vec2f(x*6.171,p.y*0.717));
        var mask: f32 = 1.0-smoothstep(size-0.11,size+0.111,abs(x)+0.271*(bark-0.49));
        var limb: f32 = 1.0-smoothstep(0.021,0.097,abs(fract(0.319*p.y-0.171*abs(x)+shift+0.071*bark)-0.5));
        var branch: f32 = smoothstep(1.17,11.13,p.y)*limb*sat(1.31-0.491*abs(x));
        var trunk: vec3f = mix(vec3f(0.051,0.037,0.081),vec3f(0.091,0.073,0.111),bark);
        c = mix(c,trunk,max(branch,mask)*(0.241+0.151*id));
    }
    var wood: vec4f = stand(eye.xy+(17.91-eye.z)*q);
    c = c*(1.0-wood.w)+wood.xyz+vec3f(0.041,0.023,0.069)*wood.w;
    var sun: f32 = length(ray-mainSun());
    c += vec3f(27.717,13.91,3.71)*bell(91.11*sun)*(1.0-0.671*wood.w);
    c += vec3f(2.031,0.831,0.291)*bell(sun*13.71);
    return c;
}

fn canopyWorld(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var sunDir: vec3f = mainSun();
    var sunDot: f32 = dot(ray, sunDir);
    var fog: f32 = sporeFbm3(ray * 3.7 + vec3f(0.117 * sin(t), 0.0, 0.091 * cos(t)));
    var crown: f32 = smoothstep(0.14, 0.64, ray.y);
    var leaf: f32 = sporeFbm3(ray * 15.5 + vec3f(0.073 * cos(t), 0.071 * sin(t), 0.053 * sin(t)));
    var air: vec3f = mix(vec3f(0.21, 0.147, 0.311), vec3f(0.511, 0.391, 0.717), fog);
    var antiDark: f32 = smoothstep(0.15, 0.95, -sunDot);
    air = mix(air, air * vec3f(0.76, 0.72, 0.86), 0.38 * antiDark);
    air += vec3f(0.21, 0.115, 0.065) * pow(sat(sunDot * 0.5 + 0.5), 4.0);
    var c: vec3f = air + vec3f(0.517, 0.437, 0.771) * crown * smoothstep(0.311, 0.617, leaf);
    var rh: f32 = length(ray.xz);
    var dirXZ: vec2f = select(vec2f(0.0, 1.0), ray.xz / rh, rh > 0.0001);
    var center: vec2f = vec2f(0.0, 2.0);
    var sunXZ: vec2f = normalize(sunDir.xz);
    var ringElev: f32 = 1.0 - smoothstep(0.52, 0.86, ray.y);
    var ringLow: f32 = smoothstep(-0.36, -0.02, ray.y);
    if (ringElev > 0.001 && ringLow > 0.001 && rh > 0.05) {
        for (var i: i32 = 0; i < 4; i++) {
            var id: f32 = f32(i);
            var rDist: f32 = 46.5 - 7.25 * id;
            var rCount: f32 = 56.0 - 8.0 * id;
            var rArc: f32 = 6.28318530718 * rDist / rCount;
            var distXZ: f32 = sporeCylDist(eye.xz - center, dirXZ, rDist);
            var hitXZ: vec2f = (eye.xz - center) + dirXZ * distXZ;
            var py: f32 = eye.y + distXZ * (ray.y / rh);
            var ang: f32 = atan2(hitXZ.x, hitXZ.y);
            var rLean: f32 = ((0.123 * sin(id * 11.37) - 0.019) * py + 7.131 * id) / (rCount * rArc);
            var rSlot: f32 = fract(ang * 0.15915494309 + rLean) * rCount;
            var rk: f32 = floor(rSlot);
            var rShift: f32 = hashCell(vec2i(vec2f(rk, id)));
            var rLocal: f32 = (rSlot - rk - 0.5) * rArc;
            var rEnv: f32 = 1.0 - smoothstep(0.35 * rArc, 0.48 * rArc, abs(rLocal));
            var rx: f32 = rLocal - (rShift - 0.5) * 1.45 + 0.19 * sin(0.471 * py + id);
            var rSize: f32 = (0.311 + 0.58 * rShift + 0.29 * bell(py * 0.391)) * (1.0 - 0.18 * smoothstep(2.0, 18.0, py));
            var rBark: f32 = noise2(vec2f(rx * 6.171 + rk * 5.37, py * 0.717));
            var rMask: f32 = (1.0 - smoothstep(rSize - 0.11, rSize + 0.111, abs(rx) + 0.271 * (rBark - 0.49))) * rEnv;
            var rLimb: f32 = 1.0 - smoothstep(0.021, 0.097, abs(fract(0.319 * py - 0.171 * abs(rx) + rShift + 0.071 * rBark) - 0.5));
            var rBranch: f32 = smoothstep(1.17, 11.13, py) * rLimb * sat(1.31 - 0.491 * abs(rx)) * rEnv;
            var rRim: f32 = sat(dot(-normalize(hitXZ), sunXZ) * 0.5 + 0.5);
            var rTrunk: vec3f = mix(vec3f(0.051, 0.037, 0.081), vec3f(0.091, 0.073, 0.111), rBark);
            rTrunk += vec3f(0.048, 0.032, 0.018) * rRim * rBark;
            var rFade: f32 = smoothstep(-2.4, 0.6, py) * ringElev * ringLow;
            c = mix(c, rTrunk, max(rBranch, rMask) * (0.241 + 0.151 * id) * rFade);
        }
    }
    var dStand: f32 = (17.91 - eye.z) / max(0.08, ray.z);
    var pStand: vec2f = eye.xy + dStand * ray.xy;
    var zFade: f32 = smoothstep(0.18, 0.45, ray.z) * (1.0 - smoothstep(13.5, 16.8, eye.z));
    var xFade: f32 = 1.0 - smoothstep(15.5, 19.6, abs(pStand.x));
    var yFade: f32 = smoothstep(-8.2, -5.5, pStand.y) * (1.0 - smoothstep(13.8, 17.4, pStand.y));
    var standWin: f32 = zFade * xFade * yFade;
    var nearWood: vec4f = vec4f(0.0);
    if (standWin > 0.001) { nearWood = stand(pStand); }
    var nearRing: vec4f = vec4f(0.0);
    if (standWin < 0.999) { nearRing = sporeNearStand(eye, ray, t, sunDir); }
    var wood: vec4f = mix(nearRing, nearWood, standWin);
    c = c * (1.0 - wood.w) + wood.xyz + vec3f(0.041, 0.023, 0.069) * wood.w;
    var roof: vec4f = sporeCanopyDome(eye, ray, t, sunDir);
    c = c * (1.0 - roof.w) + roof.xyz * roof.w;
    var horizonMist: f32 = bell(ray.y * 6.8) * 0.42;
    c = mix(c, vec3f(0.317, 0.211, 0.391), horizonMist);
    var belowMist: f32 = smoothstep(0.02, 0.32, -ray.y);
    c = mix(c, vec3f(0.132, 0.114, 0.168), belowMist * 0.82);
    var occlude: f32 = sat(max(wood.w, roof.w));
    var sunDist: f32 = length(ray - sunDir);
    c += vec3f(27.717, 13.91, 3.71) * bell(91.11 * sunDist) * (1.0 - 0.671 * occlude);
    c += vec3f(2.031, 0.831, 0.291) * bell(sunDist * 13.71) * (1.0 - 0.32 * roof.w);
    return c;
}

fn canopy(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var view: f32 = sporeView();
    if (view <= 0.0) { return canopyRest(eye, ray, t); }
    if (view >= 1.0) { return canopyWorld(eye, ray, t); }
    return mix(canopyRest(eye, ray, t), canopyWorld(eye, ray, t), view);
}

fn shafts(uv: vec2f, depth: f32) -> f32 {
    var p: vec2f = clamp(uv*vec2f(448.0,288.0)-vec2f(0.5),vec2f(0.0),vec2f(446.999,286.999));
    var i: vec2i = vec2i(p);
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(frameTex,i,0),textureLoad(frameTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(frameTex,i+vec2i(0,1),0),textureLoad(frameTex,i+vec2i(1,1),0),f.x);
    var w: vec4f = mix(a,b,f.y);
    var v: vec4f = clamp(vec4f(depth/5.355)-vec4f(0.0,1.0,2.0,3.0),vec4f(0.0),vec4f(1.0));
    return dot(v,w-vec4f(0.0,w.x,w.y,w.z));
}
// Minimize the distance to a bowed thread in the plane normal to the
// sight line. Each segment seeds the continuous quadratic, even edge-on.
fn silk(q: vec3f, axis: vec3f, sag: f32, ray: vec3f, limit: f32, id: f32, t: f32) -> f32 {
    var curve: vec3f = vec3f(0.0,4.0*sag,0.0);
    var tangent: vec3f = axis-curve;
    var a: vec3f = q-ray*dot(q,ray);
    var b: vec3f = tangent-ray*dot(tangent,ray);
    var c: vec3f = curve-ray*dot(curve,ray);
    var best: f32 = 1000.0;
    var u: f32 = 0.0;
    var start: vec3f = a;
    for (var k: i32 = 1; k<=4; k++) {
        var f: f32 = f32(k)*0.25;
        var stop: vec3f = a+f*(b+f*c);
        var dir: vec3f = stop-start;
        var j: f32 = sat(-dot(start,dir)/max(dot(dir,dir),0.00000001));
        var delta: vec3f = start+j*dir;
        var r: f32 = dot(delta,delta);
        if (r<best) { best = r; u = f+0.25*(j-1.0); }
        start = stop;
    }
    var aa: f32 = 0.491/max(uniforms.resolution.y,171.0);
    if (best>sq(0.041+4.0*aa*(length(q)+3.0))) { return 0.0; }
    for (var k: i32 = 0; k<3; k++) {
        var dir: vec3f = b+2.0*u*c;
        var delta: vec3f = a+u*(b+u*c);
        u = sat(u-dot(delta,dir)/max(dot(dir,dir),0.0000001));
    }
    var d: f32 = dot(q+u*(tangent+u*curve),ray);
    if (d<=0.003 || d>limit) { return 0.0; }
    var wd: f32 = 0.00031+aa*d;
    var line: f32 = length(a+u*(b+u*c))/wd;
    if (line>3.71) { return 0.0; }
    var glitter: f32 = 0.491+2.79*pow(sat(0.5+0.5*sin(u*71.71+id+2.0*t)),11.0);
    return bell(line)*glitter*smoothstep(0.003,0.047,d);
}
fn webbing(eye: vec3f, ray: vec3f, src: vec4f, t: f32) -> vec4f {
    var motion: f32 = sporeView();
    var hidden: bool = ray.x < -0.389 || ray.x > 0.78 || ray.y > 0.479 || ray.y < -0.551 || src.a < 1.411;
    if (hidden && motion<=0.0) { return src; }
    var sum: vec3f = vec3f(0.0);
    var moved: vec3f = vec3f(0.0);
    for (var bed: i32 = 0; bed<3; bed++) {
        if (bed>0 && motion<=0.0) { break; }
        var capId: i32 = 0;
        if (bed==1) { capId = 6; }
        if (bed==2) { capId = 8; }
        var center: vec3f = cluster(capId).xyz+vec3f(0.0,1.171,0.0)-eye;
        var separation: vec3f = center-ray*clamp(dot(center,ray),0.0,src.a);
        if (dot(separation,separation)>12.25) { continue; }
        for (var nThread: i32 = 0; nThread<23; nThread++) {
            var i: i32 = bed*23+nThread;
            if (i>=64) { break; }
            var id: f32 = f32(i);
            var foot: vec4f = textureLoad(linksTex,vec2i(i,0),0);
            var endPoint: vec4f = textureLoad(linksTex,vec2i(i,1),0);
            var seed: f32 = foot.w;
            var stalk: vec3f = foot.xyz;
            var axis: vec3f = endPoint.xyz;
            if (motion>0.0) {
                var mid: vec3f = stalk-eye+axis*0.5;
                var delta: vec3f = mid-ray*clamp(dot(mid,ray),0.0,src.a);
                if (dot(delta,delta)<sq(0.5*length(axis)+endPoint.w+0.37)) {
                    var glint: f32 = silk(stalk-eye,axis,endPoint.w,ray,src.a,id,t);
                    moved += vec3f(1.531,0.957,0.417)*(1.0+0.719*step(0.671,seed))*glint*(0.217+0.911*seed);
                }
                if (bed>0 || hidden || motion>=1.0) { continue; }
            }
            var n: vec2f = vec2f(axis.z,-axis.x);
            var side: f32 = dot(ray.xz,n);
            if (abs(side) < 0.01) { continue; }
            var lengthZ: f32 = dot(stalk.xz-eye.xz,n)/side;
            if (lengthZ > src.a || lengthZ < 0.31) { continue; }
            var pos: vec3f = eye+ray*lengthZ-stalk;
            var s: f32 = dot(axis.xz,pos.xz)/max(0.001,dot(axis.xz,axis.xz));
            if (s < 0.0 || s > 1.0) { continue; }
            var droop: f32 = 4.0*s*(1.0-s)*endPoint.w;
            var line: f32 = abs(pos.y-s*axis.y+droop);
            var wd: f32 = 0.00031+0.491*lengthZ/max(uniforms.resolution.y,171.0);
            if (line>wd*3.71) { continue; }
            var glitter: f32 = 0.491+2.79*pow(sat(0.5+0.5*sin(s*71.71+id+2.0*t)),11.0);
            sum += vec3f(1.531,0.957,0.417)*(1.0+1.171*step(0.671,seed)*s)*bell(line/wd)*glitter*(0.217+0.911*seed);
        }
    }
    if (motion>0.0) { sum = mix(sum,moved,motion); }
    return vec4f(src.rgb+sum*uniforms.filaments,src.a);
}
// Bent blades and smaller paired shoots share one root. Measure the
// width at the local tilt and keep the tip narrower than its wet rim.
fn grass(eye: vec3f, ray: vec3f, src: vec4f, t: f32) -> vec4f {
    var motion: f32 = sporeView();
    if (ray.y>0.611 && motion<=0.0) { return src; }
    var lightSum: vec4f = vec4f(0.0);
    var through: vec2f = vec2f(1.0);
    // Visit both sets of rooted blades in increasing order of ray depth.
    var row: i32 = 0;
    var column: i32 = 0;
    var nextRow: i32 = 1;
    var nextColumn: i32 = 1;
    var zRay: f32 = max(0.011,ray.z);
    var xRay: f32 = 1.0;
    if (motion>0.0) {
        row = i32(floor((eye.z-1.531)/0.291));
        column = i32(floor(eye.x/0.641+10.5));
        if (ray.z<0.0) { nextRow = -1; row = min(row,24); } else { row = max(-49,row+1); }
        if (ray.x<0.0) { nextColumn = -1; } else { column++; }
        zRay = f32(nextRow)*max(0.000001,abs(ray.z));
        xRay = f32(nextColumn)*max(0.000001,abs(ray.x));
    }
    for (var i: i32 = 0; i<96; i++) {
        if (motion<=0.0 && i>=15) { break; }
        if (motion<=0.0) { row = i; }
        var id: f32 = f32(row);
        var z: f32 = 1.531+id*0.291;
        var d: f32 = (z-eye.z)/zRay;
        var index: i32 = row;
        var facing: f32 = abs(ray.z);
        var p: vec2f = eye.xy+ray.xy*d;
        var crossing: bool = false;
        if (motion>0.0) {
            if (row< -49 || row>24 || abs(ray.z)<0.000001) { d = 1000.0; }
            if (column>=0 && column<22 && abs(ray.x)>=0.000001) {
                var x: f32 = (f32(column)-10.5)*0.641;
                var sideD: f32 = (x-eye.x)/xRay;
                if (sideD<d) {
                    crossing = true;
                    d = sideD;
                    p = eye.zy+ray.zy*d;
                    z = x;
                    index = 74+column;
                    id = f32(index);
                    facing = abs(ray.x);
                    column += nextColumn;
                }
            }
            if (!crossing) {
                if (row<0) { index += 74; }
                row += nextRow;
            }
            if (d<=0.003) { continue; }
            if (p.y>2.121 && ray.y>=0.0) { break; }
        }
        if (d>=src.a) { break; }
        if (motion>0.0 && (p.y>2.121 || p.y<0.0)) { continue; }
        var fade: f32 = 1.0;
        if (motion>0.0) {
            fade = smoothstep(0.003,0.051,d)*smoothstep(0.011,0.13,facing)*(1.0-smoothstep(8.73,13.1,d));
            if (index>=15 || ray.y>0.611) { fade *= motion; }
            else { fade = mix(1.0,fade,motion); }
            if (fade<=0.0) { continue; }
        }
        var spacing: f32 = 0.361+0.037*sin(id*13.0);
        var cell: i32 = i32(floor(p.x/spacing))+32;
        if (cell<0 || cell>=64) { continue; }
        var root: vec4f = textureLoad(linksTex,vec2i(cell,2+index),0);
        var b: f32 = root.w;
        var v: f32 = (p.y-root.y)/max(root.z,0.00001);
        if (v<=0.0 || v>=1.0 || root.z<0.05) { continue; }
        var sway: f32 = 0.031*sin(2.0*t+1.371*root.x+z);
        var lean: f32 = 0.137*sin(f32(cell)*23.71+id);
        var u: f32 = p.x-root.x-sway*v;
        var offset: f32 = u-v*(0.311+0.617*v)*lean;
        var width: f32 = (0.0037+0.007*b)*(1.0-v*v);
        var blade: f32 = abs(offset)-width;
        var partner: f32 = u+v*(lean+0.033);
        var tip: f32 = sat(1.571*v);
        var lateral: f32 = abs(partner)-0.019*(0.713+0.417*b)*sqrt(tip*(1.0-tip));
        if (tip<1.0 && lateral<blade) {
            blade=lateral;
            offset=partner;
        }
        var aa: f32 = 0.00041+0.00083*d;
        var bead: f32 = length(vec2f(offset,(v-0.919)*root.z));
        var drop: f32 = 1.0-smoothstep(0.0047*b,0.003+0.011*b+aa,bead);
        var mask: f32 = max(drop,1.0-smoothstep(-aa,aa,blade));
        mask *= fade;
        if (mask<0.001) { continue; }
        var spine: f32 = bell(offset*491.0);
        var edge: f32 = bell((blade+0.0017)*317.0);
        var curl: f32 = sq(sat(0.53-offset*37.0));
        var soft: f32 = smoothstep(0.131,0.73,v);
        var green: vec3f = mix(vec3f(0.011,0.019,0.003),vec3f(0.171,0.211,0.017),soft*b);
        var lit: vec3f = green*(0.411+1.17*curl+0.371*spine)+vec3f(1.391,0.811,0.137)*edge*v*sq(b);
        var shine: f32 = bell((v-0.831+0.141*b)*83.1)*sq(b);
        lit += vec3f(1.37,1.071,0.611)*uniforms.dew*drop*(0.219+0.911*b);
        lit += vec3f(6.17,4.71,2.11)*shine*uniforms.dew;
        var alpha: vec2f = vec2f(mask,smoothstep(0.0,0.74,mask));
        var weight: vec2f = through*alpha;
        lightSum += vec4f(weight.x*lit,weight.y*d);
        through *= vec2f(1.0)-alpha;
        if (through.x<=0.0) { break; }
    }
    return lightSum+vec4f(src.rgb*through.x,src.a*through.y);
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var t: f32 = phase();
    var ground: f32 = traceBed(eye,ray);
    var level: f32 = 0.111+0.007*sin(2.0*t);
    var water: f32 = waterDepth(eye,ray,level);
    if (water>=40.0 && sporeView()>=1.0) { water=53.0; }

    ground = min(ground,water);
    var hit: vec3f = traceCap(eye,ray,ground,t);
    var p: vec3f = eye+ray*hit.x;
    var c: vec3f = vec3f(0.0);
    if (hit.y >= 0.0) {
        var seed: vec4f = cluster(i32(hit.y));
        c = flesh((p-seed.xyz)/seed.w,ray,hit.y,t);
    } else if (ground==water) { c=trickle(p,ray,t); }
    else if (ground < 40.0) { c = moss(p,ray,t); }
    else { c = canopy(eye,ray,t); }
    var fog: f32 = 1.0-exp(-0.0127*sq(max(0.0,hit.x-4.17))*uniforms.veil);
    if (hit.x < 40.0) { c = mix(c,vec3f(0.317,0.211,0.391),fog); }
    if (hit.x>27.0 && hit.x<40.0 && sporeView()>0.0) {
        c = mix(c,canopy(eye,ray,t),smoothstep(27.0,39.0,hit.x)*sporeView());
    }
    var r: f32 = length(ray-mainSun());
    var diff: vec2f = (ray-mainSun()).xy;
    var a: f32 = atan2(diff.y,diff.x+0.000001);
    var flare: f32 = pow(max(0.0,cos(11.0*a+0.73)),17.0)*bell(8.31*r);
    var scatter: f32 = shafts(uv,hit.x)*uniforms.veil;
    var beam: f32 = bell((diff.x+diff.y)*3.371);
    var pencil: f32 = bell((0.731*diff.x+diff.y)*9.17);
    // The backlit haze stays diffuse on the side away from the sun.
    var forwardLight: f32 = mix(1.0,smoothstep(-0.23,0.53,dot(ray,mainSun())),sporeView());
    beam *= forwardLight;
    pencil *= forwardLight;
    flare *= mix(1.0,smoothstep(0.13,2.1,hit.x),sporeView());
    c += vec3f(1.17,0.597,0.211)*flare;
    c += vec3f(1.411,0.611,0.317)*scatter*(0.047+0.59*beam+0.417*pencil+2.117*bell(6.711*r));
    return webbing(eye,ray,grass(eye,ray,litter(eye,ray,vec4f(c,hit.x)),t),t);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
