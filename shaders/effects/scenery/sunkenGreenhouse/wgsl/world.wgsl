// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    foliage: f32,
    daylight: f32,
    steam: f32,
    ripple: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var gardenTex: texture_2d<f32>;
@group(0) @binding(2) var frondsTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;
@group(0) @binding(4) var arcadeTex: texture_2d<f32>;
@group(0) @binding(5) var lightTex: texture_2d<f32>;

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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn season() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(a: f32) -> f32 { return exp(-a*a); }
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

fn palmView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var w: f32 = season();
    return vec3f(-1.417+0.846*(uniforms.travel-0.5)+0.137*sin(w*2.0),0.119+uniforms.altitude*0.199,-0.411+1.071*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),0.38);
    // Keep the drifting lens between the stone rails and below the vault.
    var run: f32 = max(0.0,abs(eye.z)-1.26);
    var travelLimit: f32 = mix(7.46,14.06,step(0.0,eye.z));
    eye.z = sign(eye.z)*(min(abs(eye.z),1.26)+run/(1.0+run/travelLimit));
    var reach: f32 = max(0.0,abs(eye.x)-2.0);
    eye.x = sign(eye.x)*(min(abs(eye.x),2.0)+reach/(1.0+reach/0.58));
    var headroom: f32 = 3.551+sqrt(3.07*3.07-eye.x*eye.x)-1.12;
    var rise: f32 = max(0.0,eye.y-1.12);
    eye.y = max(0.077,min(1.12,eye.y)+rise/(1.0+rise/headroom));
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var mobile: f32 = 1.0-smoothstep(0.68,1.49,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.29);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y,0.987-0.081*mobile),-0.212-0.047*(uniforms.altitude-0.5)-0.091*mobile);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.233-0.151*mobile-0.171*(uniforms.travel-0.5));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,max(0.013,xz.y)));
    if (!rigChanged()) { return localRay; }
    localRay = normalize(vec3f(xz.x,yz.x,xz.y));
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn sunDir() -> vec3f { return normalize(vec3f(-0.047+0.143*(uniforms.daylight-0.5),0.547,1.0)); }
fn bark(q: vec2f) -> vec4f {
    var pos: vec2f = fract(q/3.0)*512.0-vec2f(0.5);
    var i: vec2i = (vec2i(floor(pos))+vec2i(512))%vec2i(512);
    var j: vec2i = (i+vec2i(1))%vec2i(512);
    var a: vec4f = mix(textureLoad(gardenTex,i,0),textureLoad(gardenTex,vec2i(j.x,i.y),0),fract(pos.x));
    var b: vec4f = mix(textureLoad(gardenTex,vec2i(i.x,j.y),0),textureLoad(gardenTex,j,0),fract(pos.x));
    return mix(a,b,fract(pos.y));
}
fn grid(x: f32, w: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(max(0.0,w-aa),w+aa,abs(fract(x+0.5)-0.5));
}

