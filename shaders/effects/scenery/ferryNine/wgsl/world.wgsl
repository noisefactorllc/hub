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
    traffic: f32,
    wave: f32,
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
    return vec3f(0.79*(uniforms.travel-0.5),1.32+0.32*uniforms.altitude+0.071*uniforms.wave*sin(5.0*t),0.71*(uniforms.approach-0.5));
}
// Harbour sheds below the old masonry warehouses. Heights are relative to the paving.
fn wharfHouse(k: f32) -> vec4f {
    if (k < 6.0) {
        return vec4f(-8.0-0.47*sin(2.1*k),-6.95-6.43*k,2.66,3.31+0.36*cos(k*2.49));
    }
    var z: f32 = 1.8-8.7*(k-6.0);
    if (k > 10.5) { z = 24.9+8.7*(k-11.0); }
    return vec4f(-18.21-0.91*sin(k*3.6),z,3.66,6.7+2.51*cos(1.86*k));
}

fn quayFloor(xz: vec2f) -> f32 {
    var offset: vec2f = xz-vec2f(-2.11,3.42);
    var q: vec2f = vec2f(dot(offset,vec2f(0.773643,0.633622)),dot(offset,vec2f(-0.633622,0.773643)));
    var level: f32 = 0.0;
    if (q.x < -0.7 && q.x > -27.0) {
        for (var j: i32 = 0; j < 13; j++) {
            var shed: vec4f = wharfHouse(f32(j));
            var halfZ: f32 = 4.1;
            if (j < 6) { halfZ = 3.08; }
            var gap: vec2f = max(vec2f(0.0),abs(q-shed.xy)-vec2f(shed.z,halfZ));
            level = max(level,(1.1+shed.w)*(1.0-smoothstep(0.0,3.9,length(gap))));
        }
        var toe: f32 = min(length(xz-vec2f(-10.775,6.742)),length(xz-vec2f(-13.054,10.435)));
        level = max(level,3.95*(1.0-smoothstep(0.95,2.07,toe)));
    }
    if (abs(q.x) < 1.55) {
        var j: f32 = clamp(round((-q.y-6.58)/5.23),0.0,5.0);
        var s: f32 = clamp(round((q.y-9.12)/5.23),0.0,2.0);
        var lamp: f32 = min(abs(q.y+6.58+5.23*j),abs(q.y-9.12-5.23*s));
        level = max(level,3.52*(1.0-smoothstep(0.18,1.55,length(vec2f(q.x,lamp)))));
    }
    return level;
}

// The camera floats above the quay. Out in the crossing, leave room
// for the masts to uniforms.travel under the lens throughout their route.
fn camera() -> vec3f {
    var anchor: vec3f = authoredEye();
    if (!rigChanged()) { return anchor; }
    var p: vec3f = rigOrigin(anchor,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),11.0);
    var crawl: vec2f = p.xz-anchor.xz;
    var run: f32 = length(crawl);
    var reach: f32 = max(0.0,run-22.0);
    var offset: vec2f = crawl*((run-reach+reach/(1.0+reach*0.048))/max(0.000001,run));
    var berthPos: vec2f = anchor.xz+offset;
    // Ease around the near end of the truss and the first plane tree.
    berthPos.x += 2.58*(1.0-smoothstep(0.91,4.65,length(berthPos-vec2f(-10.54,12.49))));
    var above: f32 = max(p.y-anchor.y,0.0);
    var below: f32 = min(p.y-anchor.y,0.0);
    var pad: f32 = smoothstep(-0.15,0.56,dot(berthPos,vec2f(0.773643,0.633622))-0.967);
    var drop: f32 = max(0.058,anchor.y-mix(1.205,0.57,pad));
    var clearance: f32 = 2.61*smoothstep(6.0,13.0,berthPos.y)*(1.0-smoothstep(11.0,16.0,abs(berthPos.x)));
    var y: f32 = anchor.y+below/(1.0-below/drop)+above/sqrt(1.0+above*above/544.0);
    var ground: f32 = quayFloor(berthPos);
    var altitudeY: f32 = y+clearance*(1.0-smoothstep(0.0,4.1,above));
    return vec3f(berthPos.x,max(ground,altitudeY),berthPos.y);
}

fn portMotion() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var moveBy: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),11.0);
    var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var bank: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,length(moveBy)/1.7+max(tilt,bank)*1.82+abs(rigFov()-1.0));
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var t: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,uniforms.wave*(0.014*sin(3.0*t)+0.007*cos(7.0*t)));
    var yz: vec2f = turn(vec2f(film.y,0.879),-(0.109+0.012*uniforms.wave*cos(5.0*t)));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.113*(uniforms.travel-0.5)-0.031);
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn sun() -> vec3f { return normalize(vec3f(0.945,0.145,1.0)); }

fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = vec3f(1.0)/(ray+vec3f(1e-8));
    for (var g: i32 = 0; g < 35; g++) {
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
            var invLocal: vec3f = vec3f(1.0)/(d+vec3f(1e-8));
            var m: vec3f = -o*invLocal;
            var r: vec3f = abs(invLocal)*extent;
            var a: vec3f = m-r;
            var b: vec3f = m+r;
            var nearT: f32 = max(a.x,max(a.y,a.z));
            var farT: f32 = min(b.x,min(b.y,b.z));
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                if (g >= 26 && g < 32) {
                    var part: i32 = (i-312)%24;
                    if (part <= 7) {
                        // Clip the four corners of the hull and passenger decks.
                        // The same planes cut primary, reflected and solar rays.
                        var run: f32 = 0.22;
                        var rake: f32 = 0.56;
                        if (part < 2) { run = 1.22; rake = 0.69; }
                        for (var j: i32 = 0; j < 4; j++) {
                            var signs: vec2f = vec2f(1.0-2.0*f32(j%2),1.0-2.0*f32(j/2));
                            var wall: vec2f = signs*vec2f(rake,1.0);
                            var depth: f32 = dot(wall,d.xz);
                            var gap: f32 = dot(vec2f(rake,1.0),extent.xz)-rake*run-dot(wall,o.xz);
                            if (depth < 0.0) { nearT = max(nearT,gap/min(-0.00000001,depth)); }
                            else { farT = min(farT,gap/max(0.00000001,depth)); }
                        }
                        if (nearT >= min(farT,best.x)) { continue; }
                    }
                }
                best = vec3f(nearT,f32(i),farT-nearT);
            }
        }
    }
    return best;
}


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




fn harborTap(p: vec2f) -> vec3f {
    var coord: vec2f = p-vec2f(0.0,(2.14/3.14)*max(p.y-18.0,0.0));
    var st: vec2f = clamp(coord/0.045+vec2f(447.5,47.5),vec2f(0.0),vec2f(894.999,766.999));
    var i: vec2i = vec2i(st);
    var f: vec2f = fract(st);
    var a: vec3f = textureLoad(landTex,i,0).xyz;
    var b: vec3f = textureLoad(landTex,i+vec2i(1,0),0).xyz;
    var c: vec3f = textureLoad(landTex,i+vec2i(0,1),0).xyz;
    var d: vec3f = textureLoad(landTex,i+vec2i(1,1),0).xyz;
    return mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
}

// The harbor map fades its displacement on the sides and at the far shore.
// Restore the missing swell there and taper off the wake before the rear edge.
fn tap(p: vec2f, tide: f32) -> vec3f {
    var rear: f32 = smoothstep(-2.12,-0.70,p.y);
    var apron: f32 = (1.0-smoothstep(47.0,60.0,p.y))*(1.0-smoothstep(15.4,19.92,abs(p.x)));
    var fill: f32 = (1.0-rear)+tide*rear*(1.0-apron);
    if (fill <= 0.0) { return harborTap(p); }

    // Use the harbor's wind and wave phases, with a broad roll offshore.
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var flow: vec2f = vec2f(cos(t),sin(t));
    var windBand: f32 = noise2(p*vec2f(0.37,0.95)-flow);
    var roll: f32 = 0.21+0.58*noise2(p*vec2f(0.91,1.47)+flow*0.71+vec2f(windBand));
    var phase: f32 = 4.41*p.y+1.47*p.x-4.0*t+3.49*roll+2.28*windBand;
    var gust: f32 = sin(phase)+0.63*sin(7.94*p.x-5.91*p.y+6.0*t+3.97*roll);
    var swell: f32 = 0.21*(roll-0.5)+0.048*gust+0.024*sin(13.67*p.y-4.23*p.x-7.0*t+gust);
    var lift: f32 = swell*(0.45+0.74*uniforms.wave);
    var foam: f32 = 0.0;
    var quay: f32 = abs(p.x+0.819*p.y-1.25)*0.774;
    if (quay < 2.8 && dot(p,p) < 51.5*51.5) {
        var burst: f32 = 0.42+0.41*cos(t*3.0+1.96*p.y)+0.27*roll;
        var front: f32 = 0.41+0.25*sin(2.7*p.y-3.0*t)+0.53*roll;
        var surge: f32 = exp(-sq((quay-front)*2.37))*burst;
        var breaker: f32 = exp(-sq((quay-front-0.29-0.28*windBand)*4.13))*burst;
        var bank: f32 = 1.0-smoothstep(49.0,51.5,length(p));
        lift += (0.154*surge+0.048*breaker)*bank;
        foam = (0.83*surge+0.41*breaker)*bank;
    }
    if (fill >= 1.0) { return vec3f(clamp(0.049+lift,-0.215,0.36),foam,roll); }

    var field: vec3f = harborTap(p);
    var height: f32 = mix(0.049,field.x,rear)+fill*lift;
    return vec3f(clamp(height,-0.215,0.36),field.y*rear+fill*foam,mix(field.z,roll,fill));
}

fn sea(eye: vec3f, ray: vec3f, limit: f32, tide: f32) -> f32 {
    if (ray.y > -0.0001) { return 180.0; }
    var head: f32 = max(0.0,(eye.y-0.367)/(-ray.y));
    var stop: f32 = min(limit,(eye.y+0.222)/(-ray.y));
    if (head >= stop) { return 180.0; }
    var flatDepth: f32 = 0.0;
    if (ray.z >= 0.0 && ray.z*head+eye.z > 61.0) {
        var dFar: f32 = (eye.y-0.049)/(-ray.y);
        // Use the analytic sea plane while wave displacements are below
        // the precision of the far field. Blend into marched hits beyond it.
        if (tide <= 0.001) {
            if (dFar < limit) { return dFar; }
            return 180.0;
        }
        flatDepth = dFar;
        var band: f32 = (0.32*tide+0.00002)/(-ray.y);
        head = max(head,dFar-band);
        stop = min(stop,dFar+band);
        if (head >= stop) { return 180.0; }
    }
    var last: f32 = head;
    var d: f32 = head;
    for (var i: i32 = 0; i < 41; i++) {
        var p: vec3f = eye+ray*d;
        var h: f32 = p.y-tap(p.xz,tide).x;
        if (h <= 0.0) {
            for (var k: i32 = 0; k < 6; k++) {
                var mid: f32 = 0.5*(last+d);
                var q: vec3f = eye+ray*mid;
                if (q.y > tap(q.xz,tide).x) { last = mid; } else { d = mid; }
            }
            if (flatDepth>0.0 && tide<0.006) {
                return mix(flatDepth,d,smoothstep(0.001,0.006,tide));
            }
            return d;
        }
        if (d >= stop) { break; }
        last = d;
        d = min(stop,d+max((stop-head)/39.0,h*0.55));
    }
    return 180.0;
}

