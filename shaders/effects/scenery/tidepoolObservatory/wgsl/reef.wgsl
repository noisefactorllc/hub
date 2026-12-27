// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    revolve: f32,
    tide: f32,
    basalt: f32,
    rain: f32,
    patina: f32,
    ember: f32,
    storm: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn tauTime() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn seaLevel() -> f32 { return 0.079*(uniforms.tide-0.5)+0.013*sin(tauTime()*2.0); }

// Shore clusters share the same positions for attachment and shade.
fn shoal(id: f32) -> vec2f {
    if (id>=14.0 && id<32.0) {
        var groupIndex: f32 = floor((id-14.0)/3.0);
        var offset: f32 = id-15.0-3.0*groupIndex;
        var rock: vec2f = vec2f(1.49,-1.93);
        if (groupIndex==1.0) { rock = vec2f(-0.71,-1.91); }
        if (groupIndex==2.0) { rock = vec2f(-1.43,-3.87); }
        if (groupIndex==3.0) { rock = vec2f(1.44,-4.53); }
        if (groupIndex==4.0) { rock = vec2f(-1.92,-6.68); }
        if (groupIndex==5.0) { rock = vec2f(0.57,-7.93); }
        var arc: f32 = 2.39996*groupIndex;
        var axis: vec2f = vec2f(cos(arc),sin(arc));
        return rock+0.159*offset*axis+0.079*sin(3.731*id)*vec2f(-axis.y,axis.x);
    }
    var group: f32 = floor(id/3.0);
    var off: f32 = id-group*3.0;
    var base: vec2f = vec2f(-0.271,1.791);
    if (group==1.0) { base = vec2f(0.011,2.931); }
    if (group==2.0) { base = vec2f(2.031,2.119); }
    if (group==3.0) { base = vec2f(2.271,3.713); }
    if (id==12.0) { base = vec2f(0.311,4.731); }
    return base+vec2f(0.091*sin(3.731*id),0.149*(off-1.0));
}
fn atlas(p: vec2f) -> vec4f {
    var cell: vec2f = ((p+vec2f(7.0,1.0))/vec2f(14.0,15.0))*768.0-vec2f(0.5);
    var q: vec2f = clamp(cell,vec2f(0.0,-640.0),vec2f(1022.991,766.991));
    var a: vec2i = vec2i(floor(q))+vec2i(0,640);
    var f: vec2f = fract(q);
    var x: vec4f = mix(textureLoad(bedTex,a,0),textureLoad(bedTex,a+vec2i(1,0),0),f.x);
    var y: vec4f = mix(textureLoad(bedTex,a+vec2i(0,1),0),textureLoad(bedTex,a+vec2i(1,1),0),f.x);
    return mix(x,y,f.y);
}

fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.x);
    var k: f32 = f32(i);
    var j: f32 = f32(i%80);
    var bedId: f32 = floor(k/80.0);
    var u: f32 = hashCell(vec2i(vec2f(k,11.0)));
    var v: f32 = hashCell(vec2i(vec2f(k,97.0)));
    var r: f32 = hashCell(vec2i(vec2f(k,39.0)));
    var t: f32 = tauTime();
    var az: f32 = j*2.39996+0.19*r;
    var ring: f32 = 0.027*sqrt(j);
    var base: vec2f = shoal(bedId);
    var q: vec2f = base+ring*vec2f(cos(az),sin(az))*vec2f(0.731,1.0);
    var height: f32 = atlas(q).x;
    var p: vec3f = vec3f(q.x,height-0.0051,q.y);
    var radius: f32 = 0.009+0.017*u*u;
    var kind: f32 = step(0.63,v);
    var axis: vec3f = normalize(vec3f(1.111+0.67*cos(az),0.69+0.19*v,-0.731+0.819*sin(az)));
    var len: f32 = radius*(2.817-1.871*kind);
    if (bedId==13.0 || bedId>=32.0) {
        var foot: vec2f = vec2f(0.317,2.331);
        if (j>=40.0) { foot = vec2f(2.053,3.171); }
        if (bedId==32.0) {
            foot = vec2f(-0.57,-1.763);
            if (j>=40.0) { foot = vec2f(1.057,-2.265); }
        }
        if (bedId==33.0) {
            foot = vec2f(-1.011,-3.517);
            if (j>=40.0) { foot = vec2f(-2.217,-4.41); }
        }
        if (bedId==34.0) {
            foot = vec2f(3.719,-4.463);
            if (j>=40.0) { foot = vec2f(4.41,-5.137); }
        }
        if (bedId==35.0) {
            foot = vec2f(-1.511,-6.517);
            if (j>=40.0) { foot = vec2f(-0.17,-8.13); }
        }
        var root: vec3f = vec3f(foot.x,max(seaLevel()-0.017,atlas(foot).x),foot.y);
        var phi: f32 = az+0.11*sin(t+3.19*k);
        var tilt: f32 = 0.71*sin(1.31*j+t)+0.171*cos(2.0*t-phi);
        var dir: vec3f = vec3f(cos(phi),0.0,sin(phi));
        var side: vec3f = vec3f(-dir.z*cos(tilt),sin(tilt),dir.x*cos(tilt));
        var up: vec3f = cross(side,dir);
        var reach: f32 = 0.19+0.261*v+0.039*sin(2.0*t+j);
        var tip: vec2f = root.xz+reach*dir.xz;
        var end: f32 = (max(seaLevel()+0.003,atlas(tip).x+0.011)-root.y)/up.y+0.039*u*u;
        var bend: f32 = 0.011+0.069*r*r+0.011*sin(t+phi);
        var halfAxis: vec3f = dir*(reach*0.5);
        if (pixel.y<1.0) { return vec4f(root+halfAxis,reach); }
        if (pixel.y<2.0) { return vec4f(dir,end); }
        if (pixel.y<3.0) {
            var envelope: vec3f = abs(halfAxis)+abs(up)*(abs(end)+bend)+abs(side)*0.081;
            return vec4f(envelope,3.0);
        }
        return vec4f(side,bend);
    }
    if (pixel.y<1.0) { return vec4f(p+axis*len*0.53,radius); }
    if (pixel.y<2.0) { return vec4f(axis,len); }
    return vec4f(abs(axis)*len+vec3f(radius),kind);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
