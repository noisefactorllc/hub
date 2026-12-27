// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    turquoise: f32,
    sunlight: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn phase() -> f32 { return fract(uniforms.time)*6.28318530718; }

fn draw(pixel: vec2f) -> vec4f {
    var groupId: i32 = i32(pixel.y)/2;
    var i: i32 = i32(pixel.x);
    var k: f32 = f32(i);
    var g: f32 = f32(groupId);
    var v: f32 = floor(pixel.y)-2.0*g;
    var t: f32 = phase();
    var a: f32 = hashCell(vec2i(vec2f(k,g)));
    var b: f32 = hashCell(vec2i(vec2f(k,g+43.0)));
    var c: f32 = hashCell(vec2i(vec2f(k,g+91.0)));
    var r: f32 = 0.0;
    var p: vec3f = vec3f(0.0);
    if (groupId==0) {
        var u: f32 = (k+0.47+0.061*v)/80.0;
        var sag: f32 = sin(3.1415926*fract(4.0*u));
        var x: f32 = -3.917+6.072*u;
        p = vec3f(x,3.911-0.541*sag,3.127+1.804*u+0.079*sag*sin(2.0*t+4.171*u));
        p.y += 0.057*(a-0.5);
        r = 0.119+0.037*c;
    } else if (groupId==1) {
        var strand: f32 = floor(k/20.0);
        var u: f32 = (f32(i%20)+v)/20.0;
        var root: f32 = (strand+0.5)*0.25;
        var x: f32 = -3.917+6.072*root;
        var h: f32 = 0.521+0.171*cos(strand*2.69);
        p = vec3f(x+0.091*u*cos(t+strand),3.37-h*u,3.127+1.804*root+0.079*sin(2.0*t+4.171*root)+0.081*u*sin(t+strand));
        r = (0.052+0.023*b)*(1.0-0.73*smoothstep(0.811,1.0,u));
    } else if (groupId<6) {
        var tier: f32 = floor((g-2.0)*0.5);
        var side: f32 = f32(groupId%2)*2.0-1.0;
        var u: f32 = (k+v)/80.0;
        var sag: f32 = sin(3.1415926*fract(8.0*u));
        p = vec3f(side*(5.293+1.191*tier)-side*sag*(0.139+0.061*cos(t+g)),2.911+2.691*tier-0.451*sag,2.771+15.177*u);
        r = 0.121+a*0.037;
        if (side>0.0 && tier==0.0) { p.x -= 0.091; }
    } else if (groupId<8) {
        var u: f32 = (k+v)/80.0;
        var sag: f32 = sin(3.1415926*fract(6.0*u));
        p = vec3f((u-0.5)*7.811,3.779+3.211*(g-6.0)-0.397*sag,16.221-0.067*sag*(1.0+sin(t+g)));
        r = 0.081+0.017*b;
    } else if (groupId==8) {
        var u: f32 = floor(k/8.0);
        var angle: f32 = 6.283185*(hashCell(vec2i(vec2f(u,3.0)))+0.071*cos(t+u));
        p = vec3f(-0.071+2.113*cos(u*2.41),0.011,3.491+u*1.26);
        if (u==0.0) { p = vec3f(0.731,0.011,3.831); }
        p += vec3f(0.157*cos(t+u)+cos(angle+a*6.28)*b*0.431,0.007*sin(t*3.0+k)+0.003*v,0.211*sin(t+u)+sin(angle+a*6.28)*b*0.431);
        r = 0.034+0.051*c;
    } else if (groupId==9) {
        var j: f32 = floor(k/20.0);
        r = 0.023+0.039*pow(c,2.0);
        p = vec3f(-3.161+0.791*j+0.611*a,1.047-0.199*(j+1.0)+r*0.117,mix(1.401,4.311-0.633*j,b));
        if (j==0.0 && length(p.xz-vec2f(-2.751,2.857))<0.357) { p.z += 0.631; }
        if (i==0 || i==1) {
            r = 0.107-0.017*k;
            p = vec3f(-3.091+0.193*k,0.848+r*0.683,2.383-0.169*k);
        }
        p.y += 0.001*v;
    } else if (groupId==18 || groupId==19) {
        var u: f32 = (k+0.479+v*0.059)/80.0;
        var side: f32 = -1.0+2.0*(g-18.0);
        var sag: f32 = sin(3.1415926*fract(8.0*u));
        p = vec3f(side*(5.113-0.041*cos(t+u)),2.819-0.691*sag,2.771+15.177*u);
        r = 0.091+0.039*c;
    } else if (groupId==20) {
        var j: f32 = floor(k/20.0);
        var u: f32 = (f32(i%20)+0.451+v*0.051)/20.0;
        var x: f32 = -3.811+0.059*sin(t+3.11*u)+0.109*j;
        var y: f32 = 3.897-u*(1.411+0.479*cos(j*5.71));
        p = vec3f(x,y,2.851+0.061*cos(j+u*4.31));
        if (j>1.0) { p = vec3f(1.943+0.091*cos(t+u*7.11+j),3.913-1.873*u,4.537+0.091*j); }
        r = (0.077+0.031*a)*(1.0-0.53*smoothstep(0.891,1.0,u));
    } else {
        var u: f32 = (g-10.0)/8.0;
        var base: vec3f = vec3f(-6.171+0.531*cos(g*4.11),4.083,14.119+0.37*sin(4.11*g));
        var elbow: vec3f = vec3f(-5.211+0.511*cos(g),8.191+0.63*sin(g),13.911+0.53*cos(g*31.0));
        var aim: vec3f = vec3f(-7.317+6.011*u,7.971+3.917*cos(u*9.17+3.117),13.417+1.3*sin(18.31*u));
        aim.y = max(6.631+0.397*cos(u*31.0),aim.y+1.317);
        var unit: f32 = floor((k-2.0)/13.0);
        var branch: vec3f = mix(elbow,aim,0.471+unit*0.101);
        var tip: vec3f = branch+vec3f(1.17*cos(unit*11.71+g)-0.197,0.831*sin(unit*3.91+g),0.831*cos(unit+g));
        if (i==0) {
            p = mix(base,elbow,v);
            r = 0.259-0.113*v;
        } else if (i==1) {
            p = mix(elbow,aim,v);
            r = 0.121-0.099*v;
        } else if ((i-2)%13==0) {
            p = mix(branch,tip,v);
            r = 0.057-0.033*v;
        } else if ((i-2)%13==2) {
            p = tip+vec3f(0.131*cos(g+t),-1.671-1.417*a,0.179*sin(t+k))*v;
            r = 0.031-0.019*v;
        } else {
            p = mix(branch,tip,0.391+0.611*a)+v*vec3f(0.741*cos(b*6.28)+0.071*cos(2.0*t+k),0.471*(c-0.411),0.879*sin(b*6.28));
            r = mix(0.507,0.233,v);
        }
    }
    return vec4f(p,r);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
