// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rain: f32,
    lanterns: f32,
    mist: f32,
    wind: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var stemTex: texture_2d<f32>;
@group(0) @binding(2) var listTex: texture_2d<f32>;
@group(0) @binding(3) var standTex: texture_2d<f32>;
@group(0) @binding(4) var stationTex: texture_2d<f32>;
@group(0) @binding(5) var bedTex: texture_2d<f32>;
@group(0) @binding(6) var patchTex: texture_2d<f32>;
@group(0) @binding(7) var mirrorTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

fn pathX(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 0.807*sin(a+0.21)-0.339*cos(2.0*a+0.32)+0.16*sin(3.0*a-1.13);
}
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

fn trail(t: f32) -> vec3f {
    var z: f32 = fract(uniforms.time)*PERIOD_Z+1.46*(uniforms.approach-0.5);
    var bob: f32 = 0.026*sin(4.0*t);
    return vec3f(pathX(z)+0.63*(uniforms.travel-0.5),1.473+0.37*(uniforms.altitude-0.5)+bob,z);
}

fn groveAxes(t: f32) -> mat3x3f {
    var eye: vec3f = trail(t);
    var aim: vec3f = vec3f(pathX(eye.z+9.46),1.85+0.28*(uniforms.altitude-0.5),eye.z+9.46);
    var f: vec3f = normalize(aim-eye);
    var r: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),f));
    return mat3x3f(r,cross(f,r),f);
}

fn camera(t: f32) -> vec3f {
    var eye: vec3f = trail(t);
    if (rigChanged()) {
        let axes = groveAxes(t);
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],3.65);
    }
    return eye;
}

fn groveFrame(t: f32) -> mat3x3f {
    let a = groveAxes(t);
    return mat3x3f(rigDirection(a[0],a[0],a[1],a[2]),rigDirection(a[1],a[0],a[1],a[2]),rigDirection(a[2],a[0],a[1],a[2]));
}

fn lookBack(t: f32) -> f32 {
    if (!rigChanged()) { return 0.0; }
    return 0.5*(1.0-clamp(groveFrame(t)[2].z*1.06,-1.0,1.0));
}

