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
    orbHeight: f32,
    orbit: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;
@group(0) @binding(5) var peakTex: texture_2d<f32>;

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

fn tau() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }


@group(0) @binding(6) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(7) var<uniform> viewTanHalfFov: f32;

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

fn quarryView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.27,max(0.19*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    var a: f32 = tau();
    return vec3f(2.631*(uniforms.travel-0.5)+0.451*sin(2.0*a),1.071+1.141*uniforms.altitude,3.271*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),7.0);
    var rawEye: vec3f = eye;
    var delta: vec2f = eye.xz-vec2f(0.0,5.73);
    var reach: f32 = length(delta);
    var limit: f32 = 7.79+1.23*smoothstep(11.0,17.0,eye.y);
    var downrange: f32 = smoothstep(0.59,0.98,delta.y/max(0.001,reach));
    limit += 6.17*downrange;
    if (reach>limit-2.37) {
        var beyond: f32 = reach-limit+2.37;
        var scale: f32 = (limit-2.37+2.37*beyond/(2.37+beyond))/reach;
        eye = vec3f(delta.x*scale,eye.y,5.73+delta.y*scale);
    }
    var lobe: f32 = smoothstep(0.29,5.113,abs(eye.x-0.717));
    var chips: f32 = smoothstep(0.87,2.71,eye.z)*(0.84+0.97*lobe);
    var fan: f32 = smoothstep(0.831,2.99,-eye.x)*(1.0-smoothstep(1.21,3.07,abs(eye.z-4.731)));
    var bed: f32 = 0.247+2.37*lobe*lobe+chips+0.741*fan;
    var radial: f32 = length(eye.xz-vec2f(0.513,13.1));
    var belt: f32 = 1.0-smoothstep(6.71,8.97,radial);
    var halo: f32 = 1.0-smoothstep(1.331,5.55,radial);
    var lift: f32 = (4.41+1.971*uniforms.orbHeight)*belt+3.431*halo;
    var rim: f32 = max(0.0,length(eye.xz-vec2f(0.0,6.137))-7.43);
    var terrace: f32 = (1.73-0.29*downrange)*rim+0.43+0.93*smoothstep(0.0,3.0,rim);
    var low: f32 = max(terrace,max(bed,lift));
    if (eye.y<low+0.21) { eye.y = low+0.0441/(low+0.42-eye.y); }
    if (eye.y>17.0) { eye.y = 17.0+7.0*(eye.y-17.0)/(eye.y-10.0); }
    return mix(rawEye,eye,quarryView());
}
fn source() -> vec3f {
    return vec3f(0.513,4.141+1.971*uniforms.orbHeight,13.1);
}
fn viewRay(uv: vec2f) -> vec3f {
    var phase: f32 = tau();
    var tall: f32 = 1.0-smoothstep(0.61,1.37,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.201);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.017*sin(phase)+0.017*sin(3.0*phase));
    var offset: vec3f = source()-shotEye();
    var yaw: f32 = atan2(offset.x,offset.z)-0.193+0.211*tall+0.045*sin(phase)+0.057*sin(2.0*phase);
    var pitch: f32 = atan2(offset.y,length(offset.xz))-0.117-0.051*tall;
    var yz: vec2f = turn(vec2f(film.y,0.989-0.369*tall),-pitch);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-yaw);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn polarity(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }

fn reciprocal(ray: vec3f) -> vec3f {
    var direction: vec3f = 2.0*step(vec3f(0.0),ray)-vec3f(1.0);
    return direction/max(abs(ray),vec3f(0.0000001));
}

