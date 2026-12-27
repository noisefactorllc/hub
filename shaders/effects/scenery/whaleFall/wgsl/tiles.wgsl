// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    erosion: f32,
    vents: f32,
    current: f32,
    plumes: f32,
    sunlight: f32,
    focus: f32,
    snow: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var faunaTex: texture_2d<f32>;

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn whaleView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = tau();
    var z: f32 = 3.091*uniforms.approach-0.49;
    var x: f32 = 0.964*(uniforms.travel-0.29)+0.137*sin(2.0*t)-0.101*z;
    return vec3f(x,0.931+0.672*uniforms.altitude+0.057*sin(3.0*t),z);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.8);
    eye = clamp(eye,vec3f(-6.0,0.7,-10.0),vec3f(6.0,8.0,22.0));
    // Keep a low lens outside the port-side chimney.
    var abeam: f32 = (1.0-smoothstep(1.61,3.17,abs(eye.z-10.05)))*(1.0-smoothstep(5.57,6.77,eye.y));
    eye.x = max(eye.x,-6.0+1.04*abeam);
    var axis: f32 = 3.931*cos(0.143*eye.z+0.271)-2.031;
    var slope: f32 = -0.024*eye.z+0.127*sin(1.237*eye.z);
    var bank: f32 = smoothstep(1.59,4.31,abs(eye.x-axis+0.111*eye.z));
    eye.y = mix(eye.y,max(eye.y,slope+0.541+0.741*bank),whaleView());
    return eye;
}
fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}
fn sq(a: f32) -> f32 { return a*a; }
fn spine(z: f32) -> f32 {
    return 3.931*cos(0.143*z+0.271)-2.031;
}
fn trench(z: f32) -> f32 {
    return -0.024*z+0.127*sin(1.237*z);
}
// The quarter ellipse is contained in a chain of chords expanded
// by their sagitta, the blade width and the furthest hit tolerance.
// Project the shear along with the thickness onto each tile plane.
fn archMask(lo: vec2f, hi: vec2f, eye: vec3f) -> f32 {
    var mask: u32 = 0u;
    for (var i: i32 = 0; i < 24; i++) {
        var f: f32 = f32(i);
        var k: f32 = f32(i/2);
        var side: f32 = fract(f*0.5)*4.0-1.0;
        var a: f32 = hashCell(vec2i(vec2f(f,22.0)));
        var b: f32 = hashCell(vec2i(vec2f(f,32.0)));
        var z: f32 = 3.411+3.71*k+0.461*b;
        if (i == 0) { z -= 0.547; }
        if (i == 1) { z += 1.439; }
        var bend: f32 = 0.114*(a-0.5);
        var lean: f32 = 0.269+0.264*b;
        var shrink: f32 = 1.0-0.029*k;
        var r: f32 = 0.274+0.136*a;
        if (i == 0) { r = 0.493; }
        var x: f32 = spine(z)*0.627;
        var shatter: f32 = 0.131+0.626*sq(a);
        if (i == 0) { shatter = 0.113; }
        if (i == 1) { shatter = 0.711; }
        if (i == 2) { shatter = 0.159; }
        if (i == 3) { shatter = 0.318; }
        var shape: vec4f = vec4f(shrink*(3.49+0.671*a),shrink*(3.861+0.416*b),shatter,r*shrink);
        var shear: vec2f = vec2f(bend,lean);
        var origin: vec3f = vec3f(x,trench(z)-0.231,z)-eye;
        var arm: vec2f = vec2f(side*shape.x,shape.y);
        var width: f32 = shape.w*1.39+0.11;
        var span: f32 = 1.117*shape.w+width*(abs(bend)+lean);
        var low: vec2f = vec2f(width)+abs(lo)*span;
        var high: vec2f = vec2f(width)+abs(hi)*span;
        var v: vec2f = vec2f(1.0,0.0);
        var p: vec3f = origin+vec3f(arm.x,0.0,arm.x*bend);
        for (var j: i32 = 0; j < 5; j++) {
            v = 0.9510565163*v+0.3090169944*vec2f(-v.y,v.x);
            var tip: vec2f = arm*v;
            var q: vec3f = origin+vec3f(tip,dot(tip,shear));
            var fromEdge: vec2f = max(p.xy-lo*p.z,q.xy-lo*q.z)+low;
            var toEdge: vec2f = max(hi*p.z-p.xy,hi*q.z-q.xy)+high;
            if (min(min(fromEdge.x,fromEdge.y),min(toEdge.x,toEdge.y)) >= -0.0001) {
                mask = mask | (1u << u32(i));
                break;
            }
            if (v.x < shape.z) { break; }
            p = q;
        }
    }
    return f32(mask);
}

// Conservative local bounds around the centrum, transverse processes
// and dorsal blade in each segment. Keep the original march steps in
// every partly visible tile, even where the plane crosses the eye.
fn spineExtent(lo: vec2f, hi: vec2f, eye: vec3f) -> vec2f {
    var first: f32 = 101.0;
    var last: f32 = -1.0;
    for (var i: i32 = 0; i < 31; i++) {
        var id: f32 = f32(i)-1.0;
        var z: f32 = (id+0.5)*1.138;
        if (z+0.57 < eye.z) { continue; }
        var c: vec3f = vec3f(spine(z),trench(z)+0.037+0.057*cos(z*0.918),z)-eye;
        for (var j: i32 = 0; j < 2; j++) {
            var mid: vec2f = c.xy+vec2f(0.0,0.017);
            var r: vec2f = vec2f(1.451,0.611);
            if (j==1) { mid.y += 0.861; r = vec2f(0.689,0.581); }
            var lower: vec2f = mid-lo*c.z+r+0.57*abs(lo);
            var upper: vec2f = hi*c.z-mid+r+0.57*abs(hi);
            if (min(min(lower.x,lower.y),min(upper.x,upper.y)) >= -0.0001) {
                first = min(first,c.z-0.571);
                last = max(last,c.z+0.571);
            }
        }
    }
    return vec2f(first,last);
}

