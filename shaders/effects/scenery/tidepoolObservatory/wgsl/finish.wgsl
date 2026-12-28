// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    revolve: f32,
    tide: f32,
    basalt: f32,
    rain: f32,
    patina: f32,
    ember: f32,
    storm: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var reefTex: texture_2d<f32>;
@group(0) @binding(3) var maskTex: texture_2d<f32>;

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

fn tauTime() -> f32 { return 6.28318530718*fract(uniforms.time); }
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

fn brassView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = tauTime();
    return vec3f(1.671*(uniforms.travel-0.5)+0.091*cos(2.0*t),0.641+0.417*uniforms.altitude+0.037*sin(2.0*t),1.191*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.85);
    // Pass to the seaward side of the instrument at low uniforms.altitude.
    // Allow the lens to cross the rings only once it clears the finial.
    var rise: f32 = max(0.0,eye.y-3.71);
    eye.y = max(0.51,min(3.71,eye.y)+rise/(1.0+rise/15.0));
    var above: f32 = smoothstep(4.79,6.71,eye.y);
    var xRun: f32 = max(0.0,abs(eye.x)-0.99);
    var reach: f32 = mix(4.01,1.31+6.0*above,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(abs(eye.x),0.99)+xRun/(1.0+xRun/reach));
    var freeLane: f32 = max(above,1.0-smoothstep(-1.93,-0.73,eye.x));
    var zRun: f32 = max(0.0,abs(eye.z)-0.91);
    var channel: f32 = mix(7.09,4.09+7.0*freeLane,step(0.0,eye.z));
    eye.z = sign(eye.z)*(min(abs(eye.z),0.91)+zRun/(1.0+zRun/channel));
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tauTime();
    var narrow: f32 = 1.0-smoothstep(0.69,1.47,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.231);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y,1.061-0.071*narrow),0.021+0.067*(uniforms.altitude-0.371)+0.003*(uniforms.approach-0.5)-0.079*narrow);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.181*(uniforms.travel-0.5)-0.211*narrow);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn center() -> vec3f { return vec3f(1.721,2.173,7.293); }
fn solar() -> vec3f { return normalize(vec3f(-0.649,0.057,1.0)); }
fn seaLevel() -> f32 { return 0.079*(uniforms.tide-0.5)+0.013*sin(tauTime()*2.0); }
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

