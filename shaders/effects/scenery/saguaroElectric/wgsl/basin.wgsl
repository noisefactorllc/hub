// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunset: f32,
    lightning: f32,
    rain: f32,
    spines: f32,
    wind: f32,
    blossoms: f32,
    petals: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;
@group(0) @binding(2) var peakTex: texture_2d<f32>;
@group(0) @binding(3) var ledgeTex: texture_2d<f32>;
@group(0) @binding(4) var squallTex: texture_2d<f32>;
@group(0) @binding(5) var forksTex: texture_2d<f32>;

@group(0) @binding(6) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(7) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
var<private> moved: bool;
var<private> viewShift: f32;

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

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// The four corners of a cell at once. Direct3D copies this into every
// place that calls it.
fn hashCorners(x: vec2i, y: vec2i) -> vec4f {
    var h: vec4u = (vec4u(x.xyxy)*1597334677u) ^ (vec4u(y.xxyy)*3812015801u);
    h = (h ^ (h >> vec4u(16u)))*2246822519u;
    h = (h ^ (h >> vec4u(13u)))*3266489917u;
    return vec4f(h ^ (h >> vec4u(16u))) * 2.32830643654e-10;
}
fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    var v: vec4f = hashCorners(vec2i(vec2f(i.x,i.x+1.0)),vec2i(vec2f(i.y,i.y+1.0)));
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn flash() -> f32 {
    var t: f32 = tau();
    var a: f32 = pow(sat(0.5+0.5*cos(t)),41.0);
    var b: f32 = pow(sat(0.5+0.5*cos(t-2.74)),74.0);
    var c: f32 = pow(sat(0.5+0.5*cos(t-4.22)),35.0);
    return (a+0.83*b+0.51*c)*uniforms.lightning;
}
fn camera() -> vec3f {
    var t: f32 = tau();
    var x: f32 = 1.61*(uniforms.travel-0.5)+0.067*sin(2.0*t);
    var z: f32 = 1.88*(uniforms.approach-0.5)+0.118*cos(3.0*t);
    return vec3f(x,0.653+1.52*uniforms.altitude+0.027*sin(3.0*t),z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tau();
    var up: f32 = 1.0-smoothstep(0.56,1.43,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.23);
    p = turn(p,0.019*sin(2.0*t)-0.016*sin(t));
    var yz: vec2f = turn(vec2f(p.y,0.971-0.289*up),0.032+0.088*uniforms.altitude-0.014*cos(3.0*t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.19*(uniforms.travel-0.5)-0.026*sin(t)-0.102*up);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
// The camera can orbit a point in the valley. Keep the authored
// lens tilt and the roll of the rising shot in film space.
fn heading() -> vec3f {
    var angle: f32 = 0.19*(uniforms.travel-0.5)-0.026*sin(tau());
    return vec3f(-sin(angle),0.0,cos(angle));
}
fn steer(ray: vec3f) -> vec3f {
    var h: vec3f = heading();
    return rigDirection(ray,vec3f(h.z,0.0,-h.x),vec3f(0.0,1.0,0.0),h);
}
fn station() -> vec3f {
    var h: vec3f = heading();
    return rigOrigin(camera(),vec3f(h.z,0.0,-h.x),vec3f(0.0,1.0,0.0),h,5.0);
}
// Widen the far end of the fan for panoramic lenses.
fn fanSlope() -> f32 {
    return 0.0042+0.00284*max(0.0,uniforms.resolution.x/uniforms.resolution.y*rigFov()-1.86);
}
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
// The bed is a logarithmic fan. Rotate its axes under the eye,
// but sample relief and moisture at their world positions.
fn terrainAxis() -> vec2f {
    var f: vec3f = steer(vec3f(0.0,0.0,1.0));
    var u: vec3f = steer(vec3f(0.0,1.0,0.0));
    var h: vec2f = f.xz-f.y*u.xz;
    if (dot(h,h)<0.000001) { return vec2f(0.0,1.0); }
    return normalize(h);
}
fn reach() -> f32 {
    return 1.0+max(station().y-4.0,0.0)*0.125;
}
fn fanCenter() -> vec2f {
    var down: f32 = -steer(vec3f(0.0,0.0,1.0)).y;
    var setback: f32 = smoothstep(0.46,0.92,down)*max(0.0,station().y)*1.22*rigFov()/reach();
    return camera().xz+vec2f(0.0,setback);
}
fn inFan(v: vec2f) -> vec2f {
    var h: vec2f = terrainAxis();
    return vec2f(dot(v,vec2f(h.y,-h.x)),dot(v,h));
}
fn fanPoint(p: vec2f) -> vec2f {
    return fanCenter()+inFan(p-station().xz)/reach();
}
fn worldPoint(q: vec2f) -> vec2f {
    var h: vec2f = terrainAxis();
    var v: vec2f = (q-fanCenter())*reach();
    return station().xz+v.x*vec2f(h.y,-h.x)+v.y*h;
}
fn valley(z: f32) -> f32 {
    var u: f32 = abs(z+1.4);
    if (u<1.0) { return 0.5*(u*u+1.0)-1.4; }
    return u-1.4;
}
fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    return steer(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)));
}

