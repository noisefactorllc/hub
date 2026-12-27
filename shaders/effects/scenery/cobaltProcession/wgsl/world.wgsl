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
    ascend: f32,
    bankAngle: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var solarTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;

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




// The procession ascends on a rising curve. Keep the distant bends
// in the same frame as the nearest steps and the wind-carved valley.
fn procession(z: f32, t: f32) -> f32 {
    var a: f32 = 0.197*z+0.471*sin(t)+0.131*cos(2.0*t);
    return 0.061*z-(2.17+0.041*z)*sin(a)+0.37*sin(t*2.0+0.051*z);
}


@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;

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
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var z: f32 = 0.78*(uniforms.approach-0.5);
    return vec3f(0.53*procession(z,t)+0.197+0.82*(uniforms.travel-0.5),0.961+0.539*uniforms.altitude+0.023*sin(t*16.0),z);
}
fn camera() -> vec3f {
    var origin: vec3f = authoredEye();
    if (!rigChanged()) { return origin; }
    var pos: vec3f = rigOrigin(origin,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Follow the moving treads over the central valley. Outside the path
    // the track rises with the slip faces and clears the standing stones.
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var s: f32 = clamp(pos.z/0.81,-5.0,122.0);
    var riser: f32 = s*(0.171+0.031*uniforms.ascend)+0.00311*sq(max(0.0,s-11.0));
    // Measure width across the path, including the bends where a tread
    // spans more of the x axis at a fixed depth.
    var slope: f32 = (procession(pos.z+0.405,t)-procession(pos.z-0.405,t))/0.81;
    var offset: f32 = abs(pos.x-procession(pos.z,t))/sqrt(1.0+slope*slope);
    var aisle: f32 = 1.0-smoothstep(1.9,3.71,offset);
    var flank: f32 = smoothstep(0.73,3.73,abs(pos.x-procession(pos.z,0.0)));
    var sand: f32 = -0.64+0.046*clamp(pos.z,-29.0,37.0);
    var swell: f32 = 3.61+1.69*smoothstep(5.11,12.0,pos.z)+0.39*smoothstep(3.0,5.0,pos.z);
    var crest: f32 = sand+flank*swell+0.461;
    // The banked outer edge and its finials rise above the tread center.
    var advance: f32 = clamp(pos.z,0.0,98.0);
    var guard: f32 = 0.871+0.005*advance+(0.20+0.0115*advance)*smoothstep(0.42,1.50,offset);
    var tread: f32 = mix(crest,max(crest,riser+guard),aisle);
    // The entrance spires in the pose pass stand proud of the dune envelope.
    var gate: vec2f = vec2f(-5.019,5.727);
    if (pos.x>0.0) { gate = vec2f(4.61,5.493); }
    var approachGate: f32 = 1.0-smoothstep(0.47,2.8,length(pos.xz-gate));
    tread = mix(tread,max(tread,6.58),approachGate);
    var change: f32 = length(pos-origin);
    var rise: f32 = max(0.0,tread-pos.y);
    var headroom: f32 = rise*rise/(0.241+rise);
    pos.y += headroom*smoothstep(0.0,1.37,change);
    return pos;
}
fn viewRay(uv: vec2f, eye: vec3f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.29);
    if (rigChanged()) { film *= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.064*uniforms.bankAngle*sin(phase+0.37));
    var yz: vec2f = turn(vec2f(film.y,0.947),-(0.214+0.033*sin(phase*2.0)));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.021+0.019*cos(phase+0.71));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    // Compensate for lifting the eye over obstructions when circling
    // the procession. Keep the hand-held pitch on top of that correction.
    var startEye: vec3f = authoredEye();
    var requested: vec3f = rigOrigin(startEye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    var lift: f32 = eye.y-requested.y;
    var ahead: vec3f = vec3f(-viewMatrix[0].z,-viewMatrix[1].z,viewMatrix[2].z);
    var toward: vec2f = startEye.xz+vec2f(0.0,6.0)-eye.xz;
    var lateral: f32 = smoothstep(0.25,2.7,length(requested.xz-startEye.xz));
    var aim: f32 = sat(dot(toward,ahead.xz)/max(0.41,length(toward)));
    var pitch: f32 = atan(lift/max(5.81,length(toward)))*aim*lateral;
    var sweep: vec2f = turn(vec2f(yz.x,xz.y),pitch);
    return rigDirection(normalize(vec3f(xz.x,sweep.x,sweep.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
// Clip the local ray against the slab and the inclined faces of its
// finial. The signed face pair includes the small horizontal end caps.
fn treadInterval(o: vec3f, d: vec3f, extent: vec3f) -> vec4f {
    var direction: vec3f = 2.0*step(vec3f(0.0),d)-vec3f(1.0);
    var inv: vec3f = direction/max(abs(d),vec3f(1e-9));
    var a: vec3f = (-direction*extent-o)*inv;
    var b: vec3f = (direction*extent-o)*inv;
    if (!rigChanged()) {
        var invLocal: vec3f = vec3f(1.0)/(d+vec3f(1e-8));
        var m: vec3f = -o*invLocal;
        var r: vec3f = abs(invLocal)*extent;
        a = m-r;
        b = m+r;
    }
    var nearT: f32 = max(a.x,max(a.y,a.z));
    var farT: f32 = min(b.x,min(b.y,b.z));
    var front: f32 = -direction.x;
    var rear: f32 = direction.x;
    if (a.y>a.x) { front = -2.0*direction.y; }
    if (a.z>max(a.x,a.y)) { front = -3.0*direction.z; }
    if (b.y<b.x) { rear = 2.0*direction.y; }
    if (b.z<min(b.x,b.y)) { rear = 3.0*direction.z; }
    if (extent.x<0.51 && nearT<farT) {
        for (var side: i32 = 0; side<4; side++) {
            var signX: f32 = 1.0-2.0*f32(side%2);
            var face: f32 = 4.0*signX;
            var n: vec3f = vec3f(signX,0.499*extent.x/extent.y,0.0);
            if (side>1) {
                face = 5.0*signX;
                n = vec3f(0.0,0.499*extent.x/extent.y,signX);
            }
            var den: f32 = dot(d,n);
            var gap: f32 = extent.x*0.5-dot(o,n);
            if (rigChanged() && abs(den)<1e-9) {
                if (gap<0.0) { return vec4f(1.0,-1.0,0.0,0.0); }
                continue;
            }
            var divisor: f32 = den;
            if (!rigChanged()) { divisor += 1e-8; }
            var cut: f32 = gap/divisor;
            if (den<0.0 && cut>nearT) { nearT = cut; front = face; }
            if (den>=0.0 && cut<farT) { farT = cut; rear = face; }
        }
    }
    return vec4f(nearT,farT,front,rear);
}

fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = vec3f(1.0)/(ray+vec3f(1e-8));
    if (rigChanged()) { inv = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(1e-9)); }
    // An eye inside overlapping slabs sees the outside of their union.
    // Only that case needs to probe the next shared interface.
    var shell: vec3f = vec3f(0.0,-1.0,0.0);
    for (var passIndex: i32 = 0; passIndex<37; passIndex++) {
        var prior: f32 = shell.x;
        var probe: vec3f = eye+ray*prior;
        for (var g: i32 = 0; g < 37; g++) {
            var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
            var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
            var t0g: vec3f = (lo.xyz-probe)*inv;
            var t1g: vec3f = (hi.xyz-probe)*inv;
            var entry: vec3f = min(t0g,t1g);
            var exitT: vec3f = max(t0g,t1g);
            var start: f32 = max(0.0,max(entry.x,max(entry.y,entry.z)));
            if (start>=best.x || start>min(exitT.x,min(exitT.y,exitT.z))) { continue; }
            if (passIndex>0 && start>0.0) { continue; }
            // Keep the subtraction at the scale of a tread, even on
            // long sight lines across the winding flight.
            var advance: f32 = 0.0;
            if (rigChanged()) { advance = start; }
            var localEye: vec3f = probe+ray*advance;
            for (var i: i32 = i32(lo.w); i < i32(hi.w); i++) {
                var rel: vec3f = localEye-textureLoad(poseTex,vec2i(0,i),0).xyz;
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                var span: vec4f = treadInterval(o,d,vec3f(u.w,v.w,w.w));
                if (span.x>=span.y || span.y+advance<=0.0) { continue; }
                if (rigChanged() && start==0.0 && span.x<=0.000003) {
                    if (prior+span.y>shell.x) { shell = vec3f(prior+span.y,f32(i),span.w); }
                } else if (passIndex==0 && advance+span.x>0.0 && advance+span.x<best.x) {
                    best = vec3f(advance+span.x,f32(i),span.z);
                    if (!rigChanged()) { best.z = span.y-span.x; }
                }
            }
        }
        if (shell.y<0.0) { return best; }
        if (shell.x>=limit) { return vec3f(limit,-1.0,0.0); }
        if (shell.x<=prior+0.000003) { break; }
    }
    return shell;
}

fn sun() -> vec3f { return normalize(vec3f(0.347,0.437,1.0)); }

fn transmission(p: vec3f) -> f32 {
    var xy: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.077+vec2f(255.5,127.5);
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    var base: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var z: vec4f = vec4f(textureLoad(solarTex,base,0).x,textureLoad(solarTex,base+vec2i(1,0),0).x,
                  textureLoad(solarTex,base+vec2i(0,1),0).x,textureLoad(solarTex,base+vec2i(1,1),0).x);
    var amount: vec4f = smoothstep(vec4f(-0.15),vec4f(0.36),vec4f(p.z)-z+vec4f(0.29));
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    var border: f32 = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}



fn nearFloor(p: vec2f) -> vec2f {
    var pixel: vec2f = clamp(p/0.084+vec2f(319.5,85.5),vec2f(0.0),vec2f(638.999,510.999));
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).rb,textureLoad(landTex,i+vec2i(1,0),0).rb,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).rb,textureLoad(landTex,i+vec2i(1,1),0).rb,f.x),f.y);
}

