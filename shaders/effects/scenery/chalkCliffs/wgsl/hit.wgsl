// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    surf: f32,
    sunlight: f32,
    chalk: f32,
    turf: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var wallTex: texture_2d<f32>;
@group(0) @binding(2) var archTex: texture_2d<f32>;
@group(0) @binding(3) var shingleTex: texture_2d<f32>;
@group(0) @binding(4) var waveTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 48.0;
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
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

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hash21(vec2i(i)),hash21(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hash21(vec2i(i+vec2f(0.0,1.0))),hash21(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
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

fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(vec2i(vec2f(i.x,y0))),hash21(vec2i(vec2f(i.x+1.0,y0))),u.x),
               mix(hash21(vec2i(vec2f(i.x,y1))),hash21(vec2i(vec2f(i.x+1.0,y1))),u.x),u.y);
}


fn alongNoise(p: vec2f, cycles: f32) -> f32 {
    return mappedNoise(p*(cycles/PERIOD_Z),cycles);
}
fn cove(z: f32) -> f32 { return wrapMod(z+9.0,PERIOD_Z)-24.0; }
fn strata(p: vec3f) -> f32 {
    var z: f32 = TAU*(p.z/PERIOD_Z);
    return p.y+0.187*sin(z*2.0+0.241*p.x)+0.016*p.x+0.056*sin(0.91*p.x+3.0*z);
}
fn inshore(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 0.17+0.89*sin(3.0*a-1.1)+1.11*sin(2.0*a+0.13)-1.171*bell(0.61*(cove(z)-13.0))-3.971*bell(0.41*(cove(z)+10.5));
}
fn wallAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(wallTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(wallTex,i,0),textureLoad(wallTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(wallTex,i+vec2i(0,1),0),textureLoad(wallTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn archAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(archTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(archTex,i,0),textureLoad(archTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(archTex,i+vec2i(0,1),0),textureLoad(archTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn shingleAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(shingleTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(shingleTex,i,0),textureLoad(shingleTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(shingleTex,i+vec2i(0,1),0),textureLoad(shingleTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn waveAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(waveTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(waveTex,i,0),textureLoad(waveTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(waveTex,i+vec2i(0,1),0),textureLoad(waveTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn skyKey() -> vec3f { return normalize(vec3f(-0.831,0.401,-0.37)); }
fn camera() -> vec3f {
    var a: f32 = tau();
    return vec3f(-12.51-0.91*sin(a-0.591)+1.641*(uniforms.drift-0.5),4.23+0.293*sin(2.0*a)+2.13*(uniforms.altitude-0.5),PERIOD_Z*fract(uniforms.travel));
}
fn sight(uv: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var t: f32 = tau();
    var axis: vec3f = normalize(vec3f(0.419+0.083*sin(t-0.641)-0.099*(uniforms.drift-0.5),-0.044-0.029*sin(t)-0.121*(uniforms.altitude-0.5),1.0));
    var right: vec3f = normalize(vec3f(axis.z,0.0,-axis.x));
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.x*1.24,uniforms.resolution.y);
    return normalize(axis*0.973+p.x*right+p.y*cross(axis,right));
}
// The axes of the original shot, and the program view set upon them.
fn shot() -> mat3x3f {
    var t: f32 = tau();
    var axis: vec3f = normalize(vec3f(0.419+0.083*sin(t-0.641)-0.099*(uniforms.drift-0.5),-0.044-0.029*sin(t)-0.121*(uniforms.altitude-0.5),1.0));
    var right: vec3f = normalize(vec3f(axis.z,0.0,-axis.x));
    return mat3x3f(right,cross(axis,right),axis);
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (rigChanged()) {
        var axes: mat3x3f = shot();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.0);
        eye.z = wrapMod(eye.z,PERIOD_Z);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!rigChanged()) { return sight(uv); }
    var axes: mat3x3f = shot();
    var p: vec2f = rigFov()*(uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.x*1.24,uniforms.resolution.y);
    return rigDirection(normalize(axes[2]*0.973+p.x*axes[0]+p.y*axes[1]),axes[0],axes[1],axes[2]);
}

// The haze counts distance at the height of the original shot. The air
// thins out from there up to a higher eye.
fn reachOf(eye: vec3f, ray: vec3f, d: f32) -> f32 {
    if (!rigChanged()) { return d; }
    var lift: f32 = max(0.0,eye.y-camera().y);
    var thin: f32 = exp(-lift/6.0);
    if (-ray.y*d<0.001) { return d*thin; }
    return 6.0*(exp(-max(0.0,lift+ray.y*d)/6.0)-thin)/(-ray.y)+max(0.0,d+lift/ray.y);
}

// Elevation and plan are sampled independently, so the front can
// project beyond a hollow foot. Half a turn puts the seam offshore.
fn fault(p: vec3f) -> vec4f {
    return wallAt(vec2f((p.y+1.0)/10.0,(fract(p.z/PERIOD_Z)*1536.0+1.0)/1538.0));
}
fn portal(p: vec3f) -> vec4f {
    return archAt((p.xy+vec2f(13.5,1.0))/vec2f(18.0,10.0));
}
fn coveFloor(p: vec2f) -> vec4f {
    return shingleAt(vec2f((p.x*24.0+272.0)/384.0,(fract(p.y/PERIOD_Z)*1152.0+1.0)/1154.0));
}
// A detached blade of chalk, battered flat on its exposed flank.
fn stack(p: vec3f) -> f32 {
    var y: f32 = clamp(p.y,0.0,5.871);
    var q: vec2f = vec2f(p.x+3.211-0.033*y,cove(p.z-7.811)+0.19*y);
    var d: f32 = length(q);
    if (d>2.71) { return d-2.17; }
    var v: vec2f = turn(q,0.691);
    var rib: f32 = max(abs(v.x+0.053*sin(3.11*y)),max(0.83*abs(v.y),dot(abs(v),vec2f(0.57,0.731))));
    var width: f32 = 0.717-0.091*y+0.113*sin(1.41*y)+0.119*noise2(2.71*p.xy);
    return max(rib-width,p.y-5.211-0.271*v.y+0.083*v.x);
}
fn roundMax(a: f32, b: f32, radius: f32) -> f32 {
    var u: f32 = max(radius-abs(a-b),0.0);
    return max(a,b)+u*u*(0.25/radius);
}
// Far behind the edge, where the original shot never looks, the dry
// valleys run out into rolling downs.
fn downs(p: vec3f) -> f32 {
    var a: f32 = p.z*(TAU/PERIOD_Z);
    return 8.87+0.79*sin(a+0.117*p.x)+0.61*sin(2.0*a-0.171*p.x+1.31)+0.33*sin(0.31*p.x-a);
}

fn land(p: vec3f) -> vec3f {
    var tile: vec4f = fault(p);
    var foot: f32 = p.x-tile.x;
    var scalp: f32 = tile.y+1.571*(1.0-exp(-0.481*max(0.0,foot)));
    if (foot>24.0 && rigChanged()) { scalp = mix(scalp,downs(p),smoothstep(24.0,43.0,foot)); }
    var face: f32 = roundMax(-foot,p.y-scalp,0.571);
    var tunnel: f32 = cove(p.z);
    var arch: f32 = abs(tunnel)-5.39;
    if (arch<1.0) {
        var f: vec4f = portal(p);
        var edge: f32 = f.x+0.073*sin(tunnel*2.11+1.17*p.y)+0.052*sin(tunnel*5.17+p.x);
        var cut: f32 = max(f.y-tunnel,tunnel-f.z);
        arch = roundMax(edge,cut,0.471);
    }
    if (foot>24.0 && rigChanged()) { arch += 0.4*(foot-24.0); }
    var rock: f32 = min(min(face,arch),stack(p));
    var apron: f32 = max(p.y-2.171,-p.x-7.97);
    if (apron<0.571) { apron = max(p.y-coveFloor(p.xz).x,-p.x-7.971); }
    return vec3f(rock,apron,arch);
}
fn depthAt(p: vec3f) -> f32 {
    var v: vec3f = land(p);
    return min(v.x,v.y);
}
fn wave(v: vec2f) -> vec4f {
    var uv: vec2f = (fract(v/vec2f(12.0,48.0))*vec2f(384.0,1536.0)+vec2f(1.0))/vec2f(386.0,1538.0);
    return waveAt(uv);
}
fn shoreRay(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    if (eye.x< -11.11 && ray.x<=0.0) { return limit; }
    var start: f32 = 0.011;
    if (eye.x< -11.11) { start = max(start,(-11.11-eye.x)/ray.x); }
    if (eye.y>11.13 && ray.y<0.0) { start = max(start,(11.12-eye.y)/ray.y); }
    var d: f32 = start;
    var last: f32 = d;
    var over: f32 = 9.0;
    var rounds: i32 = 142;
    if (rigChanged()) { rounds = 270; }
    for (var j: i32 = 0; j<270; j++) {
        if (j>=rounds) { break; }
        var p: vec3f = eye+d*ray;
        if (d>=limit || p.y>11.13 || p.y< -0.311) { return limit; }
        var gap: f32 = depthAt(p);
        over = gap;
        if (gap<0.0037+d*0.00021) {
            for (var i: i32 = 0; i<5; i++) {
                var middle: f32 = 0.5*(last+d);
                if (depthAt(eye+ray*middle)<0.0) { d = middle; } else { last = middle; }
            }
            return d;
        }
        last = d;
        d += max(0.029+0.0021*d,max(0.341*gap,-11.11-p.x));
    }
    // A long ray that still skims the downs has reached them.
    if (rigChanged() && over<0.31) { return d; }
    return limit;
}
fn shadeRay(p: vec3f, sun: vec3f) -> f32 {
    if (p.x< -10.93) { return 1.0; }
    var d: f32 = 0.091;
    var shade: f32 = 1.0;
    for (var j: i32 = 0; j<28; j++) {
        var q: vec3f = p+d*sun;
        if (q.x< -10.93 || q.y>11.13) { break; }
        var gap: f32 = depthAt(q);
        shade = min(shade,(gap+0.011)*14.1/d);
        if (shade<=0.001) { break; }
        d += max(0.081+0.071*d,0.57*gap);
    }
    return sat(shade);
}
fn rockNormal(p: vec3f, e: f32) -> vec3f {
    var dx: vec3f = vec3f(e,-e,-e);
    var dy: vec3f = dx.yxy;
    var dz: vec3f = dx.yyx;
    var dw: vec3f = dx.xxx;
    return normalize(dx*depthAt(p+dx)+dy*depthAt(p+dy)+dz*depthAt(p+dz)+dw*depthAt(p+dw)+vec3f(0.000001));
}
fn crossing(eye: vec3f, ray: vec3f) -> f32 {
    if (ray.y>=-0.003) { return 650.0; }
    var plane: f32 = eye.y/(-ray.y);
    if (plane>68.0) { return min(plane,650.0); }
    var halfSpan: f32 = 0.264/(-ray.y);
    var d: f32 = plane-halfSpan;
    var b: f32 = d;
    var stride: f32 = halfSpan/11.0;
    for (var i: i32 = 0; i<22; i++) {
        b += stride;
        var q: vec3f = eye+ray*b;
        if (wave(q.xz).x>q.y) { break; }
        d = b;
    }
    for (var k: i32 = 0; k<5; k++) {
        var a: f32 = 0.5*(b+d);
        var q: vec3f = eye+ray*a;
        if (wave(q.xz).x>q.y) { b = a; } else { d = a; }
    }
    return mix(0.5*(b+d),plane,smoothstep(36.0,68.0,plane));
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = station();
    var ray: vec3f = gaze(uv);
    var span: f32 = 53.131;
    if (rigChanged()) {
        // An eye in the rock or under the sea sees one dark tone.
        if (eye.y<0.03 || depthAt(eye)<0.0) { return vec4f(0.0,0.0,0.0,-1.0); }
        var lift: f32 = max(0.0,eye.y-camera().y);
        span *= exp(min(lift,7.0)/6.0);
        if (ray.y<0.0) { span = min(span,53.131+lift/(-ray.y)); }
    }
    var ocean: f32 = crossing(eye,ray);
    var limit: f32 = min(span,ocean);
    var d: f32 = shoreRay(eye,ray,limit);
    var p: vec3f = eye+d*ray;
    var sun: vec3f = skyKey();
    if (d<limit) {
        var n: vec3f = rockNormal(p,0.019+0.0017*d);
        var f: vec3f = land(p);
        var occlusion: f32 = 0.0;
        for (var k: i32 = 0; k<3; k++) {
            var h: f32 = 0.081+0.147*f32(k*k);
            occlusion += sat(depthAt(p+h*n)/h);
        }
        var ao: f32 = 0.17+0.83*sat(0.363*occlusion);
        var direct: f32 = shadeRay(p+0.033*n,sun)*sat(dot(n,sun));
        var tag: f32 = 1.0;
        if (f.y<f.x) { tag = 2.0; }
        if (tag<1.5 && abs(f.z-f.x)<0.0003) { tag = 3.0; }
        return vec4f(d,ao,direct,tag);
    }
    if (ocean>=649.0) { return vec4f(650.0,0.0,1.0,0.0); }
    p = eye+ocean*ray;
    if (reachOf(eye,ray,ocean)>54.0 || p.x< -14.371 || p.x>7.3) { return vec4f(ocean,4.0,1.0,0.0); }
    var shadow: f32 = shadeRay(p,sun);
    var shore: f32 = depthAt(vec3f(p.x,0.0,p.z));
    return vec4f(ocean,clamp(shore,0.0,4.0),shadow,0.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
