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
    scan: f32,
    ion: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;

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

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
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
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn loopTime() -> f32 { return 6.28318530718*fract(uniforms.time); }

// Store world-space endpoints once. The front and rear intersections
// use the same feed, braces, maintenance deck and trailing wires.
fn rimPoint(angle: f32, rn: f32, hub: vec3f, right: vec3f, up: vec3f, axis: vec3f, offset: f32) -> vec3f {
    return hub+rn*(right*cos(angle)+up*sin(angle))+axis*(0.3320053*rn*rn+offset);
}
fn draw(pixel: vec2f) -> vec4f {
    var d: i32 = i32(pixel.y)/160;
    var id: i32 = i32(pixel.y)%160;
    var t: f32 = loopTime();
    var one: vec4f = textureLoad(poseTex,vec2i(0,d),0);
    var aim: vec4f = textureLoad(poseTex,vec2i(1,d),0);
    var base: vec4f = textureLoad(poseTex,vec2i(3,d),0);
    var axis: vec3f = aim.xyz;
    var right: vec3f = textureLoad(poseTex,vec2i(2,d),0).xyz;
    var up: vec3f = cross(axis,right);
    var hub: vec3f = (one.xyz-base.xyz)/one.w;
    var a: vec3f = vec3f(0.0);
    var b: vec3f = vec3f(0.0);
    var width: f32 = 0.0097;
    var kind: f32 = 1.0;
    var pi2: f32 = 6.28318530718;
    var f: f32 = f32(id);
    var phi: f32 = pi2*(f*0.25+0.125);
    var v: vec3f = vec3f(cos(phi),0.0,sin(phi));
    if (id<4) {
        a = rimPoint(phi,0.851,hub,right,up,axis,0.0);
        b = hub+axis*0.793;
        width = 0.0141;
    } else if (id<8) {
        a = vec3f(0.0,0.773,0.0)+v*0.127;
        b = hub-axis*0.146+(right*cos(phi)+up*sin(phi))*0.173;
        width = 0.033;
    } else if (id<12) {
        a = v*0.493+vec3f(0.0,0.311,0.0);
        b = v*0.119+vec3f(0.0,0.711,0.0);
        width = 0.0241;
    } else if (id<32) {
        var side: i32 = (id-12)/5;
        var n: i32 = (id-12)%5;
        var theta: f32 = f32(side)*1.57079633+0.231;
        var edge: vec3f = vec3f(cos(theta),0.0,sin(theta));
        var across: vec3f = vec3f(-edge.z,0.0,edge.x);
        var deck: vec3f = 0.436*edge+vec3f(0.0,0.319,0.0);
        var height: f32 = 0.209;
        if (n<3) {
            a = deck+0.436*across*(f32(n)-1.0);
            b = a+vec3f(0.0,height,0.0);
        } else {
            deck.y += height*(0.56+0.44*f32(n-3));
            a = deck-across*0.438;
            b = deck+across*0.438;
        }
        width = 0.0057;
    } else if (id<48) {
        var y: f32 = 0.036*f32(id-34)-0.013;
        var tr: vec3f = vec3f(0.974,0.0,0.229);
        var p: vec3f = tr*0.179+vec3f(0.229,0.0,-0.974)*0.487;
        if (id<34) {
            a = p+tr*((f-32.5)*0.151);
            b = a+vec3f(0.0,0.532,0.0);
        } else {
            a = p+vec3f(0.0,y,0.0)-tr*0.08;
            b = a+tr*0.16;
        }
        width = 0.0053;
    } else if (id<88) {
        var k: f32 = f32((id-48)/8);
        var angle: f32 = 3.469+0.591*k;
        var end: vec3f = rimPoint(angle,0.991,hub,right,up,axis,-0.087);
        var back: vec3f = hub-axis*0.247;
        if (id<64 || id>=80) {
            back = rimPoint(angle+0.531,0.991,hub,right,up,axis,-0.087);
        }
        var j: f32 = f32(id%8)*0.125;
        var l: f32 = j+0.125;
        var sag: vec3f = vec3f(0.034*cos(t+2.527*k),-0.114-0.137*hashCell(vec2i(vec2f(k,13.0))),0.0);
        a = mix(back,end,j)+sag*(4.0*j*(1.0-j));
        b = mix(back,end,l)+sag*(4.0*l*(1.0-l));
        kind = 5.0;
        width = 0.00363;
    } else if (id<104) {
        var bunch: f32 = floor(f32(id-88)*0.25);
        var r: f32 = hashCell(vec2i(vec2f(bunch,f32(d))));
        var angle: f32 = 4.093+0.446*bunch+0.091*r;
        var root: vec3f = rimPoint(angle,0.991,hub,right,up,axis,-0.087);
        var u: f32 = f32(id%4)*0.25;
        var l: f32 = u+0.25;
        var x: f32 = 0.036*cos(t+bunch*1.37)-0.029;
        var droop: vec3f = vec3f(x,-0.049-0.119*sq(r),0.014*r);
        a = root+droop*u+0.013*u*vec3f(sin(6.13*u+bunch+t),0.0,cos(3.13*u+bunch));
        b = root+droop*l+0.013*l*vec3f(sin(6.13*l+bunch+t),0.0,cos(3.13*l+bunch));
        width = 0.00213+(0.00361+0.001*r)*sq(1.0-u);
        kind = 6.0;
    } else if (id<152) {
        var j: i32 = id-104;
        var angle: f32 = f32(j%24)*pi2/24.0;
        var ring: f32 = 0.541;
        if (j>=24) { ring = 0.991; }
        a = rimPoint(angle,ring,hub,right,up,axis,0.0);
        b = rimPoint(angle-0.131,ring,hub,right,up,axis,-0.087);
        width = 0.0063;
    } else if (id<156) {
        a = rimPoint(phi,0.467,hub,right,up,axis,0.0);
        b = hub+0.291*axis;
        width = 0.0087;
    } else if (id==156) {
        a = hub+axis*0.701;
        b = hub+axis*0.869;
        width = 0.041;
    } else if (id==157) {
        a = hub+axis*0.869;
        b = hub+axis*0.896;
        width = 0.0131;
        kind = 4.0;
    } else if (id==158) {
        a = hub+axis*0.896;
        b = a+axis*0.096;
        width = 0.005;
    } else {
        a = hub-axis*0.253;
        b = hub+axis*0.121;
        width = 0.191;
        kind = 7.0;
    }
    if (pixel.x<1.0) { return vec4f(base.xyz+a*one.w,width*one.w); }
    return vec4f(base.xyz+b*one.w,kind);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
