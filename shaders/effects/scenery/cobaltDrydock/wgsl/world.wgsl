// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    weathering: f32,
    rain: f32,
    focus: f32,
    lamps: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var alloySampler: sampler;
@group(0) @binding(2) var alloyTex: texture_2d<f32>;
@group(0) @binding(3) var poseTex: texture_2d<f32>;
@group(0) @binding(4) var boundsTex: texture_2d<f32>;
@group(0) @binding(5) var rigTex: texture_2d<f32>;
@group(0) @binding(6) var binsTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn cycle() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }
@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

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
    var t: f32 = cycle();
    return vec3f(0.351+0.537*(uniforms.travel-0.5),0.871+0.319*(uniforms.altitude-0.5)+0.027*sin(4.0*t),2.117*(uniforms.approach-0.5)+0.231*sin(2.0*t));
}
fn camera() -> vec3f {
    var origin: vec3f = authoredEye();
    if (!rigChanged()) { return origin; }
    var pos: vec3f = rigOrigin(origin,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),12.0);
    // Follow the graving dock when low. The side tracks rise past the
    // hull and the crane rail to carry the camera over the quay.
    var clearance: f32 = max(0.0,0.46-pos.y);
    pos.y += clearance*clearance/(clearance+0.23);
    var basin: f32 = smoothstep(-18.0,-8.0,pos.z)*(1.0-smoothstep(62.0,83.0,pos.z));
    var port: f32 = smoothstep(1.18,5.7,-pos.x);
    var hull: f32 = smoothstep(1.03,4.5,pos.x)*(1.0-smoothstep(12.0,21.0,pos.x));
    var quay: f32 = smoothstep(10.0,16.5,pos.x);
    var lift: f32 = max(11.63*port,max(14.77*hull,9.27*quay));
    lift *= 1.0-smoothstep(28.0,61.0,abs(pos.x));
    var height: f32 = basin*lift;
    var climb: f32 = max(0.0,height+0.9-pos.y);
    pos.y += smoothstep(0.0,1.21,height)*climb*climb/(0.81+climb);
    // A rising lateral track skims the curved plating before clearing
    // the hatch coamings. Keep the eye outside the metal on the way up.
    var side: f32 = 0.657+0.041*(pos.y-7.919)*(pos.y-7.919)+0.00141*(pos.z-22.51)*(pos.z-22.51);
    var approachEdge: f32 = smoothstep(-10.7,-4.0,pos.z)*(1.0-smoothstep(61.0,67.0,pos.z));
    var rail: f32 = smoothstep(0.03,0.71,hull)*(1.0-smoothstep(12.97,14.53,pos.y));
    var drift: f32 = max(0.0,pos.x-side+0.211);
    pos.x -= rail*approachEdge*drift*drift/(0.087+drift);
    return pos;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = cycle();
    var portrait: f32 = 1.0-smoothstep(0.67,1.511,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.29);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y,0.979-0.213*portrait),-0.173+0.013*cos(t));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.051+0.027*sin(t+0.13));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,max(0.001,xz.y))); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
// The inboard ends of the shores and the shell use this same quadratic section.
fn skin(y: f32, z: f32) -> f32 { return 0.657+0.041*sq(y-7.919)+0.00141*sq(z-22.51); }
fn spacing(i: f32) -> f32 { return 7.117+4.611*i; }
fn lamp(i: f32) -> vec3f { return vec3f(-3.611,4.731,spacing(i*2.0)+0.411); }
fn sodium() -> vec3f { return vec3f(1.0,0.363,0.101)*(0.137+1.61*uniforms.lamps); }


