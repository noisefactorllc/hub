// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    bloom: f32,
    sunset: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var plantsTex: texture_2d<f32>;
@group(0) @binding(2) var binsTex: texture_2d<f32>;
@group(0) @binding(3) var valleyTex: texture_2d<f32>;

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

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor(l/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn flank(v: f32) -> f32 { return step(0.0,v)*2.0-1.0; }
fn pathX(z: f32) -> f32 {
    var k: f32 = 0.628318531*z;
    return 0.274*sin(k)+0.084*sin(2.0*k-0.79);
}
fn soilAt(x: f32) -> f32 { return 0.061*x+0.041*abs(x); }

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

fn shotEye() -> vec3f {
    var t: f32 = wave();
    var z: f32 = 10.0*fract(uniforms.time)+0.327*(uniforms.approach-0.5);
    return vec3f(0.831*pathX(z)+0.203*(uniforms.travel-0.5)+0.051*sin(t*2.0),0.978+0.267*(uniforms.altitude-0.59)+0.037*sin(t*3.0),z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    // Ease the moving eye into the outer beds and keep it above both slopes.
    var side: f32 = max(0.0,abs(eye.x)-3.5);
    eye.x = sign(eye.x)*(min(abs(eye.x),3.5)+1.7*side/(1.7+side));
    var forward: f32 = eye.z-shotEye().z;
    var reach: f32 = max(0.0,abs(forward)-4.0);
    eye.z = shotEye().z+sign(forward)*(min(abs(forward),4.0)+2.0*reach/(2.0+reach));
    var floorY: f32 = soilAt(eye.x)+0.23;
    if (eye.y<floorY+0.28) { eye.y = floorY+0.0784/(floorY+0.56-eye.y); }
    if (eye.y>3.0) { eye.y = 3.0+3.0*(eye.y-3.0)/eye.y; }
    return eye;
}
fn juneView() -> f32 {
    var shift: f32 = max(length(camera()-shotEye()),abs(viewTanHalfFov/0.5773502691896258-1.0));
    var angle: f32 = max(length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0)));
    return smoothstep(0.0,0.50,max(shift,angle));
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.23);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.013*cos(2.0*t+0.5));
    var yz: vec2f = turn(vec2f(film.y,0.954),0.081+0.019*sin(t+0.86));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.103*(uniforms.travel-0.5)-0.021*cos(t)+0.023*sin(2.0*t));
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn sun() -> vec3f { return normalize(vec3f(-0.497,0.119+0.061*uniforms.sunset,1.0)); }
// Place complete plants, including the crown and both stem segments.
// Stagger the outer beds and follow the same slope as the grass.
fn plantShift(root: vec4f, joint: vec4f, head: vec4f, eyeZ: f32, i: i32, bed: i32) -> vec4f {
    var offset: vec3f = vec3f(0.0);
    var radius: f32 = head.w;
    if (bed>=2) {
        var side: f32 = 1.0-4.0*fract(0.5*f32(i));
        var spread: f32 = fract(7.41*joint.w+12.77*root.w);
        var x: f32 = side*(2.27+5.89*spread);
        offset.x = x-root.x;
        offset.y = soilAt(x)-soilAt(root.x);
        var along: f32 = fract(17.53*joint.w+3.91*root.w);
        offset.z = 10.0*along;
        offset.z -= 10.0*floor((head.z-eyeZ+offset.z)*0.1);
        if (i<60) { radius = min(0.191,radius*(0.71+0.54*root.w)); }
    }
    offset.z -= 10.0*f32(bed%2);
    return vec4f(offset,radius);
}
fn curveError(p: vec2f, v: vec2f, k: f32, u: f32) -> f32 {
    var gap: vec2f = p+u*(v-vec2f(0.0,u*k));
    return dot(gap,gap);
}

