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
    pitch: f32,
    heat: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var solarTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;
@group(0) @binding(5) var thermalTex: texture_2d<f32>;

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


fn camera() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(2.31*(uniforms.travel-0.5),1.59+0.49*uniforms.altitude+0.39*sq(sin(phase)),2.88*(uniforms.approach-0.5));

}

fn lensVector(lens: vec3f) -> vec3f {
    var film: vec2f = lens.xy;
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,-0.069*cos(phase));
    var yz: vec2f = turn(vec2f(film.y,lens.z),-(0.089+0.021*sin(phase*2.0)));
    var xz: vec2f = turn(vec2f(film.x,yz.y),-(-0.085*cos(phase+0.6)));
    return vec3f(xz.x,yz.x,xz.y);
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) {
        var dir: vec3f = lensVector(vec3f(film*rigFov(),0.81));
        return normalize(rigDirection(dir,lensVector(vec3f(1.0,0.0,0.0)),lensVector(vec3f(0.0,1.0,0.0)),lensVector(vec3f(0.0,0.0,1.0))));
    }
    return normalize(lensVector(vec3f(film,0.81)));
}


// Signed transverse coordinate along a swept vane, normalized by its chord.
fn chord(p: vec2f, phase: f32) -> f32 {
    var r: f32 = length(p);
    var v: vec2f = p/max(0.0001,r);
    var a: vec2f = vec2f(v.x*v.x-v.y*v.y,2.0*v.x*v.y);
    var lobes: vec2f = vec2f(a.x*a.x-a.y*a.y,2.0*a.x*a.y);
    var curve: vec2f = turn(lobes,-4.0*(phase+0.52*r-0.12));
    var width: f32 = (0.15+0.079*uniforms.pitch)*(0.19+sin(3.14159*r))*smoothstep(0.0,0.19,1.0-r);
    return (1.0-curve.x)*sq(r)/max(0.000001,sq(width));

}

fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = vec3f(1.0)/(ray+vec3f(1e-8));
    for (var g: i32 = 0; g < 13; g++) {
        var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
        var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
        var t0g: vec3f = (lo.xyz-eye)*inv;
        var t1g: vec3f = (hi.xyz-eye)*inv;
        var entry: vec3f = min(t0g,t1g);
        var exitT: vec3f = max(t0g,t1g);
        var start: f32 = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (var i: i32 = i32(lo.w); i < i32(hi.w); i++) {
            var rel: vec3f = eye-textureLoad(poseTex,vec2i(0,i),0).xyz;
            var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
            var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
            var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
            var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            var extent: vec3f = vec3f(u.w,v.w,w.w);
            if (i == i32(lo.w)) {
                var z: vec3f = o/extent.x;
                var bend: f32 = 0.08+0.14*uniforms.pitch;
                var b0: f32 = dot(z,d);
                var disc: f32 = sq(b0)-dot(z,z)+0.0058;
                if (disc >= 0.0) {
                    var tHub: f32 = (-b0-sqrt(disc))*extent.x;
                    if (tHub<=0.0) { tHub = (-b0+sqrt(disc))*extent.x; }
                    if (tHub > 0.0 && tHub < best.x) { best = vec3f(tHub,f32(i),2.0); }
                }
                // z = bend * radius^2. Pick the root inside the axial slab.
                if (abs(d.z) < 0.0001) { continue; }
                var axisT: f32 = -z.z/d.z;
                var sectionXY: vec2f = z.xy+axisT*d.xy;
                var slope: f32 = 2.0*bend*dot(sectionXY,d.xy)-d.z;
                var c0: f32 = bend*dot(sectionXY,sectionXY);
                var det: f32 = sq(slope)-4.0*bend*dot(d.xy,d.xy)*c0;
                if (det > 0.0) {
                    var dist: f32 = axisT-2.0*c0/(slope-sign(d.z)*sqrt(det)+1e-8);
                    var xy: vec2f = z.xy+dist*d.xy;
                    var tVane: f32 = dist*extent.x;
                    if (tVane > 0.0 && tVane < best.x && dot(xy,xy) < 1.0) {
                        var local: f32 = chord(xy,textureLoad(poseTex,vec2i(0,i),0).w);
                        if (local <= 1.0) { best = vec3f(tVane,f32(i),local); }
                    }
                }
                // The lattice fits in a much narrower box than the swept disc.
                // Skip testing individual braces for rays outside the mast.
                var hub: vec3f = textureLoad(poseTex,vec2i(0,i),0).xyz;
                var foot: vec3f = hub+vec3f(0.09,0.0,0.38);
                var pad: vec3f = vec3f(extent.x*0.362+0.13,0.37,extent.x*0.34+0.13);
                var a0: vec3f = (vec3f(foot.x,-0.64,foot.z)-pad-eye)*inv;
                var b1: vec3f = (foot+pad-eye)*inv;
                var beginAt: vec3f = min(a0,b1);
                var endAt: vec3f = max(a0,b1);
                var tMin: f32 = max(0.0,max(beginAt.x,max(beginAt.y,beginAt.z)));
                if (tMin > min(best.x,min(endAt.x,min(endAt.y,endAt.z)))) { break; }
                continue;
            }
            var invLocal: vec3f = vec3f(1.0)/(d+vec3f(1e-8));
            var m: vec3f = -o*invLocal;
            var r: vec3f = abs(invLocal)*extent;
            var a: vec3f = m-r;
            var b: vec3f = m+r;
            var nearT: f32 = max(a.x,max(a.y,a.z));
            var farT: f32 = min(b.x,min(b.y,b.z));
            if (nearT<0.0 && farT>0.0 && farT<best.x) {
                best = vec3f(farT,f32(i),farT-nearT);
            }
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                best = vec3f(nearT,f32(i),farT-nearT);
            }
        }
    }
    return best;
}
fn sun() -> vec3f { return normalize(vec3f(0.56,0.085,1.0)); }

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


