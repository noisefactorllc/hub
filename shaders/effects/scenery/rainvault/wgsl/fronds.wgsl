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
@group(0) @binding(1) var landTex: texture_2d<f32>;
@group(0) @binding(2) var poseTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// The creek crosses the fallen shelf before bending toward the clearing.
fn course(z: f32) -> f32 {
    return 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
}

fn floorAt(p: vec2f) -> f32 {
    var pixel: vec2f = clamp(p/0.033+vec2f(206.5,31.5),vec2f(0.0),vec2f(510.999,446.999));
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).r,textureLoad(landTex,i+vec2i(1,0),0).r,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).r,textureLoad(landTex,i+vec2i(1,1),0).r,f.x),f.y);
}

// The chord, cross direction and face normal describe a frond in world space.
// Group sprays by their root for coarse culling.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var g: f32 = floor(pixel.y/9.0);
    var j: f32 = floor(pixel.y)-g*9.0;
    var row: f32 = g;
    var downstream: bool = g >= 32.0;
    if (downstream) { g -= 32.0; }
    var side: f32 = 1.0-4.0*fract(g*0.5);
    var seed: f32 = hashCell(vec2i(vec2f(row,29.0)));
    var a: f32 = hashCell(vec2i(vec2f(row,j)));
    var b: f32 = hashCell(vec2i(vec2f(row,j+31.0)));
    var z: f32 = 2.1+floor(g*0.5)*1.09;
    var foot: vec3f = vec3f(course(z)-side*(1.36+0.72*seed),0.42+0.27*seed,z);
    var scale: f32 = 0.81+0.51*seed;
    if (g == 0.0) { foot = vec3f(-1.807,0.49,2.09); scale = 0.729; }
    if (g == 1.0) { foot = vec3f(2.16,0.44,2.11); scale = 1.041; }
    if (g == 2.0) { foot = vec3f(-1.271,0.83,4.51); scale = 1.171; }
    if (g == 3.0) { scale = 1.881; }
    var yaw: f32 = -1.03+1.93*b+0.28*sin(j*2.42);
    var sweep: f32 = uniforms.wind*0.093*sin(t*2.0+row*0.86+1.43*a);
    var chord: vec3f = vec3f(side*cos(yaw)*(0.61+0.44*a),0.611-0.99*j/9.0+sweep,sin(yaw));
    var species: f32 = a*0.73;
    if (g >= 16.0) {
        // Sprays on the high boughs and little pendants of lichen.
        var tier: f32 = floor((g-16.0)*0.5);
        var u: f32 = 0.27+0.21*seed+0.33*fract(g*0.5)*2.0;
        if (j < 5.0) { u = a; }
        foot = vec3f(-2.46+3.93*u,3.219+0.51*tier+0.097*sin(u*13.1)+0.429*sin(u*4.3+tier),4.08+tier*1.75+0.47*sin(u*4.0)+0.046*sin(14.0*u));
        chord = vec3f((b-0.47)*1.92,0.68+0.77*(a-0.45)+sweep,0.72*sin(j*2.41));
        scale = 0.83+seed*0.71;
        species = 1.19+0.52*b;
        if (j < 5.0) {
            chord = vec3f(sweep+0.04,-1.0,0.06*cos(j*1.96));
            scale = 0.309+0.89*b;
            species = 2.25+0.61*a;
        }
    }
    if (g >= 22.0) {
        var x: f32 = -1.39-0.51*seed;
        foot = vec3f(x,0.74+0.18*seed,4.9+1.37*(g-22.0));
        chord = vec3f(0.39+0.77*(a-0.51),b+0.17+sweep,0.56*sin(j*2.41));
        scale = 0.91+1.44*b;
        species = 1.14+0.81*a;
    }
    // Twigs reach past the end of the main bough. Their leaves face
    // the light at different angles and obscure the last exposed joints.
    if (g >= 26.0) {
        var tier: f32 = floor((g-26.0)*0.5);
        var u: f32 = 0.68+0.31*a;
        foot = vec3f(-2.46+3.93*u,3.219+0.51*tier+0.097*sin(u*13.1)+0.429*sin(u*4.3+tier),4.08+tier*1.75+0.47*sin(u*4.0)+0.046*sin(14.0*u));
        chord = vec3f(0.63+0.45*cos(j),0.16+1.18*(b-0.46)+sweep,0.68*sin(j*2.4));
        scale = 0.53+1.19*b;
        species = 1.07+0.82*a;
    }
    if (g < 16.0 || (g >= 22.0 && g < 26.0)) {
        foot.y = floorAt(foot.xz)-0.028;
    }
    // The high rosette sprouts directly from a right-bank root.
    if (g==3.0) { foot = textureLoad(poseTex,vec2i(0,161),0).xyz; }
    if (g==14.0 || g==15.0) {
        var jointId: i32 = 150;
        if (g==15.0) { jointId = 174; }
        foot = textureLoad(poseTex,vec2i(0,jointId),0).xyz;
        foot.z -= 0.69*textureLoad(poseTex,vec2i(3,jointId),0).w;
        chord = vec3f(cos(2.39996*j),0.47+0.61*b+sweep,sin(2.39996*j));
        scale = 0.29+0.182*a;
        species = 3.11+0.79*b;
    }
    if (downstream) {
        // Root the lower sprays in the same height field as the creek.
        // The upper sprays grow out of the individual bough segments.
        var nearBank: bool = g >= 22.0 && g < 26.0;
        if (nearBank) {
            var bankZ: f32 = 0.17+0.62*floor((g-22.0)*0.5)+0.17*seed;
            var bankX: f32 = course(bankZ)-side*(2.37+0.94*seed);
            foot = vec3f(bankX,floorAt(vec2f(bankX,bankZ))-0.035,bankZ);
            chord = vec3f(side*cos(yaw)*(0.52+0.39*a),0.91-0.87*j/9.0+sweep,sin(yaw));
            scale = 0.71+0.62*b;
            if (j<6.0) { species = a*0.73; }
        } else {
            if (g < 14.0 && g != 3.0) {
                var bankZ: f32 = 0.32+floor(g*0.5)*1.37+0.51*seed;
                var bankX: f32 = course(bankZ)-side*(1.89+0.55*seed);
                foot = vec3f(bankX,floorAt(vec2f(bankX,bankZ))-0.034,bankZ);
                scale *= 0.94+0.21*a;
            }
            if (g >= 16.0) {
                var tier: f32 = floor((g-16.0)*0.5);
                if (g >= 26.0) { tier = floor((g-26.0)*0.5); }
                var position: f32 = clamp((foot.x+2.46)/3.93,0.0,1.0);
                var joint: f32 = floor(position*11.0+0.5);
                var twig: i32 = 384+i32(tier)*12+i32(joint);
                var origin: vec3f = textureLoad(poseTex,vec2i(0,twig),0).xyz;
                var tangent: vec3f = textureLoad(poseTex,vec2i(2,twig),0).xyz;
                foot = origin+0.37*tangent*(position*11.0-joint);
            }
            foot = vec3f(-2.013-foot.x,foot.y,-2.079-foot.z);
            chord = vec3f(-chord.x,chord.y,-chord.z);
        }
    }
    var along: vec3f = normalize(chord);
    var crosswise: vec3f = normalize(cross(vec3f(0.07,0.22,1.0),along));
    if (species < 2.0 && crosswise.y < 0.0) { crosswise = -crosswise; }
    crosswise = normalize(crosswise+(0.57*sin(3.1*j+seed)+sweep)*cross(along,crosswise));
    var face: vec3f = normalize(cross(along,crosswise));
    if (pixel.x < 1.0) { return vec4f(foot+0.5*along*scale,species); }
    if (pixel.x < 2.0) { return vec4f(along,0.5*scale); }
    if (pixel.x < 3.0) { return vec4f(crosswise,0.39*scale); }
    return vec4f(face,0.139*scale);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
