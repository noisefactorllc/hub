// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    spread: f32,
    wind: f32,
    veil: f32,
    resin: f32,
    sunset: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;
@group(0) @binding(2) var forksTex: texture_2d<f32>;
@group(0) @binding(3) var tilesTex: texture_2d<f32>;
@group(0) @binding(4) var peaksTex: texture_2d<f32>;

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

fn rigDivide(d: f32) -> f32 {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

fn rigFrame(p: vec3f) -> vec3f {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3f(1.0,1.0,-1.0);
}

fn groveSite(tree: f32) -> vec3f {
    if (tree==0.0) { return vec3f(-2.86,7.53,1.0); }
    if (tree==1.0) { return vec3f(2.76,15.51,0.77); }
    if (tree==2.0) { return vec3f(-5.16,18.2,0.73); }
    if (tree<9.0) {
        var rnd: f32 = hashCell(vec2i(vec2f(tree,55.0)));
        return vec3f(-12.7+2.74*(tree-3.0)+0.53*rnd,12.61+1.91*(tree-3.0)+1.9*rnd,0.31+0.28*rnd);
    }
    if (tree==9.0) { return vec3f(-9.71,0.93,0.86); }
    if (tree==10.0) { return vec3f(-4.62,-7.81,0.80); }
    if (tree==11.0) { return vec3f(1.03,-10.38,0.71); }
    if (tree==12.0) { return vec3f(-13.92,7.09,0.47); }
    if (tree==13.0) { return vec3f(-13.45,-4.85,0.55); }
    if (tree==14.0) { return vec3f(-10.5,-11.82,0.42); }
    if (tree==15.0) { return vec3f(-7.29,-12.28,0.42); }
    if (tree==16.0) { return vec3f(-13.69,-0.71,0.37); }
    return vec3f(1.6,-4.32,0.46);
}

fn authoredEye() -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    return vec3f(0.11+1.28*(uniforms.travel-0.5),1.81+0.71*(uniforms.altitude-0.5)+0.057*sin(3.0*t),-0.33+1.72*(uniforms.approach-0.5)+0.27*sin(2.0*t));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var pos: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),7.0);
    // Keep a low travelling lens clear of the high bedding plane.
    var floorY: f32 = 1.13-0.057*pos.x;
    // Raise a crossing over the umbrella of branches. Read the same
    // sites used for the wood, including the smaller hillside trees.
    if (pos.x<8.0 && pos.x> -21.0 && pos.z<30.0 && pos.z> -19.0) {
        for (var i: i32 = 0; i<18; i++) {
            var site: vec3f = groveSite(f32(i));
            var r: f32 = length(pos.xz-site.xy)/site.z;
            var crown: f32 = 1.0-smoothstep(4.66,6.37,r);
            var canopy: f32 = 0.47-0.057*site.x+site.z*4.99;
            floorY = max(floorY,mix(1.13-0.057*pos.x,canopy,crown));
        }
    }
    var above: f32 = pos.y-floorY;
    if (above<0.23) { pos.y = floorY+0.23*exp((above-0.23)/0.23); }
    return pos;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.32);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y,0.896),-0.047+0.03*(uniforms.altitude-0.5));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.117*(uniforms.travel-0.5)+0.034);
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn terrainUV(p: vec2f) -> vec2f {
    var warped: vec2f = p;
    warped.x -= (1.37/2.37)*min(p.x+10.01,0.0);
    warped.y -= (2.41/3.41)*max(p.y-17.99,0.0);
    if (rigChanged()) {
        warped.x -= (2.41/3.41)*max(p.x-8.806,0.0);
        warped.y -= (2.41/3.41)*min(p.y+3.346,0.0);
        return clamp(warped/0.028+vec2f(698.5,123.5),vec2f(0.0,-320.0),vec2f(1278.99,1022.99));
    }
    return clamp(warped/0.028+vec2f(698.5,123.5),vec2f(0.0),vec2f(1022.99));
}
fn heightUV(texel: vec2f) -> f32 {
    var f: vec2f = fract(texel);
    var samples: vec4f = textureLoad(landTex,vec2i(floor(texel))+vec2i(0,320),0);
    return mix(mix(samples.x,samples.y,f.x),mix(samples.z,samples.w,f.x),f.y);
}
fn heightAt(p: vec2f) -> f32 { return heightUV(terrainUV(p)); }
fn ridge(eye: vec3f, rd: vec3f) -> f32 {
    // Upper plane of the limestone including the two displaced joints.
    var approachRate: f32 = -rd.y-0.057*rd.x;
    if (approachRate <= 0.0001) { return 133.0; }
    var d: f32 = max(0.11,(eye.y+0.057*eye.x-1.03)/approachRate);
    // A camera outside the plateau can look back toward it.
    // Start on its near edge instead of tracing through empty space.
    var exitT: f32 = 133.0;
    if (rigChanged()) {
        var inv: vec2f = (2.0*step(vec2f(0.0),rd.xz)-vec2f(1.0))/max(abs(rd.xz),vec2f(0.0000001));
        var a0: vec2f = (vec2f(-28.0,-32.0)-eye.xz)*inv;
        var a1: vec2f = (vec2f(33.7,39.0)-eye.xz)*inv;
        var lo: vec2f = min(a0,a1);
        var hi: vec2f = max(a0,a1);
        d = max(d,max(lo.x,lo.y));
        exitT = min(exitT,min(hi.x,hi.y));
        if (d>=exitT) { return 133.0; }
    }
    var dx: f32 = 1.0/max(abs(rd.x),0.000001);
    var dz: f32 = 1.0/max(abs(rd.z),0.000001);
    var nearEdge: f32 = step(0.0,rd.x);
    var invXZ: f32 = 1.0/max(0.16,max(abs(rd.x),abs(rd.z)));
    var slope: f32 = min(0.0,rd.y)*invXZ;
    for (var i: i32 = 0; i < 384; i++) {
        var p: vec3f = eye+rd*d;
        if (rigChanged()) {
            if (d>=exitT || p.y< -8.5) { break; }
        } else if (p.z > 39.0 || p.x > 8.81 || p.x < -28.0) { break; }
        var texel: vec2f = terrainUV(p.xz);
        var cap: vec4f = textureLoad(peaksTex,vec2i(floor(texel*0.125))+vec2i(0,40),0);
        var advance: f32 = 0.0;
        if (p.y+0.896*slope > cap.w) { advance = 0.896; }
        else if (p.y+0.448*slope > cap.z) { advance = 0.448; }
        else if (p.y+0.224*slope > cap.y) { advance = 0.224; }
        if (advance > 0.0) {
            d += advance*invXZ;
            continue;
        }
        // Where the envelope meets the ray, traverse one bilinear cell
        // at a time. The height gap is quadratic, even for a grazing hit.
        var mulX: f32 = 1.0+1.37*step(p.x,-10.01);
        var mulZ: f32 = 1.0+2.41*step(17.99,p.z);
        if (rigChanged()) {
            mulX += 2.41*step(8.806,p.x);
            mulZ += 2.41*step(p.z,-3.346);
        }
        var edgeF: vec2f = fract(texel*0.125);
        var skip: f32 = 0.224*min(abs(nearEdge-edgeF.x)*dx*mulX,abs(step(0.0,rd.z)-edgeF.y)*dz*mulZ);
        if (p.y+skip*min(0.0,rd.y) > cap.x) {
            d += skip+0.000008;
            continue;
        }
        var a: vec2f = fract(texel);
        var span: f32 = 0.028*min(abs(nearEdge-a.x)*dx*mulX,abs(step(0.0,rd.z)-a.y)*dz*mulZ);
        var v: vec2f = vec2f(rd.x/mulX,rd.z/mulZ)/0.028;
        var h: vec4f = textureLoad(landTex,vec2i(floor(texel))+vec2i(0,320),0);
        var twist: f32 = h.w-h.z-h.y+h.x;
        var delta: vec2f = vec2f(h.y-h.x,h.z-h.x);
        var c: f32 = p.y-h.x-dot(a,delta)-twist*a.x*a.y;
        if (c <= 0.0) { return d; }
        var b: f32 = rd.y-dot(v,delta)-twist*(v.x*a.y+v.y*a.x);
        var discr: f32 = b*b+4.0*twist*v.x*v.y*c;
        if (discr >= 0.0) {
            var denom: f32 = sqrt(discr)-b;
            if (denom*span >= 2.0*c) { return d+2.0*c/max(0.0000001,denom); }
        }
        d += span+0.000008;
    }
    return 133.0;
}

