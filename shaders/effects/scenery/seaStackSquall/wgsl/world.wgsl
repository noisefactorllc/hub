// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    swell: f32,
    squall: f32,
    horizonBreak: f32,
    spray: f32,
    basalt: f32,
    drift: f32,
    exposure: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var squallTex: texture_2d<f32>;
@group(0) @binding(2) var pillarsTex: texture_2d<f32>;
@group(0) @binding(3) var soilTex: texture_2d<f32>;
@group(0) @binding(4) var peakTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 36.0;

// 0 in the original shot, 1 after the first degrees of a turn.
// The view is constant during traversal. Evaluate it once per ray.
var<private> moved: bool;
var<private> viewShift: f32;

fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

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

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(
        mix(hash21(vec2i(i)), hash21(vec2i(i + vec2f(1.0, 0.0))), u.x),
        mix(hash21(vec2i(i + vec2f(0.0, 1.0))), hash21(vec2i(i + vec2f(1.0, 1.0))), u.x),
        u.y
    );
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(vec2i(vec2f(i.x, y0))), hash21(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hash21(vec2i(vec2f(i.x, y1))), hash21(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    var q: vec2f = p;
    var r: f32 = repY;
    for (var i: i32 = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2f(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

fn fbm4(p: vec2f) -> f32 {
    var s: f32 = 0.0;
    var a: f32 = 0.50;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x + 0.60 * q.y, -0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn centerX(z: f32) -> f32 {
    var a: f32 = z*(TAU/36.0);
    return 0.57*sin(a)-0.23*cos(2.0*a+0.5);
}
fn camera(z: f32, t: f32) -> vec3f {
    var sway: f32 = (uniforms.drift-0.5)*1.67+0.217*sin(t);
    return vec3f(centerX(z)+sway,3.57+0.181*sin(2.0*t),z);
}
fn viewRay(uv: vec2f, t: f32, eye: vec3f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.31);
    var ahead: vec3f = vec3f(centerX(eye.z+16.0)+0.16*eye.x,-0.611+0.37*sin(t),eye.z+16.0);
    var fwd: vec3f = normalize(ahead-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    return normalize(0.731*fwd+film.x*right+film.y*up);
}
// The program view turns about a level frame at the heading of the shot.
// The tilt of the shot belongs to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station(t: f32) -> vec3f {
    var eye: vec3f = camera(fract(uniforms.travel)*PERIOD_Z,t);
    if (moved) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5),t,eye));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],4.0);
    }
    return eye;
}

fn gaze(uv: vec2f, t: f32) -> vec3f {
    var eye: vec3f = camera(fract(uniforms.travel)*PERIOD_Z,t);
    if (!moved) { return viewRay(uv,t,eye); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5),t,eye));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5),t,eye),axes[0],axes[1],axes[2]);
}

// A high eye sees farther over the rocks and the swell.
fn sight(eye: vec3f) -> f32 {
    if (!moved) { return 1.0; }
    return 1.0+0.07*max(0.0,eye.y-5.0);
}

fn skyTone(d: vec3f) -> vec3f {
    var up: f32 = max(d.y,0.0);
    var gap: f32 = bell(2.11*(d.x-0.14))*exp(-6.3*up);
    // The storm breaks ahead only.
    if (moved) { gap *= smoothstep(-0.35,0.25,d.z); }
    var cloud: vec3f = mix(vec3f(0.081,0.117,0.19),vec3f(0.42,0.411,0.39),exp(-5.31*up));
    return cloud+vec3f(0.91,0.59,0.31)*gap*uniforms.horizonBreak;
}

// A staggered lattice with a common lean keeps the flutes interlocked.
fn columnAt(p: vec2f) -> vec2f {
    var size: vec2f = vec2f(0.433012702,0.75);
    var a: vec2f = floor(p/size+vec2f(0.5))*size;
    var b: vec2f = (floor(p/size)+vec2f(0.5))*size;
    if (dot(a-p,a-p)<dot(b-p,b-p)) { return a; }
    return b;
}
fn tilted(p: vec3f) -> vec3f { return vec3f(p.x+0.103*p.y,p.y,p.z-0.073*p.y); }
fn walls(u: vec2f) -> vec3f {
    return vec3f(u.x,0.5*u.x+0.866025404*u.y,-0.5*u.x+0.866025404*u.y);
}
fn pillar(center: vec2f) -> vec4f {
    var x: i32 = i32(floor(center.x/0.433012702+36.11));
    var y: i32 = i32(wrapMod(floor(center.y/0.375+0.5),96.0));
    return textureLoad(pillarsTex,vec2i(clamp(x,0,71),y),0);
}

