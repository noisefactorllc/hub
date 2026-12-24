// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    canopy: f32,
    sunbeams: f32,
    leaves: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rootTex: texture_2d<f32>;
@group(0) @binding(2) var laneTex: texture_2d<f32>;
@group(0) @binding(3) var branchTex: texture_2d<f32>;
@group(0) @binding(4) var listTex: texture_2d<f32>;
@group(0) @binding(5) var floorTex: texture_2d<f32>;
@group(0) @binding(6) var patchTex: texture_2d<f32>;
@group(0) @binding(7) var sunTex: texture_2d<f32>;
@group(0) @binding(8) var budTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 32.0;

// 0 in the original shot, 1 after the first degrees of a turn.
// The view is constant during traversal. Evaluate it once per ray.
var<private> moved: bool;
var<private> viewShift: f32;
var<private> trailEye: vec3f;
var<private> rigEye: vec3f;
var<private> rigAxes: mat3x3f;

fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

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

// The same for whole numbers, safe where a device rounds the division.
fn wrapCell(x: f32, m: f32) -> f32 { return x - m * floor((x + 0.5) / m); }

// The whole cell a value belongs to.
fn cellOf(p: vec2f) -> vec2i { return vec2i(floor(p*vec2f(71.0,83.0)+vec2f(4.0,3.0))); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

fn trail(z: f32) -> f32 {
    var a: f32 = z*TAU/PERIOD_Z;
    return 1.66*sin(a-0.16)-0.691*cos(2.0*a+0.62)+0.236*cos(3.0*a+0.74);
}
fn walker() -> vec3f {
    var z: f32 = PERIOD_Z*fract(uniforms.travel);
    var t: f32 = TAU*fract(uniforms.time);
    var x: f32 = trail(z)+1.18*(uniforms.drift-0.5)+0.045*sin(2.0*t);
    return vec3f(x,1.371+0.051*cos(3.0*t)+0.67*(uniforms.altitude-0.5),z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var eye: vec3f = trailEye;
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/max(1.0,min(uniforms.resolution.y,1.24*uniforms.resolution.x));
    var f: vec3f = normalize(vec3f(trail(eye.z+7.7)-eye.x,0.044+0.17*(uniforms.altitude-0.5),8.94));
    var r: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),f));
    return normalize(f*0.935+r*film.x+cross(f,r)*film.y);
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = trailEye;
    if (moved) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],5.0);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

// The axes of the image tiles. The shot counts them along the trail, a free
// view along its own film.
fn lens() -> mat3x3f {
    if (!moved) { return mat3x3f(1.0,0.0,0.0,0.0,1.0,0.0,0.0,0.0,1.0); }
    var eye: vec3f = trailEye;
    var f: vec3f = normalize(vec3f(trail(eye.z+7.7)-eye.x,0.044+0.17*(uniforms.altitude-0.5),8.94));
    var r: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),f));
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return mat3x3f(rigDirection(r,axes[0],axes[1],axes[2]),rigDirection(cross(f,r),axes[0],axes[1],axes[2]),
        rigDirection(f,axes[0],axes[1],axes[2]));
}

fn inLens(v: vec3f) -> vec3f {
    var axes: mat3x3f = rigAxes;
    return vec3f(dot(v,axes[0]),dot(v,axes[1]),dot(v,axes[2]));
}

// Share of the tiles per unit of slope, so they just cover the film.
fn spread() -> vec2f {
    if (!moved) { return vec2f(0.3125,0.45); }
    return vec2f(0.915)*max(1.0,min(uniforms.resolution.y,1.24*uniforms.resolution.x))/(uniforms.resolution*rigFov());
}

// For a free eye the grove goes on to both sides, in half strips of 17.59 m.
// Four of them stand around the eye. Even ones lie to the right of a trail.
fn stripOf(groupId: i32) -> f32 { return floor(rigEye.x/17.59-0.5)-1.0+f32(groupId%4); }

fn shiftOf(groupId: i32) -> f32 {
    if (!moved) { return 0.0; }
    return 35.18*floor((stripOf(groupId)+1.0)*0.5);
}

// The first of the 24 ranks. They reach where the view looks.
fn rankOf(order: i32) -> i32 {
    var aim: vec3f = rigAxes[2];
    var ahead: f32 = aim.z/max(0.3,length(aim.xz));
    var first: i32 = i32(floor(rigEye.z*0.5))+i32(floor(9.0*ahead-11.5));
    if (ahead < 0.0) { return first+23-order; }
    return first+order;
}

// Strips repeat every 35.18 m. Where two of them meet, under the hedges, the
// ground of both runs together.
fn inStrip(x: f32) -> f32 {
    if (!moved) { return x; }
    return x-35.18*floor((x+17.59)/35.18);
}

fn seamAt(x: f32) -> f32 {
    if (!moved) { return 0.0; }
    return 0.5*viewShift*smoothstep(12.6,17.59,abs(x));
}

fn across(x: f32) -> f32 { return x-35.18*(2.0*step(0.0,x)-1.0); }

// The shot knows one strip and draws out its edge. The others come with the
// first degrees.
fn coming(x: f32) -> bool { return moved && abs(x)>17.59 && viewShift<1.0; }

// The four corners of a cell at once: x and y are the two columns and the two rows,
// numbered as in cellOf(). Direct3D copies this into every place that calls it.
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
    var y0: f32 = wrapCell(i.y,period);
    var y1: f32 = wrapCell(i.y+1.0,period);
    var h: vec4f = hashCorners(keyX(vec2f(i.x,i.x+1.0)),keyY(vec2f(y0,y1)));
    return mix(mix(h.x,h.y,u.x),mix(h.z,h.w,u.x),u.y);
}