fn landSample(p: vec2f) -> vec4f {
    // Invert the ground grid analytically, including the curved far span.
    var z: f32 = max(0.0, p.y - 16.0);
    var u: f32 = p.x / (1.0 + 0.063 * max(0.0, p.y - 9.0));
    var v: f32 = min(16.0, p.y) + 2.0 * z / (1.0 + sqrt(1.0 + 1.28 * z));
    var behind: f32 = max(0.0,-p.y-3.0);
    var lateral: f32 = max(0.0,abs(u)-13.0);
    if (behind>0.0) { v = -3.0-2.0*behind/(1.0+sqrt(1.0+4.16*behind)); }
    if (lateral>0.0) { u = sign(u)*(13.0+2.0*lateral/(1.0+sqrt(1.0+3.84*lateral))); }
    var pixel: vec2f = vec2f(u, v) / 0.076 + vec2f(319.5, 61.5);
    var clamped: vec2f = clamp(pixel, vec2f(0.0,-128.0), vec2f(638.999, 510.999));
    var i: vec2i = vec2i(floor(clamped))+vec2i(0,128);
    var f: vec2f = fract(clamped);
    var s00: vec4f = textureLoad(landTex, i, 0);
    var s10: vec4f = textureLoad(landTex, i + vec2i(1, 0), 0);
    var s01: vec4f = textureLoad(landTex, i + vec2i(0, 1), 0);
    var s11: vec4f = textureLoad(landTex, i + vec2i(1, 1), 0);
    var texVal: vec4f = mix(mix(s00, s10, f.x), mix(s01, s11, f.x), f.y);

    return texVal;
}

fn floorAt(p: vec2f) -> f32 {
    return landSample(p).r;
}

