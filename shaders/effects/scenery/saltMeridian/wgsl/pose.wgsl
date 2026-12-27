// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fan: f32,
    sunrise: f32,
    luster: f32,
    chop: f32,
    salinity: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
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

    // Selenite twins rise from a common foot, then fan away from the vein.
    var row: f32 = floor(g*0.5);
    var scale: f32 = 1.0+row*0.132;
    var z: f32 = 7.2+row*(4.7+0.26*row)+2.65*seed;
    var x: f32 = side*(3.91+z*0.34*seed+0.65*sin(g*1.71));
    if (g == 3.0) { x = -4.9; }
    if (g == 1.0) { x = -3.9; z = 5.91; }
    if (g == 6.0) { x = 6.1; }
    if (row > 2.0) { x = side*max(abs(x),z*(0.15+0.09*seed)+3.7)+0.052*z; }
    var radius: f32 = 0.19+0.56*seed;
    var height: f32 = (2.63+6.7*hashCell(vec2i(vec2f(g,91.0))))*scale;
    var spread: f32 = j/11.0;
    var lean: f32 = (0.23+uniforms.fan*0.89)*(a-0.53)*spread*2.8;
    var angle: f32 = seed*6.28+j*2.4;
    var width: f32 = radius*scale*(1.14-0.9*spread)*(0.71+a*0.39);
    var lengthY: f32 = height*(1.0-spread*0.8)*(0.68+b*0.38);
    var foot: vec3f = vec3f(x+cos(angle)*spread*scale*2.1,-width-0.3,z+sin(angle)*spread*scale*2.8);
    var direction: vec3f = vec3f(-side*0.094+lean+0.71*(seed-0.5),1.0,0.53*(c-0.5));
    if (g == 1.0 || g == 0.0 || g == 3.0) {
        var nearZ: f32 = 3.86;
        var base: f32 = -3.28;
        if (g == 0.0) { base = 5.81; nearZ = 6.16; }
        if (g == 3.0) { base = -4.3; nearZ = 8.51; }
        width = (0.53+0.32*c)*(1.0-0.86*spread);
        lengthY = (5.43+2.91*a)*(1.0-0.74*spread);
        foot = vec3f(base+cos(angle)*spread*1.61,-width-0.17,nearZ+sin(angle)*spread*1.19);
        direction = vec3f(-side*(0.25+0.12*uniforms.fan)+lean,1.0,0.43*(c-0.5));
    }
    if (row >= 2.0) {
        foot.x = side*(2.01+z*(0.087+0.511*seed))+0.234*z+cos(angle)*spread*scale*1.37;
        lengthY *= 0.65;
        if (row>9.0) {
            foot.z = 21.0+seed*42.0+1.4*cos(angle);
            foot.x = 0.234*foot.z+side*(3.15+(row-10.0)*4.15)+1.8*sin(angle)*spread;
            lengthY = (2.1+4.38*seed)*(1.0-spread*0.81);
            width = (0.25+0.35*c)*(1.1-0.91*spread);
        }
    }
    if (g<4.0 && j>=8.0) {
        lengthY *= 0.23+0.53*a;
        width *= 0.81;
        direction.x -= side*(0.51*c);
        foot.y = -0.07;
    }
    var reach: f32 = max(0.0,(abs(foot.x-0.234*foot.z)-0.042*foot.z-width*1.1)/lengthY);
    direction.x = side*max(direction.x*side,-reach);
    var extent: vec3f = vec3f(width,lengthY*0.5,width*(0.37+c*0.42));
    // Reserve the entire camera corridor, even at full manual dolly.
    // The projected cross section cannot exceed its diagonal. Bound
    // forward lean before normalization so the foot stays still in wind.
    var reserve: f32 = length(extent.xz)+max(0.0,-direction.z)*lengthY;
    foot.z = max(foot.z,3.62+reserve);
    if (g>=32.0) {
        // Across the brine, two branching veins leave an open strait.
        // The inner twins lead into lower, more scattered outer fans.
        var bank: f32 = row-16.0;
        var depthSeed: f32 = hashCell(vec2i(vec2f(g,77.0)));
        var growth: f32 = hashCell(vec2i(vec2f(g,91.0)));
        var along: f32 = 6.34+bank*(3.91+0.67*bank)+1.91*depthSeed;
        var rib: f32 = 4.31+(0.061+0.27*seed)*along+1.91*sin(bank*2.047+seed);
        if (bank<0.5) { rib = 4.1+1.47*seed; }
        var leanAxis: f32 = side*(0.23+0.59*depthSeed);
        var edgeZ: f32 = -3.64;
        if (bank>=8.0) {
            // Stagger the cross veins in both plan and pitch. The
            // lateral fans stay behind the authored reflection cone.
            var branch: f32 = bank-8.0;
            rib = 12.81+3.91*branch+2.13*seed;
            along = 2.51+5.71*depthSeed+3.67*branch;
            if (branch==0.0) { along = 0.93+1.61*depthSeed; }
            if (branch==2.0) { along = -0.37+0.39*depthSeed; }
            if (branch==5.0) { along = 6.37+5.91*seed; }
            if (branch==7.0) { along = -0.47+0.51*depthSeed; }
            leanAxis = side*(1.13+0.61*seed);
            edgeZ = 0.83;
        }
        var sizeBias: f32 = 0.94+0.42*smoothstep(8.0,46.0,along)+0.21*smoothstep(13.0,33.0,rib);
        var twin: f32 = 1.0-4.0*fract(j*0.5);
        var flake: f32 = smoothstep(0.62,1.0,spread);
        var widthBias: f32 = (0.39+0.37*c)*(1.0-0.79*spread);
        width = widthBias*sizeBias*(0.87+0.251*seed);
        lengthY = (4.91+4.29*growth)*sizeBias*(1.0-0.753*spread)*(0.731+0.317*b);
        lengthY = max(3.43*width+0.53,lengthY*(1.0-flake*(0.31+0.249*a)));
        var grain: vec2f = vec2f(cos(leanAxis),sin(leanAxis));
        var across: vec2f = vec2f(-grain.y,grain.x);
        var curl: f32 = twin*(0.11+0.81*spread)*(0.37+0.76*uniforms.fan)*(0.71+0.47*a);
        var tilt: vec2f = grain*(curl+0.31*(growth-0.5))+across*(0.29*(c-0.5));
        var patchXZ: vec2f = vec2f(side*rib,-along)+sizeBias*spread*(grain*twin*(0.47+1.371*b)+across*1.23*cos(angle));
        foot = vec3f(patchXZ.x,-0.119-width*0.71,patchXZ.y);
        direction = vec3f(tilt.x,1.0,tilt.y);
        extent = vec3f(width,0.5*lengthY,width*(0.37+c*0.42));
        // Reserve the full swept cross section as the crystal rotates.
        var margin: f32 = length(extent.xz);
        var growthAxis: vec3f = normalize(direction);
        foot.z = min(foot.z,edgeZ-margin-lengthY*max(0.0,growthAxis.z));
        if (bank>=8.0) {
            foot.x = side*max(side*foot.x,10.0+margin+lengthY*max(0.0,-side*growthAxis.x));
        }
    }
    var center: vec3f = foot+normalize(direction)*extent.y;
    var yaw: f32 = angle+0.21*sin(t+seed*7.0)*uniforms.fan;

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