fn sunAt(q: vec2f) -> vec2f {
    var pos: vec2f = clamp((q+vec2f(6.0,14.0))*vec2f(32.0,22.0)-vec2f(0.5),vec2f(0.0,-308.0*palmView()),vec2f(382.999,900.999));
    var i: vec2i = vec2i(floor(pos))+vec2i(0,308);
    var a: vec2f = mix(textureLoad(lightTex,i,0).xy,textureLoad(lightTex,i+vec2i(1,0),0).xy,fract(pos.x));
    var b: vec2f = mix(textureLoad(lightTex,i+vec2i(0,1),0).xy,textureLoad(lightTex,i+vec2i(1),0).xy,fract(pos.x));
    return mix(a,b,fract(pos.y));
}
fn shadow(p: vec3f) -> f32 {
    var dir: vec3f = sunDir();
    return sunAt(p.xz-dir.xz*(p.y/dir.y)).x;
}
fn palmBoughs(hit: vec4f, eye: vec3f, ray: vec3f, motion: f32) -> vec4f {
    var q: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.000001,abs(ray.z))));
    var cell: vec2i = clamp(vec2i(floor((q+vec2f(1.0))*vec2f(24.0,18.0))),vec2i(0),vec2i(47,35));
    if (eye.y<0.0) { cell.y += 36; }
    var nearest: f32 = hit.a;
    var normal: vec3f = vec3f(0.0);
    var tangent: vec3f = vec3f(0.0);
    var leaves: f32 = 0.0;
    var weight: f32 = 1.0;
    for (var unit: i32 = 0; unit<6; unit++) {
        var i: i32 = unit+12;
        if (unit>=4) {
            if (motion<=0.0) { break; }
            i = unit+18;
        }
        var words: vec4f = textureLoad(binsTex,cell+vec2i(48*i,0),0);
        if (dot(vec4f(1.0),words)<0.5) { continue; }
        for (var lane: i32 = 0; lane < 4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j < 20; j++) {
                if (bits==0u) { break; }
                var k: i32 = 20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var a: vec4f = textureLoad(frondsTex,vec2i(k,2*i),0);
                var b: vec4f = textureLoad(frondsTex,vec2i(k,2*i+1),0);
                var axis: vec3f = b.xyz-a.xyz;
                var v: vec3f = a.xyz-eye;
                var proj: vec3f = axis-ray*dot(ray,axis);
                var u: f32 = sat(-dot(proj,v)/max(0.000001,dot(proj,proj)));
                var c: vec3f = v+u*axis;
                var d: f32 = dot(ray,c);
                var r: f32 = mix(a.w,b.w,u);
                var delta: vec3f = ray*d-c;
                var h: f32 = r*r-dot(delta,delta);
                var t: f32 = 0.0;
                if (motion<=0.0) {
                    if (h<=0.0 || d<0.0 || d-r>=nearest) { continue; }
                    t = d-sqrt(h);
                } else {
                    // Sweep the varying radius along the branch. Work about
                    // the projected root to retain precision at long range.
                    var maxR: f32 = max(a.w,b.w);
                    if (dot(delta,delta)>maxR*maxR+0.000001) { continue; }
                    var dr: f32 = b.w-a.w;
                    var den: f32 = dot(axis,axis)-dr*dr;
                    var origin: f32 = dot(ray,v);
                    var off: vec3f = ray*origin-v;
                    var rate: f32 = dot(ray,axis);
                    var lift: f32 = dot(axis,off)+a.w*dr;
                    var best: f32 = nearest;
                    var part: f32 = 0.0;
                    for (var piece: i32 = 0; piece<3; piece++) {
                        var uu: f32 = min(1.0,f32(piece));
                        var anchor: vec3f = off-uu*axis;
                        var A: f32 = 1.0;
                        var B: f32 = dot(ray,anchor);
                        var C: f32 = dot(anchor,anchor)-sq(a.w+dr*uu);
                        if (piece==2) {
                            if (den<=0.000001) { continue; }
                            A = 1.0-rate*rate/den;
                            B = dot(ray,off)-rate*lift/den;
                            C = dot(off,off)-a.w*a.w-lift*lift/den;
                        }
                        var disc: f32 = B*B-A*C;
                        if (disc<0.0) { continue; }
                        var first: f32 = -B-(2.0*step(0.0,B)-1.0)*sqrt(disc);
                        if (abs(first)<0.0000001) { continue; }
                        for (var face: i32 = 0; face<2; face++) {
                            var local: f32 = C/first;
                            if (face==1) {
                                if (abs(A)<0.000001) { continue; }
                                local = first/A;
                            }
                            var along: f32 = rate*local+lift;
                            if (piece==0 && along>0.0) { continue; }
                            if (piece==1 && along<den) { continue; }
                            if (piece==2) {
                                uu = along/den;
                                if (uu<0.0 || uu>1.0) { continue; }
                            }
                            var probe: f32 = origin+local;
                            if (probe<=0.00001 || probe>=best || eye.y+probe*ray.y<0.0) { continue; }
                            best = probe;
                            part = uu;
                        }
                    }
                    if (best>=nearest) { continue; }
                    t = best;
                    if (i<16 && h>0.0 && d>sqrt(h)) { t = mix(d-sqrt(h),best,motion); }
                    c = v+mix(u,part,motion)*axis;
                }
                if (t<=0.0 || t>=nearest || eye.y+t*ray.y<0.0) { continue; }
                if (i==14 || i==15 || i==23) {
                    var pt: vec3f = eye+t*ray;
                    if (h<r*r*0.961 && bark(pt.xy*4.27+pt.zx).z< -0.079) { continue; }
                }
                nearest = t;
                normal = normalize(ray*t-c);
                tangent = normalize(axis);
                leaves = step(13.5,f32(i));
                if (i==22) { leaves = 0.0; }
                weight = 1.0;
                if (i>=22) { weight = motion; }
            }
        }
    }
    if (nearest==hit.a) { return hit; }
    var p: vec3f = eye+nearest*ray;
    var st: vec2f = vec2f(dot(cross(tangent,vec3f(0.12,0.51,0.711)),p),dot(tangent,p));
    var m: vec4f = bark(st*vec2f(7.31,0.871));
    var s: vec4f = bark(p.xy+p.zx*vec2f(1.071,0.51));
    var moss: f32 = max(leaves,smoothstep(-0.051,0.171,s.z+0.121*normal.y));
    var rim: f32 = pow(sat(1.0+dot(ray,normal)),2.91);
    var l: f32 = shadow(p);
    var c: vec3f = mix(vec3f(0.153,0.079,0.033),vec3f(0.151,0.241,0.011),moss);
    c *= 0.179+2.67*m.x*m.y+0.173*s.w;
    c *= 0.317+(2.47*sat(dot(normal,sunDir())+0.491*leaves)+0.51*rim)*l;
    c += vec3f(0.31,0.211,0.071)*rim*l;
    var lichen: vec4f = bark(st*vec2f(3.091,1.23)+vec2f(s.x,s.w)*0.151);
    var groove: f32 = sin(271.0*st.x+3.71*m.z+1.613*lichen.z);
    var green: f32 = smoothstep(-0.281,0.349,normal.y+1.31*lichen.z+0.517*m.z+0.281*s.z);
    var crest: f32 = sat(dot(normal,vec3f(-0.741,0.269,0.47))+0.49);
    c *= 0.879+0.411*lichen.y+0.211*groove;
    c += vec3f(0.369,0.353,0.039)*green*(0.113+0.919*crest)*sq(lichen.x+0.319*lichen.w);
    c += vec3f(0.37,0.543,0.013)*leaves*sat(0.71+1.79*lichen.z)*(0.53+0.47*l);
    c += vec3f(0.771,0.537,0.133)*rim*(0.233+0.77*l)*crest*lichen.y;
    var result: vec4f = vec4f(c*(0.51+0.49*smoothstep(0.0,0.061,p.y)),nearest);
    if (weight<1.0) { return mix(hit,result,weight); }
    return result;
}