fn tillAt(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(clamp(p.x/0.046875+319.5,0.0,638.999),clamp(wrapMod(p.y*32.0-0.5,1024.0),0.0,1023.9999));
    var i: vec2i = vec2i(q);
    var j: vec2i = vec2i(i.x,(i.y+1)%1024);
    var f: vec2f = fract(q);
    return mix(mix(textureLoad(floorTex,i,0),textureLoad(floorTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(floorTex,j,0),textureLoad(floorTex,j+vec2i(1,0),0),f.x),f.y);
}

fn till(p: vec2f) -> vec4f {
    if (!moved) { return tillAt(p); }
    var x: f32 = inStrip(p.x);
    var ground: vec4f = tillAt(vec2f(x,p.y));
    var seam: f32 = seamAt(x);
    if (seam>0.0) { ground = mix(ground,tillAt(vec2f(across(x),p.y)),seam); }
    if (coming(p.x)) { ground = mix(tillAt(p),ground,viewShift); }
    return ground;
}

fn groundAt(p: vec2f) -> f32 {
    var q: vec2f = vec2f(clamp(p.x/0.046875+319.5,0.0,638.999),clamp(wrapMod(p.y*32.0-0.5,1024.0),0.0,1023.9999));
    var f: vec2f = fract(q);
    var h: vec4f = textureLoad(patchTex,vec2i(q),0);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

fn heightAt(p: vec2f) -> f32 {
    if (!moved) { return groundAt(p); }
    var x: f32 = inStrip(p.x);
    var height: f32 = groundAt(vec2f(x,p.y));
    var seam: f32 = seamAt(x);
    if (seam>0.0) { height = mix(height,groundAt(vec2f(across(x),p.y)),seam); }
    if (coming(p.x)) { height = mix(groundAt(p),height,viewShift); }
    return height;
}

// The grove is drawn 35.5 m far, for a free eye measured along the ground.
fn farthest(ray: vec3f) -> f32 {
    if (!moved) { return 35.5; }
    return 35.5/mix(1.0,max(0.2,length(ray.xz)),viewShift);
}

// Pick the single strip or the wrapped grove before marching. Constant
// arguments keep the common path to one height fetch per step.
fn trailSample(p: vec2f, tiled: bool) -> f32 {
    if (!tiled) { return groundAt(p); }
    return heightAt(p);
}
fn traceTrail(eye: vec3f, ray: vec3f, last: f32, tiled: bool) -> f32 {
    var d: f32 = 0.15;
    var prev: f32 = 0.0;
    if (tiled && eye.y>4.3) {
        if (ray.y>-0.001) { return last; }
        d = (4.3-eye.y)/ray.y;
        prev = d;
    }
    for (var j: i32 = 0; j<392; j++) {
        var p: vec3f = eye+d*ray;
        if (d>=last || p.y>4.35) { break; }
        var gap: f32 = p.y-trailSample(p.xz,tiled);
        if (gap<=0.0) {
            for (var k: i32 = 0; k<6; k++) {
                var test: f32 = (d+prev)*0.5;
                var u: vec3f = eye+test*ray;
                if (u.y<trailSample(u.xz,tiled)) { d = test; } else { prev = test; }
            }
            return d;
        }
        prev = d;
        d += max((gap-0.017)*0.375,0.0105+0.0017*d);
    }
    return last;
}
fn trailHit(eye: vec3f, ray: vec3f) -> f32 {
    if (!moved) { return traceTrail(eye,ray,35.5,false); }
    return traceTrail(eye,ray,farthest(ray),true);
}

fn solar(p: vec3f) -> vec2f {
    var q: vec2f = vec2f(22.0*(p.z-0.79*p.x),16.0*(p.y-0.48*p.x+7.0));
    return vec2f(clamp(wrapMod(q.x,704.0),0.0,703.9999),clamp(q.y,0.0,303.999));
}
fn beamAt(p: vec3f) -> f32 {
    var data: vec2f = textureLoad(sunTex,vec2i(solar(p)),0).xy;
    return data.y*mix(0.032,1.0,smoothstep(-0.15,0.09,p.x+0.19-data.x));
}

fn beam(p: vec3f) -> f32 {
    if (!moved) { return beamAt(p); }
    var x: f32 = inStrip(p.x);
    var light: f32 = beamAt(vec3f(x,p.yz));
    var seam: f32 = seamAt(x);
    if (seam>0.0) { light = mix(light,beamAt(vec3f(across(x),p.yz)),seam); }
    if (coming(p.x)) { light = mix(beamAt(p),light,viewShift); }
    return light;
}
fn insolation(p: vec3f) -> f32 {
    // The beam at the place and at four around it, by one call. Direct3D would
    // write out a loop whose length it knows.
    var sun: f32 = 0.0;
    var around: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<5; i++) {
        var at: vec3f = p;
        if (i==1) { at.y += 0.031; }
        if (i==2) { at.y -= 0.031; }
        if (i==3) { at.z += 0.031; }
        if (i==4) { at.z -= 0.031; }
        var light: f32 = beam(at);
        if (i==0) { sun = 0.28*light; } else { around += light; }
    }
    sun += 0.18*around;
    return sun*(0.41+1.02*uniforms.sunbeams);
}
fn buds(q: vec2f, period: f32, anchor: f32) -> f32 {
    var f: vec2f = fract(q);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var x: f32 = floor(q.x)+160.0-anchor;
    var y: f32 = wrapCell(floor(q.y),period);
    if (x<0.0 || x>=320.0) { return mappedNoise(q,period); }
    var values: vec4f = textureLoad(budTex,vec2i(i32(x),i32(y)),0);
    if (y==95.0 && period==96.0) { values = vec4f(values.xy,textureLoad(budTex,vec2i(i32(x),0),0).xy); }
    return mix(mix(values.x,values.y,u.x),mix(values.z,values.w,u.x),u.y);
}
fn bearing(id: i32) -> bool {
    var s: i32 = id%64;
    if (s<32) { return s==3 || (s>=8 && (s-8)%3>0); }
    return s%8>=3;
}
fn extent(id: i32) -> f32 {
    if (id%64>=32) { return 1.19; }
    return 0.785;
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
    var rows: vec2f = vec2f(wrapCell(floor(v.z),cycles*64.0),wrapCell(floor(v.z)+1.0,cycles*64.0));
    var a: vec4f = hashCorners(keyX(vec2f(i.x,i.x+1.0)),keyY(rows));
    var b: vec4f = hashCorners(keyX(vec2f(i.y,i.y+1.0)),keyY(rows));
    return mix(mix(mix(a.x,a.y,u.x),mix(a.z,a.w,u.x),w),mix(mix(b.x,b.y,u.y),mix(b.z,b.w,u.y),w),f*f*(3.0-2.0*f));
}

fn crownHit(eye: vec3f, d: vec3f, top: vec3f, id: i32, clipDepth: f32, limit: f32) -> vec4f {
    var scale: vec3f = vec3f(1.0,1.81,1.0)/extent(id);
    var u: vec3f = d*scale;
    var v: vec3f = (eye-top)*scale;
    var A: f32 = dot(u,u);
    var B: f32 = dot(v,u);
    var C: f32 = dot(v,v)-0.969;
    var disc: f32 = B*B-A*C;
    if (disc<=0.0) { return vec4f(0.0,0.0,0.0,limit); }
    var nearT: f32 = (-B-sqrt(disc))/A;
    if (nearT>limit) { return vec4f(0.0,0.0,0.0,limit); }
    var farT: f32 = (-B+sqrt(disc))/A;
    var wind: f32 = 0.27*sin(0.8*top.x+fract(uniforms.time)*TAU+top.z*TAU/8.0);
    for (var i: i32 = 0; i<2; i++) {
        var dist: f32 = mix(nearT,farT,0.24+0.52*f32(i));
        if (dist>limit) { break; }
        if (dist<clipDepth+0.005) { continue; }
        var p: vec3f = eye+d*dist;
        var rel: vec3f = v+u*dist;
        var span: f32 = dot(rel,rel);
        var q: vec2f = vec2f(3.74*p.x-4.62*p.y,p.z*3.0+4.62*p.y);
        var a: f32 = buds(q,96.0,floor(trailEye.x));
        var b: f32 = buds(vec2f(8.71*p.x+wind,9.0*p.z+6.71*p.y+a),288.0,floor(trailEye.x));
        var leaf: f32 = mineralAt(p+vec3f(0.071*wind,0.012*b,0.0),13.0);
        var density: f32 = a*0.32+b*0.17+leaf*0.51;
        if (density<0.557+0.311*span-0.123*uniforms.canopy) { continue; }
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

fn traverse(origin: vec3f, ray: vec3f, limit: f32, tiled: bool) -> vec4f {
    var clipDepth: f32 = 0.025;
    var eye: vec3f = origin;
    var seen: vec3f = ray;
    var ahead: vec3f = vec3f(0.0,0.0,1.0);
    if (tiled) {
        seen = inLens(ray);
        ahead = rigAxes[2];
    }
    var uv: vec2f = seen.xy/max(seen.z,0.001)*spread()+vec2f(0.5);
    var tile: vec2i = vec2i(clamp(uv,vec2f(0.0),vec2f(0.99999))*vec2f(64.0,44.0));
    var closest: vec4f = vec4f(0.0,0.0,0.0,limit);
    var lanes: vec4f = textureLoad(laneTex,tile,0);
    var lanesUsed: i32 = 2;
    if (tiled) { lanesUsed = 4; }
    for (var lane: i32 = 0; lane<lanesUsed; lane++) {
        var groups: u32 = u32(lanes[lane]);
        for (var j: i32 = 0; j<24; j++) {
        if (groups==0u) { break; }
        var next: u32 = groups & (~groups+1u);
        var groupId: i32 = 24*lane+i32(bitcast<u32>(f32(next))>>23u)-127;
        groups = groups & (groups-1u);
        if (tiled) {
            // Leave out a stand the ray meets only behind the closest hit.
            var strip: f32 = stripOf(groupId);
            var right: f32 = 1.0-(strip-2.0*floor(strip*0.5));
            var shift: f32 = shiftOf(groupId);
            eye = origin-vec3f(shift,0.0,0.0);
            clipDepth = 0.025;
            if (strip< -1.5 || strip>0.5) { clipDepth = max(0.025,36.0*(1.0-viewShift)); }
            var z: f32 = 2.0*f32(rankOf(groupId/4));
            var lo: vec2f = vec2f(-19.7+15.5*right,z-3.9)-eye.xz;
            var hi: vec2f = vec2f(4.2+15.5*right,z+5.9)-eye.xz;
            var inv: vec2f = (2.0*step(vec2f(0.0),ray.xz)-vec2f(1.0))/max(abs(ray.xz),vec2f(0.0000001));
            var a: vec2f = min(lo*inv,hi*inv);
            var b: vec2f = max(lo*inv,hi*inv);
            if (max(a.x,a.y)>closest.w || min(b.x,b.y)<0.0) { continue; }
        } else if (f32(groupId/2)*2.0-13.7>closest.w*ray.z) { break; }
        var bits: vec4f = textureLoad(listTex,tile+vec2i((groupId%24)*64,(groupId/24)*44),0);
        for (var c: i32 = 0; c<4; c++) {
            var mask: u32 = u32(bits[c]);
            for (var i: i32 = 0; i<16; i++) {
                if (mask==0u) { break; }
                var lowBit: u32 = mask & (~mask+1u);
                var index: i32 = i32(bitcast<u32>(f32(lowBit)) >> 23u)-127;
                mask = mask & (mask-1u);
                var id: i32 = groupId*64+c*16+index;
                var a: vec4f = textureLoad(branchTex,vec2i(id%1536,(id/1536)*2+0),0);
                var b: vec4f = textureLoad(branchTex,vec2i(id%1536,(id/1536)*2+1),0);
                if (bearing(id) && dot(b.xyz-eye,ahead)-extent(id)<=closest.w*seen.z) {
                    var leaf: vec4f = crownHit(eye,ray,b.xyz,id,clipDepth,closest.w);
                    if (leaf.w<closest.w) { closest = leaf; }
                }
                // The uniforms.canopy is wider than its branch. A tile can contain
                // the foliage with no chance of reaching the tapered wood.
                var reach: f32 = max(a.w,b.w)+0.0031;
                var nearZ: f32 = min(dot(a.xyz-eye,ahead),dot(b.xyz-eye,ahead))-reach;
                if (nearZ>closest.w*seen.z) { continue; }
                var plane: vec3f = cross(a.xyz-eye,b.xyz-a.xyz);
                var offset: f32 = dot(plane,ray)*max(0.0,nearZ);
                if (offset*offset>sq(reach*seen.z)*dot(plane,plane)+0.000001) { continue; }
                var hit: vec4f = limbHit(eye,ray,a,b,clipDepth,closest.w);
                if (hit.w<closest.w) {
                    var k: f32 = f32(id%64);
                    if (k>=32.0) { k = wrapMod(k,8.0); }
                    if (k>3.5) { hit = vec4f(normalize(hit.xyz)*0.014,hit.w); }
                    closest = hit;
                }
            }
        }
    }
    }
    return closest;
}
fn trees(origin: vec3f, ray: vec3f, limit: f32) -> vec4f {
    if (!moved) { return traverse(origin,ray,limit,false); }
    return traverse(origin,ray,limit,true);
}
// Roots creep across the lower rut before turning back under the duff.
fn rootsAt(p: vec2f) -> f32 {
    var dz: f32 = wrapMod(p.y+4.0,8.0)-4.0;
    var phase: f32 = floor((p.y+4.0)/8.0);
    var id: f32 = wrapMod(phase,4.0);
    var x: f32 = (p.x-trail(p.y))*(1.0-2.0*wrapMod(id,2.0));
    var run: f32 = dz-0.317*x-0.109*sin(5.53*x+id)-0.051*sin(10.71*x+4.63*id);
    var tip: f32 = 1.0-smoothstep(0.14,0.56,x);
    var toe: f32 = smoothstep(-1.98,-1.01,x);
    var root: f32 = sat(1.0-sq(run/(0.041+0.024*tip)));
    var finger: f32 = sat(1.0-sq((run+0.27+0.37*x)/(0.032+0.016*toe)));
    var fork: f32 = finger*smoothstep(-0.81,-0.64,x)*(1.0-smoothstep(-0.56,-0.14,x));
    return max(root,0.73*fork)*toe*tip;
}

// Fold each rosette into radial sectors. The spines arch up from the
// litter and carry alternating pairs of tapered leaflets.
fn rosette(p: vec2f) -> vec2f {
    var t: vec2f = p*vec2f(0.865,0.84375);
    var id: vec2f = floor(t);
    id.y = wrapCell(id.y,27.0);
    var seed: f32 = hash21(cellOf(id+vec2f(0.28)));
    var u: vec2f = fract(t)-vec2f(0.5)+0.22*(vec2f(seed,hash21(cellOf(id+vec2f(4.78))))-vec2f(0.5));
    var r: f32 = length(u);
    var angle: f32 = atan2(u.y,u.x+0.000013)+11.4*seed;
    var n: f32 = 7.0+floor(seed*4.78);
    var sector: f32 = angle*n/TAU;
    var j: f32 = wrapMod(floor(sector+0.5),n);
    var side: f32 = (fract(sector+0.5)-0.5)*r*TAU/n;
    var curl: f32 = hash21(cellOf(id+vec2f(3.71*j)));
    var s: f32 = r/(0.286+0.122*curl);
    var arc: f32 = max(0.0,3.54*s*(1.0-s));
    var f: f32 = abs(side)/(0.009+0.051*arc);
    var vane: f32 = 1.0-smoothstep(0.28,1.08,f);
    var rib: f32 = fract(11.0*s-abs(side)*17.0+0.12*sign(side));
    var teeth: f32 = max(1.0-smoothstep(0.21,0.52,abs(rib-0.5)),1.0-smoothstep(0.0,0.14,f));
    var life: f32 = smoothstep(0.32,0.64,seed)*smoothstep(0.0,0.21,1.0-s);
    return vec2f(life*(0.042+0.29*arc)*(0.313+0.731*vane),life*vane*teeth);
}

// Irregular lenticels interrupt the silvery paper. The lower trunk
// splits vertically as its young outer bark gives way to cork.
fn birch(p: vec3f, n: vec3f, d: vec3f, radius: f32, depth: f32, key: f32) -> vec3f {
    var sun: vec3f = normalize(vec3f(1.0,0.48,0.79));
    var rise: f32 = abs(n.y);
    var baseY: f32 = p.y-heightAt(p.xz);
    var old: f32 = 1.0-smoothstep(0.12,1.24,baseY);
    var q: vec2f = vec2f(p.y+0.219*p.x+0.073*sin(2.0*p.y+2.0*p.x),p.z+0.714*p.x);
    // Five grains of the bark, two of them stretched along the trunk, by one call.
    var pebble: f32 = 0.0;
    var burl: f32 = 0.0;
    var grime: f32 = 0.0;
    var grain: f32 = 0.0;
    var cork: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<5; i++) {
        var kind: vec2f = vec2f(1.0,12.0);
        if (i==1) { kind = vec2f(0.481,6.0); }
        if (i==2) { kind = vec2f(1.0,26.0); }
        if (i==3) { kind = vec2f(1.0,48.0); }
        if (i==4) { kind = vec2f(0.14,13.0); }
        var value: f32 = mineralAt(vec3f(p.x,p.y*kind.x,p.z),kind.y);
        if (i==0) { pebble = value; }
        if (i==1) { burl = value; }
        if (i==2) { grime = value; }
        if (i==3) { grain = mix(value,0.53,smoothstep(5.0,11.4,depth)); }
        if (i==4) { cork = value; }
    }
    var split: f32 = mappedNoise(vec2f(q.x*26.31+0.61*burl+0.18*grime,6.5*q.y),208.0);
    var peel: f32 = mappedNoise(vec2f(79.18*q.x+1.03*pebble,15.0*q.y),480.0);
    var scars: f32 = 0.49*split+0.27*peel+0.33*pebble+0.17*grain;
    var knots: f32 = smoothstep(0.67,0.814,burl+0.27*split-0.11*pebble);
    var ageLines: f32 = 1.0-smoothstep(0.053,0.214,abs(cork-0.49));
    var crack: f32 = smoothstep(0.679,0.863,scars+knots*0.28+old*(0.07+0.31*ageLines-0.28*grime));
    var age: f32 = 0.14+0.18*burl+0.22*pebble+0.19*peel+0.23*grime+0.26*grain;
    var paper: f32 = smoothstep(0.016,0.076,radius)*(1.0-0.49*old);
    var pale: vec3f = vec3f(0.805,0.786,0.723)*age;
    var carbon: vec3f = vec3f(0.029,0.024,0.017)*sq(0.26+1.44*grime+0.43*grain);
    var col: vec3f = mix(carbon,pale,paper*(1.0-crack));
    var wrap: f32 = sat(dot(n,sun)*0.79+0.21+(pebble-0.5)*0.33);
    var sky: vec3f = vec3f(0.339,0.351,0.371)*(0.65+0.35*burl)*(1.0-0.47*old);
    sky *= (0.64+0.61*sat(n.x*0.39+n.y*0.61+0.57))*(1.0-0.57*ageLines*old);
    var rim: f32 = pow(1.0-sat(-dot(d,n)),3.0);
    var moss: f32 = 1.0-smoothstep(0.02,0.29,baseY+0.27*grime-0.16*burl);
    var root: vec3f = mix(vec3f(0.078,0.059,0.013),vec3f(0.153,0.172,0.017),cork);
    col = mix(col,root*(0.31+0.97*peel),moss*0.91);
    var sunKiss: f32 = smoothstep(0.28,0.87,n.x)*rim;
    col += vec3f(0.48,0.284,0.081)*sunKiss*(1.0-old);
    return col*(sky+vec3f(1.52,1.156,0.76)*key*wrap)+vec3f(0.212,0.139,0.075)*rim*key*(0.49+0.51*rise);
}

fn blade(p: vec3f, d: vec3f, data: vec3f, key: f32) -> vec3f {
    var value: f32 = data.x-2.0;
    var hue: f32 = data.y;
    var shade: f32 = data.z;
    var r: f32 = mineralAt(p,22.0);
    var backlight: f32 = pow(sat(dot(d,normalize(vec3f(1.0,0.48,0.79)))),3.0);
    var base: vec3f = mix(vec3f(0.248,0.064,0.0076),vec3f(0.992,0.524,0.061),sat(0.72*hue+0.45*r));
    var light: f32 = sat(0.12+0.48*value+0.53*shade+0.54*r-0.34);
    return base*(0.108+light*light*(0.31+key*1.72+backlight));
}

// Offset the curled blades within each patch of leaf litter. Darkness
// accumulates on the folded midrib and where one leaf overlaps another.
fn litter(p: vec3f, depth: f32, key: f32) -> vec3f {
    var ground: vec4f = till(p.xz);
    var stepSize: f32 = 0.014+min(depth,23.0)*0.0017;
    // The slope from the ground on both sides of each axis, by one call.
    var rise: vec2f = vec2f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<4; i++) {
        var e: vec2f = vec2f(stepSize,0.0);
        if (i>1) { e = vec2f(0.0,stepSize); }
        var side: f32 = 1.0;
        if (i==1 || i==3) { side = -1.0; }
        var h: f32 = side*heightAt(p.xz-side*e);
        if (i<2) { rise.x += h; } else { rise.y += h; }
    }
    var n: vec3f = normalize(vec3f(rise.x,2.0*stepSize,rise.y));
    // Four grains of the duff, by one call.
    var a: f32 = 0.0;
    var b: f32 = 0.0;
    var c: f32 = 0.0;
    var v: f32 = 0.0;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<4; i++) {
        var cycles: f32 = 5.0;
        if (i==1) { cycles = 13.0; }
        if (i==2) { cycles = 29.0; }
        if (i==3) { cycles = 68.0; }
        var value: f32 = mineralAt(p,cycles);
        if (i==0) { a = value; }
        if (i==1) { b = value; }
        if (i==2) { c = value; }
        if (i==3) { v = value; }
    }
    var turf: f32 = ground.y;
    var dirt: vec3f = mix(vec3f(0.164,0.113,0.067),vec3f(0.397,0.231,0.139),a);
    var bracken: vec3f = mix(vec3f(0.037,0.039,0.007),vec3f(0.148,0.174,0.029),sat(ground.w));
    var col: vec3f = mix(dirt,bracken,turf*sat(0.313+ground.z));
    var crease: f32 = 0.0;
    for (var j: i32 = 0; j<2; j++) {
        var q: vec2f = p.xz*(10.5+f32(j)*3.5)+vec2f(4.17*f32(j));
        var k: vec2f = floor(q);
        k.y = wrapCell(k.y,336.0+112.0*f32(j));
        var seed: f32 = hash21(cellOf(k));
        var tone: f32 = hash21(cellOf(k+vec2f(74.55)));
        var u: vec2f = fract(q)-vec2f(0.5)+vec2f(seed-0.5,tone-0.5)*0.167;
        var ang: f32 = seed*TAU;
        var f: vec2f = vec2f(dot(u,vec2f(sin(ang),cos(ang))),dot(u,vec2f(-cos(ang),sin(ang))));
        var w: f32 = abs(f.x)*2.42+sq(f.y*2.69)+0.51*abs(f.y)+0.32*(v-0.5);
        var amount: f32 = smoothstep(0.312,0.569,0.38*seed+0.31*a+0.16*uniforms.leaves+0.13*turf+0.31*tone);
        var cover: f32 = (1.0-smoothstep(0.62,1.03,w))*amount;
        crease = max(crease,cover*exp(-sq(28.7*f.y)));
        var leaf: vec3f = mix(vec3f(0.237,0.049,0.0039),vec3f(0.958,0.531,0.092),tone);
        col = mix(col,leaf*(0.36+0.97*b),cover);
    }
    var stone: f32 = smoothstep(0.11,0.71,-ground.w);
    var fern: f32 = rosette(p.xz).y*turf;
    var frond: vec3f = mix(vec3f(0.089,0.151,0.014),vec3f(0.34,0.327,0.033),a);
    col = mix(col,frond*(0.52+1.28*c),fern);
    col = mix(col,vec3f(0.126,0.139,0.136)*(0.41+0.72*a+0.37*c),stone);
    var rootMask: f32 = rootsAt(p.xz);
    col = mix(col,vec3f(0.087,0.045,0.019)*(0.49+1.38*c),smoothstep(0.12,0.53,rootMask));
    var nd: f32 = sat(dot(n,normalize(vec3f(1.0,0.48,0.79)))+0.27*(c-0.5));
    var sky: vec3f = vec3f(0.247,0.267,0.291)*sat(n.y+0.22);
    col *= (sky+vec3f(1.93,1.33,0.79)*key*nd)*(0.76+0.94*c)*sq(0.42+0.96*v)*(1.0-0.68*crease);
    col += vec3f(0.114,0.091,0.041)*key*turf*ground.z*sq(c);
    var nearest: f32 = 2.0;
    var row: i32 = i32(floor(wrapMod(p.z,32.0)*0.5));
    for (var side: i32 = 0; side<4; side++) {
        for (var j: i32 = -1; j<=1; j++) {
            var root: vec4f = textureLoad(rootTex,vec2i(side,(row+j+16)%16),0);
            var delta: vec2f = vec2f(p.x-root.x,wrapMod(p.z-root.z+16.0,32.0)-16.0);
            nearest = min(nearest,length(delta)-1.21*root.w);
        }
    }
    var ambient: f32 = smoothstep(0.0,0.39,nearest);
    return col*(0.28+0.72*ambient);
}