// Use a continuous footprint for broad stains, painted plates,
// and the moving boundary between rough concrete and standing water.
fn wash(p: vec2f) -> vec4f {
    let q = abs(fract(p/8.0)*2.0-vec2f(1.0))*894.999;
    let i = vec2i(q);
    let f = fract(q);
    let a = mix(textureLoad(alloyTex,i,0),textureLoad(alloyTex,i+vec2i(1,0),0),f.x);
    let b = mix(textureLoad(alloyTex,i+vec2i(0,1),0),textureLoad(alloyTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}

// Evaluate the storm on an oblique deck above the dock. Sample
// the lit edges toward the break in the overcast at the far gate.
fn cloudColumn(p: vec2f) -> f32 {
    var a: vec4f = wash(p);
    var b: vec4f = wash(p*2.311+vec2f(0.17*a.x));
    return 0.591*a.x+0.213*b.x+0.153*wash(p*6.731).x+0.043*b.z;
}
fn stormProfile(sky: vec2f) -> vec2f {
    var cloud: f32 = cloudColumn(sky*3.97+vec2f(1.381,0.717));
    var edge: f32 = cloudColumn(sky*3.97+vec2f(1.361,0.683));
    return vec2f(cloud,edge);
}

// The deck at the far gate meets a stereographic dome before its
// projection reaches grazing incidence. Blend the sampled densities
// so neither the horizon nor the zenith has a longitude seam.
fn storm(ray: vec3f) -> vec3f {
    var t: f32 = cycle();
    var wind: vec2f = vec2f(0.133*cos(t),0.113*sin(t));
    var dome: f32 = 1.0-smoothstep(0.23,0.51,ray.z);
    if (dome>0.0) {
        // A panoramic lens can already see the overlap in the source shot.
        var change: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+abs(rigFov()-1.0);
        dome *= smoothstep(0.0,0.131,change);
    }
    var uv: vec2f = ray.xy/max(0.011,ray.z);
    var profile: vec2f = vec2f(0.0);
    if (dome<1.0) {
        var sky: vec2f = vec2f(uv.x,uv.y*1.63)/(0.73+abs(uv.y))+wind;
        profile = stormProfile(sky);
    }
    if (dome>0.0) {
        var cap: vec2f = turn(vec2f(ray.x,-ray.z),0.631)*(1.61/(0.91+abs(ray.y)));
        var shear: vec2f = wash(1.17*cap+wind+vec2f(0.47,1.93)).xy-vec2f(0.5);
        var overcast: vec2f = stormProfile(cap+wind+0.17*shear);
        profile = mix(profile,overcast,dome);
        uv.y = ray.y/mix(max(0.011,ray.z),0.83,dome);
    }
    var cloud: f32 = profile.x;
    var edge: f32 = profile.y;
    var castLight: f32 = sat(0.51+2.531*(cloud-edge));
    var lid: f32 = smoothstep(0.213,0.731,cloud);
    var amber: f32 = exp(-7.331*abs(uv.y));
    var clearSky: vec3f = mix(vec3f(0.089,0.171,0.393),vec3f(0.879,0.397,0.219),amber);
    var cloudLight: vec3f = vec3f(0.021,0.061,0.157)*(1.67-1.33*lid)*castLight+vec3f(0.311,0.099,0.051)*amber;
    var c: vec3f = mix(clearSky,cloudLight,lid*smoothstep(-0.003,0.097,uv.y));
    c += vec3f(0.103,0.259,0.631)*castLight*(1.0-lid)*smoothstep(0.051,0.417,uv.y);
    var veil: f32 = smoothstep(0.013,0.127,uv.y);
    c *= 1.0-0.34*(1.0-veil);
    c += vec3f(0.217,0.071,0.019)*exp(-27.1*abs(uv.y-0.031))*edge;
    return c+vec3f(0.971,0.269,0.071)*bell(length((uv-vec2f(0.019,0.027))*vec2f(12.7,34.11)))*(1.0-dome);
}

fn haze(c: vec3f, ray: vec3f, d: f32) -> vec3f {
    var dusk: vec3f = mix(vec3f(0.111,0.179,0.317),vec3f(0.277,0.226,0.277),pow(sat(ray.z),13.11));
    return mix(c,dusk,1.0-exp(-0.0141*max(0.0,d-6.31)*(0.37+0.71*uniforms.rain)));
}

fn lightAt(p: vec3f, n: vec3f, ray: vec3f, base: vec3f, gloss: f32, tight: f32) -> vec3f {
    var k: f32 = clamp(floor((p.z-7.528)/9.222+0.5),0.0,6.0);
    var r: vec3f = reflect(ray,n);
    var diffuse: vec3f = base*vec3f(0.149,0.227,0.389)*(0.447+0.61*sat(n.y+0.27));
    var fresnel: f32 = 0.119+0.881*pow(1.0-sat(-dot(ray,n)),5.0);
    var ambient: vec3f = vec3f(0.261,0.331,0.617)*smoothstep(0.311,0.817,r.y)+vec3f(0.479,0.239,0.107)*pow(sat(r.z),28.31);
    var c: vec3f = diffuse+ambient*gloss*fresnel;
    for (var j: i32 = -1; j<=1; j++) {
        var id: f32 = k+f32(j);
        if (id<0.0 || id>6.0) { continue; }
        var delta: vec3f = lamp(id)-p;
        var dist: f32 = dot(delta,delta);
        var l: vec3f = delta*inverseSqrt(max(0.00001,dist));
        var light: f32 = sat(dot(l,n));
        var spec: f32 = pow(sat(dot(r,l)),tight);
        var strength: f32 = 12.91*(1.0-smoothstep(8.171,13.71,abs(delta.z)))/(0.571+dist);
        c += sodium()*strength*(base*(0.153+light)+vec3f(gloss*spec*(0.391+3.71*fresnel)));
    }
    return c;
}

// Solve the convex hull section directly, then shade the rivet rows and lap joints.
// Intersect a convex quadratic with the part of the ray still in the
// hull. Use the product of the roots for the near-parallel solution.
fn plateInterval(span: vec2f, coeff: vec3f) -> vec2f {
    var a: f32 = coeff.x;
    var b: f32 = coeff.y;
    var c: f32 = coeff.z;
    if (a<0.0000000001) {
        if (b>0.0) { return vec2f(span.x,min(span.y,-c/b)); }
        if (b<0.0) { return vec2f(max(span.x,-c/b),span.y); }
        if (c<=0.0) { return span; }
        return vec2f(1.0e6,-1.0e6);
    }
    var det: f32 = b*b-4.0*a*c;
    if (det<=0.0) { return vec2f(1.0e6,-1.0e6); }
    var q: f32 = 0.5*(-b+sqrt(det));
    if (b>0.0) { q = -0.5*(b+sqrt(det)); }
    var x: f32 = q/a;
    var y: f32 = c/q;
    return vec2f(max(span.x,min(x,y)),min(span.y,max(x,y)));
}

fn hullCrossing(span: vec2f, limit: f32) -> f32 {
    if (span.x>span.y || span.y<=0.00001) { return limit; }
    if (span.x>0.00001) { return min(limit,span.x); }
    return min(limit,span.y);
}

fn bowRun(yz: vec2f) -> f32 {
    return -yz.y-2.61-0.115*(yz.x-7.919);
}

// Close the original port section around the keel. A second quadratic
// bends both sides into a raked stem forward of the first cradle.
fn shipSection(eye: vec3f, ray: vec3f, inv: vec3f, limit: f32) -> f32 {
    var endA: vec2f = (vec2f(0.619,-10.0)-eye.yz)*inv.yz;
    var endB: vec2f = (vec2f(12.51,65.31)-eye.yz)*inv.yz;
    var nearT: vec2f = min(endA,endB);
    var farT: vec2f = max(endA,endB);
    var span: vec2f = vec2f(max(nearT.x,nearT.y),min(farT.x,farT.y));
    if (span.x>span.y || span.x>=limit || span.y<=0.0) { return limit; }
    var w: vec2f = vec2f(0.041,0.00141);
    var o: vec2f = eye.yz-vec2f(7.919,22.51);
    var run: f32 = bowRun(eye.yz);
    var slope: f32 = -ray.z-0.115*ray.y;
    var prow: vec3f = 0.085*vec3f(slope*slope,2.0*slope*run,run*run);
    var profile: vec3f = vec3f(dot(w*ray.yz,ray.yz),2.0*dot(w*ray.yz,o),dot(w*o,o)+0.657);
    for (var i: i32 = 0; i<2; i++) {
        var side: vec3f = profile-vec3f(0.0,ray.x,eye.x);
        if (i==1) { side = profile+vec3f(0.0,ray.x,eye.x-12.9); }
        span = plateInterval(span,side);
        if (span.x>span.y || span.x>=limit || span.y<=0.0) { return limit; }
        var nose: vec2f = vec2f(run)+slope*span;
        if (max(nose.x,nose.y)>0.0) {
            var bent: vec2f = plateInterval(span,side+prow);
            if (nose.x>0.0) { span.x = bent.x; }
            if (nose.y>0.0) { span.y = bent.y; }
        }
    }
    return hullCrossing(span,limit);
}

fn hatchBeam(z: f32) -> f32 {
    return 2.691-0.00111*sq(z-22.51);
}

fn deckHatches(eye: vec3f, inv: vec3f, limit: f32) -> f32 {
    var band: vec2f = (vec2f(12.51,12.91)-vec2f(eye.y))*inv.y;
    if (min(band.x,band.y)>=limit || max(band.x,band.y)<=0.0) { return limit; }
    var best: f32 = limit;
    for (var i: i32 = 0; i<7; i++) {
        var z: f32 = 2.506+9.222*f32(i);
        var center: vec3f = vec3f(6.45,12.71,z);
        var size: vec3f = vec3f(hatchBeam(z),0.2,3.591);
        var a: vec3f = (center-size-eye)*inv;
        var b: vec3f = (center+size-eye)*inv;
        var entry: vec3f = min(a,b);
        var exitT: vec3f = max(a,b);
        var span: vec2f = vec2f(max(entry.x,max(entry.y,entry.z)),min(exitT.x,min(exitT.y,exitT.z)));
        best = hullCrossing(span,best);
    }
    return best;
}

fn shell(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    if (rigChanged()) {
        var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(1e-8));
        var side: f32 = shipSection(eye,ray,inv,limit);
        return deckHatches(eye,inv,side);
    }
    var w: vec2f = vec2f(0.041,0.00141);
    var o: vec2f = eye.yz-vec2f(7.919,22.51);
    var a: f32 = dot(w*ray.yz,ray.yz);
    var b: f32 = 2.0*dot(w*ray.yz,o)-ray.x;
    var c: f32 = dot(w*o,o)+0.657-eye.x;
    var det: f32 = b*b-4.0*a*c;
    if (b>=0.0 || det<=0.0) { return limit; }
    var d: f32 = (2.0*c)/(-b+sqrt(det));
    var p: vec3f = eye+ray*d;
    if (p.y<0.619 || p.y>12.51 || p.z>65.31 || d<=0.0) { return limit; }
    return min(d,limit);
}

fn plating(p: vec3f, ray: vec3f) -> vec3f {
    var n: vec3f = normalize(vec3f(-1.0,0.082*(p.y-7.919),0.00282*(p.z-22.51)));
    var uv: vec2f = vec2f(p.z,p.y);
    var interior: f32 = 0.0;
    var lower: f32 = 0.0;
    var deck: f32 = 0.0;
    var cover: f32 = 0.0;
    var border: f32 = 0.0;
    if (rigChanged()) {
        var side: f32 = 2.0*step(6.45,p.x)-1.0;
        var stem: f32 = max(0.0,bowRun(p.yz));
        n = normalize(vec3f(side,0.082*(p.y-7.919)-0.01955*stem,0.00282*(p.z-22.51)-0.17*stem));
        uv.x -= 0.0041*stem*stem*stem;
        if (p.y>12.5101) {
            deck = 1.0;
            cover = 1.0;
            var z: f32 = 2.506+9.222*floor((p.z-2.506)/9.222+0.5);
            var q: vec2f = p.xz-vec2f(6.45,z);
            var rim: vec2f = vec2f(hatchBeam(z),3.591)-abs(q);
            border = min(rim.x,rim.y);
            n = vec3f(0.0,1.0,0.0);
            uv = p.zx;
            if (border<12.91-p.y) {
                if (rim.x<rim.y) {
                    n = vec3f(side,0.0,0.0);
                    uv = p.zy;
                } else {
                    n = vec3f(0.0,0.0,sign(q.y));
                    uv = p.xy;
                }
            }
        } else if (abs(p.y-12.51)<0.0001) {
            deck = 1.0;
            n = vec3f(0.0,1.0,0.0);
            uv = p.zx;
            border = 6.45-abs(p.x-6.45)-skin(12.51,p.z)-0.085*stem*stem;
        } else if (abs(p.y-0.619)<0.0001) {
            lower = 1.0;
            n = vec3f(0.0,-1.0,0.0);
            uv = p.zx;
        } else if (abs(p.z-65.31)<0.0001) {
            n = vec3f(0.0,0.0,1.0);
            uv = vec2f(65.31+p.x-skin(p.y,65.31),p.y);
        }
        if (dot(ray,n)>0.0) {
            interior = 1.0;
            n = -n;
        }
    }
    var tangent: vec3f = vec3f(0.0,0.0,1.0);
    if (abs(n.y)<0.999) { tangent = normalize(cross(vec3f(0.0,1.0,0.0),n)); }
    var up: vec3f = cross(n,tangent);
    var plates: vec2f = uv*vec2f(0.369,1.131);
    plates.x += floor(plates.y)*0.411;
    var edge: vec2f = fract(plates)-vec2f(0.5);
    var wall: vec2f = (vec2f(0.5)-abs(edge))/vec2f(0.369,1.131);
    var joint: f32 = min(wall.x,wall.y);
    var bolt: vec2f = vec2f(fract(uv.x*9.1)-0.5,(wall.y-0.057)*9.1);
    if (wall.x<wall.y) { bolt = vec2f((wall.x-0.051)*9.1,fract(uv.y*9.1)-0.5); }
    var head: f32 = 1.0-smoothstep(0.139,0.229,length(bolt));
    var s: vec4f = wash(uv*1.71);
    var m: vec4f = wash(uv*0.531);
    var red: f32 = 1.0 - smoothstep(2.617, 2.671, p.y + 0.065 * m.z - 0.42 * m.w);
    var paint: vec3f = mix(vec3f(0.013, 0.093, 0.293), vec3f(0.557, 0.046, 0.013), red);
    paint *= (0.70 + 0.44 * hashCell(vec2i(floor(plates)))) * (0.36 + 0.72 * m.y + 0.46 * s.z);
    var streak: vec2f = vec2f(uv.x * 17.11, uv.y * 0.731 + 8.0 * fract(uniforms.time));
    var rivulet: vec4f = wash(streak);
    var bead: f32 = smoothstep(0.71, 0.839, rivulet.x) * smoothstep(0.417, 0.591, s.y) * uniforms.rain;
    var stains: vec4f = wash(vec2f(uv.x * 3.671, uv.y * 0.171));
    // Runoff bleeds from fastener rows onto the paint below.
    var flake: f32 = smoothstep(0.52, 0.78, stains.y + 0.25 * m.w) * (0.45 + 0.75 * uniforms.weathering);
    var jointRust: f32 = (1.0 - smoothstep(0.010, 0.115, joint)) * (0.27 + 0.38 * uniforms.weathering);
    var decay: f32 = sat(m.w * (0.173 + 0.617 * s.y) + 0.19 * s.w + 0.29 * flake + jointRust);
    var rustCol: vec3f = mix(vec3f(0.145, 0.048, 0.024), vec3f(0.365, 0.115, 0.032), smoothstep(0.28, 0.78, s.z * 0.6 + m.y * 0.4));
    var steel: vec3f = mix(paint, rustCol, decay);
    steel *= 0.18 + 0.82 * smoothstep(0.001, 0.020, joint);
    steel = mix(steel, vec3f(0.165, 0.095, 0.058), head);
    steel *= 1.0 - 0.58 * bead;
    steel *= 0.74 + 0.48 * stains.y;
    steel += vec3f(0.016, 0.038, 0.118) * (1.0 - red) * (1.0 - decay);
    var pit: f32 = smoothstep(0.419,0.713,0.69*s.z+0.31*stains.y);
    var lap: f32 = smoothstep(0.003,0.039,wall.y)*(1.0-smoothstep(0.039,0.079,wall.y));
    var seam: f32 = bell((joint-0.021)*179.0);
    var relief: vec2f = vec2f(0.079*(s.y-0.5)+bead*0.069+0.139*(m.y-0.5),0.081*(s.x-0.5)+lap*0.047)+head*bolt*3.91;
    if (wall.x<wall.y) { relief.x += 0.41*seam*sign(edge.x); }
    else { relief.y += 0.53*seam*sign(edge.y); }
    relief += vec2f(pit-0.5,m.z-0.5)*(0.017+0.077*decay);
    var retain: f32 = 1.0/(1.0+0.179*max(0.0,length(p-camera())-4.91));
    var normal: vec3f = normalize(n+(tangent*relief.x+up*relief.y)*retain);
    var shiny: f32 = 0.431+0.817*uniforms.rain-0.39*decay;
    if (interior>0.0) {
        // The back of the steelwork is dry. Straps follow the frames
        // and the overhead work lights pool between the bulkheads.
        var rib: f32 = abs(fract((p.z-7.117)/4.611+0.5)-0.5)*4.611;
        var beam: f32 = 1.0-smoothstep(0.091,0.119,rib);
        var lip: f32 = bell((rib-0.103)*133.0);
        var span: f32 = abs(p.x-6.45);
        var high: f32 = bell((p.y-12.51)*1.31);
        var pool: f32 = bell((rib-1.17)*1.03);
        var panel: f32 = (1.0-smoothstep(0.097,0.147,abs(rib-1.17)))*(1.0-smoothstep(0.63,0.68,span))*deck;
        var primer: vec3f = mix(vec3f(0.081,0.133,0.177),rustCol,decay);
        primer *= (0.33+0.71*m.x+0.39*s.y)*(0.241+0.759*smoothstep(0.001,0.016,joint));
        primer *= 1.0-0.63*beam;
        primer += vec3f(0.13,0.17,0.21)*(lip+head*0.7);
        var ambient: vec3f = vec3f(0.131,0.247,0.431)*(0.69+0.57*sat(normal.y+0.31));
        var work: vec3f = sodium()*(0.24+0.71*pool)*(0.41+high+0.31*sat(normal.y));
        return primer*(ambient+work)+sodium()*(panel*2.31+high*pool*bell(span*0.67)*0.21);
    }
    if (deck>0.0) {
        // Non-skid coamings, a folded lip and scuffed safety lines.
        var lineWidth: f32 = mix(0.297,0.113,cover);
        var paintLine: f32 = 1.0-smoothstep(0.027,0.041,abs(border-lineWidth));
        var ridge: f32 = bell((border-0.043)*47.0);
        var split: f32 = cover*(1.0-smoothstep(0.021,0.039,abs(p.x-6.45)));
        var tread: f32 = cover*bell((fract(uv.x*3.11)-0.5)*9.73);
        var zinc: vec3f = vec3f(0.133,0.201,0.279)*(0.61+0.49*m.y+0.23*s.x);
        zinc = mix(zinc,steel,0.471+0.29*decay);
        zinc = mix(zinc,vec3f(0.811,0.511,0.181),paintLine*sat(1.0-0.91*decay));
        zinc *= (1.0-0.81*split)*(1.0-0.27*tread)*(0.29+0.71*smoothstep(0.001,0.029,joint));
        zinc += vec3f(0.079,0.137,0.229)*(ridge+0.63*head);
        var sheen: vec3f = lightAt(p,normal,ray,zinc,shiny,117.0);
        return sheen+zinc*(0.27+0.41*sat(normal.y))+vec3f(0.17,0.279,0.371)*(head+0.31*bead)*retain;
    }
    if (lower>0.0) {
        var girder: f32 = bell((fract((p.x-6.45)*0.73+0.5)-0.5)*8.73);
        var bounce: vec3f = vec3f(0.091,0.117,0.183)+sodium()*0.19*bell((fract((p.z-7.528)/9.222+0.5)-0.5)*4.71);
        return (steel+vec3f(0.021,0.031,0.047))*bounce*(0.71-0.49*girder)+vec3f(0.047,0.081,0.139)*head*retain;
    }
    var light: vec3f = lightAt(p,normal,ray,steel,shiny,89.0);
    // Rain deposits iron along the lower edge. Scoring runs in
    // the direction of gravity and exposes cool bare metal.
    var score: f32 = smoothstep(0.547,0.831,0.719*stains.y+0.417*s.z);
    var line: f32 = bell((wall.y-0.031)*87.61);
    var stripe: f32 = bell((fract((p.z-7.117)/4.611+0.5)-0.5)*19.1);
    var stiffener: f32 = stripe*(1.0-smoothstep(1.11,3.39,p.y));
    light *= 1.0-0.71*stiffener;
    light += vec3f(0.093,0.159,0.293)*(0.471+0.611*score)*line*retain;
    var r: vec3f = reflect(ray,normal);
    var reflection: vec3f = vec3f(0.119,0.197,0.321)*smoothstep(-0.119,0.511,r.y);
    var lampZ: f32 = p.z+(-3.611-p.x)*r.z/min(-0.01,r.x);
    var glint: f32 = bell((fract((lampZ-7.528)/9.222+0.5)-0.5)*15.91);
    glint *= smoothstep(-1.711,7.528,lampZ)*(1.0-smoothstep(62.86,72.082,lampZ));
    var footprint: f32 = length(p-camera())/max(320.0,uniforms.resolution.y);
    var rough: f32 = sat(0.041+0.097*m.w+1.311*footprint);
    glint = mix(glint,0.1,smoothstep(0.043,0.211,rough));
    reflection += sodium()*1.611*glint*bell((r.y-0.061)*4.671);
    var occlusion: f32 = smoothstep(0.41,2.113,p.y);
    var scab: f32 = smoothstep(0.61,0.84,0.79*s.z+0.377*stains.w);
    light += mix(vec3f(0.009,0.047,0.157),vec3f(0.159,0.014,0.003),red)*(1.0-0.811*decay)*(0.39+0.891*m.x);
    light += vec3f(0.237,0.113,0.043)*decay*scab*retain;
    light *= 0.641+0.231*pit+0.17*stains.z;
    light += vec3f(0.671,0.817,1.169)*bead*retain*sat(stains.z)*smoothstep(0.611,0.841,stains.y);
    light += vec3f(0.317,0.49,0.771)*head*sat(bolt.y*7.117)*retain;
    var cradle: f32 = abs(fract((p.z-7.117)/4.611+0.5)-0.5);
    light *= 1.0-0.69*bell((p.y-4.897)*1.371)*bell(cradle*11.311);
    return (light+reflection*shiny*pow(1.0-sat(dot(-n,ray)),3.1))*(0.21+0.79*occlusion);
}

fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = vec3f(1.0)/(ray+vec3f(1e-8));
    for (var g: i32 = 0; g < 27; g++) {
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
                best = vec3f(nearT,f32(i),farT-nearT);
            }
        }
    }
    return best;
}

