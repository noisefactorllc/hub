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
    suspension: f32,
    striation: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var solarTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;
@group(0) @binding(5) var wallsTex: texture_2d<f32>;
@group(0) @binding(6) var ribsTex: texture_2d<f32>;

@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(9) var lightTex: texture_2d<f32>;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
var<private> moved: bool;
var<private> viewShift: f32;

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

// 0 in the original shot, 1 after the first degrees of a turn.
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    // The grain is finer than a guide pixel, so the guide has its mean.
    if (GUIDE!=0) { return 0.5; }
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

fn passage(z: f32) -> f32 {
    var a: f32 = 0.25*z+6.28318530718*fract(uniforms.time);
    return 0.611*sin(2.0*a)+0.321*sin(3.0*a+0.713)+0.157*sin(5.0*a-0.617);
}

fn camera() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var z: f32 = 0.571+0.397*(uniforms.approach-0.5);
    var x: f32 = mix(passage(z),passage(5.37),0.433)+0.25*(uniforms.travel-0.5)+0.109*sin(3.0*phase);
    return vec3f(x,1.041+0.56*uniforms.altitude+0.079*cos(3.0*phase),z);
}

fn viewRay(uv: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.31);
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,-0.029*sin(2.0*phase+0.58));
    var yz: vec2f = turn(vec2f(film.y,0.937),-0.013-0.041*sin(3.0*phase));
    var turnAngle: f32 = 0.201*(passage(5.37)-eye.x)-0.047+0.019*sin(phase);
    var xz: vec2f = turn(vec2f(film.x,yz.y),turnAngle);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (moved) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],4.4);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

// Behind the shot the canyon runs back into itself, mirrored. It bends round
// there, so no crease shows where both halves meet.
fn bent(z: f32) -> f32 {
    var far: f32 = abs(z);
    if (!moved || far >= 1.2) { return far; }
    return mix(far,0.5*(far*far/1.2+1.2),viewShift);
}

fn mirrored(v: vec3f) -> vec3f { return vec3f(v.xy,-v.z); }

// The maps hold one half. Columns of the walls and rows of the ground count
// from the middle to both sides.
fn columnOf(i: i32) -> i32 { return abs(i); }

fn rowOf(i: i32) -> i32 {
    if (moved && i < 86) { return 171-i; }
    return i;
}

fn shaftBase() -> vec2f {
    return vec2f(passage(5.37)+0.923,5.37);
}

fn shaft(p: vec3f) -> vec2f {
    return p.xz-vec2f(0.197,-0.137)*p.y-shaftBase();
}

fn sun() -> vec3f { return normalize(vec3f(0.197,1.0,-0.137)); }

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

fn cutCrystal(o: vec3f, d: vec3f, ext: vec3f) -> vec2f {
    var span: vec2f = clipSlabs(o,d,ext,vec2f(-4096.0,4096.0));
    if (span.y<=max(span.x,0.0)) { return span; }
    var face: vec3f = vec3f(0.74*o.x+o.z,0.74*o.x-o.z,o.y+o.x*0.042+o.z*0.028);
    var rate: vec3f = vec3f(0.74*d.x+d.z,0.74*d.x-d.z,d.y+d.x*0.042+d.z*0.028);
    var halfSize: vec3f = vec3f(vec2f(0.55*ext.x+0.74*ext.z),ext.y-0.12*ext.y);
    return clipSlabs(face,rate,halfSize,span);
}

fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = reciprocal(ray);
    for (var g: i32 = 0; g < 7; g++) {
        var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
        var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
        var t0g: vec3f = (lo.xyz-eye)*inv;
        var t1g: vec3f = (hi.xyz-eye)*inv;
        var entry: vec3f = min(t0g,t1g);
        var exitT: vec3f = max(t0g,t1g);
        var start: f32 = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (var i: i32 = i32(lo.w); i < i32(hi.w); i++) {
            var rel: vec3f = eye-textureLoad(poseTex,vec2i(0,i),0).xyz;
            var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
            if (u.w<0.00001) { continue; }
            var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
            var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
            var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            var extent: vec3f = vec3f(u.w,v.w,w.w);
            var span: vec2f = cutCrystal(o,d,extent);
            var nearT: f32 = span.x;
            var farT: f32 = span.y;
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                best = vec3f(nearT,f32(i),farT-nearT);
            }
        }
    }
    return best;
}
fn transmission(p: vec3f) -> f32 {
    var xy: vec2f = (p.xz-p.y*sun().xz/sun().y)/0.037+vec2f(255.5,31.5);
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    var base: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var z: vec4f = vec4f(textureLoad(solarTex,base,0).x,textureLoad(solarTex,base+vec2i(1,0),0).x,
                  textureLoad(solarTex,base+vec2i(0,1),0).x,textureLoad(solarTex,base+vec2i(1,1),0).x);
    var amount: vec4f = smoothstep(vec4f(-0.011),vec4f(0.071),vec4f(p.y)-z+vec4f(0.039));
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    var border: f32 = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}

fn floorAt(q: vec2f) -> f32 {
    var p: vec2f = q;
    if (moved) { p = vec2f(q.x,abs(q.y)); }
    var pixel: vec2f = clamp(p/0.084+vec2f(319.5,85.5),vec2f(0.0),vec2f(638.999,510.999));
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).r,textureLoad(landTex,i+vec2i(1,0),0).r,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).r,textureLoad(landTex,i+vec2i(1,1),0).r,f.x),f.y);
}