fn terrain(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var maxNear: f32 = min(124.0, limit);
    var d: f32 = 0.30;
    var last: f32 = 0.0;
    // Let even the minimum step traverse the full grid along a grazing ray.
    for (var k: i32 = 0; k < 100; k++) {
        d = min(d, maxNear);
        var p: vec3f = eye + ray * d;
        if (ray.y > 0.0 && p.y > 3.1) { break; }
        var h: f32 = p.y - floorAt(p.xz);
        if (h < 0.0) {
            for (var i: i32 = 0; i < 8; i++) {
                var mid: f32 = (last + d) * 0.5;
                var pos: vec3f = eye + ray * mid;
                if (pos.y > floorAt(pos.xz)) { last = mid; } else { d = mid; }
            }
            return d;
        }
        if (d >= maxNear) { break; }
        last = d;
        d += max(0.045 + d * (0.025 + 0.12 * smoothstep(9.0, 20.0, d)), h * 0.33);
    }
    return 180.0;
}
fn ashSky(eye: vec3f, ray: vec3f, t: f32, dir: vec2f) -> vec3f {


    var wind: vec2f = vec2f(cos(t),sin(t))*0.36;
    // Integrate through sheared ash billows. Sample a second column toward
    // the low sun so the exposed edge of each billow sees the bright sky.
    var glare: f32 = length(ray-sun());
    var low: vec3f = vec3f(1.75,0.28,0.091);
    var sky: vec3f = mix(vec3f(0.36,0.027,0.035),low,exp(-6.9*abs(dir.y)));
    sky += vec3f(5.3,2.42,0.49)*exp(-6.1*glare-6.4*abs(dir.y));
    var cloud: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    var horizonGap: f32 = 0.081*max(0.0,dir.x+0.12);
    var projected: vec2f = dir*vec2f(5.1,9.2)+eye.xy*0.018;
    var coord: vec2f = projected+wind*0.46;
    var broad: f32 = fbm(coord*0.78+vec2f(19.7));
    var rimLight: f32 = 1.0+2.7*exp(-4.3*glare);
    var cell: f32 = fbm(coord*3.4+vec2f(broad));
    var turbulence: f32 = fbm(projected*9.1+vec2f(broad+cell));
    var filament: f32 = noise2(projected*26.0+vec2f(4.9*turbulence))-0.5;
    for (var layer: i32 = select(0,1,uniforms.resolution.x<0.0); layer < 6; layer++) {
        if (through < 0.009) { break; }
        var f: f32 = f32(layer)*0.2;
        var uvw: vec2f = coord*(1.0+0.19*f)+vec2f(0.56*f,0.29*f)+wind*f;
        uvw += vec2f(0.48*broad,0.41*cell+0.16*turbulence);
        var shape: f32 = noise2(uvw)+0.52*noise2(uvw*2.4);
        var edge: f32 = abs(noise2(uvw*6.3+wind*1.4)-0.5);
        var body: f32 = 0.35*shape+0.44*broad+0.32*cell-0.29*edge+0.31*(turbulence-0.5)+0.084*filament;
        var density: f32 = smoothstep(0.4,0.7,body+0.07*dir.y)*smoothstep(horizonGap,horizonGap+0.116,dir.y+0.047*cell);
        var shadow: f32 = noise2(uvw+vec2f(0.13,-0.16))+0.52*noise2(uvw*2.4+vec2f(0.31,-0.38));
        var exposed: f32 = sat(0.12+shape-shadow);
        var trans: f32 = exp(-1.7*density);
        var scatterLight: vec3f = vec3f(0.055,0.022,0.033)*(0.59+body*0.58);
        scatterLight += vec3f(0.67,0.061,0.028)*rimLight*(exposed+0.48*exp(-4.0*density));
        cloud += through*(1.0-trans)*scatterLight;
        through *= trans;
    }
    sky = sky*through+cloud;
    return sky;
}

// The sky over the caldera in the direction dir of a flat chart. deck is the place on
// the ash overhead, cap its share.
fn calderaChart(eye: vec3f, ray: vec3f, t: f32, dir: vec2f, lateral: vec2f, forward: vec2f, seam: f32, deck: vec2f, cap: f32, overhead: bool) -> vec3f {
    var low: vec3f = vec3f(1.75,0.28,0.091);
    var roof: vec3f = vec3f(0.0);
    var sky: vec3f = vec3f(0.0);
    var shiftX: f32 = sign(dir.x)*15.39676;
    // The ash is asked overhead, ahead, and once more across the seam at the back, by
    // one call. Direct3D would write out a loop whose length it knows.
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<3; i++) {
        var at: vec2f = dir;
        if (i==0) {
            if (!overhead) { continue; }
            at = deck;
        } else if (i==2) {
            if (seam<=0.0) { break; }
            at = dir-vec2f(shiftX,0.0);
        }
        var ash: vec3f = ashSky(eye,ray,t,at);
        if (i==0) {
            if (cap>=1.0) { return ash; }
            roof = ash;
        } else if (i==1) { sky = ash; }
        else { sky = mix(sky,ash,seam); }
    }
    if (dir.y > 0.09) { return mix(sky,roof,cap); }
    for (var k: i32 = select(0,1,uniforms.resolution.x<0.0); k < 4; k++) {
        var f: f32 = f32(k);
        var farZ: f32 = 141.0-27.0*f;
        var a: vec2f = (vec2f(dot(lateral,eye.xz),eye.y)+dir*(farZ-dot(forward,eye.xz)))/farZ;
        var x: f32 = a.x*(4.1-f*0.44)+61.71*f;
        var otherX: f32 = x;
        if (seam > 0.0) { otherX -= shiftX*(farZ-dot(forward,eye.xz))/farZ*(4.1-f*0.44); }
        // Match the height field across the rear meridian before testing
        // visibility. Parallax shifts each of the crags independently.
        // Rounds 0 and 1 give the height, 2 and 3 the stone.
        var peak: f32 = 0.0;
        var crag: f32 = 0.0;
        var below: f32 = 0.0;
        for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<4; i++) {
            var other: bool = i==1 || i==3;
            if (other && seam<=0.0) { continue; }
            var at: f32 = x;
            if (other) { at = otherX; }
            var place: vec2f = vec2f(at,8.23+f);
            if (i>1) {
                var h: f32 = (0.054+0.68*sq(peak))*(1.0-0.205*f)*(0.072);
                below = h-a.y;
                if (below <= 0.0) { break; }
                place = vec2f(18.0*at,9.0*below+32.0*peak);
            }
            var value: f32 = fbm(place);
            if (i==0) { peak = value; }
            if (i==1) { peak = mix(peak,value,seam); }
            if (i==2) { crag = value; }
            if (i==3) { crag = mix(crag,value,seam); }
        }
        if (below > 0.0) {
            var stone: f32 = (0.23+1.01*crag)*exp(-below*4.13);
            sky = mix(vec3f(0.11,0.024,0.033)*stone,low,0.014+(3.0-f)*0.061);
        }
    }
    return mix(sky,roof,cap);
}

