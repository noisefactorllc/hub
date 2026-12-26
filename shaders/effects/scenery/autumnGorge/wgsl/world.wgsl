// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    rapids: f32,
    maple: f32,
    mist: f32,
    sunbeams: f32,
    leaves: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var branchTex: texture_2d<f32>;
@group(0) @binding(2) var listTex: texture_2d<f32>;
@group(0) @binding(3) var standTex: texture_2d<f32>;
@group(0) @binding(4) var sectionTex: texture_2d<f32>;
@group(0) @binding(5) var faceTex: texture_2d<f32>;
@group(0) @binding(6) var wallTex: texture_2d<f32>;
@group(0) @binding(7) var bedTex: texture_2d<f32>;
@group(0) @binding(8) var flowTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 36.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}
fn gorgeX(z: f32) -> f32 {
    var a: f32 = z*TAU/PERIOD_Z;
    return 0.71*sin(a)-0.36*cos(2.0*a+0.35)+0.13*cos(4.0*a);
}

@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;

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

fn boat() -> vec3f {
    var z: f32 = fract(uniforms.travel)*PERIOD_Z;
    var t: f32 = TAU*fract(uniforms.time);
    return vec3f(gorgeX(z)+1.15*(sat(uniforms.drift)-0.5)+0.091*sin(t),1.08+0.045*cos(2.0*t),z);
}

fn gorgeAxes() -> mat3x3f {
    var eye: vec3f = boat();
    var aim: vec3f = vec3f(gorgeX(eye.z+13.5),1.43,eye.z+13.5);
    var front: vec3f = normalize(aim-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),front));
    return mat3x3f(right,cross(front,right),front);
}

fn gorgeEye() -> vec3f {
    var eye: vec3f = boat();
    if (rigChanged()) {
        let axes = gorgeAxes();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.12);
    }
    return eye;
}

fn gorgeFrame() -> mat3x3f {
    let a = gorgeAxes();
    return mat3x3f(rigDirection(a[0],a[0],a[1],a[2]),rigDirection(a[1],a[0],a[1],a[2]),rigDirection(a[2],a[0],a[1],a[2]));
}

// The four corners of a cell at once: x and y are the two columns and the two rows.
fn keyX(x: vec2f) -> vec2i { return vec2i(floor(x*71.0+vec2f(4.0))); }
fn keyY(y: vec2f) -> vec2i { return vec2i(floor(y*83.0+vec2f(3.0))); }
fn hashCorners(x: vec2i, y: vec2i) -> vec4f {
    var h: vec4u = (vec4u(x.xyxy)*1597334677u) ^ (vec4u(y.xxyy)*3812015801u);
    h = (h^(h>>vec4u(16u)))*2246822519u;
    h = (h^(h>>vec4u(13u)))*3266489917u;
    return vec4f(h^(h>>vec4u(16u)))*2.32830643654e-10;
}
fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    var h: vec4f = hashCorners(keyX(vec2f(i.x,i.x+1.0)),keyY(vec2f(y0,y1)));
    return mix(mix(h.x,h.y,u.x),mix(h.z,h.w,u.x),u.y);
}

