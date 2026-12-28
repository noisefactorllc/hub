// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    corrosion: f32,
    mistDepth: f32,
    wetness: f32,
    cutting: f32,
    sprayMist: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var embersTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;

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

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c,vec3f(0.0));
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = dot(light,vec3f(0.24,0.68,0.08));
    var hot: f32 = smoothstep(1.2,6.0,y);
    var x: vec3f = mix(light,vec3f(y),0.26*hot);
    var film: vec3f = x*(x+vec3f(0.046))/(x*(x+vec3f(0.25))+vec3f(0.32));
    var colorGain: vec3f = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn yard() -> f32 { return 48.0*fract(uniforms.travel); }
fn saw(z: f32, scale: f32) -> f32 { return z-scale*floor(z/scale); }
fn center(z: f32, scale: f32) -> f32 { return z-scale*floor(z/scale+0.5); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(6) var<uniform> alpha: f32;
@group(0) @binding(7) var inputTex: texture_2d<f32>;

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

fn choirView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = clockPhase();
    return vec3f((uniforms.approach-0.5)*0.831+0.037*sin(5.0*t),1.011+0.571*uniforms.altitude+0.013*sin(16.0*t),yard());
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
    var outboard: f32 = max(0.0,abs(eye.x)-1.18);
    var flank: f32 = mix(1.34,3.67,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(1.18,abs(eye.x))+outboard/(1.0+outboard/flank));
    var railClearance: f32 = 0.39+0.36*smoothstep(0.75,1.72,abs(eye.x));
    eye.y = max(railClearance,eye.y);
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var narrow: f32 = 1.0-smoothstep(0.51,1.76,uniforms.resolution.x/uniforms.resolution.y);
    var f: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.31);
    if (rigChanged()) { f *= rigFov(); }
    f = turn(f,0.0071*sin(7.0*t)+0.0061*sin(13.0*t));
    var yz: vec2f = turn(vec2f(f.y,0.939-0.271*narrow),-0.117-0.021*cos(2.0*t)-0.071*narrow);
    var xz: vec2f = turn(vec2f(f.x,yz.y),0.097*(uniforms.approach-0.5)+0.011*cos(3.0*t));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn rustNoise(p: vec2f, cells: f32) -> f32 {
    var q: vec2f = vec2f(p.x,p.y*cells/48.0);
    var f: vec2f = fract(q);
    f = f*f*(vec2f(3.0)-2.0*f);
    var a: vec2f = floor(q);
    var y: f32 = saw(a.y,cells);
    var z: f32 = saw(a.y+1.0,cells);
    return mix(mix(hashCell(vec2i(vec2f(a.x,y))),hashCell(vec2i(vec2f(a.x+1.0,y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,z))),hashCell(vec2i(vec2f(a.x+1.0,z))),f.x),f.y);
}

