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
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var depthTex: texture_2d<f32>;
@group(0) @binding(3) var poseTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;
@group(0) @binding(5) var solarTex: texture_2d<f32>;
@group(0) @binding(6) var vaporTex: texture_2d<f32>;
@group(0) @binding(7) var curtainTex: texture_2d<f32>;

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

fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    let i = vec2i(coord);
    let u = fract(coord);
    let a = mix(textureLoad(vaporTex,i,0),textureLoad(vaporTex,i+vec2i(1,0),0),u.x);
    let b = mix(textureLoad(vaporTex,i+vec2i(0,1),0),textureLoad(vaporTex,i+vec2i(1,1),0),u.x);
    let f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
fn pitFloor(p: vec2f) -> f32 {
    var pixel: vec2f = clamp(p/0.084+vec2f(319.5,85.5),vec2f(0.0),vec2f(638.999,510.999));
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).r,textureLoad(landTex,i+vec2i(1,0),0).r,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).r,textureLoad(landTex,i+vec2i(1,1),0).r,f.x),f.y);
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

fn floorAt(p: vec2f) -> f32 {
    var view: f32 = quarryView();
    var land: f32 = pitFloor(p);
    if (view<=0.0) { return land; }
    var point: vec2f = (p-vec2f(0.0,6.137))/1.571;
    var h: vec4f = bankCorners(floor(point),view);
    var f: vec2f = fract(point);
    var bank: f32 = mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
    if (abs(p.x)>26.838 || p.y< -7.182 || p.y>35.742) { return bank; }
    return max(land,bank);
}