fn readBed(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(clamp(p.x*32.0+223.5,0.0,446.999),clamp(wrapMod(p.y/0.045-0.5,800.0),0.0,799.9999));
    var i: vec2i = vec2i(q);
    var j: vec2i = vec2i(i.x,(i.y+1)%800);
    var f: vec2f = fract(q);
    return mix(mix(textureLoad(bedTex,i,0),textureLoad(bedTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(bedTex,j,0),textureLoad(bedTex,j+vec2i(1,0),0),f.x),f.y);
}

fn readFlow(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(clamp(p.x*32.0+223.5,0.0,446.999),clamp(wrapMod(p.y/0.045-0.5,800.0),0.0,799.9999));
    var i: vec2i = vec2i(q);
    var j: vec2i = vec2i(i.x,(i.y+1)%800);
    var f: vec2f = fract(q);
    return mix(mix(textureLoad(flowTex,i,0),textureLoad(flowTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(flowTex,j,0),textureLoad(flowTex,j+vec2i(1,0),0),f.x),f.y);
}

fn shell(p: vec2f) -> vec2f {
    return vec2f(readBed(p).x,readFlow(p).x);
}

fn readWall(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(clamp(p.x/0.0375+223.5,0.0,446.999),clamp(wrapMod(p.y/0.045-0.5,800.0),0.0,799.9999));
    var i: vec2i = vec2i(q);
    var j: vec2i = vec2i(i.x,(i.y+1)%800);
    var f: vec2f = fract(q);
    return mix(mix(textureLoad(wallTex,i,0),textureLoad(wallTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(wallTex,j,0),textureLoad(wallTex,j+vec2i(1,0),0),f.x),f.y);
}

fn wallSpace(p: vec3f) -> vec2f {
    return vec2f(max(0.02,p.y)*(2.0*step(gorgeX(p.z),p.x)-1.0),p.z);
}
fn cliffGap(p: vec3f) -> f32 {
    var q: vec2f = wallSpace(p);
    return (readWall(q).x-p.x)*sign(q.x);
}
fn patchHeight(h: vec4f, q: vec2f) -> f32 {
    var f: vec2f = fract(q);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
fn shoulder(p: vec2f) -> f32 {
    return 7.31+0.36*sin(0.83*p.x+TAU*p.y/9.0)+0.19*sin(1.73*p.x-TAU*p.y/4.5);
}

fn clearances(p: vec3f) -> vec2f {
    var v: f32 = clamp(wrapMod(p.z/0.045-0.5,800.0),0.0,799.9999);
    var xz: vec2f = vec2f(clamp(p.x*32.0+223.5,0.0,446.999),v);
    var floorY: f32 = patchHeight(textureLoad(sectionTex,vec2i(xz),0),xz);
    var s: f32 = 2.0*step(0.0,p.x)-1.0;
    var yz: vec2f = vec2f(clamp(s*max(0.02,p.y)/0.0375+223.5,0.0,446.999),v);
    var x: f32 = patchHeight(textureLoad(faceTex,vec2i(yz),0),yz);
    var side: f32 = (x-p.x)*s;
    if (rigChanged() && p.y>6.7) {
        side = max(side,p.y-shoulder(p.xz));
    }
    return vec2f(p.y-floorY,side);
}

fn traceBanks(eye: vec3f, ray: vec3f, limit: f32) -> vec2f {
    var t: f32 = 0.08;
    var last: f32 = 0.0;
    var entry: f32 = 0.0;
    if (rigChanged()) {
        if (eye.y>8.0) {
            if (ray.y>=-0.0001) { return vec2f(limit,0.0); }
            entry = (8.0-eye.y)/ray.y;
        }
        last = entry;
        t = entry+0.08;
    }
    for (var i: i32 = 0; i<211; i++) {
        if (t>=limit) { break; }
        var p: vec3f = eye+t*ray;
        if (p.y>8.26 || (!rigChanged() && abs(p.x)>6.96)) { break; }
        var gap: vec2f = clearances(p);
        if (min(gap.x,gap.y)<0.0) {
            var a: f32 = last;
            var b: f32 = t;
            for (var j: i32 = select(0,1,uniforms.resolution.x<0.0); j<6; j++) {
                var mid: f32 = 0.5*(a+b);
                var g: vec2f = clearances(eye+mid*ray);
                if (min(g.x,g.y)<0.0) { b = mid; gap = g; } else { a = mid; }
            }
            if (gap.y<gap.x) { return vec2f(b,5.0); }
            var height: vec2f = shell(eye.xz+b*ray.xz);
            return vec2f(b,1.0+step(height.x,height.y));
        }
        last = t;
        var stepY: f32 = gap.x*0.39;
        var stepX: f32 = gap.y*0.269;
        // Increase the minimum stride only on grazing rays that have
        // already spent the near part of the march along the river.
        var reach: f32 = max(0.0,f32(i)-89.0);
        var stride: f32 = 0.013+0.0034*(t-entry)+0.000039*reach*reach;
        t += max(stride,min(stepX,stepY));
    }
    return vec2f(limit,0.0);
}

// Two layers of mappedNoise(), 113 columns apart, with one look at their rows.
fn mineralAt(p: vec3f, cycles: f32) -> f32 {
    var v: vec3f = p*(cycles*64.0/PERIOD_Z);
    var y: f32 = floor(v.y);
    var f: f32 = fract(v.y);
    var x: f32 = v.x+113.0*y;
    var q: vec2f = vec2f(x,x+113.0);
    var i: vec2f = floor(q);
    var u: vec2f = fract(q);
    u = u*u*(vec2f(3.0)-2.0*u);
    var w: f32 = fract(v.z);
    w = w*w*(3.0-2.0*w);
    var rows: vec2f = vec2f(wrapMod(floor(v.z),cycles*64.0),wrapMod(floor(v.z)+1.0,cycles*64.0));
    var a: vec4f = hashCorners(keyX(vec2f(i.x,i.x+1.0)),keyY(rows));
    var b: vec4f = hashCorners(keyX(vec2f(i.y,i.y+1.0)),keyY(rows));
    return mix(mix(mix(a.x,a.y,u.x),mix(a.z,a.w,u.x),w),mix(mix(b.x,b.y,u.y),mix(b.z,b.w,u.y),w),f*f*(3.0-2.0*f));
}

fn mapleHit(eye: vec3f, d: vec3f, top: vec3f, limit: f32) -> vec4f {
    var scale: vec3f = vec3f(1.0,2.31,1.0);
    if (top.y<2.64) { scale.y = 1.71; }
    var u: vec3f = d*scale;
    var v: vec3f = (eye-top)*scale;
    var A: f32 = dot(u,u);
    var B: f32 = dot(v,u);
    var C: f32 = dot(v,v)-0.425;
    var disc: f32 = B*B-A*C;
    if (disc<=0.0) { return vec4f(0.0,0.0,0.0,limit); }
    var nearT: f32 = (-B-sqrt(disc))/A;
    if (nearT>limit) { return vec4f(0.0,0.0,0.0,limit); }
    var farT: f32 = (-B+sqrt(disc))/A;
    var wind: f32 = 0.27*sin(0.8*top.x+fract(uniforms.time)*TAU+top.z*TAU/6.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<3; i++) {
        var dist: f32 = mix(nearT,farT,0.13+0.32*f32(i));
        if (dist>limit) { break; }
        if (dist<0.03) { continue; }
        var p: vec3f = eye+d*dist;
        var rel: vec3f = v+u*dist;
        var span: f32 = dot(rel,rel);
        var q: vec2f = vec2f(3.74*p.x-4.62*p.y,p.z*3.0+4.62*p.y);
        var a: f32 = 0.0;
        var b: f32 = 0.0;
        for (var m: i32 = select(0,1,uniforms.resolution.x<0.0); m<2; m++) {
            var mp: vec2f = q;
            var period: f32 = 108.0;
            if (m==1) { mp = vec2f(8.71*p.x+wind,9.0*p.z+6.71*p.y+a); period = 324.0; }
            var value: f32 = mappedNoise(mp,period);
            if (m==0) { a = value; } else { b = value; }
        }
        var leaf: f32 = mineralAt(p+vec3f(0.071*wind,0.012*b,0.0),15.0);
        var density: f32 = a*0.32+b*0.17+leaf*0.51;
        if (density<0.488+0.49*span-0.01*uniforms.maple) { continue; }
        // A vector of length above two carries leaf radiance parameters.
        return vec4f(2.0+leaf,b,rel.y+0.4*a,dist);
    }
    return vec4f(0.0,0.0,0.0,limit);
}

// Intersect a tapered circular frustum and close each end with a sphere.
// Keep the normal in world coordinates for grazing and wet-bark highlights.
fn limbHit(eye: vec3f, ray: vec3f, a: vec4f, b: vec4f, clipDepth: f32, limit: f32) -> vec4f {
    var axis: vec3f = b.xyz-a.xyz;
    var len: f32 = max(0.001,length(axis));
    axis /= len;
    var q: vec3f = eye-a.xyz;
    var w: f32 = dot(axis,ray);
    var s: f32 = dot(axis,q);
    var slope: f32 = (b.w-a.w)/len;
    var delta: vec3f = q-axis*s;
    var v: vec3f = ray-axis*w;
    var r: f32 = a.w+s*slope;
    var k: f32 = w*slope;
    var A: f32 = dot(v,v)-k*k;
    var B: f32 = dot(v,delta)-k*r;
    var C: f32 = dot(delta,delta)-r*r;
    var disc: f32 = B*B-A*C;
    var d: f32 = limit;
    var normal: vec3f = vec3f(0.0);
    if (disc>0.0 && abs(A)>1e-7) {
        var t: f32 = (-B-sqrt(disc))/A;
        var h: f32 = s+t*w;
        if (h>=0.0 && h<=len && t>clipDepth && t<d) {
            d = t;
            normal = (delta+t*v)-axis*(slope*(r+k*t));
        }
    }
    var nearT: f32 = -dot(q,ray);
    var da: vec3f = q+ray*nearT;
    var da2: f32 = a.w*a.w-dot(da,da);
    if (da2>0.0) {
        var t: f32 = nearT-sqrt(da2);
        if (t>clipDepth && t<d) { d = t; normal = q+t*ray; }
    }
    var db: vec3f = da-axis*len+ray*(w*len);
    var db2: f32 = b.w*b.w-dot(db,db);
    if (db2>0.0) {
        var t: f32 = nearT+w*len-sqrt(db2);
        if (t>clipDepth && t<d) { d = t; normal = q-axis*len+t*ray; }
    }
    return vec4f(normal,d);
}

fn trees(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    var clipDepth: f32 = 0.025;
    var uv: vec2f = ray.xy/max(ray.z,0.001)*vec2f(0.3125,0.45)+vec2f(0.5);
    if (rigChanged()) {
        var localDir: vec3f = transpose(gorgeFrame())*ray;
        uv = localDir.xy/max(localDir.z,0.001)*vec2f(0.3125,0.45)+vec2f(0.5);
    }
    var tile: vec2i = vec2i(clamp(uv,vec2f(0.0),vec2f(0.99999))*vec2f(72.0,48.0));
    var closest: vec4f = vec4f(0.0,0.0,0.0,limit);
    var jump: vec4f = textureLoad(standTex,tile,0);
    for (var block: i32 = select(0,1,uniforms.resolution.x<0.0); block<2; block++) {
        var activeSet: u32 = u32(jump[block]);
        for (var j: i32 = 0; j<14; j++) {
            if (activeSet==0u) { break; }
            var lowest: u32 = activeSet & (~activeSet+1u);
            var col: i32 = i32(bitcast<u32>(f32(lowest)) >> 23u)-127;
            activeSet = activeSet & (activeSet-1u);
            var groupId: i32 = block*14+col;
            // Include the two rear stands, cell phase and full branch reach.
            if (!rigChanged() && f32(groupId/2)*3.0-13.4>closest.w*ray.z) { return closest; }
            var bits: vec4f = textureLoad(listTex,tile+vec2i(groupId*72,0),0);
            var left: u32 = u32(bits.x) | (u32(bits.y)<<16u);
            var right: u32 = u32(bits.z) | (u32(bits.w)<<16u);
            for (var i: i32 = 0; i<64; i++) {
                var mask: u32 = left;
                var offset: i32 = 0;
                if (left==0u) { mask = right; offset = 32; }
                if (mask==0u) { break; }
                var lowBit: u32 = mask & (~mask+1u);
                var index: i32 = i32(bitcast<u32>(f32(lowBit)) >> 23u)-127;
                if (offset==0) { left = left & (left-1u); }
                else { right = right & (right-1u); }
                var id: i32 = groupId*64+offset+index;
                var a: vec4f = textureLoad(branchTex,vec2i(id,0),0);
                var b: vec4f = textureLoad(branchTex,vec2i(id,1),0);
                if (id%64>=32 || id%64==3) {
                    var leaf: vec4f = mapleHit(eye,ray,b.xyz,closest.w);
                    if (leaf.w<closest.w) { closest = leaf; }
                }
                var hit: vec4f = limbHit(eye,ray,a,b,clipDepth,closest.w);
                if (hit.w<closest.w) { closest = hit; }
            }
        }
    }
    return closest;
}

fn boxDistance(p: vec3f, b: vec3f) -> f32 {
    var q: vec3f = abs(p)-b;
    return length(max(q,vec3f(0.0)))+min(max(q.x,max(q.y,q.z)),0.0);
}

// The abutments spread toward the riverbed. Each stone sits on a
// wavy bed joint, with recessed mortar and a staggered vertical joint.
fn pierJoint(p: vec3f) -> vec2f {
    var run: f32 = p.x+p.z;
    var lift: f32 = p.y+0.016*sin(5.27*run+0.38*p.y)+0.012*cos(7.71*p.y-3.9*run);
    var row: f32 = floor(lift*3.45);
    return vec2f(run*1.85+0.43*row+0.083*sin(7.13*p.y+1.14*run)+0.19*cos(4.27*row),lift*3.45);
}

fn pierStone(p: vec3f) -> f32 {
    var apron: f32 = 1.0-smoothstep(0.03,1.83,p.y);
    var d: vec3f = vec3f(abs(p.x)-3.44,p.y-0.86,p.z);
    var stone: f32 = boxDistance(d,vec3f(0.401+0.124*apron,1.009,0.671+0.042*apron))-0.081;
    if (stone>0.08) { return stone; }
    var joint: vec2f = vec2f(0.5)-abs(fract(pierJoint(p))-vec2f(0.5));
    var bed: f32 = max(0.0,0.026-joint.y*0.29);
    var head: f32 = max(0.0,0.017-joint.x*0.54);
    var notch: f32 = min(head,joint.y*0.24);
    var chip: f32 = 0.0026*sin(33.0*d.x+27.0*d.z-41.0*d.y);
    return stone+0.65*max(bed,notch)+chip;
}

fn bridge(p: vec3f) -> vec2f {
    var x: f32 = abs(p.x);
    var z: f32 = abs(p.z)-0.574;
    var y: f32 = p.y-2.86+0.071*x*x;
    var plank: f32 = boxDistance(vec3f(x,y,p.z),vec3f(4.27,0.103,0.652));
    var rib: f32 = boxDistance(vec3f(x,y+0.16,z),vec3f(4.14,0.117,0.060));
    var rail: f32 = boxDistance(vec3f(x,y-0.68,z),vec3f(4.16,0.039,0.056));
    var trim: f32 = boxDistance(vec3f(x,abs(y-0.381)-0.106,z),vec3f(4.16,0.021,0.038));
    var pitch: f32 = abs(fract(x*2.0+0.5)-0.5)*0.5;
    var post: f32 = boxDistance(vec3f(pitch,y-0.41,z),vec3f(0.028,0.32,0.039));
    var large: f32 = abs(fract(x*0.5+0.5)-0.5)*2.0;
    var newel: f32 = boxDistance(vec3f(large,y-0.456,z),vec3f(0.058,0.436,0.057));
    var cap: f32 = length(vec3f(large,(y-0.952)*0.72,z))-0.071;
    var railings: f32 = max(min(min(rail,trim),min(post,newel)),x-4.14);
    var stone: f32 = pierStone(p);
    var wood: f32 = min(min(plank,rib),railings);
    var metal: f32 = min(stone,max(x-4.11,cap));
    if (metal<wood) { return vec2f(metal,4.0); }
    return vec2f(wood,3.0);
}
fn localBridge(p: vec3f) -> vec3f {
    return vec3f(p.x-gorgeX(14.0),p.y,wrapMod(p.z+4.0,36.0)-18.0);
}

fn findBridge(eye: vec3f, ray: vec3f, limit: f32) -> vec2f {
    // Intersect the nearest repeated crossing in either direction.
    // A sightline along the deck stays in the same slab.
    var front: f32 = 14.0+36.0*ceil((eye.z-14.82)/36.0);
    if (ray.z<0.0) { front = 14.0+36.0*floor((eye.z-13.18)/36.0); }
    var t: f32 = 0.0;
    var end: f32 = limit;
    if (abs(ray.z)>0.000001) {
        var lo: f32 = (front-eye.z-0.83)/ray.z;
        var hi: f32 = (front-eye.z+0.83)/ray.z;
        t = max(0.0,min(lo,hi));
        end = min(limit,max(lo,hi));
    } else if (abs(eye.z-front)>0.83) { return vec2f(limit,0.0); }
    if (t>=end || min((eye+ray*t).y,(eye+ray*end).y)>4.12) { return vec2f(limit,0.0); }
    var prevT: f32 = t;
    for (var k: i32 = 0; k<100; k++) {
        if (t>=end) { break; }
        var h: vec2f = bridge(localBridge(eye+t*ray));
        if (h.x<0.0012+0.00034*t) {
            if (h.x<0.0) {
                for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<5; i++) {
                    var mid: f32 = 0.5*(prevT+t);
                    var sampleHit: vec2f = bridge(localBridge(eye+mid*ray));
                    if (sampleHit.x>0.0) { prevT = mid; }
                    else { t = mid; h = sampleHit; }
                }
            }
            return vec2f(t,h.y);
        }
        prevT = t;
        var bound: f32 = 0.814;
        if (h.y>3.5 && h.x<0.11) { bound = 0.628; }
        t += max(0.016,bound*h.x);
    }
    return vec2f(limit,0.0);
}

fn bridgeLight(p: vec3f, ray: vec3f, id: f32) -> vec3f {
    var u: vec3f = localBridge(p);
    var y: f32 = u.y - 2.86 + 0.071 * u.x * u.x;
    var g: f32 = mappedNoise(vec2f(2.7 * u.x + 5.0 * u.z, y * 66.0), 128.0);
    var e: vec2f = vec2f(0.004, 0.0);
    // The bridge distance at the hit and along each axis, by one call.
    var h: f32 = 0.0;
    var grad: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<4; i++) {
        var at: vec3f = u;
        if (i==1) { at = u + e.xyy; }
        if (i==2) { at = u + e.yxy; }
        if (i==3) { at = u + e.yyx; }
        var d: f32 = bridge(at).x;
        if (i==0) { h = d; }
        if (i==1) { grad.x = d; }
        if (i==2) { grad.y = d; }
        if (i==3) { grad.z = d; }
    }
    var normal: vec3f = normalize(grad - vec3f(h) + vec3f(0.000001));
    var shine: f32 = pow(sat(dot(reflect(ray, normal), normalize(vec3f(0.56, 0.6, 0.92)))), 24.0);
    var rim: f32 = pow(1.0 - sat(-dot(ray, normal)), 3.0);
    var amount: f32 = 0.35 + 0.92 * sat(normal.y) + 0.22 * g + 0.30 * mineralAt(p, 21.0);
    if (id > 3.5 && y < 0.82) {

        var block: vec2f = pierJoint(u);
        var rowId: f32 = floor(block.y);
        var jx: f32 = min(fract(block.x), 1.0 - fract(block.x));
        var jy: f32 = min(fract(block.y), 1.0 - fract(block.y));
        var seam: f32 = smoothstep(0.015, 0.092, min(jx, jy));
        // Pier grain, weathering and moss, by one call.
        var chip: f32 = 0.0;
        var weather: f32 = 0.0;
        var mossNoise: f32 = 0.0;
        for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<3; i++) {
            var mp: vec2f = block * 5.8;
            var period: f32 = 64.0;
            if (i==1) { mp = block * 24.0; period = 128.0; }
            if (i==2) { mp = vec2f((u.x + u.z) * 3.6, u.y * 3.2); period = 48.0; }
            var value: f32 = mappedNoise(mp, period);
            if (i==0) { chip = value; }
            if (i==1) { weather = value; }
            if (i==2) { mossNoise = value; }
        }
        var stoneVar: f32 = 0.38 * hash21(vec2i(floor((vec2f(floor(block.x), rowId))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))) + 0.30 * chip + 0.32 * weather;
        var rockCol: vec3f = mix(vec3f(0.018, 0.017, 0.016), vec3f(0.118, 0.106, 0.088), seam * stoneVar);
        var mossMask: f32 = sat((1.0 - smoothstep(0.25, 2.25, p.y)) * 0.72 + (1.0 - seam) * 0.55) * smoothstep(0.19, 0.65, 0.71*mossNoise+0.29*weather);
        var mossCol: vec3f = mix(vec3f(0.022, 0.044, 0.012), vec3f(0.068, 0.096, 0.022), weather);
        rockCol = mix(rockCol, mossCol, mossMask * 0.88);
        var wetBand: f32 = 1.0 - smoothstep(0.05, 0.68, p.y);
        rockCol *= (1.0 - 0.46 * wetBand);
        return rockCol * amount + vec3f(0.45, 0.38, 0.28) * wetBand * shine * 0.18;
    }
    var joints: f32 = abs(fract(4.41 * u.x) - 0.5);
    var varnish: vec3f = mix(vec3f(0.115, 0.010, 0.005), vec3f(0.32, 0.042, 0.014), g);
    varnish *= 0.28 + 0.72 * smoothstep(-0.21, 0.036, y);
    if (y < 0.108 && abs(u.z) < 0.61) { varnish *= 1.0 - 0.40 * smoothstep(0.42, 0.5, joints); }
    if (y > 0.699 || id > 3.5) { varnish = vec3f(0.045, 0.028, 0.018); }
    return varnish * amount + vec3f(0.96, 0.68, 0.34) * (0.11 * rim + 0.48 * shine);
}

// Wet cambium and flecks of lichen wrap around the lifted roots.
fn bark(p: vec3f, n: vec3f, d: vec3f, depth: f32, t: f32) -> vec3f {
    var x: f32 = p.x+0.21*p.y;
    var y: f32 = p.y;
    // Bark grain, fissures, lichen, scale and canopy shade, by one call.
    var r: f32 = 0.0;
    var fissure: f32 = 0.0;
    var lichen: f32 = 0.0;
    var scale: f32 = 0.0;
    var canopyShade: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<5; i++) {
        var mp: vec2f = vec2f(x*8.4-4.28*y,p.z*7.0+2.87*y);
        var period: f32 = 252.0;
        if (i==1) { mp = vec2f(x*24.3+9.6*y+0.65*r,p.z*24.0-9.35*y+1.46*r); period = 864.0; }
        if (i==2) { mp = vec2f(11.4*p.x+16.61*y,p.z*21.0-12.7*p.x); period = 756.0; }
        if (i==3) { mp = vec2f(57.8*p.x+41.4*y,p.z*53.0+28.0*y); period = 1908.0; }
        if (i==4) { mp = vec2f(p.x*1.9-0.61*y+0.14*cos(t),p.z*1.5-0.28*y); period = 54.0; }
        var value: f32 = mappedNoise(mp,period);
        if (i==0) { r = value; }
        if (i==1) { fissure = value; }
        if (i==2) { lichen = value; }
        if (i==3) { scale = value; }
        if (i==4) { canopyShade = value; }
    }
    var footprint: f32 = smoothstep(6.0,16.5,depth);
    scale = mix(scale,0.5,0.84*footprint);
    var groove: f32 = smoothstep(0.008,0.135,abs(fissure-0.60));
    var dry: f32 = smoothstep(0.13,0.74,y+0.36*r-0.12);
    var sun: f32 = smoothstep(0.32,0.72,canopyShade+0.25*(lichen-0.50));
    var light: vec3f = normalize(vec3f(0.35,0.56,0.63));
    var perturbed: vec3f = normalize(n+vec3f(fissure-0.42,scale-0.5,lichen-0.50)*(0.32+0.19*r));
    var lambert: f32 = sat(dot(perturbed,light));
    var rim: f32 = pow(1.0-sat(dot(-d,perturbed)),3.0);
    var moist: f32 = pow(sat(dot(reflect(d,perturbed),light)),18.0);
    var wood: vec3f = mix(vec3f(0.073,0.054,0.041),vec3f(0.209,0.150,0.106),0.41*scale+0.59*r);
    var shell: vec3f = mix(wood,vec3f(0.221,0.206,0.181),smoothstep(0.67,0.85,lichen+0.13*scale));
    var mottled: f32 = (0.62+0.73*scale)*(0.62+0.38*groove);
    var base: vec3f = shell*mottled*(0.18+0.82*dry);
    var indirect: vec3f = vec3f(0.124,0.136,0.148)*(0.55+0.45*perturbed.y);
    var key: vec3f = vec3f(1.06,0.87,0.68)*(0.11+1.11*sun*uniforms.sunbeams)*(lambert*0.75+0.74*rim);
    var sideFill: vec3f = vec3f(0.161,0.149,0.129)*sat(dot(perturbed,normalize(vec3f(gorgeX(p.z)-p.x,1.9,1.8))))*dry;
    var wet: vec3f = vec3f(0.84,0.72,0.61)*(sun+0.10)*(0.013*rim+moist*(0.116-0.097*dry));
    var caustic: f32 = sq(sat(0.65-0.5*cos(10.0*y+1.64*sin(4.0*p.x+t)+0.71*r)));
    var bounce: f32 = smoothstep(0.35,0.92,r+0.42*scale)*caustic;
    var waterFill: vec3f = vec3f(0.098,0.054,0.014)*bounce*sat(1.25-y)*sat(0.37-perturbed.y);
    var cavity: f32 = smoothstep(0.02,0.72,y)*0.49+0.51;
    return base*(indirect+key+sideFill)*cavity+wet+waterFill;
}
fn fallColor(p: vec3f, m: vec3f, d: vec3f) -> vec3f {
    var leaf: f32 = m.x - 2.0;
    var fleck: f32 = m.y;
    var vein: f32 = mineralAt(p, 24.0);
    var cluster: f32 = 0.0;
    var tone: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        var mp: vec2f = vec2f(p.x * 1.55 + 0.38 * p.y, p.z * 1.0);
        var period: f32 = 36.0;
        if (i==1) { mp = vec2f(0.62 * p.x, p.z * 0.5 + p.y * 0.64); period = 18.0; }
        var value: f32 = mappedNoise(mp, period);
        if (i==0) { cluster = value; } else { tone = value; }
    }
    var scarletMix: f32 = smoothstep(0.30, 0.72, 0.52 * tone + 0.30 * cluster + 0.18 * vein);
    var goldMix: f32 = smoothstep(0.56, 0.84, 0.60 * tone + 0.25 * vein + 0.15 * fleck);
    var deepCrimson: vec3f = vec3f(0.185, 0.018, 0.007);
    var brightScarlet: vec3f = vec3f(0.521, 0.083, 0.021);
    var flameGold: vec3f = vec3f(0.62, 0.255, 0.022);
    var base: vec3f = mix(deepCrimson, brightScarlet, scarletMix);
    base = mix(base, flameGold, goldMix * (0.55 + 0.45 * uniforms.warmth));
    base = mix(vec3f(0.038, 0.054, 0.010), base, smoothstep(0.37, 0.835, uniforms.maple * 0.56 + 0.64 * cluster));
    var sapling: f32 = smoothstep(1.45, 3.35, p.y);
    base = mix(vec3f(0.062, 0.088, 0.014) * cluster, base, 0.18 + 0.82 * sapling);
    var sun: f32 = pow(sat(dot(d, normalize(vec3f(0.24, 0.22, 0.96)))), 7.0);
    var glow: f32 = sat(0.38 + m.z * 0.54 + 0.42 * fleck + 0.56 * leaf - 0.72 * cluster);
    var rear: f32 = sat(1.42 - 0.22 * abs(p.x - gorgeX(p.z)));
    var light: f32 = (0.09 + 0.78 * glow * glow + 0.22 * vein) * (0.34 + 0.82 * rear);
    light *= (0.24 + 0.96 * vein) * (0.40 + 0.60 * leaf) * (0.81 + 1.84 * sun * uniforms.sunbeams);
    var trans: vec3f = mix(vec3f(0.95, 0.24, 0.035), vec3f(1.12, 0.56, 0.10), goldMix);
    return base * light + vec3f(0.014, 0.008, 0.005) + trans * smoothstep(0.66, 0.96, vein * 0.65 + glow * 0.35) * glow * rear * 0.78;
}