fn arcZ(t: f32) -> f32 { return 12.61+0.93*sin(2.0*t); }
fn arcY(t: f32) -> f32 { return 5.617+0.717*cos(2.0*t)+0.147*sin(6.0*t); }
fn arcPower(t: f32) -> f32 {
    return uniforms.cutting*(0.871+0.117*sin(22.0*t)+0.17*sin(51.0*t)+0.061*cos(7.0*t));
}
fn arcSource(z: f32, t: f32) -> vec3f {
    return vec3f(5.571,arcY(t),z);
}
// Integrate each grain of metal between exposure endpoints. Perspective
// and defocus come from its distance to the ray, in metres.
fn axialSpray(eye: vec3f, ray: vec3f, limit: f32, t: f32, reflected: bool) -> vec3f {
    var z0: f32 = arcZ(t);
    var heading: f32 = 2.0*step(0.0,ray.z)-1.0;
    var d0: f32 = saw((z0-eye.z)*heading+1.0,24.0)-1.0;
    var light: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j < 3; j++) {
        var z: f32 = d0+24.0*f32(j);
        if (z < -1.0 || z > 46.0) { continue; }
        var d: f32 = z/max(0.05,abs(ray.z));
        var src: vec3f = arcSource(z*heading+eye.z,t);
        var q: vec3f = eye+ray*d-src;
        if (abs(q.x+1.771)>4.261 || q.y > 2.1 || q.y < -8.1 || d > limit+2.71) { continue; }
        var nearFade: f32 = smoothstep(1.311,4.611,z);
        var fog: f32 = nearFade*(1.0-smoothstep(21.0,45.0,z));
        var rad: f32 = length(q.xy);
        var arc: f32 = 2.71*bell(rad*7.31)+0.38*bell(rad*2.117)+31.13*bell(rad*28.31);
        var flare: f32 = bell(q.y*71.71)*bell(q.x*1.461);
        light += fog*arcPower(t)*vec3f(0.731,1.117,3.41)*(arc+flare)*smoothstep(-0.11,0.0,limit-d);

        var tile: vec2i = vec2i(floor((q.xy+vec2f(6.5,8.5))/0.4375));
        if (tile.x < 0 || tile.x >= 24 || tile.y < 0 || tile.y >= 24) { continue; }
        tile.y += j*48;
        if (reflected) { tile.y += 24; }
        for (var k: i32 = 0; k < 4; k++) {
            var words: vec4f = textureLoad(binsTex,tile+vec2i(24*k,0),0);
            if (dot(words,vec4f(1.0)) < 0.5) { continue; }
            for (var c: i32 = 0; c < 4; c++) {
                var bits: u32 = u32(words[c]);
                for (var i: i32 = 0; i < 20; i++) {
                    if (bits == 0u) { break; }
                    var index: i32 = k*80+c*20+i32(log2(f32(bits & (0u-bits)))+0.1);
                    bits = bits & (bits-1u);
                    var local: vec4f = textureLoad(embersTex,vec2i(index,0),0);
                    var motion: vec4f = textureLoad(embersTex,vec2i(index,1),0);
                    var pos: vec3f = src+local.xyz;
                    var v: vec3f = motion.xyz;
                    var age: f32 = local.a;
                    var u: f32 = min(1.0,1.29*age);
                    var dist: f32 = dot(pos-eye,ray);
                    if (dist >= limit || dist < 0.0) { continue; }
                    var cp: vec3f = pos-eye-ray*dist;
                    var dv: vec3f = v-ray*dot(v,ray);
                    var s: f32 = clamp(dot(cp,dv)/max(0.001,dot(dv,dv)),0.0,motion.a);
                    var radius: f32 = 0.0039+0.00031*dist+0.00057*abs(dist-13.0*uniforms.focus);
                    if (reflected) { radius *= 2.31; }
                    var offset: vec3f = (cp-s*dv)/radius;
                    var sqD: f32 = dot(offset,offset);
                    var spark: f32 = exp(-sqD)+0.021*exp(-sqD*0.019);
                    light += mix(vec3f(31.11,10.17,0.911),vec3f(9.171,1.337,0.071),u)*uniforms.cutting*fog*spark*(1.0-smoothstep(0.89,1.0,age));
                }
            }
        }
    }
    return light;
}
// Integrate the sparks along the visible ray, including rays parallel
// to a torch plane. Reflected paths begin at the water surface.
fn spray(eye: vec3f, ray: vec3f, limit: f32, t: f32, reflected: bool) -> vec3f {
    var amount: f32 = choirView();
    var original: vec3f = vec3f(0.0);
    if (amount<1.0) { original = axialSpray(eye,ray,limit,t,reflected); }
    if (amount<=0.0) { return original; }
    var slope: vec2f = ray.xy/max(abs(ray.xy)+vec2f(abs(ray.z)),vec2f(0.0000001));
    var tile: vec2i = clamp(vec2i(floor((slope+vec2f(1.0))*12.0)),vec2i(0),vec2i(23));
    tile.y += 96;
    var nearD: f32 = 0.001;
    if (reflected) {
        tile.y += 24;
        nearD = -eye.y/max(ray.y,0.000001);
    }
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    var d0: f32 = center(arcZ(t)-eye.z,24.0);
    var light: vec3f = vec3f(0.0);
    for (var j: i32 = -2; j<=2; j++) {
        var z: f32 = d0+24.0*f32(j);
        if (abs(z)>48.1) { continue; }
        var src: vec3f = vec3f(5.571-eye.x,arcY(t)-eye.y,z);
        var a: vec3f = (src-vec3f(7.37,8.63,4.86))*inv;
        var b: vec3f = (src+vec3f(2.71,2.21,4.86))*inv;
        var lo: vec3f = min(a,b);
        var hi: vec3f = max(a,b);
        if (max(nearD,max(lo.x,max(lo.y,lo.z)))>min(limit+0.11,min(hi.x,min(hi.y,hi.z)))) { continue; }
        var along: f32 = dot(src,ray);
        var delta: vec3f = src-along*ray;
        var rad: f32 = length(delta);
        var arc: f32 = 2.71*bell(rad*7.31)+0.38*bell(rad*2.117)+31.13*bell(rad*28.31);
        var flare: f32 = bell(delta.y*71.71)*bell(length(delta.xz)*1.461);
        var fog: f32 = (1.0-smoothstep(21.0,45.0,along))*smoothstep(nearD,nearD+0.051,along);
        light += fog*arcPower(t)*vec3f(0.731,1.117,3.41)*(arc+flare)*smoothstep(-0.11,0.0,limit-along);
        for (var k: i32 = 0; k<4; k++) {
            var words: vec4f = textureLoad(binsTex,tile+vec2i(24*k,0),0);
            for (var c: i32 = 0; c<4; c++) {
                var bits: u32 = u32(words[c]);
                for (var i: i32 = 0; i<20; i++) {
                    if (bits==0u) { break; }
                    var index: i32 = k*80+c*20+i32(bitcast<u32>(f32(bits & (0u-bits)))>>23u)-127;
                    bits &= bits-1u;
                    var local: vec4f = textureLoad(embersTex,vec2i(index,0),0);
                    var motion: vec4f = textureLoad(embersTex,vec2i(index,1),0);
                    var pos: vec3f = src+local.xyz;
                    var head: f32 = dot(pos,ray);
                    var reach: f32 = dot(motion.xyz,ray);
                    var farD: f32 = min(limit,45.0);
                    var tail: f32 = head-motion.a*reach;
                    if (max(head,tail)<=nearD || min(head,tail)>=farD) { continue; }
                    var start: f32 = 0.0;
                    var stop: f32 = motion.a;
                    if (abs(reach)>0.000001) {
                        var t0: f32 = (head-nearD)/reach;
                        var t1: f32 = (head-farD)/reach;
                        start = max(start,min(t0,t1));
                        stop = min(stop,max(t0,t1));
                    }
                    if (stop<=start) { continue; }
                    var cp: vec3f = pos-ray*head;
                    var dv: vec3f = motion.xyz-ray*reach;
                    var s: f32 = clamp(dot(cp,dv)/max(0.000001,dot(dv,dv)),start,stop);
                    var dist: f32 = head-s*reach;
                    var radius: f32 = 0.0039+0.00031*dist+0.00057*abs(dist-13.0*uniforms.focus);
                    if (reflected) { radius *= 2.31; }
                    var offset: vec3f = (cp-s*dv)/radius;
                    var sqD: f32 = dot(offset,offset);
                    if (sqD>361.0) { continue; }
                    var spark: f32 = exp(-sqD)+0.021*exp(-sqD*0.019);
                    spark *= (1.0-smoothstep(21.0,45.0,dist))*smoothstep(nearD,nearD+0.031,dist);
                    spark *= smoothstep(0.0,0.14,(stop-start)/motion.a);
                    var u: f32 = min(1.0,1.29*local.a);
                    light += mix(vec3f(31.11,10.17,0.911),vec3f(9.171,1.337,0.071),u)*uniforms.cutting*spark*(1.0-smoothstep(0.89,1.0,local.a));
                }
            }
        }
    }
    return mix(original,light,amount);
}

