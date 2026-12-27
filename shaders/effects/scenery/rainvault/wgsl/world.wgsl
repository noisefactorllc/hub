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
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var solarTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;
@group(0) @binding(5) var visibilityTex: texture_2d<f32>;
@group(0) @binding(6) var peakTex: texture_2d<f32>;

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

@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn rainView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    return vec3f(0.791*(uniforms.travel-0.5),0.839+0.37*(uniforms.altitude-0.5),1.37*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    // Follow the valley bend as the dolly passes the lower buttresses.
    var bend: f32 = smoothstep(2.08,4.79,-eye.z)*(1.0-smoothstep(7.43,11.12,-eye.z));
    eye.x -= 1.67*bend;
    var z: f32 = clamp(eye.z,-2.1,11.6);
    var center: f32 = 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
    var rise: f32 = smoothstep(0.38,2.18,abs(eye.x-center));
    var outer: f32 = max(1.0-smoothstep(-1.04,-0.66,eye.z),smoothstep(10.3,11.6,eye.z));
    var floorY: f32 = 0.44+0.90*max(outer,rise);
    eye.y = max(eye.y,mix(min(floorY,shotOrigin().y),floorY,rainView()));
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y,0.89),-(0.099+0.033*(uniforms.altitude-0.5)));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.12*(uniforms.travel-0.5)-0.036);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn sun() -> vec3f { return normalize(vec3f(0.613,0.554,1.0)); }

fn candidates(ray: vec3f) -> vec2f {
    if (ray.z <= 0.001) { return vec2f(262143.0,131071.0); }
    var coord: vec2f = (ray.xy/ray.z)/vec2f(0.04,0.05)+vec2f(64.0,32.0);
    if (coord.x < 0.0 || coord.y < 0.0 || coord.x >= 128.0 || coord.y >= 64.0) {
        return vec2f(262143.0,131071.0);
    }
    return textureLoad(visibilityTex,vec2i(coord),0).xy;
}
// Clip the fitted river stones by bedding and oblique joint planes.
// The same cuts apply below the surface and in the canopy shadow pass.
fn joint(side: i32, seed: f32) -> vec4f {
    if (side==0) { return vec4f(0.28,1.0,0.17,0.74+0.18*seed); }
    if (side==1) { return vec4f(0.75,0.17,0.68,0.76+0.19*seed); }
    if (side==2) { return vec4f(-0.69,0.61,-0.51,0.92-0.13*seed); }
    return vec4f(0.38,0.53,-0.84,0.97-0.27*seed);
}
fn brokenStone(p: vec3f, d: vec3f, entry: f32, exitT: f32, seed: f32) -> vec2f {
    var slab: vec2f = vec2f(entry,exitT);
    for (var j: i32 = 0; j<4; j++) {
        var cut: vec4f = joint(j,seed);
        var delta: f32 = cut.w-dot(cut.xyz,p);
        var slope: f32 = dot(cut.xyz,d);
        if (abs(slope)<0.0000001) {
            if (delta<0.0) { return vec2f(1.0,-1.0); }
        } else if (slope<0.0) {
            slab.x = max(slab.x,delta/slope);
        } else {
            slab.y = min(slab.y,delta/slope);
        }
    }
    return slab;
}

// A half turn follows the upstream channel. On the flanks each set of
// buttresses, ribs and roots is translated along with its parent trunk.
fn treeOffset(g: i32) -> vec3f {
    if (g==0 || g==32 || (g>=10 && g%2==0)) { return vec3f(-1.89,0.0,-6.08); }
    if (g==1 || g>=10) { return vec3f(-0.98,0.0,-5.351); }
    if (g==2) { return vec3f(-6.72,0.0,-9.09); }
    if (g==3) { return vec3f(1.09,0.0,-9.61); }
    return vec3f(10.161,0.0,-16.917);
}

fn trace(viewOrigin: vec3f, beam: vec3f, limit: f32, mask: vec2f) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var expanded: bool = rainView()>0.0;
    for (var stand: i32 = 0; stand<3; stand++) {
        if (stand!=0 && !expanded) { break; }
        var eye: vec3f = viewOrigin;
        var ray: vec3f = beam;
        if (stand==1) {
            if (min(eye.z,eye.z+ray.z*best.x)> -2.079) { continue; }
            eye = vec3f(-2.013-eye.x,eye.y,-2.079-eye.z);
            ray = vec3f(-ray.x,ray.y,-ray.z);
        }
        var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
        var groups: u32 = u32(mask.x);
        var remaining: u32 = u32(mask.y);
        if (stand==1) { groups = 262143u; remaining = 32767u; }
        if (stand==2) { groups = 261151u; remaining = 16384u; }
        var baseIndex: i32 = 0;
        for (var stepId: i32 = 0; stepId<35; stepId++) {
            if (groups==0u) {
                if (remaining==0u) { break; }
                groups = remaining;
                remaining = 0u;
                baseIndex = 18;
            }
            var g: i32 = baseIndex + i32(bitcast<u32>(f32(groups & (~groups+1u)))>>23u)-127;
            groups = groups & (groups-1u);
            var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
            var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
            var localEye: vec3f = eye;
            if (stand==1 && g==5) { localEye.x -= 1.95; }
            if (stand==2) { localEye -= treeOffset(g); }
            var t0g: vec3f = (lo.xyz-localEye)*inv;
            var t1g: vec3f = (hi.xyz-localEye)*inv;
            var entry: vec3f = min(t0g,t1g);
            var exitT: vec3f = max(t0g,t1g);
            var start: f32 = max(0.0,max(entry.x,max(entry.y,entry.z)));
            if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
            var activeSet: u32 = 4095u;
            if (stand==0 && (mask.x!=262143.0 || mask.y!=131071.0)) {
                var tile: vec2f = (ray.xy/ray.z)/vec2f(0.04,0.05)+vec2f(64.0,32.0);
                var row: i32 = 64*(1+g/8);
                var words: vec4f = textureLoad(visibilityTex,vec2i(tile)+vec2i(0,row),0);
                activeSet = (u32(words[(g/2)%4]) >> u32(12*(g%2))) & 4095u;
            }
            for (var bit: i32 = 0; bit<12; bit++) {
                if (activeSet==0u) { break; }
                var i: i32 = i32(lo.w)+i32(bitcast<u32>(f32(activeSet & (~activeSet+1u)))>>23u)-127;
                activeSet = activeSet & (activeSet-1u);
                var rel: vec3f = localEye-textureLoad(poseTex,vec2i(0,i),0).xyz;
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                var extent: vec3f = vec3f(u.w,v.w,w.w);
                var a: vec3f = o/extent;
                var b: vec3f = d/extent;
                var scale: f32 = 1.0/dot(b,b);
                var mid: f32 = -dot(a,b)*scale;
                var foot: vec3f = a+b*mid;
                var r2: f32 = 1.0-dot(foot,foot);
                if (r2 <= 0.0) { continue; }
                var halfT: f32 = sqrt(r2*scale);
                var nearT: f32 = mid-halfT;
                var farT: f32 = mid+halfT;
                if (g>=18 && g<32 && nearT<best.x) {
                    var slab: vec2f = brokenStone(foot,b,-halfT,halfT,fract(textureLoad(poseTex,vec2i(0,i),0).w));
                    nearT = mid+slab.x;
                    farT = mid+slab.y;
                }
                if (nearT > 0.0 && nearT < min(farT,best.x)) {
                    best = vec3f(nearT,f32(i),farT-nearT);
                    if (stand!=0) { best.z = -f32(stand); }
                } else if (expanded && nearT<=0.0 && farT>0.0 && farT<best.x) {
                    best = vec3f(farT,f32(i),-f32(stand));
                }
            }
        }
    }
    return best;
}

