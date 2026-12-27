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
    spines: f32,
    swell: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var crownTex: texture_2d<f32>;

fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn skeleton(normal: vec3f, spin: f32) -> vec4f {
    var r: vec2f = turn(normal.xz,spin);
    var a: f32 = 0.0;
    if (dot(r,r)>0.0000001) { a = atan2(r.y,r.x); }
    var grid: vec2f = vec2f(a,asin(clamp(normal.y,-1.0,1.0)))*122.2309963+vec2f(383.5,191.5);
    grid.y = clamp(grid.y,0.0,382.999);
    var f: vec2f = fract(grid);
    var i: i32 = (i32(floor(grid.x))+768)%768;
    var j: i32 = (i+1)%768;
    var k: i32 = i32(grid.y);
    var u: vec4f = mix(textureLoad(crownTex,vec2i(i,k),0),textureLoad(crownTex,vec2i(j,k),0),f.x);
    var v: vec4f = mix(textureLoad(crownTex,vec2i(i,k+1),0),textureLoad(crownTex,vec2i(j,k+1),0),f.x);
    return mix(u,v,f.y);
}
fn spinOf(group: f32, layer: f32) -> f32 {
    var side: f32 = 2.0*step(0.25,fract(0.5*group))-1.0;
    var phase: f32 = 6.28318531*fract(uniforms.time);
    var spin: f32 = side*phase;
    if (layer<0.8) { spin = -spin+1.97; }
    if (layer<0.5) { spin = 2.0*side*phase-1.27; }
    return spin+0.713*group;
}
fn inverseRay(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.0000001));
}
fn trace(eye: vec3f, ray: vec3f, limit: f32, footprint: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = inverseRay(ray);
    var offshore: bool = textureLoad(poseTex,vec2i(1,384),0).w>0.0;
    for (var g: i32 = 0; g < 28; g++) {
        if (g==12 && !offshore) { break; }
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
            if (nearT>=best.x || farT<=0.0) { continue; }
            if (i==i32(lo.w)) {
                // Scan the near walls first, then the inside of the far
                // walls. Empty openings leave the ray in free space.
                for (var lane: i32 = 0;lane<6;lane++) {
                    var layer: f32 = 1.0;
                    if (lane==1 || lane==4) { layer = 0.687; }
                    if (lane==2 || lane==3) { layer = 0.396; }
                    var disc: f32 = layer*layer-dot(foot,foot);
                    if (disc<=0.0) { continue; }
                    var side: f32 = 2.0*step(2.5,f32(lane))-1.0;
                    var z: f32 = mid+side*sqrt(disc*scale);
                    if (z<=0.0 || z>=best.x) { continue; }
                    var point: vec3f = normalize(rel+ray*z);
                    var spin: f32 = spinOf(f32(g),layer);
                    var lattice: vec4f = skeleton(point,spin);
                    var edge: f32 = (layer-1.0)*0.0013;
                    edge += min(0.016,footprint*z/max(0.071,extent.x*layer));
                    if (lattice.x<edge) {
                        best = vec3f(z,f32(i),side*layer);
                        break;
                    }
                }
            } else if (nearT > 0.0 && nearT < min(farT,best.x)) {
                // Intersect the rounded base with a tapered cap. Work
                // around the chord midpoint to retain precision at range.
                var edge: vec3f = foot-b*halfT;
                var rim: f32 = 1.037-0.947*edge.y;
                var enter: f32 = nearT;
                if (dot(edge.xz,edge.xz)>rim*rim) {
                    var stride: vec3f = 2.0*halfT*b;
                    var tilt: f32 = 0.947*stride.y;
                    var qa: f32 = dot(stride.xz,stride.xz)-tilt*tilt;
                    var qb: f32 = dot(edge.xz,stride.xz)+rim*tilt;
                    var qc: f32 = dot(edge.xz,edge.xz)-rim*rim;
                    var root: f32 = qb*qb-qa*qc;
                    if (root<=0.0) { continue; }
                    var den: f32 = sqrt(root)-qb;
                    if (den<=qc) { continue; }
                    enter += 2.0*halfT*(qc/den);
                }
                if (enter<best.x) { best = vec3f(enter,f32(i),farT-enter); }
            } else if (offshore && nearT<=0.0 && farT>0.0) {
                // Starting inside a quill's rounded envelope, clip the remaining
                // chord to its tapered tip from whichever end is outside.
                var stepRay: vec3f = b*farT;
                var endPoint: vec3f = a+stepRay;
                var inside: bool = dot(a.xz,a.xz)<=(1.037-0.947*a.y)*(1.037-0.947*a.y);
                var tipPoint: vec3f = a;
                if (inside) {
                    tipPoint = endPoint;
                    stepRay = -stepRay;
                }
                var cap: f32 = 1.037-0.947*tipPoint.y;
                var c0: f32 = dot(tipPoint.xz,tipPoint.xz)-cap*cap;
                var atT: f32 = farT;
                if (c0>0.0) {
                    var slope: f32 = 0.947*stepRay.y;
                    var c2: f32 = dot(stepRay.xz,stepRay.xz)-slope*slope;
                    var c1: f32 = dot(tipPoint.xz,stepRay.xz)+cap*slope;
                    var disc: f32 = c1*c1-c2*c0;
                    if (disc<=0.0) { continue; }
                    var den: f32 = sqrt(disc)-c1;
                    if (den<=c0) { continue; }
                    atT = farT*c0/den;
                    if (inside) { atT = farT-atT; }
                }
                if (atT>0.0 && atT<best.x) { best = vec3f(atT,f32(i),farT-atT); }
            }
        }
    }
    return best;
}
fn sun() -> vec3f { return normalize(vec3f(0.23,0.24,1.0)); }
// Parallel solar rays through an orthographic slice shared by surfaces and mist.
fn draw(pixel: vec2f) -> vec4f {
    var axis: vec3f = sun()/sun().z;
    var start: vec3f = vec3f((pixel-vec2f(320.0,128.0))*0.077,0.0)+axis*142.0;
    var stopAt: f32 = 150.0;
    if (textureLoad(poseTex,vec2i(1,384),0).w>0.0) { stopAt = 201.0; }
    var hit: vec3f = trace(start,-axis,stopAt,0.0);
    return vec4f(142.0-hit.x,hit.z,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