fn trailOff(p: vec2f) -> f32 {
    var s: f32 = p.y;
    return p.x-0.42-0.064*s-0.87*sin(0.73*s-1.5)-0.24*sin(1.28*s+0.67)+0.079*noise2(p*1.57);
}

fn basin(p: vec2f, trail: f32) -> f32 {
    var nearBowl: f32 = length(vec2f((trail-0.027)*2.91,(p.y-4.55)*1.61));
    var farBowl: f32 = length(vec2f((trail+0.085)*2.4,(p.y-7.45)*1.47));
    return min(nearBowl,farBowl)+0.79*(noise2(p*5.6)-0.5)+0.441*(noise2(p*13.3)-0.5);
}

// Undo the authored yaw and pitch after applying the program view.
// Bounds and tile lookups then share the sensor's full field of view.
fn groveFrame(v: vec3f) -> vec3f {
    var p: vec3f = rigFrame(v);
    var xz: vec2f = turn(p.xz,-(0.117*(uniforms.travel-0.5)+0.034));
    var yz: vec2f = turn(vec2f(p.y,xz.y),0.047-0.03*(uniforms.altitude-0.5));
    return vec3f(xz.x,yz);
}

fn groveScale() -> vec2f {
    return vec2f(4.0,2.5)*0.896*min(uniforms.resolution.y,uniforms.resolution.x*1.32)/(uniforms.resolution*rigFov());
}

// Tapered limb with a spherical join at either end. Negative start radius
// selects the tuft of leaves at a terminal node.
fn woody(eye: vec3f, ray: vec3f, farT: f32, index: i32, t: f32) -> vec4f {
    var aa: vec4f = textureLoad(forksTex,vec2i(0,index),0);
    var bb: vec4f = textureLoad(forksTex,vec2i(1,index),0);
    var v: vec3f = eye-aa.xyz;
    var a: f32 = dot(v,ray);
    var d: f32 = farT;
    var bNear: f32 = min(-a-abs(aa.w),dot(bb.xyz-eye,ray)-bb.w);
    if (bNear > farT) { return vec4f(farT,-1.0,0.0,0.0); }
    if (aa.w < 0.0) {
        var o: vec3f = v*vec3f(1.0,2.04,1.0);
        var rd: vec3f = ray*vec3f(1.0,2.04,1.0);
        var h: f32 = dot(rd,rd);
        var k: f32 = -dot(rd,o)/h;
        var q: vec3f = (o+k*rd)/bb.w;
        var r: f32 = dot(q,q);
        if (r > 1.0 || k-bb.w > d) { return vec4f(farT,-1.0,0.0,0.0); }
        // At close range the closest point of each ray collapses into
        // the rosette center. Sample the exposed surface to keep the
        // leaf pattern continuous across the middle of the crown.
        var detail: f32 = 0.0;
        if (rigChanged()) {
            var arc: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
            var change: f32 = max(length(eye-authoredEye()),max(arc,abs(rigFov()-1.0)));
            detail = smoothstep(0.0,0.43,change)*(1.0-smoothstep(6.0,17.0,k*rigFov()/bb.w));
        }
        var samplePos: vec3f = q-detail*rd*sqrt(max(0.0,1.0-r)/h);
        var pp: vec3f = normalize(samplePos+vec3f(0.0001));
        var id: f32 = f32(index);
        var tips: f32 = noise2(pp.xy*23.61+pp.z*vec2f(36.0,15.0)+vec2f(id+0.31*sin(t*3.0)*uniforms.wind));
        var code: f32 = hashCell(vec2i(vec2f(id,71.0)));
        var warp: f32 = 0.12*cos(4.11*pp.y+7.41*pp.x+23.61*code);
        var rr: f32 = 0.51+0.36*tips+warp;
        if (detail>0.0) { rr = mix(rr,0.69+0.27*(rr-0.69),detail*(1.0-smoothstep(0.1,0.61,r))); }
        if (r < rr) {
            var halfSpan: f32 = bb.w*sqrt((rr-r)/h);
            var depth: f32 = k-halfSpan;
            if (rigChanged() && depth<=0.00001) { depth = k+halfSpan; }
            d = min(d,depth);
        }
        return vec4f(d,f32(index),tips,-1.0);
    }
    var line: vec3f = bb.xyz-aa.xyz;
    var l: f32 = length(line);
    var axis: vec3f = line/max(0.00001,l);
    var vx: f32 = dot(v,axis);
    var dx: f32 = dot(ray,axis);
    var slope: f32 = (bb.w-aa.w)/max(l,0.00001);
    // Solve near each segment to avoid cancellation on
    // distant twigs. An eye within the wood sees its outward exit.
    var shift: f32 = -a;
    var center: vec3f = v+shift*ray;
    var axial: f32 = dot(center,axis);
    var radius: f32 = aa.w+slope*axial;
    var radial: vec3f = center-axis*axial;
    var tangent: vec3f = ray-axis*dx;
    var rate: f32 = slope*dx;
    var c0: f32 = dot(radial,radial)-radius*radius;
    var c1: f32 = dot(radial,tangent)-radius*rate;
    var c2: f32 = dot(tangent,tangent)-rate*rate;
    var disc: f32 = c1*c1-c2*c0;
    var base: vec3f = v-axis*vx;
    var inside: bool = vx>=0.0 && vx<=l && dot(base,base)<=sq(aa.w+slope*vx);
    var leave: f32 = 0.0;
    if (disc>=0.0) {
        var root: f32 = sqrt(disc);
        for (var j: i32 = 0; j<2; j++) {
            var offset: f32 = 0.0;
            if (abs(c2)>0.000001) {
                offset = ((2.0*f32(j)-1.0)*root-c1)/c2;
            } else if (abs(c1)>0.0000001) {
                offset = -0.5*c0/c1;
            } else { break; }
            var s: f32 = axial+dx*offset;
            var hit: f32 = shift+offset;
            if (s>=0.0 && s<=l && hit>0.00001) {
                d = min(d,hit);
                leave = max(leave,hit);
            }
        }
    }
    for (var j: i32 = 0; j<2; j++) {
        var u: f32 = f32(j);
        var sep: vec3f = v-line*u;
        var w: f32 = -dot(sep,ray);
        var r2: f32 = sq(mix(aa.w,bb.w,u));
        var delta: vec3f = sep+ray*w;
        var cap: f32 = r2-dot(delta,delta);
        if (cap<0.0) { continue; }
        var halfSpan: f32 = sqrt(cap);
        if (w-halfSpan>0.00001) { d = min(d,w-halfSpan); }
        if (dot(sep,sep)<=r2) { inside = true; }
        leave = max(leave,w+halfSpan);
    }
    if (inside) { d = min(farT,leave); }
    return vec4f(d,f32(index),clamp((vx+dx*d)/max(l,0.00001),0.0,1.0),1.0);
}

fn discover(eye: vec3f, rd: vec3f, limit: f32, t: f32) -> vec4f {
    var best: vec4f = vec4f(limit,-1.0,0.0,0.0);
    var projection: vec3f = rigFrame(rd);
    var pos: vec2f = projection.xy/rigDivide(projection.z);
    if (rigChanged()) {
        projection = groveFrame(rd);
        pos = projection.xy*groveScale()/max(0.000001,projection.z);
    }
    var tile: vec2i = vec2i(floor(32.0*pos+vec2f(64.0,40.0)));
    if (rigChanged()) { tile = clamp(tile,vec2i(0),vec2i(127,79)); }
    if (tile.x < 0 || tile.x >= 128 || tile.y < 0 || tile.y >= 80) { return best; }
    for (var k: i32 = 0; k < 32; k++) {
        if (!rigChanged() && (k>=20 || (k==10 && best.x<7.0))) { break; }
        var words: vec4f = textureLoad(tilesTex,tile+vec2i(k*128,0),0);
        if (dot(words,vec4f(1.0)) < 0.5) { continue; }
        for (var c: i32 = 0; c < 4; c++) {
            var bits: u32 = u32(words[c]);
            for (var j: i32 = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                var bit: i32 = i32(log2(f32(bits & (0u-bits)))+0.1);
                bits = bits & (bits-1u);
                var h: vec4f = woody(eye,rd,best.x,k*96+24*c+bit,t);
                if (h.x < best.x && h.x > 0.0) { best = h; }
            }
        }
    }
    return best;
}

fn sun() -> vec3f { return normalize(vec3f(0.817,0.184+0.087*uniforms.sunset,1.0)); }

fn vapor(p: vec2f) -> f32 {
    var u: vec2f = p+vec2f(0.46*noise2(p*1.81),0.51*noise2(p*1.24+vec2f(17.0)));
    return fbm(u*1.37);
}