fn valleyFloor(p: vec2f) -> vec2f {
    var pixel: vec2f = clamp((p-vec2f(0.0,14.28))/0.513+vec2f(319.5,255.5),vec2f(0.0),vec2f(638.999,510.999));
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).ga,textureLoad(landTex,i+vec2i(1,0),0).ga,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).ga,textureLoad(landTex,i+vec2i(1,1),0).ga,f.x),f.y);
}

fn scopeChange() -> f32 {
    var viewShift: f32 = length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    var turnAngle: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    return smoothstep(0.0,0.11,max(viewShift,max(turnAngle,abs(rigFov()-1.0))));
}

// The second component drops the small wind ripples before they become
// narrower than a sample. Intersect the full field for contact with stone.
fn landProfile(p: vec2f) -> vec2f {
    var edge: vec2f = abs(p-vec2f(0.0,14.28));
    var border: f32 = min(26.74-edge.x,21.37-edge.y);
    if (border>=3.37 || !rigChanged()) { return nearFloor(p); }
    var farValue: vec2f = valleyFloor(p);
    var weight: f32 = scopeChange();
    if (border<=0.0 && weight>=1.0) { return farValue; }
    return mix(nearFloor(p),farValue,weight*(1.0-smoothstep(0.0,3.37,border)));
}

fn floorAt(p: vec2f) -> f32 {
    return landProfile(p).x;
}

fn relief(p: vec2f, amount: f32) -> f32 {
    var pair: vec2f = landProfile(p);
    return mix(pair.x,pair.y,amount);
}

fn terrain(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    // Intersect the entire elevation band before marching. A descending
    // ray from above the ridge must enter the band before testing samples.
    var movement: f32 = scopeChange();
    var nearD: f32 = mix(0.35,0.019,movement);
    var spread: f32 = 0.00061*movement;
    var farD: f32 = min(limit,mix(38.0,119.0,movement));
    if (ray.y< -0.00001) {
        nearD = max(nearD,(8.11-eye.y)/ray.y);
        farD = min(farD,(-3.13-eye.y)/ray.y);
    } else if (ray.y>0.00001) {
        farD = min(farD,(8.11-eye.y)/ray.y);
    } else if (eye.y>8.11) { return 180.0; }
    if (nearD>=farD) { return 180.0; }
    var d: f32 = nearD;
    var last: f32 = 0.0;
    for (var i: i32 = 0; i<512; i++) {
        var p: vec3f = eye+ray*d;
        var height: f32 = p.y-floorAt(p.xz);
        if (height<0.00119) {
            for (var j: i32 = 0; j<7; j++) {
                var m: f32 = (last+d)*0.5;
                var point: vec3f = eye+ray*m;
                if (point.y>floorAt(point.xz)) { last = m; } else { d = m; }
            }
            return d;
        }
        if (d>=farD) { break; }
        last = d;
        var stride: f32 = max(0.004+spread*d,height/(2.55+max(0.0,-ray.y)));
        d = min(d+stride,farD);
    }
    return 180.0;
}

fn impacts(q: vec2f, seed: f32) -> vec3f {
    var grid: vec2f = floor(q);
    var f: vec2f = fract(q)-vec2f(0.5);
    var jitter: vec2f = vec2f(hashCell(vec2i(grid+vec2f(seed,0.0))),hashCell(vec2i(grid+vec2f(0.0,seed))));
    var r: vec2f = f-0.227*(jitter-vec2f(0.5));
    var radius: f32 = 0.067+0.211*sq(jitter.x);
    var d: f32 = length(r)/radius;
    var edge: f32 = exp(-sq((d-1.0)*7.3));
    var bowl: f32 = 1.0-smoothstep(0.39,1.02,d);
    var slope: f32 = (0.071+bowl-edge*0.71)*dot(r,vec2f(0.413,0.891))/radius;
    var fade: f32 = 1.0-smoothstep(1.07,1.37,d);
    return vec3f(edge,bowl,slope)*fade;
}
fn kintsugiVoronoi(p: vec2f) -> vec2f {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var d1: f32 = 8.0;
    var d2: f32 = 8.0;
    var cid: f32 = 0.0;
    for (var y: i32 = -1; y <= 1; y++) {
        for (var x: i32 = -1; x <= 1; x++) {
            var g: vec2f = vec2f(f32(x), f32(y));
            var o: vec2f = vec2f(hashCell(vec2i(i + g + vec2f(3.1, 7.7))), hashCell(vec2i(i + g + vec2f(19.3, 11.9))));
            var r: vec2f = g + vec2f(0.16) + 0.68 * o - f;
            var d: f32 = dot(r, r);
            if (d < d1) {
                d2 = d1;
                d1 = d;
                cid = hashCell(vec2i(i + g + vec2f(41.0, 13.0)));
            } else if (d < d2) {
                d2 = d;
            }
        }
    }
    return vec2f(sqrt(d2) - sqrt(d1), cid);
}

// The forward sky meets a stereographic dome before the projection
// reaches grazing incidence. Its pole is regular even directly overhead.
fn skyWeight(ray: vec3f) -> f32 {
    // Bound the animated film corners after the bank, pitch and yaw.
    // A fixed direction keeps its projection as the camera pans.
    var film: vec2f = 0.5*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.29);
    var edge: f32 = min(0.55,(0.917-0.056*film.x-0.248*film.y)/length(vec3f(film,0.947)));
    return 1.0-smoothstep(min(0.29,edge-max(0.14,0.38*edge)),edge,ray.z);
}

fn skyDome(ray: vec3f) -> vec2f {
    return vec2f(ray.x,-ray.z)*(1.46/(1.0+abs(ray.y)));
}

fn skyCloud(slope: vec2f, t: f32) -> vec2f {
    var q: vec2f = vec2f(slope.x, 1.8 * slope.y) * 2.4 + vec2f(0.26 * cos(t), 0.19 * sin(t));
    var vapor: f32 = fbm(q + vec2f(fbm(q * 1.36) * 1.25));
    var edge: f32 = fbm(q * vec2f(2.6, 8.3) + vec2f(vapor * 1.54));
    return vec2f(vapor,edge);
}

// Integrate the starlight over the projected pixel. Include the neighboring
// cells so a bright point crosses a cell edge without clipping its halo.
fn domeStars(ray: vec3f, t: f32) -> vec3f {
    var coord: vec2f = 382.0*skyDome(ray);
    var grid: vec2f = floor(coord);
    var focal: f32 = 0.947*min(uniforms.resolution.y,uniforms.resolution.x*1.29);
    var pixel: f32 = 382.0*1.46*rigFov()/(focal*(1.0+abs(ray.y)));
    var spread: f32 = 1.0+2.666667*min(2.25,sq(pixel));
    var light: f32 = 0.0;
    for (var j: i32 = -1; j<=1; j++) {
        for (var i: i32 = -1; i<=1; i++) {
            var cell: vec2f = grid+vec2f(f32(i),f32(j));
            var seed: f32 = hashCell(vec2i(cell));
            if (seed<=0.984) { continue; }
            var site: vec2f = coord-cell-vec2f(0.5);
            var r2: f32 = dot(site,site);
            var star: f32 = smoothstep(0.984,1.0,seed)*exp(-16.0*r2/spread)/spread;
            star *= 1.0-smoothstep(1.69,2.25,r2);
            light += star*(0.68+0.32*cos(t*3.0+seed*93.0));
        }
    }
    return vec3f(0.58,0.78,1.08)*light;
}

fn ridgeWave(phase: vec3f, base: f32, u: f32) -> vec2f {
    var ridge: f32 = base+0.029-0.051*abs(sin(phase.x+0.31*sin(phase.y+u)))+0.019*sin(phase.z+0.371*u);
    var light: f32 = smoothstep(-0.73,0.96,cos(phase.x)+0.931*cos(phase.y+0.371*u));
    return vec2f(ridge,light);
}

