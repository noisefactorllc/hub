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
    aperture: f32,
    sway: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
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

// Break the rounded cobbles along three joint planes.
fn facets(q: vec3f) -> vec3f {
    return vec3f(q.x+0.77*q.y+0.131*q.z,q.y-0.739*q.z-0.413*q.x,q.z-0.557*q.x+0.73*q.y);
}
fn widths(key: f32) -> vec3f {
    var shift: f32 = 0.151*fract(key);
    return vec3f(0.837+shift,0.923-0.619*shift,1.016-shift);
}
// The lip can curl back over the mouth. Test both crossings of the flared sheet.
fn ruffledOrchidPetalCutout(st: vec2f, seed: f32) -> f32 {
    var u: f32 = sat((st.y+1.0)*0.5);
    var flare: f32 = 0.067+0.431*sq(u)+0.339*u;
    var ruffle: f32 = (0.043*sin(u*8.0+seed*11.3)+0.031*cos(u*15.0-seed*7.1))*smoothstep(0.28,0.92,u);
    var tip: f32 = 0.069*sin(st.x*13.0+seed*6.2831853)+0.033*sin(st.x*21.3+seed*3.71);
    var border: f32 = 0.897+tip-0.119*sq(st.x)-st.y;
    return min(flare+ruffle-abs(st.x),min(border,st.y+1.0));
}

fn flutedSheet(o: vec3f, d: vec3f, seed: f32, span: vec2f) -> f32 {
    var p: vec3f = o+span.x*d;
    var a: f32 = 0.413*sq(d.y)+0.201*sq(d.x);
    var b: f32 = 0.413*(p.y+1.0)*d.y+0.201*p.x*d.x-0.5*d.z;
    var c: f32 = 0.413*sq(p.y+1.0)+0.201*sq(p.x)-0.841-p.z;
    var disc: f32 = b*b-a*c;
    if (disc<=0.0) { return 1000.0; }
    var safe: f32 = -b-(step(0.0,b)*2.0-1.0)*sqrt(disc);
    var nearest: f32 = 1000.0;
    for (var passId: i32 = 0; passId<2; passId++) {
        var dist: f32 = c/safe;
        if (passId==1) {
            if (abs(a)<0.0000001) { continue; }
            dist = safe/a;
        }
        var hit: f32 = span.x+dist;
        if (hit<span.x-0.00001 || hit>=min(nearest,span.y+0.00001)) { continue; }
        var uv: vec2f = p.xy+d.xy*dist;
        if (ruffledOrchidPetalCutout(uv,seed)>0.0) { nearest = hit; }
    }
    return nearest;
}
// Recover the local parabola from the endpoints and midpoint. Each chord
// is clipped to a narrow axial slab before solving its circular cross section.
fn fiber(o: vec3f, d: vec3f, arc: vec4f, span: vec2f, key: f32) -> f32 {
    var nearest: f32 = 1000.0;
    for (var k: i32 = 0; k<4; k++) {
        var y: f32 = -1.0+0.5*f32(k);
        var offset: vec2f = arc.xy*(1.0-y*y);
        var slope: vec2f = -arc.xy*(2.0*y+0.5)/arc.z;
        var p: vec2f = o.xz-offset-(o.y-y*arc.z)*slope;
        var v: vec2f = d.xz-d.y*slope;
        // Solve a conic frustum over each chord, with identical radii at the joins.
        var flare: f32 = 0.0;
        if (key>2.5 && key<3.0) { flare = 0.359*arc.w; }
        var slopeR: f32 = flare*(0.625+0.5*y)/arc.z;
        var startR: f32 = arc.w+flare*sq(0.5*y+0.5);
        var R: f32 = startR+(o.y-y*arc.z)*slopeR;
        var dr: f32 = d.y*slopeR;
        var aa: f32 = dot(v,v)-dr*dr;
        var inv: f32 = (step(0.0,d.y)*2.0-1.0)/max(0.0000001,abs(d.y));
        var head: f32 = (y*arc.z-o.y-0.003*arc.w)*inv;
        var tail: f32 = ((y+0.5)*arc.z-o.y+0.003*arc.w)*inv;
        var lo: f32 = max(span.x,min(head,tail));
        var hi: f32 = min(span.y,max(head,tail));
        if (lo>=hi) { continue; }
        var base: vec2f = p+v*lo;
        var rad: f32 = R+dr*lo;
        var c: f32 = dot(base,base)-rad*rad;
        if (c<=0.0) { nearest = min(nearest,lo); continue; }
        var b: f32 = dot(base,v)-rad*dr;
        var disc: f32 = b*b-aa*c;
        if (disc<=0.0) { continue; }
        var denom: f32 = sqrt(disc)-b;
        if (denom>0.0 && c<(hi-lo)*denom) { nearest = min(nearest,lo+c/denom); }
    }
    return nearest;
}