// Advance from face to face. A narrow shoulder below the lip closes the
// joints, while the irregular exposed columns have individual widths.
fn cliff(eye: vec3f, ray: vec3f, bound: f32) -> vec4f {
    var origin: vec3f = tilted(eye);
    var d: vec3f = tilted(ray);
    var speed: vec3f = walls(d.xz);
    var side: vec3f = step(vec3f(0.0),speed)*2.0-vec3f(1.0);
    var inv: vec3f = side/max(vec3f(0.000001),abs(speed));
    var vy: f32 = (2.0*step(0.0,d.y)-1.0)/max(abs(d.y),0.000001);
    var nearT: f32 = max(0.0,2.04-abs(origin.x))/max(0.00001,abs(d.x));
    var limit: f32 = min(bound,33.0);
    if (moved) {
        // Meet the rocks at their tops, or at their outer edge.
        limit = min(bound,33.0*sight(eye));
        if (origin.y>14.5) { nearT = max(nearT,(origin.y-14.5)/max(0.000001,-d.y)); }
        var beside: f32 = abs(origin.x)-15.2;
        if (beside>0.0) {
            nearT = max(nearT,beside/max(0.000001,abs(d.x)));
            if (origin.x*d.x>=0.0) { nearT = limit; }
        }
    }
    var center: vec2f = columnAt(origin.xz+d.xz*min(nearT,bound));
    for (var k: i32 = 0; k<211; k++) {
        if (nearT>=limit) { break; }
        if (abs(center.x)>14.71 && (!moved || (abs(center.x)>15.3 && center.x*d.x>0.0))) { break; }
        var diff: vec3f = walls(origin.xz-center);
        var ends: vec3f = (0.216506351*side-diff)*inv;
        var endT: f32 = min(ends.x,min(ends.y,ends.z));
        var shape: vec4f = pillar(center);
        var tilt: vec2f = vec2f(shape.w-0.51,fract(shape.w*9.71)-0.5)*1.93;
        var angle: f32 = d.y-dot(tilt,d.xz);
        var a: f32 = (shape.y-origin.y)*vy;
        var top: f32 = shape.x-origin.y+dot(tilt,origin.xz-center);
        var b: f32 = top*(2.0*step(0.0,angle)-1.0)/max(abs(angle),0.000001);
        var floorT: f32 = nearT;
        var ceilT: f32 = min(limit,endT);
        if (d.y>=0.0) { floorT=max(floorT,a); } else { ceilT=min(ceilT,a); }
        if (angle>=0.0) { ceilT=min(ceilT,b); } else { floorT=max(floorT,b); }
        if (shape.x>shape.y && shape.x> -1.61 && floorT<ceilT) {
            var first: vec3f = (-shape.z*side-diff)*inv;
            var last: vec3f = (shape.z*side-diff)*inv;
            var faceT: f32 = max(floorT,max(first.x,max(first.y,first.z)));
            var next: f32 = min(ceilT,min(last.x,min(last.y,last.z)));
            if (faceT>=next) { faceT=limit; }
            var shoulder: f32 = (top-0.27-0.59*shape.w)*(2.0*step(0.0,angle)-1.0)/max(abs(angle),0.000001);
            var start: f32 = floorT;
            var stop: f32 = min(ceilT,shoulder);
            if (angle<0.0) { start = max(floorT,shoulder); stop = ceilT; }
            if (start<stop) { faceT=min(faceT,start); }
            if (faceT<limit) { return vec4f(faceT,center,shape.w); }
        }
        if (ends.x<=min(ends.y,ends.z)) {
            center.x += 0.433012702*side.x;
        } else if (ends.y<=ends.z) {
            center += vec2f(0.216506351,0.375)*side.y;
        } else {
            center += vec2f(-0.216506351,0.375)*side.z;
        }
        nearT = max(nearT,endT);
    }
    return vec4f(bound,0.0,0.0,-1.0);
}
fn lattice(p: vec2f) -> vec2f { return vec2f(192.0,0.0)+p*12.0; }
// The swell lies down with the distance.
fn swellAt(far: f32) -> f32 {
    if (!moved) { return 1.0; }
    return mix(1.0,1.0-smoothstep(24.0,35.0,far),viewShift);
}

// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
fn hill(eye: vec3f, ray: vec3f, limit: f32, miss: f32, wrapped: bool) -> f32 {
    var origin: vec2f = lattice(eye.xz);
    var velocity: vec2f = ray.xz/0.08333333333;
    var dir: vec2f = step(vec2f(0.0),velocity);
    var inv: vec2f = (dir*2.0-vec2f(1.0))/max(abs(velocity),vec2f(0.0000001));
    var span: f32 = min(35.39/max(0.1,ray.z),limit);
    var a: f32 = (eye.y-1.19)/max(0.000001,-ray.y);
    var checkTo: f32 = 0.0;
    var calm: f32 = 1.0;
    var level_: f32 = 1.0;
    if (wrapped) {
        // The map repeats both ways along the channel.
        level_ = length(ray.xz)/sight(eye);
        a = max(0.0,a);
        span = mix(span,min(limit,35.39/max(0.0001,level_)),viewShift);
        if (origin.x<0.0) { a = max(a,0.001-origin.x*inv.x); }
        if (origin.x>=383.0) { a = max(a,0.001+(382.99-origin.x)*inv.x); }
        // Outside it the open sea lies flat, and the eye may meet that first.
        if ((origin.x<0.0 && velocity.x<=0.0) || (origin.x>=383.0 && velocity.x>=0.0) || (a>miss && (origin.x<0.0 || origin.x>=383.0))) { return miss; }
    }
    for (var k: i32 = 0; k<417; k++) {
        if (a>=span) { break; }
        var h: f32 = eye.y+ray.y*a;

        var g: vec2f = origin+velocity*(a+0.000015);
        if (g.x<0.0 || g.x>=383.0) { break; }
        if ((g.y<0.0 || g.y>=431.0) && !wrapped) { break; }
        if (a>=checkTo-0.000001) {
            var tile: vec2f = floor(g*0.125);
            var boundary: vec2f = ((tile+dir)*8.0-origin)*inv;
            // A ray along a grid line must not wait at it.
            if (wrapped) { boundary += step(boundary,vec2f(a+0.00003*viewShift))*8.0*abs(inv); }
            checkTo = min(span,min(boundary.x,boundary.y));
            var block: vec2i = vec2i(tile);
            if (wrapped) { block.y = i32(wrapMod(tile.y,54.0)); }
            var ceiling: f32 = textureLoad(peakTex,block,0).x;
            if (wrapped) {
                if (block.y==53) { ceiling = max(ceiling,textureLoad(peakTex,vec2i(block.x,0),0).x); }
                ceiling = max(ceiling,0.0);
            }
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var next: vec2f = (cell+dir-origin)*inv;
        if (wrapped) { next += step(next,vec2f(a+0.00003*viewShift))*abs(inv); }
        var b: f32 = min(span,min(next.x,next.y));
        var i: vec2i = vec2i(cell);
        var j: vec2i = i+vec2i(0,1);
        if (wrapped) {
            i.y = i32(wrapMod(cell.y,432.0));
            j.y = i32(wrapMod(cell.y+1.0,432.0));
            calm = swellAt(a*level_);
        }
        var h00: f32 = calm*textureLoad(soilTex,i,0).x;
        var h10: f32 = calm*textureLoad(soilTex,i+vec2i(1,0),0).x;
        var h01: f32 = calm*textureLoad(soilTex,j,0).x;
        var h11: f32 = calm*textureLoad(soilTex,j+vec2i(1,0),0).x;
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            var uv: vec2f = origin+velocity*a-cell;
            var sl: vec2f = vec2f(h10-h00,h01-h00);
            var twist: f32 = h00-h10-h01+h11;
            var c: f32 = h-h00-dot(uv,sl)-twist*uv.x*uv.y;
            if (c<=0.0) { return a; }
            var m: f32 = ray.y-dot(velocity,sl)-twist*dot(uv,velocity.yx);
            var q: f32 = -twist*velocity.x*velocity.y;
            var disc: f32 = m*m-4.0*q*c;
            if (disc>=0.0) {
                var denom: f32 = sqrt(disc)-m;
                if (denom>0.0000001) {
                    var root: f32 = a+2.0*c/denom;
                    if (root<=b) { return root; }
                }
            }
        }
        a = max(a+0.00001,b);
    }
    if (wrapped) { return miss; }
    return limit-12.0;
}
fn ocean(eye: vec3f, ray: vec3f, shift: f32) -> f32 {
    var local: vec3f = vec3f(eye.xy,eye.z-shift);
    if (ray.y>=0.0) {
        // Between the waves a crest can stand above the eye.
        if (moved && eye.y<1.19) { return hill(local,ray,(1.19-eye.y)/max(0.0001,ray.y),10000.0,true); }
        if (moved) { return 10000.0; }
        return 4096.0;
    }
    var level: f32 = eye.y/(-ray.y);
    if (moved && eye.y<1.19) { return hill(local,ray,(eye.y+1.19)/(-ray.y),max(0.0,level),true); }
    // Specialize the inner cell walk before entering the water grid.
    if (!moved) { return hill(local,ray,level+12.0,level,false); }
    return hill(local,ray,level+12.0,level,true);
}
fn seaPatch(q: vec2f) -> vec4f {
    var cell: vec2i = vec2i(q);
    var next: vec2i = cell+vec2i(0,1);
    if (next.y>431) { next.y = 0; }
    var f: vec2f = fract(q);
    var a: vec4f = textureLoad(soilTex,cell,0);
    var b: vec4f = textureLoad(soilTex,cell+vec2i(1,0),0);
    var c: vec4f = textureLoad(soilTex,next,0);
    var d: vec4f = textureLoad(soilTex,next+vec2i(1,0),0);
    return mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
}
fn seaData(p: vec2f) -> vec4f {
    var uv: vec2f = lattice(p);
    var edge: vec2f = clamp(uv,vec2f(0.0),vec2f(382.999,430.999));
    if (!moved || (uv.x==edge.x && uv.y==edge.y)) { return seaPatch(edge); }
    // Blend the two heights, never the addresses on opposite shores.
    var q: vec2f = lattice(vec2f(16.0-abs(wrapMod(p.x+16.0,64.0)-32.0),p.y));
    q = vec2f(clamp(q.x,0.0,382.999),min(wrapMod(q.y,432.0),431.999));
    var swellData: vec4f = seaPatch(q);
    var weight: f32 = viewShift;
    if (weight>=1.0) { return swellData; }
    return mix(seaPatch(edge),swellData,weight);
}
fn oceanLight(eye: vec3f, p: vec3f, ray: vec3f, range: f32, shift: f32, t: f32) -> vec3f {
    var depth: f32 = range/sight(eye);
    var local: vec2f = vec2f(p.x,p.z-shift);
    var h: vec4f = seaData(local);
    var calm: f32 = swellAt(length(p.xz-eye.xz)/sight(eye));
    h.x *= calm;
    var lull: f32 = 0.0;
    if (moved && eye.y>4.5) {
        // From above, groups of crests stand out from the regular swell.
        var group: f32 = 0.61*noise2Z(p.xz*vec2f(0.071,3.0/36.0),3.0)+0.39*noise2Z(p.xz*vec2f(0.19,7.0/36.0),7.0);
        lull = viewShift*smoothstep(4.5,15.0,eye.y)*(1.0-smoothstep(0.31,0.71,group));
        h.x -= 0.61*lull;
        h.w -= 0.83*lull;
    }
    var off: vec2f = vec2f(0.059,0.0);
    var slope: vec2f = vec2f(seaData(local-off).x-seaData(local+off).x,seaData(local-off.yx).x-seaData(local+off.yx).x)/0.118*calm*(1.0-0.57*lull);
    var a: vec2f = vec2f(0.23*sin(t),0.41*cos(t));
    var lace: f32 = fbm3Z(vec2f(p.x*2.61,p.z*2.5)+a+vec2f(0.31*h.x),90.0);
    var fine: f32 = noise2Z(vec2f(p.x*6.8+lace*1.91,p.z*7.0-lace*1.13),252.0);
    var web: f32 = noise2Z(vec2f(p.x*14.0-fine*1.47,p.z*14.0)+a,504.0);
    var grains: f32 = noise2Z(p.xz*39.0+vec2f(fine)+a,1404.0);
    slope += vec2f(lace+0.49*web-0.721,fine+0.39*grains-0.693)*(0.41+0.34*uniforms.swell);
    var n: vec3f = normalize(vec3f(slope.x,1.0,slope.y));
    var refl: vec3f = reflect(ray,n);
    var fresnel: f32 = 0.089+0.371*pow(1.0-sat(dot(n,-ray)),4.1);
    var albedo: vec3f = mix(vec3f(0.007,0.019,0.027),vec3f(0.014,0.087,0.092),smoothstep(0.09,0.51,h.x));
    var sky: vec3f = skyTone(refl)*(0.41+0.41*lace);
    var coast: f32 = 1.0-smoothstep(2.71,7.71,abs(p.x+refl.x*3.1-centerX(p.z)));
    var offing: f32 = 0.0;
    if (moved) {
        // Outside the rocks the sea lies open to the sky again.
        offing = viewShift*smoothstep(12.9,17.3,abs(p.x)+3.1*(lace-0.5)+5.7*(noise2Z(p.xz*vec2f(0.37,16.0/36.0),16.0)-0.5));
        coast = max(coast,offing);
    }
    var color: vec3f = mix(albedo,sky,fresnel*(0.19+0.81*coast));
    var sun: vec3f = normalize(vec3f(0.14,0.121,1.0));
    var blaze: f32 = pow(sat(dot(refl,sun)),28.0)*(0.29+0.67*grains);
    color += vec3f(0.271,0.241,0.211)*blaze*uniforms.horizonBreak*coast*(1.0-0.83*lull);
    var side: f32 = 2.0*step(0.0,p.x)-1.0;
    var x: f32 = abs(p.x-centerX(p.z));
    var z: f32 = wrapMod(p.z-13.11-side*1.37+18.0,36.0)-18.0;
    var arch: f32 = length(vec2f(x-5.1-0.57*side,z))-1.13;
    var ledge: f32 = 7.6+1.13*sin(p.z*TAU/36.0+side*1.27)-x;
    var nearRock: f32 = min(ledge,arch);
    var edge: f32 = 0.0;
    if (x>2.51 && abs(p.x)<14.0 && depth<31.0) {
        var u: vec2f = tilted(p).xz;
        for (var k: i32 = 0; k<7; k++) {
            var theta: f32 = f32(k)*2.39996;
            var r: f32 = 0.147+0.21*f32(k);
            var pos: vec2f = columnAt(u+r*vec2f(cos(theta),sin(theta)));
            var shelf: vec4f = pillar(pos);
            edge += smoothstep(-0.29,0.17,shelf.x-p.y)*step(shelf.y,p.y+0.47)*(0.53-0.27*r);
        }
    }
    var white: f32 = 1.0-smoothstep(0.0,2.31,nearRock+0.87*(lace-0.5));
    edge *= 1.0-smoothstep(27.0,31.0,depth);
    white = sat(white*0.79*(1.0-offing)+edge);
    var filament: f32 = 1.0-smoothstep(0.013,0.081,abs(lace+0.39*fine+0.17*web+0.131*grains-0.89));
    var foam: f32 = white*(0.39+0.79*filament+0.41*web);
    foam += smoothstep(0.51,1.01,h.w+0.67*(fine-0.47))*(0.11+0.81*filament);
    foam += 0.51*filament*smoothstep(0.47,0.89,lace+0.31*web);
    foam *= (0.36+0.69*uniforms.spray+0.37*grains);
    var froth: vec3f = vec3f(0.317,0.411,0.49)*(0.51+0.49*n.y)*(0.47+0.63*web);
    color = mix(color,froth,sat(foam));
    var farMix: f32 = smoothstep(19.0,47.0,depth);
    return mix(color,vec3f(0.131,0.159,0.19)*(0.81+0.39*lace),farMix);
}

