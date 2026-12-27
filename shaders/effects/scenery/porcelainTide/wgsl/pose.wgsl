// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    azure: f32,
    dunes: f32,
    breach: f32,
    lift: f32,
    gilt: f32,
    sunburst: f32,
    spindrift: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn lap() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn wrap(z: f32) -> f32 { return z-64.0*floor(z/64.0); }
fn runZ() -> f32 { return 64.0*fract(uniforms.travel); }

// Position the five wheel-thrown rims along a closed route. A moving
// coordinate frame keeps the same vessel visible until it passes behind.
fn kettle(i: f32) -> vec4f {
    var t: f32 = lap();
    var x: f32 = 1.11*sin(i*4.51)+0.47*cos(i*6.78);
    var y: f32 = -0.191-0.41*uniforms.lift*(0.5-0.5*sin(t+i));
    var z: f32 = 6.43+12.8*i+1.456*sin(4.01*i);
    var r: f32 = 4.97+0.724*cos(4.53*i)+0.24*sin(t+i);
    if (i == 0.0) { x = -0.262; r = 5.69; y = 0.081; z = 5.46; }
    if (i == 1.0) { z = 15.18; r = 5.871; x = -0.873; y -= 0.371; }
    if (i == 2.0) { z = 29.73; y -= 0.56; x = 0.631; r += 0.461; }
    if (i == 3.0) { r += 0.527; y -= 0.93; x = -1.371; }
    return vec4f(x,y,z,r);
}
fn band(i: f32) -> vec4f {
    var t: f32 = lap();
    var w: f32 = 1.412+0.358*cos(8.5*i);
    var halfZ: f32 = 0.453+0.121*sin(9.27*i);
    var yaw: f32 = 0.308*cos(3.07*i+0.35)+0.076*sin(t+2.91*i);
    var lean: f32 = 0.154*cos(4.41*i)+0.085*uniforms.lift*sin(2.0*t+3.33*i);
    if (i == 1.0) { yaw = 0.591; lean = -0.318; w = 1.761; }
    if (i == 2.0) { yaw = -0.31; lean = 0.213; w *= 0.71; }
    if (i == 3.0) { yaw = -0.328; lean = 0.32; }
    return vec4f(w,halfZ,yaw,lean);
}
fn rupture(i: f32) -> f32 {
    if (i == 1.0) { return 0.339+0.184*sin(lap()+0.2); }
    if (i == 2.0) { return -1.21+0.081*cos(lap()*2.0); }
    return 0.671*cos(3.89*i)-0.182*sin(7.2*i)+0.172*sin(lap()*2.0+2.55*i);
}
fn aperture(i: f32) -> f32 {
    if (i == 1.0) { return 0.251+0.211*uniforms.breach; }
    if (i == 3.0) { return 0.431+0.204*uniforms.breach; }
    if (i == 4.0) { return 0.24+0.26*uniforms.breach; }
    return 0.097+0.246*uniforms.breach+0.063*sin(3.0*lap()+1.123*i);
}

fn fromArc(p: vec3f, frame: vec4f) -> vec3f {
    var a: vec2f = turn(p.yz,-frame.w);
    return vec3f(turn(vec2f(p.x,a.y),-frame.z),a.x).xzy;
}

fn tileNoise(p: vec2f, count: f32) -> f32 {
    var q: vec2f = vec2f(p.x,p.y*count/64.0);
    var i: vec2f = floor(q);
    var u: vec2f = fract(q);
    u = u*u*(vec2f(3.0)-2.0*u);
    var j: f32 = i.y-count*floor(i.y/count);
    var k: f32 = j+1.0-count*floor((j+1.0)/count);
    return mix(mix(hashCell(vec2i(vec2f(i.x,j))),hashCell(vec2i(vec2f(i.x+1.0,j))),u.x),
               mix(hashCell(vec2i(vec2f(i.x,k))),hashCell(vec2i(vec2f(i.x+1.0,k))),u.x),u.y);
}

