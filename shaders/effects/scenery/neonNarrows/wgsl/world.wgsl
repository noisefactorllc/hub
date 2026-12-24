// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    neon: f32,
    windows: f32,
    vapor: f32,
    traffic: f32,
    rain: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var cityTex: texture_2d<f32>;
@group(0) @binding(3) var curtainTex: texture_2d<f32>;
@group(0) @binding(4) var vaporTex: texture_2d<f32>;

@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;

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
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    // The four corners at once. Direct3D copies this into every place that calls it.
    var h: vec4u = (vec4u(i.xxxx+vec4i(0,1,0,1))*1597334677u) ^ (vec4u(i.yyyy+vec4i(0,0,1,1))*3812015801u);
    h = (h ^ (h >> vec4u(16u)))*2246822519u;
    h = (h ^ (h >> vec4u(13u)))*3266489917u;
    var v: vec4f = vec4f(h ^ (h >> vec4u(16u))) * 2.32830643654e-10;
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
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
fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn camera() -> vec3f {
    var t: f32 = camPhase;
    return vec3f(1.397*(uniforms.travel-0.5)+0.143*sin(2.0*t),1.921+1.064*uniforms.altitude+0.079*sin(t),1.217*(uniforms.approach-0.5));
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = camPhase;
    var tall: f32 = 1.0-smoothstep(0.63,1.57,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.271);
    p = turn(p,0.069+0.021*sin(t)+0.011*sin(3.0*t));
    var yz: vec2f = turn(vec2f(p.y,1.018-0.249*tall),0.121+0.118*uniforms.altitude+0.013*sin(2.0*t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.063*(uniforms.travel-0.5)+0.039*sin(t)+0.113*tall);
    return normalize(vec3f(xz.x,yz.x,xz.y));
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
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

// The city is alike on both sides of the roof. A ray that turns back runs
// forward through the mirrored half.
fn faced(v: vec3f, back: f32) -> vec3f {
    return vec3f(v.xy,v.z*(1.0-2.0*back));
}

// The roof the shot stands on. x and y are where a ray enters and leaves its
// outline, z and w the sides: 1 and 2 the long ledges, 3 and 4 the ends.
fn yard(eye: vec3f, d: vec3f, wider: f32) -> vec4f {
    var result: vec4f = vec4f(-100000.0,100000.0,0.0,0.0);
    for (var i: i32 = 0; i < 4; i++) {
        var n: vec2f = vec2f(0.1391,1.0);
        var c: f32 = 4.473;
        if (i == 1) { n = vec2f(0.1391,-1.0); }
        if (i == 2) { n = vec2f(1.0,0.0); c = 10.0; }
        if (i == 3) { n = vec2f(-1.0,0.0); c = 22.0; }
        var speed: f32 = dot(n,d.xz);
        var gap: f32 = c+wider-dot(n,eye.xz);
        if (abs(speed) < 0.000001) {
            if (gap < 0.0) { return vec4f(1.0,0.0,0.0,0.0); }
            continue;
        }
        var at: f32 = gap/speed;
        if (speed > 0.0) {
            if (at < result.y) { result = vec4f(result.x,at,result.z,f32(i+1)); }
        } else if (at > result.x) { result = vec4f(at,result.y,f32(i+1),result.w); }
    }
    return result;
}

fn reciprocal(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.000001));
}
fn slab(p: vec3f, inv: vec3f, dim: vec3f) -> vec4f {
    var a: vec3f = -inv*p;
    var b: vec3f = abs(inv)*dim;
    var lo: vec3f = a-b;
    var hi: vec3f = a+b;
    var h: f32 = max(max(lo.x,lo.y),lo.z);
    if (h < 0.012 || h >= min(min(hi.x,hi.y),hi.z)) { return vec4f(0.0,0.0,0.0,10000.0); }
    var n: vec3f = vec3f(0.0,0.0,-(2.0*step(0.0,inv.z)-1.0));
    if (h == lo.x) { n = vec3f(-(2.0*step(0.0,inv.x)-1.0),0.0,0.0); }
    if (h == lo.y) { n = vec3f(0.0,-(2.0*step(0.0,inv.y)-1.0),0.0); }
    return vec4f(n,h);
}
fn thread(eye: vec3f, d: vec3f, a: vec3f, b: vec3f, r: f32) -> f32 {
    var axis: vec3f = b-a;
    var rel: vec3f = a-eye;
    var skew: vec3f = axis-d*dot(axis,d);
    var u: f32 = sat(-dot(rel,skew)/max(0.00001,dot(skew,skew)));
    var c: vec3f = rel+u*axis;
    var depth: f32 = dot(c,d);
    var v: vec3f = c-d*depth;
    var gap: f32 = r*r-dot(v,v);
    if (depth < r || gap < 0.0) { return 10000.0; }
    return depth-sqrt(gap);
}
// Blend into the far span along the tangent before the projected minimum.
fn hang(z: f32) -> f32 { return 7.58-0.202*z+0.000291*(z*z-sq(max(0.0,z-89.0))); }
fn span(z: f32) -> f32 { return 5.371-0.051*z; }
// Nonuniform station spacing gives the nearest cabin time to pass the roof.
fn tramZ(i: f32) -> f32 {
    // Binary station offsets keep the wrapped phase identical at both endpoints.
    var station: f32 = (21627.0+21845.0*i)/65536.0;
    var s: f32 = fract(station-fract(uniforms.time));
    return -6.0+53.0*s+200.0*sq(sq(s));
}
// How far a cabin still is from the roof. Beyond the roof the same cabin goes
// on down the other half of the cable, at the same pace.
fn cabinAt(i: i32, part: f32) -> f32 {
    if (part < 0.5) { return tramZ(f32(i)); }
    var s: f32 = fract(0.2252018-(21627.0+21845.0*f32(i))/65536.0+fract(uniforms.time));
    return -6.0+53.0*s+200.0*sq(sq(s));
}