fn sun() -> vec3f { return normalize(vec3f(-0.263,0.052+0.061*uniforms.sunset,1.0)); }
fn forkX() -> f32 { return 0.335+0.077*sin(tau())+0.116*(cos(tau())-1.0); }

fn discharge(p: vec2f) -> vec3f {
    if (p.y < 0.0 || p.y > 0.606 || abs(p.x-forkX()) > 0.56) { return vec3f(0.0); }
    var flashA: f32 = flash();
    if (flashA < 0.0001) { return vec3f(0.0); }
    var v: f32 = p.y*1248.0;
    var row: i32 = i32(floor(v));
    var px: f32 = 0.41/min(uniforms.resolution.y,uniforms.resolution.x*1.23);
    var bolt: f32 = 0.0;
    for (var i: i32 = 0; i < 18; i++) {
        var a: vec4f = textureLoad(forksTex,vec2i(i,row),0);
        var b: vec4f = textureLoad(forksTex,vec2i(i,row+1),0);
        var k: vec4f = mix(a,b,fract(v));
        var gap: f32 = abs(p.x-k.x);
        var w: f32 = sqrt(1.0+sq((a.x-b.x)*1248.0));
        var d: f32 = gap/max(1.0,min(2.32,w));
        if (i == 0) {
            bolt += 4.01*bell(d/(0.000684+0.701*px))+0.778*bell(gap/0.0057)+0.226*bell(gap/0.026);
        } else {
            bolt += k.y*(0.369*bell(d/(0.00019+px*1.32))+0.067*bell(gap/0.0022));
            bolt += k.w*0.77*bell((p.x-k.z)/(0.00041+px*1.191));
        }
    }
    var fade: f32 = smoothstep(0.003,0.048,p.y)*(1.0-smoothstep(0.337,0.487,p.y));
    return vec3f(2.511,1.296,2.18)*flashA*fade*bolt;
}