// A wrack frond drapes back down toward the pool on either side of its arch.
fn wrack(p: vec3f, d: vec3f, span: vec2f, seed: f32) -> f32 {
    var q: vec3f = p+d*span.x;
    var b: f32 = q.y*d.y+0.5*d.z;
    var c: f32 = q.y*q.y+q.z-0.841;
    var a: f32 = d.y*d.y;
    var disc: f32 = b*b-a*c;
    if (disc<=0.0) { return 1000.0; }
    var safe: f32 = -b-(step(0.0,b)*2.0-1.0)*sqrt(disc);
    var nearest: f32 = 1000.0;
    for (var k: i32 = 0; k<2; k++) {
        var dt: f32 = c/safe;
        if (k==1) {
            if (a<0.0000001) { continue; }
            dt = safe/a;
        }
        var t: f32 = dt+span.x;
        if (t<span.x || t>=min(nearest,span.y)) { continue; }
        var st: vec2f = q.xy+dt*d.xy;
        var mid: f32 = 0.271*sin(st.y*5.33+seed*12.0);
        var width: f32 = (0.601+0.123*sin(st.y*17.3+seed*0.737))*sqrt(max(0.0,1.0-st.y*st.y));
        if (abs(st.x-mid)<width) { nearest = t; }
    }
    return nearest;
}
fn trace(eye: vec3f, ray: vec3f, row: i32, start: f32, limit: f32, sunCell: vec2i) -> vec4f {
    var best: vec4f = vec4f(limit,-1.0,limit,-1.0);
    var dir: vec3f = ray;
    var slope: vec2f = dir.xy/max(vec2f(0.000001),abs(dir.xy)+vec2f(max(dir.z,0.0)));
    var cell: vec2i = clamp(vec2i((slope+vec2f(1.0))*vec2f(48.0,32.0)),vec2i(0),vec2i(95,63));
    if (row == 128) { cell = sunCell; }
    for (var g: i32 = 0; g<8; g++) {
        var bits: vec4f = textureLoad(binsTex,cell+vec2i(96*g,row),0);
        if (dir.z<=0.0 && row<128) { bits = vec4f(16777215.0); }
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
                var test: vec2f = clipSlabs(rel,ray,box,vec2f(start,best.z));
                if (test.y<=test.x) { continue; }
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var o: vec3f = vec3f(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
                var d: vec3f = vec3f(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
                var extent: vec3f = vec3f(u.w,v.w,w.w);
                var slab: vec2f = clipSlabs(o,d,extent,vec2f(start,best.z));
                if (slab.x>=slab.y) { continue; }
                var p: vec3f = o/extent;
                var delta: vec3f = d/extent;
                var t: f32 = slab.x;
                if (center.w<1.0) {
                    t = flutedSheet(p,delta,center.w,slab);
                } else if (center.w>=2.0 && center.w<4.0) {
                    var arc: vec4f = textureLoad(poseTex,vec2i(4,i),0);
                    t = fiber(o,d,arc,slab,center.w);
                } else if ((center.w>=5.0 && center.w<6.0) || center.w>=7.0) {
                    t = wrack(p,delta,slab,center.w);
                } else {
                    if (center.w>=6.0 && center.w<7.0) {
                        slab = clipSlabs(facets(p),facets(delta),widths(center.w),slab);
                        if (slab.x>=slab.y) { continue; }
                        t = slab.x;
                    }
                    var aa: f32 = max(dot(delta,delta),0.0000001);
                    var mid: f32 = -dot(p,delta)/aa;
                    var radial: vec3f = p+mid*delta;
                    var gap: f32 = 1.0-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    var dt: f32 = sqrt(gap/aa);
                    t = max(t,mid-dt);
                    if (t>=min(mid+dt,slab.y)) { continue; }
                }
                if (t<=start || t>=best.z) { continue; }
                if (t<best.x) {
                    best = vec4f(t,f32(i),best.x,best.y);
                    if (center.w>=1.0 || row!=0) { best.z = best.x; best.w = -1.0; }
                } else {
                    best.z = t;
                    best.w = f32(i);
                }
            }
        }
    }
    return best;
}
fn sun() -> vec3f { return normalize(vec3f(0.611,0.231,1.0)); }
// Parallel solar rays through an orthographic slice shared by surfaces and mist.
fn draw(pixel: vec2f) -> vec4f {
    var axis: vec3f = sun()/sun().z;
    var start: vec3f = vec3f((pixel-vec2f(256.0,128.0))*0.077,0.0)+axis*142.0;
    var hit: vec4f = trace(start,-axis,128,0.0,150.0,vec2i(pixel/8.0));
    return vec4f(142.0-hit.x,hit.y,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