// Transform into crystal coordinates before clipping. Each cut removes
// a pair of opposing corners. The same planes give the normals at the hit.
fn cutA(k: f32) -> vec3f { return vec3f(1.0,0.193*k,0.83); }
fn cutB(k: f32) -> vec3f { return vec3f(-0.78,0.127*k,1.0); }
fn cutC(k: f32) -> vec3f { return vec3f(0.63*k,1.0,-0.97); }
fn cutD(k: f32) -> vec3f { return vec3f(-0.41,1.0,0.91); }
fn cutE(k: f32) -> vec3f { return vec3f(1.0,-1.0,0.29*k); }
fn cutF(k: f32) -> vec3f { return vec3f(0.88,0.86,-0.19*k); }

fn limitsA(k: f32, blocky: f32) -> vec3f {
    return vec3f(1.21+0.17*k,1.32-0.19*k,1.28+0.23*k)+vec3f(0.391,0.397,0.711)*blocky;
}
fn limitsB(k: f32, blocky: f32) -> vec3f {
    return vec3f(1.42-0.21*k,1.19+0.19*k,1.22-0.11*k)+vec3f(0.771,0.791,0.633)*blocky;
}

fn clipSlabs(o: vec3f, d: vec3f, ext: vec3f, span: vec2f) -> vec2f {
    var inv: vec3f = reciprocal(d);
    var a: vec3f = (-ext-o)*inv;
    var b: vec3f = (ext-o)*inv;
    var enter: vec3f = min(a,b);
    var leave: vec3f = max(a,b);
    return vec2f(max(max(enter.x,enter.y),max(enter.z,span.x)),min(min(leave.x,leave.y),min(leave.z,span.y)));
}
fn axesA(q: vec3f, k: f32) -> vec3f {
    return vec3f(dot(cutA(k),q),dot(cutB(k),q),dot(cutC(k),q));
}
fn axesB(q: vec3f, k: f32) -> vec3f {
    return vec3f(dot(cutD(k),q),dot(cutE(k),q),dot(cutF(k),q));
}
// Cut fissures into the solid after analytic clipping. The interval
// bounds the search even for a grazing ray through a narrow chip.
fn facets(p: vec3f) -> vec3f {
    return vec3f(dot(p,vec3f(1.91,-0.31,0.57)),dot(p,vec3f(0.51,1.37,0.47)),dot(p,vec3f(-0.91,0.69,2.11)));
}
fn chisel(q: vec3f, k: f32) -> f32 {
    var p: vec3f = q+vec3f(k,0.411*k,-0.731*k);
    var a: vec3f = abs(fract(facets(p))-vec3f(0.5));
    var ridge: f32 = max(a.x,max(a.y,a.z));
    var b: vec3f = abs(fract(4.37*p.zxy+1.61*a)-vec3f(0.5));
    var seam: f32 = min(b.x,min(b.y,b.z));
    return 0.009+0.149*ridge+0.119*seam+0.183*max(0.0,0.161-abs(a.x-a.y));
}
fn relief(q: vec3f, k: f32) -> f32 {
    var r: vec3f = max(abs(q),max(abs(axesA(q,k))/limitsA(k,0.0),abs(axesB(q,k))/limitsB(k,0.0)));
    return max(r.x,max(r.y,r.z))-1.0+chisel(q,k);
}
// Walk the ray between creases of the folded coordinates. While those
// slopes are fixed, the active support planes bound the largest facets
// from below. The seam can close from either side of each groove.
fn nearestCut(v: vec3f) -> f32 { return min(v.x,min(v.y,v.z)); }
fn leading(p: vec3f, slope: vec3f) -> vec2f {
    var x: vec3f = abs(p);
    if (x.x>=max(x.y,x.z)) { return vec2f(x.x,polarity(p.x)*slope.x); }
    if (x.y>=x.z) { return vec2f(x.y,polarity(p.y)*slope.y); }
    return vec2f(x.z,polarity(p.z)*slope.z);
}
fn crag(o: vec3f, d: vec3f, k: f32, span: vec2f) -> f32 {
    var u: vec3f = facets(d);
    var delta: vec3f = reciprocal(u);
    var offsets: vec3f = vec3f(k,0.411*k,-0.731*k);
    var da: vec3f = axesA(d,k)/limitsA(k,0.0);
    var db: vec3f = axesB(d,k)/limitsB(k,0.0);
    var speed: f32 = max(length(d),0.0001);
    var eps: f32 = 0.000012/speed;
    var entry: vec3f = o+d*span.x;
    var t: f32 = 0.0;
    for (var j: i32 = 0; j<96; j++) {
        var q: vec3f = entry+d*t;
        var p: vec3f = q+offsets;
        var m: vec3f = facets(p);
        var f: vec3f = fract(m)-vec3f(0.5);
        var a: vec3f = abs(f);
        var slope: vec3f = u*(2.0*step(vec3f(0.0),f)-vec3f(1.0));
        var nextFold: vec3f = (0.5*step(vec3f(0.0),u)-0.5*fract(2.0*m))*delta;
        var stopAt: f32 = nearestCut(nextFold+vec3f(1000000.0)*(vec3f(1.0)-step(vec3f(0.0000001),abs(u))));
        var b: vec3f = fract(4.37*p.zxy+1.61*a+vec3f(0.5));
        var dbdt: vec3f = 4.37*d.zxy+1.61*slope;
        var plane: vec2f = leading(q,d);
        var pa: vec2f = leading(axesA(q,k)/limitsA(k,0.0),da);
        var pb: vec2f = leading(axesB(q,k)/limitsB(k,0.0),db);
        if (pa.x>plane.x) { plane = pa; }
        if (pb.x>plane.x) { plane = pb; }
        var ridge: vec2f = leading(f,u);
        var width: f32 = a.x-a.y;
        var rate: f32 = polarity(width)*(slope.x-slope.y);
        if (rate<0.0) { stopAt = min(stopAt,-abs(width)/rate); }
        var lip: vec2f = vec2f(0.161-abs(width),-rate);
        var g: vec2f = plane+vec2f(-0.992,0.0)+0.149*ridge+0.183*step(0.0,lip.x)*lip;
        var left: vec3f = vec3f(g.x)+0.119*b;
        var right: vec3f = vec3f(g.x)+0.119*(vec3f(1.0)-b);
        if (nearestCut(min(left,right))<0.000002) { return span.x+t; }
        var rise: vec3f = vec3f(g.y)+0.119*dbdt;
        var fall: vec3f = vec3f(g.y)-0.119*dbdt;
        var skip: f32 = nearestCut(min(left/max(vec3f(0.0000001),-rise),right/max(vec3f(0.0000001),-fall)));
        t += max(eps,min(stopAt,skip));
        if (t>=span.y-span.x) { break; }
    }
    return span.y;
}
// Continue the original bench around the open arc. Match the phase of
// the strata at both joins without a discontinuity across the rear axis.
fn bankPose(id: i32) -> mat4x4f {
    var s: f32 = f32(id+864);
    var level: f32 = f32(id/17);
    var sector: f32 = f32(id%17);
    var a: f32 = hashCell(vec2i(vec2f(s,3.0)));
    var b: f32 = hashCell(vec2i(vec2f(s,7.0)));
    var c: f32 = hashCell(vec2i(vec2f(s,41.0)));
    var d: f32 = hashCell(vec2i(vec2f(s,21.0)));
    var angle: f32 = 3.14159265359+(sector-8.0)*0.11767696151+0.04403*sin(level*1.317)+0.010829*(a-0.5);
    var join: f32 = smoothstep(2.0825,4.20068530718,angle);
    var strata: f32 = angle*7.73+1.696460033*join;
    var seam: f32 = 0.117*sin(strata+level*1.13)+0.091*cos(17.71*angle+1.822123739*join)+0.151*(d-0.5);
    var r: f32 = 9.971+level*1.419+seam;
    var shelf: f32 = 1.734+0.139*cos(angle*5.713+1.731+1.803274183*join);
    var top: f32 = shelf*(level+1.0)+0.339*(b-0.531)+0.213*sin(strata+level);
    var halfH: f32 = 1.568+0.229*c;
    var center: vec3f = vec3f(r*sin(angle),top-halfH,6.137+r*cos(angle));
    var yaw: f32 = angle+0.137*(a-0.491);
    var axis: vec3f = normalize(vec3f(0.231*(a-0.5),1.0,0.181*(c-0.39)));
    var right: vec3f = normalize(cross(axis,vec3f(sin(yaw),0.0,cos(yaw))));
    var front: vec3f = cross(right,axis);
    return mat4x4f(vec4f(center,c),vec4f(right,(0.0717+0.009*b)*r),vec4f(axis,halfH),vec4f(front,1.137+0.317*c));
}