// Measure frontage on a closed ellipse. The parcel count, block
// numbering and window patterns all close across the bearing seam.
fn harborParcel(normal: vec2f, y: f32, d: f32, k: f32, glow: f32, t: f32, prior: vec4f) -> vec4f {
    if (d<=0.001 || d>=prior.w || y< -0.36 || y>30.0-6.53*k) { return prior; }
    var count: f32 = 336.0-60.0*k;
    var bearing: f32 = atan2(normal.x,normal.y)*0.159154943092+0.5;
    var parcel: f32 = count*bearing+0.31+11.1*k;
    var id: f32 = floor(parcel);
    id -= count*floor(id/count);
    var f: f32 = fract(parcel)-0.5;
    var parcelGroup: f32 = floor(id/6.0);
    var quay: f32 = hashCell(vec2i(vec2f(parcelGroup,41.0+k)));
    // Gaps between projecting piers expose the low roofs farther inland.
    if (k>2.5 && quay<0.47) { return prior; }
    if (k>1.5 && k<2.5 && quay<0.19) { return prior; }
    var seed: f32 = hashCell(vec2i(vec2f(id,11.0+k)));
    var salt: f32 = hashCell(vec2i(vec2f(id,29.0+k)));
    var shape: f32 = hashCell(vec2i(vec2f(id,62.0+k)));
    var district: f32 = noise2(normal*5.41+vec2f(13.8,8.3));
    var cluster: f32 = smoothstep(0.17,0.88,district);
    var reach: f32 = 0.58+0.49*quay+0.67*cluster;
    var base: f32 = 0.79+0.32*quay+0.31*seed;
    var cap: f32 = base+0.93+reach*sq(seed)*(13.94-4.09*k);
    var width: f32 = 0.331+0.147*salt;
    var x: f32 = abs(f)/width;
    var roof: f32 = cap-0.59*smoothstep(0.52,1.0,x);
    var antenna: f32 = 0.0;
    if (shape<0.25) {
        roof = cap-0.421*step(0.74,x)-0.39*step(0.48,x);
    } else if (shape<0.53) {
        roof = cap-0.72*x;
    } else if (shape<0.78) {
        roof = cap-0.15*step(0.83,x);
    }
    if (k>2.5) {
        // The outer sheds have sawtooth roofs and low loading galleries.
        roof = 1.88+0.74*quay+0.32*seed-0.61*x;
        if (shape>0.79) { roof += 1.37*(1.0-step(0.66,x)); }
    }
    if (seed>0.71 && shape>0.38) {
        antenna = (1.0-smoothstep(0.006,0.044,abs(f)))*(1.21+1.67*salt);
    }
    var top: f32 = base;
    if (x<1.0) { top = max(base,roof+antenna); }
    // Lower the last sheds into the water at the mouth of the channel.
    top *= 1.0-smoothstep(0.38,0.55,normal.y);
    if (normal.y>=0.55 || y>top) { return prior; }
    var along: f32 = f+0.5;
    var panes: f32 = 5.0+floor(4.0*salt);
    var w: vec2f = vec2f(along*panes,2.87*y+10.0*k);
    var resident: f32 = hashCell(vec2i(vec2f(11.0*id+floor(w.x),floor(w.y)+37.0*k)));
    var floorLit: f32 = hashCell(vec2i(vec2f(id,floor(w.y)+23.0*k)));
    var cut: vec2f = abs(fract(w)-vec2f(0.5));
    var pane: f32 = (1.0-smoothstep(0.083,0.49,cut.x))*(1.0-smoothstep(0.04,0.46,cut.y));
    if (k>2.5) {
        pane *= smoothstep(0.92,1.31,y);
        pane += 0.38*step(0.076,cut.x)*exp(-sq(12.0*(y-1.46)));
    }
    var lit: f32 = smoothstep(0.51,0.83,resident+0.37*floorLit);
    var bulb: vec3f = mix(vec3f(2.51,1.42,0.57),vec3f(1.57,2.17,3.12),step(0.76,floorLit));
    var dark: vec3f = mix(vec3f(0.022,0.034,0.066),vec3f(0.153,0.149,0.182),0.76-0.21*k);
    dark *= 0.44+0.57*seed+0.29*step(-0.21,f);
    dark += vec3f(0.72,0.223,0.07)*glow*sq(sat(1.0+f))*0.43;
    var col: vec3f = dark;
    if (x<0.95 && y>base && y<roof-0.049) {
        col += bulb*lit*pane*(0.08+0.265*seed);
    }
    if (y<=base) {
        var lamp: f32 = exp(-sq((y-0.71)*3.41))*sq(resident);
        var bollard: f32 = 1.0-smoothstep(0.012,0.051,abs(f));
        col *= 0.64+0.21*bollard;
        col += vec3f(1.85,0.77,0.193)*lamp;
        col += vec3f(1.03,0.67,0.35)*bollard*exp(-sq(11.2*(y-base+0.083)));
    }
    if (antenna>0.0) {
        var pulse: f32 = 0.82+0.18*sin(3.0*t+seed*71.0);
        col += vec3f(2.9,0.33,0.037)*sat(antenna)*pulse*exp(-sq(5.07*(y-top)));
    }
    return vec4f(col,d);
}

// Each tier has its own center, aspect and setback in the harbor.
// Test both crossings for water reflections starting beyond a quay.
fn harborRim(eye: vec3f, ray: vec3f, t: f32, sky: vec3f, limit: f32) -> vec4f {
    if (eye.y>30.0 && ray.y>=0.0) { return vec4f(sky,limit); }
    if (dot(ray.xz,ray.xz)<0.00000001) { return vec4f(sky,limit); }
    var best: vec4f = vec4f(sky,limit);
    var glow: f32 = exp(-3.74*length(ray-sun()));
    for (var j: i32 = 0; j<4; j++) {
        var k: f32 = f32(j);
        var radius: f32 = 127.0-20.9*k;
        var center: vec2f = vec2f(4.71*sin(k*2.19),10.73+3.83*cos(k*1.43));
        var scale: vec2f = vec2f(0.91+0.071*sin(k*1.72),1.0);
        var origin: vec2f = (eye.xz-center)*scale;
        var slope: vec2f = ray.xz*scale;
        var len2: f32 = dot(slope,slope);
        var mid: f32 = -dot(origin,slope)/len2;
        var foot: vec2f = origin+slope*mid;
        var chord: f32 = radius*radius-dot(foot,foot);
        if (chord<=0.0) { continue; }
        var halfSpan: f32 = sqrt(chord/len2);
        var entry: f32 = mid-halfSpan;
        var exitT: f32 = mid+halfSpan;
        if (exitT<=0.001 || entry>=best.w) { continue; }
        if (entry>0.001) {
            best = harborParcel((foot-halfSpan*slope)/radius,eye.y+ray.y*entry,entry,k,glow,t,best);
        }
        if (exitT<best.w) {
            best = harborParcel((foot+halfSpan*slope)/radius,eye.y+ray.y*exitT,exitT,k,glow,t,best);
        }
    }
    return best;
}

// Streets and roofs fill the land behind the ferry terminal. Intersect
// parcels from the water's edge up to the first visible facade.
fn wharfBlocks(eye: vec3f, ray: vec3f, prior: vec4f) -> vec4f {
    var axis: vec2f = ray.xz;
    var base: vec2f = (eye.xz-vec2f(0.0,8.0))*vec2f(0.844,1.0);
    var sweep: vec2f = axis*vec2f(0.844,1.0);
    var speed: f32 = max(0.000001,dot(sweep,sweep));
    var center: f32 = -dot(base,sweep)/speed;
    var foot: vec2f = base+sweep*center;
    var edge: f32 = center+sqrt(max(0.0,72.0*72.0-dot(foot,foot))/speed);
    if (ray.z>0.001) { edge = min(edge,(67.0-eye.z)/ray.z); }
    var asphalt: f32 = (eye.y-0.43)/max(0.000001,-ray.y);
    var start: f32 = max(edge,(eye.y-6.2)/max(0.000001,-ray.y));
    if (start>=min(asphalt,prior.w) || start<0.0) { return prior; }
    var best: vec4f = prior;
    var span: vec2f = vec2f(2.81,3.51);
    var shift: vec2f = vec2f(1.49,67.0);
    var grid: vec2f = (eye.xz-shift)/span;
    var slope: vec2f = axis/span;
    var inv: vec2f = vec2f(1.0)/(slope+vec2f(0.0000001));
    var stride: vec2f = abs(inv);
    var stepDir: vec2f = 2.0*step(vec2f(0.0),slope)-vec2f(1.0);
    var block: vec2f = floor(grid+slope*(start+0.0001));
    var nextT: vec2f = (block+step(vec2f(0.0),slope)-grid)*inv;
    var finish: f32 = min(prior.w,asphalt);
    if (asphalt<prior.w) {
        var road: vec2f = grid+asphalt*slope;
        var delta: vec2f = abs(fract(road)-vec2f(0.5));
        var curb: f32 = smoothstep(0.31,0.48,max(delta.x,delta.y));
        var lamp: f32 = exp(-91.0*sq(length(delta-vec2f(0.413,0.381))));
        var surface: vec3f = vec3f(0.059,0.055,0.079)*(1.0-0.57*curb);
        surface += vec3f(0.81,0.385,0.13)*(0.22+0.72*hashCell(vec2i(floor(road))))*lamp;
        best = vec4f(surface,asphalt);
    }
    for (var i: i32 = 0; i<16; i++) {
        var seed: vec2f = block+vec2f(103.0,371.0);
        var town: f32 = hashCell(vec2i(seed));
        var lot: vec2f = vec2f(0.23,0.26)+vec2f(0.165,0.152)*vec2f(hashCell(vec2i(seed+vec2f(2.0,0.0))),hashCell(vec2i(seed+vec2f(0.0,5.0))));
        var roof: f32 = 0.73+4.94*sq(town);
        var mid: vec2f = block+vec2f(0.5);
        var wall: vec2f = (mid-grid)*inv;
        var enter: vec2f = wall-lot*stride;
        var leave: vec2f = wall+lot*stride;
        var level: f32 = (eye.y-roof)/max(0.000001,-ray.y);
        var hit: f32 = max(start,max(level,max(enter.x,enter.y)));
        if (hit<min(finish,min(leave.x,leave.y)) && town>0.12) {
            var pos: vec2f = grid+hit*slope;
            var gap: vec2f = lot-abs(pos-mid);
            var height: f32 = eye.y+ray.y*hit;
            var tone: vec3f = mix(vec3f(0.026,0.031,0.061),vec3f(0.089,0.066,0.091),town);
            if (level>=max(enter.x,enter.y)) {
                var lip: f32 = 1.0-smoothstep(0.009,0.028,min(gap.x,gap.y));
                var unit: vec2f = abs(pos-mid-vec2f(0.086,-0.042));
                var vent: f32 = 1.0-smoothstep(0.055,0.072,max(unit.x,unit.y));
                tone += vec3f(0.061,0.052,0.066)*(1.0+lip+0.42*vent);
            } else {
                var face: f32 = pos.x;
                if (enter.x>enter.y) { face = pos.y; }
                var light: vec2f = vec2f(face*6.0,height*2.07);
                var pane: vec2f = abs(fract(light)-vec2f(0.5));
                var lit: f32 = smoothstep(0.43,0.96,hashCell(vec2i(floor(light)+seed)));
                tone *= 0.43+0.37*step(enter.x,enter.y);
                tone += vec3f(1.2,0.68,0.27)*lit*(1.0-smoothstep(0.13,0.38,max(pane.x,pane.y)));
            }
            best = vec4f(tone,hit);
            break;
        }
        var hop: f32 = min(nextT.x,nextT.y);
        if (hop>=finish) { break; }
        var advance: vec2f = step(nextT,vec2f(hop));
        block += stepDir*advance;
        nextT += stride*advance;
    }
    if (best.w<prior.w) {
        var haze: f32 = smoothstep(67.0,210.0,best.w);
        best = vec4f(mix(best.rgb,vec3f(0.164,0.134,0.148),haze*0.75),best.w);
    }
    return best;
}

