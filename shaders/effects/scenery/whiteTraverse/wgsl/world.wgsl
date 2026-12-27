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
@group(0) @binding(2) var solarTex: texture_2d<f32>;
@group(0) @binding(3) var landTex: texture_2d<f32>;
@group(0) @binding(4) var massifTex: texture_2d<f32>;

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

@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;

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

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.032*cos(2.0*phase));
    var yz: vec2f = turn(vec2f(film.y,0.83),-(0.19-0.15*uniforms.approach));
    var xz: vec2f = turn(vec2f(film.x,yz.y),-(0.14*(0.5-uniforms.travel)));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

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
fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var motion: f32 = snowView();
    var tile: vec2i = clamp(vec2i(floor(32.0*ray.xy/max(0.051,ray.z)))+vec2i(48,40),vec2i(0),vec2i(95,79));
    if (motion>0.0) {
        var slope: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.0000001,abs(ray.z))));
        tile = clamp(vec2i(floor((slope+vec2f(1.0))*vec2f(48.0,40.0))),vec2i(0),vec2i(95,79));
        if (ray.z<0.0) { tile.x += 480; }
    }
    for (var g: i32 = 0; g < 20; g++) {
        if (g>=9 && motion<=0.0) { break; }
        var bits: u32 = u32(textureLoad(solarTex,tile+vec2i(96*(g%5),80*(g/5)),0).w);
        if (motion<=0.0 && ray.z<=0.051) { bits = 16777215u; }
        for (var j: i32 = 0; j < 24; j++) {
            if (bits==0u) { break; }
            var first: u32 = bits & (~bits+1u);
            var slot: i32 = i32(bitcast<u32>(f32(first)) >> 23u)-127;
            bits = bits & (bits-1u);
            var i: i32 = g*24+slot;
            if (motion<=0.0 && i>=200) { break; }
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

fn sun() -> vec3f { return normalize(vec3f(0.771,0.281,1.0)); }

fn transmission(p: vec3f) -> f32 {
    var xy: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.077+vec2f(255.5,127.5);
    if (xy.x< -224.0 || xy.y< -112.0 || xy.x>734.99 || xy.y>366.99) { return 1.0; }
    var base: vec2i = vec2i(floor(xy))+vec2i(224,112);
    var f: vec2f = fract(xy);
    var z: vec4f = vec4f(textureLoad(solarTex,base,0).x,textureLoad(solarTex,base+vec2i(1,0),0).x,
                  textureLoad(solarTex,base+vec2i(0,1),0).x,textureLoad(solarTex,base+vec2i(1,1),0).x);
    var amount: vec4f = smoothstep(vec4f(-0.15),vec4f(0.36),vec4f(p.z)-z+vec4f(0.29));
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    var border: f32 = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    var old: f32 = smoothstep(0.0,19.0,border);
    var wider: f32 = min(min(xy.x+224.0,xy.y+112.0),min(735.0-xy.x,367.0-xy.y));
    return mix(1.0,light,mix(old,smoothstep(0.0,19.0,wider),snowView()));
}

fn snowSample(pixel: vec2f) -> f32 {
    var i: vec2i = vec2i(floor(pixel))+vec2i(192,576);
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).r,textureLoad(landTex,i+vec2i(1,0),0).r,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).r,textureLoad(landTex,i+vec2i(1,1),0).r,f.x),f.y);
}

fn floorAt(p: vec2f) -> f32 {
    var q: vec2f = p/0.084+vec2f(319.5,85.5);
    var live: f32 = snowView();
    var old: vec2f = clamp(q,vec2f(0.0),vec2f(638.999,510.999));
    if (live<=0.0 || (q.x==old.x && q.y==old.y)) { return snowSample(old); }
    var nearGrid: vec2f = clamp(q,vec2f(-32.0,-416.0),vec2f(671.0,543.0));
    var span: vec2f = q-nearGrid;
    var pixel: vec2f = nearGrid+2.0*span/(vec2f(1.0)+sqrt(vec2f(1.0)+0.324*abs(span)));
    var h: f32 = snowSample(clamp(pixel,vec2f(-192.0,-576.0),vec2f(830.999,702.999)));
    if (live>=1.0) { return h; }
    return mix(snowSample(old),h,live);
}

fn terrain(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var live: f32 = snowView();
    var endT: f32 = min(mix(38.0,90.0,live),limit);
    var top: f32 = mix(0.661,2.551,live);
    if (eye.y+min(ray.y,0.0)*endT>top) { return 180.0; }
    var d: f32 = mix(0.35,0.017,live);
    if (eye.y>top && ray.y<0.0) {
        d = max(d,live*(eye.y-top)/max(0.00001,-ray.y));
    }
    var last: f32 = 0.0;
    var count: i32 = 60+i32(121.0*live);
    for (var k: i32 = 0; k < 181; k++) {
        if (k>=count) { break; }
        d = min(d,endT);
        var p: vec3f = eye+ray*d;
        var h: f32 = p.y-floorAt(p.xz);
        if (h < 0.0) {
            for (var i: i32 = 0; i < 7; i++) {
                var mid: f32 = (last+d)*0.5;
                var pos: vec3f = eye+ray*mid;
                if (pos.y > floorAt(pos.xz)) { last = mid; } else { d = mid; }
            }
            return d;
        }
        if (d>=endT) { break; }
        last = d;
        var stride: f32 = mix(0.06+d*0.039,0.037+d*0.0131+0.00087*d*d,live);
        d += max(stride,mix(0.52,0.413,live)*h);
    }
    return 180.0;
}

fn ceilingRadius() -> f32 { return 3.73+0.991*uniforms.arc; }
fn endOfIce(x: f32) -> f32 {
    return 8.97-0.479*(x+2.37)+0.249*cos(x*1.31)+0.107*sin(3.09*x);
}
fn bulge(p: vec3f) -> f32 {
    var u: f32 = 0.73*p.y+0.491*p.x;
    var broad: f32 = p.z+0.317*u+0.291*sin(u*1.31+p.z*0.331);
    var roll: f32 = 0.211*cos(3.11*broad)+0.127*sin(1.27*u-1.391*p.z);
    var fold: f32 = 0.091*sin(6.17*broad-1.781*u+1.11*cos(p.z+u*2.17));
    return roll+fold;
}

