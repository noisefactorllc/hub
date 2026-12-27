// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    pulse: f32,
    tide: f32,
    radiance: f32,
    sunlight: f32,
    coral: f32,
    particles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sceneTex: texture_2d<f32>;
@group(0) @binding(2) var bedTex: texture_2d<f32>;
@group(0) @binding(3) var branchTex: texture_2d<f32>;
@group(0) @binding(4) var binTex: texture_2d<f32>;
@group(0) @binding(5) var fluxTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn spin(p: vec2f, a: f32) -> vec2f {
    return vec2f(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}


fn square(a: f32) -> f32 {
    return a*a;
}

@group(0) @binding(6) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(7) var<uniform> viewTanHalfFov: f32;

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

fn rigEye() -> vec3f {
    return rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.8);
}

fn rigRay(screenPos: vec2f) -> vec3f {
    return rigDirection(vec3f(screenPos * rigFov() + vec2f(0.0,0.081),0.519),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn centered(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)/uniforms.resolution.y*max(1.0,1.16*uniforms.resolution.y/uniforms.resolution.x);
}

fn eyeShift() -> vec2f {
    return vec2f(1.65*(uniforms.travel-0.5),0.58*(uniforms.altitude-0.5));
}

fn fluxLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(fluxTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(fluxTex,a,0),textureLoad(fluxTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(fluxTex,a+vec2i(0,1),0),textureLoad(fluxTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}


fn airSun() -> vec3f { return normalize(vec3f(0.53,0.623,1.0)); }
fn subSun() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75); }
fn slopeSun() -> vec2f { return subSun().xz/subSun().y; }
fn causticAt(p: vec2f, depth: f32) -> f32 {
    var uv: vec2f = (fract(p/vec2f(6.0,9.0))*vec2f(240.0,360.0)+vec2f(1.0))/vec2f(242.0,362.0);
    var flux: vec2f = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.29,3.227,depth));
}

fn polyp(back: vec4f, p: vec2f, cam: vec2f, t: f32, hitInfo: vec4f, shape: vec4f, volume: f32) -> vec4f {
    var depth: f32 = hitInfo.x;
    var root: f32 = hitInfo.y;
    var crown: f32 = hitInfo.w;
    var coverage: f32 = shape.w;
    var normal: vec3f = shape.xyz;
    var planeDepth: f32 = 3.417-1.211*step(20.0,root);
    var pigment: f32 = hashCell(vec2i(vec2f(root,24.0)));
    var facing: f32 = hashCell(vec2i(vec2f(hitInfo.z,root)));
    var uv: vec2f = p*planeDepth+cam*vec2f(1.0,0.41);
    var height: f32 = p.y;
    var incidence: f32 = normal.z;
    // Anchor the grain and the sun caustics in the colony, independent
    // of which face of the branch the camera sees.
    var distanceY: f32 = 3.456-(1.698+cam.y+(p.y+0.081)*depth);
    var focal: vec2f = vec2f(cam.x,0.643*uniforms.approach)+vec2f(p.x,0.519)*depth+distanceY*slopeSun();
    if (rigChanged()) {
        var point: vec3f = rigEye()+rigRay(p)*depth;
        var chart: vec2f = point.xy*(0.519/max(0.001,point.z))-vec2f(0.0,0.081);
        uv = chart*planeDepth+cam*vec2f(1.0,0.41);
        height = chart.y;
        distanceY = 3.456-(1.698+cam.y+point.y);
        focal = vec2f(cam.x,0.643*uniforms.approach)+point.xz+distanceY*slopeSun();
        incidence = mix(-normal.z,-dot(normal,normalize(rigRay(p))),volume);
        normal.z = -normal.z;
    }
    var grains: f32 = noise2(uv*137.0);
    var flux: f32 = min(3.71,causticAt(focal,distanceY));
    var key: f32 = clamp(0.27+dot(normal,vec3f(0.17,0.811,0.39)),0.0,1.0);
    var edge: f32 = 1.0-clamp(incidence,0.0,1.0);
    var wave: f32 = square(square(0.51+0.49*sin(t*3.0+13.91*height+root)));
    var ink: vec3f = mix(vec3f(0.017,0.091,0.139),vec3f(0.441,0.039,0.031),pigment);
    var spore: vec3f = mix(vec3f(0.031,0.551,0.931),vec3f(1.43,0.307,0.047),pigment);
    var c: vec3f = ink*(0.259+0.71*key)*(0.316+0.361*flux)*(0.39+0.69*grains);
    c += spore*uniforms.coral*(0.057+0.417*wave)*(crown+0.097*edge)*(0.571+0.731*facing);
    c *= smoothstep(-0.679,-0.243,height)*(0.29+0.691*uniforms.sunlight);
    return vec4f(mix(back.rgb,c,coverage),mix(back.a,min(back.a,depth),smoothstep(0.31,0.71,coverage)));
}