// Extend the grove behind the path. Fade the distant ranks at both
// ends of the walk and wrap their seeds with the terrain.
fn receding(eye: vec3f, d: vec3f, sunlit: vec3f) -> vec3f {
    var way: f32 = 1.0;
    if (moved) { way = 2.0*step(0.0,d.z)-1.0; }
    if (way*d.z<=0.46 || d.y>0.44) { return sunlit; }
    var result: vec3f = sunlit;
    var amount: f32 = smoothstep(0.46,0.79,way*d.z)*(1.0-smoothstep(0.32,0.435,d.y));
    for (var j: i32 = 6; j>=0; j--) {
        var k: f32 = floor(eye.z*0.25)+way*(f32(j)+8.0);
        var row: f32 = wrapMod(k,8.0);
        var dz: f32 = way*(4.0*k+1.97+1.31*sin(row*2.46)-eye.z);
        var cover: f32 = smoothstep(31.5,36.4,dz)*(1.0-smoothstep(48.3,54.3,dz));
        if (cover<0.001) { continue; }
        var p: vec3f = eye+(dz/(way*d.z))*d;
        var a: f32 = row*0.761;
        var lean: f32 = 0.056*cos(a*8.13);
        var cell: f32 = (p.x+p.y*lean+0.061*sin(p.y*1.66+a))*0.86+a;
        var key: vec2f = vec2f(floor(cell),row);
        var seed: f32 = hash21(cellOf(key));
        var u: f32 = fract(cell)-0.13-0.74*seed;
        var trunk: f32 = 1.0-smoothstep(0.041,0.123,abs(u)*(1.0+0.084*p.y));
        var fork: f32 = abs(u)+0.191*(2.91+seed*2.46-p.y);
        var limb: f32 = 1.0-smoothstep(0.003,0.036,abs(fork));
        var uv: vec2f = p.xy+vec2f(a*4.73,0.0);
        var lobe: f32 = mappedNoise(uv*vec2f(0.81,0.97),192.0);
        var gold: f32 = mappedNoise(uv*vec2f(3.13,4.31),512.0);
        var leaf: f32 = mappedNoise(uv*vec2f(8.5,10.1),1024.0);
        var head: f32 = smoothstep(0.44,0.65,0.43*lobe+0.39*gold+0.41*leaf);
        var crown: f32 = smoothstep(2.51,6.62,p.y+1.5*lobe)*head;
        var heath: f32 = (1.0-smoothstep(0.06,1.45,p.y-1.77*gold))*head;
        var leafMask: f32 = max(heath,crown);
        var paper: f32 = max(trunk,limb)*(1.0-smoothstep(6.47,10.82,p.y));
        var ochre: vec3f = mix(vec3f(0.087,0.051,0.014),vec3f(0.541,0.274,0.036),leaf*lobe);
        var bark: vec3f = vec3f(0.072,0.052,0.034)*(0.47+gold+0.45*leaf+3.75*sat(u*12.0));
        var color: vec3f = mix(bark,ochre,leafMask);
        var haze: f32 = smoothstep(28.0,68.0,dz);
        var alpha: f32 = max(leafMask,paper)*cover*amount;
        if (moved) {
            // An eye above the crowns sees where they end.
            var top: f32 = mix(60.0,9.7+1.9*lobe,smoothstep(2.5,8.0,eye.y));
            alpha *= mix(1.0,smoothstep(-1.5,0.0,p.y),viewShift)*(1.0-smoothstep(top-1.3,top,p.y))*(1.0-smoothstep(15.0,25.0,eye.y));
        }
        result = mix(result,mix(color,sunlit,0.13+0.73*haze),alpha);
    }
    return result;
}

