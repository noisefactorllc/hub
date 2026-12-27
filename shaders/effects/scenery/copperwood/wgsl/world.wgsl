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
    spread: f32,
    twist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var solarTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;
@group(0) @binding(5) var binsTex: texture_2d<f32>;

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

fn authoredEye() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.28*sin(phase)+0.69*(uniforms.travel-0.5),1.07+0.53*uniforms.altitude,1.11*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    var origin: vec3f = authoredEye();
    if (!rigChanged()) { return origin; }
    var pos: vec3f = rigOrigin(origin,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.2);
    var delta: vec3f = pos-origin;
    // Pass outside the flared trunk on a left orbit. Forward tracks
    // thread the opening between its long root and the low bough.
    var west: f32 = smoothstep(-0.63,0.63,-delta.x-0.53*delta.z+1.24*smoothstep(2.05,3.74,-delta.x));
    var lane: f32 = 1.0-smoothstep(0.45,2.35,abs(delta.x));
    var turnIn: f32 = smoothstep(0.4,1.5,length(delta.xz));
    var bend: f32 = smoothstep(0.25,2.94,pos.z)*(1.0-smoothstep(4.78+1.28*lane,7.45+1.24*lane,pos.z));
    bend *= turnIn*(1.0-smoothstep(4.0,10.0,pos.y));
    pos.x += bend*mix(max(0.0,1.16-0.78*origin.x-0.88*delta.x),-2.71,west);
    pos.z -= 0.84*bend*west;
    var bough: f32 = (1.0-smoothstep(0.72,3.74,abs(pos.z-4.1)))*(1.0-smoothstep(0.91,3.01,abs(pos.x-0.74)));
    pos.y -= 0.66*max(0.0,delta.y)*bough*turnIn*(1.0-smoothstep(4.52,7.18,pos.y));

    // Ease up from the moss to the higher banks and exposed roots.
    var bank: f32 = 0.61+1.27*smoothstep(0.5,3.1,length(pos.xz));
    var root: f32 = 0.47*(1.0-smoothstep(0.8,2.87,length(pos.xz-vec2f(-2.77,2.7))));
    var lift: f32 = max(0.0,bank+root-pos.y);
    pos.y += lift*lift/(0.16+lift);
    return pos;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.021*sin(phase));
    var yz: vec2f = turn(vec2f(film.y,0.84),-(0.202+0.052*uniforms.spread));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.079*sin(phase)-0.011*cos(2.0*phase));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    var ray: vec3f = rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
    // Swing the whole image plane toward the original point of aim
    // as the eye rises and turns. Keep the authored roll and lens.
    var direct: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.2);
    var forward: vec3f = rigDirection(vec3f(0.0,0.0,1.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
    var aim: vec3f = direct-camera();
    aim += forward*max(4.2,1.0-dot(aim,forward));
    aim = normalize(aim);
    var axis: vec3f = cross(forward,aim);
    var swing: vec3f = cross(axis,ray);
    return ray+swing+cross(axis,swing)/(1.0+dot(forward,aim));
}
// A split outer lip and a narrow petiole share one curved sheet.
fn lip(ang: f32, key: f32) -> f32 {
    var scallop: f32 = 0.051*sin(ang*13.0+key*6.2831853)+0.031*cos(ang*25.0);
    return 1.72+scallop-0.27*exp(-ang*ang*36.0);
}
fn bladeAt(p: vec2f, key: f32) -> bool {
    if (p.y<0.0 || p.y>1.81 || abs(p.x)>1.55) { return false; }
    if (abs(p.x)<0.027 && p.y<0.45) { return true; }
    if (key>=2.0) {
        var width: f32 = 0.35*sin(max(0.0,p.y-0.11)*1.86);
        return abs(p.x-0.13*sin(p.y*2.27))<width;
    }
    var curve: f32 = 1.71*(p.y-0.21)+0.17*sin((p.y-0.21)*4.51);
    if (abs(p.x)>curve || abs(p.x)>1.41-0.92*(p.y-0.87)*(p.y-0.87)) { return false; }
    var ang: f32 = atan2(p.x,max(p.y,0.0001));
    var r: f32 = dot(p,p);
    if (r<1.66) { return true; }
    var edge: f32 = lip(ang,key);
    return r<=edge*edge;
}
fn fan(orig: vec3f, d: vec3f, key: f32, nearT: f32) -> f32 {
    var o: vec3f = orig+vec3f(0.0,1.0,0.0);
    var a: f32 = 0.19*d.x*d.x-0.17*d.y*d.y;
    var b: f32 = 0.38*d.x*o.x+(0.19-0.34*o.y)*d.y-d.z;
    var c: f32 = 0.19*o.x*o.x+o.y*(0.19-0.17*o.y)-o.z;
    var disc: f32 = b*b-4.0*a*c;
    if (disc<=0.0) { return 10000.0; }
    var q: f32 = -0.5*(b+mix(-1.0,1.0,step(0.0,b))*sqrt(disc));
    var t0: f32 = q/max(1e-9,abs(a))*sign(a);
    var t1: f32 = c/q;
    var best: f32 = 10000.0;
    if (abs(a)>1e-9 && t0>nearT && abs(t0)<2.1 && bladeAt(o.xy+t0*d.xy,key)) { best=t0; }
    if (t1>nearT && t1<best && abs(t1)<2.1 && bladeAt(o.xy+t1*d.xy,key)) { best=t1; }
    return best;
}
// A cap contributes only the part beyond the taper's tangent circle.
fn capAt(o: vec3f, d: vec3f, r: f32, k: f32, side: f32, nearT: f32) -> f32 {
    var along: f32 = dot(o,d);
    var perp: vec3f = o-d*along;
    var disc: f32 = r*r-dot(perp,perp);
    if (disc<0.0) { return 1000.0; }
    var root: f32 = sqrt(disc);
    var entry: f32 = -along-root;
    if (entry>nearT && side*(o.y+entry*d.y+k*r)>=-0.000002) { return entry; }
    var leave: f32 = -along+root;
    if (leave>nearT && side*(o.y+leave*d.y+k*r)>=-0.000002) { return leave; }
    return 1000.0;
}
// Envelope of a ball whose radius varies continuously along the axis.
fn timber(o: vec3f, d: vec3f, ra: f32, rb: f32, h: f32, nearT: f32) -> f32 {
    var k: f32 = (rb-ra)/(2.0*h);
    var r: f32 = 0.5*(ra+rb);
    var m: f32 = 1.0-k*k;
    var a: f32 = m-d.y*d.y;
    var b: f32 = m*dot(o.xz,d.xz)-(r+k*o.y)*k*d.y;
    var c: f32 = m*dot(o.xz,o.xz)-(r+k*o.y)*(r+k*o.y);
    var disc: f32 = b*b-a*c;
    var best: f32 = 1000.0;
    if (disc>=0.0 && abs(a)>1e-8) {
        var root: f32 = sqrt(disc);
        var entry: f32 = (-b-root)/a;
        var leave: f32 = (-b+root)/a;
        // Near a generator the small root loses precision by cancellation.
        if (abs(a)<0.001) {
            if (b<0.0) { entry = c/(-b+root); }
            if (b>0.0) { leave = c/(-b-root); }
        }
        if (entry>nearT && abs(o.y+entry*d.y+k*r)<m*h) { return entry; }
        if (leave>nearT && abs(o.y+leave*d.y+k*r)<m*h) { best = leave; }
    } else if (abs(a)<=1e-8 && abs(b)>1e-9) {
        var t: f32 = -0.5*c/b;
        if (t>nearT && abs(o.y+t*d.y+k*r)<m*h) { best = t; }
    }
    var bottom: f32 = capAt(o+vec3f(0.0,h,0.0),d,ra,k,-1.0,nearT);
    var top: f32 = capAt(o-vec3f(0.0,h,0.0),d,rb,k,1.0,nearT);
    return min(best,min(bottom,top));
}
fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(1e-9));
    var dir: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(abs(ray.z),0.00001)));
    var tile: vec2i = vec2i(clamp((dir+vec2f(1.0))*vec2f(48.0,36.0),vec2f(0.0),vec2f(95.0,71.0)));
    if (ray.z<0.0) { tile.x += 96; }
    for (var bank: i32 = 0; bank < 2; bank++) {
        var words: vec4f = textureLoad(binsTex,tile,0);
        if (abs(ray.z)<=0.00001) { words = vec4f(131071.0); }
        for (var lane: i32 = 0; lane < 4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j < 17; j++) {
                if (bits==0u) { break; }
                var g: i32 = bank*68+lane*17+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
                var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
                var t0g: vec3f = (lo.xyz-eye)*inv;
                var t1g: vec3f = (hi.xyz-eye)*inv;
                var entry: vec3f = min(t0g,t1g);
                var exitT: vec3f = max(t0g,t1g);
                var start: f32 = max(0.0,max(entry.x,max(entry.y,entry.z)));
                if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
                for (var i: i32 = i32(lo.w); i < i32(hi.w); i++) {
                    var center: vec4f = textureLoad(poseTex,vec2i(0,i),0);
                    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                    var off: vec3f = eye-center.xyz;
                    var proj: f32 = -dot(off,ray);
                    var rel: vec3f = off+proj*ray;
                    var r0: f32 = 2.05*v.w;
                    if (center.w<1.0) { r0=v.w+textureLoad(poseTex,vec2i(1,i),0).w; }
                    if (dot(rel,rel)>r0*r0 || proj-r0>=best.x || proj+r0<=0.0) { continue; }
                    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                    var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                    var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                    // The local ray starts at the closest approach to the object center.
                    // Clip each candidate at the eye before choosing between crossings.
                    var hit: f32 = proj;
                    if (center.w>=1.0) {
                        hit += u.w*fan(o/u.w,d,center.w,-proj/u.w);
                    } else {
                        hit += timber(o,d,u.w,w.w,v.w,-proj);
                    }
                    if (hit>0.0 && hit<best.x) { best=vec3f(hit,f32(i),0.0); }
                }
            }
        }
        tile.y += 72;
    }
    return best;
}
fn sun() -> vec3f { return normalize(vec3f(0.61,0.578,1.0)); }
fn groveView() -> f32 {
    var delta: f32 = length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    var heading: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    return smoothstep(0.0,0.61,max(delta,max(heading,abs(rigFov()-1.0))));
}

