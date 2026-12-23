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
@group(0) @binding(1) var blocksTex: texture_2d<f32>;
@group(0) @binding(2) var sectorsTex: texture_2d<f32>;

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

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

// The road and its lamps are measured from the roof, on both sides.
fn along(z: f32) -> f32 {
    if (!moved) { return z; }
    return abs(z);
}

// The sky stands on a flat screen ahead. Past its ends it follows the
// bearing, and both halves meet straight abeam.
fn screenOf(d: vec3f) -> vec2f {
    var q: vec2f = d.xy/d.z;
    if (!moved) { return q; }
    var a: f32 = atan2(abs(d.x),d.z);
    var rise: f32 = d.y/max(0.0001,length(d.xz));
    var side: f32 = 2.0*step(0.0,d.x)-1.0;
    if (a > 0.8203) { q = mix(q,vec2f(side*(1.0724+2.15*(a-0.8203)),1.4663*rise),viewShift); }
    return vec2f(q.x,clamp(q.y,-3.0,3.0));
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
fn rooms(p: vec3f, d: vec3f, n: vec3f, box: vec4f, spec: vec4f, id: i32, dist: f32, t: f32) -> vec3f {
    var u: f32 = p.x-box.x;
    var hw: f32 = box.z;
    if (abs(n.x) > 0.5) { u = p.z-box.y; hw = box.w; }
    var seed: f32 = f32(id);
    var uv: vec2f = vec2f(u,spec.x-p.y);
    var w: f32 = 2.617+spec.z*0.714;
    var strip: f32 = (u+hw)/w;
    var pitch: f32 = 1.0;
    if (id > 2) { pitch = 1.42+0.79*spec.w; }
    var grid: vec2f = vec2f(strip,uv.y/2.716)*pitch;
    var floorID: vec2f = floor(grid)+vec2f(39.0*seed,27.0*seed);
    var f: vec2f = fract(grid);
    var r: f32 = hashCell(vec2i(floorID));
    var b: f32 = hashCell(vec2i(floorID+vec2f(17.0,11.0)));
    var a: f32 = hashCell(vec2i(floorID+vec2f(61.0,4.0)));
    var damp: f32 = noise2(uv*vec2f(3.375,0.647));
    var leak: f32 = noise2(uv*vec2f(13.37,0.791));
    var pit: f32 = noise2(uv*50.73);
    var seamX: f32 = exp(-28.7*abs(f.x-0.09));
    var joint: f32 = bell((f.y-0.936)*42.0);
    var grain: f32 = (0.086+1.13*damp*leak+0.769*pit)*(1.0-0.75*seamX-0.22*joint);
    var farA: f32 = smoothstep(51.0,187.0,dist);
    var wall: vec3f = mix(vec3f(0.004,0.011,0.019),vec3f(0.029,0.043,0.057),spec.w);
    wall *= (0.061+0.93*grain)*(0.46+0.59*abs(n.x));
    var hwid: f32 = 0.233+0.071*spec.z;
    var glass: vec2f = abs(f-vec2f(0.47,0.436))-vec2f(hwid,0.18);
    var gap: f32 = max(glass.x,glass.y);
    var sill: f32 = bell((gap-0.021)*55.71);
    wall *= 0.211+0.75*smoothstep(0.008,0.217,gap);
    wall += vec3f(0.014,0.023,0.044)*sill;
    var room: f32 = sat(0.214+0.191*spec.z+0.050*sin(seed+grid.x*2.26));
    var powered: f32 = step(r,room);
    var stack: f32 = hashCell(vec2i(vec2f(seed+111.0,floor(grid.x))));
    var belt: f32 = hashCell(vec2i(vec2f(seed+913.0,floor(grid.y*0.32))));
    var distanceGain: f32 = mix(1.0,0.086+0.83*sq(stack)+0.34*belt,smoothstep(28.0,159.0,dist));
    if (id < 2) { powered = step(r,0.473); }
    if (id == 0 && n.x > 0.5) {
        if ((floor(grid.x) == 1.0 && floor(grid.y) == 10.0) || (floor(grid.x) == 3.0 && floor(grid.y) == 11.0)) {
            powered = 1.0;
            b = 0.71;
            a = 0.81;
        }
    }
    var heat: f32 = 0.77+0.23*sin(2.0*t+19.47*r);
    var light: vec3f = mix(vec3f(0.21,0.633,1.217),vec3f(2.31,1.14,0.372),step(0.311,b));
    var inside: vec3f = light*powered*heat*((0.051+sq(a)*a*3.19)*distanceGain)*(0.21+uniforms.windows*1.271);
    var bars: f32 = smoothstep(0.018,0.047,abs(fract(f.x*5.0)-0.5));
    bars *= smoothstep(0.006,0.029,abs(f.y-0.319));
    var blind: f32 = 0.19+0.81*smoothstep(0.134,0.22,f.x+0.119*d.x+0.04*sin(b*91.0));
    var angle: f32 = d.x;
    if (abs(n.x)>0.5) { angle = d.z; }
    var inset: vec2f = f+vec2f(angle,-d.y)*0.091/max(0.18,-dot(n,d));
    var recess: f32 = max(abs(inset.x-0.47)-hwid,abs(inset.y-0.436)-0.188);
    var shadow: f32 = 1.0-0.81*smoothstep(-0.007,0.012,recess);
    var lampShade: f32 = bell((inset.y-0.309)*59.0);
    var shade: f32 = (0.73+0.27*cos(87.1*inset.y))*step(b,0.81);
    inside *= mix((1.0-0.55*shade+2.9*lampShade)*shadow,1.0,farA);
    var roomAO: f32 = 0.247+0.59*damp+0.14*leak;
    var glassCol: vec3f = (vec3f(0.008,0.024,0.034)+inside*blind)*(0.63+0.571*roomAO)*mix(0.111+0.889*bars,0.88,farA);
    var footprint: f32 = pitch*dist/max(200.0,uniforms.resolution.y*2.62);
    var aa: f32 = 0.004+min(0.23,footprint*0.49);
    var blindBand: f32 = smoothstep(0.56,0.73,footprint);
    glassCol = mix(glassCol,vec3f(0.019,0.031,0.046)+0.391*inside,blindBand);
    var base: vec3f = mix(wall,glassCol,1.0-smoothstep(-aa,aa,gap));
    base += inside*0.048*exp(-12.1*max(0.0,gap))*(0.26+damp);
    var sx: f32 = hw-u;
    var tint: vec3f = vec3f(0.004,0.864,1.741);
    if (box.x < 0.0) { tint = vec3f(1.553,0.004,0.244); }
    var nx: f32 = abs(sx-0.651);
    if (n.x > 0.5) { nx = abs(u+hw-3.11); }
    if (n.x < -0.5) { nx = abs(u+hw-2.23); }
    if ((id < 2 && abs(n.x)>0.5) || (id >= 2 && spec.z > 0.934)) {
        var lamp: f32 = bell(nx/0.064)+0.71*bell((nx-0.146)/0.034);
        if (id == 1 && n.x < 0.0) { nx = abs(u+hw-5.11); lamp = bell(nx/0.069)+0.41*bell((nx-0.213)/0.042); }
        var live: f32 = 0.81+0.13*sin(3.0*t+0.71*uv.y);
        var glow: f32 = (2.61+10.89*uniforms.neon)*lamp*step(1.5,seed)+uniforms.neon*exp(-nx*4.81)*grain*0.69;
        var wireDepth: f32 = exp(-min(nx*0.571,7.0));
        base += tint*wireDepth*(0.026+0.531*sill+0.219*leak)*grain;
        base += tint*live*glow;
        base += tint*0.004*uniforms.neon*grain;
    }
    if (id < 2) {
        var wetEdge: f32 = bell((abs(f.x-0.49)-0.37)*46.31);
        var dirt: f32 = noise2(uv*vec2f(11.81,1.271));
        var bean: f32 = noise2(uv*vec2f(27.81,21.271));
        var lime: f32 = noise2(uv*vec2f(1.78,0.93));
        var stain: f32 = smoothstep(0.381,0.711,0.73*lime+0.37*dirt);
        var edgeSpill: f32 = bell((f.y-0.77)*9.16);
        var streak: f32 = noise2(uv*vec2f(37.0,0.44));
        var splash: f32 = (0.11+1.63*bean)*sq(grain)*stain;
        base *= 0.729+0.361*streak+0.21*lime;
        base += (vec3f(0.041,0.056,0.057)+tint*0.082*edgeSpill)*splash;
        base += vec3f(0.371,0.19,0.013)*edgeSpill*powered*bean*streak;
        base += (vec3f(0.009,0.017,0.024)+tint*(0.039*wetEdge+0.005))*(0.177+1.471*dirt)*bean;
        base += vec3f(0.27,0.063,0.009)*powered*exp(-5.311*abs(gap))*sq(grain);
    }
    if (id == 8) {
        var line: f32 = min(fract(grid.y/7.0),1.0-fract(grid.y/7.0));
        base += vec3f(0.817,0.367,2.71)*(1.0-smoothstep(0.013,0.051,line))*uniforms.neon*9.71*smoothstep(28.0,101.0,p.y);
    }
    if (dist < 108.0) {
        var ledge: f32 = bell((f.y-0.794)/0.019);
        var rails: f32 = 1.0-smoothstep(0.016,0.043,abs(fract(f.x*13.0)-0.5));
        rails *= step(0.601,f.y)*step(f.y,0.815);
        var shutter: f32 = max(rails,bell((f.y-0.607)/0.013));
        base = mix(base,vec3f(0.009,0.012,0.021)+tint*(0.031*grain+0.14*exp(-nx)),shutter*0.92);
        base = mix(base,vec3f(0.021,0.026,0.047)+tint*(0.043+0.47*exp(-nx))*grain,ledge);
        var ac: vec2f = (f-vec2f(0.828,0.892))*vec2f(1.21,1.0);
        if (abs(ac.x) < 0.116 && abs(ac.y) < 0.081 && b > 0.32) {
            var vent: f32 = 1.0-smoothstep(0.046,0.061,length(ac+vec2f(0.033,0.0)));
            base = (vec3f(0.054,0.068,0.093)+tint*0.081)*grain*(1.0-0.94*vent);
        }
        var conduit: f32 = 1.0-smoothstep(0.01,0.023,abs(f.x-0.946));
        base = mix(base,(vec3f(0.041,0.053,0.076)+tint*0.046)*grain,conduit);
    }
    if (n.y > 0.5) {
        var boxes: f32 = step(0.619,noise2(p.xz*1.911));
        base = vec3f(0.012,0.027,0.049)*grain+vec3f(0.014,0.021,0.028)*boxes;
    }
    if (id > 2) {
        var vertical: f32 = abs(fract((u+hw)*0.301)-0.5);
        var bar: f32 = (1.0-smoothstep(0.014,0.047+0.032*farA,vertical));
        var edge: f32 = exp(-4.71*abs(abs(u)-hw));
        var edgeLight: f32 = 0.013+0.134*stack+0.069*belt;
        base = base*(1.0-0.68*bar)+vec3f(0.193,0.437,0.718)*edgeLight*(bar*0.44+edge)*grain;
        base *= (0.831+0.361*abs(n.x))*(0.782+0.261*belt);
    }
    return base;
}
fn skyline(origin: vec3f, way: vec3f, t: f32, back: f32) -> vec4f {
    var eye: vec3f = origin;
    var d: vec3f = way;
    var inv: vec3f = reciprocal(d);
    var slot: i32 = i32(clamp(floor(192.0*d.x/d.z)+256.0,0.0,511.0));
    var seenFrom: vec3f = origin;
    var seenAlong: vec3f = way;
    var lens: vec3f = vec3f(0.0);
    var lensDist: f32 = 10000.0;
    var best: f32 = 870.0;
    var id: i32 = -1;
    var boxHit: vec4f = vec4f(0.0);
    var towerData: vec4f = vec4f(0.0);
    var norm: vec3f = vec3f(0.0);
    var kind: i32 = 0;
    var pages: i32 = 2;
    if (moved && origin.z < -18.0) { pages = 4; }
    for (var sheet: i32 = 0; sheet < 4; sheet++) {
        if (sheet >= pages) { break; }
        var page: i32 = sheet%2;
        var row: i32 = sheet;
        if (moved) { row = 4*(sheet/2)+2*i32(back)+page; }
        if (sheet == 2) {
            // From beyond the other half of the city, that half comes first.
            eye = faced(origin,1.0);
            d = faced(way,1.0);
            inv = reciprocal(d);
        }
        var mask: vec4f = textureLoad(sectorsTex,vec2i(slot,row),0);
        for (var k: i32 = 0; k < 4; k++) {
            var bits: u32 = u32(mask[k]);
            for (var j: i32 = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                var first: u32 = bits & (~bits+1u);
                var index: i32 = i32(bitcast<u32>(f32(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                var i: i32 = page*96+k*24+index;
                var box: vec4f = textureLoad(blocksTex,vec2i(0,i),0);
                if (d.z > 0.0 && box.y-box.w > best*d.z+eye.z+4.0) { continue; }
                if (d.z < 0.0 && box.y+box.w < best*d.z+eye.z-4.0) { continue; }
                var info: vec4f = textureLoad(blocksTex,vec2i(1,i),0);
                var p: vec3f = eye-vec3f(box.x,info.x,box.y);
                var top: f32 = 7.17+11.66*info.z;
                if (i == 8) { top = 27.76; }
                var glow: vec2f = (p.xy+(-p.z/d.z)*d.xy-vec2f(0.0,top))/max(1.0,abs(p.z));
                var beacon: f32 = bell(length(glow)*561.0)+0.091*bell(length(glow)*157.1);
                var hot: vec3f = vec3f(1.239,0.013,0.077);
                if (i == 8) { hot = vec3f(1.59,1.277,3.14); }
                if (beacon > 0.001 && -p.z*inv.z < lensDist) {
                    lens = hot*beacon*(0.14+0.81*sq(0.5+0.5*sin(3.0*t+39.61*info.y)));
                    lensDist = -p.z/d.z;
                }
                var h: vec4f = slab(p+vec3f(0.0,172.0,0.0),inv,vec3f(box.z,172.0,box.w));
                var m: i32 = 0;
                if (p.y+(box.y-eye.z)*d.y*inv.z > -abs(d.y*inv.z)*box.w) {
                    var pent: vec4f = slab(p-vec3f(0.0,1.67,0.0),inv,vec3f(0.506*box.z,1.72,0.594*box.w));
                    if (pent.a < h.a) { h = pent; m = 1; }
                    var width: f32 = 0.081+0.000831*box.y;
                    var ht: f32 = 3.75+5.83*info.z;
                    if (i == 8) {
                        ht = 14.0;
                        for (var tier: i32 = 0; tier < 4; tier++) {
                            var stepY: f32 = f32(tier);
                            var wd: f32 = 6.18-1.31*stepY;
                            var crown: vec4f = slab(p-vec3f(0.0,1.93+3.87*stepY,0.0),inv,vec3f(wd,1.963,1.26*wd));
                            if (crown.a < h.a) { h = crown; m = 3; }
                        }
                    }
                    var spire: vec4f = slab(p-vec3f(0.0,ht,0.0),inv,vec3f(width,ht,width));
                    if (spire.a < h.a) { h = spire; m = 2; }
                }
                if (h.a < best) {
                    best = h.a;
                    id = i;
                    boxHit = box;
                    towerData = info;
                    norm = h.xyz;
                    kind = m;
                    seenFrom = eye;
                    seenAlong = d;
                }
            }
        }
    }
    if (id < 0) {
        var q: vec2f = screenOf(way);
        var clouds: f32 = fbm(q*vec2f(6.61,11.72)+vec2f(sin(t),cos(t))*0.349);
        return vec4f(mix(vec3f(0.007,0.039,0.073),vec3f(0.047,0.321,0.621),sat(0.337+clouds*0.571-1.781*q.y))+lens,870.0);
    }
    var pos: vec3f = seenFrom+best*seenAlong;
    var col: vec3f = rooms(pos,seenAlong,norm,boxHit,towerData,id,best,t);
    if (kind == 1) { col *= 0.347; }
    if (kind == 2) {
        var height: f32 = 7.5+11.66*towerData.z;
        if (id == 8) { height = 28.0; }
        var beacon: f32 = smoothstep(height-0.97,height-0.491,pos.y-towerData.x);
        var blink: f32 = 0.48+0.52*sq(0.5+0.5*sin(3.0*t+39.61*towerData.y));
        col = vec3f(0.013,0.017,0.027)+vec3f(4.791,0.041,0.067)*blink*beacon;
    }
    if (id == 8) {
        if (kind == 3) {
            var rimEdge: f32 = bell((fract((pos.y-towerData.x)*0.2584)-0.87)*5.17);
            col = vec3f(0.731,0.871,2.161)+vec3f(4.91,3.19,6.31)*rimEdge;
        }
        var rim: f32 = bell((abs(pos.x-boxHit.x)-boxHit.z+0.37)*1.41);
        col += vec3f(0.351,0.49,1.61)*((0.293+3.91*rim+0.491*f32(kind))*smoothstep(24.0,105.0,pos.y));
    }
    return vec4f(col+lens*(1.0-smoothstep(1.0,4.0,lensDist-best)),best);
}
// Intersect projecting service decks in the two nearest towers' facade frames.
// The front and flank share the same space, so rails stand proud of windows.
fn serviceDecks(eye: vec3f, ray: vec3f, behind: vec4f, t: f32) -> vec4f {
    var hit: vec4f = behind;
    for (var i: i32 = 0; i < 3; i++) {
        var box: vec4f = textureLoad(blocksTex,vec2i(0,i),0);
        var info: vec4f = textureLoad(blocksTex,vec2i(1,i),0);
        if (ray.x*box.x <= 0.0 && !moved) { continue; }
        var side: f32 = (2.0*step(0.0,box.x)-1.0);
        var w: f32 = 2.617+info.z*0.714;
        for (var face: i32 = 0; face < 2; face++) {
            var o: vec3f = vec3f(eye.x-box.x+box.z,eye.y-info.x,box.y-box.w-eye.z);
            var d: vec3f = vec3f(ray.x,ray.y,-ray.z);
            var spanX: f32 = 2.0*box.z;
            if (face > 0) {
                o = vec3f(eye.z-box.y+box.w,eye.y-info.x,side*(box.x-eye.x)-box.z);
                d = vec3f(ray.z,ray.y,-side*ray.x);
                spanX = 2.0*box.w;
            }
            if (d.z >= -0.141 || o.z < 0.0) { continue; }
            var wallT: f32 = -o.z/d.z;
            var frontT: f32 = (0.881-o.z)/d.z;
            if (frontT >= hit.a) { continue; }
            var inv: vec3f = reciprocal(d);
            var front: vec3f = o+frontT*d;
            var rear: vec3f = o+wallT*d;
            if (min(front.x,rear.x) > spanX || max(front.x,rear.x) < 0.0) { continue; }
            var tint: vec3f = vec3f(0.029,0.379,0.701);
            if (side < 0.0) { tint = vec3f(1.113,0.007,0.194); }
            // Project a luminous tube, spine and bolted wall ties out beyond
            // the balcony cage. The collars cast dark gaps across the tube.
            if (face > 0 && i < 2) {
                var mount: f32 = 3.11;
                if (i == 1) { mount = 5.11; }
                var delta: vec3f = o-vec3f(mount,-14.0,1.069);
                var arch: vec4f = slab(delta,inv,vec3f(0.161,13.9,0.103));
                var trim: vec4f = slab(delta-vec3f(0.29,0.31,-0.24),inv,vec3f(0.046,14.1,0.087));
                var nearLine: f32 = min(trim.a,arch.a);
                if (nearLine < hit.a) {
                    var point: vec3f = delta+d*nearLine;
                    var wet: f32 = noise2(point.xy*vec2f(143.7,69.0));
                    var gap: f32 = abs(fract((point.y-14.0)/2.716)-0.21);
                    var crossbar: f32 = smoothstep(0.011,0.034,gap);
                    var edge: f32 = bell((abs(point.x)-0.146)*81.7);
                    var tube: f32 = bell(point.x*17.0)+0.437*edge+bell(point.z*26.0);
                    if (trim.a < arch.a) { tube = 0.053; }
                    var pulse: f32 = (0.59+0.461*wet)+0.061*sin(4.0*t+0.331*point.y);
                    var neonLight: vec3f = tint*uniforms.neon*pulse*(0.171+13.47*tube);
                    var casing: vec3f = vec3f(0.017,0.019,0.027)+tint*wet*0.213;
                    hit = vec4f(mix(casing,neonLight,crossbar),nearLine);
                }
            }
            var row: f32 = floor(-front.y/2.716);
            var unit: f32 = floor(front.x/w);
            for (var a: i32 = 0; a < 3; a++) {
                var column: f32 = unit+f32(a)-1.0;
                var x: f32 = (column+0.481)*w;
                if (x > spanX-0.21 || x < 0.0) { continue; }
                for (var k: i32 = -1; k < 2; k++) {
                    var floorNum: f32 = row+f32(k);
                    if (moved && floorNum < -40.0*(1.0-viewShift)) { continue; }
                    var y: f32 = -(floorNum+0.791)*2.716;
                    var cell: vec2f = vec2f(column+39.0*f32(i),floorNum+27.0*f32(i));
                    var coin: f32 = hashCell(vec2i(cell+vec2f(36.0,44.0)));
                    var local: vec3f = o-vec3f(x,y,0.0);
                    if (coin < 0.421) {
                        var h: vec4f = slab(local-vec3f(0.491,-0.24,0.231),inv,vec3f(0.58,0.343,0.241));
                        if (h.a < hit.a) {
                            var pp: vec3f = local+d*h.a;
                            var vent: vec2f = pp.xy-vec2f(0.36,-0.227);
                            var r: f32 = length(vent);
                            var cover: f32 = 0.31+0.69*noise2(pp.xy*11.71);
                            if (r < 0.271 && h.z > 0.0) {
                                var rotor: f32 = sq(sin(5.0*atan2(vent.y,vent.x+0.000001)+9.0*r+2.0*t));
                                cover = 0.041+0.23*rotor+0.34*sq(sin(119.3*r))+1.61*bell((r-0.239)*107.3);
                            }
                            var col: vec3f = (vec3f(0.081,0.079,0.093)+0.11*tint)*cover*(1.0+0.69*h.y);
                            hit = vec4f(col,h.a);
                        }
                        continue;
                    }
                    var plate: vec4f = slab(local-vec3f(0.0,0.0,0.43),inv,vec3f(0.462*w,0.069,0.442));
                    var z: f32 = plate.a;
                    var lip: vec4f = slab(local-vec3f(0.0,0.961,0.797),inv,vec3f(0.461*w,0.027,0.029));
                    z = min(z,lip.a);
                    var z1: f32 = (0.797-o.z)/d.z;
                    var lattice: vec3f = local+d*z1;
                    if (lattice.y > 0.0 && lattice.y < 0.961 && abs(lattice.x) < 0.461*w) {
                        var rib: f32 = abs(fract(lattice.x*5.44)-0.5);
                        if (rib < 0.085 || abs(lattice.y-0.327) < 0.013) { z = min(z,z1); }
                    }
                    var post: f32 = 0.45*w*(2.0*step(0.0,lattice.x)-1.0);
                    var postHit: vec4f = slab(local-vec3f(post,0.487,0.791),inv,vec3f(0.022,0.518,0.025));
                    z = min(z,postHit.a);
                    if (z < hit.a) {
                        var p: vec3f = local+z*d;
                        var wet: f32 = noise2(p.xy*43.712);
                        var grime: f32 = noise2(p.xz*5.76);
                        var inside: f32 = step(hashCell(vec2i(cell)),0.364);
                        var rim: f32 = bell((p.y-0.054)*91.6)+bell((p.y-0.968)*112.3);
                        var color: vec3f = vec3f(0.009,0.012,0.021)*(0.157+0.84*grime);
                        color += vec3f(0.207,0.075,0.009)*inside*rim;
                        color += tint*wet*(0.008+0.047*grime+0.341*rim);
                        hit = vec4f(color,z);
                    }
                }
            }
        }
    }
    return hit;
}
fn highwayX(z: f32) -> f32 {
    return 0.139*z+0.066*z*sin(z*0.038-2.74)+0.013*z*sin(z*0.025+1.38);
}
// Piers stand every 17 m on both sides of the roof.
fn pier(n: f32) -> f32 {
    if (n < 0.0) { return n*17.0+15.0; }
    return n*17.0+2.0;
}

fn viaduct(eye: vec3f, d: vec3f, back: vec4f, t: f32, turned: f32) -> vec4f {
    if ((d.y > -0.044 || abs(d.x) > 0.519) && (!moved || d.y > -0.004 || eye.y < -34.4)) { return back; }
    var dist: f32 = (-34.5-eye.y)/d.y;
    if (dist*d.z > 351.0) { return back; }
    var p: vec3f = eye+d*dist;
    var x: f32 = p.x-highwayX(along(p.z));
    // The uniforms.traffic goes on through the roof's own tower, in the same lanes.
    var flow: f32 = 1.0;
    if (moved) {
        if (abs(p.z) > 351.0 || abs(x) > 90.0) { return back; }
        flow = (2.0*step(0.0,p.z)-1.0)*(1.0-2.0*turned);
    }
    var base: vec3f = vec3f(0.0);
    if (abs(x) > 6.26 || dist > back.a) {
        var first: f32 = floor((p.z-2.0)/17.0);
        if (p.z < 0.0 && moved) { first = floor((p.z-15.0)/17.0); }
        var z: f32 = pier(first);
        var inv: vec3f = reciprocal(d);
        var best: f32 = back.a;
        for (var j: i32 = 1; j < 8; j++) {
            var sampleDist: f32 = (-34.5-0.236*f32(j)-eye.y)/d.y;
            var testPt: vec3f = eye+d*sampleDist;
            if (sampleDist < best && abs(testPt.x-highwayX(along(testPt.z))) < 6.26) { best = sampleDist; }
        }
        var beamLight: f32 = 0.0;
        for (var j: i32 = 0; j < 21; j++) {
            if (z > 341.0 || z-1.56 > eye.z+best*d.z) { break; }
            var h: vec4f = slab(eye-vec3f(highwayX(along(z)),-99.0,z),inv,vec3f(1.421,64.5,1.521));
            var beam: vec4f = slab(eye-vec3f(highwayX(along(z)),-36.27,z),inv,vec3f(5.761,1.317,1.224));
            if (beam.a < h.a) { h = beam; }
            if (h.a < best) {
                best = h.a;
                beamLight = h.x*0.48+0.523;
            }
            z = pier(first+f32(j)+1.0);
        }
        if (best == back.a) { return back; }
        return vec4f(vec3f(0.018,0.018,0.031)+beamLight*vec3f(0.157,0.048,0.036),best);
    }
    var lane: f32 = abs(x);
    var far: f32 = along(p.z);
    var edge: f32 = bell((lane-5.87)*5.7);
    var divider: f32 = bell(x*3.3);
    var wet: f32 = noise2(vec2f(p.x,far)*vec2f(1.711,0.121));
    base = vec3f(0.006,0.008,0.013)+vec3f(0.021,0.027,0.037)*(wet+edge+divider);
    var tick: f32 = bell((fract(far/9.0)-0.5)*11.0);
    base += vec3f(1.64,0.561,0.216)*edge*(0.64+13.7*tick);
    for (var i: i32 = 0; i < 4; i++) {
        var f: f32 = f32(i);
        var speed: f32 = 3.0+f;
        var id: f32 = -(2.0*step(0.0,x*flow)-1.0)*(speed+1.0);
        var c: f32 = 0.849+1.331*f;
        var v: f32 = far/(11.72+f*1.91)+id*fract(uniforms.time)+3.44*f;
        var n: f32 = 0.33+0.476*sin(v*6.2831853)+0.16*cos(12.56637*v);
        n *= 0.57+0.49*sin(4.17*f+3.0*t+0.133*far);
        var q: f32 = abs(lane-c-0.106*sin(0.133*far+f*2.51+2.0*t));
        var aa: f32 = max(0.029,dist/max(216.0,uniforms.resolution.y)*0.37);
        var core: f32 = bell((q-0.296)/aa)*0.034/aa;
        var glow: f32 = bell(q*1.131);
        var light: vec3f = vec3f(7.61,0.019,0.043);
        if (x*flow < 0.0) { light = vec3f(6.91,3.016,1.21); }
        var tail: f32 = 0.14+1.41*sat(n)+2.19*bell((fract(v)-0.51)*4.79);
        base += light*tail*(core+0.019*glow*(0.333+wet))*uniforms.traffic;
    }
    // Only the illuminated roadway carries a negative depth into the haze pass.
    return vec4f(base,-dist);
}
// The tower under the roof, seen from outside.
fn home(eye: vec3f, d: vec3f, behind: vec4f, t: f32) -> vec4f {
    var edge: vec4f = yard(eye,d,0.231);
    if (edge.x < 0.02 || edge.x >= edge.y || edge.x >= abs(behind.a)) { return behind; }
    var p: vec3f = eye+d*edge.x;
    if (p.y > 0.341) { return behind; }
    var n: vec3f = vec3f(0.0,0.0,1.0);
    var deep: f32 = 5.1;
    if (edge.z == 2.0) { n = vec3f(0.0,0.0,-1.0); }
    if (edge.z == 3.0) { n = vec3f(1.0,0.0,0.0); deep = 3.313; }
    if (edge.z == 4.0) { n = vec3f(-1.0,0.0,0.0); deep = 7.796; }
    var col: vec3f = rooms(p,d,n,vec4f(-6.0,0.0,16.231,deep),vec4f(0.341,0.31,0.62,0.47),2,edge.x,t);
    return vec4f(col*smoothstep(-0.9,0.0,-0.341-p.y+0.2)+vec3f(0.021,0.034,0.049)*(1.0-smoothstep(-0.9,0.0,-0.341-p.y+0.2)),edge.x);
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    camPhase = tau();
    baseEye = camera();
    var eye: vec3f = station();
    var ray: vec3f = gaze(uv);
    var t: f32 = camPhase;
    var back: f32 = 0.0;
    if (moved) {
        // An eye in a tower sees one dark tone. The next pass knows it by the zero.
        if (textureLoad(sectorsTex,vec2i(0,8),0).x > 0.5) { return vec4f(0.0); }
        back = 1.0-step(0.0,ray.z);
        eye = faced(eye,back);
        ray = faced(ray,back);
        ray = vec3f(ray.xy,max(0.00001,ray.z));
        var floorT: f32 = -eye.y/min(-0.00001,ray.y);
        var edge: vec4f = yard(eye,ray,0.0);
        var over: f32 = eye.y+ray.y*max(0.0,yard(eye,ray,0.231).x);
        if (ray.y < -0.02 && over > 0.341 && floorT > 0.0 && floorT < 10.0 && floorT > edge.x && floorT < edge.y) { return vec4f(0.0,0.0,0.0,870.0); }
    } else if (ray.y < -0.05 && eye.y*(ray.z+ray.x*0.1391) < -ray.y*(4.473-0.1391*eye.x-eye.z)) {
        var floorT: f32 = -eye.y/ray.y;
        var edge: vec4f = yard(eye,ray,0.0);
        if (floorT>edge.x && floorT<edge.y) { return vec4f(0.0,0.0,0.0,870.0); }
    }
    var hit: vec4f = skyline(eye,ray,t,back);
    hit = viaduct(eye,ray,hit,t,back);
    var decks: vec4f = serviceDecks(eye,ray,vec4f(hit.rgb,abs(hit.a)),t);
    if (decks.a<abs(hit.a)) { hit = decks; }
    if (moved) { hit = home(eye,ray,hit,t); }
    return hit;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
