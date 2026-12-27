// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    curve: f32,
    snowline: f32,
    sunburst: f32,
    gold: f32,
    windage: f32,
    needles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var tilesTex: texture_2d<f32>;
@group(0) @binding(2) var rootsTex: texture_2d<f32>;
@group(0) @binding(3) var routeTex: texture_2d<f32>;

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

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }
@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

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


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
fn saffronView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn lineZ() -> f32 {
    if (!rigChanged()) { return 48.0*fract(uniforms.travel); }
    var advance: f32 = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0).z;
    return 48.0*fract(uniforms.travel+advance/48.0);
}
fn curveX(z: f32) -> f32 {
    return 0.0043*z*z*(0.58+0.89*uniforms.curve);
}

// Behind the camera, the same root record lies one period earlier.
// Convert its x coordinate back to rail space before bending it again.
fn rearTree(tree: vec4f) -> vec4f {
    var other: vec4f = tree;
    if (tree.z>2.26) {
        other.z -= 48.0;
        other.x += curveX(other.z)-curveX(tree.z);
    }
    return other;
}


fn shotOrigin() -> vec3f {
    var t: f32 = clockPhase();
    var sway: f32 = sin(6.0*t+0.61)*0.025+sin(t*4.0)*0.037;
    return vec3f(-0.218+0.38*(uniforms.approach-0.5)+sway,1.34+0.51*(uniforms.altitude-0.5)+0.013*sin(t*8.0),0.0);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    // Leave space for the catenary on the lake side. On the uphill
    // side climb over the cut before the camera reaches the larches.
    var dx: f32 = max(0.0,abs(eye.x)-0.79);
    var shoulder: f32 = mix(0.65,1.44,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(abs(eye.x),0.79)+dx/(1.0+dx/shoulder));
    var uphill: f32 = smoothstep(0.97,1.95,eye.x);
    eye.y = max(0.41,eye.y)+uphill*(1.62+1.09*max(0.0,eye.x-1.32));
    eye.z = 0.0;
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var up: f32 = 1.0-smoothstep(0.56,1.53,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.26);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.011*sin(4.0*t)+0.004*cos(6.0*t));
    var yz: vec2f = turn(vec2f(p.y,1.04-0.172*up),0.066+0.023*sin(2.0*t+0.36));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.15-0.116*up+0.048*sin(t)-0.06*(uniforms.approach-0.5));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn ridge(p: f32, width: f32) -> f32 { return exp(-sq(p/width)); }

// Ridged limestone spines and bowls with a high snow line. Displace
// the snow boundary down the shadowed gullies and expose bare crests.

// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.

// Grid X follows the parabolic rail cut. Solve the exit on either
// side of its apex, then intersect a short chord in the finest cell.

// The fallen needles lie at different angles on the ballast and sleepers.

// Rail, rail head, rack, fastenings and ties each have their own depth.
// Fade tooth and sleeper contrast before the gaps go subpixel.

// Approximate a whorl of drooping larch boughs in cylindrical coordinates.
// The individual sprays are resolved at several depths in the tree.
// Keep the nearest fragments in each pass. If a crown needs more,
// resume at the last depth and break ties by a stable branch index.
var<private> leavesAt: array<vec4f,8>;
var<private> branchAt: array<vec2f,8>;
var<private> filled: i32;
var<private> afterKey: vec2f;

fn placeLeaf(color: vec3f, opacity: f32, depth: f32, serial: i32) {
    if (opacity<=0.0) { return; }
    var key: vec2f = vec2f(depth,f32(serial));
    if (depth<afterKey.x || (depth==afterKey.x && key.y<=afterKey.y)) { return; }
    var pos: i32 = min(filled,8);
    filled++;
    for (var stepId: i32 = 0; stepId<8; stepId++) {
        if (pos==0) { break; }
        var prev: vec2f = branchAt[pos-1];
        if (prev.x<depth || (prev.x==depth && prev.y<=key.y)) { break; }
        if (pos<8) {
            branchAt[pos] = prev;
            leavesAt[pos] = leavesAt[pos-1];
        }
        pos--;
    }
    if (pos<8) {
        branchAt[pos] = key;
        leavesAt[pos] = vec4f(color,opacity);
    }
}

