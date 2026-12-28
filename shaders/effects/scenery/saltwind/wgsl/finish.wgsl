// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunlight: f32,
    flowers: f32,
    wind: f32,
    clouds: f32,
    chop: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var sprigsTex: texture_2d<f32>;
@group(0) @binding(3) var sprigBinsTex: texture_2d<f32>;
@group(0) @binding(4) var sectorsTex: texture_2d<f32>;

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

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn gauss(x: f32) -> f32 { return exp(-x*x); }
@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(7) var<uniform> alpha: f32;
@group(0) @binding(8) var inputTex: texture_2d<f32>;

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

fn aegeanView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = wave();
    return vec3f(0.791*(uniforms.travel-0.5)+0.121*sin(2.0*t),1.761+0.41*(uniforms.altitude-0.5)-0.17*(uniforms.approach-0.5),1.57*(uniforms.approach-0.5)-0.621);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
    // Follow the staircase below roof height. Above the ridge the
    // view can move freely out over the harbour and across the roofs.
    var highView: f32 = smoothstep(9.41,13.37,eye.y);
    var run: f32 = max(0.0,abs(eye.z)-1.41);
    var lengthLimit: f32 = mix(9.59,5.69,step(0.0,eye.z))+12.31*highView;
    eye.z = sign(eye.z)*(min(1.41,abs(eye.z))+run/(1.0+run/lengthLimit));
    var sideRun: f32 = max(0.0,abs(eye.x)-0.52);
    var halfLane: f32 = mix(0.16,0.18,step(0.0,eye.x))+15.32*highView;
    eye.x = sign(eye.x)*(min(0.52,abs(eye.x))+sideRun/(1.0+sideRun/halfLane));
    var rise: f32 = 0.146*max(0.0,-2.38-eye.z);
    eye.y = max(1.06+rise,eye.y);
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.31*uniforms.resolution.x);
    if (rigChanged()) { film *= rigFov(); }
    var narrow: f32 = 1.0-smoothstep(0.7,1.47,uniforms.resolution.x/uniforms.resolution.y);
    var t: f32 = wave();
    var p: vec2f = turn(film,0.009*cos(2.0*t));
    var yz: vec2f = turn(vec2f(p.y,0.913-0.071*narrow),0.052+0.033*sin(t-0.9)-0.063*narrow);
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.227+0.033*cos(t)+0.051*sin(2.0*t)-0.101*narrow);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn windmill(k: i32) -> vec3f {
    if (k==0) { return vec3f(0.079,0.23,14.31); }
    if (k==1) { return vec3f(-7.71,-0.51,26.71); }
    return vec3f(-21.17,-1.17,41.17);
}
fn sunshine() -> vec3f { return normalize(vec3f(-0.871,0.713,-0.239)); }

fn trunk(id: f32, u: f32) -> vec3f {
    var root: f32 = 3.531+4.111*id;
    var z: f32 = root+0.113*sin(17.0*u+id)+0.391*u*u;
    var x: f32 = 1.077-0.171*u-0.11*cos(11.47*u+id);
    return vec3f(x,3.191*u-0.391-0.47*id,z);
}

fn branch(layer: f32, u: f32) -> vec3f {
    var t: f32 = wave();
    var id: f32 = max(0.0,floor(layer/8.0)-2.0);
    var az: f32 = layer*2.399+0.371*cos(t+layer*7.3);
    var h: f32 = 0.69+0.271*hashCell(vec2i(vec2f(layer,73.0)));
    var a: vec3f = trunk(id,h);
    var b: vec3f = vec3f(1.09+0.17*sin(az),2.831+0.43*sin(1.71*layer)-0.471*id,3.491+1.511*cos(az)+4.111*id);
    var curve: vec3f = vec3f(0.071*sin(az*3.1+u*5.1),0.13*cos(az+u*2.1),0.061*sin(az));
    return mix(a,b,u)+u*(1.0-u)*3.71*curve;
}
// The climbing vines start just inside the terracotta pots on the stair.
fn stairStem(id: f32, u: f32) -> vec3f {
    var z: f32 = -2.93-4.11*id;
    var grade: f32 = 0.264-0.146*(z+2.38);
    var bend: f32 = 0.077*sin(id*4.71+10.3*u)+0.052*cos(id+3.71*u);
    return vec3f(1.13+u*bend,grade+0.665+u*(1.91+0.16*cos(id*2.3)),
                z+u*(0.144*sin(u*8.0+id)+0.097*cos(wave()+id)));
}