// Use the dominant axis of the actual ray. The projection remains finite
// for sideways and vertical rays, including perturbed puddle reflections.
fn cableCell(ray: vec3f, mirror: i32) -> vec2i {
    var face: i32 = 2;
    var span: f32 = 20.0;
    var d: vec3f = ray;
    if (abs(ray.x)>abs(ray.z) && abs(ray.x)>=abs(ray.y)) {
        d = ray.zyx; face = 0; span = 18.0;
    } else if (abs(ray.y)>abs(ray.z)) {
        d = ray.xzy; face = 1; span = 18.0;
    }
    var q: vec2f = 0.5*(d.xy/abs(d.z)+vec2f(1.0));
    var size: vec2f = vec2f(span,23.0);
    var tile: vec2i = vec2i(clamp(floor(q*size),vec2f(0.0),size-vec2f(1.0)));
    var row: i32 = 46*mirror;
    if (d.z<0.0) { row += 23; }
    return tile+vec2i(18*face,row);
}

// Test the tubular side and both rounded ends. The clipping plane can
// cut through a cable, so either root may be the first visible surface.
fn cableHit(ray: vec3f, a: vec3f, b: vec3f, radius: f32, clipT: f32, limit: f32) -> vec4f {
    var axis: vec3f = b-a;
    var axis2: f32 = dot(axis,axis);
    var n: vec3f = cross(ray,axis);
    var n2: f32 = dot(n,n);
    var best: vec4f = vec4f(0.0,0.0,0.0,limit);
    if (n2>0.0000000001*axis2) {
        var m: vec3f = cross(a,axis);
        var centerT: f32 = dot(m,n)/n2;
        var delta: vec3f = m-centerT*n;
        var h: f32 = radius*radius*axis2-dot(delta,delta);
        if (h>0.0) {
            var span: f32 = sqrt(h/n2);
            for (var j: i32 = 0; j<2; j++) {
                var d: f32 = centerT+(2.0*f32(j)-1.0)*span;
                if (d<=clipT || d>=best.w) { continue; }
                var p: vec3f = ray*d-a;
                var u: f32 = dot(p,axis)/axis2;
                if (u>=0.0 && u<=1.0) { best = vec4f(normalize(p-axis*u),d); }
            }
        }
    }
    for (var endId: i32 = 0; endId<2; endId++) {
        var p: vec3f = a;
        if (endId==1) { p = b; }
        var centerT: f32 = dot(ray,p);
        var delta: vec3f = ray*centerT-p;
        var h: f32 = radius*radius-dot(delta,delta);
        if (h<=0.0) { continue; }
        var span: f32 = sqrt(h);
        for (var j: i32 = 0; j<2; j++) {
            var d: f32 = centerT+(2.0*f32(j)-1.0)*span;
            if (d<=clipT || d>=best.w) { continue; }
            var normal: vec3f = ray*d-p;
            if (dot(normal,axis)*(2.0*f32(endId)-1.0)>=0.0) {
                best = vec4f(normalize(normal),d);
            }
        }
    }
    return best;
}

fn rigging(ray: vec3f, bg: vec4f, mirror: i32, clipT: f32) -> vec4f {
    var cell: vec2i = cableCell(ray,mirror);
    var nearest: f32 = bg.a+clipT;
    var eye: vec3f = camera();
    var moved: f32 = 0.0;
    if (rigChanged()) {
        var bend: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
        bend = max(bend,length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0)));
        moved = smoothstep(0.0,0.18,max(max(bend,length(eye-authoredEye())),abs(rigFov()-1.0)));
    }
    if (mirror>0) { eye.y = -eye.y; }
    var pixelAngle: f32 = 0.61*rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.29);
    var coverage: f32 = 1.0;
    var normal: vec3f = vec3f(0.0,1.0,0.0);
    var point: vec3f = vec3f(0.0);
    var seed: f32 = 0.0;
    var kind: i32 = -1;
    for (var i: i32 = 0; i < 16; i++) {
        var words: vec4f = textureLoad(binsTex,cell+vec2i(56*i,0),0);
        if (dot(vec4f(1.0),words)<0.5) { continue; }
        for (var lane: i32 = 0; lane < 4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j < 20; j++) {
                if (bits == 0u) { break; }
                var k: i32 = 20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var a: vec4f = textureLoad(rigTex,vec2i(k,2*i),0);
                var b: vec4f = textureLoad(rigTex,vec2i(k,2*i+1),0);
                a -= vec4f(eye,0.0);
                b -= vec4f(eye,0.0);
                var axis: vec3f = b.xyz-a.xyz;
                var proj: vec3f = axis-ray*dot(ray,axis);
                var s: f32 = sat(-dot(proj,a.xyz)/max(0.000001,dot(proj,proj)));
                var c: vec3f = a.xyz+s*axis;
                var d: f32 = dot(ray,c);
                var w: f32 = mix(a.w,b.w,s);
                var delta: vec3f = ray*d-c;
                var h: f32 = w*w-dot(delta,delta);
                var surface: vec4f = vec4f(0.0,0.0,0.0,nearest);
                var cover: f32 = 0.0;
                // Keep the authored point sample at rest. As the eye
                // departs, resolve the finite depth of oblique cables.
                if (moved<1.0 && h>0.0 && d-w<nearest && d>0.1) {
                    var hit: f32 = d-sqrt(h);
                    if (hit<nearest && hit>clipT) {
                        surface = vec4f(normalize(ray*hit-c),hit);
                        cover = 1.0;
                    }
                }
                if (moved>0.0) {
                    var ortho: vec3f = cross(ray,axis);
                    var v: f32 = sat(-dot(cross(ray,a.xyz),ortho)/max(0.000000000001,dot(ortho,ortho)));
                    var foot: vec3f = a.xyz+v*axis;
                    var centerT: f32 = dot(ray,foot);
                    var gap: f32 = length(foot-ray*centerT);
                    var spread: f32 = 0.0;
                    if (i<10 && (mirror>0 || ray.y>0.0)) {
                        spread = clamp(centerT*pixelAngle,0.0,0.08);
                    }
                    var weight: f32 = 0.0;
                    if (gap<w+spread) {
                        var tube: vec4f = vec4f(0.0,0.0,0.0,nearest);
                        if (gap<w) {
                            tube = cableHit(ray,a.xyz,b.xyz,w,clipT,nearest);
                        } else if (centerT>clipT && centerT<nearest) {
                            // Only a fraction of the pixel touches this silhouette.
                            tube = vec4f((ray*centerT-foot)/gap,centerT);
                        }
                        if (tube.w<nearest) {
                            weight = 1.0;
                            if (spread>0.000001) {
                                weight = min(sat((w+spread-gap)/(2.0*spread)),sat(w/spread));
                            }
                            if (cover>0.0) {
                                tube = mix(surface,tube,moved);
                                tube = vec4f(tube.xyz*inverseSqrt(max(0.0000001,dot(tube.xyz,tube.xyz))),tube.w);
                            }
                            surface = tube;
                        }
                    }
                    cover = mix(cover,weight,moved);
                }
                if (cover>0.001 && surface.w<nearest) {
                    nearest = surface.w;
                    normal = surface.xyz;
                    point = eye+ray*nearest;
                    coverage = cover;
                    seed = hashCell(vec2i(vec2f(f32(i),f32(k))));
                    kind = i;
                }
            }
        }
    }
    if (kind<0) { return bg; }
    var s: vec4f = wash(point.zy*7.17+point.xy);
    var base: vec3f = vec3f(0.051,0.069,0.091)+vec3f(0.111,0.043,0.009)*s.w;
    var c: vec3f = lightAt(point,normal,ray,base,1.51,87.0);
    if (kind<4) {
        var rim: f32 = pow(1.0-sat(dot(normal,-ray)),2.41);
        var bulb: f32 = bell(length(point-lamp(0.0))*0.397);
        var patina: vec3f = vec3f(0.061,0.029,0.011)*uniforms.weathering*(0.21+0.79*s.z);
        c += (patina+vec3f(0.021,0.053,0.107)*rim)*(0.79+0.71*s.x);
        c += sodium()*(0.039+0.373*rim)*bulb*(0.27+0.87*s.z);
    }
    if (kind>=10) {
        var r: vec3f = reflect(ray,normal);
        var edge: f32 = bell((r.y-0.519)*6.31);
        c += vec3f(0.059,0.071,0.113)*s.z*sat(r.z);
        c += mix(vec3f(0.39,0.511,0.719),sodium(),sat(0.5-r.x))*(0.691+seed*0.471)*edge;
    }
    return vec4f(mix(bg.rgb,haze(c,ray,nearest),coverage),nearest-clipT);
}

