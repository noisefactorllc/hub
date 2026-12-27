// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fan: f32,
    sunrise: f32,
    luster: f32,
    chop: f32,
    salinity: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var solarTex: texture_2d<f32>;
@group(0) @binding(4) var binsTex: texture_2d<f32>;
@group(0) @binding(5) var soilTex: texture_2d<f32>;
@group(0) @binding(6) var peakTex: texture_2d<f32>;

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

fn seleniteView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(2.32*(uniforms.travel-0.5)+0.62*sin(phase*2.0),0.54+0.88*uniforms.altitude+0.32*sq(sin(phase)),4.22*(uniforms.approach-0.5));

}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    // Move through the clear water between the uniforms.fan roots. Preserve the
    // original tracking path and ease toward the banks on longer moves.
    var xLimit: f32 = mix(0.53,1.46,step(0.0,eye.x));
    var zLimit: f32 = mix(0.99,0.39,step(0.0,eye.z));
    var lateral: f32 = max(0.0,abs(eye.x)-1.78);
    var advance: f32 = max(0.0,abs(eye.z)-2.11);
    eye.x = sign(eye.x)*(min(1.78,abs(eye.x))+lateral/(1.0+lateral/xLimit));
    eye.z = sign(eye.z)*(min(2.11,abs(eye.z))+advance/(1.0+advance/zLimit));
    eye.y = max(0.41,eye.y);
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.036*sin(2.0*phase+0.41));
    var yz: vec2f = turn(vec2f(film.y,0.88),-(0.013+0.062*uniforms.fan));
    var xz: vec2f = turn(vec2f(film.x,yz.y),-(-0.47*(uniforms.travel-0.5)+0.107*sin(phase)));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn sun() -> vec3f { return normalize(vec3f(0.234,0.042+0.137*uniforms.sunrise,1.0)); }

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
    var face: vec3f = vec3f(0.74*o.x+o.z,0.74*o.x-o.z,o.y+o.x*0.64+o.z*0.46);
    var rate: vec3f = vec3f(0.74*d.x+d.z,0.74*d.x-d.z,d.y+d.x*0.64+d.z*0.46);
    var halfSize: vec3f = vec3f(vec2f(0.55*ext.x+0.74*ext.z),ext.y-0.31*ext.x);
    return clipSlabs(face,rate,halfSize,span);
}

fn traceRange(eye: vec3f, ray: vec3f, row: i32, start: f32, limit: f32, sunCell: vec2i, endGroup: i32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var dir: vec3f = ray;
    var slope: vec2f = dir.xy/max(vec2f(0.000001),abs(dir.xy)+vec2f(max(dir.z,0.0)));
    var cell: vec2i = clamp(vec2i((slope+vec2f(1.0))*vec2f(48.0,32.0)),vec2i(0),vec2i(95,63));
    var moving: bool = seleniteView()>0.0;
    if (moving) {
        slope = dir.xy/max(vec2f(0.000001),abs(dir.xy)+vec2f(abs(dir.z)));
        cell = clamp(vec2i((slope+vec2f(1.0))*vec2f(24.0,32.0)),vec2i(0),vec2i(47,63));
        if (dir.z<0.0) { cell.x += 48; }
    }
    if (row==128) { cell = sunCell; }
    for (var g: i32 = 0; g<endGroup; g++) {
        var bits: vec4f = textureLoad(binsTex,cell+vec2i(96*g,row),0);
        if (!moving && dir.z<=0.0 && row<128) { bits = vec4f(16777215.0); }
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
                var test: vec2f = clipSlabs(rel,ray,box,vec2f(start,best.x));
                if (test.y<=test.x) { continue; }
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var o: vec3f = vec3f(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
                var d: vec3f = vec3f(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
                var slab: vec2f = cutCrystal(o,d,vec3f(u.w,v.w,w.w));
                if (slab.x>start && slab.x<min(slab.y,best.x)) {
                    best = vec3f(slab.x,f32(i),slab.y-slab.x);
                } else if (moving && slab.x<=start && slab.y>start+0.00001 && slab.y<best.x) {
                    // A reflected ray may originate inside a submerged foot.
                    best = vec3f(slab.y,f32(i),slab.y-start);
                }
            }
        }
    }
    return best;
}

fn trace(eye: vec3f, ray: vec3f, row: i32, start: f32, limit: f32, sunCell: vec2i) -> vec3f {
    var count: i32 = 4;
    if (seleniteView()>0.0) { count = 8; }
    return traceRange(eye,ray,row,start,limit,sunCell,count);
}

fn solarCoverage(p: vec3f, xy: vec2f, outer: bool, motion: f32) -> f32 {
    if (min(xy.x,xy.y)<0.0 || xy.x>510.99 || xy.y>254.99) { return 1.0; }
    var base: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var a: vec4f = textureLoad(solarTex,base,0);
    var b: vec4f = textureLoad(solarTex,base+vec2i(1,0),0);
    var c: vec4f = textureLoad(solarTex,base+vec2i(0,1),0);
    var d: vec4f = textureLoad(solarTex,base+vec2i(1,1),0);
    var z: vec4f = vec4f(a.x,b.x,c.x,d.x);
    if (outer) { z = vec4f(a.w,b.w,c.w,d.w); }
    var amount: vec4f = smoothstep(vec4f(-0.15),vec4f(0.36),vec4f(p.z)-z+vec4f(0.29));
    if (!outer && motion>0.0) {
        var extended: vec4f = vec4f(a.z,b.z,c.z,d.z);
        var moved: vec4f = smoothstep(vec4f(-0.15),vec4f(0.36),vec4f(p.z)-extended+vec4f(0.29));
        amount = mix(amount,moved,motion);
    }
    return mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
}