fn afterglowAuthored(rd: vec3f, t: f32) -> vec3f {
    var sDir: vec3f = sun();
    var gap: f32 = length(rd-sDir);
    var q: vec2f = rd.xy/max(0.05,rd.z);
    var altitudeSky: f32 = q.y-sDir.y/sDir.z;
    var drift: vec2f = vec2f(cos(t),sin(t));
    var ceiling: vec2f = vec2f(2.75*q.x,6.06*q.y)+0.14*drift;
    var cloud: f32 = vapor(ceiling);
    var deep: f32 = vapor(ceiling+vec2f(0.084,-0.115));
    var turbulence: f32 = noise2(ceiling*19.5);
    var weight: f32 = cloud+0.039*turbulence;
    var lip: f32 = altitudeSky+0.42*(weight-0.486);
    var covering: f32 = smoothstep(-0.01,0.103,lip);
    var halo: f32 = exp(-5.8*gap);
    var horizon: vec3f = mix(vec3f(0.66,0.27,0.33),vec3f(0.128,0.088,0.28),smoothstep(0.0,0.19,abs(altitudeSky)));
    horizon += vec3f(2.36,0.57,0.06)*halo;
    var lit: f32 = sat((weight-deep)*3.3+0.36+0.29*halo);
    var storm: vec3f = mix(vec3f(0.061,0.048,0.115),vec3f(0.32,0.249,0.474),lit*lit);
    storm += vec3f(1.78,0.52,0.18)*sq(lit)*exp(-3.3*gap)*(0.27+1.21*exp(-5.5*abs(lip)));
    var sky: vec3f = mix(horizon,storm,covering);
    sky += vec3f(1.35,0.46,0.21)*exp(-59.0*abs(lip))*exp(-4.4*gap);
    var wisp: f32 = fbm(q*vec2f(7.6,72.0)+drift*0.23);
    var breakLight: f32 = 1.0-0.82*smoothstep(0.44,0.67,wisp+0.11*covering);
    sky = mix(sky,vec3f(0.29,0.124,0.22)+vec3f(1.73,0.381,0.095)*halo,(1.0-breakLight)*0.88*exp(-12.5*abs(altitudeSky)));
    sky += vec3f(8.6,4.9,2.11)*(1.0-smoothstep(0.009,0.015,gap)+0.32*exp(-52.0*gap))*breakLight;
    sky += vec3f(1.87,0.65,0.21)*exp(-55.0*abs(altitudeSky))*halo;
    return sky;
}

// Pole-safe, seam-free 360-degree Socotra twilight dome parameterized on the unit ray.
fn afterglowDome(d: vec3f, t: f32) -> vec3f {
    var sDir: vec3f = sun();
    var gap: f32 = length(d-sDir);
    var sunDot: f32 = dot(d,sDir);
    var halo: f32 = exp(-5.8*gap);
    var altDome: f32 = (d.y-sDir.y)*1.28;
    var drift: vec2f = vec2f(cos(t),sin(t));

    // Curved overhead cloud ceiling plane: isotropic through zenith, continuous across 180 deg.
    var domeP: vec2f = vec2f(d.x,-d.z)/(max(0.0,d.y)+0.34);
    var domeCloud: vec2f = domeP*2.15+vec2f(0.0,5.15)+0.14*drift;
    var sunStep: vec2f = normalize(vec2f(sDir.x,-sDir.z))*0.142;
    var cloud: f32 = vapor(domeCloud);
    var deep: f32 = vapor(domeCloud+sunStep);
    var turbFade: f32 = 0.55+0.45*smoothstep(0.0,0.35,d.y);
    var turbulence: f32 = noise2(domeCloud*19.5)*turbFade;
    var weight: f32 = cloud+0.039*turbulence;

    var lip: f32 = altDome+0.42*(weight-0.486);
    var stormGate: f32 = smoothstep(-0.04,0.06,d.y);
    var covering: f32 = smoothstep(-0.01,0.103,lip)*stormGate;

    var antiCool: f32 = mix(0.68,1.0,smoothstep(-0.5,0.5,sunDot));
    var horizon: vec3f = mix(vec3f(0.66,0.27,0.33)*antiCool,vec3f(0.128,0.088,0.28),smoothstep(0.0,0.19,abs(altDome)));
    var below: f32 = smoothstep(0.0,0.45,-d.y);
    horizon = mix(horizon,vec3f(0.078,0.062,0.155),below*0.72);
    horizon += vec3f(2.36,0.57,0.06)*halo;

    var lit: f32 = sat((weight-deep)*3.3+0.36+0.29*halo);
    var storm: vec3f = mix(vec3f(0.061,0.048,0.115),vec3f(0.32,0.249,0.474),lit*lit);
    storm += vec3f(1.78,0.52,0.18)*sq(lit)*exp(-3.3*gap)*(0.27+1.21*exp(-5.5*abs(lip)));
    var sky: vec3f = mix(horizon,storm,covering);
    sky += vec3f(1.35,0.46,0.21)*exp(-59.0*abs(lip))*exp(-4.4*gap)*stormGate;

    // Seamless XZ-blended cirrus wisps around the 360-degree horizon band (no atan cut).
    var hLen2: f32 = d.x*d.x+d.z*d.z;
    var wispBand: f32 = exp(-12.5*abs(altDome))*smoothstep(0.02,0.18,sqrt(hLen2));
    var breakLight: f32 = 1.0;
    if (wispBand > 0.001 || gap < 0.30) {
        var wZ: f32 = (d.z*d.z)/max(0.0001,hLen2);
        var wispA: f32 = fbm(vec2f(d.z*7.2,d.y*62.0)+drift*0.23+vec2f(11.3,4.7));
        var wispB: f32 = fbm(vec2f(d.x*7.2,d.y*62.0)+drift*0.23);
        var wisp: f32 = mix(wispA,wispB,wZ);
        breakLight = 1.0-0.82*smoothstep(0.44,0.67,wisp+0.11*covering);
        sky = mix(sky,vec3f(0.29,0.124,0.22)+vec3f(1.73,0.381,0.095)*halo,(1.0-breakLight)*0.88*wispBand);
    }
    sky += vec3f(8.6,4.9,2.11)*(1.0-smoothstep(0.009,0.015,gap)+0.32*exp(-52.0*gap))*breakLight;
    sky += vec3f(1.87,0.65,0.21)*exp(-55.0*abs(altDome))*halo;
    return sky;
}

fn afterglow(rd: vec3f, t: f32) -> vec3f {
    if (!rigChanged()) { return afterglowAuthored(rd,t); }
    var d: vec3f = normalize(rd);
    var dome: f32 = 1.0;
    if (d.z > 0.22) {
        var qf: vec2f = d.xy/d.z;
        var ex: f32 = max(0.0,abs(qf.x)-1.08);
        var eyHi: f32 = max(0.0,qf.y-0.68);
        var eyLo: f32 = max(0.0,-0.58-qf.y);
        var ez: f32 = max(0.0,0.52-d.z);
        dome = smoothstep(0.0,0.45,max(max(ex,max(eyHi,eyLo)),ez*2.2));
    }
    if (dome <= 0.0) { return afterglowAuthored(rd,t); }
    if (dome >= 1.0) { return afterglowDome(d,t); }
    return mix(afterglowAuthored(rd,t),afterglowDome(d,t),dome);
}

// Extend each elevation around rounded flanks to a rear face. The
// coordinate along the perimeter is continuous through the tangencies.
// The far intersection remains visible after the eye crosses a ridge.
fn ridgeArc(eye: vec3f, rd: vec3f, radius: f32, reach: f32) -> vec3f {
    var horizontal: f32 = length(rd.xz);
    if (horizontal<0.00001) { return vec3f(0.0); }
    var bearing: vec2f = rd.xz/horizontal;
    var origin: vec2f = eye.xz/radius;
    var halfRun: f32 = 2.0*reach+3.14159265;
    var d: f32 = -1.0;
    var x: f32 = 0.0;
    var facing: f32 = abs(bearing.y);
    if (facing>0.000001) {
        var run: f32 = (sign(bearing.y)-origin.y)/bearing.y;
        var lateral: f32 = origin.x+bearing.x*run;
        if (run>0.0 && abs(lateral)<=reach) {
            d = run;
            x = lateral;
            if (bearing.y<0.0) {
                x = halfRun-lateral;
                if (lateral<0.0) { x -= 2.0*halfRun; }
            }
        }
    }
    if (d<0.0) {
        for (var i: i32 = 0; i<2; i++) {
            var side: f32 = 2.0*f32(i)-1.0;
            var rel: vec2f = origin-vec2f(side*reach,0.0);
            var chord: f32 = 1.0-sq(dot(rel,vec2f(bearing.y,-bearing.x)));
            if (chord<=0.0) { continue; }
            var run: f32 = sqrt(chord)-dot(rel,bearing);
            var foot: vec2f = rel+bearing*run;
            if (run<=0.0 || foot.x*side< -0.000001) { continue; }
            x = side*(reach+atan2(abs(foot.x),foot.y));
            d = run;
            facing = sqrt(chord);
        }
    }
    var y: f32 = (eye.y-1.69)/radius+rd.y*d/horizontal;
    var cover: f32 = smoothstep(0.0,0.19,d)*smoothstep(0.0,0.2,facing);
    return vec3f(x,y,cover);
}