fn backCut(eye: vec3f, ray: vec3f, prior: vec2f) -> vec2f {
    var best: vec2f = prior;
    var box: vec2f = clipSlabs(eye-vec3f(0.0,6.5,-6.0),ray,vec3f(21.5,9.8,10.0),vec2f(0.0,prior.x));
    if (box.x>=box.y) { return prior; }
    var p: vec2f = eye.xz-vec2f(0.0,6.137);
    var v: vec2f = ray.xz;
    var speed: f32 = dot(v,v);
    var along: f32 = -dot(p,v);
    var perp: f32 = sq(p.x*v.y-p.y*v.x);
    var invY: f32 = polarity(ray.y)/max(0.0000001,abs(ray.y));
    // Clip to a horizontal band and an annulus per bench. The polar
    // angle varies monotonically across each surviving chord.
    for (var tier: i32 = 0; tier<8; tier++) {
        var level: f32 = f32(tier);
        var lo: f32 = (1.595*(level+1.0)-4.49-eye.y)*invY;
        var hi: f32 = (1.873*(level+1.0)+0.88-eye.y)*invY;
        var start: f32 = max(box.x,min(lo,hi));
        var stop: f32 = min(best.x,min(box.y,max(lo,hi)));
        if (start>=stop) { continue; }
        var r: f32 = 9.971+level*1.419;
        var gapLo: f32 = stop;
        var gapHi: f32 = stop;
        if (speed>0.00000001) {
            var outer: f32 = sq(r+2.49)*speed-perp;
            if (outer<=0.0) { continue; }
            var reach: f32 = sqrt(outer);
            start = max(start,(along-reach)/speed);
            stop = min(stop,(along+reach)/speed);
            if (start>=stop) { continue; }
            var inner: f32 = sq(r-2.23)*speed-perp;
            gapLo = stop;
            gapHi = stop;
            if (inner>0.0) {
                var radius: f32 = sqrt(inner);
                gapLo = clamp((along-radius)/speed,start,stop);
                gapHi = clamp((along+radius)/speed,start,stop);
            }
        }
        var shift: f32 = 0.04403*sin(level*1.317);
        var spread: f32 = atan2(0.081*r+0.49,r-2.23)+0.007;
        for (var piece: i32 = 0; piece<2; piece++) {
            var nearT: f32 = start;
            var farT: f32 = min(gapLo,best.x);
            if (piece==1) { nearT = gapHi; farT = min(stop,best.x); }
            if (nearT>=farT) { continue; }
            var a: vec2f = p+v*nearT;
            var b: vec2f = p+v*farT;
            var first: f32 = atan2(-a.x,-a.y)-shift;
            var last: f32 = atan2(-b.x,-b.y)-shift;
            var lower: i32 = max(0,8+i32(ceil((min(first,last)-spread)/0.11767696151)));
            var upper: i32 = min(16,8+i32(floor((max(first,last)+spread)/0.11767696151)));
            for (var sector: i32 = lower; sector<=upper; sector++) {
                var id: i32 = tier*17+sector;
                var frame: mat4x4f = bankPose(id);
                var u: vec4f = frame[1];
                var up: vec4f = frame[2];
                var w: vec4f = frame[3];
                var size: vec3f = vec3f(u.w,up.w,w.w);
                var rel: vec3f = eye-frame[0].xyz;
                var o: vec3f = vec3f(dot(rel,u.xyz),dot(rel,up.xyz),dot(rel,w.xyz))/size;
                var d: vec3f = vec3f(dot(ray,u.xyz),dot(ray,up.xyz),dot(ray,w.xyz))/size;
                var span: vec2f = clipSlabs(o,d,vec3f(1.0),vec2f(0.0,best.x));
                if (span.y<=span.x) { continue; }
                var key: f32 = frame[0].w;
                span = clipSlabs(axesA(o,key),axesA(d,key),limitsA(key,1.0),span);
                span = clipSlabs(axesB(o,key),axesB(d,key),limitsB(key,1.0),span);
                if (span.y<=span.x) { continue; }
                var depth: f32 = span.x;
                if (depth<=0.0) { depth = span.y; }
                if (depth<best.x) { best = vec2f(depth,f32(864+id)); }
            }
        }
    }
    return best;
}