fn stairBranch(node: f32, u: f32) -> vec3f {
    var id: f32 = floor(node*0.2);
    var j: f32 = node-id*5.0;
    var seed: f32 = hashCell(vec2i(vec2f(node,21.0)));
    var az: f32 = node*2.399+0.15*sin(wave()+node);
    var sense: f32 = 2.0*step(0.5,fract(j*0.5))-1.0;
    var stem: vec3f = stairStem(id,0.27+0.138*j);
    var reach: f32 = (0.57+0.46*seed)*sense;
    var offset: vec3f = vec3f(-0.071+0.123*sin(az),0.42+0.27*seed,reach);
    var curl: vec3f = vec3f(0.113*cos(az+5.7*u),0.33+0.113*cos(az),0.107*sin(az));
    return stem+u*offset+u*(1.0-u)*3.47*curl;
}

fn terraces(ray: vec3f, scene: vec4f) -> vec4f {
    var motion: f32 = aegeanView();
    var slope: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.00001,abs(ray.z))));
    var tile: vec2i = clamp(vec2i(floor((slope+vec2f(1.0))*vec2f(32.0,24.0))),vec2i(0),vec2i(63,47));
    var z: f32 = scene.a;
    var best: i32 = -1;
    var n: vec3f = vec3f(0.0);
    var hit: vec3f = vec3f(0.0);
    var tag: f32 = 0.0;
    var varA: f32 = 0.0;
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
    var occupied: vec2f = textureLoad(sectorsTex,tile,0).xy;
    var lowMask: u32 = u32(occupied.x);
    var highMask: u32 = u32(occupied.y);
    for (var groupIndex: i32 = 0; groupIndex<41; groupIndex++) {
        if ((lowMask|highMask)==0u) { break; }
        var g: i32 = 0;
        if (lowMask!=0u) {
            g = i32(bitcast<u32>(f32(lowMask & (~lowMask+1u)))>>23u)-127;
            lowMask &= lowMask-1u;
        } else {
            g = 17+i32(bitcast<u32>(f32(highMask & (~highMask+1u)))>>23u)-127;
            highMask &= highMask-1u;
        }
        var words: vec4f = textureLoad(sprigBinsTex,tile+vec2i(g*64,0),0);
        for (var i: i32 = 0; i<4; i++) {
            var bits: u32 = u32(words[i]);
            for (var j: i32 = 0; j<20; j++) {
                if (bits==0u) { break; }
                var k: i32 = g*80+20*i+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var o: vec4f = textureLoad(sprigsTex,vec2i(k,0),0);
                var e: vec4f = textureLoad(sprigsTex,vec2i(k,1),0);
                if (abs(o.z)-e.z>z) { continue; }
                var dist: f32 = 0.0;
                var normal: vec3f = vec3f(0.0);
                var coord: vec3f = vec3f(0.0);
                if (g<7 || (g>=11 && g<33) || g>=35) {
                    var pos: vec3f = o.xyz;
                    var size: f32 = min(e.x,min(e.y,e.z));
                    var a: f32 = e.w*81.11+0.12*sin(wave()+f32(k));
                    var lift: f32 = 1.47*fract(17.71*e.w)-0.41;
                    var stalk: vec3f = normalize(vec3f(cos(a),lift,sin(a)));
                    var right: vec3f = vec3f(-sin(a),0.0,cos(a));
                    var up: vec3f = cross(stalk,right);
                    var bloom: bool = o.w>0.47-0.21*(uniforms.flowers-0.57);
                    var gap: f32 = dot(stalk,ray);
                    var first: f32 = 0.0;
                    var second: f32 = 0.0;
                    var bow: f32 = 0.21*motion;
                    if (bloom) { bow *= 1.39; }
                    if (bow<0.00001) {
                        if (abs(gap)<0.0001) { continue; }
                        first = dot(stalk,pos)/gap;
                    } else {
                        // Bow the petals inside their original bounding sphere.
                        var nearest: f32 = dot(pos,ray);
                        var offset: vec3f = (nearest*ray-pos)/size;
                        if (dot(offset,offset)>1.0001) { continue; }
                        var height: f32 = dot(offset,stalk);
                        var aa: f32 = bow*max(0.0,1.0-gap*gap);
                        var bb: f32 = gap-2.0*bow*height*gap;
                        var cc: f32 = height+bow*(dot(offset,offset)-height*height-1.0);
                        var disc: f32 = bb*bb-4.0*aa*cc;
                        if (disc<0.0) { continue; }
                        var root: f32 = -0.5*(bb+(2.0*step(0.0,bb)-1.0)*sqrt(disc));
                        if (abs(root)<0.0000001) { continue; }
                        first = nearest+size*(cc/root);
                        if (aa>0.000001) {
                            second = nearest+size*(root/aa);
                            if (second<first) {
                                var swapDepth: f32 = first;
                                first = second;
                                second = swapDepth;
                            }
                        }
                    }
                    for (var face: i32 = 0; face<2; face++) {
                        var probe: f32 = first;
                        if (face!=0) { probe = second; }
                        if (probe>=z || probe<0.011) { continue; }
                        var rel: vec3f = (probe*ray-pos)/size;
                        var xy: vec2f = vec2f(dot(rel,right),dot(rel,up));
                        if (dot(xy,xy)>1.0) { continue; }
                        var uv: vec2f = xy;
                        var shape: f32 = abs(xy.y)*2.36+sq(xy.x);
                        if (bloom) {
                            var b: f32 = 0.0;
                            if (dot(xy,xy)>0.000001) { b = atan2(xy.y,xy.x); }
                            var sector: f32 = floor(0.5+b*0.477464829);
                            uv = turn(xy,-sector*2.094395102);
                            shape = sq((uv.x-0.422)*1.8)+sq(uv.y*3.31);
                        }
                        if (shape>1.0) { continue; }
                        dist = probe;
                        coord = vec3f(uv,shape);
                        var faceN: vec3f = stalk+2.0*bow*(right*xy.x+up*xy.y);
                        normal = normalize(faceN*(1.0-2.0*step(0.0,dot(faceN,ray)))+right*xy.x*0.41+up*(0.53*xy.y+0.32*sin(12.0*uv.y)));
                        break;
                    }
                } else if (g==7 || g>=9) {
                    var a: vec3f = vec3f(0.0);
                    var b: vec3f = vec3f(0.0);
                    var radius: f32 = 0.0;
                    if (g==7 || g==33) {
                        var id: f32 = floor(f32(k-560)/20.0);
                        var u: f32 = f32(k%20)*0.05;
                        radius = 0.061-0.031*u;
                        if (g==33) {
                            id = floor(f32(k-2640)/20.0);
                            a = stairStem(id,u)-camera();
                            b = stairStem(id,u+0.05)-camera();
                            radius = 0.049-0.031*u;
                        } else {
                            a = trunk(id,u)-camera();
                            b = trunk(id,u+0.05)-camera();
                        }
                    } else {
                        var w: f32 = 0.25*f32(k%4);
                        radius = 0.021-0.011*w;
                        if (g==34) {
                            var node: f32 = floor(f32(k-2720)/4.0);
                            a = stairBranch(node,w)-camera();
                            b = stairBranch(node,w+0.25)-camera();
                        } else {
                            var layer: f32 = floor(f32(k-720)/4.0);
                            a = branch(layer,w)-camera();
                            b = branch(layer,w+0.25)-camera();
                        }
                    }
                    var dir: vec3f = b-a;
                    var axis: vec3f = dir-ray*dot(dir,ray);
                    var along: f32 = sat(-dot(a,axis)/max(0.00001,dot(axis,axis)));
                    var p: vec3f = mix(a,b,along);
                    var q: vec3f = ray*dot(ray,p)-p;
                    var disc: f32 = radius*radius-dot(q,q);
                    if (disc<0.0) { continue; }
                    dist = dot(ray,p)-sqrt(disc);
                    normal = normalize(ray*dist-p);
                    coord = q;
                } else {
                    var lo: vec3f = (o.xyz-e.xyz)*inv;
                    var hi: vec3f = (o.xyz+e.xyz)*inv;
                    var entry: vec3f = min(lo,hi);
                    var leave: vec3f = max(lo,hi);
                    dist = max(entry.x,max(entry.y,entry.z));
                    if (dist>min(leave.x,min(leave.y,leave.z))) { continue; }
                    coord = ray*dist-o.xyz;
                    normal = normalize((2.0*step(vec3f(0.0),coord)-vec3f(1.0))*step(vec3f(dist-0.00001),entry)+vec3f(0.000001));
                }
                if (dist>=z || dist<=0.011) { continue; }
                best=k;
                hit=coord;
                n=normal;
                z=dist;
                tag=o.w;
                varA=e.w;
            }
        }
    }
    if (best<0) { return scene; }
    var p: vec3f = camera()+ray*z;
    var light: f32 = sat(dot(n,sunshine()));
    var bark: f32 = noise2(vec2f(p.x+p.z,p.y)*vec2f(97.31,21.17));
    var c: vec3f = vec3f(0.171,0.077,0.031)*(0.371+0.811*bark);
    if (best<560 || (best>=880 && best<2640) || best>=2800) {
        var bloom: f32 = step(0.47-0.21*(uniforms.flowers-0.57),tag);
        var vein: f32 = gauss(hit.y*47.0);
        var tip: f32 = sat(hit.z);
        var fibres: f32 = sq(cos((abs(hit.y)*4.0+hit.x)*18.1));
        var leaf: vec3f = mix(vec3f(0.009,0.019,0.001),vec3f(0.211,0.311,0.027),varA);
        leaf *= 0.67+0.23*fibres+0.69*vein;
        var bract: vec3f = mix(vec3f(0.39,0.001,0.039),vec3f(1.611,0.014,0.321),varA);
        bract *= 0.69+0.23*fibres+0.17*vein+0.74*tip;
        var pollen: f32 = gauss(dot(hit.xy,hit.xy)*67.0);
        c = mix(leaf,bract,bloom)*(0.63+0.711*bark);
        c += vec3f(2.91,1.37,0.361)*pollen*bloom;
        light = 0.087+0.713*abs(dot(n,sunshine()));
    } else if (tag==2.0) {
        c=vec3f(0.011,0.121,0.431)*(0.491+0.71*bark);
        if (best>=704) {
            var slat: f32 = fract(hit.y*15.59+0.5);
            var rail: f32 = max(abs(hit.z)-0.162,abs(hit.y)-0.564);
            var grain: f32 = noise2(vec2f(11.31*p.z,131.71*p.y));
            c = vec3f(0.008,0.129,0.483)*(0.4+0.83*grain);
            if (rail<0.0 && abs(n.x)>0.7) {
                c *= 0.117+0.81*smoothstep(0.07,0.77,slat);
                c += vec3f(0.124,0.261,0.383)*smoothstep(0.79,0.991,slat);
                c *= 0.43+0.57*smoothstep(0.0,0.024,-rail);
            } else {
                c *= 1.611;
                if (abs(abs(hit.y)-0.493)<0.019 && abs(hit.z)>0.136) { c=vec3f(0.051,0.035,0.022); }
            }
        }
    } else if (tag==3.0) {
        c=vec3f(0.249,0.131,0.063)*(0.417+bark);
    } else if (tag==4.0) {
        c=vec3f(0.91,0.81,0.61);
    }
    var sun: vec3f = vec3f(2.491,1.79,1.19)*light*uniforms.sunlight;
    if (best>=2640 && motion<1.0) {
        var tinted: vec3f = c*(sun+vec3f(0.237,0.271,0.431));
        return vec4f(mix(scene.rgb,tinted,motion),mix(scene.a,z,motion));
    }
    return vec4f(c*(sun+vec3f(0.237,0.271,0.431)),z);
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
fn sailFace(p: vec3f, across: vec3f, z: f32, id: f32, t: f32, motion: f32, scene: vec4f) -> vec4f {
    var radius: f32 = 3.091;
    var q: vec2f = vec2f(dot(p,across),p.y)/radius;
    var r: f32 = length(q);
    if (r>1.031) { return scene; }
    var angle: f32 = (1.0+step(0.5,id))*t+0.47*id+0.891*uniforms.wind+0.113*sin(t*3.0+id);
    var u: vec2f = turn(q,-angle);
    var bearing: f32 = 0.0;
    if (r>0.0001) { bearing=atan2(u.y,u.x); }
    var sector: f32 = floor(bearing/0.523598776);
    var v: vec2f = turn(u,-sector*0.523598776);
    var spar: f32 = min(v.y,0.5*v.x-0.8660254*v.y);
    var size: f32 = z/(radius*min(uniforms.resolution.x,uniforms.resolution.y));
    if (motion>0.0) { size *= mix(1.0,rigFov(),motion); }
    var rim: f32 = 0.949-v.x-0.26794919*v.y;
    var beam: f32 = 0.0031+0.0031*(1.0-r);
    var timber: f32 = 1.0-smoothstep(beam,beam+size,spar);
    var roping: f32 = 1.0-smoothstep(0.0017,0.0017+size,abs(rim));
    var rope: f32 = roping*(0.39+0.61*sat(0.0031/size));
    var fibre: f32 = noise2(v*vec2f(21.71,117.0));
    var span: f32 = 0.339*(v.x-0.117);
    var sag: f32 = sin(3.14159265*sat((v.x-0.191)*1.31));
    var bow: f32 = sag*(0.041+0.011*sin(t*3.0+2.617993878*sector));
    var edge: f32 = min(v.y-0.011,span-v.y-bow);
    var hem: f32 = min(edge,rim-0.037-bow);
    var stay: f32 = min(abs(v.y-0.469*(v.x-0.051)),abs(v.y-0.073*(v.x-0.117)));
    rope = max(rope,(1.0-smoothstep(0.0011,0.0011+size,stay))*0.69);
    var cloth: f32 = smoothstep(-size,size,hem);
    var panel: f32 = sat(v.y/max(0.011,span));
    var crease: f32 = 0.161*sq(cos(13.71*panel+bow*13.0));
    var sail: vec3f = vec3f(2.19,1.431,0.83)*(0.49+crease+fibre*0.391);
    sail *= 0.63+0.37*smoothstep(0.0,0.023,hem);
    var wood: vec3f = vec3f(0.37,0.147,0.043)*(0.571+fibre);
    var stitch: f32 = abs(fract(v.x*4.71+0.041*sin(19.3*v.y))-0.5);
    sail *= 0.71+0.29*smoothstep(0.011,0.037+size,stitch);
    wood *= 0.57+0.63*noise2(v*vec2f(27.1,7.1));
    var center: f32 = 1.0-smoothstep(0.057,0.067+size,r);
    if (r<0.073) { wood *= 0.331+0.57*step(0.23,fract(r*41.0)); }
    var color: vec3f = mix(scene.rgb,sail,cloth);
    color = mix(color,wood,max(max(rope,timber),center));
    return vec4f(color,mix(scene.a,z,step(0.51,max(max(rope,timber),max(center,cloth)))));
}