fn transmission(p: vec3f) -> f32 {
    var plane: vec2f = p.xy-p.z*sun().xy/sun().z;
    var xy: vec2f = plane/0.077+vec2f(255.5,127.5);
    var motion: f32 = seleniteView();
    var light: f32 = solarCoverage(p,xy,false,motion);
    var border: f32 = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    var distantLight: f32 = 1.0;
    if (motion>0.0 && border<19.0) {
        var outer: vec2f = plane/0.308+vec2f(255.5,127.5);
        var edge: f32 = min(min(outer.x,outer.y),min(511.0-outer.x,255.0-outer.y));
        var distant: f32 = solarCoverage(p,outer,true,motion);
        distantLight = mix(1.0,distant,motion*smoothstep(0.0,19.0,edge));
    }
    return mix(distantLight,light,smoothstep(0.0,19.0,border));
}

fn lattice(p: vec2f) -> vec2f {
    return p*32.0+vec2f(320.0,128.0);
}
// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
fn terrace(eye: vec3f, ray: vec3f, limit: f32, moved: bool) -> f32 {
    var origin: vec2f = lattice(eye.xz);
    var velocity: vec2f = ray.xz/0.03125;
    var dir: vec2f = step(vec2f(0.0),velocity);
    var inv: vec2f = (dir*2.0-vec2f(1.0))/max(abs(velocity),vec2f(0.0000001));
    var span: f32 = min(28.0,limit);
    var a: f32 = 0.0;
    if (eye.y>0.509) {
        if (ray.y>=0.0) { return limit; }
        a = (eye.y-0.509)/(-ray.y);
    }
    if (moved) {
        // Intersect the active part of the height atlas, even when the ray
        // starts beyond it. Each unused margin lies below the brine.
        var region: vec2f = clipSlabs(eye-vec3f(0.0,0.25,6.95),ray,vec3f(8.83,0.26,9.67),vec2f(a,limit));
        if (region.x>=region.y) { return limit; }
        a = region.x;
        span = region.y;
    }
    var checkTo: f32 = 0.0;
    for (var k: i32 = 0; k<1220; k++) {
        if (!moved && k==256) { break; }
        if (a>=span) { break; }
        var h: f32 = eye.y+ray.y*a;
        if (ray.y>0.0 && h>0.509) { break; }
        var g: vec2f = origin+velocity*(a+0.000015);
        if (min(g.x,g.y)<0.0 || g.x>=639.0 || g.y>=703.0) { break; }
        if (a>=checkTo-0.000001) {
            var tile: vec2f = floor(g*0.125);
            var boundary: vec2f = ((tile+dir)*8.0-origin)*inv;
            checkTo = min(span,min(boundary.x,boundary.y));
            var ceiling: f32 = textureLoad(peakTex,vec2i(tile),0).x;
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var next: vec2f = (cell+dir-origin)*inv;
        var b: f32 = min(span,min(next.x,next.y));
        var i: vec2i = vec2i(cell);
        var h00: f32 = textureLoad(soilTex,i,0).x;
        var h10: f32 = textureLoad(soilTex,i+vec2i(1,0),0).x;
        var h01: f32 = textureLoad(soilTex,i+vec2i(0,1),0).x;
        var h11: f32 = textureLoad(soilTex,i+vec2i(1,1),0).x;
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
    return limit;
}

// Fit the shelves into the submerged margins of the central basin. The
// orientation changes in open water so no exposed vertex is cut in half.
fn saltMap(p: vec2f, bank: i32) -> vec2f {
    if (bank==1) { return vec2f(-p.x,-p.y-5.44); }
    if (bank==2) { return vec2f(17.66-p.x,p.y+6.16); }
    if (bank==3) { return vec2f(p.x+17.66,4.73-p.y); }
    return p;
}
fn saltOrientation(bank: i32) -> vec2f {
    if (bank==1) { return vec2f(-1.0); }
    if (bank==2) { return vec2f(-1.0,1.0); }
    if (bank==3) { return vec2f(1.0,-1.0); }
    return vec2f(1.0);
}
fn saltPanel(p: vec2f) -> i32 {
    if (p.x>8.83) { return 2; }
    if (p.x< -8.83) { return 3; }
    if (p.y< -2.72) { return 1; }
    return 0;
}
fn hill(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    if (seleniteView()<=0.0) { return terrace(eye,ray,limit,false); }
    if (eye.y>0.509 && ray.y>=0.0) { return limit; }
    var best: f32 = terrace(eye,ray,limit,true);
    for (var bank: i32 = 1; bank<=3; bank++) {
        var xz: vec2f = saltMap(eye.xz,bank);
        var rd: vec2f = ray.xz*saltOrientation(bank);
        if (abs(xz.x)>8.83 && xz.x*rd.x>=0.0) { continue; }
        if ((xz.y< -2.72 && rd.y<=0.0) || (xz.y>16.62 && rd.y>=0.0)) { continue; }
        best = terrace(vec3f(xz.x,eye.y,xz.y),vec3f(rd.x,ray.y,rd.y),best,true);
    }
    return best;
}
fn crust(p: vec3f, ray: vec3f, depth: f32) -> vec3f {
    var bank: i32 = 0;
    if (seleniteView()>0.0) { bank = saltPanel(p.xz); }
    var coord: vec2f = lattice(saltMap(p.xz,bank));
    var i: vec2i = clamp(vec2i(coord),vec2i(0),vec2i(638,702));
    var a: vec4f = textureLoad(soilTex,i,0);
    var b: vec4f = textureLoad(soilTex,i+vec2i(1,0),0);
    var c: vec4f = textureLoad(soilTex,i+vec2i(0,1),0);
    var d: vec4f = textureLoad(soilTex,i+vec2i(1),0);
    var f: vec2f = fract(coord);
    var row: vec4f = mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
    var dh: vec2f = vec2f(mix(b.x-a.x,d.x-c.x,f.y),mix(c.x-a.x,d.x-b.x,f.x));
    if (bank!=0) { dh *= saltOrientation(bank); }
    var uv: vec2f = p.xz+p.y*vec2f(0.5,0.27);
    var grit: f32 = noise2(uv*97.0);
    var rock: f32 = noise2(uv*43.0);
    var slope: vec2f = -32.0*dh+vec2f(grit-0.5,rock-0.5)*1.24;
    var n: vec3f = normalize(vec3f(slope.x,1.0,slope.y));
    var direct: f32 = transmission(p);
    var inner: f32 = sat(dot(sun(),n)*0.62+0.49);
    var shadow: f32 = textureLoad(soilTex,min(i+vec2i(1,5),vec2i(639,703)),0).x-p.y;
    if (bank!=0) {
        var offset: vec2i = vec2i(vec2f(1.0,5.0)*saltOrientation(bank));
        shadow = textureLoad(soilTex,clamp(i+offset,vec2i(0),vec2i(639,703)),0).x-p.y;
    }
    var sunlit: f32 = inner*(1.0-0.89*smoothstep(0.0,0.092,shadow))*direct;
    var ao: f32 = (0.38+0.62*smoothstep(0.0,0.031,p.y))*(0.38+0.78*row.y);
    var frost: vec3f = mix(vec3f(0.23,0.22,0.39),vec3f(0.49,0.41,0.66),0.76*n.y+0.24*rock);
    frost += vec3f(2.16,1.04,0.53)*sunlit;
    frost += vec3f(3.5,2.6,1.41)*smoothstep(0.86,1.0,grit)*direct*n.y;
    var rim: f32 = sq(1.0-sat(-dot(n,ray)));
    return (frost*(0.76+0.53*grit)+vec3f(0.68,0.44,0.33)*rim)*ao;
}

fn panWrap(x: f32, period: f32) -> f32 {
    return x - period * floor(x / period);
}

fn panRingNoise(p: vec2f, period: f32) -> f32 {
    var cell: vec2f = floor(p);
    var frac: vec2f = fract(p);
    frac = frac * frac * (vec2f(3.0) - 2.0 * frac);
    var x0: f32 = panWrap(cell.x, period);
    var x1: f32 = panWrap(cell.x + 1.0, period);
    var a: f32 = hashCell(vec2i(vec2f(x0, cell.y)));
    var b: f32 = hashCell(vec2i(vec2f(x1, cell.y)));
    var c: f32 = hashCell(vec2i(vec2f(x0, cell.y + 1.0)));
    var d: f32 = hashCell(vec2i(vec2f(x1, cell.y + 1.0)));
    return mix(mix(a, b, frac.x), mix(c, d, frac.x), frac.y);
}

fn panRingFbm4(q: vec2f, period: f32) -> f32 {
    var p: vec2f = q;
    var per: f32 = period;
    var amp: f32 = 0.52;
    var acc: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        acc += amp * panRingNoise(p, per);
        p = vec2f(p.x * 2.0 + 0.37 * per, p.y * 2.03 + 7.19);
        per *= 2.0;
        amp *= 0.5;
    }
    return acc;
}

fn hazeAuthored(ray: vec3f) -> vec3f {
    var r: f32 = length(ray - sun());
    return vec3f(0.94, 0.571, 0.64) + vec3f(2.6, 0.91, 0.29) * exp(-6.8 * r);
}

fn hazeVista(ray: vec3f) -> vec3f {
    var sunDir: vec3f = sun();
    var r: f32 = length(ray - sunDir);
    var antiSolar: f32 = sat(0.5 - 0.5 * dot(ray, sunDir));
    var zenithLift: f32 = smoothstep(0.12, 0.72, max(0.0, ray.y));
    var baseHaze: vec3f = mix(vec3f(0.94, 0.571, 0.64), vec3f(0.76, 0.54, 0.74), antiSolar * 0.62);
    baseHaze = mix(baseHaze, vec3f(0.42, 0.49, 0.81), zenithLift * 0.48);
    return baseHaze + vec3f(2.6, 0.91, 0.29) * exp(-6.8 * r);
}

fn haze(ray: vec3f) -> vec3f {
    var motion: f32 = seleniteView();
    if (motion <= 0.0) { return hazeAuthored(ray); }
    if (motion >= 1.0) { return hazeVista(ray); }
    return mix(hazeAuthored(ray), hazeVista(ray), motion);
}

fn horizonAuthored(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var h: f32 = max(0.0, ray.y);
    var r: f32 = length(ray - sun());
    var loc: vec2f = (ray.xy + vec2f(0.0, 0.030)) / max(0.14, ray.z);

    // Soft glowing apricot-peach horizon blending up into rosy coral and airy pale powder-blue zenith
    var horizonPeach: vec3f = vec3f(1.36, 0.71, 0.43);
    var midRose: vec3f = vec3f(1.03, 0.521, 0.59);
    var upperSky: vec3f = vec3f(0.25, 0.37, 0.77);
    var col: vec3f = mix(horizonPeach, midRose, smoothstep(0.02, 0.22, h));
    col = mix(col, upperSky, smoothstep(0.11, 0.57, h));

    // Feathery sunlit salmon-pink & warm gold morning cirrus clouds
    var q: vec2f = vec2f(loc.x, loc.y * 3.8 - loc.x * 0.63) + vec2f(0.035 * sin(t), 0.024 * cos(t));
    var mist: f32 = fbm(q * 3.2 + vec2f(noise2(q * 4.8)) * 0.35);
    var wisps: f32 = fbm(q * vec2f(7.6, 13.5) + vec2f(mist * 2.8));
    var cloudMask: f32 = smoothstep(0.44, 0.76, mist * 0.62 + wisps * 0.48) * smoothstep(0.02, 0.20, h);
    var cloudLit: vec3f = mix(vec3f(1.78, 0.58, 0.37), vec3f(1.48, 1.08, 0.78), exp(-r * 2.6));
    col = mix(col, cloudLit, cloudMask * 0.79);

    // Radiant low golden sun disk + broad warm golden-apricot atmospheric scatter
    col += vec3f(1.55, 0.71, 0.17) * (exp(-r * 8.7) * 0.73 + exp(-r * 28.0) * 2.6);
    col += vec3f(5.8, 4.4, 2.4) * (1.0 - smoothstep(0.013, 0.016, r));

    var spoke: vec2f = ray.xy - sun().xy;
    var angle: f32 = atan2(spoke.y, max(abs(spoke.x), 0.000001));
    col += vec3f(2.8, 1.61, 0.51) * exp(-r * 19.0) * pow(abs(cos(angle * 7.0)), 23.0);
    if (h < 0.298) {
        for (var k: i32 = 0; k < 4; k++) {
            var j: f32 = f32(k);
            var depth: f32 = 346.0 - 58.0 * j;
            var x: f32 = eye.x + ray.x * (depth - eye.z) / max(ray.z, 0.1);
            var terrain: f32 = fbm(vec2f(x * 0.028, 17.4 * j + 0.5));
            var level: f32 = (0.049 + 0.186 * terrain - 0.029 * j) * (0.51 + 0.56 * smoothstep(0.04, 0.75, abs(loc.x - 0.233)));
            var valley: f32 = level - h;
            if (valley < -0.002) { continue; }
            var channels: f32 = fbm(vec2f(0.141 * x + h * 6.0 + fbm(vec2f(0.361 * x, h * 21.1)), 131.0 * h + 0.75 * j));
            var mountain: vec3f = mix(vec3f(0.067, 0.061, 0.19), vec3f(0.66, 0.36, 0.43), 0.77 - 0.221 * j);
            mountain *= 0.47 + 0.87 * channels;
            var fog: f32 = exp(-h * (17.0 + 13.0 * j)) * (0.267 + 0.94 * channels);
            mountain = mix(mountain, vec3f(1.01, 0.81, 0.91), sat(fog));
            mountain += vec3f(3.19, 1.18, 0.39) * exp(-r * 10.7) * (0.3 + 0.7 * exp(-max(0.0, valley) * 59.0));
            col = mix(col, mountain, smoothstep(-0.0014, 0.0014, valley));
        }
    }
    return col;
}

fn horizonVista(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var sunDir: vec3f = sun();
    var h: f32 = max(0.0, ray.y);
    var r: f32 = length(ray - sunDir);
    var sunDot: f32 = dot(ray, sunDir);
    var antiSolar: f32 = sat(0.5 - 0.5 * sunDot);

    // 360-degree alpine sunrise dome: peach-apricot sunrise grading smoothly to rosy twilight opposite the sun
    var skyLow: vec3f = mix(vec3f(1.36, 0.71, 0.43), vec3f(0.96, 0.62, 0.74), antiSolar * 0.64);
    var skyMid: vec3f = mix(vec3f(1.03, 0.521, 0.59), vec3f(0.79, 0.49, 0.67), antiSolar * 0.52);
    var skyHigh: vec3f = mix(vec3f(0.25, 0.37, 0.77), vec3f(0.19, 0.29, 0.68), antiSolar * 0.35);
    var col: vec3f = mix(skyLow, skyMid, smoothstep(0.02, 0.23, h));
    col = mix(col, skyHigh, smoothstep(0.12, 0.62, h));
    // Subtle anti-solar Belt of Venus glow above the opposite twilight rim
    col += vec3f(0.24, 0.09, 0.13) * antiSolar * exp(-sq((h - 0.11) * 7.8));

    // Seam-free 2D Cartesian dome projection for high morning cirrus and altocumulus bands
    var domeScale: f32 = 1.0 / (0.21 + h + 0.16 * h * h);
    var dome: vec2f = ray.xz * domeScale + eye.xz * 0.0009;
    var windU: f32 = dome.x * 0.84 - dome.y * 0.54;
    var windV: f32 = dome.x * 0.54 + dome.y * 0.84;
    var cirrusCoord: vec2f = vec2f(windU * 0.86, windV * 2.15 - windU * 0.31) + vec2f(0.036 * sin(t), 0.025 * cos(t));
    var cirrusWarp: f32 = noise2(cirrusCoord * 2.6 + vec2f(4.1, 1.7));
    var cirrusBand: f32 = fbm(cirrusCoord * 1.45 + vec2f(cirrusWarp * 0.42, -cirrusWarp * 0.24));
    var cirrusFine: f32 = fbm(cirrusCoord * vec2f(3.4, 6.2) + vec2f(cirrusBand * 2.35, -cirrusBand * 0.85));
    var sunStep: vec2f = vec2f(sunDir.x * 0.84 - sunDir.z * 0.54, sunDir.x * 0.54 + sunDir.z * 0.84) * 0.085;
    var cirrusSun: f32 = fbm((cirrusCoord + sunStep) * 1.45 + vec2f(cirrusWarp * 0.42, -cirrusWarp * 0.24));
    var cirrusEdge: f32 = sat((cirrusBand - cirrusSun) * 2.4 + 0.48);
    var horizonFade: f32 = smoothstep(0.025, 0.21, h) * (1.0 - 0.34 * smoothstep(0.62, 0.98, h));
    var cirrusMask: f32 = smoothstep(0.43, 0.77, cirrusBand * 0.60 + cirrusFine * 0.48) * horizonFade;
    var cirrusShadow: vec3f = mix(vec3f(1.18, 0.46, 0.44), vec3f(0.78, 0.43, 0.57), antiSolar * 0.65);
    var cirrusBright: vec3f = mix(vec3f(1.78, 0.58, 0.37), vec3f(1.54, 1.12, 0.80), exp(-r * 2.4));
    var cirrusTone: vec3f = mix(cirrusShadow, cirrusBright, sat(0.32 + 0.68 * cirrusEdge));
    col = mix(col, cirrusTone, cirrusMask * 0.77);

    // Lower backlit peach-coral dawn lenticular ribbons near the mid-sky
    var ribbonCoord: vec2f = vec2f(windU * 0.58 + 3.2, windV * 1.68 + 1.9) + vec2f(0.022 * sin(t + 1.1), 0.017 * cos(t + 1.1));
    var ribbonVal: f32 = fbm(ribbonCoord * vec2f(1.9, 3.3) + vec2f(cirrusWarp * 0.28));
    var ribbonBand: f32 = smoothstep(0.03, 0.16, h) * (1.0 - smoothstep(0.24, 0.52, h));
    var ribbonMask: f32 = smoothstep(0.51, 0.82, ribbonVal) * ribbonBand;
    var ribbonTone: vec3f = mix(vec3f(1.42, 0.64, 0.56), vec3f(1.88, 0.94, 0.48), exp(-r * 2.1));
    col = mix(col, ribbonTone, ribbonMask * 0.46);

    // Radiant low golden sun disk, broad Mie scatter, and 3D tangent-plane diffraction spokes
    var sunAbove: f32 = smoothstep(-0.04, 0.02, ray.y);
    col += vec3f(1.55, 0.71, 0.17) * (exp(-r * 8.7) * 0.73 + exp(-r * 28.0) * 2.6) * (0.4 + 0.6 * sunAbove);
    col += vec3f(5.8, 4.4, 2.4) * (1.0 - smoothstep(0.013, 0.016, r)) * sunAbove;

    var sunRight: vec3f = normalize(vec3f(sunDir.z, 0.0, -sunDir.x));
    var sunUp: vec3f = cross(sunDir, sunRight);
    var spoke: vec2f = vec2f(dot(ray - sunDir, sunRight), dot(ray - sunDir, sunUp));
    var angle: f32 = atan2(spoke.y, max(abs(spoke.x), 0.000001));
    col += vec3f(2.8, 1.61, 0.51) * exp(-r * 19.0) * pow(abs(cos(angle * 7.0)), 23.0) * sunAbove;

    // 360-degree cylindrical-parallax Andean alpine salt-basin mountain ring (4 periodic strata)
    var horizSq: f32 = dot(ray.xz, ray.xz);
    if (h < 0.36 && horizSq > 0.000001) {
        var sunAz: f32 = atan2(sunDir.x, sunDir.z);
        var eyeRad: f32 = length(eye.xz);
        var panEye: vec2f = eye.xz / (1.0 + eyeRad / 180.0);
        var projB: f32 = dot(panEye, ray.xz);
        var eyeDot: f32 = dot(panEye, panEye);
        for (var k: i32 = 0; k < 4; k++) {
            var j: f32 = f32(k);
            var ringRadius: f32 = 468.0 - 60.0 * j;
            var quadC: f32 = eyeDot - ringRadius * ringRadius;
            var disc: f32 = max(0.0, projB * projB - horizSq * quadC);
            var hitDist: f32 = (-projB + sqrt(disc)) / horizSq;
            var hitXZ: vec2f = panEye + ray.xz * hitDist;
            var elev: f32 = max(0.0, (eye.y + ray.y * hitDist) / ringRadius);
            if (elev >= 0.36) { continue; }
            var az: f32 = atan2(hitXZ.x, hitXZ.y);
            var uRing: f32 = fract(az * 0.15915494309 + 0.5);
            var azDelta: f32 = abs(panWrap(az - sunAz + 3.14159265359, 6.28318530718) - 3.14159265359);
            var passOpen: f32 = 0.51 + 0.56 * smoothstep(0.04, 0.72, azDelta);
            var broadScale: f32 = 0.86 + 0.28 * panRingFbm4(vec2f(uRing * 5.0 + 0.29 * j, 6.3 * j + 2.1), 5.0);
            var terrain: f32 = panRingFbm4(vec2f(uRing * 12.0 + 0.17 * j, 17.4 * j + 0.5), 12.0);
            var level: f32 = (0.047 + 0.184 * terrain - 0.027 * j) * passOpen * broadScale;
            var valley: f32 = level - elev;
            if (valley < -0.003) { continue; }
            var ridgeL: f32 = panRingFbm4(vec2f(uRing * 12.0 - 0.06 + 0.17 * j, 17.4 * j + 0.5), 12.0);
            var ridgeR: f32 = panRingFbm4(vec2f(uRing * 12.0 + 0.06 + 0.17 * j, 17.4 * j + 0.5), 12.0);
            var ridgeSlope: f32 = clamp((ridgeR - ridgeL) * 4.5, -1.0, 1.0);
            var detailPeriod: f32 = 96.0 - 12.0 * j;
            var warpVal: f32 = panRingNoise(vec2f(uRing * detailPeriod * 2.0, elev * 21.1 + 1.3 * j), detailPeriod * 2.0);
            var channels: f32 = panRingFbm4(vec2f(uRing * detailPeriod + elev * 4.2 + warpVal * 0.75, 118.0 * elev + 0.75 * j), detailPeriod);
            var mountain: vec3f = mix(vec3f(0.067, 0.061, 0.19), vec3f(0.66, 0.36, 0.43), 0.77 - 0.221 * j);
            mountain *= 0.47 + 0.87 * channels;
            // High-altitude snow ridges and sunrise alpenglow on opposite-facing cordillera slopes
            var snowMask: f32 = smoothstep(0.095 - 0.015 * j, 0.185 - 0.02 * j, elev) * smoothstep(0.36, 0.74, channels);
            var sunFace: f32 = sat(0.55 + 0.45 * ridgeSlope * sin(az - sunAz));
            var alpenglow: vec3f = mix(vec3f(0.88, 0.76, 0.92), vec3f(1.52, 0.92, 0.78), sat(antiSolar * 0.85 + 0.15) * sunFace);
            mountain = mix(mountain, alpenglow, snowMask * (0.42 + 0.28 * antiSolar));
            var fog: f32 = exp(-elev * (17.0 + 13.0 * j)) * (0.267 + 0.94 * channels);
            var mistTint: vec3f = mix(vec3f(1.01, 0.81, 0.91), vec3f(0.85, 0.72, 0.89), antiSolar * 0.55);
            mountain = mix(mountain, mistTint, sat(fog));
            mountain += vec3f(3.19, 1.18, 0.39) * exp(-r * 10.7) * (0.3 + 0.7 * exp(-max(0.0, valley) * 59.0));
            col = mix(col, mountain, smoothstep(-0.0014, 0.0014, valley));
        }
    }

    // Smooth atmospheric salt-flat shimmer for grazing below-horizon brine blend rays
    if (ray.y < 0.0) {
        var flatMist: vec3f = mix(vec3f(1.06, 0.78, 0.82), vec3f(0.81, 0.69, 0.86), antiSolar * 0.62);
        flatMist += vec3f(1.25, 0.62, 0.24) * exp(-r * 7.2);
        col = mix(col, flatMist, smoothstep(0.0, 0.045, -ray.y) * 0.58);
    }
    return col;
}

fn horizon(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var motion: f32 = seleniteView();
    var authored: vec3f = vec3f(0.0);
    if (motion < 1.0) { authored = horizonAuthored(eye, ray, t); }
    if (motion <= 0.0) { return authored; }
    var vista: vec3f = horizonVista(eye, ray, t);
    if (motion >= 1.0) { return vista; }
    return mix(authored, vista, motion);
}

fn facet(q: vec3f, size: vec3f) -> vec3f {
    var edge: vec3f = size-abs(q);
    var side: vec3f = 2.0*step(vec3f(0.0),q)-vec3f(1.0);
    var n: vec3f = vec3f(side.x,0.0,0.0);
    if (edge.y<edge.x) { n = vec3f(0.0,side.y,0.0); }
    if (edge.z<min(edge.x,edge.y)) { n = vec3f(0.0,0.0,side.z); }
    var cut: f32 = 0.55*size.x+0.74*size.z-abs(q.x)*0.74-abs(q.z);
    if (cut<min(edge.x,min(edge.y,edge.z))) { n = normalize(vec3f(0.74*side.x,0.0,side.z)); }
    var tip: f32 = q.y+q.x*0.64+q.z*0.46;
    if (size.y-0.31*size.x-abs(tip)<min(cut,min(edge.x,min(edge.y,edge.z)))) {
        n = (2.0*step(0.0,tip)-1.0)*normalize(vec3f(0.64,1.0,0.46));
    }
    return n;
}
fn incidentSky(dir: vec3f) -> vec3f {
    var r: f32 = length(dir-sun());
    var color: vec3f = mix(vec3f(0.061,0.151,0.31),vec3f(0.61,0.72,1.16),smoothstep(0.036,0.41,dir.y));
    color += vec3f(1.38,0.61,0.26)*exp(-9.37*abs(dir.y-0.14));
    color += vec3f(3.19,1.64,0.53)*exp(-9.0*r);
    color += vec3f(12.0,9.0,4.61)*exp(-43.0*r);
    return color;
}
fn crystal(p: vec3f, ray: vec3f, hit: vec3f, t: f32) -> vec3f {

    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var rel: vec3f = p-origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    var size: vec3f = vec3f(u.w,v.w,w.w);
    var localFace: vec3f = facet(q,size);
    var normal: vec3f = localFace.x*u.xyz+localFace.y*v.xyz+localFace.z*w.xyz;
    var inside: vec3f = refract(ray,normal,0.651);
    var dir: vec3f = vec3f(dot(inside,u.xyz),dot(inside,v.xyz),dot(inside,w.xyz));
    var span: vec2f = cutCrystal(q,dir,size);
    var depth: f32 = clamp(span.y,0.0,6.0);
    var exitPoint: vec3f = q+depth*dir;
    var other: vec3f = facet(exitPoint,size);
    var rear: vec3f = other.x*u.xyz+other.y*v.xyz+other.z*w.xyz;
    var incidence: f32 = abs(dot(rear,inside));
    var critical: f32 = 1.0-2.36*(1.0-sq(incidence));
    var outgoing: vec3f = reflect(inside,rear);
    if (critical>0.0) { outgoing = 1.536*(inside-incidence*rear)+sqrt(critical)*rear; }
    var facing: f32 = sat(-dot(ray,normal));
    var fresnel: f32 = 0.054+0.88*pow(1.0-facing,4.1);
    var key: f32 = origin.w;
    var line: f32 = q.x+q.z*0.63+key*41.0;
    var stria: f32 = fbm(vec2f(line*57.0,q.y*1.24));
    var scratch: f32 = noise2(vec2f(line*291.0,q.y*1.3));
    var faceY: f32 = exitPoint.y+0.437*exitPoint.x+0.83*exitPoint.z+key*16.0;
    var veil: f32 = fbm(vec2f(faceY*3.2,exitPoint.x*3.1));
    var band: f32 = faceY+0.085*veil+0.012*stria;
    var facetY: f32 = floor(band*1.83);
    var fault: f32 = abs(fract(band*1.83)-0.21-0.57*hashCell(vec2i(vec2f(facetY,floor(key*341.0)))));
    var cleave: f32 = (0.016+1.15*sq(veil)*stria)*exp(-62.0*fault);
    var rainbow: vec3f = exp(-34.0*abs(vec3f(fault)-vec3f(0.103,0.171,0.231)));
    var blaze: f32 = smoothstep(0.59,0.87,veil+0.087*stria);
    var edge: vec3f = size-abs(q);
    var bevel: f32 = 0.55*size.x+0.74*size.z-abs(q.x)*0.74-abs(q.z);
    var tip: f32 = size.y-0.31*size.x-abs(q.y+0.64*q.x+0.46*q.z);
    var side: f32 = min(edge.x,edge.z);
    var rim: f32 = exp(-max(0.0,min(side+bevel,min(side,bevel)+min(edge.y,tip)))*188.0/max(0.16,size.x))*smoothstep(0.04,0.51,size.x);
    var tint: vec3f = exp(-vec3f(1.17,0.57,0.25)*depth*(0.31+0.91*stria));
    var sky: vec3f = incidentSky(outgoing);
    var motion: f32 = seleniteView();
    if (motion>0.0) {
        // A second ray returns from the cleavage plane. Its path length
        // sets both the attenuation and the width of the spectral rim.
        var returnRay: vec3f = reflect(inside,rear);
        var run: f32 = min(2.1,depth*(0.5+fresnel));
        var edgeSpread: f32 = (0.002+0.011*run)*(0.26+stria);
        var wedge: vec3f = normal-dot(normal,outgoing)*outgoing;
        var spectrum: vec3f = vec3f(incidentSky(normalize(outgoing+edgeSpread*wedge)).r,
                             sky.g,incidentSky(normalize(outgoing-edgeSpread*wedge)).b);
        var echo: vec3f = incidentSky(returnRay)*exp(-run*vec3f(0.78,0.43,0.27));
        var glintWeight: f32 = 0.17+0.57*exp(-11.0*abs(critical));
        sky = mix(sky,mix(spectrum,echo,glintWeight),motion*uniforms.luster);
    }
    if (critical<=0.0) { sky *= vec3f(0.37,0.78,1.19); }
    var body: vec3f = sky*tint*(0.031+1.12*stria+0.43*scratch);
    var refracted: vec3f = incidentSky(normalize(mix(ray,inside,0.37)));
    body += refracted*vec3f(0.49,0.29,0.19)*(0.09+0.81*sq(veil));
    var light: vec3f = mix(body,incidentSky(reflect(ray,normal)),fresnel);
    var pulse: f32 = 0.52+0.48*cos(2.0*t-2.0*p.y+key*9.0);
    light += (vec3f(2.39,1.51,0.85)*(cleave+rim)+rainbow*blaze*(0.44+2.14*sq(pulse)))*(0.23+1.04*uniforms.luster);
    var lit: f32 = transmission(p);
    var reach: f32 = smoothstep(0.19,0.61,noise2(vec2f(line*3.41,q.y*0.59)));
    var windowLight: vec3f = haze(ray)*vec3f(1.18,0.73,0.58);
    windowLight += vec3f(4.79,1.49,0.29)*pow(facing,4.0)*sq(veil);
    var warmthMix: f32 = 0.051+0.37*sq(reach);
    light = mix(light,windowLight*(0.37+0.81*stria),warmthMix);
    var glint: f32 = noise2(vec2f(8.71*line,1.33*q.y+19.0*key));
    var plate: vec2f = vec2f(3.1*line+q.y*0.59,3.6*faceY+1.9*exitPoint.x);
    var flaw: f32 = fbm(plate+vec2f(7.93*key));
    var facets: f32 = fbm(vec2f(3.71*line,0.87*exitPoint.y+0.57*q.z));
    var layers: f32 = smoothstep(0.54,0.94,flaw+0.043*scratch)*sq(glint)*(0.22+1.59*facets);
    var depthHue: f32 = smoothstep(0.31,0.83,glint);
    var warmth: vec3f = mix(vec3f(0.011,0.54,1.46),vec3f(3.71,1.41,0.371),depthHue);
    light = mix(light,vec3f(0.018,0.121,0.36)*tint,0.62*sq(1.0-flaw));
    light += warmth*layers*(1.91+2.23*stria);
    light += vec3f(3.41,1.761,0.614)*pow(stria,5.0)*(0.19+0.63*lit+3.8*layers);
    var chips: f32 = noise2(vec2f(111.0*(q.x-q.z*0.771)+0.79*stria,q.y*16.3+2.71*glint));
    light += vec3f(2.17,1.39,0.91)*smoothstep(0.89,0.998,chips)*sq(flaw);
    var thread: f32 = abs(plate.y*0.034+exitPoint.x*1.68+0.061*flaw);
    light += vec3f(2.31,1.61,0.87)*exp(-82.0*abs(fract(thread*0.81)-0.5))*(0.011+0.41*sq(glint));
    light *= vec3f(0.63,0.69,0.83)+lit*vec3f(0.62,0.53,0.42);
    light += vec3f(0.43,0.19,0.086)*exp(-max(0.0,p.y)*1.72);
    return light;
}
fn distant(eye: vec3f, ray: vec3f, hit: vec3f, t: f32) -> vec3f {
    if (hit.y < 0.0) { return horizon(eye,ray,t); }
    var p: vec3f = eye+ray*hit.x;
    var fog: f32 = exp(-hit.x*(0.008+0.026*exp(-0.72*max(0.0,p.y))));
    return mix(haze(ray),crystal(p,ray,hit,t),fog);
}

fn brine(q: vec2f) -> f32 {
    var id: vec2f = floor(q);
    var f: vec2f = fract(q);
    var nearD: f32 = 8.0;
    var nextD: f32 = 8.0;
    for (var i: i32 = -1; i <= 1; i++) {
        for (var j: i32 = -1; j <= 1; j++) {
            var v: vec2f = vec2f(f32(i),f32(j));
            var d: vec2f = v+vec2f(0.2)+0.6*vec2f(hashCell(vec2i(v+id)),hashCell(vec2i(v+id+vec2f(7.0,51.0))))-f;
            var r: f32 = dot(d,d);
            nextD = min(nextD,max(r,nearD));
            nearD = min(r,nearD);
        }
    }
    return sqrt(nextD)-sqrt(nearD);
}

fn poolRay(p: vec3f, ray: vec3f, t: f32, dist: f32) -> vec3f {
    var q: vec2f = p.xz*vec2f(1.73,8.47);
    var off: vec2f = vec2f(sin(t),cos(t));
    var swell: f32 = noise2(q*0.63+off);
    var ripple: f32 = noise2(q*3.1+off*2.0+vec2f(swell));
    var motion: f32 = seleniteView();
    if (motion>0.0) {
        var footprint: f32 = dist*rigFov()/max(1.0,min(uniforms.resolution.y,uniforms.resolution.x*1.24));
        var grain: f32 = footprint/max(0.071,-ray.y);
        var rough: f32 = smoothstep(0.009,0.051,grain);
        ripple = mix(ripple,0.5,motion*rough*0.86);
        swell = mix(swell,0.5,motion*smoothstep(0.074,0.28,grain));
    }
    var wind: f32 = uniforms.chop*(0.23+0.74*exp(-dist*0.086));
    var normal: vec3f = normalize(vec3f((swell-0.5)*0.057*wind,1.0,(ripple+swell-1.0)*0.086*wind));
    var reflected: vec3f = reflect(ray,normal);
    reflected.y = max(0.001,reflected.y);
    var ideal: vec3f = vec3f(ray.x,-ray.y,ray.z);
    var delta: vec3f = reflected-ideal;
    return normalize(ideal+delta*min(1.0,0.174/max(0.00001,dist*length(delta))));
}

// Resolve a reflected crust or crystal against the same water contact.
// Only a newly visible bank needs a second sample during the camera blend.
fn saltMirror(p: vec3f, reflected: vec3f, t: f32, motion: f32) -> vec3f {
    var farHit: vec3f = trace(p,reflected,64,0.0,210.0,vec2i(0));
    var shelf: f32 = hill(p,reflected,farHit.x);
    var mirror: vec3f = vec3f(0.0);
    var added: bool = farHit.y>=384.0;
    for (var sp: i32 = 0; sp < 2; sp++) {
        if (sp == 1) {
            if (!(added && motion>0.0 && motion<1.0)) { break; }
            if (farHit.y>=384.0) { farHit = traceRange(p,reflected,64,0.0,210.0,vec2i(0),4); }
            shelf = terrace(p,reflected,farHit.x,true);
        }
        var sampleCol: vec3f = vec3f(0.0);
        if (shelf<farHit.x) {
            var stone: vec3f = p+reflected*shelf;
            if (sp == 0) { added = saltPanel(stone.xz)!=0; }
            sampleCol = crust(stone,reflected,shelf);
        } else {
            sampleCol = distant(p,reflected,farHit,t);
        }
        if (sp == 0) { mirror = sampleCol; } else { mirror = mix(sampleCol,mirror,motion); }
    }
    return mirror;
}

fn saltWater(eye: vec3f, ray: vec3f, t: f32, floorT: f32, motion: f32) -> vec4f {
    var p: vec3f = eye+ray*floorT;
    var reflected: vec3f = poolRay(p,ray,t,floorT);
    var mirror: vec3f = saltMirror(p,reflected,t,motion);
    var spec: f32 = exp(-length(reflected-sun())*71.0);
    var mineral: f32 = fbm(p.xz*2.74);
    var direct: f32 = transmission(p);
    var ground: vec3f = mix(vec3f(0.031,0.063,0.17),vec3f(0.37,0.171,0.19),mineral);
    var color: vec3f = mix(ground,mirror,0.302+0.58*sq(1.0+ray.y));
    var q: vec2f = p.xz*1.15+vec2f(0.06*sin(t),0.06*cos(t));
    var tide: f32 = noise2(q*3.19+vec2f(sin(t),cos(t)));
    q += vec2f(0.083*tide+0.27*mineral);
    var lines: vec3f = vec3f(brine(q+vec2f(0.016,0.0)),brine(q),brine(q-vec2f(0.016,0.01)));
    var prism: vec3f = exp(-43.0*lines);
    if (motion>0.0) {
        // Filter the fine polygon rims over the projected footprint.
        var footprint: f32 = floorT*rigFov()/max(1.0,min(uniforms.resolution.y,uniforms.resolution.x*1.24));
        var width: f32 = min(0.16,0.74*footprint/max(0.12,-ray.y));
        var gain: f32 = inverseSqrt(1.0+sq(43.0*width));
        prism = mix(prism,gain*exp((-43.0*gain)*lines),motion);
    }
    var scatter: f32 = exp(-0.174*floorT)*uniforms.luster*(0.13+2.41*sq(tide));
    color += prism*vec3f(1.21,0.93,1.62)*scatter;
    color *= vec3f(0.68,0.79,0.91)+direct*vec3f(0.43,0.24,0.12);
    color += vec3f(3.71,1.41,0.33)*spec*direct;
    if (motion>0.0) {
        var horizonMix: f32 = smoothstep(121.0,210.0,floorT)*motion;
        if (horizonMix>0.0) { color = mix(color,horizon(eye,ray,t),horizonMix); }
    }
    return vec4f(color,floorT);
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var motion: f32 = seleniteView();
    var floorT: f32 = min(210.0,eye.y/max(0.00001,-ray.y));
    var hit: vec3f = trace(eye,ray,0,0.0,floorT,vec2i(0));
    var beach: f32 = hill(eye,ray,hit.x);
    var layer: vec4f = vec4f(0.0);
    var added: bool = hit.y>=384.0;
    for (var dp: i32 = 0; dp < 2; dp++) {
        if (dp == 1) {
            if (!added || motion<=0.0 || motion>=1.0) { return layer; }
            if (hit.y>=384.0) { hit = traceRange(eye,ray,0,0.0,floorT,vec2i(0),4); }
            beach = terrace(eye,ray,hit.x,true);
        }
        var sampleVal: vec4f = vec4f(0.0);
        if (beach<hit.x) {
            var p: vec3f = eye+ray*beach;
            sampleVal = vec4f(crust(p,ray,beach),beach);
            if (dp == 0) { added = saltPanel(p.xz)!=0; }
        } else if (hit.y>=0.0 || floorT>=210.0) {
            sampleVal = vec4f(distant(eye,ray,hit,t),hit.x);
        } else {
            sampleVal = saltWater(eye,ray,t,floorT,motion);
            if (dp == 0) { return sampleVal; }
        }
        if (dp == 0) { layer = sampleVal; } else { return mix(sampleVal,layer,motion); }
    }
    return layer;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