// Integrate the depth-clipped chords of wind-sheared steam plumes.
fn vapor(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var amount: f32 = choirView();
    if ((ray.y > 0.41 && amount<=0.0) || uniforms.sprayMist < 0.001) { return vec3f(0.0); }
    var haze: vec3f = vec3f(0.0);
    var z0: f32 = saw(7.11-eye.z,8.0);
    for (var i: i32 = 0; i < 8; i++) {
        var z: f32 = z0+8.0*f32(i);
        if (ray.z<0.0) { z = z0-8.0*(1.0+f32(i)); }
        if (amount>0.0) {
            var heading: f32 = 2.0*step(0.0,ray.z)-1.0;
            z = heading*(saw((7.11-eye.z)*heading+2.7,8.0)-2.7+8.0*f32(i));
        }
        if (abs(z) > abs(ray.z)*depth+2.7 || abs(z) > 55.0) { break; }
        var id: f32 = floor(saw(eye.z+z,48.0)/8.0);
        var side: f32 = 2.0*step(0.0,cos(id*3.0))-1.0;
        var dv: vec3f = vec3f(ray.x-0.37*ray.y,ray.y*1.17,ray.z*0.83);
        var q: vec3f = vec3f(eye.x-side*3.34-0.37*eye.y+0.51*sin(t+id),eye.y*1.17-0.71,-0.83*z);
        var inv: f32 = 1.0/max(0.13,dot(dv,dv));
        var mid: f32 = -dot(q,dv)*inv;
        var offset: vec3f = q+dv*mid;
        var m: f32 = 4.84-dot(offset,offset);
        if (m <= 0.0) { continue; }
        var halfD: f32 = sqrt(m*inv);
        var start: f32 = max(mix(1.0,0.008,amount),mid-halfD);
        var stop: f32 = min(depth,mid+halfD);
        if (stop <= start) { continue; }
        var wind: vec2f = vec2f(0.47*sin(t+id),0.31*cos(t+id));
        var density: f32 = 0.0;
        for (var j: i32 = 0; j < 3; j++) {
            var d: f32 = mix(start,stop,(f32(j)+0.5)/3.0);
            var p: vec3f = q+dv*d;
            var cell: vec2f = p.xy+vec2f(p.z*0.57,p.z*0.31)+vec2f(id*17.31);
            var flow: f32 = noise2(cell+wind);
            var v: f32 = fbm(cell*1.43+vec2f(1.67*flow)-wind);
            density += sq(sat(1.0-0.207*dot(p,p)))*smoothstep(0.34,0.74,v);
        }
        var fade: f32 = smoothstep(3.0,8.0,abs(z))*(1.0-smoothstep(32.0,53.0,abs(z)));
        if (amount>0.0) {
            if (ray.y>0.41) { fade = 0.0; }
            var distanceFade: f32 = 1.0-smoothstep(32.0,53.0,0.5*(start+stop));
            fade = mix(fade,distanceFade,amount);
        }
        var glow: vec3f = vec3f(0.451,0.631,0.609)+vec3f(1.23,0.57,0.11)*arcPower(t)*bell(0.17*center(eye.z+z-arcZ(t),24.0))*step(0.0,side);
        haze += glow*uniforms.sprayMist*fade*(1.0-exp(-0.23*(stop-start)*density));
    }
    return haze;
}
fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*uniforms.resolution);
    var scene: vec4f = textureLoad(worldTex,pixel,0);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var t: f32 = clockPhase();
    var c: vec3f = scene.rgb+spray(eye,ray,scene.a,t,false);
    var wetVisibility: f32 = 1.0-smoothstep(0.004,0.051,abs(scene.a*ray.y+eye.y));
    if (ray.y < -0.011 && wetVisibility > 0.0) {
        var p: vec3f = eye+ray*scene.a;
        var noise: f32 = rustNoise(vec2f(p.x*21.0,p.z),647.0);
        var bounce: vec3f = normalize(vec3f(ray.x+(noise-0.5)*0.031,-ray.y,ray.z));
        c += wetVisibility*uniforms.wetness*(0.311+0.49*noise)*spray(vec3f(eye.x,-eye.y,eye.z),bounce,62.0,t,true);
    }
    c += vapor(eye,ray,scene.a,t);
    var grain: f32 = (hashCell(vec2i(vec2f(pixel)))-0.5)*0.011;
    return vec4f(clamp(expose(c)+vec3f(grain),vec3f(0.0),vec3f(1.0)),1.0);
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@location(0) uv: vec2f, @builtin(position) position: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(draw(vec2f(uv.x,1.0-uv.y)), position.xy);
}