// The land texture carries both the snow bed and a second chart
// unrolled along the glacier. Pendants and eye rays meet the same lip.
fn chart(p: vec3f) -> vec2f {
    return vec2f(0.749*p.y+0.619*p.x,p.z);
}
fn hollow(q: vec2f) -> vec3f {
    var pos: vec2f = clamp((q+vec2f(6.0,4.0))*32.0-vec2f(0.5),vec2f(0.0),vec2f(638.999,510.999));
    if (snowView()>0.0) {
        pos=clamp((q+vec2f(6.0,4.0))*32.0-vec2f(0.5),vec2f(-192.0,-576.0),vec2f(830.999,702.999));
    }
    var f: vec2f = fract(pos);
    var a: vec2i = vec2i(floor(pos))+vec2i(192,576);
    var r: vec3f = mix(textureLoad(landTex,a,0).yzw,textureLoad(landTex,a+vec2i(1,0),0).yzw,f.x);
    var s: vec3f = mix(textureLoad(landTex,a+vec2i(0,1),0).yzw,textureLoad(landTex,a+vec2i(1),0).yzw,f.x);
    return mix(r,s,f.y);
}
fn vault(p: vec3f) -> f32 {
    var height: f32 = ceilingRadius();
    var left: f32 = max(0.0,4.61-p.x-0.049*p.z);
    var q: vec2f = vec2f(left/8.23,(p.y-0.531)/height);
    var roof: f32 = height*(1.0-length(q));
    var face: f32 = p.z-endOfIce(p.x);
    var ripple: f32 = bulge(p);
    roof += ripple;
    if (abs(roof)<0.347) { roof += hollow(chart(p)).x*(1.0-smoothstep(0.211,0.347,abs(roof))); }
    face += 0.341*ripple;
    var h: f32 = max(0.0,0.317-abs(face-roof));
    return max(face,roof)+0.789*h*h;
}
fn headroom(p: vec3f) -> f32 {
    var height: f32 = ceilingRadius();
    var q: vec2f = vec2f(max(0.0,4.61-p.x-0.049*p.z)*height/8.23,p.y-0.531);
    return height-length(q);
}


// The rear fringe shares its lip station with the hanging crystals.
fn rearLip(x: f32) -> f32 {
    return -11.71+0.173*x+0.391*sin(0.91*x+1.13)+0.113*cos(2.31*x);
}

fn roundedEdge(a: f32, b: f32, r: f32) -> f32 {
    var h: f32 = max(0.0,r-abs(a-b));
    return max(a,b)+0.25*h*h/r;
}

fn crownLevel(q: vec2f) -> f32 {
    var shoulder: f32 = 0.331*cos(0.47*q.x+0.31*q.y)+0.341*sin(0.31*q.y-0.15*q.x);
    var saddle: f32 = 0.18*sin(0.77*q.x-0.84*q.y);
    return 8.091+0.23*(uniforms.arc-0.5)+shoulder+saddle;
}

// Close the arch with a wind-scoured crown, scalloped flanks and
// a second opening. The underside retains the original relief.
fn glacier(p: vec3f) -> f32 {
    var ripple: f32 = bulge(p);
    var west: f32 = -8.47+0.81*sin(0.49*p.z+0.37*p.y)+0.39*cos(0.781*p.z)+0.237*ripple;
    var east: f32 = 8.171+0.61*sin(0.451*p.z)+0.19*cos(1.351*p.y+0.371*p.z)+0.37*ripple;
    var shoulder: f32 = max(west-p.x,p.x-east);
    var rear: f32 = rearLip(p.x)-p.z+0.341*ripple;
    var top: f32 = p.y-crownLevel(p.xz)-0.27*ripple;
    var coat: f32 = roundedEdge(shoulder,top,0.711);
    coat=roundedEdge(coat,rear,0.47);
    var ice: f32 = vault(p);
    return roundedEdge(ice,coat,0.317);
}

// Intersect the finite glacier from either opening, over the crown,
// or within a fold. The concave clearance bound skips empty chords.
fn glacierHit(eye: vec3f, ray: vec3f, stopT: f32, motion: f32) -> f32 {
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    var low: vec3f = (vec3f(-10.0,-0.37,-14.31)-eye)*inv;
    var high: vec3f = (vec3f(9.6,9.5,13.41)-eye)*inv;
    var nearV: vec3f = min(low,high);
    var farV: vec3f = max(low,high);
    var start: f32 = max(0.0,max(nearV.x,max(nearV.y,nearV.z)));
    var endT: f32 = min(stopT,min(farV.x,min(farV.y,farV.z)));
    var rate: f32 = ray.z+0.479*ray.x;
    var lip: f32 = 9.491-0.479*(eye.x+2.37)-eye.z;
    if (rate>0.000001) { endT=min(endT,lip/rate); }
    if (rate< -0.000001) { start=max(start,lip/rate); }
    var reverseRate: f32 = -ray.z+0.173*ray.x;
    var rear: f32 = 12.397-0.173*eye.x+eye.z;
    if (reverseRate>0.000001) { endT=min(endT,rear/reverseRate); }
    if (reverseRate< -0.000001) { start=max(start,rear/reverseRate); }
    if (start>=endT) { return stopT; }
    var room: f32 = headroom(eye+ray*start);
    if (room>0.561 && headroom(eye+ray*endT)>0.561) { return stopT; }
    var side: f32 = 1.0;
    if (start<=0.0 && room<=0.561 && glacier(eye)<0.0) { side=-1.0; }
    var last: f32 = start;
    var d: f32 = min(endT,max(start,mix(0.073,0.0007,motion)));
    for (var j: i32 = 0; j<156; j++) {
        var p: vec3f = eye+ray*d;
        var gap: f32 = side*glacier(p);
        if (gap<0.007) {
            var hi: f32 = d;
            for (var k: i32 = 0; k<6; k++) {
                var m: f32 = 0.5*(last+hi);
                if (side*glacier(eye+ray*m)>0.007) { last=m; } else { hi=m; }
            }
            return max(hi,0.0001);
        }
        if (d>=endT) { break; }
        var advance: f32 = max(0.011,gap*mix(0.291,0.441,smoothstep(0.27,0.97,gap)));
        if (side>0.0) {
            var clear: f32 = headroom(p)-0.559;
            var above: f32 = p.y-9.191;
            var farLip: f32 = p.z+0.479*p.x-8.357;
            var behind: f32 = -p.z+0.173*p.x-12.397;
            advance=max(advance,max(max(clear,above),max(0.89*farLip,0.98*behind)));
        }
        last=d;
        d=min(endT,d+mix(max(0.017,0.461*gap),advance,motion));
    }
    return stopT;
}

fn glazeHit(eye: vec3f, ray: vec3f, stopT: f32) -> f32 {
    var motion: f32 = snowView();
    if (motion>0.0) { return glacierHit(eye,ray,stopT,motion); }
    // The tunnel inside the maximum fold and melt displacement is
    // convex. Beyond the slanted lip the open face bounds the field.
    var rate: f32 = ray.z+0.479*ray.x;
    var exitT: f32 = (9.491-0.479*(eye.x+2.37)-eye.z)/max(0.001,rate);
    var endT: f32 = stopT;
    if (rate>0.001) { endT = min(endT,exitT); }
    if (headroom(eye)>0.561 && headroom(eye+ray*endT)>0.561) { return stopT; }
    var d: f32 = 0.073;
    var last: f32 = 0.0;
    for (var j: i32 = 0; j < 74; j++) {
        if (d>endT) { break; }
        var p: vec3f = eye+ray*d;
        if (p.z>15.71 || (p.z>endOfIce(p.x)+0.281 && ray.x>0.0 && ray.z>0.397)) { break; }
        var gap: f32 = vault(p);
        if (gap<0.007) {
            var hi: f32 = d;
            for (var k: i32 = 0; k < 6; k++) {
                var m: f32 = 0.5*(last+hi);
                if (vault(eye+ray*m)>0.007) { last=m; } else { hi=m; }
            }
            return hi;
        }
        last = d;
        d += max(0.017,0.461*gap);
    }
    return stopT;
}