// Keep only the nearest waterfront in front of this ray's current hit.
// The same depth test applies to the view and the reflected skyline.
fn waterfront(eye: vec3f, ray: vec3f, t: f32, air: vec3f, limit: f32, moved: f32) -> vec4f {
    var outer: vec4f = vec4f(air,limit);
    if (moved>0.0) { outer = harborRim(eye,ray,t,air,limit); }
    var distanceHit: f32 = outer.w;
    var sky: vec3f = outer.rgb;
    var glow: f32 = exp(-3.74*length(ray-sun()));
    var dir: vec2f = ray.xy/max(0.15,ray.z);
    if (dir.y>0.294 || ray.z<0.09) { return outer; }
    // Several shorelines slide separately, including the reflected view.
    for (var j: i32 = 0; j < 3; j++) {
        var k: f32 = f32(j);
        var z: f32 = 113.0-23.0*k;
        var wall: f32 = (z-eye.z)/max(0.0001,ray.z);
        if (moved>0.0 && (wall<=0.0 || wall>=distanceHit)) { continue; }
        var p: vec2f = eye.xy+dir*(z-eye.z);
        if (moved>0.0 && abs(p.x)>118.0) { continue; }
        var x: f32 = 0.456*p.x+11.1*k;
        var id: f32 = floor(x);
        var f: f32 = fract(x)-0.5;
        var seed: f32 = hashCell(vec2i(vec2f(id,k)));
        var district: f32 = exp(-sq(0.043*p.x))+0.36*exp(-sq(0.035*p.x-1.03));
        var top: f32 = 1.65+(0.67+district*1.03)*sq(seed)*(14.0-4.24*k);
        var shoulder: f32 = smoothstep(0.16,0.49,abs(f));
        var roof: f32 = top-0.65*shoulder;
        var spire: f32 = (1.0-smoothstep(0.003,0.041,abs(f)))*step(0.71,seed);
        var base: f32 = 0.81+noise2(vec2f(x*0.22,k))*1.52;
        var facade: f32 = step(abs(f),0.321+0.164*hashCell(vec2i(vec2f(id,6.7+k))));
        var h: f32 = mix(base,roof+2.47*spire,facade);
        if (p.y > h || (moved>0.0 && p.y< -0.36)) { continue; }
        distanceHit = wall;
        var w: vec2f = vec2f(6.0*x+0.5,2.87*p.y+10.0*k);
        var resident: f32 = hashCell(vec2i(floor(w)));
        var floorLit: f32 = hashCell(vec2i(vec2f(id,floor(w.y))));
        var windowLight: f32 = smoothstep(0.51,0.83,resident+0.37*floorLit);
        var cut: vec2f = abs(fract(w)-vec2f(0.5));
        var pane: f32 = (1.0-smoothstep(0.083,0.49,cut.x))*(1.0-smoothstep(0.04,0.46,cut.y));
        var bulb: vec3f = mix(vec3f(2.51,1.42,0.57),vec3f(1.57,2.17,3.12),step(0.76,floorLit));
        var dark: vec3f = mix(vec3f(0.022,0.034,0.066),vec3f(0.153,0.149,0.182),0.76-0.31*k);
        dark *= 0.44+0.57*seed+0.29*step(-0.21,f);
        dark += vec3f(0.72,0.223,0.07)*glow*sq(sat(1.0+f))*0.43;
        var reflection: f32 = exp(-sq((p.y-0.71)*2.9));
        var shore: vec3f = vec3f(1.85,0.77,0.193)*reflection*sq(resident);
        shore *= 1.0-0.89*moved*step(k,1.5);
        sky = dark+bulb*windowLight*pane*(0.08+0.265*seed)*step(p.y,roof)+shore;
        sky += vec3f(2.9,0.33,0.037)*spire*exp(-sq(5.07*(p.y-h)));
    }
    // Shells are cut from a fan of curved roofs at different depths.
    if (dir.x < -0.14 && dir.x > -0.91 && dir.y < 0.18) {
        for (var i: i32 = 0; i < 5; i++) {
            var k: f32 = f32(i);
            var p: vec2f = eye.xy+dir*(52.0-1.77*k-eye.z);
            var shell: f32 = (52.0-1.77*k-eye.z)/max(0.0001,ray.z);
            if (moved>0.0 && (shell<=0.0 || shell>=distanceHit)) { continue; }
            var x: f32 = p.x+28.5-2.58*k;
            var level: f32 = p.y-0.96;
            var size: f32 = 2.39+3.82*exp(-sq(0.48*(k-2.0)));
            var y: f32 = level/size;
            var turnSide: f32 = 1.0-2.0*step(2.5,k);
            var lobe: f32 = x*turnSide/size;
            var heel: f32 = -0.83+0.78*y-0.16*y*y;
            var lip: f32 = 0.68-0.91*y*y;
            var width: f32 = lip-heel;
            var span: f32 = (lobe-heel)/max(0.02,width);
            if (y >= 0.0 && y < 1.0 && span > 0.0 && span < 1.0) {
                var rib: f32 = sat(0.71+0.28*cos(41.0*span+2.8*y));
                var light: f32 = smoothstep(0.1,0.52,span)*(1.0-0.57*smoothstep(0.57,0.81,span));
                var glint: f32 = exp(-57.0*abs(1.0-span));
                var porcelain: vec3f = mix(vec3f(0.089,0.117,0.171),vec3f(0.96,0.864,0.77),light);
                distanceHit = shell;
                sky = porcelain*(0.65+0.49*rib)+glint*vec3f(1.97,1.12,0.51);
                var cove: f32 = 0.75*sq(sat(1.0-2.64*(1.0-span)));
                var glass: f32 = (1.0-smoothstep(0.18+cove,0.23+cove,y))*smoothstep(0.06,0.32,span);
                sky = mix(sky,vec3f(0.023,0.027,0.046)+vec3f(0.37,0.14,0.041)*exp(-sq(23.0*(y-cove-0.177))),glass);
            }
            if (abs(x) < 3.62 && p.y <= 0.96 && p.y >= 0.0) {
                var windowLight: f32 = step(0.34,fract(p.x*2.37))*smoothstep(0.31,0.73,p.y);
                distanceHit = shell;
                sky = vec3f(0.041,0.033,0.041)+vec3f(1.51,0.62,0.152)*windowLight;
            }
        }
    }
    return vec4f(sky,distanceHit);
}