fn thunder(p: vec2f, uv: vec2f) -> vec3f {
    var size: vec2i = vec2i(textureDimensions(squallTex,0));
    var q: vec2f = clamp(uv*vec2f(size)-vec2f(0.5),vec2f(0.0),vec2f(size)-vec2f(1.001));
    var g: vec2i = vec2i(q);
    var f: vec2f = fract(q);
    var a: vec4f = mix(textureLoad(squallTex,g,0),textureLoad(squallTex,g+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(squallTex,g+vec2i(0,1),0),textureLoad(squallTex,g+vec2i(1),0),f.x);
    var atmosphere: vec4f = mix(a,b,f.y);
    var edge: f32 = fbm(vec2f(42.31*p.x,77.1*p.y)+vec2f(0.47*cos(tau()),0.19*sin(tau())));
    var sky: vec3f = atmosphere.rgb*(0.43+1.14*edge);
    return sky+discharge(p)*(0.41+0.59*atmosphere.a);
}

fn bedSample(p: vec2f) -> vec4f {
    var g: vec2f = vec2f(319.5+p.x/(0.01572+fanSlope()*p.y),log2(max(0.001,0.5*(p.y+3.5)))*(0.69314718056/0.005936)-0.5);
    g = clamp(g,vec2f(0.0),vec2f(638.99,638.99));
    var a: vec2i = vec2i(floor(g));
    var f: vec2f = fract(g);
    var lo: vec4f = mix(textureLoad(bedTex,a,0),textureLoad(bedTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(bedTex,a+vec2i(0,1),0),textureLoad(bedTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}
fn silt(p: vec2f) -> vec4f {
    if (!moved) { return bedSample(p); }
    var q: vec2f = fanPoint(p);
    q.y = max(-1.5,q.y);
    var field: vec4f = bedSample(q);
    field.x *= reach();
    return field;
}

fn desertHaze(color: vec3f, d: f32) -> vec3f {
    var air: f32 = sat(1.0-exp(-0.00037*sq(max(0.0,d-5.08))));
    return mix(color,vec3f(0.167,0.064,0.133)*(0.84+0.33*flash()),air);
}

fn headlands(anchor: vec3f, ray: vec3f, t: f32, uv: vec2f, p: vec2f) -> vec3f {
    var result: vec3f = vec3f(0.0);
    var trans: f32 = 1.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i < 7; i++) {
        var j: f32 = f32(i);
        var f: f32 = j/6.0;
        if (p.y > 0.142) { break; }
        var z: f32 = 91.0+24.0*j+8.4*j*j;
        var q: vec2f = p+(anchor.xy-p*anchor.z)/z;
        var x: f32 = q.x+9.59*j;
        var line: f32 = -0.079+0.116*f+0.033*sq(sin(3.131*q.x+2.191*j));
        line -= 0.039*bell(3.4*(q.x+0.53-0.123*f));
        if (q.y > line+0.076) { continue; }
        var high: f32 = fbm(vec2f(x*13.77,j*9.711));
        line += 0.055*(high-0.537)+0.009*(noise2(vec2f(x*61.7,j))-0.587)+0.0041*(noise2(vec2f(x*203.4,j))-0.51);
        var dh: f32 = line-q.y;
        if (dh < -0.003) { continue; }
        var mist: f32 = fbm(vec2f(5.771*x+0.37*sin(t+1.711*j),33.1*q.y+0.17*high+0.13*sin(t+0.77*j+4.3*x)));
        var bend: f32 = fbm(vec2f(x+dh*1.526,q.y)*76.45);
        var veil: f32 = smoothstep(0.0,0.081,dh+0.056*(mist-0.54));
        var detail: f32 = smoothstep(0.53,0.931,bend-0.834*dh);
        var ridge: vec3f = mix(vec3f(0.026,0.019,0.041),vec3f(0.145,0.083,0.143),f);
        ridge += vec3f(0.382,0.084,0.023)*detail*bell(q.x*2.13)*high;
        ridge += veil*vec3f(0.436,0.37,0.526)*sq(mist)*(0.61+0.71*bend);
        ridge += vec3f(0.761,0.182,0.059)*f*f*bell((q.x+0.23)*4.791);
        ridge += vec3f(0.689,0.196,0.405)*flash()*bell((q.x-forkX())*4.2)*(f*f+0.3*veil)*mist;
        var cover: f32 = smoothstep(-0.0013,0.0013,dh);
        result += trans*cover*ridge;
        trans *= 1.0-cover;
        if (trans == 0.0) { return result; }
    }
    return result+trans*thunder(p,uv);
}
fn horizon(eye: vec3f, ray: vec3f, t: f32, uv: vec2f) -> vec3f {
    var anchor: vec3f = eye;
    var p: vec2f = ray.xy/ray.z;
    var angle: f32 = 0.0;
    var sweep: f32 = 0.0;
    if (moved) {
        var ring: f32 = max(0.00001,length(ray.xz));
        var compass: vec2f = ray.xz/ring;
        if (ring>0.00001) { angle = atan2(ray.x,ray.z); }
        sweep = abs(angle);
        var extra: f32 = max(0.0,sweep-0.72273425);
        var weight: f32 = max(viewShift,1.0-smoothstep(0.08,0.31,compass.y));
        var inv: f32 = 1.0/max(0.08,compass.y);
        var x: f32 = compass.x*inv;
        if (extra>0.0) {
            x = mix(x,sign(angle)*(0.8819171+1.77777778*extra),weight);
            inv = mix(inv,1.33333333+0.294*(1.0-exp(-4.0*extra)),weight);
        }
        p = vec2f(x,ray.y*inv/max(0.06,ring));
        var side: vec2f = vec2f(compass.y,-compass.x);
        var relative: vec3f = vec3f(dot(eye.xz,side),eye.y,dot(eye.xz,compass));
        anchor = mix(eye,relative,smoothstep(0.0,0.31,extra)*weight);
    }
    // Behind the shot the headlands are asked once more from the other end, by the
    // same call. Direct3D would write out a loop whose length it knows.
    var sky: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        var at: vec2f = p;
        if (i==1) {
            if (sweep<=2.94) { break; }
            at = vec2f(-sign(angle)*(0.8819171+1.77777778*(5.56045106-sweep)),p.y);
        }
        var seen: vec3f = headlands(anchor,ray,t,uv,at);
        if (i==0) { sky = seen; } else { sky = mix(sky,seen,0.5*smoothstep(2.94,3.14159265,sweep)); }
    }
    return sky;
}

// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.
fn cutPatch(h: vec4f, uv: vec2f, vel: vec2f, height: f32, dy: f32, span: f32) -> f32 {
    if (height+min(dy,0.0)*span>max(max(h.x,h.y),max(h.z,h.w))) { return 100.0; }
    var sl: vec2f = h.yz-vec2f(h.x);
    var twist: f32 = h.x-h.y-h.z+h.w;
    var c: f32 = height-h.x-dot(uv,sl)-twist*uv.x*uv.y;
    if (c<=0.0) { return 0.0; }
    var m: f32 = dy-dot(vel,sl)-twist*dot(uv,vel.yx);
    var q: f32 = -twist*vel.x*vel.y;
    var disc: f32 = m*m-4.0*q*c;
    if (disc>=0.0) {
        var denom: f32 = sqrt(disc)-m;
        if (denom>0.0000001) {
            var root: f32 = 2.0*c/denom;
            if (root<=span) { return root; }
        }
    }
    return 100.0;
}

// Perspective-spaced columns and exponential rows are monotone along
// the view ray. Use their actual boundary times for empty-space skips.
fn bedCell(p: vec2f) -> vec2f {
    return vec2f(319.5+p.x/(0.01572+fanSlope()*p.y),log2(max(0.001,0.5*(p.y+3.5)))*(0.69314718056/0.005936)-0.5);
}
fn leaveCell(eye: vec3f, ray: vec3f, end: vec2f, side: f32) -> f32 {
    var x: f32 = end.x-319.5;
    var dx: f32 = side*(ray.x-fanSlope()*x*ray.z);
    var z: f32 = 1000.0;
    if (abs(ray.z)>0.0000001) { z = (2.0*exp((end.y+0.5)*0.005936)-3.5-eye.z)/ray.z; }
    if (dx<=0.0000001) { return z; }
    return min(z,side*(x*(0.01572+fanSlope()*eye.z)-eye.x)/dx);
}
fn basinHit(eye: vec3f, ray: vec3f) -> f32 {
    if (ray.y>0.221) { return 161.0; }
    var a: f32 = 0.059;
    var coarse: f32 = 0.0;
    var fine: f32 = 0.0;
    var right: f32 = step(0.0,ray.x*(0.01572+fanSlope()*eye.z)-fanSlope()*ray.z*eye.x);
    var dir: vec2f = vec2f(right,step(0.0,ray.z));
    var side: f32 = right*2.0-1.0;
    for (var j: i32 = 0; j < 431; j++) {
        if (a>69.0) { break; }
        var t: f32 = a+0.000067+0.000002*a;
        var g: vec2f = bedCell(eye.xz+ray.xz*t);
        if (g.x<0.0 || g.x>=639.0 || g.y>=639.0 || g.y<0.0) { break; }
        var y: f32 = eye.y+a*ray.y;
        if (t>=coarse) {
            var tile: vec2f = floor(g/16.0);
            coarse = leaveCell(eye,ray,(tile+dir)*16.0,side);
            if (min(y,eye.y+coarse*ray.y)>textureLoad(peakTex,vec2i(tile),0).x+0.0003) {
                a = max(t,coarse);
                continue;
            }
        }
        if (t>=fine) {
            var tile: vec2f = floor(g/4.0);
            fine = leaveCell(eye,ray,(tile+dir)*4.0,side);
            if (min(y,eye.y+fine*ray.y)>textureLoad(ledgeTex,vec2i(tile),0).x+0.0003) {
                a = max(t,fine);
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var i: vec2i = vec2i(cell);
        var b: f32 = max(t,leaveCell(eye,ray,cell+dir,side));
        var h: vec4f = vec4f(textureLoad(bedTex,i,0).x,textureLoad(bedTex,i+vec2i(1,0),0).x,
                      textureLoad(bedTex,i+vec2i(0,1),0).x,textureLoad(bedTex,i+vec2i(1),0).x);
        var start: vec2f = bedCell(eye.xz+ray.xz*a);
        var chord: vec2f = (bedCell(eye.xz+ray.xz*b)-start)/(b-a);
        var root: f32 = cutPatch(h,start-cell,chord,y,ray.y,b-a);
        if (root < 99.0) { return a+root; }
        a = b;
    }
    return 161.0;
}
fn wash(z: f32) -> f32 {
    return 0.73+0.159*z+(0.21+0.043*z)*sin(1.23*z-0.11)+0.291*sin(0.614*z+0.71)+0.084*sin(3.23*z+0.27);
}
fn boulders(p: vec3f, rd: vec3f, d: f32, t: f32) -> vec3f {
    // The silt at the place, and its slope from both sides of each axis, by one call.
    var e: vec2f = vec2f(0.013+d*0.002,0.0);
    var g: vec4f = vec4f(0.0);
    var rise: vec2f = vec2f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<5; i++) {
        var at: vec2f = p.xz;
        if (i==1) { at -= e; }
        if (i==2) { at += e; }
        if (i==3) { at -= e.yx; }
        if (i==4) { at += e.yx; }
        var layer: vec4f = silt(at);
        if (i==0) { g = layer; }
        if (i==1) { rise.x = layer.x; }
        if (i==2) { rise.x -= layer.x; }
        if (i==3) { rise.y = layer.x; }
        if (i==4) { rise.y -= layer.x; }
    }
    var coord: vec2f = p.xz+vec2f(p.y*0.61);
    var rough: f32 = fbm(coord*8.57);
    var grain: f32 = noise2(coord*87.32);
    var nick: f32 = noise2(coord*249.6);
    var distanceFade: f32 = smoothstep(0.002,0.019,d/uniforms.resolution.y);
    nick = mix(nick,rough,distanceFade*0.87);
    grain = mix(grain,g.w,distanceFade*0.674);
    var n: vec3f = normalize(vec3f(rise.x,e.x*2.0,rise.y)+e.x*vec3f(grain-0.48,0.0,nick-0.488));
    var ray: vec3f = reflect(rd,n);
    var key: f32 = sat(dot(n,sun())+0.039);
    var grainLight: f32 = sq(0.001+rough+0.023*g.w)*(0.38+0.92*grain+0.491*nick);
    var stone: vec3f = mix(vec3f(0.041,0.008,0.009),vec3f(0.257,0.091,0.058),rough);
    stone *= (0.48+0.82*key+0.71*g.z)*grainLight;
    stone += vec3f(0.179,0.036,0.009)*key*key*grainLight;
    var glint: f32 = pow(sat(dot(ray,sun())),19.0);
    var wet: f32 = pow(sat(dot(ray,normalize(vec3f(forkX(),0.31,1.0)))),22.0);
    stone += vec3f(0.271,0.101,0.204)*flash()*grainLight*(0.31+sq(n.y)*0.691);
    stone += vec3f(0.413,0.31,0.321)*(glint+wet*flash())*uniforms.rain*(0.086+sq(nick));
    var creek: f32 = p.x-wash(valley(p.z));
    var bed: f32 = abs(creek);
    var drift: f32 = noise2(p.xz*vec2f(0.69,0.28)+vec2f(0.381,0.71));
    var wild: f32 = smoothstep(0.232,0.61,drift)*mix(smoothstep(1.3,4.07,valley(p.z)),1.0,viewShift*smoothstep(5.0,12.0,abs(p.x)))*smoothstep(0.16,0.83,bed);
    var flowers: f32 = smoothstep(0.461,0.84,grain*0.63+nick*0.54);
    flowers = mix(flowers,smoothstep(0.49,0.88,g.z)*0.61,distanceFade*0.897);
    var band: f32 = noise2(p.xz*1.017+vec2f(1.029,3.917));
    var gold: vec3f = mix(vec3f(0.91,0.061,0.003),vec3f(2.91,1.061,0.039),sq(band));
    var florets: vec3f = mix(gold,vec3f(0.341,0.16,0.753),smoothstep(0.61,0.807,band));
    var grass: f32 = wild*smoothstep(0.23,0.63,rough);
    stone += vec3f(0.083,0.141,0.021)*grass*(0.13+0.74*grain);
    var colony: f32 = smoothstep(0.41,0.62,drift*0.71+band*0.29);
    stone += vec3f(0.043,0.121,0.019)*wild*grain*(1.0-colony);
    stone += florets*flowers*wild*uniforms.blossoms*colony*(2.01+2.41*key);
    var fracture: f32 = abs(fract((coord.x-0.47*coord.y)*2.93+1.261*rough+0.11*grain)-0.5);
    var basalt: f32 = (1.0-smoothstep(0.073,0.56,bed))*(1.0-g.y);
    stone *= 1.0-0.89*basalt*bell(37.0*fracture);
    stone += vec3f(0.69,0.47,0.39)*basalt*(0.17+0.73*flash())*(pow(sat(ray.y),8.0)*sq(grain)+0.23*bell(51.0*(fracture-0.037))*nick);
    if (g.y < 0.001 || uniforms.rain<0.001) { return desertHaze(stone,d); }
    var stream: vec2f = vec2f(creek*6.7,p.z*31.3);
    var wave: f32 = noise2(stream+vec2f(0.13*cos(t),0.73*sin(t)));
    var riffle: f32 = noise2(2.13*stream+vec2f(0.27*sin(t),1.37*cos(2.0*t)));
    var rip: f32 = wave+0.49*riffle-0.73;
    var r: vec3f = reflect(rd,normalize(vec3f(0.047*rip,1.0,0.093*rip)));
    var spec: f32 = pow(sat(dot(r,normalize(vec3f(forkX(),0.31,1.0)))),67.0);
    var sunSpec: f32 = pow(sat(dot(r,sun())),61.0);
    var pool: vec3f = vec3f(0.136,0.104,0.168)*(0.17+sq(wave));
    pool += vec3f(1.21,0.713,0.911)*flash()*(0.031+2.37*spec)*(0.06+3.78*sq(rip));
    pool += vec3f(1.47,0.213,0.071)*(0.23+sq(riffle))*(0.038+1.91*sunSpec);
    pool += vec3f(0.91,0.811,0.751)*smoothstep(0.23,0.53,rip)*g.y;
    return desertHaze(mix(stone,pool,g.y*uniforms.rain),d);
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    var t: f32 = tau();
    var eye: vec3f = station();
    var ray: vec3f = gaze(uv);
    var origin: vec3f = eye;
    var direction: vec3f = ray;
    var scale: f32 = reach();
    if (moved) {
        var q: vec2f = fanCenter();
        var v: vec2f = inFan(ray.xz);
        origin = vec3f(q.x,eye.y/scale,q.y);
        direction = vec3f(v.x,ray.y,v.y);
        if (eye.y<silt(eye.xz).x) { return vec4f(0.012,0.004,0.009,0.0); }
    }
    var d: f32 = basinHit(origin,direction);
    var col: vec3f = vec3f(0.0);
    // The horizon stands alone past the basin and fades in over its far end.
    var open: f32 = 1.0;
    if (d < 159.0) {
        col = boulders(eye+ray*(d*scale),ray,d,t);
        d = d*scale;
        if (d <= 34.0*scale) { return vec4f(col,d); }
        open = smoothstep(34.0*scale,68.0*scale,d);
    }
    return vec4f(mix(col,horizon(eye,ray,t,uv),open),d);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