fn trace(eye: vec3f, ray: vec3f, dir: vec3f, row: i32, limit: f32) -> vec2f {
    var moving: bool = quarryView()>0.0;
    var best: vec2f = vec2f(limit,-1.0);
    var slope: vec2f = dir.xy/max(vec2f(0.000001),abs(dir.xy)+vec2f(abs(dir.z)));
    var cell: vec2i = clamp(vec2i((slope+vec2f(1.0))*vec2f(48.0,32.0)),vec2i(0),vec2i(95,63));
    for (var g: i32 = 0; g<9; g++) {
        var bits: vec4f = textureLoad(binsTex,cell+vec2i(96*g,row),0);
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
                var test: vec2f = clipSlabs(rel,ray,box,vec2f(0.0,best.x));
                if (test.y<=test.x) { continue; }
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var size: vec3f = max(vec3f(u.w,v.w,w.w),vec3f(0.0001));
                var o: vec3f = vec3f(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz))/size;
                var d: vec3f = vec3f(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz))/size;
                var span: vec2f = clipSlabs(o,d,vec3f(1.0),vec2f(0.0,best.x));
                if (span.y<=span.x) { continue; }
                var k: f32 = center.w;
                var wall: f32 = 1.0-step(288.0,f32(i));
                span = clipSlabs(axesA(o,k),axesA(d,k),limitsA(k,wall),span);
                span = clipSlabs(axesB(o,k),axesB(d,k),limitsB(k,wall),span);
                if (span.y<=span.x) { continue; }
                var chipped: bool = i>=288 && i<480;
                if (span.x<=0.0) {
                    if (!moving) { continue; }
                    if (!chipped) {
                        // A closer object can truncate the far bound.
                        if (span.y<best.x) { best = vec2f(span.y,f32(i)); }
                        continue;
                    }
                    // The envelope can contain the eye while a fissure is empty.
                    // Match the surface bias of crag before selecting the crossing.
                    var room: f32 = 0.001-relief(o,k);
                    if (room>= -0.000002) {
                        var stepScale: f32 = 1.0/max(length(d),0.0001);
                        var depth: f32 = 0.0;
                        for (var it: i32 = 0; it<256; it++) {
                            // Bound support, ridge, groove and lip slopes in local space.
                            var nextT: f32 = min(span.y,depth+max(0.0001,0.27*room)*stepScale);
                            // Reserve the tail for grazing passages along a groove.
                            if (it>=224) {
                                nextT = max(nextT,depth+(span.y-depth)/f32(256-it));
                            }
                            room = 0.001-relief(o+d*nextT,k);
                            if (room<=0.0) {
                                if (it>=224 || nextT>=span.y) {
                                    for (var n: i32 = 0; n<8; n++) {
                                        var mid: f32 = 0.5*(depth+nextT);
                                        if (relief(o+d*mid,k)<0.001) { depth = mid; }
                                        else { nextT = mid; }
                                    }
                                }
                                if (nextT<best.x) { best = vec2f(nextT,f32(i)); }
                                break;
                            }
                            if (nextT>=span.y) { break; }
                            depth = nextT;
                        }
                        continue;
                    }
                }
                if (chipped) { span.x = crag(o,d,k,span); }
                if (span.x>0.0 && span.x<span.y) { best = vec2f(span.x,f32(i)); }
            }
        }
    }
    return best;
}
// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.