fn horizon(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var slope: vec2f = ray.xy / max(0.15, ray.z);
    var h: f32 = max(0.0, ray.y);
    var radius: f32 = length(ray - sun());
    var dome: f32 = skyWeight(ray);
    var layers: vec2f = vec2f(0.0);
    var stars: vec3f = vec3f(0.0);
    if (dome<1.0) {
        layers = skyCloud(slope,t);
        var index: vec2f = vec2f(floor(382.0 * slope.x), floor(382.0 * slope.y));
        var seed: f32 = hashCell(vec2i(index));
        var site: vec2f = fract(382.0 * slope) - vec2f(0.5);
        var star: f32 = smoothstep(0.984, 1.0, seed) * exp(-16.0 * dot(site, site));
        stars = vec3f(0.58, 0.78, 1.08) * star * (0.68 + 0.32 * cos(t * 3.0 + seed * 93.0));
    }
    if (dome>0.0) {
        layers = mix(layers,skyCloud(skyDome(ray),t),dome);
        stars = mix(stars,domeStars(ray,t),dome);
    }
    var edge: f32 = layers.y;
    var cloud: f32 = smoothstep(0.44, 0.80, layers.x * 0.72 + edge * 0.34);

    var color: vec3f = mix(vec3f(0.002, 0.005, 0.021), vec3f(0.047, 0.111, 0.271), exp(-4.6 * h));
    color = mix(color, color * 0.38 + vec3f(0.039, 0.117, 0.429) * (0.23 + 0.56 * edge) * exp(-4.0 * radius), cloud * 0.78);
    color += stars;

    var moon: vec3f = normalize(vec3f(0.397,0.509,1.0));
    var east: vec3f = normalize(vec3f(moon.z,0.0,-moon.x));
    var north: vec3f = cross(moon,east);
    var orbit: vec2f = vec2f(dot(ray,east),dot(ray,north))/0.161;
    var edgeD: f32 = length(orbit);
    if (dot(ray,moon)>0.0 && edgeD < 1.35) {
        var heightD: f32 = sqrt(max(0.0, 1.0 - min(1.0, dot(orbit, orbit))));
        var moonN: vec3f = vec3f(orbit, heightD);
        var mariaNoise: f32 = fbm(orbit * 3.6 + vec2f(0.22 * heightD));
        var craters: f32 = fbm(orbit * 11.5 - vec2f(mariaNoise * 1.4));
        var coords: vec2f = orbit*1.031+vec2f(0.11,-0.177)*heightD;
        var scars: vec3f = impacts(coords*6.3,3.0)+0.54*impacts(coords*17.0,19.0)+0.37*impacts(coords*51.0,37.0);
        var dust: f32 = noise2(coords*151.0);
        var upland: f32 = fbm(coords*34.91+vec2f(0.73*craters));
        var mare: f32 = smoothstep(0.441,0.589,0.53*mariaNoise+0.311*craters+0.173*upland);
        var lamp: vec3f = normalize(vec3f(0.317,0.83,0.419));
        var incidence: f32 = smoothstep(-0.37,0.891,dot(moonN,lamp)+(dust-0.5)*0.11+0.217*scars.z);
        var crust: f32 = dot(scars,vec3f(0.33,-0.117,0.31))+0.13*dust+0.83*upland;
        var ejecta: f32 = max(0.0,sin(coords.x*31.0+upland*37.0))*smoothstep(0.571,0.721,craters);
        var low: vec3f = vec3f(0.491,0.089,0.041);
        var high: vec3f = vec3f(1.77,0.63,0.193);
        var moonCol: vec3f = mix(low,high,mare);
        moonCol *= max(0.017,0.339+crust+0.517*ejecta)*((0.133+1.511*incidence)*(0.41+0.63*smoothstep(-0.39,0.211,dot(lamp,moonN))));
        moonCol += vec3f(2.31,1.111,0.411)*exp(-55.0*abs(edgeD-0.983))*incidence;
        var moonMask: f32 = (1.0 - smoothstep(0.986, 1.002, edgeD)) * (1.0 - 0.10 * cloud);
        color = mix(color, moonCol, moonMask);
        color += vec3f(1.55, 0.58, 0.18) * 0.16 * exp(-7.5 * abs(edgeD - 1.0));
    }

    // At elevation each crest falls by its own perspective angle.
    // The tangent of the arc carries the sideways parallax of the ridge.
    var travelDelta: vec3f = eye-authoredEye();
    var elevation: f32 = travelDelta.y;
    if (ray.y>0.31+max(0.0,-elevation)/53.0) { return color; }
    var vista: f32 = max(dome,smoothstep(0.0,8.0,length(travelDelta)));
    var haze: f32 = smoothstep(0.0,18.0,elevation);
    var angle: f32 = 0.0;
    var lateral: f32 = eye.x;
    var height: f32 = slope.y;
    var bearing: vec2f = vec2f(0.0,1.0);
    if (vista>0.0) {
        var horizontal: f32 = length(ray.xz);
        if (horizontal>0.00001) {
            bearing = ray.xz/horizontal;
            angle = atan2(bearing.x,bearing.y);
            lateral = dot(eye.xz,vec2f(bearing.y,-bearing.x));
        }
        height = ray.y/mix(max(0.15,ray.z),max(0.00001,horizontal),vista);
    }
    var harmonic: vec3f = vec3f(1.0,1.831,1.113);
    for (var j: i32 = 0;j<4;j++) {
        var u: f32 = f32(j);
        var base: f32 = 0.189-0.039*u;
        var range: f32 = 92.0-13.0*u;
        var x: f32 = (eye.x+slope.x*range)*0.137+u*3.47;
        var wave: vec2f = ridgeWave(x*harmonic,base,u);
        var crest: vec2f = eye.xz+range*bearing;
        if (vista>0.0) {
            // Wind carves the silhouette in world space. Integer
            // harmonics keep the meridian closed behind the stairs.
            var wind: f32 = noise2(crest*0.123)-0.5;
            var spur: f32 = noise2(crest*0.371+vec2f(0.49,-0.71)*wind)-0.5;
            var tooth: f32 = noise2(crest*0.913+vec2f(spur))-0.5;
            var cycles: vec3f = floor(0.137*range*harmonic+vec3f(0.5));
            var phase: vec3f = angle*cycles+(0.137*lateral+3.47*u)*harmonic;
            phase += vec3f(1.81,-1.37,3.171)*wind+vec3f(0.63,1.37,0.31)*spur;
            var bank: vec2f = ridgeWave(phase,base,u);
            bank.x += 0.054*wind+0.029*spur+0.011*tooth;
            wave = mix(wave,bank,vista);
        }
        var ridge: f32 = wave.x-elevation/range;
        if (height>=ridge+0.0011) { continue; }
        var sand: vec3f = mix(vec3f(0.002,0.004,0.039),vec3f(0.047,0.093,0.417),wave.y);
        if (vista>0.0) {
            // Light rakes the lip then fades into the lee of each dune.
            // Air between the ridges softens the distant faces from above.
            var drop: f32 = min(14.0,max(0.0,ridge-height)*range);
            var slip: vec2f = crest+vec2f(0.61,-1.27)*drop;
            var grit: f32 = noise2(slip*0.59)+0.41*noise2(slip*1.27);
            var shade: f32 = exp(-drop*(0.31+0.17*grit))*(1.0-smoothstep(8.0,14.0,drop));
            var lee: vec3f = vec3f(0.009,0.018,0.097);
            var face: vec3f = mix(lee,sand*(0.73+0.37*grit),shade);
            face = mix(face,vec3f(0.049,0.074,0.161),haze*(0.61-0.107*u));
            sand = mix(sand,face,vista);
        }
        sand += vec3f(0.023,0.051,0.191)*exp(-abs(height-ridge)*191.0)*(1.0-0.61*haze);
        color = mix(color,sand,smoothstep(-0.0011,0.0011,ridge-height));
    }
    return color;
}
// Dune surface, footprint-filtered wind strata, and rear valley details.
// Preserves the authored view when the program camera is at rest.
fn duneMove() -> f32 {
    if (!rigChanged()) { return 0.0; }
    let travelDist = length(camera() - authoredEye());
    let turnAng = length(viewMatrix[2].xyz - vec3f(0.0, 0.0, 1.0));
    return smoothstep(0.0, 0.42, max(travelDist, max(turnAng, abs(rigFov() - 1.0))));
}

fn duneFootprint(dist: f32, ray: vec3f, baseN: vec3f) -> f32 {
    let focal = 0.947 * min(uniforms.resolution.y, uniforms.resolution.x * 1.29);
    let pixelWorld = dist * rigFov() / max(1.0, focal);
    let ndv = max(0.16, abs(dot(baseN, -ray)));
    return pixelWorld / ndv;
}

fn duneRearPaving(xz: vec2f, baseN: vec3f, ray: vec3f, foot: f32, sunlit: f32, ambient: f32, macroB: f32, drift: f32, sandCol: vec3f) -> vec3f {
    let zFade = smoothstep(-28.0, -19.0, xz.y) * (1.0 - smoothstep(-2.4, -0.4, xz.y));
    if (zFade <= 0.001) { return sandCol; }

    let axisX = procession(clamp(xz.y, -24.0, 0.0), 0.0);
    let pathDist = abs(xz.x - axisX);
    let trailMask = 1.0 - smoothstep(1.35, 3.15, pathDist);

    let courtCenter = vec2f(procession(-7.4, 0.0), -7.4);
    let relCourt = xz - courtCenter;
    let courtR = length(relCourt);
    let courtMask = 1.0 - smoothstep(4.6, 6.8, courtR);

    let flatMask = smoothstep(0.84, 0.965, baseN.y);
    let sandCover = smoothstep(0.30, 0.72, drift * 0.66 + macroB * 0.34 + 0.18 * smoothstep(2.0, 5.8, pathDist));
    let reveal = zFade * max(trailMask, courtMask) * flatMask * (1.0 - 0.82 * sandCover);
    if (reveal <= 0.002) { return sandCol; }

    let seamAA = max(0.012, foot * 0.95);
    let slabUV = vec2f((xz.x - axisX) * 0.62, xz.y * 0.54);
    let rowIdx = floor(slabUV.y);
    let tileCoord = vec2f(slabUV.x + 0.5 * (rowIdx - 2.0 * floor(rowIdx * 0.5)), slabUV.y);
    let tileFrac = abs(fract(tileCoord) - vec2f(0.5));
    let jointGap = max(tileFrac.x, tileFrac.y);
    let vorAA = exp(-sq(foot * 5.2));
    let jointLine = smoothstep(0.455 - seamAA * 0.5, 0.495 + seamAA * 0.5, jointGap) * vorAA;
    let slabSeed = hashCell(vec2i(floor(tileCoord) + vec2f(17.0, 43.0)));

    let ringA = exp(-sq((courtR - 3.35) / (0.11 + seamAA * 1.4))) * courtMask;
    let ringB = exp(-sq((courtR - 5.15) / (0.13 + seamAA * 1.4))) * courtMask;
    let spokeDist = min(abs(relCourt.x), abs(relCourt.y));
    let spokeLine = exp(-sq(spokeDist / (0.085 + seamAA * 1.2))) * smoothstep(1.1, 2.2, courtR) * (1.0 - smoothstep(4.8, 5.5, courtR));
    let inlay = sat(ringA + ringB + 0.75 * spokeLine);

    let vor = kintsugiVoronoi(slabUV * 1.35 + vec2f(drift * 0.42, -macroB * 0.38));
    let goldVein = (1.0 - smoothstep(0.0, 0.032 + seamAA * 0.8, vor.x)) * vorAA;
    let goldMask = sat(inlay * 0.85 + goldVein * 0.62) * (1.0 - 0.55 * jointLine);

    let moonDir = sun();
    let moonDiff = sat(dot(baseN, moonDir)) * sunlit;
    let stoneSpec = pow(sat(dot(reflect(ray, baseN), moonDir)), 14.0) * sunlit * vorAA;
    var lapisSlab = mix(vec3f(0.005, 0.015, 0.072), vec3f(0.015, 0.052, 0.245), sat(0.28 + 0.48 * slabSeed + 0.24 * vor.y));
    lapisSlab *= (0.52 + 0.72 * moonDiff) * (0.68 + 0.32 * ambient);
    lapisSlab += vec3f(0.055, 0.11, 0.29) * stoneSpec * 0.42;
    lapisSlab *= 1.0 - 0.48 * jointLine;

    let goldInlay = vec3f(0.72, 0.34, 0.065) * (0.34 + 0.78 * moonDiff + 1.15 * stoneSpec);
    let stoneCol = mix(lapisSlab, goldInlay, goldMask);
    return mix(sandCol, stoneCol, reveal * 0.78);
}

