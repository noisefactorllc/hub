// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;
@group(0) @binding(2) var waveTex: texture_2d<f32>;
@group(0) @binding(3) var rootTex: texture_2d<f32>;
@group(0) @binding(4) var stemTex: texture_2d<f32>;
@group(0) @binding(5) var boxTex: texture_2d<f32>;
@group(0) @binding(6) var tileTex: texture_2d<f32>;
@group(0) @binding(7) var shadeTex: texture_2d<f32>;
@group(0) @binding(8) var schoolTex: texture_2d<f32>;
@group(0) @binding(9) var fluxTex: texture_2d<f32>;
@group(0) @binding(10) var raysTex: texture_2d<f32>;
@group(0) @binding(11) var crestTex: texture_2d<f32>;
@group(0) @binding(12) var cellTex: texture_2d<f32>;

@group(0) @binding(13) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(14) var<uniform> viewTanHalfFov: f32;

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

fn waveLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(waveTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(waveTex,a,0),textureLoad(waveTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(waveTex,a+vec2i(0,1),0),textureLoad(waveTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

fn bedLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(bedTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(bedTex,a,0),textureLoad(bedTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(bedTex,a+vec2i(0,1),0),textureLoad(bedTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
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

fn raysLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(raysTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(raysTex,a,0),textureLoad(raysTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(raysTex,a+vec2i(0,1),0),textureLoad(raysTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

fn shadeLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(shadeTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(shadeTex,a,0),textureLoad(shadeTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(shadeTex,a+vec2i(0,1),0),textureLoad(shadeTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

fn rigBlend() -> f32 {
    // Ease from the authored reef to the extended bed as the
    // camera departs the rail. Keep the first touch continuous.
    var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var shift: f32 = 0.2*length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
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

fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bend(z: f32) -> f32 {
    var p: f32 = z*0.3490658504;
    return 0.303*sin(p)+0.188*cos(2.0*p+1.34)+0.043*sin(5.0*p);
}
fn rail() -> vec3f {
    var z: f32 = 18.0*fract(uniforms.travel);
    return vec3f(bend(z)+(uniforms.drift-0.5)*0.93,1.837+1.13*(uniforms.altitude-0.5),z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return rail(); }
    return rigOrigin(rail(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.32);
}
fn sight(uv: vec2f) -> vec3f {
    var aspect: f32 = uniforms.resolution.x/uniforms.resolution.y;
    var slope: vec2f = (uv-vec2f(0.5))*vec2f(aspect,1.0)*1.029*max(1.0,min(1.71,1.22/aspect));
    if (rigChanged()) { slope *= rigFov(); }
    var eye: vec3f = rail();
    return normalize(vec3f(turn(slope,0.019*sin(phase()+0.84))+vec2f((bend(eye.z+5.8)-eye.x)*0.147,-0.086+0.187*(1.84-eye.y)),1.0));
}
fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    var q: vec2f = p;
    var r: f32 = repY;
    for (var i: i32 = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2f(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

fn bedAt(p: vec2f) -> vec4f {
    if (!rigChanged() || abs(p.x)<=4.8) { return bedLinear(vec2f(clamp(0.5+p.x/9.6,0.001,0.999),(fract(p.y/18.0)*1080.0+1.0)/1082.0)); }
    return bedLinear(vec2f(clamp(1.0-abs(wrapMod(0.5+p.x/9.6,2.0)-1.0),0.001,0.999),(fract(p.y/18.0)*1080.0+1.0)/1082.0));
}

// Traverse the conservative height envelope first. Only occupied
// sections need sub-texel tests against individual corallites.
fn terrain(eye: vec3f, ray: vec3f) -> f32 {
    var v: vec2f = ray.xz*5.0;
    var dir: vec2f = step(vec2f(0.0),v);
    var delta: vec2f = vec2f(1.0)/max(abs(v),vec2f(0.000001));
    var slope: vec2f = dir*2.0-vec2f(1.0);
    var d: f32 = 0.15;
    var origin: vec2f = vec2f(24.0,0.0)+eye.xz*5.0+d*v;
    var cell: vec2f = floor(origin);
    var edge: vec2f = vec2f(d)+abs(dir-fract(origin))*delta;
    var speed: vec2f = 12.0*v;
    var stepT: vec2f = delta/12.0;
    var crossRate: f32 = speed.x*speed.y;
    for (var j: i32 = 0; j<119; j++) {
        if (d>14.1 || (eye.y+d*ray.y>2.55 && ray.y>=0.0) || (!rigChanged() && (cell.x<0.0 || cell.x>=48.0))) { break; }
        var endT: f32 = min(edge.x,edge.y);
        var index: vec2i = vec2i(i32(cell.x),(i32(cell.y)%90+90)%90);
        var strip: i32 = (index.x%96+96)%96;
        index.x = min(strip,95-strip);
        var peak: f32 = textureLoad(crestTex,index,0).x;
        if (min(d*ray.y,endT*ray.y)+eye.y <= peak+0.0001) {
            // On each bilinear patch the signed clearance is quadratic.
            // Find the ascending root even when both ends are in water.
            var pos: vec2f = (origin+v*(d-0.15)-cell)*12.0+vec2f(0.5);
            var ij: vec2f = floor(pos);
            var nextD: vec2f = vec2f(d)+abs(dir-fract(pos))*stepT;
            var inner: f32 = d;
            for (var k: i32 = 0; k<27; k++) {
                var at: vec2i = index*12+vec2i(ij);
                if (strip>=48) { at.x = index.x*12+12-i32(ij.x); }
                var coeff: vec4f = textureLoad(cellTex,at,0);
                if (strip>=48) { coeff = vec4f(coeff.x+coeff.y,-coeff.y,coeff.z+coeff.w,-coeff.w); }
                var stop: f32 = min(endT,min(nextD.x,nextD.y));
                var f: vec2f = pos+(inner-d)*speed-ij;
                var c: f32 = coeff.x+dot(coeff.yz,f)+coeff.w*f.x*f.y-(eye.y+inner*ray.y);
                if (c>=0.0) { return inner; }
                var b: f32 = dot(coeff.yz+coeff.w*f.yx,speed)-ray.y;
                var a: f32 = coeff.w*crossRate;
                var det: f32 = b*b-4.0*a*c;
                if (det>=0.0 && (b>0.0 || a>0.0)) {
                    var root: f32 = 0.0;
                    if (b<0.0) { root=(sqrt(det)-b)/(2.0*a); }
                    else { root=-2.0*c/(b+sqrt(det)); }
                    if (root<=stop-inner) { return inner+root; }
                }
                if (stop>=endT) { break; }
                if (nextD.x<nextD.y) { nextD.x+=stepT.x; ij.x+=slope.x; }
                else { nextD.y+=stepT.y; ij.y+=slope.y; }
                inner=stop;
            }
        }
        if (edge.x<edge.y) { edge.x+=delta.x; cell.x+=slope.x; }
        else { edge.y+=delta.y; cell.y+=slope.y; }
        d = endT;
    }
    return 24.0;
}
// The closest visible joint or shaft is selected in physical depth.
// Test in the ray's normal plane before solving the cylinder entry.
fn garden(eye: vec3f, ray: vec3f, uv: vec2f, d: f32) -> vec4f {
    var best: vec4f = vec4f(d,-1.0,0.0,0.0);
    var localRay: vec3f = sight(uv);
    var q: vec2f = localRay.xy/localRay.z;
    // The same colony can appear ahead of and behind the swimmer.
    // Trace the preceding period against the same cached branches.
    for (var bank: i32 = 0; bank<2; bank++) {
        if (bank>0 && (!rigChanged() || ray.z*best.x>=0.0)) { break; }
        var origin: vec3f = eye+vec3f(0.0,0.0,18.0*f32(bank));
        var bits: vec4f = textureLoad(tileTex,vec2i(uv*vec2f(192.0,112.0))+vec2i(0,112*bank),0);
        for (var group: i32 = 0; group<4; group++) {
            var mask: u32 = u32(bits[group]);
            for (var n: i32 = 0; n<24; n++) {
                if (mask==0u) { break; }
                var first: u32 = mask&(~mask+1u);
                var i: i32 = group*24+i32(bitcast<u32>(f32(first))>>23u)-127;
                mask = mask&(mask-1u);
                var base: vec4f = textureLoad(rootTex,vec2i(0,i),0);
                if (base.z-origin.z>max(0.0,ray.z*best.x)+1.61*base.w || base.z-origin.z<min(0.0,ray.z*best.x)-1.61*base.w) { continue; }
                var kind: f32 = textureLoad(rootTex,vec2i(1,i),0).z;
                for (var arm: i32 = 0; arm<12; arm++) {
                    var box: vec4f = textureLoad(boxTex,vec2i(arm,i+96*bank),0);
                    if (q.x<box.x || q.x>box.z || q.y<box.y || q.y>box.w) { continue; }
                    for (var j: i32 = 0; j<8; j++) {
                        var ix: i32 = 16*arm+2*j;
                        var a: vec4f = textureLoad(stemTex,vec2i(ix,i),0);
                        var b: vec3f = textureLoad(stemTex,vec2i(ix+1,i),0).xyz;
                        if (kind<0.235 && arm>0) {
                            var tilt: vec2f = (textureLoad(rootTex,vec2i(1,i),0).xy-vec2f(0.5))*0.243;
                            var local: vec3f = origin-b;
                            local.y = (local.y-dot(local.xz,tilt))*7.56;
                            var r: vec3f = vec3f(ray.x,(ray.y-dot(ray.xz,tilt))*7.56,ray.z);
                            var dotR: f32 = dot(r,r);
                            var t: f32 = -dot(local,r)/dotR;
                            var closest: vec3f = local+r*t;
                            var delta: f32 = a.w*a.w-dot(closest,closest);
                            if (delta>0.0) {
                                var hit: f32 = t-sqrt(delta/dotR);
                                if (hit>0.0 && hit<best.x) { best = vec4f(hit,f32(i+96*bank),f32(ix),1.0); }
                            }
                            break;
                        }
                        var v: vec3f = b-a.xyz;
                        var w: vec3f = a.xyz-origin;
                        var va: vec3f = v-dot(v,ray)*ray;
                        var wa: vec3f = w-dot(w,ray)*ray;
                        var side: f32 = max(0.0000000001,dot(va,va));
                        var extension: f32 = -dot(wa,va)/side;
                        var s: f32 = sat(extension);
                        var gap: vec3f = wa+va*s;
                        var disc: f32 = a.w*a.w-dot(gap,gap);
                        if (disc>0.0) {
                            var chord: f32 = disc+side*sq(extension-s);
                            var u: f32 = sat(extension-dot(ray,v)*sqrt(chord/(side*max(0.0000000001,dot(v,v)))));
                            var dx: vec3f = wa+va*u;
                            var h: f32 = dot(ray,w+v*u)-sqrt(max(0.0,a.w*a.w-dot(dx,dx)));
                            if (h>0.0 && h<best.x) { best = vec4f(h,f32(i+96*bank),f32(ix),u); }
                        }
                        if (kind<0.394 && arm>0) { break; }
                    }
                }
            }
        }
    }
    return best;
}

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
fn airSun() -> vec3f { return normalize(vec3f(0.527,0.807,1.0)); }
fn sunlight() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75); }
fn slopeSun() -> vec2f { return sunlight().xz/sunlight().y; }
fn seaUV(p: vec2f) -> vec2f {
    return (fract(p/vec2f(6.0,9.0))*vec2f(384.0,576.0)+vec2f(1.0))/vec2f(386.0,578.0);
}

fn waveAt(p: vec2f) -> vec4f { return waveLinear(seaUV(p)); }

fn causticAt(p: vec2f, depth: f32) -> f32 {
    var uv: vec2f = (fract(p/vec2f(6.0,9.0))*vec2f(192.0,288.0)+vec2f(1.0))/vec2f(194.0,290.0);
    var flux: vec2f = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.38,3.20,depth));
}

// Search across the visible displacement interval before refining the
// first crossing. A nearer crest can hide the underside of the next one.
fn seaHit(eye: vec3f, ray: vec3f, startD: f32) -> f32 {
    if (ray.y<0.035 && eye.y<2.5) { return 25.0; }
    var extent: f32 = 0.308*(0.48+0.82*uniforms.surface);
    var nearD: f32 = max(0.0,(3.456-extent-eye.y)/max(0.0001,ray.y));
    var farD: f32 = min(14.1,(3.456+extent-eye.y)/max(0.0001,ray.y));
    if (ray.y<0.0001) {
        if (eye.y<3.456-extent) { return 25.0; }
        nearD = 0.0;
        farD = min(14.1,(eye.y-3.456+extent)/max(-ray.y,0.0001));
    }
    if (startD>0.0) { nearD = max(nearD,startD); }
    if (nearD>farD) { return 25.0; }
    var a: f32 = nearD;
    var b: f32 = nearD;
    var found: bool = false;
    // The swell spectrum bounds curvature even at maximum surface height.
    // Limit each advance by the local slope and worst intervening crest.
    for (var j: i32 = 0; j<192; j++) {
        var p: vec3f = eye+ray*b;
        var g: vec3f = waveAt(p.xz).xyz;
        var gap: f32 = 3.456+g.x-p.y;
        if (gap<0.0) { found = true; break; }
        if (b>=farD) { break; }
        var closing: f32 = ray.y-dot(g.yz,ray.xz);
        var reach: f32 = (sqrt(closing*closing+21.4*max(0.0,gap-0.0014))-closing)/10.7;
        a = b;
        b = min(farD,b+max(0.0032,reach));
    }
    if (!found) { return 25.0; }
    for (var j: i32 = 0; j<6; j++) {
        var mid: f32 = (a+b)*0.5;
        var p: vec3f = eye+ray*mid;
        if (p.y>3.456+waveAt(p.xz).x) { b = mid; } else { a = mid; }
    }
    return 0.5*(a+b);
}

fn seaColor(ray: vec3f) -> vec3f {
    var sun: f32 = sat(dot(ray,sunlight()));
    return vec3f(0.002,0.171,0.333)*(0.38+0.87*sat(2.6*ray.y+0.39))+vec3f(0.0041,0.12,0.168)*uniforms.sunbeams*pow(sun,5.0);
}

fn seaRoof(p: vec3f, ray: vec3f, reach: f32) -> vec3f {
    var g: vec4f = waveAt(p.xz);
    // Capillary normals modulate the short glints. The longer slopes
    // determine refraction, total internal reflection and the contact point.
    var cap: vec4f = waveAt(p.xz*4.0+vec2f(0.131,-0.074));
    var micro: vec4f = waveAt(p.xz*11.0+vec2f(1.18,0.057));
    var grazing: f32 = smoothstep(0.14,0.57,ray.y);
    var slope: vec2f = g.yz+0.436*cap.yz+(0.181+0.18*grazing)*micro.yz;
    var aperture: f32 = 0.0;
    if (rigChanged()) {
        // Filter capillary slopes that fall inside one projected pixel.
        var footprint: f32 = reach*1.029*rigFov()*clamp(1.22*uniforms.resolution.y/uniforms.resolution.x,1.0,1.71)/(uniforms.resolution.y*max(0.14,ray.y));
        var moved: f32 = rigBlend()*smoothstep(0.19,0.55,ray.y);
        var small: f32 = smoothstep(0.002,0.021,footprint);
        var medium: f32 = smoothstep(0.011,0.049,footprint);
        slope -= moved*(0.436*medium*cap.yz+(0.181+0.18*grazing)*small*micro.yz);
        aperture = moved*length(vec2f(0.17*small,0.21*medium));
    }
    var down: vec3f = normalize(vec3f(slope.x,-1.0,slope.y));
    var reflection: vec3f = reflect(ray,down);
    var back: f32 = sat(-dot(down,ray));
    var c2: f32 = 1.0-1.7777778*(1.0-back*back);
    var outRay: vec3f = refract(ray,down,1.3333333);
    var skyView: f32 = smoothstep(-0.013,0.047,c2);
    var ca: f32 = sqrt(max(0.0,c2));
    if (aperture>0.0) {
        // Average the critical-angle transition over the unresolved slopes.
        skyView = smoothstep(-0.013-aperture,0.047+aperture,c2);
        ca = sqrt(sat(0.5*(c2+sqrt(c2*c2+aperture*aperture))));
    }
    var fresnel: f32 = 0.0204+0.9796*pow(1.0-ca,5.0);
    var shine: f32 = sat(dot(outRay,airSun()));
    var zenith: f32 = sat(outRay.y);
    var incoming: vec3f = mix(vec3f(0.57,0.657,0.716),vec3f(0.157,0.352,0.58),zenith);
    incoming += vec3f(1.03,0.94,0.81)*(0.58*pow(shine,34.0)+3.6*pow(shine,580.0));
    var band: f32 = 0.076+0.89*sat(-reflection.y);
    var d: f32 = min(18.0,p.y/max(0.057,-reflection.y));
    var receiver: vec3f = p+d*reflection;
    var field: f32 = causticAt(receiver.xz+3.456*slopeSun(),3.456);
    var channel: f32 = 1.0-smoothstep(0.61,2.27,abs(receiver.x-bend(receiver.z)));
    var returns: vec3f = mix(vec3f(0.018,0.073,0.096),vec3f(0.173,0.256,0.257),channel*band)*(0.41+0.49*field);
    returns = mix(returns,seaColor(reflection),smoothstep(4.0,16.0,d));
    var sheen: f32 = pow(sat(dot(ray,sunlight())),8.0);
    returns += vec3f(0.39,0.79,0.84)*(0.039+0.253*sheen)*sq(1.0-back);
    var sparkle: f32 = bell((8.6+3.7*grazing)*(dot(slope,ray.xz)+0.298));
    var glint: f32 = sat(dot(ray,normalize(vec3f(0.447,0.542,1.0))));
    returns += vec3f(0.94,0.92,0.83)*uniforms.sunbeams*(0.062+0.76*pow(glint,11.0))*sparkle*(0.41+1.49*cap.w);
    var flash: f32 = pow(sat(1.0-abs(dot(ray.xz,cap.yz)+0.131)),26.0);
    var caustic: f32 = pow(sat(0.5+dot(ray.xz,micro.yz)),4.0);
    returns += vec3f(0.73,0.847,0.931)*flash*caustic*(0.46+1.07*sheen);
    return mix(returns,incoming*(0.28+0.86*uniforms.sunbeams),skyView*(1.0-fresnel));
}
fn waterPath(rgb: vec3f, uv: vec2f, ray: vec3f, depth: f32) -> vec3f {
    var dist: f32 = depth*smoothstep(1.25,8.8,depth)*(1.31-0.89*uniforms.clarity);
    dist *= 1.0-0.81*smoothstep(0.124,0.317,ray.y);
    var trans: vec3f = exp(-dist*vec3f(0.185,0.134,0.121))*(1.0-smoothstep(10.1,14.1,depth));
    var sun: vec3f = sunlight();
    var light: vec4f = raysLinear(uv);
    var segment: vec4f = (vec4f(depth)-vec4f(0.0,1.875,4.3125,7.3125))/vec4f(1.875,2.4375,3.0,3.5625);
    var scatter: f32 = dot(light,clamp(segment,vec4f(0.0),vec4f(1.0)))*uniforms.sunbeams*(0.003+0.374*pow(sat(dot(ray,sun)),4.0));
    return rgb*trans+seaColor(ray)*(vec3f(1.0)-trans)+vec3f(0.5,0.79,0.85)*scatter;
}


fn shoal(eye: vec3f, ray: vec3f, depth: f32) -> vec4f {
    var fish: vec4f = vec4f(0.0,0.0,0.0,depth);
    for (var i: i32 = 0; i<12; i++) {
        var group: vec3f = textureLoad(schoolTex,vec2i(0,i*11),0).xyz-eye;
        // Use the preceding shoal period behind the swimmer, including groups split at the seam.
        if (ray.z<0.0 && group.z>2.0) { group.z -= 18.0; }
        var t: f32 = dot(group,ray);
        var ab: vec3f = group-ray*t;
        if (t<0.0 || t>fish.w+1.53 || dot(ab,ab)>2.21) { continue; }
        for (var j: i32 = 1; j<11; j++) {
            var pp: vec4f = textureLoad(schoolTex,vec2i(0,i*11+j),0);
            var rel: vec3f = pp.xyz-eye;
            if (ray.z<0.0 && rel.z>2.0) { rel.z -= 18.0; }
            var d: f32 = dot(rel,ray);
            var delta: vec3f = (ray*d-rel)/pp.w;
            if (d<0.61 || d>fish.w || dot(delta,delta)>2.51) { continue; }
            var ff: vec4f = textureLoad(schoolTex,vec2i(1,i*11+j),0);
            var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),ff.xyz));
            var up: vec3f = cross(ff.xyz,right);
            var q: vec3f = vec3f(dot(ff.xyz,delta),dot(up,delta),dot(right,delta));
            var v: vec3f = vec3f(dot(ff.xyz,ray),dot(up,ray),dot(right,ray));
            var axis: vec3f = vec3f(1.0,2.58,4.84);
            var line: vec3f = v*axis;
            var loc: vec3f = q-v*(dot(q*axis,line)/dot(line,line));
            var x: f32 = loc.x;
            var y: f32 = loc.y;
            var z: f32 = loc.z;
            var r: f32 = dot(loc*axis,loc*axis);
            var tail: f32 = abs(y)-(-x-0.64)*0.56;
            var fin: bool = x< -0.64 && x> -1.29-abs(y)*0.74 && tail<0.02 && abs(z)<0.22;
            if (r<1.0 || fin) {
                var h: f32 = sqrt(max(0.0,1.0-r));
                var body: vec3f = vec3f(0.021,0.201,0.331);
                if (ff.w>0.812) { body = vec3f(0.267,0.137,0.043); }
                var tint: vec3f = body*(0.13+0.65*h)+vec3f(0.126,0.183,0.191)*bell((y+0.16)*12.0)*h;
                if (sq(x-0.64)+sq(y-0.069)<0.006) { tint = vec3f(0.005); }
                tint *= 0.49+0.61*smoothstep(-0.17,0.19,-y)+0.14*cos(31.0*x);
                tint += vec3f(0.11,0.21,0.177)*bell(22.0*(y-0.13))*h;
                fish = vec4f(tint,d);
            }
        }
    }
    return fish;
}

// Individual silver bubbles rise through each shoal's depth interval.
// Their centers wander in world space, fading where they reach the roof.
fn bubbles(eye: vec3f, ray: vec3f, depth: f32) -> vec3f {
    if (ray.y< -0.26 || ray.y>0.75) { return vec3f(0.0); }
    var t: f32 = phase();
    var add: vec3f = vec3f(0.0);
    if (abs(ray.z)<0.00001) { return add; }
    var start: f32 = floor(eye.z/1.5)-1.0;
    if (ray.z<0.0) { start -= 5.0; }
    for (var k: i32 = 0; k<8; k++) {
        var layer: f32 = start+f32(k);
        var key: f32 = wrapMod(layer,12.0);
        var z: f32 = 1.5*layer+0.761;
        var d: f32 = (z-eye.z)/ray.z;
        if (d<0.48 || d>depth || d>9.0) { continue; }
        var at: vec2f = eye.xy+ray.xy*d;
        var g: f32 = 1.26*sin(2.49*key)+0.36*cos(t+key);
        var x: f32 = at.x-g+0.067*sin(at.y*4.65+t+key)+0.043*sin(7.17*at.y+key-2.0*t);
        var y: f32 = at.y-0.087*sin(key+3.0*t);
        if (abs(x)>0.392 || y<0.339 || y>3.493) { continue; }
        var fade: f32 = smoothstep(0.51,1.61,d)*(1.0-smoothstep(6.1,8.2,d))*smoothstep(0.61,1.42,y)*(1.0-smoothstep(3.0,3.44,y));
        var u: vec2f = vec2f(x,y)*9.0;
        var id: vec2f = floor(u);
        var seed: f32 = hashCell(vec2i(vec2f(id.x,key)));
        u.y -= 22.0*fract(fract(uniforms.time)+seed);
        id = floor(u);
        id.y = wrapMod(id.y,22.0)+22.0*key;
        var rnd: f32 = hashCell(vec2i(id));
        var local: vec2f = (fract(u)-vec2f(0.5)-0.534*vec2f(fract(83.0*rnd)-0.5,fract(121.0*rnd)-0.5))/9.0;
        var uSlope: f32 = 0.31155*cos(at.y*4.65+t+key)+0.30831*cos(7.17*at.y+key-2.0*t);
        local.x -= uSlope*local.y;
        var size: f32 = 0.0007+0.0043*sq(rnd);
        var blur: f32 = 0.00073*d+0.00032;
        var l: f32 = length(local);
        var halo: f32 = bell((l-size)/blur);
        var gleam: f32 = bell(length(local-vec2f(0.21,0.61)*size)/(0.61*size+blur));
        var shine: f32 = 0.193*halo+0.867*gleam+0.052*bell(l/(0.012+blur));
        add += vec3f(0.61,0.84,0.98)*shine*fade*sat(size*0.58/blur)*bell(x*9.47)*smoothstep(0.16,0.68,rnd);
    }
    return add;
}

fn papilla(u: vec2f, count: f32) -> vec3f {
    var p: vec2f = u*count+vec2f(0.13*sin(26.0*u.y),0.19*cos(17.0*u.x));
    p.x += 0.5*floor(p.y);
    var q: vec2f = floor(p);
    var f: vec2f = fract(p)-vec2f(0.5);
    var rnd: f32 = hashCell(vec2i(q));
    var xy: vec2f = f-vec2f(0.32*rnd-0.16,0.32*fract(37.0*rnd)-0.16);
    return vec3f(xy,sqrt(max(0.0,0.195-dot(xy,xy))));
}
fn lightSurface(p: vec3f, n: vec3f, ray: vec3f, color: vec3f, ao: f32, rough: f32) -> vec3f {
    var sun: vec3f = sunlight();
    var ground: vec2f = p.xz-sun.xz/sun.y*p.y;
    var at: vec2f = (vec2f(clamp(ground.x+5.0,0.0,10.0),fract(ground.y/18.0)*18.0)*20.0+vec2f(1.0))/vec2f(202.0,362.0);
    var oc: vec4f = shadeLinear(at);
    var cover: f32 = oc.w*smoothstep(0.013,0.26,oc.y-p.y);
    var diff: f32 = sat(dot(n,sun)*0.74+0.29);
    var depth: f32 = 3.456-p.y;
    var focusUV: vec2f = (fract((p.xz+depth*slopeSun())/vec2f(6.0,9.0))*vec2f(192.0,288.0)+vec2f(1.0))/vec2f(194.0,290.0);
    var gain: vec2f = fluxLinear(focusUV).xy;
    var f: f32 = mix(gain.x,gain.y,smoothstep(1.38,3.20,depth));
    var spec: f32 = pow(sat(dot(n,normalize(sun-ray))),mix(68.0,7.0,rough));
    f = f*0.83+gain.x*0.21;
    var focusGain: f32 = smoothstep(0.79,2.57,f);
    var caustic: f32 = uniforms.caustics*(0.127+0.126*f+0.157*pow(min(3.51,f),2.41)*focusGain);
    var light: vec3f = (0.12+0.88*ao)*(0.132+0.993*diff)*(0.34+caustic)*mix(vec3f(1.19,1.0,0.91),vec3f(0.829,1.018,1.061),focusGain);
    var ambient: vec3f = vec3f(0.044,0.097,0.137)*(0.61+0.39*n.y)*ao;
    return color*(ambient+(1.0-0.51*cover)*light)+vec3f(spec*ao*0.17*(1.0-rough)*(1.0-cover));
}

fn reefColor(p: vec3f, ray: vec3f, t: f32) -> vec3f {
    var data: vec4f = bedAt(p.xz);
    var eps: f32 = 0.008+0.0016*t;
    var off: vec2f = vec2f(eps,0.0);
    var n: vec3f = normalize(vec3f(bedAt(p.xz-off.xy).x-bedAt(p.xz+off.xy).x,2.0*eps,bedAt(p.xz-off.yx).x-bedAt(p.xz+off.yx).x));
    var q: vec2f = vec2f(p.x+0.381*p.y,p.z+0.698*p.y);
    var pores: f32 = noise2Z(q*98.0,1764.0);
    var grit: f32 = noise2Z(q*219.0,3942.0);
    var bio: f32 = fbm3Z(q*10.0,180.0);
    // Blend another projection on steep rock to keep pore size in world space.
    var flankWeight: f32 = smoothstep(0.13,0.57,abs(dot(n,normalize(vec3f(-0.381,1.0,-0.698)))));
    var side: vec2f = vec2f(p.x-p.y*0.74,p.z-p.y*0.89);
    var rockGrit: f32 = noise2Z(side*87.0,1566.0);
    pores = mix(pores,rockGrit,0.81*(1.0-flankWeight));
    var cover: f32 = smoothstep(0.047, 0.841, max(data.g,0.9*smoothstep(0.031,0.139,p.y)));
    var coralSand: vec3f = vec3f(0.841,0.894,0.832) * (0.84 + 0.34 * grit);
    var darkReef: vec3f = vec3f(0.11, 0.10, 0.11);
    var warmLimestone: vec3f = vec3f(0.54, 0.46, 0.32);
    var corallinePink: vec3f = vec3f(0.57, 0.371, 0.341);
    var rock: vec3f = mix(darkReef, warmLimestone, clamp(0.30 + bio * 0.78, 0.0, 1.0)) * (0.52 + 0.92 * pores);
    rock = mix(rock, corallinePink * (0.58 + 0.85 * data.w), data.b * smoothstep(0.32, 0.74, bio) * 0.75);
    var grain: f32 = noise2Z(q*72.0,1296.0);
    var stain: f32 = smoothstep(0.37,0.72,bio+0.21*(pores-0.5));
    var chip: f32 = smoothstep(0.583,0.75,grain)*smoothstep(0.39,0.76,0.3*pores+0.71*bio);
    coralSand *= 0.630+0.26*grit+0.16*pores+0.134*bio;
    coralSand = mix(coralSand,vec3f(0.341,0.276,0.21),0.51*chip);
    rock *= (0.38+1.27*grain)*(0.72+0.36*stain);
    var flank: f32 = noise2Z(vec2f(p.x+0.83*p.y,p.z-0.37*p.y)*38.0,684.0);
    rock = mix(rock,rock*vec3f(1.17,0.821,0.66),smoothstep(0.43,0.61,flank));
    var color: vec3f = mix(coralSand,rock,cover);
    n = normalize(n+vec3f(pores-0.49,0.0,grit-0.5)*(0.063+0.77*cover));
    var occlusion: f32 = mix(0.83,0.53+0.47*data.w,cover);
    return lightSurface(p,n,ray,color,occlusion,0.94-0.26*pores);
}

fn bloomColor(p: vec3f, ray: vec3f, hit: vec4f) -> vec3f {
    var i: i32 = i32(hit.y)%96;
    var j: i32 = i32(hit.z);
    var a: vec4f = textureLoad(stemTex,vec2i(j,i),0);
    var b: vec4f = textureLoad(stemTex,vec2i(j+1,i),0);
    var root: vec4f = textureLoad(rootTex,vec2i(0,i),0);
    var gene: vec4f = textureLoad(rootTex,vec2i(1,i),0);
    var dp: vec3f = (p-root.xyz)/root.w;
    var n: vec3f = normalize(p-mix(a.xyz,b.xyz,hit.w));
    var s: vec2f = vec2f(dp.x+dp.z*0.67,dp.y+dp.z*0.59);
    var polyp: f32 = noise2(s*88.0+vec2f(0.3*noise2(dp.zy*24.0)));
    var ridge: f32 = noise2(dp.zy*77.0);
    polyp = mix(polyp,ridge,0.41);
    var toe: f32 = noise2(s*31.0);
    var parent: vec3f = vec3f(0.971,0.649,0.227);
    if (gene.y>0.279) { parent=vec3f(0.691,0.41,0.879); }
    if (gene.y>0.509) { parent=vec3f(0.96,0.366,0.35); }
    if (gene.y>0.744) { parent=vec3f(0.891,0.57,0.218); }
    if (gene.y>0.927) { parent=vec3f(0.58,0.73,0.461); }
    if (j<16 && (gene.z>=0.235 || j>0)) {
        var head: vec3f = normalize(p-b.xyz);
        var cells: vec2f = vec2f(head.x+0.53*head.z,head.y-0.36*head.z);
        var bump: vec3f = papilla(cells,18.0);
        var fold: f32 = 0.5+0.5*sin(24.0*noise2(cells*6.23)+8.83*noise2(cells*11.81));
        var growth: f32 = smoothstep(0.083,0.4,bump.z);
        var stone: vec3f = mix(vec3f(0.221,0.171,0.149),vec3f(0.617,0.517,0.393),gene.x);
        stone = mix(stone,parent,0.194)*(0.41+0.47*polyp+0.31*fold+0.27*growth);
        n = normalize(n+vec3f(bump.x,0.0,bump.y)*bump.z*6.1+vec3f(toe-0.5,polyp-0.5,fold-0.5)*0.46);
        return lightSurface(p,n,ray,stone,0.61+0.39*sat(n.y),0.83);
    }
    if (gene.z>=0.235 && gene.z<0.394) {
        var st: vec2f = vec2f(dp.x+0.61*dp.y,dp.z-0.71*dp.y);
        var maze: f32 = noise2(st*8.5)+0.4*noise2(st*17.0);
        var flow: f32 = 22.0*maze+14.0*noise2(st*12.0+vec2f(maze*2.4));
        var ridgeH: f32 = smoothstep(0.09,0.91,0.5+0.5*cos(flow));
        var tissue: vec3f = mix(vec3f(0.317,0.23,0.137),vec3f(0.816,0.63,0.297),ridgeH);
        tissue = mix(tissue,tissue*vec3f(1.271,0.811,1.083),gene.y);
        n = normalize(n+vec3f(sin(flow),0.0,cos(flow))*(0.21+0.57*polyp));
        return lightSurface(p,n,ray,tissue*(0.54+0.91*polyp),0.49+0.45*sat(dp.y),0.721);
    }
    var col: vec3f = parent;
    var h: f32 = clamp(dp.y * 1.38, 0.0, 1.0);
    var outer: f32 = clamp(length(dp.xz) * 0.94 + dp.y * 0.65, 0.0, 1.0);
    var cap: f32 = pow(clamp(hit.w, 0.0, 1.0), 3.4) * step(0.34,b.w);
    if (gene.z<0.235 && j>=16) {
        var tilt: vec2f = (gene.xy-vec2f(0.5))*0.243;
        var off: vec3f = p-b.xyz;
        var dy: f32 = (off.y-dot(off.xz,tilt))*57.1536;
        n = normalize(vec3f(off.x-dy*tilt.x,dy,off.z-dy*tilt.y));
        var bump: vec3f = papilla(dp.xz-0.022*ray.xz*(1.0-n.y),36.0);
        var rad: f32 = length(dp.xz);
        var rings: f32 = 0.5 + 0.5 * sin(rad * 42.0 + polyp * 3.5);
        var rimEdge: f32 = smoothstep(0.631,0.931,rad+0.071*toe);
        n = normalize(n + vec3f(bump.x, 0.0, bump.y) * bump.z * 9.5);
        var plateBase: vec3f = mix(col, vec3f(0.76, 0.394, 0.267), 0.55);
        plateBase *= (0.21 + 1.29 * bump.z) * (0.84 + 0.24 * rings);
        col = mix(plateBase, vec3f(1.0, 0.894, 0.701), rimEdge * 0.62 + bump.z * 0.22);
        h = clamp(0.45 + n.y * 0.55, 0.0, 1.0);
    } else {
        n = normalize(n + vec3f(polyp - 0.5, toe - 0.5, 0.0) * 0.52);
        var paleTip: vec3f = mix(vec3f(0.98, 0.90, 0.80), vec3f(0.88, 0.84, 0.98), step(0.22, gene.y) * (1.0 - step(0.48, gene.y)));
        col = mix(col, paleTip, clamp(0.52 * cap + 0.06 * h, 0.0, 0.82));
        col *= (0.34 + 1.12 * polyp) * (0.44 + 0.78 * h);
    }

    var ao: f32 = (0.31+0.69*h)*(0.49+0.51*outer);
    if (gene.z>=0.235) {
        var uvw: vec3f = (p-a.xyz)/a.w;
        var skin: vec2f = vec2f(uvw.x+0.37*uvw.z,uvw.y+0.83*uvw.z);
        var cup: vec3f = papilla(skin,1.87);
        col *= 0.71+0.96*cup.z;
        n = normalize(n+vec3f(cup.xy,0.0)*cup.z*4.71);
    }
    var light: vec3f = lightSurface(p,n,ray,col,ao,0.63+0.22*toe);
    var scatter: vec3f = col*ao*sq(1.0-abs(dot(n,ray)))*0.163;
    return light*vec3f(1.29,1.03,0.903)+scatter;
}

fn daylight(ray: vec3f) -> vec3f {
    var shine: f32 = sat(dot(ray,airSun()));
    var sky: vec3f = mix(vec3f(0.57,0.657,0.716),vec3f(0.157,0.352,0.58),sat(ray.y));
    return (sky+vec3f(1.03,0.94,0.81)*(0.58*pow(shine,34.0)+3.6*pow(shine,580.0)))*(0.28+0.86*uniforms.sunbeams);
}

fn overWater(eye: vec3f, ray: vec3f) -> vec3f {
    // Use the same displaced interface and sun on both sides of the water.
    var extent: f32 = 0.308*(0.48+0.82*uniforms.surface);
    if (eye.y>3.456+extent && ray.y>=0.0) { return daylight(ray); }
    var slope: f32 = max(0.00001,-ray.y);
    var d: f32 = max(0.0,(eye.y-3.456-extent)/slope);
    if (d>350.0) { return daylight(ray); }
    var last: f32 = d;
    var width: f32 = 0.0;
    for (var n: i32 = 0; n<48; n++) {
        var sampleP: vec3f = eye+d*ray;
        if (ray.y>=0.0 && sampleP.y>3.456+extent) { return daylight(ray); }
        var g: vec3f = waveAt(sampleP.xz).xyz;
        var gap: f32 = sampleP.y-3.456-g.x;
        if (gap<0.0) { width = d-last; break; }
        last = d;
        var approach: f32 = dot(g.yz,ray.xz)-ray.y;
        d += max(0.004,(sqrt(approach*approach+21.4*max(0.0,gap-0.0014))-approach)/10.7);
    }
    if (width==0.0) {
        if (ray.y>=0.0) { return daylight(ray); }
        d = max(0.0,(eye.y-3.456)/slope);
    } else {
        for (var n: i32 = 0; n<5; n++) {
            width *= 0.5;
            var sampleP: vec3f = eye+(d-width)*ray;
            if (sampleP.y<3.456+waveAt(sampleP.xz).x) { d -= width; }
        }
    }
    var p: vec3f = eye+ray*d;
    // Suppress only wave slopes smaller than a pixel at grazing incidence.
    let footprint = d*1.029*rigFov()*clamp(1.22*uniforms.resolution.y/uniforms.resolution.x,1.0,1.71)/(uniforms.resolution.y*max(0.02,-ray.y));
    var grad: vec2f = waveAt(p.xz).yz*(1.0-smoothstep(0.4,2.0,footprint))
        +0.436*(1.0-smoothstep(0.1,0.5,footprint))*waveAt(p.xz*4.0+vec2f(0.131,-0.074)).yz;
    // Decorrelate the distant patches with a second swell. The phase
    // closes over the camera's full travel along the reef.
    var t: f32 = phase();
    var offshore: f32 = smoothstep(5.3,18.0,d);
    var wake: vec2f = vec2f(noise2Z(vec2f(p.x*0.103+0.153*sin(t),p.z/6.0),3.0),
                     noise2Z(vec2f(p.x*0.187+0.21*cos(t),p.z*(5.0/18.0)),5.0))-vec2f(0.5);
    var swellUV: vec2f = vec2f(p.x*0.63,p.z*0.5)+wake+vec2f(0.06*cos(t),0.09*sin(t));
    var swell: vec2f = waveAt(swellUV).yz;
    grad = mix(grad,0.64*grad+0.76*swell*(1.0-smoothstep(0.8,3.6,footprint)),offshore);
    var normal: vec3f = normalize(vec3f(-grad.x,1.0,-grad.y));
    var transmitted: vec3f = refract(ray,normal,0.75);
    var side: f32 = sat(-dot(normal,ray));
    var reflection: f32 = 0.0204+0.9796*pow(1.0-side,5.0);
    var floorP: vec3f = p+transmitted*(3.456/max(0.31,-transmitted.y));
    var depth: f32 = max(0.1,3.456-bedAt(floorP.xz).x);
    depth = mix(depth,2.0,smoothstep(4.2,9.0,abs(floorP.x)));
    var lens: vec2f = floorP.xz+depth*slopeSun();
    var focus: f32 = causticAt(lens+offshore*wake,depth);
    // Average the light over the expanding footprint of a refracted ray.
    var spread: f32 = smoothstep(0.017,0.19,footprint);
    focus = mix(focus,1.0,spread);
    var sea: vec3f = mix(vec3f(0.027,0.34,0.37),vec3f(0.006,0.15,0.23),smoothstep(1.3,3.3,depth));
    sea *= 0.74+0.24*focus;
    var color: vec3f = mix(sea,daylight(reflect(ray,normal)),reflection);
    return mix(color,daylight(ray),smoothstep(42.0,320.0,d));
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = sight(uv);
    if (rigChanged()) { ray = rigDirection(ray,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0)); }
    // A spherical lens port puts each ray on its own side of the wave.
    // The two optical paths meet only across the meniscus on the glass.
    var dome: f32 = 0.2;
    var side: f32 = -2.0;
    var startD: f32 = 0.0;
    var port: vec3f = eye+dome*ray;
    if (rigChanged() && eye.y>3.456-0.308*(0.48+0.82*uniforms.surface)-dome) {
        side = (port.y-3.456-waveAt(port.xz).x)/(0.006*dome);
        if (side>=1.0) { return vec4f(overWater(port,ray),1.0); }
        // Continue each ray from its own medium throughout the blend.
        // At either edge the remaining path uses the unshifted port.
        eye.y -= max(0.0,0.25+side)*(0.006*dome);
        port.y += max(0.0,0.25-side)*(0.006*dome);
        startD = dome;
    }
    var rock: f32 = terrain(eye,ray);
    var top: f32 = seaHit(eye,ray,startD);
    var hit: vec4f = garden(eye,ray,uv,min(rock,top));
    var p: vec3f = eye+ray*hit.x;
    var color: vec3f = seaColor(ray);
    if (hit.y>=0.0) {
        color = bloomColor(p+vec3f(0.0,0.0,18.0*floor(hit.y/96.0)),ray,hit);
    } else if (top<rock) {
        color = seaRoof(p,ray,hit.x);
    } else if (rock<17.0) {
        color = reefColor(p,ray,hit.x);
        // The authored reef ends in open water. Bring in its continuation
        // through the same water column as the view leaves the rail.
        if (abs(p.x)>4.8 && rigChanged()) {
            let coverage = rigBlend();
            if (coverage<1.0) {
                color = mix(seaColor(ray),color,coverage);
                hit.x = mix(24.0,hit.x,coverage);
            }
        }
    }
    var fish: vec4f = shoal(eye,ray,hit.x);
    if (fish.w<hit.x) {
        var fade: f32 = smoothstep(0.65,1.49,fish.w)*(1.0-smoothstep(9.0,12.5,fish.w));
        color = mix(color,fish.rgb,fade);
        hit.x = mix(hit.x,fish.w,fade);
    }
    var wet: vec3f = waterPath(color,uv,ray,hit.x)+bubbles(eye,ray,hit.x);
    if (side> -1.0) {
        wet = mix(wet,overWater(port,ray),smoothstep(-1.0,1.0,side))*(1.0-0.45*sq(1.0-side*side)*(1.0-side*side));
    }
    return vec4f(wet,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