fn shadeMember(hit: vec3f, eye: vec3f, ray: vec3f) -> vec3f {
    var p: vec3f = eye+hit.x*ray;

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

    var coord: vec2f = q.xy;
    if (edge.x<min(edge.y,edge.z)) { coord = q.zy; }
    if (edge.y<min(edge.x,edge.z)) { coord = q.xz; }
    var s: vec4f = wash(coord*vec2f(1.713,0.631));
    var m: vec4f = wash(coord*4.731);
    var albedo: vec3f = vec3f(0.381,0.211,0.099);
    var gloss: f32 = 0.471;
    if (key==1.0) {
        var wet: vec4f = wash(coord*vec2f(4.91,0.117));
        var knot: vec4f = wash(coord*vec2f(2.117,0.559));
        var grain: f32 = coord.x+0.011*(wet.y-0.5)+0.037*(knot.x-0.5);
        var tip: f32 = 1.0-smoothstep(7.0,22.0,hit.x);
        var check: vec4f = wash(vec2f(grain*12.11,coord.y*0.49));
        var groove: f32 = sat(0.731*check.y+0.519*wet.z-0.171*check.x);
        var plank: f32 = smoothstep(0.591,0.749,0.71*wet.y+0.29*knot.x);
        var fibre: f32 = mix(0.531,groove,tip);
        albedo = mix(vec3f(0.097,0.067,0.051),vec3f(0.461,0.283,0.159),sat(0.591*wet.x+0.539*s.y));
        albedo *= (0.61+0.97*fibre)*(1.0-0.737*plank);
        albedo *= (0.613+0.61*m.z)*(0.471+0.53*smoothstep(0.0,0.817,p.y));
        normal = normalize(normal+u.xyz*0.167*(fibre-0.49)+w.xyz*0.109*(m.y-0.53));
        gloss = 0.19+0.571*wet.x*uniforms.rain;
    }
    if (key==2.0) {
        albedo = mix(vec3f(0.073,0.081,0.111),vec3f(0.317,0.081,0.031),s.w);
        gloss = 1.37;
    }
    if (key==3.0) {
        // The stepped face has a high water line and fractured mortar.
        var stoneUV: vec2f = coord*vec2f(0.631,0.917);
        stoneUV.x += floor(stoneUV.y)*0.479+0.043*(m.x-0.5);
        var lip: vec2f = fract(stoneUV)-vec2f(0.5);
        var cut: vec2f = abs(lip)-vec2f(0.451);
        var grout: f32 = smoothstep(-0.021,0.046,max(cut.x,cut.y)+0.097*(m.z-0.5));
        var wet: vec4f = wash(vec2f(p.z*3.47,p.y*0.213));
        var stone: vec4f = wash(vec2f(p.z,p.y)*5.791);
        var tideColor: vec3f = mix(vec3f(0.086,0.091,0.103),vec3f(0.167,0.169,0.181),hashCell(vec2i(floor(stoneUV))));
        var seep: f32 = sat(wet.y*1.871-0.561+0.263*m.y);
        var tidal: f32 = 1.0-smoothstep(0.81,2.671,p.y+0.59*(wet.x-0.5));
        var algae: f32 = tidal*smoothstep(0.27,0.691,wet.w+0.33*s.y);
        var mica: f32 = smoothstep(0.531,0.891,0.63*stone.z+0.37*m.z);
        albedo = tideColor*(0.471+0.83*s.z+0.37*stone.z)*(1.0-grout*0.73);
        albedo *= 1.13-0.41*seep-0.291*tidal;
        albedo = mix(albedo,vec3f(0.063,0.103,0.043)*(0.37+0.891*m.z),algae*0.79);
        albedo += vec3f(0.091,0.047,0.023)*smoothstep(0.651,0.879,wet.x)*seep*uniforms.weathering;
        var bump: vec2f = sign(lip)*exp(-vec2f(719.0)*cut*cut)*(0.121+0.13*stone.z);
        var chisel: vec3f = vec3f(0.0,bump.y+0.247*(stone.z-0.5),bump.x+0.21*(m.y-0.5));
        normal = normalize(normal+chisel*abs(normal.x));
        gloss = 0.273+0.617*seep+0.717*mica;
    }
    if (key==5.0) {
        // Water darkens the checks in the end grain and between tiers.
        var grain: vec2f = coord*vec2f(1.17,9.31);
        var wood: vec4f = wash(grain+vec2f(0.29*s.x,0.413*s.y));
        var crack: f32 = smoothstep(0.531,0.791,wood.x+0.139*m.y);
        var chip: f32 = smoothstep(0.73,1.03,abs(st.y)+0.131*(s.x-0.5));
        albedo = mix(vec3f(0.071,0.051,0.039),vec3f(0.419,0.239,0.103),sat(0.31*s.x+0.79*wood.z));
        albedo *= (1.0-0.71*crack)*(1.0-0.47*chip)*(0.39+0.731*m.z);
        gloss = 0.47+uniforms.rain*0.61;
    }
    if (key==4.0) {
        var glass: f32 = sat(0.671+0.931*s.x-0.211*abs(st.x));
        var intensity: f32 = 9.71;
        if (p.y>7.0) { intensity = 4.611; }
        return sodium()*vec3f(1.0,0.817,0.39)*intensity*glass;
    }
    var tang: vec3f = normalize(cross(normal,vec3f(0.371,0.271,0.871)));
    var b: vec3f = cross(normal,tang);
    var n: vec3f = normalize(normal+0.231*(s.z-0.5)*tang+0.211*(m.x-0.5)*b);
    var chamfer: vec3f = smoothstep(vec3f(0.941),vec3f(1.0),abs(st))*sign(st);
    n = normalize(n+0.531*(chamfer.x*u.xyz+chamfer.y*v.xyz+chamfer.z*w.xyz));
    var c: vec3f = lightAt(p,n,ray,albedo*(0.311+0.311*m.z+0.711*s.x),gloss,47.0);
    if (key==1.0 || key==2.0) {
        var grazed: f32 = max(max(abs(st.x)*abs(st.y),abs(st.x)*abs(st.z)),abs(st.z)*abs(st.y));
        var rim: f32 = smoothstep(0.931,0.999,grazed+0.053*(s.y-0.5));
        var worn: f32 = rim*(0.119+0.81*m.z);
        c += (sodium()*0.711+vec3f(0.079,0.131,0.251))*worn*sat(n.y+0.371);
        if (key==1.0) {
            var fastener: f32 = length(vec2f(q.x,abs(q.y)-size.y+0.217));
            c *= 0.311+0.71*smoothstep(0.039,0.077,fastener);
            c += vec3f(0.411,0.29,0.171)*bell((fastener-0.041)*173.1);
            c += vec3f(0.129,0.089,0.069)*smoothstep(0.39,0.731,s.y);
            c += sodium()*0.547*smoothstep(0.61,0.99,abs(st.x))*(0.219+0.771*m.z)*sat(-st.x);
            c *= 0.471+0.581*sat(0.89*m.y+0.39*s.y);
        } else if (p.y<0.711 && p.x< -0.471 && normal.z< -0.531) {
            var face: vec2f = vec2f(q.x,abs(q.y)-0.117);
            var rivet: f32 = length(vec2f(abs(face.x)-0.139,face.y));
            c += vec3f(0.217,0.171,0.131)*bell((rivet-0.037)*219.0)*sat(0.471+face.y*11.13);
            c += vec3f(0.151,0.063,0.019)*m.w*s.y;
        }
    } else if (key==3.0) {
        var line: f32 = smoothstep(0.943,1.0,st.y+0.061*(s.z-0.531));
        c += vec3f(0.049,0.071,0.099)*line*(0.179+0.811*m.z)*sat(0.279+0.731*s.y);
        // Vertical runoff breaks up the courses below the metal cap.
        var leach: vec4f = wash(vec2f(p.z*2.117,p.y*0.137));
        var track: f32 = smoothstep(0.381,0.691,0.79*leach.y+0.273*s.y);
        var chalk: f32 = smoothstep(0.39,0.73,m.y+0.19*m.w);
        var shoulder: f32 = bell((fract((p.z-7.528)/9.222+0.5)-0.5)*3.711);
        var drain: f32 = 0.21+0.73*smoothstep(0.17,0.713,track+0.131*s.w);
        c *= (0.339+0.551*shoulder)*(1.19-0.591*drain);
        c += (vec3f(0.031,0.049,0.097)*chalk+vec3f(0.019,0.043,0.011)*leach.w)*(0.131+0.869*track);
        c += vec3f(0.093,0.081,0.063)*line*chalk*(0.21+0.711*s.z);
        var mist: f32 = smoothstep(0.611,0.87,0.611*s.z+0.39*m.z+0.079*leach.x);
        c += (vec3f(0.109,0.141,0.209)+sodium()*0.43*shoulder)*mist*drain;
        var salt: f32 = smoothstep(0.479,0.827,s.z*0.57+m.z*0.43);
        c += vec3f(0.061,0.089,0.131)*salt*(0.131+0.617*uniforms.rain)*sat(1.27-0.33*p.y);
    }
    if (key==5.0) {
        var edgeLight: f32 = smoothstep(0.73,0.997,st.y+0.173*(m.y-0.5));
        c += (sodium()*0.187+vec3f(0.031,0.073,0.119))*edgeLight*(0.311+0.791*m.z);
        c += (vec3f(0.393,0.227,0.132)+0.371*sodium())*albedo*(0.431+0.531*s.z);
        var growth: f32 = smoothstep(0.311,0.713,m.x+s.w*0.17)*(1.0-smoothstep(0.091,0.781,p.y));
        c *= mix(vec3f(0.777),vec3f(0.417,0.591,0.319),growth)*(0.191+0.809*smoothstep(-1.0,-0.57,st.y));
    }
    if (key==2.0 && p.y<0.11 && size.z>33.0 && p.x>0.0) {
        var strip: f32 = smoothstep(0.03,0.071,p.y);
        var score: f32 = 0.24+0.751*wash(p.xz*vec2f(7.119,0.073)).y;
        var railGlint: vec3f = mix(vec3f(0.261,0.379,0.597),sodium(),sat(0.19+0.71*s.x));
        var flash: f32 = bell((fract((p.z-3.6)/7.113+0.5)-0.5)*6.417);
        c += railGlint*strip*score*sat(n.y+0.531)*(0.131+0.497*flash+0.617*m.z);
        c += vec3f(0.327,0.477,0.721)*score*smoothstep(0.71,0.99,abs(st.x))*strip*sat(n.y);
    }
    return c*(0.37+0.71*smoothstep(0.0,0.341,p.y));
}
fn berth(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    var stopT: f32 = limit;
    if (!rigChanged() && ray.y>0.001 && eye.y<0.619) {
        var t: f32 = (0.619-eye.y)/ray.y;
        var p: vec3f = eye+ray*t;
        if (p.z<65.31 && p.x>=skin(0.619,p.z)) { stopT = min(stopT,t); }
    }
    var wall: f32 = shell(eye,ray,stopT);
    var hit: vec3f = trace(eye,ray,wall);
    if (hit.y>=0.0) { return vec4f(haze(shadeMember(hit,eye,ray),ray,hit.x),hit.x); }
    if (stopT==wall && stopT<limit) { return vec4f(0.009,0.005,0.003,stopT); }
    if (wall<limit) { return vec4f(haze(plating(eye+ray*wall,ray),ray,wall),wall); }
    return vec4f(storm(ray),limit);
}

// Aft drydock headwall, riveted caisson boat gate, overhead hoist gantry,
// and floodlit pump house closing the slipway behind the rails (z < -12).
fn aftBox(eye: vec3f, inv: vec3f, lo: vec3f, hi: vec3f, limit: f32) -> vec4f {
    let t0: vec3f = (lo - eye) * inv;
    let t1: vec3f = (hi - eye) * inv;
    let n0: vec3f = min(t0, t1);
    let f0: vec3f = max(t0, t1);
    let tN: f32 = max(n0.x, max(n0.y, n0.z));
    let tF: f32 = min(f0.x, min(f0.y, f0.z));
    if (tF <= max(0.001, tN) || tN >= limit || tN <= 0.001) {
        return vec4f(limit, 0.0, 0.0, 1.0);
    }
    var n: vec3f = vec3f(0.0, 0.0, select(1.0, -1.0, inv.z > 0.0));
    if (n0.x >= n0.y && n0.x >= n0.z) {
        n = vec3f(select(1.0, -1.0, inv.x > 0.0), 0.0, 0.0);
    } else if (n0.y >= n0.z) {
        n = vec3f(0.0, select(1.0, -1.0, inv.y > 0.0), 0.0);
    }
    return vec4f(tN, n);
}

fn aftCylY(eye: vec3f, ray: vec3f, center: vec2f, ySpan: vec2f, rad: f32, limit: f32) -> vec4f {
    let o: vec2f = eye.xz - center;
    let a: f32 = dot(ray.xz, ray.xz);
    if (a < 0.000001) { return vec4f(limit, 0.0, 0.0, 1.0); }
    let b: f32 = dot(o, ray.xz);
    let c: f32 = dot(o, o) - rad * rad;
    let disc: f32 = b * b - a * c;
    if (disc <= 0.0) { return vec4f(limit, 0.0, 0.0, 1.0); }
    let t: f32 = (-b - sqrt(disc)) / a;
    if (t <= 0.001 || t >= limit) { return vec4f(limit, 0.0, 0.0, 1.0); }
    let py: f32 = eye.y + ray.y * t;
    if (py < ySpan.x || py > ySpan.y) { return vec4f(limit, 0.0, 0.0, 1.0); }
    let nr: vec2f = o + ray.xz * t;
    let un: vec2f = nr / max(0.00001, length(nr));
    return vec4f(t, un.x, 0.0, un.y);
}

fn aftOverlap(eye: vec3f, inv: vec3f, lo: vec3f, hi: vec3f, limit: f32) -> bool {
    let t0: vec3f = (lo - eye) * inv;
    let t1: vec3f = (hi - eye) * inv;
    let n0: vec3f = min(t0, t1);
    let f0: vec3f = max(t0, t1);
    let tN: f32 = max(0.001, max(n0.x, max(n0.y, n0.z)));
    let tF: f32 = min(limit, min(f0.x, min(f0.y, f0.z)));
    return tN < tF;
}

