// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    surf: f32,
    foam: f32,
    basalt: f32,
    horizonGlow: f32,
    mist: f32,
    exposure: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldTex: texture_2d<f32>;
@group(0) @binding(2) var grainTex: texture_2d<f32>;
@group(0) @binding(3) var cloudTex: texture_2d<f32>;
@group(0) @binding(4) var crestTex: texture_2d<f32>;
@group(0) @binding(5) var peakTex: texture_2d<f32>;
@group(0) @binding(6) var gateTex: texture_2d<f32>;

@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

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

fn rigBlend() -> f32 {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
    var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var shift: f32 = 0.2*length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

// Continue the inland columns past the edge of the authored plateau.
fn fieldColumn(x: f32) -> f32 {
    if (x<0.0 && rigChanged()) {
        var m: f32 = -x-1.0;
        m -= 16.0*floor(m/16.0);
        return min(m,15.0-m);
    }
    return clamp(x,0.0,47.0);
}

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

fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn course() -> f32 {
    return 48.0*fract(uniforms.travel)-3.2*sin(6.28318530718*fract(uniforms.travel));
}
fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), u.x),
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

// Sweeping black-sand beach centerline curving gently along the sea-cave arcade
fn coveCenterX(pzLin: f32) -> f32 {
    var a: f32 = pzLin * (6.28318530718 / 24.0);
    return 0.72 * sin(a) - 0.24 * cos(2.0 * a + 0.4);
}

fn positionAt(scroll: f32, t: f32) -> vec3f {
    var dx: f32 = coveCenterX(scroll)+1.37*(uniforms.drift-0.5)-0.33;
    return vec3f(dx,1.29+0.044*cos(2.0*t),0.0);
}
// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.
fn cutPatch(h: vec4f, uv: vec2f, vel: vec2f, height: f32, dy: f32, span: f32) -> f32 {
    if (min(height,height+dy*span)>max(max(h.x,h.y),max(h.z,h.w))) { return 100.0; }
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
    var origin: vec2f = (eye.xz+vec2f(9.0,scroll))*12.0;
    var velocity: vec2f = ray.xz*12.0;
    var dir: vec2f = step(vec2f(0.0),velocity);
    var inv: vec2f = (dir*2.0-vec2f(1.0))/max(abs(velocity),vec2f(0.0000001));
    var span: f32 = min(36.0,limit);
    var a: f32 = max(0.0,(eye.y-0.184)/max(0.000001,-ray.y));
    if (origin.x<0.0 && velocity.x>0.0) { a = max(a,-origin.x/velocity.x); }
    if (origin.x>=512.0 && velocity.x<0.0) { a = max(a,(512.0-origin.x)/velocity.x); }
    var checkTo: f32 = 0.0;
    var steps: i32 = 184;
    if (rigChanged()) { steps = 624; }
    for (var k: i32 = 0; k<steps; k++) {
        if (a>=span) { break; }
        var h: f32 = eye.y+ray.y*a;
        var g: vec2f = origin+velocity*(a+0.00002);
        if (g.x<0.0 || g.x>=512.0) { break; }
        if (a>=checkTo-0.000001) {
            var tile: vec2f = floor(g*0.125);
            var boundary: vec2f = ((tile+dir)*8.0-origin)*inv;
            checkTo = min(span,min(boundary.x,boundary.y));
            var ceiling: f32 = textureLoad(peakTex,vec2i(i32(tile.x),(i32(tile.y)%72+72)%72),0).x;
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.000015,checkTo);
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var next: vec2f = (cell+dir-origin)*inv;
        var b: f32 = min(span,min(next.x,next.y));
        var i: vec2i = vec2i(i32(cell.x),(i32(cell.y)%576+576)%576);
        var uv: vec2f = origin+velocity*a-cell;
        var beach: f32 = cutPatch(textureLoad(crestTex,i+vec2i(0,576),0),uv,velocity,h,ray.y,b-a);
        var sea: f32 = cutPatch(textureLoad(crestTex,i,0),uv,velocity,h,ray.y,b-a);
        if (min(beach,sea)<99.0) { return vec2f(a+min(sea,beach),step(sea,beach)); }
        a = max(a+0.000015,b);
    }
    return vec2f(100.0,0.0);
}

