// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    steam: f32,
    minerals: f32,
    turquoise: f32,
    sunlight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var basinTex: texture_2d<f32>;
@group(0) @binding(2) var peaksTex: texture_2d<f32>;
@group(0) @binding(3) var cornersTex: texture_2d<f32>;
@group(0) @binding(4) var blockTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const TIER_SCALE: f32 = 3.08;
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

// The four corners of a cell at once. Direct3D copies this into every
// place that calls it.
fn hashCorners(x: vec2i, y: vec2i) -> vec4f {
    var h: vec4u = (vec4u(x.xyxy)*1597334677u) ^ (vec4u(y.xxyy)*3812015801u);
    h = (h ^ (h >> vec4u(16u)))*2246822519u;
    h = (h ^ (h >> vec4u(13u)))*3266489917u;
    return vec4f(h ^ (h >> vec4u(16u))) * 2.32830643654e-10;
}
fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    var v: vec4f = hashCorners(vec2i(vec2f(i.x,i.x+1.0)),vec2i(vec2f(i.y,i.y+1.0)));
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
}

fn sat(x: f32) -> f32 { return clamp(x,0.0,1.0); }
fn sq(x: f32) -> f32 { return x*x; }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    var v: vec4f = hashCorners(vec2i(vec2f(i.x,i.x+1.0)),vec2i(vec2f(y0,y1)));
    return mix(mix(v.x,v.y,u.x),mix(v.z,v.w,u.x),u.y);
}

fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    var q: vec2f = p;
    var r: f32 = repY;
    for (var i: i32 = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2f(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

fn fbm4(p: vec2f) -> f32 {
    var s: f32 = 0.0;
    var a: f32 = 0.5;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}



fn camera() -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var x: f32 = 0.62+(uniforms.drift-0.5)*2.37+0.163*sin(t*2.0);
    var y: f32 = 2.164+1.31*uniforms.altitude+0.171*cos(3.0*t);
    return vec3f(x,y,fract(uniforms.travel)*PERIOD_Z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var f: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.34);
    var pan: f32 = (uniforms.drift-0.5)*0.26-0.021+0.019*sin(2.0*t);
    var lift: f32 = -0.205+0.071*(uniforms.altitude-0.5)+0.011*cos(t);
    var aim: vec3f = normalize(vec3f(pan,lift,1.0));
    var u: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),aim));
    return normalize(0.923*aim+u*f.x+cross(aim,u)*f.y);
}

// The program view turns about a level frame at the heading of the shot.
// The tilt of the shot belongs to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (rigChanged()) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!rigChanged()) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

fn vertex(q: vec2i) -> vec2i { return vec2i(clamp(q.x,0,959),q.y%1024); }
fn terrainUV(p: vec2f) -> vec2f {
    var x: f32 = p.x-0.5*(min(p.x+5.625,0.0)+max(p.x-5.625,0.0));
    x -= (0.5-1.0/11.0)*(min(p.x+9.0,0.0)+max(p.x-9.0,0.0));
    return vec2f(clamp(x*(1024.0/24.0)+480.0,0.0,958.998),min(wrapMod(p.y*(1024.0/24.0),1024.0),1023.9999));
}
fn field(p: vec2f) -> vec4f {
    var q: vec2f = terrainUV(p);
    var b: vec2i = vec2i(floor(q));
    var f: vec2f = fract(q);
    var lo: vec4f = mix(textureLoad(basinTex,b,0),textureLoad(basinTex,vertex(b+vec2i(1,0)),0),f.x);
    var hi: vec4f = mix(textureLoad(basinTex,vertex(b+vec2i(0,1)),0),textureLoad(basinTex,vertex(b+vec2i(1)),0),f.x);
    return mix(lo,hi,f.y);
}