// Continue the canopy beyond the individual branches. Traverse the
// crown layer one row at a time, with Z on the same period as the path.
fn farBirch(eye: vec3f, d: vec3f, dist: f32, stand: f32) -> vec3f {
    var ground: vec2f = eye.xz+dist*d.xz;
    var gap: f32 = mappedNoise(ground*vec2f(0.31,0.3125),10.0);
    var under: vec3f = mix(vec3f(0.019,0.009,0.005),vec3f(0.103,0.039,0.007),0.43*stand+0.57*gap);
    var best: f32 = 1000.0;
    var sphere: vec3f = vec3f(0.0);
    var tint: f32 = 0.0;
    var cluster: f32 = 0.0;
    var down: f32 = max(0.0001,-d.y);
    var begin: f32 = max(0.0,(eye.y-11.9)/down);
    var end: f32 = min(234.4,(eye.y-4.0)/down);
    if (begin>end) { return under; }
    var plan: vec2f = d.xz;
    var origin: vec2f = eye.xz;
    var side: bool = abs(plan.x)>abs(plan.y);
    if (side) { plan = plan.yx; origin = origin.yx; }
    var direction: f32 = step(0.0,plan.y)*2.0-1.0;
    var pitch: f32 = 1.6;
    var first: f32 = floor((origin.y+begin*plan.y)/pitch)-direction;
    var last: f32 = floor((origin.y+end*plan.y)/pitch)+direction;
    for (var j: i32 = 0; j<152; j++) {
        var row: f32 = first+direction*f32(j);
        if ((row-last)*direction>0.0) { break; }
        var t: f32 = (pitch*(row+0.5)-origin.y)*direction/max(0.0001,abs(plan.y));
        if ((t-best)*abs(plan.y)>2.4) { break; }
        var col: f32 = floor((origin.x+plan.x*clamp(t,begin,end))/pitch);
        for (var k: i32 = -2; k<=2; k++) {
            var id: vec2f = vec2f(col+f32(k),row);
            if (side) { id = id.yx; }
            var key: vec2f = vec2f(id.x,wrapMod(id.y,20.0));
            var a: f32 = hash21(cellOf(key));
            var b: f32 = hash21(cellOf(key+vec2f(11.73,3.97)));
            var c: f32 = hash21(cellOf(key+vec2f(5.17,8.91)));
            var width: f32 = 0.83+0.72*hash21(cellOf(key+vec2f(25.4,8.13)));
            var site: vec2f = pitch*(id+vec2f(0.5)+0.90*(vec2f(a,b)-vec2f(0.5)));
            var y: f32 = 5.65+3.72*c+0.87*b;
            var delta: vec3f = vec3f(site.x,y,site.y)-eye;
            var mid: f32 = dot(delta,d);
            if (mid>best+width || mid<0.0) { continue; }
            var miss: vec3f = mid*d-delta;
            var disc: f32 = width*width-dot(miss,miss);
            if (disc<=0.0) { continue; }
            var nearT: f32 = mid-sqrt(disc);
            if (nearT>=best) { continue; }
            // Cut out the thin tips of the boughs before choosing the
            // closest hit. The next crown shows through gaps in this one.
            var q: vec3f = eye+nearT*d;
            var branch: vec2f = q.xz+q.y*vec2f(0.54,-0.89);
            var clump: f32 = mappedNoise(branch*vec2f(2.23,2.21875),71.0);
            var tip: f32 = mappedNoise(branch*vec2f(9.33,9.34375),299.0);
            var dense: f32 = 0.58*clump+0.42*tip;
            if (dense+0.32*disc/(width*width)<0.535) { continue; }
            best = nearT;
            sphere = (d*nearT-delta)/width;
            tint = a;
            cluster = dense;
        }
    }
    if (best>=1000.0) { return under; }
    var pos: vec3f = eye+best*d;
    var detail: vec2f = pos.xz+vec2f(0.61,-0.47)*pos.y;
    var tuft: f32 = mappedNoise(detail*vec2f(2.16,2.15625),69.0);
    var leaves: f32 = mappedNoise(detail*vec2f(6.85,6.84375)+vec2f(1.63*tuft),219.0);
    var freckle: f32 = mappedNoise(detail*vec2f(13.82,13.8125),442.0);
    var n: vec3f = normalize(sphere+vec3f(leaves-0.5,tuft-0.5,freckle-0.5)*1.04);
    var lambert: f32 = sat(dot(n,normalize(vec3f(1.0,0.48,0.79))));
    var rim: f32 = 1.0-sat(dot(-d,n));
    var top: f32 = smoothstep(6.28,10.2,pos.y);
    var broken: f32 = 0.52*cluster+0.22*leaves+0.26*freckle;
    var scatter: f32 = 0.31*rim*rim*pow(sat(dot(d,normalize(vec3f(1.0,0.48,0.79)))),3.0);
    var direct: f32 = (0.19+0.61*top+1.14*lambert+scatter)*(0.18+0.96*broken+0.38*tuft);
    var pigment: vec3f = mix(vec3f(0.248,0.064,0.0076),vec3f(0.992,0.524,0.061),sat(0.38*stand+0.55*tint+0.38*leaves));
    var light: f32 = direct*direct*(0.12+0.79*top)*smoothstep(0.19,0.74,broken);
    return under*0.29+pigment*(0.071+light);
}