fn horizon(eye: vec3f, ray: vec3f, t: f32) -> vec3f {
    var dir: vec2f = ray.xy/max(0.15,ray.z);
    var glow: f32 = exp(-3.74*length(ray-sun()));
    var domeBlend: f32 = 0.0;
    if (rigChanged()) {
        var front: f32 = smoothstep(0.56,0.82,ray.z)*(1.0-smoothstep(0.48,0.74,ray.y));
        domeBlend = (1.0-front)*portMotion();
    }
    var sky: vec3f = vec3f(0.0);
    if (domeBlend < 1.0) {
        var py: f32 = max(0.0,dir.y);
        var flow: vec2f = vec2f(0.21*sin(t),0.12*cos(t));
        var uv: vec2f = dir*vec2f(3.1,7.1)+flow;
        var cloud: f32 = fbm(uv+vec2f(0.51*noise2(uv*2.17+flow)));
        var shade: f32 = fbm(uv*vec2f(1.91,3.6)+vec2f(2.31,0.7)*cloud);
        var wisps: f32 = noise2(vec2f(uv.x*6.9,uv.y*21.0+6.81*cloud));
        var west: f32 = smoothstep(-0.87,1.09,dir.x);
        var sunset: f32 = exp(-3.26*py)*west;
        sky = mix(vec3f(0.32,0.31,0.39),vec3f(0.026,0.132,0.33),smoothstep(0.015,0.43,py));
        sky += vec3f(1.93,0.401,0.062)*sq(sunset)+vec3f(2.1,0.78,0.13)*glow;
        var mask: f32 = smoothstep(0.36,0.72,0.67*cloud+0.39*shade+0.12*wisps);
        var edge: f32 = smoothstep(0.17,0.72,shade+0.21*wisps-0.14*cloud);
        var cloudTint: vec3f = mix(vec3f(0.058,0.122,0.248),vec3f(0.33,0.115,0.152),sunset+0.26*west);
        cloudTint += vec3f(2.85,0.654,0.124)*(0.21*west+1.53*glow)*sq(edge);
        sky = mix(sky,cloudTint,mask*0.79);
        sky += vec3f(3.01,0.83,0.072)*glow*glow*glow*(0.29+0.54*(1.0-mask)+0.33*wisps);
    }
    if (domeBlend > 0.0) {
        var ey: f32 = max(0.0,ray.y);
        var dPy: f32 = ey*1.25;
        var dFlow: vec2f = vec2f(0.21*sin(t),0.12*cos(t));
        var dUv: vec2f = vec2f(ray.x,ray.z)/(ey+0.44)*1.62+dFlow;
        var dCloud: f32 = fbm(dUv+vec2f(0.51*noise2(dUv*2.17+dFlow)));
        var dShade: f32 = fbm(dUv*2.45+vec2f(2.31,0.7)*dCloud);
        var dWisps: f32 = noise2(dUv*8.2+vec2f(4.2,6.81)*dCloud);
        var sunProj: f32 = dot(ray.xz,vec2f(0.686843,0.726806));
        var dWest: f32 = sq(smoothstep(0.02,1.02,sunProj));
        var dSunset: f32 = exp(-3.26*dPy)*dWest;
        var anti: f32 = sq(smoothstep(0.0,0.95,-sunProj));
        var belt: f32 = exp(-4.8*ey)*smoothstep(-0.02,0.08,ray.y)*anti;
        var dSky: vec3f = mix(vec3f(0.32,0.31,0.39),vec3f(0.026,0.132,0.33),smoothstep(0.015,0.43,dPy));
        dSky = mix(dSky,vec3f(0.015,0.074,0.21),smoothstep(0.45,0.96,ey));
        dSky += vec3f(1.93,0.401,0.062)*sq(dSunset)+vec3f(2.1,0.78,0.13)*glow;
        dSky += vec3f(0.16,0.082,0.13)*belt;
        var dMask: f32 = smoothstep(0.36,0.72,0.67*dCloud+0.39*dShade+0.12*dWisps-0.04*smoothstep(0.45,0.95,ey));
        dMask *= (0.35+0.65*smoothstep(0.0,0.09,ey))*smoothstep(-0.12,0.0,ray.y);
        var dEdge: f32 = smoothstep(0.17,0.72,dShade+0.21*dWisps-0.14*dCloud);
        var dTint: vec3f = mix(vec3f(0.058,0.122,0.248),vec3f(0.33,0.115,0.152),sat(dSunset+0.26*dWest));
        dTint = mix(dTint,vec3f(0.095,0.112,0.205),0.35*belt);
        dTint += vec3f(2.85,0.654,0.124)*(0.21*dWest+1.53*glow)*sq(dEdge);
        dTint += vec3f(0.09,0.085,0.135)*(1.0-dWest)*sq(dEdge)*(0.45+0.55*smoothstep(-0.2,0.6,sunProj));
        dSky = mix(dSky,dTint,dMask*0.79);
        dSky += vec3f(3.01,0.83,0.072)*glow*glow*glow*(0.29+0.54*(1.0-dMask)+0.33*dWisps);
        var below: f32 = 1.0-smoothstep(-0.14,-0.01,ray.y);
        dSky = mix(dSky,vec3f(0.042,0.072,0.135),below*0.72);
        sky = mix(sky,dSky,domeBlend);
    }
    var sway: f32 = portMotion();
    var skyline: vec3f = waterfront(eye,ray,t,sky,10000.0,sway).rgb;
    if (sway>0.0 && sway<0.054) {
        var source: vec3f = waterfront(eye,ray,t,sky,10000.0,0.0).rgb;
        skyline = mix(source,skyline,smoothstep(0.0,0.054,sway));
    }
    return skyline;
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
    var st: vec3f = q / max(size, vec3f(0.001));
    var key: f32 = origin.w;

    var edge: vec3f = size - abs(q);
    var normal: vec3f = u.xyz * sign(q.x);
    if (edge.y < edge.x) { normal = v.xyz * sign(q.y); }
    if (edge.z < min(edge.x, edge.y)) { normal = w.xyz * sign(q.z); }

    var rake: f32 = 0.56;
    var run: f32 = 0.22;
    if (i >= 312 && i < 384 && (i-312)%24 < 2) { run = 1.22; rake = 0.69; }
    if (i >= 312 && i < 384 && (i-312)%24 <= 7 && edge.x*rake+edge.z-rake*run < 0.00037) {
        normal = normalize(rake*sign(q.x)*u.xyz+sign(q.z)*w.xyz);
    }
    var face: vec2f = vec2f(q.x + q.z, q.y);
    var grit: f32 = fbm(face * 8.4);
    var ndl: f32 = sat(dot(normal, sun()));
    var rim: f32 = pow(1.0 - sat(dot(-ray, normal)), 3.0);
    var sunsetWarm: vec3f = vec3f(1.95, 0.72, 0.22);
    var bulb: vec3f = vec3f(3.15, 1.32, 0.34);

    if (key < 2.5) {
        var longAxis: f32 = q.y;
        var crossAxis: f32 = q.x+q.z;
        if (key == 0.0) { longAxis = p.x*0.851024+p.z*0.525126; crossAxis = q.z; }
        var plate: vec2f = vec2f(longAxis*3.2,12.0*crossAxis);
        var bolt: vec2f = fract(plate)-vec2f(0.5);
        var stud: f32 = exp(-31.0*dot(bolt,bolt));
        var web: f32 = abs(abs(st.x)-0.82);
        var seam: f32 = 1.0-smoothstep(0.025,0.09,web);
        var scuff: f32 = noise2(plate*vec2f(0.64,2.95));
        var steel: vec3f = mix(vec3f(0.013,0.022,0.043),vec3f(0.084,0.088,0.093),grit);
        steel *= (0.69+0.81*scuff)*(0.51+1.7*ndl*sunlit);
        steel += sunsetWarm*(0.18*ndl*sunlit+0.115*rim)*(0.39+0.76*grit);
        steel += (0.122*seam+0.087*stud)*(0.44+0.69*scuff)*vec3f(1.0,0.7,0.41);
        if (key == 0.0 || key == 0.5) {
            var uBridge: f32 = dot(p.xz-vec2f(0.0,15.94),vec2f(0.851024,0.525126));
            var panel: f32 = abs(fract(uBridge*1.4285714)-0.5);
            steel *= 0.41+0.59*smoothstep(0.01,0.088,panel);
            var xBrace: f32 = abs(fract(2.0*uBridge+0.62*q.z)-0.5);
            steel += vec3f(0.06,0.041,0.025)*smoothstep(0.42,0.49,xBrace);
            var span: f32 = abs(fract(uBridge/2.8+0.5)-0.5);
            var dr: f32 = sq(2.8*span)+sq((p.y-6.72)*1.6);
            if (key == 0.5) {
                var chase: f32 = sq(sq(sat(cos(0.72*uBridge-2.0*t+uniforms.traffic*3.0))));
                steel += bulb*(0.59+0.41*chase)*(11.1*exp(-126.0*dr)+0.42*exp(-6.1*dr));
            }
        }
        return steel;
    }
    if (key < 3.0) {
        var course: f32 = p.y*2.8;
        var tile: vec2f = vec2f(1.61*face.x+0.5*floor(course),course);
        var grout: vec2f = abs(fract(tile)-vec2f(0.5));
        var slab: f32 = 1.0-smoothstep(0.43,0.49,max(grout.x,grout.y));
        var lit: f32 = exp(-2.4*abs(6.2-p.y));
        return vec3f(0.176,0.145,0.124)*(0.4+0.52*slab+0.56*grit)*(0.47+1.31*ndl)+vec3f(0.81,0.34,0.091)*lit*sat(1.0-0.72*abs(st.z));
    }
    if (key == 7.5) { return vec3f(4.53,1.97,0.399)*(0.24+0.76*smoothstep(0.0,0.31,1.0-min(abs(st.x),abs(st.z)))); }
    if (key == 7.0) { return vec3f(12.0,6.5,3.76); }
    if (key == 8.0) { return vec3f(6.4,0.09,0.043); }
    if (key == 9.0) { return vec3f(0.044,4.9,1.23); }
    if (key == 6.0) { return vec3f(0.027,0.082,0.086)*(0.54+ndl+grit); }
    if (key == 6.5) { return mix(vec3f(0.019,0.031,0.049),vec3f(0.65,0.32,0.18),1.0-smoothstep(0.18,0.27,abs(st.y-0.3))); }
    // Heritage emerald-and-cream harbor ferries (keys 3.0, 4.0, 5.0)
    if (key == 3.0) {
        // Deep glossy heritage emerald hull with dark anti-fouling boot-top, cream rub-rail & brass portholes
        var bootTop: f32 = 1.0 - smoothstep(-0.62, -0.32, st.y);
        var creamStripe: f32 = smoothstep(0.56, 0.72, st.y);
        var porthole: f32 = (1.0 - smoothstep(0.11, 0.19, length(vec2f(fract(q.x * 1.15) - 0.5, (st.y - 0.12) * 1.6))));
        var hullCol: vec3f = mix(vec3f(0.012, 0.115, 0.088), vec3f(0.018, 0.022, 0.032), bootTop);
        hullCol = mix(hullCol, vec3f(0.68, 0.56, 0.34), creamStripe);
        hullCol *= (0.45 + 0.85 * ndl + 0.45 * grit);
        var glint: f32 = pow(sat(dot(reflect(ray,normal),sun())),12.0);
        hullCol += sunsetWarm*(0.087*rim+0.26*glint);
        var ring: f32 = abs(length(vec2f(fract(q.x*2.23)-0.5,(st.y-0.018)*0.93))-0.111);
        hullCol += vec3f(0.58,0.37,0.13)*exp(-sq(19.0*ring));
        return hullCol*(1.0-0.68*porthole);
    }
    if (key == 4.0 || key == 4.5) {
        // Warm cream passenger cabin with finely mullioned glowing golden saloon windows & cozy interior depth
        var winBand: f32 = (1.0 - smoothstep(0.54, 0.72, abs(st.y))) * smoothstep(0.06, 0.15, abs(fract(q.x * 2.42) - 0.5));
        var endWindow: f32 = (1.0 - smoothstep(0.52, 0.72, abs(st.y))) * smoothstep(0.08, 0.18, abs(fract(q.z * 1.45) - 0.5));
        var paneMask: f32 = mix(winBand, endWindow, step(edge.x, edge.z));
        var bayId: f32 = hashCell(vec2i(vec2f(floor(q.x * 2.42) + f32(i) * 3.0, f32(i))));
        var interiorWarm: f32 = 0.046 + 0.67 * sq(bayId) + 0.083 * (1.0 - abs(st.y));
        var creamSiding: vec3f = vec3f(0.58, 0.50, 0.38) * (0.45 + 0.75 * ndl + 0.30 * grit);
        var saloonGlow: vec3f = vec3f(2.48, 1.24, 0.43) * interiorWarm * (0.72 + 0.38 * grit);
        var glazing: f32 = (q.x+q.z)*4.84;
        var mullion: f32 = smoothstep(0.009,0.069,abs(fract(glazing)-0.5));
        var silhouette: f32 = 1.0-smoothstep(0.35,0.74,abs(fract(glazing*0.32+0.17*bayId)-0.5)+0.69*abs(st.y+0.5));
        var room: vec3f = saloonGlow*mullion*(1.0-0.87*silhouette);
        if (key == 4.5) { room *= vec3f(0.082,0.12,0.18); }
        return mix(creamSiding*0.71,room,paneMask);
    }
    // White-painted upper deck overhangs, railings & wheelhouse trim catching golden sunset light
    var trimCol: vec3f = vec3f(0.68, 0.62, 0.50) * (0.31 + 0.46 * ndl + 0.26 * grit) + sunsetWarm * 0.12 * rim;
    return trimCol + bulb * 0.068 * smoothstep(0.6, 1.0, -normal.y);
}