// The low deck is intersected in world space so its billows remain
// registered to the ground when looking straight down from the rim.
fn valleyDeck(eye: vec3f, rd: vec3f, t: f32, range: f32) -> vec3f {
    var drift: vec2f = vec2f(0.34*sin(t),0.091*cos(2.0*t));
    var p: vec2f = eye.xz+rd.xz*range;
    var broad: f32 = vapor(p*0.043+drift);
    var folds: vec2f = 0.139*p+0.76*drift+vec2f(0.48*broad);
    var cloud: f32 = vapor(folds);
    var shade: f32 = vapor(folds+0.16*sun().xz);
    var fine: f32 = fbm(3.47*folds+vec2f(0.23*cloud));
    var light: f32 = sat(0.29+2.13*(cloud-shade)+0.57*(fine-0.49)+0.87*(broad-0.38));
    var tone: vec3f = mix(vec3f(0.118,0.079,0.219),vec3f(1.11,0.79,0.88),light);
    tone += vec3f(0.43,0.18,0.081)*exp(-3.17*length(rd-sun()));
    var haze: f32 = smoothstep(48.0,238.0,range);
    return mix(tone*(0.62+0.47*uniforms.veil),vec3f(0.264,0.177,0.329),haze);
}

// On the near slopes, solve the ray against a raked face with the
// buttresses displaced in depth. Both coordinates follow the eye as
// the projecting ribs separate from their neighbors in a high view.
fn ridgeContact(plane: vec2f, rd: vec3f, k: f32) -> vec2f {
    var rake: f32 = 0.76+0.09*k;
    var drift: vec2f = rd.xy/(rd.z-rake*rd.y);
    var point: vec2f = plane+drift*(rake*plane.y);
    for (var j: i32 = 0; j<4; j++) {
        var x: f32 = point.x;
        var fold: f32 = 0.064*sin(3.12*x+2.47*k)+0.015*sin(8.73*x-1.36*k)+0.004*cos(17.32*x+3.47*k);
        point = plane+drift*(rake*plane.y+fold);
    }
    return point;
}

fn ridgeTop(x: f32, i: i32, reach: f32, relief: f32) -> f32 {
    var k: f32 = f32(i);
    var spine: f32 = fbm(vec2f(x*4.95+7.86*k,4.1*k));
    var top: f32 = 0.104+0.109*(spine-0.46)-0.049*k;
    if (i == 1) {
        top += 0.059*exp(-25.0*sq(x-0.219))+0.019*cos(6.58*x+2.11);
    }
    if (i == 2) {
        var bluff: f32 = 1.0-smoothstep(0.473,0.514,x+0.051*spine);
        top = mix(top-0.082,0.064+0.087*(spine-0.53)-0.019*x,bluff);
        if (relief>0.0) {
            var fold: f32 = fbm(vec2f(2.73*x+4.83,1.36))-0.5;
            var ravine: f32 = abs(noise2(vec2f(18.7*x,4.35))-0.47);
            var shoulder: f32 = smoothstep(0.11,0.83,x+0.17*fold+0.13*(spine-0.46));
            var rise: f32 = 0.068-0.019*x+0.161*(spine-0.51)+0.111*fold;
            top = mix(top,rise-0.148*shoulder-0.037*ravine,relief);
        }
    }
    if (i == 3) { top -= 0.19*x+0.14; }
    var flank: f32 = smoothstep(reach,reach+0.69,abs(x));
    if (flank>0.0) {
        var mass: f32 = fbm(vec2f(1.34*x-7.18*k,4.6+0.83*k));
        var spur: f32 = abs(noise2(vec2f(11.84*x,6.9*k))-0.5);
        var crest: f32 = 0.129-0.057*k+0.161*(spine-0.46)+0.131*(mass-0.5)-0.044*spur;
        top = mix(top,crest,flank);
    }
    return top;
}

fn cliffLight(x: f32, y: f32, k: f32) -> f32 {
    var fluting: vec2f = vec2f(57.0*x-37.2*y,8.2*y)+vec2f(k*4.61);
    var groove: f32 = fbm(fluting);
    var bedding: f32 = noise2(vec2f(x*16.7,(y+0.46*x)*109.0+3.12*groove));
    return 0.37+0.54*groove+0.37*bedding;
}