// The track repeats along Z. Group crowns into stands on the same
// period, and carry the low sun across the hollows between them.
fn upland(eye: vec3f, d: vec3f, back: vec3f) -> vec3f {
    var sunward: f32 = sat(dot(d,normalize(vec3f(1.0,0.48,0.79))));
    var height: f32 = smoothstep(7.3,14.3,eye.y);
    var horizontal: f32 = max(0.001,length(d.xz));
    var bearing: vec2f = d.xz/horizontal;
    var airlight: vec3f = vec3f(0.552,0.527,0.486)+vec3f(0.667,0.422,0.202)*sq(sunward);
    var view: vec3f = mix(back,airlight,1.0-smoothstep(0.025,0.225,d.y));
    var slope: f32 = d.y/horizontal;
    // The hill silhouettes use unit bearings, so a full turn has no seam.
    for (var i: i32 = 0; i<3; i++) {
        var k: f32 = f32(i);
        var radius: f32 = 683.0/(1.0+k*1.73);
        var arc: vec2f = bearing*(4.7+k*4.3)+vec2f(19.0*k+0.01*eye.x,18.0);
        var fold: f32 = mappedNoise(arc,64.0);
        var rock: f32 = mappedNoise(arc*3.11+vec2f(0.731*k),128.0);
        var timber: f32 = mappedNoise(arc*29.31,1024.0);
        var rim: f32 = (0.048+0.091*fold+0.038*rock+0.018*timber)/(1.0+0.48*k)+(8.0-eye.y)/radius;
        var band: f32 = 1.0-smoothstep(rim-0.005,rim+0.003,slope);
        var tint: vec3f = mix(vec3f(0.155,0.139,0.144),vec3f(0.439,0.246,0.072),k*0.18+0.39*rock);
        var hollow: f32 = smoothstep(0.0,0.112,rim-slope);
        view = mix(view,mix(airlight,tint,(0.226+0.201*k)*(1.0-0.54*hollow)),band);
    }
    if (d.y<0.0) {
        var dist: f32 = max(0.01,eye.y-8.0)/max(-d.y,0.0001);
        if (dist<232.0) {
            var q: vec2f = eye.xz+d.xz*dist;
            var falloff: f32 = 1.0-smoothstep(72.0,232.0,dist);
            var stand: f32 = mappedNoise(q*vec2f(0.096,0.09375),3.0);
            var birches: vec3f = farBirch(eye,d,dist,stand);
            view = mix(view,birches,falloff*(0.93-0.46*smoothstep(37.0,141.0,dist)));
        }
    }
    return mix(back,view,height);
}