fn mist(eye: vec3f, ray: vec3f, col: vec3f, depth: f32, t: f32, offset: f32) -> vec3f {

    var slope: vec2f = ray.xy/max(0.14,ray.z);
    var windUV: vec2f = vec2f(cos(t),sin(t));
    var vapor: f32 = noise2(slope*vec2f(9.1,17.0)+windUV*0.32);
    var thick: f32 = portMotion();
    if (thick>0.0) {
        var fog: vec3f = ray*min(17.0,depth*0.72)+eye*0.21;
        var bank: f32 = noise2(fog.xz*0.63+windUV*0.44);
        var wisp: f32 = noise2(fog.xy*vec2f(0.47,1.32)-windUV*0.38+vec2f(bank));
        var layer: f32 = noise2(fog.zy*vec2f(0.55,1.72)+windUV*0.45);
        vapor = mix(vapor,0.31*bank+0.35*wisp+0.34*layer,thick);
    }
    var path: f32 = 1.0-exp(-min(depth,52.0)*0.012*(0.22+uniforms.veil)*(0.56+0.84*vapor));
    var color: vec3f = mix(col,vec3f(0.14,0.13,0.16)*(0.5+vapor),path);

    return color;
}



// The quay and its hardware share a local vertical section. Coils sit
// on the flared foot of the casting and unwind along the stone coping.
fn mooring(p: vec3f) -> vec3f {
    var q: vec2f = p.xz-vec2f(-2.11,3.42);
    return vec3f(dot(q,vec2f(0.773643,0.633622)),p.y-0.555,dot(q,vec2f(-0.633622,0.773643)));
}
fn postProfile(p: vec3f) -> f32 {
    var x: f32 = length(p.xz);
    var hub: f32 = length(vec2f(max(0.0,x-0.226),p.y-0.513))-0.072;
    var foot: f32 = length(vec2f(max(0.0,x-0.267),p.y-0.036))-0.038;
    var throat: f32 = 0.178+0.064*smoothstep(0.32,0.53,p.y)+0.047*(1.0-smoothstep(0.03,0.21,p.y));
    var stem: f32 = max(x-throat,abs(p.y-0.272)-0.24);
    return min(min(hub,foot),stem);
}
fn hawser(z: f32) -> f32 {
    var s: f32 = max(0.0,-z);
    return 0.258-0.51*smoothstep(0.13,1.71,s)+0.093*sin(4.41*s)*smoothstep(0.0,0.57,s);
}
fn coil(p: vec3f) -> vec2f {
    var r: f32 = length(p.xz);
    var h: f32 = p.y-0.131;
    var lower: f32 = length(vec2f(r-0.258,h));
    var upper: f32 = length(vec2f(r-0.239,h-0.111));
    var phase: f32 = atan2(p.z,p.x+0.0000001);
    var angle: f32 = atan2(h,r-0.258+0.0000001);
    if (upper < lower) { angle = atan2(h-0.111,r-0.239+0.0000001); }
    var path: f32 = 16.0*phase;
    var uncoil: f32 = length(vec2f(p.x-hawser(p.z),p.y-0.057-0.074*exp(-sq(p.z*1.7))));
    if (rigChanged()) { uncoil = length(vec2f(uncoil,max(0.0,-2.86-p.z))); }
    var dist: f32 = min(lower,upper);
    if (p.z < 0.0 && uncoil < dist) {
        dist = uncoil;
        angle = atan2(p.y-0.057-0.074*exp(-sq(p.z*1.7)),p.x-hawser(p.z)+0.0000001);
        path = 62.0*p.z;
    }
    var strand: f32 = 3.0*angle-path;
    return vec2f(dist-0.052-0.0063*cos(strand),strand);
}
fn iron(p: vec3f) -> vec2f {
    var post: f32 = postProfile(p);
    var rope: vec2f = coil(p);
    if (rope.x < post) { return vec2f(rope.x,4.0); }
    return vec2f(post,3.0);
}
// Intersections in the local bases of the bridge and the quay, clipped
// to the closest visible surface before shading masonry or hardware.
fn quaySpan(p: vec3f, inv: vec3f, halfSize: vec3f) -> vec2f {
    var a: vec3f = (-halfSize-p)*inv;
    var b: vec3f = (halfSize-p)*inv;
    var lo: vec3f = min(a,b);
    var hi: vec3f = max(a,b);
    return vec2f(max(lo.x,max(lo.y,lo.z)),min(hi.x,min(hi.y,hi.z)));
}

fn quayBlock(hit: vec2f, p: vec3f, inv: vec3f, halfSize: vec3f, tag: f32) -> vec2f {
    var span: vec2f = quaySpan(p,inv,halfSize);
    if (span.x > 0.0 && span.x < min(hit.x,span.y)) { return vec2f(span.x,tag); }
    return hit;
}

fn viaduct(p: vec3f) -> vec3f {
    return vec3f(dot(p.xz,vec2f(0.851024,0.525126)),p.y,dot(p.xz,vec2f(-0.525126,0.851024)));
}

fn bridgeFeet(eye: vec3f, ray: vec3f, firstHit: vec2f) -> vec2f {
    var p: vec3f = viaduct(eye-vec3f(0.0,0.0,15.94));
    var inv: vec3f = vec3f(1.0)/(viaduct(ray)+vec3f(1e-9));
    var hit: vec2f = firstHit;
    var span: vec2f = quaySpan(p-vec3f(0.0,3.1,0.0),inv,vec3f(91.0,3.88,3.1));
    if (max(0.0,span.x) >= min(hit.x,span.y)) { return hit; }
    // Masonry shoes carry the low ends of the two cantilevers.
    for (var j: i32 = 0; j < 2; j++) {
        var s: f32 = f32(j)*2.0-1.0;
        hit = quayBlock(hit,p-vec3f(-14.0,1.87,2.17*s),inv,vec3f(0.54,1.44,0.56),6.0);
        hit = quayBlock(hit,p-vec3f(-14.0,3.19,2.17*s),inv,vec3f(0.64,0.13,0.66),6.0);
        // Carry the girder spacing out to the stone landings.
        var wing: vec2f = quaySpan(p-vec3f(s*68.8,3.1,0.0),inv,vec3f(22.0,3.88,2.86));
        if (max(0.0,wing.x) >= min(hit.x,wing.y)) { continue; }
        for (var i: i32 = 0; i < 5; i++) {
            var u: f32 = s*(47.5+8.9*f32(i));
            hit = quayBlock(hit,p-vec3f(u,3.1,2.32),inv,vec3f(0.44,3.87,0.43),6.0);
            hit = quayBlock(hit,p-vec3f(u,3.1,-2.32),inv,vec3f(0.44,3.87,0.43),6.0);
        }
        hit = quayBlock(hit,p-vec3f(s*89.54,3.1,0.0),inv,vec3f(0.94,3.87,2.79),6.0);
    }
    return hit;
}

fn wharfSheds(o: vec3f, d: vec3f, inv: vec3f, firstHit: vec2f) -> vec2f {
    var hit: vec2f = firstHit;
    var row: vec2f = quaySpan(o-vec3f(-13.9,4.7,-1.9),inv,vec3f(9.1,4.71,41.0));
    if (max(0.0,row.x) >= min(hit.x,row.y)) { return hit; }
    for (var j: i32 = 0; j < 13; j++) {
        var house: vec4f = wharfHouse(f32(j));
        var p: vec3f = o-vec3f(house.x,0.5*house.w,house.y);
        if (j >= 6) {
            hit = quayBlock(hit,p,inv,vec3f(house.z,0.5*house.w,4.1),10.0+f32(j));
            continue;
        }
        var span: vec2f = quaySpan(p,inv,vec3f(house.z,0.5*house.w,3.08));
        if (max(0.0,span.x) >= min(hit.x,span.y)) { continue; }
        // Clip the shed to two rolled zinc roof planes.
        for (var a: i32 = 0; a < 2; a++) {
            var slope: f32 = 0.34*(f32(a)*2.0-1.0);
            var roof: f32 = house.w-o.y-slope*p.z;
            var dy: f32 = d.y+slope*d.z;
            if (dy < 0.0) { span.x = max(span.x,roof/min(-1e-9,dy)); }
            else { span.y = min(span.y,roof/max(1e-9,dy)); }
        }
        if (span.x > 0.0 && span.x < min(hit.x,span.y)) { hit = vec2f(span.x,10.0+f32(j)); }
    }
    return hit;
}

fn quayFixtures(o: vec3f, d: vec3f, inv: vec3f, firstHit: vec2f) -> vec2f {
    var hit: vec2f = firstHit;
    var lamps: vec2f = quaySpan(o-vec3f(0.0,1.28,-19.65),inv,vec3f(0.14,1.29,13.23));
    if (max(0.0,lamps.x) < min(hit.x,lamps.y)) {
        for (var j: i32 = 0; j < 6; j++) {
            var p: vec3f = o+vec3f(0.0,0.0,6.58+5.23*f32(j));
            hit = quayBlock(hit,p-vec3f(0.0,1.16,0.0),inv,vec3f(0.038,1.16,0.038),7.0);
            hit = quayBlock(hit,p-vec3f(0.0,0.311,0.0),inv,vec3f(0.093,0.311,0.093),7.0);
            hit = quayBlock(hit,p-vec3f(0.0,2.39,0.0),inv,vec3f(0.078,0.097,0.078),8.0);
            hit = quayBlock(hit,p-vec3f(0.0,2.509,0.0),inv,vec3f(0.121,0.034,0.121),7.0);
        }
    }
    var posts: vec2f = quaySpan(o-vec3f(0.17,0.285,0.0),inv,vec3f(0.126,0.285,31.50));
    var a: f32 = max(0.0,posts.x);
    var b: f32 = min(hit.x,posts.y);
    if (a >= b) { return hit; }
    // Only visit the stretch of the coping covered by this ray.
    var z: vec2f = (vec2f(o.z)+d.z*vec2f(a,b))/2.09;
    var first: i32 = max(-15,i32(ceil(min(z.x,z.y)-0.061)));
    var last: i32 = min(15,i32(floor(max(z.x,z.y)+0.061)));
    var norm: f32 = dot(d.xz,d.xz);
    for (var j: i32 = first; j <= last; j++) {
        if (j >= -2 && j <= 0) { continue; }
        var w: vec2f = (o.xz+0.5*(a+b)*d.xz)-vec2f(0.17,2.09*f32(j));
        var mid: f32 = -dot(w,d.xz)/max(1e-18,norm);
        var radial: vec2f = w+d.xz*mid;
        var disc: f32 = 0.015625-dot(radial,radial);
        if (disc < 0.0) { continue; }
        var reach: f32 = sqrt(disc/max(1e-18,norm));
        var enter: f32 = max(a,0.5*(a+b)+mid-reach);
        if (enter > 0.0 && enter < min(hit.x,min(b,0.5*(a+b)+mid+reach))) { hit = vec2f(enter,5.0); }
    }
    return hit;
}