fn rockLight(p: vec3f, dir: vec3f, dist: f32, cliff: bool) -> vec3f {
    var lightDir: vec3f = normalize(vec3f(0.43,0.51,0.82));
    var epsilon: f32 = min(0.136,0.016+0.0021*dist);
    var edge: vec2f = vec2f(epsilon,0.0);
    // Bed height, slope, concavity and shadow lookahead, by one call.
    var layer: vec4f = vec4f(0.0);
    var bedRise: vec2f = vec2f(0.0);
    var bedConc: f32 = 0.0;
    var overBed: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<10; i++) {
        var at: vec2f = p.xz+lightDir.xz*0.39;
        if (i==1) { at = p.xz; }
        if (i==2) { at = p.xz-edge; }
        if (i==3) { at = p.xz+edge; }
        if (i==4) { at = p.xz-edge.yx; }
        if (i==5) { at = p.xz+edge.yx; }
        if (i==6) { at = p.xz+vec2f(0.085,0.0); }
        if (i==7) { at = p.xz-vec2f(0.085,0.0); }
        if (i==8) { at = p.xz+vec2f(0.0,0.085); }
        if (i==9) { at = p.xz-vec2f(0.0,0.085); }
        var sampleBed: vec4f = readBed(at);
        if (i==0) {
            overBed = sampleBed.x;
            if (cliff) { break; }
        }
        if (i==1) { layer = sampleBed; }
        if (i==2) { bedRise.x = sampleBed.x; }
        if (i==3) { bedRise.x -= sampleBed.x; }
        if (i==4) { bedRise.y = sampleBed.x; }
        if (i==5) { bedRise.y -= sampleBed.x; }
        if (i==6) { bedConc = sampleBed.x; }
        if (i>6) { bedConc += sampleBed.x; }
    }
    var n: vec3f = vec3f(0.0);
    var concavity: f32 = 0.0;
    var over: f32 = overBed-p.y-0.39*lightDir.y;
    if (!cliff) {
        n = normalize(vec3f(bedRise.x,2.0*epsilon,bedRise.y));
        concavity = 0.25*bedConc-p.y;
    } else {
        var u: vec2f = wallSpace(p);
        // Wall height and slope, by one call.
        var wallRise: vec2f = vec2f(0.0);
        for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<5; i++) {
            var at: vec2f = u;
            if (i==1) { at = u+edge; }
            if (i==2) { at = u-edge; }
            if (i==3) { at = u+edge.yx; }
            if (i==4) { at = u-edge.yx; }
            var sampleWall: vec4f = readWall(at);
            if (i==0) { layer = sampleWall; }
            if (i==1) { wallRise.x = sampleWall.x; }
            if (i==2) { wallRise.x -= sampleWall.x; }
            if (i==3) { wallRise.y = sampleWall.x; }
            if (i==4) { wallRise.y -= sampleWall.x; }
        }
        n = normalize(vec3f(-1.0,wallRise.x*sign(u.x)/(2.0*epsilon),
                          wallRise.y/(2.0*epsilon)))*sign(u.x);
        // Cliff concavity and shadow lookahead, by one call.
        var cliffSum: f32 = 0.0;
        var overCliff: f32 = 0.0;
        for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<5; i++) {
            var at: vec3f = p+vec3f(0.0,0.095,0.0);
            if (i==1) { at = p-vec3f(0.0,0.095,0.0); }
            if (i==2) { at = p+vec3f(0.0,0.0,0.095); }
            if (i==3) { at = p-vec3f(0.0,0.0,0.095); }
            if (i==4) { at = p+lightDir*0.39; }
            var g: f32 = cliffGap(at);
            if (i==0) { cliffSum = g; }
            else if (i<4) { cliffSum += g; }
            else { overCliff = g; }
        }
        concavity = -0.25*cliffSum;
        over = max(over,-overCliff);
    }
    var q: vec2f = vec2f(3.82*p.x+3.38*p.y,p.z*3.0-2.11*p.y);
    if (cliff) { q = vec2f(p.y*4.23+p.x*0.68,p.z*3.0+0.47*p.y); }
    // Rock mineral layers, by one call.
    var grain: f32 = 0.0;
    var salt: f32 = 0.0;
    var mica: f32 = 0.0;
    var dust: f32 = 0.0;
    var quartz: f32 = 0.0;
    var jointVal: f32 = 0.0;
    var grains: f32 = 0.0;
    var lichen: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<8; i++) {
        var at: vec3f = p;
        var cycles: f32 = 7.0;
        if (i==1) { cycles = 18.0; }
        if (i==2) { at = p+vec3f(1.32,0.0,0.0); cycles = 47.0; }
        if (i==3) { cycles = 76.0; }
        if (i==4) { cycles = 31.0; }
        if (i==5) { at = p*vec3f(1.1,1.83,1.0)+vec3f(0.047*grain); cycles = 3.0; }
        if (i==6) { at = p+vec3f(0.0,0.51,0.13); cycles = 36.0; }
        if (i==7) { cycles = 15.0; }
        var value: f32 = mineralAt(at,cycles);
        if (i==0) { grain = value; }
        if (i==1) { salt = value; }
        if (i==2) { mica = value; }
        if (i==3) { dust = value; }
        if (i==4) { quartz = value; }
        if (i==5) { jointVal = value; }
        if (i==6) { grains = value; }
        if (i==7) { lichen = value; }
    }
    var fissure: f32 = 0.0;
    var sunNoise: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        var mp: vec2f = q*vec2f(2.6,0.5)+vec2f(0.28*grain,0.0);
        var period: f32 = 54.0;
        if (i==1) { mp = vec2f(p.x*1.27-p.y*1.06,p.z*0.75-1.02*p.y); period = 27.0; }
        var value: f32 = mappedNoise(mp,period);
        if (i==0) { fissure = value; } else { sunNoise = value; }
    }
    // Fade unresolved grit into the mean albedo as the viewing footprint grows.
    var footprint: f32 = dist/(max(1.0,min(uniforms.resolution.x,uniforms.resolution.y))*max(0.22,abs(dot(dir,n))));
    dust = mix(dust,0.5,smoothstep(0.004,0.025,footprint));
    mica = mix(mica,0.5,smoothstep(0.008,0.027,footprint));
    quartz = mix(quartz,0.5,smoothstep(0.014,0.047,footprint));
    salt = mix(salt,0.5,smoothstep(0.022,0.063,footprint));
    var joint: f32 = abs(2.0*jointVal-1.0);
    var mineral: f32 = (0.48+0.70*grain+0.56*salt)*(0.39+0.74*mica+0.43*dust);
    var tone: f32 = (0.35+layer.y*0.42+0.36*quartz)*min(1.58,mineral);
    var crack: f32 = mix(0.28,1.0,smoothstep(0.015,0.12,joint));
    tone *= crack;
    var inclusion: f32 = smoothstep(0.72,0.93,0.85*mica+0.15*grain);
    var band: f32 = 1.0-smoothstep(0.01,0.10,abs(fissure-0.62));

    var moisture: f32 = 1.0-smoothstep(0.0,0.27+0.083*grain,p.y-readFlow(p.xz).x);
    var moss: f32 = smoothstep(0.36,0.68,0.59*layer.z+0.45*grain+0.33*n.y+0.26*quartz-0.38)*(1.0-moisture);
    var stone: vec3f = mix(vec3f(0.052,0.052,0.065),vec3f(0.23,0.214,0.179),layer.y);
    stone *= tone*(0.67+0.68*grain+0.65*inclusion+0.36*band);
    var pad: f32 = smoothstep(0.44,0.79,n.y)*smoothstep(0.47,0.74,0.45*grain+0.26*layer.z+0.39*salt);
    moss = max(0.72*moss,pad*(1.0-moisture));
    var velvet: vec3f = mix(vec3f(0.018,0.038,0.014),vec3f(0.201,0.249,0.029),smoothstep(0.30,0.80,0.61*grain+0.39*dust));
    stone = mix(stone,velvet*mineral,moss);
    var ao: f32 = smoothstep(0.0,0.09,layer.w)*0.68+0.32;
    ao *= 0.46+0.54*(1.0-smoothstep(-0.034,0.024,concavity));
    ao *= 0.44+0.56*(1.0-smoothstep(-0.13,0.15,over));
    var micro: vec3f = normalize(n+vec3f(salt-0.5,grain-0.5,mica-0.5)*(0.48-0.22*moisture));
    var lambert: f32 = sat(dot(micro,lightDir));

    var sun: f32 = smoothstep(0.35,0.81,sunNoise+salt*0.14);
    var fill: vec3f = vec3f(0.405,0.47,0.537)*(0.65+0.35*sat(micro.y));
    var col: vec3f = stone*(fill+vec3f(1.15,0.72,0.36)*lambert*(sun*1.58*uniforms.sunbeams+0.12))*ao;
    var rim: f32 = 0.02+0.73*pow(1.0-sat(dot(micro,-dir)),4.0);
    var sky: vec3f = vec3f(0.38,0.49,0.72)*smoothstep(-0.1,0.58,reflect(dir,micro).y);
    var glint: f32 = pow(sat(dot(reflect(dir,micro),lightDir)),33.0);
    var polish: f32 = pow(sat(dot(reflect(dir,micro),normalize(vec3f(0.17,0.35,0.93)))),57.0);
    col = mix(col*(1.0-0.64*moisture),sky,moisture*(0.036+rim));
    col += vec3f(1.03,0.79,0.43)*moisture*(0.09+0.91*sun)*polish*ao;
    var aggregate: f32 = 0.059+1.45*grains+0.49*lichen;
    col *= mix(aggregate,1.0,smoothstep(5.0,15.0,dist));
    // A narrow hollow along each stone catches fallen maple leaves.
    if (!cliff && dist<13.0 && n.y>0.48 && p.y>0.021) {
        var group: vec2f = vec2f(p.x*4.0,p.z*4.25);
        var cell: vec2f = floor(group);
        var key: vec2f = vec2f(cell.x,wrapMod(cell.y,153.0));
        var a: f32 = hash21(vec2i(floor((key)*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
        var offset: vec2f = vec2f(hash21(vec2i(floor((key+vec2f(21.73))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),hash21(vec2i(floor((key+vec2f(63.81))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))))-vec2f(0.5);
        var point: vec2f = fract(group)-vec2f(0.5)-0.413*offset;
        var phi: f32 = 6.28*a;
        var rot: vec2f = point*cos(phi)+vec2f(-point.y,point.x)*sin(phi);
        var blade: f32 = abs(atan2(abs(rot.x),rot.y+0.000001));
        var shape: f32 = 0.159+0.079*cos(8.0*blade)+0.033*cos(16.0*blade);
        var size: f32 = shape*(1.0-smoothstep(1.69,2.89,blade));
        var lamina: f32 = 1.0-smoothstep(size-0.043,size+0.038,length(rot));
        var gather: f32 = smoothstep(0.65,0.89,0.39*a+0.45*grain+0.29*moss+0.19*uniforms.leaves);
        var lit: f32 = (0.431+0.79*sun+0.417*lambert)*(0.8+0.25*sign(rot.x));
        var amber: vec3f = mix(vec3f(0.29,0.011,0.001),vec3f(0.59,0.181,0.011),a*a);
        col = mix(col,amber*lit*ao,lamina*gather*(1.0-smoothstep(6.0,13.0,dist))*smoothstep(0.021,0.17,p.y)*smoothstep(0.48,0.70,n.y)*uniforms.leaves);
    }
    return col+vec3f(1.2,0.81,0.41)*sun*(glint*(0.15+1.71*moisture)+rim*0.13)*ao;
}
fn water(p: vec3f, ray: vec3f, dist: f32) -> vec3f {
    var bed: vec4f = readBed(p.xz);
    var off: vec2f = vec2f(0.028 + 0.0014 * dist, 0.0);
    // Flow height and slope on both sides of each axis, by one call.
    var flow: vec4f = vec4f(0.0);
    var flowRise: vec2f = vec2f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<5; i++) {
        var at: vec2f = p.xz;
        if (i==1) { at = p.xz - off; }
        if (i==2) { at = p.xz + off; }
        if (i==3) { at = p.xz - off.yx; }
        if (i==4) { at = p.xz + off.yx; }
        var sampleFlow: vec4f = readFlow(at);
        if (i==0) { flow = sampleFlow; }
        if (i==1) { flowRise.x = sampleFlow.x; }
        if (i==2) { flowRise.x -= sampleFlow.x; }
        if (i==3) { flowRise.y = sampleFlow.x; }
        if (i==4) { flowRise.y -= sampleFlow.x; }
    }
    var n: vec3f = normalize(vec3f(flowRise.x, 2.0 * off.x, flowRise.y));
    var x: f32 = p.x - gorgeX(p.z);
    // Advect the foam with the surface. Long streamwise cells keep the
    // fine strands attached to their wakes as the boat heads upstream.
    var u: vec2f = vec2f(x, p.z + 18.0 * fract(uniforms.time));
    u.x += 0.013 * flow.w + 0.046 * flow.z + 0.024 * sin(12.0 * x + u.y * TAU / 3.0);
    var stamp: f32 = TAU*fract(uniforms.time);
    // Foam strands, bubbles, standing ripples and grit, by one call.
    var fold: f32 = 0.0;
    var streakA: f32 = 0.0;
    var streakB: f32 = 0.0;
    var bubble: f32 = 0.0;
    var driftWave: f32 = 0.0;
    var grit: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<5; i++) {
        var mp: vec2f = u * vec2f(11.0, 2.0);
        var period: f32 = 36.0;
        if (i==1) { mp = u * vec2f(23.0, 3.5) + vec2f(0.65 * streakA, 0.0); period = 63.0; }
        if (i==2) { mp = u * vec2f(37.0, 4.5) + vec2f(0.39 * streakB, 0.0); period = 81.0; }
        if (i==3) { mp = vec2f(9.4*fold+0.64*streakB,4.75*p.z+0.32*cos(stamp)); period = 171.0; }
        if (i==4) { mp = vec2f(67.0*fold+0.56*driftWave,(174.0/PERIOD_Z)*p.z+0.35*sin(stamp)); period = 174.0; }
        var value: f32 = mappedNoise(mp, period);
        if (i==0) { streakA = value; fold = x+0.019*flow.z+0.027*streakA; }
        if (i==1) { streakB = value; }
        if (i==2) { bubble = value; }
        if (i==3) { driftWave = value; }
        if (i==4) { grit = value; }
    }
    var footprint: f32 = smoothstep(1.8, 10.0, dist);
    bubble = mix(bubble, 0.5, 0.96 * footprint);
    n = normalize(n + vec3f(streakB - 0.5, 0.35 * (bubble - 0.5), streakA - 0.5) * (0.20 + 0.18 * flow.y));

    // Carry fine breaking curls over slower, oblique standing ripples.
    // The long axis of each curl follows the local channel bend.
    var cap0: f32 = TAU*(0.94*streakB+1.08*bubble+0.32*driftWave);
    var cap1: f32 = TAU*(1.19*driftWave+1.28*flow.w+0.79*bubble);
    var flank: f32 = 0.5-0.5*cos(cap1+sin(cap0));
    var micro: f32 = (sin(cap0)+0.61*sin(cap1+1.7*flank))*0.052;
    var small: f32 = (sin(cap1)+0.47*sin(cap0+cap1))*0.064;
    var freshet: f32 = (1.0-footprint)*(0.53+0.38*uniforms.rapids+0.81*flow.y);
    n = normalize(n+vec3f(micro,0.0,small)*freshet);
    var tick: f32 = (grit-0.5)*(1.0-footprint);
    n = normalize(n+vec3f(0.174,0.0,0.118)*tick);
    var dir: vec3f = reflect(ray, n);
    var sky: f32 = smoothstep(0.10, 0.52, dir.y - 0.48 * abs(dir.x) - 0.068 * abs(p.x));
    var mapleRefl: vec3f = mix(vec3f(0.042, 0.046, 0.032), vec3f(0.16, 0.081, 0.044), smoothstep(-0.10, 0.44, dir.y + 0.34 * dir.x + 0.36 * flow.w));
    var env: vec3f = mix(mapleRefl, vec3f(0.68, 0.78, 0.81), sky * 0.82);
    var fres: f32 = 0.045 + 0.54 * pow(1.0 - sat(-dot(n, ray)), 3.8);
    var shallow: f32 = smoothstep(-0.38, -0.02, bed.x);
    var body: vec3f = mix(vec3f(0.019, 0.089, 0.103), vec3f(0.043, 0.128, 0.115) * (0.45 + 0.55 * bed.y), shallow);
    var stone: f32 = smoothstep(0.17,0.91,bed.y+0.29*driftWave);
    body *= (0.54+0.63*stone+0.33*grit);
    var col: vec3f = mix(body, env, fres);
    var underBridge: f32 = abs(wrapMod(p.z+4.0,36.0)-18.0);
    var vault: f32 = smoothstep(0.62,1.26,underBridge);
    var coast: f32 = 1.0-smoothstep(1.9,3.7,abs(x)+0.33*streakA);
    col *= (0.48+0.52*coast)*(0.42+0.58*vault);
    var glint: f32 = pow(sat(dot(dir, normalize(vec3f(0.22, 0.34, 0.90)))), 92.0);
    col += vec3f(0.54, 0.46, 0.30) * glint * (0.38 + uniforms.sunbeams) * (0.17+0.83*vault);

    var rockWake: f32 = sat(flow.y * 0.95 + 0.20 * smoothstep(-0.08, 0.01, bed.x));
    var braid: f32 = sat(streakA * 0.44 + streakB * 0.38 + flow.z * 0.18);
    var crest: f32 = sat(flow.z * 0.35 + flow.w * 0.25 + streakB * 0.25 + bubble * 0.15);
    var laceWeb: f32 = smoothstep(0.38, 0.785, braid * 0.62 + rockWake * (0.46 + 0.26 * uniforms.rapids) - 0.14);
    var fineThreads: f32 = smoothstep(0.56, 0.88, streakB * 0.52 + bubble * 0.28 + rockWake * 0.38);
    var aerated: f32 = sat(laceWeb * (0.38 + 0.48 * crest) + fineThreads * 0.36 * rockWake);

    // Isolate folds along the ridges of turbulent water. Let deep water
    // show through between pearly crests instead of painting the bank white.
    var filament: f32 = 1.0-smoothstep(0.006,0.065+footprint*0.09,abs(0.37*streakB+0.35*flow.z+0.28*bubble-0.56));
    var cont: f32 = smoothstep(0.02,0.50,flow.y+flow.z*0.13);
    var tendril: f32 = (0.42+0.41*flank)*(1.0-footprint)*filament;
    var stream: f32 = (0.04+cont*0.37)*tendril+0.12*cont*streakB;
    aerated = sat(aerated*(0.74+0.32*bubble)+stream);
    var aquaChurn: vec3f = mix(vec3f(0.14, 0.28, 0.28), vec3f(0.68, 0.76, 0.78), sat(0.35 + 0.45 * braid + 0.20 * n.y));
    var foamCrest: vec3f = vec3f(0.88, 0.90, 0.89) * (0.72 + 0.28 * bubble);
    var foamCol: vec3f = mix(aquaChurn, foamCrest, smoothstep(0.38, 0.84, aerated * (0.68 + 0.42 * bubble)));
    var wash: f32 = (0.11+0.89*cont)*smoothstep(0.46,0.66,0.34*braid+0.31*streakB+0.35*grit);
    var glimmer: f32 = smoothstep(0.69,0.96,0.56*flank+0.44*bubble)*(1.0-footprint);
    col += vec3f(0.48,0.49,0.44)*glimmer*(0.14+0.58*glint)*coast;
    col *= 0.915+0.38*tick;
    var drop: f32 = smoothstep(0.015,0.167,flow.x)*smoothstep(0.03,0.31,flow.y);
    var spiral: f32 = smoothstep(0.25,0.81,0.28*streakB+0.39*flank+0.41*grit);
    var jets: f32 = drop*(0.61*spiral+0.29*filament);
    var streamers: f32 = cont*(1.0-smoothstep(0.005,0.096,abs(fold*0.035+streakB-0.49)));
    var foam: f32 = aerated*(0.31+0.20*tick+0.21*spiral)+0.27*wash+0.43*jets+0.25*streamers;
    return mix(col,foamCol,sat(foam)*(0.64+0.36*coast));
}

fn background(ray: vec3f) -> vec3f {
    var yUp: f32 = sat(ray.y);
    var skyLow: vec3f = vec3f(0.84, 0.78, 0.64);
    var skyHigh: vec3f = vec3f(0.64, 0.72, 0.78);
    var col: vec3f = mix(skyLow, skyHigh, smoothstep(0.08, 0.58, yUp));
    var glow: f32 = pow(sat(dot(ray, normalize(vec3f(0.18, 0.32, 0.93)))), 14.0);
    col += glow * vec3f(0.24, 0.16, 0.08) * (0.55 + 0.45 * uniforms.sunbeams);

    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i < 3; i++) {
        var idx: f32 = f32(i);
        var p: vec3f = gorgeEye() + (48.0 - 6.0 * idx) * ray;
        var along: f32 = p.x;
        if (rigChanged()) {
            // Beyond the original frame the hills follow the horizon.
            var turn: f32 = atan2(abs(ray.x), max(0.0000001,abs(ray.z)));
            if (turn > 0.85) {
                along += sign(ray.x) * (48.0 - 6.0 * idx) * length(ray.xz) * (0.7513 + 0.66 * (turn - 0.85) - sin(turn));
            }
        }
        var uv: vec2f = vec2f(along + 0.20 * p.y, p.y);
        var height: f32 = 12.2 - 3.29 * idx + 0.46 * abs(p.x);
        var large: f32 = mineralAt(p + vec3f(11.26 * idx), 1.0);
        var group: f32 = 0.0;
        var brush: f32 = 0.0;
        var fleck: f32 = 0.0;
        for (var m: i32 = select(0,1,uniforms.resolution.x<0.0); m<3; m++) {
            var mp: vec2f = uv * vec2f(0.38, 0.46) + vec2f(idx * 25.0);
            var period: f32 = 256.0;
            if (m==1) { mp = uv * vec2f(2.45, 2.40) + vec2f(3.7 * idx); }
            if (m==2) { mp = uv * 6.8 + vec2f(17.0 * idx); period = 128.0; }
            var value: f32 = mappedNoise(mp, period);
            if (m==0) { group = value; }
            if (m==1) { brush = value; }
            if (m==2) { fleck = value; }
        }
        var edge: f32 = height + 3.4 * group + 1.55 * large + 0.78 * brush + 0.38 * fleck;
        var cover: f32 = smoothstep(-0.22, 0.45, edge - p.y);
        var mistBase: vec3f = mix(vec3f(0.39, 0.353, 0.301), vec3f(0.055, 0.071, 0.102), idx * 0.46);
        var autumnWash: vec3f = mix(vec3f(0.12, 0.134, 0.093), vec3f(0.27, 0.118, 0.038), smoothstep(0.32, 0.78, group * 0.65 + brush * 0.35));
        var treesFar: vec3f = mistBase + autumnWash * (0.125 + 0.68 * sq(0.40 * brush + 0.40 * group + 0.20 * fleck));
        treesFar *= 0.583+0.36*group+0.47*brush+0.14*fleck;
        col = mix(col, treesFar, cover);
    }
    return min(col, vec3f(0.96, 0.93, 0.86));
}

fn airLight(eye: vec3f, ray: vec3f, depth: f32, col: vec3f, t: f32) -> vec3f {
    var horizon: f32 = smoothstep(17.0,25.5,depth);
    var low: f32 = 1.0-smoothstep(0.024,0.42,abs(ray.y));
    var haze: f32 = 1.0-exp(-max(0.0,depth-3.72)*(0.007+0.009*uniforms.mist));
    var sun: vec3f = normalize(vec3f(0.31,0.35,0.93));
    var glare: f32 = pow(sat(dot(ray,sun)),11.0);
    var fog: vec3f = vec3f(0.431,0.398,0.351)+vec3f(0.62,0.367,0.111)*glare;
    var color: vec3f = mix(col,fog,haze*haze);
    if (horizon>0.0) { color = mix(color,background(ray),horizon); }
    var beam: f32 = 0.0;
    var vapor: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<7; i++) {
        if (abs(ray.z)<0.00001) { break; }
        var z: f32 = (floor(eye.z/3.0)+sign(ray.z)*f32(i)+0.5)*3.0;
        var d: f32 = (z-eye.z)/ray.z;
        if (d<0.08 || d>=depth) { continue; }
        var p: vec3f = eye+ray*d;
        var fade: f32 = smoothstep(0.32,2.7,d)*smoothstep(0.0,1.96,depth-d)*(1.0-smoothstep(13.0,18.0,d));
        var q: vec2f = p.xz-p.y*sun.xz/sun.y;
        var a: f32 = 0.0;
        var b: f32 = 0.0;
        for (var m: i32 = select(0,1,uniforms.resolution.x<0.0); m<2; m++) {
            var mp: vec2f = q*vec2f(0.96,0.5);
            var period: f32 = 18.0;
            if (m==1) { mp = q*vec2f(5.7,3.0)+vec2f(0.17*sin(t),0.0); period = 108.0; }
            var value: f32 = mappedNoise(mp,period);
            if (m==0) { a = value; } else { b = value; }
        }
        beam += smoothstep(0.57,0.82,0.76*a+0.24*b)*fade;
        vapor += a*exp(-sq((p.y-0.42)*1.72))*fade;
    }
    color += vec3f(0.067,0.057,0.044)*uniforms.mist*low*vapor+vec3f(0.101,0.074,0.042)*beam*(0.16+glare)*uniforms.sunbeams;
    if (uniforms.leaves>0.0) {
        for (var j: i32 = select(4,5,uniforms.resolution.x<0.0); j>=0; j--) {
            if (abs(ray.z)<0.00001) { break; }
            var iz: f32 = floor(eye.z/3.0)+sign(ray.z)*f32(j);
            var z: f32 = (iz+0.34)*3.0;
            var d: f32 = (z-eye.z)/ray.z;
            if (d<0.9 || d>=depth || d>12.0) { continue; }
            var p: vec2f = (eye+d*ray).xy;
            var phase: f32 = t+wrapMod(iz,12.0)*1.276;
            var uv: vec2f = (p+vec2f(0.26*sin(phase),t*3.0/TAU+0.16*cos(phase)))*2.0;
            var c: vec2f = floor(uv);
            var cell: vec2f = vec2f(c.x+wrapMod(iz,12.0)*9.0,wrapMod(c.y,6.0));
            var a: f32 = hash21(vec2i(floor((cell)*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
            if (a<0.839) { continue; }
            var b: f32 = hash21(vec2i(floor((cell+vec2f(3.6,2.1))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
            var q: vec2f = fract(uv)-vec2f(0.16+0.68*b,0.21+0.57*hash21(vec2i(floor((cell+vec2f(7.2))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))));
            var r: f32 = phase+7.93*b;
            var blade: vec2f = vec2f(q.x*cos(r)-q.y*sin(r),q.y*cos(r)+q.x*sin(r));
            blade.x *= 1.12+1.94*sq(sin(r+t));
            var lobe: f32 = cos(5.0*atan2(blade.x,blade.y+0.000001));
            var opacity: f32 = 1.0-smoothstep(0.038,0.056+0.002*d,length(blade)-0.017*lobe);
            var fade: f32 = smoothstep(0.13,0.43,p.y)*smoothstep(0.9,2.1,d)*(1.0-smoothstep(9.0,12.0,d));
            color = mix(color,vec3f(0.55,0.034+0.21*b,0.009),opacity*fade*sat(1.51*uniforms.leaves));
        }
    }
    return color;
}

fn crownField(p: vec3f) -> vec3f {
    var x: f32 = abs(p.x-gorgeX(p.z));
    if (x<2.22) { return vec3f(3.24-x,0.0,0.0); }
    var grove: f32 = 0.0;
    var tuft: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        var mp: vec2f = p.xz*vec2f(0.21,8.0/36.0);
        var period: f32 = 8.0;
        if (i==1) { mp = p.xz*vec2f(0.82,31.0/36.0); period = 31.0; }
        var value: f32 = mappedNoise(mp,period);
        if (i==0) { grove = value; } else { tuft = value; }
    }
    var shoulderX: f32 = x+1.3*grove+0.57*tuft;
    var rim: f32 = smoothstep(4.9,8.3,shoulderX);
    var roof: f32 = 6.42+rim*(1.76+3.82*grove)+2.51*tuft;
    var edge: f32 = max(p.y-roof,4.8-shoulderX+0.42*(p.y-8.63));
    // The boughs end at different heights below.
    edge = max(edge,5.83+1.21*tuft+0.92*grove-p.y);
    return vec3f(edge,rim,tuft);
}

fn highForest(eye: vec3f, ray: vec3f, depth: f32) -> vec4f {
    var top: f32 = max(0.0,eye.y-14.7)/max(0.0001,-ray.y)+max(0.0,5.38-eye.y)/max(0.0001,ray.y);
    if (top>72.0 || top>=depth) { return vec4f(0.0,0.0,0.0,depth); }
    var d: f32 = max(top,0.83);
    var prev: f32 = d;
    var field: vec3f = vec3f(0.0);
    var p: vec3f = eye;
    var inCrown: bool = false;
    for (var j: i32 = 0; j<35; j++) {
        p = eye+ray*d;
        if (p.y<5.37 || p.y>14.91 || d>depth || d>68.0) { return vec4f(0.0,0.0,0.0,depth); }
        field = crownField(p);
        if (field.x<0.51) {
            var detail: f32 = mineralAt(p,2.0);
            if (field.x<0.85*(detail-0.50)) { inCrown = true; break; }
        }
        prev = d;
        d += clamp(0.38*field.x+0.17,0.19,1.56);
    }
    if (!inCrown) { return vec4f(0.0,0.0,0.0,depth); }
    for (var k: i32 = select(0,1,uniforms.resolution.x<0.0); k<4; k++) {
        var m: f32 = (prev+d)*0.5;
        p = eye+ray*m;
        field = crownField(p);
        var d2: f32 = 0.0;
        var d9: f32 = 0.0;
        for (var s: i32 = select(0,1,uniforms.resolution.x<0.0); s<2; s++) {
            var cycles: f32 = 2.0;
            if (s==1) { cycles = 9.0; }
            var value: f32 = mineralAt(p,cycles);
            if (s==0) { d2 = value; } else { d9 = value; }
        }
        var edge: f32 = 0.85*(d2-0.5)+0.14*(d9-0.5);
        if (field.x<edge) { d = m; } else { prev = m; }
    }
    p = eye+ray*d;
    var sunField: f32 = 0.0;
    for (var s: i32 = select(0,1,uniforms.resolution.x<0.0); s<2; s++) {
        var at: vec3f = p;
        if (s==1) { at = p+vec3f(0.24,0.38,0.41); }
        var sampleField: vec3f = crownField(at);
        if (s==0) { field = sampleField; } else { sunField = sampleField.x; }
    }
    var group: f32 = 0.0;
    var tip: f32 = 0.0;
    for (var s: i32 = select(0,1,uniforms.resolution.x<0.0); s<2; s++) {
        var cycles: f32 = 3.0;
        if (s==1) { cycles = 13.0; }
        var value: f32 = mineralAt(p,cycles);
        if (s==0) { group = value; } else { tip = value; }
    }
    var red: f32 = mappedNoise(p.xz*vec2f(0.39,16.0/36.0)+vec2f(14.2,0.0),16.0);
    var sun: f32 = smoothstep(-0.32,0.57,sunField);
    var fleck: f32 = smoothstep(0.32,0.82,0.63*tip+0.37*group);
    var leaf: vec3f = mix(vec3f(0.128,0.022,0.007),vec3f(0.621,0.084,0.015),smoothstep(0.14,0.63,red+0.11*tip));
    leaf = mix(leaf,vec3f(0.938,0.443,0.072),smoothstep(0.54,0.89,red+0.16*group));
    leaf *= (0.31+1.17*fleck+0.43*field.z)*(0.2+0.58*sun+0.22*field.y);
    return vec4f(leaf,d);
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = gorgeEye();
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/max(1.0,min(uniforms.resolution.y,1.26*uniforms.resolution.x));
    var aim: vec3f = vec3f(gorgeX(eye.z+13.5),1.43,eye.z+13.5);
    var f: vec3f = normalize(aim-eye);
    var r: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),f));
    var ray: vec3f = normalize(0.956*f+film.x*r+film.y*cross(f,r));
    if (rigChanged()) {
        ray = normalize(gorgeFrame()*vec3f(film*rigFov(),0.956));
    }
    var t: f32 = TAU*fract(uniforms.time);
    var extra: f32 = 0.0;
    if (rigChanged()) {
        var gap: vec2f = clearances(eye);
        if (gap.y<0.0 || bridge(localBridge(eye)).x<0.0) {
            return vec4f(0.004,0.003,0.002,1.0);
        }
        if (gap.x<0.0) {
            var surface: vec2f = shell(eye.xz);
            if (eye.y<surface.x) { return vec4f(0.006,0.005,0.003,1.0); }
            return vec4f(vec3f(0.019,0.061,0.056)*(0.78+ray.y*0.51),1.0);
        }
        if (eye.y>8.0 && ray.y<0.0) { extra = min(95.0,(8.0-eye.y)/ray.y); }
    }
    var span: vec2f = findBridge(eye,ray,28.0+extra);
    var ground: vec2f = traceBanks(eye,ray,span.x);
    if (ground.x<span.x) { span = ground; }
    var branch: vec4f = trees(eye,ray,span.x);
    var depth: f32 = branch.w;
    var p: vec3f = eye+depth*ray;
    var col: vec3f = vec3f(0.0);
    if (branch.w<span.x) {
        if (branch.x>1.9) { col = fallColor(p,branch.xyz,ray); }
        else { col = bark(p,normalize(branch.xyz+vec3f(0.000001)),ray,depth,t); }
    } else if (span.y==1.0 || span.y==5.0) { col = rockLight(p,ray,depth,span.y==5.0); }
    else if (span.y==2.0) { col = water(p,ray,depth); }
    else if (span.y>2.0) { col = bridgeLight(p,ray,span.y); }
    var air: f32 = depth;
    if (rigChanged()) {
        var crown: vec4f = highForest(eye,ray,depth);
        if (crown.w<depth) {
            depth = crown.w;
            col = crown.rgb;
        }
        // The canopy and valley use the same atmospheric path to the first hit.
        var expansion: f32 = smoothstep(3.0,17.0,eye.y);
        air = depth/(1.0+0.020*expansion*depth);
        if (span.y==0.0 && depth>=span.x) { air = 28.0; }
    }
    col = airLight(eye,ray,air,col,t);
    return vec4f(max(col,vec3f(0.0)),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