// Intersect each bent leaf surface with the ray, then cut individual pinnae and veins.
// Ease from the authored branch silhouette into the solid
// taper at the first fraction of a turn, including tangent rays.
fn ancient(hit: vec4f, eye: vec3f, ray: vec3f) -> vec4f {
    var motion: f32 = palmView();
    var result: vec4f = hit;
    for (var k: i32 = 0; k<2; k++) {
        if (k==0 && motion>=0.019) { continue; }
        if (k==1 && motion<=0.0) { break; }
        var coverage: f32 = motion;
        if (k==0) { coverage = 0.0; }
        var wood: vec4f = palmBoughs(hit,eye,ray,coverage);
        if (k==0 || motion>=0.019) { result = wood; }
        else { result = mix(result,wood,smoothstep(0.0,0.019,motion)); }
    }
    return result;
}

fn fern(hit: vec4f, eye: vec3f, ray: vec3f) -> vec4f {
    var q: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.000001,abs(ray.z))));
    var cell: vec2i = clamp(vec2i(floor((q+vec2f(1.0))*vec2f(24.0,18.0))),vec2i(0),vec2i(47,35));
    if (eye.y<0.0) { cell.y += 36; }
    var nearest: f32 = hit.a;
    var normal: vec3f = vec3f(0.0);
    var albedo: vec3f = vec3f(0.0);
    var sprout: f32 = 0.0;
    var motion: f32 = palmView();
    var weight: f32 = 1.0;
    for (var unit: i32 = 0; unit<18; unit++) {
        var i: i32 = unit;
        if (unit>=12) {
            if (motion<=0.0) { break; }
            i += 4;
        }
        if (i<9 && f32(i)*1.836-1.33-eye.z>max(0.0,nearest*ray.z)) { continue; }
        if (i>9 && i<12 && 6.09-eye.z>max(0.0,nearest*ray.z)) { continue; }
        var words: vec4f = textureLoad(binsTex,cell+vec2i(48*i,0),0);
        if (dot(vec4f(1.0),words)<0.5) { continue; }
        for (var lane: i32 = 0; lane < 4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j < 20; j++) {
                if (bits == 0u) { break; }
                var k: i32 = 20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var a: vec4f = textureLoad(frondsTex,vec2i(k,2*i),0);
                if (a.z-eye.z-a.w*1.2>max(0.0,nearest*ray.z)) { continue; }
                if (motion>0.0 && a.z-eye.z+a.w*1.2<min(0.0,nearest*ray.z)) { continue; }
                var b: vec4f = textureLoad(frondsTex,vec2i(k,2*i+1),0);
                var origin: vec3f = eye-a.xyz;
                var perp: vec2f = vec2f(-b.y,b.x);
                var slope: f32 = dot(ray.xz,b.xy);
                var root: f32 = dot(origin.xz,b.xy);
                var roll: f32 = 0.411*b.y;
                var m: f32 = b.w/a.w;
                var A: f32 = m*slope*slope;
                var B: f32 = ray.y-b.z*slope+2.0*m*slope*root-roll*dot(ray.xz,perp);
                var C: f32 = origin.y-b.z*root+m*root*root-roll*dot(origin.xz,perp);
                var disc: f32 = B*B-4.0*A*C;
                if (disc<0.0) { continue; }
                var D: f32 = -0.5*(B+(2.0*step(0.0,B)-1.0)*sqrt(disc));
                var roots: vec2f = vec2f(D/max(A,0.0000001),C/(D+0.0000001));
                for (var idx: i32 = 0; idx<2; idx++) {
                    var t: f32 = roots.x;
                    if (idx==1) { t = roots.y; }
                    if (t<=0.011 || t>=nearest || eye.y+t*ray.y<0.0) { continue; }
                    var u: f32 = (root+slope*t)/a.w;
                    if (u<=0.0 || u>=1.0) { continue; }
                    var v: f32 = dot(origin.xz+t*ray.xz,perp)/a.w;
                    var width: f32 = 0.143*sqrt(max(0.0,4.0*u*(1.0-u)))*(1.0-0.47*u);
                    var r: f32 = abs(v)/max(width,0.00001);
                    if (r>1.0) { continue; }
                    var phase: f32 = u*27.0-abs(v)*(11.0+3.9*u)+0.13*(2.0*step(0.0,v)-1.0);
                    var tooth: f32 = abs(fract(phase+0.5)-0.5);
                    var midrib: f32 = 1.0-smoothstep(0.001,0.007,abs(v)+0.0037*u);
                    if (tooth>0.47-0.29*r && midrib<0.1) { continue; }
                    nearest = t;
                    sprout = u;
                    weight = 1.0;
                    if (i>=16) { weight = motion; }
                    var tilt: vec2f = (2.0*b.w*u-b.z)*b.xy-roll*perp;
                    tilt += perp*(0.39*(2.0*step(0.0,v)-1.0)+0.41*cos(6.283185*phase));
                    normal = normalize(vec3f(tilt.x,1.0,tilt.y));
                    albedo = mix(vec3f(0.023,0.053,0.003),vec3f(0.37,0.481,0.017),0.211+0.71*u);
                    albedo *= 0.53+0.47*r+0.19*b.x+0.81*bell(17.0*tooth)+0.719*midrib;
                }
            }
        }
    }
    if (nearest==hit.w) { return hit; }
    var p: vec3f = eye+nearest*ray;
    var l: f32 = shadow(p);
    var sun: vec3f = sunDir();
    var key: f32 = abs(dot(normal,sun));
    var emerald: vec3f = mix(vec3f(0.041,0.109,0.011),vec3f(0.287,0.389,0.017),sat(0.25+0.75*sprout));
    var c: vec3f = mix(albedo,emerald,0.39)*(vec3f(0.211,0.237,0.119)+vec3f(3.09,2.71,1.051)*key*l);
    var back: f32 = pow(sat(dot(ray,sun)),2.2)*(0.45+0.55*sprout);
    c += vec3f(0.491,0.651,0.069)*back*(0.091+0.479*l);
    c += vec3f(1.171,1.071,0.371)*l*pow(sat(dot(reflect(ray,normal),sun)),27.0);
    var result: vec4f = vec4f(c*(0.51+0.49*smoothstep(0.0,0.061,p.y)),nearest);
    if (weight<1.0) { return mix(hit,result,weight); }
    return result;
}