fn cliffs(eye: vec3f, rd: vec3f, t: f32) -> vec3f {
    var q: vec2f = rd.xy/max(0.05,rd.z);
    var sDir: vec3f = sun();
    var ray: vec2f = q-sDir.xy/sDir.z;
    var gap: f32 = length(rd-sDir);
    var sky: vec3f = afterglow(rd,t);
    var moved: bool = rigChanged();
    var horizontal: f32 = length(rd.xz);
    var film: vec2f = 0.5*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.32);
    var front: f32 = 0.894-0.062*film.y;
    var width: f32 = (film.x+0.093*front)/max(0.14,front-0.093*film.x);
    var reach: f32 = max(1.41,1.05*width+0.043);
    if (!moved) { reach = max(reach,1.05*abs(q.x)+0.08); }
    var halfRun: f32 = 2.0*reach+3.14159265;
    var departure: f32 = smoothstep(0.0,5.7,length(eye-authoredEye()));
    var deck: f32 = 0.0;
    if (moved && rd.y<0.0) {
        var side: f32 = 1.0/length(vec2f(1.0,width));
        var around: f32 = 1.0-smoothstep(0.49*side,side,rd.z/max(0.00001,horizontal));
        var slope: f32 = min(0.96,film.y/length(vec2f(film.y,0.896)));
        var down: f32 = smoothstep(slope,min(1.0,slope+0.21),-rd.y);
        var range: f32 = max(0.0,eye.y+6.1)/max(0.00001,-rd.y);
        deck = max(max(around,down),departure);
        deck *= 1.0-smoothstep(241.0,488.0,range);
        if (deck>0.0) { sky = mix(sky,valleyDeck(eye,rd,t,range),deck); }
    }
    if ((!moved && q.y<0.22) || (moved && horizontal>0.12)) {
        for (var i: i32 = 0; i < 4; i++) {
            var k: f32 = f32(i);
            var distanceZ: f32 = 290.0*exp(-0.72*k);
            var x: f32 = q.x+(eye.x-eye.z*q.x)/distanceZ;
            var y: f32 = q.y+(eye.y-1.69-eye.z*q.y)/distanceZ;
            var cover: f32 = 1.0;
            var relief: f32 = 0.0;
            var rangeFade: f32 = 0.0;
            if (moved) {
                if (rd.z<=0.05 || eye.z>=distanceZ || abs(x)>reach) {
                    var hit: vec3f = ridgeArc(eye,rd,distanceZ,reach);
                    x = hit.x;
                    y = hit.y;
                    cover = hit.z;
                } else {
                    cover = smoothstep(0.0,0.19,(1.0-eye.z/distanceZ)*horizontal/rd.z);
                    cover *= smoothstep(0.0,0.2,rd.z/horizontal);
                    if (i>0 && departure>0.0) {
                        var slant: f32 = rd.z-(0.76+0.09*k)*rd.y;
                        var facing: f32 = smoothstep(0.31,0.65,slant);
                        var gapZ: f32 = 1.0-eye.z/distanceZ;
                        relief = departure*(1.0-smoothstep(0.86,1.32,abs(x)));
                        if (relief>0.0 && facing>0.0 && gapZ>0.13) {
                            var weight: f32 = relief*facing*smoothstep(0.13,0.48,gapZ);
                            var plane: vec2f = vec2f(x,y);
                            var contact: vec2f = mix(plane,ridgeContact(plane,rd,k),weight);
                            x = contact.x;
                            y = contact.y;
                            var span: f32 = (distanceZ-eye.z)/rd.z;
                            rangeFade = weight*smoothstep(21.0,119.0,span);
                        }
                    }
                }
                cover *= smoothstep(0.12,0.39,horizontal);
                var level: f32 = y*distanceZ+1.69;
                if (relief>0.0) {
                    var billow: f32 = fbm(vec2f(8.3*x+3.7*k,1.54*y+0.16*sin(t)));
                    level += relief*(4.14*(billow-0.49)-1.46);
                }
                cover *= mix(1.0,smoothstep(-8.0,-3.5+2.46*relief,level),deck);
                if (cover<=0.0 || y>max(0.37,0.19*reach+0.052)) { continue; }
            }
            // Wrap the profile, mineral grain and fog together at the back.
            var seam: f32 = 0.5*smoothstep(halfRun-0.79,halfRun,abs(x));
            var other: f32 = x-sign(x)*2.0*halfRun;
            var top: f32 = ridgeTop(x,i,reach,relief);
            if (seam>0.0) { top = mix(top,ridgeTop(other,i,reach,relief),seam); }
            var skirt: f32 = top-y;
            var gold: f32 = exp(-4.91*gap);
            var behind: vec3f = sky;
            if (skirt > -0.003) {
                var rockLight: f32 = cliffLight(x,y,k);
                if (seam>0.0) { rockLight = mix(rockLight,cliffLight(other,y,k),seam); }
                var face: vec3f = mix(vec3f(0.25,0.185,0.32),vec3f(0.052,0.043,0.113),0.32*k);
                face = face*rockLight+vec3f(0.17,0.06,0.09)*gold;
                face += vec3f(0.41,0.23,0.19)*exp(-105.0*abs(skirt))*(0.14+0.86*gold);
                if (rangeFade>0.0) {
                    var dust: f32 = smoothstep(0.01,0.16,skirt);
                    face = mix(face,vec3f(0.337,0.211,0.316),rangeFade*(0.26+0.32*dust));
                }
                sky = mix(sky,face,smoothstep(-0.002,0.003,skirt));
            }
            var mist: vec2f = vec2f(x*(6.3-0.95*k)+k*3.58,8.25*y+1.31*k);
            mist += vec2f(0.34*sin(t+k),0.091*cos(2.0*t+k));
            var opposite: vec2f = vec2f(other*(6.3-0.95*k)+k*3.58+0.34*sin(t+k),mist.y);
            var vaporA: f32 = vapor(mist);
            if (seam>0.0) { vaporA = mix(vaporA,vapor(opposite),seam); }
            var shape: f32 = y+0.026+0.064*k-0.296*(vaporA-0.46);
            var fog: f32 = (1.0-smoothstep(-0.072,0.028,shape))*smoothstep(0.22,0.65,vaporA+0.22*uniforms.veil);
            if (fog > 0.001) {
                var vaporB: f32 = vapor(mist+vec2f(0.124,0.126));
                if (seam>0.0) { vaporB = mix(vaporB,vapor(opposite+vec2f(0.124,0.126)),seam); }
                var light: f32 = sat(0.49+3.86*(vaporA-vaporB)+1.91*shape);
                var soft: vec3f = mix(vec3f(0.167,0.141,0.306),vec3f(1.11,0.79,0.88),light);
                soft += vec3f(0.85,0.36,0.23)*gold;
                sky = mix(sky,soft,fog*(0.65+0.29*uniforms.veil));
            }
            if (cover<1.0) { sky = mix(behind,sky,cover); }
        }
    }
    // A small gap in the high cloud deck projects a fan into the valley.
    var angle: f32 = ray.x/max(0.028,-ray.y);
    var drift: f32 = 0.033*sin(t);
    var shafts: f32 = 0.95*exp(-sq((angle+1.44+drift)*5.6))+0.58*exp(-sq((angle+0.55-drift)*7.41));
    shafts += exp(-sq((angle+0.088)*6.2))+0.48*exp(-sq((angle-0.43+drift)*8.3));
    var scatter: f32 = smoothstep(0.006,0.074,-ray.y)*exp(-4.49*length(ray));
    if (moved) { scatter *= smoothstep(0.05,0.21,rd.z); }
    return sky+vec3f(1.18,0.48,0.154)*scatter*(0.23+1.23*shafts);
}

fn bark(p: vec3f, rd: vec3f, hit: vec4f, t: f32) -> vec3f {
    var i: i32 = i32(hit.y);
    var aa: vec4f = textureLoad(forksTex,vec2i(0,i),0);
    var bb: vec4f = textureLoad(forksTex,vec2i(1,i),0);
    var seed: f32 = hashCell(vec2i(vec2f(hit.y,0.0)));
    if (hit.w < 0.0) {
        // Growth follows the upturned ends of the forks. Stagger several
        // fans on each pad so the underside stays in occlusion.
        var q: vec3f = (p-aa.xyz)/bb.w;
        var n: vec3f = normalize(q*vec3f(1.0,4.1616,1.0));
        var brush: vec2f = q.xz+vec2f(seed*9.8,seed*15.4);
        brush += q.y*(0.24*q.xz+vec2f(0.13,0.07))+vec2f(0.015*uniforms.wind*sin(t*2.0+seed*8.11),0.0);
        var wisps: f32 = noise2(brush*24.0);
        var fans: f32 = noise2(brush*5.2+vec2f(wisps*0.42));
        var needle: f32 = smoothstep(0.25,0.81,0.61*wisps+0.39*fans);
        var up: f32 = sat(0.39+0.69*n.y+0.27*hit.z+0.19*fans);
        var facing: f32 = sat(dot(n,sun())+0.23);
        var edge: f32 = sq(1.0-sat(-dot(rd,n)));
        var lit: f32 = sat(0.55+0.85*n.y+0.25*fans);
        var leaf: vec3f = mix(vec3f(0.019,0.018,0.024),vec3f(0.135,0.177,0.109),up);
        leaf *= 0.41+0.79*needle+0.44*seed;
        leaf += vec3f(3.07,1.39,0.27)*facing*lit*(edge*0.57+0.21*up)*(0.21+2.05*needle);
        leaf += vec3f(1.16,0.61,0.17)*sq(needle)*edge*(0.42+0.58*facing);
        var tips: f32 = sat(1.03*n.y+0.26)*smoothstep(0.43,0.83,wisps);
        return leaf+vec3f(0.97,0.46,0.053)*tips*(0.19+0.63*facing);
    }
    var core: vec3f = mix(aa.xyz,bb.xyz,hit.z);
    var slope: f32 = (bb.w-aa.w)/max(length(bb.xyz-aa.xyz),0.0001);
    var n: vec3f = normalize(p-core);
    // Rotate the section into the resting limb using the shortest arc.
    var restA: vec3f = textureLoad(forksTex,vec2i(3,i),0).xyz;
    var restB: vec3f = textureLoad(forksTex,vec2i(4,i),0).xyz;
    var axis: vec3f = normalize(bb.xyz-aa.xyz);
    var refAxis: vec3f = normalize(restB-restA);
    var v: vec3f = cross(axis,refAxis);
    var radial: vec3f = p-core;
    var offset: vec3f = cross(v,radial);
    var surface: vec3f = mix(restA,restB,hit.z)+radial+offset+cross(v,offset)/max(0.0001,1.0+dot(axis,refAxis));
    var q: vec2f = vec2f(dot(surface.xz,vec2f(0.71,0.67))*4.21,1.81*surface.y);
    var fold: f32 = fbm(q*3.01+vec2f(0.51*fbm(q)));
    var flint: f32 = noise2(surface.xy*48.0+surface.zy*38.0);
    var barkGrain: f32 = fbm(vec2f(surface.x*71.1+surface.z*56.0,surface.y*9.64)+vec2f(fold*4.61));
    var skin: vec3f = mix(vec3f(0.096,0.048,0.039),vec3f(0.62,0.55,0.49),smoothstep(0.21,0.717,fold));
    skin *= (0.12+1.09*barkGrain+0.54*flint);
    var lichen: f32 = smoothstep(0.62,0.79,fbm(surface.xy*14.0+surface.zy*6.71));
    skin = mix(skin,vec3f(0.73,0.71,0.53)*flint,0.91*lichen);
    var gash: f32 = surface.x*1.67+0.087*surface.z+fold*0.19+0.109*sin(4.51*surface.y);
    var cut: f32 = abs(fract(gash)-0.5);
    var blood: f32 = smoothstep(0.33,0.78,surface.y)*(1.0-smoothstep(1.47,2.38,surface.y));
    var scar: f32 = blood*(1.0-smoothstep(0.007,0.033+0.023*uniforms.resin,cut))*smoothstep(0.43,0.69,fbm(surface.xy*1.6+vec2f(2.9)));
    skin = mix(skin,vec3f(0.36,0.008,0.009),scar*sat(2.0*uniforms.resin));
    var shaft: f32 = smoothstep(0.0,0.17,hit.z)*(1.0-smoothstep(0.83,1.0,hit.z));
    var normal: vec3f = normalize(n-shaft*clamp(slope,-0.36,0.36)*axis+vec3f(0.46*fold-0.23,0.44*flint-0.21,0.38*barkGrain-0.2));
    var rim: f32 = pow(1.0-sat(-dot(rd,normal)),2.2);
    var sunward: f32 = sat(dot(normal,sun())+0.081);
    var occlusion: f32 = mix(0.79,0.225,smoothstep(1.76,3.48,p.y));
    var shade: f32 = smoothstep(1.71,2.93,length(p.xz-vec2f(-2.86,7.53)+vec2f(0.74,0.24)));
    sunward *= 0.47+0.53*shade;
    var light: vec3f = vec3f(0.61,0.636,0.762)*occlusion+vec3f(3.86,1.914,0.73)*sunward;
    var glimmer: f32 = pow(1.0-sat(-dot(rd,n)),3.1)*sat(0.61+n.x*0.83);
    var flake: f32 = noise2(94.0*surface.xy+surface.zy*86.0);
    var ring: f32 = sin(62.0*dot(surface,refAxis)+4.11*barkGrain);
    var woody: vec3f = skin*(0.76+0.37*flake+0.081*ring);
    var along: f32 = surface.x*6.316+surface.z*4.618+0.48*fold+0.17*sin(3.23*surface.y+fold);
    var cleft: f32 = exp(-17.0*abs(fract(along)-0.5))*smoothstep(0.28,0.69,fold);
    woody *= 1.0-0.72*cleft;
    var hot: vec3f = vec3f(4.05,1.78,0.41)*(rim*sunward*sq(flint)+0.53*glimmer*flake);
    var groove: f32 = exp(-53.0*cut)*smoothstep(0.31,0.73,barkGrain);
    return light*woody+hot+vec3f(0.14,0.008,0.004)*groove*blood*uniforms.resin;
}

