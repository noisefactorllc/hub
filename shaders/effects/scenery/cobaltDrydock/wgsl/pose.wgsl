// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    weathering: f32,
    rain: f32,
    focus: f32,
    lamps: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}



fn sq(a: f32) -> f32 { return a*a; }


// The inboard ends of the shores and the shell use this same quadratic section.
fn skin(y: f32, z: f32) -> f32 { return 0.657+0.041*sq(y-7.919)+0.00141*sq(z-22.51); }
fn spacing(i: f32) -> f32 { return 7.117+4.611*i; }
fn lamp(i: f32) -> vec3f { return vec3f(-3.611,4.731,spacing(i*2.0)+0.411); }
// Store the local frame and the surface key once per solid.
fn draw(pixel: vec2f) -> vec4f {
    var g: f32 = floor(pixel.y/12.0);
    var j: f32 = floor(pixel.y)-g*12.0;
    if (pixel.y>=156.0) {
        g = 13.0+floor((pixel.y-156.0)/8.0);
        j = floor(pixel.y)-156.0-(g-13.0)*8.0;
    }
    var seed: f32 = hashCell(vec2i(vec2f(g,17.0)));
    var a: f32 = hashCell(vec2i(vec2f(g,j)));
    var key: f32 = 1.0;
    var center: vec3f = vec3f(0.0);
    var direction: vec3f = vec3f(0.0,1.0,0.0);
    var yaw: f32 = 0.0;
    var extent: vec3f = vec3f(0.0);
    if (g<13.0) {
        var z: f32 = spacing(g);
        var h: f32 = 4.897+0.157*cos(2.117*g);
        var anchor: vec3f = vec3f(-2.917,0.151,z);
        var shoe: vec3f = vec3f(skin(h,z)+0.157,h,z);
        var base: vec3f = vec3f(-1.817,0.189,z);
        var brace: vec3f = mix(anchor,shoe,0.369);
        if (j<2.0) {
            var p: vec3f = mix(anchor,base,j);
            var q: vec3f = mix(shoe,brace,j);
            direction = q-p;
            center = (q+p)*0.5;
            extent = vec3f(0.181-0.071*j,length(direction)*0.5,0.173-0.041*j);
        } else if (j==2.0) {
            center = shoe-vec3f(0.091,0.0,0.0);
            direction = vec3f(0.082*(h-7.919),1.0,0.0);
            extent = vec3f(0.107,0.379,0.291);
            key = 2.0;
        } else if (j==3.0) {
            center = vec3f(-2.331,0.083,z);
            extent = vec3f(1.037,0.091,0.527);
            key = 2.0;
        } else if (j==4.0) {
            center = anchor+vec3f(0.119,0.221,0.0);
            extent = vec3f(0.323,0.261,0.241);
            direction = vec3f(0.29,1.0,0.0);
            key = 2.0;
        } else if (j==5.0) {
            center = base;
            extent = vec3f(0.27,0.19,0.269);
            key = 2.0;
        } else if (j<11.0) {
            // Cross-laid keel blocks follow the curved lower hull.
            var tier: f32 = j-6.0;
            var y: f32 = 0.149+0.297*tier;
            var x: f32 = skin(y,z);
            var along: f32 = 2.0*fract(tier*0.5);
            center = vec3f(x-0.207+0.103*(a-0.5)+0.153*(seed-0.5),y,z+0.179*(a-0.5));
            extent = vec3f(0.783-0.061*tier-0.213*along,0.151,0.39+0.137*along);
            yaw = (a-0.5)*0.079;
            key = 5.0;
        } else {
            // Seat the iron shoe in the matching curve.
            var y: f32 = 1.587;
            center = vec3f(skin(y,z)-0.087,y,z);
            direction = vec3f(0.082*(y-7.919),1.0,0.0);
            extent = vec3f(0.137,0.263,0.297);
            key = 2.0;
        }
    } else if (g==13.0) {
        center = vec3f(-5.041-0.371*min(3.0,j)-0.051*j,0.361+0.791*j,27.0);
        extent = vec3f(0.981,0.411,39.0);
        key = 3.0;
    } else if (g==14.0) {
        var rail: f32 = floor(j/4.0);
        var stepId: f32 = j-rail*4.0;
        center = vec3f(0.211+1.297*rail,0.013+0.019*stepId,27.0);
        extent = vec3f(0.023+0.007*sq(stepId-1.5),0.018,39.0);
        key = 2.0;
    } else if (g<22.0) {
        var z: f32 = spacing((g-15.0)*2.0)+0.411;
        var light: vec3f = lamp(g-15.0);
        if (j==0.0) {
            center = light+vec3f(-1.071,0.191,0.0);
            extent = vec3f(1.231,0.051,0.047);
        } else if (j==1.0) {
            center = light+vec3f(0.0,0.11,0.0);
            extent = vec3f(0.199,0.089,0.173);
        } else if (j==2.0) {
            center = light;
            extent = vec3f(0.139,0.077,0.117);
            key = 4.0;
        } else if (j<5.0) {
            center = vec3f(-3.891,3.141,z+0.761+(j-3.0)*0.491);
            extent = vec3f(0.041,3.141,0.037);
        } else {
            center = vec3f(-5.491,6.347+(j-5.0)*0.461,z);
            extent = vec3f(0.039,0.041,4.613);
        }
        if (key<3.0) { key=2.0; }
    } else if (g==25.0) {
        // The mitre gate and its iron cap sit beyond the last prop.
        key = 2.0;
        center = vec3f(-3.781+1.26*j,0.597+0.051*a,70.0+0.61*abs(j-3.5));
        extent = vec3f(0.607,0.667,0.41);
        if (j==7.0) {
            center = vec3f(0.0,1.291,70.9);
            extent = vec3f(5.231,0.073,1.117);
        }
    } else if (g==26.0) {
        key = 2.0;
        center = vec3f(-3.991+2.311*j,4.571,75.7+2.431*a);
        extent = vec3f(0.097,4.571,0.089);
        if (j==4.0) {
            center = vec3f(0.0,8.831,76.9);
            extent = vec3f(4.911,0.217,1.231);
        } else if (j>4.0) {
            key = 4.0;
            center = vec3f(-3.071+2.39*(j-5.0),1.439,70.0);
            extent = vec3f(0.121,0.151,0.127);
        }
    } else {
        var id: f32 = g-22.0;
        var origin: vec3f = vec3f(-6.39,9.731+1.317*id,18.311+17.719*id);
        center = origin+vec3f(0.0,0.211,0.0);
        extent = vec3f(0.891,0.751,0.931);
        key = 2.0;
        if (j==1.0) {
            center = origin+vec3f(0.0,-0.539,0.0);
            extent = vec3f(1.191,0.081,1.231);
        }
        if (j==2.0) {
            center = origin+vec3f(0.0,1.019,0.0);
            extent = vec3f(1.031,0.109,1.131);
        }
        if (j>2.0) {
            key = 4.0;
            center = origin+vec3f(-0.621+0.31*(j-3.0),0.519,-0.933);
            extent = vec3f(0.119,0.211,0.039);
        }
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