// Keep a second hit behind a translucent edge. Otherwise the water
// shows through wherever a thin foreground tip crosses a solid branch.
fn reef(back: vec4f, p: vec2f, cam: vec2f, px: f32, t: f32) -> vec4f {
    var liveView: bool = rigChanged();
    if (!liveView && (p.y>0.183 || p.y< -0.828)) { return back; }
    var band: i32 = i32(floor(p.y*111.0))+92;
    var tile: i32 = i32(floor(p.x*55.5))+192;
    if (liveView) {
        var grid: vec2f = p/(vec2f(1.0)+abs(p));
        band = i32(floor((grid.y+1.0)*64.0));
        tile = i32(floor((grid.x+1.0)*192.0));
    }
    if (tile<0 || tile>=384 || band<0 || band>=128) { return back; }
    var field: vec4f = textureLoad(bedTex,vec2i(tile,band),0);
    if (field.x+field.y<0.5) { return back; }
    var front: vec4f = vec4f(back.a,0.0,0.0,0.0);
    var rear: vec4f = front;
    var shape: vec4f = vec4f(0.0);
    var behind: vec4f = shape;
    var ray: vec3f = vec3f(p*rigFov()+vec2f(0.0,0.081),0.519);
    var rayLen: f32 = length(ray);
    var sight: vec3f = ray/rayLen;
    // Ease the authored round profiles into their physical cross-sections
    // as the eye and lens depart from the original shot.
    var shift: f32 = length(rigEye())+abs(rigFov()-1.0);
    var turn: f32 = max(length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0)));
    var volume: f32 = smoothstep(0.0,0.19,shift+turn);
    for (var i: i32 = 0; i<2; i++) {
        var rows: u32 = u32(field[i]);
        for (var j: i32 = 0; j<20; j++) {
            if (rows==0u) { break; }
            var rootBit: u32 = rows&(0u-rows);
            var cell: i32 = i32(bitcast<u32>(f32(rootBit))>>23u)-127;
            rows = rows&(rows-1u);
            var row: i32 = i*20+cell;
            var masks: vec4f = textureLoad(binTex,vec2i(row,band),0);
            var cols: vec4f = textureLoad(binTex,vec2i(row,tile+128),0);
            for (var k: i32 = 0; k<3; k++) {
                var bits: u32 = u32(masks[k])&u32(cols[k]);
                for (var l: i32 = 0; l<21; l++) {
                    if (bits==0u) { break; }
                    var low: u32 = bits&(0u-bits);
                    var node: i32 = 1+k*21+i32(bitcast<u32>(f32(low))>>23u)-127;
                    bits = bits&(bits-1u);
                    var a: vec4f = textureLoad(branchTex,vec2i(node/2,row),0);
                    var b: vec4f = textureLoad(branchTex,vec2i(node,row),0);
                    if (a.w==0.0 || b.w==0.0) { continue; }
                    var sampleHit: vec4f = vec4f(0.0);
                    var geometry: vec4f = vec4f(0.0);
                    if (liveView) {
                        var startPos: vec3f = vec3f(a.xy*rigFov()+vec2f(0.0,0.081*a.z),0.519*a.z);
                        var endPos: vec3f = vec3f(b.xy*rigFov()+vec2f(0.0,0.081*b.z),0.519*b.z);
                        var radii: vec2f = -vec2f(a.w,b.w)*min(1.0,rigFov());
                        var closest: f32 = rear.x;
                        // The swollen tip has a second taper. Intersect the
                        // swept spheres in camera space, before perspective.
                        for (var part: i32 = 0; part<2; part++) {
                            var lo: f32 = 0.0;
                            var hi: f32 = 1.0;
                            var flare: f32 = 1.0;
                            if (node>=32) {
                                if (part==0) { hi = 0.61; }
                                else { lo = 0.61; flare = 1.691; }
                            } else if (part>0) { break; }
                            var base: vec3f = mix(startPos,endPos,lo);
                            var stem: vec3f = mix(startPos,endPos,hi)-base;
                            var r0: f32 = mix(radii.x,radii.y,lo);
                            var dr: f32 = mix(radii.x,radii.y,hi)*flare-r0;
                            var axial: f32 = dot(base,sight);
                            var slope: f32 = dot(stem,sight);
                            var offset: vec3f = base-sight*axial;
                            var run: vec3f = stem-sight*slope;
                            var qa: f32 = dot(run,run)-dr*dr;
                            var qb: f32 = dot(run,offset)-r0*dr;
                            var along: f32 = clamp(-qb/max(qa,0.00000001),0.0,1.0);
                            if (qa<=0.0) { along = step(qa+2.0*qb,0.0); }
                            var side: vec3f = offset+along*run;
                            var len: f32 = length(side);
                            var r: f32 = r0+dr*along;
                            var center: f32 = (axial+slope*along)/rayLen;
                            var aa: f32 = min(0.0041,0.761*px+0.0017*abs(uniforms.focus-center*0.31))*rigFov()*max(0.001,center);
                            if (len>r+aa) { continue; }
                            var coverage: f32 = 1.0-smoothstep(r-aa,r+aa,len);
                            if (coverage<0.001) { continue; }
                            // The closest surface lies toward the nearer end
                            // of a receding shaft. Include its round end cap.
                            var chord: f32 = max(0.0,r*r-len*len);
                            if (chord>0.0) {
                                var grad: f32 = qa*along+qb;
                                var rad: f32 = sqrt(max(0.0,(grad*grad+qa*chord)/max(qa+slope*slope,0.00000001)));
                                var contact: f32 = clamp((-qb-slope*rad)/max(qa,0.00000001),0.0,1.0);
                                if (qa<0.00000001) { contact = step(slope,0.0); }
                                var radial: vec3f = offset+contact*run;
                                var width: f32 = r0+dr*contact;
                                var depth2: f32 = width*width-dot(radial,radial);
                                if (depth2>=0.0) {
                                    chord = depth2;
                                    along = contact;
                                    side = radial;
                                }
                            }
                            var frontSpan: f32 = sqrt(chord);
                            var distanceAlong: f32 = axial+slope*along-frontSpan;
                            if (distanceAlong<0.0001) {
                                distanceAlong += 2.0*frontSpan;
                                if (distanceAlong<0.0001) { continue; }
                                frontSpan = -frontSpan;
                            }
                            var hit: f32 = distanceAlong/rayLen;
                            if (hit>=closest) { continue; }
                            closest = hit;
                            var outward: vec3f = normalize(-side-sight*frontSpan);
                            var normal: vec3f = rigDirection(outward,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
                            var lobe: f32 = 0.0;
                            if (node>=32) { lobe = smoothstep(0.61,0.99,mix(lo,hi,along)); }
                            sampleHit = vec4f(hit,f32(row),f32(node),lobe);
                            geometry = vec4f(normal,coverage);
                        }
                    }
                    if (volume<1.0 && a.z>0.0 && b.z>0.0) {
                        if (liveView) {
                            a = vec4f(a.xy/a.z,a.z,-a.w/(max(1.0,rigFov())*a.z));
                            b = vec4f(b.xy/b.z,b.z,-b.w/(max(1.0,rigFov())*b.z));
                        }
                        var axis: vec2f = b.xy-a.xy;
                        var along: f32 = clamp(dot(p-a.xy,axis)/max(dot(axis,axis),0.00000001),0.0,1.0);
                        var stalk: vec4f = mix(a,b,along);
                        var delta: vec2f = p-stalk.xy;
                        var len: f32 = length(delta);
                        var lobe: f32 = 0.0;
                        if (node>=32) { lobe = smoothstep(0.61,0.99,along); }
                        var r: f32 = stalk.w*(1.0+0.691*lobe);
                        var aa: f32 = min(0.0041,0.761*px+0.0017*abs(uniforms.focus-stalk.z*0.31));
                        var h: f32 = sqrt(max(0.0,r*r-len*len));
                        var hit: f32 = stalk.z*(1.0-h);
                        var coverage: f32 = 1.0-smoothstep(r-aa,r+aa,len);
                        if (hit>=rear.x) { coverage = 0.0; }
                        var opacity: f32 = mix(coverage,geometry.w,volume);
                        if (coverage>=0.001) {
                            var roundHit: vec4f = vec4f(hit,f32(row),f32(node),lobe);
                            var profile: vec3f = vec3f(delta,h)/max(r,0.00001);
                            if (liveView) { profile.z = -profile.z; }
                            if (geometry.w>0.0) {
                                sampleHit.x = mix(hit,sampleHit.x,volume);
                                sampleHit.w = mix(lobe,sampleHit.w,volume);
                                profile = mix(profile,geometry.xyz,volume);
                            } else {
                                sampleHit = roundHit;
                            }
                            geometry = vec4f(profile,opacity);
                        } else {
                            geometry.w *= volume;
                        }
                    }
                    if (geometry.w<0.001) { continue; }
                    if (sampleHit.x<front.x) {
                        rear = front;
                        behind = shape;
                        front = sampleHit;
                        shape = geometry;
                    } else {
                        rear = sampleHit;
                        behind = geometry;
                    }
                }
            }
        }
    }
    if (shape.w==0.0) { return back; }
    var ground: vec4f = back;
    if (shape.w<1.0 && behind.w>0.0) { ground = polyp(back,p,cam,t,rear,behind,volume); }
    return polyp(ground,p,cam,t,front,shape,volume);
}
// The sand takes the same refracted sun as the branching coral. Trace
// its relief in world space so a tilt down can pass between the beds.
fn sandRise(q: vec2f) -> f32 {
    var bank: f32 = noise2(q*1.73);
    var furrow: f32 = 0.5+0.5*cos(42.0*q.y+17.0*q.x+6.5*noise2(q*2.1));
    return 0.22*bank+0.023*furrow+0.074*noise2(q*6.81);
}