// The cable from every side. It is a straight line near the point where the
// ray passes it.
fn cable(eye: vec3f, d: vec3f, behind: vec4f) -> vec4f {
    var hit: vec4f = behind;
    for (var i: i32 = 0; i < 2; i++) {
        var side: f32 = 1.0-2.0*f32(i);
        var slope: f32 = d.x+0.051*side*d.z;
        if (abs(slope) < 0.0004) { slope = 0.0004*(2.0*step(0.0,slope)-1.0); }
        var far: f32 = 30.0;
        // Rounds 0 and 1 find the bundle, the last three its strands.
        for (var k: i32 = 0; k < 5; k++) {
            var n: f32 = 1.0;
            if (k > 1) { n = f32(k-2); }
            var entry: f32 = (5.371-0.051*side*eye.z-eye.x+n*0.157)/slope;
            var p: vec3f = eye+d*entry;
            if (k == 0) { far = clamp(side*p.z,0.0,247.0); }
            var steep: f32 = 0.202-0.000582*min(far,89.0);
            var delta: f32 = p.y-(hang(far)-0.079*n-steep*(side*p.z-far));
            var line: vec3f = vec3f(-0.051*side,-side*steep,1.0);
            var b: f32 = dot(d,line);
            var c: f32 = dot(line,line);
            var dist: f32 = (b*line.y*delta-c*d.y*delta)/max(0.000001,c-b*b);
            far = clamp(side*(p.z+(line.y*delta+dist*b)/c),0.0,247.0);
            dist += entry;
            var width: f32 = abs(delta*slope)/length(vec2f(slope,d.y+steep*side*d.z));
            var pixel: f32 = 0.83*dist*rigFov()/uniforms.resolution.y;
            if (k < 2) {
                if (k == 1 && (width > 0.4+pixel || dist < 0.0)) { break; }
                continue;
            }
            if (dist > hit.a || dist < 0.4 || far >= 247.0 || far <= 0.0) { continue; }
            var alpha: f32 = (1.0-smoothstep(0.026-pixel,0.026+pixel,width))*(1.0-smoothstep(124.0,216.0,far));
            var steel: vec3f = vec3f(0.004,0.011,0.018)+vec3f(0.043,0.13,0.201)*smoothstep(0.009,0.021,delta);
            steel = mix(steel,vec3f(0.026,0.107,0.151),smoothstep(20.0,172.0,dist));
            hit = vec4f(mix(hit.rgb,steel,alpha),hit.a);
        }
    }
    return hit;
}

// The mast on the roof that carries the cable, out of the picture of the shot.
fn mast(eye: vec3f, d: vec3f, behind: vec4f) -> vec4f {
    var rel: vec3f = vec3f(5.6,4.2,0.0)-eye;
    var near: f32 = dot(rel,d);
    if (dot(rel,rel)-near*near > 26.0 || near < -5.1) { return behind; }
    var best: f32 = 10000.0;
    for (var i: i32 = 0; i < 2; i++) {
        var side: f32 = 2.0*f32(i)-1.0;
        var foot: vec3f = vec3f(5.6+2.5*side,0.0,0.0);
        var head: vec3f = vec3f(5.6+2.0*side,8.3,0.0);
        best = min(best,thread(eye,d,foot,head,0.13));
        best = min(best,thread(eye,d,foot+vec3f(0.0,0.0,1.3),mix(foot,head,0.62),0.07));
        best = min(best,thread(eye,d,foot-vec3f(0.0,0.0,1.3),mix(foot,head,0.62),0.07));
    }
    best = min(best,thread(eye,d,vec3f(3.4,8.3,0.0),vec3f(7.8,8.3,0.0),0.15));
    best = min(best,thread(eye,d,vec3f(5.53,8.3,0.0),vec3f(5.53,7.5,0.0),0.09));
    if (best >= behind.a) { return behind; }
    var p: vec3f = eye+best*d;
    var wear: f32 = noise2((p.xy+vec2f(0.39,0.71)*p.z)*vec2f(19.0,8.1));
    var col: vec3f = vec3f(0.002,0.007,0.011)+vec3f(0.032,0.026,0.018)*sq(wear)+vec3f(0.027,0.067,0.111)*(0.23+wear)*smoothstep(-1.0,6.0,p.y);
    return vec4f(col,best);
}