fn ground(p: vec3f, ray: vec3f, t: f32, sunlit: f32) -> vec3f {
    let motion = duneMove();
    let dist = length(p - camera());
    let farStep = smoothstep(9.0, 30.0, dist);
    let dSpan = mix(0.081, clamp(0.081 + 0.0072 * dist, 0.081, 0.34), motion * farStep);
    var smoothing: f32 = motion*(0.61+0.39*smoothstep(3.0,12.0,dist));
    let d = vec2f(dSpan, 0.0);
    let baseN = normalize(vec3f(
        relief(p.xz - d,smoothing) - relief(p.xz + d,smoothing),
        2.0 * dSpan,
        relief(p.xz - d.yx,smoothing) - relief(p.xz + d.yx,smoothing)
    ));

    let foot = duneFootprint(dist, ray, baseN);
    let ripAA = exp(-sq(foot * 26.0));
    let fluteAA = exp(-sq(foot * 7.5));
    let grainAA = exp(-sq(foot * 6.0));
    let sparkAA = exp(-sq(foot * 15.0));

    let stairX = procession(clamp(p.z, -24.0, 42.0), 0.0);
    let sideZone = smoothstep(3.6, 10.2, abs(p.x - stairX));
    let rearZone = 1.0 - smoothstep(-3.2, 1.8, p.z);
    let farZone = smoothstep(14.0, 28.0, dist);
    let viewAside = 1.0 - smoothstep(0.18, 0.62, ray.z);
    let expanse = motion * sat(max(max(sideZone, rearZone), max(farZone, viewAside * 0.88)));

    // Multi-scale non-aligned domain-warped desert strata to break up periodic dune bands.
    let field = fbm(p.xz * 1.45);
    let macroA = fbm(turn(p.xz * 0.068, 0.57) + vec2f(3.17, -4.83));
    let macroB = fbm(turn(p.xz * 0.165, -0.79) + vec2f(macroA * 2.35, -macroA * 1.85));
    let drift = fbm(p.xz * 0.44 + vec2f(macroB * 1.65, -macroA * 1.35));

    // Authored foreground ripples damped smoothly by distance and projected footprint.
    let authFade = 1.0 - smoothstep(7.0, 17.0, p.z);
    let distFade = 1.0 - smoothstep(5.5, 16.5, dist);
    let ripEnv = mix(authFade, min(distFade, ripAA) * (1.0 - 0.72 * expanse), motion);
    let tempShift = 0.73 * sin(t) * mix(1.0, ripAA, motion);
    let ripPhase = p.x * 47.91 + p.z * 21.13 + tempShift + 1.491 * field + 9.31 * sin(p.x * 1.071 + p.z * 0.73);
    let ripWave = sin(ripPhase) * ripEnv;
    let ripSlope = cos(ripPhase) * ripEnv;

    // Cross-angled, contour-curved soft wind flutes in side and rear dunes.
    let windA = turn(p.xz, 0.42 + 1.35 * (macroA - 0.5));
    let windB = turn(p.xz, -0.78 + 1.15 * (macroB - 0.5));
    let flutePhaseA = windA.x * 11.4 + 3.6 * drift + 2.1 * baseN.x + 0.18 * sin(t) * fluteAA;
    let flutePhaseB = windB.x * 7.8 - 2.9 * macroB + 1.7 * baseN.z - 0.14 * cos(t) * fluteAA;
    let fluteBlend = smoothstep(0.28, 0.74, macroA * 0.58 + macroB * 0.42);
    let fluteWave = mix(sin(flutePhaseA), sin(flutePhaseB), fluteBlend) * fluteAA * expanse;
    let fluteSlope = mix(cos(flutePhaseA), cos(flutePhaseB), fluteBlend) * fluteAA * expanse;

    let fineRaw = fbm(p.xz * 14.2);
    let fine = mix(0.49, fineRaw, mix(1.0, grainAA, motion));

    let ripPerturb = vec3f(ripSlope * 0.22, 0.0, ripSlope * 0.11);
    let flutePerturb = vec3f(fluteSlope * 0.075, 0.0, fluteSlope * 0.055);
    let norm = normalize(baseN + ripPerturb + flutePerturb);

    let sandLight = normalize(vec3f(0.371, 0.29, 0.791));
    let moonDir = sun();
    let light = sat(dot(norm, sandLight)) * sunlit;
    let facing = sat(dot(baseN, sandLight) * 1.31);

    let strideScale = mix(1.0, 1.0 + 0.85 * farStep, motion);
    var horizonSlope: f32 = -1.0;
    for (var j: i32 = 0; j < 7; j++) {
        let i = f32(j);
        let stride = (0.173 + 0.101 * i * i) * strideScale;
        let dune = floorAt(p.xz + stride * sandLight.xz);
        horizonSlope = max(horizonSlope, (dune - p.y) / stride);
    }
    let ambient = 1.0 - smoothstep(0.21, 0.61, horizonSlope);
    let crest = pow(sat(1.0 - mix(dot(baseN, -ray), abs(dot(baseN, -ray)), motion)), 4.1);
    let glare = pow(max(0.0, dot(reflect(ray, norm), sun())), 18.0) * mix(1.0, fluteAA, motion);

    let deepDune = mix(vec3f(0.006, 0.018, 0.105), vec3f(0.003, 0.009, 0.046), expanse * (0.45 + 0.55 * (1.0 - macroA)));
    let royalDune = mix(vec3f(0.038, 0.125, 0.520), vec3f(0.025, 0.082, 0.335), expanse * (0.35 + 0.45 * (1.0 - macroB)));
    let soilField = mix(
        smoothstep(0.24, 0.78, field),
        smoothstep(0.20, 0.82, macroB * 0.52 + drift * 0.34 + field * 0.14),
        expanse
    );
    var soil = mix(deepDune, royalDune, sat(0.25 + 0.55 * soilField + 0.20 * ripWave + 0.07 * fluteWave));

    // Exposed wind-scoured lapis-slate bedrock shelves on steeper flank ridges.
    let steepness = 1.0 - baseN.y;
    let scour = expanse * smoothstep(0.56, 0.85, macroA * 0.48 + steepness * 1.25 + 0.16 * drift);
    if (scour > 0.01) {
        let rockUV = turn(p.xz * 0.38, 0.41) + vec2f(drift * 0.65, -macroB * 0.55);
        let rockVor = kintsugiVoronoi(rockUV);
        let rockVein = (1.0 - smoothstep(0.0, 0.022 + foot * 0.55, rockVor.x)) * fluteAA;
        var slateCol = mix(vec3f(0.005, 0.011, 0.040), vec3f(0.014, 0.028, 0.088), rockVor.y);
        slateCol += vec3f(0.032, 0.055, 0.125) * rockVein * (0.35 + 0.65 * sunlit);
        soil = mix(soil, slateCol, scour * 0.72);
    }

    var col = soil * (0.77 + 0.37 * fine * fine) * (0.39 + 1.37 * light) + vec3f(0.047, 0.131, 0.47) * glare * fine * sunlit;

    // Replace rigid parallel blue bands with domain-warped organic strata in side/rear/far dunes.
    let authoredBand = 0.59 + 0.311 * sin(0.571 * p.x - 0.29 * p.z + 1.49 * baseN.z);
    let organicBand = 0.28 + 0.46 * smoothstep(0.22, 0.82, macroB * 0.58 + drift * 0.42) * (0.55 + 0.45 * baseN.y);
    let band = mix(authoredBand, organicBand, expanse);
    let bandWave = mix(0.537 + 0.477 * ripWave, 0.48 + 0.16 * fluteWave, expanse);
    let bandGain = mix(1.0, 0.52, expanse);

    col *= mix(0.871 + 1.13 * facing, 0.68 + 1.05 * facing, expanse);
    col += vec3f(0.061, 0.091, 0.361) * band * bandWave * (0.417 + 0.831 * facing) * bandGain;
    col += (0.3 + 0.67 * facing) * vec3f(0.071, 0.147, 0.63) * crest * (0.37 + 0.311 * ripWave + 0.08 * fluteWave) * mix(1.0, 0.64, expanse);
    col *= mix(0.91 + 0.411 * ambient, 0.58 + 0.68 * ambient, expanse);
    col += vec3f(0.031, 0.057, 0.217) * (1.0 - ambient) * crest * mix(1.0, 0.72, expanse);

    // Warm crimson-amber blood-moon rim and subtle cool zenith fill in expanse valleys.
    let moonFace = pow(sat(dot(norm, moonDir)), 2.2) * ambient * sunlit;
    let moonRim = pow(sat(1.0 - abs(dot(baseN, -ray))), 3.2) * sat(dot(baseN, moonDir) + 0.22) * ambient;
    col += expanse * (vec3f(0.062, 0.024, 0.012) * moonFace + vec3f(0.118, 0.048, 0.022) * moonRim) * (0.65 + 0.35 * macroB);
    col += expanse * vec3f(0.008, 0.022, 0.068) * sat(baseN.y) * (0.35 + 0.65 * (1.0 - ambient));

    // Half-buried lapis-and-gold processional paving and sunken ritual court in the rear valley.
    if (motion>0.0) { col = mix(col,duneRearPaving(p.xz, baseN, ray, foot, sunlit, ambient, macroB, drift, col),motion); }

    // Luminous azure stardust river: exact in foreground, organically braided into dune hollows behind/aside.
    let dustAA = exp(-sq(foot * 8.0));
    let riverWarp = expanse * (2.6 * (macroA - 0.5) + 1.45 * (macroB - 0.5));
    let riverPath = p.x - (1.311 * sin(p.z * 0.337 + 1.13) + 2.53 + riverWarp);
    let riverFade = mix(1.0, smoothstep(-16.0, 4.0, p.z), expanse * 0.78);
    let riverBand = exp(-sq(riverPath / mix(0.61, 0.92, expanse))) * riverFade;

    let hollowPool = expanse * smoothstep(0.56, 0.86, 1.0 - macroA) * smoothstep(0.84, 0.98, baseN.y) * smoothstep(0.45, 0.85, drift);
    let basinGlow = hollowPool * (0.35 + 0.65 * rearZone);

    let dustNoiseRaw = noise2(p.xz * 18.5 + vec2f(0.35 * sin(t), -0.65 * cos(t)));
    let dustNoise = mix(0.5, dustNoiseRaw, mix(1.0, dustAA, motion));
    let sparkRaw = pow(sat(noise2(p.xz * 42.0 + vec2f(dustNoise * 3.1, 0.45 * sin(t)))), 8.0);
    let spark = sparkRaw * mix(1.0, sparkAA, motion);
    let coreDust = exp(-sq(riverPath / mix(0.291, 0.46, expanse))) * (0.35 + 0.65 * dustNoise);
    col += vec3f(0.089, 0.419, 2.97) * riverBand * (0.053 * coreDust + 0.019 * spark);
    col += vec3f(0.068, 0.31, 1.85) * basinGlow * (0.026 * (0.4 + 0.6 * dustNoise) + 0.012 * spark);

    // Soft ambient corridor shade beneath the elevated staircase in moved views.
    let stairSpan = smoothstep(-5.6, -2.2, p.z) * (1.0 - smoothstep(28.0, 44.0, p.z));
    let underStair = motion * 0.24 * exp(-sq((p.x - procession(clamp(p.z, -5.0, 38.0), t)) / 2.25)) * stairSpan;
    col *= 1.0 - underStair;

    // Obelisk contact shadow and warm golden ground bounce.
    var baseShade: f32 = 0.0;
    var bounce: f32 = 0.0;
    for (var j: i32 = 192; j < 222; j++) {
        let center = textureLoad(poseTex, vec2i(0, j), 0).xyz;
        let offset = p.xz - center.xz;
        if (abs(offset.y) > 2.91 || abs(offset.x) > 2.81) { continue; }
        let span = textureLoad(poseTex, vec2i(1, j), 0).w;
        let along = max(0.0, -dot(offset, vec2f(0.471, 0.882)));
        let radial = length(offset + along * vec2f(0.471, 0.882));
        baseShade = max(baseShade, exp(-sq(radial / (span + 0.093 + along * 0.117)) - sq(along * 0.67)));
        bounce += exp(-dot(offset, offset) * 2.71);
    }
    col += vec3f(0.079, 0.037, 0.017) * bounce;
    return col * (1.0 - 0.83 * baseShade);
}