fn rockLight(p: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    var u: vec2f = tilted(p).xz-hit.yz;
    var f: vec3f = walls(u);
    var g: vec3f = abs(f);
    var data: vec4f = pillar(hit.yz);
    var radius: f32 = data.z;
    var tilt: vec2f = vec2f(hit.w-0.51,fract(hit.w*9.71)-0.5)*1.93;
    var crest: f32 = data.x+dot(tilt,u);
    var shoulder: f32 = crest-0.27-0.59*hit.w;
    if (p.y<shoulder-0.0001) { radius=0.216506351; }
    var side: vec3f = 2.0*step(vec3f(0.0),f)-vec3f(1.0);
    var weight: vec3f = max(g-vec3f(radius-0.021),vec3f(0.0))*side;
    var across: vec2f = vec2f(weight.x+0.5*(weight.y-weight.z),0.8660254*(weight.y+weight.z));
    var up: f32 = max(0.0,0.026-crest+p.y)-max(0.0,0.02+data.y-p.y);
    if (max(g.x,max(g.y,g.z))>data.z+0.002) { up += max(0.0,0.026-abs(shoulder-p.y)); }
    across -= tilt*max(0.0,up);
    var face: vec3f = vec3f(across.x,up+dot(across,vec2f(0.103,-0.073)),across.y);
    var n: vec3f = normalize(face-ray*0.000001);
    var z: f32 = wrapMod(hit.z,36.0);
    var base: vec2f = vec2f(u.x+0.81*u.y+hit.w*12.0,p.y+0.26*u.x-0.41*u.y);
    if (n.y>0.67) { base = u+vec2f(hit.w*63.0); }
    var stria: f32 = fbm4(base*vec2f(29.41,3.11));
    var flake: f32 = fbm4(base*vec2f(8.71,19.01)+vec2f(stria*0.39));
    var grain: f32 = noise2(base*131.1);
    var band: f32 = p.y*1.137+0.17*p.x+0.12*z+0.097*flake+0.31*hit.w;
    var joint: f32 = abs(fract(band)-0.5);
    var crack: f32 = smoothstep(0.003,0.059,joint);
    var ore: f32 = sat(0.31*hit.w+0.611*stria+0.51*flake);
    var albedo: vec3f = mix(vec3f(0.004,0.006,0.009),vec3f(0.161,0.143,0.13),sq(ore));
    albedo *= (0.23+1.21*flake+0.41*grain)*(0.19+0.81*crack);
    var rough: vec3f = vec3f(stria-0.5,flake-0.5,grain-0.5);
    var normal: vec3f = normalize(n+rough*(0.83+0.69*uniforms.basalt));
    var sun: vec3f = normalize(vec3f(0.23,0.21,1.0));
    var direct: f32 = sat(dot(sun,normal));
    var occlusion: f32 = 0.0;
    for (var j: i32 = 0; j<3; j++) {
        var q: vec2f = hit.yz+vec2f(f32(j-1)*0.81,0.631);
        var h: vec4f = pillar(columnAt(q));
        occlusion += sat(h.x-p.y-0.19)*sat(p.y+0.57-h.y);
    }
    var exposed: f32 = exp(-occlusion*0.39);
    var light: vec3f = vec3f(0.237,0.331,0.457)*(0.71+0.37*n.y);
    light += vec3f(1.49,1.031,0.721)*direct*uniforms.horizonBreak;
    var col: vec3f = albedo*light*(0.31+0.69*exposed);
    var bounce: vec3f = reflect(ray,normal);
    var wet: f32 = (1.0-smoothstep(0.31,3.741,p.y))*(0.261+0.73*stria)+0.13*grain;
    var sheen: f32 = pow(1.0-sat(-dot(normal,ray)),4.0);
    col += skyTone(bounce)*(0.011+0.261*sheen)*wet*sat(bounce.y+0.19)*exposed;
    var splash: f32 = sin(t*5.0+1.0471975512*z+0.83*p.x);
    var run: f32 = fbm3Z(vec2f(base.x*19.0+2.0*flake,base.y*5.91+9.0*fract(uniforms.time)),9.0);
    var fall: f32 = smoothstep(0.33,0.79,run+0.31*stria);
    var spill: f32 = 1.0-smoothstep(0.11,0.79,abs(p.y)+0.37*splash-0.39*stria);
    col += vec3f(0.111,0.153,0.191)*sq(fall)*spill*(0.39+0.79*uniforms.spray);
    return col;
}
fn cloudsAt(uv: vec2f) -> vec3f {
    var dims: vec2f = vec2f(textureDimensions(squallTex,0));
    var q: vec2f = clamp(uv*dims-vec2f(0.5),vec2f(0.0),dims-vec2f(1.001));
    var i: vec2i = vec2i(q);
    var f: vec2f = fract(q);
    var a: vec4f = mix(textureLoad(squallTex,i,0),textureLoad(squallTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(squallTex,i+vec2i(0,1),0),textureLoad(squallTex,i+vec2i(1),0),f.x);
    return mix(a,b,f.y).rgb;
}
// Looking straight at a shore, the surf is one long sheet at its foot.
fn surf(ray: vec3f, eye: vec3f, t: f32, depth: f32) -> f32 {
    var side: f32 = 2.0*step(0.0,ray.x)-1.0;
    var r: f32 = (side*7.41-eye.x)/(side*max(0.000001,abs(ray.x)));
    if (r<=0.0 || r>=min(depth+0.7,24.0)) { return 0.0; }
    var p: vec3f = eye+ray*r;
    if (p.y>=3.13 || p.y<= -0.87) { return 0.0; }
    var burst: f32 = 0.67+0.33*cos(t*4.0+p.z*TAU/9.0+0.37*p.x);
    var shear: f32 = max(0.0,p.y)*0.273;
    var q: vec2f = vec2f(p.y*1.91-0.57*burst+7.0*side,(p.z-shear)*1.5);
    var curl: f32 = noise2Z(q+vec2f(0.31*sin(t),0.0),54.0)-0.5;
    var v: f32 = fbm3Z(q+vec2f(-shear*curl,0.0),54.0);
    var top: f32 = 1.73+0.83*burst+0.679*curl;
    var fringe: f32 = smoothstep(-0.87,-0.17,p.y)*(1.0-smoothstep(top-1.33,top,p.y));
    var feather: f32 = smoothstep(0.0,1.0,depth+0.7-r)*smoothstep(1.1,2.3,r)*(1.0-smoothstep(17.0,23.0,r));
    return 1.7*feather*fringe*smoothstep(0.23,0.69,v)*bell(max(0.0,p.y-0.17)/(0.19+1.13*burst));
}

fn atmosphere(ray: vec3f, eye: vec3f, t: f32, depth: f32, color: vec3f) -> vec3f {
    var col: vec3f = color;
    var rainX: f32 = (ray.x-0.131*ray.y)/ray.z-0.093*sin(t);
    if (moved && ray.z<0.42) {
        // More curtains hang around the horizon, off both quarters.
        var a: f32 = atan2(ray.x,ray.z+0.000001*step(abs(ray.z),0.0000005));
        rainX = mix(9.0,1.17*(abs(a)-2.03)-0.131*ray.y-0.093*sin(t),viewShift);
    }
    var streak: f32 = fbm4(vec2f(rainX*19.1,ray.y*1.51+0.121*cos(t)));
    var rain: f32 = bell(4.91*(rainX+0.19))*smoothstep(0.29,1.11,streak+0.19)*(1.0-smoothstep(0.031,0.219,abs(ray.y-0.07)));
    col = mix(col,vec3f(0.081,0.097,0.131),sat(1.59*uniforms.squall*rain)*smoothstep(26.0,56.0,depth));
    if (abs(ray.y)<0.79 && uniforms.spray>0.0) {
        var layer: f32 = floor(eye.z/2.0);
        var plume: f32 = 0.0;
        var sense: f32 = 1.0;
        var weight: f32 = 1.0;
        if (moved) {
            // The sheets of spray stand on both sides of a turned eye.
            if (ray.z<0.0) { sense = -1.0; layer += 1.0; }
            weight = mix(1.0,smoothstep(0.08,0.33,abs(ray.z)),viewShift);
            plume = surf(ray,eye,t,depth)*(1.0-weight);
        }
        for (var j: i32 = 0; j<13; j++) {
            var z: f32 = (layer+sense*(f32(j)+1.0))*2.0;
            var r: f32 = (z-eye.z)/ray.z;
            if (weight<=0.0) { break; }
            if (r>=depth) { break; }
            var p: vec3f = eye+ray*r;
            if (p.y>=3.13 || p.y<= -0.87) { continue; }
            var dx: f32 = abs(p.x-centerX(z));
            var width: f32 = 7.91+1.13*sin(z*TAU/36.0+(2.0*step(0.0,p.x)-1.0)*1.27);
            var arch: f32 = bell((wrapMod(z+4.89,36.0)-18.0)*0.391);
            var coast: f32 = max(bell((dx-width)*0.991),bell((dx-5.1)*1.11)*arch);
            if (coast<=0.005) { continue; }
            coast *= smoothstep(0.005,0.079,coast);
            var burst: f32 = 0.67+0.33*cos(t*4.0+z*TAU/9.0+0.37*p.x);
            // Wind shears the upwash. Its upper fringe breaks into wisps
            // before the slice bounds, including at the peak of a surge.
            var shear: f32 = max(0.0,p.y)*0.273;
            var q: vec2f = vec2f(p.x*1.731+0.311*cos(t)-shear,p.y*1.91-0.57*burst+wrapMod(z,36.0));
            var curl: f32 = noise2(q*1.731+vec2f(sin(t),cos(t)))-0.5;
            var v: f32 = fbm4(q+vec2f(0.31*curl,-shear*curl));
            var plumeTop: f32 = 1.73+0.83*burst+0.679*curl;
            var fringe: f32 = smoothstep(-0.87,-0.17,p.y)*(1.0-smoothstep(plumeTop-1.33,plumeTop,p.y));
            var feather: f32 = smoothstep(0.0,1.0,depth-r)*smoothstep(1.1,2.3,r)*(1.0-smoothstep(17.0,23.0,r));
            plume += weight*feather*coast*fringe*smoothstep(0.23,0.69,v)*bell(max(0.0,p.y-0.17)/(0.19+1.13*burst));
        }
        col = mix(col,vec3f(0.471,0.537,0.641),1.0-exp(-plume*uniforms.spray*2.67*(1.0-smoothstep(0.591,0.79,abs(ray.y)))));
    }
    return col;
}

// An eye under the water or inside a column.
fn sunk(eye: vec3f, shift: f32) -> bool {
    if (eye.y<1.19 && eye.y<seaData(vec2f(eye.x,eye.z-shift)).x) { return true; }
    var u: vec2f = tilted(eye).xz;
    if (abs(u.x)>15.3) { return false; }
    var center: vec2f = columnAt(u);
    var shape: vec4f = pillar(center);
    var tilt: vec2f = vec2f(shape.w-0.51,fract(shape.w*9.71)-0.5)*1.93;
    return eye.y>shape.y && eye.y<shape.x+dot(tilt,u-center);
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    var t: f32 = TAU*fract(uniforms.time);
    var eye: vec3f = station(t);
    var ray: vec3f = gaze(uv,t);
    var shift: f32 = fract(uniforms.travel)*PERIOD_Z;
    var s: f32 = sight(eye);
    var rise: f32 = 1.0;
    if (moved) {
        // One dark tone under the water and in the rock.
        if (sunk(eye,shift)) { return vec4f(0.006,0.010,0.014,1.0); }
        rise = mix(1.0,max(1.0,eye.y/3.57),viewShift);
    }
    var seaT: f32 = ocean(eye,ray,shift);
    var hit: vec4f = cliff(eye,ray,seaT);
    var sky: vec3f = cloudsAt(uv);
    if (ray.y>0.0) {
        var air: vec2f = ray.xz/(0.18+ray.y);
        var turbulence: f32 = fbm4(air*vec2f(9.17,17.71)+vec2f(0.57*sin(t),0.69*cos(t)));
        var lowCloud: f32 = smoothstep(0.0,0.13,ray.y);
        sky *= 1.0+1.19*(turbulence-0.47)*lowCloud;
        var wisp: f32 = smoothstep(0.61,0.83,turbulence)*bell((ray.y-0.069)*15.7);
        sky = mix(sky,vec3f(0.21,0.211,0.213),wisp*0.47*smoothstep(0.0,0.05,ray.y));
    }
    var col: vec3f = sky;
    if (seaT<207.0*rise && (hit.w<0.0 || hit.x>28.0*s)) { col = mix(oceanLight(eye,eye+seaT*ray,ray,seaT,shift,t),sky,smoothstep(156.0*rise,207.0*rise,seaT)); }
    if (hit.w>=0.0) {
        var rock: vec3f = rockLight(eye+hit.x*ray,ray,hit,t);
        var fog: f32 = 1.0-exp(-max(0.0,hit.x/s-6.1)*(0.0037+0.0057*uniforms.squall));
        var farHaze: f32 = smoothstep(13.0,29.0,hit.x/s);
        var p: vec3f = eye+ray*hit.x;
        var cloud: f32 = fbm3Z(vec2f(0.69*p.x+0.511*p.y+0.141*sin(t),p.z*0.5),18.0);
        var veil: f32 = bell((p.y-1.51+0.61*cloud)*0.51);
        var haze: vec3f = mix(vec3f(0.131,0.151,0.19),vec3f(0.113,0.131,0.161),farHaze);
        haze *= 0.571+0.731*cloud+0.51*veil;
        rock = mix(rock,haze,max(fog,farHaze*(0.451+0.291*cloud+0.209*veil)));
        var fade: f32 = smoothstep(28.0,33.0,hit.x/s);
        col = mix(rock,col,fade);
    }
    return vec4f(atmosphere(ray,eye,t,hit.x,col),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