fn heightAt(p: vec2f, zScroll: f32, band: i32) -> f32 {
    var q: vec2f = (p+vec2f(9.0,zScroll))*12.0;
    q.x = clamp(q.x,0.0,511.999);
    q.y = wrapMod(q.y,576.0);
    var h: vec4f = textureLoad(crestTex,vec2i(q)+vec2i(0,band),0);
    var f: vec2f = fract(q);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
fn surfHeight(xz: vec2f, scroll: f32) -> f32 { return heightAt(xz,scroll,0); }
fn beachHeight(xz: vec2f, scroll: f32) -> f32 { return heightAt(xz,scroll,576); }
fn tilt() -> vec2f { return vec2f(0.091,-0.057); }

fn cellOf(p: vec2f) -> vec2f {
    var stride: vec2f = vec2f(0.577350269,1.0);
    var a: vec2f = floor(p/stride+vec2f(0.5))*stride;
    var b: vec2f = (floor(p/stride)+vec2f(0.5))*stride;
    if (dot(p-b,p-b)<dot(p-a,p-a)) { return b; }
    return a;
}

fn stone(c: vec2f) -> vec4f {
    var row: f32 = round(c.y*2.0);
    var col: f32 = round(c.x*1.732050808-fract(row*0.5))+24.0;
    return textureLoad(fieldTex,vec2i(vec2f(fieldColumn(col),row-96.0*floor(row/96.0))),0);
}

fn dip(key: f32) -> vec2f {
    return (vec2f(key,fract(key*19.43))-vec2f(0.5))*0.91;
}

fn axes(q: vec2f) -> vec3f {
    return vec3f(q.x,0.5*q.x+0.866025404*q.y,-0.5*q.x+0.866025404*q.y);
}

// Clip the inset prism with a second set of bevels. The chip depth
// varies with the stress of each fracture and falls off below its lip.
fn facetCut(q: vec2f, d: vec2f, s: vec2f, y: f32, v: f32, bottom: f32, topY: f32, key: f32, beginT: f32, endT: f32) -> vec4f {
    var topN: vec3f = vec3f(s.x,1.0+dot(s,tilt()),s.y);
    var a: f32 = beginT;
    var b: f32 = endT;
    var normal: vec3f = -(2.0*step(0.0,v)-1.0)*topN;
    if (abs(v)>0.000001) {
        var roof: f32 = (topY-y)/v;
        var floorT: f32 = (bottom-y)/v;
        a = max(a,min(roof,floorT));
        b = min(b,max(roof,floorT));
    } else if (y<bottom || y>topY) {
        return vec4f(0.0,0.0,0.0,100.0);
    }
    if (a>b) { return vec4f(0.0,0.0,0.0,100.0); }
    var r: f32 = 0.288-0.033*key;
    var depth: f32 = 0.029+0.093*fract(key*71.11);
    // Clip all side planes together. Only enter the bevel solver if
    // the first point is actually cut away by an oblique end face.
    var oriented: vec3f = axes(d);
    var speed: vec3f = max(abs(oriented),vec3f(0.0000001));
    var lines: vec3f = axes(q);
    var advance: vec3f = lines*(2.0*step(vec3f(0.0),oriented)-vec3f(1.0));
    var nearT: vec3f = (-vec3f(r)-advance)/speed;
    var farT: vec3f = (vec3f(r)-advance)/speed;
    var sideT: f32 = max(nearT.x,max(nearT.y,nearT.z));
    b = min(b,min(farT.x,min(farT.y,farT.z)));
    if (max(sideT,a)>b || (abs(oriented.x)<1e-7 && abs(lines.x)>r)
        || (abs(oriented.y)<1e-7 && abs(lines.y)>r)
        || (abs(oriented.z)<1e-7 && abs(lines.z)>r)) {
        return vec4f(0.0,0.0,0.0,100.0);
    }
    if (sideT>a) {
        var n: vec2f = vec2f(-(2.0*step(0.0,oriented.x)-1.0),0.0);
        if (nearT.y>nearT.x) { n = vec2f(0.5,0.866025404)*(-(2.0*step(0.0,oriented.y)-1.0)); }
        if (nearT.z>max(nearT.x,nearT.y)) { n = vec2f(-0.5,0.866025404)*(-(2.0*step(0.0,oriented.z)-1.0)); }
        normal = vec3f(n.x,dot(n,tilt()),n.y);
        a = sideT;
    }
    var cutSlope: f32 = 0.61+0.79*fract(key*37.09);
    var atY: f32 = y+a*v;
    var lateral: vec3f = abs(lines+a*oriented);
    var edge: f32 = max(lateral.x,max(lateral.y,lateral.z));
    if (edge<=r-depth+cutSlope*min(topY-atY,atY-bottom)) {
        return vec4f(normalize(normal),a);
    }
    for (var j: i32 = 0; j<3; j++) {
        var axis: vec2f = vec2f(1.0,0.0);
        if (j==1) { axis = vec2f(0.5,0.866025404); }
        if (j==2) { axis = vec2f(-0.5,0.866025404); }
        var side: vec3f = vec3f(axis.x,dot(axis,tilt()),axis.y);
        var o: f32 = dot(q,axis);
        var u: f32 = dot(d,axis);
        for (var i: i32 = 1; i<3; i++) {
            var dist: f32 = y-topY;
            var dy: f32 = v;
            var cap: vec3f = topN;
            if (i==2) { dist = bottom-y; dy = -v; cap = -topN; }
            var bevel: f32 = cutSlope;
            var intercept: f32 = r-depth-bevel*dist;
            var nearV: f32 = -abs(u)+bevel*dy;
            var farV: f32 = abs(u)+bevel*dy;
            var nearD: f32 = intercept+(2.0*step(0.0,u)-1.0)*o;
            var farD: f32 = intercept-(2.0*step(0.0,u)-1.0)*o;
            if (nearV<0.0) {
                var ta: f32 = nearD/nearV;
                if (ta>a) { a = ta; normal = cap*bevel-side*(2.0*step(0.0,u)-1.0); }
            } else { b = min(b,nearD/max(0.000001,nearV)); }
            if (farV>0.0) { b = min(b,farD/farV); }
            else {
                var tb: f32 = farD/min(-0.000001,farV);
                if (tb>a) { a = tb; normal = cap*bevel+side*(2.0*step(0.0,u)-1.0); }
            }
        }
    }
    if (b>=a) { return vec4f(normalize(normal),a); }
    return vec4f(0.0,0.0,0.0,100.0);
}

// A stack of separately fractured column drums. Use a common joint slope
// for contiguous faces and test them in front-to-back ray order.
fn fractured(q: vec2f, d: vec2f, s: vec2f, y: f32, v: f32, bottom: f32, topY: f32, key: f32, beginT: f32, endT: f32) -> vec4f {
    var pitch: f32 = 0.62+1.29*fract(49.36*key);
    var dir: f32 = 2.0*step(0.0,v)-1.0;
    var band: f32 = floor((y+beginT*v)/pitch+key);
    // A steep ray can enter this cell several joints above or below the rock.
    if (rigChanged()) {
        if (dir>0.0) { band = max(band,floor(bottom/pitch+key)); }
        else { band = min(band,floor(topY/pitch+key)); }
    }
    for (var k: i32 = 0; k<6; k++) {
        var base: f32 = (band-key)*pitch;
        var j: f32 = fract(key*91.87+band*0.391);
        var lo: f32 = max(bottom,base+0.004);
        var hi: f32 = min(topY,base+pitch-0.003);
        if (hi>lo) {
            var h: vec4f = facetCut(q,d,s,y,v,lo,hi,j,beginT,endT);
            if (h.w<99.0) { return h; }
        }
        if ((band+0.5+0.5*dir-key)*pitch*dir>=(y+endT*v)*dir) { break; }
        band += dir;
    }
    return vec4f(0.0,0.0,0.0,100.0);
}

// Walk actual prism boundaries in sheared coordinates. Within a cell,
// intersect the two oblique fault planes and the independent lower ledge.
fn traceRift(eye: vec3f, ray: vec3f, limit: f32, scroll: f32) -> vec4f {
    var e: vec2f = eye.xz+vec2f(0.0,scroll)+tilt()*eye.y;
    var d: vec2f = ray.xz+tilt()*ray.y;
    var speed: f32 = length(d);
    var at: f32 = 0.0001;
    var stopT: f32 = limit;
    if (speed>0.001 && abs(ray.y)<1.999*speed) {
        var angle: f32 = atan2(d.x,d.y)*0.159154943+0.5;
        var tile: vec2f = vec2f(fract(angle)*256.0,64.0+32.0*ray.y/speed);
        var bound: vec2f = textureLoad(gateTex,vec2i(tile),0).xy;
        at = max(at,(bound.x-0.001)/speed);
        stopT = min(limit,(bound.y+0.001)/speed);
    }
    var c: vec2f = cellOf(e+d*at);
    var facing: vec3f = (2.0*step(vec3f(0.0),axes(d))-vec3f(1.0));
    var inv: vec3f = vec3f(1.0)/max(abs(axes(d)),vec3f(0.000001));
    var face: vec2f = vec2f(0.0);
    for (var i: i32 = 0; i<112; i++) {
        if (rigChanged()) {
            if (at>=stopT || (c.x>13.2 && d.x>=0.0) || (ray.y>=0.0 && eye.y+at*ray.y>12.61)) { break; }
        } else if (at>=stopT || abs(c.x)>13.2 || eye.y+at*ray.y>12.61) { break; }
        var q: vec2f = e-c;
        var ends: vec3f = (vec3f(0.288675135)-facing*axes(q))*inv;
        var farT: f32 = min(ends.x,min(ends.y,ends.z));
        var k: vec4f = stone(c);
        if (c.x<=13.2 && (k.y> -1.0 || k.z> -0.67)) {
            var s: vec2f = dip(k.w);
            var y: f32 = eye.y+dot(q,s);
            var v: f32 = ray.y+dot(d,s);
            var here: f32 = y+at*v;
            var nextY: f32 = y+farT*v;
            var cut: vec4f = vec4f(0.0,0.0,0.0,100.0);
            if (max(here,nextY)>=k.x && min(here,nextY)<=k.y) {
                cut = fractured(q,d,s,y,v,k.x,k.y,k.w,at,min(limit,farT));
            }
            if (min(here,nextY)<=k.z && k.z> -0.67) {
                var toe: vec4f = fractured(q,d,s,y,v,-4.0,k.z,k.w,at,min(limit,farT));
                if (toe.w<cut.w) { cut = toe; }
            }
            if (cut.w<99.0) { return cut; }
        }
        face = -vec2f(1.0,0.0)*facing.x;
        if (ends.y<ends.x) { face = -vec2f(0.5,0.866025404)*facing.y; }
        if (ends.z<min(ends.x,ends.y)) { face = -vec2f(-0.5,0.866025404)*facing.z; }
        c -= face*0.577350269;
        at = farT;
    }
    return vec4f(0.0,0.0,0.0,100.0);
}

fn clearance(p: vec3f) -> f32 {
    var q: vec2f = p.xz+tilt()*p.y;
    var c: vec2f = cellOf(q);
    var k: vec4f = stone(c);
    var y: f32 = p.y+dot(q-c,dip(k.w));
    return min(y-k.z,max(y-k.y,k.x-y));
}

// Foam and wet sand span multiple joints. Blend visibility at the three
// surrounding column centres so their cell boundaries cannot print on the water.
fn contactAt(c: vec2f, height: f32, interval: vec2f) -> f32 {
    var k: vec4f = stone(c);
    return smoothstep(interval.x,interval.y,min(height-k.z,max(height-k.y,k.x-height)));
}

fn contactVisibility(q: vec3f, interval: vec2f) -> f32 {
    var xAxis: vec2f = vec2f(0.577350269,0.0);
    var zAxis: vec2f = vec2f(0.288675135,0.5);
    var xz: vec2f = q.xz+tilt()*q.y;
    var f: vec2f = fract(vec2f(xz.x*1.732050808-xz.y,xz.y*2.0));
    var side: f32 = 1.0;
    if (f.x+f.y>1.0) { f = vec2f(1.0)-f; side = -1.0; }
    var c: vec2f = xz-side*(xAxis*f.x+zAxis*f.y);
    var a: f32 = contactAt(c,q.y,interval);
    var b: f32 = contactAt(c+xAxis*side,q.y,interval);
    var h: f32 = contactAt(c+zAxis*side,q.y,interval);
    return a+(b-a)*f.x+(h-a)*f.y;
}

fn reflectionAperture(p: vec3f, l: vec3f) -> f32 {
    var visibility: f32 = 1.0;
    for (var i: i32 = 0; i<8; i++) {
        var d: f32 = 0.39+f32(i)*(0.21+0.161*f32(i));
        var q: vec3f = p+d*l;
        var w: f32 = 0.39+0.19*d;
        var light: f32 = contactVisibility(q,vec2f(-w,w));
        visibility = min(visibility,light);
    }
    return 0.053+0.947*smoothstep(0.04,0.97,visibility);
}

// Integrate penumbra through the opening, including the broken rim.
fn opening(p: vec3f, l: vec3f) -> f32 {
    var shadow: f32 = 1.0;
    for (var i: i32 = 0; i<9; i++) {
        var d: f32 = 0.19+f32(i)*(0.25+f32(i)*0.127);
        var q: vec3f = p+d*l;
        var w: f32 = 0.04+0.084*d;
        shadow = min(shadow,smoothstep(-w,w,clearance(q)));
    }
    return shadow;
}

fn mineral(p: vec2f) -> vec4f {
    var q: vec2f = abs(fract(p*0.5)*2.0-vec2f(1.0))*574.999;
    var i: vec2i = vec2i(q);
    var f: vec2f = fract(q);
    return mix(mix(textureLoad(grainTex,i,0),textureLoad(grainTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(grainTex,i+vec2i(0,1),0),textureLoad(grainTex,i+vec2i(1,1),0),f.x),f.y);
}

fn stormAt(az: f32, elevation: f32) -> vec3f {
    var q: vec2f = clamp(vec2f((az/3.6+0.5)*576.0,max(elevation+0.023*(1.0-smoothstep(0.7,0.94,elevation)*rigBlend()),0.0)*208.0)-vec2f(0.5),vec2f(-224.0,0.0),vec2f(798.99,206.99));
    // Invert the upper rows of the sky map. The stable quadratic root
    // converges to the final texel centre at the pole.
    if (rigChanged() && elevation>0.67) {
        let bend: f32 = rigBlend();
        let h: f32 = elevation+0.023*(1.0-smoothstep(0.7,0.94,elevation)*bend);
        if (h>0.7) {
            let s: f32 = clamp((1.0-h)/0.3,0.0,1.0);
            let a: f32 = bend*(1.0-s);
            let b: f32 = 1.0-a;
            let u: f32 = 2.0*s/max(1e-8,b+sqrt(b*b+4.0*a*s));
            q.y = min(206.99998,207.5-0.5*bend-(62.4-0.5*bend)*u);
        }
    }
    var uv: vec2i = vec2i(floor(q)) + vec2i(224,0);
    var f: vec2f = fract(q);
    var sky: vec3f = mix(mix(textureLoad(cloudTex,uv,0).rgb,textureLoad(cloudTex,uv+vec2i(1,0),0).rgb,f.x),
        mix(textureLoad(cloudTex,uv+vec2i(0,1),0).rgb,textureLoad(cloudTex,uv+vec2i(1,1),0).rgb,f.x),f.y);
    return sky;
}
fn evalCoveSky(rd: vec3f, sun: vec3f) -> vec3f {
    var az: f32 = atan2(rd.x,max(rd.z,0.00001));
    var sky: vec3f = stormAt(az,rd.y);
    if (rigChanged() && rd.z<0.00001) {
        var around: f32 = 0.0;
        if (dot(rd.xz,rd.xz)>1e-16) { around = atan2(rd.x,rd.z); }
        sky = mix(sky,stormAt(around,rd.y),rigBlend());
        az = around;
    }
    var solar: f32 = exp(-sq(length(rd-sun)*88.0));
    // Small breaks in the distant shelf stay sharp above the waterline.
    var slit: f32 = exp(-sq((rd.y-0.018)*184.0)-sq((az-0.569)*7.8));
    var shimmer: f32 = 0.0;
    if (slit>0.0002) {
        var qSun: vec2f = vec2f(0.891*az+0.048*sin(6.28318530718*fract(uniforms.time)),5.17*rd.y);
        shimmer = slit*smoothstep(0.34,0.63,mineral(qSun).x);
    }
    return sky+(vec3f(3.0,2.06,1.1)*solar+vec3f(8.27,4.11,0.66)*shimmer)*uniforms.horizonGlow;
}

// Nested fluted talus and jointed spires. Heights are measured from
// the sea at the stack, in units of the distance to its axis.
fn crag(p: vec3f, needle: f32) -> f32 {
    var h: f32 = max(0.0,p.y);
    var q: vec2f = p.xz+vec2f(0.085*h,0.0);
    var flute: f32 = noise2(vec2f(q.x-q.y*0.59,h*0.23)*163.0)-0.5;
    var shelf: f32 = noise2(vec2f(q.x+q.y,h)*78.0)-0.5;
    var notch: f32 = noise2(vec2f(q.x-q.y*0.34,h*0.51)*367.0)-0.5;
    var tiltY: f32 = h+0.34*q.x;
    var d: f32 = max(length(q*vec2f(0.89,1.16))-0.043+0.34*h,tiltY-0.045);
    var a: vec2f = q+vec2f(0.013,-0.007);
    var b: vec2f = q+vec2f(-0.009,0.003);
    d = min(d,max(length(a)-0.026+0.239*h,h+0.43*a.x-0.086));
    d = min(d,max(length(b)-0.028+0.219*h,h-0.54*b.x-0.093));
    if (needle>0.5) {
        d = max(length(q)-0.0111+0.071*h,h+0.61*q.x-0.076);
        d = max(d,0.89*h-0.068+abs(q.x-0.002));
        d = min(d,max(length(q-vec2f(0.006,0.004))-0.013+0.21*h,h-0.047));
        d = min(d,length(q)-0.021+0.82*h);
        d += 0.0021*sin(166.0*h+0.21);
    }
    var warp: f32 = 0.0097*flute+0.0051*shelf+0.0037*notch;
    return d+warp*(1.0-0.35*needle);
}
fn offshore(rd: vec3f, sky: vec3f, t: f32) -> vec3f {
    var az: f32 = atan2(rd.x,max(rd.z,0.001));
    if (rigChanged() && rd.z<0.001) { az = atan2(rd.x,rd.z); }
    var bearing: f32 = az+0.021*cos(t);
    var y: f32 = rd.y+0.024;
    var p: vec2f = vec2f(bearing,y);
    var grain: f32 = mineral(p*vec2f(2.93,1.77)).y;
    var color: vec3f = sky;
    if (bearing<0.071) {
        var scar: f32 = fbm(p*17.0)-0.5;
        var stria: f32 = fbm(p*vec2f(131.0,59.0))-0.5;
        var top: f32 = 0.134-0.86*max(0.0,bearing+0.117)+0.047*scar+0.025*stria-0.023;
        top += 0.021*bell((bearing-0.021)*127.0)+0.031*bell((bearing+0.018)*111.0);
        var edge: f32 = smoothstep(-0.001,0.001,top-y)*smoothstep(-0.002,0.001,y);
        var cape: vec3f = vec3f(0.039,0.051,0.069)*(0.42+0.84*grain+0.57*scar+0.84*stria);
        edge *= 1.0-smoothstep(2.63,3.12,abs(az));
        color = mix(color,cape+uniforms.mist*vec3f(0.023,0.034,0.049),edge);
    }
    var needle: f32 = step(0.21,bearing);
    var axis: f32 = mix(0.124,0.314,needle)-0.021*cos(t);
    if (abs(az-axis)>mix(0.063,0.031,needle) || y>0.108) { return color; }
    var ray: vec3f = vec3f(sin(az-axis)*sqrt(1.0-rd.y*rd.y),rd.y,cos(az-axis)*sqrt(1.0-rd.y*rd.y));
    var spray: f32 = exp(-sq(201.0*y))*exp(-sq((az-axis)*mix(16.0,37.0,needle)));
    color = mix(color,vec3f(0.54,0.63,0.76),spray*(0.15+0.48*grain));
    var origin: vec3f = vec3f(0.0,0.024,-1.0);
    var len: f32 = 0.944;
    for (var i: i32 = 0; i<27; i++) {
        if (len>1.053) { break; }
        var q: vec3f = origin+ray*len;
        var dist: f32 = crag(q,needle);
        if (dist<0.00046) {
            var e: vec2f = vec2f(0.00063,0.0);
            var normal: vec3f = normalize(vec3f(crag(q+e.xyy,needle)-dist,crag(q+e.yxy,needle)-dist,crag(q+e.yyx,needle)-dist)+vec3f(0.0,0.0000001,0.0));
            var light: f32 = sat(dot(normal,vec3f(0.83,0.43,0.36)));
            var stoneCol: vec3f = vec3f(0.007,0.014,0.021)*(0.52+0.79*grain+0.42*normal.y)+vec3f(0.061,0.036,0.017)*light*light;
            stoneCol += vec3f(0.046,0.069,0.091)*uniforms.mist;
            var rim: f32 = sat(normal.x)*pow(sat(1.0+dot(ray,normal)),3.0);
            stoneCol += vec3f(0.23,0.123,0.039)*rim+vec3f(0.12,0.15,0.19)*spray*grain;
            var surfLine: f32 = exp(-sq(387.0*q.y))*smoothstep(0.44,0.75,grain);
            stoneCol += vec3f(0.42,0.54,0.67)*surfLine;
            return mix(color,stoneCol,smoothstep(-0.002,0.0006,q.y));
        }
        len += max(0.00036,0.47*dist);
    }
    return color;
}
fn basaltLight(p: vec3f, n: vec3f, ray: vec3f, sun: vec3f, depth: f32) -> vec3f {
    var xz: vec2f = p.xz + tilt() * p.y;
    var c: vec2f = cellOf(xz - n.xz * 0.001);
    var k: vec4f = stone(c);
    var q: vec2f = xz - c;
    var slope: vec2f = dip(k.w);
    var y: f32 = p.y + dot(q, slope);
    var pitch: f32 = 0.62+1.29*fract(49.36*k.w);
    var seam: f32 = pitch*abs(fract(y/pitch+k.w+0.5)-0.5);
    var split: f32 = min(abs(k.z - y), min(abs(k.y - y), abs(k.x - y)));
    split = min(split,seam);
    var h: vec3f = abs(axes(q));
    var lip: f32 = max(max(h.x, h.y), h.z);
    var second: f32 = min(max(h.x, h.y), min(max(h.x, h.z), max(h.z, h.y)));
    var rim: f32 = min(0.285 - second, mix(split, 0.285 - lip, step(0.71, abs(n.y))));

    var axis: vec3f = vec3f(0.0, 1.0, 0.0);
    if (abs(n.y) > 0.61) { axis = vec3f(0.0, 0.0, 1.0); }
    var side: vec3f = normalize(cross(axis, n));
    var up: vec3f = cross(n, side);
    var rel: vec3f = vec3f(q.x, p.y, q.y);
    var uv: vec2f = vec2f(dot(rel, side), dot(rel, up)) + vec2f(9.17, 3.631) * k.w;
    var rock: vec4f = mineral(uv * vec2f(0.169, 0.061));
    var grainUV: vec2f = uv * vec2f(0.393, 0.213);
    var pore: vec4f = mineral(grainUV);
    var streakUV: vec2f = vec2f(uv.x * 0.227 + 0.013 * rock.x + 0.009 * pore.g, uv.y * 0.031);
    var oxide: vec4f = mineral(streakUV);

    var seep: f32 = smoothstep(0.46, 0.68, oxide.x + 0.10 * (rock.y - 0.48));
    var shell: f32 = 1.0 - smoothstep(0.0, 0.13, rock.z * 0.127 + 0.27 * (pore.y - 0.57));
    var band: f32 = y * (0.811 + 0.629 * k.w) + 0.123 * rock.x + 0.061 * pore.y + k.w * 8.31;
    var gap: f32 = abs(fract(band) - 0.5);
    var joint: f32 = smoothstep(0.004, 0.034 + 0.012 * rock.x, gap);

    var chip: f32 = 1.0 - smoothstep(0.0, 0.032, rim - 0.025 * (rock.y - 0.5));

    var size: f32 = min(depth * 0.0014, 0.021);
    var offset: vec2f = vec2f(max(size, 0.0021), 0.0);
    var ex: f32 = mineral(grainUV + offset).y - pore.y;
    var ey: f32 = mineral(grainUV + offset.yx).y - pore.y;
    var sw: f32 = 1.0 - smoothstep(4.0, 23.0, depth);
    var strength: f32 = (0.21 + 0.93 * sw) * (0.55 + 0.75 * uniforms.basalt);

    // Both sides of a rounded hit on the underside belong to the same cap.
    var cap: f32 = step(0.0, y - k.x);
    if (rigChanged()) { cap = mix(cap,step(-0.002, y - k.x),rigBlend()); }
    var bevel: vec3f = axis * mix(-1.0, 1.0, cap) * (-0.16) + side * mix(-1.0, 1.0, step(0.0, dot(side, rel))) * 0.20;
    var erode: f32 = sat((rock.x - 0.37) * 2.8);
    bevel += vec3f(0.26, 0.44, -0.09) * (rock.y - 0.49) * 2.5;
    var normal: vec3f = normalize(n + bevel * (chip + 0.46 * erode) - (side * ex + up * ey) * strength + up * (joint - 1.0) * 0.42);
    var fault: f32 = (0.67 * shell + 0.371 * (1.0 - pore.z)) * sw;
    normal = normalize(normal + (0.44 * side * (oxide.y - 0.39) - 0.34 * up * (rock.y - 0.57)) * fault);

    var plate: vec4f = mineral(uv*vec2f(0.113,0.039)+vec2f(0.64,0.18));
    var fissureN: vec3f = side*(plate.g-0.495)+up*(rock.g-0.491);
    var gouge: f32 = smoothstep(0.29,0.66,0.56*rock.x+0.44*plate.x);
    var columnAge: f32 = smoothstep(0.217,0.811,k.w);
    var flute: f32 = oxide.g-0.49;
    normal = normalize(normal+fissureN*(0.53+1.47*columnAge*gouge)+side*flute*0.811);
    var wet: f32 = sat(0.22 + 0.82 * (1.0 - smoothstep(-0.25, 1.85, y + 0.30 * rock.x)) + 0.34 * rock.x - 0.16 * pore.y + 0.32 * seep * shell);
    var rough: f32 = clamp(0.36 + 0.30 * rock.y + 0.14 * pore.x - 0.34 * wet - 0.08 * chip, 0.095, 0.86);

    var v: vec3f = -ray;
    var r: vec3f = reflect(ray, normal);
    var nv: f32 = sat(dot(normal, v));
    var fresnel: f32 = 0.042 + 0.958 * pow(1.0 - nv, 4.6);
    var exposed: f32 = opening(p + n * 0.12, sun);
    var sky: f32 = smoothstep(-0.12, 1.0, clearance(p + n * 0.27 + vec3f(0.11, 0.58, 0.14)));
    var occl: f32 = 0.53 + 0.68 * sat(0.58 * sky + 0.42 * exposed);

    var light: vec3f = vec3f(0.46, 0.60, 0.74) * (0.44 + 0.56 * normal.y) + vec3f(0.22, 0.34, 0.56) * sat(-normal.x);
    light += vec3f(1.95, 1.28, 0.74) * sat(dot(sun, normal)) * exposed;
    var albedo: vec3f = mix(vec3f(0.014, 0.015, 0.018), vec3f(0.067, 0.059, 0.042), sat(rock.x * 1.48 - 0.42));
    albedo *= vec3f(1.0) + vec3f(0.75, 0.36, 0.06) * (1.0 - wet * 0.6) * seep * shell;

    var bounce: f32 = (0.38 + 0.62 * sat(-normal.y)) * (0.22 + 0.78 * sky);
    light += vec3f(0.22, 0.28, 0.34) * bounce;
    var albedoLit: vec3f = light * albedo * (0.32 + 0.92 * rock.y + 0.24 * chip) * (1.0 - 0.34 * wet);

    var a2: f32 = sq(sq(rough));
    var nh: f32 = sat(dot(normal, normalize(v + sun)));
    var spec: f32 = a2 / (0.008 + sq(nh * nh * (a2 - 1.0) + 1.0));
    var fill: f32 = sat(dot(r, normalize(vec3f(0.21, 0.36, 1.0))));
    var glossy: vec3f = vec3f(0.32, 0.48, 0.68) * (0.009 + 0.31*pow(fill, 10.5) + 0.064 * sat(r.y));
    glossy += vec3f(1.18, 0.82, 0.48) * exposed * (0.055 * spec + 0.42 * pow(sat(dot(r, sun)), 14.0));

    var across: f32 = sat(0.5+0.5*normal.x);
    glossy += mix(vec3f(0.187,0.336,0.543),vec3f(0.464,0.303,0.162),across)*
        (0.19+2.47*chip+0.86*wet)*pow(sat(r.z+0.19*r.x),8.0)*(0.22+0.78*rock.z);
    albedoLit *= (0.72+0.56*plate.x+0.57*gouge)*(0.67+0.33*plate.b);
    var flake: f32 = smoothstep(0.0, 0.12, rock.z + 0.52 * rock.y - 0.41);
    var tideLight: f32 = sat(-n.x*0.8+0.61)*sat(0.9-0.14*y);
    var flash: f32 = pow(sat(dot(r,normalize(vec3f(-0.33,0.48,0.82)))),5.0);
    glossy += vec3f(0.39,0.58,0.81)*tideLight*(0.21+1.77*flash)*(0.19+0.81*rock.z);
    albedoLit += vec3f(0.036,0.041,0.047)*chip*(0.19+0.81*flake)*sat(-n.x)*plate.y;
    albedoLit += vec3f(0.031,0.024,0.017)*sat(n.x)*sat(1.0-normal.y)*rock.y*plate.z;
    var result: vec3f = albedoLit * (0.78 + 0.42 * joint * chip + 0.26 * rock.x)
                + glossy * (0.32 + 0.69 * wet) * min(fresnel, 0.54) * (1.0 - rough * 0.88);
    return result * (0.82 + 0.30 * flake) * occl * (0.47 + 0.53 * joint) * (1.0 - 0.31 * (1.0 - rock.z) * smoothstep(0.29, 0.71, rock.x)) * (0.49 + 0.88 * pore.y);
}

fn shadeSand(p: vec3f, nIn: vec3f, ray: vec3f, zScroll: f32, t: f32, breakDir: vec3f, hitDepth: f32) -> vec3f {
    var pzLin: f32 = p.z + zScroll;
    var cx: f32 = coveCenterX(pzLin);
    var dx: f32 = p.x - cx;
    var glowAmt: f32 = 0.38 + 1.08 * sat(uniforms.horizonGlow);
    var fAmt: f32 = sat(uniforms.foam);

    var sandFine: f32 = noise2Z(vec2f(p.x * 16.0, pzLin * 14.0), 336.0);
    var pebble: f32 = noise2Z(vec2f(p.x * 7.5 + 2.1, pzLin * 7.0), 168.0);
    var surfH: f32 = surfHeight(p.xz, zScroll);
    var waterEdge: f32 = p.y - surfH;
    var silica: vec4f = mineral(vec2f(p.x * 0.217, pzLin * 0.25));

    var shoreGrain: f32 = noise2Z(vec2f(p.x*121.7,pzLin*56.0),672.0);
    var shingle: f32 = smoothstep(0.74,0.94,shoreGrain)*smoothstep(0.42,0.55,silica.g);
    var inland: f32 = max(0.0, -dx);
    var runnels: vec4f = mineral(vec2f(p.x * 0.041, pzLin * 0.125 + 0.018 * sin(p.x * 7.0)));
    var prior: f32 = surfH+0.035*cos(2.0*t+pzLin*0.26179939);
    var spray: f32 = 0.002 * silica.g + 0.027 * runnels.x + 0.003 * runnels.y;
    var ridge: f32 = 0.001 * sin(p.x * 38.0 + 16.0 * runnels.x) + 0.002 * (sandFine - 0.5);
    var drawdown: f32 = p.y - max(surfH, prior - 0.032) + ridge - spray;

    // Broad glassy mirror tide film across sweeping volcanic black sand slope
    var film: f32 = (1.0 - smoothstep(0.122, 0.143, drawdown)) * (1.0 - smoothstep(0.48, 1.29, inland));
    var wetness: f32 = 0.097 + 0.903 * (1.0 - smoothstep(0.122, 0.301, waterEdge - spray - 0.028 * sin(pzLin * 1.57079633)));

    var footprint: f32 = smoothstep(3.1, 10.7, mix(length(p),hitDepth,rigBlend()));
    var n: vec3f = normalize(nIn + vec3f((sandFine - 0.5) * 0.042 * (0.55 - 0.48 * wetness), 0.0, (pebble - 0.5) * 0.036 * (0.55 - 0.48 * wetness)));
    var facet: f32 = (0.079 - 0.048 * film) * (1.0 - 0.92 * footprint);
    n = normalize(mix(n, vec3f(0.023, 1.0, 0.0), 0.88 * film)
        + vec3f(silica.w - 0.5, 0.0, runnels.w - 0.5) * facet
        + vec3f(sandFine - 0.5, 0.0, runnels.x - 0.5) * 0.039);

    var sandAlb: vec3f = mix(vec3f(0.009, 0.011, 0.014), vec3f(0.038, 0.041, 0.046), sat(pebble * 0.52 + sandFine * 0.48));
    sandAlb = mix(sandAlb, sandAlb * 0.48, wetness);

    var bzS: f32 = wrapMod(pzLin + 20.97, 48.0) - 0.5 * 48.0;
    var underCave: f32 = (1.0 - smoothstep(2.4, 5.4, abs(bzS))) * (1.0 - smoothstep(1.2, 3.6, dx));

    var reflDir: vec3f = reflect(ray, n);
    reflDir.y = max(0.01, reflDir.y);
    var reflSky: vec3f = evalCoveSky(normalize(reflDir), breakDir) * reflectionAperture(p + vec3f(0.0, 0.176, zScroll), reflDir);
    var fres: f32 = mix(0.019 + 0.231 * film, 0.127 + 0.333 * film, pow(max(1e-4, 1.0 - sat(dot(n, -ray))), 3.0)) * wetness;
    var col: vec3f = mix(sandAlb * vec3f(0.43, 0.46, 0.51) * mix(1.0, 0.82, underCave), mix(vec3f(dot(reflSky,vec3f(0.29,0.57,0.14))),reflSky,0.49+0.37*film) * (0.71 + 0.417 * film), fres);

    var hVec: vec3f = normalize(breakDir - ray);
    var sandGlint: f32 = pow(max(1e-4, sat(dot(n, hVec))), 42.0) * wetness * glowAmt * 0.042 * sat(2.2 * reflSky.r);
    var grazing: f32 = pow(sat(1.0 + dot(ray, n)), 3.0);
    var radiance: f32 = sat(reflSky.r * 3.4);
    var shards: f32 = smoothstep(0.74, 0.93, silica.w) * smoothstep(0.60, 0.76, runnels.w);
    var grains: f32 = mix((0.68 + 0.42 * silica.w + 0.28 * silica.y), 1.0, footprint);
    col *= mix(grains, 1.0, 0.76 * film);
    col += (0.001 + 0.008 * grazing) * shards * (1.0 - footprint) * vec3f(0.82, 0.86, 0.96);
    col += vec3f(1.08, 0.80, 0.46) * (sandGlint + film * radiance * 0.317 * pow(sat(dot(n, hVec)), 64.0));

    // Shear the two wrapping noise fields in opposite directions. Sand grains
    // break up aligned rows at grazing views without moving the wet film.
    var swashZone: f32 = exp(-sq((waterEdge - 0.032) * 26.0)) * smoothstep(-1.6, 0.45, dx);
    var laceA: f32 = fbm3Z(vec2f(p.x * 3.8 + 0.16 * sin(t), pzLin * 3.5 + 1.76 * p.x + 0.38 * pebble), 84.0);
    var laceB: f32 = noise2Z(vec2f(p.x * 11.5 + laceA * 2.4, pzLin * 11.0 - 4.73 * p.x + 0.62 * sandFine), 264.0);
    var cell: vec2f = vec2f(p.x*0.413+0.059*sin(2.0*t),pzLin*0.375)+vec2f(laceA,laceB)*0.071;
    var bubbles: vec4f = mineral(cell);
    var dust: vec4f = mineral(2.0*cell+vec2f(laceB*0.109,laceA*0.044));
    var thread: f32 = max(1.0-bubbles.z,0.81*(1.0-dust.z));
    var laceWeb: f32 = sat(0.14+0.76*thread+0.15*bubbles.y+0.53*sat(1.0-73.0*waterEdge));
    var loss: f32 = smoothstep(-0.008,0.019,waterEdge-0.020*(laceA-0.52)-0.010*(laceB-0.5)-0.006*(thread-0.37));
    laceWeb *= (0.52+0.39*fAmt)*((1.0-loss)+0.52*loss*thread*swashZone*sat(3.7*(laceB-0.48)));
    var line: f32 = exp(-sq(129.0*(drawdown-0.091-0.009*laceA)));
    var schist: f32 = (0.496+0.31*silica.g+0.67*shoreGrain);
    col *= mix(schist,1.0,sat(0.38*film+footprint));
    col += vec3f(0.011,0.012,0.013)*shingle*(1.0-footprint);
    var pattern: f32 = 0.013*(silica.w-0.5)+0.007*(pebble-0.5);
    var trace: f32 = exp(-sq(211.0*(drawdown-0.079-pattern-0.013*laceA)));
    col += vec3f(0.91,0.67,0.46)*radiance*(trace+0.73*line)*(0.051+0.279*(1.0-dust.z))*film;
    var foamCol: vec3f = mix(vec3f(0.52, 0.60, 0.66), vec3f(0.92, 0.88, 0.82), sat(glowAmt * 0.58 + 0.35));
    col = mix(col, foamCol, sat(laceWeb * 0.68 * (1.0 - smoothstep(0.005, 0.085, waterEdge - 0.014 * (silica.a - 0.5)))));
    return col * (0.981 + (0.31 * (silica.g - 0.51) + 0.182 * (silica.a - 0.5)) * (1.0 - footprint));
}

fn shadeSurf(p: vec3f, ray: vec3f, zScroll: f32, t: f32, breakDir: vec3f, hitDepth: f32) -> vec4f {
    var pzLin: f32 = p.z + zScroll;
    var glowAmt: f32 = 0.35 + 1.05 * sat(uniforms.horizonGlow);
    var fAmt: f32 = sat(uniforms.foam);

    var e: f32 = 0.052;
    var hC: f32 = surfHeight(p.xz, zScroll);
    var hL: f32 = surfHeight(p.xz - vec2f(e, 0.0), zScroll);
    var hR: f32 = surfHeight(p.xz + vec2f(e, 0.0), zScroll);
    var hD: f32 = surfHeight(p.xz - vec2f(0.0, e), zScroll);
    var hU: f32 = surfHeight(p.xz + vec2f(0.0, e), zScroll);
    var n: vec3f = normalize(vec3f(hL - hR, 2.0 * e, hD - hU));

    var ripA: f32 = noise2Z(vec2f(p.x * 6.5 + 0.22 * sin(t), pzLin * 6.0), 144.0) - 0.5;
    var ripB: f32 = noise2Z(vec2f(p.x * 14.0 - 0.18 * cos(t), pzLin * 13.0), 312.0) - 0.5;
    n = normalize(n + vec3f(ripA * 0.25 + ripB * 0.117, 0.0, ripA * 0.14 - ripB * 0.09));

    var bY: f32 = beachHeight(p.xz, zScroll);
    var wDepth: f32 = max(0.0, hC - bY);
    var crestH: f32 = sat((hC + 0.32) * 3.29);

    var deepSlate: vec3f = vec3f(0.029, 0.049, 0.065);
    var shallowTeal: vec3f = vec3f(0.061, 0.119, 0.131);
    var waterBody: vec3f = mix(deepSlate, shallowTeal, sat(crestH * 0.63 + exp(-wDepth * 4.5) * 0.35));

    var reflDir: vec3f = reflect(ray, n);
    // Keep the signed grazing angle for sun glitter. Clamping it to
    // the horizon before this test paints whole wave faces gold.
    var elevation: f32 = reflDir.y;
    reflDir.y = max(0.004,abs(elevation));
    var reflSky: vec3f = evalCoveSky(normalize(reflDir), breakDir);
    var fres: f32 = mix(0.08, 0.86, pow(max(1e-4, 1.0 - sat(dot(n, -ray))), 3.2));
    var capillary: f32 = noise2Z(vec2f(2.31*p.x+0.173*sin(t),pzLin*21.5+2.31*ripA),516.0);
    var reflected: f32 = elevation+0.141*(capillary-0.5);
    var stroke: f32 = bell(49.0*(reflected-0.027));
    var facing: f32 = smoothstep(-0.101,0.127,reflected);
    var away: f32 = smoothstep(7.0,27.0,mix(p.z,hitDepth,rigBlend()));
    var cloud: vec3f = min(reflSky,vec3f(0.503,0.571,0.651));
    var shine: f32 = mix(0.067+1.11*stroke*(0.19+capillary),0.26,away);
    var filtered: vec3f = cloud*mix(0.573,1.0,facing)+(reflSky-cloud)*shine*facing;
    var col: vec3f = mix(waterBody,filtered*0.38,fres);

    var hVec: vec3f = normalize(breakDir - ray);
    var glint: f32 = 0.61*pow(max(1e-4, sat(dot(n, hVec))), 44.0) * glowAmt * 0.071+glowAmt*stroke*pow(sat(dot(normalize(reflDir),breakDir)),73.0)*(0.161+1.53*capillary);
    col += vec3f(1.05, 0.80, 0.48) * glint;

    // Perforated frothy breaking roller crests and swash lace webs
    var laceA: f32 = fbm3Z(vec2f(p.x * 2.8 + 0.25 * sin(t), pzLin * 2.5), 60.0);
    var laceB: f32 = noise2Z(vec2f(p.x * 9.0 + laceA * 2.6, pzLin * 8.5), 204.0);
    var cavities: f32 = smoothstep(0.28, 0.76, noise2Z(vec2f(p.x * 15.0 - laceB * 1.8, pzLin * 14.0), 336.0));
    var pull: f32 = sin((13.0*6.28318530718/48.0)*pzLin+2.0*t+0.719*p.x);
    var foamUV: vec2f = vec2f(p.x*0.397+0.093*sin(5.0*t+p.x+0.523598776*pzLin),pzLin*(10.0/48.0));
    foamUV += vec2f(0.047*pull+0.081*ripA,0.059*pull+0.071*laceA);
    foamUV += vec2f(0.029,-0.071)*sin(t+3.14159265*pzLin+laceA);
    var aerated: vec4f = mineral(foamUV+vec2f(0.037*laceB,0.037*laceA));
    var spume: vec4f = mineral(foamUV*vec2f(2.71,2.0)+vec2f(laceB*0.091));
    var lace: f32 = sat((spume.y-0.45)*2.1+0.52*(1.0-aerated.z)+aerated.x*0.721+0.23*spume.w);
    // Broken aerated lip on the leading face of a crest.
    var lip: f32 = smoothstep(0.014,0.237,-n.x-0.71*n.z)*smoothstep(0.084,0.239,hC+0.34);
    var comb: f32 = smoothstep(0.32,0.82,0.81*lace+0.31*laceA);
    var shoreBreak: f32 = (1.0 - smoothstep(0.045, 0.137, wDepth)) * (0.56 + 0.44 * cavities);
    var rollerFoam: f32 = smoothstep(0.496, 0.873, crestH + (laceB - 0.5) * 0.36) * (0.45 + 0.60 * fAmt) * (0.38 + 0.62 * cavities);
    var webStreaks: f32 = smoothstep(0.62, 0.86, laceA * 0.45 + laceB * 0.55) * 0.42 * (0.45 + 0.65 * fAmt) * cavities;
    var foamMask: f32 = sat(max(shoreBreak * 0.92, max(rollerFoam, webStreaks)));

    var foamCol: vec3f = mix(vec3f(0.48, 0.56, 0.60), vec3f(0.88, 0.86, 0.82) + vec3f(0.14, 0.09, 0.04) * glowAmt, sat(crestH * 0.55 + 0.45));
    var strike: f32 = smoothstep(0.437,0.826,crestH+0.29*(lace-0.61)+0.19*(laceA-0.51));
    var white: f32 = sat(0.91*foamMask+0.411*strike+(0.52+0.46*fAmt)*lip*comb+0.31*(1.0-smoothstep(0.0,0.019,wDepth)));
    white = sat(white*(0.301+0.921*lace+0.19*(1.0-aerated.z)));
    var froth: f32 = 0.24+0.51*aerated.y+0.24*laceA+0.38*spume.w;
    white *= froth*(1.0-0.56*smoothstep(0.021,0.117,wDepth)*(1.0-smoothstep(0.01,0.19,-n.x-n.z)));
    var depth: f32 = mix(length(p),hitDepth,rigBlend());
    var farFilter: f32 = smoothstep(5.0,19.0,depth);
    white = mix(white,sat(foamMask*0.81+0.59*lip*comb),0.17*farFilter);
    col = mix(col,waterBody+vec3f(0.099,0.119,0.139),0.28*farFilter);
    var breakup: f32 = 0.79+0.29*sat(1.0-aerated.z)+0.17*(1.0-spume.z);
    white *= mix(breakup,1.0,farFilter);
    var border: f32 = (1.0-smoothstep(0.0,0.036,wDepth));
    var pores: f32 = max(1.0-aerated.z,0.76*(1.0-spume.z));
    white = mix(white,0.16+0.36*breakup+0.36*pores,border);
    white *= 1.0-0.18*(1.0-smoothstep(0.012,0.087,wDepth))*(1.0-pores);
    var waterPoint: vec3f = p+vec3f(0.0,0.14,zScroll);
    var vis: f32 = opening(waterPoint,normalize(reflDir+vec3f(0.0,0.26,0.0)));
    var wetStone: f32 = contactVisibility(waterPoint+vec3f(0.37,0.0,0.29),vec2f(0.0,0.73));
    col *= mix(vec3f(0.419,0.52,0.59),vec3f(1.0),vis);
    col = mix(col*(0.84+0.297*aerated.y),foamCol*(0.73+0.27*spume.a),white*(0.66+0.49*fAmt));
    col *= 0.49+0.51*wetStone;
    // Let the wet beach show through the thinning film. Bubbles reach
    // the sand first, with clear pockets between the strands.
    var film: f32 = smoothstep(0.0,0.021-0.012*pores,wDepth);
    return vec4f(col,film);
}

// Beyond the solved breakers project the same swells onto the sea plane.
// Filter wavelengths smaller than a pixel along the grazing direction.
fn distantSea(eye: vec3f, ray: vec3f, sun: vec3f, scroll: f32, t: f32) -> vec3f {
    var slope: f32 = max(0.0001,-ray.y);
    var d: f32 = max(0.0,eye.y+0.329)/slope;
    var p: vec2f = eye.xz+ray.xz*d+vec2f(0.0,scroll);
    var footprint: f32 = d*rigFov()/(0.911*min(uniforms.resolution.y,uniforms.resolution.x*1.24)*slope);
    var longWave: f32 = 1.0-smoothstep(0.57,3.2,footprint);
    var chop: f32 = 1.0-smoothstep(0.12,1.3,footprint);
    var s: f32 = p.y*0.130899694;
    // Refract the wave fronts around slowly moving banks. A second
    // crossing swell breaks up the whitecaps down the length of each crest.
    var bank: f32 = noise2Z(vec2f(0.093*p.x+0.29*sin(t),0.125*p.y),6.0)-0.5;
    var swellGroup: f32 = noise2Z(vec2f(0.31*p.x-0.41*cos(t),0.375*p.y),18.0)-0.5;
    var v: f32 = 1.09+1.143*p.x+5.0*s+5.0*t-0.43*sin(2.0*s)+0.73*sin(0.72*p.x+3.0*s+t);
    v += 6.1*bank+0.71*swellGroup+0.47*sin(0.19*p.x-3.0*s+t);
    var w: f32 = 1.94*p.x+2.0*s+7.0*t+1.27+0.46*sin(s*8.0);
    var swell: f32 = sin(v+0.361*sin(v));
    var crossSea: f32 = sin(0.372*p.x-7.0*s+2.0*t+3.2*bank);
    var crest: f32 = 0.5+0.5*swell;
    var breaker: f32 = smoothstep(-0.27,0.47,swellGroup+0.22*crossSea+0.2*bank);
    var grain: vec2f = mineral(vec2f(0.047*p.x+0.01*sin(t),p.y*0.125)).xy-vec2f(0.5);
    var grad: vec2f = vec2f(1.143,0.6545)*cos(v+0.361*sin(v))*(0.025+(0.09+0.15*breaker)*crest*crest*crest)*longWave;
    grad += vec2f(0.013,-0.031)*crossSea*longWave;
    grad += (0.042*vec2f(1.94,0.262)*cos(w)+grain*0.32)*chop;
    grad *= 0.42+0.79*sat(uniforms.surf);
    var n: vec3f = normalize(vec3f(-grad.x,1.0,-grad.y));
    var mirrored: vec3f = reflect(ray,n);
    var fresnel: f32 = 0.07+0.79*pow(1.0-sat(dot(n,-ray)),3.2);
    var sky: vec3f = stormAt(atan2(mirrored.x,mirrored.z+0.000001),max(0.004,abs(mirrored.y)));
    var shine: f32 = pow(sat(dot(mirrored,sun)),mix(57.0,420.0,chop));
    var sea: vec3f = mix(vec3f(0.038,0.065,0.084),min(sky,vec3f(0.83))*0.46,fresnel);
    var spray: f32 = breaker*breaker*(0.26*longWave+0.74*chop)*smoothstep(0.82,1.05,crest+0.081*crossSea+grain.y*chop*0.29);
    sea += vec3f(0.162,0.183,0.204)*spray + vec3f(0.38,0.24,0.118)*shine;
    var haze: vec3f = vec3f(0.125,0.166,0.215)+vec3f(0.248,0.155,0.085)*pow(sat(dot(ray,sun)),21.0);
    return mix(sea,haze,1.0-exp(-0.014*max(0.0,d-24.0)));
}

fn draw(uv: vec2f) -> vec4f {
    var xy: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var scroll: f32 = course();
    var turnA: f32 = 6.28318530718*fract(uniforms.travel);
    var eye: vec3f = positionAt(scroll,t);
    var yaw: f32 = 0.307-0.061*cos(turnA)+0.241*sin(turnA);
    var fwd: vec3f = normalize(vec3f(yaw,-0.067+0.041*cos(2.0*turnA),1.0));
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var ray: vec3f = normalize(fwd*0.911+right*xy.x+cross(fwd,right)*xy.y);
    if (rigChanged()) {
        var lateral: vec3f = normalize(vec3f(1.0,0.0,-yaw));
        var up: vec3f = vec3f(0.0,1.0,0.0);
        var ahead: vec3f = cross(lateral,up);
        eye = rigOrigin(eye,lateral,up,ahead,1.2);
        xy *= rigFov();
        ray = rigDirection(normalize(fwd*0.911+right*xy.x+cross(fwd,right)*xy.y),lateral,up,ahead);
    }
    var sun: vec3f = normalize(vec3f(0.639,0.022,1.0));
    var sky: vec3f = evalCoveSky(ray,sun);
    if (ray.y<0.27 && ray.y> -0.026) { sky = offshore(ray,sky,t); }
    var streak: f32 = mineral(vec2f(ray.x*3.19+0.03*sin(t),ray.y*77.0+0.084*cos(t))).x;
    var sheen: f32 = bell((ray.x-0.532)*6.2)*(0.313+0.961*streak);
    if (rigChanged()) { sheen *= smoothstep(-0.32,0.0,ray.z); }
    var seaway: vec3f = vec3f(0.111,0.153,0.206)*(0.57+0.92*streak)+sheen*vec3f(0.31,0.197,0.099);
    var limit: f32 = min(36.0,(eye.y+0.74)/max(-ray.y,0.00001));
    var hit: vec4f = traceRift(eye,ray,limit,scroll);
    var waterline: vec2f = shoreHit(eye,ray,hit.w,scroll);
    var depth: f32 = min(hit.w,waterline.x);
    var p: vec3f = eye+ray*depth;
    var freeView: f32 = rigBlend();
    if (freeView>0.0 && ray.y< -0.021 && (depth>24.0 || p.x>26.0)) {
        seaway = mix(seaway,distantSea(eye,ray,sun,scroll,t),freeView);
    }
    var back: vec3f = mix(seaway,sky,smoothstep(-0.025,-0.021,ray.y));
    var col: vec3f = back;
    if (depth<91.0) {
        if (hit.w<=depth) {
            col = basaltLight(p+vec3f(0.0,0.0,scroll),hit.xyz,ray,sun,depth);
        } else {
            var wash: vec4f = vec4f(0.0);
            if (waterline.y>0.5) { wash = shadeSurf(p,ray,scroll,t,sun,depth); }
            col = wash.rgb;
            if (wash.a < 1.0) {
                var sand: vec3f = shadeSand(p,normalize(vec3f(0.065,1.0,0.0)),ray,scroll,t,sun,depth);
                col = mix(sand,wash.rgb,wash.a);
            }
        }
        var lowMist: f32 = exp(-max(p.y,0.0)*0.43);
        var fog: f32 = 1.0-exp(-max(0.0,depth-3.51)*(0.001+0.008*uniforms.mist)*(0.46+0.54*lowMist));
        var haze: vec3f = vec3f(0.136,0.205,0.286)+vec3f(0.311,0.138,0.053)*pow(sat(dot(sun,ray)),18.0);
        col = mix(col,haze,fog);
        var edge: f32 = smoothstep(24.0,35.0,depth);
        if (hit.w<=depth) {
            // Keep the far wall solid. Let sea mist soften its contrast
            // without putting the waves or the skyline over the stone.
            edge = smoothstep(27.0,36.0,depth);
            if (freeView>0.0) {
                edge = mix(edge,smoothstep(34.75,36.0,depth),freeView);
            }
            col = mix(col,haze,0.42*freeView*smoothstep(20.0,37.0,depth));
        } else {
            edge = max(edge,freeView*smoothstep(26.0,33.5,p.x));
        }
        col = mix(col,back,edge);
    }
    // Wind-blown spray in a shallow layer above the water. Each step
    // accounts for the length of the visible ray inside the cove.
    if (ray.y<0.15 && eye.x+max(0.0,ray.x)*min(19.0,depth)>0.51) {
        var path: f32 = min(19.0,depth);
        var tau: f32 = 0.0;
        for (var i: i32 = 0; i<6; i++) {
            var q: vec3f = eye+vec3f(0.0,0.0,scroll)+ray*((f32(i)+0.53)*path/6.0);
            var wave: f32 = mineral(vec2f(0.13*q.x+0.075*sin(t*2.0),q.z*0.125+0.07*cos(t))).x;
            var spray: f32 = smoothstep(0.38,0.81,wave)*smoothstep(0.51,2.87,q.x);
            tau += spray*bell((q.y-0.04)/(0.21+0.25*wave));
        }
        var halo: vec3f = vec3f(0.221,0.302,0.41)+vec3f(0.691,0.392,0.146)*pow(sat(dot(ray,sun)),22.0);
        col = mix(col,halo,1.0-exp(-uniforms.mist*0.006*path*tau));
    }
    return vec4f(max(col,vec3f(0.0)),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