fn reef(eye: vec3f, ray: vec3f, scene: vec4f) -> vec4f {
    var closest: f32 = scene.a;
    var motion: f32 = brassView();
    var invRay: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    var slope: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.00001,abs(ray.z))));
    var tile: vec2i = clamp(vec2i(floor((slope+vec2f(1.0))*vec2f(26.0,21.0))),vec2i(0),vec2i(51,41));
    var winner: i32 = -1;
    var lateral: f32 = 0.0;
    var along: f32 = 0.0;
    var n: vec3f = vec3f(0.0);
    for (var g: i32 = 0; g<36; g++) {
        if (g==14 && motion<=0.0) { break; }
        var words: vec4f = textureLoad(maskTex,tile+vec2i(g*52,0),0);
        if (dot(words,vec4f(1.0))<0.5) { continue; }
        for (var i: i32 = 0; i<4; i++) {
            var bits: u32 = u32(words[i]);
            for (var j: i32 = 0; j<20; j++) {
                if (bits==0u) { break; }
                var k: i32 = g*80+i*20+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits=bits&(bits-1u);
                var o: vec4f = textureLoad(reefTex,vec2i(k,0),0);
                if (motion>0.0) {
                    var radius: vec3f = textureLoad(reefTex,vec2i(k,2),0).xyz+vec3f(0.00017);
                    var lo: vec3f = (o.xyz-eye-radius)*invRay;
                    var hi: vec3f = (o.xyz-eye+radius)*invRay;
                    var nearD: vec3f = min(lo,hi);
                    var farD: vec3f = max(lo,hi);
                    var enter: f32 = max(nearD.x,max(nearD.y,nearD.z));
                    var exitD: f32 = min(farD.x,min(farD.y,farD.z));
                    if (max(0.0,enter)>=min(exitD,closest)) { continue; }
                }
                var a: vec4f = textureLoad(reefTex,vec2i(k,1),0);
                if (g==13 || g>=32) {
                    var roll: vec4f = textureLoad(reefTex,vec2i(k,3),0);
                    var up: vec3f = cross(roll.xyz,a.xyz);
                    var q: vec3f = eye-o.xyz;
                    // Center the quadratic close to the blade to limit
                    // cancellation when sighting across a long pool.
                    var shift: f32 = 0.0;
                    if (motion>0.0) {
                        shift = -dot(q,ray);
                        q += shift*ray;
                    }
                    var u0: f32 = 0.5+dot(q,a.xyz)/o.w;
                    var du: f32 = dot(ray,a.xyz)/o.w;
                    var sag: f32 = 4.0*roll.w;
                    var aa: f32 = sag*du*du;
                    var bb: f32 = dot(ray,up)-du*(a.w+sag-2.0*sag*u0);
                    var cc: f32 = dot(q,up)-u0*(a.w+sag-sag*u0);
                    var disc: f32 = bb*bb-4.0*aa*cc;
                    if (disc<0.0) { continue; }
                    var high: f32 = -0.5*(bb+(2.0*step(0.0,bb)-1.0)*sqrt(disc));
                    for (var z: i32 = 0; z<2; z++) {
                        var t: f32 = high/max(0.00000001,aa);
                        if (z==1) {
                            if (abs(high)<0.00000001) { continue; }
                            t = cc/high;
                        }
                        if (t+shift<0.001 || t+shift>=closest) { continue; }
                        var s: f32 = u0+t*du;
                        if (s<=0.0 || s>=1.0) { continue; }
                        var swell: f32 = sin(s*3.14159);
                        var phase: f32 = f32(k-1040)*1.731+tauTime();
                        var width: f32 = 0.0029*(1.0-s)+0.029*sq(swell)*(0.91+0.071*sin(19.0*s+phase));
                        var curl: f32 = 0.027*sin(6.31*s+phase)*s;
                        var across: f32 = dot(q+ray*t,roll.xyz)-curl;
                        if (abs(across)>width) { continue; }
                        var slope: f32 = (a.w+sag-2.0*sag*s)/o.w;
                        var face: vec3f = normalize(up-a.xyz*slope);
                        var local: f32 = across/width;
                        var fold: f32 = 0.41*local+0.31*cos(9.113*s+phase)+0.211*sin(3.0*local);
                        n = normalize(face+roll.xyz*fold);
                        if (dot(n,ray)>0.0) { n = -n; }
                        lateral = local;
                        along = s;
                        closest = t+shift;
                        winner = k;
                    }
                    continue;
                }
                if (motion<=0.0 && o.z>eye.z+max(0.0,ray.z*closest)+0.17) { continue; }
                var p: vec3f = eye-o.xyz;
                var scale: f32 = o.w/a.w-1.0;
                var u: vec3f = p+a.xyz*(scale*dot(p,a.xyz));
                var v: vec3f = ray+a.xyz*(scale*dot(ray,a.xyz));
                var h: f32 = 1.0/dot(v,v);
                var m: f32 = -dot(u,v)*h;
                var foot: vec3f = u+m*v;
                var disc: f32 = sq(o.w)-dot(foot,foot);
                if (disc<=0.0) { continue; }
                var t: f32 = m-sqrt(disc*h);
                if (motion>0.0 && t<=0.0001) { t = m+sqrt(disc*h); }
                if (t<0.0 || t>=closest) { continue; }
                winner=k;
                closest=t;
                var pos: vec3f = u+t*v;
                along=dot(a.xyz,pos)/o.w;
                n=normalize(pos+a.xyz*(scale*dot(a.xyz,pos)));
            }
        }
    }
    if (winner<0) { return scene; }
    var p: vec3f = eye+closest*ray;
    var r: vec3f = reflect(ray,n);
    var g: vec3f = normalize(center()-p);
    var kind: f32 = textureLoad(reefTex,vec2i(winner,2),0).w;
    var wet: f32 = 0.57+0.43*noise2(p.xz*79.0);
    var lamp: f32 = pow(sat(dot(g,r)),29.0);
    var stripe: f32 = 0.79+0.21*cos(along*37.3);
    var glow: f32 = bell((r.y-0.57)*11.11)*sq(wet);
    var c: vec3f = vec3f(0.017,0.021,0.057)*stripe+vec3f(0.179,0.251,0.411)*glow;
    if (kind==0.0) { c += vec3f(0.091,0.077,0.041)*bell((along-0.631)*31.11); }
    if (kind==1.0) {
        var lip: f32 = 1.0-smoothstep(0.731,0.911,along);
        c = vec3f(0.517,0.419,0.319)*lip*(0.31+0.69*sat(n.y))*stripe*wet;
    }
    if (kind==3.0) {
        var light: f32 = sat(0.39+0.49*dot(n,g));
        var trans: f32 = sat(-dot(g,n));
        var midrib: f32 = bell(lateral*11.91);
        var edge: f32 = smoothstep(0.711,0.971,abs(lateral));
        var vein: f32 = sq(sat(cos(91.0*along-7.19*abs(lateral))));
        var leaf: vec3f = mix(vec3f(0.019,0.021,0.003),vec3f(0.117,0.091,0.011),light);
        c = leaf*(0.731+0.31*wet+0.171*vein)+vec3f(0.211,0.317,0.419)*glow;
        c += vec3f(0.117,0.073,0.011)*(0.517*midrib+0.619*edge+1.19*trans)*uniforms.ember;
    }
    c += vec3f(2.171,0.719,0.111)*lamp*uniforms.ember;
    c += vec3f(0.311,0.179,0.137)*bell(length(r-solar())*5.11);
    var water: f32 = 1.0-smoothstep(0.0,0.051,p.y-seaLevel());
    c += vec3f(0.013,0.047,0.091)*water;
    var result: vec4f = vec4f(c*wet*(0.511+0.49*sat(along+0.371)),closest);
    if (winner>=1120 && motion<1.0) { return mix(scene,result,motion); }
    return result;
}

fn draw(uv: vec2f) -> vec4f {
    var c: vec4f = textureLoad(worldTex,vec2i(uv*vec2f(textureDimensions(worldTex,0))),0);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var ledge: vec4f = reef(eye,ray,c);
    var shell: vec3f = ledge.rgb;
    var line: vec3f = center()-eye;
    var t: f32 = dot(ray,line);
    var radial: f32 = length(line-ray*t);
    var glow: f32 = exp(-3.91*radial)*smoothstep(t-2.1,t-0.217,c.a);
    glow *= mix(1.0,smoothstep(0.0,0.19,t),brassView());
    var motion: f32 = brassView();
    if (motion>0.0) {
        var visible: f32 = smoothstep(0.0,0.23,t)*smoothstep(t-2.1,t-0.217,ledge.a);
        glow = mix(glow,exp(-3.91*radial)*visible,motion);
    }
    shell += vec3f(0.37,0.139,0.017)*glow*uniforms.ember;
    var grit: f32 = hashCell(vec2i(floor(uv*uniforms.resolution)))-0.5;
    return vec4f(clamp(expose(shell)+vec3f(grit*0.011),vec3f(0.0),vec3f(1.0)),1.0);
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
