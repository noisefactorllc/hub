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
    shutter: f32,
    lamps: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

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

var<private> moved: bool;
var<private> viewShift: f32;
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

fn sq(a: f32) -> f32 { return a*a; }

fn reciprocal(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.000001));
}
fn clipSlabs(o: vec3f, d: vec3f, ext: vec3f, span: vec2f) -> vec2f {
    var inv: vec3f = reciprocal(d);
    var a: vec3f = (-ext-o)*inv;
    var b: vec3f = (ext-o)*inv;
    var enter: vec3f = min(a,b);
    var leave: vec3f = max(a,b);
    return vec2f(max(max(enter.x,enter.y),max(enter.z,span.x)),min(min(leave.x,leave.y),min(leave.z,span.y)));
}

fn roundover(kind: f32) -> f32 {
    if (kind==4.0) { return 0.019; }
    if (kind==3.0) { return 0.063; }
    return 0.115;
}
// Bevel the fired clay at the rim. Intersect sloping sides of the earthen towers.
fn masonry(o: vec3f, d: vec3f, e: vec3f, span: vec2f, key: f32) -> vec2f {
    var bounds: vec2f = span;
    var r: f32 = roundover(floor(key));
    var slope: f32 = 0.0;
    if (key<2.0 || key>=14.0) { slope = 0.037*min(min(e.x,e.z)/e.y,1.0); }
    for (var k: i32 = 0; k<2; k++) {
        var s: f32 = 2.0*f32(k)-1.0;
        var a: vec3f = vec3f(o.y+s*o.x,o.y+s*o.z,o.x+s*o.z);
        var b: vec3f = vec3f(d.y+s*d.x,d.y+s*d.z,d.x+s*d.z);
        var l: vec3f = vec3f(e.y+e.x,e.y+e.z,e.x+e.z)-vec3f(r);
        var inv: vec3f = reciprocal(b);
        var enter: vec3f = (-l-a)*inv;
        var exitT: vec3f = (l-a)*inv;
        var nearT: vec3f = min(enter,exitT);
        var farT: vec3f = max(enter,exitT);
        bounds = vec2f(max(bounds.x,max(nearT.x,max(nearT.y,nearT.z))),min(bounds.y,min(farT.x,min(farT.y,farT.z))));
        if (slope>0.0) {
            var dw: vec2f = s*d.xz+vec2f(slope*d.y);
            var dist: vec2f = (e.xz-s*o.xz-vec2f(slope*(o.y+e.y)))*reciprocal(vec3f(dw,1.0)).xy;
            if (dw.x<0.0) { bounds.x = max(bounds.x,dist.x); } else { bounds.y = min(bounds.y,dist.x); }
            if (dw.y<0.0) { bounds.x = max(bounds.x,dist.y); } else { bounds.y = min(bounds.y,dist.y); }
        }
    }
    return bounds;
}
fn trace(eye: vec3f, ray: vec3f, row: i32, start: f32, limit: f32, sunCell: vec2i) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var slope: vec2f = ray.xy/max(vec2f(0.000001),abs(ray.xy)+vec2f(max(ray.z,0.0)));
    var cell: vec2i = clamp(vec2i((slope+vec2f(1.0))*vec2f(48.0,32.0)),vec2i(0),vec2i(95,63));
    if (row == 64) { cell = sunCell; }
    for (var g: i32 = 0; g<20; g++) {
        if (!moved && g>=10) { break; }
        if (g==12 || g==19) { continue; }
        // Later groups start beyond the foreground stalls, terraces and keep.
        // A closer solid already masks the whole remaining depth interval.
        if (!moved && row==0 && ray.z>0.0 && g>=3) {
            var z: f32 = eye.z+ray.z*best.x;
            if (z<3.61 || (g>=5 && z<5.37) || (g>=7 && z<16.71) || (g>=8 && z<37.41) || (g==9 && z<47.61)) { break; }
        }
        var bits: vec4f = textureLoad(binsTex,cell+vec2i(96*g,row),0);
        if (ray.z<=0.0 && row<64) { bits = vec4f(16777215.0); }
        if (dot(bits,vec4f(1.0))<0.5) { continue; }
        for (var lane: i32 = 0; lane<4; lane++) {
            var mask: u32 = u32(bits[lane]);
            for (var j: i32 = 0; j<24; j++) {
                if (mask==0u) { break; }
                var first: u32 = mask & (~mask+1u);
                mask = mask & (mask-1u);
                var i: i32 = 96*g+24*lane+i32(bitcast<u32>(f32(first))>>23u)-127;
                var center: vec4f = textureLoad(boundsTex,vec2i(0,i),0);
                var rel: vec3f = eye-center.xyz;
                var box: vec3f = textureLoad(boundsTex,vec2i(1,i),0).xyz;
                var test: vec2f = clipSlabs(rel,ray,box,vec2f(start,best.x));
                if (test.y<=test.x) { continue; }
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var o: vec3f = vec3f(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
                var d: vec3f = vec3f(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
                var slab: vec2f = clipSlabs(o,d,vec3f(u.w,v.w,w.w),vec2f(-1000.0,1000.0));
                if (slab.x>=min(slab.y,best.x)) { continue; }
                if (center.w<5.0 || center.w>=14.0 || floor(center.w)==8.0) {
                    slab = masonry(o,d,vec3f(u.w,v.w,w.w),slab,center.w);
                }
                // A thin curved sheet with deep cuts between the palm leaflets.
                if (floor(center.w)==10.0) {
                    var dim: vec3f = vec3f(u.w,v.w,w.w);
                    var a: vec3f = o/dim;
                    var b: vec3f = d/dim;
                    var aa: f32 = 0.89*b.y*b.y;
                    var bb: f32 = 0.89*a.y*b.y-0.5*b.z;
                    var cc: f32 = 0.89*(a.y*a.y-1.0)-a.z;
                    var disc: f32 = bb*bb-aa*cc;
                    if (disc<=0.0) { continue; }
                    var safe: f32 = -bb-(step(0.0,bb)*2.0-1.0)*sqrt(disc);
                    for (var root: i32 = 0; root<2; root++) {
                        var dist: f32 = safe/max(0.00000001,aa);
                        if (root==1) { dist = cc/safe; }
                        if (dist<=start || dist>=best.x || dist<slab.x-0.001 || dist>slab.y+0.001) { continue; }
                        var pt: vec3f = (o+dist*d)/dim;
                        var cut: f32 = 1.0-sq(pt.y);
                        var rib: f32 = fract(11.271*pt.y-1.431*abs(pt.x)+0.079*sin(17.0*pt.y));
                        if (center.w>=10.81) { cut *= 0.151+0.849*smoothstep(0.063,0.407,rib); }
                        if (sq(pt.x)<cut) { best = vec3f(dist,f32(i),0.007); }
                    }
                    continue;
                }
                if (center.w>=9.0 && center.w<12.0) {
                    var extent: vec3f = vec3f(u.w,v.w,w.w);
                    var a: vec3f = o/extent;
                    var b: vec3f = d/extent;
                    var aa: f32 = max(0.0000001,dot(b,b));
                    var mid: f32 = -dot(a,b)/aa;
                    var radial: vec3f = a+mid*b;
                    var gap: f32 = 1.0-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    var dt: f32 = sqrt(gap/aa);
                    slab = vec2f(mid-dt,mid+dt);
                }
                if (center.w>=12.0 && center.w<14.0) {
                    var aa: f32 = dot(d.xz,d.xz);
                    var mid: f32 = -dot(o.xz,d.xz)/max(0.0000001,aa);
                    var radial: vec2f = o.xz+mid*d.xz;
                    var gap: f32 = u.w*u.w-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    var dt: f32 = sqrt(gap/max(0.0000001,aa));
                    slab = vec2f(max(mid-dt,slab.x),min(mid+dt,slab.y));
                }
                if (slab.x>start && slab.x<min(slab.y,best.x)) {
                    best = vec3f(slab.x,f32(i),slab.y-slab.x);
                }
            }
        }
    }
    return best;
}
fn sun() -> vec3f { return normalize(vec3f(-0.51,0.217,1.0)); }
// Parallel solar rays through an orthographic slice shared by surfaces and mist.
fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    var axis: vec3f = sun()/sun().z;
    var start: vec3f = vec3f((pixel-vec2f(256.0,128.0))*0.077,0.0)+axis*142.0;
    var reach: f32 = 150.0;
    if (moved) { reach = 212.0; }
    var hit: vec3f = trace(start,-axis,64,0.0,reach,vec2i(pixel/8.0));
    return vec4f(142.0-hit.x,hit.z,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