fn cabin(p: vec3f, n: vec3f, localRay: vec3f, hw: f32, cells: f32, t: f32) -> vec3f {
    var x: f32 = p.x;
    if (abs(n.x) > 0.5) { x = p.z; }
    var u: f32 = (x / hw + 1.0) * 0.5;
    var y: f32 = p.y;
    var pane: f32 = fract(cells * u);
    var run: f32 = noise2(vec2f(x * 78.0, 5.8 * y));
    var bead: f32 = noise2(vec2f(x * 124.0, y * 82.0));
    var speck: f32 = 0.38 * run + 0.62 * bead;
    var wet: f32 = pow(speck, 6.5) * uniforms.rain * 0.61;
    var edge: f32 = bell(28.0 * (hw - abs(x)));

    var rimTint: vec3f = mix(vec3f(0.62, 0.055, 0.22), vec3f(0.065, 0.68, 1.18), u);
    if (n.x != 0.0) { rimTint = vec3f(0.62, 0.055, 0.22); }

    // Deep weathered wet crimson steel hull (lower panel)
    var rustVar: f32 = fbm(vec2f(x * 6.5, y * 7.5));
    var crimsonBody: vec3f = mix(vec3f(0.224, 0.003, 0.009), vec3f(0.71, 0.013, 0.019), sat(0.35 + 0.65 * rustVar));
    var col: vec3f = crimsonBody * (0.389 + 0.42 * sq(speck)) * (0.42 + 0.68 * abs(n.z));

    var seam: f32 = smoothstep(0.423, 0.489, abs(pane - 0.5));
    if (y > -0.24 && y < 0.85) {
        // Recessed warm cabin depth: dark shadowed lower seats, warm overhead ceiling light bar & handrails
        var depthShade: f32 = smoothstep(-0.24, 0.72, y);
        var seatSil: f32 = 1.0 - 0.68 * (1.0 - smoothstep(-0.18, 0.18, y + 0.14 * noise2(vec2f(x * 3.8, 1.7))));
        var walk: f32 = localRay.x;
        if (abs(n.x) > 0.5) { walk = localRay.z; }
        var along: f32 = max(0.24,-dot(localRay,n));
        var cabinX: f32 = x+0.913*walk/along;
        var cabinY: f32 = y+0.913*localRay.y/along;
        var post: f32 = fract(2.17*cabinX);
        var handrail: f32 = 1.0-0.916*bell(29.0*(post-0.53));
        var blind: f32 = smoothstep(0.021,0.284,abs(fract(cabinX*0.617)-0.5));
        var rail: f32 = 0.63*bell((cabinY-0.277)*87.0);
        var lengthTo: f32 = 0.317+0.083*hashCell(vec2i(vec2f(floor(2.17*cabinX),3.0)));
        var cable: f32 = post-0.761-0.049*(0.71-cabinY)*sin(t*3.0+floor(2.17*cabinX));
        var strap: f32 = bell(cable*35.0)*smoothstep(lengthTo,lengthTo+0.051,cabinY)*smoothstep(0.0,0.037,0.711-cabinY);
        var grip: f32 = length(vec2f(cable*0.46,cabinY-lengthTo));
        var ring: f32 = max(strap,bell((grip-0.044)*83.0));
        handrail *= (1.0-0.847*ring)*(1.0-rail)*(0.629+0.371*blind);
        var ceilingBar: f32 = bell((cabinY - 0.711) * 42.0);
        var cabinAmb: vec3f = vec3f(1.18, 0.62, 0.14) * (0.134 + 0.614 * depthShade) * seatSil * (0.38 + uniforms.windows);
        var cabinLamp: vec3f = vec3f(4.8, 3.1, 1.15) * ceilingBar * (0.55 + 0.65 * uniforms.windows);
        // Dark wet tinted glass reflection mixing over cabin interior
        var inside: vec3f = (cabinAmb + cabinLamp) * handrail * (0.68 + 0.42 * run);
        col = inside + rimTint * (0.049 + 0.95 * wet);
        seam = max(seam, bell(44.0 * (y - 0.60)));
    }

    var band: f32 = min(abs(y + 0.25), abs(y - 0.86));
    seam = max(seam, 1.0 - smoothstep(0.016, 0.038, band));
    seam = max(seam, step(0.90, abs(y)));
    seam = max(seam, abs(n.y));

    var frame: f32 = bell((abs(y) - 1.04) * 36.0) + bell((abs(x) - hw + 0.05) * 40.0);
    var darkSteel: vec3f = vec3f(0.012, 0.018, 0.025) + rimTint * (0.046 * edge + 0.85 * wet + 0.04 * speck);
    col = mix(col, darkSteel, seam);
    col += (vec3f(0.085, 0.19, 0.28) + rimTint * 0.086) * frame * (0.58 + 0.78 * run);
    col *= 0.34 + 0.66 * smoothstep(-1.20, -0.40, y);
    // Wet uniforms.neon sky highlight along curved upper roof shoulder
    col += vec3f(0.28, 1.08, 1.68) * bell((y - 1.12) * 72.0) * (0.38 + 0.55 * run);
    var rivet: f32 = bell((abs(pane-0.5)-0.372)*59.0)*bell((fract(4.03*y)-0.5)*9.3);
    var corner: f32 = bell((hw-abs(x)-0.085)*69.0);
    col *= 1.0-0.817*corner;
    col += vec3f(0.51,0.42,0.319)*rivet;
    col += rimTint * (0.38 * bell((band - 0.036) * 90.0) + 0.08 * edge + wet * 0.75);

    // Vivid glowing red corner tail marker lamps
    var tc: vec2f = vec2f(abs(x) - hw + 0.21, y + 1.01);
    var tail: f32 = max(abs(tc.x) - 0.13, abs(tc.y) - 0.042);
    col += vec3f(22.0, 0.08, 0.10) * (1.0 - smoothstep(-0.02, 0.016, tail) + 0.15 * exp(-10.5 * length(tc)));
    return col;
}