// Along a ray each bilinear ledge is quadratic. Solve for its
// earliest entry, including rays tangent to the lip of a fold.
fn entryAt(h: vec4f, a: vec2f, b: vec2f, x: f32, dx: f32, side: f32) -> f32 {
    var grad: vec2f = h.yz-vec2f(h.x);
    var crossTerm: f32 = h.w+h.x-h.y-h.z;
    var c: f32 = side*(x-h.x-dot(grad,a)-crossTerm*a.x*a.y);
    if (c<=0.0) { return 0.0; }
    var slope: f32 = side*(dot(grad+crossTerm*a.yx,b)-dx);
    var curve: f32 = -side*crossTerm*b.x*b.y;
    var disc: f32 = slope*slope-4.0*c*curve;
    if (disc<0.0) { return 2.0; }
    var den: f32 = slope+sqrt(disc);
    if (den<2.0*c) { return 2.0; }
    return (2.0*c)/den;
}

// Only the interval below the tallest crest and above the lowest
// hollow can hit the sand. Solve the bilinear tile there as for rock.
fn terrain(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    if (ray.y>=-0.000001) { return 180.0; }
    var start: f32 = max(0.0,(0.249-eye.y)/ray.y);
    var initial: f32 = 0.249;
    if (start==0.0) { initial = eye.y; }
    var stopT: f32 = min(min(limit,38.0),(0.081-eye.y)/ray.y);
    if (start>=stopT) { return 180.0; }
    var q: vec2f = (eye.xz+start*ray.xz)/0.084+vec2f(319.5,85.5);
    var v: vec2f = ray.xz/0.084;
    var positive: vec2f = step(vec2f(0.0),v);
    var side: vec2f = 2.0*positive-vec2f(1.0);
    var stride: vec2f = vec2f(1.0)/max(abs(v),vec2f(0.0000001));
    var edges: vec2f = abs(positive-fract(q))*stride;
    var cell: vec2f = floor(q);
    var offset: f32 = 0.0;
    var minRow: f32 = 0.0;
    if (moved) { minRow = -339.0; }
    for (var i: i32 = 0; i<136; i++) {
        if (cell.x<0.0 || cell.x>=639.0 || cell.y>=511.0 || cell.y<minRow) { break; }
        var endT: f32 = min(min(edges.x,edges.y),stopT-start);
        var id: vec2i = vec2i(cell);
        var on: vec2i = vec2i(id.x,rowOf(id.y));
        var next: vec2i = vec2i(id.x,rowOf(id.y+1));
        var h: vec4f = vec4f(textureLoad(landTex,on,0).r,textureLoad(landTex,on+vec2i(1,0),0).r,
                      textureLoad(landTex,next,0).r,textureLoad(landTex,next+vec2i(1,0),0).r);
        var dt: f32 = endT-offset;
        var root: f32 = entryAt(h,q-cell+offset*v,dt*v,initial+offset*ray.y,dt*ray.y,1.0);
        if (root<=1.0) { return start+offset+dt*root; }
        if (endT>=stopT-start) { break; }
        if (edges.x<=edges.y) { edges.x += stride.x; cell.x += side.x; }
        else { edges.y += stride.y; cell.y += side.y; }
        offset = endT;
    }
    return 180.0;
}

fn crossRib(point: vec3f, ray: vec3f, span: f32, mask: vec2f) -> vec2f {
    var uv: vec2f = point.zy*20.0;
    var v: vec2f = ray.zy*20.0;
    var positive: vec2f = step(vec2f(0.0),v);
    var side: vec2f = 2.0*positive-vec2f(1.0);
    var stride: vec2f = vec2f(1.0)/max(abs(v),vec2f(0.0000001));
    var edge: vec2f = abs(positive-fract(uv))*stride;
    var cell: vec2f = floor(uv);
    var start: f32 = 0.0;
    var minColumn: f32 = 0.0;
    if (moved) { minColumn = -640.0; }
    for (var i: i32 = 0; i<20; i++) {
        var endT: f32 = min(min(edge.x,edge.y),span);
        var dt: f32 = max(0.0,endT-start);
        if (cell.y<0.0 || cell.y>=192.0 || cell.x>=640.0 || cell.x<minColumn) { break; }
        var index: vec2i = vec2i(columnOf(i32(cell.x)),i32(cell.y));
        var next: vec2i = vec2i(columnOf(i32(cell.x)+1),i32(cell.y));
        var h0: vec2f = textureLoad(wallsTex,index,0).xy;
        var h1: vec2f = textureLoad(wallsTex,next,0).xy;
        var h2: vec2f = textureLoad(wallsTex,index+vec2i(0,1),0).xy;
        var h3: vec2f = textureLoad(wallsTex,next+vec2i(0,1),0).xy;
        var a: vec2f = uv-cell+start*v;
        var b: vec2f = dt*v;
        var x: f32 = point.x+start*ray.x;
        var dx: f32 = dt*ray.x;
        var l: f32 = 2.0;
        var r: f32 = 2.0;
        if (mask.x>0.0) { l = entryAt(vec4f(h0.x,h1.x,h2.x,h3.x),a,b,x,dx,1.0); }
        if (mask.y>0.0) { r = entryAt(vec4f(h0.y,h1.y,h2.y,h3.y),a,b,x,dx,-1.0); }
        if (min(l,r)<=1.0) { return vec2f(start+dt*min(l,r),2.0*step(l,r)-1.0); }
        if (endT>=span) { break; }
        if (edge.x<=edge.y) { edge.x += stride.x; cell.x += side.x; }
        else { edge.y += stride.y; cell.y += side.y; }
        start = endT;
    }
    return vec2f(180.0,0.0);
}