fn objectLight(p: vec3f, ray: vec3f, hit: vec3f, t: f32, sunlit: f32) -> vec3f {
    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex, vec2i(0, i), 0);
    var u: vec4f = textureLoad(poseTex, vec2i(1, i), 0);
    var v: vec4f = textureLoad(poseTex, vec2i(2, i), 0);
    var w: vec4f = textureLoad(poseTex, vec2i(3, i), 0);
    var rel: vec3f = p - origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    var size: vec3f = vec3f(u.w, v.w, w.w);
    var key: f32 = origin.w;

    var edge: vec3f = size - abs(q);
    var normal: vec3f = u.xyz * sign(q.x);
    if (edge.y < edge.x) { normal = v.xyz * sign(q.y); }
    if (edge.z < min(edge.x, edge.y)) { normal = w.xyz * sign(q.z); }
    if (key > 40.0) {
        var taperSlope: f32 = 0.499 * size.x / max(0.01, size.y);
        if (abs(q.x) >= abs(q.z)) {
            normal = normalize(u.xyz * sign(q.x) + v.xyz * taperSlope);
        } else {
            normal = normalize(w.xyz * sign(q.z) + v.xyz * taperSlope);
        }
    }

    if (rigChanged()) {
        var face: f32 = abs(hit.z);
        var side: f32 = sign(hit.z);
        var slope: f32 = 0.499*size.x/size.y;
        if (face==1.0) { normal = u.xyz*side; }
        if (face==2.0) { normal = v.xyz*side; }
        if (face==3.0) { normal = w.xyz*side; }
        if (face==4.0) { normal = normalize(u.xyz*side+v.xyz*slope); }
        if (face==5.0) { normal = normalize(w.xyz*side+v.xyz*slope); }
        if (dot(normal,ray)>0.0) { normal = -normal; }
    }
    var d: f32 = hit.x;
    var aa: f32 = max(0.001,d/max(151.0,uniforms.resolution.y));
    var tile: vec2f = vec2f(q.x+0.31*q.z,q.z+q.y)+vec2f(key*0.731,key*0.171);
    var warp: f32 = fbm(tile*2.8);
    var uv: vec2f = tile*1.391+vec2f(0.49*warp,-0.45*warp);
    var vor: vec2f = kintsugiVoronoi(uv);
    var grain: f32 = mix(noise2(tile*97.0),0.47,smoothstep(2.49,8.931,d));
    var fine: f32 = fbm(tile*7.17);
    if (key>40.0) {
        var facUV: vec2f = vec2f(q.x+q.z,q.y*0.97);
        if (rigChanged() && abs(hit.z)==2.0) { facUV = q.xz; }
        var scar: f32 = fbm(facUV*6.7);
        var fVor: vec2f = kintsugiVoronoi(facUV*11.0+vec2f(1.79*scar));
        var fac: f32 = (fVor.y-0.5)*0.47+(scar-0.5)*1.23;
        var goldN: vec3f = normalize(normal+fac*u.xyz+w.xyz*(warp-0.5)*0.71+v.xyz*(fine-0.5)*0.71);
        var refl: vec3f = reflect(ray,goldN);
        var sunDir: vec3f = normalize(vec3f(0.017,0.317,-0.961));
        var spec: f32 = pow(sat(dot(refl,sunDir)),39.0);
        var broad: f32 = smoothstep(0.131,0.95,dot(goldN,sunDir));
        var stripe: f32 = sq(sat(1.0-abs(refl.x+0.37*refl.z)*2.471));
        var sheen: f32 = 0.16+0.81*sat(dot(normal,sunDir));
        var col: vec3f = mix(vec3f(0.011,0.003,0.001),vec3f(1.57,0.597,0.081),broad*sheen);
        col *= (0.67+0.51*sunlit)*(0.131+1.09*scar);
        col += vec3f(3.73,1.99,0.611)*(stripe*(0.29+fVor.y)*sheen+spec);
        var fill: f32 = sat(dot(goldN,normalize(vec3f(-0.761,0.317,-0.59))));
        var creased: f32 = sq(sat(0.317+1.11*scar+0.41*(fVor.y-0.53)));
        col += vec3f(0.331,0.117,0.049)*sq(fill)*creased*sat(-normal.x);
        col += vec3f(0.13,0.19,0.41)*sat(refl.y)*0.171;
        col *= 0.089+0.497*abs(normal.z);
        var seams: f32 = exp(-sq(fVor.x*15.0));
        var bruise: f32 = smoothstep(0.33,0.76,0.53*warp+0.47*scar);
        var streak: f32 = smoothstep(0.41,0.77,0.31*scar+0.69*fVor.y);
        col *= 0.231+0.931*bruise+0.431*streak;
        col *= (1.0-0.319*seams+0.731*(fVor.y-0.5));
        col += vec3f(0.611,0.331,0.113)*pow(sat(1.0-abs(dot(ray,normal))),3.7);
        var point: f32 = smoothstep(0.411,0.993,q.y/size.y);
        var rivermark: f32 = smoothstep(0.0,0.43,0.43+q.y/size.y+0.71*(scar-0.5));
        col *= 0.47+0.53*rivermark;
        col += vec3f(3.31,1.97,1.49)*point*point*sat(-normal.z);
        // Return a cool valley reflection from the unlit facets. The
        // gold flecks pick up the warm light behind the staircase.
        if (rigChanged() && ray.z<0.31) {
            var sideLight: f32 = sat(dot(goldN,normalize(vec3f(0.619,0.47,0.83))));
            var reflected: f32 = smoothstep(-0.31,0.53,refl.y);
            var dusk: f32 = 1.0-smoothstep(-0.31,0.31,ray.z);
            col += dusk*(vec3f(0.071,0.091,0.243)*reflected+vec3f(0.391,0.137,0.029)*sideLight)*(0.27+0.83*scar)*(0.51+creased);
            col += dusk*vec3f(1.317,0.731,0.243)*sq(point)*sat(normal.z);
        }
        if (key>41.5) {
            var contact: f32 = smoothstep(-0.023,0.531,p.y-floorAt(p.xz));
            col = col*(0.23+0.77*contact)+vec3f(0.011,0.021,0.071)*(1.0-abs(normal.z));
        }
        return mix(col,vec3f(0.79,0.411,0.121)*sheen,smoothstep(11.0,29.0,d));
    }
    var fissure: f32 = 1.0-smoothstep(0.0,0.021+aa,vor.x);
    var secondary: f32 = 1.0-smoothstep(0.0,0.029+aa,kintsugiVoronoi(uv*3.1+vec2f(fine*0.713)).x);
    var metal: f32 = sat(fissure+0.319*secondary)*mix(0.173,0.931,grain)*exp(-0.0029*d*d);
    var calcite: f32 = smoothstep(0.667,0.763,0.43*fine+0.57*vor.y)*smoothstep(0.327,0.679,warp);
    var pyrite: f32 = smoothstep(0.819,0.94,grain)*0.49;
    var stone: vec3f = mix(vec3f(0.001,0.003,0.029),vec3f(0.011,0.091,0.797),sat(0.29+0.61*(vor.y-0.35)+1.41*(fine-0.421)));
    stone = mix(stone,vec3f(0.471,0.417,0.37)*(0.611+0.631*grain),calcite);
    stone *= 0.47+0.61*grain+0.39*warp;
    var stoneN: vec3f = normalize(normal+vec3f(grain-0.5,fine-0.5,warp-0.5)*0.311);
    var illum: f32 = 0.471+0.21*sunlit+0.43*sat(stoneN.y);
    var sheen: f32 = pow(sat(dot(reflect(ray,stoneN),sun())),7.0);
    var lateral: f32 = smoothstep(0.71,1.0,abs(dot(normal,u.xyz)));
    var fillet: f32 = exp(-sq(max(edge.y,edge.z)/(0.012+0.43*aa)));
    var rim: f32 = exp(-sq((q.y-size.y)/(0.013+0.39*aa)))*exp(-sq((q.z+size.z)/(0.027+0.39*aa)));
    var gold: vec3f = vec3f(2.311,1.119,0.191)*(0.23+grain*0.91+0.931*sheen*sunlit);
    var col: vec3f = stone*illum+vec3f(0.117,0.091,0.171)*sheen;
    col = mix(col,gold,sat(metal+pyrite*0.37));
    col += vec3f(0.931,0.671,0.411)*rim*(0.241+0.69*grain);
    col += vec3f(0.231,0.271,0.413)*fillet*0.391;
    col += vec3f(0.071,0.037,0.019)*lateral;
    if (rigChanged()) {
        var below: f32 = smoothstep(0.07,0.51,dot(ray,v.xyz));
        var rear: f32 = smoothstep(0.31,0.83,-dot(ray,w.xyz));
        var bevel: f32 = exp(-sq(edge.y/(0.015+0.39*aa)))*exp(-sq(edge.z/(0.027+0.39*aa)));
        col += vec3f(0.021,0.047,0.179)*below*(0.37+0.61*warp)*sat(-stoneN.y);
        col += vec3f(0.391,0.219,0.113)*bevel*max(below,rear)*(0.241+0.69*grain);
    }
    var goldEdge: f32 = smoothstep(0.953,1.0,abs(q.x/size.x));
    lateral = max(lateral,goldEdge);
    var farStone: vec3f = mix(vec3f(0.02,0.061,0.197),vec3f(0.029,0.039,0.099),lateral);
    farStone += vec3f(0.211,0.117,0.047)*goldEdge*smoothstep(0.47,0.97,q.y/size.y);
    return mix(col,farStone,smoothstep(9.0,31.0,d));
}
// Ceremonial rear departure sanctuary and portal gateway behind z <= -5.20.
// Keeps the ascending procession stairs floating and leaves !rigChanged() untouched.
fn rearBox(eye: vec3f, inv: vec3f, lo: vec3f, hi: vec3f, limit: f32) -> vec4f {
    let t0 = (lo - eye) * inv;
    let t1 = (hi - eye) * inv;
    let tmin = min(t0, t1);
    let tmax = max(t0, t1);
    let nearT = max(tmin.x, max(tmin.y, tmin.z));
    let farT = min(tmax.x, min(tmax.y, tmax.z));
    if (nearT <= 0.001 || nearT >= min(farT, limit)) {
        return vec4f(limit, 0.0, 1.0, 0.0);
    }
    var n = vec3f(0.0, 0.0, select(1.0, -1.0, inv.z > 0.0));
    if (tmin.x >= tmin.y && tmin.x >= tmin.z) {
        n = vec3f(select(1.0, -1.0, inv.x > 0.0), 0.0, 0.0);
    } else if (tmin.y >= tmin.z) {
        n = vec3f(0.0, select(1.0, -1.0, inv.y > 0.0), 0.0);
    }
    return vec4f(nearT, n);
}