fn shadowAt(p: vec3f, wide: bool) -> f32 {
    var xy: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.069+vec2f(354.5,171.5);
    if (wide) { xy = (p.xy-p.z*sun().xy/sun().z)/0.181+vec2f(255.5,132.5); }
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    var base: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var a: vec4f = textureLoad(solarTex,base,0);
    var b: vec4f = textureLoad(solarTex,base+vec2i(1,0),0);
    var c: vec4f = textureLoad(solarTex,base+vec2i(0,1),0);
    var d: vec4f = textureLoad(solarTex,base+vec2i(1,1),0);
    var z: vec4f = vec4f(a.x,b.x,c.x,d.x);
    var leaf: vec4f = vec4f(a.y,b.y,c.y,d.y);
    if (wide) {
        z = vec4f(a.z,b.z,c.z,d.z);
        leaf = vec4f(a.w,b.w,c.w,d.w);
    }
    var amount: vec4f = smoothstep(vec4f(-0.32),vec4f(0.58),vec4f(p.z)-z+vec4f(0.29))*(vec4f(1.0)-leaf);
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    var border: f32 = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}


fn groveBlend(p: vec3f) -> f32 {
    var reach: f32 = max(smoothstep(6.0,15.0,abs(p.x)),1.0-smoothstep(-3.0,0.0,p.z));
    return groveView()*reach;
}