fn berth(eye: vec3f, ray: vec3f, limit: f32, extended: bool) -> vec2f {
    var hit: vec2f = vec2f(limit,0.0);
    var aim: vec3f = vec3f(0.773643,0.0,0.633622);
    var dist: f32 = dot(eye,aim)-1.25*aim.x;
    var v: f32 = dot(ray,aim);
    if (ray.y < -0.001) {
        var deck: f32 = (0.555-eye.y)/ray.y;
        if (deck > 0.0 && deck < limit && dist+v*deck < 0.0) { hit = vec2f(deck,1.0); }
    }
    if (v < -0.001 && dist >= 0.0) {
        var wall: f32 = -dist/v;
        if (wall < hit.x && eye.y+ray.y*wall < 0.555) { hit = vec2f(wall,2.0); }
    }
    if (!extended && ray.y > -0.0001) { return hit; }
    var o: vec3f = mooring(eye);
    var d: vec3f = vec3f(v,ray.y,dot(ray.xz,vec2f(-0.633622,0.773643)));
    if (extended) {
        // The end of the promenade curves back before the outer harbour.
        if (length(eye.xz+hit.x*ray.xz) > 51.5) { hit = vec2f(limit,0.0); }
        if (length(eye.xz) > 51.5) {
            var b: f32 = -dot(eye.xz,ray.xz);
            var c: f32 = dot(eye.xz,eye.xz)-51.5*51.5;
            var disc: f32 = b*b-dot(ray.xz,ray.xz)*c;
            if (b > 0.0 && disc > 0.0) {
                var rim: f32 = c/(b+sqrt(disc));
                if (rim < hit.x && dist+v*rim < 0.0 && eye.y+ray.y*rim < 0.555) { hit = vec2f(rim,2.0); }
            }
        }
        var invQ: vec3f = vec3f(1.0)/(d+vec3f(1e-9));
        hit = bridgeFeet(eye,ray,hit);
        hit = wharfSheds(o,d,invQ,hit);
        hit = quayFixtures(o,d,invQ,hit);
    } else if (abs(d.x) < 0.54 && d.z > 0.41) {
        // Intersect the barrel and cap before marching the close hardware.
        var inv: f32 = 1.0/max(0.001,dot(d.xz,d.xz));
        var top: f32 = (0.57-o.y)/d.y;
        for (var j: i32 = 1; j <= 15; j++) {
            var axis: vec2f = vec2f(0.17,2.09*f32(j));
            var w: vec2f = o.xz-axis;
            var mid: f32 = -dot(d.xz,w)*inv;
            var near: vec2f = w+d.xz*mid;
            var disc: f32 = 0.015625-dot(near,near);
            if (disc < 0.0) { continue; }
            var halfSpan: f32 = sqrt(disc*inv);
            var enter: f32 = max(top,mid-halfSpan);
            if (enter < hit.x && enter < mid+halfSpan) { hit = vec2f(enter,5.0); }
        }
    }
    var m: vec3f = (vec3f(0.0,0.29,-1.28)-o)/(d+vec3f(0.0000001));
    var s: vec3f = vec3f(0.41,0.308,1.64)/abs(d+vec3f(0.0000001));
    var nearT: vec3f = m-s;
    var farT: vec3f = m+s;
    var a: f32 = max(nearT.x,max(nearT.y,nearT.z));
    if (extended) { a = max(a,0.00001); }
    var end: f32 = min(hit.x,min(farT.x,min(farT.y,farT.z)));
    for (var i: i32 = 0; i < 54; i++) {
        if (a >= end) { break; }
        var k: vec2f = iron(o+d*a);
        if (k.x < 0.00044) { return vec2f(a,k.y); }
        a += 0.68*k.x;
    }
    return hit;
}
fn wharfStone(p: vec3f) -> vec3f {
    var b: vec3f = viaduct(p-vec3f(0.0,0.0,15.94));
    var x: f32 = b.x+b.z;
    var y: f32 = 2.8*b.y;
    var joint: vec2f = abs(fract(vec2f(1.61*x+0.5*floor(y),y))-vec2f(0.5));
    var slab: f32 = 1.0-smoothstep(0.43,0.49,max(joint.x,joint.y));
    var grit: f32 = fbm(vec2f(x,b.y)*8.4);
    var lateral: f32 = abs(abs(b.z)-2.32);
    var lamp: f32 = exp(-2.4*abs(6.2-b.y));
    var heel: f32 = smoothstep(0.16,0.74,b.y);
    var faceLit: f32 = 0.52+0.74*step(0.4,lateral)+0.21*step(3.14,b.y);
    return vec3f(0.176,0.145,0.124)*(0.4+0.52*slab+0.56*grit)*faceLit*(0.45+0.55*heel)+vec3f(0.81,0.34,0.091)*lamp*sat(1.0-1.68*lateral);
}

// Leaded arched windows, brick piers and riveted zinc on the landward wharf.
fn wharfWalls(q: vec3f, k: f32) -> vec3f {
    var house: vec4f = wharfHouse(k);
    var pt: vec2f = q.xz-house.xy;
    var roof: f32 = house.w;
    var halfZ: f32 = 4.1;
    if (k < 6.0) {
        roof -= 0.34*abs(pt.y);
        halfZ = 3.08;
    }
    if (q.y > roof-0.018) {
        var grain: f32 = noise2(q.xz*11.7);
        var seam: f32 = smoothstep(0.39,0.48,abs(fract(pt.x*4.1)-0.5));
        var crest: f32 = 1.0-smoothstep(0.04,0.094,abs(pt.y));
        return vec3f(0.084,0.101,0.129)*(0.43+0.91*grain+0.62*seam+0.41*crest)+vec3f(0.16,0.053,0.021)*step(0.0,pt.y);
    }
    var face: f32 = pt.y;
    var light: f32 = 0.39+0.91*step(0.0,pt.x);
    if (halfZ-abs(pt.y) < house.z-abs(pt.x)) {
        face = pt.x;
        light = 0.46+0.31*step(0.0,pt.y);
    }
    var wall: vec2f = vec2f(face,q.y);
    var grain: f32 = noise2(wall*17.6);
    var courses: vec2f = wall*vec2f(3.8,7.7);
    courses.x += 0.5*floor(courses.y);
    var edge: f32 = max(abs(fract(courses.x)-0.5),abs(fract(courses.y)-0.5));
    var brick: f32 = smoothstep(0.41,0.49,edge);
    var masonry: vec3f = mix(vec3f(0.105,0.037,0.021),vec3f(0.215,0.108,0.058),hashCell(vec2i(floor(courses))));
    masonry = mix(masonry,vec3f(0.138,0.134,0.147),0.55*brick);
    var bay: vec2f = wall*vec2f(0.81,0.6)+vec2f(0.5,0.0);
    var st: vec2f = fract(bay)-vec2f(0.5);
    var seed: f32 = hashCell(vec2i(floor(bay)+vec2f(k,17.0*k)));
    var opening: f32 = max(abs(st.y+0.041)-0.282,length(vec2f(st.x,max(0.0,st.y-0.071)))-0.337);
    var trim: f32 = max(smoothstep(0.411,0.45,abs(st.x)),1.0-smoothstep(0.02,0.047,abs(opening)));
    var band: f32 = max(1.0-smoothstep(0.064,0.131,roof-q.y),1.0-smoothstep(0.042,0.089,abs(q.y-0.23)));
    masonry = mix(masonry,vec3f(0.306,0.23,0.147),max(trim,band));
    var frame: vec2f = abs(fract(st*vec2f(5.0,6.0)+vec2f(0.5))-vec2f(0.5));
    var glass: f32 = smoothstep(0.039,0.126,min(frame.x,frame.y));
    var indoor: f32 = noise2(wall*vec2f(6.4,1.12));
    var copper: vec3f = vec3f(0.017,0.046,0.053)*(0.57+grain);
    var amber: vec3f = vec3f(2.46,1.16,0.354)*(0.059+0.74*sq(seed))*(0.3+0.97*indoor);
    var pane: vec3f = mix(copper,amber,glass);
    if (abs(face) < 0.78 && q.y < 1.57 && k < 6.0) {
        var slat: f32 = smoothstep(0.02,0.07,abs(fract(6.52*face)-0.5));
        var door: vec3f = copper*(0.12+1.29*slat)+vec3f(0.34,0.18,0.068)*exp(-sq(68.0*(q.y-0.193)));
        return mix(door,pane,smoothstep(0.93,0.996,q.y));
    }
    var sash: f32 = (1.0-smoothstep(-0.018,0.0,opening))*smoothstep(0.12,0.31,roof-q.y);
    return mix(masonry*(0.37+0.65*grain)*light,pane,sash)*(0.37+0.63*smoothstep(0.0,0.29,q.y));
}

