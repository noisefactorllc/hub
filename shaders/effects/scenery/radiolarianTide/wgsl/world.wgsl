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
    spines: f32,
    swell: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var solarTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;
@group(0) @binding(5) var crownTex: texture_2d<f32>;
@group(0) @binding(6) var peakTex: texture_2d<f32>;
@group(0) @binding(7) var mirrorTex: texture_2d<f32>;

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

@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;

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

fn radioView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(1.61*(uniforms.travel-0.5),0.47+0.66*uniforms.altitude+0.27*uniforms.swell*sin(phase*2.0),2.19*(uniforms.approach-0.5));
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.17);
    if (rigChanged()) { film *= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.047*sin(phase+0.7));
    var yz: vec2f = turn(vec2f(film.y,0.83),-(0.13+0.041*uniforms.swell));
    var narrow: f32 = 1.0-smoothstep(0.69,1.37,uniforms.resolution.x/uniforms.resolution.y);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.153*(uniforms.travel-0.5)-0.279*narrow);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn skeleton(normal: vec3f, spin: f32) -> vec4f {
    var r: vec2f = turn(normal.xz,spin);
    var a: f32 = 0.0;
    if (dot(r,r)>0.0000001) { a = atan2(r.y,r.x); }
    var grid: vec2f = vec2f(a,asin(clamp(normal.y,-1.0,1.0)))*122.2309963+vec2f(383.5,191.5);
    grid.y = clamp(grid.y,0.0,382.999);
    var f: vec2f = fract(grid);
    var i: i32 = (i32(floor(grid.x))+768)%768;
    var j: i32 = (i+1)%768;
    var k: i32 = i32(grid.y);
    var u: vec4f = mix(textureLoad(crownTex,vec2i(i,k),0),textureLoad(crownTex,vec2i(j,k),0),f.x);
    var v: vec4f = mix(textureLoad(crownTex,vec2i(i,k+1),0),textureLoad(crownTex,vec2i(j,k+1),0),f.x);
    return mix(u,v,f.y);
}
fn spinOf(group: f32, layer: f32) -> f32 {
    var side: f32 = 2.0*step(0.25,fract(0.5*group))-1.0;
    var phase: f32 = 6.28318531*fract(uniforms.time);
    var spin: f32 = side*phase;
    if (layer<0.8) { spin = -spin+1.97; }
    if (layer<0.5) { spin = 2.0*side*phase-1.27; }
    return spin+0.713*group;
}
fn inverseRay(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.0000001));
}
fn trace(eye: vec3f, ray: vec3f, limit: f32, footprint: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = inverseRay(ray);
    var offshore: bool = textureLoad(poseTex,vec2i(1,384),0).w>0.0;
    for (var g: i32 = 0; g < 28; g++) {
        if (g==12 && !offshore) { break; }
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
            var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
            var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
            var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
            var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            var extent: vec3f = vec3f(u.w,v.w,w.w);
            var a: vec3f = o/extent;
            var b: vec3f = d/extent;
            var scale: f32 = 1.0/dot(b,b);
            var mid: f32 = -dot(a,b)*scale;
            var foot: vec3f = a+b*mid;
            var r2: f32 = 1.0-dot(foot,foot);
            if (r2 <= 0.0) { continue; }
            var halfT: f32 = sqrt(r2*scale);
            var nearT: f32 = mid-halfT;
            var farT: f32 = mid+halfT;
            if (nearT>=best.x || farT<=0.0) { continue; }
            if (i==i32(lo.w)) {
                // Scan the near walls first, then the inside of the far
                // walls. Empty openings leave the ray in free space.
                for (var lane: i32 = 0;lane<6;lane++) {
                    var layer: f32 = 1.0;
                    if (lane==1 || lane==4) { layer = 0.687; }
                    if (lane==2 || lane==3) { layer = 0.396; }
                    var disc: f32 = layer*layer-dot(foot,foot);
                    if (disc<=0.0) { continue; }
                    var side: f32 = 2.0*step(2.5,f32(lane))-1.0;
                    var z: f32 = mid+side*sqrt(disc*scale);
                    if (z<=0.0 || z>=best.x) { continue; }
                    var point: vec3f = normalize(rel+ray*z);
                    var spin: f32 = spinOf(f32(g),layer);
                    var lattice: vec4f = skeleton(point,spin);
                    var edge: f32 = (layer-1.0)*0.0013;
                    edge += min(0.016,footprint*z/max(0.071,extent.x*layer));
                    if (lattice.x<edge) {
                        best = vec3f(z,f32(i),side*layer);
                        break;
                    }
                }
            } else if (nearT > 0.0 && nearT < min(farT,best.x)) {
                // Intersect the rounded base with a tapered cap. Work
                // around the chord midpoint to retain precision at range.
                var edge: vec3f = foot-b*halfT;
                var rim: f32 = 1.037-0.947*edge.y;
                var enter: f32 = nearT;
                if (dot(edge.xz,edge.xz)>rim*rim) {
                    var stride: vec3f = 2.0*halfT*b;
                    var tilt: f32 = 0.947*stride.y;
                    var qa: f32 = dot(stride.xz,stride.xz)-tilt*tilt;
                    var qb: f32 = dot(edge.xz,stride.xz)+rim*tilt;
                    var qc: f32 = dot(edge.xz,edge.xz)-rim*rim;
                    var root: f32 = qb*qb-qa*qc;
                    if (root<=0.0) { continue; }
                    var den: f32 = sqrt(root)-qb;
                    if (den<=qc) { continue; }
                    enter += 2.0*halfT*(qc/den);
                }
                if (enter<best.x) { best = vec3f(enter,f32(i),farT-enter); }
            } else if (offshore && nearT<=0.0 && farT>0.0) {
                // Starting inside a quill's rounded envelope, clip the remaining
                // chord to its tapered tip from whichever end is outside.
                var stepRay: vec3f = b*farT;
                var endPoint: vec3f = a+stepRay;
                var inside: bool = dot(a.xz,a.xz)<=(1.037-0.947*a.y)*(1.037-0.947*a.y);
                var tipPoint: vec3f = a;
                if (inside) {
                    tipPoint = endPoint;
                    stepRay = -stepRay;
                }
                var cap: f32 = 1.037-0.947*tipPoint.y;
                var c0: f32 = dot(tipPoint.xz,tipPoint.xz)-cap*cap;
                var atT: f32 = farT;
                if (c0>0.0) {
                    var slope: f32 = 0.947*stepRay.y;
                    var c2: f32 = dot(stepRay.xz,stepRay.xz)-slope*slope;
                    var c1: f32 = dot(tipPoint.xz,stepRay.xz)+cap*slope;
                    var disc: f32 = c1*c1-c2*c0;
                    if (disc<=0.0) { continue; }
                    var den: f32 = sqrt(disc)-c1;
                    if (den<=c0) { continue; }
                    atT = farT*c0/den;
                    if (inside) { atT = farT-atT; }
                }
                if (atT>0.0 && atT<best.x) { best = vec3f(atT,f32(i),farT-atT); }
            }
        }
    }
    return best;
}