fn transmission(p: vec3f) -> f32 {
    var weight: f32 = groveBlend(p);
    if (weight<=0.0) { return shadowAt(p,false); }
    if (weight>=1.0) { return shadowAt(p,true); }
    return mix(shadowAt(p,false),shadowAt(p,true),weight);
}

fn nearFloor(p: vec2f) -> f32 {
    var pixel: vec2f = clamp(p/0.084+vec2f(319.5,85.5),vec2f(0.0),vec2f(638.999,510.999));
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).r,textureLoad(landTex,i+vec2i(1,0),0).r,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).r,textureLoad(landTex,i+vec2i(1,1),0).r,f.x),f.y);
}

fn wideFloor(p: vec2f) -> f32 {
    var pixel: vec2f = clamp((p-vec2f(0.0,9.0))/0.34+vec2f(319.5,255.5),vec2f(0.0),vec2f(638.999,510.999));
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).g,textureLoad(landTex,i+vec2i(1,0),0).g,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).g,textureLoad(landTex,i+vec2i(1,1),0).g,f.x),f.y);
}

fn floorAt(p: vec2f) -> f32 {
    var delta: vec2f = abs(p-vec2f(0.0,14.28));
    var edge: f32 = min(26.75-delta.x,21.39-delta.y);
    if (edge>=2.4) { return nearFloor(p); }
    var outerBank: f32 = wideFloor(p);
    if (edge<=0.0) { return outerBank; }
    return mix(outerBank,nearFloor(p),smoothstep(0.0,2.4,edge));
}


fn terrain(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    // Clip the whole ray to the hillside before stepping. A camera
    // above the crowns can see through the canopy down to the roots.
    var movement: f32 = groveView();
    var ceiling: f32 = mix(1.65,3.8,movement);
    var d: f32 = mix(0.35,0.017,movement);
    var endD: f32 = min(mix(38.0,79.0,movement),limit);
    if (ray.y< -0.00001) {
        d = max(d,(ceiling-eye.y)/ray.y);
        endD = min(endD,(-1.1-eye.y)/ray.y);
    } else if (ray.y>0.00001) {
        endD = min(endD,(ceiling-eye.y)/ray.y);
    } else if (eye.y>ceiling) { return 180.0; }
    if (d>=endD) { return 180.0; }
    var last: f32 = 0.0;
    var scale: f32 = 1.0/(4.23+max(0.0,-ray.y));
    for (var k: i32 = 0; k < 768; k++) {
        d = min(d,endD);
        var p: vec3f = eye+ray*d;
        var h: f32 = p.y-floorAt(p.xz);
        if (h < 0.0033) {
            for (var i: i32 = 0; i < 7; i++) {
                var mid: f32 = (last+d)*0.5;
                var pos: vec3f = eye+ray*mid;
                if (pos.y > floorAt(pos.xz)) { last = mid; } else { d = mid; }
            }
            return d;
        }
        if (d >= endD) { break; }
        last = d;
        d += max(0.0041+0.00084*d*movement,h*scale);
    }
    return 180.0;
}

// The animated film stays inside these horizontal and vertical bounds.
// Only directions outside them roll into the surrounding forest.
fn groveWeight(ray: vec3f) -> f32 {
    var film: vec2f = 0.5*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    var frameSize: vec2f = film+0.021*film.yx;
    var front: f32 = 0.813-0.252*frameSize.y;
    var horizontal: f32 = length(ray.xz);
    var edge: f32 = (0.995*front-0.091*frameSize.x)/length(vec2f(frameSize.x,front));
    var side: f32 = 1.0-smoothstep(edge-0.19,edge,ray.z/max(horizontal,0.00001));
    var top: f32 = max(0.031,front/length(vec2f(frameSize.y,0.84)));
    var pole: f32 = 1.0-smoothstep(0.61*top,top,horizontal);
    if (front<0.11) {
        var turnSize: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+abs(rigFov()-1.0);
        return max(side,pole)*smoothstep(0.0,0.11,turnSize);
    }
    return max(side,pole);
}

fn groveGrain(p: vec2f, layer: f32, t: f32) -> vec2f {
    var f: f32 = fbm(p*vec2f(0.94,1.49)+vec2f(0.03*sin(t+layer),0.0));
    var leaf: f32 = noise2(p*vec2f(24.0,37.0));
    return vec2f(f,leaf);
}

// The same twisted trunks and copper crowns continue around the grove.
// The circumference is an integer number of trunk intervals. Blend only
// the nonperiodic grain at the back of the arc.
fn treeCurtain(sky: vec3f, light: vec3f, p: vec2f, layer: f32, t: f32, arc: f32, period: f32, footprint: f32) -> vec3f {
    var grain: vec2f = groveGrain(p,layer,t);
    if (abs(arc)>2.79) {
        var opposite: vec2f = p-vec2f(sign(arc)*period,0.0);
        grain = mix(grain,groveGrain(opposite,layer,t),0.5*smoothstep(2.79,3.14159265,abs(arc)));
    }
    var f: f32 = grain.x;
    var split: f32 = abs(fract(p.x+0.31*f+0.17*sin(p.y*1.93+layer))-0.5);
    var aa: f32 = min(0.047,max(0.0,0.51*footprint-0.014));
    var trunk: f32 = 1.0-smoothstep(0.051-aa,0.079+aa,split-0.19*exp(-max(0.0,p.y)*2.91));
    var leaf: f32 = mix(grain.y,0.5,smoothstep(0.013,0.069,footprint));
    var crown: f32 = smoothstep(0.43,0.67,f+0.24*leaf-0.33*exp(-abs(p.y)));
    var forest: vec3f = mix(vec3f(0.026,0.042,0.031),vec3f(0.26,0.166,0.076),leaf*crown);
    return mix(sky,forest+0.113*light*(2.0-layer),max(trunk,crown)*(0.49+0.17*layer));
}