fn pitDepth(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var origin: vec2f = eye.xz/0.084+vec2f(319.5,85.5);
    var velocity: vec2f = ray.xz/0.084;
    var inv: vec2f = reciprocal(ray).xz*0.084;
    var dir: vec2f = step(vec2f(0.0),velocity);
    var span: f32 = min(33.0,limit);
    if (quarryView()>0.0) { span = min(46.0,limit); }
    var a: f32 = 0.0;
    var checkTo: f32 = 0.0;
    for (var k: i32 = 0; k<256; k++) {
        if (a>=span) { break; }
        var h: f32 = eye.y+ray.y*a;
        if (ray.y>=0.0 && h>3.34) { break; }
        var g: vec2f = origin+velocity*(a+0.000015);
        if (min(g.x,g.y)<0.0 || g.x>=639.0 || g.y>=511.0) { break; }
        if (a>=checkTo-0.00001) {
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
        var h00: f32 = textureLoad(landTex,i,0).x;
        var h10: f32 = textureLoad(landTex,i+vec2i(1,0),0).x;
        var h01: f32 = textureLoad(landTex,i+vec2i(0,1),0).x;
        var h11: f32 = textureLoad(landTex,i+vec2i(1,1),0).x;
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
    return 180.0;
}
// A bank of spoil fills the backs of the benches and grades into the
// broken plain. Heights live at shared grid vertices in world space.
fn quarryBank(id: vec2f, view: f32) -> f32 {
    var v: vec2f = id*1.571;
    var radius: f32 = length(v);
    if (radius<9.171) { return -0.083; }
    var q: vec2f = vec2f(dot(v,vec2f(0.087,0.043)),dot(v,vec2f(-0.043,0.087)));
    var dust: f32 = noise2(q);
    var block: f32 = hashCell(vec2i(id));
    var bearing: f32 = (v.y-0.119*v.x)/radius;
    var exposure: f32 = 1.0-0.273*smoothstep(0.239,0.973,bearing);
    var ramp: f32 = 1.137*min(10.93,radius-10.311)*exposure;
    ramp += 0.47*(dust-0.5)+0.39*(block-0.5);
    var apron: f32 = smoothstep(20.711,30.19,radius+1.39*(dust-0.5));
    var bed: f32 = ramp;
    if (apron>0.0) {
        var fold: f32 = noise2(q*0.517+vec2f(0.673*dust,0.341*dust));
        var vein: f32 = 1.0-abs(2.0*noise2(q*1.713+vec2f(1.741,5.371))-1.0);
        var mesas: f32 = smoothstep(0.23,0.879,0.71*fold+0.391*dust);
        var hills: f32 = 2.719+0.679*block+1.191*dust+mesas*(5.417+2.971*vein);
        var rim: f32 = smoothstep(35.73,54.77,radius)*(1.0-smoothstep(59.71,71.13,radius));
        hills += rim*(2.51+3.11*dust);
        bed = mix(ramp,hills,apron);
    }
    // The rear edge of the old atlas lies under the bank even during a
    // small camera departure. The front ledges retain their authored cut.
    var rear: f32 = smoothstep(6.7,10.9,-v.y);
    var weight: f32 = max(view,rear);
    return mix(-0.083,bed,weight);
}

fn bankCorners(id: vec2f, view: f32) -> vec4f {
    return vec4f(quarryBank(id,view),quarryBank(id+vec2f(1.0,0.0),view),
                quarryBank(id+vec2f(0.0,1.0),view),quarryBank(id+vec2f(1.0),view));
}

// Solve the height gap on each bilinear patch before crossing its edge.
// Traversal starts inside the pit. Once the ray exits a cell it cannot
// return to it, so only the new pair of corners needs evaluating.
fn bankDepth(eye: vec3f, ray: vec3f, limit: f32, view: f32) -> f32 {
    if (ray.y>=0.0 && eye.y>=19.0) { return 180.0; }
    var origin: vec2f = (eye.xz-vec2f(0.0,6.137))/1.571;
    var velocity: vec2f = ray.xz/1.571;
    var dir: vec2f = step(vec2f(0.0),velocity);
    var stride: vec2f = dir*2.0-vec2f(1.0);
    var inv: vec2f = stride/max(abs(velocity),vec2f(0.0000001));
    var id: vec2f = floor(origin);
    var exitAt: vec2f = (id+dir-origin)*inv;
    var hop: vec2f = abs(inv);
    var a: f32 = 0.0;
    var h: vec4f = bankCorners(id,view);
    for (var k: i32 = 0; k<84; k++) {
        var b: f32 = min(limit,min(exitAt.x,exitAt.y));
        var y: f32 = eye.y+a*ray.y;
        if (min(y,eye.y+b*ray.y)<=max(max(h.x,h.y),max(h.z,h.w))) {
            var uv: vec2f = origin+velocity*a-id;
            var sl: vec2f = vec2f(h.y-h.x,h.z-h.x);
            var twist: f32 = h.x-h.y-h.z+h.w;
            var c: f32 = y-h.x-dot(uv,sl)-twist*uv.x*uv.y;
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
        if (b>=limit || (ray.y>=0.0 && y>=19.0)) { break; }
        if (exitAt.x<=exitAt.y) {
            id.x += stride.x;
            exitAt.x += hop.x;
            var low: f32 = quarryBank(id+vec2f(dir.x,0.0),view);
            var high: f32 = quarryBank(id+vec2f(dir.x,1.0),view);
            if (stride.x>0.0) { h = vec4f(h.y,low,h.w,high); }
            else { h = vec4f(low,h.x,high,h.z); }
        } else {
            id.y += stride.y;
            exitAt.y += hop.y;
            var low: f32 = quarryBank(id+vec2f(0.0,dir.y),view);
            var high: f32 = quarryBank(id+vec2f(1.0,dir.y),view);
            if (stride.y>0.0) { h = vec4f(h.z,h.w,low,high); }
            else { h = vec4f(low,high,h.x,h.y); }
        }
        a = b;
    }
    return 180.0;
}

fn terrain(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var view: f32 = quarryView();
    var land: f32 = pitDepth(eye,ray,limit);
    if (view<=0.0) { return land; }
    return min(land,bankDepth(eye,ray,min(limit,land),view));
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var v: vec3f = source()-eye;
    var d: f32 = dot(v,ray);
    var radial: vec3f = v-ray*d;
    var h: f32 = 2.941*2.941-dot(radial,radial);
    var limit: f32 = 55.0+30.0*quarryView();
    var index: f32 = -1.0;
    if (h>0.0 && (d>0.0 || d*d<h)) {
        limit = d-sqrt(h);
        if (limit<=0.0) { limit = d+sqrt(h); }
        index = -2.0;
    }
    var hit: vec2f = trace(eye,ray,ray,0,limit);
    hit = backCut(eye,ray,hit);
    if (hit.y<0.0) { hit.y = index; }
    var floorD: f32 = terrain(eye,ray,hit.x);
    if (floorD<hit.x) { hit = vec2f(floorD,-3.0); }
    return vec4f(hit,0.0,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