fn sun() -> vec3f { return normalize(vec3f(0.23,0.24,1.0)); }

fn transmission(p: vec3f) -> f32 {
    var xy: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.077+vec2f(255.5,127.5);
    // Keep the original texel phase in the central atlas section.
    var reveal: f32 = radioView();
    var expanded: vec2f = xy+vec2f(64.0,0.0);
    if (min(expanded.x,expanded.y)<0.0 || expanded.x>638.99 || expanded.y>382.99) { return 1.0; }
    if (reveal<=0.0 && (min(xy.x,xy.y)<0.0 || xy.x>510.99 || xy.y>254.99)) { return 1.0; }
    var base: vec2i = vec2i(floor(xy))+vec2i(64,0);
    var f: vec2f = fract(xy);
    var z: vec4f = vec4f(textureLoad(solarTex,base,0).x,textureLoad(solarTex,base+vec2i(1,0),0).x,
                  textureLoad(solarTex,base+vec2i(0,1),0).x,textureLoad(solarTex,base+vec2i(1,1),0).x);
    var amount: vec4f = smoothstep(vec4f(-0.15),vec4f(0.36),vec4f(p.z)-z+vec4f(0.29));
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    var border: f32 = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    var outerEdge: f32 = min(min(expanded.x,expanded.y),min(639.0-expanded.x,383.0-expanded.y));
    var cover: f32 = mix(smoothstep(0.0,19.0,border),smoothstep(0.0,19.0,outerEdge),reveal);
    return mix(1.0,light,cover);
}

// Maintain a common height field across the basalt and water. At the
// outer banks blend the overlapping strips at vertices, never in screen
// space. Both the crest walk and the reflected ray use these patches.
fn bankRow(x: i32, z: i32) -> vec4f {
    var a: vec4f = textureLoad(landTex,vec2i(x,z),0);
    if (x>576) {
        var b: vec4f = textureLoad(landTex,vec2i(x-576,z),0);
        a = mix(a,b,smoothstep(576.0,639.0,f32(x)));
    }
    return a;
}

fn outerBank(cell: vec2i) -> vec4f {
    var x: i32 = cell.x;
    var z: i32 = cell.y;
    if (x>=64 && x<=576 && z>=64 && z<=448) {
        return textureLoad(landTex,cell,0);
    }
    x = 64+((x-64)%576+576)%576;
    if (z<64) {
        if (z>0) {
            return mix(bankRow(x,128-z),bankRow(x,z),smoothstep(0.0,64.0,f32(z)));
        }
        z = 128-z;
    }
    if (z>511) { z = 192+(z-192)%320; }
    var value: vec4f = bankRow(x,z);
    if (z>448) {
        value = mix(value,bankRow(x,z-320),smoothstep(448.0,511.0,f32(z)));
    }
    return value;
}

fn bankTop(x: i32, z: i32, layer: i32) -> f32 {
    var h: f32 = textureLoad(peakTex,vec2i(x,z),0)[layer];
    if (x>=72) {
        h = max(h,textureLoad(peakTex,vec2i(x-72,z),0)[layer]);
    }
    return h;
}

fn outerPeak(cell: vec2i, layer: i32) -> f32 {
    var x: i32 = cell.x;
    var z: i32 = cell.y;
    if (x>=8 && x<72 && z>=8 && z<56) {
        return textureLoad(peakTex,cell,0)[layer];
    }
    x = 8+((x-8)%72+72)%72;
    if (z<8) {
        if (z>=0) { return max(bankTop(x,z,layer),bankTop(x,15-z,layer)); }
        z = 15-z;
    }
    if (z>63) { z = 24+(z-24)%40; }
    var h: f32 = bankTop(x,z,layer);
    if (z>=56) { h = max(h,bankTop(x,z-40,layer)); }
    return h;
}

fn bankVertex(cell: vec2i) -> vec4f {
    var val: vec4f = outerBank(cell);
    var blend: f32 = radioView();
    if (blend<1.0 && cell.x>=0 && cell.x<640 && cell.y>=0 && cell.y<512) {
        return mix(textureLoad(landTex,cell,0),val,blend);
    }
    return val;
}

fn bankPeak(cell: vec2i, layer: i32) -> f32 {
    var height: f32 = outerPeak(cell,layer);
    if (radioView()<1.0 && cell.x>=0 && cell.x<80 && cell.y>=0 && cell.y<64) {
        height = max(textureLoad(peakTex,cell,0)[layer],height);
    }
    return height;
}