fn groveLayer(sky: vec3f, light: vec3f, eye: vec3f, ray: vec3f, layer: f32, radius: f32, t: f32, pixel: f32) -> vec3f {
    // Intersect a ring for lateral rays. Ease the translated eye inside
    // the ring so passing the original tree plane cannot invert the view.
    var overhead: f32 = smoothstep(0.39,0.74,abs(ray.y));
    var color: vec3f = sky;
    if (overhead<1.0) {
        var bearing: vec2f = normalize(ray.xz);
        var origin: vec2f = eye.xz*inverseSqrt(1.0+dot(eye.xz,eye.xz)/sq(0.74*radius));
        var along: f32 = dot(origin,bearing);
        var d: f32 = sqrt(sq(radius)-dot(origin,origin)+sq(along))-along;
        var hit: vec2f = origin+bearing*d;
        var arc: f32 = atan2(hit.x,hit.y);
        var period: f32 = floor(6.28318531*0.136*radius+0.5);
        var distanceToTree: f32 = d/length(ray.xz);
        var p: vec2f = vec2f(arc*(period/6.28318531)+17.41*layer,(eye.y+ray.y*distanceToTree)*0.136);
        color = treeCurtain(sky,light,p,layer,t,arc,period,0.136*pixel*distanceToTree);
        color = mix(vec3f(0.087,0.077,0.036),color,smoothstep(-0.69,0.07,p.y));
    }
    if (overhead>0.0) {
        var roof: vec3f = vec3f(0.087,0.077,0.036);
        if (ray.y>0.0) {
            // Looking up samples the underside of each crown in world
            // space, with no azimuth or singular projection at the pole.
            var d: f32 = (0.51*radius-eye.y)/ray.y;
            var p: vec2f = (eye.xz+ray.xz*d)*0.136+vec2f(17.41*layer,0.0);
            var grain: vec2f = groveGrain(p,layer,t);
            var leaf: f32 = mix(grain.y,0.5,smoothstep(0.013,0.069,0.136*pixel*d));
            var crown: f32 = smoothstep(0.49,0.72,grain.x+0.21*leaf);
            var foliage: vec3f = mix(vec3f(0.026,0.042,0.031),vec3f(0.26,0.166,0.076),leaf*crown);
            roof = mix(sky,foliage+0.113*light*(2.0-layer),crown*(0.49+0.17*layer)*smoothstep(0.0,5.0,d));
        }
        color = mix(color,roof,overhead);
    }
    return color;
}

// Filter the light in the mist. At each depth look toward
// the same sun through the gaps in the nearest overhead crown.
fn groveShaft(eye: vec3f, ray: vec3f, t: f32) -> f32 {
    var lean: vec2f = sun().xz/sun().y;
    var intercept: vec2f = eye.xz+(20.4-eye.y)*lean;
    var path: vec2f = ray.xz-ray.y*lean;
    var through: f32 = 0.0;
    for (var j: i32 = 0; j<8; j++) {
        var d: f32 = 7.0+1.87*f32(j);
        var p: vec2f = (intercept+path*d)*0.136+vec2f(34.82,0.0);
        var q: vec2f = p*vec2f(0.94,1.49)+vec2f(0.03*sin(t+2.0),0.0);
        var f: f32 = 0.51*noise2(q)+0.255*noise2(vec2f(1.63*q.x-1.25*q.y,1.25*q.x+1.63*q.y)+vec2f(8.31,3.17));
        var y: f32 = eye.y+ray.y*d;
        through += (1.0-smoothstep(0.23,0.47,f))*smoothstep(0.0,2.1,y)*(1.0-smoothstep(16.0,20.4,y));
    }
    return through*0.125;
}

fn horizon(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var dir: vec2f = ray.xy/max(0.14,ray.z);
    var glare: f32 = length(ray-sun());
    var light: vec3f = vec3f(1.0,0.729,0.384);
    var color: vec3f = light*(0.76+3.17*exp(-4.11*glare)+8.15*exp(-27.0*glare));
    var wrap: f32 = groveWeight(ray);
    var pixel: f32 = rigFov()/(0.84*min(uniforms.resolution.y,uniforms.resolution.x*1.24));
    for (var k: i32 = 0; k < 3; k++) {
        var layer: f32 = f32(k);
        var z: f32 = 86.0-23.0*layer;
        var bend: f32 = max(wrap,smoothstep(0.37*z,0.88*z,eye.z));
        var farColor: vec3f = color;
        if (bend<1.0) {
            var p: vec2f = (eye.xy+dir*(z-eye.z))*0.136+vec2f(17.41*layer,0.0);
            color = treeCurtain(color,light,p,layer,t,0.0,0.0,0.0);
        }
        if (bend>0.0) {
            color = mix(color,groveLayer(farColor,light,eye,ray,layer,z,t,pixel),bend);
        }
    }
    if (wrap>0.0) {
        color += light*groveShaft(eye,ray,t)*wrap*(0.17+0.49*exp(-2.31*glare))*(0.23+uniforms.veil);
    }
    return color;
}

fn airMove() -> f32 {
    if (!rigChanged()) { return 0.0; }
    let shift = length(camera() - authoredEye());
    let turnAng = length(viewMatrix[2].xyz - vec3f(0.0, 0.0, 1.0));
    return smoothstep(0.0, 0.45, max(shift, max(turnAng, abs(rigFov() - 1.0))));
}

