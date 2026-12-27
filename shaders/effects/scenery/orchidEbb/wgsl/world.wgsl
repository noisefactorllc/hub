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
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var poseTex: texture_2d<f32>;
@group(0) @binding(3) var boundsTex: texture_2d<f32>;
@group(0) @binding(4) var solarTex: texture_2d<f32>;
@group(0) @binding(5) var binsTex: texture_2d<f32>;
@group(0) @binding(6) var peakTex: texture_2d<f32>;
@group(0) @binding(7) var crestTex: texture_2d<f32>;
@group(0) @binding(8) var cloudTex: texture_2d<f32>;
@group(0) @binding(9) var vaporTex: texture_2d<f32>;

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

fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn bell(x: f32) -> f32 { return exp(-x*x); }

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
@group(0) @binding(10) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(11) var<uniform> viewTanHalfFov: f32;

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

fn orchidView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.481*(uniforms.travel-0.5)-0.067,0.496+0.311*(uniforms.altitude-0.5)+0.041*cos(t),0.691*(uniforms.approach-0.5)-0.231);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    if (eye.y<0.271) { eye.y = 0.18+0.008281/(0.362-eye.y); }
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var portrait: f32 = 1.0-smoothstep(0.67,1.471,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.53);
    if (rigChanged()) { film *= rigFov(); }
    var t: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.014*uniforms.sway*sin(t));
    var yz: vec2f = turn(vec2f(film.y,0.941-0.251*portrait),-0.093-0.031*cos(t*2.0)-0.131*portrait);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-0.051+0.047*(uniforms.travel-0.5)-0.061*portrait);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn trace(eye: vec3f, ray: vec3f, row: i32, start: f32, limit: f32, sunCell: vec2i) -> vec4f {
    var best: vec4f = vec4f(limit,-1.0,limit,-1.0);
    var dir: vec3f = ray;
    var slope: vec2f = dir.xy/max(vec2f(0.000001),abs(dir.xy)+vec2f(abs(dir.z)));
    var cell: vec2i = clamp(vec2i((slope+vec2f(1.0))*vec2f(48.0,32.0)),vec2i(0),vec2i(95,63));
    if (row == 128) { cell = sunCell; }
    var moved: bool = orchidView()>0.0;
    for (var g: i32 = 0; g<20; g++) {
        if (g==8 && (!moved || row==128)) { break; }
        var bits: vec4f = textureLoad(binsTex,cell+vec2i(96*g,row),0);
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
                    if (moved && row==0 && t<=start) {
                        var endT: f32 = clipSlabs(o,d,extent,vec2f(start,1000.0)).y;
                        var back: f32 = fiber(o+d*endT,-d,arc,vec2f(0.0,endT-start),center.w);
                        t = endT-back;
                    }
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
                    if (moved && row==0 && t<=start) { t = min(mid+dt,slab.y); }
                }
                if (t<=start || t>=best.z) { continue; }
                if (t<best.x) {
                    best = vec4f(t,f32(i),best.x,best.y);
                    if (center.w>=1.0 || row==128 || (row==64 && !moved)) { best.z = best.x; best.w = -1.0; }
                } else {
                    best.z = t;
                    best.w = f32(i);
                }
            }
        }
    }
    return best;
}