// Clip the tapered trunk to the root and tip before solving its
// surface. This also handles an axial ray through the top cap.
fn trunkDepth(rel: vec3f, rd: vec3f, height: f32, limit: f32) -> f32 {
    var lower: f32 = rel.y-0.017*height;
    var upper: f32 = rel.y+0.921*height;
    var nearD: f32 = 0.0001;
    var farD: f32 = limit;
    if (abs(rd.y)>0.0000001) {
        var a: f32 = lower/rd.y;
        var b: f32 = upper/rd.y;
        nearD = max(nearD,min(a,b));
        farD = min(farD,max(a,b));
    } else if (lower>0.0 || upper<0.0) { return -1.0; }
    if (farD<nearD) { return -1.0; }
    var p: vec3f = rd*nearD-rel;
    var r: f32 = 0.0288*height-0.027*p.y;
    var dr: f32 = 0.027*rd.y;
    var c: f32 = dot(p.xz,p.xz)-r*r;
    if (c<=0.0) { return nearD; }
    var b: f32 = dot(p.xz,rd.xz)+r*dr;
    var v: vec2f = r*rd.xz+dr*p.xz;
    var det: f32 = dot(v,v)-sq(p.x*rd.z-p.z*rd.x);
    if (det<0.0) { return -1.0; }
    var den: f32 = sqrt(det)-b;
    if (den<=0.0) { return -1.0; }
    var d: f32 = nearD+c/den;
    if (d>farD) { return -1.0; }
    return d;
}

