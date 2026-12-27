// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunlight: f32,
    flowers: f32,
    wind: f32,
    clouds: f32,
    chop: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var townTex: texture_2d<f32>;
@group(0) @binding(2) var binsTex: texture_2d<f32>;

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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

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

fn aegeanView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = wave();
    return vec3f(0.791*(uniforms.travel-0.5)+0.121*sin(2.0*t),1.761+0.41*(uniforms.altitude-0.5)-0.17*(uniforms.approach-0.5),1.57*(uniforms.approach-0.5)-0.621);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
    // Follow the staircase below roof height. Above the ridge the
    // view can move freely out over the harbour and across the roofs.
    var highView: f32 = smoothstep(9.41,13.37,eye.y);
    var run: f32 = max(0.0,abs(eye.z)-1.41);
    var lengthLimit: f32 = mix(9.59,5.69,step(0.0,eye.z))+12.31*highView;
    eye.z = sign(eye.z)*(min(1.41,abs(eye.z))+run/(1.0+run/lengthLimit));
    var sideRun: f32 = max(0.0,abs(eye.x)-0.52);
    var halfLane: f32 = mix(0.16,0.18,step(0.0,eye.x))+15.32*highView;
    eye.x = sign(eye.x)*(min(0.52,abs(eye.x))+sideRun/(1.0+sideRun/halfLane));
    var rise: f32 = 0.146*max(0.0,-2.38-eye.z);
    eye.y = max(1.06+rise,eye.y);
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.31*uniforms.resolution.x);
    if (rigChanged()) { film *= rigFov(); }
    var narrow: f32 = 1.0-smoothstep(0.7,1.47,uniforms.resolution.x/uniforms.resolution.y);
    var t: f32 = wave();
    var p: vec2f = turn(film,0.009*cos(2.0*t));
    var yz: vec2f = turn(vec2f(p.y,0.913-0.071*narrow),0.052+0.033*sin(t-0.9)-0.063*narrow);
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.227+0.033*cos(t)+0.051*sin(2.0*t)-0.101*narrow);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn portal(xy: vec2f) -> f32 {
    var door: f32 = length(vec2f(xy.x+0.117,max(0.0,xy.y-1.37)))-0.59;
    var glass: f32 = max(abs(xy.x-1.349)-0.397,abs(xy.y-1.317)-0.591);
    return max(min(door,glass),-xy.y);
}
fn entry(origin: vec3f, ray: vec3f, front: f32, extent: vec3f) -> f32 {
    var p: vec3f = origin+ray*front;
    if (abs(p.x+extent.x)>0.002 || portal(p.zy)>=0.0) { return front; }
    var recess: f32 = 0.241;
    if (p.z>0.87) { recess = 0.064; }
    var endT: f32 = front+recess/max(0.00001,ray.x);
    if (portal((origin+ray*endT).zy)<=0.0) { return endT; }
    var lo: f32 = front;
    for (var j: i32 = 0; j < 9; j++) {
        var m: f32 = (lo+endT)*0.5;
        if (portal((origin+ray*m).zy)<0.0) { lo=m; } else { endT=m; }
    }
    return endT;
}

fn pottery(p: vec3f) -> f32 {
    var radial: f32 = length(p.xz);
    var y: f32 = p.y;
    var r: f32 = 0.111+0.089*sqrt(sat(1.0-sq((y+0.041)/0.371)));
    r -= 0.071*smoothstep(0.131,0.271,y);
    var jar: f32 = max(radial-r,max(-y-0.377,y-0.339));
    jar = max(jar,min(0.079-radial,y-0.191));
    var lip: f32 = length(vec2f(radial-0.091,y-0.337))-0.023;
    var ear: vec2f = turn(p.xz,0.571);
    var loopRing: f32 = length(vec2f(length(vec2f(abs(ear.y)-0.179,p.y-0.179))-0.077,ear.x))-0.019;
    return min(loopRing,min(lip,jar));
}
fn cluster(p: vec3f) -> f32 {
    var q: vec2f = p.yz*3.71+vec2f(1.97*p.x);
    var leaf: f32 = noise2(q*2.11);
    var tuft: f32 = noise2(q);
    return length(p)-0.53-0.37*(tuft-0.33)-0.159*leaf;
}

