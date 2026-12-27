// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    wind: f32,
    runnel: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

// The creek crosses the fallen shelf before bending toward the clearing.
fn course(z: f32) -> f32 {
    return 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
}

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }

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

    var row: f32 = floor(g*0.5);
    var angle: f32 = j*2.39996+seed*6.28;
    var direction: vec3f = vec3f(0.0,1.0,0.0);
    var yaw: f32 = angle;
    var extent: vec3f = vec3f(1.0);
    var center: vec3f = vec3f(0.0);

    // The near redwoods have raised ribs. Each rib rolls out toward
    // the stream at the foot, emerging through the humus independently.
    var z: f32 = 5.4+g*1.36+seed*2.13;
    var x: f32 = course(z)+side*(2.29+seed*6.4);
    var radius: f32 = 0.38+0.76*hashCell(vec2i(vec2f(g,33.0)));
    if (g == 0.0) { x = -3.37; z = 3.97; radius = 1.39; }
    if (g == 1.0) { x = 5.61; z = 3.71; radius = 0.61; }
    if (g == 2.0) { x = -2.19; z = 7.81; radius = 0.731; }
    if (g == 3.0) { x = 7.17; z = 8.51; radius = 0.49; }
    if (g == 4.0) { x = -0.39; z = 10.74; radius = 0.56; }
    var foot: vec3f = vec3f(x,0.0,z);
    var lean: vec3f = vec3f(0.081*(seed-0.39),1.0,0.063*(seed-0.5));
    direction = lean;
    center = foot+lean*6.0;
    extent = vec3f(radius,19.0,radius);
    if (j > 0.0) {
        var phi: f32 = j*0.567+0.18*a;
        var spoke: vec3f = vec3f(cos(phi),0.0,sin(phi));
        var size: f32 = radius*(0.099+0.139*a);
        var h: f32 = 2.76+7.4*sq(c);
        center = foot+spoke*radius*(0.86+0.127*b)+lean*(0.44*h);
        direction = lean-spoke*(size/h*1.39);
        extent = vec3f(size,0.78*h,size*1.28);
    }

    // Tapered, twisting roots alternate between buried wood and clear air.
    if (g >= 10.0 && g < 18.0) {
        var k: f32 = floor((g-10.0)*0.5);
        var u: f32 = (j+0.5)/12.0;
        var rootX: f32 = 3.779-1.539*side;
        var rootZ: f32 = 3.8-0.12*side;
        var drop: f32 = 1.87-0.209*k+0.771*side;
        var reach: f32 = rootX-0.98-0.18*k+0.37*side;
        var bend: f32 = 0.21*sin(6.9*u+g)+0.039*sin(18.0*u+0.61*g);
        var width: f32 = (0.026+(0.233-0.036*k)*(1.0-u)*(1.0-0.36*u))*(0.89+0.18*b);
        var y: f32 = 0.66+drop*sq(1.0-u)+0.131*sin(7.1*u+g)+0.029*cos(17.0*u+g)-0.729*u;
        center = vec3f(-side*(rootX-reach*u+bend),y,rootZ-u*(0.48+0.637*k));
        direction = vec3f(side*(reach-1.449*cos(6.9*u+g)-0.702*cos(18.0*u+0.61*g)),2.0*drop*(u-1.0)+0.9301*cos(7.1*u+g)-0.493*sin(17.0*u+g)-0.729,-0.48-0.637*k);
        extent = vec3f(width,0.093*length(direction)+width*1.72,width*1.24);
        yaw = 0.0;
        key = 1.0+seed;
    }
    // Stream cobbles group into gravel bars, with a few isolated wet crowns.
    if (g >= 18.0 && g < 28.0) {
        var reach: f32 = g-18.0;
        var d: f32 = 1.14+reach*0.71+1.36*a;
        var r: f32 = 0.061+sq(c)*0.28;
        var lateral: f32 = side*(0.48+b*1.04);
        if (j < 4.0) { lateral = 1.61*(b-0.5); r *= 0.713; }
        center = vec3f(course(d)+lateral,0.013+r*(a-0.83),d);
        extent = r*vec3f(1.17+0.38*b,0.46+0.26*b,0.98);
        direction = vec3f(0.63*(a-0.46),1.0,0.55*(c-0.5));
        key = 3.0+a;
    }
    // Scoured rock shelves and the sprays of boulders above the waterline.
    if (g >= 28.0 && g < 32.0) {
        var d: f32 = 1.24+floor((g-28.0)*0.5)*2.7+2.18*b;
        var r: f32 = 0.07+0.321*sq(c);
        var lateral: f32 = 0.96+a*0.92;
        center = vec3f(course(d)-side*lateral,0.008+0.35*r,d);
        extent = r*vec3f(1.41-0.59*seed,0.57+0.43*seed,0.73+0.64*a);
        direction = vec3f(a-0.46,1.0,0.55*(c-0.5));
        key = 3.0+a;
    }
    // Boughs turn at different depths above the water.
    if (g >= 32.0) {
        var u: f32 = j/11.0;
        var branch: f32 = g-32.0;
        var h: f32 = 3.219+0.51*branch+0.097*sin(u*13.1)+0.429*sin(u*4.3+branch)+0.011*cos(j*2.1);
        center = vec3f(-2.46+u*3.93,h,4.08+branch*1.75+0.47*sin(u*4.0)+0.046*sin(14.0*u));
        direction = vec3f(3.93,1.271*cos(u*13.1)+1.8447*cos(u*4.3+branch),1.88*cos(u*4.0)+0.644*cos(14.0*u));
        var width: f32 = 0.017+0.207*sq(1.0-u)+0.042*(1.0-u)*a;
        extent = vec3f(width,0.37,width*0.89);
        yaw = 0.0;
        key = 1.6;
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