fn stone(p: vec3f, rd: vec3f, t: f32) -> vec3f {
    var stepX: f32 = 0.012;
    if (rigChanged()) {
        var pos: vec3f = camera();
        var span: f32 = rigFov()*length(p-pos)/min(uniforms.resolution.y,uniforms.resolution.x*1.32);
        stepX += min(0.13,1.54*span)*smoothstep(0.11,4.35,length(pos-authoredEye()));
    }
    var dx: vec2f = vec2f(stepX, 0.0);
    var nBase: vec3f = normalize(vec3f(heightAt(p.xz - dx) - heightAt(p.xz + dx), 2.0 * stepX, heightAt(p.xz - dx.yx) - heightAt(p.xz + dx.yx)));
    var grain: f32 = noise2(p.xz * 84.0 + p.yy * 28.0);
    var cut: f32 = fbm(p.xy * 4.8 + p.zy * 5.2);
    var strataLine: f32 = 1.0 - abs(2.0 * fract(p.y * 6.5 + 0.65 * cut) - 1.0);
    var fleck: f32 = noise2(163.0 * p.xy + 71.0 * p.zy);
    var n: vec3f = normalize(nBase + vec3f(0.36 * (cut - 0.54) + 0.16 * (strataLine - 0.5), 0.34 * (grain - 0.49), 0.36 * (fleck - 0.52)));

    var crag: f32 = fbm(p.xz * 11.8 + vec2f(5.4 * p.y));
    var path: f32 = abs(trailOff(p.xz));
    var clay: f32 = 1.0 - smoothstep(0.12, 0.76, path + 0.22 * grain);

    if (rigChanged()) {
        var grade: f32 = smoothstep(-1.48,-0.31,p.y+0.057*p.x);
        var rim: f32 = 1.0-smoothstep(21.2,25.1,p.z);
        clay *= grade*rim*smoothstep(-14.0,-11.1,p.z);
    }
    var shore: f32 = basin(p.xz,trailOff(p.xz));
    var water: f32 = mix(-0.136,-0.036,step(6.0,p.z));
    var puddle: f32 = (1.0-smoothstep(0.64,0.94,shore))*(1.0-smoothstep(0.002,0.013,p.y-water));
    var lichen: f32 = smoothstep(0.75, 0.91, noise2(p.xz * 1.85) + 0.12 * crag) * step(0.48, nBase.y) * (1.0 - clay) * (1.0 - puddle);
    // Pale sun-bleached grey-cream Socotra karst limestone + warm terracotta-ochre dirt trail
    var limestone: vec3f = mix(vec3f(0.261, 0.28, 0.33), vec3f(0.61, 0.576, 0.521), sat(0.42 + 0.45 * strataLine + 0.22 * cut));
    var trailDirt: vec3f = mix(vec3f(0.32, 0.142, 0.105), vec3f(0.59, 0.317, 0.24), grain);
    var rock: vec3f = mix(limestone, trailDirt, clay);
    rock = mix(rock, vec3f(0.22, 0.175, 0.082), lichen);
    rock *= (0.14 + 0.68 * crag + 0.34 * grain + 0.30 * fleck) * smoothstep(0.08, 0.44, crag);

    var cleat: f32 = noise2(41.0*p.xz+vec2f(8.77*p.y));
    var shell: f32 = smoothstep(0.61,0.73,0.43*grain+0.26*fleck+0.46*cleat);
    var mineral: f32 = 0.39+0.58*cleat+0.47*shell+0.37*grain;
    rock *= mix(0.53+0.64*mineral,1.0,clay);
    n = normalize(n+vec3f(cleat-0.5,0.37*shell,0.29-0.41*grain)*(0.58-0.33*clay));
    var hot: f32 = sat(dot(n, sun()) + 0.12);
    var ao: f32 = sat(0.94 + (p.y - heightAt(p.xz + vec2f(0.12, 0.34))) * 1.35);
    var selfShadow: f32 = 0.0;
    for (var i: i32 = 1; i < 11; i++) {
        var x: f32 = f32(i);
        var s: f32 = 0.034 * x + 0.021 * x * x;
        var q: vec3f = p + sun() * s;
        selfShadow = max(selfShadow, (heightAt(q.xz) - q.y - 0.018) / s);
    }
    hot *= 1.0 - smoothstep(0.0, 0.29, selfShadow);
    var glint: f32 = pow(sat(dot(reflect(rd, n), sun())), 19.0);
    var light: vec3f = vec3f(0.191, 0.206, 0.341) * ao + vec3f(2.07, 1.14, 0.59) * hot + vec3f(0.06, 0.038, 0.039);
    var tufa: f32 = smoothstep(0.51,0.92,nBase.y)*(1.0-clay);
    light += vec3f(0.316,0.298,0.26)*tufa*shell;
    var col: vec3f = rock * light + vec3f(1.62, 0.68, 0.32) * glint * sq(grain)*(1.0-0.85*clay);

    if (rigChanged()) {
        // Filter the fine strata as the footprint grows. Leave the
        // broad joints and wind-worn shelves visible above the fog.
        var eye: vec3f = camera();
        var footprint: f32 = length(p-eye)*rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.32);
        var broad: f32 = smoothstep(0.016,0.083,footprint);
        broad *= smoothstep(0.11,4.35,length(eye-authoredEye()));
        if (broad>0.0) {
            var a: f32 = noise2(p.xz*vec2f(1.58,1.21)+vec2f(0.23*p.y));
            var b: f32 = fbm(p.xz*vec2f(0.54,1.25)-vec2f(0.51*p.y));
            var bedding: f32 = noise2(turn(p.xz,0.47)*vec2f(1.47,5.82)+vec2f(0.63*p.y));
            var side: f32 = 0.31+0.43*a+0.14*grain+0.36*bedding;
            var warmth: f32 = smoothstep(0.32,0.82,b+0.13*cut);
            var limestoneFace: vec3f = mix(vec3f(0.145,0.111,0.17),vec3f(0.51,0.32,0.225),warmth)*side;
            var glow: f32 = max(0.0,dot(nBase,sun()));
            limestoneFace *= vec3f(0.53,0.59,0.84)+vec3f(1.12,0.82,0.47)*glow;
            limestoneFace *= 0.48+0.52*ao;
            col = mix(col,limestoneFace,broad*0.84*(1.0-0.76*clay));
        }
    }
    // Glossy mirror-sky rainwater puddle reflection with darkened wet mud rim
    col *= 0.47+0.53*smoothstep(0.86,1.26,shore);
    if (puddle > 0.01) {
        var wetEdge: vec3f = col * 0.42;
        var pN: vec3f = normalize(vec3f(0.0, 1.0, 0.0) + vec3f(0.047 * sin(p.x * 43.0 + t * 2.0 + grain), 0.0, 0.043 * cos(p.z * 39.0 - t * 2.0 + cut)) * uniforms.wind);
        var reflDir: vec3f = reflect(rd, pN);
        var skyRefl: vec3f = afterglow(reflDir,t)+vec3f(0.52,0.205,0.176)*pow(sat(dot(reflDir,sun())),3.0);
        skyRefl += vec3f(9.61,5.23,1.1)*pow(sat(dot(reflDir,sun())),398.0);
        var fres: f32 = 0.23 + 0.77 * pow(1.0 - sat(dot(-rd, pN)), 4.0);
        var waterCol: vec3f = mix(wetEdge, skyRefl, sat(fres));
        col = mix(col, waterCol, smoothstep(0.12,0.88,puddle));
    }
    return col;
}

