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
    arc: f32,
    drift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;

fn sun() -> vec3f { return normalize(vec3f(0.771,0.281,1.0)); }

// Clip a ray against opposite faces of one bevelled crystal. Keep
// both distances to estimate the optical path through the plate.
fn faces(span: vec2f, p: f32, v: f32, h: f32) -> vec2f {
    var a: f32 = (-h-p)*v;
    var b: f32 = (h-p)*v;
    return vec2f(max(span.x,min(a,b)),min(span.y,max(a,b)));
}
fn inverseRay(d: vec3f) -> vec3f {
    var side: vec3f = step(vec3f(0.0),d)*2.0-vec3f(1.0);
    return side/max(abs(d),vec3f(0.000001));
}
fn facetSpan(p: vec3f, d: vec3f) -> vec2f {
    var inv: vec3f = inverseRay(d);
    var a: vec3f = (-vec3f(1.0)-p)*inv;
    var b: vec3f = (vec3f(1.0)-p)*inv;
    var nearV: vec3f = min(a,b);
    var farV: vec3f = max(a,b);
    var span: vec2f = vec2f(max(nearV.x,max(nearV.y,nearV.z)),min(farV.x,min(farV.y,farV.z)));
    if (span.x>=span.y) { return span; }
    var slant: vec3f = inverseRay(vec3f(d.x+0.53*d.z,d.x-0.81*d.z,d.y-0.37*d.x+0.21*d.z));
    span = faces(span,p.x+0.53*p.z,slant.x,1.317);
    span = faces(span,p.x-0.81*p.z,slant.y,1.493);
    span = faces(span,p.y-0.37*p.x+0.21*p.z,slant.z,1.279);
    return span;
}
// Clip the quadratic to the finite stem. A ray along the axis can
// leave through the cap, and a ray inside starts on the far root.
fn pendantSpan(o: vec3f, d: vec3f) -> vec2f {
    var shift: f32 = -dot(o,d)/max(0.0000001,dot(d,d));
    var p: vec3f = o+shift*d;
    var r: f32 = 0.5+0.5*p.y;
    var a: f32 = dot(d.xz,d.xz)-0.25*d.y*d.y;
    var b: f32 = dot(p.xz,d.xz)-0.5*r*d.y;
    var c: f32 = dot(p.xz,p.xz)-r*r;
    var chord: vec2f = vec2f(-10000.0,10000.0);
    if (abs(d.y)>0.0000001) {
        chord = faces(chord,p.y,1.0/d.y,1.0);
    } else if (abs(p.y)>1.0) { return vec2f(0.0); }
    if (abs(a)<0.0000001) {
        if (abs(b)<0.0000001) {
            if (c>0.0) { return vec2f(0.0); }
        } else {
            var root: f32 = -0.5*c/b;
            if (b>0.0) { chord.y = min(chord.y,root); }
            else { chord.x = max(chord.x,root); }
        }
    } else {
        var disc: f32 = b*b-a*c;
        if (disc<0.0 && a>0.0) { return vec2f(0.0); }
        if (disc>=0.0) {
            var h: f32 = -b-(2.0*step(0.0,b)-1.0)*sqrt(disc);
            var first: f32 = h/a;
            var last: f32 = -b/a;
            if (abs(h)>0.0000001) { last = c/h; }
            var lo: f32 = min(first,last);
            var hi: f32 = max(first,last);
            if (a>0.0) { chord = vec2f(max(chord.x,lo),min(chord.y,hi)); }
            else if (d.y>0.0) { chord.x = max(chord.x,hi); }
            else { chord.y = min(chord.y,lo); }
        }
    }
    return chord+vec2f(shift);
}
fn trace(eye: vec3f, ray: vec3f, limit: f32, motion: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = inverseRay(ray);
    for (var g: i32 = 0; g < 48; g++) {
        if (g>=20 && motion<=0.0) { break; }
        if (ray.y< -0.99 && (g<11 || (g>=20 && g<29))) { continue; }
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
            if (i>=460) { rel.y += 6.917*(1.0-motion); }
            var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
            var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
            var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
            var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            var extent: vec3f = vec3f(u.w,v.w,w.w);
            // Analytic tapered icicle, apex at the lower end.
            var a: vec3f = o/extent;
            var b: vec3f = d/extent;
            if (motion>0.0) {
                var chord: vec2f = vec2f(0.0);
                if (i<110 || (i>=200 && i<290)) { chord = pendantSpan(a,b); }
                else { chord = facetSpan(a,b); }
                if (chord.x>=chord.y || chord.y<=0.0001) { continue; }
                var depth: f32 = chord.x;
                if (depth<=0.0001) { depth = chord.y; }
                if (depth<best.x) { best = vec3f(depth,f32(i),chord.y-max(0.0,chord.x)); }
                continue;
            }
            if (i>=110) {
                var chord: vec2f = facetSpan(a,b);
                if (chord.x>0.0 && chord.x<min(best.x,chord.y)) {
                    best = vec3f(chord.x,f32(i),chord.y-chord.x);
                }
                continue;
            }
            // Shift to closest axis approach before solving the
            // cone. The two roots can be millimetres apart.
            var middle: f32 = -dot(a.xz,b.xz)/max(0.000001,dot(b.xz,b.xz));
            a += middle*b;
            var radius: f32 = 0.5+0.5*a.y;
            var aa: f32 = dot(b.xz,b.xz)-0.25*b.y*b.y;
            var ab: f32 = dot(a.xz,b.xz)-radius*0.5*b.y;
            var det: f32 = ab*ab-aa*(dot(a.xz,a.xz)-radius*radius);
            if (det < 0.0 || aa < 0.00001) { continue; }
            var nearT: f32 = (-ab-sqrt(det))/aa;
            var farT: f32 = nearT+2.0*sqrt(det)/aa;
            if (abs(a.y+nearT*b.y) > 1.0) { continue; }
            nearT += middle;
            farT += middle;
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                best = vec3f(nearT,f32(i),farT-nearT);
            }
        }
    }
    return best;
}
@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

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