fn aftLampPos(idx: i32) -> vec3f {
    if (idx == 0) { return vec3f(-3.55, 5.64, -13.12); }
    if (idx == 1) { return vec3f(4.05, 5.64, -13.12); }
    if (idx == 2) { return vec3f(-1.45, 10.95, -16.45); }
    if (idx == 3) { return vec3f(-3.16, 2.75, -13.05); }
    return vec3f(3.72, 2.75, -13.05);
}

fn aftLampPower(idx: i32) -> f32 {
    if (idx == 2) { return 15.5; }
    if (idx >= 3) { return 6.8; }
    return 13.5;
}

fn aftLight(p: vec3f, n: vec3f, ray: vec3f, base: vec3f, gloss: f32, tight: f32) -> vec3f {
    var c: vec3f = lightAt(p, n, ray, base, gloss, tight);
    let r: vec3f = reflect(ray, n);
    let fresnel: f32 = 0.119 + 0.881 * pow(1.0 - sat(-dot(ray, n)), 5.0);
    for (var i: i32 = 0; i < 5; i++) {
        let delta: vec3f = aftLampPos(i) - p;
        let dist: f32 = dot(delta, delta);
        let l: vec3f = delta * inverseSqrt(max(0.00001, dist));
        let ndotl: f32 = sat(dot(l, n));
        let spec: f32 = pow(sat(dot(r, l)), tight);
        let power: f32 = aftLampPower(i) / (0.65 + dist);
        c += sodium() * power * (base * (0.14 + ndotl) + vec3f(gloss * spec * (0.38 + 3.4 * fresnel)));
    }
    return c;
}

fn aftHalos(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var sum: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i < 5; i++) {
        let lp: vec3f = aftLampPos(i);
        let p: vec3f = lp - eye;
        let d: f32 = dot(ray, p);
        if (d > limit + 0.12 || d < 0.15) { continue; }
        let r: vec3f = p - d * ray;
        let ds: f32 = dot(r, r);
        let scale: f32 = select(1.0, 0.52, i >= 3);
        let cone: f32 = (0.42 + 0.017 * d) * scale;
        var amount: f32 = 0.42 * exp(-ds / (cone * cone)) + 3.8 * exp(-ds * select(34.0, 62.0, i >= 3));
        let skirt: f32 = bell((r.x - 0.18 * r.y) / (0.16 + 0.28 * abs(r.y)));
        amount += 0.17 * skirt * bell((r.y + 0.62 * scale) * (0.68 / scale)) * uniforms.rain;
        sum += sodium() * amount * (scale * 11.2 / (6.8 + d));
    }
    return sum;
}

fn aftTangent(n: vec3f) -> vec3f {
    if (abs(n.y) > 0.5) { return vec3f(1.0, 0.0, 0.0); }
    let raw: vec3f = cross(vec3f(0.0, 1.0, 0.0), n);
    return raw / max(0.00001, length(raw));
}

fn aftShade(p: vec3f, n: vec3f, ray: vec3f, mat: i32, t: f32) -> vec3f {
    var uv: vec2f = p.xy;
    if (abs(n.x) > 0.5) { uv = p.zy; }
    else if (abs(n.y) > 0.5) { uv = p.xz; }
    let s: vec4f = wash(uv * vec2f(1.45, 0.72));
    let m: vec4f = wash(uv * 4.35);

    // 4: Glowing multi-pane industrial windows (pump house & control bay).
    if (mat == 4) {
        let isMonitor: bool = p.y > 11.75;
        let isAnnex: bool = p.x > 2.20;
        let grid: vec2f = select(
            select(vec2f(p.x * 1.85, (p.y - 7.35) * 1.32), vec2f(p.x * 1.15, (p.y - 7.95) * 1.45), isAnnex),
            vec2f(p.x * 1.45, (p.y - 11.88) * 1.65),
            isMonitor
        );
        let cell: vec2f = floor(grid);
        let f: vec2f = abs(fract(grid) - vec2f(0.5));
        let mullion: f32 = smoothstep(0.415, 0.455, max(f.x, f.y));
        let paneSeed: f32 = hashCell(vec2i(cell + vec2f(31.0, 17.0)));
        let litPane: f32 = mix(0.42, 1.18, smoothstep(0.12, 0.88, paneSeed));
        let innerGlow: f32 = 0.66 + 0.42 * s.x - 0.28 * length(f);
        let glass: vec3f = sodium() * vec3f(1.0, 0.805, 0.38) * select(6.8, 4.4, isMonitor) * litPane * sat(innerGlow);
        let frame: vec3f = aftLight(p, n, ray, vec3f(0.055, 0.062, 0.075), 0.85, 64.0);
        return mix(glass, frame, mullion);
    }

    // 6: Sodium floodlamp and bulkhead sconce bulbs.
    if (mat == 6) {
        return sodium() * vec3f(1.0, 0.84, 0.44) * 9.2 * (0.72 + 0.28 * s.x);
    }

    var albedo: vec3f = vec3f(0.12, 0.13, 0.14);
    var gloss: f32 = 0.45;
    var tight: f32 = 48.0;
    var normal: vec3f = n;

    if (mat == 1) {
        // Stepped wet granite ashlar masonry matching shadeMember key == 3.0.
        var stoneUV: vec2f = uv * vec2f(0.58, 0.92);
        stoneUV.x += floor(stoneUV.y) * 0.479 + 0.041 * (m.x - 0.5);
        let lip: vec2f = fract(stoneUV) - vec2f(0.5);
        let cut: vec2f = abs(lip) - vec2f(0.452);
        let grout: f32 = smoothstep(-0.020, 0.045, max(cut.x, cut.y) + 0.092 * (m.z - 0.5));
        let wet: vec4f = wash(vec2f(uv.x * 3.15, p.y * 0.213));
        let stone: vec4f = wash(uv * 5.65);
        let baseStone: vec3f = mix(vec3f(0.084, 0.090, 0.104), vec3f(0.165, 0.168, 0.180), hashCell(vec2i(floor(stoneUV))));
        let seep: f32 = sat(wet.y * 1.82 - 0.54 + 0.25 * m.y);
        let tidal: f32 = 1.0 - smoothstep(0.85, 2.75, p.y + 0.55 * (wet.x - 0.5));
        let algae: f32 = tidal * smoothstep(0.28, 0.69, wet.w + 0.32 * s.y);
        let mica: f32 = smoothstep(0.54, 0.89, 0.62 * stone.z + 0.38 * m.z);
        albedo = baseStone * (0.48 + 0.80 * s.z + 0.36 * stone.z) * (1.0 - grout * 0.72);
        albedo *= 1.12 - 0.40 * seep - 0.28 * tidal;
        albedo = mix(albedo, vec3f(0.060, 0.102, 0.044) * (0.38 + 0.86 * m.z), algae * 0.76);
        albedo += vec3f(0.088, 0.046, 0.022) * smoothstep(0.65, 0.88, wet.x) * seep * uniforms.weathering;
        let bump: vec2f = vec2f(select(1.0, -1.0, lip.x < 0.0), select(1.0, -1.0, lip.y < 0.0)) * exp(-vec2f(620.0) * cut * cut) * (0.11 + 0.11 * stone.z);
        let tA: vec3f = aftTangent(n);
        let tB: vec3f = cross(n, tA);
        normal = normalize(n + tA * (bump.x + 0.18 * (m.y - 0.5)) + tB * (bump.y + 0.20 * (stone.z - 0.5)));
        gloss = 0.28 + 0.58 * seep + 0.65 * mica * uniforms.rain;
        tight = 44.0;
    } else if (mat == 2) {
        // Riveted cobalt-slate & rusted industrial steel (caisson gate, girders, gantry, stacks).
        var plates: vec2f = uv * vec2f(0.52, 0.96);
        plates.x += floor(plates.y) * 0.43;
        let edge: vec2f = fract(plates) - vec2f(0.5);
        let wall: vec2f = (vec2f(0.5) - abs(edge)) / vec2f(0.52, 0.96);
        let joint: f32 = min(wall.x, wall.y);
        let bolt: vec2f = select(
            vec2f(fract(uv.x * 8.8) - 0.5, (wall.y - 0.056) * 8.8),
            vec2f((wall.x - 0.052) * 8.8, fract(uv.y * 8.8) - 0.5),
            wall.x < wall.y
        );
        let head: f32 = 1.0 - smoothstep(0.14, 0.23, length(bolt));
        let stains: vec4f = wash(vec2f(uv.x * 3.4, p.y * 0.19));
        let rivulet: vec4f = wash(vec2f(uv.x * 16.0, uv.y * 0.72 + 8.0 * fract(uniforms.time)));
        let bead: f32 = smoothstep(0.71, 0.84, rivulet.x) * smoothstep(0.42, 0.60, s.y) * uniforms.rain;
        let flake: f32 = smoothstep(0.50, 0.78, stains.y + 0.24 * m.w) * (0.45 + 0.72 * uniforms.weathering);
        let jointRust: f32 = (1.0 - smoothstep(0.010, 0.11, joint)) * (0.30 + 0.40 * uniforms.weathering);
        let decay: f32 = sat(m.w * (0.20 + 0.58 * s.y) + 0.18 * s.w + 0.30 * flake + jointRust);
        let paint: vec3f = vec3f(0.036, 0.072, 0.155) * (0.72 + 0.40 * hashCell(vec2i(floor(plates)))) * (0.45 + 0.65 * m.y);
        let rust: vec3f = mix(vec3f(0.15, 0.052, 0.025), vec3f(0.35, 0.118, 0.034), smoothstep(0.28, 0.78, s.z * 0.6 + m.y * 0.4));
        albedo = mix(paint, rust, decay) * (0.22 + 0.78 * smoothstep(0.002, 0.022, joint));
        albedo = mix(albedo, vec3f(0.16, 0.095, 0.06), head);
        albedo *= (1.0 - 0.48 * bead) * (0.76 + 0.44 * stains.y);
        // Sluice culvert grille slats near lower caisson gate leaves.
        if (p.z < -14.35 && p.y > 0.52 && p.y < 1.92 && (abs(p.x + 1.55) < 0.72 || abs(p.x - 2.15) < 0.72)) {
            let grate: f32 = smoothstep(0.28, 0.42, abs(fract(p.x * 7.5) - 0.5));
            albedo *= 0.22 + 0.78 * grate;
        }
        let tA: vec3f = aftTangent(n);
        let tB: vec3f = cross(n, tA);
        normal = normalize(n + tA * (0.14 * (s.y - 0.5) + bead * 0.07 + head * bolt.x * 1.8)
                             + tB * (0.14 * (m.x - 0.5) + head * bolt.y * 1.8));
        gloss = 0.52 + 0.78 * uniforms.rain - 0.34 * decay;
        tight = 76.0;
    } else if (mat == 3) {
        // Weathered dark industrial concrete & brickwork for pump house & control annex.
        var course: vec2f = uv * vec2f(0.85, 2.15);
        course.x += floor(course.y) * 0.5;
        let cf: vec2f = abs(fract(course) - vec2f(0.5));
        let mortar: f32 = smoothstep(0.43, 0.485, max(cf.x, cf.y));
        let streak: vec4f = wash(vec2f(uv.x * 2.4, p.y * 0.16));
        let grime: f32 = sat(streak.y * 1.5 - 0.35 + 0.28 * uniforms.weathering);
        let brick: vec3f = mix(vec3f(0.078, 0.074, 0.082), vec3f(0.155, 0.125, 0.108), hashCell(vec2i(floor(course))));
        albedo = brick * (0.48 + 0.72 * s.z) * (1.0 - 0.52 * mortar) * (1.08 - 0.42 * grime);
        let tA: vec3f = aftTangent(n);
        let tB: vec3f = cross(n, tA);
        normal = normalize(n + tA * 0.16 * (m.x - 0.5) + tB * 0.16 * (s.z - 0.5));
        gloss = 0.24 + 0.46 * grime * uniforms.rain;
        tight = 38.0;
    } else if (mat == 5) {
        // Water-logged timber rail bumper chocks matching shadeMember key == 5.0.
        let wood: vec4f = wash(uv * vec2f(1.2, 8.8) + vec2f(0.28 * s.x, 0.39 * s.y));
        let crack: f32 = smoothstep(0.54, 0.79, wood.x + 0.14 * m.y);
        albedo = mix(vec3f(0.068, 0.049, 0.036), vec3f(0.39, 0.22, 0.098), sat(0.32 * s.x + 0.76 * wood.z));
        albedo *= (1.0 - 0.68 * crack) * (0.42 + 0.68 * m.z);
        gloss = 0.44 + 0.58 * uniforms.rain;
        tight = 44.0;
    }

    var col: vec3f = aftLight(p, normal, ray, albedo, gloss, tight);
    // Ground contact and architectural overhang occlusion.
    let floorAO: f32 = 0.38 + 0.62 * smoothstep(0.0, 0.42, p.y);
    let deckAO: f32 = 1.0 - 0.42 * (1.0 - smoothstep(0.0, 0.55, abs(p.y - 6.18))) * smoothstep(-15.5, -13.6, p.z);
    let corniceAO: f32 = 1.0 - 0.34 * (1.0 - smoothstep(0.0, 0.48, abs(p.y - 11.40))) * smoothstep(-17.8, -16.2, p.z);
    // Soft amber interior bounce on the recessed window surrounds.
    let winGlow: f32 = (bell((p.y - 9.05) * 0.62) * smoothstep(-7.2, -5.8, p.x) * (1.0 - smoothstep(1.2, 2.2, p.x))
                      + bell((p.y - 8.55) * 1.15) * smoothstep(2.4, 3.2, p.x) * (1.0 - smoothstep(7.4, 8.4, p.x)))
                      * smoothstep(-17.8, -16.8, p.z);
    col += sodium() * vec3f(0.18, 0.14, 0.08) * albedo * winGlow;
    return haze(col * floorAO * deckAO * corniceAO, ray, t);
}