fn wallDepth(eye: vec3f, ray: vec3f, limit: f32) -> vec2f {
    var q: vec2f = eye.zy*2.5;
    var v: vec2f = ray.zy*2.5;
    var positive: vec2f = step(vec2f(0.0),v);
    var side: vec2f = 2.0*positive-vec2f(1.0);
    var stride: vec2f = vec2f(1.0)/max(abs(v),vec2f(0.0000001));
    var edges: vec2f = abs(positive-fract(q))*stride;
    var cell: vec2f = floor(q);
    var start: f32 = 0.0;
    for (var i: i32 = 0; i<106; i++) {
        var column: f32 = cell.x;
        if (moved && cell.x<0.0) { column = -1.0-cell.x; }
        if (cell.y<0.0 || cell.y>=24.0 || column>=80.0 || column<0.0 || start>=limit) { break; }
        var endT: f32 = min(min(edges.x,edges.y),limit);
        var bounds: vec2f = textureLoad(ribsTex,vec2i(vec2f(column,cell.y)),0).xy;
        var interval: vec2f = vec2f(eye.x)+vec2f(start,endT)*ray.x;
        var lo: f32 = min(interval.x,interval.y);
        var hi: f32 = max(interval.x,interval.y);
        var mask: vec2f = vec2f(step(lo,bounds.x+0.0001),step(bounds.y-0.0001,hi));
        if (mask.x+mask.y>0.0) {
            var hit: vec2f = crossRib(eye+start*ray,ray,endT-start,mask);
            if (hit.x<100.0) { return vec2f(start+hit.x,hit.y); }
        }
        if (edges.x<=edges.y) { edges.x += stride.x; cell.x += side.x; }
        else { edges.y += stride.y; cell.y += side.y; }
        start = endT;
    }
    return vec2f(180.0,0.0);
}

fn cliff(q: vec2f) -> vec2f {
    var zy: vec2f = q;
    if (moved) { zy = vec2f(abs(q.x),q.y); }
    var p: vec2f = clamp(zy*20.0,vec2f(0.0),vec2f(639.999,191.999));
    var i: vec2i = vec2i(p);
    var f: vec2f = fract(p);
    var a: vec2f = mix(textureLoad(wallsTex,i,0).xy,textureLoad(wallsTex,i+vec2i(1,0),0).xy,f.x);
    var b: vec2f = mix(textureLoad(wallsTex,i+vec2i(0,1),0).xy,textureLoad(wallsTex,i+vec2i(1),0).xy,f.x);
    return mix(a,b,f.y);
}

fn canyon(p: vec3f) -> f32 {
    var d: vec2f = cliff(p.zy);
    return min(p.x-d.x,d.y-p.x);
}

// For the cutaway, enter through the undulating roof of the
// passage. The narrow shafts above it carry light only. Rays from
// inside still trace the full rock surface toward the sun.
fn roofLine(z: f32) -> f32 {
    var phase: f32 = 0.25*bent(z)+6.28318530718*fract(uniforms.time);
    return 3.83-0.41*sin(2.0*phase);
}

// Open air between the walls, over the sand and under the open top. Negative
// in the rock.
fn openAir(p: vec3f) -> f32 {
    var air: f32 = min(canyon(p),min(roofLine(p.z)-p.y,31.9-abs(p.z)));
    // Include the floor throughout the transition band at wall corners.
    if (air > -0.5) { air = min(air,p.y-floorAt(p.xz)); }
    return air;
}

// Where a ray first comes out into the canyon. Rock is not drawn from behind.
// A ray that stays in the rock gives a negative distance.
fn entryTo(eye: vec3f, ray: vec3f) -> f32 {
    var inv: vec3f = reciprocal(ray);
    var a: vec3f = (vec3f(-7.5,0.02,-31.9)-eye)*inv;
    var b: vec3f = (vec3f(7.5,4.24,31.9)-eye)*inv;
    var lo: vec3f = min(a,b);
    var hi: vec3f = max(a,b);
    var d: f32 = max(0.0,max(lo.x,max(lo.y,lo.z)));
    var last: f32 = min(hi.x,min(hi.y,hi.z));
    var before: f32 = d;
    for (var i: i32 = 0; i < 100; i++) {
        if (d > last) { break; }
        var air: f32 = openAir(eye+ray*d);
        if (air > 0.004) {
            for (var k: i32 = 0; k < 6; k++) {
                var mid: f32 = 0.5*(before+d);
                if (openAir(eye+ray*mid) > 0.004) { d = mid; } else { before = mid; }
            }
            return d;
        }
        before = d;
        d += max(0.05,-0.6*air);
    }
    return -1.0;
}