fn lightPath(eye: vec3f, ray: vec3f, hit: vec4f) -> vec3f {
    var sun: vec3f = sunDir();
    var beam: f32 = sat(dot(ray,sun));
    var start: f32 = 0.0;
    if (eye.y<0.0) { start = min(hit.w,-eye.y/max(ray.y,0.00001)); }
    var len: f32 = max(0.0,min(hit.w,25.3)-start);
    var l: f32 = 0.0;
    var slope: vec2f = sun.xz/sun.y;
    var v: vec2f = ray.xz-slope*ray.y;
    var base: vec2f = eye.xz-slope*eye.y+v*start;
    for (var j: i32 = 0; j<18; j++) {
        var u: f32 = len*(f32(j)+0.5)/18.0;
        l += sunAt(base+v*u).y;
    }
    var mist: f32 = 1.0-exp(-len*(0.019+0.037*uniforms.steam));
    var haze: vec3f = vec3f(1.01,0.919,0.417)*(0.233+0.913*pow(beam,9.0+9.0*uniforms.focus));
    var glow: f32 = 0.293*pow(beam,161.0+471.0*uniforms.focus)+1.79*pow(beam,4791.0);
    var delta: vec2f = ray.xy-sun.xy;
    var star: f32 = pow(max(0.0,cos(4.0*atan2(delta.y,delta.x+0.00001))),23.0);
    var edge: f32 = glow+9.11*star*pow(beam,413.0);
    var halo: vec3f = vec3f(2.77,2.01,0.811)*edge*mist;
    return mix(hit.rgb,haze*(0.061+1.273*l/18.0),mist*0.981)+halo;
}