fn bole(ro: vec3f, rd: vec3f, limit: f32, axis: vec4f, seed: f32, t: f32, sentinel: bool, idTree: i32, fade: f32) {
    var serialBase: i32 = idTree*40;
    var height: f32 = axis.w;
    var r: f32 = 0.223*height;
    var rel: vec3f = axis.xyz-ro;
    var motion: f32 = saffronView();
    var horizontal: f32 = dot(rd.xz,rd.xz);
    var slope2: f32 = max(0.01,horizontal);
    if (motion>0.0) {
        var crown: vec3f = rel+vec3f(0.0,0.49*height,0.0);
        var closest: f32 = clamp(dot(crown,rd),max(0.0,afterKey.x),limit);
        var gap: vec3f = crown-rd*closest;
        if (dot(gap,gap)>sq(0.561*height)) { return; }
        slope2 = max(0.00000001,horizontal);
    }
    var mid: f32 = dot(rel.xz,rd.xz)/slope2;
    var local: vec3f = (rd*mid-rel)/height;
    var span: f32 = length(local.xz);
    var q: f32 = mid/height;
    if (motion<=0.0 && (span > 0.224 || q < -0.21 || mid-r*1.72 > limit || local.y < -0.24 || local.y > 1.22)) { return; }
    if (horizontal>0.00000001 && span>0.225) { return; }
    // Reject the whole crown outside the current depth interval. All
    // forks and shells lie inside the lateral bound of the tree.
    if (horizontal>0.011) {
        var extent: f32 = height*0.225/sqrt(horizontal)+0.0001;
        if (mid+extent<afterKey.x) { return; }
        if (filled>8 && mid-extent>branchAt[7].x) { return; }
    }
    var barkR: f32 = 0.0018+0.027*sat(1.0-local.y);
    var d: f32 = mid-height*sqrt(max(0.0,sq(barkR)-sq(span))/max(0.02,dot(rd.xz,rd.xz)));
    var barkHit: bool = span < barkR && local.y < 0.921 && local.y > -0.017;
    var barkFade: f32 = fade;
    if (motion>0.0) {
        var cone: f32 = trunkDepth(rel,rd,height,limit);
        if (barkHit && d>0.0 && cone>0.0) { d = mix(d,cone,motion); }
        else if (cone>0.0) { d = cone; barkHit = true; barkFade *= motion; }
        else { barkFade *= 1.0-motion; }
    }
    if (barkHit && d >= afterKey.x && d < limit && d > 0.0) {
        var p: vec3f = rd*d-rel;
        var n: vec2f = vec2f(1.0,0.0);
        if (dot(p.xz,p.xz)>0.0) { n = normalize(p.xz); }
        var light: f32 = sat(dot(n,normalize(vec2f(-0.846,0.54))));
        var detail: f32 = fbm(vec2f(14.01*n.x+5.77*n.y,5.216*p.y));
        var groove: f32 = noise2(vec2f(46.19*n.x+8.7*n.y,15.87*p.y)+vec2f(detail*3.18));
        var bark: vec3f = vec3f(0.289,0.181,0.093)*sq(0.471+detail)*(0.126+groove*1.061);
        bark *= vec3f(0.336,0.389,0.453)+vec3f(1.944,1.24,0.538)*light;
        var knot: f32 = noise2(vec2f(162.3*n.x+115.77*n.y,69.11*p.y)+vec2f(groove*4.36));
        bark *= 0.308+knot*1.023+0.391*detail;
        bark += vec3f(0.153,0.138,0.098)*sq(knot)*smoothstep(0.5,0.74,groove);
        var curl: f32 = noise2(vec2f(33.3*n.x+27.19*n.y,9.11*p.y)+vec2f(2.71*detail));
        bark *= 0.23+1.18*smoothstep(0.19,0.63,curl);
        bark += vec3f(0.26,0.233,0.171)*ridge(curl-0.41,0.049)*groove;
        placeLeaf(bark,barkFade,d,serialBase);
    }

    // Forks grow out on radial axes. Successive ranks alternate sides
    // and bend under the weight of the finer pendulous shoots.
    if (sentinel) {
        for (var j: i32 = 0; j < 17; j++) {
            var k: f32 = f32(j);
            var a: f32 = 2.4*k+seed*10.37+0.34*sin(k*5.12+seed*91.0);
            var axisB: vec2f = vec2f(cos(a),sin(a));
            var plane: vec2f = vec2f(-axisB.y,axisB.x);
            var c: f32 = dot(plane,rd.xz);
            if (abs(c) < 0.029) { continue; }
            var d0: f32 = dot(plane,rel.xz)/c;
            if (d0 < 0.128 || d0 > limit || d0<afterKey.x) { continue; }
            if (filled>8 && d0>branchAt[7].x) { continue; }
            var p: vec3f = (rd*d0-rel)/height;
            var s: f32 = dot(p.xz,axisB);
            if (s < 0.0 || s > 0.222 || p.y < 0.12 || p.y > 1.0) { continue; }
            var id: f32 = hashCell(vec2i(vec2f(87.0,k)));
            var sway: f32 = uniforms.windage*sin(2.0*t+6.0*seed+9.1*p.y+2.13*k)*s*(0.31+2.91*s);
            var arch: f32 = s*(0.73-1.19*id)-s*s*(2.03-3.01*id);
            var tier: f32 = (p.y+arch)*5.11+0.637*k+0.38*cos(k*2.7+seed*18.1)+0.103*k*p.y+sway;
            var rank: f32 = floor(tier);
            var h: f32 = hashCell(vec2i(vec2f(k,rank)));
            var tip: f32 = 0.054+0.237*(1.071-p.y)*(0.48+0.52*h);
            var v: f32 = s/min(tip,0.22);
            if (v > 1.0) { continue; }
            var x: f32 = s*(61.0+51.6*h);
            var kink: f32 = noise2(vec2f(0.71*x,h*67.21));
            var offset: f32 = fract(tier)-0.5+0.029*sin(0.67*x+6.28*h)+0.069*(kink-0.5);
            var aa: f32 = clamp(4.7*d0/(height*min(uniforms.resolution.y,1.26*uniforms.resolution.x)),0.0017,0.022);
            var stem: f32 = abs(offset)-0.0173*sq(1.0-v)-0.0011;
            var stick: f32 = (1.0-smoothstep(-aa,aa,stem))*(1.0-smoothstep(0.81,1.04,v));
            var side: f32 = 2.0*step(0.0,offset)-1.0;
            var len: f32 = abs(offset);
            var fork: f32 = x+0.83*kink+0.39*side-len*(3.71+3.17*kink);
            var sprig: f32 = floor(fork);
            var jitter: f32 = hashCell(vec2i(vec2f(sprig+31.0*rank,k)));
            var reach: f32 = (0.07+0.26*jitter)*(0.27+0.73*sin(v*3.14159))*(0.79-0.21*side);
            var u: f32 = len/max(0.017,reach);
            var rachis: f32 = fract(fork)-0.33-0.21*jitter;
            var small: f32 = 1.0-smoothstep(0.0,0.047+aa*8.0,abs(rachis));
            var flux: f32 = 12.3*len+0.31*jitter+abs(rachis)*(0.47+0.28*h);
            var tuft: f32 = abs(fract(4.31*flux+0.37*side+0.39*rachis)-0.5);
            var fuzz: f32 = noise2(vec2f(x*5.91,offset*53.7)+vec2f(21.14*h));
            var spread: f32 = (0.10+0.41*fuzz)*(1.0-smoothstep(0.31,1.13,u));
            var comb: f32 = 1.0-smoothstep(0.03,0.44,tuft+0.47*abs(rachis)-0.19*fuzz);
            var axisTip: f32 = 0.51*(1.0-smoothstep(0.0,0.037,len));
            var leaf: f32 = max(small,smoothstep(-0.07,0.13,spread-abs(rachis))*comb);
            leaf = max(leaf,axisTip);
            leaf *= 1.0-smoothstep(0.77,1.04,u);
            var opacity: f32 = max(stick,leaf)*smoothstep(0.029,0.32,abs(c));
            opacity *= (1.0-smoothstep(0.911,0.996,p.y))*smoothstep(0.12,0.28,p.y)*(1.0-smoothstep(0.91,1.0,v));
            if (opacity < 0.01) { continue; }
            var key: f32 = sat(0.62+0.234*axisB.y-0.27*axisB.x+0.43*offset+0.21*jitter);
            var leafCol: vec3f = mix(vec3f(0.291,0.091,0.003),vec3f(2.48,1.04,0.021),sq(key)*(0.21+1.19*kink))*(0.44+0.85*fuzz);
            leafCol += vec3f(1.37,0.81,0.17)*sq(key)*sq(fuzz)*v;
            var barkCol: vec3f = vec3f(0.121,0.061,0.021)*(kink+0.17)*(0.31+key);
            var lit: vec3f = mix(leafCol,barkCol,stick);
            placeLeaf(lit,opacity*fade,d0,serialBase+1+j);
        }
    }
    // Sample along a chord of the conifer. Use tree-local coordinates
    // for the shadowed bark, stalks, branching sprays and sunlit tips.
    var span2: f32 = sq(span);
    // Steep rays are nearly parallel to the cylindrical shells.
    // Resolve the same wind-driven sprays at successive crown heights.
    var overhead: f32 = motion*smoothstep(0.52,0.96,abs(rd.y));
    for (var layer: i32 = 0; layer < 20; layer++) {
        var crosscut: bool = layer>=10;
        if (crosscut && overhead<=0.0) { break; }
        if (!crosscut && overhead>=1.0) { continue; }
        var i: i32 = 9-layer;
        var side: f32 = 1.0;
        if (i >= 5) { side = -1.0; }
        var shell: f32 = 0.023+0.038*abs(f32(i)-4.5);
        shell *= 1.0-0.175*sq(sin(57.1*seed+f32(i)*0.42));
        if (!crosscut && span2 > sq(shell)) { continue; }
        var along: f32 = side*sqrt(max(0.0,sq(shell)-span2)/slope2);
        var z: f32 = mid+along*height;
        if (crosscut) {
            i = layer;
            var level: f32 = 0.158+0.083*f32(layer-10)+0.016*sin(seed*37.1+f32(layer)*2.71);
            z = (rel.y+level*height)/rd.y;
        }
        if (z >= limit || z < 0.17 || z<afterKey.x) { continue; }
        if (filled>8 && z>branchAt[7].x) { continue; }
        var u: vec3f = local+rd*along;
        if (crosscut) { u = (rd*z-rel)/height; }
        var l: f32 = length(u.xz);
        if (l>0.214 || l<0.0000001 || u.y < 0.111 || u.y > 1.0 || l > 0.222*(1.0-u.y)+0.067) { continue; }
        var a: f32 = 1.570796327*(2.0*step(0.0,u.z)-1.0);
        if (abs(u.x)>0.0000001) { a = atan2(u.z,u.x); }
        var bough: f32 = sin(4.0*a+seed*15.3);
        var sway: f32 = 0.024*uniforms.windage*cos(2.0*t+seed*17.0+u.y*8.6)*l;
        var needleUV: vec2f = vec2f(u.x+0.79*u.z,u.y+0.211*u.z+sway)*height;
        var mass: f32 = noise2(needleUV*5.39);
        var whorl: f32 = (u.y+sway+0.21*l-0.456*l*l)*15.31+0.31*bough;
        var ring: f32 = floor(whorl);
        var phase: f32 = a*1.273239545+ring*0.618+seed;
        var twist: f32 = fract(phase)-0.5;
        var serial: f32 = floor(phase);
        var tip: f32 = 0.611+0.481*hashCell(vec2i(vec2f(ring,serial-8.0*floor(serial/8.0))));
        var reach: f32 = 0.185*(1.039-u.y)*tip+0.019*mass+0.029;
        var v: f32 = l/reach;
        if (v > 1.07) { continue; }
        var lane: f32 = fract(whorl)-0.501-0.118*twist;
        var twig: f32 = sin(34.0*twist+1.21*ring);
        var branch: f32 = abs(lane);
        var bark: f32 = 1.0-smoothstep(0.013,0.046+0.16*z/71.0,branch);
        var spine: f32 = abs(lane-0.157*abs(twig));
        var spray: f32 = noise2(needleUV*23.77+vec2f(seed*21.0));
        var fine: f32 = mix(noise2(needleUV*95.72),0.51,smoothstep(3.17,13.71,z));
        var leaflets: f32 = 0.552*mass+0.38*spray+0.332*fine-0.288*abs(twist);
        // Separate leaning needles with soft coverage as their spacing
        // approaches the footprint of one pixel on the crown.
        var tuft: f32 = 31.37*needleUV.x+7.39*needleUV.y+3.41*twist+0.37*fine;
        var filament: f32 = fract(tuft)-0.5;
        var blur: f32 = clamp(19.0*z/min(uniforms.resolution.x,uniforms.resolution.y),0.027,0.43);
        var split: f32 = 1.0-smoothstep(0.19-blur,0.19+blur,abs(filament));
        var nearby: f32 = 1.0-smoothstep(2.9,10.7,z);
        leaflets += nearby*0.274*(split-0.45);
        var fill: f32 = leaflets-0.162*v-0.184-1.19*min(spine,branch);
        var opacity: f32 = smoothstep(-0.061,0.103,fill)*smoothstep(0.0,0.23,1.065-v);
        opacity *= smoothstep(0.122,0.26,u.y+0.122*mass-0.079);
        var stick: f32 = bark*sat(1.17-1.46*abs(twist))*(1.0-smoothstep(0.43,0.98,v));
        opacity = max(stick,opacity);
        opacity *= (0.53+0.47*smoothstep(0.013,0.104,l));
        if (crosscut) { opacity *= (1.0-smoothstep(0.189,0.214,l))*overhead; }
        else { opacity *= smoothstep(0.0,0.031,shell-span)*(1.0-overhead); }
        opacity *= 1.0-smoothstep(0.883,1.0,u.y);
        opacity *= 1.0-smoothstep(0.28,0.501,abs(twist));
        if (sentinel) { opacity *= mix(0.219+0.63*smoothstep(6.0,14.0,z),1.0,overhead); }
        if (opacity < 0.029) { continue; }
        var direct: f32 = sat(0.321+0.538*dot(normalize(u.xz),vec2f(-0.881,0.466))+0.232*mass+0.27*v);
        var glow: f32 = sat(0.103+0.63*direct+0.281*v+0.381*(spray-0.51)+0.31*(fine-0.5));
        var sun: f32 = smoothstep(0.934,1.032,seed+uniforms.gold);
        var spruce: vec3f = vec3f(0.063,0.075,0.026)*(0.127+2.75*sq(glow));
        var autumn: vec3f = mix(vec3f(0.114,0.044,0.007),vec3f(2.267,1.037,0.025),sq(glow)*glow);
        var leaf: vec3f = mix(spruce,autumn,sun);
        leaf += vec3f(0.34,0.172,0.044)*pow(fine,6.0)*sun;
        leaf *= 1.0+nearby*0.51*(split-0.45);
        leaf *= (0.26+1.31*v)*(0.14+1.17*mass);
        leaf = mix(leaf,vec3f(0.045,0.022,0.012),stick);
        var mist: f32 = smoothstep(10.0,43.0,z);
        leaf = mix(leaf,vec3f(0.228,0.343,0.511),mist*0.31);
        placeLeaf(leaf,opacity*fade,z,serialBase+18+i);
    }
}