// Continue the bend by staggering successive upstream sections. Join
// the gravel, moss and water at shared grid vertices so the two passes
// reconstruct the very same surface through each overlap.
fn runnelRow(x: i32, z: i32) -> vec4f {
    var i: i32 = 32+((x-32)%480+480)%480;
    var h: vec4f = textureLoad(landTex,vec2i(i,z),0);
    if (i>480) {
        h = mix(h,textureLoad(landTex,vec2i(i-480,z),0),smoothstep(480.0,511.0,f32(i)));
    }
    return h;
}

fn runnelVertex(cell: vec2i, motion: f32) -> vec4f {
    var x: i32 = cell.x;
    var z: i32 = cell.y;
    if (motion<=0.0 || (x>=32 && x<=480 && z>=0 && z<=384)) {
        return textureLoad(landTex,cell,0);
    }
    if (z<0) {
        x = 352-x;
        z = -z;
    }
    if (z>=448) {
        var section: i32 = (z-128)/320;
        x -= 160*section;
        z -= 320*section;
    }
    var h: vec4f = runnelRow(x,z);
    if (z>384) {
        h = mix(h,runnelRow(x-160,z-320),smoothstep(384.0,447.0,f32(z)));
    }
    if (cell.y<0 && cell.y> -32) {
        h = mix(runnelRow(cell.x,z),h,smoothstep(0.0,32.0,f32(z)));
    }
    if (motion<1.0) {
        var edge: vec2i = clamp(cell,vec2i(0),vec2i(511,447));
        var gap: vec2f = abs(vec2f(cell-edge));
        var fade: f32 = mix(motion,1.0,smoothstep(0.0,32.0,max(gap.x,gap.y)));
        h = mix(textureLoad(landTex,edge,0),h,fade);
    }
    return h;
}

// One bound for both sizes of peak tile, including any reflected,
// staggered or clamped source contributing to a corner.
fn runnelTop(x: i32, z: i32, unit: i32, band: i32) -> f32 {
    var stride: i32 = 32/unit;
    var width: i32 = 480/unit;
    var i: i32 = stride+((x-stride)%width+width)%width;
    var h: f32 = textureLoad(peakTex,vec2i(i,z)*(unit/8),0)[band];
    if (i>=width) {
        h = max(h,textureLoad(peakTex,vec2i(i-width,z)*(unit/8),0)[band]);
    }
    return h;
}

fn runnelBound(cell: vec2i, unit: i32, band: i32, motion: f32) -> f32 {
    var x: i32 = cell.x;
    var z: i32 = cell.y;
    if (motion<=0.0 || (x>=32/unit && x<480/unit && z>=0 && z<384/unit)) {
        return textureLoad(peakTex,cell*(unit/8),0)[band];
    }
    if (z<0) {
        x = 352/unit-1-x;
        z = -1-z;
    }
    if (z>=448/unit) {
        var section: i32 = (z-128/unit)/(320/unit);
        x -= (160/unit)*section;
        z -= (320/unit)*section;
    }
    var h: f32 = runnelTop(x,z,unit,band);
    if (z>=384/unit) {
        h = max(h,runnelTop(x-160/unit,z-320/unit,unit,band));
    }
    if (cell.y<0 && cell.y>= -32/unit) {
        h = max(h,runnelTop(cell.x,z,unit,band));
    }
    if (motion<1.0) {
        var edge: vec2i = clamp(cell,vec2i(0),vec2i(512/unit-1,448/unit-1));
        h = max(h,textureLoad(peakTex,edge*(unit/8),0)[band]);
    }
    return h;
}