fn lilyBase(k: i32) -> vec3f {
    var p: vec3f = vec3f(-2.439,0.027,0.881);
    if (k==1) { p = vec3f(-2.091,0.011,3.171); }
    if (k==2) { p = vec3f(1.31,0.011,10.71); }
    if (k==3) { p = vec3f(-1.61,0.011,6.19); }
    if (k==4) { p = vec3f(-2.711,0.021,6.19); }

    if (k==5) { p = vec3f(-2.493,0.024,-1.418); }
    if (k==6) { p = vec3f(1.971,0.017,-2.493); }
    if (k==7) { p = vec3f(-1.401,0.021,-4.211); }
    if (k==8) { p = vec3f(2.491,0.013,-6.401); }
    if (k==9) { p = vec3f(-2.501,0.016,-8.107); }
    if (k==10) { p = vec3f(-1.419,0.023,-9.201); }
    if (k==11) { p = vec3f(1.367,0.019,-10.339); }
    if (k==12) { p = vec3f(0.291,0.016,-11.463); }
    return p;
}
fn lilyCenter(k: i32) -> vec3f {
    var p: vec3f = lilyBase(k);
    return p+vec3f(0.011*cos(season()+p.z),0.007*sin(season()*3.0+p.x),0.021*cos(season()*2.0+p.z));
}
fn petals(hit: vec4f, eye: vec3f, ray: vec3f) -> vec4f {
    var depth: f32 = hit.w;
    var color: vec3f = hit.rgb;
    var amount: i32 = 5;
    var m: f32 = palmView();
    if (m>0.0) {
        amount=13;
        if (eye.y>0.161 && ray.y>=0.0) { return hit; }
    }
    for (var i: i32 = 0; i<amount; i++) {
        var center: vec3f = lilyCenter(i);
        var o: vec3f = eye-center;
        var t: f32 = -dot(o,ray);
        var mid: vec3f = o+t*ray;
        if ((t<0.0 && (m<=0.0 || t< -0.137)) || t-0.137>depth || dot(mid,mid)>0.019) { continue; }
        var h: vec3f = (o+t*ray-vec3f(0.0,0.019,0.0))/vec3f(0.024,0.019,0.024);
        var d: vec3f = ray/vec3f(0.024,0.019,0.024);
        var id: f32 = f32(i);
        var k: f32 = -dot(h,d)/dot(d,d);
        var core: vec3f = h+k*d;
        var disc: f32 = 1.0-dot(core,core);
        if (disc>0.0) {
            var radius: f32 = sqrt(disc/dot(d,d));
            var nearT: f32 = t+k-radius;
            if (m>0.0 && nearT<0.0001) { nearT=t+k+radius; }
            if ((m<=0.0 && t+k<depth) || (m>0.0 && nearT>=0.0001 && nearT<depth)) {
                depth=nearT;
                color = vec3f(0.719,0.371,0.051)*(0.91+0.49*hashCell(vec2i(floor(core.xy*31.0))));
            }
        }
        for (var j: i32 = 0; j<17; j++) {
            var az: f32 = 2.399963*f32(j)+id+0.091*sin(season()+id);
            var a: f32 = 0.271+0.057*f32(j)+0.113*sin(1.37*f32(j)+id+season()*2.0);
            var axis: vec3f = vec3f(cos(az)*cos(a),sin(a),sin(az)*cos(a));
            var side: vec3f = vec3f(-sin(az),0.0,cos(az));
            var n: vec3f = cross(side,axis);
            var r: f32 = dot(n,ray);
            if (abs(r)<0.00001) { continue; }
            var dist: f32 = (0.003-dot(o,n))/r;
            if (dist>=depth || dist<=0.01) { continue; }
            var p: vec3f = o+dist*ray;
            var u: f32 = dot(p,axis)/0.113;
            var v: f32 = dot(p,side)/0.029;
            var b: f32 = v*v+sq(2.0*u-1.0);
            if (b>1.0 || u<0.091) { continue; }
            depth = dist;
            var normal: vec3f = normalize(n+side*v*0.69-axis*(u-0.71));
            var l: f32 = abs(dot(normal,sunDir()));
            var c: vec3f = mix(vec3f(0.791,0.311,0.061),vec3f(1.39,1.31,1.093),smoothstep(0.13,0.59,u));
            color = c*(0.121+0.171*l+u*(0.411+0.671*l)+0.071*sin(41.1*v));
        }
    }
    return vec4f(color,depth);
}
fn padTint(p: vec3f, ray: vec3f, uv: vec2f, radius: vec2f, phi: f32, theta: f32, r: f32, edge: f32) -> vec3f {
    var vein: f32 = grid(theta*2.546479+0.163*r,0.017,0.041);
    var fine: f32 = grid(theta*7.639437+1.21*r,0.037,0.073);
    var tissue: vec4f = bark(0.63*uv+vec2f(phi));
    var rim: f32 = smoothstep(edge-0.063,edge,r);
    var n: vec3f = normalize(vec3f(-0.034*uv.x/radius.x,1.0,-0.034*uv.y/radius.y));
    var vNormal: vec3f = n+vec3f(uv.y,0.0,-uv.x)*(0.047*sin(16.0*theta)+0.149*vein);
    var normal: vec3f = normalize(vNormal+vec3f(tissue.z,0.0,tissue.x-0.51)*0.211);
    var sun: vec3f = sunDir();
    var l: f32 = shadow(p);
    var gleam: f32 = pow(sat(dot(reflect(ray,normal),sun)),37.0);
    var sky: f32 = pow(sat(1.0+dot(normal,ray)),3.51);
    var cells: vec2f = uv*11.0;
    var at: vec2f = floor(cells);
    var drop: f32 = hashCell(vec2i(at+vec2f(phi)));
    var delta: vec2f = fract(cells)-vec2f(0.5)+0.37*(vec2f(fract(drop*23.0),fract(drop*13.0))-vec2f(0.5));
    var bead: f32 = step(0.63,drop)*(1.0-smoothstep(0.091,0.171,length(delta)));
    var green: vec3f = mix(vec3f(0.033,0.071,0.009),vec3f(0.379,0.553,0.017),sat(tissue.z+0.347+0.457*vein));
    var leaf: vec3f = green*(0.49+1.331*l)*(0.67+0.59*tissue.x+0.171*fine)*(0.47+0.51*r);
    leaf += vec3f(0.271,0.297,0.067)*rim*(0.239+l);
    leaf += vec3f(0.811,0.891,0.371)*(0.37*gleam+0.037*sky+bead*bell(19.0*length(delta+vec2f(0.063,0.047))))*(0.63+0.39*l);
    return leaf;
}
// A cupped floating leaf with a radial slit. The rim is raised in
// world units, so it can hide the next pad at grazing incidence.
fn nymphaea(eye: vec3f, ray: vec3f, center: vec3f, radius: vec2f, phi: f32, under: vec4f) -> vec4f {
    var v: vec2f = (eye.xz-center.xz)/radius;
    var w: vec2f = ray.xz/radius;
    var a: f32 = 0.017*dot(w,w);
    var b: f32 = 0.017*dot(v,w)-0.5*ray.y;
    var c: f32 = 0.017*dot(v,v)+center.y-eye.y;
    var disc: f32 = b*b-a*c;
    if (disc<=0.0) { return under; }
    var t: f32 = -c/(sqrt(disc)+b+0.0000001);
    if (t<=0.0 || t>under.a) { return under; }
    var uv: vec2f = v+t*w;
    var r: f32 = length(uv);
    if (r>1.017) { return under; }
    var theta: f32 = atan2(uv.y,uv.x+0.00001)+phi;
    var edge: f32 = 0.981+0.019*sin(11.0*theta)+0.013*cos(19.0*theta);
    if (r>edge || abs(sin(theta*0.5))<0.083*r) { return under; }
    var leaf: vec3f = padTint(eye+ray*t,ray,uv,radius,phi,theta,r,edge);
    return vec4f(leaf,t);
}