fn tileFrame(v: vec3f, axis: i32, side: i32) -> vec3f {
    var p: vec3f = v;
    if (axis==1) { p=v.yzx; }
    if (axis==2) { p=v.zxy; }
    if (side==1) { p.z=-p.z; }
    return p;
}

// Project an expanded line segment against the four tile planes.
// Testing the two radii separately keeps the plume volume conservative.
fn tileCross(p: vec3f, q: vec3f, r: f32, s: f32, lo: vec2f, hi: vec2f, a: vec2f, b: vec2f) -> bool {
    if (max(p.z+r,q.z+s)<0.0) { return false; }
    var below: vec2f = max(p.xy-lo*p.z+a*r,q.xy-lo*q.z+a*s);
    var above: vec2f = max(hi*p.z-p.xy+b*r,hi*q.z-q.xy+b*s);
    return min(min(below.x,below.y),min(above.x,above.y))>= -0.0001;
}

fn signedTiles(pixel: vec2f) -> vec4f {
    if (pixel.y>=72.0 || whaleView()<=0.0) { return vec4f(0.0); }
    var page: i32 = i32(pixel.x-672.0)/48;
    var block: vec2f = floor(pixel/24.0);
    var axis: i32 = i32(block.y);
    var side: i32 = i32(block.x)%2;
    var lo: vec2f = (floor(pixel)-24.0*block)/12.0-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0/12.0);
    var a: vec2f = sqrt(vec2f(1.0)+lo*lo);
    var b: vec2f = sqrt(vec2f(1.0)+hi*hi);
    var bins: vec4f = vec4f(0.0);
    var eye: vec3f = camera();
    for (var k: i32 = 0; k<4; k++) {
        var bits: u32 = 0u;
        if (page==12) {
            for (var j: i32 = 0; j<8; j++) {
                var index: i32 = k*8+j;
                var i: i32 = 480+6*(index%16)+576*(index/16);
                var base: vec3f = textureLoad(faunaTex,vec2i(1,i),0).xyz-eye;
                var p: vec3f = tileFrame(base,axis,side);
                var q: vec3f = tileFrame(base+vec3f(-0.781,11.0,0.0),axis,side);
                if (tileCross(p,q,0.57,4.911,lo,hi,a,b)) { bits=bits | (1u<<u32(j)); }
            }
        } else {
            for (var j: i32 = 0; j<24; j++) {
                var i: i32 = page*96+k*24+j;
                var root: vec4f = textureLoad(faunaTex,vec2i(0,i),0);
                var tip: vec4f = textureLoad(faunaTex,vec2i(1,i),0);
                var p: vec3f = tileFrame(root.xyz-eye,axis,side);
                var q: vec3f = tileFrame(tip.xyz-eye,axis,side);
                var width: f32 = 1.36*max(root.w,tip.w);
                if (page%6<2) { width=2.21*tip.w; }
                if (tileCross(p,q,width,width,lo,hi,a,b)) { bits=bits | (1u<<u32(j)); }
            }
        }
        bins[k]=f32(bits);
    }
    return bins;
}

fn draw(pixel: vec2f) -> vec4f {
    if (pixel.x>=672.0) { return signedTiles(pixel); }
    if (pixel.x<576.0 && whaleView()>=1.0) { return vec4f(0.0); }
    var page: i32 = i32(floor(pixel.x/96.0));
    var lo: vec2f = (floor(pixel)-vec2f(96.0*f32(page)+48.0,40.0))*0.03125;
    var hi: vec2f = lo+vec2f(0.03125);
    if (lo.x < -1.499) { lo.x = -99.0; }
    if (hi.x > 1.499) { hi.x = 99.0; }
    if (lo.y < -1.249) { lo.y = -99.0; }
    if (hi.y > 1.249) { hi.y = 99.0; }
    var a: vec2f = sqrt(vec2f(1.0)+lo*lo);
    var b: vec2f = sqrt(vec2f(1.0)+hi*hi);
    var bins: vec4f = vec4f(0.0);
    var eye: vec3f = camera();
    if (page == 6) { return vec4f(archMask(lo,hi,eye),spineExtent(lo,hi,eye),0.0); }
    for (var k: i32 = 0; k < 4; k++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j < 24; j++) {
            var i: i32 = page*96+k*24+j;
            var root: vec4f = textureLoad(faunaTex,vec2i(0,i),0);
            var r: vec3f = root.xyz-eye;
            var s: vec3f = textureLoad(faunaTex,vec2i(1,i),0).xyz-eye;
            var width: f32 = 1.36*root.w;
            if (i < 192) { width = root.w*9.12; }
            var below: vec2f = max(r.xy-lo*r.z,s.xy-lo*s.z)+a*width;
            var above: vec2f = max(hi*r.z-r.xy,hi*s.z-s.xy)+b*width;
            if (min(min(below.x,below.y),min(above.x,above.y)) >= -0.0001) {
                bits = bits | (1u << u32(j));
            }
        }
        bins[k] = f32(bits);
    }
    return bins;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
