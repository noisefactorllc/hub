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
    wind: f32,
    ember: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var tilesTex: texture_2d<f32>;
@group(0) @binding(3) var grainsTex: texture_2d<f32>;
@group(0) @binding(4) var solarTex: texture_2d<f32>;
@group(0) @binding(5) var landTex: texture_2d<f32>;
@group(0) @binding(6) var hillTex: texture_2d<f32>;
@group(0) @binding(7) var crestTex: texture_2d<f32>;
@group(0) @binding(8) var clumpTex: texture_2d<f32>;

fn solarLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(solarTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(solarTex,a,0),textureLoad(solarTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(solarTex,a+vec2i(0,1),0),textureLoad(solarTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

fn landLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(landTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(landTex,a,0),textureLoad(landTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(landTex,a+vec2i(0,1),0),textureLoad(landTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;

fn rigDivide(d: f32) -> f32 {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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
    if (!rigChanged()) { return 1.0; }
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

fn rigFrame(p: vec3f) -> vec3f {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3f(1.0/rigFov(),1.0/rigFov(),-1.0);
}

fn authoredEye() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.823*(uniforms.travel-0.5)+0.127*sin(phase),0.933+0.274*uniforms.altitude+0.21*sq(uniforms.approach),1.071*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    // Keep the film coordinates unchanged at the edges of the fine bristles.
    var focal: f32 = 0.946;
    if (rigChanged()) { focal /= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.029*uniforms.wind*sin(2.0*phase+0.64));
    var yz: vec2f = turn(vec2f(film.y,focal),0.046+0.061*uniforms.approach);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.087*sin(phase+0.48));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn arch(a: vec3f, b: vec3f, c: vec3f, u: f32) -> vec3f {
    return mix(mix(a,b,u),mix(b,c,u),u);
}
fn sundir() -> vec3f { return normalize(vec3f(-0.078,0.324,1.0)); }


// Let the awn catch the wind independently of the kernel below it.
// Its taper flattens toward a fine specular tip.
fn filament(eye: vec3f, ray: vec3f, a: vec3f, b: vec3f, pixel: f32, current: vec4f, id: i32, tooth: i32) -> vec4f {
    var q: vec3f = a-eye;
    var v: vec3f = b-a;
    var u: vec3f = v-ray*dot(ray,v);
    var f: f32 = sat(-dot(q,u)/max(0.00000001,dot(u,u)));
    var p: vec3f = q+v*f;
    var z: f32 = dot(p,ray);
    if (z<=0.12 || z>current.x+0.001) { return current; }
    var e: vec3f = p-ray*z;
    var radius: f32 = max(0.00076*(1.0-0.84*f),0.521*pixel*z);
    var disc: f32 = sq(radius)-dot(e,e);
    if (disc<=0.0) { return current; }
    var depth: f32 = z-sqrt(disc);
    if (depth>=current.x) { return current; }
    return vec4f(depth,f32(id),f,f32(tooth)+82.0);
}
// The grain atlas packs only the heads closest to the path.
fn grainIndex(id: i32) -> i32 {
    if (id<273) { return id/4; }
    if (id>=960 && id<1248) { return id/4-172; }
    return -1;
}

fn headDetail(id: i32, eye: vec3f, depth: f32, radius: f32) -> f32 {
    var detail: f32 = smoothstep(0.0035,0.016,radius/max(0.01,depth*rigFov()));
    if (id<960) {
        var dolly: f32 = length(eye-authoredEye())+max(0.0,1.0-rigFov());
        detail *= smoothstep(0.0,0.31,dolly);
    }
    return detail;
}

// Unroll the husk around the curved spine. The winding wraps on a cell
// boundary so a kernel keeps its shape and heat as the eye circles it.
fn huskRelief(u: f32, axis: vec3f, radial: vec3f, seed: f32) -> vec4f {
    var side: vec3f = normalize(cross(axis,vec3f(0.0,0.0,1.0)));
    var ring: vec2f = vec2f(dot(side,radial),dot(cross(axis,side),radial));
    var arc: f32 = ring.y/max(0.00001,abs(ring.x)+abs(ring.y));
    if (ring.x<0.0) { arc = 2.0-arc; }
    var shell: vec2f = vec2f(u*(14.3+5.1*seed),arc*1.5+u*6.77+seed);
    var cell: vec2f = floor(shell-vec2f(0.5));
    var crest: vec4f = vec4f(0.46,0.041,0.0,0.0);
    for (var k: i32 = 0; k<4; k++) {
        var site: vec2f = cell+vec2f(f32(k%2),f32(k/2));
        var index: vec2f = vec2f(site.x,site.y-6.0*floor(site.y/6.0));
        var key: f32 = hashCell(vec2i(index+vec2f(37.0,floor(seed*253.0))));
        var offset: vec2f = (fract(key*vec2f(33.71,117.43))-vec2f(0.5))*0.43;
        var delta: vec2f = shell-site-vec2f(0.5)-offset;
        delta.y -= 0.33*delta.x;
        var local: vec2f = delta*vec2f(1.41,1.74);
        var cap: f32 = sqrt(sat(1.0-dot(local,local)));
        var barb: f32 = (1.0-smoothstep(0.0,0.13,abs(delta.y+0.23*delta.x)))*smoothstep(0.17,0.56,delta.x)*(1.0-smoothstep(0.56,0.77,delta.x));
        var relief: f32 = min(1.84,0.46+(0.59+0.42*fract(8.37*key))*cap+0.63*barb);
        if (relief>crest.x) {
            var heat: f32 = (0.17+0.93*key)*cap+0.37*barb;
            crest = vec4f(relief,heat,local*cap);
        }
    }
    return crest;
}

fn candidates(tile: vec2i, row: i32) -> vec4u {
    let x = vec4u(textureLoad(clumpTex,vec2i(tile.x,row),0));
    let y = vec4u(textureLoad(clumpTex,vec2i(96+tile.y,row),0));
    return x & y;
}

// Solve the closest approach to the arch in the plane normal to the ray.
// Two subarcs keep both sides of the folded blades reachable.
fn stalks(eye: vec3f, ray: vec3f, depth: f32) -> vec4f {
    var tile: vec2i;
    var pitch: f32;
    if (!rigChanged()) {
        tile = clamp(vec2i(floor(ray.xy/ray.z*32.0))+vec2i(48,40),vec2i(0),vec2i(95,79));
        pitch = 1.022/min(uniforms.resolution.y,1.24*uniforms.resolution.x);
    } else {
        var localDir: vec3f = rigFrame(ray);
        tile = clamp(vec2i(floor(localDir.xy/rigDivide(localDir.z)*32.0))+vec2i(48,40),vec2i(0),vec2i(95,79));
        pitch = 1.022*rigFov()/min(uniforms.resolution.y,1.24*uniforms.resolution.x);
    }
    var hit: vec4f = vec4f(depth,-1.0,0.0,0.0);
    var reach: f32 = length(eye.xz);
    // Preserve page order for closest-hit ties and the distance cutoff.
    var pages = vec2u(textureLoad(tilesTex,tile,0).xy);
    for (var visit: i32 = 0; visit<40; visit++) {
        if ((pages.x | pages.y)==0u) { break; }
        let halfIndex = select(0,1,pages.x==0u);
        let activePages = pages[halfIndex];
        let nextPage = activePages & (~activePages+1u);
        pages[halfIndex] = activePages & (activePages-1u);
        let g = halfIndex*20+i32(bitcast<u32>(f32(nextPage)) >> 23u)-127;
        if (g<10) {
            var row: f32 = floor(1.5*f32(g));
            if (ray.z>0.35 && eye.z+hit.x*ray.z<0.391+0.271*row+0.024*row*row) { continue; }
        } else {
            // The remaining pages step outward in pairs. Include the
            // longest curved head before rejecting all later rows.
            var ring: f32 = f32((g-10)/2);
            if (reach+hit.x<0.31*ring+0.024*ring*ring-1.15) { break; }
        }
        let mask = candidates(tile,140+g);
        for (var k: i32 = 0; k<4; k++) {
            var bits: u32 = mask[k];
            for (var j: i32 = 0; j<24; j++) {
                if (bits==0u) { break; }
                var first: u32 = bits & (~bits+1u);
                var id: i32 = g*96+k*24+i32(bitcast<u32>(f32(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                var organ: i32 = id%4;
                var root: vec4f = textureLoad(poseTex,vec2i(0,id),0);
                var a: vec3f = root.xyz-eye;
                if (id<960 && ray.z>0.35 && a.z>hit.x*ray.z+0.83) { continue; }
                var elbow: vec4f = textureLoad(poseTex,vec2i(1,id),0);
                var tip: vec4f = textureLoad(poseTex,vec2i(2,id),0);
                var b: vec3f = elbow.xyz-eye;
                var c: vec3f = tip.xyz-eye;
                var stem: i32 = grainIndex(id);
                if (organ==1 && stem>=0) {
                    let seeds = candidates(tile,stem);
                    for (var m: i32 = 0; m<3; m++) {
                        var word: u32 = seeds[m];
                        for (var stepIndex: i32 = 0; stepIndex<24; stepIndex++) {
                            if (word==0u) { break; }
                            var lsb: u32 = word & (~word+1u);
                            var tooth: i32 = m*24+i32(bitcast<u32>(f32(lsb))>>23u)-127;
                            word = word & (word-1u);
                            var baseSeed: vec4f = textureLoad(grainsTex,vec2i(tooth*3,stem),0);
                            var seg: vec3f = textureLoad(grainsTex,vec2i(tooth*3+1,stem),0).xyz-baseSeed.xyz;
                            if (stem<12 || stem>=68) {
                                var spike: vec3f = textureLoad(grainsTex,vec2i(tooth*3+2,stem),0).xyz;
                                hit = filament(eye,ray,baseSeed.xyz+0.517*seg,spike,pitch,hit,id,tooth);
                            }
                            var offset: vec3f = baseSeed.xyz-eye;
                            var proj: vec3f = seg-ray*dot(ray,seg);
                            var s: f32 = sat(-dot(offset,proj)/max(0.0000001,dot(proj,proj)));
                            var e: vec3f = offset+seg*s;
                            var drop: f32 = dot(e,ray);
                            var delta: vec3f = e-drop*ray;
                            var seedWidth: f32 = baseSeed.w*(0.043+0.89*sqrt(sat(1.0-sq(3.04*s-0.765))))*(1.0-0.731*s);
                            var radius: f32 = max(seedWidth,pitch*drop*(0.36+0.17*(1.0-s)));
                            var d2: f32 = dot(delta,delta);
                            if (drop<0.12 || d2>radius*radius) { continue; }
                            var nearZ: f32 = drop-sqrt(max(0.0,radius*radius-d2));
                            if (nearZ<hit.x) { hit = vec4f(nearZ,f32(id),s,f32(tooth)+2.0); }
                        }
                    }
                }
                var q: vec3f = a-ray*dot(a,ray);
                var v: vec3f = 2.0*(b-a);
                var w: vec3f = a+c-2.0*b;
                var qv: vec3f = v-ray*dot(v,ray);
                var qw: vec3f = w-ray*dot(w,ray);
                for (var h: i32 = 0; h<2; h++) {
                    var lo: f32 = 0.5*f32(h);
                    var start: vec3f = q+lo*(qv+qw*lo);
                    var dir: vec3f = qv+qw*(0.5+2.0*lo);
                    var u: f32 = lo+clamp(-dot(start,dir)/max(0.000001,dot(dir,dir)),0.0,0.5);
                    for (var it: i32 = 0; it<2; it++) {
                        var local: vec3f = q+u*(qv+u*qw);
                        var tangent: vec3f = qv+2.0*u*qw;
                        u = clamp(u-dot(local,tangent)/max(0.000001,dot(tangent,tangent)),lo,lo+0.5);
                    }
                    if (u==0.5 && dot(q+0.5*(qv+0.5*qw),qv+qw)*(f32(h)-0.5)>0.0) { continue; }
                    var p: vec3f = a+u*(v+u*w);
                    var z: f32 = dot(p,ray);
                    if (z<0.12 || z>hit.x+4.78*root.w) { continue; }
                    var diff: vec3f = ray*z-p;
                    var width: f32 = root.w;
                    if (organ==0) { width *= 1.0-0.51*u; }
                    if (organ==1) { width *= (0.29+0.74*sqrt(sat(1.0-sq(2.0*u-1.0))))*(1.0-0.48*u*u); }
                    if (organ>=2) {
                        width *= (0.46+0.54*abs(cos(tip.w*8.0+u*4.287)))*(0.731+1.23*u)*(1.0-u*u);
                    }
                    var distance2: f32 = dot(diff,diff);
                    var bound: f32 = width*1.92;
                    if (organ==1 && stem>=0) { width *= 0.51; }
                    if (distance2>sq(bound+pitch*z)) { continue; }
                    var bt: vec3f = normalize(cross(v+2.0*u*w,ray));
                    var across: f32 = dot(diff,bt)/max(width,pitch*z);
                    var form: f32 = 0.0;
                    if (organ==1 && stem<0) {
                        var roll: f32 = 0.36*across+tip.w;
                        var kernel: f32 = u*22.0+roll+0.41*sin(13.0*u+elbow.w*31.0);
                        var key: f32 = hashCell(vec2i(vec2f(floor(kernel),f32(id))));
                        var d: f32 = abs(fract(kernel)-0.5);
                        var awn: f32 = sin(6.2831853*(kernel*2.0+roll*3.41+across*across));
                        var barbs: f32 = smoothstep(0.81-2.0*pitch*z,0.99,awn);
                        var spine: f32 = width;
                        width *= 0.539+key*0.171+0.412*sqrt(sat(1.0-4.0*d*d))+0.216*barbs*key;
                        form = key+0.161*barbs;
                        var detail: f32 = headDetail(id,eye,z,root.w);
                        if (detail>0.0) {
                            var axis: vec3f = normalize(v+2.0*u*w);
                            var crest: vec4f = huskRelief(u,axis,bt*sign(across),tip.w);
                            width = mix(width,spine*crest.x,detail);
                            form = mix(form,crest.y,detail);
                        }
                    }
                    width = max(width,0.46*pitch*z);
                    if (distance2>width*width) { continue; }
                    var front: f32 = z-sqrt(max(0.0,width*width-distance2));
                    if (front<hit.x) { hit = vec4f(front,f32(id),u,form); }
                }
            }
        }
    }
    return hit;
}

// Reflect only the fine ash texture at the edge of its atlas. The
// underlying ground follows the same world coordinates as the roots.
fn groundLift(p: vec2f) -> f32 {
    return 0.071*sin(0.64*p.x+0.43*p.y)+0.19*smoothstep(1.67,7.32,p.y)*(0.31+sin(p.x*0.81+0.13*p.y));
}
fn bedAt(p: vec2f) -> vec4f {
    var uv: vec2f = (p*58.0+vec2f(320.0,83.0))/vec2f(640.0,720.0);
    if (min(uv.x,uv.y)>=0.0 && max(uv.x,uv.y)<=1.0) { return landLinear(uv); }
    var beyond: vec2f = uv-clamp(uv,vec2f(0.0),vec2f(1.0));
    uv += beyond.yx*vec2f(0.37,-0.29);
    var folded: vec2f = vec2f(1.0)-abs(2.0*fract(uv*0.5)-vec2f(1.0));
    var local: vec2f = (folded*vec2f(640.0,720.0)-vec2f(320.0,83.0))/58.0;
    var sampleBed: vec4f = landLinear(folded);
    sampleBed.x += groundLift(p)-groundLift(local);
    return sampleBed;
}
fn terrain(eye: vec3f, ray: vec3f) -> f32 {
    if (ray.y> -0.038) { return 99.0; }
    var a: f32 = max(0.25,(eye.y-0.35)/(-ray.y));
    var d: f32 = a;
    // Trace across the field on lateral walks and beyond the front row.
    var spread: f32 = max(1.0-smoothstep(0.31,0.56,ray.z),
        smoothstep(0.65,4.0,max(abs(eye.x),abs(eye.z))));
    spread = max(spread,smoothstep(1.48,2.35,eye.y));
    var extent: f32 = mix(5.43,16.0,spread);
    for (var j: i32 = 0; j<61; j++) {
        var p: vec3f = eye+ray*d;
        if (p.z>10.73+spread*max(5.0,eye.z) || abs(p.x-eye.x*spread)>extent || d>22.0) { break; }
        var y: f32 = p.y-bedAt(p.xz).x;
        if (y<=0.0) {
            for (var k: i32 = 0; k<4; k++) {
                var mid: f32 = (a+d)*0.5;
                var hit: vec3f = eye+ray*mid;
                if (hit.y>bedAt(hit.xz).x) { a = mid; } else { d = mid; }
            }
            return d;
        }
        a = d;
        // A shallow ray crosses more ground per vertical step. Restrict
        // the near steps to the width of the clinker height samples.
        var footprint: f32 = mix(0.058,0.016,smoothstep(0.12,0.38,-ray.y));
        d += footprint+max(y-0.041,0.0)*0.84;
    }
    return 99.0;
}
fn cinder(p: vec3f, ray: vec3f) -> vec3f {
    var at: vec4f = bedAt(p.xz);
    var e: vec2f = vec2f(0.018,0.0);
    var dx: f32 = bedAt(p.xz-e).x-bedAt(p.xz+e).x;
    var dz: f32 = bedAt(p.xz-e.yx).x-bedAt(p.xz+e.yx).x;
    var grit: f32 = noise2(p.xz*117.19);
    var n: vec3f = normalize(vec3f(dx+0.019*(grit-0.5),0.036,dz));
    var skylight: f32 = 0.046+0.331*sq(sat(dot(n,sundir())));
    var fleck: f32 = pow(sat(dot(reflect(ray,n),sundir())),13.0)*sq(grit);
    var ash: vec3f = vec3f(0.279,0.257,0.246)*(0.118+1.01*at.g*grit)*skylight;
    return ash+vec3f(0.54,0.426,0.321)*fleck+vec3f(0.742,0.072,0.018)*uniforms.ember*at.w;
}
// Continue the forward projection from its last pixel centre around
// the ash field to its first. The two end samples belong to the front.
fn ridgeEdge() -> f32 { return atan(639.5/424.0); }
fn ridgePitch() -> f32 { return (6.28318530718-2.0*ridgeEdge())/2049.0; }

fn ridgeDirection(column: f32) -> vec2f {
    var angle: f32 = ridgeEdge()+(column-1279.0)*ridgePitch();
    return vec2f(sin(angle),cos(angle));
}

// Each row advances in Z across the original field. At its sides
// ease into radial steps without changing the signed world coordinates.
fn ridgeStep(eye: vec3f, bearing: vec2f) -> vec3f {
    var forward: f32 = smoothstep(0.04,0.50,bearing.y);
    var advance: f32 = mix(0.78,bearing.y,forward);
    return vec3f(bearing/advance,min(7.5,eye.z*forward));
}

fn ridgeCoords(p: vec2f) -> vec2f {
    var reach: f32 = length(p);
    var side: f32 = 1.0-smoothstep(0.04,0.50,p.y/max(0.0001,reach));
    return vec2f(p.x+0.47*side*p.y,mix(p.y,0.78*reach,side));
}

// Smooth departure weight so the rest frame stays exact while camera moves
// enter the skirt and interpolated ridge intersection without a jump.
fn frontierWeight() -> f32 {
    if (!rigChanged()) { return 0.0; }
    let offset = -viewMatrix[3].xyz;
    let pos = vec3f(dot(viewMatrix[0].xyz,offset),dot(viewMatrix[1].xyz,offset),dot(viewMatrix[2].xyz,offset));
    let turnDelta = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    let shiftDelta = length(pos-vec3f(0.0,0.0,5.0));
    return smoothstep(0.0,0.035,turnDelta+0.2*shiftDelta+abs(viewTanHalfFov-0.5773502691896258));
}

fn hillSampleH(col: i32, row: i32) -> f32 {
    return textureLoad(hillTex,vec2i(col,clamp(row,0,191)),0).x;
}

// Match the near ash bed across the terrain-to-ridge skirt before rising
// into the first foothill crest.
fn frontierHeight(p: vec2f, depth: f32, hillH: f32, w: f32) -> f32 {
    if (w<=0.0 || depth>=15.0) { return hillH; }
    let skirt = smoothstep(10.5,15.0,depth);
    return mix(hillH,mix(bedAt(p).x,hillH,skirt),w);
}

// Recover the extended ash surface when a downward ray reaches the first
// ridge ring already below ground level, avoiding a vertical slice wall.
fn frontierBed(eye: vec3f, ray: vec3f, maxT: f32) -> vec3f {
    var d: f32 = maxT;
    var found: bool = false;
    if (ray.y< -0.0005) {
        let tLo = max(0.25,(eye.y-0.45)/(-ray.y));
        if (tLo<maxT) {
            d = tLo;
            var prevD: f32 = d;
            let stepSize = max(0.05,(maxT-tLo)/24.0);
            for (var s: i32 = 0; s<25; s++) {
                let p = eye+ray*d;
                let y = p.y-bedAt(p.xz).x;
                if (y<=0.0) {
                    if (s>0) {
                        var lo: f32 = prevD;
                        var hi: f32 = d;
                        for (var b: i32 = 0; b<4; b++) {
                            let mid = 0.5*(lo+hi);
                            let hp = eye+ray*mid;
                            if (hp.y>bedAt(hp.xz).x) { lo = mid; } else { hi = mid; }
                        }
                        d = hi;
                    }
                    found = true;
                    break;
                }
                prevD = d;
                if (prevD>=maxT) { break; }
                d = min(maxT,d+max(stepSize,max(y-0.041,0.0)*0.84));
            }
        }
    }
    var hitPos: vec3f = eye+ray*d;
    if (!found) { hitPos.y = bedAt(hitPos.xz).x; }
    let col = cinder(hitPos,ray);
    return mix(col,vec3f(0.193,0.188,0.191),uniforms.veil*smoothstep(0.74,7.11,d)*0.96);
}

fn ridgeNormal(eye: vec3f, stride: vec3f, col: i32, depth: f32, delta: f32, slope: f32) -> vec3f {
    var dx: f32 = delta*424.0/max(depth-stride.z,1.0);
    var n: vec3f = normalize(vec3f(-dx,1.0,dx*stride.x-slope));
    if (col>=1279) {
        var left: vec3f = ridgeStep(eye,ridgeDirection(f32(col)));
        var right: vec3f = ridgeStep(eye,ridgeDirection(f32(col+1)));
        var crossStep: vec2f = (depth-right.z)*right.xy-(depth-left.z)*left.xy;
        var across: vec3f = vec3f(crossStep.x,delta,crossStep.y);
        var away: vec3f = vec3f(stride.x,slope,stride.y);
        n = normalize(cross(away,across));
    }
    return n;
}

fn ridgeColor(n: vec3f, x: f32, y: f32, z: f32, layer: f32, t: f32) -> vec3f {
    var key: f32 = sat(dot(n,normalize(vec3f(-0.64,0.479,0.57))));
    var grit: f32 = noise2(vec2f(x*12.6+y*8.11,y*29.0));
    var fold: f32 = sq(noise2(vec2f(x*2.913-y*3.81+2.31*layer,y*6.4+z*0.22)));
    var stone: vec3f = vec3f(0.097,0.089,0.088)*(0.341+0.83*layer+0.87*fold)*(0.36+0.844*key)*(0.538+0.78*grit);
    var breeze: f32 = noise2(vec2f(0.57*x+0.43*sin(t)+0.42*layer,3.63*y+0.17*cos(t)));
    var smoke: f32 = bell((y-1.21-1.19*layer)*1.69)*smoothstep(10.0,19.0,z)*(0.46+0.91*breeze);
    var veilZ: f32 = sat(0.171+0.617*smoke+0.318*smoothstep(25.0,63.0,z));
    var colOut: vec3f = mix(stone,vec3f(0.311,0.314,0.339),veilZ);
    colOut += vec3f(0.135,0.035,0.016)*uniforms.ember*exp(-0.45*abs(z-32.3));
    return colOut;
}

// Intersect a sloping ray with the ridge profile before adding the
// smoke layer. Reconstruct the cross-slope normal in physical units.
fn frontier(eye: vec3f, ray: vec3f, uv: vec2f) -> vec3f {
    var sky: vec3f = solarLinear(uv).rgb;
    var run: f32 = length(ray.xz);
    if (run<0.00001) { return sky; }
    var stride: vec3f = vec3f(0.0,1.0,min(eye.z,7.5));
    var riseStep: f32 = 0.0;
    var ix: f32 = 0.0;
    if (ray.z>0.0 && abs(ray.x)*424.0<=639.5*ray.z) {
        var slope: vec2f = ray.xy/ray.z;
        stride.x = slope.x;
        riseStep = slope.y;
        ix = clamp(slope.x*424.0+639.5,0.0,1279.0);
    } else {
        var bearing: vec2f = ray.xz/run;
        stride = ridgeStep(eye,bearing);
        riseStep = ray.y*length(stride.xy)/run;
        var angle: f32 = atan2(ray.x,ray.z);
        if (angle<0.0) { angle += 6.28318530718; }
        ix = clamp(1279.0+(angle-ridgeEdge())/ridgePitch(),1279.0,3328.0);
    }
    if (riseStep>0.349 && !rigChanged()) { return sky; }
    let w = frontierWeight();
    var t: f32 = tau();
    var col: i32 = i32(ix)%3328;
    var neighbor: i32 = (col+1)%3328;
    var blend: f32 = fract(ix);
    var heat: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j<48; j++) {
        var h0: vec4f = textureLoad(crestTex,vec2i(col,j),0);
        var h1: vec4f = textureLoad(crestTex,vec2i(neighbor,j),0);
        var z4: vec4f = vec4f(8.5,8.83,9.16,9.49)+vec4f(f32(j)*1.32);
        var y4: vec4f = vec4f(eye.y)+(z4-vec4f(stride.z))*riseStep;
        var line: vec4f = mix(h0,h1,blend)-y4;
        let inSkirt = w>0.0 && j<6;
        if (max(max(line.x,line.y),max(line.z,line.w))<0.0) {
            if (!inSkirt || min(min(y4.x,y4.y),min(y4.z,y4.w))>0.45) { continue; }
        }
        for (var k: i32 = 0; k<4; k++) {
            if (line[k]<0.0 && (!inSkirt || y4[k]>0.45)) { continue; }
            var row: i32 = 4*j+k;
            var i: vec2i = vec2i(col,row);
            var a: vec4f = textureLoad(hillTex,i,0);
            var b: vec4f = textureLoad(hillTex,vec2i(neighbor,row),0);
            var survey: vec4f = mix(a,b,blend);
            var depth: f32 = z4[k];
            var p: vec2f = eye.xz+(depth-stride.z)*stride.xy;
            if (col<1279 && eye.z<=7.5) { p.y = depth; }
            var ridge: vec2f = ridgeCoords(p);
            var x: f32 = ridge.x;
            var z: f32 = ridge.y;
            var y: f32 = y4[k];
            let hCurr = frontierHeight(p,depth,survey.x,w);
            var rise: f32 = y-hCurr;
            if (survey.y>0.001) {
                var flame: f32 = noise2(vec2f(6.83*x+0.71*sin(t*4.0+4.47*y),11.7*y+2.51*cos(t*2.0)));
                var lick: f32 = noise2(vec2f(18.0*x+0.36*cos(6.0*t+y),19.0*y-0.88*sin(4.0*t)));
                var span: f32 = 0.69*survey.y*(0.28+0.72*sq(flame+0.173*lick));
                var hot: f32 = smoothstep(-0.067,0.043,span-max(rise,0.0));
                heat += uniforms.ember*vec3f(3.47,0.597,0.044)*sq(survey.y)*(0.08+sq(lick))*hot;
            }
            if (rise>0.0) { continue; }
            if (w<=0.0 || row==0) {
                let along = hillSampleH(col,row+1)-hillSampleH(col,row-1);
                let n = ridgeNormal(eye,stride,col,depth,b.x-a.x,along/0.66);
                let rock = ridgeColor(n,x,y,z,survey.z,t);
                if (w<=0.0) { return rock+heat; }
                let t0 = max(0.25,(depth-stride.z)*length(stride.xy)/run);
                return mix(rock,frontierBed(eye,ray,t0),w)+heat;
            }
            // Linearly refine the crossing between row-1 and row so steep
            // downward views intersect a smooth continuous ridge profile.
            let aPrev = textureLoad(hillTex,vec2i(col,row-1),0);
            let bPrev = textureLoad(hillTex,vec2i(neighbor,row-1),0);
            let surveyPrev = mix(aPrev,bPrev,blend);
            let depthPrev = depth-0.33;
            let yPrev = y-0.33*riseStep;
            var pPrev: vec2f = eye.xz+(depthPrev-stride.z)*stride.xy;
            if (col<1279 && eye.z<=7.5) { pPrev.y = depthPrev; }
            let hPrev = frontierHeight(pPrev,depthPrev,surveyPrev.x,w);
            let prevRise = yPrev-hPrev;
            let alpha = select(1.0,sat(prevRise/max(0.00001,prevRise-rise)),prevRise>0.0);
            let alphaHit = mix(1.0,alpha,w);
            let depthHit = mix(depthPrev,depth,alphaHit);
            let yHit = mix(yPrev,y,alphaHit);
            let surveyHit = mix(surveyPrev,survey,alphaHit);
            var pHit: vec2f = eye.xz+(depthHit-stride.z)*stride.xy;
            if (col<1279 && eye.z<=7.5) { pHit.y = depthHit; }
            let ridgeHit = ridgeCoords(pHit);
            let xHit = ridgeHit.x;
            let zHit = ridgeHit.y;

            let hPlus = mix(hillSampleH(col,row+1),hillSampleH(neighbor,row+1),blend);
            let hMinus2 = select(surveyPrev.x,mix(hillSampleH(col,row-2),hillSampleH(neighbor,row-2),blend),row>1);
            let spanCurr = select(0.66,0.33,row==191);
            let spanPrev = select(0.66,0.33,row<=1);
            let alongSlope = mix((survey.x-hMinus2)/spanPrev,(hPlus-surveyPrev.x)/spanCurr,alphaHit);
            let dxDiff = mix(bPrev.x-aPrev.x,b.x-a.x,alphaHit);
            var n = ridgeNormal(eye,stride,col,depthHit,dxDiff,alongSlope);
            if (w<1.0) {
                let originalSlope = (hillSampleH(col,row+1)-aPrev.x)/0.66;
                let initial = ridgeNormal(eye,stride,col,depth,b.x-a.x,originalSlope);
                n = normalize(mix(initial,n,w));
            }
            var colOut = ridgeColor(n,xHit,yHit,zHit,surveyHit.z,t);
            let skirtBlend = w*(1.0-smoothstep(10.5,15.0,depthHit));
            if (skirtBlend>0.0) {
                let hitPos = vec3f(pHit.x,yHit,pHit.y);
                let tHit = length(hitPos-eye);
                var bedCol: vec3f = cinder(hitPos,ray);
                bedCol = mix(bedCol,vec3f(0.193,0.188,0.191),uniforms.veil*smoothstep(0.74,7.11,tHit)*0.96);
                colOut = mix(colOut,bedCol,skirtBlend);
            }
            return colOut+heat;
        }
    }
    return sky+heat;
}
fn husk(hit: vec4f, eye: vec3f, ray: vec3f) -> vec3f {
    var id: i32 = i32(hit.y);
    var organ: i32 = id%4;
    var a: vec4f = textureLoad(poseTex,vec2i(0,id),0);
    var b: vec4f = textureLoad(poseTex,vec2i(1,id),0);
    var c: vec4f = textureLoad(poseTex,vec2i(2,id),0);
    var u: f32 = hit.z;
    var center: vec3f = arch(a.xyz,b.xyz,c.xyz,u);
    var p: vec3f = eye+hit.x*ray;
    var axis: vec3f = normalize(mix(b.xyz-a.xyz,c.xyz-b.xyz,u));
    var kernel: f32 = hit.w;
    var bristle: f32 = 0.0;
    if (organ==1 && hit.w>1.5) {
        var silk: bool = hit.w>=82.0;
        var tooth: i32 = i32(hit.w)-2;
        if (silk) { tooth -= 80; }
        var stem: i32 = grainIndex(id);
        var baseSeed: vec4f = textureLoad(grainsTex,vec2i(tooth*3,stem),0);
        var endSeed: vec4f = textureLoad(grainsTex,vec2i(tooth*3+1,stem),0);
        if (silk) {
            var spike: vec3f = textureLoad(grainsTex,vec2i(tooth*3+2,stem),0).xyz;
            var pivot: vec3f = mix(baseSeed.xyz,endSeed.xyz,0.517);
            baseSeed = vec4f(pivot,baseSeed.w);
            endSeed = vec4f(spike,endSeed.w);
        }
        center = mix(baseSeed.xyz,endSeed.xyz,u);
        axis = normalize(endSeed.xyz-baseSeed.xyz);
        kernel = endSeed.w;
        bristle = smoothstep(0.49,0.631,u);
        if (silk) { bristle = 1.0; }
    }
    var radial: vec3f = normalize(p-center);
    var n: vec3f = radial;
    if (organ==1 && grainIndex(id)<0) {
        var detail: f32 = headDetail(id,eye,hit.x,a.w);
        if (detail>0.0) {
            var crest: vec4f = huskRelief(u,axis,radial,c.w);
            n += detail*(axis*crest.z+cross(axis,radial)*crest.w);
            kernel = mix(kernel,crest.y,detail);
            bristle = detail*smoothstep(0.41,1.09,crest.x);
        }
    }
    var az: f32 = dot(radial,normalize(cross(axis,vec3f(0.17,0.13,1.0))));
    var st: vec2f = vec2f(az,u);
    var grain: f32 = noise2(st*vec2f(11.57,164.31)+vec2f(35.0*c.w));
    var fiber: f32 = noise2(st*vec2f(32.3,13.4)+vec2f(7.3*grain,0.0));
    var chop: f32 = noise2(st*vec2f(5.3,38.7));
    var curl: f32 = 0.079*grain+0.094*sin(az*16.1+u*4.7);
    n = normalize(n+axis*curl+vec3f(0.19*(fiber-0.5)));
    var sheen: f32 = pow(sat(dot(reflect(ray,n),sundir())),13.0);
    var edge: f32 = pow(1.0-sat(-dot(n,ray)),3.0);
    var gloss: f32 = 0.737*sheen+0.241*edge+0.179*pow(sat(n.y),4.0)*chop;
    // Lengthwise fire-polished fibers split the lobe along the stalk.
    var halfLight: vec3f = normalize(sundir()-ray+vec3f(0.00001,0.0,0.0));
    var ribbon: f32 = bell(dot(halfLight,axis)*5.3)*pow(sat(dot(n,halfLight)),4.0);
    gloss += (0.71+0.85*chop)*ribbon*(0.04+0.52*sq(fiber));
    var diffuse: f32 = 0.543+1.01*sat(dot(n,sundir()));
    var col: vec3f = vec3f(0.107,0.092,0.084)*(0.35+0.81*chop)*diffuse*(0.54+0.81*fiber);
    col += vec3f(0.917,0.831,0.758)*gloss*(0.31+1.4*grain);
    var glow: f32 = 0.087*smoothstep(0.734,0.892,grain+0.171*chop)*fiber;
    if (organ==1) {
        col += vec3f(0.658,0.46,0.32)*grain*(0.19+0.74*kernel)*bristle;
        var seam: f32 = sin(149.0*u+az*4.21+1.83*chop);
        var hot: f32 = smoothstep(0.551,0.867,0.557*kernel+0.31*grain+0.221*chop+0.097*seam);
        var burn: f32 = 0.526+0.326*sin(3.0*tau()+f32(id)*4.71-6.41*u);
        col *= vec3f(0.93,0.803,0.747);
        var shell: f32 = smoothstep(0.11,0.71,dot(sundir(),n)+0.37)*kernel;
        col += vec3f(0.369,0.062,0.017)*shell*(0.16+0.738*grain);
        col += vec3f(0.327,0.019,0.007)*grain*(0.08+edge)*kernel;
        glow += smoothstep(0.03,0.91,hot)*(0.112+1.32*sq(grain)+0.71*edge+0.54*bristle)*burn;
    }
    if (organ>=2) {
        var rib: f32 = exp(-sq((az+0.17)*16.3));
        var line: f32 = noise2(vec2f(53.0*az,11.3*u));
        col *= 0.41+0.79*line+0.42*rib;
        col += vec3f(0.178,0.135,0.127)*edge*line;
    }
    if (organ==1) {
        col += vec3f(1.81,1.13,0.766)*edge*sq(kernel)*pow(fiber,3.0);
        glow += 0.43*sq(kernel)*bristle*edge;
    }
    if (organ==1 && bristle<0.529) {
        var glint: f32 = smoothstep(0.61,0.907,0.46*fiber+0.41*grain+0.48*kernel);
        col += vec3f(0.991,0.593,0.372)*pow(sat(dot(halfLight,n)),5.71)*glint;
        glow += 0.108*glint*sq(0.54+0.51*kernel);
    }
    if (organ==1 && hit.w>1.5) {
        var stripe: f32 = 0.68+0.32*cos(az*11.76+1.69*u);
        var scale: f32 = 0.33+0.64*stripe*sq(0.42+0.75*chop);
        col *= scale;
        glow *= (0.469+0.64*scale+0.37*bristle);
        var rim: f32 = sat(0.35+dot(n,normalize(vec3f(-0.429,0.75,0.43))));
        col += vec3f(0.471,0.184,0.043)*sq(rim)*grain;
        if (hit.w>=82.0) {
            col += vec3f(0.414,0.213,0.082)*pow(fiber,3.0);
            glow += 0.28*sq(kernel);
            var taper: f32 = (0.26+0.89*kernel)*(1.0-0.65*u);
            glow *= taper;
            col *= 0.075+0.61*taper;
        }
    }
    col += uniforms.ember*vec3f(2.161,0.093,0.027)*glow;
    return col*(0.27+0.73*smoothstep(-0.03,0.68,p.y));
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var d: f32 = terrain(eye,ray);
    var hit: vec4f = stalks(eye,ray,d);
    var color: vec3f = vec3f(0.0);
    if (hit.y>=0.0) { color = husk(hit,eye,ray); }
    else if (d<50.0) { color = cinder(eye+ray*d,ray); }
    else { color = frontier(eye,ray,uv); }
    if (hit.x<40.0) {
        color = mix(color,vec3f(0.193,0.188,0.191),uniforms.veil*smoothstep(0.74,7.11,hit.x)*0.96);
    }
    // Feather the distant ash into the ridge when looking down on the field.
    if (hit.y<0.0 && d<50.0 && eye.y>1.48) {
        var fade: f32 = smoothstep(1.48,2.35,eye.y)*smoothstep(7.0,14.5,length(ray.xz)*d);
        if (fade>0.0) { color = mix(color,frontier(eye,ray,uv),fade); }
    }
    return vec4f(color,hit.x);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
