// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rootTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }

// Radially competing leaders bifurcate into upward-seeking branchlets.
// Cache rod centers and radii in world space. Adjacent forks share joints.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(floor(pixel.y));
    var base: vec4f = textureLoad(rootTex,vec2i(0,i),0);
    var gene: vec4f = textureLoad(rootTex,vec2i(1,i),0);
    var j: f32 = floor(pixel.x/2.0);
    var stem: f32 = floor(j/8.0);
    var shoot: f32 = j-8.0*stem;
    var id: vec2f = vec2f(f32(i),stem);
    var a: f32 = stem*2.39996+6.28*gene.x;
    var b: f32 = hashCell(vec2i(id+vec2f(55.0)));
    var spoke: vec3f = vec3f(cos(a),0.0,sin(a));
    var fork: vec3f = vec3f(-spoke.z,0.0,spoke.x);
    var up: vec3f = vec3f(-0.183*gene.w,0.86,0.0);
    var spread: f32 = sqrt((stem+0.63)/12.0);
    var h: f32 = (1.0-0.43*spread*spread)*(0.849+0.191*b);
    var brush: f32 = smoothstep(0.36,0.79,gene.z);
    var k: f32 = 1.13-0.32*brush;
    var p0: vec3f = up*0.013;
    var axis: vec3f = spoke*spread*(0.76+0.26*b)*k;
    var p1: vec3f = up*(h*0.47)+axis*0.516+fork*((b-0.5)*0.291);
    p1.y *= 0.63+0.48*b;
    var p2: vec3f = up*(h*0.726)+axis*0.895+fork*(b-0.5)*0.17;
    var p3: vec3f = up*h+axis+vec3f(0.0,0.034+0.103*b,0.0);
    var radius: f32 = (0.056+0.029*brush)*(0.83+0.33*b);
    var pointA: vec3f = p0;
    var pointB: vec3f = p1;
    if (shoot>0.5) {
        pointA = p1;
        pointB = p2;
        radius *= 0.681;
    }
    if (shoot>1.5) {
        pointA = p2;
        pointB = p3;
        radius *= 0.77;
    }
    if (shoot>2.5) {
        var f: f32 = hashCell(vec2i(vec2f(j,f32(i)+33.0)));
        var u: f32 = 1.0-4.0*fract(shoot*0.5);
        // Buds start at staggered heights on each fork.
        var rank: f32 = shoot-3.0;
        var e: f32 = 0.14+0.33*rank+0.19*f;
        pointA = mix(p1,p2,min(e,1.0))+max(0.0,e-1.0)*(p3-p2);
        var shootDir: vec3f = fork*(0.09+0.083*f)*u*k+spoke*(0.071+0.131*(b-0.23));
        pointB = pointA+shootDir+up*(0.114+0.122*f)+vec3f(0.0,0.034+0.061*b,0.0);
        radius *= 0.61+0.27*f;
    }
    if (gene.z>=0.235 && gene.z<0.394) {
        // A massive coral grows outward in fused domes from a single head.
        pointA = vec3f(0.0,0.041,0.0);
        pointB = pointA+spoke*spread*0.514;
        pointB.y = 0.23+0.361*sqrt(1.0-spread*spread)+0.093*b;
        radius = 0.177+0.111*b;
        if (stem<1.5) {
            pointB=vec3f(0.0,0.331,0.0);
            radius=0.503;
        }
    }
    if (gene.z<0.235) {
        // Use tilted oblate lobes around a shared stalk.
        var q: f32 = 0.92+0.079*b+0.113*cos(a+gene.x*6.28);
        // Seat the radial lobes in a common plate over the stem.
        pointA = up*0.67;
        pointB = pointA+spoke*(0.279+0.169*b)*q;
        pointB.y += 0.044*b+0.012+0.011*spoke.x;
        if (stem>=6.0) {
            pointB = pointA+spoke*(0.317+0.174*b);
            pointB.y -= 0.119-0.022*b+0.018*spoke.z;
        }
        if (stem>=6.0 && stem<7.0) {
            pointB=pointA-vec3f(0.0,0.112,0.0);
        }
        if (stem>=6.0) { pointB += vec3f(0.217*gene.w,0.0,-0.091); }
        radius = 0.268+0.143*b;
        if (stem>6.5) { radius *= 1.13; }
        if (stem>=6.0 && stem<7.0) { radius = 0.596; }
        if (stem<1.5) {
            pointB = pointA;
            radius = 0.513;
        }
        if (stem<0.5) {
            pointA = vec3f(0.0);
            radius = 0.153;
        }
    }
    if (gene.z<0.235 && stem>=1.5) {
        var tilt: vec2f = (gene.xy-vec2f(0.5))*0.243;
        pointB.y += dot(pointB.xz-pointA.xz,tilt);
    }
    // A ring of fused limestone heads, rooted below the measured shelf.
    if (stem<0.5 && (gene.z>=0.235 || shoot>0.5)) {
        var angle: f32 = shoot*2.39996+gene.x*6.28;
        var f: f32 = hashCell(vec2i(vec2f(shoot,f32(i)+81.0)));
        var outDir: vec3f = vec3f(cos(angle),0.0,sin(angle));
        var shelf: f32 = 0.31+0.151*f;
        pointA = outDir*(shelf*0.47)+vec3f(0.0,-0.192,0.0);
        pointB = outDir*shelf+vec3f(0.0,0.039+0.111*f,0.0);
        radius = 0.161+0.13*(1.0-f)+0.021*b;
        if (shoot<0.5) {
            pointA = vec3f(0.0,-0.41,0.0);
            pointB = vec3f(0.0,0.19,0.0);
            radius = 0.31;
        }
    }
    if (i32(pixel.x)%2==0) { return vec4f(base.xyz+pointA*base.w,radius*base.w); }
    return vec4f(base.xyz+pointB*base.w,(1.0+shoot)/8.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