fn floorAt(p: vec2f) -> vec4f {
    if (radioView()>0.0) {
        var q: vec2f = p/0.084+vec2f(319.5,85.5);
        var cell: vec2i = vec2i(floor(q));
        var uv: vec2f = fract(q);
        var low: vec4f = mix(bankVertex(cell),bankVertex(cell+vec2i(1,0)),uv.x);
        var high: vec4f = mix(bankVertex(cell+vec2i(0,1)),bankVertex(cell+vec2i(1)),uv.x);
        return mix(low,high,uv.y);
    }
    var grid: vec2f = clamp(p/0.084+vec2f(319.5,85.5),vec2f(0.0),vec2f(638.999,510.999));
    var i: vec2i = vec2i(grid);
    var f: vec2f = fract(grid);
    var a: vec4f = mix(textureLoad(landTex,i,0),textureLoad(landTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(landTex,i+vec2i(0,1),0),textureLoad(landTex,i+vec2i(1),0),f.x);
    return mix(a,b,f.y);
}
// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
fn terrain(eye: vec3f, ray: vec3f, limit: f32, layer: i32) -> f32 {
    var gridOrigin: vec2f = eye.xz/0.084+vec2f(319.5,85.5);
    var velocity: vec2f = ray.xz/0.084;
    var dir: vec2f = step(vec2f(0.0),velocity);
    var inv: vec2f = (dir*2.0-vec2f(1.0))/max(abs(velocity),vec2f(0.0000001));
    var bounds: vec2f = vec2f(638.997,510.997);
    var expanded: bool = radioView()>0.0;
    if (!expanded && (min(gridOrigin.x,gridOrigin.y)<0.0 || gridOrigin.x>=bounds.x || gridOrigin.y>=bounds.y)) { return 180.0; }
    var exitT: vec2f = (mix(vec2f(0.001),bounds,dir)-gridOrigin)*inv;
    var span: f32 = min(limit,min(exitT.x,exitT.y));
    var a: f32 = 0.0;
    // Above the largest swell, including ripple and breaker amplitudes.
    if (layer==1 && eye.y>0.457) {
        if (ray.y>=0.0) { return 180.0; }
        a = (0.457-eye.y)/ray.y;
    }
    if (expanded) {
        span = mix(span,min(limit,150.0),radioView());
        if (layer==0 && eye.y>3.95) {
            if (ray.y>=0.0) { return 180.0; }
            a = (3.95-eye.y)/ray.y;
        }
    }
    var checkTo: f32 = 0.0;
    for (var k: i32 = 0; k<2540; k++) {
        if (a>=span || (!expanded && k>=1197)) { break; }
        var h: f32 = eye.y+ray.y*a;
        if (ray.y>0.0 && h>3.95) { break; }
        var g: vec2f = gridOrigin+velocity*(a+0.000026);
        if (expanded) { g += sign(velocity)*0.000147; }
        if (a>=checkTo-0.000001) {
            var tile: vec2f = floor(g*0.125);
            var boundary: vec2f = ((tile+dir)*8.0-gridOrigin)*inv;
            if (velocity.x==0.0) { boundary.x = span; }
            if (velocity.y==0.0) { boundary.y = span; }
            checkTo = min(span,min(boundary.x,boundary.y));
            var ceiling: f32 = 0.0;
            if (expanded) { ceiling = bankPeak(vec2i(tile),layer); }
            else { ceiling = textureLoad(peakTex,vec2i(tile),0)[layer]; }
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var next: vec2f = (cell+dir-gridOrigin)*inv;
        if (velocity.x==0.0) { next.x = span; }
        if (velocity.y==0.0) { next.y = span; }
        var b: f32 = min(span,min(next.x,next.y));
        var i: vec2i = vec2i(cell);
        var j: vec2i = i+vec2i(1);
        var heights: vec4f = vec4f(0.0);
        if (expanded) {
            heights = vec4f(bankVertex(i)[layer],bankVertex(vec2i(j.x,i.y))[layer],
                           bankVertex(vec2i(i.x,j.y))[layer],bankVertex(j)[layer]);
        } else {
            heights = vec4f(textureLoad(landTex,i,0)[layer],textureLoad(landTex,vec2i(j.x,i.y),0)[layer],
                           textureLoad(landTex,vec2i(i.x,j.y),0)[layer],textureLoad(landTex,j,0)[layer]);
        }
        var h00: f32 = heights.x;
        var h10: f32 = heights.y;
        var h01: f32 = heights.z;
        var h11: f32 = heights.w;
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            var uv: vec2f = gridOrigin+velocity*a-cell;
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
    return 180.0;
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.8);
    var clearance: f32 = max(0.48,floorAt(eye.xz).x+0.27);
    eye.y = max(eye.y,mix(min(shotOrigin().y,clearance),clearance,radioView()));
    return eye;
}

fn origHorizon(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var slope: vec2f = ray.xy / max(0.15, ray.z);
    var h: f32 = max(0.0, ray.y);
    var radius: f32 = length(ray - sun());

    // Deep midnight indigo-slate space sky
    var color: vec3f = mix(vec3f(0.008, 0.026, 0.056), vec3f(0.002, 0.006, 0.018), smoothstep(0.0, 0.55, h));
    // Subtle diagonal Milky Way stardust veil
    var mw: f32 = exp(-sq((slope.x * 0.65 - slope.y * 0.75 + 0.18) * 3.8));
    var dust: f32 = fbm(slope * vec2f(4.2, 5.8) + vec2f(0.05 * cos(t), 0.04 * sin(t)));
    color += vec3f(0.051, 0.13, 0.234) * mw * sq(dust);

    // Crisp pinpoint multi-scale starfield
    var sA: vec2f = slope * 177.0;
    var iA: vec2f = floor(sA);
    var fA: vec2f = fract(sA) - vec2f(0.5);
    var hA: f32 = hashCell(vec2i(iA));
    var jA: vec2f = (vec2f(hashCell(vec2i(iA + vec2f(17.0, 5.0))), hashCell(vec2i(iA + vec2f(9.0, 31.0)))) - vec2f(0.5)) * 0.62;
    var starA: f32 = smoothstep(0.965, 0.999, hA) * exp(-28.1 * dot(fA - jA, fA - jA));
    var sB: vec2f = slope * 351.0 + vec2f(37.0, 19.0);
    var hB: f32 = hashCell(vec2i(floor(sB)));
    var fB: vec2f = fract(sB) - vec2f(0.5);
    var starB: f32 = smoothstep(0.984, 0.999, hB) * exp(-23.7 * dot(fB, fB));
    color += vec3f(0.76, 0.92, 1.15) * (starA * 1.13 + starB * 0.57) * (0.76 + 0.24 * cos(t * 2.0 + hA * 63.0));

    var band: f32 = exp(-11.1*h);
    color += vec3f(0.167,0.224,0.32)*band*(0.51+dust);
    color += vec3f(0.173,0.217,0.312)*exp(-7.41*radius);
    var coast: vec2f = vec2f(eye.x*0.0197+slope.x,1.2);
    var isle: f32 = 0.171*fbm(coast*6.11)+0.015*noise2(coast*93.0)-0.057;
    isle *= 1.0-0.51*smoothstep(0.0,0.81,coast.x);
    var dark: f32 = 1.0-smoothstep(isle-0.002,isle+0.002,slope.y);
    color = mix(color,vec3f(0.026,0.038,0.057)*(0.41+dust),dark);
    return mix(vec3f(0.078,0.097,0.154)*(0.27+dust),color,smoothstep(-0.027,-0.018,slope.y));
}

fn hashSky3(p: vec3i) -> f32 {
    var h: u32 = (u32(p.x) * 1597334677u) ^ (u32(p.y) * 3812015801u) ^ (u32(p.z) * 2798796415u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noiseSky3(p: vec3f) -> f32 {
    let i: vec3f = floor(p);
    var f: vec3f = fract(p);
    f = f * f * (vec3f(3.0) - 2.0 * f);
    let b: vec3i = vec3i(i);
    let n000: f32 = hashSky3(b);
    let n100: f32 = hashSky3(b + vec3i(1, 0, 0));
    let n010: f32 = hashSky3(b + vec3i(0, 1, 0));
    let n110: f32 = hashSky3(b + vec3i(1, 1, 0));
    let n001: f32 = hashSky3(b + vec3i(0, 0, 1));
    let n101: f32 = hashSky3(b + vec3i(1, 0, 1));
    let n011: f32 = hashSky3(b + vec3i(0, 1, 1));
    let n111: f32 = hashSky3(b + vec3i(1, 1, 1));
    let nx00: f32 = mix(n000, n100, f.x);
    let nx10: f32 = mix(n010, n110, f.x);
    let nx01: f32 = mix(n001, n101, f.x);
    let nx11: f32 = mix(n011, n111, f.x);
    return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

fn fbmSky3(q: vec3f) -> f32 {
    var p: vec3f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a * noiseSky3(p);
        p = vec3f(1.63 * p.x - 1.25 * p.z, 1.25 * p.x + 1.63 * p.y, 1.63 * p.z - 1.25 * p.y) + vec3f(7.13, 3.41, 5.29);
        a *= 0.5;
    }
    return v;
}

// Isotropic 3D spherical star shell with zero zenith streaks or cube seams.
fn starLayer3(dir: vec3f, scale: f32, lo: f32, sharp: f32, salt: vec3i) -> vec2f {
    let sp: vec3f = dir * scale;
    let cell: vec3i = vec3i(floor(sp));
    let h: f32 = hashSky3(cell + salt);
    let gate: f32 = smoothstep(0.0, 1.0, (h - lo) / (0.999 - lo));
    if (gate <= 0.0) { return vec2f(0.0, h); }
    let jitter: vec3f = vec3f(
        hashSky3(cell + salt + vec3i(17, 5, 11)),
        hashSky3(cell + salt + vec3i(9, 31, 7)),
        hashSky3(cell + salt + vec3i(23, 13, 29))
    );
    let starPos: vec3f = vec3f(cell) + vec3f(0.30) + 0.40 * jitter;
    let starDir: vec3f = normalize(starPos);
    let d: f32 = length(dir - starDir) * scale;
    return vec2f(gate * exp(-sharp * d * d), h);
}

fn horizon360(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    let dir: vec3f = normalize(ray);
    let v: vec2f = dir.xz;
    let q: vec2f = v / max(0.0001, length(v));
    let h: f32 = max(0.0, dir.y);
    let sDir: vec3f = sun();
    let radius: f32 = length(dir - sDir);

    // Deep midnight indigo-slate space vault
    var color: vec3f = mix(vec3f(0.008, 0.026, 0.056), vec3f(0.002, 0.006, 0.018), smoothstep(0.0, 0.55, h));

    // Great-circle Milky Way galactic band and isotropic 3D nebula dust
    let mwNormal: vec3f = normalize(vec3f(0.65, -0.75, 0.18));
    let mw: f32 = exp(-sq(dot(dir, mwNormal) * 3.8));
    let drift: vec3f = vec3f(0.06 * cos(t), 0.05 * sin(t), 0.04 * sin(t));
    let dust: f32 = fbmSky3(dir * 4.6 + drift);
    let rift: f32 = fbmSky3(dir * 9.8 + vec3f(3.1, -2.4, 1.7) + vec3f(0.04 * sin(t), 0.0, 0.04 * cos(t)));
    color += vec3f(0.055, 0.145, 0.255) * mw * sq(dust) * (0.65 + 0.55 * rift);
    color += vec3f(0.018, 0.052, 0.098) * smoothstep(0.32, 0.78, dust) * (0.45 + 0.55 * mw) * smoothstep(-0.05, 0.35, dir.y);

    // Pinpoint multi-scale 3D starfield above the waterline
    let skyMask: f32 = smoothstep(-0.02, 0.06, dir.y);
    if (skyMask > 0.0) {
        let sA: vec2f = starLayer3(dir, 145.0, 0.962, 46.0, vec3i(0, 0, 0));
        let sB: vec2f = starLayer3(dir, 285.0, 0.980, 42.0, vec3i(37, 19, 53));
        let twinkle: f32 = 0.76 + 0.24 * cos(t * 2.0 + sA.y * 63.0);
        let starTint: vec3f = mix(vec3f(0.76, 0.92, 1.15), vec3f(0.92, 0.96, 1.18), fract(sA.y * 19.7));
        color += starTint * (sA.x * 1.18 + sB.x * 0.60) * twinkle * skyMask;
    }

    // Nocturnal horizon mist glow and lunar sky halo
    let band: f32 = exp(-11.1 * h);
    color += vec3f(0.167, 0.224, 0.32) * band * (0.51 + dust);
    color += vec3f(0.173, 0.217, 0.312) * exp(-7.41 * radius);

    // 360-degree layered indigo island archipelago sampled on the unit circle
    if (dir.y < 0.22 && dir.y > -0.05) {
        let az: f32 = atan2(q.y, q.x);
        let envFar: f32 = 0.76 + 0.26 * cos(az * 2.0 - 1.1) + 0.14 * sin(az * 3.0 + 0.5);
        let isleFar: f32 = (0.158 * fbm(q * 2.8 + vec2f(-6.2, 5.1) + eye.xz * 0.004) + 0.018 * noise2(q * 48.0) - 0.064) * envFar;
        let farMask: f32 = 1.0 - smoothstep(0.0, 0.004, dir.y - isleFar);
        color = mix(color, vec3f(0.046, 0.068, 0.108) * (0.45 + 0.65 * dust), farMask * 0.72);

        let envNear: f32 = 0.72 + 0.34 * sin(az * 2.0 + 0.9) + 0.22 * cos(az * 3.0 - 0.6);
        let ridgeBroad: f32 = fbm(q * 3.4 + vec2f(1.7, -2.3) + eye.xz * 0.006);
        let ridgeMid: f32 = fbm(q * 9.5 + vec2f(-4.1, 3.8) + eye.xz * 0.012);
        let ridgeFine: f32 = noise2(q * 64.0 + vec2f(7.3, -5.9));
        let isle: f32 = (0.145 * ridgeBroad + 0.038 * ridgeMid + 0.010 * ridgeFine - 0.062) * envNear;
        let nearMask: f32 = 1.0 - smoothstep(0.0, 0.003, dir.y - isle);
        let crestRim: f32 = 1.0 - smoothstep(0.0, 0.014, max(0.0, isle - dir.y));
        let isleCol: vec3f = vec3f(0.026, 0.038, 0.057) * (0.41 + dust) + vec3f(0.030, 0.048, 0.078) * exp(-3.8 * radius) * crestRim;
        color = mix(color, isleCol, nearMask);
    }

    // Nocturnal ocean horizon falloff below the waterline
    if (dir.y < 0.01) {
        let down: f32 = max(0.0, -dir.y);
        let seaUV: vec2f = v / (0.16 + down);
        let seaWave: f32 = noise2(seaUV * 2.2 + vec2f(0.15 * cos(t), 0.12 * sin(t)));
        let moonTrack: f32 = pow(max(0.0001, dot(q, normalize(sDir.xz))), 14.0) * (0.45 + 0.55 * seaWave) * exp(-10.0 * down);
        var seaBase: vec3f = mix(vec3f(0.068, 0.088, 0.142) * (0.30 + 0.75 * dust), vec3f(0.006, 0.020, 0.036) * (0.80 + 0.40 * seaWave), smoothstep(0.0, 0.22, down));
        seaBase += vec3f(0.11, 0.16, 0.24) * moonTrack;
        color = mix(seaBase, color, smoothstep(-0.022, 0.004, dir.y));
    }
    return color;
}

fn horizon(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    let viewW: f32 = sat(radioView());
    if (viewW <= 0.0) { return origHorizon(eye, ray, t); }
    if (viewW >= 1.0) { return horizon360(eye, ray, t); }
    return mix(origHorizon(eye, ray, t), horizon360(eye, ray, t), viewW);
}

fn floorNormal(p: vec2f, layer: i32) -> vec3f {
    var d: vec2f = vec2f(0.039,0.0);
    return normalize(vec3f(floorAt(p-d)[layer]-floorAt(p+d)[layer],0.078,
                          floorAt(p-d.yx)[layer]-floorAt(p+d.yx)[layer]));
}

fn ground(p: vec3f, ray: vec3f, t: f32, sunlit: f32) -> vec3f {
    var norm: vec3f = floorNormal(p.xz,0);
    var motion: f32 = radioView();
    var rangeT: f32 = p.z;
    var filtered: f32 = 0.0;
    if (motion>0.0) {
        var depth: f32 = length(p-camera());
        rangeT = mix(rangeT,depth,motion);
        var footprint: f32 = rigFov()*depth/(min(uniforms.resolution.x,uniforms.resolution.y)*max(0.19,abs(dot(ray,norm))));
        filtered = motion*smoothstep(0.009,0.05,footprint);
    }
    var q: vec2f = p.xz+vec2f(-0.581,-0.431)*p.y;
    var fine: f32 = 0.63*fbm(q*12.7)+0.37*noise2(p.yz*17.9);
    var cliff: f32 = noise2(p.yz*vec2f(36.11,5.79)+vec2f(4.9*fine));
    var micro: f32 = noise2(q*58.0);
    micro = mix(micro,0.5,filtered);
    cliff = mix(cliff,0.47+0.39*(fine-0.5),0.71*filtered);
    var gold: f32 = smoothstep(0.38,0.69,fine+0.31*(noise2(q*2.9)-0.5));
    var n: vec3f = normalize(norm+vec3f((micro-0.5)*0.73,(cliff-0.5)*0.671,(fine-0.5)*0.83));
    var grain: f32 = noise2(p.yz*68.0+p.xz*37.0);
    grain = mix(grain,0.5,0.87*filtered);
    n = normalize(n+vec3f(0.13,-0.38,0.37)*(grain-0.5));
    var reflected: vec3f = reflect(ray,n);
    var light: f32 = sat(dot(n,sun()))*sunlit;
    var wet: f32 = sat(dot(reflected,sun()));
    var gloss: f32 = (0.029+0.137*fine)*(pow(wet,18.0)+5.71*pow(wet,149.0));
    var basalt: vec3f = mix(vec3f(0.004,0.009,0.017),vec3f(0.027,0.041,0.054),gold);
    var col: vec3f = basalt*(0.11+0.61*light+0.57*cliff);
    col += vec3f(0.147,0.107,0.036)*smoothstep(0.49,0.78,grain)*sq(gold)*cliff;
    var back: f32 = sat(dot(reflected,normalize(vec3f(-0.69,0.781,0.37))));
    col += vec3f(0.47,0.64,1.0)*(gloss*sunlit+pow(back,37.0)*0.26+1.37*pow(cliff,13.0));
    var bounce: f32 = exp(-max(0.0,p.y-0.065)*6.8);
    col += vec3f(0.019,0.117,0.134)*bounce*(0.21+fine)*sq(noise2(q*3.0+vec2f(sin(t))));
    // Rock pools collect green films and pearled air along the tide line.
    var tuft: f32 = smoothstep(0.37,0.67,0.54*gold+0.29*cliff+0.31*fine);
    var weeds: f32 = 0.39*tuft*exp(-3.163*abs(p.y-0.119))*smoothstep(-0.33,0.79,norm.y)*(0.37+0.89*grain);
    col += vec3f(0.129,0.163,0.051)*weeds*(0.231+0.857*sunlit);
    var pool: vec2f = vec2f(9.0*(p.x-p.y),8.31*p.z+4.71*p.y);
    var cell: vec2f = floor(pool);
    var local: vec2f = fract(pool)-vec2f(0.5);
    var seed: f32 = hashCell(vec2i(cell));
    local += 0.317*(vec2f(seed,hashCell(vec2i(cell+vec2f(7.0))))-vec2f(0.5));
    var diameter: f32 = 0.031+0.107*sq(seed);
    var lens: f32 = (length(local)-diameter)*61.0;
    var cap: vec2f = local/diameter;
    var hot: vec2f = cap-vec2f(-0.36,0.47);
    var dome: f32 = 1.0-smoothstep(0.55,1.0,dot(cap,cap));
    var dew: f32 = smoothstep(0.33,0.83,norm.y)*(0.069*exp(-lens*lens)+dome*(0.073+1.27*exp(-17.0*dot(hot,hot))));
    col += vec3f(0.671,0.851,0.947)*dew*smoothstep(0.71,0.943,seed)*(0.271+0.711*weeds)*(1.0-smoothstep(2.91,7.71,rangeT));
    if (motion>0.0) {
        var water: f32 = floorAt(p.xz).y;
        var wash: f32 = exp(-9.17*abs(p.y-water));
        var gleam: f32 = pow(1.0-sat(-dot(norm,ray)),3.0);
        col += motion*wash*(0.19+0.81*fine)*vec3f(0.059,0.191,0.217)*(0.111+gleam+0.43*cliff);
    }
    return col;
}

fn objectLight(p: vec3f, ray: vec3f, hit: vec3f, t: f32, sunlit: f32) -> vec3f {
    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var rel: vec3f = p-origin.xyz;
    if (origin.w>1.5) {
        var grad: vec3f = vec3f(dot(rel,u.xyz)/sq(u.w),dot(rel,v.xyz)/sq(v.w),dot(rel,w.xyz)/sq(w.w));
        var height: f32 = dot(rel,v.xyz)/v.w;
        var radius: f32 = 1.037-0.947*height;
        var cone: f32 = smoothstep(-0.019,0.017,1.0-height*height-radius*radius);
        grad.y = mix(grad.y,0.947*radius/v.w,cone);
        var n: vec3f = normalize(grad.x*u.xyz+grad.y*v.xyz+grad.z*w.xyz);
        if (radioView()>0.0 && dot(n,ray)>0.0) { n = -n; }
        var rim: f32 = pow(1.0-sat(-dot(n,ray)),2.3);
        var caustic: f32 = pow(sat(dot(reflect(ray,n),sun())),13.0);
        var wave: f32 = pow(0.5+0.5*sin(12.0*dot(rel,v.xyz)/v.w-3.0*t),6.0);
        var tip: f32 = smoothstep(0.039,0.971,height);
        var fiber: f32 = pow(sat(dot(n,normalize(vec3f(-0.691,0.591,-0.71)))),11.0);
        var glass: vec3f = mix(vec3f(0.027,0.167,0.199),vec3f(0.197,0.493,0.571),tip);
        glass *= 0.157+0.917*rim+0.417*wave+0.271*sunlit;
        var soft: f32 = 1.0-0.641*smoothstep(7.1,31.7,mix(p.z,hit.x,radioView()));
        var edgeLight: vec3f = vec3f(1.11,1.91,2.71)*caustic+vec3f(0.81,1.073,1.37)*(fiber+0.227*sq(tip));
        return soft*(glass+edgeLight);
    }
    var n: vec3f = normalize(rel);
    var spin: f32 = spinOf(f32(i/32),abs(hit.z));
    var strut: vec4f = skeleton(n,spin);
    var east: vec3f = normalize(vec3f(-n.z,0.000001,n.x));
    var north: vec3f = cross(n,east);
    var a: vec4f = skeleton(normalize(n+0.008*east),spin);
    var b: vec4f = skeleton(normalize(n+0.008*north),spin);
    var bent: vec3f = normalize(n+63.0*((a.x-strut.x)*east+(b.x-strut.x)*north));
    var rim: f32 = pow(1.0-sat(abs(dot(ray,n))),2.7);
    var depth: f32 = 0.291+0.61*abs(hit.z);
    if (hit.z>0.0) { depth *= 0.472; }
    var light: f32 = sat(0.39+0.63*dot(bent,normalize(vec3f(-0.27,0.67,-0.71))));
    var spec: f32 = pow(sat(dot(reflect(ray,bent),sun())),13.0);
    var line: f32 = sat(0.77+0.63*strut.z-0.37*strut.y);
    var underside: f32 = smoothstep(-0.13,0.87,-n.y);
    var glint: f32 = smoothstep(0.68,0.99,strut.z);
    var milk: vec3f = vec3f(0.791,0.741,0.661)*(0.171+0.619*light)*line;
    milk += vec3f(0.117,0.157,0.197)*glint*light;
    var silica: vec3f = mix(milk,vec3f(0.049,0.87,1.09)*(0.379+0.87*light),underside);
    silica += vec3f(0.113,0.39,0.571)*rim*(0.431+sunlit);
    silica += vec3f(1.19,1.51,1.94)*spec;
    var filigree: f32 = 1.0-smoothstep(0.001,0.009,abs(strut.x+0.0061));
    silica *= 0.71+0.57*filigree;
    silica += vec3f(0.431,0.791,0.871)*glint*(0.61+0.39*sunlit);
    return silica*depth;
}

fn shoalMist(eye: vec3f,ray: vec3f,bg: vec3f,depth: f32,t: f32) -> vec3f {
    var speed: f32 = -ray.x-0.053*ray.z;
    if (speed<0.081) { return bg; }
    var color: vec3f = bg;
    for (var i: i32 = 0; i<6; i++) {
        var k: f32 = f32(i);
        var x: f32 = 7.73-0.527*k;
        var d: f32 = (x+eye.x+0.053*eye.z)/speed;
        if (d>=depth || d<0.37) { continue; }
        var p: vec3f = eye+d*ray;
        var phase: f32 = 3.0*t+0.63*p.z-0.41*k;
        var lobe: f32 = exp(-sq((p.z-6.13-0.53*sin(2.0*t))*0.51));
        lobe += 0.73*exp(-sq((p.z-11.87-0.67*cos(t))*0.61));
        lobe += 0.61*exp(-sq((p.z-19.27-0.81*sin(t))*0.47));
        var crest: f32 = 1.72+0.39*uniforms.swell+0.39*sin(phase)+lobe*(2.61+0.57*cos(phase))-0.091*sq(k-2.17);
        var h: f32 = p.y-crest;
        if (h>2.57 || h< -4.17) { continue; }
        var q: vec2f = vec2f(p.z+0.71*cos(t)+0.57*k,h+4.87*k);
        var foam: f32 = fbm(q*vec2f(1.19,1.09)+vec2f(0.217*sin(phase),0.47*cos(phase)));
        var edge: f32 = h+1.81-3.81*foam;
        var filaments: f32 = noise2(q*vec2f(12.39,8.21)+vec2f(6.31*foam));
        var groundFog: f32 = 1.0-smoothstep(-1.41,1.37,edge);
        var mass: f32 = 1.0-smoothstep(-0.42,0.17,edge+1.23*(filaments-0.51));
        var cell: vec2f = q*vec2f(7.73,8.31)+vec2f(filaments,foam);
        var bead: f32 = smoothstep(0.63,0.97,hashCell(vec2i(floor(cell))))*exp(-21.0*dot(fract(cell)-vec2f(0.5),fract(cell)-vec2f(0.5)));
        var spray: f32 = bead*sat(1.49-edge)*(1.0-mass);
        var opacity: f32 = sat((0.126*groundFog+0.36*mass)*smoothstep(-4.17,-1.87,h)+spray);
        var intensity: f32 = (0.38+0.79*foam)*sq(0.31+filaments)+0.21*groundFog+3.47*spray;
        var surf: vec3f = vec3f(0.43,0.59,0.87)*intensity;
        var fade: f32 = 1.0-smoothstep(14.9,31.7,p.z);
        color = mix(color,surf,opacity*fade*sat(0.49+uniforms.veil));
    }
    return color;
}
// Intersect the occupied strip before sampling. This also clips rays
// that enter the bank through a side, the crest, or the waterline.
fn surfRange(eye: vec3f,ray: vec3f,low: vec3f,high: vec3f,limit: f32) -> vec2f {
    var inv: vec3f = inverseRay(ray);
    var a: vec3f = (low-eye)*inv;
    var b: vec3f = (high-eye)*inv;
    var nearSide: vec3f = min(a,b);
    var farSide: vec3f = max(a,b);
    return vec2f(max(0.0,max(nearSide.x,max(nearSide.y,nearSide.z))),
                min(limit,min(farSide.x,min(farSide.y,farSide.z))));
}

fn breaker(eye: vec3f,ray: vec3f,bg: vec3f,depth: f32,t: f32) -> vec3f {
    var motion: f32 = radioView();
    var base: vec3f = bg;
    if (motion < 1.0) { base = shoalMist(eye,ray,bg,depth,t); }
    if (motion <= 0.0) { return base; }
    // Integrate spray through the curved shoal. Sampling optical depth
    // keeps a grazing ray continuous along the bank and through the fold.
    var span: vec2f = surfRange(eye,ray,vec3f(-9.91,-0.29,-35.32),vec3f(-4.47,8.31,31.71),depth);
    if (span.y<=span.x) { return mix(base,bg,motion); }
    var stride: f32 = (span.y-span.x)/18.0;
    var color: vec3f = bg;
    for (var i: i32 = 0; i<18; i++) {
        var d: f32 = span.y-(f32(i)+0.5)*stride;
        var p: vec3f = eye+ray*d;
        var along: f32 = sqrt(sq(p.z+1.806)+0.091)-1.806;
        var k: f32 = (7.73+p.x+0.053*along)/0.527;
        if (k < -0.81 || k > 5.81) { continue; }
        var phase: f32 = 3.0*t+0.63*p.z-0.41*k;
        var lobe: f32 = exp(-sq((along-6.13-0.53*sin(2.0*t))*0.51));
        lobe += 0.73*exp(-sq((along-11.87-0.67*cos(t))*0.61));
        lobe += 0.61*exp(-sq((along-19.27-0.81*sin(t))*0.47));
        var crest: f32 = 1.72+0.39*uniforms.swell+0.39*sin(phase)+lobe*(2.61+0.57*cos(phase))-0.091*sq(k-2.17);
        var h: f32 = p.y-crest;
        if (h>2.57 || h< -4.17) { continue; }
        var q: vec2f = vec2f(p.z+0.71*cos(t)+0.57*k,h+0.81*k);
        var foam: f32 = fbm(q*vec2f(1.19,1.09)+vec2f(0.217*sin(phase),0.47*cos(phase)));
        var edge: f32 = h+1.81-3.81*foam;
        var filaments: f32 = noise2(q*vec2f(12.39,8.21)+vec2f(6.31*foam));
        var groundFog: f32 = 1.0-smoothstep(-1.41,1.37,edge);
        var mass: f32 = 1.0-smoothstep(-0.42,0.17,edge+1.23*(filaments-0.51));
        var cell: vec2f = q*vec2f(7.73,8.31)+vec2f(filaments,foam);
        var bead: f32 = smoothstep(0.63,0.97,hashCell(vec2i(floor(cell))))*exp(-21.0*dot(fract(cell)-vec2f(0.5),fract(cell)-vec2f(0.5)));
        var spray: f32 = bead*sat(1.49-edge)*(1.0-mass);
        var opacity: f32 = sat((0.126*groundFog+0.36*mass)*smoothstep(-4.17,-1.87,h)+spray);
        var intensity: f32 = (0.38+0.79*foam)*sq(0.31+filaments)+0.21*groundFog+3.47*spray;
        var surf: vec3f = vec3f(0.43,0.59,0.87)*intensity;
        var taper: f32 = smoothstep(-0.81,0.83,k)*(1.0-smoothstep(4.27,5.81,k));
        taper *= smoothstep(-0.29,0.13,p.y)*(1.0-smoothstep(2.01,2.57,h));
        taper *= 1.0-smoothstep(14.9,31.7,along);
        var density: f32 = opacity*taper*sat(0.49+uniforms.veil);
        color = mix(color,surf,1.0-exp(-2.24*density*stride));
    }
    return mix(base,color,motion);
}
// Use the same tile grid as the shore, with swept tentacles anchored
// at the interpolated rock surface. Arc tangents bend with the swell.
fn anemones(eye: vec3f,ray: vec3f,bg: vec4f,t: f32) -> vec4f {
    var motion: f32 = radioView();
    var roaming: bool = motion > 0.0;
    if (!roaming && (ray.y>0.83 || ray.x>0.031 || ray.z<0.03)) { return bg; }
    var span: vec2f = vec2f(0.0,13.0);
    if (roaming) {
        span = surfRange(eye,ray,vec3f(-6.31,-0.01,-14.53),vec3f(-0.49,1.92,10.87),bg.a);
        if (span.y<=span.x) { return bg; }
    }
    var off: vec2f = (eye.xz/0.084+vec2f(319.5,85.5))*0.125;
    var vel: vec2f = ray.xz/0.672;
    var dir: vec2f = step(vec2f(0.0),vel);
    var inv: vec2f = (2.0*dir-vec2f(1.0))/max(abs(vel),vec2f(0.0000001));
    var d: f32 = bg.a;
    var c: vec3f = bg.rgb;
    var a: f32 = span.x;
    for (var i: i32 = 0; i<54; i++) {
        if (a>min(d,span.y) || (!roaming && i>=31)) { break; }
        var cell: vec2f = floor(off+vel*(a+0.000026));
        var edge: vec2f = (cell+dir-off)*inv;
        var b: f32 = min(edge.x,edge.y);
        // Outside the baked bank, agree with the folded bed exactly at
        // the root. Keep local cells distinct on the two sides of the bay.
        var bounds: vec4f = vec4f(0.0);
        if (roaming && cell.y < 10.0) {
            var seed: vec2f = vec2f(hashCell(vec2i(cell)),hashCell(vec2i(cell+vec2f(57.0))));
            var bed: vec2f = (cell*8.0+vec2f(3.27)+1.46*seed-vec2f(319.5,85.5))*0.084;
            if (bed.x< -0.83 && bed.x> -5.91 && bed.y< -4.59 && bed.y> -14.13) {
                var height: f32 = floorAt(bed).x;
                if (height>0.057 && height<1.47) {
                    bounds = vec4f(0.0,0.0,height,0.15+0.259*seed.x);
                }
            }
        } else {
            bounds = textureLoad(peakTex,vec2i(cell),0);
        }
        var bottom: f32 = eye.y+min(a*ray.y,b*ray.y);
        var top: f32 = eye.y+max(a*ray.y,b*ray.y);
        a = max(a+0.00001,b);
        if (bounds.w==0.0 || bottom>bounds.z+bounds.w || top<bounds.z-0.04) { continue; }
        var shift: vec2f = vec2f(hashCell(vec2i(cell)),hashCell(vec2i(cell+vec2f(57.0))));
        var root: vec2f = (cell-off)*0.672+0.084*(vec2f(3.27)+1.46*shift);
        var center: vec3f = vec3f(root.x,bounds.z-eye.y-0.019,root.y);
        if (roaming) {
            var mid: vec3f = center+vec3f(0.0,0.5*bounds.w,0.0);
            var dist: vec3f = mid-ray*clamp(dot(mid,ray),0.0,d);
            if (dot(dist,dist)>sq(0.28)+sq(0.5*bounds.w+0.022)) { continue; }
        }
        var tide: f32 = 0.041*sin(2.0*t+shift.y*6.28);
        var base: vec3f = mix(vec3f(0.031,0.591,0.631),vec3f(0.613,0.213,0.437),shift.y);
        for (var j: i32 = 0; j<27; j++) {
            var idx: f32 = f32(j);
            var k: f32 = hashCell(vec2i(cell+vec2f(idx,31.0)));
            var angle: f32 = 2.39996*idx+shift.x;
            var axis: vec2f = vec2f(cos(angle),sin(angle));
            var bend: f32 = 0.071+0.113*k;
            var len: f32 = bounds.w*(1.0-0.47*k);
            var start: vec3f = center+vec3f(axis.x,0.0,axis.y)*0.039;
            for (var l: i32 = 1; l<=4; l++) {
                var f: f32 = f32(l)*0.25;
                var arm: vec2f = axis*(0.039+bend*f*f)+vec2f(tide*f,0.017*sin(angle+t)*f);
                var tip: vec3f = center+vec3f(arm.x,len*(1.0-sq(1.0-f))-0.031*sq(f*f)*k,arm.y);
                var v: vec3f = tip-start;
                var lateral: vec3f = v-ray*dot(v,ray);
                var u: f32 = sat(-dot(start,lateral)/max(0.0000001,dot(lateral,lateral)));
                var pt: vec3f = start+u*v;
                var depth: f32 = dot(ray,pt);
                var s: f32 = f+0.25*(u-1.0);
                var r: f32 = 0.0031+0.0183*sq(1.0-s)+0.0027*exp(-sq((s-0.94)*31.7));
                var delta: vec3f = ray*depth-pt;
                var disk: f32 = r*r-dot(delta,delta);
                start = tip;
                if (disk<0.0) { continue; }
                var cover: f32 = sqrt(disk);
                depth -= cover;
                if (depth<0.0 || depth>=d) { continue; }
                d = depth;
                var n: vec3f = (delta-cover*ray)/r;
                var rim: f32 = sq(1.0-cover/r);
                var glint: f32 = pow(sat(dot(reflect(ray,n),sun())),17.0);
                var stem: vec3f = mix(base,vec3f(0.61,0.72,0.94),s*s);
                var occlusion: f32 = 0.19+0.81*smoothstep(0.0,0.43,s);
                var lit: f32 = sat(dot(n,normalize(vec3f(-0.437,0.761,0.597))));
                var stripe: f32 = pow(0.5+0.5*cos(41.9*s+3.14*k-2.0*t),6.0);
                stem = mix(stem,vec3f(0.79,0.371,0.691),0.21+0.53*k);
                stem *= (0.29+1.37*lit)*(0.69+0.57*stripe);
                stem += vec3f(0.571,0.749,0.817)*sq(n.y)*rim;
                stem += vec3f(1.731,0.769,1.393)*exp(-sq(27.0*(s-0.94)))*(0.31+0.69*k);
                c = occlusion*stem*(0.119+0.431*s+0.51*rim+0.193*k)+vec3f(0.79,0.93,1.29)*glint*occlusion;
                c += vec3f(0.011,0.193,0.191)*sq(1.0-s)*occlusion;
            }
        }
    }
    if (motion>0.0 && motion<1.0 && (ray.y>0.83 || ray.x>0.031 || ray.z<0.03 || d>13.0)) {
        c = mix(bg.rgb,c,motion);
    }
    return vec4f(c,d);
}
fn tide(p: vec3f,ray: vec3f,t: f32,uv: vec2f,depth: f32) -> vec3f {
    var flow: vec2f = vec2f(sin(3.0*t),cos(3.0*t));
    var fine: f32 = noise2(p.xz*vec2f(8.0,19.1)+flow);
    var motion: f32 = radioView();
    var ripple: f32 = 0.081;
    if (motion>0.0) { ripple = mix(ripple,0.043,motion); }
    var n: vec3f = normalize(floorNormal(p.xz,1)+vec3f(0.028*(noise2(p.xz*4.13+flow)-0.5),0.0,(fine-0.5)*ripple));
    var bounce: vec3f = reflect(ray,n);
    bounce.y = max(0.002,bounce.y);
    bounce = normalize(bounce);
    var grid: vec2i = vec2i(textureDimensions(mirrorTex,0));
    var pixel: vec2f = uv*vec2f(grid)-vec2f(0.5);
    var start: vec2i = vec2i(floor(pixel+vec2f(0.5)))-vec2i(1);
    var sum: vec4f = vec4f(0.0);
    for (var j: i32 = 0; j<9; j++) {
        var sampleAt: vec2i = clamp(start+vec2i(j%3,j/3),vec2i(0),grid-vec2i(1));
        var reflected: vec4f = textureLoad(mirrorTex,sampleAt,0);
        var dist: vec2f = pixel-vec2f(sampleAt);
        var dz: f32 = (reflected.a-depth)/(0.061+0.107*depth);
        var weight: f32 = max(0.0,1.0-0.581*dot(dist,dist))/(1.0+dz*dz);
        sum += vec4f(reflected.rgb,1.0)*weight*step(0.0001,reflected.a);
    }
    var reflection: vec3f = sum.rgb/max(0.0001,sum.a);
    if (sum.a<0.071) {
        var fallback: vec3f = vec3f(0.093,0.141,0.209);
        if (motion>0.0) {
            var sky: vec3f = horizon(p,bounce,t);
            fallback = mix(fallback,sky/(vec3f(1.0)+0.89*sky),motion);
        }
        reflection = mix(fallback,reflection,sum.a/0.071);
    }
    var mu: f32 = sat(-dot(n,ray));
    var bend: vec3f = 0.75*ray+n*(0.75*mu-sqrt(0.4375+0.5625*mu*mu));
    var deep: f32 = min(1.09,terrain(p,bend,1.09,0));
    var shore: vec3f = p+bend*deep;
    var q: vec2f = shore.xz;
    var light: f32 = transmission(p);
    var sand: f32 = fbm(q*7.9);
    var algae: f32 = smoothstep(0.43,0.681,fbm(q*1.83+vec2f(0.31*sand)));
    var line: f32 = abs(noise2(q*4.3+flow*0.37)-0.5+0.19*(fine-0.5));
    var caustic: f32 = 0.18+0.37*sand+exp(-27.0*line);
    var body: vec3f = vec3f(0.018,0.054,0.038)*caustic*light;
    body += vec3f(0.0061,0.659,0.741)*sq(algae)*caustic*(0.247+1.49*fine);
    body += vec3f(0.21,0.194,0.081)*sq(sand)*exp(-7.0*deep);
    var bloom: f32 = exp(-sq(length(p.xz-textureLoad(poseTex,vec2i(0,0),0).xz)*0.691));
    body += vec3f(0.003,0.69,0.73)*bloom*sq(sand)*(1.0+caustic);
    var rim: f32 = exp(-62.0*abs(p.y-floorAt(p.xz).x));
    var color: vec3f = mix(body,reflection,0.25+0.591*pow(1.0-mu,3.0));
    color += vec3f(0.68,0.84,1.17)*(0.23*rim*fine+exp(-length(bounce-sun())*29.0)*light);
    return color;
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var hit: vec3f = trace(eye,ray,180.0,0.0);
    var landT: f32 = terrain(eye,ray,hit.x,0);
    var waterT: f32 = terrain(eye,ray,min(hit.x,landT),1);
    var depth: f32 = min(min(hit.x,landT),waterT);
    var p: vec3f = eye+ray*depth;
    var color: vec3f = vec3f(0.0);
    if (waterT<min(hit.x,landT)) {
        color = tide(p,ray,t,uv,depth);
    } else if (landT<hit.x) {
        color = ground(p,ray,t,transmission(p));
    } else if (hit.y>=0.0) {
        color = objectLight(p,ray,hit,t,transmission(p));
    } else {
        color = horizon(eye,ray,t);
    }
    var tuft: vec4f = anemones(eye,ray,vec4f(color,depth),t);
    depth = tuft.a;
    color = tuft.rgb;
    if (hit.y>=0.0 && depth==hit.x && hit.y>=64.0) {
        var core: vec4f = textureLoad(poseTex,vec2i(0,(i32(hit.y)/32)*32),0);
        var falloff: f32 = exp(-sq(length((core.xyz-eye)-ray*dot(core.xyz-eye,ray))*1.47));
        color += vec3f(0.081,0.321,0.471)*falloff;
    }
    var haze: f32 = uniforms.veil*(1.0-exp(-0.015*min(41.0,depth)));
    color = mix(color,vec3f(0.067,0.109,0.171)*exp(-4.1*max(0.0,ray.y)),haze);
    if (depth>66.0 && depth<180.0 && radioView()>0.0) {
        var farSea: vec3f = mix(horizon(eye,ray,t),vec3f(0.067,0.109,0.171),haze);
        color = mix(color,farSea,radioView()*smoothstep(66.0,144.0,depth));
    }
    color = breaker(eye,ray,color,depth,t);
    return vec4f(color,depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