fn rearPylon(eye: vec3f, ray: vec3f, inv: vec3f, basePos: vec3f, halfBase: f32, height: f32, limit: f32) -> vec4f {
    let hy = height * 0.5;
    let center = basePos + vec3f(0.0, hy, 0.0);
    let o = eye - center;
    let ext = vec3f(halfBase, hy, halfBase);
    let t0 = (-ext - o) * inv;
    let t1 = (ext - o) * inv;
    let tmin = min(t0, t1);
    let tmax = max(t0, t1);
    var nearT = max(tmin.x, max(tmin.y, tmin.z));
    var farT = min(tmax.x, min(tmax.y, tmax.z));
    if (farT <= 0.001 || nearT >= min(farT, limit)) {
        return vec4f(limit, 0.0, 1.0, 0.0);
    }
    var n = vec3f(0.0, 0.0, select(1.0, -1.0, inv.z > 0.0));
    if (tmin.x >= tmin.y && tmin.x >= tmin.z) {
        n = vec3f(select(1.0, -1.0, inv.x > 0.0), 0.0, 0.0);
    } else if (tmin.y >= tmin.z) {
        n = vec3f(0.0, select(1.0, -1.0, inv.y > 0.0), 0.0);
    }
    let slope = 0.48 * halfBase / hy;
    let rhs = 0.52 * halfBase;
    for (var side: i32 = 0; side < 4; side++) {
        let sgn = select(-1.0, 1.0, side == 0 || side == 2);
        let pn = select(vec3f(0.0, slope, sgn), vec3f(sgn, slope, 0.0), side < 2);
        let den = dot(ray, pn);
        let gap = rhs - dot(o, pn);
        if (abs(den) < 0.0000001) {
            if (gap < 0.0) { return vec4f(limit, 0.0, 1.0, 0.0); }
            continue;
        }
        let cut = gap / den;
        if (den < 0.0) {
            if (cut > nearT) {
                nearT = cut;
                n = normalize(pn);
            }
        } else {
            farT = min(farT, cut);
        }
        if (nearT >= min(farT, limit)) {
            return vec4f(limit, 0.0, 1.0, 0.0);
        }
    }
    if (nearT <= 0.001 || nearT >= min(farT, limit)) {
        return vec4f(limit, 0.0, 1.0, 0.0);
    }
    return vec4f(nearT, n);
}

fn rearRingZ(eye: vec3f, ray: vec3f, inv: vec3f, c: vec3f, rOut: f32, rIn: f32, hz: f32, yMin: f32, limit: f32) -> vec4f {
    let tzA = (c.z - hz - eye.z) * inv.z;
    let tzB = (c.z + hz - eye.z) * inv.z;
    let tz0 = min(tzA, tzB);
    let tz1 = max(tzA, tzB);
    if (tz1 <= 0.001 || tz0 >= limit) {
        return vec4f(limit, 0.0, 1.0, 0.0);
    }
    let o = eye.xy - c.xy;
    let d = ray.xy;
    let a = dot(d, d);
    let b = dot(o, d);
    let cOut = dot(o, o) - rOut * rOut;
    var to0: f32 = -100000.0;
    var to1: f32 = 100000.0;
    if (a > 0.0000001) {
        let disc = b * b - a * cOut;
        if (disc < 0.0) { return vec4f(limit, 0.0, 1.0, 0.0); }
        let sqD = sqrt(disc);
        to0 = (-b - sqD) / a;
        to1 = (-b + sqD) / a;
    } else if (cOut > 0.0) {
        return vec4f(limit, 0.0, 1.0, 0.0);
    }
    let t0 = max(tz0, to0);
    let t1 = min(tz1, to1);
    if (t0 >= t1 || t1 <= 0.001 || t0 >= limit) {
        return vec4f(limit, 0.0, 1.0, 0.0);
    }
    if (t0 > 0.001) {
        let p0 = eye + ray * t0;
        let rp = p0.xy - c.xy;
        if (p0.y >= yMin && dot(rp, rp) >= rIn * rIn) {
            var n = vec3f(0.0, 0.0, select(1.0, -1.0, inv.z > 0.0));
            if (to0 > tz0) {
                let rLen = max(0.0001, length(rp));
                n = vec3f(rp / rLen, 0.0);
            }
            return vec4f(t0, n);
        }
    }
    if (a > 0.0000001) {
        let cIn = dot(o, o) - rIn * rIn;
        let discI = b * b - a * cIn;
        if (discI > 0.0) {
            let ti1 = (-b + sqrt(discI)) / a;
            if (ti1 > max(0.001, t0) && ti1 < min(t1, limit)) {
                let pi = eye + ray * ti1;
                if (pi.y >= yMin) {
                    let ri = c.xy - pi.xy;
                    let rLen = max(0.0001, length(ri));
                    return vec4f(ti1, vec3f(ri / rLen, 0.0));
                }
            }
        }
    }
    return vec4f(limit, 0.0, 1.0, 0.0);
}