// The drum, thatched roof and pots use the same clipped conic section.
fn section(start: vec3f, dir: vec3f, extent: vec3f, taper: f32, top: f32) -> f32 {
    var h: f32 = 0.5*(1.0+start.y/extent.y);
    var r: f32 = extent.x*(1.0-taper*h);
    var dr: f32 = -0.5*extent.x*taper*dir.y/extent.y;
    var a: f32 = dot(dir.xz,dir.xz)-dr*dr;
    var b: f32 = dot(start.xz,dir.xz)-r*dr;
    var c: f32 = dot(start.xz,start.xz)-r*r;
    var disc: f32 = b*b-a*c;
    if (disc<0.0) { return 1000.0; }
    var t: f32 = c/(-b+sqrt(disc)+0.0000001);
    if (t<top-0.0001) {
        var p: vec3f = start+top*dir;
        var cap: f32 = r+top*dr;
        if (dot(p.xz,p.xz)>cap*cap) { return 1000.0; }
        return top;
    }
    return t;
}
// Split a stratum with oblique joints and a battered crown.
// Each opposing plane pair narrows the same ray interval.
fn cragFrame(p: vec3f, key: f32) -> vec3f {
    var q: vec2f = turn(p.xz,0.309+key*3.19);
    return vec3f(q.x+p.y*(key-0.47)*0.38,p.y+0.131*q.x-0.097*q.y,q.y+p.y*0.12);
}
fn joints(h: vec3f) -> vec3f {
    return vec3f(h.x*0.57+h.z,h.x-h.z*0.659,h.y+0.17*h.z+0.231*h.x);
}
fn facets(p: vec3f, d: vec3f, e: vec3f, span: vec2f) -> vec2f {
    var inv: vec3f = (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.000001));
    var a: vec3f = (-e-p)*inv;
    var b: vec3f = (e-p)*inv;
    var lo: vec3f = min(a,b);
    var hi: vec3f = max(a,b);
    return vec2f(max(span.x,max(max(lo.x,lo.y),lo.z)),min(span.y,min(min(hi.x,hi.y),hi.z)));
}
fn cut(p: vec3f, key: f32) -> f32 {
    var a: vec3f = cragFrame(p,key);
    var b: vec3f = max(abs(a)-vec3f(0.673,0.949,0.741),abs(joints(a))-vec3f(0.739,0.739,0.911));
    var q: vec3f = max(abs(p)-vec3f(1.0),b);
    var plane: f32 = max(max(q.x,q.y),q.z);
    // Fractures penetrate on intersecting bedding and cross-joint
    // planes. Neither noise projection runs along a cliff face.
    var r: vec3f = a*vec3f(3.71,6.19,3.27)+vec3f(31.91,4.41,17.23)*key;
    var band: f32 = noise2(r.xy+vec2f(0.43,-0.29)*r.z);
    var split: f32 = noise2(r.zy+vec2f(-0.83,0.37)*r.x+vec2f(band));
    var seam: f32 = abs(noise2(r.xz*1.73+vec2f(0.81,-0.97)*r.y+vec2f(0.79*split))-0.51);
    var wash: f32 = 0.11*band+0.081*split+0.119*(1.0-smoothstep(0.009,0.141,seam));
    return plane+wash+0.003;
}

fn crag(o: vec3f, d: vec3f, key: f32, span: vec2f) -> f32 {
    var a: vec3f = cragFrame(o,key);
    var b: vec3f = cragFrame(d,key);
    var h: vec2f = facets(a,b,vec3f(0.673,0.949,0.741),span);
    var j: vec2f = facets(joints(a),joints(b),vec3f(0.739,0.739,0.911),h);
    if (j.x>=j.y) { return span.y; }
    // Clip the convex hull first. Intersect the broken planes
    // inside it for both the camera ray and the sunlight.
    var t: f32 = j.x;
    var stepD: f32 = min((j.y-j.x)/14.0,0.047/max(0.000001,length(d)));
    for (var i: i32 = 0; i<72; i++) {
        var start: f32 = t;
        t += stepD;
        if (t>=j.y) { break; }
        if (cut(o+d*t,key)<=0.0) {
            for (var bisection: i32 = 0; bisection<4; bisection++) {
                var mid: f32 = (t+start)*0.5;
                if (cut(o+d*mid,key)>0.0) { start = mid; } else { t = mid; }
            }
            return t;
        }
    }
    return span.y;
}