fn channelAt(p: vec2f) -> vec4f {
    var motion: f32 = rainView();
    if (motion>0.0) {
        var q: vec2f = p/0.033+vec2f(206.5,31.5);
        var cell: vec2i = vec2i(floor(q));
        var uv: vec2f = fract(q);
        var lo: vec4f = mix(runnelVertex(cell,motion),runnelVertex(cell+vec2i(1,0),motion),uv.x);
        var hi: vec4f = mix(runnelVertex(cell+vec2i(0,1),motion),runnelVertex(cell+vec2i(1),motion),uv.x);
        return mix(lo,hi,uv.y);
    }
    var grid: vec2f = clamp(p/0.033+vec2f(206.5,31.5),vec2f(0.0),vec2f(510.999,446.999));
    var i: vec2i = vec2i(grid);
    var f: vec2f = fract(grid);
    var a: vec4f = mix(textureLoad(landTex,i,0),textureLoad(landTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(landTex,i+vec2i(0,1),0),textureLoad(landTex,i+vec2i(1),0),f.x);
    return mix(a,b,f.y);
}
fn floorAt(p: vec2f) -> f32 { return channelAt(p).x; }

// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
fn terrain(eye: vec3f, ray: vec3f, limit: f32, layer: i32) -> f32 {
    var gridOrigin: vec2f = eye.xz/0.033+vec2f(206.5,31.5);
    var velocity: vec2f = ray.xz/0.033;
    var dir: vec2f = step(vec2f(0.0),velocity);
    var inv: vec2f = (dir*2.0-vec2f(1.0))/max(abs(velocity),vec2f(0.0000001));
    var bounds: vec2f = vec2f(510.997,446.997);
    var motion: f32 = rainView();
    var outside: bool = min(gridOrigin.x,gridOrigin.y)<0.0 || gridOrigin.x>=bounds.x || gridOrigin.y>=bounds.y;
    if (outside && motion<=0.0) { return 180.0; }
    var exitT: vec2f = (mix(vec2f(0.001),bounds,dir)-gridOrigin)*inv;
    var span: f32 = min(limit,min(exitT.x,exitT.y));
    if (motion>0.0) {
        if (outside) { span = 0.0; }
        span = mix(span,min(64.0,limit),motion);
    }
    var a: f32 = 0.0;
    if (motion>0.0 && layer==0 && eye.y>1.12) {
        if (ray.y>=0.0) { return 180.0; }
        a = (1.12-eye.y)/ray.y;
    }
    if (layer==1 && eye.y>0.111) {
        if (ray.y>=0.0) { return 180.0; }
        a = (0.111-eye.y)/ray.y;
    }
    var coarseTo: f32 = 0.0;
    var checkTo: f32 = 0.0;
    for (var k: i32 = 0; k<2760; k++) {
        if (a>=span || (motion<=0.0 && k>=974)) { break; }
        var h: f32 = eye.y+ray.y*a;
        if (ray.y>0.0 && h>2.11) { break; }
        var g: vec2f = gridOrigin+velocity*(a+0.000026);
        if (motion>0.0) { g += sign(velocity)*0.000115; }
        if (a>=checkTo-0.000001) {
            if (a>=coarseTo-0.000001) {
                var block: vec2f = floor(g*0.03125);
                var edge: vec2f = ((block+dir)*32.0-gridOrigin)*inv;
                if (velocity.x==0.0) { edge.x = span; }
                if (velocity.y==0.0) { edge.y = span; }
                coarseTo = min(span,min(edge.x,edge.y));
                var upper: f32 = runnelBound(vec2i(block),32,layer+2,motion);
                if (min(h,eye.y+ray.y*coarseTo)>upper) {
                    a = max(a+0.00001,coarseTo);
                    continue;
                }
            }
            var tile: vec2f = floor(g*0.125);
            var boundary: vec2f = ((tile+dir)*8.0-gridOrigin)*inv;
            if (velocity.x==0.0) { boundary.x = span; }
            if (velocity.y==0.0) { boundary.y = span; }
            checkTo = min(span,min(boundary.x,boundary.y));
            var ceiling: f32 = runnelBound(vec2i(tile),8,layer,motion);
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var next: vec2f = (cell+dir-gridOrigin)*inv;
        if (velocity.x==0.0) { next.x = span; }
        if (velocity.y==0.0) { next.y = span; }
        var b: f32 = min(span,min(next.x,next.y));
        var i: vec2i = vec2i(cell);
        var j: vec2i = i+vec2i(1);
        var h00: f32 = runnelVertex(i,motion)[layer];
        var h10: f32 = runnelVertex(vec2i(j.x,i.y),motion)[layer];
        var h01: f32 = runnelVertex(vec2i(i.x,j.y),motion)[layer];
        var h11: f32 = runnelVertex(j,motion)[layer];
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            var uv: vec2f = gridOrigin+velocity*a-cell;
            var sl: vec2f = vec2f(h10-h00,h01-h00);
            var twist: f32 = h00-h10-h01+h11;
            var c: f32 = h-h00-dot(uv,sl)-twist*uv.x*uv.y;
            if (c<=0.0) { return a; }
            var m: f32 = ray.y-dot(velocity,sl)-twist*dot(uv,velocity.yx);
            var q: f32 = -twist*velocity.x*velocity.y;
            var disc: f32 = m*m-4.0*q*c;
            if (disc>=0.0) {
                var denom: f32 = sqrt(disc)-m;
                if (denom>0.0000001) {
                    var root: f32 = a+2.0*c/denom;
                    if (root<=b) { return root; }
                }
            }
        }
        a = max(a+0.00001,b);
    }
    return 180.0;
}

fn canopySample(p: vec3f, expanded: bool) -> f32 {
    var at: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.045333333+vec2f(287.5,220.0);
    if (expanded) { at = (p.xy-p.z*sun().xy/sun().z)/0.094+vec2f(191.5,115.5); }
    var pos: vec2f = clamp(at,vec2f(0.0),vec2f(382.999,286.999));
    var i: vec2i = vec2i(floor(pos));
    var f: vec2f = fract(pos);
    var cella: vec4f = textureLoad(solarTex,i,0);
    var a: vec2f = cella.xy;
    if (expanded) { a = cella.zw; }
    var cellb: vec4f = textureLoad(solarTex,i+vec2i(1,0),0);
    var b: vec2f = cellb.xy;
    if (expanded) { b = cellb.zw; }
    var cellc: vec4f = textureLoad(solarTex,i+vec2i(0,1),0);
    var c: vec2f = cellc.xy;
    if (expanded) { c = cellc.zw; }
    var celld: vec4f = textureLoad(solarTex,i+vec2i(1,1),0);
    var d: vec2f = celld.xy;
    if (expanded) { d = celld.zw; }
    var lit: vec4f = vec4f(a.y,b.y,c.y,d.y)*smoothstep(vec4f(-0.04),vec4f(0.11),vec4f(p.z+0.083)-vec4f(a.x,b.x,c.x,d.x));
    var sunlit: f32 = mix(mix(lit.x,lit.y,f.x),mix(lit.z,lit.w,f.x),f.y);
    return mix(sunlit,0.22,smoothstep(0.0,16.0,length(pos-at)));
}

fn shaft(p: vec3f) -> f32 {
    var motion: f32 = rainView();
    if (motion<=0.0) { return canopySample(p,false); }
    if (motion>=1.0) { return canopySample(p,true); }
    return mix(canopySample(p,false),canopySample(p,true),motion);
}

// A split runs with the grain, while moss and water respond to gravity.
fn weather(p: vec3f, n: vec3f, ray: vec3f, grain: f32, stain: f32, moss: f32, roughness: f32, bark: vec3f) -> vec3f {
    var glow: f32 = shaft(p);
    var incidence: f32 = max(0.0, dot(n, sun()));
    var fresnel: f32 = sq(1.0 - abs(dot(ray, n)));
    var glaze: f32 = sat(dot(reflect(ray, n), sun()));
    var wet: f32 = 1.0 - smoothstep(0.06, 0.46, p.y);

    // Plush backlit emerald-chartreuse Pacific rainforest moss thriving on upward-facing roots & stones
    var upBias: f32 = smoothstep(0.08, 0.76, n.y);
    var nap: f32 = sat(moss * (0.72 + 0.48 * upBias) + 0.46 * sq(grain) - wet * 0.52);
    var deepMoss: vec3f = vec3f(0.022, 0.068, 0.010);
    var sunlitMoss: vec3f = vec3f(0.279, 0.476, 0.035);
    var lichen: vec3f = mix(deepMoss, sunlitMoss, sat(sq(grain + 0.22) * (0.55 + 0.65 * glow)));
    var base: vec3f = mix(bark, lichen, nap);

    var sky: f32 = 0.075 + 0.44 * sat(n.y + 0.36);
    var indirect: f32 = 0.38 + 0.62 * stain;
    var coolMistLight: vec3f = vec3f(0.30, 0.49, 0.66) * sky * indirect;
    var warmSun: vec3f = vec3f(1.18, 0.86, 0.42);
    var light: vec3f = coolMistLight + warmSun * glow * (0.183 + 2.19 * incidence);

    var color: vec3f = base * light * (0.36 + grain * 1.15) * (1.0 - 0.38 * wet);
    // Warm sunlit velvet moss subsurface translucency along grazing rims
    color += vec3f(0.34, 0.54, 0.048) * nap * glow * fresnel * 0.78;
    var reflection: vec3f = vec3f(0.18, 0.35, 0.44) * sky + warmSun * glow * 0.84;
    color += reflection * fresnel * (0.028 + 0.34 * wet + 0.213 * nap);
    color += warmSun * (0.18 + glow) * pow(glaze, 22.0 + 93.0 * roughness) * (0.061 + 1.37 * wet);
    return color;
}

// Fine grain falls below a pixel at walking distance. Keep its average
// energy and evaluate the low frequencies that survive the footprint.
fn fineGrain(p: vec2f) -> f32 {
    var q: vec2f = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
    return 0.54*noise2(p)+0.27*noise2(q)+0.095;
}

fn redwood(p: vec3f, ray: vec3f, hit: vec3f) -> vec3f {

    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var rel: vec3f = p-origin.xyz;
    if (hit.z== -1.0) {
        rel = p-vec3f(-2.013-origin.x,origin.y,-2.079-origin.z);
        if (i/12==5) { rel.x += 1.95; }
        u = vec4f(-u.x,u.y,-u.z,u.w);
        v = vec4f(-v.x,v.y,-v.z,v.w);
        w = vec4f(-w.x,w.y,-w.z,w.w);
    } else if (hit.z== -2.0) { rel -= treeOffset(i/12); }
    var q: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    var size: vec3f = vec3f(u.w,v.w,w.w);
    var st: vec3f = q/size;
    var key: f32 = origin.w;

    var grad: vec3f = st/size;
    if (key>2.7) {
        for (var j: i32 = 0; j<4; j++) {
            var cut: vec4f = joint(j,fract(key));
            grad = mix(grad,cut.xyz/size,smoothstep(-0.11,-0.007,dot(st,cut.xyz)-cut.w));
        }
    }
    var normal: vec3f = normalize(grad.x*u.xyz+grad.y*v.xyz+grad.z*w.xyz);
    if (rainView()>0.0 && dot(normal,ray)>0.0) { normal = -normal; }

    var projected: vec2f = vec2f(q.x*0.83+q.z*0.52,q.y+key*4.81);
    if (key<1.0) {
        projected = vec2f(p.x-0.613*p.z+0.117*noise2(p.zy*vec2f(1.1,0.73)),0.57*p.y);
    } else if (key<2.7) {
        projected = vec2f(dot(p,vec3f(0.779,-0.477,0.32)),p.z+0.74*p.y);
        projected.x += 0.17*noise2(projected*vec2f(1.73,2.47));
    }
    if (key > 2.7) { projected = vec2f(q.x+q.z,q.y+0.744*q.z); }
    var stain: f32 = fbm(projected*vec2f(2.4,1.38));
    var knots: f32 = fbm(projected*vec2f(8.0,2.76)+vec2f(stain*1.36));
    var scale: vec2f = vec2f(72.0);
    if (key<1.0) { scale = vec2f(109.0,38.7); }
    var grain: f32 = fineGrain(projected*scale+vec2f(3.41*knots));
    var grooves: f32 = fbm(projected*vec2f(45.0,3.85)+vec2f(4.02*knots,0.47*stain));
    var ridge: f32 = smoothstep(0.27,0.68,grooves);
    var moss: f32 = smoothstep(0.56,0.79,stain+normal.y*0.29+grain*0.14-0.039*p.y);
    var wood: vec3f = mix(vec3f(0.007,0.002,0.001),vec3f(0.381,0.091,0.026),ridge*ridge);
    var bumpy: vec3f = normalize(normal+vec3f(0.22*(grain-0.5),0.31*(knots-0.5),0.0)+u.xyz*(grooves-0.5)*1.12);
    if (key > 2.7) {
        wood = mix(vec3f(0.052,0.073,0.067),vec3f(0.18,0.14,0.093),smoothstep(0.28,0.69,knots));
        moss *= smoothstep(0.03,0.25,p.y);
        var chips: vec2f = p.xy+vec2f(-0.72,0.63)*p.z;
        var fracture: f32 = fbm(chips*23.0);
        bumpy = normalize(normal+0.57*vec3f(grain-0.5,fracture-0.5,grooves-0.5));
    }
    // Split ridges catch a hairline of light. Pin the breakup to the
    // world rather than restarting the grain at each section of a root.
    var cut: vec2f = vec2f(p.x*0.78+p.z*0.61,p.y);
    cut.x += 0.071*noise2(p.xy*vec2f(3.7,1.1)+vec2f(p.z));
    var fissure: f32 = noise2(cut*vec2f(17.0,1.9)+vec2f(stain*2.1));
    var fiber: f32 = noise2(cut*vec2f(174.0,9.7)+vec2f(7.0*fissure,0.0));
    var pore: vec2f = (p.xy+p.z*vec2f(0.64,0.23))*214.0;
    if (key<1.0) { pore = projected*vec2f(213.0,109.1)+vec2f(4.6*knots,3.73*stain); }
    var pits: f32 = noise2(pore);
    var patina: f32 = smoothstep(0.36,0.71,grain+0.32*(pits-0.5));
    var col: vec3f = weather(p,bumpy,ray,grain,stain,moss,knots,wood);
    col *= 0.43+0.77*patina+0.36*pits;
    if (key<1.0) {
        var fold: f32 = fbm(projected*vec2f(6.36,1.18)+vec2f(0.613*stain));
        var flake: f32 = smoothstep(0.14,0.48,fissure);
        var cedar: vec3f = vec3f(0.213,0.069,0.023)*sq(0.24+fold)*flake*(0.37+grain);
        col = col*(0.47+0.63*flake)+cedar*(1.0-moss)*(0.47+0.81*max(0.0,normal.x))*(0.56+0.97*sq(patina));
    }
    var glancing: f32 = sq(sat(dot(bumpy,sun())+0.37));
    if (key < 2.7) {
        var seam: f32 = smoothstep(0.49,0.89,fiber)*sq(ridge);
        col *= 0.48+0.751*fiber;
        col += vec3f(0.71,0.19,0.039)*seam*(0.13+glancing)*(0.27+0.91*grain);
        col *= 0.56+0.86*smoothstep(0.18,0.59,fissure);
        col += vec3f(0.32,0.089,0.012)*sq(fissure)*sq(fiber)*patina;
        col += vec3f(0.297,0.41,0.019)*moss*patina*max(0.0,normal.y+0.16)*pits;
    } else {
        var sheen: f32 = pow(sat(dot(bumpy,normalize(sun()-ray+vec3f(0.0,0.036,0.0)))),26.0);
        col += vec3f(0.37,0.36,0.26)*sheen*sq(pits);
    }
    if (key<2.7 && p.y<2.64 && rainView()>0.0) {
        var gap: f32 = max(0.0,p.y-floorAt(p.xz));
        var mat: f32 = 1.0-smoothstep(0.13,0.65,gap+0.25*(knots-0.57)+0.19*(fiber-0.57));
        var lichen: vec3f = vec3f(0.047,0.085,0.012)*sq(0.27+grain)*sat(0.073+0.57*patina+0.41*moss);
        var contact: f32 = smoothstep(0.0,0.45,gap);
        var base: vec3f = mix(col,0.21*col+lichen,mat);
        col = mix(col,base*(0.16+0.84*contact),rainView());
    }
    return col;
}

fn mossyBank(p: vec3f, ray: vec3f) -> vec3f {
    var stepX: vec2f = vec2f(0.024,0.0);
    var fGrad: vec2f = vec2f(0.0);
    for (var fi: i32 = 0; fi < 4; fi++) {
        var off: vec2f = select(select(select(stepX.yx, -stepX.yx, fi == 2), stepX, fi == 1), -stepX, fi == 0);
        var fv: f32 = floorAt(p.xz+off);
        if (fi < 2) { fGrad.x += select(-fv, fv, fi == 0); } else { fGrad.y += select(-fv, fv, fi == 2); }
    }
    var n: vec3f = normalize(vec3f(fGrad.x,0.048,fGrad.y));
    var clump: f32 = fbm(p.xz*6.2);
    var root: vec2f = p.xz+p.y*vec2f(-0.91,-0.51);
    var tuft: f32 = noise2(root*141.0);
    var grain: f32 = 0.62*fineGrain(root*77.0+vec2f(clump*1.71))+0.38*tuft;
    var soil: f32 = noise2(root*33.0);
    var motion: f32 = rainView();
    var fineFilter: f32 = 0.0;
    if (motion>0.0) {
        var footprint: f32 = rigFov()*length(camera()-p)/(min(uniforms.resolution.x,uniforms.resolution.y)*max(0.21,abs(dot(ray,n))));
        fineFilter = motion*smoothstep(0.003,0.017,footprint);
        var mossDetail: f32 = 0.41+0.19*noise2(root*13.1);
        grain = mix(grain,mossDetail,0.81*fineFilter);
        tuft = mix(tuft,mossDetail,0.91*fineFilter);
        soil = mix(soil,clump,motion*0.71*smoothstep(0.013,0.061,footprint));
    }
    var down: vec3f = normalize(n+vec3f(0.81*(grain-0.5),0.0,0.67*(soil-0.5)));
    var moss: f32 = smoothstep(0.37,0.699,clump+0.113*n.y);
    var earth: vec3f = vec3f(0.104,0.047,0.021)*sq(0.36+clump);
    var flock: f32 = noise2(p.yz*vec2f(179.1,81.3)+vec2f(11.31*p.x));
    flock = mix(flock,0.47+0.11*(clump-0.5),0.93*fineFilter);
    var base: vec3f = weather(p,down,ray,grain,clump,moss,0.59,earth);
    base += vec3f(0.071,0.131,0.008)*moss*smoothstep(0.59,0.91,tuft)*sat(0.47+down.y);
    if (motion>0.0) {
        var rim: f32 = exp(-19.0*abs(p.y-channelAt(p.xz).y));
        var sheen: f32 = sq(1.0-sat(-dot(n,ray)));
        base += vec3f(0.103,0.173,0.121)*rim*(0.19+sheen)*(0.17+grain)*motion;
    }
    return base*(0.069+0.81*tuft*soil+0.091*grain+0.38*flock);
}

fn origValley(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var uv: vec2f = ray.xy/max(0.16,ray.z);
    var opening: f32 = exp(-sq(9.0*(uv.x-0.396))-sq(4.8*(uv.y-0.11)));
    var sunD: f32 = length(ray-sun());
    var col: vec3f = vec3f(0.34,0.561,0.63)+vec3f(2.39,2.41,2.17)*opening;
    col += vec3f(2.7,1.81,1.08)*exp(-4.4*sunD);
    for (var k: i32 = 0; k < 7; k++) {
        var f: f32 = f32(k);
        var z: f32 = 66.2-8.4*f;
        var p: vec2f = eye.xy+uv*(z-eye.z);
        var x: f32 = p.x*0.31+2.1*f;
        var axis: f32 = x+0.029*p.y*sin(f+1.47)+0.025*noise2(p*vec2f(1.4,0.53));
        var id: f32 = floor(axis);
        var seed: f32 = hashCell(vec2i(vec2f(id,f)));
        var width: f32 = 0.028+0.101*seed;
        var dist: f32 = abs(fract(axis)-0.17-0.63*seed);
        var branch: f32 = noise2(p*vec2f(0.31,0.59)+vec2f(f));
        var spray: f32 = noise2(p*vec2f(1.75,3.12)+vec2f(sin(t)*0.17*uniforms.wind));
        var leaf: f32 = noise2(p*vec2f(8.4,10.4));
        var bed: f32 = 0.8+0.161*abs(p.x-0.34*z)+1.33*spray;
        var edge: f32 = smoothstep(bed,bed+0.16,p.y);
        var cover: f32 = 1.0-smoothstep(width-0.005,width+0.005,dist);
        var canopy: f32 = smoothstep(0.84,0.94,0.62*branch+0.43*spray+0.34*leaf);
        var shade: f32 = max(1.0-edge,max(cover,canopy));
        var bark: vec3f = mix(vec3f(0.019,0.047,0.039),vec3f(0.17,0.34,0.39),1.0-f*0.157);
        bark *= 0.74+0.66*leaf;
        bark += vec3f(0.21,0.31,0.031)*canopy*sq(leaf)*exp(-sunD*2.1);
        bark += vec3f(0.69,0.58,0.32)*exp(-9.0*sunD)*spray;
        col = mix(col,bark,shade*(0.39+f*0.097)*(1.0-0.797*opening));
    }
    return col;
}

fn valley360(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    let dir: vec3f = normalize(ray);
    let horiz: f32 = length(dir.xz);
    let hz: vec2f = dir.xz / max(0.0001, horiz);
    let az: f32 = atan2(hz.y, hz.x);
    let uNorm: f32 = az / 6.28318530718 + 0.5;
    let sDir: vec3f = sun();
    let sunDot: f32 = dot(dir, sDir);
    let sunD: f32 = length(dir - sDir);
    let sunFwd: f32 = smoothstep(-0.10, 0.35, sunDot);

    // Downstream skylight cleft (matches authored opening) and misty upstream gorge gap.
    let cleftDir: vec3f = normalize(vec3f(0.396, 0.11, 1.0));
    let cRight: vec3f = normalize(cross(vec3f(0.0, 1.0, 0.0), cleftDir));
    let cUp: vec3f = cross(cleftDir, cRight);
    let cleftFwd: f32 = smoothstep(0.25, 0.70, dot(dir, cleftDir));
    let opening: f32 = exp(-sq(9.0 * dot(dir, cRight)) - sq(4.8 * dot(dir, cUp))) * cleftFwd;

    let upDir: vec3f = normalize(vec3f(-0.18, 0.09, -1.0));
    let uRight: vec3f = normalize(cross(vec3f(0.0, 1.0, 0.0), upDir));
    let uUp: vec3f = cross(upDir, uRight);
    let upFwd: f32 = smoothstep(0.30, 0.75, dot(dir, upDir));
    let upstream: f32 = exp(-sq(4.8 * dot(dir, uRight)) - sq(3.6 * dot(dir, uUp))) * upFwd;

    let skyLow: vec3f = vec3f(0.34, 0.561, 0.63);
    let skyHigh: vec3f = vec3f(0.18, 0.39, 0.53);
    var col: vec3f = mix(skyLow, skyHigh, smoothstep(0.05, 0.85, max(0.0, dir.y)));
    col += vec3f(2.39, 2.41, 2.17) * opening;
    col += vec3f(0.42, 0.64, 0.72) * upstream;
    col += vec3f(2.7, 1.81, 1.08) * exp(-4.4 * sunD) * sunFwd;

    // Seven concentric 360-degree old-growth forest cylinders around the canyon.
    let ringFade: f32 = 1.0 - smoothstep(0.62, 0.88, dir.y);
    if (ringFade > 0.0) {
        let safeHoriz: f32 = max(0.24, horiz);
        let windDrift: f32 = sin(t) * 0.17 * uniforms.wind;
        for (var k: i32 = 0; k < 7; k++) {
            let f: f32 = f32(k);
            let rad: f32 = 58.0 - 6.8 * f;
            let slots: f32 = 112.0 - 12.0 * f;
            let py: f32 = eye.y + dir.y * (rad / safeHoriz);
            let ringC: vec2f = hz * (6.0 + 1.3 * f) + vec2f(3.7 * f, -2.3 * f);
            let swayN: f32 = noise2(ringC * 2.1 + vec2f(0.0, py * 0.45));
            let axis: f32 = uNorm * slots + 0.024 * py * sin(f + 1.47) + 0.022 * swayN;
            let idRaw: f32 = floor(axis);
            let id: f32 = idRaw - slots * floor(idRaw / slots);
            let seed: f32 = hashCell(vec2i(vec2f(id, f)));
            let width: f32 = 0.032 + 0.095 * seed;
            let center: f32 = 0.22 + 0.56 * seed;
            let dist: f32 = abs(fract(axis) - center);
            let cover: f32 = 1.0 - smoothstep(0.0, 0.010, dist - width + 0.005);

            let branch: f32 = noise2(ringC * 1.4 + vec2f(0.0, py * 0.59) + vec2f(f));
            let spray: f32 = noise2(ringC * 3.6 + vec2f(windDrift, py * 1.15 + windDrift));
            let leaf: f32 = noise2(ringC * 9.5 + vec2f(py * 2.1, -py * 1.7));
            let flank: f32 = 0.35 + 0.85 * sq(hz.x);
            let ridgeN: f32 = fbm(hz * (2.4 + 0.6 * f) + vec2f(2.7 * f, -3.1 * f));
            let bed: f32 = 0.65 + (1.6 + 3.4 * ridgeN) * flank * (1.0 - 0.55 * opening - 0.40 * upstream) + 1.15 * spray;
            let edge: f32 = smoothstep(0.0, 0.16, py - bed);
            let canopy: f32 = smoothstep(0.82, 0.94, 0.62 * branch + 0.43 * spray + 0.34 * leaf);
            let shade: f32 = max(1.0 - edge, max(cover, canopy));

            var bark: vec3f = mix(vec3f(0.019, 0.047, 0.039), vec3f(0.17, 0.34, 0.39), 1.0 - f * 0.157);
            bark *= 0.74 + 0.66 * leaf;
            bark += vec3f(0.21, 0.31, 0.031) * canopy * sq(leaf) * exp(-sunD * 2.1);
            bark += vec3f(0.69, 0.58, 0.32) * exp(-9.0 * sunD) * spray * sunFwd;
            let layerW: f32 = shade * (0.39 + f * 0.097) * (1.0 - 0.797 * opening) * (1.0 - 0.42 * upstream) * ringFade;
            col = mix(col, bark, layerW);
        }
    }

    // Pinch-free overhead Cartesian redwood canopy cathedral for high and zenith views.
    let crownW: f32 = smoothstep(0.24, 0.62, dir.y);
    if (crownW > 0.0) {
        let topUV: vec2f = dir.xz / (0.18 + max(0.0, dir.y));
        let topWind: vec2f = vec2f(sin(t), cos(t)) * 0.07 * uniforms.wind;
        let boughA: f32 = fbm(topUV * 4.2 + topWind + vec2f(1.4, -2.1));
        let boughB: f32 = fbm(turn(topUV, 0.72) * 9.8 - topWind * 1.3 + vec2f(-3.7, 2.8));
        let frond: f32 = noise2(turn(topUV, -0.45) * 24.0 + topWind * 1.8);
        let needle: f32 = noise2(topUV * 44.0 + topWind * 2.4);
        let densA: f32 = smoothstep(0.36, 0.62, 0.64 * boughA + 0.22 * frond + 0.14 * needle);
        let densB: f32 = smoothstep(0.38, 0.66, 0.52 * boughB + 0.28 * frond + 0.20 * needle);
        let skyGap: f32 = 1.0 - smoothstep(0.46, 0.76, 0.56 * boughA + 0.44 * boughB);
        let deepCrown: vec3f = vec3f(0.008, 0.026, 0.020) * (0.65 + 0.55 * needle);
        var litFoliage: vec3f = vec3f(0.22, 0.40, 0.065) * (0.45 + 0.75 * frond) * (0.35 + 1.05 * exp(-sunD * 2.2));
        litFoliage += vec3f(0.76, 0.64, 0.28) * exp(-5.4 * sunD) * sunFwd * (0.35 + 0.65 * densB);
        let crownCol: vec3f = mix(deepCrown, litFoliage, smoothstep(0.34, 0.78, densB * 0.65 + frond * 0.35) * (0.55 + 0.45 * exp(-sunD * 1.6)));
        let coverCrown: f32 = sat(max(densA * 0.92, densB * 0.80) * (1.0 - 0.62 * skyGap));
        col = mix(col, crownCol, coverCrown * crownW * (1.0 - 0.38 * exp(-4.8 * sunD) * sunFwd));
    }

    // Misty mossy canyon floor beyond terrain bounds for grazing downward rays.
    if (dir.y < 0.02) {
        let down: f32 = max(0.0, -dir.y);
        let floorUV: vec2f = dir.xz / (0.16 + down);
        let mossN: f32 = fbm(floorUV * 0.75 + vec2f(2.3, -1.7));
        let fernN: f32 = noise2(floorUV * 4.2 + vec2f(-1.1, 3.4));
        let gorgeFloor: vec3f = mix(vec3f(0.026, 0.062, 0.052), vec3f(0.088, 0.175, 0.145), sat(0.35 + 0.55 * mossN + 0.22 * fernN));
        let mistFloor: vec3f = mix(gorgeFloor, vec3f(0.145, 0.275, 0.315), 0.38 + 0.52 * exp(-9.5 * down));
        col = mix(mistFloor, col, smoothstep(-0.04, 0.02, dir.y));
    }
    return col;
}

fn valley(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    let viewW: f32 = sat(rainView());
    var orig: vec3f = vec3f(0.0);
    if (viewW < 1.0) { orig = origValley(eye, ray, t); }
    if (viewW <= 0.0) { return orig; }
    var full: vec3f = valley360(eye, ray, t);
    if (viewW >= 1.0) { return full; }
    return mix(orig, full, viewW);
}

// Advect periodic wave trains downstream and refract them around the shoals.

fn surfaceLight(p: vec3f, ray: vec3f, t: f32, level: f32) -> vec3f {
    var bottom: f32 = floorAt(p.xz);
    var gravel: f32 = noise2(p.xz * 11.5);
    var riffle: f32 = smoothstep(-0.08, 0.058, bottom);
    var v: vec2f = p.xz;
    var phase: f32 = 2.0 * t;
    var bend: f32 = fbm(v * vec2f(3.71, 1.36) + vec2f(cos(t), sin(t)) * 0.34);
    var wave: f32 = sin(21.4 * v.y + 4.9 * v.x + 13.0 * bend + 6.0 * gravel + 3.0 * phase);
    var fine: f32 = cos(74.0 * v.y - 13.9 * v.x + 12.0 * gravel + 5.0 * phase);
    var crossFlow: f32 = sin(32.4 * v.x + 9.24 * v.y + 11.0 * bend + phase);
    var rough: f32 = 0.26 + 0.73 * riffle;
    var dx: vec2f = vec2f(0.021,0.0);
    var cGrad: vec2f = vec2f(0.0);
    for (var ci: i32 = 0; ci < 4; ci++) {
        var off: vec2f = select(select(select(dx.yx, -dx.yx, ci == 2), dx, ci == 1), -dx, ci == 0);
        var cv: f32 = channelAt(v+off).y;
        if (ci < 2) { cGrad.x += select(-cv, cv, ci == 0); } else { cGrad.y += select(-cv, cv, ci == 2); }
    }
    var up: vec3f = normalize(vec3f(cGrad.x+0.00068*crossFlow*rough,0.042,
                              cGrad.y+0.00088*fine*rough));

    var bounce: vec3f = reflect(ray, up);
    bounce.y = max(0.003, bounce.y);
    bounce = normalize(bounce);
    var toward: f32 = abs(bounce.x - 0.36 + 0.32*(bend-0.5));
    var glitter: f32 = exp(-7.5 * toward) * sq(0.54 + 0.36 * wave + 0.39*(gravel-0.43));
    var glints: f32 = noise2(v * vec2f(81.0, 143.0) + vec2f(wave + sin(t), fine));
    var glare: f32 = sq(sq(sat(0.10 + 0.38 * wave + 0.42 * fine + 0.62 * (glints - 0.4))));
    var water: vec3f = vec3f(2.77, 1.81, 0.77) * glare * (0.019 + 0.71 * glitter);
    var foam: f32 = exp(-28.0 * abs(level - bottom)) * smoothstep(0.44, 0.80, gravel + 0.18 * fine);
    return water + vec3f(0.31, 0.39, 0.47) * foam;
}

// A whorl of twigs grows from the local trunk axis. Tilt each tier
// independently so its tips overlap the next in steep upward views.
fn upperBoughs(eye: vec3f, ray: vec3f, color: vec3f, depth: f32, t: f32) -> vec3f {
    if (ray.y<=0.0 || eye.y+ray.y*depth<10.0 || eye.y>28.0) { return color; }
    var nearest: f32 = depth;
    var tint: vec3f = color;
    var opacity: f32 = 0.0;
    var lo: f32 = max(0.0,(10.0-eye.y)/ray.y);
    var breeze: vec2f = vec2f(sin(t),cos(t))*uniforms.wind;
    for (var g: i32 = 0; g<10; g++) {
        var trunk: vec3f = textureLoad(poseTex,vec2i(0,12*g),0).xyz;
        var axis: vec4f = textureLoad(poseTex,vec2i(2,12*g),0);
        var girth: f32 = textureLoad(poseTex,vec2i(1,12*g),0).w;
        for (var stand: i32 = 0; stand<3; stand++) {
            if (stand==2 && g>=5) { break; }
            var root: vec3f = trunk;
            var lean: vec2f = axis.xz/axis.y;
            if (stand==1) {
                root = vec3f(-2.013-root.x,root.y,-2.079-root.z);
                if (g==5) { root.x -= 1.95; }
                lean = -lean;
            }
            if (stand==2) { root += treeOffset(g); }
            var hi: f32 = min(nearest,(28.0-eye.y)/ray.y);
            if (lo>=hi) { continue; }
            var rel: vec2f = eye.xz-root.xz-lean*(eye.y-root.y);
            var slope: vec2f = ray.xz-lean*ray.y;
            var along: f32 = clamp(-dot(rel,slope)/max(0.0000001,dot(slope,slope)),lo,hi);
            var radial: vec2f = rel+slope*along;
            var span: f32 = 1.421+1.42*girth;
            if (dot(radial,radial)>sq(1.24*span)) { continue; }
            var seed: f32 = hashCell(vec2i(vec2i(g,stand+37)));
            var base: f32 = 12.47+1.93*seed;
            var top: f32 = root.y+axis.w*axis.y-0.039;
            for (var k: i32 = 0; k<9; k++) {
                var f: f32 = f32(k);
                var u: f32 = f*0.125;
                var bud: f32 = fract(seed*7.73+0.618034*f);
                var phase: f32 = seed*6.2831853+2.39996*f;
                var height: f32 = mix(base,top,u*(1.341-0.341*u))+(bud-0.5)*0.63*(1.0-u);
                var radius: f32 = span*(1.01-0.731*u*u)*(0.839+0.197*bud);
                var axisXZ: vec2f = vec2f(cos(phase),sin(phase));
                var tilt: vec2f = axisXZ*0.437+0.071*breeze;
                var dy: f32 = ray.y-dot(tilt,slope);
                if (abs(dy)<0.00001) { continue; }
                var d: f32 = (height-eye.y+dot(tilt,rel))/dy;
                if (d<=lo || d>=hi) { continue; }
                var q: vec2f = (rel+slope*d)/radius;
                var r: f32 = length(q);
                if (r>1.17) { continue; }
                q += 0.043*r*breeze;
                var tufts: f32 = noise2(q*4.31+axisXZ*17.1);
                var needle: f32 = noise2(q*27.0+vec2f(3.1*f,11.3*seed));
                var angle: f32 = atan2(q.y,q.x+0.000001);
                var twig: f32 = 0.5+0.5*cos((5.0+floor(4.0*bud))*angle+phase*3.7+3.1*tufts+r);
                var edge: f32 = 0.157+0.427*twig+0.44*tufts+0.263*needle-r;
                var cover: f32 = smoothstep(0.0,0.151,edge)*smoothstep(0.19,0.41,tufts+0.57*needle+0.29*twig);
                cover = max(cover,1.0-smoothstep(0.13,0.31,r));
                if (cover<0.157) { continue; }
                var light: f32 = sat(0.51+0.29*dot(q,vec2f(0.613,1.0))+0.38*u-0.34*twig);
                var sparkle: f32 = smoothstep(0.713,0.953,needle)*light;
                var leaves: vec3f = mix(vec3f(0.007,0.029,0.026),vec3f(0.113,0.247,0.061),light*tufts);
                leaves *= 0.56+0.71*needle;
                leaves += vec3f(1.61,1.37,0.541)*sparkle*(0.21+0.79*r);
                var mist: f32 = 1.0-exp(-d*(0.0097+0.0131*uniforms.veil));
                tint = mix(leaves,vec3f(0.121,0.241,0.277),mist);
                opacity = 0.53+0.47*cover;
                nearest = d;
                hi = d;
            }
        }
    }
    return mix(color,tint,opacity);
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var hit: vec3f = trace(eye,ray,mix(54.0,64.0,rainView()),candidates(ray));
    var landT: f32 = hit.x;
    var waterT: f32 = hit.x;
    for (var ti: i32 = 0; ti < 2; ti++) {
        var limit: f32 = select(min(hit.x,landT), hit.x, ti == 0);
        var tv: f32 = terrain(eye,ray,limit,ti);
        if (ti == 0) { landT = tv; } else { waterT = tv; }
    }
    var depth: f32 = min(waterT,min(hit.x,landT));
    var p: vec3f = eye+ray*depth;
    if (waterT < min(landT,hit.x)) {
        return vec4f(surfaceLight(p,ray,t,p.y),-depth);
    }
    var hitSolid: bool = (landT < hit.x || hit.y >= 0.0);
    var needValley: bool = (!hitSolid) || (rainView()>0.0 && depth>23.0);
    var valCol: vec3f = vec3f(0.0);
    if (needValley) { valCol = valley(eye,ray,t); }
    var color: vec3f = valCol;
    if (landT < hit.x) {
        color = mossyBank(p,ray);
    } else if (hit.y >= 0.0) {
        color = redwood(p,ray,hit);
    }
    if (rainView()>0.0 && depth>23.0 && hitSolid) {
        color = mix(color,valCol,rainView()*smoothstep(23.0,63.0,depth));
    }
    if (ray.y>0.0 && rainView()>0.0) {
        color = mix(color,upperBoughs(eye,ray,color,depth,t),rainView());
    }
    return vec4f(color,depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