// The hedge goes beyond the last rank of birches. Intersect tapered
// spindles along each contour, then cut slots through the lower boughs.
fn thicket(eye: vec3f, d: vec3f) -> vec3f {
    var sun: f32 = sat(dot(d,normalize(vec3f(1.0,0.48,0.79))));
    var sky: vec3f = mix(vec3f(0.46,0.326,0.168),vec3f(1.32,1.18,0.92),smoothstep(0.054,0.26,d.y));
    sky += vec3f(0.89,0.72,0.49)*pow(sun,9.0);
    if (d.y>0.135) {
        var driftZ: f32 = cos(TAU*fract(uniforms.travel));
        var ridge: vec2f = vec2f(eye.x+27.0*d.x+driftZ,eye.y+d.y*27.0);
        var plume: f32 = mappedNoise(ridge*vec2f(0.673,0.163),64.0);
        var broad: f32 = mappedNoise(ridge*vec2f(0.804,1.78),256.0);
        var vein: f32 = smoothstep(0.26,0.54,0.59*plume+0.41*broad);
        sky = mix(sky,vec3f(0.088,0.070,0.019),0.41*vein*(1.0-smoothstep(0.135,0.25,d.y))*smoothstep(0.135,0.18,d.y));
    }
    if (moved && eye.y>7.3 && d.y<0.225) { sky = upland(eye,d,sky); }
    sky = receding(eye,d,sky);
    return sky;
}