fn snowView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(1.91*(uniforms.travel-0.5),1.41+0.46*uniforms.altitude-0.33*uniforms.approach,4.2*(uniforms.approach-0.5));

}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.1);
    eye = clamp(eye,vec3f(-11.0,0.7,-17.0),vec3f(11.0,26.0,26.0));
    // Follow the inside curve to the open edge, then clear the roof.
    var height: f32 = 3.73+0.991*uniforms.arc;
    var ascent: f32 = smoothstep(height-1.49,height-0.27,eye.y);
    var sideRoom: f32 = sqrt(max(0.0,(height-0.711)*(height-0.711)-(eye.y-0.531)*(eye.y-0.531)));
    var leftWall: f32 = 4.61-0.049*eye.z-8.23*sideRoom/height;
    var apron: f32 = smoothstep(-16.91,-14.13,eye.z)*(1.0-smoothstep(13.51,20.97,eye.z));
    var roof: f32 = 1.0-smoothstep(9.77,15.91,eye.y);
    var edge: f32 = mix(leftWall,10.13,ascent);
    eye.x = mix(eye.x,max(eye.x,edge),apron*roof);
    eye.y = max(eye.y,0.53+0.281*smoothstep(1.4,6.0,abs(eye.x)));
    return eye;
}

// Store candidate intersections beside the solar depths. Each texel
// holds a lossless mask for one tile in the camera's slope plane.
fn packTile(pixel: vec2f) -> f32 {
    var motion: f32 = snowView();
    if (pixel.y>=320.0 || (motion<=0.0 && (pixel.x>=480.0 || pixel.y>=160.0))) { return 0.0; }
    var position: vec2f = pixel;
    var hemisphere: f32 = 1.0;
    if (position.x>=480.0) { position.x -= 480.0; hemisphere = -1.0; }
    var page: vec2f = floor(position/vec2f(96.0,80.0));
    var base: i32 = (i32(page.x)+i32(page.y)*5)*24;
    if (motion<=0.0 && base>=200) { return 0.0; }
    var tile: vec2f = floor(position)-page*vec2f(96.0,80.0);
    var lo: vec2f = (tile-vec2f(48.0,40.0))*0.03125;
    var hi: vec2f = lo+vec2f(0.03125);
    if (tile.x<0.5) { lo.x = -99.0; }
    if (tile.y<0.5) { lo.y = -99.0; }
    if (tile.x>94.5) { hi.x = 99.0; }
    if (tile.y>78.5) { hi.y = 99.0; }
    if (motion>0.0) {
        lo = tile/vec2f(48.0,40.0)-vec2f(1.0);
        hi = lo+vec2f(1.0)/vec2f(48.0,40.0);
    }
    var eye: vec3f = camera();
    var mask: u32 = 0u;
    for (var j: i32 = 0; j < 24; j++) {
        var i: i32 = base+j;
        if (motion<=0.0 && i>=200) { break; }
        var c: vec3f = textureLoad(poseTex,vec2i(0,i),0).xyz-eye;
        var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
        var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
        var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
        var r: vec3f = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w+vec3f(0.002);
        var a: vec2f = c.xy-lo*c.z+r.xy+abs(lo)*r.z;
        var b: vec2f = hi*c.z-c.xy+r.xy+abs(hi)*r.z;
        if (motion>0.0) {
            c.z *= hemisphere;
            if (c.z+r.z<0.0) { continue; }
            if (i>=460) { c.y -= 6.917*(1.0-motion); }
            a = (c.xy+r.xy)*(vec2f(1.0)-abs(lo))-lo*c.z+abs(lo)*r.z;
            b = hi*c.z-(c.xy-r.xy)*(vec2f(1.0)-abs(hi))+abs(hi)*r.z;
        }
        if (min(min(a.x,a.y),min(b.x,b.y)) >= 0.0) {
            mask = mask | (1u<<u32(j));
        }
    }
    return f32(mask);
}