fn tram(eye: vec3f, d: vec3f, back: vec4f, t: f32, turned: f32) -> vec4f {
    var result: vec4f = back;
    if ((d.z < 0.01 || d.x < -0.272) && !moved) { return result; }
    var inv: vec3f = reciprocal(d);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i < 6; i++) {
        if (i > 2 && !moved) { break; }
        var part: f32 = f32(i/3);
        var far: f32 = cabinAt(i%3,part);
        var z: f32 = far;
        if (moved) {
            // At the mast one half hands the cabin over to the other.
            if (far < 0.0) { continue; }
            if (part != turned) { z = -far; }
        }
        if (z < eye.z-2.55 || far > 246.0) { continue; }
        var pivot: vec3f = vec3f(span(far)+0.144,hang(far)-0.081,z);
        var body: vec3f = pivot+vec3f(0.123*sin(3.0*t+0.024*far),-3.463,0.0);
        var o: vec3f = eye-body;
        var ahead: f32 = max(0.0,-o.z/d.z);
        var closest: vec3f = o+d*ahead;
        if (abs(closest.x) > 1.86+abs(d.x/d.z)*2.49 || abs(closest.y-0.873) > 3.077+abs(d.y/d.z)*2.49) { continue; }
        var turnA: f32 = (-0.021+0.042*sin(2.0*t+far*0.021))*(1.0-2.0*turned);
        var dir: vec2f = turn(d.xz,turnA);
        var pos: vec2f = turn(o.xz,turnA);
        var localRay: vec3f = vec3f(dir.x,d.y,dir.y);
        var localEye: vec3f = vec3f(pos.x,o.y,pos.y);
        var h: vec4f = slab(localEye,reciprocal(localRay),vec3f(1.143,1.169,1.861));
        var dist: f32 = h.a;
        var col: vec3f = vec3f(0.0);
        if (dist < result.a) {
            var p: vec3f = localEye+localRay*dist;
            var n: vec3f = h.xyz;
            var hw: f32 = 1.143;
            var cells: f32 = 4.0;
            if (abs(n.x) > 0.5) { hw = 1.861; cells = 7.0; }
            col = cabin(p,n,localRay,hw,cells,t);
        }
        // Separate convex wheelhouse, drip cap and undercarriage.
        var frameInv: vec3f = reciprocal(localRay);
        var cap: vec4f = slab(localEye-vec3f(0.0,1.146,0.0),frameInv,vec3f(1.184,0.057,1.91));
        var belly: vec4f = slab(localEye+vec3f(0.0,1.191,0.0),frameInv,vec3f(1.076,0.083,1.739));
        var crown: vec4f = slab(localEye-vec3f(0.0,1.249,0.0),frameInv,vec3f(0.921,0.125,1.584));
        if (cap.a < dist) {
            dist = cap.a;
            var hp: vec3f = localEye+dist*localRay;
            var rim: f32 = bell((hp.y-1.187)*151.0);
            col = vec3f(0.008,0.017,0.031)+vec3f(0.137,0.514,0.75)*(rim+0.061)*noise2(hp.xz*36.0);
        }
        if (belly.a < dist) {
            dist = belly.a;
            var axle: vec3f = localEye+dist*localRay;
            col = vec3f(0.049,0.019,0.018)*sq(sin(21.0*axle.x+19.0*axle.z));
            if (belly.y > 0.5) {
                // The floor, for an eye in the cabin.
                col = vec3f(0.021,0.024,0.031)*(0.31+0.69*smoothstep(0.11,0.19,abs(fract(axle.x*3.7)-0.5)))*(0.4+0.6*noise2(axle.xz*9.0));
            }
        }
        if (crown.a < dist) {
            dist = crown.a;
            var panelPoint: vec3f = localEye+dist*localRay;
            var wetBand: f32 = bell((panelPoint.y-1.35)*64.3);
            col = (vec3f(0.012,0.039,0.052)+wetBand*vec3f(0.27,0.55,0.811))*(0.27+0.731*noise2(panelPoint.xz*43.71));
        }
        var support: f32 = 10000.0;
        if (closest.y > -1.431-abs(d.y/d.z)*1.43) {
            var beam: vec3f = pivot+vec3f(0.0,0.071,0.0);
            for (var j: i32 = 0; j < 2; j++) {
                var side: f32 = f32(j)*2.0-1.0;
                var top: vec3f = beam+vec3f(0.0,-0.15*side,0.738*side);
                var base: vec3f = body+vec3f(0.0,1.061,1.251*side);
                support = min(support,thread(eye,d,top,base,0.074));
                support = min(support,thread(eye,d,top,base+vec3f(0.534*side,0.0,0.0),0.051));
                support = min(support,thread(eye,d,base+vec3f(0.534*side,0.0,0.0),base+vec3f(-0.519*side,0.0,0.0),0.052));
                for (var k: i32 = 0; k < 6; k++) {
                    var stepY: f32 = f32(k)*0.139;
                    var start: vec3f = mix(base,top,stepY);
                    support = min(support,thread(eye,d,start,start+vec3f(0.534*(1.0-stepY)*side,0.0,0.0),0.021));
                }
                support = min(support,thread(eye,d,top,top+vec3f(0.0,-0.61,-0.726*side),0.049));
                support = min(support,thread(eye,d,beam,top,0.193));
                support = min(support,thread(eye,d,beam+vec3f(0.0,-0.173,0.0),base+vec3f(-0.51*side,0.12,0.0),0.082));
                support = min(support,thread(eye,d,top+vec3f(0.0,0.153,0.0),top+vec3f(0.0,-0.17,0.0),0.256));
                support = min(support,thread(eye,d,top,top+vec3f(0.049,0.0,0.0),0.198));
            }
            var roof: vec4f = slab(eye-body-vec3f(0.0,1.217,0.0),inv,vec3f(0.52,0.093,1.49));
            support = min(support,roof.a);
        }
        if (support < dist) {
            dist = support;
            var pp: vec3f = eye+d*dist-pivot;
            var wear: f32 = noise2((pp.xy+vec2f(0.39,0.71)*pp.z)*vec2f(19.0,8.1));
            var sky: f32 = smoothstep(-0.67,0.13,pp.y);
            col = vec3f(0.002,0.007,0.011)+vec3f(0.032,0.026,0.018)*sq(wear);
            col += vec3f(0.027,0.067,0.111)*sky*(0.23+wear);
        }
        if (dist < result.a) {
            var c: vec3f = mix(col,back.rgb,smoothstep(186.0,246.0,far));
            result = vec4f(c,dist);
        }
    }
    return result;
}
fn glints(p: vec2f, t: f32) -> vec3f {
    var uv: vec2f = p*2.113;
    var cell: vec2f = floor(uv);
    var start: f32 = hashCell(vec2i(cell));
    var rel: vec2f = fract(uv)-vec2f(0.5)-0.337*(vec2f(start,hashCell(vec2i(cell+vec2f(3.1,1.0))))-vec2f(0.5));
    var age: f32 = fract(3.0*fract(uniforms.time)+start);
    var r: f32 = length(rel);
    var dr: f32 = r-0.289*age;
    var ring: f32 = sin(128.9*dr)*bell(dr*11.7)*sq(sin(3.14159*age))*(1.0-smoothstep(0.289,0.33,r));
    var drop: f32 = bell(19.71*r)*bell(15.3*(age-0.154))*smoothstep(0.0,0.043,age);
    return vec3f(ring*rel/max(0.0001,r),drop);
}
fn rooftop(p: vec3f, d: vec3f, t: f32, kind: f32, turned: f32) -> vec3f {
    var q: vec2f = vec2f(p.x, p.z + 0.1391 * p.x);
    var splash: vec3f = glints(q, t) * uniforms.rain;
    var low: f32 = fbm(q * 2.1);
    var pebble: f32 = noise2(q * 28.0);
    var pore: f32 = noise2(q * 165.0);
    var bead: f32 = pow(pore, 5.5);

    // Rich contiguous glassy uniforms.rain puddles across riveted steel & dark concrete rooftop slab
    var water: f32 = smoothstep(0.394, 0.526, low + 0.23 * uniforms.rain - 0.19 + 0.136 * (pebble-0.5));
    var spray: vec3f = glints(q.yx*1.436+vec2f(0.89,3.61),t)*uniforms.rain;
    splash += 0.43*vec3f(spray.y,spray.x,spray.z);
    splash *= water;
    var micro: vec2f = vec2f(pebble - 0.52, pore - 0.52);
    var bump: vec2f = (micro * 0.23 + 0.091 * (vec2f(low) - vec2f(0.50))) * (1.0 - 0.79 * water) + splash.xy * 0.21;

    // Riveted industrial steel roof seam plates
    var joint: f32 = min(abs(fract(p.x * 1.134) - 0.5), abs(fract(q.y * 1.79) - 0.5));
    var line: f32 = 1.0 - smoothstep(0.003, 0.012, joint);
    var edge: f32 = bell(160.0 * (joint - 0.015))*pebble;
    var seam: f32 = 0.54 * line;
    bump.x += 0.16 * edge;

    var n: vec3f = normalize(vec3f(bump.x, 1.0, bump.y));
    var reflected: vec3f = reflect(d, n);
    var rx: f32 = reflected.x / max(reflected.z, 0.01);

    // Vivid saturated uniforms.neon-cyan, crimson tram tail & electric-magenta left-fan puddle reflections
    var cyanPool: f32 = bell((rx - 0.16) * 15.2) + 0.78 * bell((rx - 0.72) * 21.5);
    var crimsonPool: f32 = 0.21 * bell((rx - 0.45) * 19.5);
    var goldPool: f32 = 0.0;
    for (var i: i32 = 0; i < 3; i++) {
        var z: f32 = cabinAt(i,turned);
        if (z < 5.0 || z > 71.0) { continue; }
        var scale: f32 = smoothstep(5.0, 8.71, z) * (1.0 - smoothstep(19.0, 71.0, z));
        var closer: f32 = (span(z) - p.x) / max(z - p.z - 1.4, 0.3);
        var size: f32 = 0.021 + 0.28 / z;
        crimsonPool += scale * 1.35 * bell((abs(rx - closer) - 0.96 / z) / size);
        goldPool += scale * 0.85 * bell((rx - closer) / (size * 1.45));
    }
    var magentaPool: f32 = 1.15 * bell((rx + 0.32) * 12.8);

    var reflLight: vec3f = vec3f(0.012, 0.058, 0.105) * (0.23 + low + 0.38 * pore);
    reflLight += vec3f(0.025, 1.85, 2.75) * cyanPool;
    reflLight += vec3f(2.85, 0.045, 0.14) * crimsonPool;
    reflLight += vec3f(0.87, 0.28, 0.06) * goldPool * (0.45 + 0.55 * pebble);
    reflLight += vec3f(2.15, 0.018, 0.62) * magentaPool;

    var fres: f32 = 0.08 + 0.92 * pow(1.0 - sat(-dot(n, d)), 3.2);
    var wetConcrete: vec3f = vec3f(0.012, 0.018, 0.026) * (0.38 + low) * (0.42 + pebble);
    wetConcrete += vec3f(0.085, 0.042, 0.016) * sq(low) * pebble;
    var base: vec3f = mix(wetConcrete, reflLight * (0.231 + 0.86 * fres), sat(water * (0.32 + 0.56 * uniforms.neon) * (0.25 + 0.75 * uniforms.rain)));
    // Crisp bright concentric raindrop ring highlights inside puddles
    var rippleRing: f32 = sat(abs(splash.x) + abs(splash.y)) * water;
    base += (vec3f(0.14, 0.34, 0.44) + reflLight * 0.65) * (0.12 * bead + 0.24 * edge + 1.85 * splash.z + 0.43 * rippleRing);
    base *= (1.0 - seam) * (0.82 + 0.36 * pore);

    if (kind == 1.0) {
        // Dark wet weathered parapet coping top catching crimson/cyan rim reflections cleanly
        return base * (0.58 + 0.62 * pore);
    }

    var drain: vec2f = abs(q - vec2f(1.871, 4.109));
    if (drain.x < 0.361 && drain.y < 0.173) {
        var bars: f32 = smoothstep(0.26, 0.41, abs(fract(q.x * 15.0) - 0.5));
        if (drain.x > 0.336 || drain.y > 0.147) { bars = 1.0; }
        base *= 0.010 + 0.44 * bars;
    }
    return base;
}