fn trailHedge(eye: vec3f, d: vec3f, sky: vec3f) -> vec3f {
    if (abs(d.x)<0.16) { return sky; }
    var result: vec3f = sky;
    for (var j: i32 = 4; j>=0; j--) {
        var x: f32 = (10.3+f32(j)*1.62)*sign(d.x);
        var t: f32 = (x-eye.x)/d.x;
        if (t>42.0) { continue; }
        var p: vec3f = eye+d*t;
        var z: f32 = p.z*0.5625+f32(j)*0.731+0.031*p.y;
        var id: f32 = wrapCell(floor(z),18.0);
        var h: f32 = hash21(cellOf(vec2f(id,f32(j))));
        var f: f32 = fract(z)-0.17-h*0.66;
        var center: f32 = 9.57+3.11*hash21(cellOf(vec2f(id+12.0,f32(j))));
        var shaft: f32 = 1.0-smoothstep(0.018,0.042,abs(f));
        var tufts: f32 = mappedNoise(vec2f(5.371*p.y,3.75*p.z),120.0);
        var leaf: f32 = mineralAt(p,5.0);
        var span: f32 = (center-p.y)*(0.055+0.081*tufts);
        var branches: f32 = smoothstep(0.0,0.07,span-abs(f)-0.39*leaf);
        var distanceToTip: f32 = center-p.y;
        var whorl: f32 = fract(distanceToTip*2.16+1.32*abs(f)+0.19*h);
        var fringe: f32 = 0.67-0.61*sq(whorl)+0.48*tufts;
        var spread: f32 = min(0.467,max(0.0,0.073*distanceToTip))*fringe;
        var spruce: f32 = smoothstep(0.0,0.067,spread-abs(f)-leaf*0.16);
        var pine: f32 = smoothstep(0.17,0.66,h)*(1.0-smoothstep(-0.59,-0.06,d.x));
        branches = mix(branches,spruce,pine);
        var thick: f32 = max(branches,shaft*smoothstep(0.0,0.27,center-p.y));
        var dust: f32 = mappedNoise(vec2f(p.y*14.3,p.z*11.0),352.0);
        var alder: vec3f = mix(vec3f(0.043,0.046,0.014),vec3f(0.192,0.121,0.023),dust*tufts);
        var wood: vec3f = mix(vec3f(0.146,0.127,0.106),alder,branches);
        wood = mix(wood,vec3f(0.018,0.024,0.009)*(0.39+tufts*0.91+dust),pine*branches);
        wood *= 0.37+0.86*dust+0.81*sq(dust);
        wood *= (0.39+1.34*leaf)*(0.35+1.21*tufts);
        result = mix(result,wood,(1.0-smoothstep(18.0,42.0,t))*thick);
    }
    return result;
}

// One plane of a hedge, its cover in w. Order counts the planes from the trail.
fn hedgeAt(p: vec3f, order: f32, spruces: f32) -> vec4f {
    var z: f32 = p.z*0.5625+order*0.731+0.031*p.y;
    var id: f32 = wrapCell(floor(z),18.0);
    var h: f32 = hash21(cellOf(vec2f(id,order)));
    var f: f32 = fract(z)-0.17-h*0.66;
    var center: f32 = 9.57+3.11*hash21(cellOf(vec2f(id+12.0,order)));
    var shaft: f32 = 1.0-smoothstep(0.018,0.042,abs(f));
    var tufts: f32 = mappedNoise(vec2f(5.371*p.y,3.75*p.z),120.0);
    var leaf: f32 = mineralAt(p,5.0);
    var span: f32 = (center-p.y)*(0.055+0.081*tufts);
    var branches: f32 = smoothstep(0.0,0.07,span-abs(f)-0.39*leaf);
    var distanceToTip: f32 = center-p.y;
    var whorl: f32 = fract(distanceToTip*2.16+1.32*abs(f)+0.19*h);
    var fringe: f32 = 0.67-0.61*sq(whorl)+0.48*tufts;
    var spread: f32 = min(0.467,max(0.0,0.073*distanceToTip))*fringe;
    var spruce: f32 = smoothstep(0.0,0.067,spread-abs(f)-leaf*0.16);
    var pine: f32 = smoothstep(0.17,0.66,h)*spruces;
    branches = mix(branches,spruce,pine);
    var thick: f32 = max(branches,shaft*smoothstep(0.0,0.27,center-p.y));
    var dust: f32 = mappedNoise(vec2f(p.y*14.3,p.z*11.0),352.0);
    var alder: vec3f = mix(vec3f(0.043,0.046,0.014),vec3f(0.192,0.121,0.023),dust*tufts);
    var wood: vec3f = mix(vec3f(0.146,0.127,0.106),alder,branches);
    wood = mix(wood,vec3f(0.018,0.024,0.009)*(0.39+tufts*0.91+dust),pine*branches);
    wood *= 0.37+0.86*dust+0.81*sq(dust);
    wood *= (0.39+1.34*leaf)*(0.35+1.21*tufts);
    return vec4f(wood,thick);
}

// Ten planes stand between two strips. A free eye meets the next five, in
// front of the ground behind them.
fn hedges(eye: vec3f, d: vec3f, limit: f32, behind: f32, bg: vec3f) -> vec3f {
    if (abs(d.x)<0.02) { return bg; }
    var result: vec3f = bg;
    var way: f32 = 2.0*step(0.0,d.x)-1.0;
    var turned: f32 = viewShift;
    var place: f32 = eye.x-10.3;
    var band: f32 = floor(place/35.18);
    var inside: f32 = place-35.18*band;
    var first: f32 = 9.0;
    if (inside<14.58) {
        first = floor(inside/1.62);
        if (way>0.0) { first += 1.0; }
    } else if (way>0.0) {
        first = 0.0;
        band += 1.0;
    }
    for (var j: i32 = 4; j>=0; j--) {
        var k: f32 = first+way*f32(j);
        if (k<0.0 || k>9.0) { continue; }
        var t: f32 = (10.3+35.18*band+1.62*k-eye.x)/d.x;
        if (t>42.0 || t>limit || t<0.0) { continue; }
        var p: vec3f = eye+d*t;
        var left: f32 = step(4.5,k);
        var spruces: f32 = mix(1.0-smoothstep(-0.59,-0.06,d.x),left,turned);
        var plane: vec4f = hedgeAt(p,mix(k,9.0-k,left),spruces);
        result = mix(result,plane.rgb,(1.0-smoothstep(18.0,42.0,t))*plane.w*mix(behind,smoothstep(4.0,8.0,t),turned));
    }
    return result;
}

