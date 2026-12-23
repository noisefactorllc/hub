// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    icebergs: f32,
    glacierBlue: f32,
    ripples: f32,
    twilight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var grainSampler: sampler;
@group(0) @binding(2) var floeTex: texture_2d<f32>;
@group(0) @binding(3) var groupTex: texture_2d<f32>;
@group(0) @binding(4) var ridgeTex: texture_2d<f32>;
@group(0) @binding(5) var grainTex: texture_2d<f32>;
@group(0) @binding(6) var cloudTex: texture_2d<f32>;
@group(0) @binding(7) var stonesTex: texture_2d<f32>;
@group(0) @binding(8) var mirrorTex: texture_2d<f32>;
@group(0) @binding(9) var bandsTex: texture_2d<f32>;
@group(0) @binding(10) var boundTex: texture_2d<f32>;
@group(0) @binding(11) var peaksTex: texture_2d<f32>;
@group(0) @binding(12) var cornersTex: texture_2d<f32>;

@group(0) @binding(13) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(14) var<uniform> viewTanHalfFov: f32;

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


fn swing() -> f32 {
    if (!rigChanged()) { return 0.0; }
    // Resolve the quarter-turn through the dominant component. The
    // matrix can carry a signed zero exactly on the transverse axis.
    var x: f32 = -viewMatrix[0].z;
    var z: f32 = viewMatrix[2].z;
    if (abs(x)>abs(z)) { return sign(x)*(1.57079632679-atan(z/abs(x))); }
    if (abs(z)<0.000001) { return 0.0; }
    return atan2(x,z);
}

fn survey() -> f32 {
    var pitch: f32 = abs(viewMatrix[1].z);
    // A frustum containing the pole needs all longitudes. Overscan
    // the wrap by a texel on either side for the filtered lookups.
    var lens: f32 = max(0.0,rigFov()-1.0);
    var pole: f32 = pitch+0.235*lens;
    return min(6.31,2.24+1.19*lens+4.07*smoothstep(0.31,0.84,pole));
}

fn principal(a: f32) -> f32 {
    return a-6.28318530718*floor(a/6.28318530718+0.5);
}