fn aftYard(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    if (!rigChanged()) { return hit; }
    let safeRay: vec3f = vec3f(
        select(0.0000001, ray.x, abs(ray.x) > 0.0000001),
        select(0.0000001, ray.y, abs(ray.y) > 0.0000001),
        select(0.0000001, ray.z, abs(ray.z) > 0.0000001)
    );
    let inv: vec3f = vec3f(1.0) / safeRay;
    let outerLo: vec3f = vec3f(-10.1, -0.1, -24.5);
    let outerHi: vec3f = vec3f(12.1, 16.5, -12.02);
    if (!aftOverlap(eye, inv, outerLo, outerHi, hit.w)) {
        return hit;
    }

    var bestT: f32 = hit.w;
    var bestN: vec3f = vec3f(0.0, 0.0, 1.0);
    var bestMat: i32 = 0;
    var h: vec4f = vec4f(0.0);

    // Sub-box A: Lower stepped headwall, altar stairs, rail chocks, and riveted caisson boat gate.
    if (aftOverlap(eye, inv, vec3f(-10.1, -0.1, -24.2), vec3f(12.1, 6.65, -12.02), bestT)) {
        // Port stepped masonry return closing wall g=13 seamlessly at z = -12.05.
        h = aftBox(eye, inv, vec3f(-10.0, 0.0, -17.4), vec3f(-4.05, 0.78, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3f(-10.0, 0.78, -17.4), vec3f(-4.46, 1.56, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3f(-10.0, 1.56, -17.4), vec3f(-4.88, 2.35, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3f(-10.0, 2.35, -17.4), vec3f(-5.35, 6.32, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

        // Monumental granite gate piers framing the recessed caisson gate.
        h = aftBox(eye, inv, vec3f(-4.48, 0.0, -17.4), vec3f(-3.24, 6.32, -12.60), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3f(3.82, 0.0, -17.4), vec3f(5.12, 6.32, -12.60), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

        // Starboard stepped masonry headwall extending behind the curved hull to x = +12.
        h = aftBox(eye, inv, vec3f(4.52, 0.0, -17.4), vec3f(12.0, 0.85, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3f(4.82, 0.85, -17.4), vec3f(12.0, 1.75, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3f(5.10, 1.75, -17.4), vec3f(12.0, 6.32, -12.05), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

        // Continuous upper granite quay deck & rear dock coping.
        h = aftBox(eye, inv, vec3f(-10.0, 6.32, -24.0), vec3f(12.0, 6.60, -12.40), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

        // Recessed stone dock stairs along the port return corner.
        h = aftBox(eye, inv, vec3f(-5.25, 0.0, -13.25), vec3f(-3.92, 0.68, -12.08), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3f(-5.32, 0.68, -13.95), vec3f(-4.26, 1.48, -12.58), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3f(-5.40, 1.48, -14.68), vec3f(-4.58, 2.36, -13.18), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

        // Caisson sill apron and timber rail terminus bumper chocks (x = 0.211, 1.508).
        h = aftBox(eye, inv, vec3f(-3.30, 0.0, -15.30), vec3f(3.88, 0.42, -13.32), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
        h = aftBox(eye, inv, vec3f(-0.02, 0.0, -12.78), vec3f(0.44, 0.34, -12.14), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 5; }
        h = aftBox(eye, inv, vec3f(1.28, 0.0, -12.78), vec3f(1.74, 0.34, -12.14), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 5; }

        // Colossal riveted steel caisson boat gate, 4 horizontal box girders, and 3 vertical ribs.
        h = aftBox(eye, inv, vec3f(-3.28, 0.35, -15.40), vec3f(3.86, 6.18, -14.48), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(-3.28, 0.92, -14.52), vec3f(3.86, 1.24, -14.10), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(-3.28, 2.24, -14.52), vec3f(3.86, 2.56, -14.10), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(-3.28, 3.60, -14.52), vec3f(3.86, 3.92, -14.10), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(-3.28, 4.96, -14.52), vec3f(3.86, 5.28, -14.10), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(0.13, 0.35, -14.52), vec3f(0.45, 6.24, -14.00), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(-1.74, 0.35, -14.52), vec3f(-1.52, 6.18, -14.16), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(2.12, 0.35, -14.52), vec3f(2.34, 6.18, -14.16), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }

        // Pier floodlamp and lower bulkhead sconce fixtures.
        h = aftBox(eye, inv, vec3f(-3.78, 5.66, -13.34), vec3f(-3.32, 5.88, -13.02), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 6; }
        h = aftBox(eye, inv, vec3f(3.82, 5.66, -13.34), vec3f(4.28, 5.88, -13.02), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 6; }
        h = aftBox(eye, inv, vec3f(-3.28, 2.66, -13.20), vec3f(-3.08, 2.88, -12.96), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 6; }
        h = aftBox(eye, inv, vec3f(3.64, 2.66, -13.20), vec3f(3.84, 2.88, -12.96), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 6; }
    }

    // Sub-box B: Caisson service catwalk, safety rail stanchions, sluice capstans, and portal gantry.
    if (aftOverlap(eye, inv, vec3f(-4.6, 6.15, -15.5), vec3f(5.2, 11.75, -13.4), bestT)) {
        h = aftBox(eye, inv, vec3f(-4.35, 6.18, -15.40), vec3f(4.95, 6.48, -13.52), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(-4.30, 7.26, -13.66), vec3f(4.90, 7.36, -13.56), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(-4.30, 6.84, -13.64), vec3f(4.90, 6.91, -13.58), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        // Catwalk rail posts and twin sluice operating capstans.
        h = aftBox(eye, inv, vec3f(-1.72, 6.48, -14.32), vec3f(-1.42, 7.28, -14.02), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(2.02, 6.48, -14.32), vec3f(2.32, 7.28, -14.02), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(-2.60, 6.48, -13.65), vec3f(-2.51, 7.36, -13.56), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(0.24, 6.48, -13.65), vec3f(0.34, 7.36, -13.56), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(3.10, 6.48, -13.65), vec3f(3.19, 7.36, -13.56), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        // Overhead steel portal hoist gantry framing the boat gate.
        h = aftBox(eye, inv, vec3f(-4.14, 6.50, -14.22), vec3f(-3.76, 11.15, -13.78), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(4.34, 6.50, -14.22), vec3f(4.72, 11.15, -13.78), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(-4.48, 10.82, -14.34), vec3f(5.06, 11.48, -13.66), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(-0.32, 10.22, -14.24), vec3f(0.92, 10.84, -13.74), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    }

    // Sub-box C: Main floodlit drydock pump house hall, pilasters, glowing windows, monitor, and stack.
    if (aftOverlap(eye, inv, vec3f(-10.0, 6.50, -24.0), vec3f(2.35, 16.3, -16.20), bestT)) {
        h = aftBox(eye, inv, vec3f(-7.40, 6.55, -23.20), vec3f(1.98, 11.48, -17.18), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        h = aftBox(eye, inv, vec3f(-7.66, 11.38, -23.45), vec3f(2.24, 11.82, -16.86), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        // Structural masonry pilasters across the pump house front.
        h = aftBox(eye, inv, vec3f(-7.48, 6.55, -17.24), vec3f(-6.85, 11.44, -16.92), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        h = aftBox(eye, inv, vec3f(-5.20, 6.55, -17.24), vec3f(-4.68, 11.44, -16.92), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        h = aftBox(eye, inv, vec3f(-2.95, 6.55, -17.24), vec3f(-2.43, 11.44, -16.92), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        h = aftBox(eye, inv, vec3f(-0.70, 6.55, -17.24), vec3f(-0.18, 11.44, -16.92), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        h = aftBox(eye, inv, vec3f(1.46, 6.55, -17.24), vec3f(2.06, 11.44, -16.92), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        // 4 tall glowing amber multi-pane pump-house windows.
        h = aftBox(eye, inv, vec3f(-6.54, 7.45, -17.22), vec3f(-5.50, 10.52, -17.06), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 4; }
        h = aftBox(eye, inv, vec3f(-4.34, 7.45, -17.22), vec3f(-3.28, 10.52, -17.06), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 4; }
        h = aftBox(eye, inv, vec3f(-2.10, 7.45, -17.22), vec3f(-1.04, 10.52, -17.06), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 4; }
        h = aftBox(eye, inv, vec3f(0.14, 7.45, -17.22), vec3f(1.16, 10.52, -17.06), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 4; }
        // Upper cornice floodlamp fixture.
        h = aftBox(eye, inv, vec3f(-1.72, 10.98, -16.82), vec3f(-1.18, 11.20, -16.40), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 6; }
        // Roof clerestory lantern & glowing monitor strip.
        h = aftBox(eye, inv, vec3f(-6.35, 11.80, -21.60), vec3f(1.05, 12.92, -18.25), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(-6.05, 12.00, -18.28), vec3f(0.75, 12.56, -18.18), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 4; }
        // Port switchgear annex closing the far left quay.
        h = aftBox(eye, inv, vec3f(-9.85, 6.55, -22.20), vec3f(-7.42, 9.15, -17.60), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        // Tall riveted pump-house exhaust stack & external dewatering riser.
        h = aftCylY(eye, ray, vec2f(-6.10, -20.60), vec2f(11.6, 15.6), 0.54, bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftCylY(eye, ray, vec2f(-4.48, -16.55), vec2f(6.55, 10.8), 0.23, bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    }

    // Sub-box D: Starboard control annex, harbourmaster ribbon windows, and vent stack.
    if (aftOverlap(eye, inv, vec3f(2.15, 6.50, -23.0), vec3f(11.8, 13.8, -16.20), bestT)) {
        h = aftBox(eye, inv, vec3f(2.38, 6.55, -22.50), vec3f(8.85, 9.65, -17.35), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
        h = aftBox(eye, inv, vec3f(2.18, 9.56, -22.70), vec3f(9.08, 9.94, -17.08), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftBox(eye, inv, vec3f(2.92, 7.98, -17.38), vec3f(7.68, 9.08, -17.24), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 4; }
        h = aftBox(eye, inv, vec3f(8.85, 6.55, -21.60), vec3f(11.60, 8.35, -17.65), bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftCylY(eye, ray, vec2f(7.65, -19.50), vec2f(9.8, 13.4), 0.35, bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
        h = aftCylY(eye, ray, vec2f(5.25, -16.55), vec2f(6.55, 9.4), 0.22, bestT);
        if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    }

    let halo: vec3f = aftHalos(eye, ray, bestT);
    if (bestMat == 0) {
        return vec4f(hit.rgb + halo, hit.w);
    }
    let p: vec3f = eye + ray * bestT;
    let col: vec3f = aftShade(p, bestN, ray, bestMat, bestT) + halo;
    return vec4f(col, bestT);
}

// Adjacent quays and the lofts across the channel. The index travels
// with the closest intersection so the material is evaluated only once.
fn pierBlock(eye: vec3f, inv: vec3f, center: vec3f, extent: vec3f, material: f32, best: vec4f) -> vec4f {
    var blockHit: vec4f = aftBox(eye,inv,center-extent,center+extent,best.w);
    if (blockHit.x>=best.w) { return best; }
    var face: f32 = dot(blockHit.yzw,vec3f(1.0,3.0,2.0));
    return vec4f(face,material,center.y+extent.y,blockHit.x);
}

fn piers(eye: vec3f, ray: vec3f, scene: vec4f) -> vec4f {
    var inv: vec3f = (step(vec3f(0.0),ray)*2.0-vec3f(1.0))/max(abs(ray),vec3f(0.000001));
    var best: vec4f = vec4f(0.0,0.0,0.0,scene.w);
    best = pierBlock(eye,inv,vec3f(-5.511,6.936,67.471),vec3f(0.039,0.905,0.039),4.0,best);
    for (var k: i32 = 0; k<2; k++) {
        var side: f32 = 2.0*f32(k)-1.0;
        var lip: f32 = 4.71+11.53*side;
        var x: f32 = lip+side*9.33;
        var yard: vec3f = vec3f(x,6.11,27.0);
        var halfSize: vec3f = vec3f(10.1,8.11,45.91);
        if (!aftOverlap(eye,inv,yard-halfSize,yard+halfSize,best.w)) { continue; }
        var top: f32 = 5.841-0.47*side;
        best = pierBlock(eye,inv,vec3f(x,top-3.17,27.0),vec3f(9.37,3.17,44.19),1.0,best);
        best = pierBlock(eye,inv,vec3f(lip,top-0.113,27.0),vec3f(0.197,0.17,44.21),2.0,best);
        for (var j: i32 = 0; j<5; j++) {
            var lane: f32 = f32(j);
            var z: f32 = -7.0+lane*17.1;
            var h: f32 = 1.77+0.51*sin(41.7*lane+side);
            var rack: f32 = lip+side*11.1;
            best = pierBlock(eye,inv,vec3f(rack,top+h,z),vec3f(4.93,h,7.89),3.0,best);
            best = pierBlock(eye,inv,vec3f(rack,top+2.0*h,z),vec3f(5.27,0.11,8.21),4.0,best);
            best = pierBlock(eye,inv,vec3f(rack-side*2.0,top+2.0*h+0.43,z+4.1),vec3f(0.71,0.37,1.71),2.0,best);
            var pole: vec3f = vec3f(lip+side*1.25,top+2.33,z+3.61);
            best = pierBlock(eye,inv,pole,vec3f(0.048,2.33,0.048),4.0,best);
            best = pierBlock(eye,inv,pole+vec3f(-side*0.29,2.31,0.0),vec3f(0.431,0.109,0.227),5.0,best);
        }
    }
    // The gate closes off the drained berth. Across the inlet the scale
    // and spacing of the foundries change with distance from the slip.
    for (var j: i32 = 0; j<3; j++) {
        var dir: f32 = 2.0*f32(j)-2.0;
        var base: vec3f = vec3f(5.0,0.0,138.0);
        var along: vec3f = vec3f(1.0,0.0,0.0);
        if (j!=1) {
            base = vec3f(5.0+dir*42.7,0.0,38.0);
            along = vec3f(0.0,0.0,1.0);
        }
        var broad: vec3f = vec3f(along.z,0.0,along.x);
        for (var i: i32 = -5; i<=5; i++) {
            var cell: f32 = f32(i);
            var center: vec3f = base+along*(cell*18.71)+broad*(6.41*sin(cell*13.1+dir));
            var size: f32 = 3.01+2.53*sin(cell*61.73+dir+1.41);
            center.y = size-0.31;
            best = pierBlock(eye,inv,center,along*8.911+broad*4.03+vec3f(0.0,size,0.0),6.0,best);
            best = pierBlock(eye,inv,center+along*3.81+vec3f(0.0,3.73,0.0),vec3f(0.79,size+3.97,0.79),7.0,best);
        }
    }
    if (best.w>=scene.w) { return scene; }
    var n: vec3f = vec3f(0.0);
    n.x = sign(best.x)*(1.0-step(1.5,abs(best.x)));
    n.z = sign(best.x)*(1.0-step(0.5,abs(abs(best.x)-2.0)));
    n.y = sign(best.x)*step(2.5,abs(best.x));
    var p: vec3f = eye+ray*best.w;
    var st: vec2f = vec2f(p.z,p.y);
    if (abs(n.z)>0.5) { st = p.xy; }
    if (abs(n.y)>0.5) { st = p.xz; }
    var scale: vec4f = wash(st*0.73);
    var rust: vec4f = wash(st*vec2f(3.47,1.71));
    var wall: f32 = 1.0-abs(n.y);
    var below: f32 = best.z-p.y;
    var grit: f32 = 0.31+0.37*rust.z+0.54*scale.x;
    var tint: vec3f = mix(vec3f(0.213,0.251,0.319),vec3f(0.41,0.147,0.059),scale.w*uniforms.weathering);
    var rim: f32 = smoothstep(0.437,0.49,abs(fract(st.x*0.53)-0.5));
    var joint: f32 = smoothstep(0.457,0.49,abs(fract(st.y*0.71)-0.5));
    var base: vec3f = tint*grit*(1.0-0.49*max(rim,joint));
    var emission: vec3f = vec3f(0.0);
    if (best.y==1.0) {
        var line: f32 = abs(abs(p.x-4.71)-8.94);
        var track: f32 = (1.0-smoothstep(0.051,0.09,line))*(1.0-wall);
        base = mix(base,vec3f(0.691,0.41,0.079),track*grit);
        base *= 0.33+0.67*smoothstep(0.0,2.17,p.y+scale.x);
        var glow: f32 = bell((fract((p.z+5.0)/17.1+0.5)-0.5)*8.11);
        emission += sodium()*(0.117*glow*grit*bell((line-1.3)*0.49));
    } else if (best.y==2.0) {
        var stripe: f32 = smoothstep(0.41,0.49,fract(1.71*st.x+1.11*st.y));
        base = mix(vec3f(0.061,0.071,0.087),vec3f(0.89,0.47,0.039),stripe)*grit;
    } else if (best.y==3.0 || best.y==6.0) {
        var glass: vec2f = vec2f(st.x*0.91,below*1.23);
        var edge: vec2f = abs(fract(glass)-vec2f(0.5));
        var panes: f32 = (1.0-smoothstep(0.33,0.43,edge.x))*(1.0-smoothstep(0.17,0.29,edge.y));
        var lit: f32 = hashCell(vec2i(floor(glass)));
        var row: f32 = smoothstep(0.57,0.73,below)*(1.0-smoothstep(2.51,2.61,below));
        var sheet: f32 = 0.79+0.21*sin(st.x*39.7);
        base *= vec3f(0.47,0.73,1.03)*sheet;
        var lampColor: vec3f = mix(sodium(),vec3f(0.51,0.831,1.61),step(0.71,lit));
        emission += lampColor*wall*row*panes*smoothstep(0.31,0.71,lit)*(0.87+1.31*rust.x);
        // Steel dock doors, hazard paint and clerestory frames.
        var bay: f32 = abs(fract(st.x/4.31+0.5)-0.5);
        var door: f32 = (1.0-smoothstep(0.271,0.301,bay))*smoothstep(1.41,1.51,below)*wall;
        var louvre: f32 = 0.43+0.31*fract(p.y*8.31);
        base = mix(base,vec3f(0.093,0.151,0.211)*louvre,door);
        emission += sodium()*wall*bell((bay-0.29)*41.7)*bell((below-1.49)*13.1);
        emission += sodium()*door*bell((below-1.62)*13.1)*0.217;
    } else if (best.y==5.0) {
        emission = (0.61+uniforms.lamps)*vec3f(1.9,2.71,5.17);
    } else if (best.y==7.0) {
        base *= 0.41+0.59*smoothstep(0.39,0.47,fract(0.37*p.y));
        emission += sodium()*2.97*(1.0-smoothstep(0.01,0.25,below));
    }
    var c: vec3f = lightAt(p,n,ray,base,0.41,27.1)+emission;
    return vec4f(haze(c,ray,best.w),best.w);
}

fn yardView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var travelDistance: f32 = length(camera()-authoredEye());
    var turnAngle: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    return smoothstep(0.0,0.61,max(travelDistance,max(turnAngle,abs(rigFov()-1.0))));
}

fn dock(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    var seen: vec4f = berth(eye,ray,limit);
    var amount: f32 = yardView();
    if (amount<=0.0) { return seen; }
    var complete: vec4f = piers(eye,ray,seen);
    complete = aftYard(eye,ray,complete);
    // A hit at the floor limit must retain that exact depth. Rounding a
    // blended distance inward would discard puddles on shallow pans.
    return vec4f(mix(seen.rgb,complete.rgb,amount),complete.w);
}

fn lampsAt(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var sum: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j<7; j++) {
        var p: vec3f = lamp(f32(j))-eye;
        var d: f32 = dot(ray,p);
        if (d>limit+0.47 || d<0.1) { continue; }
        var r: vec3f = p-d*ray;
        var ds: f32 = dot(r,r);
        var cone: f32 = 0.47+0.019*d;
        var amount: f32 = 0.471*exp(-ds/(cone*cone))+4.417*exp(-ds*36.7);
        var skirt: f32 = bell((r.x-0.23*r.y)/(0.17+0.29*abs(r.y)));
        skirt *= mix(1.0,exp(-0.27*r.z*r.z),yardView());
        amount += 0.197*skirt*bell((r.y+0.689)*0.637)*uniforms.rain;
        sum += sodium()*amount*(12.37/(7.311+d));
    }
    var reveal: f32 = yardView();
    if (reveal>0.0) {
        var cool: vec3f = vec3f(0.313,0.483,1.07)*(0.61+uniforms.lamps);
        for (var i: i32 = 0; i<2; i++) {
            var side: f32 = 2.0*f32(i)-1.0;
            for (var j: i32 = 0; j<5; j++) {
                var delta: vec3f = vec3f(4.71+12.49*side,10.481-0.47*side,-3.39+17.1*f32(j))-eye;
                var d: f32 = dot(delta,ray);
                if (d<0.1 || d>limit+0.53) { continue; }
                var h: vec3f = delta-d*ray;
                var fall: f32 = dot(h,h);
                var glow: f32 = exp(-fall/(0.51+0.0017*d*d));
                sum += reveal*cool*(0.47*glow+exp(-fall*6.03))*13.7/(11.0+d);
            }
        }
    }
    return sum;
}
fn bitt(p: vec3f) -> f32 {
    var r: f32 = length(p.xz);
    var body: f32 = max(r-0.191+0.029*sin(5.411*p.y),abs(p.y-0.279)-0.271);
    var crown: f32 = length(vec2f(max(0.0,r-0.123),p.y-0.517))-0.137;
    var footing: f32 = max(r-0.29,abs(p.y-0.097)-0.071);
    var fillet: f32 = length(vec2f(r-0.173,p.y-0.171))-0.057;
    footing = min(footing,fillet);
    var q: vec3f = abs(p)-vec3f(0.391,0.071,0.371);
    var base: f32 = length(max(q+vec3f(0.013),vec3f(0.0)))+min(0.0,max(max(q.x,q.y),q.z)+0.013)-0.013;
    var bolt: vec2f = abs(p.xz)-vec2f(0.291,0.279);
    var pin: f32 = max(length(bolt)-0.041,p.y-0.151);
    return min(min(body,crown),min(footing,min(base,pin)));
}
fn mooring(eye: vec3f, ray: vec3f, hit: vec4f) -> vec4f {
    var origin: vec3f = vec3f(-1.911,0.0,3.811);
    var o: vec3f = eye-origin;
    var mid: vec3f = o-vec3f(0.0,0.261,0.0);
    var d: f32 = -dot(mid,ray);
    var miss: vec3f = mid+ray*d;
    if (dot(miss,miss)>0.531 || d>hit.w+0.79) { return hit; }
    d = max(0.0,d-0.739);
    for (var i: i32 = 0; i<26; i++) {
        if (d>=hit.w) { break; }
        var p: vec3f = o+ray*d;
        var h: f32 = bitt(p);
        if (h<0.001) {
            var world: vec3f = p+origin;
            var e: vec2f = vec2f(0.0021,0.0);
            var n: vec3f = normalize(vec3f(bitt(p+e.xyy),bitt(p+e.yxy),bitt(p+e.yyx))-vec3f(h)+vec3f(0.0000001));
            var m: vec4f = wash(p.xy+p.zy*vec2f(0.471,0.331));
            var s: vec4f = wash((p.xy+p.zy*vec2f(0.471,0.331))*4.619);
            var normal: vec3f = normalize(n+0.317*(s.xyz-vec3f(0.5))+0.123*(m.xyz-vec3f(0.5)));
            var r: vec3f = reflect(ray,normal);
            var rust: vec3f = mix(vec3f(0.041,0.049,0.067),vec3f(0.247,0.083,0.029),m.w);
            var c: vec3f = lightAt(world,normal,ray,rust*(0.49+0.731*s.z),1.17,101.0);
            c += vec3f(0.171,0.241,0.319)*smoothstep(0.37,0.731,r.y)*(0.211+0.49*s.x+0.471*s.z);
            var scuff: f32 = bell((length(p.xz)-0.211)*29.17);
            c += vec3f(0.19,0.113,0.069)*s.w*scuff*(0.31+s.z);
            c += vec3f(0.121,0.093,0.081)*s.z*sat(r.z)*(0.291+m.z);
            c += sodium()*(0.171+1.11*m.z)*bell((r.x+0.731)*6.1)*sat(r.y+0.29);
            c += sodium()*2.171*bell((r.y-0.29)*11.1)*smoothstep(0.21,0.91,-r.x);
            return vec4f(c,d);
        }
        d += 0.831*h;
    }
    return hit;
}

fn rings(p: vec2f) -> vec2f {
    var grid: vec2f = p*2.391;
    var cell: vec2f = floor(grid);
    var f: vec2f = fract(grid)-vec2f(0.5);
    var id: f32 = hashCell(vec2i(cell));
    var v: vec2f = f-vec2f(0.131*sin(27.3*id),0.131*cos(51.1*id));
    var d: f32 = length(v);
    var u: f32 = fract(7.0*fract(uniforms.time)+id);
    var wave: f32 = (d-u*0.337)*91.7;
    var swell: f32 = sin(wave)*bell(wave*0.27)*u*sat(1.0-u);
    return v/max(0.001,d)*swell;
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var depth: f32 = min(91.0,eye.y/max(-ray.y,0.0001));
    var hit: vec4f = dock(eye,ray,depth);
    hit = mooring(eye,ray,hit);
    hit = rigging(ray,hit,0,0.0);
    var c: vec3f = hit.rgb;
    if (hit.w >= depth && depth < 91.0) {
        var p: vec3f = eye + depth * ray;
        var s: vec4f = wash(p.xz * 0.54);
        var m: vec4f = wash(p.xz * 3.85);
        var grit: vec4f = wash(p.xz * (vec2f(6.3, 3.7)));
        grit.z = mix(grit.z, 0.5, smoothstep(5.0, 25.0, depth));
        // Concrete slab expansion joints + drainage channel pooling puddles near the rail tracks & bollard apron.
        var slabUV: vec2f = p.xz * vec2f(0.55, 0.36);
        var slabEdge: vec2f = abs(fract(slabUV) - vec2f(0.5));
        var joint: f32 = smoothstep(0.472, 0.498, max(slabEdge.x, slabEdge.y));
        var railChannel: f32 = exp(-sq((p.x - 0.211) * 1.15)) * 0.123 + exp(-sq((p.x - 1.508) * 1.45)) * 0.073;
        var runoff: f32 = wash(p.xz*vec2f(1.419,0.411)+vec2f(m.x*0.33)).x;
        var puddleField: f32 = s.x * 0.527 + m.y * 0.117 + runoff * 0.296 + railChannel + 0.267 * (uniforms.rain - 0.511) - joint * 0.127 + 0.039 * (grit.z-0.5);
        var puddleMask: f32 = smoothstep(0.469, 0.512, puddleField);
        var dampRim: f32 = smoothstep(0.36, 0.52, puddleField) * (1.0 - puddleMask);

        var concreteN: vec3f = normalize(vec3f(0.11 * (m.x - 0.5) + 0.06 * (grit.x - 0.5), 1.0, 0.09 * (m.y - 0.5) + 0.06 * (grit.y - 0.5)));
        var n: vec3f = normalize(mix(concreteN, vec3f(0.0, 1.0, 0.0), puddleMask));
        var ripple: vec2f = rings(p.xz);
        n = normalize(n + (0.227 * puddleMask + 0.018 * dampRim) * uniforms.rain * vec3f(ripple.x, 0.0, ripple.y));

        // Wind-driven ripples are coherent across the inlet. Reduce the
        // high frequency gravel reflection outside the drained channel.
        var channel: f32 = max(abs(p.x-4.71)-27.0,max(-19.0-p.z,p.z-71.0));
        var inlet: f32 = yardView()*smoothstep(-0.39,0.77,channel);
        if (inlet>0.0) {
            var swell: f32 = cycle();
            // Cross two long wave trains with a shorter capillary wave.
            // Filter the short train when the footprint stretches offshore.
            var crossSea: f32 = sin(dot(p.xz,vec2f(1.13,3.71))+swell);
            var chop: f32 = cos(dot(p.xz,vec2f(-0.57,7.53))-2.0*swell+0.31*crossSea);
            var wind: f32 = cos(dot(p.xz,vec2f(1.73,29.11))+4.0*swell+chop);
            var attenuation: f32 = 1.0-smoothstep(8.7,28.7,depth);
            var slope: f32 = 0.0067*crossSea+0.0051*chop+0.0027*wind*attenuation;
            var curl: f32 = 0.0039*crossSea-0.0031*chop+0.0017*wind*attenuation;
            var waterN: vec3f = normalize(vec3f(curl,1.0,slope));
            n = normalize(mix(n,waterN,inlet));
        }

        // Keep the waterline and the mirrored cable bins on the same ray.
        var virtualEye: vec3f = vec3f(eye.x, -eye.y, eye.z);
        var ideal: vec3f = vec3f(ray.x, -ray.y, ray.z);
        var delta: vec3f = reflect(ray, n) - ideal;
        var fade: f32 = (1.0 - smoothstep(11.0, 67.0, depth)) * min(1.0, depth * 0.231);
        delta.y = max(-0.531 * ideal.y, delta.y);
        var r: vec3f = normalize(ideal + fade * delta);
        var cut: f32 = eye.y / r.y;
        var source: vec3f = virtualEye + r * cut + vec3f(0.0, 0.0001, 0.0);
        var reflected: vec4f = dock(source, r, 91.0);
        reflected = mooring(source, r, reflected);
        reflected = rigging(r, reflected, 1, cut);
        var reflection: vec3f = reflected.rgb + lampsAt(source, r, reflected.w);

        var concCol: vec3f = vec3f(0.077, 0.081, 0.087) * (0.28 + 0.86 * s.y + 0.34 * m.z + 0.22 * grit.z);
        concCol *= (1.0 - 0.42 * joint) * (1.0 - 0.36 * dampRim);
        var stone: vec3f = lightAt(p, concreteN, ray, concCol, 0.37 + 0.57 * dampRim, 26.0);
        var fresnel: f32 = 0.251 + 0.749 * pow(sat(1.0 + ray.y), 2.93);
        var reflAmt: f32 = mix(0.089 + 0.217 * dampRim, 0.97, puddleMask) * fresnel;
        c = mix(stone, reflection, sat(reflAmt));

        var gravel: f32 = smoothstep(0.49, 0.713, grit.z * 0.55 + m.z * 0.30 + s.y * 0.15);
        c += sodium() * (0.04 + 0.48 * gravel * gravel) * bell((p.x + 1.317) * 1.911) * bell((p.z - 4.11) * 0.431) * (1.0 - puddleMask);
        var anchor: f32 = 1.0 - 0.841 * bell(length(p.xz - vec2f(-1.911, 3.811)) * 2.171);
        var spill: f32 = sat(1.0 - smoothstep(1.83, 3.719, p.x));
        var damp: f32 = (0.41+0.517*uniforms.rain)*bell((p.z-4.571)*0.73);
        var gleam: f32 = smoothstep(0.49,0.831,0.79*grit.z+0.491*m.z);
        c += damp*(vec3f(0.093,0.141,0.247)+sodium()*bell((p.x+1.411)*1.611))*gleam*(0.73-0.491*puddleMask);
        var scatter: f32 = smoothstep(0.279,0.821,0.331*m.z+0.637*grit.z+0.191*s.y);
        // The wet dock stretches each floodlamp along the sightline.
        // Rough aggregate throws off small sharp glints beside the pools.
        var flare: f32 = 0.0;
        var cool: f32 = 0.0;
        var splinter: f32 = (grit.z-0.5)*0.013+(m.z-0.5)*0.037;
        for (var k: i32 = 0; k<5; k++) {
            var incident: vec3f = normalize(lamp(f32(k))-p);
            var mirrored: vec3f = reflect(ray,vec3f(0.0,1.0,0.0));
            var err: vec3f = mirrored-incident;
            var crossFall: f32 = bell((err.x+splinter*0.83)*(47.0+39.0*puddleMask));
            var spread: f32 = bell(err.y*(7.311+6.71*puddleMask));
            flare += crossFall*spread/(1.0+0.43*f32(k));
            cool += bell((err.x+splinter)*7.1)*bell(err.y*2.31);
        }
        var fracture: f32 = 0.173+0.827*smoothstep(0.361,0.637,0.413*grit.z+0.531*m.y+0.121*s.x);
        var glint: f32 = fracture*mix(0.011+0.297*gravel,0.231+1.53*scatter,puddleMask);
        c += vec3f(0.053,0.107,0.199)*scatter*(0.13+0.531*puddleMask)*(0.37+cool);
        c += sodium()*(1.71+2.41*uniforms.rain)*flare*glint;
        var warped: f32 = 0.671*m.z+0.39*grit.y;
        var steel: f32 = bell((p.x-0.21)*13.7)+bell((p.x-1.509)*13.7);
        var rim: f32 = smoothstep(0.281,0.491,puddleField)*(1.0-puddleMask);
        var fleck: f32 = smoothstep(0.61,0.93,warped)*sat(1.17-depth*0.047);
        c += mix(vec3f(0.079,0.169,0.313),sodium(),sat(0.31+0.69*cool))*fleck*(0.11+0.71*rim);
        c *= 1.0-0.61*steel;
        var reveal: f32 = yardView();
        if (reveal>0.0) {
            // Retain the contact shadow between the keel blocks. Beyond
            // the mitre gate and the quays the slab gives way to open water.
            var beneath: f32 = smoothstep(3.0,4.5,p.x)*(1.0-smoothstep(10.0,12.0,p.x));
            beneath *= smoothstep(-10.0,-3.0,p.z)*(1.0-smoothstep(59.0,66.0,p.z));
            var shadow: f32 = 1.0-0.79*beneath;
            var revealFloor: f32 = max(spill,shadow);
            var slab: vec3f = c*anchor*revealFloor;
            var openSea: f32 = max(abs(p.x-4.71)-27.0,max(-19.0-p.z,p.z-71.0));
            var swell: f32 = smoothstep(-0.39,0.77,openSea);
            var t: f32 = cycle();
            var tide: vec2f = p.xz*vec2f(0.137,0.411)+0.117*vec2f(cos(t),sin(t));
            var cell: f32 = wash(tide).z;
            var flecks: f32 = wash(tide*3.71+vec2f(0.37*sin(t),cell*0.39)).x;
            var wave: f32 = (cell-0.5)*0.39+flecks-0.5;
            var surfaceColor: vec3f = vec3f(0.013,0.047,0.099)*(0.37+0.77*cell);
            var sheen: f32 = sat(0.39+0.65*sq(1.0+ray.y)+0.29*wave);
            var water: vec3f = mix(surfaceColor,reflection,sheen);
            var ribbon: f32 = bell((fract((p.x+0.47)/2.31+0.5)-0.5+wave*0.17)*4.01);
            water += sodium()*0.37*ribbon*bell((p.z-78.0)*0.041)*smoothstep(0.31,0.91,flecks)*sat(-ray.z);
            var pier: vec3f = mix(slab,water,swell);
            var mistFade: f32 = smoothstep(51.0,91.0,depth);
            var fogged: vec3f = mix(haze(pier,ray,depth),storm(ray),mistFade);
            c = mix(haze(c*anchor*spill,ray,depth),fogged,reveal);
        } else {
            c = haze(c * anchor * spill, ray, depth);
        }
    }
    return vec4f(c+lampsAt(eye,ray,hit.w),hit.w);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