fn shafts(eye: vec3f, d: vec3f, start: f32, stride: f32, tiled: bool) -> f32 {
    var shaft: f32 = 0.0;
    for (var j: i32 = 0; j<14; j++) {
        var t: f32 = (f32(j)+0.49+0.29*sin(f32(j)*14.13))*stride+start;
        var p: vec3f = eye+d*t;
        var lit: f32 = beamAt(p);
        if (tiled) { lit = beam(p); }
        shaft += lit*(1.0-smoothstep(1.41,6.17,p.y))*exp(-t*0.038);
    }
    return shaft;
}

// Integrate illuminated mist only up to the first opaque surface.
// Dappled light follows the same projected gaps as the path underneath.
fn air(eye: vec3f, d: vec3f, depth: f32, color: vec3f) -> vec3f {
    var sun: vec3f = normalize(vec3f(1.0,0.48,0.79));
    var mu: f32 = sat(dot(d,sun));
    var fog: f32 = 1.0-exp(-depth*(0.005+0.021*uniforms.mist));
    var phase: f32 = 0.044/pow(max(0.073,1.851-1.79*mu),1.41);
    var stride: f32 = min(depth,28.0)/14.0;
    var start: f32 = 0.0;
    if (eye.y>6.17 && moved) {
        // From above, the beams begin under the crowns.
        start = min(depth,(6.17-eye.y)/min(-0.001,d.y));
        stride = min(depth-start,28.0)/14.0;
    }
    var shaft: f32 = 0.0;
    if (!moved) { shaft = shafts(eye,d,0.0,stride,false); }
    else { shaft = shafts(eye,d,start,stride,true); }
    var veil: vec3f = vec3f(0.093,0.067,0.044)+vec3f(0.231,0.154,0.087)*mu;
    var col: vec3f = mix(color,veil,fog);
    col += vec3f(1.0,0.684,0.351)*shaft*stride*uniforms.sunbeams*(0.005+0.106*phase)*(0.19+uniforms.mist);
    return col;
}

fn falling(eye: vec3f, d: vec3f, limit: f32, bg: vec3f) -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var col: vec3f = bg;
    var way: f32 = 1.0;
    var weight: f32 = 1.0;
    if (moved) {
        way = 2.0*step(0.0,d.z)-1.0;
        weight = mix(1.0,smoothstep(0.23,0.53,abs(d.z)),viewShift);
    }
    for (var j: i32 = 11; j>=0; j--) {
        // Beside the view a second set of uniforms.leaves falls along the trail.
        var beside: bool = j>5;
        if (beside && weight>=1.0) { continue; }
        var row: f32 = floor(eye.z*0.5)+way*f32(j);
        if (beside) { row = floor(eye.x*0.5)+(2.0*step(0.0,d.x)-1.0)*f32(j-6); }
        var id: f32 = wrapMod(row,16.0);
        var z: f32 = 2.0*row+1.14+0.33*sin(t+3.74*id);
        var depth: f32 = (z-eye.z)/d.z;
        if (beside) { depth = (z-eye.x)/d.x; }
        if (depth<0.39 || depth>=limit || depth>=9.95) { continue; }
        var p: vec3f = eye+depth*d;
        var phase: f32 = fract(fract(uniforms.time)+id*0.359);
        var x: f32 = p.x;
        if (beside) { x = p.z; }
        var xy: vec2f = vec2f(x+0.38*sin(2.0*t+id),p.y+phase*4.73+2.17*sin(id*3.31))*1.29;
        var k: vec2f = floor(xy)+vec2f(id*15.17);
        var seed: f32 = hash21(cellOf(k));
        if (seed<0.853) { continue; }
        var roll: f32 = t*3.0+TAU*seed*24.4+id*5.1;
        var u: vec2f = fract(xy)-vec2f(0.5)+(vec2f(seed*5.0-4.53,hash21(cellOf(k+vec2f(7.0)))-0.5))*0.53;
        var q: vec2f = vec2f(dot(u,vec2f(cos(roll),sin(roll))),dot(u,vec2f(-sin(roll),cos(roll))));
        var leaf: f32 = abs(q.x)*18.1+abs(q.y)*(14.0+14.1*abs(cos(roll)))+sq(19.0*q.y);
        var fade: f32 = smoothstep(0.39,1.79,depth)*(1.0-smoothstep(7.5,9.95,depth));
        fade *= smoothstep(0.06,0.46,p.y-heightAt(p.xz))*(1.0-smoothstep(3.97,5.51,p.y));
        var alpha: f32 = (1.0-smoothstep(0.52,1.29,leaf))*fade*uniforms.leaves*sin(3.14159265*phase);
        if (beside) { alpha *= 1.0-weight; } else { alpha *= weight; }
        col = mix(col,vec3f(0.956,0.427,0.032)*(0.42+0.78*cos(roll)*cos(roll)),alpha);
    }
    return col;
}

fn surfaceAt(p: vec3f, d: vec3f, hit: vec4f, ground: f32, last: f32, back: vec3f) -> vec3f {
    if (hit.w>=ground && ground>=last) { return back; }
    // All three materials stand in the same light.
    var key: f32 = insolation(p);
    if (hit.w<ground) {
        if (hit.x>1.9) { return blade(p,d,hit.xyz,key); }
        return birch(p,normalize(hit.xyz),d,length(hit.xyz),hit.w,key);
    }
    return litter(p,ground,key);
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    trailEye = walker();
    rigEye = station();
    if (moved) { rigAxes = lens(); }
    var eye: vec3f = rigEye;
    var d: vec3f = gaze(uv);
    if (moved) {
        // An eye in the ground sees one dark tone.
        if (eye.y<heightAt(eye.xz)) { return vec4f(0.012,0.010,0.007,1.0); }
    }
    var last: f32 = farthest(d);
    var ground: f32 = trailHit(eye,d);
    var hit: vec4f = trees(eye,d,ground);
    var p: vec3f = eye+d*hit.w;
    var run: f32 = hit.w*(35.5/last);
    var open: f32 = smoothstep(29.5,35.5,run);
    var background: vec3f = vec3f(0.0);
    if (run>29.5) { background = thicket(eye,d); }
    // Beside the first strip the surface is asked once more at its own place.
    var surface: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        if (i==1 && !coming(p.x)) { break; }
        var at: vec3f = p;
        if (i==0 && moved) { at = vec3f(inStrip(p.x),p.yz); }
        var seen: vec3f = surfaceAt(at,d,hit,ground,last,background);
        if (i==0) { surface = seen; } else { surface = mix(seen,surface,viewShift); }
    }
    var color: vec3f = mix(surface,background,open);
    // At the path the hedge sits behind the last birches. Between
    // strips, nearer hedge planes can cross in front of the trail.
    if (open>0.0 && viewShift<1.0) {
        color = mix(surface,trailHedge(eye,d,background),open);
    }
    if (viewShift>0.0) {
        var grove: vec3f = hedges(eye,d,mix(hit.w,100.0,open),open,mix(surface,background,open));
        color = mix(color,grove,viewShift);
    }
    color = air(eye,d,hit.w,color);
    return vec4f(falling(eye,d,hit.w,color),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