// Find a projected point on the leaf. Both branches of a grain head
// are visible where it bends over, even if the curve is nearly vertical.
fn closestArc(p: vec2f, v: vec2f, k: f32) -> f32 {
    if (k<0.00005) { return sat(-dot(p,v)/max(0.00000001,dot(v,v))); }
    var base: f32 = sat(-p.x*flank(v.x)/max(0.00001,abs(v.x)));
    var h: f32 = 0.5*v.y/k;
    var dx: f32 = sqrt(max(0.0,h*h+p.y/k));
    var a: f32 = sat(h-dx);
    var b: f32 = sat(h+dx);
    var u: f32 = base;
    if (curveError(p,v,k,a)<curveError(p,v,k,u)) { u = a; }
    if (curveError(p,v,k,b)<curveError(p,v,k,u)) { u = b; }
    for (var k2: i32 = 0; k2<2; k2++) {
        var gap: vec2f = p+u*(v-vec2f(0.0,u*k));
        var dir: vec2f = v-vec2f(0.0,2.0*k*u);
        u = sat(u-dot(gap,dir)/max(0.000001,dot(dir,dir)));
    }
    return u;
}

// The fluted capsule is anchored in the receptacle. Each filament
// starts around its foot and carries its own gilded, ovoid anther.
fn crown(o: vec3f, d: vec3f, light: vec3f, old: vec4f, radius: f32, seed: f32) -> vec4f {
    var hit: vec4f = old;
    var base: vec3f = o-vec3f(0.0,0.0,0.137);
    var proj: vec3f = base-d*dot(base,d);
    var extent: f32 = 0.1369;
    if (rigChanged()) { extent = 0.16; }
    if (dot(proj,proj)>extent) { return old; }
    var scale: vec3f = vec3f(1.0,1.0,0.807);
    var p: vec3f = base*scale;
    var v: vec3f = d*scale;
    var mid: f32 = -dot(p,v)/dot(v,v);
    var n: vec3f = p+mid*v;
    var det: f32 = 0.015129-dot(n,n);
    if (det>0.0) {
        var depth: f32 = mid-sqrt(det/dot(v,v));
        if (rigChanged() && depth<=0.01) { depth = mid+sqrt(det/dot(v,v)); }
        if (depth>0.01 && depth*radius<hit.a) {
            var normal: vec3f = normalize((p+depth*v)*scale);
            var theta: f32 = atan2(normal.y,normal.x+0.000001);
            var ridge: f32 = pow(sat(0.5+0.5*cos(12.0*theta+0.071*normal.z)),4.71);
            var cap: f32 = smoothstep(0.53,0.771,normal.z);
            var dust: f32 = noise2(normal.xy*24.0);
            var lit: f32 = sat(dot(normal,light)*0.891+0.31+0.199*dust);
            var rim: f32 = pow(sat(1.0+dot(normal,d)),3.0);
            var velvet: vec3f = mix(vec3f(0.023,0.009,0.019),vec3f(0.131,0.063,0.029),cap);
            velvet *= (0.4+1.91*lit)*(0.53+0.831*dust);
            velvet += vec3f(0.611,0.391,0.137)*(0.059+lit+rim)*(0.53+0.77*cap)*ridge;
            velvet += vec3f(0.693,0.437,0.133)*sq(lit)*pow(dust,4.0);
            hit = vec4f(velvet,depth*radius);
        }
    }
    var blur: f32 = clamp(0.71*length(o)/uniforms.resolution.y,0.002,0.029);
    if (rigChanged()) { blur = clamp(0.71*rigFov()*length(o)/uniforms.resolution.y,0.002,0.029); }
    for (var i: i32 = 0; i<97; i++) {
        if (i>=37 && radius<0.171) { break; }
        var f: f32 = f32(i);
        var b: f32 = hashCell(vec2i(vec2f(f,41.0)));
        var a: f32 = 2.399963*f+0.147*b+1.31*seed;
        var dir: vec2f = vec2f(cos(a),sin(a));
        var h: f32 = hashCell(vec2i(vec2f(f,13.0)));
        var root: vec3f = vec3f(dir*(0.093+0.061*b),0.031);
        var stem: vec3f = vec3f(dir*(0.099+0.081*b)+vec2f(dir.y,-dir.x)*0.031,0.107+0.119*h);
        var to: vec3f = root-o;
        var span: vec3f = stem-d*dot(stem,d);
        var u: f32 = sat(-dot(span,to)/max(0.000001,dot(span,span)));
        var delta: vec3f = to+u*stem;
        var depth: f32 = dot(delta,d);
        if (depth<0.01 || depth*radius>=hit.a) { continue; }
        var norm: vec3f = d*depth-delta;
        var r: f32 = length(norm);
        var pollen: f32 = smoothstep(0.887,0.961,u);
        var size: f32 = 0.0043+0.0051*pollen;
        if (r>size+blur) { continue; }
        var coat: f32 = sat(0.34+0.83*dot(norm,light)/size+0.391*b);
        var t: f32 = 1.0-smoothstep(size-blur,size+blur,r);
        var stamen: vec3f = vec3f(0.021,0.007,0.015)*(0.47+coat);
        stamen += vec3f(0.291,0.159,0.041)*sq(coat)*(0.39+0.73*pollen);
        stamen += vec3f(2.73,1.381,0.151)*pollen*sq(coat)*sq(h);
        hit = vec4f(mix(hit.rgb,stamen,t),mix(hit.a,depth*radius,step(0.5,t)));
    }
    return hit;
}
// Intersect overlapping quadratic petals in their own rotated frames.
// Separate curvature along and across the petal allows a rolled lip
// to eclipse the stamens, and the opposite petal to show through a cleft.
fn poppy(eye: vec3f, ray: vec3f, tip: vec4f, pose: vec4f, back: vec4f, t: f32) -> vec4f {
    var axis: vec3f = pose.xyz;
    var pole: vec3f = vec3f(0.0,0.0,1.0);
    if (abs(axis.z)>0.95) { pole = vec3f(0.0,1.0,0.0); }
    var right: vec3f = normalize(cross(axis,pole));
    var up: vec3f = cross(axis,right);
    var p: vec3f = (eye-tip.xyz)/tip.w;
    var o: vec3f = vec3f(dot(p,right),dot(p,up),dot(p,axis));
    var d: vec3f = vec3f(dot(ray,right),dot(ray,up),dot(ray,axis));
    var light: vec3f = vec3f(dot(sun(),right),dot(sun(),up),dot(sun(),axis));
    var hit: vec4f = back;
    var pos: vec3f = vec3f(0.0);
    var frame: vec4f = vec4f(0.0);
    var lipGap: f32 = 0.0;
    // Recenter the petal quadratic near the receptacle. Restore the
    // origin shift before comparing depth with the stem and capsule.
    var shiftT: f32 = 0.0;
    var localEye: vec3f = o;
    if (rigChanged()) {
        shiftT = max(0.0,-dot(o,d)-1.85);
        localEye = o+d*shiftT;
    }
    var cup: f32 = 0.674-0.253*uniforms.bloom;
    for (var k: i32 = 0; k<4; k++) {
        var f: f32 = f32(k);
        var a: f32 = pose.w*6.137+1.57079633*f+0.073*uniforms.wind*sin(3.0*t+2.91*f);
        var vo: vec2f = turn(localEye.xy,a);
        var vd: vec2f = turn(d.xy,a);
        var lift: f32 = 0.167+0.139*sin(f*5.11+7.31*pose.w+0.34*sin(t*2.0));
        lift += 0.087*sat(-sin(a))*smoothstep(0.391,0.463,tip.w);
        var bend: vec2f = vec2f(cup+0.137*cos(a*3.0),0.647+0.141*sin(3.0*a));
        var qa: f32 = max(0.0000001,dot(vd*vd,bend));
        var qb: f32 = dot(vo*vd,bend)+0.5*(lift*vd.x-d.z);
        var qc: f32 = dot(vo*vo,bend)+lift*vo.x-localEye.z;
        var disc: f32 = qb*qb-qa*qc;
        if (disc<=0.0) { continue; }
        var sr: f32 = sqrt(disc);
        var u: f32 = -qb-flank(qb)*sr;
        for (var j: i32 = 0; j<2; j++) {
            var root: f32 = u/qa;
            if (j==1) { root = qc/u; }
            if (root<=0.01 || (root+shiftT)*tip.w>=hit.a) { continue; }
            var q: vec2f = vo+root*vd;
            if (q.x<0.0 || q.x>1.17 || abs(q.y)>0.811) { continue; }
            var rad: vec2f = q/max(0.0001,length(q));
            var pleat: f32 = noise2(rad*11.7+q*2.63+vec2f(f));
            var lip: f32 = 0.987+0.051*(pleat-0.5)+0.024*sin(11.3*rad.y+2.0*t+f);
            lip += 0.037*noise2(q*4.73+vec2f(f))-0.071*sq(abs(rad.y));
            var lobe: f32 = abs(q.y)-0.889*sqrt(sat(1.0-sq((q.x-0.631)/0.657)));
            var rim: f32 = max(lobe,length(q)-lip);
            if (rim>0.0) { continue; }
            hit.a = (root+shiftT)*tip.w;
            frame = vec4f(a,bend,lift);
            pos = vec3f(q,pleat);
            lipGap = -rim;
        }
    }
    if (hit.a<back.a) {
        var r: f32 = length(pos.xy);
        var radial: vec2f = pos.xy/max(r,0.0001);
        var uv: vec2f = pos.xy+vec2f(0.071*pos.z,0.043*frame.w);
        var crease: f32 = fbm(uv*8.11+radial*4.141);
        var pleat: f32 = noise2(uv*3.71+radial*4.13);
        var basin: f32 = smoothstep(0.441,0.71,r)*smoothstep(0.09,0.69,pleat);
        var threads: vec2f = radial+vec2f(0.047*crease+0.031*pos.z,0.051*pos.z+0.047*crease);
        var tissue: f32 = fbm(threads*27.73+uv*4.31);
        var veins: f32 = noise2(threads*83.11+vec2f(2.41*tissue+5.471*r));
        var wrinkle: f32 = fbm(pos.xy*26.1+radial*13.73+vec2f(1.27*tissue,2.93*crease));
        var vein: f32 = sat(veins+0.91*(wrinkle-0.5));
        var velvetVein: f32 = bell((veins-0.379)*24.0)*smoothstep(0.43,0.91,r);
        var ripple: f32 = 0.217*sin(41.711*radial.y+1.93*crease)+1.751*(crease-0.5)+0.673*(tissue-0.5);
        var nq: vec2f = -2.0*frame.yz*pos.xy-vec2f(frame.w,0.0);
        nq += vec2f(-radial.y,radial.x)*ripple;
        var normal: vec3f = normalize(vec3f(turn(nq,-frame.x),1.0));
        var trans: f32 = sat(0.177+0.851*abs(dot(normal,light)));
        var velvet: f32 = 1.0-smoothstep(0.19,0.437,r+0.073*pos.z);
        var streak: f32 = smoothstep(0.647,0.967,vein);
        var rim: f32 = exp(-69.0*lipGap);
        var gloss: f32 = pow(sat(1.0-abs(dot(d,normal))),3.0);
        var sheen: f32 = pow(sat(dot(reflect(d,normal),light)),13.0);
        var fold: f32 = (0.39+1.247*sq(trans))*(0.211+1.773*sq(crease));
        fold *= (0.331+0.781*pos.z)*(0.069+1.637*sq(tissue)+1.117*sq(wrinkle)+0.173*streak);
        var silk: vec3f = mix(vec3f(0.61,0.004,0.009),vec3f(3.91,0.093,0.013),sq(r))*fold;
        silk += vec3f(1.49,0.341,0.087)*trans*(0.211*streak+rim*0.471);
        silk += vec3f(0.767,0.391,0.29)*(0.021*gloss+0.091*sheen)*tissue;
        var veinCut: f32 = smoothstep(0.63,0.93,veins)*smoothstep(0.391,0.791,r);
        var peach: f32 = trans*trans*sq(tissue+0.079)*sq(r);
        silk += vec3f(1.79,0.281,0.037)*(0.109*veinCut+0.71*peach);
        var border: f32 = bell(pos.y*1.53);
        var groove: f32 = 0.473+0.611*smoothstep(0.073,0.631,0.711*border+0.319*pos.z+0.273*wrinkle);
        silk *= 0.427+0.631*basin+0.491*sq(pleat);
        silk += vec3f(1.371,0.141,0.011)*basin*(0.39+0.871*vein);
        var transmitted: vec3f = vec3f(3.53,0.221,0.031)*(0.037+0.491*sq(vein)+1.331*sq(wrinkle));
        if (dot(d,normal)>0.0) {
            silk = mix(silk,transmitted,0.519)+vec3f(1.93,0.571,0.13)*rim*sq(tissue);
            silk += vec3f(1.431,0.681,0.351)*(0.211*gloss+1.313*sheen)*tissue;
        }
        silk *= (1.0-0.49*velvetVein)*groove*(0.429+1.167*sq(wrinkle)+0.317*tissue);
        silk = mix(silk,vec3f(0.037,0.001,0.009)*(0.137+sq(crease)),velvet);
        hit = vec4f(silk,hit.a);
    }
    return crown(o,d,light,hit,tip.w,pose.w);
}
fn tassel(slope: vec2f, ray: vec3f, joint: vec3f, top: vec3f, old: vec4f, width: f32, bend: f32, seed: f32, i: i32, across: vec3f, up: vec3f, spatial: f32, motion: f32) -> vec4f {
    var p: vec2f = joint.xy-slope*joint.z;
    var v: vec3f = top-joint;
    var vel: vec2f = v.xy-v.z*slope+vec2f(0.0,bend);
    var sag: f32 = bend;
    if (spatial>0.0) {
        var foot: vec2f = vec2f(dot(joint,across),dot(joint,up));
        var drift: vec2f = vec2f(dot(v,across),dot(v,up)+bend*up.y);
        if (spatial>=1.0) {
            p = foot;
            vel = drift;
            sag = bend*up.y;
        } else {
            p = mix(p,foot,spatial);
            vel = mix(vel,drift,spatial);
            sag = bend*mix(1.0,up.y,spatial);
        }
    }
    var u: f32 = closestArc(p,vel,sag);
    var gap: vec2f = p+u*(vel-vec2f(0.0,sag*u));
    var radius: f32 = length(gap);
    var dist: f32 = (joint.z+u*v.z)*flank(ray.z)/max(0.00001,abs(ray.z));
    if (spatial>0.0) {
        var point: vec3f = joint+u*(v+vec3f(0.0,bend*(1.0-u),0.0));
        if (spatial>=1.0) { dist = dot(point,ray); }
        else { dist = mix(dist,dot(point,ray),spatial); }
    }
    if (dist<=mix(0.137,0.013,motion) || dist>=old.a || radius>1.81*width+0.009) { return old; }
    var tangent: vec2f = vel-vec2f(0.0,2.0*sag*u);
    var side: f32 = flank(tangent.y*gap.x-tangent.x*gap.y);
    var x: f32 = side*radius/width;
    var footprint: f32 = max(0.00031,0.673*dist/uniforms.resolution.y);
    if (rigChanged()) { footprint = max(0.00031,0.673*rigFov()*dist/uniforms.resolution.y); }
    var grain: f32 = hashCell(vec2i(floor(vec2f(371.0*u,19.71*x))));
    var r: f32 = 0.0049-0.0011*u;
    var color: vec3f = vec3f(0.097,0.081,0.013)*(0.31+grain);
    var hair: f32 = 0.0;
    var sunward: f32 = sat(-x*0.51+0.57);
    if (i<80) {
        var cap: f32 = sqrt(sat(1.0-sq((u-0.899)*10.093)));
        r += 0.836*width*cap;
        hair = 0.0113*pow(grain,1.511);
        var ridge: f32 = 0.491+0.289*sq(cos(x*5.69+0.313*u));
        var tint: f32 = sat(0.371+0.61*grain+0.493*x);
        color = mix(vec3f(0.057,0.039,0.007),vec3f(0.199,0.207,0.033),tint)*ridge;
        color += vec3f(0.271,0.039,0.007)*bell(x*9.31)*cap*grain;
        color += vec3f(2.811,1.673,0.311)*smoothstep(0.711,1.117,radius/r)*grain;
    } else {
        var tip: f32 = smoothstep(0.29,0.47,u);
        var tuft: f32 = sqrt(sat(1.0-sq((u-0.673)*3.061)));
        var tier: f32 = u*(22.31+7.1*seed)+seed*7.39+0.31*side;
        var hull: f32 = smoothstep(0.09,0.56,fract(tier-0.43*abs(x)));
        r = (0.0039-0.0029*u)+tuft*width*(0.227+0.329*hull);
        var silk: f32 = abs(fract(tier-5.973*abs(x)-1.317*sq(x)+0.891*seed+0.071*grain)-0.5);
        var edge: f32 = (silk-0.051)*width*0.371;
        var awn: f32 = max(edge,(abs(x)-(1.519+0.231*grain)*tuft)*width);
        r = max(r,radius-awn);
        var lit: f32 = 0.071+0.69*sq(grain)+0.461*sunward+0.331*hull;
        color = mix(vec3f(0.113,0.079,0.011),vec3f(0.573,0.197,0.014),tip)*lit;
        color += vec3f(3.31,1.79,0.591)*tip*(0.037+0.43*sq(sunward))*lit*sq(hull);
        color += vec3f(3.171,1.731,0.571)*sq(grain)*smoothstep(0.491,0.871,abs(x));
    }
    var cover: f32 = (1.0-smoothstep(r-footprint,r+footprint+hair,radius))*smoothstep(mix(0.14,0.014,motion),mix(0.371,0.08,motion),dist);
    cover *= 1.0-smoothstep(7.4,9.041,abs(top.z));
    return vec4f(mix(old.rgb,color,cover),mix(old.a,dist,step(0.5,cover)));
}
fn stalk(eye: vec3f, ray: vec3f, a: vec3f, b: vec3f, behind: vec4f, baseWidth: f32, headZ: f32, neck: f32, motion: f32) -> vec4f {
    var seg: vec3f = b-a;
    var perp: vec3f = seg-ray*dot(seg,ray);
    var p: vec3f = a-eye;
    var u: f32 = sat(-dot(perp,p)/max(0.000001,dot(perp,perp)));
    var pos: vec3f = p+seg*u;
    var dist: f32 = dot(pos,ray);
    var separation: vec3f = ray*dist-pos;
    var r: f32 = length(separation);
    var taper: f32 = smoothstep(0.147,1.0,u);
    var width: f32 = mix(baseWidth,neck,taper);
    var pixel: f32 = max(0.0001,dist/uniforms.resolution.y);
    if (rigChanged()) { pixel = clamp(dist*rigFov()/uniforms.resolution.y,0.0001,0.032); }
    if (r > width+pixel+0.002 || dist >= behind.a || dist < mix(0.12,0.01,motion)) { return behind; }
    var fuzz: f32 = hashCell(vec2i(floor(vec2f(411.0*u,159.0*separation.y))));
    var light: f32 = dot(separation,sun())/width;
    var hue: vec3f = mix(vec3f(0.011,0.024,0.001),vec3f(0.53,0.46,0.046),sq(sat(0.61+light)));
    var silk: f32 = 1.0-smoothstep(0.0053,0.0061,neck);
    var cover: f32 = 1.0-smoothstep(width-pixel,width+pixel+0.002*fuzz*(1.0-taper*silk),r);
    hue *= 0.43+0.71*fuzz;
    hue += vec3f(0.91,0.527,0.113)*smoothstep(0.67,1.0,r/width)*sq(fuzz);
    var straw: vec3f = vec3f(0.113,0.079,0.011)*(0.517+0.59*fuzz+0.19*clamp(light,-1.0,1.0));
    hue = mix(hue,straw,silk*smoothstep(0.413,0.971,u));
    hue *= mix(1.0,0.41+0.59*smoothstep(0.161,0.911,u),silk);
    cover *= smoothstep(mix(0.12,0.01,motion),mix(0.33,0.061,motion),dist)*(1.0-smoothstep(7.4,9.41,abs(headZ)));
    return vec4f(mix(behind.rgb,hue,cover),mix(behind.a,dist,step(0.5,cover)));
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(valleyTex,0)));
    var scene: vec4f = textureLoad(valleyTex,pixel,0);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var slope: vec2f = ray.xy/max(ray.z,0.05);
    var cell: vec2f = floor(slope*vec2f(32.0,48.0)+vec2f(64.0,48.0));
    var face: i32 = 0;
    var passes: i32 = 2;
    var motion: f32 = 0.0;
    var spatial: f32 = 0.0;
    var across: vec3f = vec3f(1.0,0.0,0.0);
    var up: vec3f = vec3f(0.0,1.0,0.0);
    var reach: f32 = 1.571;
    if (rigChanged()) {
        motion = juneView();
        passes = 8;
        var facing: vec3f = ray;
        var mag: vec3f = abs(ray);
        if (mag.x>mag.z && mag.x>=mag.y) {
            face = 2;
            facing = ray.zyx;
        } else if (mag.y>mag.z) {
            face = 4;
            facing = ray.xzy;
        }
        if (facing.z<0.0) { face++; }
        var size: vec2f = vec2f(32.0,16.0);
        var tile: vec2f = floor((0.5*facing.xy/abs(facing.z)+vec2f(0.5))*size);
        cell = clamp(tile,vec2f(0.0),size-vec2f(1.0));
        // The plane perpendicular to the sight line carries the entire
        // projected awn, even when the eye is level with its bend.
        var horiz: f32 = length(ray.xz);
        if (horiz>0.000001) { across = vec3f(ray.z,0.0,-ray.x)/horiz; }
        up = cross(ray,across);
        spatial = max(motion,1.0-smoothstep(0.5,0.66,ray.z));
        reach = 1.75;
    }
    var crop: vec4f = scene;
    var verge: vec4f = scene;
    var t: f32 = wave();
    for (var group: i32 = 0; group<passes; group++) {
        var layer: i32 = group%2;
        var bed: i32 = group/2;
        if (group==4) { verge = crop; }
        var words: vec4f = vec4f(1048575.0);
        if (rigChanged()) {
            var panel: i32 = 6*bed+face;
            var origin: vec2i = vec2i(32*(panel%4),16*(panel/4)+96*layer);
            words = textureLoad(binsTex,vec2i(cell)+origin,0);
        } else if (ray.z>0.0 && cell.x>=0.0 && cell.y>=0.0 && cell.x<128.0 && cell.y<96.0) {
            words = textureLoad(binsTex,vec2i(cell)+vec2i(0,96*(layer)),0);
        }
        for (var lane: i32 = 0; lane<4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j<20; j++) {
                if (bits==0u) { break; }
                var i: i32 = 80*layer+20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var head: vec4f = textureLoad(plantsTex,vec2i(0,i),0);
                var top: vec3f = head.xyz-eye;
                if (!rigChanged() && (top.z*flank(ray.z)+1.57*head.w<0.0 || top.z*flank(ray.z)-1.57*head.w>crop.a*abs(ray.z)+0.191)) { continue; }
                var mid: vec4f = textureLoad(plantsTex,vec2i(2,i),0);
                var foot: vec4f = textureLoad(plantsTex,vec2i(3,i),0);
                var joint: vec3f = mid.xyz;
                var root: vec3f = foot.xyz;
                var pose: vec4f = textureLoad(plantsTex,vec2i(1,i),0);
                if (rigChanged()) {
                    var shift: vec4f = plantShift(foot,mid,head,eye.z,i,bed);
                    head = vec4f(head.xyz+shift.xyz,shift.w);
                    joint += shift.xyz;
                    root += shift.xyz;
                    top = head.xyz-eye;
                    if (bed>=2) { pose.w = fract(pose.w+0.437); }
                }
                var neck: f32 = 0.0073;
                if (i>=60) { neck = 0.0049; }
                if (i>=80) { neck = 0.0039; }
                crop = stalk(eye,ray,root,joint,crop,0.0073,top.z,neck,motion);
                if (i<60) {
                    crop = stalk(eye,ray,joint,head.xyz,crop,0.0061,top.z,0.0061,motion);
                    var offset: vec3f = top-ray*dot(top,ray);
                    if (dot(offset,offset)<sq(reach*head.w)) {
                        var blossom: vec4f = poppy(eye,ray,head,pose,crop,t);
                        if (blossom.a<crop.a) {
                            var fade: f32 = smoothstep(mix(0.091,0.012,motion),mix(0.29,0.081,motion),blossom.a)*(1.0-smoothstep(7.13,9.03,abs(top.z)));
                            crop = vec4f(mix(crop.rgb,blossom.rgb,fade),mix(crop.a,blossom.a,step(0.5,fade)));
                        }
                    }
                } else {
                    crop = tassel(slope,ray,joint-eye,top,crop,head.w,pose.x,pose.w,i,across,up,spatial,motion);
                }
            }
        }
    }
    if (rigChanged() && motion<1.0) {
        crop = vec4f(mix(verge.rgb,crop.rgb,motion),mix(verge.a,crop.a,step(0.5,motion)));
    }
    return crop;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
