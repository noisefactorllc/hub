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
    suspension: f32,
    striation: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }

fn passage(z: f32) -> f32 {
    var a: f32 = 0.25*z+6.28318530718*fract(uniforms.time);
    return 0.611*sin(2.0*a)+0.321*sin(3.0*a+0.713)+0.157*sin(5.0*a-0.617);
}

fn shaftBase() -> vec2f {
    return vec2f(passage(5.37)+0.923,5.37);
}

// Store the local frame and the surface key once per solid.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var g: f32 = floor(pixel.y/7.0);
    var j: f32 = floor(pixel.y)-g*7.0;
    var seed: f32 = hashCell(vec2i(vec2f(g,17.0)));
    var a: f32 = hashCell(vec2i(vec2f(g,j)));
    var b: f32 = hashCell(vec2i(vec2f(g,j+23.0)));
    var c: f32 = hashCell(vec2i(vec2f(g,j+45.0)));
    var side: f32 = 1.0-4.0*fract(g*0.5);
    var key: f32 = a;

    // Individual laminae flake away where the fault opens.
    var z: f32 = -2.0+25.13274123*fract((g+0.89*a)/7.0-fract(uniforms.time));
    var x: f32 = 1.33*sin(0.5*z+2.0*t)+side*(1.01+0.41*b);
    var y: f32 = 0.49+c*3.26+(uniforms.suspension-0.45)*1.6+0.28*sin(t+6.3*a);
    var alive: f32 = 1.0;
    var roll: f32 = 0.0;
    if (j<5.0) {
        // Tumble down the shaft. The chip disappears into the sand
        // before it cycles back through the high opening.
        var level: f32 = fract((g*5.0+j+0.47)/35.0-fract(uniforms.time));
        alive = smoothstep(0.001,0.089,level)*(1.0-smoothstep(0.889,0.999,level));
        roll = t*side;
        y = 0.37+4.73*level+0.051*sin(2.0*t+71.0*b)+(uniforms.suspension-0.51)*(0.79+0.21*sin(6.0*a));
        var axisB: vec2f = shaftBase()+y*vec2f(0.197,-0.137);
        x = axisB.x+0.391*(c-0.5)+0.173*sin(3.0*t+18.3*a);
        z = axisB.y+0.511*sin(7.13*a+t)+0.11*sin(t*2.0+17.0*b);
    } else {
        x = passage(z)+0.91*side;
    }
    var yaw: f32 = b*5.9+0.43*sin(t+3.4*b)+roll;
    var center: vec3f = vec3f(x,y,z);
    var r: f32 = (0.018+0.11*sq(sq(b)))*alive;
    var extent: vec3f = vec3f(r,r*0.107,r*0.57);
    var direction: vec3f = vec3f(a-0.5,1.0,c-0.6)+vec3f(0.73*sin(2.0*roll),0.0,0.37*sin(roll));

    extent *= smoothstep(0.0,0.6,z)*(0.012+0.988*(1.0-smoothstep(15.0,23.0,z)));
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