fn closePads(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    if (palmView()>=1.0 || ray.y>=0.0 || eye.z>=2.31) { return hit; }
    var t: f32 = season();
    var v: vec2f = vec2f(0.023*sin(t),0.013*cos(2.0*t));
    var a: vec3f = lilyCenter(0);
    var h: vec4f = nymphaea(eye,ray,vec3f(a.x,0.005,a.z),vec2f(0.29,0.219),1.59,hit);
    h = nymphaea(eye,ray,vec3f(-1.911+v.x,0.003,0.673+v.y),vec2f(0.279,0.327),2.17,h);
    h = nymphaea(eye,ray,vec3f(-1.531-v.x,0.007,1.131-v.y),vec2f(0.263,0.223),3.71,h);
    h = nymphaea(eye,ray,vec3f(-1.949+v.x,0.003,1.467-v.y),vec2f(0.209,0.237),0.91,h);
    h = nymphaea(eye,ray,vec3f(-1.471+v.x,0.003,0.479+v.y),vec2f(0.199,0.151),4.47,h);
    h = nymphaea(eye,ray,vec3f(-2.43-v.x,0.007,0.353-v.y),vec2f(0.181,0.231),3.11,h);
    return h;
}
fn surfaceLeaf(water: vec3f, q: vec2f, ray: vec3f) -> vec3f {
    for (var k: i32 = 1; k < 5; k++) {
        var d: vec2f = (q-lilyCenter(k).xz)/vec2f(0.249,0.231);
        var r: f32 = length(d);
        if (r<1.0) {
            var a: f32 = atan2(d.y,d.x);
            var veins: f32 = grid(a*2.546479,0.041,0.029);
            var wet: f32 = bark(q*3.71).y;
            return vec3f(0.061,0.11,0.007)*(wet+veins*0.31+0.49)*r+water*wet*0.11+vec3f(0.23,0.31,0.041)*smoothstep(0.93,1.0,r);
        }
    }
    var st: vec2f = q*1.791;
    var tile: vec2f = floor(st);
    if (tile.y<3.0 && tile.x< -2.0) { return water; }
    var a: f32 = hashCell(vec2i(tile));
    var b: f32 = hashCell(vec2i(tile+vec2f(3.0,29.0)));
    if (abs(tile.x+0.5)/1.791<1.37+0.49*b && a<0.939) { return water; }
    var size: f32 = 0.329+0.089*a;
    var t: f32 = season();
    var uv: vec2f = (fract(st)-vec2f(0.5)+0.071*vec2f(sin(t+17.0*a),cos(t+31.0*b)))/size;
    var r: f32 = length(uv);
    var phi: f32 = atan2(uv.y,uv.x)+b*6.283185;
    var edge: f32 = 0.959+0.019*sin(11.0*phi)+0.019*cos(19.0*phi);
    if (r>edge || abs(sin(0.5*phi))<0.089*r) { return water; }
    var vein: f32 = grid(phi*2.864789,0.023,0.017);
    var info: vec4f = bark(q*3.91);
    var bead: f32 = smoothstep(0.651,0.731,info.y+0.091*info.w);
    var c: vec3f = mix(vec3f(0.037,0.059,0.011),vec3f(0.191,0.271,0.017),0.51*a+0.71*info.x);
    var l: f32 = 0.431+1.19*shadow(vec3f(q.x,0.0,q.y));
    c *= (l+vein*0.241)*(0.47+1.11*info.y);
    c += mix(vec3f(0.129,0.19,0.051),water,0.761)*(0.131+0.37*bead);
    c += vec3f(1.21,0.971,0.731)*sq(info.w)*bead*l;
    var cup: vec3f = normalize(vec3f(-uv.x*r,2.61,-uv.y*r));
    var dew: f32 = pow(sat(dot(reflect(ray,cup),sunDir())),63.0);
    return c+vec3f(0.317,0.417,0.081)*smoothstep(0.863,1.0,r/edge)+vec3f(0.173,0.231,0.067)*dew*l;
}

fn pondLeaf(water: vec3f, q: vec2f, ray: vec3f) -> vec3f {
    var m: f32 = palmView();
    if (m>=1.0) { return water; }
    var paint: vec3f = surfaceLeaf(water,q,ray);
    if (m<=0.0) { return paint; }
    return mix(paint,water,m);
}

fn rootedPatch(site: vec2f) -> bool {
    for (var i: i32 = 0; i<13; i++) {
        var delta: vec2f = lilyBase(i).xz-site;
        if (dot(delta,delta)<0.2916) { return true; }
    }
    return false;
}

// Recenter the ray on the leaf before solving. The near root may
// fall outside the rim or in the slit and expose the opposite lip.
fn waterCup(eye: vec3f, ray: vec3f, center: vec3f, radius: vec2f, phi: f32, under: vec4f) -> vec4f {
    var mid: f32 = dot(center-eye,ray);
    if (mid< -0.34 || mid>under.a+0.34) { return under; }
    var offset: vec3f = eye+mid*ray-center;
    if (dot(offset,offset)>0.117) { return under; }
    var v: vec2f = offset.xz/radius;
    var w: vec2f = ray.xz/radius;
    var a: f32 = 0.017*dot(w,w);
    var b: f32 = 0.017*dot(v,w)-0.5*ray.y;
    var c: f32 = 0.017*dot(v,v)-offset.y;
    var disc: f32 = b*b-a*c;
    if (disc<=0.0) { return under; }
    var q: f32 = -b-sqrt(disc);
    if (b<0.0) { q=-b+sqrt(disc); }
    var t0: f32 = c/q;
    var t1: f32 = q/max(0.00000001,a);
    for (var j: i32 = 0; j<2; j++) {
        var u: f32 = min(t0,t1);
        if (j==1) { u=max(t0,t1); }
        var t: f32 = mid+u;
        if (t<=0.0001 || t>=under.a) { continue; }
        var uv: vec2f = v+u*w;
        var r: f32 = length(uv);
        if (r>1.017) { continue; }
        var theta: f32 = atan2(uv.y,uv.x+0.00001)+phi;
        var edge: f32 = 0.981+0.019*sin(11.0*theta)+0.013*cos(19.0*theta);
        if (r>edge || abs(sin(theta*0.5))<0.083*r) { continue; }
        var shade: vec3f = padTint(eye+ray*t,ray,uv,radius,phi,theta,r,edge);
        if (eye.y<0.0) { shade*=vec3f(0.61,0.49,0.31); }
        return vec4f(shade,t);
    }
    return under;
}