fn bearingOf(ray: vec3f) -> f32 {
    if (!rigChanged()) { return atan2(ray.x, max(0.00001, ray.z)); }
    return principal(atan2(ray.x,ray.z)+0.479-swing())-0.479;
}

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn shore(x: f32) -> f32 {
    var t: f32 = x*0.2617993878;
    return 2.411+0.191*sin(t)+0.139*sin(3.0*t+0.36)+0.085*sin(8.0*t+2.17);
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

fn mineral(p: vec2f) -> vec4f {
    let p0 = abs(fract(p*0.5)*2.0-vec2f(1.0))*574.999;
    return textureSampleLevel(grainTex,grainSampler,(p0+vec2f(0.5))/576.0,0.0);
}

fn skyLight(ray: vec3f) -> vec3f {
    let az = bearingOf(ray);
    let q = clamp(vec2f(((az+0.479)/survey()+0.5)*704.0,sqrt(abs(ray.y))*176.0)-vec2f(0.5),vec2f(0.0),vec2f(702.99,174.99));
    return textureSampleLevel(cloudTex,grainSampler,(q+vec2f(0.5))/vec2f(704.0,176.0),0.0).rgb;
}

fn massif(p: vec2i) -> vec4f {
    return textureLoad(ridgeTex,clamp(p,vec2i(0),vec2i(1791,160)),0);
}

// Follow a radial cross-section through the moraine, tongue and cirque.

fn valley(ray: vec3f) -> vec3f {
    var col: vec3f = skyLight(ray);
    if (ray.y > 0.41) { return col; }
    var az: f32 = bearingOf(ray) + 0.479;
    var x: f32 = clamp((az / survey() + 0.5) * 1792.0 - 0.5, 0.0, 1790.99);
    var y: f32 = max(-0.017, ray.y);
    for (var group: i32 = 0; group < 5; group++) {
        var tile: vec2i = vec2i(i32(x),group);
        var tops: vec4f = mix(textureLoad(boundTex,tile,0),textureLoad(boundTex,tile+vec2i(1,0),0),fract(x));
        for (var m: i32 = 0; m < 4; m++) {
            if (tops[m]<y) { continue; }
            var row: i32 = group*32+m*8;
            var lastH: f32 = -0.033;
            for (var k: i32 = 0; k <= 8; k++) {
                var i: i32 = row+k;
                var cell: vec2i = vec2i(i32(x), i);
                var a: vec4f = massif(cell);
                var b: vec4f = massif(cell + vec2i(1, 0));
                var h: f32 = mix(a.x, b.x, fract(x));
                if (h >= y) {
                    var v: f32 = sat((y - lastH) / max(0.00001, h - lastH));
                    var data: vec4f = mix(a, b, fract(x));
                    var previous: vec4f = mix(massif(cell - vec2i(0, 1)), massif(cell + vec2i(1, -1)), fract(x));
                    var soil: vec4f = mix(previous, data, v);
                    var dz: f32 = h - lastH;
                    var dx: f32 = mix(massif(cell+vec2i(1,-1)).x-massif(cell-vec2i(0,1)).x,b.x-a.x,v);
                    var hard: f32 = 1.0-smoothstep(0.12,0.671,soil.y);
                    var n: vec3f = normalize(vec3f(-dx*(236.0+246.0*hard), 1.0, -dz*(59.0+46.0*hard)));
                    var sun: f32 = sat(dot(n, normalize(vec3f(-0.92, 0.21, 0.053))));
                    var snow: f32 = smoothstep(0.179, 0.543, soil.y - (0.38 - 0.213 * soil.w) * (1.0 - n.y) + 0.40 * (soil.z - 0.72));
                    // Crisp dark Icelandic basalt ridges contrasting with bright blue-white glacier tongue.
                    var rock: vec3f = vec3f(0.021, 0.029, 0.046) * (0.68 + 0.88 * soil.z);
                    var crevasse: vec3f = mix(vec3f(0.076, 0.121, 0.173), vec3f(0.234, 0.276, 0.337), smoothstep(0.22, 0.78, soil.z));
                    var outcrop: vec3f = mix(rock, crevasse, snow);
                    var key: vec3f = vec3f(0.31, 0.36, 0.43) * (0.64 + 0.36 * sat(n.y)) + vec3f(0.68, 0.461, 0.321) * sun * (0.55 + 0.55 * uniforms.twilight);
                    // Light trapped in the blue snout keeps steep, shaded
                    // cavities translucent even below the powder line.
                    var scatter: vec3f = vec3f(0.062,0.125,0.173)*(0.41+0.764*sat(soil.z));
                    outcrop = mix(outcrop,scatter,soil.w*(0.91-0.82*snow));
                    outcrop *= key;
                    var talus: vec4f = mineral(vec2f(az*2.381+0.009*soil.z,0.911*y+0.113*f32(i)));
                    var ashLine: f32 = smoothstep(0.59,0.78,talus.y+0.23*(1.0-talus.z));
                    outcrop *= (0.68+0.641*talus.x)*(1.0-snow*ashLine*0.409);
                    outcrop += vec3f(0.006,0.011,0.024)*(1.0-snow)*sq(sat(1.0-n.y));
                    var f: f32 = f32(i) / 160.0;
                    // The distant slopes share the horizon skylight.
                    var haze: f32 = smoothstep(0.08, 1.0, f) * (0.129 + 0.107 * (1.0 - smoothstep(-0.005, 0.11, ray.y)));
                    var horizonMist: vec3f = mix(col, vec3f(0.048, 0.078, 0.126), 0.93);
                    return mix(outcrop, horizonMist, haze);
                }
                lastH = h;
            }
        }
    }
    return col;
}

fn slab(i: i32, j: i32) -> vec4f { return textureLoad(floeTex,vec2i(j,i),0); }

fn relative(p: vec3f, origin: vec3f) -> vec3f {
    var delta: vec3f = p-origin;
    return vec3f(wrapMod(delta.x+12.0,24.0)-12.0,delta.yz);
}

// Lobes of ablation in the local frame of each floe. The same
// ellipsoids carve the silhouette, its reflection and the buried edge.
fn pocket(i: i32, k: i32) -> vec4f {
    var a: f32 = hashCell(vec2i(vec2f(f32(i),f32(k)+43.0)));
    var b: f32 = hashCell(vec2i(vec2f(f32(i),f32(k)+63.0)));
    if (k==0) { return vec4f(-0.416+0.27*b,0.192+0.144*a,-0.723+0.107*b,0.154+0.071*a); }
    if (k==1) { return vec4f(0.216+0.22*b,0.174+0.15*a,-0.731+0.137*b,0.174+0.071*a); }
    return vec4f(0.23*(b-0.5),0.213+0.12*a,-0.732,0.166+0.081*b);
}

fn stretch(k: i32) -> vec3f {
    if (k==2) { return vec3f(0.881,0.721,1.19); }
    return vec3f(0.811,0.51,1.1);
}

// Intersect the front and rear faces of each convex cut, retaining
// the entry facet and the chord length through cold ice.
fn traceIce(eye: vec3f, ray: vec3f, limit: f32, gems: bool, secondary: bool) -> vec4f {
    var best: vec4f = vec4f(limit,-1.0,0.0,0.0);
    // Intersect each slab in the direction of travel. Near parallel
    // rays use the full segment, leaving the final test to the hull.
    var sense: f32 = 2.0*step(0.0,ray.z)-1.0;
    var dzRay: f32 = sense*max(0.00001,abs(ray.z));
    var slope: f32 = ray.x/dzRay;
    var mask: u32 = 16777215u;
    var bias: i32 = 0;
    if (!secondary) {
        var az: f32 = bearingOf(ray);
        var lane: i32 = i32(clamp(((az+0.479)/survey()+0.5)*1536.0,0.0,1535.0));
        var bits: vec2f = textureLoad(bandsTex,vec2i(lane,0),0).xy;
        mask = u32(bits.x);
        if (gems) { mask = u32(bits.y); }
        if (abs(az+0.479)>0.5*survey()) { mask = 16777215u; }
    }
    if (secondary && gems && ray.z>=0.0 && limit<=3.0 && eye.z>=0.0 && eye.z<4.5) {
        var col: i32 = i32(clamp(wrapMod(eye.x,24.0)/0.1875,0.0,127.0));
        var row: i32 = i32(clamp(eye.z/0.375,0.0,11.0));
        var localBits: vec4f = textureLoad(bandsTex,vec2i(128*row+col,0),0);
        mask = u32(localBits.z);
        if (ray.x>=0.0) { mask = u32(localBits.w); }
    }
    if (gems) { bias = 21; } else { mask &= 2097151u; }
    while (mask!=0u) {
        var bit: u32 = mask & (~mask+1u);
        var cluster: i32 = bias+i32(bitcast<u32>(f32(bit))>>23u)-127;
        mask ^= bit;
        var center: vec4f = textureLoad(groupTex,vec2i(0,cluster),0);
        var extent: vec4f = textureLoad(groupTex,vec2i(1,cluster),0);
        var dz: f32 = center.z-eye.z;
        if (dz*sense+extent.z<0.0 || dz*sense-extent.z>abs(ray.z)*best.x) { continue; }
        var gap: f32 = wrapMod(eye.x+dz*slope-center.x+12.0,24.0)-12.0;
        if (abs(gap)>extent.x+extent.z*abs(slope) && abs(ray.z)>=0.00001) { continue; }
        if (abs((eye.y-center.y)*ray.z+ray.y*dz)>extent.y*abs(ray.z)+extent.z*abs(ray.y)+0.00001) { continue; }
        for (var i: i32 = i32(center.w); i<i32(extent.w); i++) {
            var sphere: vec4f = slab(i,0);
            // Bound the periodic copies by the ray segment crossing
            // the slab's Z interval. Oblique views can see two images.
            var front: f32 = max(0.0,(sphere.z-eye.z-sense*sphere.w)/dzRay);
            var back: f32 = min(best.x,(sphere.z-eye.z+sense*sphere.w)/dzRay);
            if (abs(ray.z)<0.00001) { front = 0.0; back = best.x; }
            if (front>back) { continue; }
            var xc: f32 = eye.x-sphere.x;
            var begin: f32 = ceil((xc+min(front*ray.x,back*ray.x)-sphere.w)/24.0);
            var stop: f32 = floor((xc+max(front*ray.x,back*ray.x)+sphere.w)/24.0);
            for (var copyId: f32 = begin; copyId<=stop; copyId+=1.0) {
                var shift: f32 = 24.0*copyId;
                var o: vec3f = eye-sphere.xyz-vec3f(shift,0.0,0.0);
                var ahead: f32 = -dot(ray,o);
                if (ahead< -sphere.w || ahead>best.x+sphere.w) { continue; }
                var d: vec3f = o+ray*ahead;
                if (dot(d,d)>sphere.w*sphere.w) { continue; }
                var lo: f32 = -1000.0;
                var hi: f32 = 1000.0;
                var face: f32 = 0.0;
                var blend: f32 = sphere.w*0.131;
                for (var j: i32 = 1; j<13; j++) {
                    var plane: vec4f = slab(i,j);
                    var u: f32 = dot(o,plane.xyz);
                    var v: f32 = dot(ray,plane.xyz);
                    var div: f32 = 1.0/max(abs(v),0.0000001);
                    if (v<0.0) { div = -div; }
                    var m: f32 = -u*div;
                    var span: f32 = abs(plane.w*div);
                    var inT: f32 = m-span;
                    var outT: f32 = m+span;
                    if (inT>lo) { face = -sign(div)*f32(j); }
                    var inlet: f32 = max(0.0,1.0-abs(lo-inT)/blend);
                    var exitR: f32 = max(0.0,1.0-abs(hi-outT)/blend);
                    lo = max(lo,inT)+0.25*blend*sq(inlet);
                    hi = min(hi,outT)-0.25*blend*sq(exitR);
                    if (lo>=hi) { break; }
                }
                if (lo<hi && hi>0.001 && lo<best.x) {
                    // An undercut at the waterline and the uneven cleavage of
                    // the surface trim the same solid in both views.
                    var q: vec3f = (o+ray*max(0.0,lo))/sphere.w;
                    var erosionUV: vec2f = vec2f(q.x+0.49*q.z,q.y-0.557*q.z);
                    var peel: vec4f = mineral(erosionUV*0.343+vec2f(f32(i)));
                    var loss: f32 = 0.004+0.067*sq(peel.x)+0.004*(1.0-peel.z);
                    if (gems) {
                        var split: f32 = sat(1.0-abs(q.x-0.347*q.y+0.249*q.z)*3.971);
                        var chip: vec4f = mineral(0.107*erosionUV+vec2f(0.73*f32(i)));
                        var edge: f32 = smoothstep(0.32,0.88,chip.x+0.63*(peel.y-0.41));
                        loss += 0.251*split*split*sat(q.y+0.271)+0.043*sq(1.0-peel.z)+0.123*abs(peel.y-0.464);
                        loss += 0.137*edge+0.061*(1.0-chip.z);
                    } else {
                        loss += 0.084*sq(peel.y)*sat(q.y+0.071)+0.057*bell((eye.y+ray.y*lo-0.083)*9.13);
                    }
                    var cut: f32 = sphere.w*loss;
                    lo += cut;
                    hi -= cut;
                    if (lo>=hi || lo>=best.x || hi<=0.0) { continue; }
                    if (!gems) {
                        var u: vec3f = slab(i,1).xyz;
                        var v: vec3f = slab(i,2).xyz;
                        var w: vec3f = slab(i,3).xyz;
                        var pivot: vec3f = o+lo*ray;
                        var p: vec3f = vec3f(dot(u,pivot),dot(v,pivot),dot(w,pivot))/sphere.w;
                        var dir: vec3f = vec3f(dot(u,ray),dot(v,ray),dot(w,ray));
                        var head: f32 = 0.0;
                        var tail: f32 = (hi-lo)/sphere.w;
                        var entrances: vec3f = vec3f(100.0);
                        var exits: vec3f = vec3f(100.0);
                        for (var k: i32 = 0; k<3; k++) {
                            var pit: vec4f = pocket(i,k);
                            var base: vec3f = (p-pit.xyz)*stretch(k);
                            var along: vec3f = dir*stretch(k);
                            var aa: f32 = dot(along,along);
                            var bb: f32 = dot(base,along);
                            var cc: f32 = dot(base,base)-sq(pit.w);
                            var disc: f32 = bb*bb-aa*cc;
                            if (disc<=0.0) { continue; }
                            var chord: f32 = sqrt(disc);
                            entrances[k] = (-bb-chord)/aa;
                            exits[k] = (-bb+chord)/aa;
                        }
                        // Advance through the union of overlapping hollows.
                        for (var hop: i32 = 0; hop<3; hop++) {
                            var prev: f32 = head;
                            for (var k: i32 = 0; k<3; k++) {
                                if (entrances[k]<=head && exits[k]>head) {
                                    head = exits[k];
                                    face = 13.0+f32(k);
                                }
                            }
                            if (head==prev) { break; }
                        }
                        for (var k: i32 = 0; k<3; k++) {
                            if (entrances[k]>head) { tail = min(tail,entrances[k]); }
                        }
                        hi = lo+tail*sphere.w;
                        lo += head*sphere.w;
                    }
                    if (lo<hi && lo<best.x && hi>0.0) {
                        best = vec4f(max(0.0,lo),f32(i),face,hi-lo);
                    }
                }
            }
        }
    }
    return best;
}

fn floorNode(i: vec2i) -> vec4f {
    return textureLoad(stonesTex,vec2i(i.x%1536,i.y),0);
}
fn bed(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(wrapMod(p.x*64.0-0.5,1536.0),clamp(p.y*64.0+31.5,0.0,318.999));
    var i: vec2i = vec2i(q);
    var f: vec2f = fract(q);
    return mix(mix(floorNode(i),floorNode(i+vec2i(1,0)),f.x),
               mix(floorNode(i+vec2i(0,1)),floorNode(i+vec2i(1,1)),f.x),f.y);
}

// Clip against the beach envelope. Traverse the remaining cells
// front to back, solving ray height minus the bilinear surface exactly.
fn beach(eye: vec3f, ray: vec3f, end: f32) -> f32 {
    var d: f32 = max(0.0,(eye.y-0.445)/(-ray.y));
    var origin: vec2f = eye.xz*64.0+vec2f(-0.5,31.5);
    var v: vec2f = 64.0*ray.xz;
    // A camera over the dunes can enter the finite beach from inland.
    if (origin.y<0.0 && v.y>0.0) { d = max(d,(0.01-origin.y)/v.y); }
    if (origin.y>=319.0 && v.y<0.0) { d = max(d,(318.99-origin.y)/v.y); }
    var inv: vec2f = vec2f(1.0)/max(abs(v),vec2f(0.0000001));
    var side: vec2f = step(vec2f(0.0),ray.xz);
    for (var k: i32 = 0; k<416; k++) {
        if (d>end) { break; }
        var grid: vec2f = origin+d*v;
        if (grid.y<0.0 || grid.y>=319.0) { break; }
        var uv: vec2f = vec2f(wrapMod(floor(grid.x),1536.0),floor(grid.y));
        var y: f32 = eye.y+d*ray.y;
        var high: f32 = textureLoad(peaksTex,vec2i(uv*0.125),0).x;
        var tileEnd: vec2f = abs(side-fract(grid*0.125))*inv*8.0;
        var stepLen: f32 = min(tileEnd.x,tileEnd.y);
        if (y+ray.y*stepLen>high) {
            d += stepLen+0.000005;
            continue;
        }
        var a: vec2f = fract(grid);
        var leave: vec2f = abs(side-a)*inv;
        var span: f32 = min(leave.x,leave.y);
        var h: vec4f = textureLoad(cornersTex,vec2i(uv),0);
        var bend: f32 = h.w-h.z-h.y+h.x;
        var grad: vec2f = vec2f(h.y-h.x,h.z-h.x);
        var c: f32 = y-h.x-dot(a,grad)-bend*a.x*a.y;
        if (c<=0.0) { return d; }
        var b: f32 = ray.y-dot(v,grad)-bend*(v.x*a.y+v.y*a.x);
        var disc: f32 = b*b+4.0*bend*v.x*v.y*c;
        if (disc>=0.0) {
            var denom: f32 = sqrt(disc)-b;
            if (denom*span>=2.0*c) { return d+2.0*c/max(0.0000001,denom); }
        }
        d += span+0.000005;
    }
    return 110.0;
}


// The field of coarse volcanic sand continues inland. Its long waves
// share the loop of the shore. Shorter ripples expose the dark scree.
fn alluvium(p: vec2f) -> vec2f {
    var inland: f32 = max(0.0,-p.y-0.4921875);
    var a: f32 = 0.2617993878*p.x;
    var x: f32 = p.x+(0.113*inland+0.173*sin(2.0*a+0.137*inland))*smoothstep(0.0,3.23,inland);
    var shift: f32 = smoothstep(0.0,3.61,inland)*(0.29*sin(4.0*a+0.313*inland)+0.083*sin(9.0*a-0.64*inland));
    var run: f32 = 0.88*inland+shift;
    var z: f32 = -0.4921875+2.331-abs(wrapMod(run,4.662)-2.331);
    return vec2f(x,z);
}

fn dune(p: vec2f) -> f32 {
    var inland: f32 = max(0.0,-p.y-0.4921875);
    var a: f32 = 0.5235987756*p.x;
    var lift: f32 = 0.32+0.47*sin(a-0.62*inland)+0.27*sin(3.0*a+0.96*inland);
    var trough: f32 = 0.295+0.37*noise2Z(p.yx*0.5,12.0);
    var cut: f32 = noise2Z(p.yx*2.5,60.0)-0.47;
    var wind: f32 = sin(9.0*a+7.01*inland+1.98*cut);
    var base: f32 = 0.091*(shore(p.x)+0.4921875)+smoothstep(0.0,9.0,inland)*(trough+lift*0.58)
        +smoothstep(0.0,1.7,inland)*(cut*0.11+0.017*wind);
    if (inland<3.7) {
        var uv: vec2f = alluvium(p);
        // The beach pass already packed the four exact heights.
        var grid: vec2f = vec2f(wrapMod(uv.x*64.0-0.5,1536.0),clamp(uv.y*64.0+31.5,0.0,318.999));
        var heights: vec4f = textureLoad(cornersTex,vec2i(grid),0);
        var f: vec2f = fract(grid);
        var h: f32 = mix(mix(heights.x,heights.y,f.x),mix(heights.z,heights.w,f.x),f.y);
        var shelf: f32 = h+0.091*(uv.y+0.4921875);
        base += (1.0-smoothstep(0.67,3.7,inland))*(shelf-0.091*(shore(p.x)+0.4921875));
    }
    return base;
}
fn duneHit(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var d: f32 = 0.03;
    var stop: f32 = min(88.0,limit);
    if (eye.z>=-0.4921875) {
        if (ray.z>=0.0 || ray.y>0.134) { return 110.0; }
        d = max(d,(-0.4921875-eye.z)/ray.z);
    } else if (ray.z>0.0) {
        stop = min(stop,(-0.4921875-eye.z)/ray.z);
    }
    if (d>=stop) { return 110.0; }
    var lo: f32 = d;
    for (var i: i32 = 0; i<40; i++) {
        var p: vec3f = eye+d*ray;
        var gap: f32 = p.y-dune(p.xz);
        if (gap<=0.0004) { break; }
        if (d>=stop) { return 110.0; }
        lo = d;
        var marchStep: f32 = gap/max(0.013,0.791+0.435*(1.0-smoothstep(0.0,0.106,gap))-ray.y);
        d = min(stop,d+max(0.009,marchStep));
    }
    // When a grazing ray exhausts the fine steps, close the bracket at
    // the near edge of the beach or the water plane. Never skip a bank
    // that still lies above the ray at this edge.
    var tip: vec3f = eye+d*ray;
    if (tip.y>dune(tip.xz)+0.0004) {
        lo = d;
        d = stop;
        tip = eye+d*ray;
        if (tip.y>dune(tip.xz)) { return 110.0; }
    }
    for (var j: i32 = 0; j<12; j++) {
        if (d-lo<0.002) { break; }
        var m: f32 = (d+lo)*0.5;
        var q: vec3f = eye+m*ray;
        if (q.y>dune(q.xz)) { lo = m; } else { d = m; }
    }
    return d;
}

fn sunDir() -> vec3f { return normalize(vec3f(-0.882,0.137,0.47)); }

fn basalt(p: vec3f, ray: vec3f) -> vec3f {
    var e: vec2f = vec2f(0.011, 0.0);
    var rock: vec4f = bed(p.xz);
    var dx: f32 = bed(p.xz + e).x - bed(p.xz - e).x;
    var dz: f32 = bed(p.xz + e.yx).x - bed(p.xz - e.yx).x;
    var wet: f32 = 1.0 - smoothstep(0.022, 0.148, p.y + 0.028 * (rock.w - 0.5));
    var grit: f32 = noise2Z(p.zx * 116.0, 2784.0);
    var micro: f32 = noise2Z(p.zx * 240.0, 5760.0);
    // Sharper cobble crowns with dark wet volcanic interstices.
    var n: vec3f = normalize(vec3f(-dx * 1.28, 0.024, -dz * 1.28) + 0.0024 * vec3f(grit - 0.5, 0.0, rock.a - 0.5));
    var spot: f32 = pow(sat(dot(n, normalize(sunDir() - ray))), 92.0 + 165.0 * wet);
    var rim: f32 = 1.0 - sat(dot(-ray, n));
    var sheen: f32 = (0.021 + 0.296 * pow(rim, 3.4)) * (0.28 + 0.72 * wet);
    var spec: vec3f = skyLight(reflect(ray, n)) * sheen + vec3f(0.419, 0.345, 0.267) * spot * (0.6 + 0.6 * uniforms.warmth);
    var pebble: f32 = smoothstep(0.18, 0.86, rock.z);
    var occlusion: f32 = (0.48 + 0.52 * n.y) * (0.561 + 0.529 * pebble);
    var sand: vec3f = vec3f(0.026, 0.027, 0.036) * (0.46 + 1.15 * rock.y + 0.34 * micro);
    sand *= mix(1.0, 0.52, wet);
    // Thin glossy sheet of receding tide film mirroring sky along the shoreline shelf.
    var silt: f32 = 1.0 - smoothstep(0.014, 0.056, p.y + 0.005 * (grit - 0.5));
    var film: vec3f = skyLight(reflect(ray, normalize(vec3f((rock.a - 0.5) * 0.045, 1.0, 0.028 + 0.08 * (grit - 0.5)))));
    var scatter: f32 = smoothstep(0.13,0.47,rock.z);
    spec *= 0.11+0.89*scatter;
    spec += vec3f(0.026,0.041,0.059)*pebble*pow(sat(n.y),6.0);
    var skim: f32 = (1.0-scatter)*bell((p.y-0.019)*28.0);
    var grain: f32 = noise2Z(p.zx*348.0,8352.0);
    var beachGrit: vec3f = vec3f(0.119,0.103,0.083)*smoothstep(0.68,0.95,grain)*sq(grit);
    return beachGrit+film*skim*0.195+occlusion * (sand + spec + film * silt * 0.108) * (0.271 + 0.637 * grit + 0.61 * micro);
}


fn shoreSurface(p: vec3f, ray: vec3f, d: f32) -> vec3f {
    var a: f32 = 0.2617993878*p.x;
    var inland: f32 = -p.z-0.4921875;
    var e: vec2f = vec2f(0.034,0.0);
    var n: vec3f = normalize(vec3f(dune(p.xz-e)-dune(p.xz+e),0.068,dune(p.xz-e.yx)-dune(p.xz+e.yx)));
    var dust: f32 = noise2Z(p.zx*6.0,144.0);
    var uv: vec2f = alluvium(p.xz);
    var rock: vec3f = basalt(vec3f(uv.x,0.31,uv.y),ray);
    var key: f32 = sat(dot(n,sunDir()));
    var rim: f32 = pow(1.0-sat(-dot(ray,n)),4.0);
    var fleck: f32 = noise2Z(p.zx*84.0,2016.0);
    var sand: vec3f = mix(vec3f(0.018,0.024,0.039),vec3f(0.19,0.119,0.087),key);
    sand *= 0.523+0.51*dust+0.53*fleck;
    var bank: vec3f = mix(rock,rock*(0.55+1.353*key)+sand*(0.135+0.31*rim),smoothstep(0.0,3.35,inland));
    return mix(bank,vec3f(0.164,0.169,0.219),1.0-exp(-0.012*d*smoothstep(1.0,6.0,inland)));
}

fn iceSurface(p: vec3f, ray: vec3f, hit: vec4f, clear: bool) -> vec3f {
    var i: i32 = i32(hit.y);
    var center: vec4f = slab(i, 0);
    var local: vec3f = relative(p, center.xyz);
    var axis: vec3f = sign(hit.z) * slab(i, min(12,i32(abs(hit.z)))).xyz;
    var u: vec3f = slab(i, 1).xyz;
    var v: vec3f = slab(i, 2).xyz;
    var w: vec3f = slab(i, 3).xyz;
    var q: vec3f = vec3f(dot(local, u), dot(local, v), dot(local, w)) / center.w;
    if (hit.z>=13.0) {
        var slot: i32 = i32(hit.z-13.0);
        var tangent: vec3f = (pocket(i,slot).xyz-q)*stretch(slot)*stretch(slot);
        axis = normalize(u*tangent.x+v*tangent.y+w*tangent.z+vec3f(0.00001));
    }
    var uv: vec2f = vec2f(q.x + q.z * 0.83, q.y - 0.337 * q.z) * 0.327 + vec2f(hit.y * 0.324, 0.491);
    var frost: vec4f = mineral(uv);
    var grit: vec4f = mineral(uv * 3.671);
    var flutes: vec4f = mineral(uv * vec2f(1.73, 0.378));
    var fine: f32 = grit.y + 0.26 * frost.a;
    var cracks: f32 = sat((1.0 - frost.z) * 0.87 + (1.0 - grit.z) * 0.37);
    var radial: vec3f = vec3f(0.0);
    for (var j: i32 = 1; j < 13; j++) {
        var plane: vec4f = slab(i, j);
        var depth: f32 = dot(plane.xyz, local);
        var edge: f32 = sat(1.0 - (plane.w - abs(depth)) / (center.w * 0.20));
        radial += plane.xyz * (sign(depth) * edge * edge);
    }
    var rounded: vec3f = normalize(radial + 0.01 * axis);
    var wave: f32 = flutes.x * 0.613 + flutes.y - 0.831;
    // Crisper glassy bevels on clear beach diamonds vs scalloped faces on bergs.
    var facetMix: f32 = 0.082;
    if (hit.z>=13.0) { facetMix = 0.286; }
    var nPerturb: f32 = 1.0;
    if (clear) {
        facetMix = 0.44;
        nPerturb = 0.395;
    }
    var n: vec3f = normalize(mix(rounded, axis, facetMix) + nPerturb * (u * wave * 1.15 + v * (fine - 0.62) * 0.92 + w * (frost.x - 0.5) * 0.58));
    var grazing: f32 = 1.0 - sat(-dot(n, ray));
    var r: vec3f = reflect(ray, n);
    var roughness: f32 = clamp(0.18 + 0.58 * (grit.y - 0.281) + 0.14 * cracks, 0.12, 0.72);
    if (clear) { roughness = clamp(0.08 + 0.24 * cracks + 0.18 * (grit.y - 0.35), 0.06, 0.38); }
    var alpha2: f32 = sq(sq(roughness));
    var halfDir: vec3f = normalize(sunDir() - ray);
    var lobe: f32 = (alpha2 - 1.0) * sq(sat(dot(n, halfDir))) + 1.0;
    var shine: f32 = min(2.6, 0.028 * alpha2 / (lobe * lobe)) * sat(dot(n, sunDir()));
    var glint: vec3f = vec3f(1.24, 0.74, 0.40) * shine * (0.65 + 0.55 * uniforms.warmth);
    var factor: f32 = 0.026 + 0.91 * pow(grazing, 4.2);
    var sky: vec3f = skyLight(r);

    if (clear) {
        // Crystal-clear refractive Diamond Beach glass ice with dark wet basalt
        // seen cleanly through the core and sparkling sunset bevel edges.
        var facet: vec3f = n;
        if (dot(ray, n) > -0.011) { facet = axis; }
        var through: vec3f = refract(ray, facet, 0.763);
        var chord: f32 = 2.0 * center.w;
        var rear: vec3f = -axis;
        for (var j: i32 = 1; j < 13; j++) {
            var plane: vec4f = slab(i, j);
            var cosExit: f32 = dot(through, plane.xyz);
            var path: f32 = (plane.w - sign(cosExit) * dot(local, plane.xyz)) / max(0.00001, abs(cosExit));
            if (path < chord && abs(cosExit) > 0.00001) {
                chord = max(0.0, path);
                rear = sign(cosExit) * plane.xyz;
            }
        }
        var exitPoint: vec3f = p + chord * through;
        var ct: f32 = sat(dot(rear, through));
        var bent: vec3f = refract(through, -rear, 1.31);
        var bounce: vec3f = reflect(through, rear);
        var total: f32 = 1.0 - smoothstep(0.58, 0.67, ct);
        var behind: vec3f = normalize(mix(bent, through, total) + through * 0.0001);
        var ground: vec3f = exitPoint + behind * clamp((exitPoint.y - bed(exitPoint.xz).x) / max(-behind.y, 0.075), 0.0, 0.341);
        var below: vec3f = mix(basalt(ground, behind), skyLight(behind), smoothstep(-0.10, 0.08, behind.y));
        // Optical glass transmission (low extinction so dark sand reads right through).
        var absorb: vec3f = exp(-chord * vec3f(1.18, 0.52, 0.28));
        below = below * absorb + vec3f(0.016, 0.056, 0.082) * (vec3f(1.0) - absorb);
        var prism: vec3f = skyLight(bounce);
        below += prism * (0.047 + 0.35 * total) * smoothstep(-0.28, 0.48, bounce.y);
        // Sharp internal crystal fracture plane + fine sparse trapped air bubbles.
        var bubbles: f32 = smoothstep(0.74, 0.95, 0.92 * grit.y + 0.20 * frost.x);
        var fracture: vec4f = mineral(vec2f(0.341*q.x+0.713*q.z,0.327*q.y+0.41*q.x)+vec2f(f32(i)));
        var shear: f32 = q.y+0.37*q.x+0.29*q.z+0.04*(grit.y-0.39);
        var fault: f32 = (1.0-smoothstep(0.001,0.012,abs(shear-0.042-0.17*frost.x)))*smoothstep(0.19,0.48,flutes.x);
        fault += (1.0-fracture.z)*smoothstep(0.32,0.82,frost.y);
        var mid: vec3f = q+0.41*chord*vec3f(dot(u,through),dot(v,through),dot(w,through))/center.w;
        var bubble: f32 = mineral(vec2f(0.81*mid.x-0.57*mid.z,mid.y+0.13*mid.z)).z;
        fault += (1.0-bubble)*smoothstep(0.438,0.81,grit.y);
        var bevel: f32 = smoothstep(0.45, 0.94, length(radial));
        var backSun: f32 = pow(sat(0.44 + 0.56 * dot(n, sunDir())), 3.2);
        var core: vec3f = below + prism * (0.021 + 0.08 * backSun);
        core += vec3f(0.24, 0.32, 0.42) * (0.55 * bubbles + 0.387 * fault + 0.22 * bevel * grazing);
        // Warm rose-gold sunset bevel caustic catching sharp faceted rims.
        core += vec3f(1.42, 0.82, 0.40) * backSun * (0.174 * bevel + 0.24 * fault + 0.18 * bubbles) * (0.55 + 0.65 * uniforms.warmth);
        var crust: f32 = smoothstep(0.501,0.792,grit.y+0.256*frost.x);
        var rimFlash: f32 = bell((grazing-0.712)*13.71);
        var rimLine: f32 = bell(63.0*hit.w/center.w);
        core += vec3f(0.81,0.793,0.728)*(rimLine+0.089*bell(7.6*hit.w/center.w));
        core += vec3f(0.391,0.466,0.518)*sq(grazing)*sq(sq(crust));
        core += vec3f(0.953,0.861,0.757)*(rimFlash+0.087*bevel)*sq(sq(fracture.a));
        return mix(core, sky * 1.08, factor) + 1.65 * glint;
    }

    // Sculpted glacial lagoon icebergs: crisp volcanic ash strata + turquoise undercuts.
    var az: f32 = hashCell(vec2i(vec2f(floor(hit.y / 5.0), 0.57)));
    var bedding: f32 = q.y * (1.13 - az) + q.x * (az + 0.167) + q.z * 0.184 + 0.59 * (frost.x - 0.5) + 0.193 * (grit.y - 0.5);
    var carbon: f32 = 1.0 - smoothstep(0.015, 0.056, min(abs(bedding), abs(bedding - 0.071) * 2.37));
    var ash: f32 = carbon * smoothstep(0.20, 0.68, flutes.x + 0.12 * az);
    var rim: f32 = smoothstep(0.36, 0.84, n.y + 0.391 * (grit.y - 0.417));
    var frostCover: f32 = sat(0.42 * rim + 0.38 * flutes.y + 0.14 * cracks + 0.38 * (flutes.x - 0.511)) * smoothstep(0.0, 0.36, p.y);
    var albedo: vec3f = mix(vec3f(0.135, 0.175, 0.235), vec3f(0.074, 0.153, 0.177), uniforms.glacierBlue);
    var deep: vec3f = albedo * exp(-vec3f(1.52, 0.58, 0.44) * hit.w);
    var light: vec3f = vec3f(0.84, 0.92, 1.04) * (0.36 + 0.64 * sat(n.y));
    light += vec3f(1.16, 0.68, 0.44) * sat(dot(n, sunDir())) * (0.45 + 0.75 * uniforms.twilight);
    var col: vec3f = mix(0.228 * albedo + deep, vec3f(0.46, 0.50, 0.58), frostCover);
    col *= light * (0.36 + 0.92 * frost.y + 0.40 * grit.y);
    // Glowing sea-green/teal translucent undercut along the lagoon waterline.
    var melt: f32 = 1.0 - smoothstep(0.032, 0.28, p.y + 0.075 * (frost.x - 0.5));
    col += vec3f(0.012, 0.059, 0.077) * (0.35 + 0.65 * uniforms.glacierBlue) * (melt * 1.15 + 0.28 * (1.0 - rim));
    col = mix(col, vec3f(0.012, 0.015, 0.024), ash * 0.789);
    col += (sky * ((1.0 - roughness) * 0.24 * factor) + glint * 0.48) * (1.0 - 0.88 * ash);
    var vein: f32 = 0.39 * q.y + 0.221 * q.x + 0.671 * q.z + 0.047 * flutes.x + 0.016 * (grit.y - 0.51);
    var seam: f32 = 1.0 - smoothstep(0.002, 0.015, abs(vein - 0.147 * az));
    col *= 1.0 - 0.438 * seam * smoothstep(0.28, 0.68, frost.x);
    col += vec3f(0.173, 0.194, 0.214) * frostCover * sat((n.y - 0.30) * 1.55) * smoothstep(0.30, 0.62, grit.y);
    var furrows: f32 = bell((flutes.x+0.21*grit.y-0.637)*22.0);
    var cavities: f32 = smoothstep(0.36,0.87,wave+0.52);
    col *= 1.0-0.212*furrows-0.09*cavities;
    col *= 0.818+0.182*smoothstep(0.04,0.71,frost.x+0.281*n.y);
    var waterline: f32 = smoothstep(-0.02, 0.175, p.y);
    return col * (0.297 + 0.703 * waterline);
}

fn rail() -> vec3f {
    var t: f32 = phase();
    return vec3f(9.672+24.0*fract(uniforms.travel)-0.713*sin(t),0.881+uniforms.altitude*0.673+0.037*cos(2.0*t),0.07*sin(t));
}

// The authored pitch and sway stay in the ray. Build the orbit frame
// from heading alone so a turn about world up keeps the horizon level.
fn lagoonAxis(p: vec3f) -> vec3f {
    let xz = turn(p.xz,0.479-0.317*(uniforms.drift-0.5));
    return vec3f(xz.x,p.y,xz.y);
}

// The virtual eye in the water reflects this same translated origin.
fn camera() -> vec3f {
    if (!rigChanged()) { return rail(); }
    return rigOrigin(rail(),lagoonAxis(vec3f(1.0,0.0,0.0)),lagoonAxis(vec3f(0.0,1.0,0.0)),lagoonAxis(vec3f(0.0,0.0,1.0)),0.961);
}

fn glacialIce(eye: vec3f, ray: vec3f, hit: vec4f) -> vec3f {
    var p: vec3f = eye+ray*hit.x;
    var shade: vec3f = iceSurface(p,ray,hit,false);
    return mix(shade,vec3f(0.103,0.134,0.181),0.63*smoothstep(12.0,51.0,hit.x));
}

fn swash(p: vec2f, t: f32) -> vec3f {
    var f: f32 = sat((p.y-3.3)/2.61);
    var fade: f32 = 1.0-f*f*(3.0-2.0*f);
    var df: f32 = -6.0*f*(1.0-f)/2.61;
    var scale: f32 = 0.006+0.013*uniforms.ripples;
    var a: f32 = dot(p,vec2f(0.785398163,4.01))+2.0*t;
    var b: f32 = dot(p,vec2f(-1.832595715,6.39))+3.0*t+1.08;
    var c: f32 = dot(p,vec2f(2.879793266,9.91))+5.0*t+2.17;
    var h: f32 = 0.59*sin(a)+0.267*sin(b)+0.143*sin(c);
    var grad: vec2f = 0.59*cos(a)*vec2f(0.785398163,4.01)
        +0.267*cos(b)*vec2f(-1.832595715,6.39)
        +0.143*cos(c)*vec2f(2.879793266,9.91);
    return vec3f(fade*grad+vec2f(0.0,h*df),fade*h)*scale;
}

// Start at the still surface. Along the near bank refine the first
// crossing, staying inside the largest possible trough and crest.
fn waterHit(eye: vec3f, ray: vec3f, still: f32, t: f32) -> f32 {
    if (ray.y>=-0.01 || eye.z+ray.z*still>6.17) { return still; }
    var a: f32 = max(0.0,still-0.026/(-ray.y));
    var b: f32 = still+0.026/(-ray.y);
    for (var i: i32 = 0; i<7; i++) {
        var m: f32 = 0.5*(a+b);
        var p: vec3f = eye+ray*m;
        if (p.y>swash(p.xz,t).z) { a = m; } else { b = m; }
    }
    return 0.5*(a+b);
}

fn silver(p: vec2f) -> vec4f {
    let q = clamp(p,vec2f(0.0),vec2f(1022.99,190.99));
    return textureSampleLevel(mirrorTex,grainSampler,(q+vec2f(0.5))/vec2f(1024.0,192.0),0.0);
}

fn mirrorUV(ray: vec3f) -> vec2f {
    var az: f32 = bearingOf(ray);
    return vec2f(((az+0.479)/survey()+0.5)*1024.0,sqrt(abs(ray.y)/0.89)*192.0)-vec2f(0.5);
}

fn contact(p: vec3f) -> f32 {
    var x: i32 = i32(floor(wrapMod(p.x+0.5,24.0)));
    var cover: f32 = 1.0;
    for (var row: i32 = 0; row<4; row++) {
        for (var k: i32 = -1; k<=1; k++) {
            var i: i32 = 105+row*24+(x+24+k)%24;
            var gem: vec4f = slab(i,0);
            var delta: vec3f = relative(p,gem.xyz);
            var size: f32 = length(delta.xz)/gem.w;
            var touch: f32 = smoothstep(0.287,0.873,size);
            touch = mix(1.0,touch,smoothstep(-0.079,0.041,gem.y-p.y+0.11*gem.w));
            cover *= 0.314+0.686*touch;
        }
    }
    return cover;
}

fn waterShore(base: vec3f, view: vec3f, p: vec3f, a: f32, b: f32, uv: vec2f, t: f32) -> vec3f {
    var result: vec3f = base;
    var depth: f32 = p.y + (p.z - shore(p.x)) * 0.091;
    if (depth < 0.147) {
        var shelf: vec4f = bed(p.xz);
        var edge: f32 = p.y - shelf.x;
        var trans: f32 = (1.0 - smoothstep(0.0, 0.068, edge)) * (1.0 - smoothstep(0.070, 0.144, depth));
        result = mix(result, view * 0.38 + vec3f(0.016, 0.020, 0.026) * (0.24 + shelf.y + 0.52 * shelf.z), trans);
        var line: f32 = 0.006 + 0.004 * sin(2.35619449 * p.x - 3.0 * t) + 0.003 * b;
        // Sharp delicate sparkling white foam lip + secondary receding lace thread.
        var lip: f32 = bell((edge - line + 0.005 * a) * 269.0);
        var lace: f32 = bell((edge - line - 0.022 + 0.006 * b) * 135.0) * 0.155;
        var foam: f32 = noise2Z(uv * 52.0, 1248.0);
        var lacy: f32 = smoothstep(0.28, 0.82, foam);
        result *= (0.58 + 0.42 * smoothstep(0.0, 0.11, depth)) * mix(1.0,contact(p),1.0-smoothstep(0.004,0.026,edge));
        result += vec3f(0.182, 0.196, 0.207) * (lip + lace) * (0.192 + 0.91 * lacy) * (0.45 + 0.55 * shelf.a);
    }
    return result;
}

fn water(p: vec3f, ray: vec3f, d: f32) -> vec3f {
    var t: f32 = phase();
    var uv: vec2f = p.zx+vec2f(0.37*sin(t*2.0),0.16*cos(t));
    var a: f32 = noise2Z(uv*vec2f(33.73,8.0),192.0)-0.5;
    var b: f32 = noise2Z(uv*vec2f(59.0,16.0)+vec2f(0.981*sin(t),0.431*cos(t)),384.0)-0.5;
    var c: f32 = sin(p.z*31.0+9.42477796*p.x-5.0*t+1.71*a);
    var amount: f32 = (0.008+0.049*uniforms.ripples)/(1.0+0.019*d)*(1.0-0.83*smoothstep(15.0,41.0,d));
    var n: vec3f = normalize(vec3f(amount*(0.431*a-0.15*b),1.0,amount*(0.086*c+0.61*b+0.821*a)));
    if (p.z<5.91) {
        var slope: vec2f = swash(p.xz,t).xy;
        n = normalize(n-vec3f(slope.x,0.0,slope.y)*0.48);
    }
    var direction: vec3f = reflect(ray,n);
    var bounce: vec3f = normalize(vec3f(direction.x,max(0.001,direction.y),direction.z));
    var origin: vec2f = mirrorUV(ray);
    var base: vec4f = silver(origin);
    var anchor: f32 = sat((base.w-d)/max(0.17,base.w));
    var view: vec3f = base.rgb;
    if (anchor>0.013) {
        var uvHit: vec2f = mix(origin,mirrorUV(bounce),anchor*(1.0-smoothstep(19.0,74.0,d)));
        var blur: vec2f = vec2f(0.0,0.4575+anchor*1.32);
        view = silver(uvHit).rgb*0.37;
        view += (silver(uvHit-blur).rgb+silver(uvHit+blur).rgb)*0.23;
        view += (silver(uvHit-2.41*blur).rgb+silver(uvHit+2.41*blur).rgb)*0.085;
        view = mix(base.rgb,view,smoothstep(0.013,0.181,anchor));
    }
    // Nearby transparent ice has too much parallax for the distant
    // reflection buffer. Follow the actual outgoing ray at the wave.
    if (p.z<4.1 && direction.y>0.0 && direction.z>0.01) {
        var chip: vec4f = traceIce(p,bounce,3.0,true,true);
        if (chip.y>=0.0 && chip.x>0.0001) {
            var edge: f32 = smoothstep(0.001,0.018,chip.w)*(1.0-smoothstep(1.71,2.99,chip.x));
            var reflected: vec3f = iceSurface(p+bounce*chip.x,bounce,chip,true);
            view = mix(view,reflected,0.781*edge);
        }
    }
    var capillary: f32 = 0.991+0.621*a+0.357*b+0.132*c;
    var weight: f32 = 0.291+0.462*pow(1.0-sat(dot(n,-ray)),3.71);
    capillary = mix(capillary,1.0,smoothstep(11.0,43.0,d));
    var result: vec3f = mix(vec3f(0.018,0.029,0.038),view,weight*capillary);
    if (d<10.1) {
        var band: f32 = (0.37+0.926*uniforms.ripples)*(1.0-smoothstep(2.0,10.1,d));
        var ripple: f32 = noise2Z(uv*vec2f(57.0,9.0)+vec2f(0.74*b,0.37*a),216.0);
        var line: f32 = bell((ripple+0.161*c-0.647)*6.9);
        result *= 1.0+band*(0.441*(ripple-0.5)+0.113*(line-0.36));
        result += vec3f(0.036,0.026,0.017)*line*band*bell((ray.x+0.704)*2.46);
    }
    return waterShore(result,view,p,a,b,uv,t);
}

fn basin(eye: vec3f, ray: vec3f, peaks: vec3f) -> vec3f {
    // Continue the low plain between the last detailed dunes and
    // the foot of the glacier. Its extent follows the eye elevation.
    var foot: f32 = 104.0+max(0.0,eye.y-1.65)*255.0;
    var reach: f32 = eye.y/max(0.00001,-ray.y);
    if (ray.y>=0.0 || reach>=foot) { return peaks; }
    var p: vec2f = eye.xz+reach*ray.xz;
    var farWeight: f32 = smoothstep(64.0,134.0,reach);
    // Carry the large formations across the camera loop in the same
    // frame as the peaks. Sample the basalt texture for weathering.
    var q: vec2f = vec2f(p.y,p.x-rail().x);
    var driftLine: f32 = 12.0*sin(0.021*q.y+0.3)+7.0*cos(0.039*q.y);
    var wash: vec2f = turn(q,0.61)+vec2f(7.0*sin(0.031*q.y),4.3*sin(q.x*0.052+0.17));
    var rock: vec4f = mineral(wash*0.0013+vec2f(0.57,0.35));
    var trough: f32 = noise2Z(wash*vec2f(0.048,0.019),4096.0);
    var erosion: f32 = 0.53*trough+0.29*rock.x+0.18*rock.y;
    var shoreZ: f32 = shore(p.x)+(driftLine+6.2*(erosion-0.5))*farWeight;
    var inland: f32 = 1.0-smoothstep(shoreZ-1.8,shoreZ+0.44,p.y);
    var snow: f32 = smoothstep(0.42,0.67,erosion)*smoothstep(9.0,82.0,-p.y+21.0*(trough-0.5));
    var slope: vec3f = mix(vec3f(0.091,0.079,0.102),vec3f(0.206,0.218,0.268),snow);
    var shingle: f32 = 1.0-smoothstep(1.8,9.1,abs(p.y-shoreZ));
    slope = mix(slope,vec3f(0.025,0.024,0.037),shingle*(1.0-smoothstep(74.0,271.0,reach)));
    var ice: vec3f = silver(mirrorUV(ray)).rgb;
    var waterWeight: f32 = 0.291+0.462*pow(1.0-sat(-ray.y),3.71);
    var lake: vec3f = mix(vec3f(0.018,0.029,0.038),ice,waterWeight);
    var land: vec3f = mix(lake,slope*(0.71+0.64*erosion),inland);
    var fog: f32 = 1.0-exp(-0.0059*max(0.0,reach-57.0));
    var hazeColor: vec3f = mix(vec3f(0.174,0.187,0.228),vec3f(0.233,0.225,0.244),sat(-ray.x));
    land = mix(land,hazeColor,0.76*fog);
    var edge: f32 = smoothstep(0.31*foot,foot,reach);
    return mix(land,peaks,edge);
}

fn draw(uv: vec2f) -> vec4f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/max(uniforms.resolution.x*0.475,min(uniforms.resolution.y,uniforms.resolution.x*1.24));
    if (rigChanged()) { film *= rigFov(); }
    var t: f32 = phase();
    var yaw: f32 = -0.479+0.317*(uniforms.drift-0.5);
    var yz: vec2f = turn(vec2f(film.y,1.046),0.135+0.011*cos(t));
    var xz: vec2f = turn(vec2f(film.x,yz.y),-yaw);

    var ray: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (rigChanged()) {
        ray = rigDirection(ray,lagoonAxis(vec3f(1.0,0.0,0.0)),lagoonAxis(vec3f(0.0,1.0,0.0)),lagoonAxis(vec3f(0.0,0.0,1.0)));
    }
    var eye: vec3f = camera();
    var waterT: f32 = waterHit(eye,ray,min(104.0,eye.y/max(0.0001,-ray.y)),t);
    var groundT: f32 = 110.0;
    if (ray.y< -0.0001) { groundT = beach(eye,ray,waterT); }
    // One shore intersection for both crossings. On the way inland
    // the stones and slivers of ice can be in front of the bank.
    var outbound: bool = eye.z< -0.4921875 && ray.z>=0.0;
    var limit: f32 = min(waterT,groundT);
    var bankT: f32 = 110.0;
    if (outbound || (ray.z<0.0 && eye.z+limit*ray.z< -0.4921875)) {
        bankT = duneHit(eye,ray,waterT);
    }
    var onBank: bool = bankT<limit || (outbound && bankT<waterT);
    if (ray.y< -0.0001 && !(onBank && outbound)) {
        var jewel: vec4f = traceIce(eye,ray,limit,true,false);
        if (jewel.y>=0.0) { return vec4f(iceSurface(eye+ray*jewel.x,ray,jewel,true),1.0); }
    }
    // Shade each material once. The original rail only needs the local beach.
    var color: vec3f = vec3f(0.0);
    var dist: f32 = waterT;
    var lift: f32 = 0.0;
    if (eye.y>1.65) { lift = smoothstep(1.65,2.6,eye.y); }
    var nearEnd: f32 = 81.0-21.0*lift;
    var outer: f32 = 104.0-21.0*lift;
    if (onBank) {
        color = shoreSurface(eye+ray*bankT,ray,bankT);
        dist = bankT;
    } else if (groundT<waterT) {
        color = basalt(eye+ray*groundT,ray)*contact(eye+ray*groundT);
        dist = groundT;
    } else {
        if ((waterT>3.77 && ray.y<0.49) || eye.z>0.07) {
            var ice: vec4f = traceIce(eye,ray,waterT,false,false);
            if (ice.y>=0.0) { return vec4f(glacialIce(eye,ray,ice),1.0); }
        }
        if (waterT<outer) {
            color = water(eye+ray*waterT,ray,waterT);
            if (waterT<=nearEnd) { return vec4f(color,1.0); }
        }
    }
    if ((onBank || groundT<waterT) && (lift<=0.0 || dist<=60.0)) { return vec4f(color,1.0); }
    var peaks: vec3f = valley(ray);
    if (lift<=0.0) {
        if (waterT>=104.0) { return vec4f(peaks,1.0); }
        return vec4f(mix(color,peaks,smoothstep(81.0,104.0,waterT)),1.0);
    }
    var farColor: vec3f = mix(peaks,basin(eye,ray,peaks),lift);
    if (onBank || groundT<waterT) {
        return vec4f(mix(color,farColor,smoothstep(60.0,83.0,dist)*lift),1.0);
    }
    if (waterT>=outer) { return vec4f(farColor,1.0); }
    return vec4f(mix(color,farColor,smoothstep(nearEnd,outer,waterT)),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