fn ground(p: vec3f, ray: vec3f, t: f32, sunlit: f32) -> vec3f {
    let motion = airMove();

    let dist = length(p - camera());
    let nearDelta = abs(p.xz - vec2f(0.0, 14.28));
    let outerBank = 1.0 - smoothstep(0.0, 4.5, min(26.75 - nearDelta.x, 21.39 - nearDelta.y));
    let farStep = smoothstep(8.0, 28.0, dist);
    let dSpan = mix(0.081, clamp(0.081 + 0.0105 * dist + 0.24 * outerBank, 0.081, 0.42), motion * max(farStep, outerBank));
    let d = vec2f(dSpan, 0.0);
    let norm = normalize(vec3f(
        floorAt(p.xz - d) - floorAt(p.xz + d),
        2.0 * dSpan,
        floorAt(p.xz - d.yx) - floorAt(p.xz + d.yx)
    ));

    let focal = 0.84 * min(uniforms.resolution.y, uniforms.resolution.x * 1.24);
    let pixelWorld = dist * rigFov() / max(1.0, focal);
    let ndv = max(0.22, abs(dot(norm, -ray)));
    let foot = pixelWorld / ndv;
    let effDist = mix(dist, dist * rigFov() / max(0.38, ndv), motion);

    let crisp = 1.0 - smoothstep(2.97, 9.73, effDist);
    let gritAA = exp(-sq(foot * 5.2));
    let litterAA = exp(-sq(foot * 8.5));

    let field = fbm(p.xz * 1.35);
    let cushionRaw = fbm(p.xz * 5.2 + vec2f(field * 1.4));
    let cushion = mix(0.48, cushionRaw, mix(1.0, exp(-sq(foot * 3.8)), motion));
    let turf = p.xz + vec2f(0.39, 0.916) * p.y;
    var tuft = fbm(turf * 37.0);
    let moss = mix(0.5, noise2(turf * 149.0), crisp);
    let gritRaw = fbm(turf * 8.83);
    let grit = mix(0.48, gritRaw, mix(1.0, gritAA, motion));
    tuft = mix(0.35 + 0.21 * grit, sat(1.67 * tuft + 0.71 * moss + 0.71 * grit - 1.03), crisp);

    // Macro woodland floor variation in side, rear, and elevated views.
    let macroFloor = fbm(turn(p.xz * 0.145, 0.52) + vec2f(4.1, -2.7));
    let litterPatch = fbm(turn(p.xz * 0.36, -0.68) + vec2f(macroFloor * 1.85, -macroFloor * 1.45));
    let cut = abs(p.x - 1.37 * sin(0.31 * p.z + 0.4));
    let swale = (1.0 - smoothstep(0.65, 3.8, cut)) * (1.0 - smoothstep(0.18, 0.85, p.y));
    let outerZone = motion * sat(max(outerBank, max(smoothstep(7.5, 18.0, dist), 1.0 - smoothstep(0.15, 0.55, ray.z))));

    let microAmp = mix(0.82, 0.30 + 0.52 * crisp, motion);
    var mossN = normalize(norm + vec3f((tuft - 0.5) * 0.26, 0.0, (cushion - 0.5) * 0.26));
    mossN = normalize(mossN + vec3f(moss - 0.5, grit - 0.5, tuft - 0.5) * microAmp);

    let light = max(0.0, dot(mossN, sun())) * sunlit;
    let rim = pow(1.0 - sat(dot(mossN, -ray)), 3.0);
    let humus = mix(vec3f(0.022, 0.018, 0.012), vec3f(0.013, 0.014, 0.009), outerZone * swale * 0.75);
    let deepMoss = mix(vec3f(0.032, 0.082, 0.018), vec3f(0.024, 0.064, 0.020), outerZone * (0.35 + 0.65 * (1.0 - macroFloor)));
    let velvetMoss = mix(vec3f(0.221, 0.317, 0.032), vec3f(0.172, 0.255, 0.036), outerZone * 0.45);
    let mossMask = smoothstep(0.24, 0.66, field * 0.41 + cushion * 0.33 + grit * 0.381 + outerZone * (macroFloor - 0.5) * 0.28);
    var soil = mix(humus, mix(deepMoss, velvetMoss, sat(cushion * 0.65 + tuft * 0.35)), mossMask);

    // Subtle verdigris lichen dusting raised mossy hummocks in outer clearings.
    let lichen = outerZone * smoothstep(0.58, 0.86, macroFloor) * smoothstep(0.88, 0.98, norm.y) * mossMask;
    soil = mix(soil, vec3f(0.068, 0.175, 0.118), lichen * 0.36);

    // Fine fallen copper leaf flecks plus macro russet leaf-litter drifts under outer canopies.
    let fallenFine = smoothstep(0.76, 0.90, noise2(p.xz * 11.5 + vec2f(3.1, -2.4))) * (1.0 - mossMask * 0.45) * mix(1.0, litterAA, motion);
    let fallenDrift = outerZone * smoothstep(0.52, 0.82, litterPatch) * (0.45 + 0.55 * (1.0 - mossMask * 0.55));
    soil = mix(soil, vec3f(0.42, 0.15, 0.045), fallenFine * 0.55);
    soil = mix(soil, vec3f(0.29, 0.102, 0.028), fallenDrift * 0.48);

    let amb = mix(vec3f(0.25, 0.29, 0.163), vec3f(0.37, 0.31, 0.181), sat(mossN.y * 0.5 + 0.5));
    var col = soil * (amb + vec3f(1.45, 1.05, 0.52) * light) + vec3f(0.24, 0.32, 0.08) * rim * sunlit * mossMask * 0.35 * mix(1.0, 0.45 + 0.55 * crisp, motion);
    let dampSpec = outerZone * swale * pow(sat(dot(reflect(ray, norm), sun())), 14.0) * sunlit * exp(-sq(foot * 4.0));
    col += vec3f(0.18, 0.16, 0.10) * dampSpec * 0.35;

    let detailGrain = mix(0.47, noise2(p.xz * 99.0), crisp);
    let glintGain = mix(1.0, 0.28 + 0.72 * crisp, motion);
    return col * smoothstep(0.03, 0.63, cushion * 0.59 + 0.41 * moss) * (0.37 + 1.38 * tuft + 0.68 * detailGrain) + vec3f(0.51, 0.437, 0.056) * pow(tuft, 4.0) * rim * glintGain;
}