// The spindle continues into the masonry. Intersect its circular end
// caps as well as its barrel for views along and across the axle.
fn spindle(o: vec3f, d: vec3f, scene: vec4f, motion: f32) -> vec4f {
    var limit: f32 = scene.a;
    var color: vec3f = scene.rgb;
    for (var k: i32 = 0; k<2; k++) {
        var radius: f32 = 0.091*motion;
        var reach: vec2f = vec2f(-2.41,0.093);
        if (k==1) {
            radius = 0.17*motion;
            reach = vec2f(-0.23,0.134);
        }
        var aa: f32 = dot(d.xy,d.xy);
        var bb: f32 = dot(o.xy,d.xy);
        var cc: f32 = dot(o.xy,o.xy)-radius*radius;
        var disc: f32 = bb*bb-aa*cc;
        if (disc<0.0) { continue; }
        var rangeZ: vec2f = (reach-vec2f(o.z))*((2.0*step(0.0,d.z)-1.0)/max(0.0000001,abs(d.z)));
        var lo: f32 = min(rangeZ.x,rangeZ.y);
        var hi: f32 = max(rangeZ.x,rangeZ.y);
        if (aa>0.00000001) {
            var halfChord: f32 = sqrt(disc);
            lo = max(lo,(-bb-halfChord)/aa);
            hi = min(hi,(-bb+halfChord)/aa);
        } else if (cc>0.0) { continue; }
        if (lo>hi || hi<0.001) { continue; }
        if (lo<=0.001) { lo = hi; }
        if (lo>=limit) { continue; }
        var point: vec3f = o+lo*d;
        var ring: f32 = abs(fract(11.0*point.z)-0.5);
        var fibre: f32 = noise2(vec2f(point.z*17.1,point.y*77.0));
        var band: f32 = 0.34+0.66*smoothstep(0.01,0.16,ring);
        var timber: vec3f = vec3f(0.31,0.123,0.043)*band*(0.58+fibre);
        if (k==1) {
            var rim: f32 = 1.0-smoothstep(0.003,0.017,abs(length(point.xy)-radius*0.71));
            timber += vec3f(0.147,0.118,0.079)*rim;
        }
        color = timber;
        limit = lo;
    }
    return vec4f(color,limit);
}
fn sails(ray: vec3f, scene: vec4f, k: i32) -> vec4f {
    var id: f32 = f32(k);
    var t: f32 = wave();
    var yaw: f32 = 0.731+0.085*sin(id*3.71);
    var axis: vec3f = vec3f(-sin(yaw),0.0,-cos(yaw));
    var across: vec3f = vec3f(cos(yaw),0.0,-sin(yaw));
    var hub: vec3f = windmill(k)+vec3f(0.0,3.691,0.0)+2.41*axis;
    var facing: f32 = dot(ray,axis);
    var motion: f32 = aegeanView();
    if (motion<=0.0) {
        if (facing>=-0.0031) { return scene; }
        var z: f32 = dot(hub-camera(),axis)/facing;
        if (z<0.0 || z>=scene.a) { return scene; }
        var p: vec3f = camera()+z*ray-hub;
        return sailFace(p,across,z,id,t,motion,scene);
    }
    var offset: vec3f = camera()-hub;
    var nearest: f32 = clamp(-dot(ray,offset),0.0,scene.a);
    var close: vec3f = offset+nearest*ray;
    if (dot(close,close)>10.39) { return scene; }
    var o: vec3f = vec3f(dot(offset,across),offset.y,dot(offset,axis));
    var d: vec3f = vec3f(dot(ray,across),ray.y,facing);
    var result: vec4f = spindle(o,d,scene,motion);
    // A shallow camber gives the turning rig a visible edge. Solve in
    // rotor space so either face is visible, even at grazing incidence.
    var bend: f32 = motion*(0.013+0.004*uniforms.wind);
    var aa: f32 = bend*dot(d.xy,d.xy);
    var bb: f32 = 2.0*bend*dot(o.xy,d.xy)-d.z;
    var cc: f32 = bend*dot(o.xy,o.xy)-o.z;
    var disc: f32 = bb*bb-4.0*aa*cc;
    if (disc<0.0) { return result; }
    var root: f32 = -0.5*(bb+(2.0*step(0.0,bb)-1.0)*sqrt(disc));
    if (abs(root)<0.0000001) { return result; }
    var z1: f32 = cc/root;
    var z2: f32 = -1.0;
    if (aa>0.00000001) { z2 = root/aa; }
    for (var j: i32 = 0; j<2; j++) {
        var z: f32 = max(z1,z2);
        if (j!=0) { z = min(z1,z2); }
        if (z<0.001 || z>=result.a) { continue; }
        result = sailFace(camera()+z*ray-hub,across,z,id,t,motion,result);
    }
    return result;
}
fn draw(uv: vec2f) -> vec4f {
    var color: vec4f = textureLoad(worldTex,vec2i(uv*vec2f(textureDimensions(worldTex,0))),0);
    var ray: vec3f = viewRay(uv);
    color=terraces(ray,color);
    for (var k: i32 = 2; k>=0; k--) { color = sails(ray,color,k); }
    var grain: f32 = (hashCell(vec2i(floor(uniforms.resolution*uv)))-0.5)*0.013;
    return vec4f(clamp(expose(color.rgb)+vec3f(grain),vec3f(0.0),vec3f(1.0)),1.0);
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