fn glaze(p: vec3f, ray: vec3f) -> vec3f {
    var e: vec3f = vec3f(0.017,0.0,0.0);

    var motion: f32 = snowView();
    var grad: vec3f = vec3f(0.0);
    if (motion<1.0) { grad=vec3f(vault(p+e),vault(p+e.yxz),vault(p+e.yzx))-vec3f(vault(p)); }
    if (motion>0.0) {
        var forward: vec3f = vec3f(glacier(p+e),glacier(p+e.yxz),glacier(p+e.yzx));
        var back: vec3f = vec3f(glacier(p-e),glacier(p-e.yxz),glacier(p-e.yzx));
        var localGrad: vec3f = (forward-back)*0.5;
        if (dot(localGrad,ray)>0.0) { localGrad=-localGrad; }
        grad=mix(grad,localGrad,motion);
    }
    var uv: vec2f = chart(p);
    var cup: vec3f = hollow(uv);
    var q: vec2f = uv+vec2f(0.19*bulge(p),0.217*sin(uv.x)+0.31*uv.x);
    var frost: f32 = fbm(q*3.19);
    var glitter: f32 = noise2(q*63.77);
    var n: vec3f = normalize(grad+vec3f(0.003*(frost-0.5),0.001*(glitter-0.5),0.002*(noise2(q*17.13)-0.5)));
    var bounce: vec3f = reflect(ray,n);
    var bent: vec3f = refract(ray,n,0.763);
    var lip: f32 = exp(-0.641*abs(endOfIce(p.x)-p.z));
    if (motion>0.0) { lip=max(lip,motion*exp(-0.641*abs(rearLip(p.x)-p.z))); }
    var edge: f32 = sq(1.0-sat(-dot(n,ray)));
    var beam: f32 = pow(sat(dot(bounce,sun())),87.0);
    var light: f32 = sat(0.61+0.41*bent.z+0.317*n.z+0.331*cup.z-0.37*frost);
    var path: f32 = max(0.051,1.94-5.41*cup.x-0.417*lip-0.67*light+0.211*cup.y);
    var transmitted: vec3f = exp(-vec3f(4.711,0.947,0.821)*path);
    var inside: vec2f = chart(p+0.59*bent);
    var inner: vec3f = hollow(inside);
    var lobe: f32 = sat(0.481+cup.z*2.171+0.317*n.z);
    var rawLight: f32 = 0.113+3.017*sq(lobe)+0.817*lip+0.37*sq(bounce.y);
    var glow: f32 = rawLight/(1.0+0.087*rawLight);
    var clear: vec3f = vec3f(0.001,0.079,0.117)+transmitted*glow*vec3f(0.071,1.217,1.117)*(0.373+0.547*frost);
    var crack: f32 = exp(-111.0*abs(fbm(inside*vec2f(0.871,3.641))-0.459));
    var scale: f32 = (0.571+0.471*sat(0.317+0.11*p.z)+0.317*inner.z);
    var sapphire: vec3f = clear*(0.491+0.431*frost+0.149*glitter)*scale;
    sapphire *= 1.0-0.491*inner.y*sq(light);
    sapphire += vec3f(0.21,0.71,0.99)*(0.113*crack+0.417*edge+0.431*cup.y)*frost;
    var rib: f32 = sin(8.71*(p.z+0.37*p.y+0.417*n.x+0.41*q.x)+1.17*frost);
    var gold: f32 = pow(sat(dot(bounce,sun())),6.0)*(0.21+1.17*sq(rib))*(0.173+0.47*sq(glitter));
    sapphire += vec3f(1.771,1.137,0.621)*(0.611*beam+0.917*gold+0.477*lip*sq(sat(n.z+0.311))*sq(frost));
    var cold: f32 = sat(0.731*bounce.y+0.311*bounce.z);
    sapphire += vec3f(0.341,0.571,0.73)*edge*(0.231+0.917*cold);
    sapphire += vec3f(0.271,0.537,0.817)*sq(inner.y)*sq(light)*glow;
    // A finer scale of hollows, seen through refracted ice. Mirror
    // the chart at its limits and break up the thin sun-facing lips.
    var sub: vec2f = chart(p+0.191*bent)*2.711+vec2f(0.213,1.71);
    var span: vec2f = vec2f(19.87,15.87);
    var coord: vec2f = abs(fract(sub/(span*2.0))*2.0-vec2f(1.0))*span-vec2f(5.931,3.931);
    var lace: vec3f = hollow(coord);
    var detail: f32 = smoothstep(0.331,0.817,glitter+0.417*inner.z+0.671*(frost-0.5));
    var underside: f32 = smoothstep(-0.17,0.317,cup.z);
    sapphire *= 1.037+1.511*lace.x+0.127*lip;
    sapphire += vec3f(0.517,0.711,0.971)*sq(lace.y)*underside*detail;
    var faults: f32 = 0.0;
    for (var i: i32 = 0; i < 5; i++) {
        var k: f32 = f32(i);
        var plane: vec3f = vec3f(0.37-0.241*k,0.631-0.137*k,1.0);
        var pt: vec3f = p+bent*(0.131+0.07*k);
        var cut: f32 = dot(plane,pt)-(k*2.197-0.391)+0.019*glitter;
        faults += exp(-sq(cut*57.3));
    }
    var glint: f32 = sat(bounce.x+0.47)*sq(edge);
    sapphire += vec3f(0.511,0.731,0.837)*faults*(0.041+glint+0.271*detail);
    sapphire += vec3f(1.37,0.937,0.571)*glint*sq(detail)*sat(1.19-0.341*p.y);

    if (motion>0.0 && p.y>6.31) {
        var crest: f32 = 1.0-smoothstep(0.19,0.731,abs(p.y-crownLevel(p.xz)));
        var powder: f32 = smoothstep(0.31,0.87,n.y)*crest;
        var wind: f32 = fbm(p.xz*vec2f(0.931,3.71)+vec2f(0.171*frost));
        var snowfall: f32 = noise2(p.xz*61.97);
        var sunward: f32 = sat(dot(n,sun()));
        var soft: f32 = (0.37+0.53*wind+0.37*snowfall)*(0.71+0.71*sunward);
        var veilIce: vec3f = vec3f(0.511,0.657,0.799)*soft;
        veilIce+=vec3f(1.61,1.13,0.731)*sq(sunward)*(0.193+0.47*wind);
        var veins: f32 = smoothstep(0.33,0.61,0.419*cup.y+0.341*glitter+0.61*wind);
        sapphire=mix(sapphire,veilIce,powder*(0.571+0.37*veins)*motion);
    }
    return sapphire;
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn snowHash3(p: vec3i) -> f32 {
    var h: u32 = (u32(p.x) * 1597334677u) ^ (u32(p.y) * 3812015801u) ^ (u32(p.z) * 2798796415u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn snowNoise3(p: vec3f) -> f32 {
    var i: vec3i = vec3i(floor(p));
    var f: vec3f = fract(p);
    f = f * f * (vec3f(3.0) - 2.0 * f);
    var n00: f32 = mix(snowHash3(i), snowHash3(i + vec3i(1, 0, 0)), f.x);
    var n10: f32 = mix(snowHash3(i + vec3i(0, 1, 0)), snowHash3(i + vec3i(1, 1, 0)), f.x);
    var n01: f32 = mix(snowHash3(i + vec3i(0, 0, 1)), snowHash3(i + vec3i(1, 0, 1)), f.x);
    var n11: f32 = mix(snowHash3(i + vec3i(0, 1, 1)), snowHash3(i + vec3i(1, 1, 1)), f.x);
    return mix(mix(n00, n10, f.y), mix(n01, n11, f.y), f.z);
}

fn snowFbm3(q: vec3f) -> f32 {
    var p: vec3f = q;
    var a: f32 = 0.52;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a * snowNoise3(p);
        p = vec3f(
            1.62 * p.x - 1.18 * p.z,
            1.94 * p.y + 0.36 * p.x + 0.34 * p.z,
            1.18 * p.x + 1.62 * p.z
        ) + vec3f(5.31, 3.17, 7.13);
        a *= 0.5;
    }
    return v;
}

fn sunlightRest(ray: vec3f, t: f32) -> vec3f {
    var glint: f32 = length(ray-sun());
    var s: vec2f = ray.xy/max(0.091,ray.z);
    var uv: vec2f = s*vec2f(3.71,17.1);
    uv.y -= 1.89*uv.x;
    var layer: f32 = fbm(uv+0.49*vec2f(cos(t),sin(t)));
    var band: f32 = bell((s.y-0.221-0.27*(layer-0.481))*12.97);
    var c: vec3f = mix(vec3f(0.016,0.039,0.071),vec3f(0.241,0.317,0.431),sq(layer))*1.171;
    var haze: vec3f = vec3f(1.71,0.87,0.29);
    c += haze*(0.087+1.13*exp(-glint*8.31))*band;
    c += vec3f(1.31,0.931,0.581)*(0.339+layer)*(1.717*exp(-29.17*glint)+4.17*bell(139.1*glint));
    return c;
}

fn sunlightWorld(ray: vec3f, t: f32) -> vec3f {
    var sunDir: vec3f = sun();
    var glint: f32 = length(ray - sunDir);
    var driftV: vec3f = vec3f(0.37 * cos(t), 0.19 * sin(t), 0.31 * sin(t));
    var cloudP: vec3f = vec3f(
        ray.x * 3.4 - ray.y * 2.1,
        ray.y * 9.5 + ray.x * 2.2 - ray.z * 1.4,
        ray.z * 3.4 + ray.y * 1.6
    );
    var c0: f32 = snowFbm3(cloudP + driftV);
    var c1: f32 = snowNoise3(cloudP * vec3f(2.4, 3.8, 2.4) + vec3f(3.1, 7.7, 1.9) + driftV * 1.6);
    var layer: f32 = clamp(0.76 * c0 + 0.24 * c1, 0.0, 1.0);
    var zenithFade: f32 = mix(1.0, 0.76, smoothstep(0.32, 0.96, ray.y));
    var band: f32 = bell((ray.y - 0.175 - 0.21 * (layer - 0.481)) * 11.4);
    var c: vec3f = mix(vec3f(0.016, 0.039, 0.071), vec3f(0.241, 0.317, 0.431), sq(layer)) * 1.171 * zenithFade;
    var haze: vec3f = vec3f(1.71, 0.87, 0.29);
    var sunGlow: f32 = 0.087 + 1.13 * exp(-glint * 8.31);
    c += haze * sunGlow * band;
    var lowBelt: f32 = bell(ray.y * 7.2);
    c = mix(c, vec3f(0.211, 0.267, 0.337) + haze * 0.19 * exp(-glint * 4.5), lowBelt * 0.42);
    var belowSky: f32 = smoothstep(0.02, 0.38, -ray.y);
    c = mix(c, vec3f(0.165, 0.215, 0.285), belowSky * 0.65);
    c += vec3f(1.31, 0.931, 0.581) * (0.339 + layer) * (1.717 * exp(-29.17 * glint) + 4.17 * bell(139.1 * glint));
    return c;
}

fn sunlight(ray: vec3f, t: f32) -> vec3f {
    var view: f32 = snowView();
    if (view <= 0.0) { return sunlightRest(ray, t); }
    if (view >= 1.0) { return sunlightWorld(ray, t); }
    return mix(sunlightRest(ray, t), sunlightWorld(ray, t), view);
}

fn summit(p: vec2f) -> vec4f {
    var a: vec2f = vec2f(447.5+349.125*p.x/max(1.0,p.y),(p.y-21.0)/0.4764-0.5);
    var q: vec2f = clamp(a,vec2f(0.0),vec2f(894.991,318.991));
    var w: vec2f = fract(q);
    var i: vec2i = vec2i(floor(q));
    var x: vec4f = mix(textureLoad(massifTex,i,0),textureLoad(massifTex,i+vec2i(1,0),0),w.x);
    var y: vec4f = mix(textureLoad(massifTex,i+vec2i(0,1),0),textureLoad(massifTex,i+vec2i(1),0),w.x);
    return mix(x,y,w.y);
}

fn snowAuthWin(p: vec2f) -> f32 {
    var sRatio: f32 = abs(p.x) / max(1.0, p.y);
    var zIn: f32 = smoothstep(21.5, 34.0, p.y) * (1.0 - smoothstep(154.0, 170.0, p.y));
    var xIn: f32 = 1.0 - smoothstep(0.92, 1.22, sRatio);
    return zIn * xIn;
}

fn snowProcHeight(p: vec2f) -> f32 {
    var v: vec2f = p - vec2f(0.0, 4.0);
    var rad: f32 = length(v);
    var skirt: f32 = smoothstep(40.0, 86.0, rad);
    if (skirt <= 0.001) { return -0.15; }
    var w: vec2f = p * 0.0098;
    var n0: f32 = noise2(w * 1.45 + vec2f(4.1, 7.3));
    var n1: f32 = noise2(w * 1.45 + vec2f(19.7, 3.1));
    var q: vec2f = w + 0.34 * vec2f(n0 - 0.5, n1 - 0.5);
    var r1: f32 = 1.0 - abs(2.0 * noise2(q * 2.35 + vec2f(2.7, 8.9)) - 1.0);
    var r2: f32 = 1.0 - abs(2.0 * noise2(vec2f(q.x * 4.1 - q.y * 3.1, q.x * 3.1 + q.y * 4.1) + vec2f(11.3, 5.1)) - 1.0);
    var r3: f32 = 1.0 - abs(2.0 * noise2(vec2f(q.x * 7.9 + q.y * 5.7, -q.x * 5.7 + q.y * 7.9) + vec2f(3.7, 17.9)) - 1.0);
    var ridge: f32 = 0.56 * sq(r1) + 0.31 * sq(r2) + 0.13 * sq(r3);
    var rangeBand: f32 = 0.72 + 0.42 * smoothstep(65.0, 155.0, rad);
    var env: f32 = (7.5 + 26.5 * ridge) * rangeBand * skirt;
    var farDrop: f32 = 1.0 - 0.25 * smoothstep(185.0, 235.0, rad);
    return max(-0.15, env * farDrop - 1.4 * skirt);
}

fn snowMassifHeight(p: vec2f) -> f32 {
    var win: f32 = snowAuthWin(p);
    if (win >= 0.999) { return summit(p).x; }
    var ph: f32 = snowProcHeight(p);
    if (win <= 0.001) { return ph; }
    return mix(ph, summit(p).x, win);
}

fn snowMassifSample(p: vec2f) -> vec4f {
    var win: f32 = snowAuthWin(p);
    if (win >= 0.999) { return summit(p); }
    var ph: f32 = snowProcHeight(p);
    var w: vec2f = p * 0.0091;
    var grit: f32 = noise2(w * 211.3);
    var crags: f32 = fbm(w * vec2f(26.5, 24.3));
    var flute: f32 = abs(fbm(vec2f(w.x + w.y * 0.331, w.y) * vec2f(32.1, 16.4)) - 0.471);
    var proc: vec4f = vec4f(ph, flute, crags, grit);
    if (win <= 0.001) { return proc; }
    return mix(proc, summit(p), win);
}

fn horizonRest(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var sky: vec3f = sunlightRest(ray,t);
    var slope: vec2f = ray.xy/max(0.091,ray.z);
    if (slope.y>0.337) { return sky; }
    var z: f32 = 21.0;
    var last: f32 = z;
    var col: vec3f = sky;
    var gold: vec3f = vec3f(1.57,0.847,0.319);
    var blaze: f32 = exp(-5.37*length(ray-sun()));
    for (var j: i32 = 0; j < 76; j++) {
        if (z>171.0) { break; }
        var xy: vec2f = eye.xy+slope*(z-eye.z);
        var gap: f32 = xy.y-summit(vec2f(xy.x,z)).x;
        if (gap<0.0) {
            for (var k: i32 = 0; k < 7; k++) {
                var m: f32 = 0.5*(z+last);
                var pt: vec2f = eye.xy+slope*(m-eye.z);
                if (pt.y>summit(vec2f(pt.x,m)).x) { last=m; } else { z=m; }
            }
            var p: vec2f = vec2f(eye.x+slope.x*(z-eye.z),z);
            var rock: vec4f = summit(p);
            var e: vec2f = vec2f(0.451,0.0);
            var n: vec3f = normalize(vec3f(summit(p-e).x-summit(p+e).x,0.902,summit(p-e.yx).x-summit(p+e.yx).x));
            var light: f32 = sat(dot(n,sun()));
            var shade: f32 = 1.0;
            for (var i: i32 = 1; i <= 5; i++) {
                var d: f32 = 0.811*sq(f32(i));
                shade = min(shade,smoothstep(-0.271,0.331,rock.x+sun().y*d-summit(p+d*sun().xz).x));
            }
            var seam: f32 = noise2(p*4.197);
            var cold: f32 = 0.231*rock.z+0.243*rock.y+0.079*seam;
            var snow: f32 = smoothstep(0.581,0.861,n.y+cold);
            var detail: f32 = 0.391+0.611*rock.w+0.531*seam;
            var stone: vec3f = vec3f(0.031,0.059,0.087)*detail;
            var ice: vec3f = vec3f(0.291,0.351,0.471)*(0.67+0.337*detail);
            var body: vec3f = mix(stone,ice,snow)*(0.211+0.371*n.y);
            body += gold*(0.47+1.37*snow)*shade*(0.071+light)*detail;
            var haze: f32 = 1.0-exp(-z*0.0061);
            col = mix(body,vec3f(0.211,0.267,0.337),haze);
            col += gold*blaze*(0.371+1.397*haze*shade);
            break;
        }
        last = z;
        z += max(0.731+0.013*z,0.431*gap);
    }
    return col;
}

fn horizonWorld(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var sky: vec3f = sunlightWorld(ray, t);
    if (ray.y > 0.42) { return sky; }
    var sunDir: vec3f = sun();
    var d: f32 = 10.0;
    var last: f32 = d;
    var col: vec3f = sky;
    var gold: vec3f = vec3f(1.57, 0.847, 0.319);
    var blaze: f32 = exp(-5.37 * length(ray - sunDir));
    for (var j: i32 = 0; j < 96; j++) {
        if (d > 225.0) { break; }
        var pt3: vec3f = eye + d * ray;
        var gap: f32 = pt3.y - snowMassifHeight(pt3.xz);
        if (gap < 0.0) {
            for (var k: i32 = 0; k < 7; k++) {
                var m: f32 = 0.5 * (d + last);
                var midP: vec3f = eye + m * ray;
                if (midP.y > snowMassifHeight(midP.xz)) { last = m; } else { d = m; }
            }
            var hitP: vec3f = eye + d * ray;
            var p: vec2f = hitP.xz;
            var rock: vec4f = snowMassifSample(p);
            var e: vec2f = vec2f(0.38, 0.0);
            var n: vec3f = normalize(vec3f(
                snowMassifHeight(p - e) - snowMassifHeight(p + e),
                0.76,
                snowMassifHeight(p - e.yx) - snowMassifHeight(p + e.yx)
            ));
            var light: f32 = sat(dot(n, sunDir));
            var shade: f32 = 1.0;
            for (var i: i32 = 1; i <= 5; i++) {
                var sd: f32 = 0.811 * sq(f32(i));
                shade = min(shade, smoothstep(-0.271, 0.331, rock.x + sunDir.y * sd - snowMassifHeight(p + sd * sunDir.xz)));
            }
            var seam: f32 = noise2(p * 4.197);
            var cold: f32 = 0.231 * rock.z + 0.243 * rock.y + 0.079 * seam;
            var snow: f32 = smoothstep(0.581, 0.861, n.y + cold);
            var detail: f32 = 0.391 + 0.611 * rock.w + 0.531 * seam;
            var stone: vec3f = vec3f(0.031, 0.059, 0.087) * detail;
            var ice: vec3f = vec3f(0.291, 0.351, 0.471) * (0.67 + 0.337 * detail);
            var body: vec3f = mix(stone, ice, snow) * (0.211 + 0.371 * n.y);
            body += gold * (0.47 + 1.37 * snow) * shade * (0.071 + light) * detail;
            var haze: f32 = 1.0 - exp(-d * 0.0061);
            col = mix(body, vec3f(0.211, 0.267, 0.337), haze);
            col += gold * blaze * (0.371 + 1.397 * haze * shade);
            var farFade: f32 = smoothstep(185.0, 222.0, d);
            col = mix(col, sky, farFade);
            break;
        }
        last = d;
        d += max(0.75 + 0.014 * d, 0.28 * gap);
    }
    return col;
}

fn horizon(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var view: f32 = snowView();
    if (view <= 0.0) { return horizonRest(eye, ray, t); }
    if (view >= 1.0) { return horizonWorld(eye, ray, t); }
    return mix(horizonRest(eye, ray, t), horizonWorld(eye, ray, t), view);
}

fn snowCover(p: vec3f, center: vec2f, low: vec2f, highEdge: vec2f) -> f32 {
    var pad: vec2f = center-low;
    var rim: vec2f = highEdge-center;
    if (min(pad.x,pad.y)<2.0 || min(rim.x,rim.y)<1.0) { return 1.0; }
    var a: vec2i = vec2i(floor(center));
    var f: vec2f = fract(center);
    var total: f32 = 0.0;
    for (var i: i32 = 0; i<4; i++) {
        var b: vec2i = a+vec2i(i%2,i/2);
        var high: vec4f = vec4f(textureLoad(solarTex,b+vec2i(-1,-1),0).z,textureLoad(solarTex,b+vec2i(1,-1),0).z,textureLoad(solarTex,b+vec2i(-1,1),0).z,textureLoad(solarTex,b+vec2i(1,1),0).z);
        var occ: vec4f = smoothstep(vec4f(0.0),vec4f(0.237),high-vec4f(p.y));
        var w: vec2f = mix(vec2f(1.0)-f,f,vec2f(f32(i%2),f32(i/2)));
        total += dot(occ,vec4f(0.25))*w.x*w.y;
    }
    return 1.0-0.857*total*smoothstep(0.0,11.0,min(min(pad.x,pad.y),min(rim.x,rim.y)));
}

fn shelter(p: vec3f) -> f32 {
    var live: f32 = snowView();
    var local: f32 = 1.0;
    if (live<1.0) {
        local = snowCover(p,vec2f(155.5,23.5)+p.xz/0.063,vec2f(0.0),vec2f(309.0,170.0));
        if (live<=0.0) { return local; }
    }
    var fieldShade: f32 = snowCover(p,vec2f(635.5,239.5)+p.xz/0.111,vec2f(312.0,0.0),vec2f(958.0,478.0));
    return mix(local,fieldShade,live);
}

// The wind scours the lee faces into shallow flutes and intermittent fissures.
fn snowFlute(p: vec2f) -> vec3f {
    var along: f32 = p.y+0.39*p.x;
    var bend: f32 = 0.511*sin(0.417*p.x)+0.321*sin(0.91*along+0.17*p.x);
    var scallop: f32 = noise2(vec2f(0.311*p.x,along*0.793)+vec2f(3.17,1.73));
    var reach: f32 = max(abs(p.x)-26.88,max(-7.224-p.y,p.y-35.784));
    var ridge: f32 = smoothstep(0.0,3.11,reach);
    var seam: f32 = abs(sin(0.871*along+0.43*bend+0.19*scallop));
    var cut: f32 = (1.0-smoothstep(0.009,0.21,seam))*smoothstep(0.271,0.731,scallop);
    var gust: f32 = 0.5+0.5*sin(4.17*along+1.731*bend+2.317*scallop);
    return vec3f(ridge,cut,gust);
}
fn ground(p: vec3f, ray: vec3f, t: f32, sunlit: f32) -> vec3f {
    var d: vec2f = vec2f(0.061,0.0);
    var wind: vec2f = vec2f(sin(t),cos(t));
    var uv: vec2f = vec2f(p.x,p.z+0.39*p.x);
    var sand: f32 = noise2(uv*131.97);
    var groove: f32 = fbm(uv*vec2f(0.931,17.19));
    var ridge: f32 = noise2(uv*vec2f(1.17,39.17)+wind*uniforms.drift);
    var live: f32 = snowView();
    if (live>0.0) {
        var depth: f32 = length(p-camera());
        var footprint: f32 = live*smoothstep(3.7,23.0,depth)*min(1.0,721.0/uniforms.resolution.y);
        sand = mix(sand,0.5,footprint*0.73);
        ridge = mix(ridge,0.5,footprint*0.49);
    }
    var norm: vec3f = normalize(vec3f(floorAt(p.xz-d)-floorAt(p.xz+d),0.122,floorAt(p.xz-d.yx)-floorAt(p.xz+d.yx))+vec3f(0.053*(sand-0.5),0.0,0.049*(ridge-0.5)));
    var light: f32 = sat(dot(norm,sun()))*sunlit;
    var glitter: f32 = smoothstep(0.877,0.971,sand)*sq(ridge);
    var sky: vec3f = vec3f(0.411,0.477,0.617)*(0.317+0.49*groove+0.39*sand+0.219*ridge);
    var color: vec3f = (sky*(0.719+0.471*sunlit)+vec3f(1.611,1.19,0.83)*(glitter+0.517*light*light))*shelter(p);
    if (live>0.0 && (abs(p.x)>26.88 || p.z< -7.224 || p.z>35.784)) {
        var flute: vec3f = snowFlute(p.xz);
        var crest: f32 = smoothstep(0.79,0.991,flute.z);
        var lip: f32 = smoothstep(0.03,0.13,flute.y)*(1.0-smoothstep(0.23,0.61,flute.y));
        var sheen: f32 = pow(sat(dot(reflect(ray,norm),sun())),43.0);
        var ice: vec3f = color*vec3f(0.17,0.57,0.81)+vec3f(0.013,0.039,0.061);
        var glazeBand: vec3f = mix(color,ice,flute.y);
        glazeBand += vec3f(0.31,0.51,0.71)*(lip+0.411*crest)*(0.091+0.29*light+sheen)*sunlit;
        color = mix(color,glazeBand,flute.x*live);
    }
    return color;
}

fn objectLight(p: vec3f, ray: vec3f, hit: vec3f, t: f32, sunlit: f32) -> vec3f {
    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    if (i>=460) { origin.y -= 6.917*(1.0-snowView()); }
    var rel: vec3f = p-origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    var size: vec3f = vec3f(u.w,v.w,w.w);
    var st: vec3f = q/size;
    var key: f32 = origin.w;
    var light: vec3f = vec3f(1.91,1.211,0.531);
    if (i<110 || (i>=200 && i<290)) {
        // The transmitted sky bends in the long axial flutes. Disturb
        // the vertical slope gently so glints break into separate beads.
        var scale: f32 = max(0.051,0.5+0.5*st.y);
        var disk: vec2f = st.xz/scale;
        var keyline: f32 = dot(disk,vec2f(0.917,-0.471));
        var flake: f32 = noise2(vec2f(keyline*7.317,0.971*q.y+key*63.77));
        var uv: vec2f = vec2f(53.3*st.y+2.37*disk.x,12.71*keyline+41.17*key);
        var air: f32 = noise2(uv);
        var ring: f32 = noise2(vec2f(q.y*31.3+0.67*flake,2.11*keyline+key*71.1));
        var side: vec3f = u.xyz*(disk.x+0.211*(flake-0.5))+w.xyz*disk.y;
        var n: vec3f = normalize(side-v.xyz*(0.5*u.w/v.w+0.077*(ring-0.5)+0.093*(air-0.5)));
        if (snowView()>0.0) {
            if (st.y>0.99991) { n = v.xyz; }
            if (dot(n,ray)>0.0) { n = -n; }
        }
        var through: vec3f = refract(ray,n,0.761);
        var center: f32 = bell(4.71*length(ray-sun()));
        var rim: f32 = sq(1.0-sat(-dot(n,ray)));
        var lens: f32 = pow(sat(dot(through,sun())),197.0);
        var back: f32 = pow(sat(dot(reflect(ray,n),sun())),97.0);
        var glint: f32 = smoothstep(0.611,0.911,air)*sq(flake);
        var face: vec3f = sunlight(through,t)*vec3f(0.317,0.471,0.519)*exp(-5.31*hit.z);
        var ice: vec3f = mix(vec3f(0.107,0.211,0.271),vec3f(0.631,0.411,0.241),center);
        var body: vec3f = ice*exp(-2.31*hit.z)*(0.41+0.731*flake+0.63*air);
        var silver: vec3f = vec3f(0.541,0.711,0.871)+light*(0.137+1.911*center);
        var flash: f32 = (0.121+0.917*rim)*sq(air+0.113)+glint;
        var point: f32 = 1.0-smoothstep(-1.0,-0.951,st.y);
        return face+body+silver*(flash+point+0.271*lens)+light*(0.771*lens+3.11*back)*sunlit;
    }
    var a: vec3f = abs(st);
    var g: vec3f = vec3f(0.0,1.0,0.0);
    if (a.x>max(a.y,a.z)) { g=vec3f(1.0,0.0,0.0); }
    if (a.z>max(a.x,a.y)) { g=vec3f(0.0,0.0,1.0); }
    if (abs(st.x+0.53*st.z)>1.316) { g=vec3f(1.0,0.0,0.53); }
    if (abs(st.x-0.81*st.z)>1.492) { g=vec3f(1.0,0.0,-0.81); }
    if (abs(st.y-0.37*st.x+0.21*st.z)>1.278) { g=vec3f(-0.37,1.0,0.21); }
    var grad: vec3f = g/size;
    var n: vec3f = normalize(u.xyz*grad.x+v.xyz*grad.y+w.xyz*grad.z);
    if (dot(n,ray)>0.0) { n = -n; }
    var uv: vec2f = vec2f(q.x+q.y*0.571,q.z+q.y*1.27)+vec2f(key*13.11);
    var iceFog: f32 = fbm(uv*2.41);
    var grit: f32 = noise2(uv*129.31);
    var rough: vec2f = vec2f(noise2(uv*33.19),grit)-vec2f(0.5);
    n = normalize(n+(u.xyz*rough.x+w.xyz*rough.y)*0.083);
    if (snowView()>0.0 && dot(n,ray)>0.0) { n = -n; }
    var edge: f32 = sq(1.0-sat(-dot(n,ray)));
    var thin: f32 = exp(-2.711*hit.z);
    var mirror: vec3f = reflect(ray,n);
    var bent: vec3f = refract(ray,n,0.751);
    var cover: f32 = smoothstep(0.579,0.777,0.297*iceFog+0.531*n.y+0.017*grit);
    var glint: f32 = pow(sat(dot(mirror,sun())),71.1);
    // Refract into the plate, clip against the exit bevels and
    // attenuate the light travelling back through the crystal.
    var local: vec3f = vec3f(dot(u.xyz,bent),dot(v.xyz,bent),dot(w.xyz,bent))/size;
    var thickness: f32 = max(0.0,facetSpan(st,local).y);
    var d: f32 = 1.341*(1.0-exp(-0.93*thickness));
    var exitPoint: vec3f = st+local*thickness;
    var aExit: vec3f = abs(exitPoint);
    var gExit: vec3f = vec3f(0.0,1.0,0.0);
    if (aExit.x>max(aExit.y,aExit.z)) { gExit=vec3f(1.0,0.0,0.0); }
    if (aExit.z>max(aExit.x,aExit.y)) { gExit=vec3f(0.0,0.0,1.0); }
    if (abs(exitPoint.x+0.53*exitPoint.z)>1.316) { gExit=vec3f(1.0,0.0,0.53); }
    if (abs(exitPoint.x-0.81*exitPoint.z)>1.492) { gExit=vec3f(1.0,0.0,-0.81); }
    if (abs(exitPoint.y-0.37*exitPoint.x+0.21*exitPoint.z)>1.278) { gExit=vec3f(-0.37,1.0,0.21); }
    var eGrad: vec3f = gExit/size;
    var outN: vec3f = normalize(eGrad.x*u.xyz+eGrad.y*v.xyz+eGrad.z*w.xyz);
    if (dot(outN,bent)>0.0) { outN = -outN; }
    var outRay: vec3f = refract(bent,outN,1.331);
    var clear: f32 = dot(outRay,outRay);
    var internal: vec3f = mix(reflect(bent,outN),outRay,clear);
    var skyGlow: f32 = sat(internal.y+0.49);
    var blue: vec3f = vec3f(0.083,0.491,0.61)*(0.179+0.817*sq(skyGlow));
    var absorbed: vec3f = exp(-d*vec3f(3.971,0.731,0.691));
    var sunlightIn: vec3f = light*pow(sat(dot(internal,sun())),21.37)*sunlit;
    var transmitted: vec3f = (blue+sunlightIn+vec3f(0.191,0.117,0.079)*sq(skyGlow))*absorbed;
    var vein: f32 = 0.0;
    var frost: f32 = 0.0;
    var fault: f32 = 0.0;
    for (var j: i32 = 0; j < 3; j++) {
        var k: f32 = f32(j);
        var plane: vec3f = normalize(vec3f(0.271+key-0.61*k,0.991-1.37*key,0.411+0.13*k));
        var pt: vec3f = p+bent*(d*(0.11+0.29*k));
        var coord: vec2f = vec2f(pt.x+0.53*pt.z,pt.y-0.31*pt.x+0.17*pt.z);
        var bubbles: f32 = noise2(coord*vec2f(27.1,61.37)+vec2f(k));
        var view: f32 = dot(plane,pt-origin.xyz)+0.57*key-0.317*k+0.019*bubbles;
        fault += bell(119.71*view)*(0.19+sq(bubbles));
        var fissure: f32 = noise2(coord*vec2f(7.11,17.51)+vec2f(k,key));
        vein += bell(41.11*(fissure+0.147*bubbles-0.697))*sq(fissure);
        frost += smoothstep(0.731,0.941,bubbles)*sq(noise2(coord*83.17));
    }
    var ice: vec3f = mix(vec3f(0.013,0.109,0.187),vec3f(0.061,0.311,0.347),thin);
    ice += vec3f(0.067,0.231,0.297)*sq(iceFog)*smoothstep(-0.571,0.413,st.x);
    ice *= 0.33+0.511*iceFog+0.171*grit;
    ice += transmitted*(0.417+1.171*sq(iceFog)+0.431*vein);
    ice += vec3f(0.231,0.311,0.417)*frost*(0.131+sq(iceFog));
    var glimmer: f32 = pow(sat(dot(mirror,sun())),21.71);
    var channel: f32 = bell((iceFog+0.067*grit-0.579)*34.11);
    ice += vec3f(0.13,0.411,0.671)*channel*vein;
    ice += light*sat(0.17+mirror.x)*glimmer*(0.411+1.071*grit);
    ice *= 0.679+0.521*sat(n.y+0.179)+0.671*sat(dot(n,sun()));
    ice += vec3f(0.231,0.413,0.511)*(0.61*fault+0.191*frost+0.091*edge);
    var reflected: vec3f = mix(vec3f(0.071,0.191,0.291),sunlight(mirror,t),sat(mirror.y*2.17));
    ice += (0.091+1.317*edge)*reflected;
    var border: f32 = max(min(a.x,a.y),max(min(a.x,a.z),min(a.z,a.y)));
    var bevel: f32 = max(abs(st.x+0.53*st.z)-0.317,abs(st.x-0.81*st.z)-0.493);
    bevel = max(bevel,abs(st.y-0.37*st.x+0.21*st.z)-0.279);
    var join: f32 = min(bevel,max(a.x,max(a.y,a.z)));
    var rime: f32 = smoothstep(0.971,1.011,max(border,join)+0.017*(grit-0.5))*(0.073+1.37*sat(n.y+0.041))*(0.27+0.971*iceFog);
    var beam: f32 = sat(dot(n,sun()))*sunlit;
    var snow: vec3f = vec3f(0.297,0.397,0.541)*(0.47+0.531*grit+0.49*iceFog)+beam*light*0.771;
    var twinkle: f32 = smoothstep(0.871,0.973,grit)*(0.017+0.539*edge+0.137*sat(n.y));
    var bright: vec3f = light*(glint*1.417+0.911*rime+twinkle)*sunlit*(0.17+sq(grit));
    var foot: f32 = p.y-floorAt(p.xz);
    var footFrost: f32 = 1.0-smoothstep(0.017,0.097+0.119*iceFog,foot-0.039*(grit-0.5));
    var occlusion: f32 = smoothstep(0.0,0.197,foot);
    if (i>=140 && p.y<0.63) { occlusion *= 0.61+0.39*shelter(p); }
    var plate: vec3f = (mix(ice,snow,sat(max(cover,rime)))+bright)*(0.319+0.681*occlusion)*(0.793+0.419*sunlit);
    return mix(plate,snow*(0.31+0.111*sunlit),footFrost);
}

fn caveMist(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32, offset: f32) -> vec3f {
    var zFar: f32 = eye.z+depth*ray.z;
    var dir: vec2f = ray.xy/max(0.13,ray.z);
    var eddy: vec2f = vec2f(cos(t),sin(t));
    var nearAir: f32 = 1.0-exp(-min(depth,27.0)*0.0111*(0.21+uniforms.veil));
    var color: vec3f = mix(col,vec3f(0.309,0.417,0.53),nearAir*nearAir);
    if (zFar<=3.0 || dir.y>0.37) { return color; }
    var glare: f32 = length(ray-sun());
    var fan: f32 = bell((dir.x-0.69-dir.y*0.371)*4.39);
    var gold: vec3f = vec3f(1.81,1.017,0.421);
    var diffuse: vec3f = vec3f(0.517,0.591,0.697);
    var warm: f32 = exp(-4.37*glare);
    var scatter: vec3f = vec3f(0.0);
    var passThrough: f32 = 1.0;
    for (var k: i32 = 1; k < 8; k++) {
        var f: f32 = f32(k)+0.137*offset;
        var z: f32 = 3.091+1.831*f+0.743*f*f;
        if (z>=zFar) { break; }
        var p: vec3f = vec3f(eye.xy+(z-eye.z)*dir,z);
        var lift: f32 = p.y-0.043*z-0.277*sin(0.417*p.x+0.23*z);
        var under: f32 = 1.0/(1.017+0.077*z);
        var density: f32 = bell(1.83*lift*under);
        if (abs(lift*under)>2.617) { continue; }
        var uv: vec2f = vec2f(p.x*0.671,p.y*3.11-p.x*0.937)*under+vec2f(floor(f)*11.47);
        var curl: f32 = noise2(uv*1.731+eddy*uniforms.drift);
        var cloud: f32 = noise2(uv*4.131+vec2f(0.41*curl)+0.517*eddy.yx);
        var ash: f32 = smoothstep(0.157,0.917,0.671*curl+0.471*cloud);
        var light: f32 = transmission(p);
        var weight: f32 = smoothstep(3.91,17.1,z)*smoothstep(0.0,4.17,zFar-z);
        var bank: f32 = density*(0.11+ash)*0.163;
        var beam: f32 = bell(0.93*lift*under)*light*fan*0.059;
        var alpha: f32 = (0.079+1.631*uniforms.veil)*weight*(bank+beam);
        var radiance: vec3f = diffuse*(0.419+0.411*light)+gold*warm*(light+0.117)*(0.931+1.471*ash);
        scatter += passThrough*radiance*alpha;
        passThrough *= 1.0-alpha;
    }
    return color*passThrough+scatter;
}

// Integrate the uniforms.drift along the ray. Wind carries the snow in low
// ribbons over the surface, with a warmer fringe toward the sun.
fn mist(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32, offset: f32) -> vec3f {
    var movement: f32 = snowView();
    if (movement<=0.0) { return caveMist(eye,ray,col,depth,t,offset); }
    var glare: f32 = length(ray-sun());
    var warm: f32 = exp(-4.37*glare);
    var fan: f32 = bell(dot(ray,normalize(vec3f(1.0,-0.371,-0.69)))*5.37)*smoothstep(0.0,0.7,dot(ray,sun()));
    var eddy: vec2f = vec2f(cos(t),sin(t));
    var gold: vec3f = vec3f(1.81,1.017,0.421);
    var diffuse: vec3f = vec3f(0.517,0.591,0.697);
    var bound: f32 = min(depth,63.0);
    var air: f32 = 1.0-exp(-min(depth,27.0)*0.0111*(0.21+uniforms.veil));
    var color: vec3f = mix(col,vec3f(0.309,0.417,0.53),air*air);
    var glow: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    for (var k: i32 = 0; k < 18; k++) {
        var f: f32 = (f32(k)+0.37+0.26*offset)/18.0;
        var d: f32 = bound*f*f;
        var p: vec3f = eye+ray*d;
        var ridge: f32 = length(p.xz);
        var lift: f32 = p.y-0.019*ridge-0.277*sin(0.417*p.x+0.23*p.z);
        var under: f32 = 1.0/(1.017+0.057*ridge);
        if (abs(lift*under)>3.33) { continue; }
        var q: vec2f = vec2f(0.671*p.x+0.37*p.z,3.11*p.y-0.937*p.x+0.57*p.z)*under;
        var curl: f32 = noise2(q*1.731+eddy*uniforms.drift);
        var cloud: f32 = noise2(q*4.131+vec2f(0.41*curl)+0.517*eddy.yx);
        var ash: f32 = smoothstep(0.157,0.917,0.671*curl+0.471*cloud);
        var light: f32 = transmission(p);
        var bank: f32 = bell(1.83*lift*under)*(0.11+ash)*0.043;
        var beam: f32 = bell(0.93*lift*under)*light*fan*0.017;
        var weight: f32 = (0.17+0.83*smoothstep(3.91,17.1,ridge))*smoothstep(0.0,2.17,depth-d);
        var alpha: f32 = 1.0-exp(-(0.079+1.631*uniforms.veil)*weight*(bank+beam)*bound*f/9.0);
        var radiance: vec3f = diffuse*(0.419+0.411*light)+gold*warm*(light+0.117)*(0.931+1.471*ash);
        glow += through*radiance*alpha;
        through *= 1.0-alpha;
    }
    var moved: vec3f = color*through+glow;
    if (movement>=1.0) { return moved; }
    return mix(caveMist(eye,ray,col,depth,t,offset),moved,movement);
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var hit: vec3f = trace(eye,ray,180.0);
    var landT: f32 = terrain(eye,ray,hit.x);
    var depth: f32 = min(hit.x,landT);
    depth = glazeHit(eye,ray,depth);
    var p: vec3f = eye+ray*depth;
    var color: vec3f = vec3f(0.0);
    if (depth < min(hit.x,landT)) {
        color = glaze(p,ray);
    } else if (landT < hit.x) {
        color = ground(p,ray,t,transmission(p));
    } else if (hit.y >= 0.0) {
        color = objectLight(p,ray,hit,t,transmission(p));
    } else {
        color = horizon(eye,ray,t);
    }
    if (snowView()>0.0 && depth>36.0 && depth<180.0) {
        color = mix(color,horizon(eye,ray,t),smoothstep(36.0,74.0,depth)*snowView());
    }
    var dither: f32 = hashCell(vec2i(floor(uv*uniforms.resolution)));
    return vec4f(mist(eye,ray,color,depth,t,dither),depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