fn rigBlend() -> f32 {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
    var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var shift: f32 = 0.2*length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

fn horizon(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var forward: vec2f = vec2f(0.0,1.0);
    var lateral: vec2f = vec2f(1.0,0.0);
    var dir: vec2f = ray.xy/max(0.12,ray.z);
    var deck: vec2f = vec2f(0.0);
    var seam: f32 = 0.0;
    var cap: f32 = 0.0;
    var overhead: bool = false;
    if (rigChanged()) {
        var bearing: f32 = atan2(ray.x,ray.z+0.000001);
        cap = rigBlend()*smoothstep(0.58,0.79,ray.y);
        // Project onto the underside of the overhead ash deck as the lens
        // tilts up. A cylindrical chart pinches every azimuth at the zenith.
        overhead = ray.y>0.58;
        if (overhead) { deck = vec2f(ray.x,-ray.z)*vec2f(1.86,1.04)/ray.y+vec2f(0.0,2.28); }
        if (abs(bearing)>=0.94 || ray.z<=0.12 || overhead) {
            // Continue the perspective chart with its tangent. The far ridges
            // keep parallax as the view sweeps past either shoulder.
            var horiz: f32 = max(0.00001,length(ray.xz));
            var arc: f32 = max(0.0,abs(bearing)-0.94);
            var sx: f32 = sign(bearing)*(1.36923448+2.87480306*arc);
            var sy: f32 = ray.y/max(0.12,horiz*0.589788);
            var w: f32 = smoothstep(0.94,1.8,abs(bearing));
            if (abs(bearing)>=0.94) { dir = vec2f(sx,sy); }
            var spin: f32 = w*bearing;
            forward = vec2f(sin(spin),cos(spin));
            lateral = vec2f(forward.y,-forward.x);
            seam = 0.5*smoothstep(2.71,3.14159265,abs(bearing));
        }
    }
    return calderaChart(eye,ray,t,dir,lateral,forward,seam,deck,cap,overhead);
}

fn magmaColor(heatLevel: f32) -> vec3f {
    var x: f32 = clamp(heatLevel, 0.0, 1.45);
    var c0: vec3f = vec3f(0.16, 0.008, 0.002);
    var c1: vec3f = vec3f(1.38, 0.11, 0.008);
    var c2: vec3f = vec3f(3.15, 0.58, 0.032);
    var c3: vec3f = vec3f(5.20, 1.95, 0.34);
    var col: vec3f = mix(c0, c1, smoothstep(0.02, 0.36, x));
    col = mix(col, c2, smoothstep(0.34, 0.80, x));
    col = mix(col, c3, smoothstep(0.78, 1.32, x));
    return col;
}

fn thermal(p: vec2f) -> vec4f {
    var uv: vec2f = clamp(p/0.192+vec2f(127.5,19.5),vec2f(0.0,-48.0),vec2f(254.999,222.999));
    var at: vec2i = vec2i(floor(uv))+vec2i(0,48);
    var f: vec2f = fract(uv);
    return mix(mix(textureLoad(thermalTex,at,0),textureLoad(thermalTex,at+vec2i(1,0),0),f.x),
               mix(textureLoad(thermalTex,at+vec2i(0,1),0),textureLoad(thermalTex,at+vec2i(1,1),0),f.x),f.y);
}

fn ground(p: vec3f, ray: vec3f, t: f32, sunlit: f32, eye: vec3f) -> vec3f {
    var center: vec4f = landSample(p.xz);
    var dist: f32 = length(p - eye);

    // Deterministic pixel footprint for alias-free rock micro-relief and grazing lava braids.
    var baseFoot: f32 = dist * 1.24 / max(1.0, min(uniforms.resolution.y, 1.24 * uniforms.resolution.x));
    var e: f32 = clamp(max(0.088, baseFoot * 1.1), 0.088, 0.65);
    var off: vec2f = vec2f(e, 0.0);
    var sL: vec4f = landSample(p.xz - off);
    var sR: vec4f = landSample(p.xz + off);
    var sD: vec4f = landSample(p.xz - off.yx);
    var sU: vec4f = landSample(p.xz + off.yx);
    var macroN: vec3f = normalize(vec3f(sL.r - sR.r, 2.0 * e, sD.r - sU.r));

    var grazing: f32 = max(0.18, abs(dot(macroN, -ray)));
    var foot: f32 = clamp(baseFoot / grazing, 0.005, 1.6);
    var hiFreqFade: f32 = 1.0 - smoothstep(0.008,0.024,foot);
    var midFreqFade: f32 = 1.0 - smoothstep(0.018,0.061,foot);

    // Fine fractured basalt micro-relief and ropy pahoehoe normal perturbation (distance-filtered).
    var vein: f32 = fbm(p.xz * 1.35 + vec2f(9.63, -2.41));
    var fineA: f32 = noise2(p.xz * 7.8 + vec2f(vein * 1.4));
    // Cross the rock bedding with an oblique fracture plane, including steep faces.
    var cleavage: vec2f = vec2f(dot(p,vec3f(0.91,-0.83,0.42)),dot(p,vec3f(-0.36,0.59,0.93)));
    var fineB: f32 = noise2(cleavage*29.5+vec2f(fineA*1.8));
    var shard: f32 = noise2(vec2f(0.76*p.z-0.52*p.x+0.34*p.y,p.y+0.42*p.x)*66.0);
    var scoria: f32 = (shard-0.5)*(1.0-smoothstep(0.006,0.022,foot));
    var foldUV: vec2f = vec2f(p.x*3.4-p.z*2.71+p.y, p.z*3.33+p.y*5.8)+vec2f(1.61*fineA,2.16*fineB-0.9*vein);
    var ridged: f32 = abs(2.0*noise2(foldUV*3.7+vec2f(fineA*0.66))-1.0);
    var splits: f32 = abs(noise2(foldUV*1.93+vec2f(vein*1.24))-0.52);
    var cracks: f32 = (1.0-smoothstep(0.01,0.069,splits))*hiFreqFade;
    var microH: f32 = (fineA - 0.5) * 0.65 * midFreqFade + (fineB - 0.5) * 0.35 * hiFreqFade;
    var fineAx: f32 = noise2((p.xz + vec2f(0.055, 0.0)) * 7.8 + vec2f(vein * 1.4));
    var fineAz: f32 = noise2((p.xz + vec2f(0.0, 0.055)) * 7.8 + vec2f(vein * 1.4));
    var microTilt: vec3f = vec3f((fineA - fineAx), 0.0, (fineA - fineAz)) * (2.6 * midFreqFade);
    var rockN: vec3f = normalize(macroN + microTilt * (0.45 + 0.75 * center.b));

    // Local lava-radiosity gradient: rock faces sloping toward molten channels catch directional fire bounce.
    var spill: vec4f = thermal(p.xz);
    // Blend to the local stencil before leaving the heat atlas, including
    // lateral edges seen by wide lenses. No clamped rows reach the far basin.
    var coverage: f32 = (1.0-smoothstep(20.0,24.0,abs(p.x)))*(1.0-smoothstep(32.0,38.0,p.z))*(1.0-smoothstep(8.0,12.0,-p.z));
    var toLava: vec2f = mix(vec2f(sR.g-sL.g,sU.g-sD.g),spill.zw*3.0,coverage);
    var localFlux: f32 = (sL.g+sR.g+sD.g+sU.g)*0.25;
    var nearLava: f32 = sat(mix(localFlux,spill.g,0.61*coverage)+0.15*center.g);
    var facingLava: f32 = sat(0.24 + 1.65 * dot(rockN.xz, toLava) / (length(toLava) + 0.14));

    // Matte charcoal-obsidian volcanic basalt shading with crevice AO and dusty bevel rims.
    var bevel: f32 = sat(1.0 - macroN.y) * 0.65 + smoothstep(0.55, 0.92, center.b) * 0.35;
    var creviceAO: f32 = mix(0.26, 1.0, smoothstep(0.08, 0.78, center.b));
    var darkBasalt: vec3f = vec3f(0.011, 0.010, 0.014);
    var ashBasalt: vec3f = vec3f(0.056, 0.047, 0.051);
    var basaltAlbedo: vec3f = mix(darkBasalt, ashBasalt, sat(0.42 * vein + 0.48 * bevel + 0.24 * microH));

    var sunDir: vec3f = sun();
    var ndl: f32 = sat(dot(rockN, sunDir));
    var skyFill: f32 = 0.25 + 0.75 * sat(rockN.y * 0.6 + 0.4);
    var halfV: vec3f = normalize(sunDir - ray);
    var sheen: f32 = pow(sat(dot(rockN, halfV)), 14.0) * (0.14 + 0.20 * center.b) * midFreqFade;
    var rim: f32 = pow(1.0 - sat(dot(rockN, -ray)), 3.2) * (0.35 + 0.65 * sat(sunDir.z));

    // Basalt radiance: brooding sky ambient, low fiery sun graze, and strong directional lava bounce.
    var rockCol: vec3f = basaltAlbedo * creviceAO * (
        vec3f(0.32, 0.17, 0.16) * skyFill +
        vec3f(2.35, 0.68, 0.22) * sunlit * ndl * 0.92
    );
    rockCol += vec3f(0.76, 0.39, 0.28) * sunlit * sheen * creviceAO;
    rockCol += vec3f(0.26, 0.092, 0.058) * rim * (0.25 + 0.75 * sunlit) * creviceAO * (0.35 + 0.65 * bevel);
    rockCol += vec3f(0.63, 0.119, 0.024) * nearLava * facingLava * (0.38 + 0.85 * uniforms.heat) * (0.42 + 0.58 * bevel);

    var chips: f32 = sat(0.82*ridged+0.78*fineB+0.59*scoria-0.23);
    rockCol *= (1.0-0.74*cracks)*(1.0+(1.65*chips-0.76)*hiFreqFade);
    rockCol += vec3f(0.21,0.178,0.182)*pow(chips,4.0)*hiFreqFade*skyFill*creviceAO;

    // Loop-exact periodic downhill advection for flowing lava rivers and terrace cascades.
    var cyc0: f32 = fract(uniforms.time * 2.0);
    var cyc1: f32 = fract(uniforms.time * 2.0 + 0.5);
    var w0: f32 = 0.5 - 0.5 * cos(6.28318530718 * cyc0);
    var w1: f32 = 1.0 - w0;
    var flowSpeed: f32 = 1.35 + 1.45 * center.a;
    var streamUV: vec2f = vec2f(p.x * 1.15 - p.z * 0.24 + 0.42 * vein, p.z * 0.68 + p.x * 0.26);
    var f0: f32 = fbm(streamUV * 2.2 - vec2f(0.0, cyc0 * flowSpeed));
    var f1: f32 = fbm(streamUV * 2.2 - vec2f(0.0, cyc1 * flowSpeed));
    var advFlow: f32 = f0 * w0 + f1 * w1;

    // Stretched incandescent cascade ribbons & dark floating slag plates inside active channels.
    var streak0: f32 = noise2(vec2f(streamUV.x * 6.8 + 2.4 * advFlow, streamUV.y * 2.4 - cyc0 * flowSpeed * 1.7));
    var streak1: f32 = noise2(vec2f(streamUV.x * 6.8 + 2.4 * advFlow, streamUV.y * 2.4 - cyc1 * flowSpeed * 1.7));
    var streak: f32 = streak0 * w0 + streak1 * w1;
    var quenched: f32 = advFlow + 0.21 * (fineB - 0.5) * hiFreqFade + 0.21 * (streak - 0.5) * midFreqFade + 0.14 * scoria;
    var slagCrust: f32 = smoothstep(0.47,0.61,quenched)*(1.0-0.14*center.a);
    var hotRibbon: f32 = sat((0.46 + 0.62 * streak * midFreqFade + 0.34 * center.a) * (1.0 - 0.91 * slagCrust));

    // Distance-filtered lava mask preserves rich distant glow without harsh pixel fireflies.
    var filteredMask: f32 = mix(center.g, 0.25 * (sL.g + sR.g + sD.g + sU.g), sat(foot * 0.9));
    var pulse: f32 = 0.86 + 0.14 * cos(t * 2.0 - 0.85 * p.z + 3.6 * vein);
    var heatDrive: f32 = (0.48 + 0.76 * uniforms.heat) * pulse;
    var meltLevel: f32 = filteredMask * (0.16 + 1.26 * hotRibbon) * heatDrive;
    // Slight intensity softening at grazing distance to keep horizon braids smooth and legible.
    meltLevel *= mix(1.0, 0.78, smoothstep(26.0, 88.0, dist));

    var lavaCol: vec3f = magmaColor(meltLevel) * smoothstep(0.04, 0.26, filteredMask);
    // Keep thin cooled slag islands dark inside the river, blending seamlessly onto matte basalt banks.
    var moltenCover: f32 = smoothstep(0.14, 0.62, filteredMask * (1.0 - 0.52 * slagCrust));
    var color: vec3f = mix(rockCol, rockCol * 0.25 + lavaCol, moltenCover);
    // Add hot crack glow inside deep rock fissures even where moltenCover is narrow.
    color += magmaColor(filteredMask * 1.05 * heatDrive) * filteredMask * (1.0 - moltenCover) * 0.72;
    var raft: f32 = slagCrust*smoothstep(0.27,0.69,filteredMask)*midFreqFade;
    color = mix(color,rockCol*0.43+vec3f(0.039,0.008,0.008),raft);
    return color;
}

fn objectLight(p: vec3f, ray: vec3f, hit: vec3f, t: f32, sunlit: f32) -> vec3f {

    var i: i32 = i32(hit.y);
    var origin: vec4f = textureLoad(poseTex,vec2i(0,i),0);
    var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var rel: vec3f = p-origin.xyz;
    var q: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
    var size: vec3f = vec3f(u.w,v.w,w.w);
    var st: vec3f = q/size;
    var key: f32 = origin.w;

    var edge: vec3f = size-abs(q);
    var normal: vec3f = u.xyz*sign(q.x);
    if (edge.y < edge.x) { normal = v.xyz*sign(q.y); }
    if (edge.z < min(edge.x,edge.y)) { normal = w.xyz*sign(q.z); }


    var ember: vec3f = vec3f(2.35,0.39,0.066);
    if (key < 0.0) {
        var scale: f32 = noise2(q.xy*31.0);
        var pits: f32 = noise2(q.zy*vec2f(117.0,32.0));
        var bevel: f32 = sat(abs(st.x)*abs(st.z));
        var corner: f32 = smoothstep(0.74,0.99,bevel);
        var ring: f32 = smoothstep(0.38,0.469,abs(fract(q.y*3.9)-0.5));
        var sunSide: f32 = sat(normal.x+0.3*corner);
        var reflected: f32 = 0.5*sat(-normal.y)+0.15*exp(-0.41*p.y)+0.35*sunSide;
        var steel: f32 = 0.38*corner+reflected*(0.77+0.49*pits+0.26*ring);
        return vec3f(0.011,0.009,0.014)+ember*(0.012+steel*(0.27+0.73*uniforms.heat))*(0.12+sq(scale));

    }
    var r: f32 = length(st.xy);
    if (hit.z > 1.5) {
        normal = normalize(rel);
        var flange: f32 = smoothstep(0.22,0.24,abs(dot(normal,w.xyz)));
        var pin: f32 = smoothstep(0.93,0.95,abs(dot(normal,w.xyz)));
        var collar: f32 = abs(r-0.051);
        var glint: f32 = pow(sat(dot(reflect(ray,normal),sun())),17.0);
        return vec3f(0.048,0.022,0.017)*(0.5+flange)+ember*(0.136*sat(-normal.y)+0.83*glint+0.048*exp(-398.0*collar)+0.04*pin);

    }
    var plate: vec2f = turn(st.xy,-key);
    var patina: f32 = fbm(plate*6.3);
    var hammer: f32 = noise2(plate*112.0);
    var lap: f32 = smoothstep(0.41,0.49,abs(fract(17.0*r)-0.5));
    var rim: f32 = smoothstep(0.67,1.0,hit.z);
    var bend: f32 = 0.16+0.28*uniforms.pitch;
    normal = normalize(-w.xyz+(u.xyz*st.x+v.xyz*st.y)*bend+0.32*hit.z*normalize(rel));
    // A pressed rib turns the sky reflection across the span.
    var across: vec2f = vec2f(-st.y,st.x)/max(0.01,r);
    var basis: vec2f = vec2f(plate.x*plate.x-plate.y*plate.y,2.0*plate.x*plate.y)/max(0.0001,r*r);
    var sweep: vec2f = turn(vec2f(basis.x*basis.x-basis.y*basis.y,2.0*basis.x*basis.y),-4.0*(0.52*r-0.12));
    var twist: f32 = 0.25*sweep.y+0.78*(uniforms.pitch-0.5)+0.48*(r-0.5);
    normal = normalize(normal+(across.x*u.xyz+across.y*v.xyz)*twist);
    var spec: vec3f = reflect(ray,normal);
    var glaze: f32 = pow(sat(dot(spec,normalize(vec3f(-0.38,-0.4,-0.93)))),8.0);
    var metal: vec3f = mix(vec3f(0.008,0.006,0.011),vec3f(0.39,0.126,0.052),sq(patina));
    var fire: f32 = (0.04+4.3*glaze+0.64*sat(-normal.y))*(0.57+0.56*hammer);
    return metal*(0.49+hammer+fire)*(1.0-0.64*lap)+ember*uniforms.heat*(fire*sq(patina)+0.076*rim);

}

fn mist(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32, offset: f32) -> vec3f {
    var wind: vec2f = vec2f(cos(t),sin(t));
    var light: f32 = exp(-3.6*length(ray-sun()));
    var air: vec3f = vec3f(0.28,0.104,0.089)+vec3f(1.79,0.52,0.13)*light;
    var distanceFog: f32 = 1.0-exp(-min(depth,49.0)*0.009*(0.21+uniforms.veil));
    var result: vec3f = mix(col,air,distanceFog*exp(-4.1*max(0.0,ray.y)));
    // Project the steam along the same channel as the ground. Limit to the visible path.
    var span: f32 = min(depth,27.0);
    var steam: f32 = 0.0;
    for (var k: i32 = 0; k < 9; k++) {
        var q: vec3f = eye+ray*(span*(f32(k)+0.46+0.059*offset)/9.0);
        if (q.y > 5.2 && ray.y > 0.0) { break; }
        var gust: f32 = noise2(q.xy*0.84+vec2f(0.32*q.z)+wind);
        var foot: vec2f = q.xz+vec2f(-0.79,0.19)*q.y+wind*0.49+vec2f(1.15*gust);
        var vent: vec4f = thermal(foot);
        var up: f32 = max(0.0,q.y-vent.x);
        var swirl: f32 = noise2(q.xy*1.41+vec2f(0.42*q.z)+wind+vec2f(1.3*gust));
        var billow: f32 = noise2(foot*0.53+vec2f(0.32*up)+wind*0.44);
        var density: f32 = smoothstep(0.39,0.79,0.62*billow+0.38*swirl)*exp(-1.21*up);
        var hot: f32 = smoothstep(0.04,0.41,vent.g)*(1.0-smoothstep(20.0,24.0,abs(foot.x)))*(1.0-smoothstep(8.0,12.0,-foot.y));
        steam += density*hot;
    }
    return mix(result,vec3f(0.62,0.43,0.48)+air*0.43,1.0-exp(-steam*uniforms.veil*0.060*span));
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = camera();
    if (rigChanged()) {
        eye = rigOrigin(eye,lensVector(vec3f(1.0,0.0,0.0)),lensVector(vec3f(0.0,1.0,0.0)),lensVector(vec3f(0.0,0.0,1.0)),4.2);
        if (eye.y<floorAt(eye.xz)) { return vec4f(0.001,0.0003,0.0001,0.0); }
    }
    var ray: vec3f = viewRay(uv);
    var hit: vec3f = trace(eye,ray,180.0);
    var landT: f32 = terrain(eye,ray,hit.x);
    var depth: f32 = min(hit.x,landT);
    var p: vec3f = eye+ray*depth;
    var color: vec3f = vec3f(0.0);
    if (landT < hit.x) {
        color = ground(p,ray,t,transmission(p),eye);
    } else if (hit.y >= 0.0) {
        color = objectLight(p,ray,hit,t,transmission(p));
    } else {
        color = horizon(eye,ray,t);
    }
    var dither: f32 = fract(52.9829189*fract(dot(floor(uv*uniforms.resolution),vec2f(0.06711056,0.00583715))));
    return vec4f(mist(eye,ray,color,depth,t,dither),depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