fn transmission(p: vec3f) -> f32 {
    var v: vec3f = p-source();
    if (v.y>=-0.002) { return 1.0; }
    var pixel: vec2f = (v.xz/(abs(v.xz)-vec2f(v.y))+vec2f(1.0))*192.0-vec2f(0.5);
    var uv: vec2f = clamp(pixel,vec2f(0.0),vec2f(382.999));
    var base: vec2i = vec2i(uv);
    var f: vec2f = fract(uv);
    var z: vec4f = vec4f(textureLoad(solarTex,base,0).x,textureLoad(solarTex,base+vec2i(1,0),0).x,
                  textureLoad(solarTex,base+vec2i(0,1),0).x,textureLoad(solarTex,base+vec2i(1,1),0).x);
    var amount: vec4f = smoothstep(vec4f(-0.471),vec4f(0.041),z-vec4f(length(v)));
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    return mix(1.0,light,smoothstep(0.0,0.38,-v.y));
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
// Use the nearest face for lighting and the runner-up for edge highlights.
fn surface(q: vec3f, k: f32, wall: f32) -> vec3f {
    var a: vec3f = axesA(q,k)/limitsA(k,wall);
    var b: vec3f = axesB(q,k)/limitsB(k,wall);
    var rank: vec3f = max(abs(q),max(abs(a),abs(b)));
    var m: f32 = max(rank.x,max(rank.y,rank.z));
    if (m==abs(q.x)) { return vec3f(polarity(q.x),0.0,0.0); }
    if (m==abs(q.y)) { return vec3f(0.0,polarity(q.y),0.0); }
    if (m==abs(q.z)) { return vec3f(0.0,0.0,polarity(q.z)); }
    if (m==abs(a.x)) { return cutA(k)*polarity(a.x); }
    if (m==abs(a.y)) { return cutB(k)*polarity(a.y); }
    if (m==abs(a.z)) { return cutC(k)*polarity(a.z); }
    if (m==abs(b.x)) { return cutD(k)*polarity(b.x); }
    if (m==abs(b.y)) { return cutE(k)*polarity(b.y); }
    return cutF(k)*polarity(b.z);
}
fn arris(q: vec3f, k: f32, wall: f32) -> f32 {
    var a: vec3f = abs(axesA(q,k)/limitsA(k,wall));
    var b: vec3f = abs(axesB(q,k)/limitsB(k,wall));
    var c: vec3f = abs(q);
    var top: vec3f = max(a,max(b,c));
    var mid: vec3f = min(max(a,b),max(min(a,b),c));
    var next: f32 = max(mid.x,max(mid.y,mid.z));
    next = max(next,min(max(top.x,top.y),max(min(top.x,top.y),top.z)));
    return 1.0-next;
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

fn crystal(p: vec3f, ray: vec3f, hit: vec2f, sunlit: f32) -> vec3f {
    var i: i32 = i32(hit.y);
    var origin: vec4f = vec4f(0.0);
    var u: vec4f = vec4f(0.0);
    var v: vec4f = vec4f(0.0);
    var w: vec4f = vec4f(0.0);
    if (i>=864) {
        i -= 864;
        var frame: mat4x4f = bankPose(i);
        origin = frame[0];
        u = frame[1];
        v = frame[2];
        w = frame[3];
    } else {
        origin = textureLoad(poseTex, vec2i(0, i), 0);
        u = textureLoad(poseTex, vec2i(1, i), 0);
        v = textureLoad(poseTex, vec2i(2, i), 0);
        w = textureLoad(poseTex, vec2i(3, i), 0);
    }
    var rel: vec3f = p - origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    var size: vec3f = max(vec3f(u.w,v.w,w.w),vec3f(0.0001));
    var key: f32 = origin.w;
    var wall: f32 = 1.0-step(288.0,f32(i));

    var unit: vec3f = q/size;
    var norm: vec3f = surface(unit,key,wall)/size;
    if (i>=288 && i<480) {
        var e: vec3f = vec3f(0.0057,0.0,0.0);
        var slope: vec3f = vec3f(relief(unit+e,key),relief(unit+e.yxz,key),relief(unit+e.zyx,key));
        var other: vec3f = vec3f(relief(unit-e,key),relief(unit-e.yxz,key),relief(unit-e.zyx,key));
        norm = (slope-other+0.0047*norm*size)/size;
    }
    var normal: vec3f = normalize(u.xyz*norm.x+v.xyz*norm.y+w.xyz*norm.z);
    var edge: f32 = arris(unit,key,wall);
    var face: vec2f = vec2f(q.x+q.z*0.483+7.71*key,q.y+q.z*0.391-5.69*key);
    var scale: f32 = 1.0/max(0.127,0.34*(size.x+size.y+size.z));
    var stone: vec2f = face*scale;
    var coord: vec3f = q*scale;
    var gem: vec2f = volumeAt(coord*1.171+vec3f(key));
    var grit: vec2f = volumeAt(coord*4.11);
    var grain: f32 = 0.29*fbm(stone*5.4)+0.49*gem.x+0.22*grit.x;
    var flute: f32 = noise2(vec2f(stone.x*16.5+grain*1.4,stone.y*1.4));
    var chip: f32 = noise2(stone*37.0);
    var fissure: f32 = abs(noise2(vec2f(stone.x*11.31+0.379*grain,stone.y*1.31))-0.5);
    var cut: f32 = 1.0-smoothstep(0.0,0.051,fissure);
    var n: vec3f = normalize(normal+vec3f((flute-0.5)*0.25,0.047*grit.y,(grain-0.5)*0.23)+0.041*gem.y*u.xyz);
    var light: vec3f = normalize(source()-p);
    var direct: f32 = sat(dot(light,n));
    var spec: f32 = pow(sat(dot(reflect(ray,n),light)),29.0);
    var edgeLight: f32 = pow(sat(1.0-abs(dot(n,ray))),2.8);
    var glint: f32 = exp(-max(0.0,edge)*153.0)*(0.17+0.73*chip);
    if (i>=480) {
        var obsidian: vec3f = mix(vec3f(0.015,0.006,0.028),vec3f(0.16,0.08,0.24),grain);
        var rim: f32 = 0.61*pow(edgeLight,1.35)+0.69*glint;
        return obsidian*(0.68+2.19*direct)+vec3f(1.95,1.35,2.75)*(rim*(0.69+1.137*direct)+0.291*sq(direct));
    }
    var rock: vec3f = mix(vec3f(0.007,0.002,0.016),vec3f(0.139,0.061,0.231),sat(sq(grain)*0.72+flute*0.23));
    var melt: f32 = smoothstep(0.19,0.791,grain+0.37*(flute-0.5));
    if (i<288) {
        // Quartz follows a tilted geological bed through adjacent cuts.
        var bed: f32 = p.y+0.063*p.x+0.117*sin(0.35*p.x+0.21*p.z);
        var bank: vec2f = vec2f(p.x+0.73*p.z,p.z-0.73*p.x);
        var pocket: f32 = noise2(bank*0.317+vec2f(1.0,0.47)*bed);
        var weather: f32 = sat(0.57*pocket+0.28*flute+0.15*grit.x);
        var strata: f32 = bed+0.163*(pocket-0.5)+0.083*(flute-0.5)+0.133*(grain-0.5);
        var lens: f32 = min(abs(strata-2.373)+0.391*(1.0-smoothstep(4.317,9.71,abs(p.x))),min(abs(strata-5.391),abs(strata-9.193)));
        var breadth: f32 = 0.033+0.189*weather;
        var veinA: f32 = (1.0-smoothstep(breadth-0.021,breadth+0.021,lens))*smoothstep(0.21,0.453,weather);
        var veinB: f32 = exp(-81.0*abs(lens-breadth*1.97));
        var quartz: vec3f = mix(vec3f(0.39,0.23,0.51),vec3f(0.91,0.73,1.13),smoothstep(0.23,0.67,weather));
        glint *= 0.045+0.831*smoothstep(0.51,0.791,weather+0.17*(chip-0.5));
        rock = mix(rock,quartz,sat(veinA+veinB*0.253)*(0.391+0.531*melt));
        rock *= 0.63+0.51*flute;
        rock += vec3f(0.167,0.109,0.271)*smoothstep(0.79,0.957,normal.y)*(0.531+0.71*grain);
    }
    var reflectance: f32 = (0.017+0.983*sq(melt))*(0.37+0.83*chip);
    var lit: vec3f = rock*(0.31+1.17*direct)*(0.37+0.63*sunlit)*(1.0-0.81*cut);
    lit += vec3f(1.33,0.89,1.78)*spec*reflectance*sunlit;
    lit += vec3f(0.84,0.46,1.35)*(edgeLight*0.39*reflectance+glint*(0.049+0.547*direct));
    if (i>=288) {
        var quartz: f32 = exp(-44.0*abs(gem.x+0.13*(grit.x-0.5)-0.57));
        var sparkle: f32 = sat(dot(light,n)+0.67)*smoothstep(0.27,0.741,grain);
        var wet: f32 = pow(sat(dot((light-ray)/max(length(light-ray),0.0001),n)),13.0);
        lit += vec3f(0.91,0.61,1.33)*(0.157*quartz+wet*(0.37+0.73*melt)+0.863*glint)*sparkle;
        var micro: f32 = sat(grain+0.071*grit.y);
        var sky: vec3f = vec3f(0.941,0.581,1.47);
        var ribbon: f32 = smoothstep(0.19,0.91,1.0-abs(dot(ray,n)));
        var ridge: f32 = pow(sat(reflect(ray,n).y),4.0);
        lit += sky*(0.039+0.391*ribbon+0.219*ridge)*sq(micro);
        lit += vec3f(1.41,1.21,1.53)*pow(sat(dot(reflect(ray,n),light)),11.0)*(0.13+0.91*micro);
        lit += vec3f(1.29,0.97,1.527)*(glint+0.137*quartz)*sq(micro)*0.593;
    }
    return lit;
}
fn basin(p: vec3f, ray: vec3f, t: f32, sunlit: f32) -> vec3f {
    var d: vec2f = vec2f(0.072, 0.0);
    var norm: vec3f = normalize(vec3f(
        floorAt(p.xz - d) - floorAt(p.xz + d),
        0.144,
        floorAt(p.xz - d.yx) - floorAt(p.xz + d.yx)
    ));
    var fine: f32 = fbm(p.xz * 14.5);
    var facet: f32 = noise2(p.xz * 34.0 + vec2f(fine * 2.2, -fine * 1.8));
    var field: f32 = fbm(p.xz * 1.9);
    // Crystalline cleavage normal perturbation for faceted foreground amethyst boulders
    var pool: f32 = 1.0-smoothstep(0.0,0.027,p.y);
    var wave: f32 = noise2(p.xz*vec2f(3.7,31.0)+vec2f(0.29*sin(t),0.58*cos(t)));
    var ripple: vec3f = vec3f(0.043*(facet-0.5),1.0,0.251*(wave-0.5));
    var grit: vec3f = vec3f((facet-0.5)*0.731,0.0,(fine-0.5)*0.751);
    var planes: vec3f = floor(norm*7.0+grit*2.0+vec3f(0.5))/7.0;
    var cn: vec3f = normalize(mix(planes+grit*0.73,ripple,pool));

    var orbPos: vec3f = source();
    var toOrb: vec3f = normalize(orbPos - p);
    var orbLit: f32 = sat(dot(cn, toOrb));
    var spec: f32 = pow(sat(dot(reflect(ray, cn), toOrb)), 77.0);
    var rim: f32 = pow(1.0 - sat(-dot(cn, ray)), 3.2);

    // Dark obsidian-amethyst talus rubble + glistening smooth flat quarry floor sheen
    var flatBasin: f32 = 1.0 - smoothstep(0.22, 1.35, abs(p.y));
    var darkAmethyst: vec3f = vec3f(0.032, 0.010, 0.058);
    var crystalViolet: vec3f = vec3f(0.12, 0.061, 0.19);
    var quartzGlint: vec3f = vec3f(0.88, 0.72, 1.15);
    var soil: vec3f = mix(darkAmethyst, crystalViolet, smoothstep(0.28, 0.74, field * 0.65 + facet * 0.35));
    // Crisp crystalline white mineral glint on faceted foreground edges
    var edgeSpark: f32 = smoothstep(0.76, 0.94, facet) * smoothstep(1.2, 5.5, abs(p.x));
    soil = mix(soil, quartzGlint * 0.75, edgeSpark * 0.42);

    // The hovering rubble only occludes part of the luminous disc.
    // Resolve its penumbra where steep rays expose the shadow texels.
    var penumbra: f32 = pool*smoothstep(0.38,0.57,-ray.y);
    var lightShare: f32 = sunlit;
    if (penumbra>0.0) {
        var visibility: f32 = sunlit;
        for (var k: i32 = 0; k<20; k++) {
            var phase: f32 = f32(k)*2.399963;
            var radius: f32 = 0.239*sqrt(0.931+f32(k));
            var shift: vec2f = radius*vec2f(cos(phase),sin(phase));
            visibility += transmission(p+vec3f(shift.x,0.0,shift.y));
        }
        lightShare = mix(sunlit,visibility/21.0,penumbra);
    }
    var col: vec3f = soil * (0.22 + 1.55 * orbLit * (0.38 + 0.62 * lightShare));
    col += vec3f(1.15, 0.68, 1.65) * spec * (0.45 + 1.15 * flatBasin + 0.65 * facet) * (0.42 + 0.58 * lightShare);
    col += vec3f(0.76, 0.42, 1.28) * rim * (0.071 + 0.55 * edgeSpark);
    var reflected: f32 = dot(reflect(ray,cn),toOrb);
    var spot: f32 = smoothstep(0.749,0.913,reflected);
    var mirror: vec3f = vec3f(0.171,0.081,0.227)+vec3f(0.757,0.419,1.14)*spot*(0.37+wave)*lightShare;
    var wet: vec3f = mix(col,mirror,0.877*pool);
    var radius: f32 = length(p.xz-vec2f(0.0,6.137));
    var plain: f32 = quarryView()*smoothstep(19.83,29.71,radius);
    if (plain>0.0) {
        // Distant scree carries the pale seams of the exposed ledges.
        var face: vec3f = normalize(mix(norm,cn,0.189));
        var moonlight: f32 = sat(dot(face,toOrb));
        var band: f32 = abs(fract(p.y*1.731+0.731*field+0.137*fine)-0.5);
        var lode: f32 = bell(band*8.13);
        var fleck: f32 = sq(field)*0.411+0.257*lode+0.173*facet;
        var dust: vec3f = mix(vec3f(0.041,0.017,0.071),vec3f(0.343,0.207,0.47),fleck);
        var rock: vec3f = dust*(0.417+1.717*moonlight*(0.419+0.581*lightShare));
        rock += vec3f(0.367,0.179,0.611)*sq(1.0-sat(-dot(face,ray)))*(0.13+0.351*lode);
        var mist: f32 = smoothstep(38.1,73.3,radius);
        wet = mix(wet,mix(rock,vec3f(0.061,0.031,0.097),0.731*mist),plain);
    }
    return wet;
}

fn quarryCubeFace(d: vec3f) -> vec3f {
    let a: vec3f = abs(d);
    var faceId: f32 = 0.0;
    var uv: vec2f = vec2f(0.0);
    if (a.x >= a.y && a.x >= a.z) {
        if (d.x >= 0.0) {
            faceId = 0.0;
            uv = vec2f(atan2(-d.z, a.x), atan2(d.y, a.x));
        } else {
            faceId = 1.0;
            uv = vec2f(atan2(d.z, a.x), atan2(d.y, a.x));
        }
    } else if (a.y >= a.x && a.y >= a.z) {
        if (d.y >= 0.0) {
            faceId = 2.0;
            uv = vec2f(atan2(d.x, a.y), atan2(-d.z, a.y));
        } else {
            faceId = 3.0;
            uv = vec2f(atan2(d.x, a.y), atan2(d.z, a.y));
        }
    } else {
        if (d.z >= 0.0) {
            faceId = 4.0;
            uv = vec2f(atan2(d.x, a.z), atan2(d.y, a.z));
        } else {
            faceId = 5.0;
            uv = vec2f(atan2(-d.x, a.z), atan2(d.y, a.z));
        }
    }
    return vec3f(uv * 1.27323954, faceId);
}

fn quarryStarLayer(faceUV: vec2f, faceId: f32, scale: f32, thresh: f32, sharp: f32, shift: vec2f) -> f32 {
    let s: vec2f = faceUV * scale + shift;
    let c: vec2f = floor(s);
    let f: vec2f = fract(s) - vec2f(0.5);
    let key: vec2f = c + vec2f(faceId * 173.0, faceId * 97.0);
    let h: f32 = hashCell(vec2i(key));
    let off: vec2f = (vec2f(hashCell(vec2i(key + vec2f(17.0, 3.0))), hashCell(vec2i(key + vec2f(5.0, 29.0)))) - vec2f(0.5)) * 0.34;
    let df: vec2f = f - off;
    return smoothstep(thresh, 0.999, h) * exp(-sharp * dot(df, df));
}

fn horizon(ray: vec3f, t: f32) -> vec3f {
    let sA: vec2f = ray.xy * 276.0;
    let cA: vec2f = floor(sA);
    let fA: vec2f = fract(sA) - vec2f(0.5);
    let hA: f32 = hashCell(vec2i(cA));
    let offA: vec2f = (vec2f(hashCell(vec2i(cA + vec2f(17.0, 3.0))), hashCell(vec2i(cA + vec2f(5.0, 29.0)))) - vec2f(0.5)) * 0.377;
    let starA: f32 = smoothstep(0.896, 0.999, hA) * exp(-49.0 * dot(fA - offA, fA - offA));

    let sB: vec2f = ray.xy * 381.0 + vec2f(41.3, 19.7);
    let cB: vec2f = floor(sB);
    let fB: vec2f = fract(sB) - vec2f(0.5);
    let hB: f32 = hashCell(vec2i(cB));
    let starB: f32 = smoothstep(0.957, 0.999, hB) * exp(-26.0 * dot(fB, fB));

    let dust: f32 = fbm(ray.xy * 8.4 + vec2f(0.04 * sin(t), 0.03 * cos(t)));
    let orig: vec3f = mix(vec3f(0.008, 0.004, 0.024), vec3f(0.034, 0.028, 0.069), dust * dust)
                    + vec3f(0.98, 0.88, 1.18) * (starA * 0.48 + starB * 0.13);

    let viewW: f32 = sat(quarryView());
    if (viewW <= 0.0) { return orig; }

    let dir: vec3f = normalize(ray);
    let cube: vec3f = quarryCubeFace(dir);
    let fUV: vec2f = cube.xy;
    let faceId: f32 = cube.z;

    // Equal-angle 6-face star layers: circular pinpoint stars across zenith, nadir and 360 horizon.
    let stA: f32 = quarryStarLayer(fUV, faceId, 212.0, 0.896, 49.0, vec2f(0.0, 0.0));
    let stB: f32 = quarryStarLayer(fUV, faceId, 304.0, 0.946, 31.0, vec2f(41.3, 19.7));
    let stC: f32 = quarryStarLayer(fUV, faceId, 118.0, 0.976, 62.0, vec2f(-23.1, 13.7));

    // Seamless 3D volumetric cosmic dust and tilted galactic amethyst rift (zero seam, zero pinch).
    let drift: vec3f = vec3f(0.016 * sin(t), 0.011 * cos(t), 0.014 * cos(t));
    let vLow: vec2f = volumeAt(dir * 0.46 + drift);
    let vMid: vec2f = volumeAt(dir * 1.18 - drift * 0.7 + vec3f(0.14 * vLow.x));
    let dust3D: f32 = sat(0.56 * vLow.x + 0.34 * vMid.x + 0.10 * vMid.y);

    let galAxis: f32 = dot(dir, normalize(vec3f(0.41, 0.77, -0.49)));
    let galBand: f32 = exp(-sq(galAxis * 3.15));
    let rift: f32 = smoothstep(0.32, 0.76, vLow.y * 0.55 + vMid.x * 0.45);
    let horzGlow: f32 = 1.0 - smoothstep(0.0, 0.36, max(dir.y, 0.0));

    let deepCosmos: vec3f = vec3f(0.007, 0.003, 0.022);
    let dustViolet: vec3f = vec3f(0.036, 0.026, 0.074);
    let galLavender: vec3f = vec3f(0.074, 0.044, 0.128);
    let airglow: vec3f = vec3f(0.048, 0.024, 0.082);

    var dome: vec3f = mix(deepCosmos, dustViolet, dust3D * dust3D);
    dome += galLavender * galBand * rift * 0.44;
    dome += airglow * horzGlow * (0.28 + 0.32 * vLow.x);

    let tintHash: f32 = hashCell(vec2i(floor(fUV * 212.0) + vec2f(faceId * 173.0 + 31.0, faceId * 97.0 + 7.0)));
    let starTint: vec3f = mix(vec3f(0.92, 0.84, 1.22), vec3f(1.08, 0.96, 1.12), tintHash);
    dome += starTint * (stA * 0.48 + stB * 0.15) + vec3f(1.18, 1.04, 1.32) * stC * 0.42;

    return mix(orig, dome, viewW);
}

fn plasma(radial: vec3f, ray: vec3f, t: f32) -> vec3f {
    var n: vec3f = radial/2.941;
    var mu: f32 = sat(-dot(n,ray));
    var limb: f32 = 1.0-mu;
    var angle: f32 = t+0.181*sin(t+2.71*n.y);
    var axis: vec2f = turn(n.xz,angle);
    var seed: vec3f = vec3f(axis.x,n.y,axis.y);
    var wind: vec3f = 0.19*vec3f(cos(2.0*t),sin(t),cos(t));
    var curl: vec2f = volumeAt(seed*0.499+wind);
    var p: vec3f = seed+vec3f(0.43,-0.31,0.13)*(curl.x-0.5)+vec3f(0.019,0.021,-0.017)*curl.y;
    var cell: f32 = volumeAt(p*1.17-wind).x;
    var fine: f32 = volumeAt(p*2.81+0.51*wind).x;
    var color: vec3f = mix(vec3f(0.313,0.149,0.701),vec3f(1.75,0.98,2.55),smoothstep(0.35,0.74,cell));
    var current: f32 = 0.0;
    var forward: vec2f = turn(ray.xz,angle);
    var stepRay: vec3f = vec3f(forward.x,ray.y,forward.y)*mu*0.071;
    for (var i: i32 = 0; i<6; i++) {
        var pos: vec3f = p+f32(i)*stepRay;
        var arc: f32 = volumeAt(pos*1.67+wind).x;
        var ridge: f32 = bell((arc+0.491*(fine-0.5)-0.5)*47.0);
        current += ridge*(0.27+0.73*smoothstep(0.36,0.68,cell));
        fine = volumeAt(pos*3.719-wind).x;
    }
    color *= 0.491+0.97*fine;
    color += vec3f(1.673,1.183,2.231)*current;
    color += vec3f(1.493,1.093,2.71)*pow(limb,2.6);
    return color;
}
fn column(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(curtainTex,0));
    var pos: vec2f = clamp(uv*vec2f(size)-vec2f(0.5),vec2f(0.0),vec2f(size)-vec2f(1.0));
    var i: vec2i = vec2i(pos);
    var j: vec2i = min(i+vec2i(1),size-vec2i(1));
    var f: vec2f = fract(pos);
    var a: vec4f = mix(textureLoad(curtainTex,i,0),textureLoad(curtainTex,vec2i(j.x,i.y),0),f.x);
    var b: vec4f = mix(textureLoad(curtainTex,vec2i(i.x,j.y),0),textureLoad(curtainTex,j,0),f.x);
    return mix(a,b,f.y);
}
fn haze(eye: vec3f, ray: vec3f, color: vec3f, depth: f32, uv: vec2f) -> vec3f {
    let span: f32 = min(26.0, depth);
    let intervals: vec4f = clamp((vec4f(span) - vec4f(3.0, 8.0, 13.0, 18.0)) * 0.2, vec4f(0.0), vec4f(1.0));
    let dense: f32 = dot(column(uv), intervals);
    let path: f32 = (0.0071 * span + 0.449 * dense) * (0.39 + uniforms.veil);
    let delta: vec3f = source() - eye;
    let d: f32 = dot(delta, ray);
    let r: f32 = length(delta - ray * d);
    let forwardOrig: f32 = exp(-0.391 * max(0.0, r - 2.61));
    let fog: vec3f = mix(vec3f(0.199, 0.089, 0.297), vec3f(0.937, 0.581, 1.153), sat(0.209 * dense));

    let glowOrig: f32 = smoothstep(d - 4.31, d + 1.1, depth) * smoothstep(-2.0, 5.0, d);
    let distEdgeOrig: f32 = max(0.0, r - 2.941);
    let haloOrig: vec3f = vec3f(0.271, 0.109, 0.473) * exp(-distEdgeOrig * 1.037) * glowOrig
                        + vec3f(1.49, 0.919, 2.39) * exp(-abs(r - 2.941) * 6.31) * glowOrig;

    let viewW: f32 = sat(quarryView());
    if (viewW <= 0.0) {
        return mix(color, fog * (0.731 + 0.539 * forwardOrig), 1.0 - exp(-path)) + haloOrig;
    }

    // Restrict orb forward-scattering and corona halo to the forward half-ray (d > 0)
    // so looking away from the orb produces zero phantom antisolar spotlight or rear halo disk.
    let deltaLen: f32 = max(length(delta), 0.0001);
    let align: f32 = dot(ray, delta / deltaLen);
    let dPos: f32 = max(d, 0.0);
    let rPos: f32 = length(delta - ray * dPos);
    let fwdMask: f32 = smoothstep(-0.25, 0.45, align);
    let forwardFix: f32 = exp(-0.391 * max(0.0, rPos - 2.61)) * fwdMask;

    let inFront: f32 = smoothstep(0.35, 3.2, d) * smoothstep(0.05, 0.35, align) * smoothstep(2.96, 3.6, deltaLen);
    let glowFix: f32 = smoothstep(d - 4.31, d + 1.1, depth) * inFront;
    let distEdgeFix: f32 = max(0.0, rPos - 2.941);
    let haloFix: vec3f = vec3f(0.271, 0.109, 0.473) * exp(-distEdgeFix * 1.037) * glowFix
                       + vec3f(1.49, 0.919, 2.39) * exp(-abs(rPos - 2.941) * 6.31) * glowFix;

    let forward: f32 = mix(forwardOrig, forwardFix, viewW);
    let halo: vec3f = mix(haloOrig, haloFix, viewW);
    return mix(color, fog * (0.731 + 0.539 * forward), 1.0 - exp(-path)) + halo;
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(depthTex,0)));
    var hit: vec2f = textureLoad(depthTex,pixel,0).xy;
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var p: vec3f = eye+ray*hit.x;
    var t: f32 = tau();
    var col: vec3f = vec3f(0.0);
    if (hit.y>=0.0) {
        col = crystal(p,ray,hit,transmission(p));
    } else if (hit.y< -2.5) {
        col = basin(p,ray,t,transmission(p));
    } else if (hit.y< -1.5) {
        col = plasma(p-source(),ray,t);
    } else {
        col = horizon(ray,t);
    }
    return vec4f(haze(eye,ray,col,hit.x,uv),hit.x);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