fn ergs(p: vec2f) -> f32 {
    var crosswind: f32 = tileNoise(vec2f(0.146*p.x,p.y),6.0);
    var u: f32 = p.y*0.09817477;
    var bank: f32 = smoothstep(2.21,10.91,abs(p.x)+1.93*crosswind);
    var dune: f32 = 0.5+0.5*sin(0.854*p.x+4.0*u+4.11*crosswind);
    var drift: f32 = tileNoise(vec2f(0.436*p.x,p.y),22.0);
    var ridge: f32 = tileNoise(vec2f(0.23*p.x,p.y),11.0);
    var trough: f32 = 2.83*sin(3.0*u+0.51)+0.811*cos(5.0*u+0.31);
    var distanceToTrail: f32 = abs(p.x-trough);
    var field: f32 = smoothstep(0.39,4.73,distanceToTrail);
    var h: f32 = 0.249*(drift-0.34)+0.39*(crosswind-0.53);
    h += (0.37+0.73*uniforms.dunes)*field*(0.121+0.23*ridge+0.207*dune);
    h += bank*(0.36+1.23*uniforms.dunes)*(0.145+0.947*sq(dune)+0.692*crosswind);
    h += 0.023*sin(3.561*p.x+12.0*u+4.2*drift);
    return h;
}
// Store the local frame and the surface key once per solid.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var g: f32 = floor(pixel.y/12.0);
    var j: f32 = floor(pixel.y)-g*12.0;
    var seed: f32 = hashCell(vec2i(vec2f(g,17.0)));
    var a: f32 = hashCell(vec2i(vec2f(g,j)));
    var b: f32 = hashCell(vec2i(vec2f(g,j+23.0)));
    var c: f32 = hashCell(vec2i(vec2f(g,j+45.0)));
    var side: f32 = 1.0-4.0*fract(g*0.5);
    var key: f32 = a;

    var turnA: f32 = t+42.38*c;
    var yaw: f32 = 0.627*(a-0.5);
    var direction: vec3f = vec3f(0.72*(b-0.5),1.0,0.61*(a-0.5));
    var center: vec3f = vec3f(0.0);
    var extent: vec3f = vec3f(1.0);
    if (g < 15.0) {
        var i: f32 = floor(g/3.0);
        var vessel: vec4f = kettle(i);
        var depth: f32 = wrap(vessel.z-runZ()+4.0)-4.0;
        var frame: vec4f = band(i);
        var phase: f32 = g-3.0*i+(j+b)/12.0;
        var swing: f32 = 0.083*sin(2.0*t+7.7*c)*uniforms.lift;
        var angle: f32 = rupture(i)+(0.69*phase-1.0)*aperture(i)+swing;
        var r: f32 = vessel.w-frame.x*(0.031+0.936*a)+0.334*cos(turnA);
        var local: vec3f = vec3f(r*sin(angle),r*cos(angle),1.89*(b-0.5)+0.21*sin(turnA));
        center = vec3f(vessel.xy,depth)+fromArc(local,frame);
        direction = vec3f(0.837*sin(t+c*18.1),1.0,0.537*cos(2.0*t+7.56*a));
        yaw = t+6.2*a;
        var scale: f32 = 0.017+0.243*sq(sq(c));
        extent = scale*vec3f(0.73+0.31*b,0.523+0.57*a,0.127+0.069*a);
    } else {
        var k: f32 = floor((g-15.0)*0.5);
        var z: f32 = wrap(8.0*k+(j+a)*0.66666667);
        var x: f32 = side*(2.06+4.51*sq(c)+0.54*sin(5.07*k));
        var scale: f32 = 0.038+0.752*sq(sq(a));
        if (j == 0.0) {
            scale = 0.64+0.91*c;
            x = side*(2.513+1.93*b);
            z = 8.0*k+3.4+2.456*a;
        }
        if (g == 15.0 && j == 0.0) { scale = 1.62; x = -2.325; z = 3.621; }
        if (g == 16.0 && j == 0.0) { scale = 2.117; x = 3.53; z = 5.713; }
        if (j == 1.0) {
            x = side*(5.92+3.72*a);
            scale = 0.892+1.681*b;
        }
        var y: f32 = ergs(vec2f(x,z))-0.023*scale;
        if (j == 0.0) { y -= 0.141*scale; }
        center = vec3f(x,y,wrap(z-runZ()+4.0)-4.0);
        extent = scale*vec3f(1.016,0.548,0.31);
        direction = vec3f(side*(0.331+0.84*c),1.0,0.337+0.366*sin(c*3.14));
        yaw = side*(0.169+0.71*b);
        if (j == 1.0) {
            extent = scale*vec3f(0.304,1.165,0.139);
            yaw = side*(0.237+0.278*b);
            direction = vec3f(side*(0.251+0.301*c),1.0,0.223*sin(3.31*c));
        }
        if (g == 15.0 && j == 0.0) { yaw = 0.067; direction = vec3f(0.337,1.0,0.467); }
        if (g == 16.0 && j == 0.0) { yaw = 0.192; direction = vec3f(-0.441,1.0,0.57); }
    }

    var axis: vec3f = normalize(direction);
    var right: vec3f = normalize(cross(axis,vec3f(sin(yaw),0.0,cos(yaw))));
    var front: vec3f = cross(right,axis);
    if (pixel.x < 1.0) { return vec4f(center,key); }
    if (pixel.x < 2.0) { return vec4f(right,extent.x); }
    if (pixel.x < 3.0) { return vec4f(axis,extent.y); }
    return vec4f(front,extent.z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
