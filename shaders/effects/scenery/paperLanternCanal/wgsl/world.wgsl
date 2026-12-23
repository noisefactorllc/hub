// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    lanterns: f32,
    twilight: f32,
    ripples: f32,
    mist: f32,
    windows: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var vaporTex: texture_2d<f32>;
@group(0) @binding(3) var wavesTex: texture_2d<f32>;

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
// The view is constant during traversal. Evaluate it once per ray.
var<private> moved: bool;
var<private> viewShift: f32;
var<private> camPhase: f32;
var<private> baseEye: vec3f;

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

// 0 in the original shot, 1 after the first degrees of a turn.
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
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
    for (var i: i32 = 0; i < 4; i++) {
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

fn phase() -> f32 { return 6.28318531*fract(uniforms.time); }
fn repeatAt(x: f32, period: f32) -> f32 { return x-period*floor(x/period); }
fn centerAt(x: f32, period: f32) -> f32 { return x-period*floor(x/period+0.5); }

fn bridgeZ(z: f32) -> f32 { return centerAt(z-16.5,24.0); }

fn camera() -> vec3f {
    var t: f32 = camPhase;
    return vec3f(1.39*(uniforms.sway-0.5)+0.109*sin(t),1.421+0.49*(uniforms.altitude-0.5)+0.035*sin(2.0*t),24.0*fract(uniforms.travel));
}
fn viewRay(uv: vec2f) -> vec3f {
    var eye: vec3f = baseEye;
    var plane: vec2f = turn((uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.28),0.008*sin(camPhase+0.32));
    var fwd: vec3f = normalize(vec3f(-eye.x*0.709,0.379+0.23*(uniforms.altitude-0.5),18.0));
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    return normalize(fwd*0.977+right*plane.x+cross(fwd,right)*plane.y);
}
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = baseEye;
    if (moved) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.2);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

// A high eye sees farther over the roofs.
fn sight(height: f32) -> f32 {
    if (!moved) { return 1.0; }
    return 1.0+0.07*max(0.0,height-5.0);
}

// The town goes on beyond the houses: canals side by side, a street between
// their backs, each one farther along than the last.
fn blockAt(x: f32) -> f32 {
    if (!moved) { return 0.0; }
    return floor(x/26.0+0.5);
}

fn inBlock(p: vec3f) -> vec3f {
    var k: f32 = blockAt(p.x);
    return vec3f(p.x-26.0*k,p.y,p.z+9.0*k);
}

// Where a ray runs between two planes, both ways.
fn within(span: vec2f, o: f32, inv: f32, low: f32, high: f32) -> vec2f {
    var a: f32 = (low-o)*inv;
    var b: f32 = (high-o)*inv;
    return vec2f(max(span.x,min(a,b)),min(span.y,max(a,b)));
}