// Twisted oxidized verdigris-and-copper spiral trunks & pleated hammered-copper fan-shaped ginkgo leaves.
fn objectLight(p: vec3f, ray: vec3f, hit: vec3f, t: f32, sunlit: f32) -> vec3f {
    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex, vec2i(0, i), 0);
    var u: vec4f = textureLoad(poseTex, vec2i(1, i), 0);
    var v: vec4f = textureLoad(poseTex, vec2i(2, i), 0);
    var w: vec4f = textureLoad(poseTex, vec2i(3, i), 0);
    var rel: vec3f = p - origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    var size: vec3f = vec3f(u.w, v.w, w.w);
    var st: vec3f = q / size;
    var key: f32 = origin.w;

    var k: f32 = (w.w-u.w)/(2.0*v.w);
    var foot: f32 = clamp((q.y+k*0.5*(u.w+w.w))/(1.0-k*k),-v.w,v.w);
    var normal: vec3f = normalize(q.x*u.xyz+(q.y-foot)*v.xyz+q.z*w.xyz);
    var rim: f32 = sq(1.0 - abs(dot(ray, normal)));

    if (key >= 1.0) {
        var fanP: vec2f = vec2f(st.x, st.y + 1.0);
        var fanAng: f32 = atan2(fanP.x, max(0.08, fanP.y));
        var fanR: f32 = length(fanP);
        normal = normalize(w.xyz-0.38*st.x*u.xyz+(0.34*fanP.y-0.19)*v.xyz);
        rim = sq(1.0-abs(dot(ray,normal)));
        var hammer: f32 = fbm(st.xy * 8.5 + vec2f(key * 3.1));
        var pleat: f32 = sin(fanAng * 36.0 + 0.35 * sin(fanR * 9.0));
        var fineVein: f32 = 0.5 + 0.5 * sin(fanAng * 127.0 + 2.9 * hammer + 0.51*sin(fanR*13.0));
        var groove: f32 = 0.5 + 0.5 * pleat;
        var rib: vec3f = u.xyz*cos(fanAng)-v.xyz*sin(fanAng);
        var leafN: vec3f = normalize(normal+rib*(cos(fanAng*36.0+0.61*sin(fanR*4.7))*0.37+(hammer-0.5)*0.36+(fineVein-0.5)*0.26));
        if (dot(ray,leafN)>0.0) { leafN=-leafN; }

        var refl: vec3f = reflect(ray, leafN);
        var ndl: f32 = sat(dot(leafN, sun()));
        var backTrans: f32 = pow(sat(dot(ray, sun())), 4.0) * (0.45 + 0.55 * sat(fanR * 0.55));
        var spec: f32 = pow(sat(dot(refl, sun())), 22.0) * (0.62 + 0.58 * fineVein);
        var broadSpec: f32 = pow(sat(dot(refl, sun())), 5.0);

        var deepCopper: vec3f = vec3f(0.24, 0.068, 0.022);
        var burnishedCopper: vec3f = vec3f(1.51, 0.37, 0.095);
        var roseGoldEdge: vec3f = vec3f(1.75, 0.88, 0.42);
        var leafCol: vec3f = mix(deepCopper, burnishedCopper, sat(0.03 + 0.21 * groove + 0.27 * fineVein + 1.19*(hammer-0.5)));
        var margin: f32 = 1.0-smoothstep(0.006,0.043,lip(fanAng,key)-fanR);
        leafCol = mix(leafCol, roseGoldEdge, sat(margin * 0.42 + backTrans * 0.26));

        var amb: vec3f = vec3f(0.18, 0.16, 0.12) * (0.55 + 0.45 * leafN.y);
        var col: vec3f = leafCol * (amb + vec3f(1.35, 0.92, 0.48) * (0.13 + 0.78 * ndl) * (0.45 + 0.65 * sunlit));
        col += vec3f(2.85, 1.48, 0.68) * (spec * 0.95 + broadSpec * 0.24) * (0.35 + 0.85 * sunlit);
        col += vec3f(0.42, 0.18, 0.05) * rim * (0.45 + 0.55 * sunlit);
        var glint: f32 = pow(sat(dot(reflect(ray,leafN),normalize(vec3f(0.617,0.74,-0.29)))),34.0);
        var reflection: f32 = pow(sat(reflect(ray,leafN).y),4.0);
        col += vec3f(1.0,0.52,0.243)*(glint*4.7+reflection*0.26+margin*0.81+0.068*pow(fineVein,7.0))*(.29+.71*sunlit);
        if (key>=2.0) {
            return mix(vec3f(0.018,0.025,0.003),vec3f(0.617,0.717,0.031),sat(0.7*hammer+0.31*fineVein+0.43*margin))*(0.41+0.71*sunlit+0.27*backTrans);
        }
        var through: f32 = smoothstep(0.19,1.91,fanR)*pow(sat(dot(ray,sun())),3.0);
        col += vec3f(1.0,0.241,0.053)*through*(0.26+0.93*sq(hammer))*(0.29+0.53*groove);
        var skyLight: f32 = pow(sat(dot(refl,normalize(vec3f(0.31,-0.62,-0.69)))),17.0);
        var curl: f32 = pow(sat(0.44+0.59*cos(157.0*fanAng+6.11*hammer)),6.0);
        col += vec3f(1.18,0.56,0.22)*(0.71*curl+1.37*skyLight)*smoothstep(0.79,1.71,fanR);
        return col*(0.46+0.78*hammer+0.17*fineVein);
    }

    var rock: vec2f = p.xy+vec2f(0.71,-0.69)*p.z;
    var wear: f32 = fbm(rock*6.391);
    var hammered: f32 = fbm(rock*49.13+vec2f(wear*6.11));
    if (key<0.0) { return vec3f(0.091,0.097,0.007)*(0.351+0.83*sunlit); }
    var spiral: f32 = p.x+0.28*p.z+0.19*p.y+0.321*sin(p.y*1.67+p.z*0.78)+0.53*fbm(rock*1.13)+0.071*wear;
    var barkUV: vec2f = vec2f(spiral * 3.2, p.y * 1.45);
    var macroBark: f32 = fbm(barkUV);
    var flutePhase: f32 = spiral * 8.57 + 3.1 * macroBark;
    var flute: f32 = 0.5 + 0.5 * sin(flutePhase);
    var fineGrain: f32 = fbm(barkUV*vec2f(9.5,4.2)+vec2f(4.17*macroBark));
    var softness: f32 = 1.0/(1.0+0.14*hit.x);
    var striae: f32 = sin(4.17*flutePhase+fineGrain*9.47)*softness;
    var pit: f32 = mix(0.5,noise2((p.xy+p.zz)*87.0),softness);
    fineGrain = sat(1.21*fineGrain+0.37*striae+0.29*pit-0.25);
    var grainAxis: vec3f = normalize(vec3f(1.0,0.39+0.76*cos(p.y*1.821+p.z*0.819),0.41));
    var detail: f32 = 0.26*cos(flutePhase)+0.29*striae+0.48*(fineGrain-0.5);
    var barkN: vec3f = normalize(normal+grainAxis*detail+vec3f(hammered-0.5,pit-0.5,wear-0.5)*0.37);

    var oxMask: f32 = smoothstep(0.43,0.67,0.061*(1.0-flute)+1.08*(wear-0.5)+0.71*hammered+1.31*(macroBark-0.486)+0.19*sat(barkN.y)+0.14*(1.0-fineGrain));
    var trunk: f32 = smoothstep(0.10,0.24,max(u.w,w.w));
    oxMask *= trunk;
    var rawCopper: vec3f = mix(vec3f(0.034, 0.015, 0.007), vec3f(0.82, 0.26, 0.068), sat(flute*0.24+fineGrain*0.39+0.48*(wear-0.391)));
    var verdigris: vec3f = mix(vec3f(0.032, 0.155, 0.118), vec3f(0.14, 0.62, 0.513), sat((wear-0.37)*1.4 + fineGrain * 0.59));
    var barkAlb: vec3f = mix(rawCopper, verdigris, oxMask);

    var baseMoss: f32 = (1.0 - smoothstep(0.38, 1.45, p.y - floorAt(p.xz))) * smoothstep(0.34, 0.54, wear) * sat(barkN.y + 0.25);
    barkAlb = mix(barkAlb, vec3f(0.085, 0.165, 0.025), baseMoss * 0.78);

    var ndl: f32 = sat(dot(barkN, sun()));
    var spec: f32 = pow(sat(dot(reflect(ray, barkN), sun())), 18.0) * (1.0 - oxMask * 0.75) * (1.0 - baseMoss);
    var amb: vec3f = mix(vec3f(0.138, 0.162, 0.14), vec3f(0.34, 0.32, 0.21), sat(barkN.y * 0.5 + 0.5));
    var col: vec3f = barkAlb * (amb + vec3f(1.38, 0.94, 0.48) * ndl * (0.35 + 0.75 * sunlit));
    col += vec3f(2.95, 1.52, 0.62) * spec * (0.35 + 0.85 * sunlit) + rawCopper * rim * 0.22;
    var reflected: vec3f = reflect(ray,barkN);
    var windowLight: f32 = pow(sat(dot(reflected,normalize(vec3f(0.691,0.51,-0.41)))),31.0);
    var opening: f32 = smoothstep(0.41,0.88,reflected.y);
    col += vec3f(1.0,0.55,0.31)*(windowLight*0.77+opening*0.32)*(1.0-0.87*oxMask)*(0.27+0.73*fineGrain);
    var edgeLight: f32 = pow(sat(1.0-abs(dot(barkN,ray))),3.0);
    var coat: f32 = pow(sat(dot(reflected,normalize(vec3f(-0.41,0.58,-0.431)))),21.0);
    var streak: f32 = pow(sat(0.61+0.44*cos(flutePhase*3.0+1.13*striae)),6.0);
    col += vec3f(1.0,0.51,0.23)*(0.771*coat+streak*(1.61*edgeLight+0.231*fineGrain))*(1.0-0.821*oxMask);
    col += vec3f(0.039,0.231,0.221)*oxMask*sq(fineGrain)*softness;
    col *= 0.71+0.36*sat(barkN.y+0.19)+0.12*rim;
    var cavity: f32 = smoothstep(0.15,0.76,0.26*flute+0.74*hammered);
    var cover: f32 = trunk*smoothstep(0.43,0.71,wear+(hammered-0.41)*0.67)*smoothstep(0.31,0.93,normal.y);
    var pile: f32 = 0.33*pit+0.81*hammered;
    var velvet: vec3f = mix(vec3f(0.021,0.034,0.007),vec3f(0.49,0.531,0.037),sq(pile))*(0.41+0.93*sunlit+0.61*rim);
    return mix(col*(0.46+0.63*cavity+0.47*(fineGrain-0.52)),velvet,cover);
}
fn airCanopyDapple(p: vec3f, t: f32) -> f32 {
    let s = sun();
    let proj = p.xz - p.y * s.xz / max(0.2, s.y);
    let q = proj * 0.22 + vec2f(0.07 * sin(t), 0.05 * cos(t));
    let cloud = 0.64 * noise2(q) + 0.36 * noise2(q * 2.13 + vec2f(4.7, -3.1));
    return 0.32 + 0.68 * smoothstep(0.32, 0.72, cloud);
}

