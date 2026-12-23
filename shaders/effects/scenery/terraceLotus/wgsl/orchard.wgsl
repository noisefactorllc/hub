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

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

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

fn bell(a: f32) -> f32 { return exp(-a*a); }
fn hills(q: vec2f) -> f32 {
    var a: f32 = noise2(q);
    var v: vec2f = vec2f(q.x*1.623+q.y*1.217,q.x*1.217-q.y*1.623);
    var b: f32 = noise2(v+vec2f(7.1,11.9));
    var c: f32 = noise2(q*4.139+vec2f(3.81,2.93));
    var d: f32 = noise2(v*4.133+vec2f(17.73,3.71));
    return 0.521*a+0.271*b+0.139*c+0.069*d;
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

// The foreground spur separates two tributaries. Farther upstream a
// second ridge catches the light across a shadowed bend of the gorge.
fn highland(p: vec2f) -> f32 {
    var x: f32 = p.x;
    var z: f32 = fold(p.y);
    var st: vec2f = p*vec2f(0.199,0.177);
    var slow: f32 = noise2(st*0.671+vec2f(-31.1,7.871))-0.5;
    var meander: f32 = noise2(st*1.3+vec2f(9.191,0.631))-0.5;
    var ox: f32 = x+0.411*slow+0.231*meander+0.171*sin(z*0.891+0.411*x);
    var oz: f32 = z-0.517*meander-0.251*sin(x*1.27-z*0.361);
    var rise: f32 = smoothstep(3.7,15.1,z);
    var bend: f32 = (ox+5.81-0.061*oz-0.31*sin(z));
    var drawdown: f32 = 1.27*bell(bend/2.717)*rise;
    var contour: f32 = 5.13-0.163*oz+0.18*slow+0.081*meander+0.031*sin(oz*1.39+0.613*ox)+0.013*sin(2.61*ox-1.837*oz);
    var spur: f32 = 1.91*bell((ox-4.311-0.143*oz-0.47*sin(0.481*oz))/6.589)*bell((oz-15.31)/7.719);
    var west: f32 = 1.381*bell((ox+19.13-0.217*oz)/7.71)*bell((oz-17.27)/11.31);
    var field: f32 = contour+spur+west-drawdown-0.173;
    field -= 0.319*bell((ox+0.617*oz-7.11)/2.737)*bell((oz-11.17)/4.771);
    var delta: vec2f = vec2f(ox-4.11-0.221*(oz-14.3)+0.571*sin(oz*0.7),oz-14.3);
    var flank: f32 = 4.431-0.217*length(delta*vec2f(1.197,0.69))+0.161*delta.x;
    flank += 0.159*slow+0.087*meander+0.021*sin(oz*1.39+0.613*ox)+0.011*sin(2.61*ox-1.837*oz);
    flank -= 0.37*bell((ox-1.27+0.231*(oz-14.3))/2.619)*bell((oz-8.3)/3.43);
    field = mix(field,flank,smoothstep(-8.9,0.19,ox-0.317+0.127*oz)*(1.0-smoothstep(15.0,19.0,z)));
    var rest: f32 = 1.0-smoothstep(0.53,1.671,length((p-vec2f(3.97,14.3))*vec2f(0.931,1.11)));
    field = mix(min(field,4.329),4.351,rest);
    // Vary the cut spacing before quantisation. The derivative with
    // respect to elevation stays positive, preserving the uphill order.
    var stagger: f32 = 0.077*sin(field*7.793+0.311*ox-0.139*oz)+0.021*sin(field*11.33-0.391*ox);
    return field+0.173*orchard(p)+stagger*(1.0-rest)*smoothstep(0.0,0.173,4.351-field);
}
fn spread(p: vec2f) -> f32 {
    if (!rigChanged()) { return p.y; }
    return mix(p.y,length(p),aperture);
}
fn upland(p: vec2f) -> f32 {
    var z: f32 = spread(p);
    var x: f32 = p.x;
    var crest: f32 = 0.0;
    if (z>71.0) {
        var slope: f32 = abs(x/z+0.051);
        var peak: f32 = 0.027+0.139*smoothstep(0.11,1.09,slope);
        var fog: f32 = hills(p*0.013);
        crest = (peak+0.11*(fog-0.539)+0.031*(hills(p*0.047)-0.5))*z;
        if (z>=171.0) { return crest; }
    }
    var r: f32 = sin(z*0.069+1.911);
    var gorge: f32 = (x-0.227*z-5.117*r)/(12.11+z*0.271);
    var high: f32 = hills(p*vec2f(0.021,0.033));
    var shelf: f32 = -2.371+0.039*z+0.097*abs(x)-4.91*bell(gorge*1.419);
    shelf += 4.79*(high-0.53)+0.671*(noise2(p*0.151)-0.5)+0.091*(noise2(p*0.379)-0.5);
    shelf += 1.91*sin(z*0.153+0.081*x+high);
    shelf -= 1.937*bell((z-38.0)*0.091);
    var inner: f32 = 0.517-0.169*(z-25.0)-0.14*x;
    inner += (high-0.5)*2.17+0.49*(noise2(p*0.131)-0.5)+0.17*(noise2(p*0.331)-0.5);
    var join: f32 = smoothstep(-25.0,5.0,x+0.197*z-0.45*(z-29.0));
    shelf = mix(inner,shelf,max(join,smoothstep(39.0,51.0,z)));
    return mix(shelf,crest,smoothstep(71.0,171.0,z));
}
fn surface(p: vec2f) -> f32 {
    var rangeZ: f32 = spread(p);
    if (rangeZ<18.7) { return highland(p); }
    if (rangeZ>35.0) { return upland(p); }
    return mix(highland(p),upland(p),smoothstep(18.7,34.9,rangeZ));
}
// Plant on the world-space hillside, independent of the view and the
// sampling grid. The nearest palms share their roots with the low scrub.
fn draw(pixel: vec2f) -> vec4f {
    aperture = leaving();
    var i: i32 = i32(pixel.x)%240;
    if (pixel.x>=240.0 && !rigChanged()) { return vec4f(0.0); }
    var k: f32 = f32(i);
    var a: f32 = hashCell(vec2i(vec2f(k,31.7)));
    var b: f32 = hashCell(vec2i(vec2f(k,59.7)));
    var c: f32 = hashCell(vec2i(vec2f(k,93.1)));
    var x: f32 = -7.93+4.17*(a-0.5);
    var z: f32 = 9.271+4.11*(b-0.5)+0.971*(x+7.41);
    var h: f32 = 0.21+0.911*c*c;
    if (i==0) { x = -7.289; z = 9.086; h = 1.137; }
    if (i==1) { x = -7.203; z = 10.797; h = 0.897; }
    if (i==2) { x = -6.172; z = 11.019; h = 0.613; }
    if (i==3) { x = -8.082; z = 8.559; h = 1.539; }
    if (i==4) { x = -5.314; z = 16.324; h = 2.077; }
    if (i==5) { x = -4.149; z = 15.893; h = 1.753; }
    if (i==6) { x = 8.137; z = 13.617; h = 1.317; }
    if (i==7) { x = 9.717; z = 14.371; h = 1.793; }
    if (i>=8 && i<15) {
        x = -4.71+1.97*a;
        z = 16.19+2.19*b;
        h = 1.271+2.219*c;
    }
    if (i>=15 && i<20) {
        x = 9.871+1.31*a;
        z = 14.719+0.931*b;
        h = 1.49+1.91*c;
    }
    if (i>=44 && i<66) {
        x = -4.731+2.571*(a-0.5);
        z = 15.94+5.31*(b-0.5);
        h = 0.39+0.891*c;
    }
    if (i>=66 && i<80) {
        x = 9.671+3.931*(a-0.5);
        z = 14.73+2.73*(b-0.5);
        h = 0.281+1.071*c;
    }
    if (i>=80 && i<120) {
        z = 18.17+5.11*b;
        x = -23.1+45.31*a;
        h = 0.271+1.17*c;
    }
    if (i>=120 && i<160) {
        x = -34.73+51.73*a;
        z = 31.71+0.17*x+4.731*b;
        h = 0.371+1.79*c;
    }
    if (i>=160) {
        x = -63.71+128.31*a;
        z = 51.11+3.31*b+3.37*sin(0.371*x);
        h = 0.59+1.61*c;
    }
    if (pixel.x>=240.0) { z = -z; }
    var y: f32 = floor(surface(vec2f(x,z))/terrace())*terrace();
    return vec4f(x,y,z,h*(0.81+0.33*uniforms.foliage));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
