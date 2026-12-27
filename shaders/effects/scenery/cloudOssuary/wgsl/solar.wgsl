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
    breath: f32,
    curl: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;

fn sun() -> vec3f { return normalize(vec3f(1.213,0.396,1.0)); }
fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = vec3f(1.0)/(ray+vec3f(1e-8));
    for (var g: i32 = 0; g < 28; g++) {
        var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
        var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
        var t0g: vec3f = (lo.xyz-eye)*inv;
        var t1g: vec3f = (hi.xyz-eye)*inv;
        var entry: vec3f = min(t0g,t1g);
        var exitT: vec3f = max(t0g,t1g);
        var start: f32 = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (var i: i32 = i32(lo.w); i < i32(hi.w); i++) {

            // A swept sphere with linearly changing radius. Intersect the
            // tangent cone between its end caps and both spherical joints.
            var startP: vec4f = textureLoad(poseTex,vec2i(0,i),0);
            var endP: vec4f = textureLoad(poseTex,vec2i(1,i),0);
            var basis: vec4f = textureLoad(poseTex,vec2i(2,i),0);
            var o: vec3f = eye-startP.xyz;
            var len: f32 = abs(basis.w);
            var k: f32 = (startP.w-endP.w)/len;
            var axial: f32 = dot(o,basis.xyz);
            var proj: f32 = dot(ray,basis.xyz);
            var rel: f32 = dot(o,ray);
            var rem: f32 = dot(o,o);
            var ortho: f32 = 1.0-k*k;
            var a: f32 = ortho-proj*proj;
            var b: f32 = ortho*rel+proj*(k*startP.w-axial);
            var c: f32 = ortho*rem-axial*axial+2.0*k*startP.w*axial-startP.w*startP.w;
            var disc: f32 = b*b-a*c;
            if (disc>0.0 && abs(a)>0.0000001) {
                var at: f32 = (-b-sqrt(disc))/a;
                var h: f32 = axial+at*proj;
                if (h>=k*startP.w && h<=len+k*endP.w && at>0.0 && at<best.x) {
                    best = vec3f(at,f32(i),sqrt(disc));
                }
            }
            var r: f32 = rel*rel-rem+startP.w*startP.w;
            if (r>0.0) {
                var t: f32 = -rel-sqrt(r);
                if (t>0.0 && t<best.x) { best = vec3f(t,f32(i),sqrt(r)); }
            }
            // Assign shared joints to the next segment's initial sphere,
            // including the transverse connector back to the first rib.
            // Preserve an enlarged cap when the taper had to be limited.
            var tail: vec3f = eye-endP.xyz;
            var u: f32 = dot(tail,ray);
            var v: f32 = u*u-dot(tail,tail)+endP.w*endP.w;
            if (v>0.0 && basis.w>0.0) {
                var t: f32 = -u-sqrt(v);
                if (t>0.0 && t<best.x) { best = vec3f(t,f32(i),sqrt(v)); }
            }
        }
    }
    return best;
}

fn draw(pixel: vec2f) -> vec4f {
    var axis: vec3f = sun()/sun().z;
    var start: vec3f = vec3f((pixel-vec2f(458.0,171.0))*0.091,0.0)+axis*41.0;
    var hit: vec3f = trace(start,-sun(),69.0);
    if (hit.y<0.0) { return vec4f(-12.0,0.0,0.0,1.0); }
    return vec4f(41.0-hit.x*sun().z,hit.z,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