fn curb(x: f32, y: f32) -> vec3f {
    // Concrete vertical inner parapet face with 3 tight dark rubber conduit cables pinned by steel clamps
    var grit: f32 = fbm(vec2f(x, y) * vec2f(14.0, 18.0));
    var rainStreak: f32 = noise2(vec2f(x, y) * vec2f(85.0, 6.5));
    var cableBand: f32 = step(0.021,y)*step(y,0.163);
    var profile: f32 = 2.0*fract((y-0.021)/0.071)-1.0;
    var pipe: f32 = abs(profile)*0.5;
    var cableMask: f32 = (1.0 - smoothstep(0.32, 0.49, pipe)) * cableBand;
    var cableSpec: f32 = bell((profile-0.49)*3.57)*cableMask*(0.137+0.47*sq(rainStreak));
    var clampBracket: f32 = smoothstep(0.46, 0.485, abs(fract(x * 1.16) - 0.5)) * step(0.01, y) * step(y, 0.22);

    var concrete: vec3f = vec3f(0.018, 0.025, 0.034) * (0.137 + 1.63 * grit) * (0.28 + 1.14 * rainStreak);
    // Warm uniforms.neon crimson/cyan bounce along wet parapet rim
    var chip: f32 = noise2(vec2f(x, y)*103.73);
    var topRim: f32 = exp(-abs(y+0.034*chip-0.343)*86.0)*(0.17+1.63*chip);
    var bounceCol: vec3f = mix(vec3f(1.65, 0.06, 0.26), vec3f(0.06, 1.35, 1.95), smoothstep(-0.8, 1.8, x));
    concrete += bounceCol * (0.053 * rainStreak * chip + 0.193 * topRim) * (0.35 + 0.65 * uniforms.rain);
    // Dark glossy conduit cables and steel saddle clamps
    var cableCol: vec3f = vec3f(0.008, 0.011, 0.016) + (vec3f(0.18, 0.42, 0.56) + bounceCol * 0.25) * cableSpec;
    var outCol: vec3f = mix(concrete, cableCol, cableMask * 0.92);
    outCol = mix(outCol, vec3f(0.065, 0.088, 0.115) * (0.4 + 0.6 * grit) + bounceCol * (0.019+0.34*chip), clampBracket);
    outCol *= 0.24 + 0.76 * smoothstep(-0.02, 0.28, y);
    return outCol;
}

// The whole roof with its parapet all around, for an eye anywhere.
fn terrace(eye: vec3f, d: vec3f, t: f32, turned: f32) -> vec4f {
    var none: vec4f = vec4f(0.0,0.0,0.0,1000.0);
    var outer: vec4f = yard(eye,d,0.231);
    if (outer.x >= outer.y || outer.y <= 0.0) { return none; }
    if (outer.x > 0.0 && eye.y+d.y*outer.x < 0.341) { return none; }
    var inner: vec4f = yard(eye,d,0.0);
    var well: bool = inner.x < inner.y && inner.y > 0.0;
    // First where the ray meets the ledge or the floor. Both are shaded at one place.
    var dist: f32 = -1.0;
    var kind: f32 = 0.0;
    if (d.y < 0.0) {
        var cope: f32 = (0.341-eye.y)/d.y;
        if (cope > max(0.0,outer.x) && cope < outer.y && (!well || cope < inner.x || cope > inner.y)) {
            dist = cope;
            kind = 1.0;
        }
    }
    if (kind < 0.5) {
        if (!well) { return none; }
        var p: vec3f = eye+inner.y*d;
        if (p.y > 0.341) { return none; }
        if (p.y > 0.0) {
            var x: f32 = p.x;
            if (inner.w > 2.5) { x = p.z; }
            return vec4f(curb(x,p.y),inner.y);
        }
        dist = -eye.y/d.y;
    }
    return vec4f(rooftop(eye+dist*d,d,t,kind,turned),dist);
}