fn rearSphere(eye: vec3f, ray: vec3f, c: vec3f, rad: f32, limit: f32) -> vec4f {
    let o = eye - c;
    let b = dot(o, ray);
    let disc = b * b - (dot(o, o) - rad * rad);
    if (disc < 0.0) { return vec4f(limit, 0.0, 1.0, 0.0); }
    let tHit = -b - sqrt(disc);
    if (tHit <= 0.001 || tHit >= limit) {
        return vec4f(limit, 0.0, 1.0, 0.0);
    }
    let p = eye + ray * tHit;
    return vec4f(tHit, (p - c) / rad);
}

fn rearBrazierPos(idx: i32) -> vec3f {
    if (idx == 0) { return vec3f(-3.35, 1.04, -7.85); }
    if (idx == 1) { return vec3f(5.65, 1.04, -7.85); }
    if (idx == 2) { return vec3f(-0.84, 2.38, -11.35); }
    return vec3f(3.14, 2.38, -11.35);
}

fn rearTangent(n: vec3f) -> vec3f {
    if (abs(n.y) > 0.5) { return vec3f(1.0, 0.0, 0.0); }
    let t = vec3f(n.z, 0.0, -n.x);
    let lenT = length(t);
    if (lenT < 0.0001) { return vec3f(1.0, 0.0, 0.0); }
    return t / lenT;
}

fn rearBrazierGlow(p: vec3f, n: vec3f, viewDir: vec3f, t: f32) -> vec3f {
    var acc = vec3f(0.0);
    let pulse = 0.88 + 0.12 * sin(t * 2.0 + p.x * 0.45);
    for (var i: i32 = 0; i < 4; i++) {
        let lp = rearBrazierPos(i);
        let toL = lp - p;
        let d2 = dot(toL, toL);
        let d = sqrt(d2);
        let ldir = toL / max(0.001, d);
        let ndl = sat(dot(n, ldir));
        let atten = 1.0 / (1.0 + 0.62 * d + 0.72 * d2);
        let hvec = normalize(ldir + viewDir);
        let spec = pow(sat(dot(n, hvec)), 22.0);
        let lampCol = select(vec3f(0.32, 0.68, 1.95), vec3f(1.35, 0.58, 0.14), i < 2);
        let power = select(0.44, 0.52, i < 2);
        acc += lampCol * power * pulse * atten * (0.18 + 0.82 * ndl + 0.42 * spec);
    }
    return acc;
}

fn rearShade(p: vec3f, n: vec3f, ray: vec3f, dist: f32, mat: i32, t: f32) -> vec3f {
    let viewDir = -ray;
    let moonDir = sun();
    let backKey = normalize(vec3f(-0.34, 0.48, -0.81));
    let focal = 0.947 * min(uniforms.resolution.y, uniforms.resolution.x * 1.29);
    let foot = dist * rigFov() / max(1.0, focal);
    let detailAA = exp(-sq(foot * 6.5));
    let veinAA = exp(-sq(foot * 4.5));

    // Local architectural ambient occlusion: portal tunnel recess, ground contact, and lintel soffit.
    let groundAO = smoothstep(-0.041, 1.31, p.y-floorAt(p.xz));
    let inPortal = smoothstep(-13.8, -12.6, p.z) * (1.0 - smoothstep(-11.2, -10.0, p.z));
    let portalWidth = 1.0 - smoothstep(1.1, 2.4, abs(p.x - 1.15));
    let soffitAO = 1.0 - 0.38 * inPortal * portalWidth * smoothstep(3.3, 5.1, p.y);
    let ao = (0.46 + 0.54 * groundAO) * soffitAO;

    if (mat == 3) {
        // Jewel-like sanctuary brazier orb & portal jamb stardust crystal.
        let fres = pow(sat(1.0 - abs(dot(n, viewDir))), 2.2);
        let shimmer = 0.86 + 0.14 * sin(t * 2.0 + p.y * 8.0 + p.x * 3.1);
        let isJamb = 1.0 - smoothstep(-10.5, -9.0, p.z);
        let coreA = vec3f(2.35, 1.02, 0.24);
        let rimA = vec3f(0.28, 0.68, 2.35);
        let coreB = vec3f(0.62, 1.28, 3.10);
        let rimB = vec3f(1.85, 0.82, 0.18);
        let core = mix(coreA, coreB, isJamb);
        let rim = mix(rimA, rimB, isJamb);
        return mix(core, rim, fres * 0.76) * shimmer;
    }

    let tang = rearTangent(n);
    let bitang = cross(n, tang);
    let uv = vec2f(dot(p, tang), dot(p, bitang));

    if (mat == 2) {
        // Hammered antique bronze-gold matching the scene's tapered obelisks.
        let warp = fbm(uv * 1.45 + vec2f(-1.3, 2.1));
        let scar = fbm(uv * 3.2 + vec2f(3.1, -1.7));
        let fVor = kintsugiVoronoi(uv * 5.6 + vec2f(1.55 * scar, -1.15 * scar));
        let fine = mix(0.5, fbm(uv * 10.5), detailAA);
        let fac = ((fVor.y - 0.5) * 0.48 + (scar - 0.5) * 1.05) * detailAA;
        let goldN = normalize(n + tang * fac * 0.58 + bitang * (fine - 0.5) * 0.48 * detailAA);

        let refl = reflect(ray, goldN);
        let moonDiff = sat(dot(goldN, moonDir));
        let moonSpec = pow(sat(dot(refl, moonDir)), 34.0);
        let backDiff = sat(dot(goldN, backKey));
        let backSpec = pow(sat(dot(refl, backKey)), 22.0);
        let fres = pow(sat(1.0 - abs(dot(goldN, viewDir))), 3.5);
        let seams = exp(-sq(fVor.x * 14.0)) * veinAA;
        let bruise = smoothstep(0.32, 0.76, 0.52 * warp + 0.48 * scar);
        let streak = smoothstep(0.40, 0.78, 0.32 * scar + 0.68 * fVor.y);

        let baseGold = mix(vec3f(0.011, 0.003, 0.001), vec3f(1.12, 0.41, 0.052), sat(0.16 + 0.56 * scar + 0.28 * fVor.y));
        var col = baseGold * (0.20 + 0.92 * moonDiff + 0.34 * backDiff) * ao;
        col *= 0.24 + 0.86 * bruise + 0.34 * streak;
        col *= 1.0 - 0.38 * seams + 0.42 * (fVor.y - 0.5) * detailAA;
        col += vec3f(1.95, 0.96, 0.24) * (moonSpec * 0.88 + 0.24 * backSpec) * (0.45 + 0.55 * scar);
        col += vec3f(0.14, 0.22, 0.52) * sat(refl.y) * 0.16;
        col += vec3f(0.58, 0.26, 0.075) * fres * (0.35 + 0.65 * moonDiff);
        col += rearBrazierGlow(p, goldN, viewDir, t) * 0.26;
        let tipGleam = smoothstep(5.8, 7.9, p.y);
        col += vec3f(0.82, 0.42, 0.14) * tipGleam * tipGleam * (0.18 + 0.45 * moonDiff);
        return col;
    }

    // Material 1: Deep royal ultramarine kintsugi lapis masonry matching the ascending stairs.
    let warp = fbm(uv * 1.45 + vec2f(1.9, -2.3));
    let fineRaw = fbm(uv * 5.6);
    let fine = mix(0.49, fineRaw, detailAA);
    let grain = mix(0.48, noise2(uv * 28.0), detailAA);

    // Staggered cyclopean ashlar courses with dark recessed joints.
    let blockUV = vec2f(uv.x * 0.78, uv.y * 1.18);
    let rowId = floor(blockUV.y);
    let cellCoord = vec2f(blockUV.x + 0.5 * (rowId - 2.0 * floor(rowId * 0.5)), blockUV.y);
    let cellFrac = abs(fract(cellCoord) - vec2f(0.5));
    let joint = smoothstep(0.455 - foot * 0.25, 0.496 + foot * 0.25, max(cellFrac.x, cellFrac.y)) * veinAA;
    let blockTone = hashCell(vec2i(floor(cellCoord) + vec2f(23.0, 59.0)));

    // Fine molten-gold kintsugi fissures matching the tread fracture scale.
    let vor = kintsugiVoronoi(uv * 1.18 + vec2f(0.44 * warp, -0.40 * warp));
    let veinA = 1.0 - smoothstep(0.0, 0.017 + foot * 0.62, vor.x);
    let veinB = 1.0 - smoothstep(0.0, 0.024 + foot * 0.80, kintsugiVoronoi(uv * 2.85 + vec2f(fine * 0.62)).x);
    let goldVein = sat(veinA + 0.28 * veinB) * mix(0.20, 0.94, grain) * veinAA;
    let pyrite = smoothstep(0.82, 0.94, grain) * 0.44 * detailAA;
    let calcite = smoothstep(0.68, 0.78, 0.44 * fine + 0.56 * vor.y) * smoothstep(0.36, 0.70, warp);

    var stone = mix(
        vec3f(0.001, 0.003, 0.028),
        vec3f(0.010, 0.082, 0.740),
        sat(0.22 + 0.34 * blockTone + 0.44 * (vor.y - 0.35) + 0.92 * (fine - 0.43))
    );
    stone = mix(stone, vec3f(0.32, 0.29, 0.27) * (0.58 + 0.52 * grain), calcite * 0.26);
    stone *= 0.46 + 0.54 * grain + 0.34 * warp;
    stone *= 1.0 - 0.54 * joint;

    // Subtle wind-drifted cobalt sand dusting only the lowest terrace steps.
    let topDust = sat(n.y) * (1.0 - smoothstep(-1.4, 0.85, p.y)) * smoothstep(0.38, 0.76, warp * 0.65 + fine * 0.35);
    stone = mix(stone, vec3f(0.009, 0.036, 0.19), topDust * 0.46);

    let stoneN = normalize(n + tang * (grain - 0.5) * 0.24 * detailAA + bitang * (fine - 0.5) * 0.24 * detailAA);
    let moonDiff = sat(dot(stoneN, moonDir));
    let backDiff = sat(dot(stoneN, backKey));
    let skyFill = 0.32 + 0.68 * sat(stoneN.y);
    let sheen = pow(sat(dot(reflect(ray, stoneN), moonDir)), 9.0) * detailAA;
    let rim = pow(sat(1.0 - abs(dot(n, viewDir))), 4.0);

    var lit = stone * (0.26 * skyFill + 0.82 * moonDiff + 0.22 * backDiff) * ao;
    lit += vec3f(0.028, 0.048, 0.145) * sheen * 0.48;
    lit += vec3f(0.045, 0.032, 0.055) * rim * (0.35 + 0.65 * moonDiff);

    let goldCol = vec3f(2.10, 0.98, 0.16) * (0.24 + 0.86 * grain + 0.78 * moonDiff + 0.85 * sheen);
    lit = mix(lit, goldCol, sat(goldVein + pyrite * 0.34) * (1.0 - 0.75 * topDust));

    // Localized sconce & brazier pool tinted by the dark lapis surface so it never washes out chroma.
    let lampPool = rearBrazierGlow(p, stoneN, viewDir, t);
    lit += lampPool * (stone * 0.75 + vec3f(0.012, 0.018, 0.042)) * (0.55 + 0.45 * ao);

    let corniceEdge = smoothstep(5.45, 6.25, p.y) * sat(dot(n, moonDir) + 0.20);
    lit += vec3f(0.045, 0.022, 0.012) * corniceEdge;
    return lit;
}