fn forest(ro: vec3f, rd: vec3f, bg: vec4f, t: f32) -> vec4f {
    var result: vec3f = vec3f(0.0);
    var trans: f32 = 1.0;
    var depth: f32 = bg.a;
    var motion: f32 = saffronView();
    afterKey = vec2f(-1.0);
    var tile: vec2i = clamp(vec2i(floor(32.0*rd.xy/max(0.00001,abs(rd.z))))+vec2i(48,40),vec2i(0),vec2i(95,79));
    var masks: vec4f = textureLoad(tilesTex,tile,0);
    var start: i32 = (i32(floor((lineZ()+45.74)*0.5)))%24;
    // The mask covers at most the full tree set. The bound includes
    // every bark, fork and shell even if all enter the same ray.
    for (var batch: i32 = 0; batch<336; batch++) {
        filled = 0;
        for (var group: i32 = 0; group < 4; group++) {
            var bits: u32 = u32(masks[group]);
            for (var k: i32 = 0; k < 24; k++) {
                if (bits == 0u) { break; }
                var first: u32 = bits & (~bits+1u);
                var slot: i32 = i32(bitcast<u32>(f32(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                var rank: i32 = group*6+slot/4;
                var j: i32 = (slot%4)*24+(start+rank)%24;
                var axis: vec4f = textureLoad(rootsTex,vec2i(0,j),0);
                var z: f32 = axis.z;
                if (rd.z<0.0) { axis = rearTree(axis); z = -axis.z; }
                var forward: f32 = max(0.00001,abs(rd.z));
                if (z < -2.26 || z > 44.0 || z > bg.a*forward+2.76) { continue; }
                if (z+0.229*axis.w < afterKey.x*forward) { continue; }
                if (filled>8 && z-0.229*axis.w>branchAt[7].x*forward) { continue; }
                var p: vec3f = ro+rd*(z/forward);
                if ((!rigChanged() || forward>0.67) && (abs(p.x-axis.x) > 0.39*axis.w || p.y > axis.y+axis.w*1.32 || p.y < axis.y-0.32*axis.w)) { continue; }
                var seed: f32 = hashCell(vec2i(vec2f(f32(j),29.0)));
                var fade: f32 = mix(smoothstep(-1.87,-0.56,z),1.0,motion)*(1.0-smoothstep(35.0,44.0,z));
                bole(ro,rd,bg.a,axis,seed,t,j/24==2 && j%8==1,j,fade);
            }
        }
        for (var i: i32 = 0; i<8; i++) {
            if (i>=filled) { break; }
            var sampleLeaf: vec4f = leavesAt[i];
            result += trans*sampleLeaf.a*sampleLeaf.rgb;
            var next: f32 = trans*(1.0-sampleLeaf.a);
            if (trans>0.5 && next<=0.5) { depth = branchAt[i].x; }
            trans = next;
            if (trans<=0.0) { break; }
        }
        if (filled<=8 || trans<0.0000002) { break; }
        afterKey = branchAt[7];
    }
    return vec4f(result+trans*bg.rgb,depth);
}

// Each bank follows the rail parabola. Intersect it in camera space,
// then resolve the taper and wind bend of the blades along its contour.
fn draw(uv: vec2f) -> vec4f {
    var hit: vec4f = textureLoad(routeTex,vec2i(uv*vec2f(textureDimensions(routeTex,0))),0);
    return forest(camera(),viewRay(uv),hit,clockPhase());
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