fn exhaust(eye: vec3f, d: vec3f, back: vec4f, t: f32) -> vec4f {
    if (d.x > 0.33 && !moved) { return back; }
    var hit: vec4f = back;
    var pipeEnd: f32 = 0.641;
    if (moved) {
        var rel: vec3f = vec3f(-2.7,0.8,1.9)-eye;
        var near: f32 = dot(rel,d);
        if (dot(rel,rel)-near*near > 11.0 || near < -3.4) { return back; }
        pipeEnd = 0.641*(1.0-viewShift);
    }
    var center: vec3f = vec3f(-3.074,1.403,2.139);
    var n: vec3f = normalize(vec3f(0.261,0.936,-0.414));
    var u: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),n));
    var v: vec3f = cross(n,u);
    var p: vec3f = eye-center;
    var dp: f32 = dot(p,n);
    var ds: f32 = dot(d,n);
    if (ds > -0.0001 && !moved) { return hit; }
    var z: f32 = -dp/ds;
    var local: vec3f = p+z*d;
    var q: vec2f = vec2f(dot(local,u),dot(local,v));
    var r: f32 = length(q);
    if (ds < -0.0001 && r < 1.109 && z > 0.0 && z < hit.a) {
        var theta: f32 = atan2(q.y,q.x+0.000001);
        var dirt: f32 = noise2(q*62.18);
        var fleck: f32 = noise2(q*212.7);
        var rainDrop: f32 = smoothstep(0.73,0.964,fleck)*uniforms.rain;
        var tint: vec3f = mix(vec3f(0.175,0.591,1.027),vec3f(1.913,0.011,0.391),smoothstep(-1.09,0.261,q.x+0.33*q.y));
        var rim: vec3f = tint*(0.053+dirt*0.096+0.728*rainDrop);
        var steel: vec3f = vec3f(0.024,0.028,0.039)*(dirt+fleck)+rim;
        var bolt: f32 = abs(fract(4.7746483*theta)-0.5);
        if (abs(r-1.061) < 0.024 && bolt < 0.098) { steel *= 0.083+sq(bolt*9.0); }
        steel += tint*(0.17+0.331*dirt)*(bell((r-1.007)*187.1)+bell((r-1.098)*271.0));
        if (r < 0.992) {
            var dist: f32 = (-0.104-dp)/ds;
            var a: vec3f = p+dist*d;
            var rotor: vec2f = vec2f(dot(a,u),dot(a,v));
            var rr: f32 = length(rotor);
            var phi: f32 = atan2(rotor.y,rotor.x+0.000001);
            var w: f32 = fract(1.1140846*phi+6.0*fract(uniforms.time)-0.419*rr);
            var vane: f32 = smoothstep(0.013,0.056,w)*(1.0-smoothstep(0.667,0.771,w));
            var spec: f32 = bell((w-0.292+0.18*cos(phi*2.0))*5.7);
            var light: f32 = 0.096+0.84*sq(cos(2.0*phi+0.414));
            var blade: vec3f = vec3f(1.33,0.002,0.243)*uniforms.neon*light*(0.034+vane*(0.14+4.17*spec));
            blade *= 0.174+0.951*fleck+0.701*dirt;
            blade += vec3f(2.317,0.733,1.047)*vane*spec*sq(sq(light))*0.227;
            if (rr > 0.961) { blade = rim*0.394; }
            // Perforated domed guard, with a separate surface above the rotor.
            var coverDepth: f32 = z+0.105*(1.0-r*r)/ds;
            var shield: vec3f = p+coverDepth*d;
            var crown: vec2f = vec2f(dot(shield,u),dot(shield,v));
            coverDepth = z+0.105*(1.0-dot(crown,crown))/ds;
            shield = p+coverDepth*d;
            crown = vec2f(dot(shield,u),dot(shield,v));
            var radialDist: f32 = length(crown);
            var angle: f32 = atan2(crown.y,crown.x+0.000001);
            var circle: f32 = abs(fract(14.21*radialDist)-0.5)/14.21;
            var spoke: f32 = radialDist*abs(sin(6.0*angle))/6.0;
            var cage: f32 = min(circle,spoke-0.005);
            var wire: f32 = 1.0-smoothstep(0.0031,0.0055,cage);
            var rod: vec3f = vec3f(0.004,0.007,0.009)+rim*(0.073+1.217*rainDrop+0.71*bell((cage-0.003)*1301.0));
            var bulb: f32 = exp(-36.0*abs(r-0.819));
            var edgeGlow: f32 = sq(0.5+0.5*cos(3.0*phi));
            blade += vec3f(2.361,0.026,0.363)*uniforms.neon*(0.143+0.29*edgeGlow)*bulb;
            blade *= (0.37+0.63*dirt)*(0.821+0.219*sin(0.917+rr*18.0));
            blade += vec3f(1.09,0.008,0.131)*uniforms.neon*exp(-3.7*rr)*sq(cos(phi*3.0));
            steel = mix(blade,rod,wire);
            if (radialDist < 0.122) { steel = rod+rim*(0.171+bell((radialDist-0.107)*183.0)); }
        }
        hit = vec4f(steel,z);
    }
    var radial: vec3f = p-n*dp;
    var secant: vec3f = d-n*ds;
    var len: f32 = max(0.0001,dot(secant,secant));
    var foot: f32 = -dot(radial,secant)/len;
    var nearest: vec3f = radial+foot*secant;
    var gap: f32 = sq(1.109)-dot(nearest,nearest);
    if (gap > 0.0) {
        var depth: f32 = foot-sqrt(gap/len);
        var h: f32 = dp+depth*ds;
        if (h < 0.0 && depth > 0.0 && depth < hit.a) {
            var m: vec3f = normalize(radial+depth*secant);
            var thetaSide: f32 = atan2(dot(m,v),dot(m,u)+0.000001);
            var drum: vec2f = vec2f(thetaSide,h);
            var bead: f32 = 0.63*noise2(drum*vec2f(119.371,6.1))+0.37*noise2(drum*171.3);
            var rib: f32 = bell((fract(h*2.15)-0.71)*37.19);
            var steel: vec3f = vec3f(0.021,0.047,0.079)*(0.166+0.86*bead);
            steel += vec3f(1.29,0.031,0.181)*pow(sat(m.x),8.0)*sq(bead)*0.367;
            var studs: f32 = bell((fract(thetaSide*8.912677)-0.5)*8.31)*rib;
            var panel: f32 = bell((fract(thetaSide*3.819718)-0.5)*18.0);
            steel += vec3f(0.17,0.199,0.273)*(0.13*panel+1.91*studs+0.21*rib)*bead;
            hit = vec4f(steel*(0.427+1.146*rib),depth);
        }
    }
    var housing: vec3f = eye-vec3f(-1.617,0.218,3.738);
    var mount: vec4f = slab(housing,reciprocal(d),vec3f(0.453,0.218,0.253));
    if (mount.a < hit.a) {
        var uvw: vec3f = housing+d*mount.a;
        var seam: f32 = bell((uvw.y-0.164)*81.63);
        var face: vec2f = uvw.xy;
        if (mount.y > 0.5) { face = uvw.xz; }
        if (abs(mount.x) > 0.5) { face = uvw.zy; }
        var wet: f32 = noise2(face*92.71);
        var bolt: f32 = bell((abs(uvw.x)-0.416)*49.61)*bell((abs(uvw.z)-0.209)*53.81);
        var louver: f32 = smoothstep(0.14,0.39,abs(fract(uvw.y*25.6)-0.5));
        var patina: vec3f = mix(vec3f(0.216,0.073,0.021),vec3f(0.019,0.17,0.253),wet)*(0.17+noise2(face*16.91));
        var material: vec3f = patina*(1.0-0.881*seam)*(0.07+0.62*mount.y+0.31*louver+5.71*bolt);
        var edge: f32 = max(abs(uvw.x)/0.453,abs(uvw.z)/0.253);
        var rim: f32 = bell((edge-0.946)*37.0);
        var diode: f32 = bell((face.x+0.072)*52.0)*bell((face.y-0.117)*91.0);
        var shine: f32 = pow(wet,5.0);
        material += vec3f(0.14,0.63,1.391)*mount.y*(0.43*rim*wet+0.47*shine);
        material += vec3f(3.19,0.014,0.103)*diode*max(-mount.z,0.0);
        hit = vec4f(material,mount.a);
    }
    {
        var inv: vec3f = reciprocal(d);
        var mid: vec3f = (vec3f(-2.18,0.19,1.93)-eye)*inv;
        var ext: vec3f = abs(inv)*vec3f(1.13,0.23,1.96);
        var lo: vec3f = mid-ext;
        var hi: vec3f = mid+ext;
        if (max(max(lo.x,lo.y),max(lo.z,0.0)) > min(min(hi.x,hi.y),min(hi.z,hit.a))) { return hit; }
    }
    for (var i: i32 = 0; i < 3; i++) {
        var j: f32 = f32(i);
        var radius: f32 = 0.121-0.034*j;
        var start: vec3f = vec3f(-1.516+0.184*j,0.251-0.036*j,pipeEnd);
        var end: vec3f = vec3f(start.x,start.y,3.369+0.143*j);
        var radiusTurn: f32 = 0.243+0.018*j;
        var elbow: vec3f = end-vec3f(0.0,0.0,radiusTurn);
        var depth: f32 = thread(eye,d,start,elbow,radius);
        for (var k: i32 = 1; k <= 5; k++) {
            var arc: f32 = f32(k)*0.314159265;
            var nextP: vec3f = end+radiusTurn*vec3f(cos(arc)-1.0,0.0,sin(arc)-1.0);
            depth = min(depth,thread(eye,d,elbow,nextP,radius));
            elbow = nextP;
        }
        depth = min(depth,thread(eye,d,elbow,end-vec3f(1.674,0.0,0.0),radius));
        if (depth < hit.a) {
            var point: vec3f = eye+depth*d;
            var curve: vec2f = max(point.xz-end.xz+vec2f(radiusTurn),vec2f(0.0));
            var wave: f32 = (length(curve)-radiusTurn)/radius;
            var h: f32 = point.z;
            if (point.x < end.x-radius) { h = point.x; }
            var groove: f32 = abs(fract(h*1.396)-0.5);
            var band: f32 = 0.13+0.63*smoothstep(0.081,0.126,groove)+bell((groove-0.041)*113.0);
            wave += 0.067*(noise2(point.xz*141.41)-0.5);
            var shine: vec3f = vec3f(1.741,0.031,0.283)*bell((wave+0.571)*9.381)+vec3f(0.039,0.561,0.971)*bell((wave-0.411)*7.14);
            hit = vec4f((vec3f(0.012,0.026,0.039)+shine*uniforms.neon+0.34*vec3f(pow(noise2(point.xz*153.1),4.0)))*band,depth);
        }
    }
    return hit;
}
fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    let f = textureSampleLevel(vaporTex,fieldSampler,(coord+vec2f(0.5))/520.0,0.0);
    return mix(f.xz,f.yw,fract(q.z));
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
fn haze(d: vec3f, hit: vec4f, uv: vec2f, highway: f32) -> vec3f {
    var path: vec4f = clamp((vec4f(hit.a)-vec4f(12.0,58.0,150.0,334.0))/vec4f(46.0,92.0,184.0,368.0),vec4f(0.0),vec4f(1.0));
    var depth: f32 = dot(path*vec4f(0.83,0.81,0.78,0.41),column(uv));
    var hazeDepth: f32 = min(427.0,hit.a)*(0.00053+0.00121*uniforms.vapor)+depth*(0.376+1.123*uniforms.vapor);
    var fog: f32 = 1.0-exp(-hazeDepth);
    fog *= 1.0-0.52*highway;
    var low: f32 = 1.0-smoothstep(-0.38,0.27,d.y);
    var beam: f32 = bell((d.x/d.z-0.064)*8.7)*bell((d.y-0.087)*5.31);
    var tint: vec3f = mix(vec3f(0.022,0.158,0.249),vec3f(0.111,0.337,0.468),low);
    tint += vec3f(0.193,0.311,0.438)*beam;
    tint += vec3f(0.075,0.167,0.219)*smoothstep(0.231,0.937,depth);
    var clear: vec3f = hit.rgb*(1.0-0.928*fog);
    return clear+tint*fog;
}