fn aloe(ro: vec3f, rd: vec3f, xz: vec2f, size: f32, id: f32, previous: vec4f, t: f32) -> vec4f {
    var rel: vec2f = xz-ro.xz;
    if (abs(rel.x*rd.z-rel.y*rd.x) > 0.81*size*length(rd.xz)) { return previous; }
    var root: vec3f = vec3f(xz.x,heightAt(xz)-0.062*size,xz.y);
    var o: vec3f = ro-root;
    if (-dot(o,rd) > previous.w+0.81*size || length(o-rd*dot(rd,o)) > 0.81*size) { return previous; }
    var result: vec4f = previous;
    // Each sword leaf is a bent, folded ribbon. Intersect the parabolic
    // centre section, then test width and shade both sides of the fold.
    for (var i: i32 = 0; i < 29; i++) {
        var k: f32 = f32(i);
        var r: f32 = hashCell(vec2i(vec2f(k,id)));
        var a: f32 = k*2.39996+id+0.39*r;
        var dir: vec3f = vec3f(sin(a),0.0,cos(a));
        var side: vec3f = vec3f(dir.z,0.0,-dir.x);
        var pitch: f32 = 0.027*k+0.028*uniforms.wind*sin(2.0*t+a)+0.069*r;
        var axis: vec3f = normalize(dir*pitch+vec3f(0.0,1.10-pitch,0.0));
        var up: vec3f = cross(axis,side);
        var len: f32 = size*(0.45+0.21*r);
        var curl: f32 = 0.32+0.27*r;
        var a0: f32 = dot(o,axis)/len;
        var a1: f32 = dot(rd,axis)/len;
        var c2: f32 = curl*a1*a1;
        var c1: f32 = 2.0*curl*a0*a1-curl*a1+dot(rd,up)/len;
        var c0: f32 = curl*a0*(a0-1.0)+dot(o,up)/len;
        var det: f32 = c1*c1-4.0*c2*c0;
        if (det < 0.0) { continue; }
        var rootA: f32 = -0.5*(c1+mix(-1.0,1.0,step(0.0,c1))*sqrt(det));
        var hits: vec2f = vec2f(rootA/max(0.00000001,c2),c0*sign(rootA)/max(0.00000001,abs(rootA)));
        for (var face: i32 = 0; face < 2; face++) {
            var g: f32 = hits[face];
            if (g > result.w || g < 0.031) { continue; }
            var u: f32 = a0+a1*g;
            if (u <= 0.0 || u >= 1.0) { continue; }
            var width: f32 = (0.104+0.079*r)*len*(0.46+2.7*u)*(1.0-u);
            var v: f32 = dot(o+g*rd,side)/max(width,0.00001);
            if (abs(v) >= 1.0) { continue; }
            var n: vec3f = normalize(up+axis*(2.0*u-1.0)*curl-side*v*0.53);
            if (dot(n,rd)>0.0) { n = -n; }
            var rim: f32 = smoothstep(0.81,0.99,abs(v));
            var wax: f32 = noise2(vec2f(9.0*v+k,4.0*u));
            var light: f32 = sat(0.28+dot(n,sun()));
            var glint: f32 = pow(sat(dot(reflect(rd,n),sun())),16.0);
            var color: vec3f = mix(vec3f(0.039,0.074,0.066),vec3f(0.27,0.411,0.363),u);
            color *= (0.47+0.64*wax+0.29*r)*(0.21+0.78*u+0.37*light);
            color += vec3f(0.147,0.17,0.14)*sq(1.0-abs(v))*u;
            color += vec3f(1.83,0.91,0.23)*(0.91*glint+rim*(0.071+light)+0.57*smoothstep(0.81,0.97,u));
            result = vec4f(color,g);
        }
    }
    return result;
}

fn roadside(eye: vec3f, rd: vec3f, back: vec4f, t: f32) -> vec4f {
    var pixel: vec4f = back;
    pixel = aloe(eye,rd,vec2f(-2.64,2.81),0.938,1.0,pixel,t);
    pixel = aloe(eye,rd,vec2f(2.09,4.08),0.86,2.0,pixel,t);
    for (var i: i32 = 0; i < 12; i++) {
        var k: f32 = f32(i);
        var r: f32 = hashCell(vec2i(vec2f(k,8.0)));
        var z: f32 = 4.62+0.91*k;
        var x: f32 = (1.0-4.0*fract(k*0.5))*(1.04+r*2.21)+0.074*z;
        pixel = aloe(eye,rd,vec2f(x,z),0.45+0.45*r,13.0+k,pixel,t);
    }
    return pixel;
}

// A clump uses the same rooted blades and seed heads in every view.
fn grainHead(w: f32, h: f32, y: f32, x: f32, cell: f32, k: f32, a: f32) -> vec4f {
    var bend: f32 = w/(0.082+h*1.36+1.37*h*h);
    bend += 0.13*h*sin(4.0*bend+12.4*h+cell);
    var lane: f32 = 25.0*bend;
    var id: f32 = floor(lane);
    var r: f32 = hashCell(vec2i(vec2f(id,cell+k*17.0)));
    var lengthY: f32 = (0.163+0.266*r)*sat(1.0-1.05*abs(bend))*(0.6+0.4*a);
    if (h > lengthY) { return vec4f(0.0); }
    var tip: f32 = h/max(0.001,lengthY);
    var thickness: f32 = 0.24*(1.0-tip)+0.069+0.14*smoothstep(0.68,0.86,tip);
    var across: f32 = abs(fract(lane)-0.5);
    var opacity: f32 = (1.0-smoothstep(thickness,thickness+0.13,across))*smoothstep(0.0,0.036,h);
    var stems: f32 = noise2(vec2f(x,y)*10.0+vec2f(r*45.0));
    var wheat: vec3f = mix(vec3f(0.18,0.066,0.034),vec3f(2.14,1.02,0.35),sq(tip));
    wheat *= (0.36+sq(r))*(0.81+0.88*stems);
    return vec4f(wheat,opacity);
}

fn authoredVerge(eye: vec3f, rd: vec3f, back: vec4f, t: f32) -> vec4f {
    var pixel: vec4f = back;
    if (rd.y > 0.06) { return pixel; }
    pixel = roadside(eye,rd,pixel,t);
    for (var i: i32 = 0; i < 27; i++) {
        var k: f32 = f32(i);
        var z: f32 = 12.71-k*0.394;
        var d: f32 = (z-eye.z)/rigDivide(rd.z);
        if (d < 0.11 || d > pixel.w) { continue; }
        var p: vec3f = eye+rd*d;
        var u: f32 = p.x*1.39+k*3.41;
        var cell: f32 = floor(u);
        var a: f32 = hashCell(vec2i(vec2f(cell,k)));
        if (a < 0.39) { continue; }
        var x: f32 = (cell+0.5-k*3.41)/1.39;
        var root: vec2f = vec2f(x,z);
        var path: f32 = abs(trailOff(root));
        if (path < 0.61 || path > 5.3) { continue; }
        var h: f32 = p.y-heightAt(root)+0.028;
        if (h < 0.0 || h > 0.43) { continue; }
        var wave: f32 = uniforms.wind*sin(2.0*t+k*1.71+cell);
        var w: f32 = u-cell-0.5-h*h*wave*0.69-h*0.22*sin(a*72.0+1.7*cell);
        var blade: vec4f = grainHead(w,h,p.y,x,cell,k,a);
        if (blade.a<=0.0) { continue; }
        pixel = vec4f(mix(pixel.rgb,blade.rgb,blade.a),mix(pixel.w,d,step(0.5,blade.a)));
    }
    return pixel;
}