// The branching colonies grow on a limestone sill above the sand.
fn terrace(q: vec2f, root: vec2f) -> f32 {
    var d: f32 = abs(q.y-root.y-1.38+0.084*sin(2.8*q.x));
    var edge: f32 = 1.0-smoothstep(4.1,5.34,abs(q.x));
    var plinth: f32 = 1.0-smoothstep(0.14,0.96,d);
    return sandRise(q)+edge*plinth*(0.49+0.16*noise2(q*4.71));
}

fn seabed(back: vec4f, eye: vec3f, ray: vec3f, cam: vec2f, activeBed: f32, t: f32) -> vec4f {
    if (ray.y>=-0.001 || activeBed<=0.0) { return back; }
    var origin: vec3f = eye+vec3f(cam.x,cam.y,0.643*uniforms.approach);
    var fall: f32 = max(0.11,1.612+origin.y);
    var along: f32 = -fall/ray.y;
    if (along*length(ray)>21.0) { return back; }
    var base: vec2f = vec2f(cam.x,0.643*uniforms.approach);
    var strength: f32 = smoothstep(0.12,1.02,fall);
    along = max(0.0,(0.98*strength-fall)/ray.y);
    for (var j: i32 = 0; j<14; j++) {
        var xy: vec2f = origin.xz+along*ray.xz;
        var gap: f32 = fall+along*ray.y-terrace(xy,base)*strength;
        if (abs(gap)<0.001) { break; }
        var slope: f32 = 0.29;
        if (abs(xy.y-base.y-1.38)<1.11) { slope = 1.18; }
        along += gap/(-ray.y+slope*length(ray.xz));
    }
    if (along>=back.a || along<=0.0) { return back; }
    var hit: vec3f = origin+ray*along;
    var uv: vec2f = hit.xz;
    var height: f32 = terrace(uv,base);
    var normal: vec3f = normalize(vec3f(height-terrace(uv+vec2f(0.013,0.0),base),0.022,height-terrace(uv+vec2f(0.0,0.013),base)));
    var solar: f32 = 3.456-hit.y;
    var caustic: f32 = min(3.7,causticAt(uv+solar*slopeSun(),solar));
    var facing: f32 = max(0.0,dot(normal,subSun()));
    var silt: f32 = 0.28+0.38*noise2(uv*29.0)+0.49*noise2(uv*147.0);
    var pools: f32 = smoothstep(0.36,0.72,noise2(uv*2.9)+0.17*noise2(uv*13.1));
    var silica: vec3f = mix(vec3f(0.006,0.062,0.097),vec3f(0.014,0.152,0.168),pools);
    var light: vec3f = silica*silt*(0.165+facing*(0.14+0.84*caustic))*(0.19+uniforms.sunlight);
    // Star polyps dot the sheltered hollows. The rings pulse outwards
    // in phase with the luminous tips higher on the reef.
    for (var i: i32 = 0; i<2; i++) {
        var k: f32 = f32(i);
        var tile: vec2f = spin(uv,0.79*k)*(6.9+9.8*k);
        var cell: vec2f = floor(tile);
        var seed: f32 = hashCell(vec2i(cell+vec2f(79.0,102.0*k)));
        if (seed<0.57) { continue; }
        var d: vec2f = fract(tile)-vec2f(0.5)+0.25*(vec2f(seed,hashCell(vec2i(cell)))-vec2f(0.5));
        var r: f32 = length(d)/(0.123+0.249*seed);
        if (r>1.12) { continue; }
        var turn: f32 = atan2(d.y,d.x+0.000001);
        var petal: f32 = 0.5+0.5*cos((13.0+floor(9.0*seed))*turn+3.8*r+0.67*sin(2.0*t+seed*15.0));
        var tip: f32 = 0.73+0.18*sin(7.0*turn+14.0*seed)+0.12*petal;
        var glow: f32 = exp(-370.0*square(r-tip))*petal+0.73*exp(-201.0*square(r-0.19));
        var beat: f32 = 0.56+0.44*sin(seed*51.0+3.0*t-4.1*r);
        var pigment: vec3f = mix(vec3f(0.029,0.49,0.72),vec3f(1.0,0.098,0.031),smoothstep(0.73,0.87,seed));
        light *= 0.41+0.59*smoothstep(0.52,1.06,r);
        light += pigment*uniforms.coral*(0.055*petal*smoothstep(-1.0,-0.3,-r)+glow*(0.09+0.81*beat));
    }
    var range: f32 = along*length(ray);
    light = mix(light,vec3f(0.002,0.015,0.047),smoothstep(2.3,10.0,range));
    var opacity: f32 = activeBed*(1.0-smoothstep(8.0,14.0,range));
    return vec4f(mix(back.rgb,light,opacity),mix(back.a,along,opacity));
}