fn pickTown(ray: vec3f, bound: f32) -> vec2f {
    var q: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.00001,abs(ray.z))));
    var tile: vec2i = clamp(vec2i(floor((q+vec2f(1.0))*vec2f(56.0,36.0))),vec2i(0),vec2i(111,71));
    var hit: vec2f = vec2f(bound,-1.0);
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
    for (var sector: i32 = 0; sector<8; sector++) {
        if (sector==4 && aegeanView()<=0.0) { break; }
        var words: vec4f = textureLoad(binsTex,tile+vec2i(112*sector,0),0);
        for (var i: i32 = 0; i<4; i++) {
            var bits: u32 = u32(words[i]);
            for (var j: i32 = 0; j<20; j++) {
                if (bits==0u) { break; }
                var k: i32 = 80*sector+20*i+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var base: vec4f = textureLoad(townTex,vec2i(k,0),0);
                var e: vec3f = textureLoad(townTex,vec2i(k,1),0).xyz;
                var a: vec3f = (base.xyz-e)*inv;
                var b: vec3f = (base.xyz+e)*inv;
                var low: vec3f = min(a,b);
                var high: vec3f = max(a,b);
                var t: f32 = max(low.x,max(low.y,low.z));
                var limit: f32 = min(hit.x,min(high.x,min(high.y,high.z)));
                if (t>=limit) { continue; }
                if (t<0.001) {
                    if (limit<=0.001 || !rigChanged() || base.w<6.0) { continue; }
                    t = 0.001;
                }
                var kind: i32 = i32(base.w);
                if (k>=30 && k<35) {
                    if (k==30 && ray.x>0.001 && aegeanView()>0.0) {
                        var front: vec3f = camera()+ray*t;
                        var pane: vec2f = front.zy-vec2f(-0.083,1.831);
                        var halfSize: vec2f = vec2f(0.471,0.607);
                        if (abs(t*ray.x-base.x+e.x)<0.001 && abs(pane.x)<halfSize.x && abs(pane.y)<halfSize.y) {
                            var bevel: vec2f = (halfSize-sign(ray.zy)*pane)/max(abs(ray.zy),vec2f(0.000001));
                            t += min(min(bevel.x,bevel.y),0.089*aegeanView()/ray.x);
                        }
                    }
                    var portalO: vec3f = vec3f(-base.x,camera().y+0.31+0.37*f32(k-30),-base.z);
                    t = entry(portalO,ray,t,e);
                } else if (k>=356 && k<360) {
                    var floorY: f32 = 0.264+0.146*(0.55+4.11*f32(k-356));
                    var portalO: vec3f = vec3f(-base.x,camera().y-floorY,-base.z);
                    t = entry(portalO,ray,t,e);
                } else if (kind==3 || kind==4) {
                    t = section(-base.xyz,ray,e,mix(0.167,0.977,step(3.5,base.w)),t);
                } else if (kind==9) {
                    var d: vec3f = ray/e;
                    var start: vec3f = base.xyz/e;
                    var r: f32 = 1.0/dot(d,d);
                    var middle: f32 = dot(start,d)*r;
                    var foot: vec3f = start-d*middle;
                    var h: f32 = 1.0-dot(foot,foot);
                    if (h<=0.0) { continue; }
                    t = max(0.001,middle-sqrt(h*r));
                    var hop: f32 = sqrt(h*r)*0.131;
                    for (var s: i32 = 0; s<10; s++) {
                        var sampleP: vec3f = d*t-start;
                        var f: f32 = cluster(sampleP);
                        if (f<0.0) { break; }
                        t += hop;
                        if (s==9 || t>=limit) { t=limit; break; }
                    }
                } else if (kind==7) {
                    for (var l: i32 = 0; l<27; l++) {
                        var pos: vec3f = t*ray-base.xyz;
                        var gap: f32 = pottery(pos);
                        if (gap<0.0017) { break; }
                        t += max(0.00121,gap*0.619);
                        if (t>=limit) { break; }
                        if (l==26) { t=limit; }
                    }
                } else if (kind==6) {
                    t = crag(-base.xyz/e,ray/e,textureLoad(townTex,vec2i(k,1),0).w,vec2f(t,limit));
                } else if (kind==10) {
                    var dir: vec2f = ray.yz/e.yz;
                    var pos: vec2f = base.yz/e.yz;
                    var v: f32 = 1.0/max(0.000001,dot(dir,dir));
                    var mid: f32 = dot(pos,dir)*v;
                    var foot: vec2f = pos-dir*mid;
                    var h: f32 = 1.0-dot(foot,foot);
                    if (h<=0.0 || mid+sqrt(h*v)<t) { continue; }
                    t = max(t,mid-sqrt(h*v));
                }
                if (t<limit) { hit = vec2f(t,f32(k)); }
            }
        }
    }
    return hit;
}