fn surfaceHeight(p: vec2f) -> f32 {
    var t: vec2f = terrainUV(p);
    var h: vec4f = textureLoad(cornersTex,vec2i(t),0);
    var f: vec2f = fract(t);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

// Use the upper envelope for air and the bare mineral floor for refracted rays.
fn trace(eye: vec3f, rd: vec3f, start: f32, maxD: f32, liquid: bool) -> f32 {
    var d: f32 = start;
    var dx: f32 = 1.0/max(abs(rd.x),0.000001);
    var along: f32 = rd.z;
    var farEdge: f32 = 1.0;
    var miss: f32 = 160.0;
    if (rigChanged()) {
        // Walk the cells in either direction.
        along = abs(rd.z);
        farEdge = step(0.0,rd.z);
        miss = 10000.0;
    }
    var dz: f32 = 1.0/max(along,0.000001);
    var nearEdge: f32 = step(0.0,rd.x);
    var invXZ: f32 = 1.0/max(0.1,max(abs(rd.x),along));
    var slope: f32 = min(0.0,rd.y)*invXZ;
    for (var i: i32 = 0; i < 640; i++) {
        var p: vec3f = eye+rd*d;
        if (d > maxD || (rd.y >= 0.0 && p.y > 3.25) || abs(p.x) > 50.6) { break; }
        var texel: vec2f = terrainUV(p.xz);
        var cell: vec2i = vec2i(texel*0.125);
        var high: f32 = 0.0;
        if (liquid) {
            var cap: vec4f = textureLoad(peaksTex,cell,0);
            var advance: f32 = 0.0;
            if (p.y+1.125*slope > cap.w) { advance = 1.125; }
            else if (p.y+0.375*slope > cap.z) { advance = 0.375; }
            else if (p.y+0.1875*slope > cap.y) { advance = 0.1875; }
            if (advance > 0.0) {
                d += advance*invXZ;
                continue;
            }
            high = cap.x;
        } else { high = textureLoad(blockTex,cell,0).y; }
        var ring: f32 = abs(f32(cell.x)-59.5);
        var mulX: f32 = 1.0+step(30.0,ring)+9.0*step(39.0,ring);
        var mulZ: f32 = 1.0;
        var edgeF: vec2f = fract(texel*0.125);
        var skip: f32 = 0.1875*min(abs(nearEdge-edgeF.x)*dx*mulX,abs(farEdge-edgeF.y)*dz*mulZ);
        if (p.y+skip*min(0.0,rd.y) > high) {
            d += skip+0.000013;
            continue;
        }
        var a: vec2f = fract(texel);
        var span: f32 = 0.0234375*min(abs(nearEdge-a.x)*dx*mulX,abs(farEdge-a.y)*dz*mulZ);
        var v: vec2f = vec2f(rd.x/mulX,rd.z/mulZ)/0.0234375;
        var h: vec4f = textureLoad(cornersTex,vec2i(texel),0);
        if (!liquid) {
            var vtx: vec2i = vec2i(texel);
            h = vec4f(textureLoad(basinTex,vtx,0).x,textureLoad(basinTex,vertex(vtx+vec2i(1,0)),0).x,
                     textureLoad(basinTex,vertex(vtx+vec2i(0,1)),0).x,textureLoad(basinTex,vertex(vtx+vec2i(1)),0).x);
        }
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
    return miss;
}



fn dawn() -> vec3f { return normalize(vec3f(-0.418,0.354,1.0)); }
fn overcast(ray: vec3f, t: f32) -> vec3f {
    var glow: f32 = exp(-3.1*length(ray-dawn()));
    var edge: f32 = exp(-6.71*abs(ray.y));
    var color: vec3f = mix(vec3f(0.097,0.169,0.326),vec3f(0.57,0.407,0.279),edge);
    color += vec3f(1.86,0.937,0.387)*glow;
    return color*(0.47+0.66*uniforms.sunlight);
}
// 0 in the original shot, 1 after the first degrees of a turn. Very wide
// and very tall pictures reach past the edges of the screen at rest.
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

// The ridges stand on a flat screen ahead. Past its edges they run back
// and forth around the horizon and close astern. The third value keeps the
// true bearing for the sun.
fn bearing(ray: vec3f) -> vec3f {
    if (!rigChanged()) {
        var q: vec2f = ray.xy/max(0.15,ray.z);
        return vec3f(q,q.x);
    }
    var a: f32 = atan2(ray.x,ray.z+0.000001*step(abs(ray.z),0.0000005));
    var side: f32 = 2.0*step(0.0,a)-1.0;
    var past: f32 = abs(a)-0.8203;
    var q: vec2f = ray.xy/max(0.15,ray.z);
    if (past<=0.0) { return vec3f(q,q.x); }
    var turn: f32 = past*1.386;
    var x: f32 = 1.0724-turn;
    if (turn>2.1448) { x = turn-3.2172; }
    return mix(vec3f(q,q.x),vec3f(side*x,1.4663*ray.y/max(0.0001,length(ray.xz)),side*(1.0724+2.15*past)),leaving());
}

// Beyond the springs the forest closes in, seen from above.
fn woods(p: vec3f, dist: f32) -> vec3f {
    var crown: f32 = noise2Z(p.xz*vec2f(0.93,1.0),24.0);
    var tip: f32 = noise2Z(p.xz*vec2f(3.7,3.5),84.0);
    var stand: f32 = noise2Z(p.xz*vec2f(0.11,0.125),3.0);
    var detail: f32 = mix(crown*0.55+tip*0.45,0.5,smoothstep(40.0,190.0,dist));
    var ground: vec3f = mix(vec3f(0.011,0.018,0.015),vec3f(0.071,0.079,0.037),sq(detail)*(0.5+0.9*stand));
    return ground*(0.6+0.9*uniforms.sunlight);
}

fn divide(ray: vec3f, eye: vec3f, t: f32) -> vec3f {
    var place: vec3f = bearing(ray);
    var uv: vec2f = place.xy;
    var sunspot: f32 = bell(2.87*(place.z+0.56));
    var sky: vec3f = overcast(ray,t);
    var driftUV: vec2f = vec2f(0.16*sin(t),0.084*cos(t));
    var stratus: vec2f = uv*vec2f(4.51,19.3)+driftUV;
    var cloud: f32 = 0.0;
    // Direct3D would write out a loop whose length it knows.
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        var at: vec2f = stratus;
        if (i==1) {
            if (!rigChanged() || uv.y<=0.5) { break; }
            // Overhead the bank of cloud lies flat above the valley.
            at = ray.xz/max(0.05,ray.y)*vec2f(4.1,6.7)+driftUV;
        }
        var bank: f32 = fbm4(at+vec2f(0.16*fbm4(at*2.4)));
        if (i==0) { cloud = bank; } else { cloud = mix(cloud,bank,leaving()*smoothstep(0.5,1.1,uv.y)); }
    }
    sky *= 0.736+0.247*smoothstep(0.17,0.73,cloud);
    if (uv.y > 0.46) { return sky; }
    var color: vec3f = sky;
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i < 6; i++) {
        var k: f32 = f32(i);
        var x: f32 = uv.x+0.00074*eye.x*sq(k)+0.0014*k*sin(t);
        var h: f32 = uv.y;
        var valley: f32 = abs(x-0.117*sin(k*4.92));
        var side: f32 = smoothstep(0.01,0.76,valley);
        var shoulder: f32 = mix(0.134-0.036*k,0.153-0.021*k,side);
        shoulder += (0.038+0.039*cos(1.1+k*3.31))*side;
        var s: f32 = fbm4(vec2f(3.71*x,7.1*k));
        var edge: f32 = shoulder+0.187*(s-0.54)+0.024*cos(11.3*x+3.07*k);
        if (h > edge+0.171) { continue; }
        var haze: f32 = 0.003+0.612*exp(-0.87*k);
        var rise: f32 = 1.0-smoothstep(-0.01,0.16,h-edge+0.131);
        var air: vec3f = mix(vec3f(0.31,0.279,0.253),vec3f(0.639,0.398,0.226),sunspot);
        var wood: f32 = fbm4(vec2f(34.0*x+17.71*k,h*23.41));
        var ravine: f32 = fbm4(vec2f(x*12.11+0.93*k,11.21*h+1.8*s));
        var ground: vec3f = mix(vec3f(0.011,0.018,0.015),vec3f(0.044,0.051,0.028),sq(sat(wood+0.52*ravine-0.17)));
        ground *= (0.21+1.74*sq(sat(1.21*ravine)))*(0.71+0.69*noise2(vec2f(731.9*x,224.0*h)));
        var mist: vec3f = air*(haze+0.112*rise*(1.0-0.187*k));
        if (h < edge) { color = ground+mist; }
        if (k < 1.0 || h < edge-0.29) { continue; }
        // Each row has an independent pitch and canopy. Branch tiers
        // broaden downward, with irregular drooping edges in backlight.
        for (var j: i32 = 0; j < 5; j++) {
            var lane: f32 = f32(j);
            var tall: f32 = (0.0051+0.0031*sq(k))*(0.57+0.106*lane);
            var pitch: f32 = tall*(0.239+0.018*lane);
            var xx: f32 = x/pitch+34.7*k+3.21*lane+0.093*s+0.041*sin(119.1*x);
            var id: f32 = floor(xx);
            var seed: f32 = hash21(vec2i(vec2f(id,k*13.0+lane)));
            var grove: f32 = noise2(vec2f(0.187*id+71.47*k,42.69*lane));
            if (seed < 0.005+0.36*sq(1.0-grove)) { continue; }
            var angle: f32 = hash21(vec2i(vec2f(id+18.0,k*31.0+lane)));
            var base: f32 = edge+(seed-0.51)*tall*0.52-lane*0.049-0.037*lane*hash21(vec2i(vec2f(floor(id/4.0),k+31.0)));
            var height: f32 = tall*(0.27+0.773*angle+0.52*grove);
            var y: f32 = (h-base)/height;
            if (y < 0.0 || y > 1.0) { continue; }
            var r: f32 = (fract(xx)-0.5+(angle-0.5)*0.23+0.071*y*(0.5-seed))*pitch/height;
            var level: f32 = y*(7.1+4.1*angle)+seed+abs(r)*3.74;
            var bristle: f32 = noise2(vec2f(93.1*r+37.1*id,46.1*y+seed));
            var fringe: f32 = 0.29*(1.0-y)*(0.69+0.42*fract(level)+0.54*(bristle-0.29));
            var width: f32 = max(0.007*sqrt(1.0-y),fringe*smoothstep(0.02,0.117,y));
            if (abs(r) >= width) { continue; }
            var limb: f32 = sat(0.46-3.51*r+0.26*y);
            var needles: f32 = (0.18+0.74*bristle)*sq(limb)*(0.41+0.89*fract(level));
            var spruce: vec3f = vec3f(0.005,0.008,0.009)+vec3f(0.086,0.073,0.021)*needles*(0.39+seed);
            color = mix(color,spruce+mist*(1.0-0.069*lane),smoothstep(0.0,0.29,y));
        }
    }
    var valleyFog: f32 = bell(7.4*(uv.y+0.041))*bell(1.73*uv.x);
    var low: f32 = bell(16.4*(uv.y+0.072));
    var air: vec3f = mix(vec3f(0.237,0.227,0.224),vec3f(0.611,0.423,0.28),sunspot);
    return mix(color,air,(0.321*valleyFog+0.139*low)*(0.63+0.69*cloud));
}