fn padField(eye: vec3f, ray: vec3f, under: vec4f) -> vec4f {
    if (abs(ray.y)<0.000001) { return under; }
    var base: f32 = -eye.y/ray.y;
    var cap: f32 = (0.035-eye.y)/ray.y;
    var lo: f32 = max(0.0,min(base,cap));
    var hi: f32 = min(under.a,max(base,cap));
    if (hi<=lo) { return under; }
    var start: vec2f = eye.xz+lo*ray.xz;
    var endPoint: vec2f = eye.xz+hi*ray.xz;
    var z0: f32 = min(start.y,endPoint.y);
    var z1: f32 = max(start.y,endPoint.y);
    var h: vec4f = under;
    var t: f32 = season();
    if (z0<1.74 && z1>0.087 && min(start.x,endPoint.x)< -1.17) {
        var drift: vec2f = vec2f(0.023*sin(t),0.013*cos(2.0*t));
        h = waterCup(eye,ray,vec3f(-1.911+drift.x,0.003,0.673+drift.y),vec2f(0.279,0.327),2.17,h);
        h = waterCup(eye,ray,vec3f(-1.531-drift.x,0.007,1.131-drift.y),vec2f(0.263,0.223),3.71,h);
        h = waterCup(eye,ray,vec3f(-1.949+drift.x,0.003,1.467-drift.y),vec2f(0.209,0.237),0.91,h);
        h = waterCup(eye,ray,vec3f(-1.471+drift.x,0.003,0.479+drift.y),vec2f(0.199,0.151),4.47,h);
        h = waterCup(eye,ray,vec3f(-2.43-drift.x,0.007,0.353-drift.y),vec2f(0.181,0.231),3.11,h);
    }
    for (var i: i32 = 0; i<13; i++) {
        var bud: vec3f = lilyCenter(i);
        if (bud.z<z0-0.25 || bud.z>z1+0.25) { continue; }
        var radius: vec2f = vec2f(0.249,0.231);
        var slit: f32 = 1.59+f32(i)*2.399963;
        if (i==0) { radius=vec2f(0.29,0.219); }
        h=waterCup(eye,ray,vec3f(bud.x,0.003+0.002*(1.0-step(0.5,f32(i))),bud.z),radius,slit,h);
        // Short stalk between the cup and the bobbing bloom.
        var rel: vec2f = bud.xz-eye.xz;
        var denom: f32 = max(0.0000001,dot(ray.xz,ray.xz));
        var mid: f32 = dot(rel,ray.xz)/denom;
        var axis: vec2f = rel-mid*ray.xz;
        var disc: f32 = 0.000121-dot(axis,axis);
        if (disc>0.0) {
            var dist: f32 = mid-sqrt(disc/denom);
            var y: f32 = eye.y+ray.y*dist;
            if (dist>0.0001 && dist<h.a && y>=0.003 && y<=bud.y+0.011) {
                h=vec4f(0.157,0.197,0.019,dist);
            }
        }
    }
    // Only walk the cells touched inside the shallow pad layer.
    var cell: vec2f = floor(start*1.791);
    var last: vec2f = floor(endPoint*1.791);
    var cellDir: vec2f = 2.0*step(vec2f(0.0),ray.xz)-vec2f(1.0);
    var hop: vec2f = vec2f(1.0)/max(abs(ray.xz)*1.791,vec2f(0.0000001));
    var boundary: vec2f = (cell+max(cellDir,vec2f(0.0))-start*1.791)*cellDir*hop;
    for (var j: i32 = 0; j<76; j++) {
        var a: f32 = hashCell(vec2i(cell));
        var b: f32 = hashCell(vec2i(cell+vec2f(3.0,29.0)));
        var gap: bool = cell.y<3.0 && cell.y>= -2.0 && cell.x< -2.0;
        if (abs(cell.x+0.5)/1.791<1.37+0.49*b && a<0.939) { gap=true; }
        if (!gap) {
            var drift: vec2f = 0.071*vec2f(sin(t+17.0*a),cos(t+31.0*b));
            var q: vec2f = (cell+vec2f(0.5)-drift)/1.791;
            var site: vec2f = (cell+vec2f(0.5))/1.791;
            var wall: vec2f = vec2f(site.x,site.y-clamp(site.y,-9.519,16.451));
            if (dot(wall,wall)<sq(2.961) && !rootedPatch(site)) {
                var radius: f32 = (0.329+0.089*a)/1.791;
                h=waterCup(eye,ray,vec3f(q.x,0.002,q.y),vec2f(radius),b*6.283185,h);
            }
        }
        if (abs(last.x-cell.x)+abs(last.y-cell.y)<0.5 || lo+min(boundary.x,boundary.y)>h.a) { break; }
        if (cell.y==last.y || (cell.x!=last.x && boundary.x<boundary.y)) {
            cell=cell+vec2f(cellDir.x,0.0);
            boundary=boundary+vec2f(hop.x,0.0);
        } else {
            cell=cell+vec2f(0.0,cellDir.y);
            boundary=boundary+vec2f(0.0,hop.y);
        }
    }
    return h;
}

fn lotus(hit: vec4f, eye: vec3f, ray: vec3f) -> vec4f {
    var h: vec4f = petals(hit,eye,ray);
    var m: f32 = palmView();
    if (m<=0.0 || eye.y>=0.0) { return h; }
    var pads: vec4f = padField(eye,ray,h);
    if (m>=1.0) { return pads; }
    return mix(h,pads,m);
}

fn floatingPads(eye: vec3f, ray: vec3f, under: vec4f) -> vec4f {
    var m: f32 = palmView();
    if (m<=0.0 || ray.y>=0.0) { return under; }
    var pads: vec4f = padField(eye,ray,under);
    if (pads.a>=under.a) { return under; }
    var direct: vec4f = vec4f(lightPath(eye,ray,pads),pads.a);
    if (m>=1.0) { return direct; }
    return mix(under,direct,m);
}

// Each ripple moves through a whole number of wavelengths per loop.
// Use the analytic wave slopes so that the reflection stays attached.