// Search back from the other end of the petal box for a folded-under lip.
fn orchidFar(eye: vec3f, ray: vec3f, hit: vec4f) -> vec2f {
    if (hit.y<0.0) { return hit.zw; }
    var i: i32 = i32(hit.y);
    var center: vec4f = textureLoad(boundsTex,vec2i(0,i),0);
    if (center.w>=1.0) { return hit.zw; }
    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var rel: vec3f = eye-center.xyz;
    var o: vec3f = vec3f(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
    var d: vec3f = vec3f(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
    var extent: vec3f = vec3f(u.w,v.w,w.w);
    var slab: vec2f = clipSlabs(o,d,extent,vec2f(hit.x,hit.z));
    if (slab.y<=slab.x) { return hit.zw; }
    var back: f32 = flutedSheet((o+d*slab.y)/extent,-d/extent,center.w,vec2f(0.0,slab.y-slab.x));
    var fold: f32 = slab.y-back;
    if (fold>hit.x+0.00003+0.000002*hit.x && fold<hit.z) { return vec2f(fold,hit.y); }
    return hit.zw;
}

fn sun() -> vec3f { return normalize(vec3f(0.611,0.231,1.0)); }

fn transmission(p: vec3f) -> f32 {
    var xy: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.077+vec2f(255.5,127.5);
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    var base: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var z: vec4f = vec4f(textureLoad(solarTex,base,0).x,textureLoad(solarTex,base+vec2i(1,0),0).x,
                  textureLoad(solarTex,base+vec2i(0,1),0).x,textureLoad(solarTex,base+vec2i(1,1),0).x);
    var amount: vec4f = smoothstep(vec4f(-0.15),vec4f(0.36),vec4f(p.z)-z+vec4f(0.29));
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    var border: f32 = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}
// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.
fn cutPatch(h: vec4f, uv: vec2f, vel: vec2f, height: f32, dy: f32, span: f32) -> f32 {
    if (height+dy*span>max(max(h.x,h.y),max(h.z,h.w))) { return 100.0; }
    var sl: vec2f = h.yz-vec2f(h.x);
    var twist: f32 = h.x-h.y-h.z+h.w;
    var c: f32 = height-h.x-dot(uv,sl)-twist*uv.x*uv.y;
    if (c<=0.0) { return 0.0; }
    var m: f32 = dy-dot(vel,sl)-twist*dot(uv,vel.yx);
    var q: f32 = -twist*vel.x*vel.y;
    var disc: f32 = m*m-4.0*q*c;
    if (disc>=0.0) {
        var denom: f32 = sqrt(disc)-m;
        if (denom>0.0000001) {
            var root: f32 = 2.0*c/denom;
            if (root<=span) { return root; }
        }
    }
    return 100.0;
}

fn shoreHit(eye: vec3f, ray: vec3f, limit: f32, scroll: f32) -> vec2f {
    var origin: vec2f = (eye.xz+vec2f(18.0,scroll))*12.0;
    var velocity: vec2f = ray.xz*12.0;
    var dir: vec2f = step(vec2f(0.0),velocity);
    var inv: vec2f = (dir*2.0-vec2f(1.0))/max(abs(velocity),vec2f(0.0000001));
    if (ray.y>=-0.000001) { return vec2f(200.0,0.0); }
    var span: f32 = limit;
    var a: f32 = (eye.y-0.117)/max(0.000001,-ray.y);
    var checkTo: f32 = 0.0;
    for (var k: i32 = 0; k<352; k++) {
        if (a>=span) { break; }
        var h: f32 = eye.y+ray.y*a;
        var g: vec2f = origin+velocity*(a+0.00002);
        // Mirror whole cells and their parent tiles together across the shelf edges.
        if (!rigChanged() && (g.x<0.0 || g.x>=512.0 || k>=184)) { break; }
        if (a>=checkTo-0.000001) {
            var tile: vec2f = floor(g*0.125);
            var boundary: vec2f = ((tile+dir)*8.0-origin)*inv;
            if (velocity.x==0.0) { boundary.x = span; }
            if (velocity.y==0.0) { boundary.y = span; }
            checkTo = min(span,min(boundary.x,boundary.y));
            var ridge: i32 = (i32(tile.x)%128+128)%128;
            var ceiling: f32 = textureLoad(peakTex,vec2i(min(ridge,127-ridge),(i32(tile.y)%72+72)%72),0).x;
            if (eye.y+ray.y*checkTo>ceiling) {
                a = max(a+0.000015,checkTo);
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var next: vec2f = (cell+dir-origin)*inv;
        if (velocity.x==0.0) { next.x = span; }
        if (velocity.y==0.0) { next.y = span; }
        var b: f32 = min(span,min(next.x,next.y));
        var indexX: i32 = (i32(cell.x)%1024+1024)%1024;
        var i: vec2i = vec2i(min(indexX,1023-indexX),(i32(cell.y)%576+576)%576);
        var uv: vec2f = origin+velocity*a-cell;
        var walked: vec2f = velocity;
        if (indexX>=512) {
            uv.x = 1.0-uv.x;
            walked.x = -walked.x;
        }
        var beach: f32 = cutPatch(textureLoad(crestTex,i+vec2i(0,576),0),uv,walked,h,ray.y,b-a);
        var sea: f32 = cutPatch(textureLoad(crestTex,i,0),uv,walked,h,ray.y,b-a);
        if (min(beach,sea)<99.0) { return vec2f(a+min(sea,beach),step(sea,beach)); }
        a = max(a+0.000015,b);
    }
    // Only unresolved grazing rays can exhaust the walk. Continue at the
    // mean tidal elevation, behind the last tile known to be unobstructed.
    if (rigChanged() && a<span) {
        var tide: f32 = 0.019+0.016*cos(6.28318530718*fract(uniforms.time));
        var farT: f32 = max(a,(eye.y-tide)/max(-ray.y,0.000001));
        if (farT<span) { return vec2f(farT,1.0); }
    }
    return vec2f(200.0,0.0);
}

fn heightAt(p: vec2f, zScroll: f32, band: i32) -> f32 {
    var q: vec2f = (p+vec2f(18.0,zScroll))*12.0;
    if (rigChanged() && (q.x<0.0 || q.x>=512.0)) {
        q.x = 512.0-abs(wrapMod(q.x,1024.0)-512.0);
    }
    q.x = clamp(q.x,0.0,511.999);
    q.y = clamp(wrapMod(q.y,576.0),0.0,575.99994);
    var h: vec4f = textureLoad(crestTex,vec2i(q)+vec2i(0,band),0);
    var f: vec2f = fract(q);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
fn surfHeight(xz: vec2f, scroll: f32) -> f32 { return heightAt(xz,scroll,0); }
fn beachHeight(xz: vec2f, scroll: f32) -> f32 { return heightAt(xz,scroll,576); }

fn openSky(slope: vec2f) -> vec3f {
    let grid: vec2f = vec2f(816.0, 336.0);
    let q: vec2f = (slope + vec2f(1.205, 0.017)) / vec2f(2.41, 0.963) * grid - vec2f(0.5);
    let pt: vec2f = clamp(q, vec2f(0.0), grid - vec2f(1.001));
    let i: vec2i = vec2i(pt);
    let f: vec2f = fract(pt);
    let a: vec3f = mix(textureLoad(cloudTex, i, 0), textureLoad(cloudTex, i + vec2i(1, 0), 0), f.x).rgb;
    let b: vec3f = mix(textureLoad(cloudTex, i + vec2i(0, 1), 0), textureLoad(cloudTex, i + vec2i(1, 1), 0), f.x).rgb;
    return mix(a, b, f.y);
}

fn origHorizon(eye: vec3f, ray: vec3f) -> vec3f {
    let slope: vec2f = ray.xy / max(0.071, ray.z);
    var color: vec3f = openSky(slope);
    if (slope.y > 0.319) { return color; }
    for (var i: i32 = 0; i < 3; i++) {
        let j: f32 = f32(i);
        let z: f32 = 116.1 - 36.0 * j;
        let x: f32 = eye.x + slope.x * (z - eye.z);
        let y: f32 = (eye.y + slope.y * (z - eye.z)) / z;
        let u: f32 = x * (0.019 + 0.031 * j) + 0.193 + 1.79 * j;
        let id: f32 = hashCell(vec2i(vec2f(floor(u), 312.0 + j)));
        let frac: f32 = fract(u) - 0.413 - 0.239 * id;
        let bare: f32 = fbm(vec2f(x * 0.337, 71.3 + j * 4.21));
        let swell: f32 = 0.41 + 0.59 * smoothstep(0.187, 0.719, id);
        let summit: f32 = swell * (0.013 + 0.089 * id) * (1.11 - 0.237 * j) * bell(frac * (4.21 + 0.43 * id));
        var top: f32 = summit + 0.057 * (bare - 0.577) + 0.027 * (1.0 - j);
        if (j < 0.5) { top += 0.043 * bell((slope.x - 0.334) * 5.61); }
        let tree: f32 = fract(x * 2.191);
        let height: f32 = 0.0027 + 0.0061 * hashCell(vec2i(vec2f(floor(2.191 * x), j)));
        var pine: f32 = height * (1.0 - abs(2.0 * tree - 1.0));
        pine *= 0.317 + 1.339 * noise2(vec2f(0.739 * x, 13.0));
        top += 0.031 * (fbm(vec2f(x * 0.119 + 11.43 * j, y * 6.919)) - 0.591);
        let under: f32 = top + pine - y;
        if (under < -0.001) { continue; }
        var rock: vec3f = mix(vec3f(0.121, 0.077, 0.141), vec3f(0.037, 0.024, 0.054), 0.5 * j);
        let face: f32 = noise2(vec2f(1.491 * x + 19.71 * y, y * 41.93));
        rock *= 0.519 + 0.327 * face + 0.767 * sat(frac * 3.13);
        let spray: f32 = 0.21 * fbm(vec2f(x * 0.141 + 0.71 * sin(6.28318530718 * fract(uniforms.time)), y * 121.3));
        let mist: f32 = sat(0.131 + 0.221 * (2.0 - j) + exp(-31.0 * max(0.0, y)) * (0.367 + 0.433 * uniforms.veil + 1.419 * spray));
        rock = mix(rock, vec3f(0.497, 0.311, 0.437), mist);
        color = mix(color, rock, smoothstep(-0.001, 0.002, under));
    }
    let surf: f32 = exp(-sq(slope.y * 37.0));
    return mix(color, vec3f(0.627, 0.411, 0.566), 0.573 * surf);
}

fn orchidCaldera(p: vec2f) -> vec2f {
    let u: vec2f = floor(p);
    let f: vec2f = fract(p);
    let c: vec2f = vec2f(hashCell(vec2i(u)), hashCell(vec2i(u + vec2f(7.0, 131.0))));
    let d: vec2f = f - vec2f(0.33) - 0.34 * c;
    let r: f32 = length(d) / (0.091 + 0.279 * c.x * c.y);
    let high: f32 = exp(-sq((r - 0.917) * 4.97));
    let floorLight: f32 = 1.0 - smoothstep(0.39, 0.917, r);
    return vec2f(0.441 * high + floorLight * (1.19 * d.x - 0.359), exp(-3.07 * r));
}

fn orchidSky360(dir: vec3f, t: f32) -> vec3f {
    let el: f32 = max(dir.y, 0.0);
    let moonDir: vec3f = normalize(vec3f(0.549, 0.334, 1.0));
    let moonDot: f32 = dot(dir, moonDir);
    let moonAng: f32 = acos(clamp(moonDot, -1.0, 1.0));

    // Twilight lilac-rose to deep nocturnal plum sky dome.
    var sky: vec3f = mix(vec3f(0.613, 0.327, 0.469), vec3f(0.179, 0.113, 0.261), smoothstep(0.019, 0.48, el));
    sky = mix(sky, vec3f(0.098, 0.064, 0.168), smoothstep(0.45, 0.96, el));

    // Warm sunset/moonrise rose glow in 3D spherical coordinates (no rear echo, no seam).
    let glowDir: vec3f = normalize(vec3f(0.753, 0.06, 1.0));
    let glowAng: f32 = acos(clamp(dot(dir, glowDir), -1.0, 1.0));
    sky += vec3f(0.197, 0.083, 0.061) * bell(glowAng * 1.85) * exp(-3.4 * el);
    sky += vec3f(0.048, 0.029, 0.072) * exp(-4.2 * abs(dir.y));

    // Pinch-free curved cloud shell UV (isotropic across zenith, seamless across 180 deg).
    let tShell: f32 = sqrt(196.0 * el * el + 29.0) - 14.0 * el;
    let shellUV: vec2f = dir.xz * tShell;

    // Subtle crisp twilight stars in high dark sky away from the bright moon.
    let sGrid: vec2f = shellUV * 44.0;
    let sCell: vec2f = floor(sGrid);
    let sFrac: vec2f = fract(sGrid) - vec2f(0.5);
    let sH: f32 = hashCell(vec2i(sCell));
    let sOff: vec2f = (vec2f(hashCell(vec2i(sCell + vec2f(17.0, 3.0))), hashCell(vec2i(sCell + vec2f(5.0, 29.0)))) - vec2f(0.5)) * 0.36;
    let star: f32 = smoothstep(0.958, 0.999, sH) * exp(-44.0 * dot(sFrac - sOff, sFrac - sOff));
    let starVis: f32 = smoothstep(0.20, 0.62, el) * smoothstep(0.32, 0.68, moonAng);
    sky += vec3f(0.58, 0.48, 0.72) * star * starVis;

    // Giant cratered lilac moon in exact world-space slope projection (dir.z >= 0.71 across full disk),
    // matching cloud.glsl pixel-for-pixel so intermediate orchidView() blends never double-image the moon.
    if (dir.z > 0.25) {
        let mSlope: vec2f = dir.xy / dir.z;
        let p: vec2f = (mSlope - vec2f(0.549, 0.334)) / 0.342;
        let r: f32 = length(p);
        let fwdGate: f32 = smoothstep(0.25, 0.45, dir.z);
        sky += vec3f(0.209, 0.091, 0.157) * exp(-3.67 * max(0.0, r - 0.919)) * fwdGate;
        if (r < 1.011) {
            let z: f32 = sqrt(max(0.0, 1.0 - dot(p, p)));
            let n: vec3f = vec3f(p, z);
            let uv: vec2f = p + vec2f(0.269, -0.147) * z;
            let basin: f32 = fbm(uv * 3.431 + vec2f(z * 0.313));
            let scar: f32 = fbm(uv * 11.71 + vec2f(2.831 * basin));
            let high: f32 = smoothstep(0.443, 0.611, 0.56 * basin + 0.44 * scar);
            let craters: vec2f = orchidCaldera(uv * 4.879) + 0.591 * orchidCaldera(uv * 13.1) + 0.359 * orchidCaldera(uv * 27.31);
            let lit: f32 = sat(dot(n, normalize(vec3f(0.921, 0.349, 0.169))));
            let maria: vec3f = mix(vec3f(0.111, 0.071, 0.199), vec3f(0.917, 0.571, 0.741), high);
            var granite: vec3f = maria * (0.419 + 0.971 * lit) * max(0.13, 0.319 + scar + craters.x);
            granite += vec3f(0.629, 0.391, 0.351) * craters.y + vec3f(0.291, 0.133, 0.209) * lit;
            let limb: f32 = exp(-sq((r - 0.961) * 16.91));
            granite += vec3f(0.419, 0.217, 0.419) * limb * (0.113 + 0.891 * lit);
            granite += vec3f(0.931, 0.511, 0.533) * pow(max(0.0001, lit), 4.181) * (0.211 + high);
            let phase: f32 = smoothstep(-0.713, 0.971, p.x + 0.168 * p.y);
            sky = mix(sky, granite, (0.197 + 0.733 * phase) * (1.0 - smoothstep(0.981, 1.011, r)));
        }
    }

    // Looping 2*pi-periodic dusk clouds: soft overhead wisps + warm coral offshore veil in front of moon.
    let drift: vec2f = vec2f(0.082 * sin(t), 0.063 * cos(t));
    let wispA: f32 = fbm(turn(shellUV, 0.28) * vec2f(0.55, 0.92) + drift * 0.7);
    let wispB: f32 = fbm(shellUV * 1.45 - drift * 0.55 + vec2f(0.42 * wispA));
    let highCloud: f32 = smoothstep(0.46, 0.76, 0.62 * wispA + 0.38 * wispB) * smoothstep(0.04, 0.26, el) * (0.28 + 0.22 * uniforms.veil);
    let highLit: f32 = sat(0.32 + 0.55 * smoothstep(-0.2, 0.85, moonDot) + 0.25 * (wispB - 0.45));
    let highCol: vec3f = mix(vec3f(0.225, 0.128, 0.285), vec3f(0.78, 0.44, 0.49), highLit);
    sky = mix(sky, highCol, highCloud * 0.52);

    let bankBand: f32 = smoothstep(0.014, 0.095, el) * (1.0 - smoothstep(0.22, 0.56, el));
    if (bankBand > 0.001) {
        let bUV: vec2f = shellUV * vec2f(0.44, 0.62) + drift;
        let bankA: f32 = fbm(bUV + vec2f(1.9, -0.7));
        let bankB: f32 = fbm(bUV * 2.35 + vec2f(0.45 * bankA) - drift * 0.5);
        let dens: f32 = sat(2.25 * (bankA - 0.45) + 0.58 * (bankB - 0.42));
        let alpha: f32 = sat(dens * bankBand * (0.44 + 0.34 * uniforms.veil));
        let litB: f32 = sat(0.42 + 0.44 * smoothstep(-0.25, 0.88, moonDot) + 0.18 * (bankB - 0.4));
        let duskCol: vec3f = mix(vec3f(0.251, 0.131, 0.269), vec3f(1.18, 0.54, 0.46), litB);
        sky = mix(sky, duskCol, alpha);
    }

    return sky;
}

fn horizon360(eye: vec3f, ray: vec3f) -> vec3f {
    let dir: vec3f = normalize(ray);
    let t: f32 = 6.28318530718 * fract(uniforms.time);
    var color: vec3f = orchidSky360(dir, t);

    // Below-horizon distant twilight sea plane (beyond 35m lagoon trace in direct/aerial views).
    if (dir.y < 0.0) {
        let hDir: vec2f = normalize(dir.xz + vec2f(0.00001, 0.0));
        let moonAz: vec2f = normalize(vec2f(0.549, 1.0));
        let ripple: f32 = fbm(hDir * 14.0 + vec2f(0.18 * sin(t), -dir.y * 28.0 + 0.14 * cos(t)));
        let glitter: f32 = pow(max(0.0001, dot(hDir, moonAz)), 18.0) * exp(14.0 * dir.y) * (0.45 + 0.85 * ripple);
        var sea: vec3f = mix(vec3f(0.145, 0.088, 0.188), vec3f(0.085, 0.049, 0.112), smoothstep(0.0, 0.22, -dir.y));
        sea += vec3f(0.95, 0.58, 0.52) * glitter * 0.42;
        color = mix(color, sea, smoothstep(0.0, 0.018, -dir.y));
    }

    // 3 concentric 360-degree misty pine-clad coastal coves and headlands around lagoon center (0, 4).
    // Exact integer slot & pine counts + unit-circle hz noise guarantee zero 180-degree seam.
    if (dir.y < 0.34 && dir.y > -0.04) {
        let relC: vec2f = eye.xz - vec2f(0.0, 4.0);
        let aCyl: f32 = dot(dir.xz, dir.xz);
        if (aCyl > 0.00001) {
            let bCyl: f32 = dot(relC, dir.xz);
            let rrC: f32 = dot(relC, relC);
            for (var i: i32 = 0; i < 3; i++) {
                let j: f32 = f32(i);
                let radR: f32 = 118.0 - 33.0 * j;
                let cCyl: f32 = rrC - radR * radR;
                let disc: f32 = bCyl * bCyl - aCyl * cCyl;
                if (disc <= 0.0) { continue; }
                let tCyl: f32 = (-bCyl + sqrt(disc)) / aCyl;
                if (tCyl <= 0.2) { continue; }
                let pW: vec3f = eye + dir * tCyl;
                let y: f32 = pW.y / max(10.0, tCyl);
                if (y < -0.025 || y > 0.32) { continue; }

                let relP: vec2f = pW.xz - vec2f(0.0, 4.0);
                let hz: vec2f = normalize(relP);
                let az: f32 = atan2(relP.x, relP.y);

                let nHead: f32 = 16.0 + 6.0 * j;
                let u: f32 = (az * 0.15915494309 + 0.5) * nHead;
                let slotIdx: f32 = floor(u);
                let slot: f32 = slotIdx - nHead * floor(slotIdx / nHead);
                let id: f32 = hashCell(vec2i(vec2f(slot, 312.0 + j)));
                let uFrac: f32 = fract(u);
                let frac: f32 = uFrac - 0.5;
                let slotEdge: f32 = smoothstep(0.0, 0.14, 0.5 - abs(frac));

                // Keep a calm open moonlit bay toward the north and a secondary opening to the south,
                // framed by layered pine-clad headlands all around the 360-degree coastline.
                let northBay: f32 = exp(-sq(length(hz - vec2f(0.24, 0.97)) * 3.1));
                let southBay: f32 = exp(-sq(length(hz - vec2f(-0.14, -0.99)) * 2.9));
                let coveMask: f32 = sat(1.0 - 0.62 * northBay - 0.45 * southBay);

                let bare: f32 = fbm(hz * (18.0 - 3.5 * j) + vec2f(71.3 + j * 4.21, -13.7));
                let swell: f32 = 0.41 + 0.59 * smoothstep(0.187, 0.719, id);
                let summit: f32 = swell * (0.015 + 0.088 * id) * (1.11 - 0.237 * j) * bell(frac * (4.1 + 0.43 * id)) * slotEdge * coveMask;
                var top: f32 = summit + 0.044 * (bare - 0.56) * coveMask + 0.024 * (1.0 - j) * (0.35 + 0.65 * coveMask);
                if (j < 0.5) { top += 0.043 * bell(length(hz - normalize(vec2f(0.334, 1.0))) * 5.2); }

                let nPines: f32 = 1560.0 - 380.0 * j;
                let pU: f32 = (az * 0.15915494309 + 0.5) * nPines;
                let pSlotIdx: f32 = floor(pU);
                let pSlot: f32 = pSlotIdx - nPines * floor(pSlotIdx / nPines);
                let tree: f32 = fract(pU);
                let pHeight: f32 = 0.0027 + 0.0061 * hashCell(vec2i(vec2f(pSlot, j + 5.0)));
                var pine: f32 = pHeight * (1.0 - abs(2.0 * tree - 1.0));
                pine *= 0.317 + 1.339 * noise2(hz * (42.0 - 8.0 * j) + vec2f(13.0, j * 3.7));
                top += 0.026 * (fbm(hz * (11.5 - 2.1 * j) + vec2f(11.43 * j, y * 6.919)) - 0.591);

                let under: f32 = top + pine - y;
                if (under < -0.001) { continue; }

                var rock: vec3f = mix(vec3f(0.121, 0.077, 0.141), vec3f(0.037, 0.024, 0.054), 0.5 * j);
                let face: f32 = noise2(hz * (58.0 - 12.0 * j) + vec2f(19.71 * y, y * 41.93));
                rock *= 0.519 + 0.327 * face + 0.767 * sat(frac * slotEdge * 3.13 + 0.15);
                let spray: f32 = 0.21 * fbm(hz * 11.0 + vec2f(0.71 * sin(t), y * 82.0 + 0.43 * cos(t)));
                let mist: f32 = sat(0.131 + 0.221 * (2.0 - j) + exp(-31.0 * max(0.0, y)) * (0.367 + 0.433 * uniforms.veil + 1.419 * spray));
                rock = mix(rock, vec3f(0.497, 0.311, 0.437), mist);
                let baseClip: f32 = smoothstep(-0.012, 0.003, y);
                color = mix(color, rock, smoothstep(-0.001, 0.002, under) * baseClip);
            }
        }
    }

    let surf: f32 = exp(-sq(dir.y * 37.0));
    return mix(color, vec3f(0.627, 0.411, 0.566), 0.573 * surf);
}

fn horizon(eye: vec3f, ray: vec3f) -> vec3f {
    let viewW: f32 = sat(orchidView());
    var orig: vec3f = vec3f(0.0);
    if (viewW < 1.0) { orig = origHorizon(eye, ray); }
    if (viewW <= 0.0) { return orig; }
    var full: vec3f = horizon360(eye, ray);
    if (viewW >= 1.0) { return full; }
    return mix(orig, full, viewW);
}

fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    let i = vec2i(coord);
    let u = fract(coord);
    let a = mix(textureLoad(vaporTex,i,0),textureLoad(vaporTex,i+vec2i(1,0),0),u.x);
    let b = mix(textureLoad(vaporTex,i+vec2i(0,1),0),textureLoad(vaporTex,i+vec2i(1,1),0),u.x);
    let f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
fn tidalRock(p: vec3f, n: vec3f, ray: vec3f, key: f32, light: f32) -> vec3f {
    var grain: vec2f = volumeAt(p*1.73);
    var chip: vec2f = volumeAt(p*7.11+vec3f(0.133*grain.x));
    var dust: vec2f = volumeAt(p*27.71);
    var strata: f32 = grain.x;
    var fine: f32 = sat(0.517+1.97*(chip.x-0.5));
    var slip: f32 = sat(0.53+0.079*grain.y);
    var pores: f32 = sat(0.43+1.611*(dust.x-0.471));
    var pebble: vec3f = normalize(n+vec3f(0.051*chip.y+0.21*(pores-0.49),0.053*dust.y+0.63*(fine-0.49),0.079*grain.y));
    var away: f32 = orchidView();
    if (away>0.0) {
        // Constrain the porous relief to the tangent plane. The wet
        // face keeps its facet even when viewed from inside a stone.
        var bump: vec3f = pebble-n*dot(n,pebble);
        var face: vec3f = normalize(n+0.69*bump);
        pebble = mix(pebble,face,away);
        pebble = normalize(pebble);
        if (dot(pebble,ray)>0.0) { pebble = -pebble; }
    }
    var reflection: vec3f = reflect(ray,pebble);
    var fres: f32 = pow(1.0-sat(-dot(ray,pebble)),3.0);
    var wet: f32 = sat(0.67+slip-1.391*p.y);
    var moss: f32 = smoothstep(0.491,0.751,strata+0.233*pebble.y+0.071*slip);
    var basalt: vec3f = vec3f(0.064,0.039,0.083)*(0.43+0.891*strata);
    var kelp: vec3f = mix(vec3f(0.061,0.021,0.011),vec3f(0.194,0.117,0.043),step(6.47,key));
    var stone: vec3f = mix(basalt,kelp,moss)*(0.511+0.739*fine+0.53*pores);
    stone *= 0.226+0.421*sat(pebble.y)+0.337*sat(dot(pebble,sun()))*light;
    var glint: f32 = pow(sat(dot(reflection,sun())),51.0);
    stone += vec3f(0.291,0.204,0.337)*(0.071+fres)*wet*sat(reflection.y);
    stone += vec3f(0.981,0.591,0.461)*wet*(glint+0.291*pow(pores,7.0))*light;
    if (away>0.0) {
        var tide: f32 = bell((p.y-0.029+0.014*(fine-0.5))*49.1);
        var mineral: f32 = bell((strata+0.073*pores+0.041*fine-0.679)*47.0);
        var faceLight: f32 = sat(0.173+0.73*dot(pebble,sun()))*light;
        var film: vec3f = vec3f(0.251,0.141,0.139)*(0.187+faceLight)*mineral*(0.331+pores);
        film += vec3f(0.171,0.107,0.209)*tide*(0.19+fine)*wet;
        var skyWeight: f32 = wet*sat(reflection.y)*(0.041+0.371*fres);
        if (skyWeight>0.011) {
            var sky: vec3f = min(horizon(p,reflection),vec3f(2.17));
            film += sky*(skyWeight-0.011)*(0.271+0.37*slip);
        }
        stone += film*away;
    }
    return stone*(0.613+0.39*smoothstep(0.027,0.121,p.y));
}
fn ruffledOrchidNormalAndRim(baseN: vec3f, uAxis: vec3f, wAxis: vec3f, st: vec2f, seed: f32) -> vec4f {
  var u: f32 = clamp((st.y + 0.95) * 0.52, 0.0, 1.0);
  var flareW: f32 = 0.22 + 0.86 * pow(sin(u * 2.55), 0.72);
  var edgeProx: f32 = smoothstep(0.52, 1.0, abs(st.x) / max(0.08, flareW));
  var fluteWave: f32 = cos(st.x * 12.0 + sin(u * 9.0 + seed * 6.28) * 1.4);
  var frillCurl: f32 = sin(u * 11.0 + abs(st.x) * 16.0 + seed * 9.1) * edgeProx;
  var n: vec3f = normalize(baseN + uAxis * (0.117 * fluteWave + 0.167 * frillCurl) + wAxis * (0.18 * frillCurl));
  // Thin crystal-glass rim iridescence + dewdrop edge sparkle along crinkled outer edge
  var marginGlow: f32 = clamp(edgeProx * edgeProx + smoothstep(0.72, 0.96, u) * 0.65, 0.0, 1.0);
  return vec4f(n,marginGlow);
}

// A filament's radius and bend vary linearly along each clipped
// chord. Differentiate that same frustum, including the stem flare.
fn orchidFiberNormal(q: vec3f, arc: vec4f, key: f32) -> vec3f {
    var y: f32 = clamp(q.y/arc.z,-1.0,1.0);
    var begin: f32 = 0.5*min(3.0,floor(2.0*(1.0+y)))-1.0;
    var l: f32 = q.y-begin*arc.z;
    var tilt: vec2f = -arc.xy*(2.0*begin+0.5)/arc.z;
    var off: vec2f = q.xz-arc.xy*(1.0-begin*begin)-l*tilt;
    var flare: f32 = 0.0;
    if (key>2.5 && key<3.0) { flare = 0.359*arc.w; }
    var rate: f32 = flare*(0.625+0.5*begin)/arc.z;
    var radius: f32 = arc.w+flare*sq(0.5*begin+0.5)+l*rate;
    if (abs(q.y)>=arc.z && dot(off,off)<0.999*radius*radius) {
        return vec3f(0.0,2.0*step(0.0,y)-1.0,0.0);
    }
    var slope: f32 = -dot(off,tilt)-radius*rate;
    var local: vec3f = vec3f(off.x,slope,off.y);
    return local*inverseSqrt(max(0.0000000001,dot(local,local)));
}
fn nacre(eye: vec3f, ray: vec3f, hit: vec2f) -> vec4f {
    var p: vec3f = eye+ray*hit.x;
    var sunlit: f32 = transmission(p);
    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex, vec2i(0, i), 0);
    var u: vec4f = textureLoad(poseTex, vec2i(1, i), 0);
    var v: vec4f = textureLoad(poseTex, vec2i(2, i), 0);
    var w: vec4f = textureLoad(poseTex, vec2i(3, i), 0);
    var rel: vec3f = p - origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    var size: vec3f = vec3f(u.w, v.w, w.w);
    var st: vec3f = q / size;
    var key: f32 = origin.w;
    var away: f32 = orchidView();

    var grad: vec3f = st / size;
    var normal: vec3f = normalize(grad.x * u.xyz + grad.y * v.xyz + grad.z * w.xyz);
    var ndv: f32 = sat(abs(dot(normal, ray)));
    var fresnel: f32 = pow(1.0 - ndv, 2.4);

    if ((key>=5.0 && key<6.0) || key>=7.0) {
        var mid: f32 = 0.271*sin(st.y*5.33+key*12.0);
        var roll: f32 = st.x-mid;
        var blade: vec3f = normalize(w.xyz+v.xyz*(2.0*st.y*size.z/size.y)+u.xyz*(0.379*roll+0.421*sin(roll*11.41+st.y)));
        var fiberLight: f32 = 0.5+0.5*cos(49.71*roll+1.471*st.y);
        var wet: f32 = pow(1.0-sat(abs(dot(ray,blade))),3.1);
        var rim: f32 = pow(sat(dot(sun(),reflect(ray,blade))),23.0);
        var amber: vec3f = mix(vec3f(0.051,0.012,0.013),vec3f(0.113,0.099,0.021),fract(key));
        var frond: vec3f = amber*(0.391+0.323*st.y+0.217*fiberLight+0.497*bell(roll*23.0))+vec3f(0.761,0.443,0.317)*(rim+0.317*wet);
        if (away>0.0) {
            var side: f32 = smoothstep(-0.19,0.19,dot(ray,blade));
            var width: f32 = (0.601+0.123*sin(st.y*17.3+key*0.737))*sqrt(max(0.0,1.0-st.y*st.y));
            var seam: f32 = bell((width-abs(roll))*47.1);
            var through: f32 = sat(dot(blade,sun())*(2.0*side-1.0));
            frond *= 1.0+away*(0.37*through*sunlit+0.119*side-0.067);
            frond += away*vec3f(0.467,0.237,0.117)*(0.19+0.811*through)*(0.19+fiberLight)*seam;
        }
        return vec4f(frond,1.0);
    }
    if (key>=6.0) {
        var clip: vec3f = facets(st);
        var weight: vec3f = smoothstep(vec3f(-0.131),vec3f(0.0),abs(clip)-widths(key));
        var signs: vec3f = (2.0*step(vec3f(0.0),clip)-vec3f(1.0))*weight;
        var n: vec3f = st*0.491+signs.x*vec3f(1.0,0.77,0.131)+signs.y*vec3f(-0.413,1.0,-0.739)+signs.z*vec3f(-0.557,0.73,1.0);
        if (away>0.0) {
            var blend: vec3f = smoothstep(vec3f(-0.051),vec3f(-0.001),abs(clip)-widths(key));
            var sides: vec3f = (2.0*step(vec3f(0.0),clip)-vec3f(1.0))*blend;
            var face: vec3f = sides.x*vec3f(1.0,0.77,0.131)+sides.y*vec3f(-0.413,1.0,-0.739)+sides.z*vec3f(-0.557,0.73,1.0);
            var sphere: f32 = 1.0-max(blend.x,max(blend.y,blend.z));
            n = mix(n,st*sphere+face,away);
        }
        n = n/size;
        var facet: vec3f = normalize(u.xyz*n.x+v.xyz*n.y+w.xyz*n.z);
        return vec4f(tidalRock(p,facet,ray,key,sunlit),1.0);
    }
    if (key>=4.0) {
        var pollen: vec3f = vec3f(4.61,2.19,0.217)*(0.29+0.781*sat(normal.y)+fresnel);
        pollen += vec3f(1.17,0.47,0.16)*noise2(st.xy*11.71);
        if (away>0.0) {
            var cell: f32 = noise2(st.yz*21.7+vec2f(st.x*7.93));
            var lit: f32 = sat(dot(normal,sun()))*sunlit;
            pollen *= 1.0+away*(0.39*lit+0.191*cell-0.23);
            pollen += vec3f(1.731,1.29,0.79)*away*pow(cell,7.0)*(0.211+fresnel+lit);
        }
        return vec4f(pollen,1.0);
    }
    if (key>=3.0) {
        if (away>0.0) {
            var spineArc: vec4f = textureLoad(poseTex,vec2i(4,i),0);
            var local: vec3f = orchidFiberNormal(q,spineArc,key);
            var shaft: vec3f = local.x*u.xyz+local.y*v.xyz+local.z*w.xyz;
            var halo: f32 = pow(1.0-sat(abs(dot(ray,shaft))),2.4);
            var shade: f32 = sat(dot(sun(),shaft))*sunlit;
            fresnel = mix(fresnel,sat(0.79*halo+0.31*shade),away);
        }
        return vec4f(mix(vec3f(1.173,0.461,0.173),vec3f(2.139,1.143,0.479),fresnel),1.0);
    }
    if (key>=2.0) {
        var arc: vec4f = textureLoad(poseTex,vec2i(4,i),0);
        var spine: f32 = clamp(q.y/arc.z,-1.0,1.0);
        var off: vec2f = q.xz-arc.xy*(1.0-spine*spine);
        var slope: f32 = 2.0*spine*dot(off,arc.xy)/arc.z;
        slope -= step(2.5,key)*length(off)*0.359*arc.w*(0.5+0.5*spine)/arc.z;
        var curved: vec3f = normalize(u.xyz*off.x+w.xyz*off.y+v.xyz*(slope+0.000001));
        if (away>0.0) {
            var local: vec3f = orchidFiberNormal(q,arc,key);
            var shaft: vec3f = local.x*u.xyz+local.y*v.xyz+local.z*w.xyz;
            curved = mix(curved,shaft,away);
            curved *= inverseSqrt(max(0.00000001,dot(curved,curved)));
        }
        var glint: f32 = pow(1.0-sat(abs(dot(ray,curved))),2.3);
        var flute: f32 = 0.5+0.5*cos(atan2(off.x,off.y+0.0001)*13.0+p.y*1.731);
        var fleck: f32 = noise2(p.xy*49.71);
        var mottling: f32 = noise2(p.yz*13.31);
        var tint: f32 = sat(key-1.979+st.y*0.25);
        var stem: vec3f = mix(vec3f(0.013,0.023,0.019),vec3f(0.097,0.043,0.031),tint);
        stem *= 1.0+away*(0.139*sat(curved.y)+0.617*sat(dot(sun(),curved))*sunlit-0.11);
        return vec4f(stem*(0.531+flute)*(0.131+0.91*fleck+mottling)+vec3f(0.143,0.091,0.159)*glint,1.0);
    }
    if (key>=1.0) {
        var rib: f32 = 0.5+0.5*cos(atan2(st.x,st.z+0.0001)*13.0+st.y*0.631);
        var calyx: vec3f = mix(vec3f(0.017,0.019,0.011),vec3f(0.191,0.077,0.061),smoothstep(-0.867,0.731,st.y));
        var vein: f32 = 0.337+0.541*rib+0.269*noise2(st.xy*6.39);
        calyx *= 1.0+away*(0.61*sunlit*sat(dot(normal,sun()))+0.23*rib-0.13);
        return vec4f(calyx*vein+vec3f(0.213,0.089,0.117)*fresnel,1.0);
    }
    var axis: vec3f = vec3f(-0.402*st.x/size.x,-0.826*(st.y+1.0)/size.y,1.0/size.z);
    var base: vec3f = normalize(axis.x*u.xyz+axis.y*v.xyz+axis.z*w.xyz);
    var crimp: vec4f = ruffledOrchidNormalAndRim(base,u.xyz,w.xyz,st.xy,key);
    var edge: f32 = ruffledOrchidPetalCutout(st.xy,key);
    var rim: f32 = exp(-abs(edge)*61.41);
    var radial: f32 = sat(0.5+0.5*st.y);
    var thin: f32 = 0.067+0.431*sq(radial)+0.339*radial;
    var chord: f32 = st.x/thin;
    var silk: f32 = noise2(vec2f(chord*89.1,st.y*4.71));
    var warp: f32 = sin(st.y*4.9+key)*0.021+0.007*silk+0.031*sin(4.19*chord+radial*7.1+key);
    var flute: f32 = 0.5+0.5*cos(19.73*(chord+warp));
    var fine: f32 = 0.5+0.5*sin(68.97*(chord+warp)+1.71*flute);
    var line: f32 = pow(flute,9.0);
    var facing: f32 = sat(abs(dot(crimp.xyz,ray)));
    var fres: f32 = pow(1.0-facing,2.4);
    var burn: f32 = bell((radial-0.409)*5.77)*bell(chord*2.39);
    var fleck: f32 = pow(noise2(st.xy*vec2f(71.17,93.17)+vec2f(key*17.0)),6.0);
    var sparkle: f32 = pow(noise2(st.xy*vec2f(29.31,39.77)+vec2f(key*37.0)),8.0);
    var fire: vec3f = vec3f(5.319,2.117,0.413)*burn*(0.511+0.789*uniforms.aperture);
    var tissue: vec3f = mix(vec3f(0.271,0.061,0.079),vec3f(0.601,0.279,0.351),radial);
    tissue = mix(vec3f(0.071,0.039,0.027),tissue,smoothstep(0.0,0.41,radial));
    var opal: vec3f = vec3f(0.597,0.451,0.871)+0.417*sin(vec3f(0.9,2.7,4.6)+vec3f(9.5*fres+key*3.0+0.831*flute));
    var color: vec3f = (tissue+fire)*(0.46+0.59*sunlit+0.191*fine)*(0.597+0.36*silk+0.223*flute);
    color *= 1.0-0.483*line;
    color += opal*(0.041+0.251*fres+0.147*crimp.w)*(0.193+0.801*radial);
    color += (opal+vec3f(0.217,0.121,0.073))*(0.613*rim+fleck*0.531+sparkle*0.907)*radial;
    var pearl: f32 = bell((flute-0.419)*9.3)*smoothstep(0.23,0.91,radial)*crimp.w;
    color += vec3f(0.371,0.731,0.853)*pearl*(0.183+sparkle);
    var iridescence: vec3f = mix(vec3f(0.131,0.771,1.171),vec3f(0.791,0.391,1.171),flute);
    color += iridescence*(0.319+0.741*fres+0.431*silk)*rim*smoothstep(0.53,0.93,radial);
    var opacity: f32 = clamp(1.071-0.421*radial+0.319*fres+0.141*line,0.38,1.0);
    if (away>0.0) {
        // The paraboloid gradient points away from the blossom's axis.
        // The throat transmits amber light, the rear carries cooler ribs.
        var side: f32 = dot(base,ray);
        var inner: f32 = smoothstep(-0.13,0.13,side);
        var tangent: vec3f = normalize(u.xyz-base*dot(base,u.xyz));
        var along: vec3f = normalize(cross(base,tangent));
        var ribPhase: f32 = 19.73*(chord+warp);
        var strand: f32 = sin(ribPhase)*(0.5+0.5*line);
        var striae: f32 = noise2(vec2f(127.3*chord,3.71*st.y)+vec2f(51.37*key));
        var lace: f32 = sin(3.0*ribPhase+2.31*striae+5.71*radial);
        var ridge: vec3f = normalize(crimp.xyz+tangent*(0.091*strand+0.037*lace)+along*(0.041*(silk-0.5)));
        var incidence: f32 = dot(ridge,sun());
        var diffuse: f32 = sat(incidence*(1.0-2.0*inner));
        var transmitted: f32 = sat(-incidence*(1.0-2.0*inner));
        var gloss: f32 = pow(sat(dot(reflect(ray,ridge),sun())),57.0);
        var pearlShift: f32 = sq(1.0-sat(abs(dot(ridge,ray))));
        var seam: f32 = bell(chord*37.1)*smoothstep(0.17,0.41,radial)*(1.0-smoothstep(0.73,1.0,radial));
        var skin: vec3f = mix(vec3f(0.913,0.923,1.103),vec3f(1.083,1.011,0.933),inner);
        var enamel: vec3f = color*skin*(0.899+0.247*diffuse*sunlit+0.091*transmitted+0.123*(striae-0.5));
        enamel += fire*(0.037+0.131*inner+0.093*transmitted)*(0.73+0.29*fine);
        enamel += vec3f(1.31,0.537,0.231)*seam*(0.073+0.191*inner);
        var luster: vec3f = mix(opal,iridescence,0.19+0.47*pearlShift);
        var catchLight: f32 = (0.17+0.83*sunlit)*(0.217+0.783*radial);
        enamel += luster*(0.079*line+0.321*gloss+0.143*pearlShift)*(0.43+striae)*catchLight;
        enamel += vec3f(1.291,0.811,0.491)*gloss*(0.19+0.319*inner+0.681*sparkle)*catchLight;
        var laceRim: f32 = bell(edge*101.0)*smoothstep(0.17,0.71,radial);
        enamel += mix(iridescence,vec3f(1.173,0.773,0.617),inner)*laceRim*(0.31+0.661*striae);
        color = mix(color,enamel,away);
        opacity = mix(opacity,clamp(opacity+0.097*pearlShift+0.079*laceRim+0.071*line,0.39,1.0),away);
    }
    return vec4f(color,opacity);
}

fn lagoon(eye: vec3f, ray: vec3f, t: f32, wave: vec2f) -> vec3f {
    var p: vec3f = eye+ray*wave.x;
    var xz: vec2f = p.xz;
    var motion: f32 = orchidView();
    var h: f32 = surfHeight(xz,0.0);
    var soil: f32 = beachHeight(xz,0.0);
    var e: vec2f = vec2f(0.043,0.0);
    var gradient: vec2f = vec2f(surfHeight(xz-e,0.0)-surfHeight(xz+e,0.0),surfHeight(xz-e.yx,0.0)-surfHeight(xz+e.yx,0.0))/0.086;
    var rough: f32 = noise2(xz*vec2f(11.31,22.71)+vec2f(0.237*cos(t),0.477*sin(t)));
    var grain: f32 = noise2(xz*vec2f(21.31,61.07)+vec2f(0.091*sin(t),0.59*cos(t)));
    var n: vec3f = normalize(vec3f(gradient.x*0.397+0.039*(grain-0.5),1.0,gradient.y*0.491+0.067*(rough-0.5)));
    var d: vec3f = reflect(ray,n);
    var slope: vec2f = d.xy/max(0.071,d.z);
    var image: vec3f = openSky(slope);
    image = mix(image,vec3f(0.441,0.297,0.429),0.801*bell(slope.y*8.49));
    if (motion>0.0) {
        var skyRay: vec3f = normalize(vec3f(d.x,max(0.001,d.y),d.z));
        var air: vec3f = horizon(p,skyRay);
        air = mix(air,vec3f(0.441,0.297,0.429),0.68*bell(skyRay.y*8.49));
        image = mix(image,air,motion);
    }
    var mirror: vec3f = eye;
    mirror.y = 0.062-eye.y;
    var bounce: vec3f = vec3f(ray.x,-ray.y,ray.z);
    var start: f32 = max(0.0,(eye.y-0.031)/max(-ray.y,0.0001));
    var flatRay: vec3f = bounce;
    bounce = normalize(bounce+vec3f(0.033*n.x,0.31*n.z+0.031*(grain-0.5),0.0));
    if (motion>0.0) {
        // Stay in the reflected eye's bins and begin the trace where the
        // rippled ray emerges at the actual surface elevation.
        var ripple: vec3f = mix(flatRay,d,0.19);
        ripple.y = max(0.0001,ripple.y);
        bounce = normalize(mix(bounce,normalize(ripple),motion));
        start = mix(start,max(0.0,p.y-mirror.y)/max(0.0001,bounce.y),motion);
    }
    if (start<23.0) {
        var other: vec4f = trace(mirror,bounce,64,start,46.0,vec2i(0));
        if (other.y>=0.0) {
            var specimen: vec4f = vec4f(0.0);
            var reach: f32 = 1.0-smoothstep(14.0,23.0,start);
            for (var ni: i32 = 0; ni < 2; ni++) {
                if (ni == 1 && !(motion>0.0 && specimen.w<0.999 && other.w>=0.0)) { break; }
                var hitPair: vec2f = select(other.zw, other.xy, ni == 0);
                var nc: vec4f = nacre(mirror,bounce,hitPair);
                if (ni == 0) {
                    specimen = nc;
                } else {
                    image = mix(image,nc.rgb,motion*nc.w*reach);
                }
            }
            image = mix(image,specimen.rgb,specimen.w*reach);
        }
    }
    var fres: f32 = pow(1.0-sat(-dot(n,ray)),3.17);
    var clear: f32 = smoothstep(-0.003,0.027,h-soil);
    var mud: vec3f = vec3f(0.081,0.04,0.067)*(0.431+0.519*grain);
    var water: vec3f = mix(mud,image,0.123+0.591*fres+0.103*clear);
    var path: f32 = bell((d.x/max(d.z,0.01)-0.761)*11.87);
    path *= mix(1.0,smoothstep(0.01,0.54,d.z),motion);
    var fire: f32 = path*bell((d.y-0.167)*8.021)*pow(sat(0.271+grain+0.213*rough),9.0);
    water += vec3f(3.511,1.411,0.521)*fire;
    var cap: f32 = h-0.016*cos(t);
    var foam: f32 = smoothstep(0.031,0.054,cap-0.177*gradient.y+0.013*(rough-0.5));
    var current: f32 = 0.5+0.5*cos(1.671*p.z+0.229*p.x+2.0*t+1.711*rough);
    var lace: f32 = smoothstep(0.29,0.79,grain+0.491*current-0.221);
    var breaker: f32 = foam*(0.131+0.881*lace)*smoothstep(1.83,5.73,p.z)*(1.0-smoothstep(8.3,19.3,p.z));
    if (motion>0.0) {
        var detail: f32 = 1.0-smoothstep(7.7,28.0,wave.x);
        var wet: f32 = smoothstep(-0.009,0.003,h-soil);
        var fleck: f32 = noise2(xz*vec2f(63.7,44.1));
        var silt: f32 = noise2(xz*vec2f(2.71,7.63));
        var sand: vec3f = mix(vec3f(0.103,0.049,0.087),vec3f(0.351,0.173,0.171),silt);
        sand *= 0.87+detail*(0.61*(fleck-0.5)+0.43*bell((fleck-0.77)*21.0));
        sand += image*(0.031+0.123*fres);
        water = mix(water,sand,motion*(1.0-wet));
        var wash: f32 = bell((h-soil-0.006+0.009*(rough-0.5))*79.0);
        var surf: f32 = foam*(0.131+0.881*lace)*(0.19+0.81*bell((h-soil-0.061)*13.0));
        surf += wash*(0.091+0.43*lace)*smoothstep(0.11,0.91,current);
        breaker = mix(breaker,surf*wet*(0.19+0.81*detail),motion);
    }
    water += vec3f(0.719,0.551,0.661)*breaker*(0.361+grain);
    return water;
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var hit: vec4f = trace(eye,ray,0,0.001,141.0,vec2i(0));
    var tideLimit: f32 = mix(35.0,141.0,orchidView());
    var wave: vec2f = vec2f(200.0,0.0);
    if (ray.y<mix(-0.004,-0.000001,orchidView())) { wave = shoreHit(eye,ray,min(hit.x,tideLimit),0.0); }
    var c: vec3f = vec3f(0.0);
    var depth: f32 = hit.x;
    var hitLagoon: bool = (wave.x<hit.x);
    var hitSpecimen: bool = (!hitLagoon && hit.y>=0.0);
    var needLagoon: bool = hitLagoon;
    var lagoonWave: vec2f = wave;
    var needHorizon: bool = (!hitLagoon && !hitSpecimen);
    var backIsLagoon: bool = false;
    var backIsHorizon: bool = false;
    var hasBackRig: bool = false;
    var specimen: vec4f = vec4f(0.0);
    var through: vec3f = vec3f(0.0);
    var backLight: vec3f = vec3f(0.0);
    if (hitSpecimen) {
        var nextFace: vec2f = vec2f(0.0,-1.0);
        var needNextNacre: bool = false;
        for (var ni: i32 = 0; ni < 3; ni++) {
            if (ni == 1 && !(specimen.w<0.999 && hit.w>=0.0)) { continue; }
            if (ni == 2 && !needNextNacre) { break; }
            var hitPair: vec2f = select(select(nextFace, hit.zw, ni == 1), hit.xy, ni == 0);
            var nc: vec4f = nacre(eye,ray,hitPair);
            if (ni == 0) {
                specimen = nc;
                c = specimen.rgb;
                if (specimen.w<0.999) {
                    if (hit.w<0.0) { through = openSky(ray.xy/max(ray.z,0.031)); }
                    if (rigChanged()) {
                        hasBackRig = true;
                        nextFace = orchidFar(eye,ray,hit);
                        var backTide: vec2f = vec2f(200.0,0.0);
                        var endDepth: f32 = select(141.0, nextFace.x, nextFace.y>=0.0);
                        if (ray.y<mix(-0.004,-0.000001,orchidView())) { backTide = shoreHit(eye,ray,min(endDepth,tideLimit),0.0); }
                        if (backTide.x>hit.x && backTide.x<endDepth) {
                            needLagoon = true;
                            lagoonWave = backTide;
                            backIsLagoon = true;
                        } else if (nextFace.y>=0.0) {
                            needNextNacre = true;
                        } else {
                            needHorizon = true;
                            backIsHorizon = true;
                        }
                    }
                }
            } else if (ni == 1) {
                through = nc.rgb;
            } else {
                backLight = nc.rgb;
            }
        }
    }
    var lagoonCol: vec3f = vec3f(0.0);
    if (needLagoon) { lagoonCol = lagoon(eye,ray,t,lagoonWave); }
    if (hitLagoon && wave.x>0.68*tideLimit && rigChanged()) { needHorizon = true; }
    var horizonCol: vec3f = vec3f(0.0);
    if (needHorizon) { horizonCol = horizon(eye,ray); }
    if (hitLagoon) {
        c = lagoonCol;
        depth = wave.x;
    } else if (hitSpecimen) {
        if (specimen.w<0.999) {
            if (hasBackRig) {
                if (backIsLagoon) { backLight = lagoonCol; }
                else if (backIsHorizon) { backLight = horizonCol; }
                through = mix(through,backLight,orchidView());
            }
            c = mix(through*vec3f(1.113,0.763,1.034),c,specimen.w);
        }
    } else {
        c = horizonCol;
        if (ray.y<0.0) { c *= 1.0-0.339*smoothstep(0.0,0.021,-ray.y); }
        return vec4f(c,depth);
    }
    var air: f32 = (1.0-exp(-sq(depth*0.041)))*(0.59+0.421*uniforms.veil);
    var lit: vec3f = mix(c,vec3f(0.511,0.321,0.471),air);
    if (hitLagoon && wave.x>0.68*tideLimit && rigChanged()) {
        var fade: f32 = smoothstep(0.68*tideLimit,tideLimit,wave.x)*orchidView();
        var haze: vec3f = horizonCol*(1.0-0.339*smoothstep(0.0,0.021,-ray.y));
        lit = mix(lit,haze,fade);
    }
    return vec4f(lit,depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