fn volumeAt(p: vec3f) -> vec2f {
    let q = min(fract(p)*64.0,vec3f(63.99991));
    let z = floor(q.z);
    let tile = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    let coord = q.xy+tile*65.0;
    let i = vec2i(coord);
    let u = fract(coord);
    let a = mix(textureLoad(vaporTex,i,0),textureLoad(vaporTex,i+vec2i(1,0),0),u.x);
    let b = mix(textureLoad(vaporTex,i+vec2i(0,1),0),textureLoad(vaporTex,i+vec2i(1,1),0),u.x);
    let f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
// Trace the actual ripple mesh on a periodic grid. The vertical bracket
// bounds the crest, so steep rays traverse very few cells.
fn water(eye: vec3f, rd: vec3f) -> vec3f {
    var miss: f32 = 129.0;
    if (moved) { miss = 10000.0; }
    if (rd.y>=-0.017) { return vec3f(miss,0.0,0.0); }
    var g: vec2f = eye.xz*vec2f(25.6,21.33333333)+vec2f(128.0,0.0);
    var v: vec2f = rd.xz*vec2f(25.6,21.33333333);
    var dir: vec2f = step(vec2f(0.0),v);
    var inv: vec2f = (2.0*dir-vec2f(1.0))/max(abs(v),vec2f(0.0000001));
    var height: f32 = 0.0291*(0.089+0.574*uniforms.ripples);
    var enter: f32 = (eye.y-height)/(-rd.y);
    var endT: f32 = min(79.0*sight(eye.y),(eye.y+height)/(-rd.y));
    enter = max(0.0,enter);
    for (var k: i32 = 0; k<81; k++) {
        if (enter>=endT) { break; }
        var tile: vec2f = floor(g+v*(enter+0.000013));
        if (tile.x<0.0 || tile.x>=256.0) { break; }
        var leave: vec2f = (tile+dir-g)*inv;
        // A ray along a grid line must not wait at it.
        leave += step(leave,vec2f(enter))*abs(inv);
        var next: f32 = min(leave.x,leave.y);
        var i: vec2i = vec2i(i32(tile.x),i32(repeatAt(tile.y,512.0)));
        var j: vec2i = vec2i(i.x,i32(repeatAt(tile.y+1.0,512.0)));
        var a: vec3f = textureLoad(wavesTex,i,0).xyz;
        var b: vec3f = textureLoad(wavesTex,i+vec2i(1,0),0).xyz;
        var c: vec3f = textureLoad(wavesTex,j,0).xyz;
        var d: vec3f = textureLoad(wavesTex,j+vec2i(1,0),0).xyz;
        var u: vec2f = g+v*enter-tile;
        var mixed: f32 = a.x-b.x-c.x+d.x;
        var slope: vec2f = vec2f(b.x-a.x,c.x-a.x);
        var gap: f32 = eye.y+rd.y*enter-a.x-dot(u,slope)-mixed*u.x*u.y;
        var speed: f32 = rd.y-dot(v,slope)-mixed*dot(u,v.yx);
        var det: f32 = sq(speed)+4.0*mixed*v.x*v.y*gap;
        if (det>=0.0 || gap<=0.0) {
            var stepT: f32 = max(0.0,2.0*gap)/max(0.00000001,sqrt(max(0.0,det))-speed);
            if (enter+stepT<=next) {
                var h: vec2f = u+v*stepT;
                var n: vec2f = mix(mix(a.yz,b.yz,h.x),mix(c.yz,d.yz,h.x),h.y);
                return vec3f(enter+stepT,n);
            }
        }
        enter = max(enter+0.000012,next);
    }
    return vec3f(miss,0.0,0.0);
}
// Each primitive returns ray distance, material, local face and object key.
fn safeInv(ray: vec3f) -> vec3f {
    return (step(vec3f(0.0),ray)*2.0-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
}
fn slabs(o: vec3f, inv: vec3f, center: vec3f, radii: vec3f) -> vec3f {
    var mid: vec3f = (center-o)*inv;
    var ext: vec3f = abs(inv)*radii;
    var a: vec3f = mid-ext;
    var b: vec3f = mid+ext;
    var lo: f32 = max(a.x,max(a.y,a.z));
    var side: f32 = 1.0-2.0*step(0.0,inv.x);
    if (a.y>=a.x) { side = 2.0-4.0*step(0.0,inv.y); }
    if (a.z>=max(a.x,a.y)) { side = 3.0-6.0*step(0.0,inv.z); }
    return vec3f(lo,min(b.x,min(b.y,b.z)),side);
}
fn box(o: vec3f, inv: vec3f, center: vec3f, radii: vec3f, mat: f32, key: f32, hit: vec4f) -> vec4f {
    var band: vec3f = slabs(o,inv,center,radii);
    if (band.x>0.00001 && band.x<min(band.y,hit.x)) { return vec4f(band.x,mat,band.z,key); }
    return hit;
}
fn norm(face: f32) -> vec3f {
    var side: f32 = step(0.0,face)*2.0-1.0;
    if (abs(face)==1.0) { return vec3f(side,0.0,0.0); }
    if (abs(face)==2.0) { return vec3f(0.0,side,0.0); }
    return vec3f(0.0,0.0,side);
}
fn ellipse(local: vec3f, rd: vec3f, radii: vec3f) -> vec2f {
    var o: vec3f = local/radii;
    var d: vec3f = rd/radii;
    var k: f32 = dot(d,d);
    var a: f32 = -dot(d,o)/k;
    var p: vec3f = o+d*a;
    var det: f32 = (1.0-dot(p,p))/k;
    if (det<=0.0) { return vec2f(100000.0,-1.0); }
    var r: f32 = sqrt(det);
    return vec2f(a-r,a+r);
}
fn moduleAt(z: f32) -> f32 { return floor((z-1.5)/6.0); }
fn bayCenter(index: f32) -> f32 { return 4.5+6.0*index; }
fn bayType(index: f32) -> f32 { return repeatAt(index,4.0); }
fn style(index: f32, side: f32) -> f32 { return hashCell(vec2i(vec2f(bayType(index),side))); }
fn upperFloor(index: f32, side: f32) -> f32 {
    return 5.39+1.381*style(index,side)+0.47*step(0.01,bayType(index))+side*(0.437-0.311*bayType(index));
}
fn deck(index: f32) -> f32 {
    if (bayType(index)==1.0) { return 1.0; }
    return 0.0;
}
fn sideOf(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }

// Intersect the bridge and parapet as a pitched extrusion with a
// cylindrical opening. A ray inside the arch meets the far intrados.
fn vault(o: vec3f, rd: vec3f, inv: vec3f, hit: vec4f, layer: f32) -> vec4f {
    var extra: f32 = 0.093*layer;
    var band: vec3f = slabs(o,inv,vec3f(0.0,1.926,0.0),vec3f(5.41,2.171,1.063+extra));
    if (band.y<=max(0.0,band.x) || band.x>=hit.x) { return hit; }
    var top: f32 = 4.098+extra;
    var face: f32 = band.z;
    var lo: f32 = band.x;
    var hi: f32 = band.y;
    for (var j: i32 = 0; j<2; j++) {
        var side: f32 = f32(j)*2.0-1.0;
        var d: f32 = rd.y+0.311*side*rd.x;
        var h: f32 = top+0.231-o.y-0.311*side*o.x;
        if (abs(d)<0.0000001) {
            if (h<0.0) { return hit; }
        } else if (d<0.0) {
            if (h/d>lo) { lo = h/d; face = 2.0; }
        } else { hi = min(hi,h/d); }
    }
    if (lo>=hi) { return hit; }
    var p: vec2f = o.xy-vec2f(0.0,-0.12);
    var d2: f32 = max(0.0000001,dot(rd.xy,rd.xy));
    var k: f32 = -dot(p,rd.xy)/d2;
    var q: vec2f = p+k*rd.xy;
    var det: f32 = (sq(2.941+0.531*layer)-dot(q,q))/d2;
    var t: f32 = max(0.00001,lo);
    if (det>0.0 && abs(t-k)<sqrt(det)) {
        t = k+sqrt(det);
        face = 4.0;
    }
    if (t<hi && t<hit.x && t>0.00001) { return vec4f(t,10.0,face,layer); }
    return hit;
}
fn bridge(ro: vec3f, rd: vec3f, inv: vec3f, hit: vec4f) -> vec4f {
    var dist: f32 = 16.5+24.0*floor((ro.z-16.5+22.42)/24.0)-ro.z;
    var ahead: f32 = 1.0;
    var far: f32 = 0.0;
    if (moved) {
        far = viewShift;
        if (rd.z<0.0) { ahead = -1.0; dist = 16.5+24.0*floor((ro.z-16.5+1.58)/24.0)-ro.z; }
    }
    var best: vec4f = hit;
    for (var i: i32 = 0; i<4; i++) {
        var z: f32 = dist+24.0*ahead*f32(i);
        if (ahead*z-1.56>=best.x*abs(rd.z) || ahead*z>79.0*sight(ro.y)) { break; }
        if (ahead*z< -1.56) { continue; }
        var o: vec3f = vec3f(ro.x,ro.y,-z);
        var mid: vec3f = o+z*rd*inv.z;
        var posts: bool = mid.y>2.1 && mid.y<5.84;
        if (moved) {
            var around: vec3f = slabs(o,inv,vec3f(0.0,2.0,0.0),vec3f(5.5,3.2,1.4));
            if (around.y<=max(0.0,around.x)) { continue; }
            posts = true;
        } else if (mid.y>5.87 || abs(mid.x)>7.6) { continue; }
        best = vault(o,rd,inv,best,0.0);
        best = vault(o,rd,inv,best,1.0);
        if (posts) {
            // The posts on the other side rise as the view leaves the shot.
            for (var j: i32 = 0; j<14; j++) {
                var row: f32 = 1.0;
                if (j>6) {
                    if (far<=0.0) { break; }
                    row = far;
                }
                var back: f32 = 1.094*(2.0*step(6.5,f32(j))-1.0);
                var x: f32 = (f32(j%7)-3.0)*1.31;
                var h: f32 = 4.08-0.311*max(0.0,abs(x)-0.74);
                best = box(o,inv,vec3f(x,h,back),vec3f(0.067,0.292*row,0.125),11.0,h,best);
                best = box(o,inv,vec3f(x,h+0.263*row,back),vec3f(0.087,0.061*row,0.153),11.0,h,best);
            }
        }
    }
    return best;
}
// Parabolic rise along the ridge and a sweep across the eave.
// Clip the tiled sheet analytically at its top, underside and verge.
fn eave(o: vec3f, d: vec3f, inv: vec3f, edge: f32, level: f32, pitch: f32, upturn: f32, hit: vec4f) -> vec4f {
    var bound: vec3f = slabs(o,inv,vec3f(edge+1.42,level+1.25,0.0),vec3f(1.42,1.62,3.0));
    if (bound.y<=max(0.0,bound.x) || bound.x>=hit.x) { return hit; }
    var s: f32 = max(bound.x,0.0);
    var p: vec3f = o+s*d;
    var x: f32 = p.x-edge;
    var slope: f32 = 0.151*pitch;
    var a: f32 = -(upturn*sq(d.z)+slope*sq(d.x));
    var b: f32 = d.y-pitch*(0.57+0.302*x)*d.x-2.0*upturn*p.z*d.z;
    var c: f32 = p.y-level-pitch*0.57*x-slope*x*x-upturn*sq(p.z);
    var t: f32 = 100000.0;
    var face: f32 = bound.z;
    if (c > -0.126 && c<0.0) { t = s; }
    for (var j: i32 = 0; j<2; j++) {
        var q: f32 = c+0.126*f32(j);
        var disc: f32 = b*b-4.0*a*q;
        if (disc<0.0) { continue; }
        var root: f32 = (-b+sqrt(disc))/(2.0*a);
        var farRoot: f32 = (-b-sqrt(disc))/(2.0*a);
        if (root<0.0) { root = farRoot; }
        if (root>=0.0 && s+root<t) { t = s+root; face = 2.0-4.0*f32(j); }
    }
    if (t<min(hit.x,bound.y)) { return vec4f(t,6.0,face,edge); }
    return hit;
}
// Of two faces in one plane, the first one drawn stays in front.
fn nearer(best: vec4f, next: vec4f, slack: f32) -> vec4f {
    if (next.x<best.x*slack) { return next; }
    return best;
}
fn front(o: vec3f, d: vec3f, inv: vec3f, index: f32, side: f32, hit: vec4f) -> vec4f {
    var slack: f32 = 0.99997;
    var id: f32 = style(index,side);
    var roof: f32 = upperFloor(index,side);
    var edge: f32 = 3.821+0.366*id;
    var wall: f32 = 4.964+0.691*id;
    var best: vec4f = box(o,inv,vec3f(wall+1.97,2.36,0.0),vec3f(1.97,1.291,3.0),3.0,id,hit);
    best = box(o,inv,vec3f(edge+1.622,0.617,0.0),vec3f(1.49,0.711,3.0),1.0,id,best);
    best = box(o,inv,vec3f(edge+0.82,1.264,0.0),vec3f(0.901,0.134,3.0),2.0,id,best);
    var gap: f32 = deck(index);
    var offset: f32 = 0.419*(0.91+side);
    var u: f32 = 3.0-(0.78+0.5*offset)*gap;
    best = box(o,inv,vec3f(edge,1.943,(0.78+0.5*offset)*gap),vec3f(0.067,0.063,u),2.0,id,best);
    best = box(o,inv,vec3f(edge,1.461,(0.78+0.5*offset)*gap),vec3f(0.067,0.063,u),2.0,id,best);
    best = box(o,inv,vec3f(edge+0.719,3.522,0.0),vec3f(0.797,0.121,3.0),2.0,id,best);
    best = nearer(best,eave(o,d,inv,edge-0.52,3.63,0.389,0.019+0.017*id,best),slack);
    var floorH: f32 = roof-3.691;
    var upperX: f32 = edge+0.367+0.582*id;
    best = nearer(best,box(o,inv,vec3f(upperX+1.64,3.691+0.5*floorH,0.0),vec3f(1.64,0.5*floorH,3.0),4.0,id,best),slack);
    best = nearer(best,box(o,inv,vec3f(upperX+1.54,roof+0.141,0.0),vec3f(1.54,0.327,3.0),5.0,id,best),slack);
    // Firebreaks wrap up under the high end tiles.
    var cap: vec4f = box(o,inv,vec3f(upperX+1.031,roof+0.516,0.0),vec3f(0.947,0.336,3.0),5.0,id,best);
    if (moved && cap.x<best.x) {
        // From above, the tiles cover it.
        var p: vec3f = o+d*cap.x;
        var x: f32 = p.x-upperX+0.79;
        if (p.y>roof+0.085+x*(0.32718+0.086674*x)+(0.043+0.029*id)*p.z*p.z) { cap = best; }
    }
    best = nearer(best,cap,slack);
    best = nearer(best,box(o,inv,vec3f(upperX+0.089,roof+0.117,-2.943),vec3f(0.221,0.837,0.057),5.0,id,best),slack);
    best = nearer(best,box(o,inv,vec3f(upperX+0.911,roof+1.078,-2.949),vec3f(0.716,0.389,0.051),5.0,id,best),slack);
    best = nearer(best,eave(o,d,inv,upperX-0.79,roof+0.092,0.574,0.043+0.029*id,best),slack);
    for (var j: i32 = 0; j<5; j++) {
        var z: f32 = -2.811+1.4055*f32(j);
        best = box(o,inv,vec3f(edge,2.46,z),vec3f(0.076,1.241,0.081),2.0,id,best);
        best = box(o,inv,vec3f(edge,3.438,z),vec3f(0.224,0.071,0.141),2.0,id,best);
        best = box(o,inv,vec3f(edge,3.301,z),vec3f(0.101,0.077,0.188),2.0,id,best);
        best = box(o,inv,vec3f(upperX,3.826+0.5*floorH,z),vec3f(0.082,0.5*floorH,0.087),2.0,id,best);
        if (gap<0.5 || j>1) {
            best = box(o,inv,vec3f(edge,0.611,z),vec3f(0.094,0.751,0.106),2.0,id,best);
        }
    }
    best = box(o,inv,vec3f(edge-0.017,1.677,(0.78+0.5*offset)*gap),vec3f(0.036,0.027,u),2.0,id,best);
    var railT: f32 = (edge-o.x)*inv.x;
    if (railT>0.0 && railT<best.x+0.51) {
        var p: vec3f = o+railT*d;
        if (p.y>1.37 && p.y<2.01 && p.z> -3.0+(1.56+offset)*gap && p.z<3.0) {
            var bar: f32 = clamp(floor(p.z*5.0),-15.0,14.0);
            best = box(o,inv,vec3f(edge,1.711,(bar+0.5)/5.0),vec3f(0.029,0.222,0.024),2.0,id,best);
        }
    }
    if (gap>0.0) {
        best = box(o,inv,vec3f(edge-0.461,0.631,-0.387+offset),vec3f(0.567,0.716,0.311),1.0,id,best);
        for (var j: i32 = 0; j<9; j++) {
            var k: f32 = f32(j);
            var h: f32 = 0.123+k*0.151;
            best = box(o,inv,vec3f(edge-0.464,h*0.5,-2.804+0.244*k+offset),vec3f(0.578,0.5*h+0.023,0.137),7.0,id,best);
        }
    }
    return best;
}
// Coordinates, swaying supports and emission all use the same lantern index.
fn pendant(index: f32, side: f32, code: f32) -> vec3f {
    var level: f32 = floor(code*0.25);
    var nz: f32 = code-4.0*level;
    var z: f32 = -2.19+1.46*nz;
    var id: f32 = style(index,side);
    var t: f32 = camPhase+side+bayType(index)*7.39+1.577*code;
    var x: f32 = 3.472+0.366*id;
    var h: f32 = 3.069+0.022*sq(z)-0.041*cos(2.0*t);
    if (level>0.0) {
        x = 3.69+0.937*id;
        h = upperFloor(index,side)-0.369+0.041*sq(z)-0.437*(level-1.0);
    }
    return vec3f(x+0.046*sin(t),h,z+0.044*cos(t));
}
fn strings(index: f32, side: f32) -> f32 {
    var row: f32 = bayType(index);
    if (row==2.0) { return 0.0; }
    if ((row==1.0 && side<0.0) || (row==3.0 && side>0.0) || (row==0.0 && side>0.0)) { return 16.0; }
    return 4.0;
}
fn lanternHit(o: vec3f, d: vec3f, inv: vec3f, index: f32, side: f32, bg: vec4f) -> vec4f {
    var hit: vec4f = bg;
    var count: f32 = strings(index,side);
    for (var i: i32 = 0; i<16; i++) {
        var code: f32 = f32(i);
        if (code>=count) { break; }
        var c: vec3f = pendant(index,side,code);
        var z: f32 = (c.z-o.z)*inv.z;
        if (moved) { z = dot(c-o,d); }
        if (z< -0.43 || z>hit.x+0.43) { continue; }
        var q: vec3f = o+d*z-c;
        if (abs(q.x)>0.51 || abs(q.y)>0.841) { continue; }
        var r: f32 = 0.184-0.057*step(3.9,code);
        var dist: f32 = ellipse(o-c,d,vec3f(r,r*0.844,r)).x;
        if (dist>0.0 && dist<hit.x) { hit = vec4f(dist,20.0,0.0,code); }
        hit = box(o,inv,c+vec3f(0.0,r+0.201,0.0),vec3f(0.005,0.258,0.005),22.0,code,hit);
        if (i<4) {
            hit = box(o,inv,c-vec3f(0.0,0.159,0.0),vec3f(0.026,0.022,0.026),21.0,code,hit);
            var local: vec3f = o-c;
            var shear: f32 = 0.204*sin(camPhase+code*6.21+side);
            var axis: vec3f = vec3f(local.x+shear*local.y,local.y,local.z);
            var ray: vec3f = vec3f(d.x+shear*d.y,d.y,d.z);
            hit = box(axis,safeInv(ray),vec3f(0.0,-0.231,0.0),vec3f(0.012,0.098,0.012),21.0,code,hit);
        }
    }
    return hit;
}
fn wharf(o: vec3f, d: vec3f, inv: vec3f, bg: vec4f) -> vec4f {
    var best: vec4f = box(o,inv,vec3f(5.551,1.219,0.0),vec3f(1.436,1.329,3.0),1.0,0.53,bg);
    best = box(o,inv,vec3f(6.073,2.69,0.0),vec3f(1.064,2.97,3.0),5.0,0.32,best);
    for (var j: i32 = 0; j<3; j++) {
        var k: f32 = f32(j);
        var h: f32 = 5.88+0.501*k;
        var span: f32 = 2.966-0.937*k;
        best = box(o,inv,vec3f(6.103,h,0.0),vec3f(1.091,0.321,span),5.0,0.41,best);
        best = box(o,inv,vec3f(5.311,h+0.28,0.0),vec3f(0.461,0.071,span+0.03),6.0,4.85,best);
    }
    best = box(o,inv,vec3f(5.017,3.218,0.0),vec3f(0.076,0.103,3.0),2.0,0.21,best);
    for (var j: i32 = -1; j<=1; j++) {
        best = box(o,inv,vec3f(5.011,4.489,f32(j)*1.711),vec3f(0.079,1.181,0.091),2.0,0.52,best);
    }
    return best;
}
// A willow rooted in the back corner of the bridge approach.
// Slant the bole over the water and break its crown into irregular sprays.
fn willow(o: vec3f, d: vec3f, inv: vec3f, hit: vec4f) -> vec4f {
    var center: vec3f = vec3f(3.71,4.631,1.943);
    var band: vec3f = slabs(o,inv,center,vec3f(1.536,1.654,0.994));
    var trunk: vec3f = vec3f(o.x-4.271+0.217*(o.y-2.479),o.y-3.641,o.z-1.939);
    var axis: vec3f = vec3f(d.x+0.217*d.y,d.y,d.z);
    var h: vec4f = box(trunk,safeInv(axis),vec3f(0.0),vec3f(0.086,1.17,0.089),42.0,0.0,hit);
    if (band.x>=min(band.y,h.x)) { return h; }
    for (var i: i32 = 0; i<34; i++) {
        var k: f32 = f32(i);
        var theta: f32 = k*2.397;
        var id: f32 = hashCell(vec2i(vec2f(17.0,k)));
        var r: f32 = (0.197+0.724*id);
        var spray: vec3f = center+vec3f(r*cos(theta)+0.052*sin(camPhase+k),(0.651*sin(k*3.37)+0.321*cos(theta))*r,0.521*sin(theta));
        var size: vec3f = vec3f(0.503-0.22*id,0.341+0.233*id,0.391);
        var span: vec2f = ellipse(o-spray,d,size);
        if (span.x>=h.x) { continue; }
        var local: vec3f = (o+d*span.x-spray)/size;
        var leaves: f32 = noise2(local.xy*vec2f(13.133,9.711)+vec2f(k,local.z*5.41));
        var clump: f32 = noise2(local.xz*3.41+vec2f(local.y,k));
        if (0.71*clump+leaves>0.614+0.083*abs(local.y)) { h = vec4f(span.x,41.0,leaves,clump); }
    }
    return h;
}
// Flare the gunwales and cut the bow and stern back at the chine.
fn bow(o: vec3f, d: vec3f, inv: vec3f, upper: f32, bg: vec4f) -> vec4f {
    var band: vec3f = slabs(o,inv,vec3f(0.0,0.144+0.204*upper,0.0),vec3f(0.741,0.191-0.144*upper,2.181+0.048*upper));
    var a: f32 = band.x;
    var b: f32 = min(bg.x,band.y);
    var side: f32 = band.z;
    if (b<=max(0.0,a)) { return bg; }
    for (var i: i32 = 0; i<6; i++) {
        var sx: f32 = 2.0*f32(i%2)-1.0;
        var sz: f32 = (f32(i/2)-1.0)*0.324;
        var h: f32 = 0.513+upper*0.054+abs(sz)*1.021-sx*o.x-sz*o.z+0.42*o.y;
        var slope: f32 = sx*d.x+sz*d.z-0.42*d.y;
        if (abs(slope)<0.0000001) {
            if (h<0.0) { return bg; }
        } else if (slope>0.0) { b = min(b,h/slope); }
        else if (h/slope>a) { a = h/slope; side = sx; }
    }
    if (a>0.0 && a<b) { return vec4f(a,30.0+upper,side,0.0); }
    return bg;
}
fn berth(side: f32) -> vec3f {
    return vec3f(3.151+0.057*sin(camPhase+side),0.033*sin(2.0*camPhase+side),0.044-1.16*side);
}
fn hullScale(side: f32) -> vec3f {
    return vec3f(1.517+side*0.091,1.269,1.279);
}
fn skiff(o: vec3f, ray: vec3f, rcp: vec3f, side: f32, bg: vec4f) -> vec4f {
    var scale: vec3f = hullScale(side);
    var q: vec3f = (o-berth(side))*scale;
    var d: vec3f = ray*scale;
    var inv: vec3f = rcp/scale;
    var h: vec4f = bow(q,d,inv,0.0,bg);
    h = bow(q,d,inv,1.0,h);
    for (var i: i32 = 0; i<3; i++) {
        var z: f32 = 1.11*f32(i)-0.896;
        h = box(q,inv,vec3f(-0.552,0.69,z),vec3f(0.031,0.387,0.037),30.0,0.0,h);
        h = box(q,inv,vec3f(0.552,0.69,z),vec3f(0.031,0.387,0.037),30.0,0.0,h);
        h = box(q,inv,vec3f(0.0,0.541,z),vec3f(0.54,0.061,0.144),31.0,0.0,h);
        h = box(q,inv,vec3f(0.0,1.424,z),vec3f(0.31,0.031,0.048),30.0,0.0,h);
    }
    for (var j: i32 = 0; j<2; j++) {
        var k: f32 = 2.0*f32(j)-1.0;
        h = box(q,inv,vec3f(k*0.629,0.441,0.0),vec3f(0.046,0.091,1.104),30.0,0.0,h);
        h = box(q,inv,vec3f(k*0.623,0.889,0.216),vec3f(0.04,0.061,1.44),30.0,0.0,h);
        h = box(q,inv,vec3f(k*0.511,0.517,-1.257),vec3f(0.047,0.134,0.039),30.0,0.0,h);
    }
    var local: vec3f = q-vec3f(-0.209,1.241,-0.897);
    var lampT: f32 = ellipse(local,d,vec3f(0.047,0.073,0.047)).x;
    if (lampT>0.0 && lampT<h.x) { h = vec4f(lampT,33.0,0.0,0.0); }
    h = box(q,inv,vec3f(-0.209,1.374,-0.897),vec3f(0.006,0.099,0.006),30.0,0.0,h);
    var deckBand: vec3f = slabs(q,inv,vec3f(0.0,1.031,0.206),vec3f(0.722,0.639,1.481));
    if (deckBand.x<min(deckBand.y,h.x)) {
        var a: vec3f = q-vec3f(0.0,0.486,0.0);
        var outer: vec2f = ellipse(a,d,vec3f(0.714,1.098,1211.0));
        var inner: vec2f = ellipse(a,d,vec3f(0.664,1.053,1211.0));
        var dist: f32 = max(deckBand.x,outer.x);
        if (dist>inner.x && dist<inner.y) { dist = inner.y; }
        if (dist>0.0 && dist<min(h.x,min(outer.y,deckBand.y))) { h = vec4f(dist,32.0,2.0,0.0); }
    }
    return h;
}
// Every house stands twice, back to back along its ridge.
fn ridgeAt(index: f32, side: f32) -> f32 { return 6.238+0.948*style(index,side); }

fn walkTown(ro: vec3f, rd: vec3f, limit: f32, acrossTown: bool) -> vec4f {
    var inv: vec3f = safeInv(rd);
    var hit: vec4f = vec4f(limit,0.0,0.0,0.0);
    var ahead: f32 = 1.0;
    var across: f32 = 1.0;
    var span: vec2f = vec2f(0.0,limit);
    var start: f32 = 0.0;
    if (acrossTown) {
        ahead = 2.0*step(0.0,rd.z)-1.0;
        across = 2.0*step(0.0,rd.x)-1.0;
        // From above, begin with the block where the ray meets the roofs.
        if (ro.y>11.93) { start = min(9000.0,(ro.y-11.93)/max(0.0001,-rd.y)); }
    }
    var home: f32 = 0.0;
    if (acrossTown) { home = blockAt(ro.x+rd.x*start); }
    for (var m: i32 = 0; m<5; m++) {
        var block: f32 = home+across*f32(m);
        var eye: vec3f = vec3f(ro.x-26.0*block,ro.y,ro.z+9.0*block);
        if (acrossTown) {
            span = within(vec2f(0.0,hit.x),eye.x,inv.x,-13.0,13.0);
            if (span.x>=span.y) { break; }
            span = within(span,eye.y,inv.y,-0.6,11.93);
            if (span.x>=span.y) {
                if (rd.y>0.0) { break; }
                continue;
            }
        } else if (m>0) { break; }
        hit = bridge(eye,rd,inv,hit);
        var first: f32 = moduleAt(eye.z+span.x*rd.z);
        for (var j: i32 = 0; j<15; j++) {
            var index: f32 = first+ahead*f32(j);
            var center: f32 = bayCenter(index);
            var a: f32 = max(span.x,(center-3.0*ahead-eye.z)*inv.z);
            if (a>=hit.x || a>=span.y) { break; }
            var b: f32 = min(min(hit.x,span.y),(center+3.0*ahead-eye.z)*inv.z);
            var u: vec2f = eye.xy+rd.xy*a;
            var v: vec2f = eye.xy+rd.xy*b;
            if (min(u.y,v.y)>11.93) { break; }
            var reach: f32 = 2.871;
            var row: f32 = bayType(index);
            if (row==3.0) { reach = 1.81; }
            if (row==2.0) { reach = 2.03; }
            for (var k: i32 = 0; k<4; k++) {
                if (k>1 && row==2.0) { break; }
                var side: f32 = f32(k%2)*2.0-1.0;
                if (max(side*u.x,side*v.x)<reach) { continue; }
                if (k>1 && max(side*u.x,side*v.x)<6.238) { continue; }
                var o: vec3f = vec3f(side*eye.x,eye.y,eye.z-center);
                var d: vec3f = vec3f(side*rd.x,rd.y,rd.z);
                var r: vec3f = vec3f(side*inv.x,inv.y,inv.z);
                var cut: vec2f = vec2f(0.0,1000000.0);
                if (row!=2.0) {
                    // The street side is the canal side, turned about the ridge.
                    var ridge: f32 = ridgeAt(index,side);
                    var turnT: f32 = (ridge-o.x)*r.x;
                    if ((d.x>=0.0) == (k<2)) { cut.y = turnT; } else { cut.x = max(0.0,turnT); }
                    if (cut.x>=min(cut.y,hit.x)) { continue; }
                    // Nothing stands above the ridge.
                    var low: f32 = o.y+d.y*max(a,cut.x);
                    if (d.y<0.0) { low = o.y+d.y*min(b,cut.y); }
                    if (low>upperFloor(index,side)+2.45) { continue; }
                    if (k>1) {
                        o.x = 2.0*ridge-o.x;
                        d.x = -d.x;
                        r.x = -r.x;
                    }
                }
                o += d*cut.x;
                var upTo: f32 = min(hit.x,cut.y)-cut.x;
                var got: vec4f = vec4f(upTo,hit.yzw);
                if (row==3.0 && k<2 && min(u.y,v.y)<1.76) { got = skiff(o,d,r,side,got); }
                if (row==2.0) {
                    got = wharf(o,d,r,got);
                    if (side>0.0) { got = willow(o,d,r,got); }
                } else {
                    got = front(o,d,r,index,side,got);
                    if (max(u.y,v.y)>2.27) { got = lanternHit(o,d,r,index,side,got); }
                }
                if (got.x<upTo) { hit = vec4f(got.x+cut.x,got.yzw); }
            }
        }
    }
    if (acrossTown && ro.y>1.21 && rd.y<0.0) {
        // Street level behind the houses.
        var t: f32 = (1.21-ro.y)*inv.y;
        if (t<hit.x && abs(inBlock(ro+rd*t).x)>6.4) { hit = vec4f(t,50.0,2.0,0.0); }
        // Past the last houses that are traced, the roofs run together.
        t = (5.4-ro.y)*inv.y;
        var past: f32 = start+min(110.0/max(0.0001,abs(rd.x)),84.0/max(0.0001,abs(rd.z)));
        if (t>past && t<hit.x) { hit = vec4f(t,51.0,2.0,0.0); }
    }
    return hit;
}
fn trace(ro: vec3f, rd: vec3f, limit: f32) -> vec4f {
    return walkTown(ro,rd,limit,moved);
}
fn paperColor(index: f32, side: f32, code: f32) -> f32 {
    var n: f32 = hashCell(vec2i(vec2f(bayType(index)*17.0+code,side)));
    return step(0.826,n);
}
fn flicker(index: f32, side: f32, code: f32) -> f32 {
    return (0.23+1.04*uniforms.lanterns)*(0.944+0.056*sin(2.0*camPhase+bayType(index)*1.9+code*1.4+side));
}
fn lamp(q: vec3f, n: vec3f, index: f32, side: f32) -> vec3f {
    if (strings(index,side)<1.0) { return vec3f(0.0); }
    var j: f32 = clamp(floor(q.z/1.46+2.0),0.0,3.0);
    var c: vec3f = pendant(index,side,j);
    if (q.y>4.313 && strings(index,side)>4.0) {
        j += 8.0;
        c = pendant(index,side,j);
    }
    var toLight: vec3f = c-q;
    var dist: f32 = dot(toLight,toLight);
    var diff: f32 = 0.16+0.84*sat(dot(n,toLight)/sqrt(max(0.001,dist)));
    var light: vec3f = mix(vec3f(1.82,0.416,0.087),vec3f(1.921,0.967,0.219),paperColor(index,side,j));
    return light*diff*flicker(index,side,j)/(0.316+1.311*dist);
}
fn timber(p: vec3f, q: vec3f, n: vec3f, material: f32, id: f32, index: f32, side: f32, fine: f32) -> vec3f {
    var st: vec2f = q.zy;
    if (abs(n.z)>0.5) { st = q.xy; }
    if (abs(n.y)>0.5) { st = q.zx; }
    var pulp: f32 = fbm(st*vec2f(8.1,1.86));
    var fibre: f32 = noise2(vec2f(st.x*81.0+1.8*pulp,st.y*9.9));
    var worn: f32 = noise2(st*41.0);
    var timberCol: vec3f = vec3f(0.139,0.083,0.051)*(0.31+0.781*pulp+0.4*fibre);
    var ambient: vec3f = vec3f(0.092,0.15,0.211)*(0.35+0.721*uniforms.twilight);
    var light: vec3f = lamp(q,n,index,side);
    var lit: vec3f = ambient+0.66*light;
    if (material==6.0) {
        var line: f32 = sin(q.z*38.616+0.08);
        var roll: f32 = sq(0.5+0.5*line);
        var top: f32 = sat(n.y);
        var sheen: f32 = 0.076+0.24*sat(1.39*roll-0.81)*(0.47+0.71*fibre);
        var joints: f32 = smoothstep(0.081,0.19,abs(fract(q.x*3.41)-0.51));
        if (fine<1.0) {
            // Far off, the rows of tiles run together.
            roll = mix(0.375,roll,fine);
            sheen = mix(0.14,sheen,fine);
            joints = mix(0.71,joints,fine);
        }
        var tile: vec3f = vec3f(0.056,0.071,0.098)*(0.41+roll+0.56*pulp);
        return tile*(vec3f(0.113)+lit+vec3f(1.61*sheen*top))*(0.64+0.36*joints);
    }
    if (material==5.0) {
        var cloud: f32 = fbm(st*1.71);
        var weather: f32 = fbm(st*vec2f(8.11,1.31));
        var chalk: f32 = 0.61+0.42*cloud+0.21*fibre-0.4*smoothstep(0.47,0.79,weather);
        return vec3f(0.416,0.454,0.471)*chalk*(ambient+0.14*light);
    }
    if (material==2.0) {
        var scuff: f32 = 0.12*pow(worn,3.0);
        var joinery: f32 = smoothstep(0.006,0.013,abs(centerAt(st.y,0.113)));
        var handrail: f32 = exp(-sq(14.0*(q.y-1.871)));
        var varnish: vec3f = vec3f(0.033,0.049,0.061)*(0.69*sat(n.y)+0.53*handrail);
        var rail: f32 = exp(-sq((p.y-1.69)*5.7));
        varnish *= 0.21+0.79*rail;
        var highlight: vec3f = vec3f(0.171,0.091,0.043)*sq(sat(0.5+0.43*n.z))*rail*fibre;
        return (timberCol+vec3f(scuff))*lit*(0.73+0.23*n.y)*(0.63+0.37*joinery)+varnish+highlight;
    }
    var sill: f32 = 1.971;
    var cap: f32 = 3.294;
    if (material==4.0) { sill = 4.411; cap = upperFloor(index,side)-0.131; }
    var u: f32 = q.z+3.0;
    var v: f32 = (q.y-sill)/(cap-sill);
    var panel: f32 = abs(centerAt(u-0.75,1.5));
    var board: f32 = abs(centerAt(u,0.1875));
    var seam: f32 = abs(centerAt(q.y-sill,0.239));
    var trim: f32 = min(abs(q.y-sill),abs(q.y-cap));
    var facade: vec3f = timberCol*lit*(0.59+0.29*smoothstep(0.0,0.017,board));
    if (panel<0.619 && v>0.0 && v<1.0) {
        var margin: f32 = min(board-0.014,seam-0.011);
        var diamond: f32 = abs(centerAt(q.y+panel*0.731,0.239));
        if (v>0.719) { margin = min(margin,diamond-0.014); }
        if (v<0.24 || v>0.796) {
            var frame: f32 = max(abs(centerAt(u,0.1875))*1.97,abs(centerAt(q.y-sill,0.239))*1.51);
            margin = min(margin,abs(frame-0.107)-0.014);
        }
        var pane: f32 = smoothstep(-0.006,0.006,margin);
        var gold: f32 = hashCell(vec2i(vec2f(41.0*bayType(index)+floor(u/1.5),side*material)));
        var lampOn: f32 = smoothstep(0.624,0.941,gold+0.086*id);
        var glass: vec3f = vec3f(0.017,0.027,0.039)*(0.27+0.29*pulp);
        var warm: vec3f = vec3f(1.29,0.413,0.068)*uniforms.windows*lampOn*(0.124+0.15*fibre+0.871*sq(v)+0.613*sq(sin(6.13*panel))*smoothstep(0.49,0.91,v));
        glass += warm*sq(sat(1.11-panel*0.91));
        facade = mix(facade*0.71,glass,pane);
    }
    if (trim<0.064 || panel>0.641) { facade = timberCol*lit*(0.49+0.32*step(0.041,trim)); }
    return facade;
}
fn masonry(p: vec3f, q: vec3f, n: vec3f, material: f32, face: f32) -> vec3f {
    var vaultDist: f32 = bridgeZ(p.z);
    var radius: f32 = length(p.xy+vec2f(0.0,0.12));
    var angle: f32 = atan2(p.x,p.y+0.12);
    var coord: vec2f = q.zy;
    if (abs(n.y)>0.5) { coord = q.xz; }
    if (abs(n.z)>0.5 || material>=10.0) { coord = p.xy; }
    var course: f32 = 0.292;
    var block: f32 = 0.653;
    var trim: f32 = 0.0;
    if (material==10.0) {
        var lip: f32 = p.y+0.311*max(0.0,abs(p.x)-0.741);
        if (radius<3.547) {
            coord = vec2f(angle*3.07,radius-2.941);
            if (face==4.0) { coord = vec2f(angle*3.07,vaultDist); }
            block = 0.269;
            course = 0.51;
            trim = 0.41*(1.0-smoothstep(0.01,0.061,abs(radius-3.446)));
        }
        if (lip>3.686) {
            coord = vec2f(p.x,lip-3.686);
            course = 0.206;
            trim = 0.19*smoothstep(3.89,4.07,lip);
        }
    }
    if (moved && material==10.0 && face==2.0) {
        // The paving on top of the bridge.
        coord = vec2f(p.x,vaultDist);
        block = 0.653;
        course = 0.292;
        trim = 0.0;
    }
    var rough: f32 = fbm(coord*6.53);
    var chip: f32 = noise2(coord*97.0);
    var grid: vec2f = coord/vec2f(block,course)+vec2f(0.074*(rough-0.46)+0.011*(chip-0.54));
    grid += vec2f(0.5*floor(grid.y),0.0);
    var cell: vec2f = floor(grid);
    var tone: f32 = hashCell(vec2i(cell));
    if (material==7.0) { tone *= 0.43; }
    var rim: vec2f = min(fract(grid),vec2f(1.0)-fract(grid))*vec2f(block,course);
    var bed: f32 = min(rim.x,rim.y);
    var seam: f32 = 0.191+0.813*smoothstep(0.002,0.016,bed);
    var stone: vec3f = mix(vec3f(0.142,0.109,0.084),vec3f(0.407,0.267,0.174),tone);
    stone *= seam*(0.54+0.53*rough+0.31*chip);
    var damp: f32 = smoothstep(0.014,0.513,p.y+0.211*rough);
    stone *= 0.38+0.62*damp;
    var moss: f32 = smoothstep(0.557,0.776,rough+0.189*chip+0.219*(1.0-seam))*(1.0-smoothstep(0.046,1.61,p.y));
    stone = mix(stone,stone*vec3f(0.213,0.589,0.191),moss);
    var dusk: vec3f = vec3f(0.164,0.216,0.314)*(0.39+0.81*uniforms.twilight)*(0.73+0.42*n.y);
    var light: f32 = exp(-sq((abs(p.x)-2.69)*0.917)-sq(vaultDist*0.63));
    if (face==4.0) { light += 0.72*exp(-sq(vaultDist)); }
    var tungsten: vec3f = vec3f(1.691,0.697,0.137)*light*uniforms.lanterns/(0.67+0.77*p.y*p.y);
    if (material==7.0) { tungsten += vec3f(0.31,0.12,0.047)*uniforms.lanterns; }
    var stain: f32 = fbm(coord*vec2f(9.17,2.71));
    stone *= 0.47+0.79*stain;
    if (material==10.0 || material==11.0) {
        var edge: f32 = p.y+0.311*max(0.0,abs(p.x)-0.74);
        var wash: f32 = exp(-sq(8.79*(edge-3.734)));
        if (material==10.0) {
            wash += exp(-sq(17.0*(radius-3.511))*(1.0-smoothstep(0.21,3.01,p.y)));
            var opening: f32 = sq(sat(1.0-0.441*abs(vaultDist)));
            tungsten += vec3f(1.141,0.477,0.079)*opening*sat(1.5-p.y);
        }
        tungsten += vec3f(0.56,0.311,0.059)*wash*uniforms.lanterns*sq(0.413+0.59*stain);
    }
    var shelter: f32 = 1.0-0.61*smoothstep(0.86,1.29,p.y)*(1.0-smoothstep(1.27,1.54,p.y))*step(material,1.01);
    return stone*(dusk+tungsten)*(1.0+trim)*shelter;
}
fn lanternShade(q: vec3f, rd: vec3f, index: f32, side: f32, code: f32, material: f32) -> vec3f {
    if (material==22.0) { return vec3f(0.023,0.009,0.001); }
    var local: vec3f = q-pendant(index,side,code);
    var r: f32 = 0.184-0.057*step(3.9,code);
    var p: vec3f = local/vec3f(r,r*0.844,r);
    var power: f32 = flicker(index,side,code);
    if (material==21.0) {
        var thread: f32 = sq(sin(394.1*(local.x+0.4*local.z)));
        return mix(vec3f(0.791,0.083,0.011),vec3f(1.61,0.779,0.081),smoothstep(-0.284,-0.117,local.y))*(0.51+0.34*thread)*power;
    }
    var rib: f32 = 0.291+0.709*smoothstep(-0.929,-0.263,cos(atan2(p.z,p.x)*16.0));
    var silk: f32 = 0.91+0.09*sq(sin(p.y*93.0));
    var facing: f32 = sat(dot(normalize(p),-rd));
    var heart: f32 = exp(-sq((p.y+0.131)*2.23))*sq(facing);
    var gold: f32 = paperColor(index,side,code);
    var ruby: vec3f = mix(vec3f(0.743,0.0061,0.007),vec3f(3.71,0.331,0.041),heart);
    var amber: vec3f = mix(vec3f(1.41,0.301,0.036),vec3f(3.91,1.38,0.221),heart);
    var light: vec3f = mix(ruby,amber,gold)*power*rib*silk*(0.541+0.671*facing);
    light += vec3f(0.784,0.317,0.031)*exp(-sq((abs(p.y)-0.76)*18.0));
    return mix(light,vec3f(0.027,0.007,0.002),smoothstep(0.791,0.876,abs(p.y)));
}
// How well the rows of tiles are resolved at a distance.
fn fineness(dist: f32) -> f32 {
    if (!moved) { return 1.0; }
    var pixel: f32 = dist*rigFov()/(0.977*min(uniforms.resolution.y,uniforms.resolution.x*1.28));
    return mix(1.0,1.0-smoothstep(0.041,0.113,pixel),viewShift);
}

// Worn slabs between the backs of the houses, under their lanterns.
fn street(p: vec3f, q: vec3f, index: f32, side: f32) -> vec3f {
    var grid: vec2f = p.xz*vec2f(1.538461538,1.0);
    grid.x += 0.5*floor(grid.y);
    var rim: vec2f = min(fract(grid),vec2f(1.0)-fract(grid));
    var rough: f32 = fbm(p.xz*2.9);
    var tone: f32 = hashCell(vec2i(vec2f(floor(grid.x),repeatAt(floor(grid.y),24.0))));
    var stone: vec3f = mix(vec3f(0.112,0.101,0.092),vec3f(0.231,0.197,0.163),tone)*(0.43+0.71*rough);
    stone *= 0.37+0.63*smoothstep(0.004,0.041,min(rim.x,rim.y));
    var light: vec3f = vec3f(0.151,0.203,0.297)*(0.39+0.81*uniforms.twilight);
    if (bayType(index)!=2.0) { light += 1.7*lamp(q,vec3f(0.0,1.0,0.0),index,side); }
    // The houses across the street belong to the next canal.
    var z: f32 = p.z+9.0*side;
    var over: f32 = moduleAt(z);
    if (bayType(over)!=2.0) {
        var far: vec3f = vec3f(2.0*ridgeAt(over,-side)-26.0+abs(p.x),p.y,z-bayCenter(over));
        light += 1.7*lamp(far,vec3f(0.0,1.0,0.0),over,-side);
    }
    // A gutter runs along the middle.
    var gutter: f32 = abs(abs(p.x)-13.0);
    stone *= 1.0-0.71*(1.0-smoothstep(0.13,0.19,gutter));
    return stone*light;
}

fn shade(p: vec3f, rd: vec3f, hit: vec4f) -> vec3f {
    var index: f32 = moduleAt(p.z);
    // An end wall stands on the edge of its bay. Read the bay it belongs to.
    if (abs(hit.z)==3.0) { index = moduleAt(p.z-0.01*norm(hit.z).z); }
    var side: f32 = sideOf(p.x);
    var q: vec3f = vec3f(abs(p.x),p.y,p.z-bayCenter(index));
    var n: vec3f = norm(hit.z);
    var mat: f32 = hit.y;
    var facing: f32 = side;
    if (bayType(index)!=2.0 && q.x>ridgeAt(index,side)) {
        q.x = 2.0*ridgeAt(index,side)-q.x;
        facing = -side;
    }
    if (mat==50.0) { return street(p,q,index,side); }
    if (mat==51.0) {
        // Roofs in the distance, and the glow between them.
        var lane: f32 = abs(abs(centerAt(p.x,26.0))-6.5);
        var row: f32 = smoothstep(1.7,2.9,lane)*(1.0-smoothstep(4.3,6.1,lane));
        return mix(vec3f(0.024,0.033,0.049)*(0.6+0.9*uniforms.twilight),vec3f(0.231,0.081,0.027)*uniforms.lanterns,row*(0.31+0.69*noise2(p.xz*0.41)));
    }
    if (mat==1.0 || mat==7.0 || mat==10.0 || mat==11.0) { return masonry(p,q,n,mat,hit.z); }
    if (mat==41.0) { return vec3f(0.012,0.017,0.014)*sq(0.21+hit.z+0.57*hit.w)*smoothstep(2.791,5.313,q.y); }
    if (mat==42.0) { return vec3f(0.037,0.019,0.013); }
    if (mat<=6.0) { return timber(p,q,n,mat,hit.w,index,side,fineness(hit.x)); }
    if (mat<=22.0) { return lanternShade(q,vec3f(rd.x*facing,rd.y,rd.z),index,side,hit.w,mat); }
    var boat: vec3f = (q-berth(side))*hullScale(side);
    if (mat==33.0) { return vec3f(2.331,0.53,0.061)*uniforms.lanterns; }
    var grain: f32 = fbm(vec2f(boat.z*2.93,37.0*boat.y+2.4*boat.x));
    var board: f32 = 0.47+0.53*smoothstep(0.006,0.021,abs(centerAt(boat.y,0.101)));
    var hull: vec3f = vec3f(0.074,0.039,0.017)*(0.24+0.87*grain)*board;
    var diag: f32 = length(boat-vec3f(-0.209,1.241,-0.897));
    var lampTint: vec3f = vec3f(1.42,0.471,0.061)*uniforms.lanterns/(0.79+sq(2.61*diag));
    if (mat==32.0) {
        var strip: f32 = 0.47+0.67*smoothstep(0.011,0.023,abs(centerAt(boat.z,0.211)));
        hull = vec3f(0.014,0.023,0.033)*(0.41+0.71*grain)*strip*(0.631+0.36*sq(sin(171.0*boat.z)));
    }
    if (mat==32.0 && abs(boat.z+1.241)<0.061) { hull *= vec3f(0.51,0.29,0.21); }
    return hull*(vec3f(0.41+0.291*n.y)+lampTint);
}
fn dusk(rd: vec3f) -> vec3f {
    var t: f32 = camPhase;
    var p: vec3f = rd*1.237+vec3f(0.21*cos(t),0.0,0.17*sin(t));
    var low: vec2f = volumeAt(p);
    var high: vec2f = volumeAt(3.64*p+vec3f(0.37*low.x));
    var veil: f32 = smoothstep(0.317,0.761,0.681*low.x+0.319*high.x);
    var sky: vec3f = mix(vec3f(0.123,0.217,0.367),vec3f(0.016,0.071,0.181),sat(1.71*rd.y));
    sky += vec3f(0.079,0.079,0.093)*veil*(0.71+0.27*high.x-0.047*low.y);
    return sky*(0.31+0.794*uniforms.twilight);
}
fn humidAir(o: vec3f, d: vec3f, depth: f32, bg: vec3f) -> vec3f {
    var range: f32 = min(depth,72.0);
    var entry: f32 = 0.0;
    if (moved) {
        // From above, the uniforms.mist lies over the water and in the streets.
        range = min(depth/sight(o.y),72.0);
        if (o.y>3.7) {
            if (d.y>=0.0) { entry = 10000.0; } else { entry = (o.y-3.7)/(-d.y); }
        }
    }
    var weight: f32 = 1.0-exp(-sq(range*(0.009+0.017*uniforms.mist)));
    var horizon: vec3f = vec3f(0.102,0.148,0.214)*(0.59+0.56*uniforms.twilight);
    var base: vec3f = mix(bg,horizon,weight);
    var stepT: f32 = min(range,31.0)/8.0;
    if (moved) { stepT = min(max(0.0,depth-entry),31.0)/8.0; }
    var light: vec3f = vec3f(0.0);
    var trans: f32 = 1.0;
    for (var k: i32 = 0; k<8; k++) {
        var p: vec3f = o+d*(f32(k)+0.51)*stepT;
        if (moved) {
            if (stepT<=0.0) { break; }
            p += d*entry;
        }
        if (p.y>3.71) { break; }
        var here: vec3f = inBlock(p);
        var local: f32 = bridgeZ(here.z);
        var bank: f32 = exp(-sq((abs(here.x)-3.31)*1.31));
        var shaft: f32 = exp(-sq(local*0.221));
        var coord: vec3f = vec3f(p.x*0.21+fract(uniforms.time),p.y*0.261,p.z/12.0);
        var v: vec2f = volumeAt(coord);
        var curl: vec2f = volumeAt(3.0*coord+vec3f(0.47*v.x));
        var haze: f32 = smoothstep(0.411,0.726,v.x+0.71*(curl.x-0.52))*exp(-sq((p.y-0.601-1.147*(curl.x-0.51))*1.329));
        var dens: f32 = haze*(0.013+0.161*shaft+0.118*bank);
        var opacity: f32 = 1.0-exp(-stepT*dens*uniforms.mist);
        var scatter: vec3f = vec3f(0.189,0.214,0.281)*uniforms.twilight+vec3f(0.471,0.199,0.077)*(bank+0.37*shaft)*uniforms.lanterns;
        light += trans*opacity*scatter;
        trans *= 1.0-opacity;
    }
    return base*trans+light;
}
fn scenery(o: vec3f, rd: vec3f, hit: vec4f) -> vec3f {
    var rgb: vec3f = vec3f(0.0);
    if (hit.y<0.5) {
        rgb = dusk(rd);
        if (rd.y>=0.21) { return rgb; }
        return mix(rgb,humidAir(o,rd,hit.x,rgb),1.0-smoothstep(0.03,0.21,rd.y));
    }
    rgb = shade(inBlock(o+hit.x*rd),rd,hit);
    return humidAir(o,rd,hit.x,rgb);
}
// The hull under the bow, cut by the planes of its sides.
fn hull(o: vec3f, d: vec3f, stern: f32, bg: vec4f) -> vec4f {
    var a: f32 = 0.0;
    var b: f32 = bg.x;
    var face: f32 = 0.0;
    for (var i: i32 = 0; i<8; i++) {
        var n: vec3f = vec3f(0.0,1.0,0.0);
        var w: f32 = 0.071;
        var side: f32 = 2.0;
        if (i==1) { n = vec3f(0.0,-1.0,0.0); w = 0.62; side = -2.0; }
        if (i==2) { n = vec3f(0.0,0.0,1.0); w = 2.03; side = 3.0; }
        if (i==3) { n = vec3f(0.0,0.0,-1.0); w = stern; side = -3.0; }
        if (i>3) {
            var s: f32 = 2.0*f32(i%2)-1.0;
            n = vec3f(s,-0.31,0.241);
            w = 0.973;
            if (i>5) { n.z = -0.137; w = 0.951; }
            side = s;
        }
        var slope: f32 = dot(n,d);
        var gap: f32 = w-dot(n,o);
        if (abs(slope)<0.0000001) {
            if (gap<0.0) { return bg; }
        } else if (slope>0.0) { b = min(b,gap/slope); }
        else if (gap/slope>a) { a = gap/slope; face = side; }
    }
    if (a>0.0001 && a<b) { return vec4f(a,4.0,face,0.0); }
    return bg;
}

fn sampan(eye: vec3f, rd: vec3f) -> vec4f {
    var none: vec4f = vec4f(0.0,0.0,0.0,-1.0);
    var t: f32 = camPhase;
    var v: vec2f = turn(rd.xy,0.029*sin(t+0.5));
    if (v.y> -0.27 && !moved) { return none; }
    var d: vec3f = vec3f(v,rd.z);
    var inv: vec3f = safeInv(d);
    var o: vec3f = vec3f(0.0,0.911+0.031*sin(2.0*t),0.0);
    var hit: vec4f = vec4f(8.0,0.0,0.0,0.0);
    var mirror: f32 = 2.0*step(0.0,d.x)-1.0;
    if (moved) {
        // The boat stays with the original eye. A turned one sees all of it.
        var shift: vec3f = eye-baseEye;
        o += vec3f(turn(shift.xy,0.029*sin(t+0.5)),shift.z);
        hit.x = 900.0;
        var near: vec3f = slabs(o,inv,vec3f(0.0,-0.2,-0.4),vec3f(1.2,0.6,2.6));
        if (near.y<=max(0.0,near.x)) { return none; }
        hit = hull(o,d,mix(-0.579,2.71,viewShift),hit);
    }
    // Taper the planked bow and sweep the rails toward the stem.
    var planks: vec3f = vec3f(-1000000.0,1000000.0,0.0);
    for (var i: i32 = 0; i<2; i++) {
        if (i>0) {
            if (!moved) { break; }
            mirror = -mirror;
        }
        var dx: vec3f = vec3f(mirror*d.x+0.241*d.z,d.y,d.z);
        var ox: vec3f = o;
        if (moved) { ox.x = mirror*o.x+0.241*o.z; }
        var rail: vec3f = safeInv(dx);
        if (moved) {
            // The planks lie between both rails.
            var band: vec3f = slabs(ox,rail,vec3f(0.0,0.031,1.29),vec3f(0.947,0.054,0.712));
            if (band.x>planks.x) { planks.x = band.x; planks.z = band.z; }
            planks.y = min(planks.y,band.y);
            if (i>0 && planks.x>0.00001 && planks.x<min(planks.y,hit.x)) { hit = vec4f(planks.x,1.0,planks.z,0.0); }
        } else { hit = box(o,rail,vec3f(0.0,0.031,1.29),vec3f(0.947,0.054,0.712),1.0,0.0,hit); }
        if (i==0) { hit = box(o,inv,vec3f(0.0,0.105,1.981),vec3f(0.513,0.058,0.063),2.0,0.0,hit); }
        hit = box(ox,rail,vec3f(0.945,0.081,1.29),vec3f(0.051,0.093,0.767),2.0,0.0,hit);
        if (i==0) { hit = box(o,inv,vec3f(0.0,0.097,1.29),vec3f(0.009,0.021,0.718),3.0,0.0,hit); }
    }
    if (hit.y==0.0) { return none; }
    var p: vec3f = o+d*hit.x;
    var n: vec3f = norm(hit.z);
    var grain: f32 = fbm(vec2f(p.x*15.0,p.z*71.0));
    var line: f32 = 0.43+0.57*smoothstep(0.001,0.009,abs(centerAt(p.z,0.194)));
    var wood: vec3f = vec3f(0.066,0.034,0.021)*(0.27+0.89*grain)*line;
    if (hit.y>1.5) { wood = vec3f(0.048,0.026,0.011)*(0.51+grain); }
    var wet: f32 = sat(n.y)*sat(0.249+0.79*grain);
    var sheen: f32 = exp(-sq(93.0*(abs(p.x)+0.241*p.z-0.916)));
    wood += vec3f(0.197,0.073,0.031)*sheen*uniforms.lanterns*sat(n.y);
    if (hit.y==4.0) {
        // Planks along the hull, worn at the waterline.
        var strake: f32 = 0.43+0.57*smoothstep(0.003,0.017,abs(centerAt(p.y,0.137)));
        if (n.y<0.5) { wood = vec3f(0.057,0.031,0.017)*(0.31+0.83*fbm(vec2f(p.z*3.1,p.y*41.0)))*strake; }
    }
    if (hit.y==2.0) {
        var spike: f32 = length(vec2f(abs(p.x)-0.945+0.241*p.z,centerAt(p.z-1.914,0.343)));
        if (spike<0.021) { wood = vec3f(0.039,0.037,0.028)*(0.21+0.841*smoothstep(0.0,0.02,spike)); }
    }
    if (hit.y==3.0) { wood *= 1.01+0.59*sin(319.1*(p.x+p.z)); }
    return vec4f(wood*(0.61+0.29*n.y)+vec3f(0.043,0.059,0.086)*sq(wet)*uniforms.twilight,hit.x);
}
// Broaden each reflected lantern by the unresolved capillary
// slope. Evaluate the same hanging position and reject occluded lights.
fn glints(p: vec3f, rd: vec3f, limit: f32) -> vec3f {
    var first: f32 = moduleAt(p.z);
    var side: f32 = sideOf(rd.x);
    var ahead: f32 = 1.0;
    if (moved && rd.z<0.0) { ahead = -1.0; }
    var sum: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j<6; j++) {
        var index: f32 = first+ahead*f32(j);
        var center: f32 = bayCenter(index);
        var reach: f32 = max(0.00001,min(24.0,limit+1.2)*abs(rd.z));
        var away: f32 = ahead*(center-p.z)-3.0;
        if (away>reach+6.0) { break; }
        var visibility: f32 = 1.0-smoothstep(reach,reach+6.0,away);
        if (bayType(index)==2.0) { continue; }
        var x: f32 = 3.472+0.366*style(index,side);
        var slope: f32 = rd.x/rd.z;
        if (moved) { slope = ahead*rd.x/max(0.0001,abs(rd.z)); }
        var d: f32 = side*(p.x+slope*(center-p.z))-x;
        if (abs(d)>1.34+abs(3.0*slope)) { continue; }
        for (var k: i32 = 0; k<4; k++) {
            var code: f32 = f32(k);
            var l: vec3f = pendant(index,side,code);
            var axis: vec3f = vec3f(side*l.x,l.y,center+l.z)-p;
            var dist: f32 = length(axis);
            var front: f32 = axis.z;
            if (moved) { front = mix(front,dot(axis,rd),viewShift); }
            if (dist>limit+1.17 || front<0.1) { continue; }
            var dif: vec3f = rd-axis/dist;
            var power: f32 = exp(-sq(40.0*dif.x)-sq(18.1*dif.y)-sq(26.1*dif.z));
            var rgb: vec3f = mix(vec3f(3.16,0.369,0.053),vec3f(3.16,1.094,0.131),paperColor(index,side,code));
            sum += visibility*rgb*(flicker(index,side,code)*power/(1.0+0.005*sq(dist)));
        }
    }
    return sum;
}
// Inside a house, a quay, the ground or the water.
fn indoors(eye: vec3f) -> bool {
    var p: vec3f = inBlock(eye);
    var x: f32 = abs(p.x);
    if (p.y<0.0 || (x>6.4 && p.y<1.21)) { return true; }
    // The spring line and the two arch radii are those used by vault().
    var dz: f32 = abs(bridgeZ(p.z));
    if (dz<=1.156 && x<=5.41 && p.y<=4.097) {
        for (var k: i32 = 0; k<2; k++) {
            var layer: f32 = f32(k);
            if (dz<=1.063+0.093*layer && p.y+0.311*x<=4.329+0.093*layer &&
                sq(x)+sq(p.y+0.12)>=sq(2.941+0.531*layer)) { return true; }
        }
    }
    // The hull is the intersection of its clipping planes.
    var offset: vec3f = eye-baseEye;
    if (offset.z>=-mix(-0.579,2.71,viewShift) && offset.z<=2.03) {
        var t: f32 = camPhase;
        var boat: vec2f = turn(offset.xy,0.029*sin(t+0.5))+vec2f(0.0,0.911+0.031*sin(2.0*t));
        var wall: f32 = abs(boat.x)-0.31*boat.y;
        if (boat.y>=-0.62 && boat.y<=0.071 && wall+0.241*offset.z<=0.973 &&
            wall-0.137*offset.z<=0.951) { return true; }
    }
    var index: f32 = moduleAt(p.z);
    var side: f32 = sideOf(p.x);
    if (bayType(index)==2.0) {
        return (x>4.115 && x<6.987 && p.y<2.548) || (x>5.009 && x<7.137 && p.y<5.66);
    }
    var id: f32 = style(index,side);
    var ridge: f32 = ridgeAt(index,side);
    x = min(x,2.0*ridge-x);
    var edge: f32 = 3.821+0.366*id;
    if (x>edge+0.132 && p.y<1.328) { return true; }
    if (x>4.964+0.691*id && p.y>1.069 && p.y<3.651) { return true; }
    return x>edge+0.367+0.582*id && p.y>3.651 && p.y<upperFloor(index,side)+0.468;
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    camPhase = phase();
    baseEye = camera();
    var eye: vec3f = station();
    var ray: vec3f = gaze(uv);
    var far: f32 = 79.0*sight(eye.y);
    var pool: vec3f = eye;
    if (moved) {
        // One dark tone in the houses, in the ground and under the water.
        if (indoors(eye)) { return vec4f(0.007,0.009,0.013,1.0); }
        var k: f32 = blockAt(eye.x+ray.x*min(900.0,eye.y/max(0.001,-ray.y)));
        pool = vec3f(eye.x-26.0*k,eye.y,eye.z+9.0*k);
    }
    var boat: vec4f = sampan(eye,ray);
    if (boat.w>0.0) {
        if (!moved) { return vec4f(max(vec3f(0.0),boat.rgb),1.0); }
        far = min(far,boat.w);
    }
    var waves: vec3f = water(pool,ray);
    if (boat.w>0.0 && waves.x>boat.w) { waves.x = 10000.0; }
    // The view and its mirror image in the water go through the town by the
    // same call. Direct3D would write out a loop whose length it knows.
    var origin: vec3f = eye;
    var along: vec3f = ray;
    var reach: f32 = min(far,waves.x);
    var normal: vec3f = vec3f(0.0,1.0,0.0);
    var hit: vec4f = vec4f(0.0);
    var mirrored: bool = false;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        hit = trace(origin,along,reach);
        if (mirrored || hit.y!=0.0 || waves.x>=far) { break; }
        mirrored = true;
        origin = eye+ray*waves.x;
        normal = normalize(vec3f(-waves.y,1.0,-waves.z));
        along = reflect(ray,normal);
        along = normalize(vec3f(along.x,max(0.012,along.y),along.z));
        reach = 78.0;
    }
    if (!mirrored) {
        if (boat.w>0.0 && hit.y==0.0 && waves.x>=boat.w) { return vec4f(max(vec3f(0.0),boat.rgb),1.0); }
        if (moved && hit.y>0.0 && hit.x<=0.0001) { return vec4f(0.007,0.009,0.013,1.0); }
    }
    var col: vec3f = scenery(origin,along,hit);
    if (mirrored) {
        col += 0.469*glints(inBlock(origin),along,hit.x);
        var fresnel: f32 = 0.177+0.771*pow(1.0-sat(dot(normal,-ray)),3.71);
        var deep: vec3f = vec3f(0.006,0.013,0.016)*(0.67+0.51*uniforms.twilight);
        col = humidAir(eye,ray,waves.x,mix(deep,col,fresnel));
    }
    return vec4f(max(vec3f(0.0),col),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