fn airSolarMask(p: vec3f) -> f32 {
    let xy = (p.xy - p.z * sun().xy / sun().z) / 0.069 + vec2f(354.5, 171.5);
    let border = min(min(xy.x, xy.y), min(511.0 - xy.x, 255.0 - xy.y));
    var broad: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.181+vec2f(255.5,132.5);
    var reach: f32 = min(min(broad.x,broad.y),min(511.0-broad.x,255.0-broad.y));
    return smoothstep(0.0,19.0,mix(border,reach,groveBlend(p)));
}

fn mist(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32, offset: f32) -> vec3f {
    let motion = airMove();

    let wind = vec2f(cos(t), sin(t));
    var shaft: f32 = 0.0;
    var low: f32 = 0.0;
    let shaftSpan = min(21.0, depth);
    // Keep ground mist visible from elevated cameras by extending the low-mist sample window.
    let lowSpan = mix(shaftSpan, min(42.0, depth), motion);
    let lowScale = shaftSpan / max(0.001, lowSpan);
    for (var i: i32 = 0; i < 16; i++) {
        let frac = (f32(i) + offset) / 16.0;
        let pShaft = eye + ray * (frac * shaftSpan);
        let inSolar = airSolarMask(pShaft);
        var through = transmission(pShaft);
        if (inSolar < 0.999) {
            through = mix(through, mix(airCanopyDapple(pShaft, t), through, inSolar), motion);
        }
        shaft += through;

        let pLow = eye + ray * (frac * lowSpan);
        var lowThrough = through;
        if (lowSpan > shaftSpan + 0.01) {
            let inSolarL = airSolarMask(pLow);
            lowThrough = transmission(pLow);
            if (inSolarL < 0.999) {
                lowThrough = mix(lowThrough, mix(airCanopyDapple(pLow, t), lowThrough, inSolarL), motion);
            }
        }
        let mistBand = exp(-sq(mix(1.61,1.45,motion) * (pLow.y - 0.471)));
        low += mistBand * (0.34 + 0.66 * lowThrough);
    }

    let skyLift = exp(-max(0.0, ray.y) * 2.2);
    let vaporRaw = noise2((eye + shaftSpan * ray).xz * 0.41 + wind * 0.51);
    let vapor = mix(vaporRaw, mix(0.52, vaporRaw, 0.35 + 0.65 * skyLift), motion);

    let lowAccum = low * mix(shaftSpan, lowSpan * mix(1.0, 0.62, smoothstep(2.4, 9.0, eye.y)), motion);
    let optical = min(42.0, depth) * (0.012 + uniforms.veil * 0.039) * mix(1.0, 0.42 + 0.58 * skyLift, motion) + lowAccum * (0.004 + 0.015 * vapor);
    let path = 1.0 - exp(-optical * min(1.0, depth * 0.116));
    let groundFog = 1.0 - exp(-lowAccum * mix(0.033,0.031,motion));

    let hazeTint = vec3f(0.125, 0.121, 0.097) * (0.741 + 0.54 * vapor);
    var color = mix(col, hazeTint, path);

    // Composite ground fog smoothly on moved views so shadows stay grounded rather than milky.
    let fogTint = mix(vec3f(0.155, 0.172, 0.178), vec3f(0.245, 0.215, 0.165), sat(dot(ray, sun()) * 0.5 + 0.5));
    let fogAdd = color + vec3f(0.209, 0.224, 0.231) * groundFog;
    let fogBlend = mix(color, fogTint * (0.78 + 0.32 * vapor), groundFog * 0.58) + vec3f(0.115, 0.122, 0.125) * groundFog * (0.45 + 0.55 * lowScale);
    color = mix(fogAdd, fogBlend, motion);

    let glow = exp(-3.71 * length(ray - sun()));
    let shaftDamp = mix(1.0, 0.65 + 0.35 * skyLift, motion);
    color += vec3f(1.0, 0.76, 0.477) * shaft * (0.0013 + 0.0061 * glow) * shaftSpan * (0.23 + uniforms.veil) * shaftDamp;
    return color;
}
fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var hit: vec3f = trace(eye,ray,180.0);
    var landT: f32 = terrain(eye,ray,hit.x);
    var depth: f32 = min(hit.x,landT);
    var p: vec3f = eye+ray*depth;
    var color: vec3f = vec3f(0.0);
    if (landT < hit.x) {
        color = ground(p,ray,t,transmission(p));
    } else if (hit.y >= 0.0) {
        color = objectLight(p,ray,hit,t,transmission(p));
    } else {
        color = horizon(eye,ray,t);
    }
    // Let the last ridge recede into the forest at grazing angles.
    if (landT<hit.x && depth>26.0 && rigChanged()) {
        var fade: f32 = smoothstep(26.0,65.0,depth)*groveView();
        color = mix(color,horizon(eye,ray,t),fade);
    }
    var dither: f32 = fract(52.9829189*fract(dot(floor(uv*uniforms.resolution),vec2f(0.06711056,0.00583715)))+0.211*hashCell(vec2i(floor(uv*uniforms.resolution))));
    return vec4f(mist(eye,ray,color,depth,t,dither),depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