fn swell(q: vec2f) -> vec2f {
    var t: f32 = season();
    var a: f32 = dot(q,vec2f(7.13,33.1))+t*4.0;
    var b: f32 = dot(q,vec2f(-16.41,41.47))-t*7.0;
    var c: f32 = dot(q,vec2f(3.41,13.191))+t*2.0;
    var e: f32 = dot(q,vec2f(-4.91,77.21))-t*11.0;
    var h: f32 = dot(q,vec2f(27.71,58.031))+t*9.0;
    var x: f32 = -0.27*cos(a)+0.359*cos(b)-0.231*cos(c)+0.067*cos(e)-0.191*cos(h);
    var z: f32 = -1.251*cos(a)-0.911*cos(b)-0.891*cos(c)-1.031*cos(e)-0.401*cos(h);
    return vec2f(x,z);
}
fn mirrorRay(p: vec3f, ray: vec3f, d: f32) -> vec3f {
    var wave: vec2f = swell(p.xz);
    var n: vec3f = normalize(vec3f(wave.x*uniforms.ripple,24.11+1.27*d,wave.y*uniforms.ripple));
    var r: vec3f = reflect(ray,n);
    r.y = max(0.0001,r.y);
    r.z = mix(max(0.013,r.z),r.z,palmView());
    r = normalize(r);
    var flatRay: vec3f = vec3f(ray.x,-ray.y,ray.z);
    var shift: f32 = length(r-flatRay)*d;
    return normalize(mix(flatRay,r,min(1.0,0.045/max(0.00001,shift))));
}
// Follow the refracted ray into the flooded aisle. The submerged
// encaustic pattern is fixed to the floor while the light ripples.
fn poolBed(p: vec3f, ray: vec3f, slope: vec2f) -> vec3f {
    var normal: vec3f = normalize(vec3f(slope.x*uniforms.ripple,24.11,slope.y*uniforms.ripple));
    var bent: vec3f = refract(ray,normal,0.752);
    var q: vec2f = p.xz+0.613*bent.xz/max(0.31,-bent.y);
    var tile: vec2f = q*2.19;
    var cell: vec2f = floor(tile);
    var local: vec2f = fract(tile)-vec2f(0.5);
    var noise: f32 = hashCell(vec2i(cell));
    var silt: vec4f = bark(q*0.891+vec2f(0.67,0.17));
    var flower: f32 = abs(length(abs(local)-vec2f(0.119))-0.128);
    var border: f32 = max(abs(local.x),abs(local.y));
    var inlay: f32 = max((1.0-smoothstep(0.008,0.03,flower)),(1.0-smoothstep(0.011,0.037,abs(border-0.411))));
    var stone: vec3f = mix(vec3f(0.039,0.089,0.057),vec3f(0.093,0.137,0.061),noise);
    stone = mix(stone,vec3f(0.249,0.219,0.111),inlay);
    stone *= 1.0-0.81*smoothstep(0.469,0.49,border);
    var scale: f32 = 1.0-smoothstep(0.01,0.17,silt.z);
    stone = mix(vec3f(0.047,0.061,0.011),stone,scale);
    var pattern: vec2f = q+0.041*swell(q-vec2f(0.11,0.19))*uniforms.ripple;
    var caustic: f32 = abs(sin(pattern.x*11.3+pattern.y*7.5)+cos(pattern.y*17.9-pattern.x*3.7));
    var sun: vec3f = sunDir();
    var beam: f32 = shadow(vec3f(q.x,0.0,q.y)+0.79*sun);
    return stone*(0.289+0.79*silt.x)*(0.41+beam*(0.81+2.93*bell(caustic*11.7)));
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var d: f32 = eye.y/max(0.000001,-ray.y);
    var raw: vec4f = textureLoad(arcadeTex,vec2i(uv*vec2f(textureDimensions(arcadeTex,0))),0);
    var direct: vec4f = raw;
    if (raw.w<0.0) { direct.w = d; }
    var hit: vec4f = fern(ancient(direct,eye,ray),eye,ray);
    hit = closePads(eye,ray,hit);
    hit = lotus(hit,eye,ray);
    if (raw.w>=0.0 || d>hit.w) { return floatingPads(eye,ray,vec4f(lightPath(eye,ray,hit),hit.w)); }
    var p: vec3f = eye+d*ray;
    var r: vec3f = mirrorRay(p,ray,d);
    var virtualEye: vec3f = p-d*r;
    var reflected: vec4f = fern(ancient(vec4f(raw.rgb,-raw.w),virtualEye,r),virtualEye,r);
    reflected = lotus(reflected,virtualEye,r);
    var f: f32 = 0.197+0.771*pow(sat(1.0+ray.y),3.091);
    var color: vec3f = mix(vec3f(0.017,0.041,0.009),lightPath(virtualEye,r,reflected),f);
    var line: f32 = pow(sat(dot(r,sunDir())),9.0);
    var band: vec3f = vec3f(1.73,1.31,0.329)*line*shadow(p);
    var slope: vec2f = swell(p.xz);
    if (palmView()>0.0 && ray.y< -0.09) {
        var clearWater: f32 = smoothstep(0.09,0.49,-ray.y)*palmView();
        color += poolBed(p,ray,slope)*((1.0-f)*clearWater);
    }
    var curl: f32 = noise2(p.xz*vec2f(10.11,4.719)+0.157*slope);
    var crest: f32 = sat(0.453*slope.y+0.691*curl-0.577+0.211*sin(17.89*p.x+0.217*slope.y));
    color *= vec3f(0.739,0.783,0.617);
    color += band*(0.019+4.733*sq(crest)*(0.23+uniforms.ripple));
    color += vec3f(0.017,0.031,0.006)*sq(crest);
    return floatingPads(eye,ray,vec4f(pondLeaf(color,p.xz,ray),d));
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