fn slNoise2PY(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = i.y - repY * floor(i.y / repY);
    var y1: f32 = (i.y + 1.0) - repY * floor((i.y + 1.0) / repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

// Two eyes stand still in the canyon. One looks in from the near end, the other
// back from behind the shaft. Their views lie side by side in one map.
fn eyePlace(k: i32) -> vec3f { return select(vec3f(0.2,2.4,7.5),vec3f(0.1,2.5,2.4),k==0); }
fn eyeAhead(k: i32) -> vec3f { return select(vec3f(0.0,-0.139173,-0.990268),vec3f(0.0,-0.241922,0.970296),k==0); }
fn eyeRight(k: i32) -> vec3f { return select(vec3f(-1.05,0.0,0.0),vec3f(0.85,0.0,0.0),k==0); }
fn eyeUp(k: i32) -> vec3f { return select(vec3f(0.0,0.742701,-0.10438),vec3f(0.0,0.970296,0.241922),k==0); }

// The painted bounce keeps this share beside the light of the guide. The guide
// shows the light of the sun and the sky only.
const PAINT: f32 = select(0.684,0.0,GUIDE!=0);

// The mean face of the rock, and of the sand, as far as reach on each side.
fn wallFace(p: vec3f, side: f32, reach: f32) -> vec3f {
    var d: vec2f = vec2f(reach,0.0);
    return normalize(vec3f(2.0*reach*side,canyon(p+d.yxy)-canyon(p-d.yxy),canyon(p+d.yyx)-canyon(p-d.yyx)));
}
fn sandFace(p: vec3f, reach: f32) -> vec3f {
    var d: vec2f = vec2f(reach,0.0);
    return normalize(vec3f(floorAt(p.xz-d)-floorAt(p.xz+d),2.0*reach,floorAt(p.xz-d.yx)-floorAt(p.xz+d.yx)));
}

// Three flat charts lie above each other in one map: the left wall and the right
// wall over z and y, and the sand over z and x. A cell is 0.2 wide. This gives the
// face of a cell and its depth from a plane in the rock. Sand cells under the rock
// take the foot of the wall, and all of the sand has its x in place of the face's y.
fn chartCell(pixel: vec2i) -> vec4f {
    var chart: i32 = min(pixel.y/20,2);
    var z: f32 = 0.2*f32(pixel.x)+0.1;
    var over: f32 = 0.2*f32(pixel.y-20*chart);
    if (chart==2) {
        var foot: vec2f = cliff(vec2f(z,0.2))+vec2f(0.1,-0.1);
        var p: vec3f = vec3f(clamp(over-3.1,foot.x,foot.y),0.0,z);
        p.y = floorAt(p.xz);
        var n: vec3f = sandFace(p,0.4);
        return vec4f(n.x,p.x,n.z,6.0-p.y);
    }
    var x: vec2f = cliff(vec2f(z,over+0.3));
    if (chart==0) { return vec4f(wallFace(vec3f(x.x,over+0.3,z),1.0,0.4),6.0-x.x); }
    return vec4f(wallFace(vec3f(x.y,over+0.3,z),-1.0,0.4),6.0+x.y);
}

// Light that the canyon sends to a place on a wall, with its side, or on the sand,
// with side 0.
fn canyonGlow(p: vec3f, side: f32) -> vec3f {
    if (GUIDE!=0) { return vec3f(0.0); }
    var low: vec2f = vec2f(0.0,select(0.0,20.0,side<0.0));
    var high: vec2f = low+vec2f(47.0,19.0);
    var cell: vec2f = vec2f(p.z,p.y-0.2)*5.0-vec2f(0.5);
    if (side==0.0) {
        // Behind the shaft the light of the sand is even.
        low.y = 40.0;
        high = vec2f(42.0,73.0);
        cell.y = (p.x+3.2)*5.0-0.5;
    }
    cell = clamp(low+cell,low,high);
    var i: vec2i = vec2i(cell);
    var j: vec2i = min(i+vec2i(1),vec2i(high));
    var part: vec2f = fract(cell);
    var light: vec3f = mix(mix(textureLoad(lightTex,i,0).rgb,textureLoad(lightTex,vec2i(j.x,i.y),0).rgb,part.x),
               mix(textureLoad(lightTex,vec2i(i.x,j.y),0).rgb,textureLoad(lightTex,j,0).rgb,part.x),part.y);
    // Far behind the shaft the guide is too coarse for the folds of the walls. Their
    // light is even there.
    if (side!=0.0) {
        var even: vec3f = vec3f(0.58,0.158,0.045)*mix(1.0,0.6,smoothstep(10.5,13.0,p.z));
        light = mix(light,even,smoothstep(8.0,9.4,p.z));
    }
    return light;
}

// Bent bedding planes intersect the exposed face. Their displacement
// gradient lies in the tangent plane, including under a hanging shelf.
fn sandstone(p: vec3f, ray: vec3f, dist: f32, side: f32, t: f32, glow: vec3f) -> vec3f {
    var d: vec2f = vec2f(0.031,0.0);
    var nearEye: f32 = smoothstep(1.37,5.73,dist);
    var dy: f32 = canyon(p+d.yxy)-canyon(p-d.yxy);
    var dz: f32 = canyon(p+d.yyx)-canyon(p-d.yyx);
    var n: vec3f = normalize(vec3f(0.062*side,dy,dz));
    var scale: f32 = dist/select(min(uniforms.resolution.y,uniforms.resolution.x*1.31),96.0,GUIDE!=0);
    var cone: f32 = scale/max(0.12,abs(dot(n,ray)));
    var a: f32 = p.z*0.25+t;
    var even: f32 = a;
    var slide: f32 = 0.0;
    if (moved) {
        // The beds bend round where both halves meet, their grain goes on.
        a = bent(p.z)*0.25+t;
        slide = p.z-bent(p.z);
    }
    var y: f32 = p.y;
    var axis: f32 = y+0.117*side*p.x;
    var ph: f32 = 4.0*a+axis*0.93;
    var q: vec2f = vec2f(p.x+3.81*sin(a),axis+3.81*cos(a));
    var weather: f32 = noise2(q*2.37)+0.39*noise2(q*4.77);
    var pinch: f32 = 0.187*sin(ph)+0.087*sin(7.0*a-1.41*axis);
    var v: f32 = axis+0.79*pinch+0.029*weather;
    var roll: f32 = a*2.0+0.19*axis;
    var grainAxis: f32 = 0.617*p.x+2.13*sin(roll)+0.291*cos(3.0*a);
    if (moved) { grainAxis += slide; }
    var warpY: f32 = 1.0+0.79*(0.174*cos(ph)-0.123*cos(7.0*a-1.41*axis));
    var grad: vec3f = vec3f(side*0.117*warpY,warpY,0.79*(0.187*cos(ph)+0.152*cos(7.0*a-1.41*axis)));
    var across: vec3f = grad-n*dot(grad,n);
    var width: f32 = cone*max(0.19,length(across));
    var field: f32 = 0.79*noise2(vec2f(0.261*grainAxis,v*5.11))+0.21*weather;
    var plane: f32 = 2.0*field-1.0;
    var broad: f32 = noise2(vec2f(v*9.7,0.27*grainAxis));
    var bed: f32 = v*18.73+0.319*field+0.179*broad;
    var edge: f32 = 2.0*noise2(vec2f(0.431*grainAxis,bed))-1.0;
    var cut: f32 = 1.0-smoothstep(0.023,0.107,width);
    var fine: f32 = 1.0-smoothstep(0.006,0.031,width);
    var hair: f32 = 1.0-smoothstep(0.0017,0.0117,width);
    var micro: f32 = noise2(vec2f(1.31*grainAxis,v*103.0));
    var fineBed: f32 = 2.0*noise2(vec2f(0.93*grainAxis,bed*3.913+0.27*edge))-1.0;
    var wire: f32 = 2.0*noise2(vec2f(1.47*grainAxis,bed*10.47+0.61*micro))-1.0;
    var grainA: f32 = noise2(vec2f(47.19*grainAxis,117.0*v+0.47*micro));
    var grainB: f32 = noise2(vec2f(17.371*grainAxis,167.0*v+0.73*grainA));
    var grit: f32 = (0.57*grainA+0.43*grainB-0.5)*(1.0-smoothstep(0.0031,0.023,cone));
    var flake: f32 = 0.21*edge*cut+0.39*fine*fineBed+0.57*hair*wire;
    // Bedding follows the fold. Fine chips break across it along
    // two oblique planes so a close view still resolves sandy mineral.
    var facet: vec2f = vec2f(0.91*p.x+3.17*sin(a)-0.371*y,0.331*p.x+0.81*y-3.13*cos(a));
    var planeZ: f32 = even*(3761.0/6.28318530718);
    var zp: f32 = floor(planeZ);
    var zn: f32 = zp+1.0;
    var xy: vec2f = vec2f(0.93*p.x+0.37*y,0.93*y-0.37*p.x)*171.37;
    var strideZ: vec2f = vec2f(17.0,-11.0);
    var g0: f32 = noise2(xy+strideZ*(zp-3761.0*floor(zp/3761.0)));
    var g1: f32 = noise2(xy+strideZ*(zn-3761.0*floor(zn/3761.0)));
    var pin: f32 = mix(g0,g1,smoothstep(0.0,1.0,fract(planeZ)));
    var sand: f32 = noise2(vec2f(facet.y+0.39*facet.x,facet.x-0.39*facet.y)*223.1);
    var fiss: f32 = noise2(vec2f(facet.x*37.0+pin,bed*14.71+0.73*sand));
    var skin: f32 = (1.0-smoothstep(2.13,5.39,dist))*(1.0-smoothstep(0.0023,0.013,scale));
    var gritHigh: f32 = (1.091*pin+0.371*sand+0.61*fiss-1.036)*skin;
    var torn: f32 = 0.367*gritHigh+0.117*grit;
    var normal: vec3f = normalize(n+across*((0.277+0.529*uniforms.striation)*flake+torn));
    var occlusion: f32 = sat(canyon(p+n*0.491)/0.491);
    var shell: f32 = sat(0.339+0.317*plane+0.431*broad+0.17*edge*cut);
    var slope: f32 = sat(normal.y*0.981+0.13);
    var rind: f32 = sat(0.57+0.47*flake+0.411*grit);
    var ka: f32 = 0.49+0.511*weather;
    var oxide: vec3f = mix(vec3f(0.137,0.014,0.006),vec3f(0.71,0.157,0.073),shell);
    var facing: vec3f = mix(vec3f(0.78,0.327,0.196),vec3f(1.17,0.317,0.073),smoothstep(1.7,7.37,p.z));
    var pocket: f32 = exp(-1.39*abs(shaft(p).y));
    var bounce: f32 = smoothstep(1.37,9.1,dist);
    var sunlit: f32 = pow(sat(0.81*dot(normal,sun())+0.138),2.0);
    var foot: f32 = exp(-0.73*y);
    var lower: vec3f = vec3f(1.11,0.117,0.021)*(0.031+0.311*bounce)*sat(0.211-0.771*normal.y);
    var col: vec3f = oxide*(vec3f(PAINT*(0.147+0.17*bounce)+0.39*slope)+glow);
    col += facing*(0.37+0.59*shell)*(0.19*slope+sunlit*(0.119+0.79*pocket));
    col += PAINT*vec3f(0.117,0.027,0.004)*bounce*(0.19+0.67*shell)*occlusion;
    col += PAINT*(lower*ka+vec3f(0.91,0.273,0.062)*foot*(0.019+0.121*pocket));
    col *= (0.41+0.59*occlusion)*(0.47+0.79*rind+0.43*grit);
    var layers: f32 = 0.31*cut*edge+0.417*micro*fine+0.39*flake;
    col *= 0.71+uniforms.striation*mix(0.231,layers,0.53+0.47*nearEye)+0.21*ka;
    var rim: f32 = select(sq(1.0-abs(dot(n,ray))),0.0,GUIDE!=0);
    col += vec3f(2.19,0.723,0.29)*rim*(0.009+pocket*0.191)*sat(0.53+normal.y);
    var stepLight: f32 = exp(-sq((p.z-7.41+0.7*p.y+0.24*p.x)*1.9));
    var wet: f32 = smoothstep(0.17,0.913,dist*0.151);
    var broken: f32 = noise2(vec2f(0.71*grainAxis,bed*1.91));
    var scratch: f32 = 1.0-smoothstep(0.01,0.13+2.0*width,abs(micro-0.43));
    col *= (0.619+0.41*nearEye)*(0.619+0.49*broken+0.37*grit+0.137*hair*scratch);
    var ledge: f32 = smoothstep(0.21,0.791,normal.y+0.39*flake);
    var bounceWall: f32 = sat(0.491-0.79*normal.z);
    var furnace: f32 = exp(-sq((p.z-9.73+0.51*y)*0.49));
    var beam: f32 = exp(-0.731*dot(shaft(p),shaft(p)));
    col *= 0.67+0.89*sq(bounceWall);
    col += PAINT*vec3f(0.437,0.159,0.091)*(0.17+0.219*bounceWall)*ledge*(1.0-nearEye)*(0.379+broken);
    col += vec3f(2.17,0.517,0.139)*furnace*sq(sat(0.33+normal.y))*(0.3+0.71*shell);
    col += vec3f(2.47,1.71,0.97)*beam*beam*(0.39+0.67*ledge);
    col += vec3f(3.17,1.39,0.59)*smoothstep(2.91,4.31,y)*beam*beam*beam;
    col += vec3f(1.71,0.371,0.057)*wet*(0.037+0.77*stepLight)*sat(0.19+dot(normal,sun()))*(0.31+0.83*broad);
    col += PAINT*vec3f(0.063,0.015,0.009)*(1.0-nearEye)*(0.63+0.17*shell+0.37*grit+0.37*flake)*occlusion;
    var sandFill: f32 = smoothstep(0.31,0.82,skin);
    col += vec3f(0.099,0.027,0.013)*sandFill*sq(sat(0.73+normal.y))*sq(0.31+fiss);
    var deep: f32 = smoothstep(8.7,12.3,p.z+0.69*y);
    col += vec3f(2.19,0.551,0.13)*deep*(0.033+0.79*ledge+0.39*rim);
    col *= 1.0+0.711*gritHigh+0.17*(edge+flake)*beam;
    return max(col,vec3f(0.0001));
}

// The light footprint on the dune shares the axis of the suspended column.
fn duneFloor(p: vec3f, ray: vec3f, t: f32, sunlit: f32, glow: vec3f) -> vec3f {
    var d: vec2f = vec2f(0.075, 0.0);
    var norm: vec3f = normalize(vec3f(floorAt(p.xz - d) - floorAt(p.xz + d), 0.150, floorAt(p.xz - d.yx) - floorAt(p.xz + d.yx)));
    var u: f32 = 0.25 * p.z + t;
    var sand: vec2f = vec2f(p.x + 1.45 * cos(u), 3.6 * sin(u));
    var ripple: f32 = select(0.5 + 0.5 * sin(u * 67.0 + p.x * 4.8 + fbm(sand * 0.97) * 7.1),0.61,GUIDE!=0);
    var fineGrain: f32 = fbm(sand * 18.0);

    // Split the footprint where shelves occlude the aperture.
    var s: vec2f = shaft(p);
    var w: f32 = s.y+0.373*s.x+0.097*sin(6.07*s.x+1.71*sin(t))+0.11*fineGrain;
    var crossCut: f32 = w+0.131*sin(2.71*s.x+0.23*sin(t));
    var scallop: f32 = 0.167*sin(w*8.37+s.x)+0.087*sin(s.y*13.0+1.47*s.x);
    var spotA: f32 = 0.515*(length(vec2f(crossCut*1.89,0.863*(s.x+0.171)+scallop))-1.0);
    var curve: f32 = s.y-3.43-0.373*p.x+0.14*sin(p.x*7.1);
    var spotB: f32 = 0.301*(length(vec2f(3.27*curve,0.713*(s.x+0.341)+0.41*curve))-1.0);
    var pinch: f32 = 0.041*noise2(sand*17.0)+0.27*noise2(sand*1.73);
    var cut: f32 = min(spotA,spotB*1.31)+pinch-0.087;
    var sunPool: f32 = (1.0-smoothstep(-0.093,0.061,cut))*sunlit;
    var sandAO: f32 = smoothstep(0.0,0.97,canyon(p));
    var shade: vec3f = vec3f(PAINT*0.097+0.143*sandAO+0.571*exp(-1.731*max(0.0,spotA)))+glow;
    var sandLight: vec3f = vec3f(0.97,0.349,0.109)*shade*(0.67+0.271*sq(ripple));
    sandLight += vec3f(3.791,1.57,0.513)*(sunPool+0.091*exp(-abs(cut)*3.19));
    var coarse: f32 = noise2(sand*73.0);
    var grains: f32 = smoothstep(0.67,0.91,coarse);
    return sandLight*(0.277+0.679*fineGrain+0.29*dot(norm,sun())+0.211*coarse-0.217*grains);
}

fn objectLight(p: vec3f, ray: vec3f, hit: vec3f, t: f32, sunlit: f32) -> vec3f {

    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var rel: vec3f = p-origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    var size: vec3f = vec3f(u.w,v.w,w.w);
    var st: vec3f = q/size;
    var key: f32 = origin.w;

    var edge: vec3f = size-abs(q);
    var normal: vec3f = u.xyz*(2.0*step(0.0,q.x)-1.0);
    if (edge.y < edge.x) { normal = v.xyz*(2.0*step(0.0,q.y)-1.0); }
    if (edge.z < min(edge.x,edge.y)) { normal = w.xyz*(2.0*step(0.0,q.z)-1.0); }

    var cut: f32 = 0.55*size.x+0.74*size.z-abs(q.x)*0.74-abs(q.z);
    if (cut < min(edge.x,min(edge.y,edge.z))) {
        normal = normalize(0.74*(2.0*step(0.0,q.x)-1.0)*u.xyz+(2.0*step(0.0,q.z)-1.0)*w.xyz);
    }
    var tip: f32 = q.y+q.x*0.042+q.z*0.028;
    if (size.y-0.12*size.y-abs(tip) < min(cut,min(edge.x,min(edge.y,edge.z)))) {
        normal = (2.0*step(0.0,tip)-1.0)*normalize(v.xyz+0.042*u.xyz+0.028*w.xyz);
    }

    var facing: f32 = abs(dot(ray,normal));
    var diffuse: f32 = sat(dot(normal,sun()));
    var fresnel: f32 = sq(sq(1.0-facing));
    var spec: f32 = max(0.0,dot(reflect(ray,normal),sun()));
    var anchor: f32 = sat((p.y-floorAt(p.xz))*1.7);

    var face: vec2f = vec2f(q.x+0.69*q.z,q.y+0.42*q.z);
    var vein: f32 = fbm(face*vec2f(4.1,2.0)+vec2f(key*11.0));
    var grain: f32 = fbm(face*vec2f(23.0,16.0)+vec2f(vein*2.7));
    var light: f32 = (0.21+0.83*diffuse*sunlit)*(0.41+0.59*anchor);
    var rim: f32 = 0.13+0.87*fresnel;
    var rhythm: f32 = 0.5+0.5*cos(t*2.0+key*5.0-1.4*p.y);
    var base: vec3f = mix(vec3f(0.11576,0.02965,0.03106),vec3f(1.10816,0.40651,0.10024),smoothstep(0.27,0.71,vein));
    var color: vec3f = base*light*(0.29+1.12*grain);

    var beds: f32 = sin(58.0*p.y+vein*19.0+3.0*grain);
    var fractures: f32 = smoothstep(0.34,0.52,abs(vein+grain*0.43-0.62));
    var flake: f32 = smoothstep(0.1,0.86,grain+0.12*beds);
    color *= 0.51+0.87*flake+0.43*fractures;
    color += vec3f(2.2,1.96706,1.30275)*(0.18+0.72*sunlit)*rim*sq(grain)*0.59;
    color += vec3f(1.10816,0.40651,0.10024)*sat(normal.y)*flake*sunlit;

    var band: f32 = sin(4.1*p.y+0.61*grain+1.7*vein);
    color = mix(color,color*vec3f(2.2,1.14,0.68),0.5+0.5*band);
    color += vec3f(2.2,1.96706,1.30275)*(0.8+grain)*exp(-41.0*abs(band))*rim;

    return color*(0.23+0.77*anchor);

}

// The light of one column. Intersect it in its own skewed coordinates and
// clip the integration to the nearest visible surface.
fn column(eye: vec3f, ray: vec3f, depth: f32, offset: f32) -> vec3f {
    var v: vec2f = (ray.xz-ray.y*vec2f(0.197,-0.137))*vec2f(4.91,3.71);
    var u: vec2f = shaft(eye)*vec2f(4.91,3.71);
    var inv: f32 = 1.0/max(0.00001,dot(v,v));
    var mid: f32 = -dot(u,v)*inv;
    var delta: vec2f = u+v*mid;
    var radius: f32 = 5.71-dot(delta,delta);
    if (radius<=0.0) { return vec3f(0.0); }
    var halfLen: f32 = sqrt(radius*inv);
    var a: f32 = max(0.0,mid-halfLen);
    var b: f32 = min(depth,mid+halfLen);
    if (b<=a) { return vec3f(0.0); }
    var sum: f32 = 0.0;
    for (var j: i32 = 0; j<8; j++) {
        var d: f32 = mix(a,b,(f32(j)+0.427+offset*0.146)/8.0);
        var p: vec3f = eye+ray*d;
        var pos: vec2f = u+v*d;
        var fog: f32 = exp(-dot(pos,pos));
        var dust: f32 = slNoise2PY(vec2f(11.7*pos.x,p.y*14.0+fract(uniforms.time)*16.0),16.0);
        var shadows: f32 = transmission(p);
        sum += fog*(0.309+0.713*sq(dust))*(0.29+0.71*shadows);
    }
    var focusP: vec3f = eye+ray*mid;
    var grains: f32 = slNoise2PY(vec2f(delta.x*53.1,focusP.y*111.0+fract(uniforms.time)*47.0),47.0);
    var falls: f32 = slNoise2PY(vec2f(delta.x*119.0,focusP.y*73.0+fract(uniforms.time)*67.0),67.0);
    var glint: f32 = 0.57*pow(grains,13.0)+0.39*pow(falls,9.0);
    var lift: f32 = glint*exp(-0.63*dot(delta,delta))*uniforms.motes*smoothstep(0.0,0.191,b-a);
    return vec3f(3.37,2.11,1.17)*(sum*(b-a)*0.167*(0.23+uniforms.veil)+lift);
}

// Intersect the light column in its own skewed coordinates and
// clip the integration to the nearest visible surface.
fn mist(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32, offset: f32) -> vec3f {
    var air: f32 = 1.0-exp(-0.013*min(depth,31.0)*(0.23+uniforms.veil));
    var outCol: vec3f = mix(col,vec3f(1.19,0.37,0.17),air);
    outCol += column(eye,ray,depth,offset);
    // The well in the other half of the canyon.
    if (moved) { outCol += column(mirrored(eye),mirrored(ray),depth,offset); }
    return outCol;
}

// Project back into the passage during a crossing. Limit the correction
// near a crease where the closest wall and the roof can trade places.
fn insidePassage(origin: vec3f) -> vec3f {
    var p: vec3f = origin;
    var e: vec2f = vec2f(0.001,0.0);
    for (var j: i32 = 0; j < 4; j++) {
        var air: f32 = openAir(p);
        if (air>0.0002) { break; }
        var grad: vec3f = vec3f(openAir(p+e.xyy)-openAir(p-e.xyy),
                         openAir(p+e.yxy)-openAir(p-e.yxy),
                         openAir(p+e.yyx)-openAir(p-e.yyx))*500.0;
        p += grad*((0.0004-air)/max(dot(grad,grad),0.25));
    }
    return p;
}

fn canyonLight(eye: vec3f, ray: vec3f, entry: f32, t: f32, uv: vec2f, rock: vec4f) -> vec4f {
    var hit: vec3f = trace(eye,ray,180.0);
    var other: bool = false;
    if (moved) {
        // The flakes of the other half.
        var far: vec3f = trace(mirrored(eye),mirrored(ray),hit.x);
        if (far.x < hit.x) {
            hit = far;
            other = true;
        }
    }
    var cliffHit: vec2f = wallDepth(eye,ray,hit.x);
    var landT: f32 = terrain(eye,ray,min(hit.x,cliffHit.x));
    var wall: f32 = cliffHit.x;
    var depth: f32 = min(wall,min(hit.x,landT));
    var p: vec3f = eye+ray*depth;
    var color: vec3f = vec3f(0.0);
    var way: vec3f = ray;
    var flake: bool = hit.y >= 0.0 && hit.x <= min(wall,landT);
    if (moved && ((flake && other) || (!flake && p.z < 0.0))) {
        // Light and pattern of the other half are those of the first.
        p = mirrored(p);
        way = mirrored(ray);
    }
    if (entry>0.0 && (p.y>roofLine(p.z) || abs(p.z)>31.9)) { return rock; }
    if (wall < min(hit.x,landT)) {
        color = sandstone(p,way,wall,cliffHit.y,t,canyonGlow(p,cliffHit.y));
    } else if (landT < hit.x) {
        color = duneFloor(p,way,t,transmission(p),canyonGlow(p,0.0));
    } else if (hit.y >= 0.0) {
        color = objectLight(p,way,hit,t,transmission(p));
    } else {
        color = vec3f(9.1,6.3,3.1);
    }
    var dither: f32 = hashCell(vec2i(floor(uv*uniforms.resolution)));
    var result: vec4f = vec4f(mist(eye,ray,color,depth,t,dither),depth+entry);
    return result;
}

// The guide asks the same functions as the picture. GUIDE 1 is the light and the
// depth in the views of both eyes, GUIDE 2 the faces there, GUIDE 3 the charts.
fn canyonGuide(uv: vec2f) -> vec4f {
    moved = true;
    viewShift = 1.0;
    if (GUIDE==3) { return chartCell(vec2i(uv*vec2f(48.0,74.0))); }
    var k: i32 = select(1,0,uv.x<0.5);
    var film: vec2f = 2.0*vec2f(fract(2.0*uv.x),uv.y)-vec2f(1.0);
    var ray: vec3f = normalize(eyeAhead(k)+film.x*eyeRight(k)+film.y*eyeUp(k));
    var rock: vec2f = wallDepth(eyePlace(k),ray,180.0);
    var ground: f32 = terrain(eyePlace(k),ray,rock.x);
    var depth: f32 = min(rock.x,ground);
    if (depth>100.0) { return vec4f(0.0); }
    var p: vec3f = eyePlace(k)+ray*depth;
    var way: vec3f = ray;
    var end: f32 = 1.0;
    if (p.z<0.0) {
        p = mirrored(p);
        way = mirrored(ray);
        end = -1.0;
    }
    var sand: bool = ground<rock.x;
    if (GUIDE==2) {
        // Wider faces would let the lit front of a fold shine behind it.
        var n: vec3f;
        if (sand) { n = sandFace(p,0.15); } else { n = wallFace(p,rock.y,0.15); }
        return vec4f(n.xy,end*n.z,1.0);
    }
    var t: f32 = 6.28318530718*fract(uniforms.time);
    // Sun and glow on the rock change with the distance from the shot.
    var light: vec3f;
    if (sand) { light = duneFloor(p,way,t,transmission(p),vec3f(0.0)); }
    else { light = sandstone(p,way,distance(p,camera()),rock.y,t,vec3f(0.0)); }
    return vec4f(max(light,vec3f(0.0)),depth*dot(ray,eyeAhead(k)));
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = station();
    var ray: vec3f = gaze(uv);
    var clearance: f32 = 1.0;
    var rock: vec4f = vec4f(0.014,0.006,0.004,0.0);
    if (moved) { clearance = openAir(eye); }
    if (clearance>0.0) { return canyonLight(eye,ray,0.0,t,uv,rock); }
    var weight: f32 = smoothstep(0.0,0.5,-clearance);
    var entry: f32 = entryTo(eye,ray);
    var cut: vec4f = rock;
    if (entry>=0.0) { cut = canyonLight(eye+ray*entry,ray,entry,t,uv,rock); }
    if (weight>=1.0) { return cut; }
    var mouth: vec3f = insidePassage(eye);
    var outside: vec4f = canyonLight(mouth,ray,0.0,t,uv,rock);
    return mix(outside,cut,weight);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    if (GUIDE!=0) { return canyonGuide(vec2f(uv.x,1.0-uv.y)); }
    return draw(vec2f(uv.x,1.0-uv.y));
}