// Parallel solar rays through an orthographic slice shared by surfaces and mist.
fn draw(pixel: vec2f) -> vec4f {
    var motion: f32 = snowView();
    var axis: vec3f = sun()/sun().z;
    var plane: vec2f = pixel-vec2f(480.0,240.0);
    var hit: vec3f = vec3f(150.0,-1.0,0.0);
    if (motion>0.0 || (abs(plane.x)<256.0 && abs(plane.y)<128.0)) {
        var start: vec3f = vec3f(plane*0.077,0.0)+axis*142.0;
        var limit: f32 = 150.0;
        if (motion>0.0) { limit = 192.0; }
        hit = trace(start,-axis,limit,motion);
    }
    var roof: f32 = 0.0;
    if (pixel.x<312.0 && pixel.y<173.0) {
        var q: vec2f = (pixel-vec2f(156.0,24.0))*0.063;
        var plate: vec3f = trace(vec3f(q.x,2.97,q.y),vec3f(0.0,-1.0,0.0),3.0,motion);
        roof = max(0.0,2.97-plate.x);
    }
    if (pixel.x>=312.0 && motion>0.0) {
        var q: vec2f = (pixel-vec2f(636.0,240.0))*0.111;
        if (abs(q.x)<16.91 && q.y> -24.0 && q.y<24.0) {
            var plate: vec3f = trace(vec3f(q.x,6.97,q.y),vec3f(0.0,-1.0,0.0),7.0,motion);
            roof = max(0.0,6.97-plate.x);
        }
    }
    return vec4f(142.0-hit.x,hit.z,roof,packTile(pixel));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