fn dock(p: vec3f, ray: vec3f, tag: f32, t: f32) -> vec3f {
    var q: vec3f = mooring(p);
    if (tag >= 10.0) { return wharfWalls(q,tag-10.0); }
    if (tag == 8.0) { return vec3f(4.53,1.97,0.399)*(0.71+0.29*noise2(q.xy*13.7)); }
    if (tag == 7.0) { return vec3f(0.027,0.082,0.086)*(0.52+noise2(q.xy*33.6)); }
    if (tag == 6.0) { return wharfStone(p); }
    if (tag > 4.5) {
        var x: vec3f = vec3f(q.x-0.17,q.y,q.z-2.09*round(q.z/2.09));
        var cap: f32 = smoothstep(0.552,0.57,q.y);
        var lip: f32 = exp(-sq(62.0*(q.y-0.491)))+exp(-sq(44.0*(q.y-0.052)));
        var flash: f32 = pow(sat(0.97+6.4*x.x+2.9*x.z),5.0);
        return (vec3f(0.013,0.021,0.034)+vec3f(0.165,0.081,0.027)*flash+vec3f(0.177,0.124,0.095)*lip)*(0.61+noise2(x.xy*32.0))+cap*vec3f(0.27,0.34,0.46);
    }
    if (tag > 2.5) {
        var h: vec2f = vec2f(0.0014,0.0);
        var grad: vec3f = vec3f(iron(q+h.xyy).x-iron(q-h.xyy).x,iron(q+h.yxy).x-iron(q-h.yxy).x,iron(q+h.yyx).x-iron(q-h.yyx).x);
        var pits: f32 = fbm(q.xz*46.7+q.yy*41.0);
        var flake: f32 = noise2(q.xy*126.0+q.zy*108.0);
        var local: vec3f = normalize(grad+vec3f(pits-0.48,flake-0.47,pits-0.39)*0.0017);
        var n: vec3f = vec3f(0.773643*local.x-0.633622*local.z,local.y,0.633622*local.x+0.773643*local.z);
        var rim: f32 = sq(1.0-sat(-dot(n,ray)));
        var r: vec3f = reflect(ray,n);
        var lit: f32 = sat(0.047+dot(n,sun()));
        var ao: f32 = smoothstep(-0.091,0.25,q.y);
        var glint: f32 = exp(-4.6*abs(r.y-0.23))*sat(r.x+0.48);
        if (tag > 3.5) {
            var twist: f32 = coil(q).y;
            var fibre: f32 = 0.73+0.44*cos(twist)+0.096*cos(11.0*twist+2.4*flake);
            var hemp: vec3f = vec3f(0.43,0.239,0.105)*fibre*(0.5+0.73*flake);
            return hemp*(vec3f(0.56,0.59,0.72)*sat(0.61+n.y)+vec3f(2.42,1.34,0.42)*lit)+rim*vec3f(0.23,0.127,0.081);
        }
        var leak: f32 = noise2(q.xz*30.7+q.yy*2.73);
        var rust: f32 = smoothstep(0.48,0.69,0.48*pits+0.43*leak+0.14*flake);
        var base: vec3f = mix(vec3f(0.012,0.018,0.029),vec3f(0.215,0.06,0.021),rust*(0.41+0.6*flake));
        var env: vec3f = vec3f(0.063,0.113,0.21)*sat(0.35+r.y)*ao+vec3f(1.23,0.61,0.24)*glint*ao;
        var col: vec3f = base*(0.27+1.76*lit+0.43*ao)+env*(0.54-0.41*rust)*(0.41+0.74*rim);
        return col+vec3f(2.82,0.96,0.21)*sq(lit)*rim;
    }
    var uv: vec2f = q.xz;
    if (tag > 1.5) { uv.x = p.y; }
    var tile: vec2f = uv*vec2f(2.08,1.37);
    tile.y += floor(tile.x)*0.5;
    var f: vec2f = abs(fract(tile)-vec2f(0.5));
    var gap: f32 = smoothstep(0.468,0.496,max(f.x,f.y));
    var grain: f32 = fbm(uv*37.0);
    var wet: f32 = smoothstep(0.31,0.69,fbm(uv*2.1)+0.16*grain);
    var stone: vec3f = vec3f(0.091,0.056,0.036)*(0.32+0.77*grain+0.54*hashCell(vec2i(floor(tile))));
    var n: vec3f = normalize(vec3f(0.069*(grain-0.46),1.0,0.082*(wet-0.55)));
    var r: vec3f = reflect(ray,n);
    var fade: f32 = smoothstep(0.253,0.53,length(q.xz));
    var contact: f32 = length(vec2f(q.x-hawser(q.z),max(q.z,0.0)));
    if (rigChanged()) { contact = max(contact,max(0.0,-2.86-q.z)); }
    var lamp: f32 = noise2(vec2f(39.0*r.x+11.0*r.z,3.7*p.y));
    var sheen: vec3f = vec3f(0.093,0.153,0.27)+vec3f(2.67,0.96,0.27)*pow(lamp,9.0)*smoothstep(0.27,0.72,noise2(uv*3.1));
    var col: vec3f = stone+sheen*(0.16+1.084*wet)*sq(1.0-abs(ray.y))*step(tag,1.1);
    if (rigChanged() && tag < 1.5) {
        var distanceEye: f32 = length(camera()-p);
        var farTile: f32 = portMotion()*smoothstep(9.0,31.0,distanceEye);
        gap = mix(gap,0.113,farTile);
        col = mix(col,stone+vec3f(0.052,0.071,0.129)*(0.23+0.6*wet),farTile);
        // Reflections in the wet flags below the landward lanterns.
        if (q.z < -3.0 && r.y > 0.01) {
            var glint: vec2f = q.xz+vec2f(dot(r.xz,vec2f(0.773643,0.633622)),dot(r.xz,vec2f(-0.633622,0.773643)))*(2.39/r.y);
            var lampZ: f32 = clamp(round((-glint.y-6.58)/5.23),0.0,5.0);
            var drift: vec2f = glint+vec2f(0.0,6.58+lampZ*5.23);
            var width: f32 = 0.032+0.037/max(0.02,r.y);
            col += vec3f(2.4,0.89,0.143)*wet*exp(-dot(drift,drift)/width);
        }
    }
    return col*(1.0-gap*0.89)*(0.22+0.78*fade)*smoothstep(0.0,0.118,contact);
}

// Foliage is integrated only within the rounded crown intervals.
// A stem fixed to the promenade carries each wind-swept cluster.
fn trees(eye: vec3f, ray: vec3f, depth: f32, t: f32, color: vec3f) -> vec3f {
    var reverseRow: bool = false;
    var lastTree: i32 = 4;
    if (rigChanged()) {
        var o: vec3f = mooring(eye);
        var d: vec3f = vec3f(dot(ray.xz,vec2f(0.773643,0.633622)),ray.y,dot(ray.xz,vec2f(-0.633622,0.773643)));
        var limit: vec2f = quaySpan(o-vec3f(-1.62,2.31,-4.31),vec3f(1.0)/(d+vec3f(1e-9)),vec3f(3.07,2.32,30.1));
        if (max(0.0,limit.x) >= min(depth,limit.y)) { return color; }
        reverseRow = d.z < 0.0;
        lastTree = 8;
    } else if (ray.x > -0.39 || depth < 11.0 || ray.y > 0.34 || ray.y < -0.136) { return color; }
    var col: vec3f = color;
    for (var i: i32 = lastTree; i >= 0; i--) {
        var k: f32 = f32(i)-f32(lastTree-4);
        if (reverseRow) { k = f32(4-i); }
        var foot: vec3f = vec3f(-10.54,0.555,12.49)+vec3f(-0.633622,0.0,0.773643)*(k*2.86);
        if (k < 0.0) {
            foot = vec3f(-2.11,0.555,3.42)-vec3f(0.773643,0.0,0.633622)*2.53+vec3f(-0.633622,0.0,0.773643)*(6.43*k-5.9);
        }
        var rel: vec3f = eye-foot;
        var h: f32 = 2.42+0.52*sin(k*4.41);
        var l: f32 = -dot(rel.xz,ray.xz)/max(dot(ray.xz,ray.xz),0.01);
        var p: vec3f = rel+l*ray;
        if (rigChanged()) {
            var trunkT: f32 = clamp(-dot(rel.xz,ray.xz)/max(1e-10,dot(ray.xz,ray.xz)),0.0,depth);
            if (abs(ray.y) > 0.00001) {
                var top: f32 = (h-rel.y)/ray.y;
                var base: f32 = -rel.y/ray.y;
                trunkT = clamp(trunkT,min(top,base),max(top,base));
            }
            p = rel+trunkT*ray;
            if (trunkT > 0.0 && trunkT < depth && p.y >= -0.001 && p.y <= h+0.001 && length(p.xz) < 0.115-0.023*p.y) { col = vec3f(0.015,0.019,0.021); }
        } else if (l < depth && p.y > 0.0 && p.y < h && length(p.xz) < 0.115-0.023*p.y) { col = vec3f(0.015,0.019,0.021); }
        var center: vec3f = vec3f(0.14,h,0.01);
        var along: f32 = dot(center-rel,ray);
        var mid: vec3f = rel+along*ray-center;
        var chord: f32 = 2.79-dot(mid,mid);
        if (chord < 0.001 || along-sqrt(chord) > depth || (rigChanged() && along+sqrt(chord) <= 0.0)) { continue; }
        for (var j: i32 = 0; j < 7; j++) {
            var v: f32 = 0.88-0.295*f32(j);
            var off: f32 = sqrt(chord)*v;
            if (along+off > depth || (rigChanged() && along+off <= 0.0)) { continue; }
            var q: vec3f = mid+off*ray;
            var leaves: vec2f = q.xy+q.z*vec2f(0.31,-0.49)+vec2f(17.1*k+0.043*sin(t+q.y),0.0);
            var branch: f32 = 0.76*noise2(leaves*2.39)+0.32*noise2(leaves*18.1);
            var density: f32 = 1.18-length(q*vec3f(0.87,1.14,1.0))+1.39*(branch-0.51);
            var tip: f32 = sat(0.14+0.44*(q.x+q.y)+0.23*v);
            var leaf: vec3f = mix(vec3f(0.006,0.017,0.022),vec3f(0.43,0.211,0.038),sq(tip)*branch);
            col = mix(col,leaf,smoothstep(0.041,0.214,density));
        }
    }
    return col;
}