fn viewRay(uv: vec2f, t: f32) -> vec3f {
    var eye: vec3f = camera(t);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/max(1.0,min(uniforms.resolution.y,uniforms.resolution.x*1.24));
    var aim: vec3f = vec3f(pathX(eye.z+9.46),1.85+0.28*(uniforms.altitude-0.5),eye.z+9.46);
    var f: vec3f = normalize(aim-eye);
    var r: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),f));
    if (rigChanged()) { return normalize(groveFrame(t)*vec3f(film*rigFov(),0.98)); }
    return normalize(0.98*f+r*film.x+cross(f,r)*film.y);
}
fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(vec2i(floor((vec2f(i.x,y0))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),hash21(vec2i(floor((vec2f(i.x+1.0,y0))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),u.x),
               mix(hash21(vec2i(floor((vec2f(i.x,y1))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),hash21(vec2i(floor((vec2f(i.x+1.0,y1))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),u.x),u.y);
}

fn mineralAt(p: vec3f, cycles: f32) -> f32 {
    var v: vec3f = p*(cycles*64.0/PERIOD_Z);
    var y: f32 = floor(v.y);
    var f: f32 = fract(v.y);
    var q: vec2f = vec2f(v.x+113.0*y,v.z);
    return mix(mappedNoise(q,cycles*64.0),mappedNoise(q+vec2f(113.0,0.0),cycles*64.0),f*f*(3.0-2.0*f));
}

// Intersect a tapered circular frustum and close each end with a sphere.
// Keep the normal in world coordinates for grazing and wet-bark highlights.
fn limbHit(eye: vec3f, ray: vec3f, a: vec4f, b: vec4f, clipDepth: f32, limit: f32) -> vec4f {
    var axis: vec3f = b.xyz-a.xyz;
    var len: f32 = max(0.001,length(axis));
    axis /= len;
    var q: vec3f = eye-a.xyz;
    var w: f32 = dot(axis,ray);
    var s: f32 = dot(axis,q);
    var slope: f32 = (b.w-a.w)/len;
    var delta: vec3f = q-axis*s;
    var v: vec3f = ray-axis*w;
    var r: f32 = a.w+s*slope;
    var k: f32 = w*slope;
    var A: f32 = dot(v,v)-k*k;
    var B: f32 = dot(v,delta)-k*r;
    var C: f32 = dot(delta,delta)-r*r;
    var disc: f32 = B*B-A*C;
    var d: f32 = limit;
    var normal: vec3f = vec3f(0.0);
    if (disc>0.0 && abs(A)>1e-7) {
        var t: f32 = (-B-sqrt(disc))/A;
        var h: f32 = s+t*w;
        if (h>=0.0 && h<=len && t>clipDepth && t<d) {
            d = t;
            normal = (delta+t*v)-axis*(slope*(r+k*t));
        }
    }
    var nearT: f32 = -dot(q,ray);
    var da: vec3f = q+ray*nearT;
    var da2: f32 = a.w*a.w-dot(da,da);
    if (da2>0.0) {
        var t: f32 = nearT-sqrt(da2);
        if (t>clipDepth && t<d) { d = t; normal = q+t*ray; }
    }
    var db: vec3f = da-axis*len+ray*(w*len);
    var db2: f32 = b.w*b.w-dot(db,db);
    if (db2>0.0) {
        var t: f32 = nearT+w*len-sqrt(db2);
        if (t>clipDepth && t<d) { d = t; normal = q-axis*len+t*ray; }
    }
    return vec4f(normal,d);
}

fn forestTrace(eye: vec3f, ray: vec3f, limit: f32, layer: i32) -> vec4f {
    // A reflected ray only sees geometry above the water plane.
    var clipDepth: f32 = 0.025;
    var caneOrigin: f32 = 0.5*floor(2.0*eye.z-55.0*lookBack(TAU*fract(uniforms.time)))-eye.z;
    if (layer==1) { clipDepth = -eye.y/max(0.0001,ray.y); }
    var uv: vec2f = ray.xy/max(ray.z,0.001)*vec2f(0.3125,0.45)+vec2f(0.5);
    if (rigChanged()) {
        var direction: vec3f = ray;
        if (layer%2==1) { direction.y = -direction.y; }
        var localDir: vec3f = transpose(groveFrame(TAU*fract(uniforms.time)))*direction;
        uv = localDir.xy/max(localDir.z,0.001)*vec2f(0.3125,0.45)+vec2f(0.5);
    }
    var tile: vec2i = vec2i(clamp(uv,vec2f(0.0),vec2f(0.99999))*vec2f(72.0,48.0));
    var closest: vec4f = vec4f(0.0,0.0,0.0,limit);
    var jump: vec4f = textureLoad(standTex,tile+vec2i(0,48*layer),0);
    for (var block: i32 = 0; block<2; block++) {
        var activeSet: u32 = u32(jump[block]);
        for (var j: i32 = 0; j<16; j++) {
            if (activeSet==0u) { break; }
            var lowest: u32 = activeSet & (~activeSet+1u);
            var col: i32 = i32(bitcast<u32>(f32(lowest)) >> 23u)-127;
            activeSet = activeSet & (activeSet-1u);
            var groupId: i32 = block*16+col;
            // Include the two rear stands, cell phase and full cane lean.
            // Cover both rows including the full lean, radius and wind.
            var band: f32 = caneOrigin+f32(groupId);
            if (band-2.94>max(0.0,closest.w*ray.z)) { return closest; }
            if (band<min(0.0,closest.w*ray.z)) { continue; }
            var bits: vec4f = textureLoad(listTex,tile+vec2i((groupId%16)*72,layer*96+48*block),0);
            var left: u32 = u32(bits.x) | (u32(bits.y)<<16u);
            var right: u32 = u32(bits.z) | (u32(bits.w)<<16u);
            for (var i: i32 = 0; i<64; i++) {
                var mask: u32 = left;
                var offset: i32 = 0;
                if (left==0u) { mask = right; offset = 32; }
                if (mask==0u) { break; }
                var lowBit: u32 = mask & (~mask+1u);
                var index: i32 = i32(bitcast<u32>(f32(lowBit)) >> 23u)-127;
                if (offset==0) { left = left & (left-1u); }
                else { right = right & (right-1u); }
                var id: i32 = groupId*64+offset+index;
                var a: vec4f = textureLoad(stemTex,vec2i(id,0),0);
                var b: vec4f = textureLoad(stemTex,vec2i(id,1),0);
                var hit: vec4f = limbHit(eye,ray,a,b,clipDepth,closest.w);
                if (hit.w<closest.w) { closest = vec4f(normalize(hit.xyz+vec3f(0.000001))*(f32(id)+1.0),hit.w); }
            }
        }
    }
    return closest;
}

// The roof, collar, fluted neck and pierced firebox share the same
// profile in both views. The air behind the openings is empty.
fn toro(p: vec3f, size: f32) -> vec2f {
    var r: f32 = length(p.xz);
    var box: f32 = max(abs(p.x),abs(p.z));
    var oct: f32 = max(box,0.7071*(abs(p.x)+abs(p.z)));
    var base: f32 = max(abs(p.y-0.09)-0.137,box-0.319+0.223*p.y);
    var skirt: f32 = max(abs(p.y-0.236)-0.052,oct-0.185+0.46*(p.y-0.23));
    var trunk: f32 = max(abs(p.y-0.503)-0.239,oct-0.102+0.012*sin(p.y*8.22));
    var ring: f32 = max(abs(p.y-0.72)-0.041,oct-0.147);
    var seat: f32 = max(abs(p.y-0.798)-0.061,oct-0.201-0.97*(p.y-0.798));
    seat = min(seat,max(abs(p.y-0.879)-0.032,oct-0.274));
    var chamber: f32 = max(box-0.167,abs(p.y-1.073)-0.169);
    var cutout: f32 = max(min(abs(p.x),abs(p.z))-0.092,abs(p.y-1.073)-0.111);
    chamber = max(chamber,-cutout);
    var apex: f32 = 1.437-0.165*smoothstep(0.02,0.319,oct);
    var rim: f32 = 1.168+0.071*smoothstep(0.244,0.374,oct);
    var cap: f32 = max(oct-0.368,max(rim-p.y,p.y-apex));
    var knob: f32 = length(vec2f(r,1.06*(p.y-1.471)))-0.094;
    var top: f32 = max(abs(p.y-1.571)-0.057,r-0.052+0.61*(p.y-1.571));
    var d: f32 = min(min(min(base,skirt),min(trunk,ring)),min(min(seat,chamber),min(cap,min(knob,top))));
    var flame: f32 = length((p-vec3f(0.0,1.055,0.0))*vec3f(1.04,0.68,1.04))-0.063;
    if (size>0.717 && flame<d) { return vec2f(flame,1.0); }
    return vec2f(d,0.0);
}

fn station(k: f32, side: f32) -> vec4f {
    var id: f32 = wrapMod(k,4.0);
    var seed: f32 = hash21(vec2i(floor((vec2f(id+6.0,side))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
    var a: f32 = 0.75+0.21*seed;
    var z: f32 = (k+0.921+0.13*seed+0.11*side)*6.0;
    var offset: f32 = 1.69+0.11*seed;
    var plinth: f32 = -0.031;
    if (fract(k)>0.1) {
        offset = 1.97+0.18*seed;
        a = 0.624+0.091*seed;
        plinth = 0.019;
    }
    return vec4f(pathX(z)+side*offset,0.081*sin(z*TAU/12.0)+plinth,z,a);
}

fn toroHit(eye: vec3f, ray: vec3f, limit: f32, start: f32) -> vec4f {
    var d: f32 = limit;
    var face: f32 = -1.0;
    var key: f32 = floor(eye.z/6.0-4.0*lookBack(TAU*fract(uniforms.time)))-2.0;
    var sideHit: f32 = 0.0;
    var keyHit: f32 = 0.0;
    for (var j: i32 = 0; j<14; j++) {
        var k: f32 = key+0.5*f32(j);
        if (6.0*k+4.48>eye.z+max(start*ray.z,d*ray.z)) { break; }
        if (6.0*k+7.34<eye.z+min(start*ray.z,d*ray.z)) { continue; }
        for (var i: i32 = 0; i<2; i++) {
            var side: f32 = 2.0*f32(i)-1.0;
            var s: vec4f = textureLoad(stationTex,vec2i(j,i),0);
            var rel: vec3f = eye-s.xyz;
            var a: f32 = start;
            var end: f32 = d;
            if (abs(ray.z)<0.000001) {
                if (abs(rel.z)>0.378*s.w) { continue; }
            } else {
                var z0: f32 = (-0.378*s.w-rel.z)/ray.z;
                var z1: f32 = ( 0.378*s.w-rel.z)/ray.z;
                a = max(start,min(z0,z1));
                end = min(d,max(z0,z1));
            }
            if (end<a) { continue; }
            var mid: vec3f = rel+ray*(0.5*(a+end));
            if (abs(mid.x)>0.378*s.w+0.5*(end-a)*abs(ray.x) || abs(mid.y-0.799*s.w)>0.863*s.w+0.5*(end-a)*abs(ray.y)) { continue; }
            for (var l: i32 = 0; l<45; l++) {
                if (a>=end) { break; }
                var h: vec2f = toro((rel+ray*a)/s.w,s.w);
                if (h.x<0.001+0.00032*a) {
                    d = a;
                    keyHit = k;
                    sideHit = side;
                    face = h.y;
                    break;
                }
                a += s.w*max(0.001,0.81*h.x);
            }
        }
    }
    return vec4f(keyHit,sideHit,face,d);
}

fn lanternLight(place: vec4f, t: f32) -> f32 {
    var f: f32 = 0.67+0.49*uniforms.lanterns;
    var phase: f32 = TAU*place.z/6.0;
    var warm: f32 = smoothstep(0.717,0.757,place.w);
    return warm*f*(0.879+0.086*sin(7.0*t+phase)+0.035*sin(13.0*t-3.0*phase));
}

fn lantern(p: vec3f, ray: vec3f, hit: vec4f, t: f32) -> vec3f {
    var s: vec4f = station(hit.x,hit.y);
    var q: vec3f = (p-s.xyz)/s.w;
    var hot: f32 = lanternLight(s,t);
    if (hit.z>0.5) { return vec3f(0.059,0.039,0.011)+vec3f(5.16,2.19,0.47)*hot; }
    var e: vec2f = vec2f(0.0025,0.0);
    var h: f32 = toro(q,s.w).x;
    var n: vec3f = normalize(vec3f(toro(q+e.xyy,s.w).x,toro(q+e.yxy,s.w).x,toro(q+e.yyx,s.w).x)-vec3f(h)+vec3f(0.000001));
    var lichen: f32 = mineralAt(q,3.0);
    var grit: f32 = mineralAt(q,34.0);
    var dust: f32 = mineralAt(q,58.0);
    var stain: f32 = mineralAt(q,9.0);
    var erosion: f32 = 0.42*stain+0.28*lichen+0.39*grit+0.33*dust;
    var tuft: f32 = smoothstep(0.54,0.86,0.31*n.y+0.73*lichen+0.45*grit-0.224);
    var stone: vec3f = mix(vec3f(0.153,0.147,0.132),vec3f(0.133,0.185,0.052),tuft);
    var surf: vec3f = normalize(n+vec3f(lichen-0.5,grit-0.5,dust-0.5)*0.46);
    var ao: f32 = smoothstep(0.0,0.17,q.y)*(1.0-0.41*exp(-sq((q.y-0.711)*14.7)));
    var base: vec3f = stone*erosion*erosion*(0.43+0.63*grit+0.69*dust)*ao;
    var fill: vec3f = vec3f(0.51,0.566,0.57)+vec3f(0.64,0.84,0.93)*sat(dot(surf,normalize(vec3f(-hit.y,1.82,0.97))));
    var toFire: vec3f = vec3f(0.0,1.06,0.0)-q;
    var light: f32 = sat(dot(surf,normalize(toFire)))*hot*exp(-dot(toFire,toFire)*18.7);
    var shine: f32 = pow(sat(dot(reflect(ray,surf),normalize(vec3f(0.25,0.62,0.89)))),11.0);
    return base*fill+vec3f(1.07,0.382,0.058)*light*(0.73+0.49*grit)+vec3f(0.086,0.117,0.16)*shine;
}

fn stalk(p: vec3f, hit: vec4f, ray: vec3f, t: f32) -> vec3f {
    var id: i32 = i32(round(length(hit.xyz)))-1;
    var foot: vec4f = textureLoad(stemTex,vec2i(clamp(id,0,2047),0),0);
    var n: vec3f = normalize(hit.xyz);
    var seed: f32 = fract(13.73*foot.w+0.42*foot.x);
    var course: f32 = p.y*(1.89+0.48*seed)+4.93*seed;
    var y: f32 = fract(course)-0.5;
    // Close the grain around the entire culm, including its reflected side.
    var az: f32 = atan2(n.x,-n.z+0.00001)/TAU;
    var pitch: f32 = hit.w/(0.765625*max(0.021,foot.w)*TAU*min(uniforms.resolution.y,uniforms.resolution.x*1.24)*max(0.23,-dot(n,ray)));
    var ridge: f32 = smoothstep(0.004,0.018,abs(y+0.015))*(1.0-smoothstep(0.020,0.035,abs(y)));
    var channel: f32 = 1.0-smoothstep(0.0,0.024,abs(y-0.032));
    var grain: f32 = mix(0.5,mappedNoise(vec2f(p.y*1.69,az*123.0+seed*36.0),123.0),1.0-smoothstep(0.33,1.43,pitch*123.0));
    var mold: f32 = mappedNoise(vec2f(p.y*6.92,az*12.0+seed*27.0),12.0);
    var drops: f32 = mix(0.5,mappedNoise(vec2f(p.y*39.83,az*63.0+seed),63.0),1.0-smoothstep(0.36,1.53,pitch*63.0));
    var skin: vec3f = mix(vec3f(0.074,0.142,0.04),vec3f(0.232,0.291,0.125),seed);
    skin = mix(skin,vec3f(0.175,0.181,0.141),smoothstep(0.59,0.85,mold+0.13*drops));
    var bloom: f32 = exp(-max(0.0,y+0.46)*6.7);
    skin += vec3f(0.034,0.048,0.033)*bloom;
    var seam: vec3f = mix(skin,vec3f(0.231,0.211,0.113),0.71*ridge)*(1.0-0.83*channel);
    var normal: vec3f = normalize(n+vec3f(grain-0.5,0.024*(drops-0.4),mold-0.5)*0.14+vec3f(0.0,0.73*ridge,0.0));
    var sky: vec3f = normalize(vec3f(0.28*sign(pathX(p.z)-p.x),0.79,0.56));
    var light: f32 = sat(dot(normal,sky));
    var wet: f32 = pow(sat(dot(reflect(ray,normal),normalize(vec3f(0.32,0.32,0.83)))),37.0);
    var occl: f32 = smoothstep(0.0,0.81,p.y)*(1.0-smoothstep(2.52,7.3,abs(p.x-pathX(p.z))));
    var speckle: f32 = smoothstep(0.81,0.961,drops);
    var inset: f32 = smoothstep(0.28,0.87,mappedNoise(vec2f(p.x*1.93-0.72*p.y,p.z*1.5+0.26*p.y),36.0));
    var lum: vec3f = seam*(0.36+0.88*light+0.22*inset)*(0.17+0.91*grain+0.59*drops+0.12*mold)*(0.64+0.36*inset);
    var rim: f32 = pow(1.0-sat(dot(normal,-ray)),5.0);
    var spec: vec3f = vec3f(0.55,0.75,0.86)*(0.032*rim+0.009*speckle+wet*0.231)*(0.51+uniforms.rain*0.49);
    return (lum+spec)*(0.21+occl*0.79);
}

// Leaf blades grow in opposing fans along a fine drooping rachis.
// The same ranks of sprays occlude the stems, sky and reflected grove.
fn frond(uv: vec2f, key: f32) -> f32 {
    var ax: f32 = abs(uv.x);
    var y: f32 = uv.y+0.38*ax*ax+0.074*sin(3.0*uv.x+key);
    var twig: f32 = 1.0-smoothstep(0.005,0.022,abs(y));
    var width: f32 = 0.264*(1.0-0.32*ax);
    var k: f32 = floor((uv.x+0.61*y)*6.7);
    var w: f32 = fract((uv.x+0.61*y)*6.7);
    var id: f32 = hash21(vec2i(floor((vec2f(k,key))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
    var u: f32 = abs(y)/(width*(0.55+0.83*id));
    var f: f32 = abs(w-0.5+0.179*sin(3.11*u));
    var blade: f32 = 1.0-smoothstep(0.0,0.081,f-0.30*sat(3.65*u*(1.0-u)));
    return max(blade*(1.0-smoothstep(0.89,1.01,u)),twig)*(1.0-smoothstep(0.56,0.96,ax));
}
fn canopy(eye: vec3f, ray: vec3f, limit: f32, bg: vec3f, t: f32, axis: vec3f) -> vec3f {
    var col: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    for (var i: i32 = 0; i<12; i++) {
        var across: f32 = dot(axis,ray);
        if (abs(across)<0.001) { break; }
        var row: f32 = floor(dot(axis,eye)*0.5)+sign(across)*f32(i);
        var k: f32 = wrapMod(row,12.0);
        var d: f32 = (row*2.0+0.75-dot(axis,eye))/across;
        if (d>=limit || through<0.029) { break; }
        if (d<0.61 || eye.y+ray.y*d<0.0) { continue; }
        var p: vec3f = eye+ray*d;
        var x: f32 = p.x-pathX(p.z);
        var outer: f32 = smoothstep(1.87,4.12,abs(x));
        var vault: f32 = smoothstep(2.44,6.41,p.y+0.30*abs(x));
        var edge: f32 = max(vault,0.87*outer);
        if (rigChanged()) {
            // Feather the windward leaves around the tips of the culms.
            edge *= 1.0-smoothstep(9.06,10.85,p.y+0.37*sin(1.83*x+1.1*k));
        }
        if (edge<0.13) { continue; }
        var gust: f32 = 0.16*uniforms.wind*sin(t+0.82*x+2.67*k);
        var q: vec2f = vec2f(x+gust,p.y+0.47*gust)+vec2f(13.5*k,2.65*k);
        if (axis.x>0.5) { q.x = p.z+gust+13.5*k; }
        if (axis.y>0.5) { q.y = p.z+0.47*gust+2.65*k; }
        var bough: f32 = mappedNoise(q*vec2f(0.77,1.17),256.0);
        var clump: f32 = mappedNoise(q*vec2f(2.41,1.96),512.0);
        if (axis.x>0.5) {
            bough = mappedNoise(vec2f(q.y*1.17,q.x*0.75),18.0);
            clump = mappedNoise(vec2f(q.y*1.96,q.x*(58.0/24.0)),58.0);
        } else if (axis.y>0.5) {
            bough = mappedNoise(q*vec2f(0.77,28.0/24.0),28.0);
            clump = mappedNoise(q*vec2f(2.41,47.0/24.0),47.0);
        }
        var mass: f32 = bough*0.52+clump*0.48;
        if (mass+0.25*edge<0.49) { continue; }
        var u: vec2f = vec2f(q.x+0.23*q.y,q.y-0.21*q.x);
        var uvLeaf: vec2f = u*vec2f(0.47,0.99);
        if (axis.x>0.5) {
            uvLeaf = vec2f(u.x*(11.0/24.0),q.y*0.99-q.x*(5.0/24.0));
        } else if (axis.y>0.5) {
            uvLeaf = vec2f(q.x*0.47+q.y*0.125,u.y);
        }
        var strand: f32 = frond((fract(uvLeaf)-vec2f(0.5))*vec2f(1.83,1.03),k);
        var needles: f32 = mappedNoise(vec2f(q.x*23.74+q.y*13.9,q.y*6.73),1024.0);
        var fleck: f32 = mappedNoise(vec2f(q.x*12.37-q.y*10.32,q.y*22.71),2048.0);
        if (axis.x>0.5) {
            needles = mappedNoise(vec2f(q.y*6.73,q.x*23.75+q.y*13.9),570.0);
            fleck = mappedNoise(vec2f(q.y*22.71,q.x*12.375-q.y*10.32),297.0);
        } else if (axis.y>0.5) {
            needles = mappedNoise(vec2f(q.x*23.74,q.y*6.75+q.x*13.9),162.0);
            fleck = mappedNoise(vec2f(q.x*12.37,q.y*22.75-q.x*10.32),546.0);
        }
        var bulk: f32 = mass*0.53+needles*0.32+fleck*0.15;
        var a: f32 = smoothstep(0.658,0.742,bulk+0.167*edge);
        a = max(a,strand*0.99)*smoothstep(0.09,0.65,edge)*smoothstep(0.0,0.66,limit-d);
        a *= smoothstep(0.61,1.34,d)*(1.0-smoothstep(18.3,21.24,d));
        var silver: f32 = smoothstep(0.53,0.92,fleck*0.68+0.51*needles-0.13*clump);
        var back: f32 = sat(1.0-0.15*abs(x))*smoothstep(2.7,7.8,p.y);
        var green: vec3f = mix(vec3f(0.016,0.038,0.011),vec3f(0.142,0.25,0.061),sq(needles)*bough);
        var leavesLit: vec3f = green*(0.54+0.94*fleck+2.59*back)+vec3f(0.105,0.16,0.18)*silver*silver;
        leavesLit *= 1.0-0.36*strand;
        leavesLit += vec3f(0.093,0.138,0.128)*smoothstep(5.8,22.0,d);
        col += leavesLit*a*through;
        through *= 1.0-a;
    }
    return col+bg*through;
}
fn roof(eye: vec3f, ray: vec3f, limit: f32, bg: vec3f, t: f32) -> vec3f {
    // The crowns extend over the path. Cross the lateral rows or
    // overhead boughs when the sightline lies in the main row planes.
    var base: vec3f = canopy(eye,ray,limit,bg,t,vec3f(0.0,0.0,1.0));
    if (!rigChanged()) { return base; }
    var crownView: f32 = smoothstep(6.3,10.5,eye.y)*smoothstep(0.19,0.74,-ray.y);
    if (abs(ray.z)>=0.34 && crownView<=0.0) { return base; }
    var over: f32 = max(crownView,smoothstep(0.52,0.83,abs(ray.y)));
    var side: vec3f = bg;
    if (over<1.0) { side = canopy(eye,ray,limit,bg,t,vec3f(1.0,0.0,0.0)); }
    if (over>0.0) { side = mix(side,canopy(eye,ray,limit,bg,t,vec3f(0.0,1.0,0.0)),over); }
    return mix(side,base,(1.0-crownView)*smoothstep(0.06,0.34,abs(ray.z)));
}

fn groveSky(ray: vec3f) -> vec3f {
    var cleft: f32 = exp(-sq((ray.x-0.07)*4.5))*smoothstep(0.012,0.51,ray.y);
    return vec3f(0.046,0.073,0.058)+vec3f(2.53,3.35,3.44)*cleft;
}
fn humidAir(p: vec3f, ray: vec3f, depth: f32, col: vec3f) -> vec3f {
    var shaft: f32 = pow(sat(dot(ray,normalize(vec3f(0.08,0.42,1.0)))),14.0);
    var distanceFade: f32 = smoothstep(17.0,25.4,depth);
    var haze: f32 = 1.0-exp(-max(0.0,depth-1.40)*(0.043+0.039*uniforms.mist));
    var fog: vec3f = vec3f(0.134,0.171,0.157)+vec3f(0.81,0.924,0.961)*shaft;
    var c: vec3f = mix(col,fog,haze*haze);
    if (distanceFade>0.0) {
        var t: f32 = TAU*fract(uniforms.time);
        var eye: vec3f = camera(t);
        var farColor: vec3f = groveSky(ray);
        for (var j: i32 = 0; j<4; j++) {
            var i: f32 = f32(j);
            var q: vec3f = eye+ray*(43.0-i*4.84);
            var x: f32 = q.x-pathX(q.z);
            var rise: f32 = 1.97+abs(x)*0.94+0.23*sin(x*1.58)+0.82*(3.0-i);
            var tier: f32 = mineralAt(q*vec3f(0.63,0.61,1.0),1.0);
            var foliage: f32 = mineralAt(q,3.0);
            var edge: f32 = rise+tier*2.43+foliage*1.08;
            var stand: f32 = mappedNoise(vec2f(x*2.86+q.y*0.21,q.z),24.0);
            var seeds: f32 = mappedNoise(vec2f(x*14.71+q.y*7.23,q.z*6.0),144.0);
            var mask: f32 = smoothstep(-0.97,0.46,edge-q.y);
            var gap: f32 = 1.0-smoothstep(0.46,0.78,stand);
            var leavesColor: vec3f = vec3f(0.017,0.039,0.011)*(0.48*seeds+0.51*tier+foliage);
            var distant: f32 = mappedNoise(vec2f(x*3.9+q.y*0.41,q.y*0.63),64.0);
            var leaf: f32 = mappedNoise(vec2f(x*16.3+q.y*2.7,q.y*14.61),128.0);
            var distanceMist: vec3f = fog*(0.758-0.103*i)*(0.32+0.26*tier+0.11*seeds+0.52*distant+0.48*leaf);
            farColor = mix(farColor,distanceMist+leavesColor,mask*(0.71+0.23*gap));
        }
        c = mix(c,farColor,distanceFade);
    }
    return c;
}
// Continue the banks under the outer rows. Fold only the forest
// floor, never the central path or the drainage channel.
fn bankX(x: f32) -> f32 {
    if (abs(x)<=5.95 || !rigChanged()) { return x; }
    return sign(x)*(4.05+abs(wrapMod(abs(x)-5.95,3.8)-1.9));
}

fn readBed(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(clamp(bankX(p.x)*53.333333+319.5,0.0,638.999),clamp(wrapMod(p.y/0.025-0.5,960.0),0.0,959.9999));
    var i: vec2i = vec2i(q);
    var j: vec2i = vec2i(i.x,(i.y+1)%960);
    var f: vec2f = fract(q);
    return mix(mix(textureLoad(bedTex,i,0),textureLoad(bedTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(bedTex,j,0),textureLoad(bedTex,j+vec2i(1,0),0),f.x),f.y);
}

fn heightAt(p: vec2f) -> f32 {
    var q: vec2f = vec2f(clamp(bankX(p.x)*53.333333+319.5,0.0,638.999),clamp(wrapMod(p.y/0.025-0.5,960.0),0.0,959.9999));
    var c: vec4f = textureLoad(patchTex,vec2i(q),0);
    var f: vec2f = fract(q);
    return mix(mix(c.x,c.y,f.x),mix(c.z,c.w,f.x),f.y);
}

fn floorDepth(eye: vec3f, ray: vec3f) -> f32 {
    var d: f32 = 0.63;
    var prev: f32 = 0.0;
    var entry: f32 = 0.0;
    if (rigChanged()) {
        if (eye.y>4.05) {
            if (ray.y>=-0.0001) { return -1.0; }
            entry = (4.05-eye.y)/ray.y;
        }
        prev = entry;
        d = entry+0.005;
    }
    for (var i: i32 = 0; i<224; i++) {
        var p: vec3f = eye+d*ray;
        if (rigChanged()) {
            if (p.y>4.06 || d-entry>=26.5) { break; }
        } else if (abs(p.x)>5.95 || p.y>3.78 || d>=26.5) { break; }
        var delta: f32 = p.y-heightAt(p.xz);
        if (delta<=0.0) {
            var lo: f32 = prev;
            var hi: f32 = d;
            for (var j: i32 = 0; j<6; j++) {
                var mid: f32 = 0.5*(lo+hi);
                var pt: vec3f = eye+ray*mid;
                if (pt.y<heightAt(pt.xz)) { hi = mid; } else { lo = mid; }
            }
            return hi;
        }
        prev = d;
        var clearance: f32 = max(0.0,1.75-abs(p.x-pathX(p.z)))/max(0.08,abs(ray.x)+0.56*abs(ray.z));
        var stride: f32 = max(0.0,p.y-0.156)/max(0.022,-ray.y);
        var grazing: f32 = max(0.0,f32(i)-93.0);
        var advance: f32 = 0.008+0.0021*(d-entry)+0.000024*grazing*grazing;
        d += max(max(advance,0.264*delta),min(clearance,stride));
    }
    return -1.0;
}

// Distort the mirror image around local impacts in the gutter and
// shallow depressions in the stone. The mirror pass uses a virtual eye.
fn reflection(uv: vec2f) -> vec3f {
    var extent: vec2f = vec2f(textureDimensions(mirrorTex,0));
    var q: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var i: vec2i = vec2i(q);
    var f: vec2f = fract(q);
    return mix(mix(textureLoad(mirrorTex,i,0).rgb,textureLoad(mirrorTex,i+vec2i(1,0),0).rgb,f.x),
               mix(textureLoad(mirrorTex,i+vec2i(0,1),0).rgb,textureLoad(mirrorTex,i+vec2i(1),0).rgb,f.x),f.y);
}

fn ripple(p: vec2f, t: f32) -> vec2f {
    var uv: vec2f = p*3.0;
    var cell: vec2f = floor(uv);
    var id: vec2f = vec2f(cell.x,wrapMod(cell.y,72.0));
    var seed: f32 = hash21(vec2i(floor((id)*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
    var r: vec2f = fract(uv)-vec2f(0.34)-0.32*vec2f(seed,hash21(vec2i(floor((id+vec2f(31.0,4.0))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))));
    var h: f32 = length(r);
    var phase: f32 = fract(t*3.0/TAU+seed);
    var wave: f32 = h-0.32*phase;
    var d: f32 = sin(wave*71.0)*exp(-sq(wave*12.0))*(1.0-phase);
    return r/max(0.01,h)*d*smoothstep(0.0,0.11,phase)*(1.0-smoothstep(0.225,0.332,h));
}

// Project the pixel onto the sloping pavement. Integrate microstructure
// into its mean as the sample spans more than a noise cell.
fn gravel(p: vec3f, freq: f32, span: f32) -> f32 {
    var fade: f32 = smoothstep(0.34,1.35,span*freq);
    if (fade>=1.0) { return 0.5; }
    return mix(mineralAt(p,freq),0.5,fade);
}

fn paving(uv: vec2f, p: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var x: f32 = abs(p.x-pathX(p.z));
    var bed: vec4f = readBed(p.xz);
    var e: vec2f = vec2f(0.012+0.0011*depth,0.0);
    var g: vec2f = vec2f(heightAt(p.xz-e)-heightAt(p.xz+e),heightAt(p.xz-e.yx)-heightAt(p.xz+e.yx));
    var n: vec3f = normalize(vec3f(g.x,2.0*e.x,g.y));
    var footprint: f32 = depth/(0.765625*0.98*min(uniforms.resolution.y,uniforms.resolution.x*1.24)*max(0.16,abs(dot(n,ray))));
    var span: f32 = footprint*(64.0/PERIOD_Z);
    var grit: f32 = gravel(p,29.0,span);
    var mica: f32 = gravel(p,46.0,span);
    var vein: f32 = gravel(p,4.0,span);
    var patchy: f32 = gravel(p,1.0,span);
    var chips: f32 = gravel(p,13.0,span);
    var dirt: f32 = 0.51*grit+0.26*mica+0.33*chips+0.38*vein;
    var stone: vec3f = mix(vec3f(0.079,0.086,0.09),vec3f(0.264,0.253,0.231),bed.z);
    var joint: f32 = 1.0-bed.y;
    var wet: f32 = sat(bed.w*0.88+uniforms.rain*0.32-0.16*chips);
    var growth: f32 = smoothstep(0.616,0.833,0.26*patchy+0.26*vein+0.31*chips+0.16*grit+0.16*joint);
    var moss: vec3f = mix(vec3f(0.017,0.037,0.006),vec3f(0.114,0.197,0.048),dirt*grit);
    var base: vec3f = mix(stone,moss,growth);
    var ao: f32 = 0.67+0.33*bed.y;
    if (x>=1.51 && x<1.70) {
        base = vec3f(0.011,0.018,0.012);
        wet = 1.0;
        n = vec3f(0.0,1.0,0.0);
    } else if (x>=1.70) {
        var dark: f32 = smoothstep(0.54,0.78,0.65*bed.y+0.51*patchy);
        var soil: vec3f = mix(vec3f(0.085,0.058,0.029),vec3f(0.14,0.132,0.099),bed.z);
        base = mix(soil,moss,smoothstep(0.32,0.74,0.63*dirt+0.36*patchy+0.18*n.y-0.35*dark));
        ao = smoothstep(0.13,0.71,bed.w)*0.64+0.36;
        wet = 0.08+0.13*dark;
        var straw: f32 = mappedNoise(vec2f(p.x*68.31+63.1*p.y-0.126*sin(p.z*TAU),p.z*11.0),264.0);
        base += vec3f(0.206,0.146,0.066)*smoothstep(0.68,0.885,straw)*(1.0-smoothstep(0.008,0.024,footprint));
    }
    var sky: vec3f = vec3f(0.84,0.97,1.09)*(0.42+0.58*sat(n.y));
    var aoLamp: f32 = 1.0;
    var light: vec3f = vec3f(0.0);
    var glint: f32 = 0.0;
    var k: f32 = floor(p.z/6.0-0.914);
    for (var j: i32 = -1; j<2; j++) {
        for (var m: i32 = 0; m<2; m++) {
            var s: vec4f = station(k+f32(j),2.0*f32(m)-1.0);
            var l: vec3f = s.xyz-p;
            aoLamp *= 1.0-0.93*exp(-dot(l.xz,l.xz)*8.13);
            l.y += s.w*1.06;
            var pathLight: f32 = lanternLight(s,t);
            var bounce: vec3f = normalize(l);
            var shine: f32 = sat(dot(bounce,reflect(ray,vec3f(0.0,1.0,0.0))));
            glint += pathLight*pow(shine,24.0)*exp(-sq((ray.x-bounce.x)*7.0)-0.11*dot(l,l));
            light += vec3f(0.317,0.146,0.032)*pathLight*sat(dot(n,normalize(l)))*exp(-dot(l,l)*0.71);
        }
    }
    var rgb: vec3f = base*(sky+light)*aoLamp*ao*sq(0.032+1.28*dirt);
    if (x>=1.7) {
        var mud: f32 = smoothstep(0.31,0.78,vein*0.54+patchy*0.58);
        rgb = mix(rgb,vec3f(0.093,0.066,0.04)*dirt,0.33*mud);
    }
    if (x<1.7) {
        var rippleN: vec2f = uniforms.rain*(1.0-smoothstep(0.012,0.046,footprint))*(ripple(p.xz,t)+0.74*ripple(p.xz+vec2f(2.61,0.48),t));
        var gutter: f32 = smoothstep(1.46,1.51,x);
        var offset: vec2f = n.xz*0.179+vec2f(grit-0.5,mica-0.5)*mix(0.029,0.006,gutter)+rippleN*0.035;
        var reflected: vec3f = reflection(uv+offset);
        var fres: f32 = 0.191+0.69*pow(1.0-sat(-dot(n,ray)),3.0);
        var mask: f32 = sat(1.09*wet+0.31*vein)*(1.0-0.86*growth);
        rgb = mix(rgb,reflected,mask*fres);
        rgb += vec3f(0.774,0.323,0.066)*glint*mask*sat(0.13+0.8*grit+0.54*n.x);
        rgb += vec3f(0.116,0.154,0.16)*length(rippleN)*wet;
    }
    return rgb;
}

// Each crown grows out of the sampled bank. Intersect the arch of the
// fronds, then cut the radial pinnae back toward each central stem.
fn ferns(eye: vec3f, ray: vec3f, bg: vec4f, t: f32, layer: i32, clipDepth: f32) -> vec4f {
    // Composite the two closest silhouettes back to front. Faint
    // tips transmit the depth behind them to the rain and mist.
    var nearLeaf: vec4f = vec4f(0.0);
    var farLeaf: vec4f = vec4f(0.0);
    var firstD: f32 = bg.a;
    var secondD: f32 = bg.a;
    var fernOrigin: f32 = floor(1.5*eye.z-39.0*lookBack(TAU*fract(uniforms.time)))-1.5*eye.z;
    var uv: vec2f = ray.xy/max(ray.z,0.001)*vec2f(0.3125,0.45)+vec2f(0.5);
    if (rigChanged()) {
        var direction: vec3f = ray;
        if (layer%2==1) { direction.y = -direction.y; }
        var localDir: vec3f = transpose(groveFrame(TAU*fract(uniforms.time)))*direction;
        uv = localDir.xy/max(localDir.z,0.001)*vec2f(0.3125,0.45)+vec2f(0.5);
    }
    var tile: vec2i = vec2i(clamp(uv,vec2f(0.0),vec2f(0.99999))*vec2f(72.0,48.0));
    var A: f32 = dot(ray.xz,ray.xz);
    var jump: vec4f = textureLoad(standTex,tile+vec2i(0,48*layer),0);
    for (var block: i32 = 0; block<2; block++) {
        var activeSet: u32 = u32(jump[block]);
        for (var j: i32 = 0; j<16; j++) {
            if (activeSet==0u) { break; }
            var lowest: u32 = activeSet & (~activeSet+1u);
            var groupIndex: i32 = i32(bitcast<u32>(f32(lowest)) >> 23u)-127;
            activeSet = activeSet & (activeSet-1u);
            var groupId: i32 = block*16+groupIndex;
            var rowZ: f32 = fernOrigin+f32(groupId*2);
            if (rowZ-12.66>max(0.0,1.5*secondD*ray.z)) { break; }
            if (rowZ-9.30<min(0.0,1.5*secondD*ray.z)) { continue; }
            var bits: vec4f = textureLoad(listTex,tile+vec2i((groupId%16)*72,layer*96+48*block),0);
            var left: u32 = u32(bits.x) | (u32(bits.y)<<16u);
            var right: u32 = u32(bits.z) | (u32(bits.w)<<16u);
            for (var i: i32 = 0; i<64; i++) {
                var mask: u32 = left;
                var offset: i32 = 0;
                if (left==0u) { mask = right; offset = 32; }
                if (mask==0u) { break; }
                var lowBit: u32 = mask & (~mask+1u);
                var index: i32 = i32(bitcast<u32>(f32(lowBit)) >> 23u)-127;
                if (offset==0) { left = left & (left-1u); }
                else { right = right & (right-1u); }
                var id: i32 = groupId*64+offset+index;
                var bush: vec4f = textureLoad(stemTex,vec2i(id,2),0);
                var root: vec2f = bush.xz;
                var radius: f32 = bush.w;
                var q: vec2f = eye.xz-root;
                var along: f32 = dot(q,ray.xz);
                var D: f32 = along*along-A*(dot(q,q)-radius*radius);
                if (D<0.0 || along>0.0) { continue; }
                var seed: vec4f = textureLoad(stemTex,vec2i(id,3),0);
                var key: vec2f = seed.xy;
                var a: f32 = seed.z;
                var b: f32 = seed.w;
                var h: f32 = 0.24+0.28*b;
                var rootY: f32 = bush.y;
                var inv: f32 = radius*radius/h;
                var B: f32 = along+0.5*ray.y*inv;
                var C: f32 = dot(q,q)+(eye.y-rootY-h)*inv;
                var disc: f32 = B*B-A*C;
                if (disc<0.0) { continue; }
                for (var side: i32 = 0; side<2; side++) {
                    var d: f32 = (-B+(2.0*f32(side)-1.0)*sqrt(disc))/max(0.001,A);
                    if (d>secondD || d<max(0.2,clipDepth)) { continue; }
                    var leaf: vec2f = q+ray.xz*d;
                    var u: f32 = length(leaf)/radius;
                    if (u>1.0) { continue; }
                    var tilt: f32 = 0.082*uniforms.wind*sin(t+2.9*root.x+3.7*b);
                    var angle: f32 = atan2(leaf.y,leaf.x+0.000001)+tilt+1.31*a;
                    var count: f32 = 7.0+floor(5.0*b);
                    var w: f32 = (angle+0.142*u*u*sin(angle*3.0+4.35*a))*count/TAU;
                    var ribs: f32 = hash21(vec2i(floor((vec2f(wrapMod(floor(w),count),key.y+key.x))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
                    u *= 0.91+0.33*ribs;
                    var az: f32 = abs(fract(w)-0.5)*u;
                    var taper: f32 = 4.0*u*(1.0-u);
                    var blade: f32 = 0.184*taper*abs(sin((u*15.0-az*5.2)*3.14159))+0.007;
                    var opacity: f32 = 1.0-smoothstep(blade-0.011,blade+0.012,az);
                    if (opacity<0.04) { continue; }
                    var vein: f32 = 1.0-smoothstep(0.0,0.014,az);
                    var shine: f32 = sq(sat(0.46+0.61*cos(angle+0.76)*u+0.19*cos(u*71.1)));
                    var scatter: f32 = 0.16+0.43*b+0.35*sq(sin(28.0*az+11.3*u));
                    var fern: vec3f = mix(vec3f(0.025,0.076,0.008),vec3f(0.229,0.383,0.053),scatter);
                    fern *= (0.17+0.51*taper+0.32*vein)*(0.31+1.06*ribs);
                    fern += vec3f(0.127,0.194,0.21)*shine*scatter*scatter;
                    var sideLight: f32 = sign(root.x-pathX(root.y));
                    var stationId: f32 = floor(root.y/6.0-0.49-0.11*sideLight);
                    var fixture: vec4f = station(stationId,sideLight);
                    var delta: vec3f = fixture.xyz+vec3f(0.0,1.06*fixture.w,0.0)-(eye+ray*d);
                    var glow: f32 = lanternLight(fixture,t)*exp(-2.18*dot(delta,delta));
                    fern += vec3f(0.438,0.252,0.047)*glow*(0.37+0.64*vein+shine);
                    if (d<firstD) {
                        secondD = firstD;
                        farLeaf = nearLeaf;
                        firstD = d;
                        nearLeaf = vec4f(fern,opacity);
                    } else {
                        secondD = d;
                        farLeaf = vec4f(fern,opacity);
                    }
                }
            }
        }
    }
    var behind: vec3f = mix(bg.rgb,farLeaf.rgb,farLeaf.a);
    var depth: f32 = bg.a;
    if (farLeaf.a>=0.5) { depth = secondD; }
    if (nearLeaf.a>=0.5) { depth = firstD; }
    return vec4f(mix(behind,nearLeaf.rgb,nearLeaf.a),depth);
}

fn crowns(eye: vec3f, ray: vec3f, depth: f32, bg: vec3f, t: f32) -> vec3f {
    // The same wet foliage seen from above. Integrate between the cane
    // tips and the bent branches, stopping at the first solid object.
    var cloud: vec3f = vec3f(0.364,0.441,0.418);
    var zenith: vec3f = vec3f(0.174,0.296,0.349)+vec3f(0.27)*pow(sat(dot(ray,normalize(vec3f(0.15,0.46,1.0)))),9.0);
    var air: vec3f = mix(cloud,zenith,smoothstep(-0.02,0.54,ray.y));
    if (ray.y>=-0.001 && eye.y>=12.45) { return air; }
    var reach: f32 = min(118.0,(eye.y-10.62)/max(0.001,-ray.y));
    var mistDistance: f32 = max(0.0,reach);
    var haze: f32 = mix(1.0-exp(-mistDistance*0.014),1.0,smoothstep(51.0,111.0,mistDistance));
    if (haze>=1.0) { return air; }
    var farBlend: f32 = smoothstep(17.2,30.0,reach);
    var under: vec3f = mix(bg,vec3f(0.031,0.061,0.037),farBlend);
    var top: f32 = max(0.0,(eye.y-12.45)/max(0.001,-ray.y));
    var stride: f32 = min(2.6,0.53/max(0.055,-ray.y));
    var endAt: f32 = mix(depth,122.0,farBlend);
    var lit: vec3f = vec3f(0.0);
    var trans: f32 = 1.0;
    for (var j: i32 = 0; j<10; j++) {
        var d: f32 = top+(f32(j)+0.31)*stride;
        if (d>endAt || d>116.0 || trans<0.028) { break; }
        var p: vec3f = eye+ray*d;
        if (p.y<7.22 || p.y>12.45) { break; }
        var x: f32 = p.x-pathX(p.z);
        var lane: f32 = smoothstep(0.38,2.96,abs(x));
        var gust: f32 = uniforms.wind*0.18*sin(2.0*t+0.53*p.x+TAU*(p.z/8.0));
        var q: vec2f = vec2f(p.x+gust,p.z);
        var bank: f32 = mappedNoise(q*vec2f(0.41,10.0/24.0),10.0);
        var spray: f32 = mappedNoise(q*vec2f(1.97,37.0/24.0)+p.y*0.33,37.0);
        var high: f32 = 11.02+0.98*bank+0.41*spray-1.97*(1.0-lane);
        var fill: f32 = smoothstep(-0.23,0.48,high-p.y);
        if (fill<=0.0) { continue; }
        var tips: vec2f = vec2f(q.x*1.3+q.y*0.25,q.y*1.5-0.34*q.x)+p.y*0.37;
        var sprig: f32 = frond((fract(tips)-vec2f(0.5))*vec2f(1.65,1.12),floor(p.y*1.4));
        var blade: f32 = mappedNoise(vec2f(13.13*q.x+9.0*q.y,16.0*q.y-3.14*q.x)+p.y*2.88,384.0);
        var a: f32 = fill*max(sprig,smoothstep(0.27,0.76,0.71*blade+0.39*spray+0.14*lane))*mix(0.34,1.0,lane);
        var shade: f32 = smoothstep(7.22,11.8,p.y)*(0.53+0.47*bank);
        var leaf: vec3f = mix(vec3f(0.016,0.038,0.011),vec3f(0.19,0.316,0.09),shade)*(0.58+0.67*blade);
        leaf += vec3f(0.20,0.28,0.26)*smoothstep(0.72,0.96,blade)*shade;
        lit += trans*a*leaf;
        trans *= 1.0-a;
    }
    return mix(lit+trans*under,air,haze);
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = TAU*fract(uniforms.time);
    var eye: vec3f = camera(t);
    var ray: vec3f = viewRay(uv,t);
    if (rigChanged() && eye.y<heightAt(eye.xz)) {
        return vec4f(0.002,0.003,0.001,0.0);
    }
    var floorT: f32 = floorDepth(eye,ray);
    var groundT: f32 = floorT;
    if (floorT<0.0) { floorT = 27.0; }
    var clipDepth: f32 = 0.027;
    var lamp: vec4f = toroHit(eye,ray,floorT,clipDepth);
    var canes: vec4f = forestTrace(eye,ray,lamp.w,0);
    var depth: f32 = canes.w;
    var p: vec3f = eye+ray*depth;
    var col: vec3f = groveSky(ray);
    if (depth<lamp.w) { col = stalk(p,canes,ray,t); }
    else if (lamp.z>=0.0) { col = lantern(p,ray,lamp,t); }
    else if (groundT>=0.0) { col = paving(uv,p,ray,depth,t); }
    var flora: vec4f = ferns(eye,ray,vec4f(col,depth),t,2,clipDepth);
    depth = flora.a;
    p = eye+depth*ray;
    col = flora.rgb;
    // Measure the bank haze from the crown when looking down from above.
    var airT: f32 = depth;
    if (groundT>=0.0 && eye.y>10.62 && ray.y<0.0) {
        airT = max(0.0,depth-(10.62-eye.y)/ray.y);
    }
    col = humidAir(p,ray,airT,col);
    var above: f32 = smoothstep(8.42,11.72,eye.y);
    if (above<1.0) { col = roof(eye,ray,depth,col,t); }
    if (above>0.0) { col = mix(col,crowns(eye,ray,depth,col,t),above); }
    return vec4f(max(col,vec3f(0.0)),depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