fn rearSanctuary(eye: vec3f, ray: vec3f, limit: f32, t: f32) -> vec4f {
    if (!rigChanged()) {
        return vec4f(0.0, 0.0, 0.0, limit);
    }

    let safeRay = vec3f(
        select(0.0000001, ray.x, abs(ray.x) > 0.0000001),
        select(0.0000001, ray.y, abs(ray.y) > 0.0000001),
        select(0.0000001, ray.z, abs(ray.z) > 0.0000001)
    );
    let inv = vec3f(1.0) / safeRay;

    // Coarse bounding volume covering the entire rear departure sanctuary.
    let bLo = vec3f(-7.15, -4.60, -16.40);
    let bHi = vec3f(9.45, 8.65, -5.20);
    let bt0 = (bLo - eye) * inv;
    let bt1 = (bHi - eye) * inv;
    let bMin = min(bt0, bt1);
    let bMax = max(bt0, bt1);
    let bNear = max(0.0, max(bMin.x, max(bMin.y, bMin.z)));
    let bFar = min(bMax.x, min(bMax.y, bMax.z));
    if (bNear > bFar || bNear >= limit) {
        return vec4f(0.0, 0.0, 0.0, limit);
    }

    var bestT: f32 = limit;
    var bestN: vec3f = vec3f(0.0, 1.0, 0.0);
    var bestMat: i32 = 0;
    var h: vec4f = vec4f(limit, 0.0, 1.0, 0.0);

    // Compact stepped lapis departure terrace anchored deeply down to y = -4.50.
    h = rearBox(eye, inv, vec3f(-4.45, -4.50, -15.60), vec3f(6.75, -1.38, -5.40), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(-3.95, -4.50, -14.90), vec3f(6.25, -0.82, -7.80), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(-3.55, -4.50, -14.10), vec3f(5.85, -0.28, -9.60), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    // Compact flanking wing plinths anchored deeply into the dunes.
    h = rearBox(eye, inv, vec3f(-4.35, -4.50, -10.80), vec3f(-2.15, 0.44, -7.10), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(-4.46, 0.44, -10.90), vec3f(-2.04, 0.62, -7.00), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    h = rearBox(eye, inv, vec3f(4.45, -4.50, -10.80), vec3f(6.65, 0.44, -7.10), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(4.34, 0.44, -10.90), vec3f(6.76, 0.62, -7.00), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    // Monumental twin gateway towers, recessed jamb pilasters, corbelled arch & entablature.
    h = rearBox(eye, inv, vec3f(-3.55, -4.50, -13.25), vec3f(-0.95, 5.05, -10.65), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(-1.25, -0.30, -12.80), vec3f(-0.84, 4.58, -11.10), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(-3.25, 5.05, -13.00), vec3f(-1.12, 6.25, -10.90), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    h = rearBox(eye, inv, vec3f(3.25, -4.50, -13.25), vec3f(5.85, 5.05, -10.65), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(3.14, -0.30, -12.80), vec3f(3.55, 4.58, -11.10), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(3.42, 5.05, -13.00), vec3f(5.55, 6.25, -10.90), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    // Stepped corbelled portal haunches.
    h = rearBox(eye, inv, vec3f(-0.95, 4.10, -12.95), vec3f(-0.32, 4.75, -10.95), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(2.62, 4.10, -12.95), vec3f(3.25, 4.75, -10.95), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(-0.52, 4.65, -12.85), vec3f(0.16, 5.12, -11.05), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(2.14, 4.65, -12.85), vec3f(2.82, 5.12, -11.05), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    // Main portal lintel, hammered gold frieze band, crown cornice & attic parapets.
    h = rearBox(eye, inv, vec3f(-3.75, 5.05, -13.35), vec3f(6.05, 5.82, -10.55), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(-3.40, 5.30, -13.42), vec3f(5.70, 5.56, -10.48), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearBox(eye, inv, vec3f(-3.95, 5.82, -13.48), vec3f(6.25, 6.16, -10.42), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(-3.12, 6.16, -12.88), vec3f(-0.32, 6.68, -11.02), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(2.62, 6.16, -12.88), vec3f(5.42, 6.68, -11.02), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    // Rear masonry buttresses anchoring the back silhouette into the dunes.
    h = rearBox(eye, inv, vec3f(-3.95, -4.50, -15.80), vec3f(-1.85, 3.25, -13.20), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3f(4.15, -4.50, -15.80), vec3f(6.25, 3.25, -13.20), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    // Crown celestial gold eclipse ring, central plinth needle & suspended gold lunar orb.
    h = rearRingZ(eye, ray, inv, vec3f(1.15, 6.96, -11.95), 1.38, 1.04, 0.24, 6.14, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearBox(eye, inv, vec3f(1.07, 6.12, -12.04), vec3f(1.23, 6.66, -11.86), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearSphere(eye, ray, vec3f(1.15, 7.00, -11.95), 0.33, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }

    // Four tapered faceted bronze-gold guardian pylons (all tips inside turn180 & deeply anchored).
    h = rearPylon(eye, ray, inv, vec3f(-3.35, -4.50, -9.25), 0.56, 10.75, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearPylon(eye, ray, inv, vec3f(5.65, -4.50, -9.25), 0.56, 10.75, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearPylon(eye, ray, inv, vec3f(-6.20, -4.50, -12.60), 0.62, 9.75, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearPylon(eye, ray, inv, vec3f(8.50, -4.50, -12.60), 0.62, 9.75, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }

    // Sleek bronze brazier chalices, floating sanctuary orbs & recessed portal jamb crystals.
    h = rearBox(eye, inv, vec3f(-3.60, 0.62, -8.10), vec3f(-3.10, 0.78, -7.60), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearSphere(eye, ray, vec3f(-3.35, 1.04, -7.85), 0.21, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }

    h = rearBox(eye, inv, vec3f(5.40, 0.62, -8.10), vec3f(5.90, 0.78, -7.60), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearSphere(eye, ray, vec3f(5.65, 1.04, -7.85), 0.21, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }

    h = rearBox(eye, inv, vec3f(-0.90, 2.12, -11.48), vec3f(-0.78, 2.64, -11.22), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
    h = rearBox(eye, inv, vec3f(3.08, 2.12, -11.48), vec3f(3.20, 2.64, -11.22), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }

    if (bestMat == 0 || bestT >= limit) {
        return vec4f(0.0, 0.0, 0.0, limit);
    }

    let hitPos = eye + ray * bestT;
    let col = rearShade(hitPos, bestN, ray, bestT, bestMat, t);
    return vec4f(col, bestT);
}

fn mist(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32, land: f32) -> vec3f {

    var slope: vec2f = ray.xy/max(0.14,ray.z);
    var windUV: vec2f = vec2f(cos(t),sin(t));
    var vapor: f32 = noise2(slope*vec2f(9.1,17.0)+windUV*0.32);
    var dome: f32 = skyWeight(ray);
    if (dome>0.0) { vapor = mix(vapor,noise2(skyDome(ray)*vec2f(9.1,17.0)+windUV*0.32),dome); }
    var path: f32 = 1.0-exp(-min(depth,52.0)*0.013*(0.22+uniforms.veil)*(0.56+0.84*vapor));
    var color: vec3f = mix(col,vec3f(0.003,0.017,0.097)*(0.5+vapor),path);

    var fade: f32 = smoothstep(53.0,93.0,depth);
    if (land>0.0) {
        var reach: f32 = smoothstep(0.0,6.0,length(eye-authoredEye())+6.0*dome);
        fade = smoothstep(mix(28.0,64.0,reach),mix(37.0,108.0,reach),depth);
    }
    if (fade > 0.0 && depth < 179.0) { color = mix(color,horizon(eye,ray,t)*(1.0-path)+path*vec3f(0.003,0.017,0.097)*(0.5+vapor),fade); }
    return color;
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv,eye);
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
    var land: f32 = 1.0-step(hit.x,landT);
    if (rigChanged()) {
        var sanctuary: vec4f = rearSanctuary(eye,ray,depth,t);
        if (sanctuary.w<depth) {
            color = sanctuary.rgb;
            depth = sanctuary.w;
            land = 0.0;
        }
    }
    return vec4f(mist(eye,ray,color,depth,t,land),depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