// Place the diffraction lobes at the lamp locations so a crossing
// girder can occlude the entire source before it spreads on the lens.
fn sparks(eye: vec3f, ray: vec3f, depth: f32) -> vec3f {
    var pan: f32 = portMotion();
    if (ray.y < -0.055 && pan<=0.0) { return vec3f(0.0); }
    var lamp: vec3f = vec3f(0.0);
    for (var i: i32 = 4; i < 16; i++) {
        var s: f32 = (f32(i)-8.0)*2.8;
        var delta: vec3f = vec3f(0.851024*s+1.195,6.718,15.94+0.525126*s-1.934)-eye;
        var d: f32 = max(0.00001,length(delta));
        if (d>depth+0.45 || dot(ray,delta)<0.991*d) { continue; }
        // Resolve each lamp in its own tangent plane so the glint is
        // visible end-on and from above the span as well.
        var face: vec3f = delta/d;
        var uLamp: vec3f = cross(vec3f(0.0,1.0,0.0),face);
        if (abs(face.y)>0.998) { uLamp = cross(vec3f(0.0,0.0,1.0),face); }
        uLamp = normalize(uLamp);
        var vLamp: vec3f = cross(face,uLamp);
        var spot: vec2f = vec2f(dot(ray,uLamp),dot(ray,vLamp));
        if (pan<1.0 && ray.z*delta.z>0.00001) {
            spot = mix(ray.xy/ray.z-delta.xy/delta.z,spot,pan);
        }
        var radius: f32 = length(spot);
        if (radius > 0.065 || d > depth+0.45) { continue; }
        var along: f32 = 0.0;
        var axis: vec2f = turn(spot,0.33);
        for (var j: i32 = 0; j < 3; j++) {
            along += exp(-sq(axis.y/0.00102)-abs(axis.x)*63.0);
            axis = vec2f(0.5*axis.x-0.8660254*axis.y,0.8660254*axis.x+0.5*axis.y);
        }
        var core: f32 = exp(-sq(radius/0.0031));
        var light: f32 = (2.86*core+0.81*along+0.47*exp(-79.0*radius))*sat(11.0/d);
        var see: f32 = smoothstep(-0.45,0.08,depth-d)*(1.0-smoothstep(0.043,0.065,radius));
        lamp += vec3f(2.94,1.41,0.344)*light*see*max(pan,step(-0.055,ray.y));
    }
    for (var i: i32 = 0; i < 9; i++) {
        var strength: f32 = pan;
        var lane: f32 = -6.58-5.23*f32(i-3);
        if (i<3) {
            lane = 9.12+5.23*f32(i);
            if (ray.x< -0.39 && ray.y>= -0.055) { strength = 1.0; }
        }
        if (strength<=0.0) { break; }
        var delta: vec3f = vec3f(-2.11,2.945,3.42)+vec3f(-0.633622,0.0,0.773643)*lane-eye;
        var d: f32 = max(0.00001,length(delta));
        var r: f32 = length(ray-delta/d);
        if (r>=0.081 || d>depth+0.47) { continue; }
        var flare: f32 = (0.68*exp(-168.0*r)+0.087*exp(-52.0*r))*(1.0-smoothstep(0.041,0.081,r));
        lamp += vec3f(1.12,0.51,0.126)*flare*sat(11.0/d)*smoothstep(-0.47,-0.17,depth-d)*strength;
    }
    return lamp;
}

fn wash(eye: vec3f, ray: vec3f, depth: f32, t: f32, color: vec3f) -> vec3f {
    if (!rigChanged() && ray.y > -0.035) { return color; }
    var direction: vec2f = vec2f(0.773643,0.633622);
    var v: f32 = dot(ray.xz,direction);
    var start: f32 = (1.25*direction.x-dot(eye.xz,direction))/max(v,0.001);
    if (rigChanged()) {
        if (abs(v) < 0.019) { return color; }
        start = (1.25*direction.x-dot(eye.xz,direction))/v;
        if (min(start,start+0.91/v) > min(depth,12.0) || max(start,start+0.91/v) < 0.0) { return color; }
    } else if (v < 0.019 || start > depth+0.056 || start > 12.0) { return color; }
    var col: vec3f = color;
    for (var i: i32 = 0; i < 6; i++) {
        var k: f32 = f32(i);
        var lane: f32 = 0.91-0.153*k;
        if (v < 0.0) { lane = 0.145+0.153*k; }
        var d: f32 = start+lane/v;
        if (d > depth || (rigChanged() && (d <= 0.0 || d >= 12.0))) { continue; }
        var p: vec3f = eye+d*ray;
        if (p.y > 1.13 || p.y < 0.0 || (rigChanged() && length(p.xz) > 51.5)) { continue; }
        var s: f32 = dot(p.xz,vec2f(-0.633622,0.773643));
        var wavelet: f32 = 3.1*s-3.0*t+0.62*sin(5.21*s+2.0*t);
        var pulse: f32 = sq(0.5+0.5*cos(wavelet-lane*1.22));
        var top: f32 = 0.215+(0.33+0.38*uniforms.wave)*pulse*(1.0-smoothstep(0.19,1.12,lane));
        var w: vec2f = vec2f(s-0.29*lane+0.11*cos(t),p.y+0.23*lane-0.29*pulse)+vec2f(k*7.6);
        var flakes: f32 = noise2(w*63.0);
        var body: f32 = noise2(w*vec2f(12.0,7.1))+0.33*(flakes-0.39);
        var foam: f32 = smoothstep(0.28,0.65,body)*(1.0-smoothstep(top-0.16,top+0.131,p.y+0.088*(0.47-body)));
        var alpha: f32 = (0.072+0.32*pulse)*foam*sat(3.71*p.y);
        var drop: f32 = smoothstep(0.77,0.96,flakes)*exp(-sq((p.y-top)/0.19))*pulse;
        var lace: vec3f = mix(vec3f(0.17,0.33,0.58),vec3f(1.21,1.22,1.23),sat(0.46*body+0.48*flakes));
        col = mix(col,lace,sat(alpha+drop)*smoothstep(0.0,0.146,depth-d)*(1.0-smoothstep(8.4,11.9,d)));
    }
    return col;
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var tide: f32 = portMotion();
    var pier: vec2f = berth(eye,ray,180.0,tide>0.0);
    var frontPier: vec2f = vec2f(180.0,0.0);
    var opacity: f32 = tide;
    // Keep the original water and city behind the added uprights until
    // the camera can see the full uniforms.approach. Resolve both at the same ray.
    if (tide>0.0 && tide<1.0) {
        var original: vec2f = berth(eye,ray,180.0,false);
        if (original.x>pier.x) {
            frontPier = pier;
            pier = original;
        } else if (original.x<pier.x) {
            frontPier = original;
            opacity = 1.0-tide;
        }
    }
    var waterT: f32 = sea(eye,ray,pier.x,tide);
    var hit: vec3f = trace(eye,ray,min(waterT,pier.x));
    var depth: f32 = hit.x;
    var p: vec3f = eye+ray*depth;
    var color: vec3f = vec3f(0.0);
    if (hit.y >= 0.0) {
        color = objectLight(p,ray,hit,t,transmission(p));
    } else if (pier.y > 0.0 && pier.x < waterT) {
        color = dock(p,ray,pier.y,t);
    } else if (waterT < 180.0) {
        var flow: vec2f = vec2f(sin(t*2.0),cos(t*2.0));
        var span: f32 = min(0.32,0.034+depth*0.002);
        var dx: vec2f = vec2f(span,0.0);
        var field: vec3f = tap(p.xz,tide);
        var roll: f32 = field.z;
        var foam: f32 = field.y;
        var chop: f32 = noise2(p.xz*vec2f(5.2,19.5)-flow*1.2+vec2f(3.6*roll));
        var micro: f32 = noise2(p.xz*vec2f(18.0,54.0)+flow*1.8);
        var foamNoise: f32 = fbm(p.xz*vec2f(3.8,7.2)-flow*0.9);
        var gx: f32 = tap(p.xz-dx,tide).x-tap(p.xz+dx,tide).x;
        var gz: f32 = tap(p.xz-dx.yx,tide).x-tap(p.xz+dx.yx,tide).x;
        var normal: vec3f = normalize(vec3f(gx,2.0*span,gz));
        var up: vec3f = normalize(mix(vec3f(0.0,1.0,0.0),normal,mix(0.426,0.206,smoothstep(9.0,27.0,depth)))+vec3f(0.181*(chop-0.5),0.0,0.117*(micro-0.5)));
        var r: vec3f = reflect(ray,up);
        r.y = abs(r.y)+0.014;
        r = normalize(r);
        var rh: vec3f = trace(p+r*0.031,r,65.0);
        var reflected: vec3f = vec3f(0.0);
        if (rh.y > -0.5) { reflected = objectLight(p+r*(rh.x+0.031),r,rh,t,1.0); }
        else { reflected = horizon(p,r,t); }
        if (tide>0.0) {
            var edgeHit: vec2f = berth(p+r*0.031,r,rh.x,true);
            if (edgeHit.y>0.0 && edgeHit.x>0.0 && edgeHit.x<rh.x) {
                reflected = mix(reflected,dock(p+r*(edgeHit.x+0.031),r,edgeHit.y,t),tide);
            }
        }
        var fres: f32 = 0.059+0.79*pow(1.0-sat(dot(-ray,up)),3.6);
        fres *= 1.0-0.37*smoothstep(19.0,63.0,depth);
        var deepSea: vec3f = mix(vec3f(0.006,0.023,0.047),vec3f(0.037,0.139,0.241),sat(0.16+0.46*chop+0.12*roll));
        color = mix(deepSea,reflected,fres*0.84);
        var cell: f32 = sat(0.43*foamNoise+0.34*micro+0.23*chop);
        var crackle: f32 = 1.0-smoothstep(0.017,0.058,abs(foamNoise+0.21*micro-0.58));
        var lace: f32 = smoothstep(0.13,0.92,foam*(0.13+0.89*cell+0.31*crackle));
        lace *= (0.26+0.61*smoothstep(0.34,0.67,cell)+0.24*crackle);
        var bow: f32 = smoothstep(6.0,12.0,p.z)*smoothstep(0.18,1.54,foam);
        lace = mix(lace,1.0,bow*(0.28+0.65*cell));
        var cap: f32 = smoothstep(0.61,0.83,roll*0.46+chop*0.29+foamNoise*0.25)*(0.41+0.54*uniforms.wave);
        var froth: vec3f = mix(vec3f(0.51,0.64,0.83),vec3f(1.12,0.94,0.82),0.26+0.63*exp(-3.5*length(r-sun())));
        color = mix(color,froth,sat(lace*0.92+cap*0.43));
        color += vec3f(5.1,1.74,0.486)*exp(-11.1*length(r-sun()))*sq(chop)*(0.61+0.77*micro);
    } else {
        color = horizon(eye,ray,t);
    }
    if (tide>0.0 && ray.y<0.0 && depth>12.0) {
        var rangeMax: f32 = depth;
        if (depth>=180.0) { rangeMax = 10000.0; }
        var landfall: vec4f = waterfront(eye,ray,t,color,rangeMax,tide);
        landfall = wharfBlocks(eye,ray,landfall);
        if (landfall.w<rangeMax) {
            var plane: f32 = (eye.y-0.43)/max(0.00001,-ray.y);
            var visibility: f32 = tide;
            if (depth>=180.0) { visibility *= 1.0-smoothstep(185.0,350.0,plane); }
            color = mix(color,landfall.rgb,visibility);
            depth = mix(depth,min(landfall.w,180.0),visibility);
        }
    }
    if (frontPier.y>0.0 && frontPier.x<depth) {
        var nearColor: vec3f = dock(eye+ray*frontPier.x,ray,frontPier.y,t);
        color = mix(color,nearColor,opacity);
        depth = mix(depth,frontPier.x,opacity);
    }
    color = trees(eye,ray,depth,t,color);
    color = wash(eye,ray,depth,t,color)+sparks(eye,ray,depth);
    return vec4f(mist(eye,ray,color,depth,t,hashCell(vec2i(floor(uv*uniforms.resolution)))),depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