// Project the same wind-bent sprigs and bracts as the camera sees.
// Keep the window reveals, shutters and woody stems in the light path.

// Sunlit lateen rigs rock with the swell. Hull, gunwale, mast, booms
// and canvas are intersected in the same rolling local frame.

// Solve for a displaced sea surface. The amplitude tapers at grazing angles
// so the ray height is strictly decreasing relative to the swell.
fn swell(q: vec2f, t: f32) -> vec3f {
    var u: vec2f = vec2f(0.951,-0.337);
    var v: vec2f = vec2f(0.237,1.261);
    var w: vec2f = vec2f(1.441,1.097);
    var a: f32 = dot(q,u)+t*3.0;
    var b: f32 = dot(q,v)-t*4.0;
    var c: f32 = dot(q,w)+t*5.0;
    var h: f32 = 0.59*sin(a)+0.29*cos(b)+0.12*sin(c);
    var grad: vec2f = 0.59*cos(a)*u-0.29*sin(b)*v+0.12*cos(c)*w;
    return vec3f(h,grad);
}
fn amplitude(ray: vec3f) -> f32 {
    return min(0.154,0.54*max(0.0,-ray.y))*(0.41+0.59*uniforms.chop);
}
fn paintedSurface(eye: vec3f, ray: vec3f, t: f32) -> f32 {
    if (ray.y>=-0.011) { return 500.0; }
    var d: f32 = (-7.0-eye.y)/ray.y;
    if (d>501.0) { return 500.0; }
    var strength: f32 = amplitude(ray);
    for (var k: i32 = 0; k<4; k++) {
        var p: vec3f = eye+ray*d;
        var sea: vec3f = strength*swell(p.xz,t);
        d -= (p.y+7.0-sea.x)/(ray.y-dot(sea.yz,ray.xz));
    }
    return min(d,500.0);
}


fn surface(eye: vec3f, ray: vec3f, t: f32) -> f32 {
    if (aegeanView()<=0.0) { return paintedSurface(eye,ray,t); }
    if (ray.y>=-0.000001) { return 500.0; }
    var d: f32 = (-7.0-eye.y)/ray.y;
    if (d>501.0) { return 500.0; }
    var strength: f32 = amplitude(ray);
    var lo: f32 = max(0.001,d+strength/ray.y);
    var hi: f32 = d-strength/ray.y;
    if (hi<=lo) { return 500.0; }
    for (var k: i32 = 0; k<6; k++) {
        var p: vec3f = eye+ray*d;
        var sea: vec3f = strength*swell(p.xz,t);
        var gap: f32 = p.y+7.0-sea.x;
        if (abs(gap)<0.000001) { break; }
        if (gap>0.0) { lo=d; }
        else { hi=d; }
        var slope: f32 = ray.y-dot(sea.yz,ray.xz);
        d=clamp(d-gap/min(slope,-0.000001),lo,hi);
    }
    return min(d,500.0);
}

fn draw(uv: vec2f) -> vec4f {
    var ray: vec3f = viewRay(uv);
    var depth: f32 = surface(camera(),ray,wave());
    return vec4f(pickTown(ray,depth),depth,0.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