// Round each planted bank at its ends. Both sides of the perimeter
// meet at a tangent, with the authored frond spacing across the front.
fn bankHit(eye: vec3f, ray: vec3f, z: f32, side: f32) -> vec4f {
    var radius: f32 = 0.519*z;
    var span: f32 = max(1.24,0.5*uniforms.resolution.x/uniforms.resolution.y+0.019);
    var straight: f32 = span*z;
    var along: f32 = -1.0;
    var arc: f32 = 0.0;
    var across: f32 = 0.0;
    var face: f32 = side*sign(ray.z);
    var first: f32 = (face*radius-eye.z)/rigDivide(ray.z);
    var x: f32 = eye.x+ray.x*first;
    if (abs(x)<=straight && abs(ray.z)>0.00001) {
        along = first;
        arc = x/z;
        if (face<0.0) { arc = 2.0*span+1.6304866-x/z; }
        across = abs(ray.z);
    } else {
        var m: f32 = dot(ray.xz,ray.xz);
        if (m<=0.000001) { return vec4f(0.0); }
        for (var j: i32 = 0; j<2; j++) {
            var endSign: f32 = 2.0*f32(j)-1.0;
            var rel: vec2f = eye.xz-vec2f(straight*endSign,0.0);
            var b: f32 = dot(rel,ray.xz);
            var discr: f32 = b*b-m*(dot(rel,rel)-radius*radius);
            if (discr<=0.0) { continue; }
            var root: f32 = sqrt(discr);
            var a: f32 = (side*root-b)/m;
            var at: vec2f = rel+a*ray.xz;
            if (endSign*at.x<0.0) { continue; }
            along = a;
            across = root/radius;
            arc = endSign*(span+0.519*atan2(abs(at.x),at.y));
        }
    }
    if (along<=0.0) { return vec4f(0.0); }
    var opacity: f32 = smoothstep(0.005,0.095,across/length(ray))*smoothstep(0.021,0.159,along*length(ray));
    // Stagger a short break in each colony at the rear join.
    var split: f32 = -span-1.6304866+0.17*(z-2.5);
    var period: f32 = 4.0*span+3.2609732;
    if (arc<split) { arc += period; }
    if (arc>split+period) { arc -= period; }
    opacity *= smoothstep(0.0,0.095,min(arc-split,split+period-arc));
    return vec4f(arc,(eye.y+along*ray.y)/z-0.081,along,opacity);
}

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = centered(pixel);
    var t: f32 = 6.2831853*fract(uniforms.time);
    var cam: vec2f = eyeShift();
    var px: f32 = max(1.0/uniforms.resolution.y,1.16/uniforms.resolution.x);
    var col: vec4f = textureLoad(sceneTex,vec2i(pixel),0);
    var eye: vec3f = rigEye();
    var ray: vec3f = rigRay(p);
    var unitRay: vec3f = normalize(ray);
    var away: f32 = 0.0;
    if (rigChanged()) {
        var standard: vec3f = vec3f(p+vec2f(0.0,0.081),0.519);
        away = smoothstep(0.001,0.5,length(eye)+length(ray-standard));
        col = seabed(col,eye,ray,cam,away,t);
    }
    // Traverse the far bank from outside in and the near bank in
    // reverse. Only the front planting is visible in the original shot.
    for (var layer: i32 = 0; layer<8; layer++) {
        var k: f32 = f32(layer);
        var signHit: f32 = 1.0;
        if (layer>=4) {
            if (!rigChanged()) { break; }
            signHit = -1.0;
            k = 7.0-k;
        }
        var z: f32 = 3.45-0.61*k;
        var bed: vec4f = vec4f(p,z,1.0);
        if (rigChanged()) {
            bed = bankHit(eye,ray,z,signHit);
            if (bed.w<=0.0 || bed.z>=col.a) { continue; }
        }
        var x: f32 = bed.x+cam.x/z;
        var h: f32 = bed.y+0.49+0.066*k+0.36*cam.y/z;
        h -= 0.17*smoothstep(0.33,0.94,abs(bed.x));
        if (h>0.384) { continue; }
        h -= 0.114*noise2(vec2f(x*5.1,k*13.0));
        if (h>0.27) { continue; }
        var under: vec4f = col;
        var drift: f32 = 0.4*sin(8.0*h+t*2.0+x*9.0)+0.27*sin(13.0*h+t+11.7*x)+0.61*(uniforms.tide-0.5);
        var zoom: f32 = 28.0-5.1*k;
        var g: f32 = (x+drift*h)*zoom;
        var base: f32 = floor(g);
        var cover: f32 = 1.0-smoothstep(-0.012,0.016,h);
        var cold: vec3f = vec3f(0.002,0.028,0.044)*(1.0-0.28*k);
        // At a grazing angle the source silhouettes read like long,
        // dark strips. Ground the colonies in irregular patches of
        // encrusted stone lit through the same moving surface.
        if (away>0.0 && h<0.038) {
            var root: vec3f = eye+ray*bed.z;
            var wall: vec2f = vec2f(x*z,root.y);
            var mass: f32 = noise2(wall*4.5+vec2f(k*30.0,0.0));
            var pores: f32 = noise2(wall*47.0);
            var nodule: f32 = noise2(wall*11.0);
            var refuge: f32 = mass+0.61*nodule+0.32*pores;
            var shadow: f32 = smoothstep(0.49,1.19,refuge+0.31*smoothstep(-0.071,0.014,h));
            var depthY: f32 = 1.758-root.y-cam.y;
            var tile: vec2f = root.xz+vec2f(cam.x,0.643*uniforms.approach)+depthY*slopeSun();
            var flux: f32 = min(4.3,causticAt(tile,depthY));
            var stone: vec3f = mix(vec3f(0.061,0.018,0.033),vec3f(0.003,0.083,0.114),mass);
            stone *= (0.096+0.61*flux)*(0.25+uniforms.sunlight)*(0.12+0.91*nodule)*pores;
            var speck: f32 = smoothstep(0.68,0.89,pores)*smoothstep(0.43,0.8,nodule);
            stone += vec3f(0.42,0.093,0.047)*uniforms.coral*speck*square(sin(2.0*t+13.0*nodule));
            cold = mix(cold,stone,away);
            cover *= mix(1.0,0.35+0.65*shadow,away);
        }
        col = vec4f(mix(col.rgb,cold,cover),col.a);
        for (var j: i32 = -1; j<2; j++) {
            var id: f32 = base+f32(j);
            var seed: f32 = hashCell(vec2i(vec2f(id,k)));
            var b: f32 = hashCell(vec2i(vec2f(id+27.0,k)));
            var c: f32 = hashCell(vec2i(vec2f(id-44.0,k+89.0)));
            var size: f32 = (0.056+0.19*seed*seed)*(0.91-0.10*k);
            var u: f32 = h/size;
            var d: f32 = g-id-0.5+0.61*(b-0.5)+0.42*u*(c-0.5);
            if (abs(d)>0.94 || u < -0.34 || u > 1.24) { continue; }
            var w: f32 = 0.103-0.074*u;
            var body: f32 = 1.0-smoothstep(w-0.024,w+0.045,abs(d));
            var stem: f32 = body*(1.0-smoothstep(0.96,1.025,u));
            var thickness: f32 = 0.35+0.63*seed;
            var v: f32 = u-abs(d)*(0.49+0.22*c);
            var leaves: f32 = v*(7.0+8.0*b);
            var lobes: f32 = abs(fract(leaves+0.38*step(0.0,d))-0.5);
            var span: f32 = (0.13+0.58*b)*sqrt(max(0.0,1.0-square(v*2.0-0.80)));
            var width: f32 = 0.13+0.09*sin(leaves);
            var branch: f32 = (1.0-smoothstep(width,width+0.13,lobes))*(1.0-smoothstep(span*0.48,span+0.054,abs(d)));
            branch *= smoothstep(-0.15,0.15,v)*(1.0-smoothstep(0.73,0.92,v));
            var opacity: f32 = max(stem,branch)*smoothstep(-0.32,-0.03,u)*(1.0-0.35*k/3.0);
            var pigment: vec3f = mix(vec3f(0.005,0.132,0.149),vec3f(0.13,0.015,0.061),smoothstep(0.53,0.81,b));
            var tissue: vec3f = pigment*(0.16+0.88*u)*thickness*(0.35+0.62*branch)*(1.0-0.21*k);
            // The brighter side of the plume faces the opening overhead.
            var rim: f32 = exp(-49.0*abs(d-w*0.69))*smoothstep(-0.12,0.64,u);
            tissue += vec3f(0.039,0.182,0.185)*rim*(0.29+0.69*uniforms.sunlight);
            col = vec4f(mix(col.rgb,tissue,opacity),col.a);
            var ember: vec3f = mix(vec3f(0.084,0.78,0.93),vec3f(1.63,0.16,0.046),smoothstep(0.31,0.64,c));
            var flame: f32 = uniforms.coral*(0.035+0.96*square(sin(13.0*seed+2.0*t)))*b;
            var distanceTip: f32 = length(vec2f(d,(u-1.0)*size*zoom));
            var tip: f32 = 1.0-smoothstep(0.015,0.067+0.07*b,distanceTip);
            var sparks: f32 = branch*square(smoothstep(0.03,0.52,abs(d)));
            var glow: f32 = tip+0.24*exp(-8.0*distanceTip)+0.61*sparks;
            // Pin lights fold around the stem, firing in waves from root
            // to tip. Backlit lobes glow through the nearer forest.
            var wave: f32 = 0.5+0.5*cos(8.2*u-4.0*t+2.2*x+5.0*seed);
            var impulse: f32 = square(square(wave));
            var bud: f32 = exp(-square((abs(d)-0.76*span)/0.10)-square(lobes/0.17));
            var fade: f32 = smoothstep(0.08,0.24,v)*(1.0-smoothstep(0.64,0.86,v));
            var flare: f32 = (0.85*bud+0.11*branch)*fade*(0.091+1.02*impulse);
            var spores: vec3f = mix(vec3f(0.063,0.55,0.72),vec3f(1.06,0.177,0.11),smoothstep(0.24,0.61,c));
            col = vec4f(col.rgb+ember*flame*glow+spores*uniforms.coral*flare*(0.66+0.23*b),col.a);
            cover = max(cover,opacity);
        }
        if (rigChanged()) {
            var range: f32 = bed.z*length(ray);
            var support: f32 = bed.w*(1.0-away*(1.0-smoothstep(-0.19,-0.032,h)));
            support *= 1.0-smoothstep(5.0,12.0,range);
            col = mix(under,col,support);
            cover *= support;
        }
        if (cover>0.57) { col.a = bed.z; }
    }
    col = reef(col,p,cam,px,t);
    if (uniforms.particles>0.0) {
        // Additional curtains of drifting snow fill the oblique
        // views. Fade at glancing angles before the projected pitch
        // collapses, and test the true distance against the reef.
        for (var i: i32 = 0; i<42; i++) {
            var k: f32 = f32(i);
            var weight: f32 = 1.0;
            var flakes: vec3f = ray;
            var start: vec3f = eye;
            var sheet: f32 = 0.0;
            if (i>=14) {
                if (!rigChanged() || abs(unitRay.z)>=0.46) { break; }
                k -= 14.0;
                sheet = 43.0;
                weight = away*(1.0-smoothstep(0.09,0.46,abs(unitRay.z)));
                flakes = ray.zyx;
                start = eye.zyx;
                var sideBlend: f32 = smoothstep(-0.18,0.18,abs(unitRay.y)-abs(unitRay.x));
                if (i>=28) {
                    k -= 14.0;
                    weight *= sideBlend;
                    flakes = ray.xzy;
                    start = eye.xzy;
                    sheet = 81.0;
                } else { weight *= 1.0-sideBlend; }
            } else if (rigChanged()) {
                weight = mix(1.0,smoothstep(0.09,0.46,abs(unitRay.z)),away);
            }
            var z: f32 = 0.92+0.34*k+0.058*k*k;
            var point: vec2f = p*z+cam;
            if (rigChanged()) {
                if (weight<=0.0) { continue; }
                var depth: f32 = (sign(flakes.z)*z*0.519-start.z)/rigDivide(flakes.z);
                if (depth<=0.01 || depth>=col.a) { continue; }
                point = start.xy+flakes.xy*depth-vec2f(0.0,0.081*z)+cam;
                z = depth;
            }
            if (z>=col.a) { break; }
            k += sheet;
            var pitch: f32 = 0.37+0.11*sin(k*4.6);
            var drift: vec2f = vec2f(0.24*sin(t+0.53*k+point.y),0.36*cos(2.0*t+point.x+k));
            var grid: vec2f = (point+drift)/pitch;
            var id: vec2f = floor(grid)+vec2f(730.0*k,51.0*k);
            var seed: f32 = hashCell(vec2i(id));
            if (seed>uniforms.particles*0.39) { continue; }
            var a: f32 = hashCell(vec2i(id+vec2f(72.0,8.0)));
            var b: f32 = hashCell(vec2i(id+vec2f(13.0,37.0)));
            var delta: vec2f = (fract(grid)-vec2f(0.5)-0.61*(vec2f(a,b)-vec2f(0.5)))*pitch;
            var d2: f32 = dot(delta,delta);
            var body: f32 = 0.0028+0.0055*pow(a,7.0);
            var blur: f32 = 0.0018*abs(z-8.0*uniforms.focus);
            var area: f32 = min(square(body)+square(blur)+square(px*z*0.53),square(0.074*pitch));
            var r: f32 = d2/area;
            var areaRate: f32 = square(body)/area;
            var sparkle: f32 = areaRate*(exp(-r)+0.08*exp(-0.19*r));
            var tint: vec3f = mix(vec3f(0.3,0.81,1.0),vec3f(1.0,0.48,0.12),smoothstep(0.83,0.95,b));
            col = vec4f(col.rgb+tint*(1.0-smoothstep(uniforms.particles*0.28,uniforms.particles*0.39,seed))*weight*sparkle*(0.28+1.45*square(sin(2.0*t+33.0*b))),col.a);
        }
    }
    return col;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