// What lies behind the terraces: the ridges, and for a high eye the woods
// between them and the springs.
fn beyond(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var above: f32 = 0.0;
    if (rigChanged()) { above = smoothstep(3.6,9.0,eye.y)*smoothstep(0.0,0.07,-ray.y); }
    var color: vec3f = vec3f(0.0);
    if (above<1.0) { color = divide(ray,eye,t); }
    if (above>0.0) {
        var dist: f32 = (eye.y-1.0)/max(0.004,-ray.y);
        var low: f32 = 1.0-smoothstep(0.03,0.36,-ray.y);
        var air: vec3f = mix(vec3f(0.237,0.227,0.224),vec3f(0.611,0.423,0.28),low*bell(2.87*(bearing(ray).z+0.56)));
        air = mix(vec3f(0.119,0.138,0.139),air,low);
        color = mix(color,mix(woods(eye+ray*dist,dist),air,1.0-exp(-0.0057*dist)),above);
    }
    return color;
}

fn shadeTerrace(p: vec3f, eye: vec3f, ray: vec3f, zScroll: f32, t: f32, sunDir: vec3f) -> vec3f {
    var pzLin: f32 = p.z + zScroll;
    var minAmt: f32 = sat(uniforms.minerals);
    var turqAmt: f32 = sat(uniforms.turquoise);
    var sunAmt: f32 = 0.58 + 0.64 * sat(uniforms.sunlight);
    var dist: f32 = length(p - eye);
    var distAtten: f32 = exp(-dist * 0.040);

    var tf: vec4f = field(p.xz);
    var rockH: f32 = tf.x;
    var waterH: f32 = tf.y;
    var rimMask: f32 = tf.z;
    var isWater: bool = waterH > rockH + 0.004;

    var e: f32 = 0.027;
    var rL: f32 = surfaceHeight(p.xz - vec2f(e, 0.0));
    var rR: f32 = surfaceHeight(p.xz + vec2f(e, 0.0));
    var rD: f32 = surfaceHeight(p.xz - vec2f(0.0, e));
    var rU: f32 = surfaceHeight(p.xz + vec2f(0.0, e));
    var nRock: vec3f = normalize(vec3f(rL - rR, 2.0 * e, rD - rU));

    var mTex: f32 = fbm3Z(vec2f(p.x * 1.4, pzLin * 1.25), 30.0);
    var fine: f32 = noise2Z(vec2f(p.x * 7.5, pzLin * 7.0), 168.0);
    var micro: f32 = noise2Z(vec2f(p.x * 24.0 + mTex * 2.0, pzLin * 20.0), 480.0);
    var streak: f32 = noise2Z(vec2f(p.x * 18.0 + mTex * 2.6, pzLin * 6.0), 144.0);
    var ribs: f32 = noise2Z(p.xz*14.0+vec2f(mTex+0.25*fine-0.34*p.y),336.0);
    var dripFlute: f32 = 0.54*ribs+0.33*fine+0.23*micro;

    // Calcified chalky ivory travertine lips vs deep sienna/rust/ochre thermophile bacterial basins
    var ivoryDry: vec3f = vec3f(0.84, 0.80, 0.74);
    var creamWet: vec3f = vec3f(0.50, 0.43, 0.34);
    var ochreGold: vec3f = vec3f(0.68, 0.36, 0.085);
    var rustSienna: vec3f = vec3f(0.52, 0.145, 0.022);
    var darkSinter: vec3f = vec3f(0.16, 0.14, 0.12);

    var steepWall: f32 = 1.0 - smoothstep(0.42, 0.88, nRock.y);
    var mineralBand: f32 = smoothstep(0.26, 0.68, mTex * 0.55 + streak * 0.45) * minAmt;
    var rustPocket: f32 = smoothstep(0.40, 0.78, (1.0 - mTex) * 0.52 + fine * 0.48) * minAmt;
    var wetDryBand: f32 = 0.5 + 0.5 * sin(p.y * 41.0 + mTex * 4.5+1.16*micro);
    var crustLip: f32 = sat(rimMask * (0.76 + 0.24 * micro) + smoothstep(0.58, 0.90, fine * 0.50 + micro * 0.50) * 0.40);

    var rockAlb: vec3f = mix(creamWet, ivoryDry, sat(crustLip + (1.0 - steepWall) * wetDryBand * 0.30));
    rockAlb = mix(rockAlb, ochreGold, sat((steepWall * 0.64 + mineralBand * 0.62) * minAmt * (1.0 - rimMask * 0.45)));
    rockAlb = mix(rockAlb, rustSienna, sat(rustPocket * (1.0 - rimMask * 0.72) * (0.62 + 0.38 * wetDryBand) * 0.95));
    rockAlb *= (0.76 + 0.32 * mix(micro, dripFlute * 0.55 + wetDryBand * 0.45, steepWall));
    rockAlb = mix(rockAlb, darkSinter, smoothstep(0.66, 0.94, 1.0 - fine * 0.5 - micro * 0.5) * 0.32);

    var scale: f32 = noise2Z(vec2f((p.x+p.y)*123.41,pzLin*143.0)+vec2f(ribs+1.43*wetDryBand),3432.0);
    var gravel: f32 = (scale-0.5)*(1.0-smoothstep(3.51,8.16,dist));
    var margin: vec3f = vec3f(0.117,0.079,0.048)*(0.42+0.98*micro+0.57*gravel);
    if (!isWater) {
        var sinter: f32 = noise2Z(vec2f(p.x*35.6+0.48*p.y,pzLin*32.0-0.53*p.y)+vec2f(ribs+0.17*wetDryBand),768.0);
        var fluting: f32 = mix(dripFlute,streak,0.29)+0.21*(sinter-0.43);
        var calcium: f32 = smoothstep(0.04,0.66,fluting+0.29*(mTex-0.44));
        var siderite: f32 = smoothstep(0.24,0.67,mTex)*smoothstep(0.23,0.51,wetDryBand);
        var curtain: vec3f = mix(vec3f(0.441,0.176,0.041),vec3f(0.968,0.896,0.791),calcium);
        curtain *= (0.39+0.67*fluting+0.22*siderite);
        rockAlb = mix(rockAlb,curtain,steepWall*(1.0-smoothstep(-3.7,0.12,p.x)));
        var veins: f32 = noise2Z(vec2f(p.x*53.7+0.83*p.y,pzLin*(1498.0/PERIOD_Z)+1.23*p.y),1498.0);
        var moss: f32 = sat(tf.w+0.14*smoothstep(-1.64,0.21,p.x));
        rockAlb = mix(rockAlb, mix(vec3f(0.117,0.047,0.021),vec3f(0.439,0.163,0.027),mTex), sat((1.09-0.91*crustLip)*moss*uniforms.minerals*1.24));
        var sparkle: f32 = gravel;
        var trough: f32 = (rL+rR+rU+rD-4.0*p.y)/e;
        var ao: f32 = 1.0-0.43*smoothstep(0.018,0.96,trough);
        rockAlb *= (0.37+0.72*veins+0.32*micro+0.69*sparkle+0.15*steepWall*sinter)*ao;
        var n: vec3f = normalize(nRock + vec3f(
            (streak - 0.5) * 0.28+0.31*sparkle + (ribs+0.49*sinter-0.74) * 1.11 * steepWall,
            (micro - 0.5) * 0.24 + (wetDryBand - 0.5) * 0.16,
            (fine - 0.5) * 0.22 + (micro - 0.5) * 0.24+0.21*(veins-0.5)
        ) * distAtten);
        var sunVis: f32 = 1.0;
        var stepLen: f32 = 0.036;
        for (var i: i32 = 0; i < 7; i++) {
            var s: vec3f = p+stepLen*sunDir;
            sunVis = min(sunVis,smoothstep(-0.046,0.22,(s.y+0.021-surfaceHeight(s.xz))/stepLen));
            stepLen *= 2.26;
        }
        var ndl: f32 = sat(dot(n, sunDir))*sunVis;
        var rimGlow: f32 = pow(1.0 - sat(dot(n, -ray)), 2.6) * rimMask * sunAmt;
        var hVec: vec3f = normalize(sunDir - ray);
        var wetPatch: f32 = smoothstep(0.30, 0.70, wetDryBand * 0.6 + mTex * 0.4);
        var wetSheen: f32 = sunVis*pow(max(1e-4, sat(dot(n, hVec))), 48.0) * (0.09 + 0.39 * wetPatch) * sunAmt;
        var skyAmb: vec3f = mix(vec3f(0.16, 0.19, 0.26), vec3f(0.156,0.161,0.19), sat(n.y * 0.5 + 0.5));
        skyAmb += vec3f(0.032,0.027,0.016)*steepWall;
        var sunLit: vec3f = vec3f(1.06,0.687,0.314) * ndl * sunAmt;
        var flow: f32 = noise2Z(vec2f(p.x*2.34,pzLin*(89.0/PERIOD_Z)),89.0);
        var wetSky: vec3f = vec3f(0.087,0.119,0.172)*sq(sat(n.y))*(0.31+0.64*flow);
        wetSky += vec3f(1.05,0.41,0.123)*0.53*pow(sat(dot(reflect(ray,n),sunDir)),21.0);
        wetSky *= smoothstep(0.39,0.74,flow)*(1.0-steepWall)*sat(0.74+0.41*micro);
        var mineral: vec3f = wetSky+rockAlb*(skyAmb+sunLit)+vec3f(1.25,0.94,0.58)*(0.49*wetSheen+rimGlow*0.032);
        var meniscus: f32 = smoothstep(-0.006,0.004,waterH-rockH);
        return mix(mineral,margin,meniscus);
    }



    // Translucent wind-rippled turquoise-jade geothermal pools over visible calcified ochre ledges
    var windWave: f32 = sin(p.x * 9.5 + pzLin * (8.0 * TAU / PERIOD_Z) - t * 2.0 + mTex * 2.4) * 0.42;
    var ripB: f32 = noise2Z(vec2f(p.x * 7.5 + 0.28 * sin(t), pzLin * 7.0), 168.0) - 0.5;
    var ripC: f32 = noise2Z(vec2f(p.x * 20.0 - 0.22 * cos(t), pzLin * 18.0), 432.0) - 0.5;
    var ripFoot: f32 = exp(-dist * 0.095);
    var ripScale: f32 = 0.014 + 0.097 * ripFoot;
    var wn: vec3f = normalize(vec3f((windWave * 0.32 + ripB * 0.62 + ripC * 0.44 * ripFoot) * ripScale, 1.0, (windWave * 0.34 - ripB * 0.58 + ripC * 0.46 * ripFoot) * ripScale));


    var bent: vec3f = refract(ray,wn,0.75);
    var lengthWet: f32 = min(trace(p,bent,0.002,2.87,false),2.87);
    var floorP: vec3f = p+bent*lengthWet;
    var folds: f32 = fbm3Z(vec2f(floorP.x*4.31,floorP.z*4.25),102.0);
    var grit: f32 = noise2Z(floorP.xz*41.0,984.0);
    var web: f32 = bell(22.3*(folds+0.41*ripB-0.49));
    var rust: vec3f = mix(vec3f(0.071,0.026,0.008),vec3f(0.37,0.094,0.023),folds*minAmt);
    var ochre: vec3f = mix(vec3f(0.22,0.066,0.014),vec3f(0.622,0.217,0.039),sq(folds));
    var silt: vec3f = mix(mix(rust,rockAlb,0.21),ochre,0.49*tf.w);
    var floorLit: vec3f = silt*(0.27+0.78*grit+0.33*web);
    var body: vec3f = mix(vec3f(0.006,0.061,0.079),vec3f(0.021,0.238,0.291),turqAmt);
    var attenuation: vec3f = exp(-lengthWet*vec3f(3.71,1.52,1.34));
    var water: vec3f = mix(body,floorLit,attenuation);
    water *= (0.49+0.39*sunAmt+0.24*folds)*(1.0+0.39*gravel*tf.w);
    var reflectDir: vec3f = reflect(ray,wn);
    var fresnel: f32 = 0.027+0.87*pow(1.0-sat(dot(-ray,wn)),4.31);
    var reflected: vec3f = overcast(reflectDir,t);
    var slopeSky: f32 = reflectDir.x/max(0.24,reflectDir.z);
    if (rigChanged()) { slopeSky = bearing(reflectDir).x; }
    var valley: f32 = smoothstep(0.018,0.75,abs(slopeSky));
    var divideY: f32 = 0.069+0.121*valley+0.073*(noise2(vec2f(8.13*slopeSky,4.9))-0.53);
    var forest: f32 = 1.0-smoothstep(divideY-0.057,divideY+0.031,reflectDir.y);
    reflected *= mix(0.19,0.72,smoothstep(0.062,0.41,reflectDir.y));
    reflected = mix(reflected,vec3f(0.027,0.029,0.043)*(0.74+0.83*folds),0.82*forest);
    var sparkle: f32 = pow(sat(dot(reflectDir,sunDir)),157.0);
    var pool: vec3f = mix(water,reflected,fresnel)+vec3f(0.77,0.521,0.273)*sparkle*sunAmt;
    var meniscus: f32 = smoothstep(0.004,0.018,waterH-rockH);
    pool += vec3f(0.156,0.092,0.051)*tf.w*pow(sat(dot(reflectDir,sunDir)),32.0);
    return mix(margin,pool,meniscus);
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = station();
    var ray: vec3f = gaze(uv);
    var t: f32 = TAU*fract(uniforms.time);
    var start: f32 = 0.23;
    var reach: f32 = 1.0;
    if (rigChanged()) {
        // One dark tone in the sinter and under the water.
        if (abs(eye.x)<50.6 && eye.y<surfaceHeight(eye.xz)) { return vec4f(0.013,0.011,0.009,0.0); }
        // A high eye sees farther, and enters the terraces at their top.
        reach += 0.07*max(0.0,eye.y-4.0);
        if (eye.y>2.1 && ray.y<0.0) { start = max(start,(eye.y-2.1)/(-ray.y)); }
        if (abs(eye.x)>50.5) { start = max(start,(abs(eye.x)-50.5)/max(0.00001,-ray.x*sign(eye.x))); }
    }
    var d: f32 = trace(eye,ray,start,48.0*reach,true);
    var col: vec3f = vec3f(0.0);
    // What lies behind stands alone past the terraces. It fades in over their far
    // end, and over the sides beyond the springs.
    var open: f32 = 1.0;
    var side: f32 = 0.0;
    if (d < 48.0*reach) {
        var p: vec3f = eye+ray*d;
        col = shadeTerrace(p,eye,ray,0.0,t,dawn());
        col = mix(col,vec3f(0.47,0.32,0.21),0.34*smoothstep(7.0,41.0,d));
        open = smoothstep(29.0*reach,47.51*reach,d);
        if (rigChanged() && abs(p.x)>26.0) {
            var edge: f32 = abs(p.x)+7.0*noise2Z(p.xz*vec2f(0.21,0.25),6.0);
            side = leaving()*smoothstep(33.0,46.0,edge);
        }
        if (open<=0.0 && side<=0.0) { return vec4f(max(vec3f(0.0),col),d); }
    }
    var behind: vec3f = beyond(eye,ray,t);
    col = mix(mix(col,behind,open),behind,side);
    return vec4f(max(vec3f(0.0),col),d);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