// Intersect the splayed fans of each tuft in its local ground cell.
// The transverse tilt gives the stalks depth even from overhead.
fn tuft(eye: vec3f, rd: vec3f, back: vec4f, t: f32, cell: f32, k: f32) -> vec4f {
    var a: f32 = hashCell(vec2i(vec2f(cell,k)));
    if (a<0.39) { return back; }
    var x: f32 = (cell+0.5-k*3.41)/1.39;
    var z: f32 = 12.71-k*0.394;
    var root: vec2f = vec2f(x,z);
    var border: vec2f = min(root-vec2f(-13.0,-14.0),vec2f(3.4,24.0)-root);
    if (min(border.x,border.y)<=0.0) { return back; }
    var path: f32 = abs(trailOff(root));
    if (path<0.61 || a<0.39+0.39*smoothstep(4.61,7.32,path)) { return back; }
    var base: f32 = heightAt(root)-0.028;
    var o: vec3f = eye-vec3f(x,base,z);
    var midpoint: f32 = -dot(o-vec3f(0.0,0.212,0.0),rd);
    if (midpoint>back.w+0.39 || midpoint< -0.39) { return back; }
    var nearP: vec3f = o+rd*midpoint-vec3f(0.0,0.212,0.0);
    if (dot(nearP,nearP)>0.39*0.39) { return back; }
    var wave: f32 = uniforms.wind*sin(2.0*t+k*1.71+cell);
    var density: f32 = smoothstep(0.0,0.91,min(border.x,border.y));
    var scale: vec2f = vec2f(1.39,2.37);
    var result: vec4f = back;
    for (var j: i32 = 0; j<3; j++) {
        var layer: f32 = f32(j);
        var angle: f32 = 2.0943951*layer+0.26*(a-0.5);
        var along: vec2f = vec2f(cos(angle),sin(angle));
        var side: vec2f = vec2f(-along.y,along.x)*scale;
        var tilt: f32 = 0.27+0.064*wave+0.19*hashCell(vec2i(vec2f(cell+layer*13.0,k+12.0)));
        var normal: vec3f = vec3f(side.x,-tilt,side.y);
        var den: f32 = dot(rd,normal);
        if (abs(den)<0.000001) { continue; }
        var d: f32 = -dot(o,normal)/den;
        if (d<=0.021 || d>=result.w) { continue; }
        var p: vec3f = o+rd*d;
        var h: f32 = p.y;
        if (h<=0.0 || h>=0.43) { continue; }
        var w: f32 = dot(p.xz*scale,along)-h*h*wave*0.69-h*0.22*sin(a*72.0+1.7*cell);
        var blade: vec4f = grainHead(w,h,base+h,x,cell,k+layer*61.0,a);
        var opacity: f32 = blade.a*density;
        if (opacity<=0.0) { continue; }
        var color: vec3f = mix(result.rgb,blade.rgb*(1.0-0.14*layer),opacity);
        result = vec4f(color,mix(result.w,d,step(0.5,opacity)));
    }
    return result;
}

// Walk back along the visible ray. Each new row has its own horizontal
// offset, so recompute the first column whenever a row boundary is crossed.
fn grassland(eye: vec3f, rd: vec3f, back: vec4f, t: f32) -> vec4f {
    var inv: vec3f = (2.0*step(vec3f(0.0),rd)-vec3f(1.0))/max(abs(rd),vec3f(0.0000001));
    var a: vec3f = (vec3f(-13.37,-5.6,-14.21)-eye)*inv;
    var b: vec3f = (vec3f(3.77,2.95,24.21)-eye)*inv;
    var lo: vec3f = min(a,b);
    var hi: vec3f = max(a,b);
    var first: f32 = max(max(lo.x,lo.y),max(0.021,lo.z));
    var last: f32 = min(min(hi.x,hi.y),min(back.w,hi.z));
    if (first>=last) { return back; }
    var start: vec3f = eye+rd*last;
    var speed: vec2f = vec2f(-rd.x*1.39,rd.z/0.394);
    var direction: vec2f = 2.0*step(vec2f(0.0),speed)-vec2f(1.0);
    var stride: vec2f = vec2f(1.0)/max(abs(speed),vec2f(0.0000001));
    var row: f32 = (12.71-start.z)/0.394+0.5;
    var k: f32 = floor(row);
    var col: f32 = start.x*1.39+k*3.41;
    var cell: f32 = floor(col);
    var nextT: vec2f = (vec2f(0.5)+direction*(vec2f(0.5)-fract(vec2f(col,row))))*stride;
    var result: vec4f = back;
    for (var i: i32 = 0; i<226; i++) {
        result = tuft(eye,rd,result,t,cell,k);
        var crossing: f32 = min(nextT.x,nextT.y);
        if (crossing>=last-first) { break; }
        if (nextT.x<nextT.y) {
            cell += direction.x;
            nextT.x += stride.x;
        } else {
            k += direction.y;
            col = start.x*1.39+crossing*speed.x+k*3.41;
            cell = floor(col);
            nextT.x = crossing+(0.5+direction.x*(0.5-fract(col)))*stride.x;
            nextT.y += stride.y;
        }
    }
    return result;
}

fn verge(eye: vec3f, rd: vec3f, back: vec4f, t: f32) -> vec4f {
    if (!rigChanged()) { return authoredVerge(eye,rd,back,t); }
    var swing: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    swing = max(swing,length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0)));
    var departure: f32 = max(max(swing,abs(rigFov()-1.0)),0.41*length(eye-authoredEye()));
    var amount: f32 = smoothstep(0.0,0.24,departure);
    var pixel: vec4f = roadside(eye,rd,back,t);
    // Continue the rosettes along the path and across the limestone shelf.
    for (var i: i32 = 0; i<36; i++) {
        var k: f32 = f32(i);
        var r: f32 = hashCell(vec2i(vec2f(k+51.0,8.0)));
        var seed: f32 = hashCell(vec2i(vec2f(k+17.0,42.0)));
        var z: f32 = -13.43+1.032*k+0.72*(seed-0.5);
        var x: f32 = (1.0-4.0*fract(k*0.5))*(1.04+r*2.21)+0.074*z;
        if ((z>2.08 && z<15.21) || seed<0.24 || x>3.4) {
            x = -4.05-8.31*hashCell(vec2i(vec2f(k+42.0,9.0)));
        }
        var root: vec2f = vec2f(x,z);
        if (abs(trailOff(root))<0.69) { continue; }
        pixel = aloe(eye,rd,root,0.45+0.45*r,53.0+k,pixel,t);
    }
    pixel = grassland(eye,rd,pixel,t);
    if (amount<1.0) { return mix(authoredVerge(eye,rd,back,t),pixel,amount); }
    return pixel;
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var rd: vec3f = viewRay(uv);
    var t: f32 = fract(uniforms.time)*6.28318531;
    var ground: f32 = ridge(eye,rd);
    var hit: vec4f = discover(eye,rd,ground,t);
    var color: vec3f = vec3f(0.0);
    if (hit.y > -0.5) { color = bark(eye+rd*hit.x,rd,hit,t); }
    else if (ground < 132.0) { color = stone(eye+rd*ground,rd,t); }
    else { color = cliffs(eye,rd,t); }
    var plants: vec4f = verge(eye,rd,vec4f(color,hit.x),t);
    color = plants.rgb;
    hit.x = plants.a;
    if (hit.x < 132.0) {
        var air: vec3f = vec3f(0.191,0.126,0.24)+vec3f(0.29,0.074,0.037)*exp(-6.0*length(rd-sun()));
        color = mix(color,air,1.0-exp(-max(0.0,hit.x-6.0)*0.039*uniforms.veil));
    }
    if (rigChanged() && hit.y<=-0.5 && hit.x<132.0) {
        var point: vec3f = eye+rd*hit.x;
        var border: vec2f = min(point.xz+vec2f(28.0,32.0),vec2f(33.7,39.0)-point.xz);
        var air: f32 = 1.0-smoothstep(-8.0,-3.5,point.y);
        var edge: f32 = 1.0-smoothstep(0.0,5.0,min(border.x,border.y));
        var mist: f32 = max(air,edge);
        if (mist>0.0) {
            color = mix(color,cliffs(eye,rd,t),mist);
            hit.x = mix(hit.x,133.0,mist*mist);
        }
    }
    return vec4f(color,hit.x);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
