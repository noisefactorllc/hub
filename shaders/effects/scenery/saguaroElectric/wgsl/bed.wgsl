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

fn sq(a: f32) -> f32 { return a*a; }

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn camera() -> vec3f {
    var t: f32 = tau();
    var x: f32 = 1.61*(uniforms.travel-0.5)+0.067*sin(2.0*t);
    var z: f32 = 1.88*(uniforms.approach-0.5)+0.118*cos(3.0*t);
    return vec3f(x,0.653+1.52*uniforms.altitude+0.027*sin(3.0*t),z);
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

fn wash(z: f32) -> f32 {
    return 0.73+0.159*z+(0.21+0.043*z)*sin(1.23*z-0.11)+0.291*sin(0.614*z+0.71)+0.084*sin(3.23*z+0.27);
}
// Match each octave to the local spacing of the bed. Blend
// adjacent levels as the camera sweeps through the valley.
fn mineral(p: vec2f, frequency: f32, cell: f32) -> f32 {
    var level: f32 = max(0.0,log2(max(1.0,3.2*cell*frequency)));
    var q: vec2f = (p*frequency)*exp2(-floor(level));
    if (level<=0.0) { return noise2(q); }
    return mix(noise2(q),noise2(0.5*q),fract(level));
}
fn flakes(p: vec2f, cell: f32) -> f32 {
    var amp: f32 = 0.51;
    var band: f32 = 3.18*cell;
    var value: f32 = 0.50203125;
    var q: vec2f = p;
    for (var i: i32 = 0; i<6; i++) {
        if (band>=0.50) { break; }
        value += amp*(1.0-smoothstep(0.20,0.50,band))*(noise2(q)-0.50);
        q = vec2f(1.63*q.x-1.25*q.y,1.25*q.x+1.63*q.y)+vec2f(8.31,3.17);
        amp *= 0.50;
        band *= 2.054;
    }
    return value;
}

fn groundLevel(p: vec2f, cell: f32) -> f32 {
    var along: f32 = p.y;
    if (rigChanged()) { along = valley(p.y); }
    var bank: f32 = 1.0-bell((p.x-wash(along))/(0.48+0.039*along));
    var ridge: f32 = smoothstep(0.2,14.21,along);
    var farH: f32 = 0.487*fbm(0.142*p)+0.561*noise2(0.223*p+vec2f(8.187));
    var h: f32 = -0.152*along+0.112*sin(0.772*p.y+2.19*p.x);
    h += 0.076*mineral(p,3.53,cell)+0.158*mineral(p,1.41,cell);
    h += (0.191+0.431*ridge)*bank-0.327;
    h += 0.144*abs(p.x)*(0.781+farH*0.36);
    h += ridge*(0.987+0.069*along)*(farH-0.47);
    return h;
}

fn draw(pixel: vec2f) -> vec4f {
    var z: f32 = 2.0*exp(pixel.y*0.005936)-3.5;
    var x: f32 = (pixel.x-320.0)*(0.01572+fanSlope()*z);
    var p: vec2f = vec2f(x,z);
    var cell: f32 = 0.0;
    if (rigChanged()) {
        cell = (0.01572+fanSlope()*z)*reach()*leaving();
        p = worldPoint(p);
        x = p.x;
        z = valley(p.y);
    }
    var h: f32 = groundLevel(p,cell);
    var grit: f32 = mineral(p,31.6,cell);
    var across: f32 = abs(x-wash(z));
    var width: f32 = max(0.081,0.053+z*0.011+0.091*grit+0.079*sin(z*3.1)+0.051*mineral(p,2.7,cell));
    var wet: f32 = across/width;
    var seep: f32 = smoothstep(1.49,3.77,z)*(1.0-smoothstep(0.81,1.073,wet));
    var stone: f32 = mineral(p,7.589,cell);
    var layer: vec2f = vec2f(x-0.61*p.y,p.y+0.31*x)*3.18;
    var strata: f32 = 0.0;
    if (cell>0.0) { strata = flakes(layer,cell); }
    else { strata = fbm(layer); }
    var outcrop: f32 = smoothstep(0.46,0.77,strata)*smoothstep(0.61,1.39,wet);
    h += (1.0-seep)*(0.046*grit+0.079*sq(stone)+0.16*outcrop);
    var stream: f32 = -0.104*z-0.095+0.041*sin(z*1.641);
    var edge: f32 = smoothstep(0.77,1.83,wet);
    var bank: f32 = stream+edge*(0.083*stone+0.037*grit+0.021);
    var path: f32 = 1.0-smoothstep(1.17,3.77,wet);
    h = mix(h,mix(bank,max(h,bank),edge),path*smoothstep(0.73,2.41,z));
    var cobble: f32 = smoothstep(0.501,0.761,noise2(vec2f(4.71*x,4.11*p.y))+0.111*grit)*path*smoothstep(1.0,2.37,z);
    h += 0.113*cobble;
    seep *= 1.0-smoothstep(0.071,0.37,cobble);
    return vec4f(h/reach(),seep,stone,grit);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