// March the exhaust cone from the camera to the first solid surface.
fn steam(eye: vec3f, d: vec3f, dist: f32, color: vec3f, lean: f32) -> vec3f {
    if ((d.x > -0.031 || d.z < 0.001) && !moved) { return color; }
    var o: vec3f = eye-vec3f(-3.109,1.403,2.339);
    var e: vec3f = vec3f(o.x-0.537*o.y,o.y,o.z-0.51*lean*o.y);
    var r: vec3f = vec3f(d.x-0.537*d.y,d.y,d.z-0.51*lean*d.y);
    var inv: vec3f = reciprocal(r);
    var entry: vec3f = (-vec3f(1.83,0.18,1.83)-e)*inv;
    var exitPt: vec3f = (vec3f(1.83,4.5,1.83)-e)*inv;
    var lo: vec3f = min(entry,exitPt);
    var hi: vec3f = max(entry,exitPt);
    var front: f32 = max(max(0.12,lo.y),max(lo.x,lo.z));
    var rear: f32 = min(min(dist,hi.y),min(hi.x,hi.z));
    if (moved) {
        // The plume fills a round column, the corners of its box stay empty.
        var a: f32 = max(0.00001,dot(r.xz,r.xz));
        var b: f32 = dot(e.xz,r.xz)/a;
        var c: f32 = b*b-(dot(e.xz,e.xz)-3.35)/a;
        if (c <= 0.0) { return color; }
        var turned: f32 = viewShift;
        front = mix(front,max(front,-b-sqrt(c)),turned);
        rear = mix(rear,min(rear,-b+sqrt(c)),turned);
    }
    var dh: f32 = (rear-front)/13.0;
    if (dh < 0.001) { return color; }
    var u: f32 = fract(uniforms.time);
    var sum: f32 = 0.0;
    var sun: f32 = 0.0;
    for (var i: i32 = 0; i<13; i++) {
        var p: vec3f = e+r*(front+(f32(i)+0.5)*dh);
        if (p.y < -0.18 || p.y > 4.5) { continue; }
        var h: f32 = max(0.0,p.y);
        var q: vec3f = p*vec3f(0.271,0.214,0.272);
        var g: vec2f = volumeAt(q-vec3f(0.0,u,0.0));
        // Far from the wandering core nothing is left to see.
        var curl: f32 = 0.237*g.x+0.0071*g.y;
        var a: vec2f = volumeAt(q*3.31+vec3f(curl)-vec3f(0.0,3.0*u,u));
        var radial: vec2f = p.xz+vec2f(1.83*g.x-0.915,1.14*a.x-0.57);
        var envelope: f32 = bell(length(radial)/(0.457+0.149*h))*smoothstep(-0.18,0.22,p.y);
        var density: f32 = smoothstep(0.367,0.677,0.541*g.x+0.459*a.x+0.0161*a.y);
        var rho: f32 = envelope*density*dh*exp(-0.457*h)*(1.0-smoothstep(1.29,1.83,length(p.xz)))*(1.0-smoothstep(2.71,4.5,h));
        sun += rho*sat(0.52+0.137*g.y+0.08*a.y);
        sum += rho;
    }
    var glow: vec3f = vec3f(1.39,0.075,0.361)*(0.41+uniforms.neon);
    var rim: vec3f = vec3f(0.531,0.30,0.48)*sun;
    var fade: f32 = smoothstep(0.031,0.281,-d.x);
    if (moved) {
        // The second fan, behind the shot, comes with the first degrees.
        fade = mix(fade*step(0.0,lean),1.0,viewShift);
    }
    return mix(color,glow,(1.0-exp(-3.61*sum*uniforms.vapor))*fade)+rim*uniforms.vapor*fade;
}
// The shot and the roof from everywhere, with the city, the cable and both fans.
// Both go one way, so that every part is asked at one place.
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    camPhase = tau();
    baseEye = camera();
    var t: f32 = camPhase;
    var eye: vec3f = station();
    var ray: vec3f = gaze(uv);
    var city: vec4f = textureLoad(cityTex,vec2i(uv*vec2f(textureDimensions(cityTex,0))),0);
    var back: f32 = 0.0;
    if (moved) {
        var around: vec4f = yard(eye,vec3f(0.0,0.0,1.0),0.231);
        var within: bool = around.x < 0.0 && around.y > 0.0;
        var inside: vec4f = yard(eye,vec3f(0.0,0.0,1.0),0.0);
        var curbed: bool = eye.y < 0.341 && !(inside.x < 0.0 && inside.y > 0.0);
        // One dark tone inside the towers and in the roof.
        if (city.a == 0.0 || (within && (eye.y < 0.0 || curbed))) { return vec4f(0.004,0.006,0.009,0.0); }
        back = 1.0-step(0.0,ray.z);
        eye = faced(eye,back);
        ray = faced(ray,back);
        ray = vec3f(ray.xy,max(0.00001,ray.z));
    }
    var roadDepth: f32 = -city.a;
    var hit: vec4f = vec4f(city.rgb,abs(city.a));
    var roof: vec4f = terrace(eye,ray,t,back);
    // In the shot the roof covers all behind it. The free view compares depths.
    var open: bool = moved || roof.a > 991.0;
    if (!open || (moved && roof.a < hit.a)) { hit = roof; }
    var own: bool = false;
    if (moved) {
        hit = mast(eye,ray,hit);
        own = hit.a < abs(city.a);
    }
    if (open) {
        var solid: f32 = hit.a;
        hit = tram(eye,ray,hit,t,back);
        var highway: f32 = 0.0;
        if (hit.a == roadDepth) { highway = 1.0; }
        var mistDepth: f32 = hit.a;
        // Near things on the roof stay clear of the haze, as in the shot.
        if (own && hit.a == solid) { mistDepth = hit.a*smoothstep(8.0,24.0,hit.a)*viewShift; }
        hit = vec4f(haze(ray,vec4f(hit.rgb,mistDepth),uv,highway),hit.a);
        hit = cable(eye,ray,hit);
    }
    // The second fan stands behind the shot. Direct3D would write out a loop
    // whose length it knows.
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i < 2; i++) {
        if (i == 1 && !moved) { break; }
        var fan: vec4f = exhaust(faced(eye,f32(i)),faced(ray,f32(i)),hit,t);
        if (fan.a < hit.a) {
            if (moved && fan.a > 9.0) { fan = vec4f(haze(ray,vec4f(fan.rgb,fan.a*smoothstep(8.0,24.0,fan.a)),uv,0.0),fan.a); }
            hit = fan;
        }
    }
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i < 2; i++) {
        if (i == 1 && !moved) { break; }
        // The wind carries both plumes the same way.
        var lean: f32 = 1.0-2.0*abs(f32(i)-back);
        hit = vec4f(steam(faced(eye,f32(i)),faced(ray,f32(i)),hit.a,hit.rgb,lean),hit.a);
    }
    return hit;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
