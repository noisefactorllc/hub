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
    orbHeight: f32,
    orbit: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn tau() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }

fn camera() -> vec3f {
    var a: f32 = tau();
    return vec3f(2.631*(uniforms.travel-0.5)+0.451*sin(2.0*a),1.071+1.141*uniforms.altitude,3.271*(uniforms.approach-0.5));
}
fn source() -> vec3f {
    return vec3f(0.513,4.141+1.971*uniforms.orbHeight,13.1);
}
fn viewRay(uv: vec2f) -> vec3f {
    var phase: f32 = tau();
    var tall: f32 = 1.0-smoothstep(0.61,1.37,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.201);
    film = turn(film,0.017*sin(phase)+0.017*sin(3.0*phase));
    var offset: vec3f = source()-camera();
    var yaw: f32 = atan2(offset.x,offset.z)-0.193+0.211*tall+0.045*sin(phase)+0.057*sin(2.0*phase);
    var pitch: f32 = atan2(offset.y,length(offset.xz))-0.117-0.051*tall;
    var yz: vec2f = turn(vec2f(film.y,0.989-0.369*tall),-pitch);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-yaw);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

fn floorAt(p: vec2f) -> f32 {
    var pixel: vec2f = clamp(p/0.084+vec2f(319.5,85.5),vec2f(0.0),vec2f(638.999,510.999));
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).r,textureLoad(landTex,i+vec2i(1,0),0).r,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).r,textureLoad(landTex,i+vec2i(1,1),0).r,f.x),f.y);
}

// Store one frame per cut stone, keeping the geometry fixed to the
// benches while the equatorial rubble rotates around the light.
fn draw(pixel: vec2f) -> vec4f {
    var id: i32 = i32(pixel.y);
    var t: f32 = tau();
    var s: f32 = floor(pixel.y);
    var a: f32 = hashCell(vec2i(vec2f(s,3.0)));
    var b: f32 = hashCell(vec2i(vec2f(s,7.0)));
    var c: f32 = hashCell(vec2i(vec2f(s,41.0)));
    var d: f32 = hashCell(vec2i(vec2f(s,21.0)));
    var yaw: f32 = 0.0;
    var center: vec3f = vec3f(0.0);
    var axis: vec3f = vec3f(0.0,1.0,0.0);
    var extent: vec3f = vec3f(0.1);
    if (id<288) {
        var level: f32 = floor(s/36.0);
        var sector: f32 = s-level*36.0;
        var angle: f32 = (sector-17.5+0.37*sin(level*1.317)+0.091*(a-0.5))*0.119;
        var seam: f32 = 0.117*sin(angle*7.73+level*1.13)+0.091*cos(17.71*angle)+0.151*(d-0.5);
        var r: f32 = 9.971+level*1.419+seam;
        var mound: f32 = smoothstep(0.193,1.373,abs(angle+0.119));
        var shelf: f32 = 1.283+0.451*mound+0.139*cos(angle*5.713+1.731);
        var top: f32 = shelf*(level+1.0)+0.339*(b-0.531)+0.213*sin(angle*7.73+level);
        var halfH: f32 = 1.157+0.229*c+0.411*mound;
        center = vec3f(r*sin(angle),top-halfH,6.137+r*cos(angle));
        extent = vec3f((0.0717+0.009*b)*r,halfH,1.137+0.317*c);
        yaw = angle+0.137*(a-0.491);
        axis = normalize(vec3f(0.231*(a-0.5),1.0,0.181*(c-0.39)));
    } else if (id<480) {
        var z: f32 = 1.79+12.311*sq(b);
        var side: f32 = 2.0*step(0.5,d)-1.0;
        var x: f32 = side*(0.771+6.81*a);
        var lobe: f32 = smoothstep(0.417,5.37,abs(x-0.717));
        var radius: f32 = 0.031+0.117*c+0.557*sq(sq(c))*lobe;
        var y: f32 = floorAt(vec2f(x,z))+0.117*radius;
        center = vec3f(x,y,z);
        extent = radius*vec3f(1.21,0.713+0.53*a,0.93);
        if (id==288) { center = vec3f(-4.931,0.639,4.117); extent = vec3f(1.517,1.471,1.173); }
        if (id==289) { center = vec3f(3.017,0.053,4.917); extent = vec3f(1.17,1.039,0.837); }
        if (id==290) { center = vec3f(-5.937,1.137,5.217); extent = vec3f(1.43,1.289,1.11); }
        if (id==291) { center = vec3f(6.317,1.17,10.331); extent = vec3f(1.917,0.787,1.37); }
        if (id==292) { center = vec3f(-4.711,0.231,6.731); extent = vec3f(1.437,0.839,1.219); }
        if (id>=293 && id<332) {
            var x0: f32 = -3.27-2.81*b;
            var z0: f32 = 3.731-0.217*x0+1.77*(d-0.5);
            var radius0: f32 = 0.147+0.429*a;
            center = vec3f(x0,floorAt(vec2f(x0,z0))+radius0*0.231,z0);
            extent = vec3f(0.641,1.511,0.77)*radius0;
        }
        yaw = 6.2831853*d;
        axis = normalize(vec3f(0.971*(a-0.5),0.537,1.271*(b-0.5)));
        if (id>=332 && id<349) {
            var x0: f32 = -3.01-2.316*b;
            var z0: f32 = 3.51+0.73*d;
            var height: f32 = 0.279+0.671*a;
            center = vec3f(x0,floorAt(vec2f(x0,z0))+0.239*height,z0);
            extent = vec3f(0.219,1.0,0.297)*height;
            axis = normalize(vec3f(-0.47+0.31*d,0.93,0.317*c));
        }
    } else {
        var lane: f32 = floor((s-480.0)/96.0);
        var index: f32 = s-480.0-lane*96.0;
        var angle: f32 = (index+0.73*(b-0.5))*0.065449847+t+0.891*(uniforms.orbit-0.819)+0.271*lane;
        var radius: f32 = 5.173+0.279*lane+0.397*(d-0.5);
        var rock: f32 = 0.016+0.027*sq(a)+0.043*c;
        if (lane<0.5) { rock += 0.091*sq(sq(c)); }
        if (lane>1.5) { rock *= 0.683; }
        if (lane>2.5) { rock = 0.019+0.027*c; }
        if (id==480 || id==509 || id==549) { rock = 0.169; }
        var delta: vec3f = vec3f(sin(angle)*radius,-1.439+0.057*sin(angle+0.131)+0.141*(a-0.5),-cos(angle)*radius);
        delta.y += 0.081*delta.z+0.029*lane+0.059*sin(t+3.731*b);
        center = source()+delta;
        extent = vec3f(1.137+0.531*a,0.737+0.341*c,0.841+0.57*d)*rock;
        yaw = angle+6.17*a+1.213*sin(t+3.71*d);
        axis = normalize(vec3f(cos(2.0*t+b*6.71),0.471+0.39*d,sin(2.0*t+b*6.71)));
    }
    var right: vec3f = normalize(cross(axis,vec3f(sin(yaw),0.0,cos(yaw))));
    var front: vec3f = cross(right,axis);
    if (pixel.x<1.0) { return vec4f(center,c); }
    if (pixel.x<2.0) { return vec4f(right,extent.x); }
    if (pixel.x<3.0) { return vec4f(axis,extent.y); }
    return vec4f(front,extent.z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
