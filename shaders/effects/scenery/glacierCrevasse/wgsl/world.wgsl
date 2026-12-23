// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    subsurface: f32,
    glaze: f32,
    spindrift: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var iceTex: texture_2d<f32>;
@group(0) @binding(2) var pathTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn turn(p: vec2f, a: f32) -> vec2f { return p * cos(a) + vec2f(-p.y, p.x) * sin(a); }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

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
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    var a: f32 = hashCell(vec2i(i));
    var b: f32 = hashCell(vec2i(i + vec2f(1.0, 0.0)));
    var c: f32 = hashCell(vec2i(i + vec2f(0.0, 1.0)));
    var d: f32 = hashCell(vec2i(i + vec2f(1.0, 1.0)));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), f.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), f.x),
        f.y
    );
}

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.50;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2f(1.62 * p.x - 1.22 * p.y, 1.22 * p.x + 1.62 * p.y) + vec2f(7.13, 4.29);
        a *= 0.50;
    }
    return v;
}

// Periodic Voronoi conchoidal meltwater scallop field: x = cup depth, y = sharp cusp ridge distance
fn scallopCellZ(p: vec2f, repY: f32) -> vec2f {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var d1: f32 = 4.0;
    var d2: f32 = 4.0;
    for (var dy: i32 = -1; dy <= 1; dy++) {
        for (var dx: i32 = -1; dx <= 1; dx++) {
            var g: vec2f = vec2f(f32(dx), f32(dy));
            var cy: f32 = wrapMod(i.y + g.y, repY);
            var id: vec2f = vec2f(i.x + g.x, cy);
            var o: vec2f = vec2f(hashCell(vec2i(id)), hashCell(vec2i(id + vec2f(17.0, 41.0))));
            var r: vec2f = g + vec2f(0.16) + 0.68 * o - f;
            var d: f32 = dot(r, r);
            if (d < d1) {
                d2 = d1;
                d1 = d;
            } else {
                d2 = min(d2, d);
            }
        }
    }
    return vec2f(sqrt(d1), sqrt(d2) - sqrt(d1));
}

fn caveCenterX(pz: f32) -> f32 {
    var a: f32 = pz * (TAU / PERIOD_Z);
    return 1.19*sin(2.0*a-0.73)+0.671*cos(a+0.13)-2.91*exp(5.4*(cos(a-3.36)-1.0))+0.81*exp(9.4*(cos(a-4.61)-1.0));
}
fn bell(x: f32) -> f32 { return exp(-x*x); }


fn camera(t: f32) -> vec3f {
    var bob: f32 = 0.033*sin(2.0*t+0.3);
    var z: f32 = 1.71+24.0*fract(uniforms.time)+1.85*(uniforms.approach-0.5);
    var x: f32 = caveCenterX(z)+0.83*(uniforms.travel-0.5);
    return vec3f(x,0.748+0.57*(uniforms.altitude-0.5)+bob,z+24.0);
}

fn viewRay(uv: vec2f, t: f32) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    var z: f32 = 1.71+24.0*fract(uniforms.time)+1.85*(uniforms.approach-0.5);
    var lift: f32 = 0.25+0.073*(uniforms.altitude-0.5)+0.017*cos(2.0*t);
    var yaw: f32 = (caveCenterX(z+7.61)-caveCenterX(z))/7.61-0.087*(uniforms.travel-0.5);
    var yz: vec2f = turn(vec2f(film.y,0.791),-lift);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-yaw);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station(t: f32) -> vec3f {
    var eye: vec3f = camera(t);
    if (rigChanged()) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5),t));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],1.75);
    }
    return eye;
}

fn gaze(uv: vec2f, t: f32) -> vec3f {
    if (!rigChanged()) { return viewRay(uv,t); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5),t));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5),t),axes[0],axes[1],axes[2]);
}


fn grid(p: vec3f) -> vec3f {
    return vec3f(clamp(p.x*(384.0/16.0)+192.0,0.0,382.999),
                clamp(p.y*48.0,0.0,382.999),wrapMod(p.z*(768.0/24.0),768.0));
}
fn nextZ(q: vec2i) -> vec2i { return vec2i(q.x,(q.y+1)%768); }
fn fieldPair(u: vec3f) -> vec4f {
    var a: vec2i = vec2i(u.yz);
    var b: vec2i = vec2i(u.xz);
    return vec4f(textureLoad(iceTex,a,0).xy,textureLoad(iceTex,b,0).zw);
}
fn shape(p: vec3f) -> vec4f {
    var q: vec3f = grid(p);
    var f: vec3f = fract(q);
    var a: vec2i = vec2i(q.yz);
    var b: vec2i = vec2i(q.xz);
    var c: vec2i = nextZ(a);
    var d: vec2i = nextZ(b);
    var u: vec2i = vec2i(1,0);
    var v: vec2f = mix(mix(textureLoad(iceTex,a,0).xy,textureLoad(iceTex,a+u,0).xy,f.y),
                 mix(textureLoad(iceTex,c,0).xy,textureLoad(iceTex,c+u,0).xy,f.y),f.z);
    var h: vec2f = mix(mix(textureLoad(iceTex,b,0).zw,textureLoad(iceTex,b+u,0).zw,f.x),
                 mix(textureLoad(iceTex,d,0).zw,textureLoad(iceTex,d+u,0).zw,f.x),f.z);
    return vec4f(v,h);
}
// Match the snow line at the lip of the measured ice, then roll it
// into longer drifts. The lengthwise frequencies close over the valley.
fn snowCap(p: vec3f) -> f32 {
    var phaseZ: f32 = p.z*(TAU/PERIOD_Z);
    var shoulder: f32 = smoothstep(7.91,12.3,abs(p.x));
    var crest: f32 = 4.93+0.91*sin(0.57*p.x+phaseZ)+0.41*cos(p.x*1.37-3.0*phaseZ);
    crest += 0.81*noise2Z(p.xz*vec2f(0.43,0.375),9.0);
    if (shoulder>=1.0) { return crest; }
    return mix(shape(p).w,crest,shoulder);
}

fn rangeIce(eye: vec3f) -> f32 {
    return 54.0+max(0.0,eye.y-4.0)*2.8;
}

fn mapGlacier(p: vec3f) -> f32 {
    var h: vec4f = shape(p);
    if (rigChanged() && abs(p.x)>7.91) { return p.y-snowCap(p); }
    return max(p.y-h.w,min(min(p.x-h.x,h.y-p.x),h.z-p.y));
}
fn iceNormal(p: vec3f) -> vec3f {
    var e: f32 = 0.0107;
    var k: vec3f = vec3f(1.0,-1.0,-1.0);
    return normalize(k*mapGlacier(p+k*e)+k.yxy*mapGlacier(p+k.yxy*e)
                    +k.yyx*mapGlacier(p+k.yyx*e)+k.xxx*mapGlacier(p+k.xxx*e));
}



fn waterNormal(p: vec3f, ray: vec3f, t: f32) -> vec3f {
    var x: f32 = abs(p.x-caveCenterX(p.z));
    var a: f32 = noise2Z(p.xz*1.25,30.0);
    var b: f32 = noise2Z(p.xz*4.25+vec2f(a),102.0);
    var strata: f32 = noise2Z(p.xz*19.0+vec2f(b),456.0);
    var edge: f32 = smoothstep(1.41,2.8,x+1.11*(a-0.53)+0.43*(b-0.51));
    var ripple: f32 = noise2Z(p.xz*11.0-vec2f(0.213*sin(t),0.146*cos(t)),264.0);
    var roughness: f32 = 0.0018+0.007*(1.0-uniforms.glaze)+0.013*edge;
    var n: vec3f = normalize(vec3f(b+0.43*ripple-0.71,1.0/roughness,strata+0.43*a-0.71));
    return n;
}
fn waterRay(ray: vec3f, n: vec3f) -> vec3f {
    var r: vec3f = reflect(ray,n);
    return normalize(vec3f(r.x,max(0.002,r.y),r.z));
}


fn sun() -> vec3f { return normalize(vec3f(0.37,0.71,0.74)); }
fn polarSky(ray: vec3f, t: f32) -> vec3f {
    var uv: vec2f = ray.xz/max(ray.y,0.18);
    var fog: f32 = fbm4(uv*vec2f(2.2,5.9)+vec2f(0.31*sin(t),0.57*cos(t)));
    var dome: vec3f = mix(vec3f(0.71,0.91,1.18),vec3f(0.11,0.29,0.67),smoothstep(0.12,0.59,ray.y));
    dome += vec3f(0.29,0.37,0.49)*smoothstep(0.34,0.76,fog);
    return dome+vec3f(0.34,0.39,0.46)*pow(sat(dot(ray,sun())),9.91);
}

fn shadeIce(p: vec3f, n: vec3f, ray: vec3f, t: f32, crystal: bool) -> vec3f {
    var a: f32 = p.z*(TAU/PERIOD_Z);
    var x: f32 = p.x-caveCenterX(p.z);
    var arch: f32 = 1.0-smoothstep(0.76,2.98,abs(wrapMod(p.z-7.72+6.0,12.0)-6.0));
    if (crystal) {
        var rim: f32 = pow(1.0-sat(dot(-ray,n)),1.84);
        var filigree: f32 = noise2Z(vec2f(114.0*p.x+0.47*p.y,88.0*p.z),2112.0);
        var light: f32 = (0.81+0.74*smoothstep(1.41,4.62,p.y))*(0.67+0.43*smoothstep(0.0,0.24,mapGlacier(p)));
        var shine: f32 = pow(sat(dot(reflect(ray,n),sun())),23.0);
        return (vec3f(0.211,0.389,0.494)+vec3f(0.84,1.04,1.21)*(rim+0.67*filigree))*light
               +vec3f(0.76,1.13,1.46)*shine*(0.43+uniforms.glaze);
    }
    // Cracks cut the bands of old snow and air trapped in the flow.
    var z: f32 = p.z;
    var melt: f32 = noise2Z(vec2f(1.54*p.y+0.93*p.x,z*1.375),33.0);
    var corrugation: f32 = noise2Z(vec2f(4.71*p.y+0.57*p.x,z*3.25),78.0);
    var layer: f32 = p.y+0.29*(melt-0.5)+0.061*(corrugation-0.5)+0.26*p.x+0.38*sin(2.0*a+0.49*p.y)+0.13*sin(a+p.y*2.31);
    var seam: f32 = noise2Z(vec2f(1.83*layer,0.5*z),12.0);
    var strata: f32 = noise2Z(vec2f(12.8*layer+1.45*seam,z),24.0);
    var ribbon: f32 = noise2Z(vec2f(61.3*layer+3.6*seam,z*3.75),90.0);
    var fracture: f32 = noise2Z(vec2f(2.73*p.y-2.14*p.x+0.27*seam,z*2.25+1.17*p.y),54.0);
    var hairline: f32 = bell(96.0*(fracture+0.089*strata-0.54));
    var grain: f32 = noise2Z(vec2f(94.0*layer+43.0*p.x,129.0*z+63.0*p.x),3096.0);
    var speck: f32 = smoothstep(0.89,0.996,grain)*smoothstep(0.33,0.83,ribbon);
    var face: vec2f = vec2f((p.y+0.73*p.x)*2.77+0.57*melt,z*2.125+0.86*corrugation);
    var cells: vec2f = scallopCellZ(face,51.0);
    var cusp: f32 = bell(8.0*cells.y)*smoothstep(0.24,0.67,melt);
    var chill: f32 = sat(0.135*strata+0.28*seam+0.115*ribbon+0.173*melt+0.28*cells.x+0.107*cusp+0.14*hairline-0.03);
    var normal: vec3f = normalize(n+vec3f(0.077*(strata-0.48),0.064*(ribbon-0.43)+0.13*(cells.x-0.47),0.079*(grain-0.5)+0.136*(cells.y-0.21)));
    var skylight: f32 = smoothstep(0.78,4.76,p.y+0.284*abs(x));
    var rock: vec4f = shape(p);
    var thin: f32 = 1.0-smoothstep(-0.091,1.66,rock.w-p.y);
    var sunlit: f32 = sat(dot(normal,sun()));
    var gloom: f32 = smoothstep(0.12,1.38,p.y);
    var windowIce: f32 = arch*bell(0.84*x)*smoothstep(1.43,2.38,p.y);
    var throat: f32 = windowIce*(0.41+0.66*sat(-normal.y)+0.41*thin);
    var moraine: f32 = (1.0-smoothstep(0.02,0.59,p.y+0.32*seam+0.19*grain))*sat(0.69+fracture);
    var base: vec3f = mix(vec3f(0.001,0.011,0.027),vec3f(0.019,0.117,0.195),chill);
    base *= 0.33+0.59*gloom+0.39*sunlit;
    base += vec3f(0.106,0.239,0.317)*(hairline*0.06*strata+speck*0.39+0.034*ribbon);
    var scatter: vec3f = vec3f(0.001,0.57,0.77)*throat*(0.23+1.44*sq(chill)+0.21*cusp)*(0.23+1.19*uniforms.subsurface);
    scatter += vec3f(0.026,0.111,0.153)*(0.33+0.94*uniforms.subsurface)*(skylight+0.42*arch)*chill;
    var refl: vec3f = reflect(ray,normal);
    var rim: f32 = pow(1.0-sat(dot(normal,-ray)),3.72);
    var wet: f32 = pow(sat(dot(refl,sun())),39.0);
    var sheen: f32 = pow(sat(refl.y*0.706+refl.z*0.708),15.0);
    var gleam: f32 = (0.24+0.89*cusp)*(0.81*sheen+0.68*rim)*(0.32+0.94*chill);
    gleam *= smoothstep(0.5,2.4,p.y)*sat(0.5*dot(refl,sun())+0.5);
    var fres: f32 = (rim+0.116)*smoothstep(-0.24,0.52,refl.y);
    var glazeLight: vec3f = vec3f(0.47,0.69,0.87)*(0.15+0.77*uniforms.glaze)*(fres+1.16*wet)*(0.26+0.91*chill);
    var ice: vec3f = base+scatter+glazeLight+vec3f(0.46,0.76,0.97)*gleam*(0.41+uniforms.glaze);
    // Dot the grooves with glints where the ice wall bends toward a skylight.
    var shine: f32 = sq(sat(0.49*normal.y+0.63*normal.z+0.77*rim));
    var facet: f32 = smoothstep(0.39,0.86,corrugation+0.27*grain);
    ice += vec3f(0.094,0.192,0.26)*shine*facet*uniforms.glaze;
    ice += vec3f(0.016,0.059,0.091)*sq(chill)*smoothstep(0.28,0.66,grain);
    ice = mix(ice,vec3f(0.026,0.041,0.063)*(0.16+1.26*grain+0.48*sunlit),moraine);
    var oldSnow: f32 = smoothstep(0.32,0.79,0.57*melt+0.62*corrugation+0.27*grain-0.18);
    var welt: f32 = 0.73*thin+0.31*skylight+0.073*arch;
    var cover: f32 = sat(thin*(0.64+0.41*normal.y)+skylight*(0.91*sat(normal.y)+0.31*oldSnow)+0.05*melt);
    var flange: f32 = smoothstep(0.64,0.95,0.54*melt+0.43*seam+0.18*corrugation);
    cover = max(cover,welt*(0.47+flange));
    ice *= (0.73+0.33*grain+0.21*oldSnow)*(0.61+0.63*skylight);
    ice += vec3f(0.031,0.052,0.063)*oldSnow*sq(strata)+vec3f(0.014,0.097,0.147)*throat;
    var rimSnow: f32 = smoothstep(0.179,0.56,normal.y)*smoothstep(2.19,3.11,p.y);
    // Hairline inclusions brighten only along a broken section of the fault.
    var flake: f32 = smoothstep(0.54,0.87,0.42*grain+0.62*strata+0.11*chill);
    var crack: f32 = hairline*smoothstep(0.25,0.74,seam)*(0.14+0.96*flake);
    var glitter: f32 = pow(sat(dot(refl,normalize(vec3f(-0.51,0.86,0.31)))),38.0);
    ice += vec3f(0.56,0.81,1.0)*(0.38+uniforms.glaze)*(crack*0.14*smoothstep(0.35,0.8,flake)*(0.25+0.75*sunlit)+(0.21+flake)*(0.73*glitter+0.34*rim));
    var snow: f32 = smoothstep(0.18,0.84,cover)*(0.78+0.22*ribbon)*max(rimSnow,0.97*thin);
    var white: vec3f = vec3f(0.69,0.89,1.07)*(0.42+0.24*chill+0.66*sunlit+0.53*thin);
    return mix(ice,white,snow);
}

fn cavern(eye: vec3f, ray: vec3f, limit: f32, t: f32, pathData: vec4f) -> vec4f {
    var d: f32 = abs(pathData.x);
    var nz: f32 = sqrt(max(0.0,1.0-dot(pathData.zw,pathData.zw)));
    var ic: vec4f = vec4f(pathData.zw,nz*sign(pathData.y),abs(pathData.y));
    var p: vec3f = eye+ray*d;
    // The path pass stores its far plane. Allow for rounding when this pass rebuilds it.
    if (d >= limit || (rigChanged() && d >= limit*0.999999)) {
        if (!rigChanged() && ray.y < 0.0 && ic.w >= d) { return vec4f(0.0,0.0,0.0,limit); }
        var zenith: vec3f = polarSky(ray,t);
        if (ic.w < d) { return vec4f(mix(zenith,shadeIce(eye+ray*ic.w,ic.xyz,ray,t,true),0.46),ic.w); }
        return vec4f(zenith,limit);
    }
    var n: vec3f = iceNormal(p);
    var chamber: f32 = smoothstep(5.13,11.67,d);
    var c: vec3f = shadeIce(p,n,ray,t,false);
    var gateZ: f32 = wrapMod(p.z-7.72+6.0,12.0)-6.0;
    var exposed: f32 = smoothstep(1.41,3.87,abs(gateZ));
    var beam: f32 = smoothstep(-0.24,0.66,-n.z);
    // Occlusion from the same ice field as the reflected chamber.
    var light: vec3f = normalize(vec3f(-0.61,1.0,-0.347));
    var nearVoid: f32 = mapGlacier(p+0.124*light+0.037*n);
    var farVoid: f32 = mapGlacier(p+0.677*light+0.041*n);
    var bounce: f32 = 0.34+0.66*smoothstep(-0.32,0.58,farVoid);
    var shadow: f32 = bounce*(0.49+0.51*smoothstep(-0.057,0.124,nearVoid));
    c *= 0.41+0.86*shadow;
    c += vec3f(0.29,0.451,0.67)*sq(exposed)*(0.17+0.89*shadow)*beam*chamber*smoothstep(0.38,1.51,p.y);
    var lateral: f32 = smoothstep(0.17,2.73,p.y);
    var driftSnow: f32 = noise2Z(vec2f(1.91*p.x,1.5*p.z),36.0);
    var rim: f32 = smoothstep(0.41,1.71,abs(p.x-caveCenterX(p.z)));
    var ledge: f32 = 1.0-smoothstep(0.0,0.21,p.y-driftSnow*0.316);
    var skySnow: vec3f = vec3f(0.69,0.79,0.99)*(0.23+0.47*driftSnow+0.51*sat(n.y)+0.66*sat(dot(n,light)))*(0.32+1.25*shadow);
    var line: f32 = p.y+0.27*driftSnow+0.116*sin(1.19*p.x+gateZ*TAU/3.0);
    var gravel: f32 = noise2Z(vec2f(34.0*p.x+61.0*p.y,p.z*31.75),762.0);
    var band: f32 = smoothstep(0.27,0.49,line+0.15*gravel)*(1.0-smoothstep(0.49,0.921,line+0.097*gravel));
    c *= 1.0+chamber*(0.46+0.39*driftSnow);
    c = mix(c,skySnow,chamber*rim*sat(ledge+0.86*lateral*sat(n.y+0.37)+0.36*exposed*beam));
    var shale: vec3f = vec3f(0.019,0.027,0.038)*(0.53+1.56*gravel+0.83*sat(n.y));
    c = mix(c,shale,band*chamber*rim*sat(0.35+0.81*driftSnow));
    // The clear core transmits the actual wall behind it, including
    // the retreating snow line. Rim thickness controls the specular.
    if (ic.w < d) {
        var hit: vec3f = eye+ray*ic.w;
        var crystal: vec3f = shadeIce(hit,ic.xyz,ray,t,true);
        var wall: f32 = sat(dot(-ray,ic.xyz));
        var f: f32 = 0.16+0.64*sq(1.0-wall);
        var glass: vec3f = c*vec3f(0.74,0.91,0.97)+vec3f(0.008,0.047,0.061);
        var joinIce: f32 = smoothstep(0.0,0.12,mapGlacier(hit));
        return vec4f(mix(c,mix(glass,crystal,f),joinIce),ic.w);
    }
    return vec4f(c,d);
}
// Scatter along the channel before the last bend leaves the trace.
// Keep clear sky above the rim even when the ray leaves the volume.
fn distanceIce(c: vec3f, depth: f32, y: f32) -> vec3f {
    var haze: f32 = smoothstep(24.0,53.0,depth)*(1.0-smoothstep(4.1,7.39,y));
    return mix(c,vec3f(0.13,0.246,0.363),haze);
}

fn channel(p: vec3f, ray: vec3f, t: f32, refl: vec4f, n: vec3f, bounce: vec3f) -> vec3f {
    var x: f32 = abs(p.x-caveCenterX(p.z));
    var a: f32 = noise2Z(p.xz*1.25,30.0);
    var b: f32 = noise2Z(p.xz*4.25+vec2f(a),102.0);
    var strata: f32 = noise2Z(p.xz*19.0+vec2f(b),456.0);
    var frost: f32 = noise2Z(p.xz*92.0,2208.0);
    var edge: f32 = smoothstep(1.41,2.8,x+1.11*(a-0.53)+0.43*(b-0.51));
    var chip: vec2f = scallopCellZ(p.xz*vec2f(0.91,0.75)+vec2f(0.371*a-0.16*b,0.41*a+0.09*b),18.0);
    var seam: f32 = 1.0-smoothstep(0.003,0.012,abs(chip.y-0.021*b));
    var ice: vec3f = mix(vec3f(0.008,0.055,0.086),vec3f(0.053,0.173,0.24),a*0.45+strata*0.41);
    ice += vec3f(0.24,0.41,0.53)*(seam*0.062+0.084*frost);
    var grazing: f32 = pow(1.0-sat(dot(n,-ray)),3.6);
    var film: f32 = (0.314+0.529*grazing)*(0.48+0.67*uniforms.glaze);
    var reflected: vec3f = distanceIce(refl.rgb,refl.w,bounce.y*refl.w);
    reflected = reflected/(vec3f(1.0)+reflected*0.48);
    var c: vec3f = mix(ice,reflected,film);
    var snow: f32 = edge*smoothstep(0.35,0.816,b*0.65+a*0.23+0.27*frost);
    return mix(c,vec3f(0.293,0.438,0.627)*(0.32+0.61*b+0.41*frost),snow);
}

// Beyond the shelf, layer ridges by angular height. Keep cloud
// perspective above the horizon and snow in the air below it.
fn divideLight(ray: vec3f, t: f32) -> vec3f {
    var view: vec2f = ray.xz/max(length(ray.xz),0.001);
    // A curved cloud deck foreshortens continuously into the haze.
    var y: f32 = max(0.0,ray.y);
    var reach: f32 = 2.0/(y+sqrt(y*y+0.047));
    var q: vec2f = ray.xz*reach;
    var vapour: f32 = fbm4(q*vec2f(1.41,3.71)+vec2f(0.31*sin(t),0.57*cos(t)));
    var c: vec3f = mix(vec3f(0.67,0.845,1.11),vec3f(0.11,0.29,0.67),smoothstep(0.0,0.61,y));
    c += vec3f(0.29,0.37,0.49)*smoothstep(0.29,0.78,vapour);
    c += vec3f(0.34,0.39,0.46)*pow(sat(dot(ray,sun())),9.91);
    c = mix(vec3f(0.824,1.02,1.24),c,smoothstep(0.0,0.19,y));
    if (ray.y>0.244 || ray.y < -0.48) { return c; }
    var slope: vec2f = vec2f(-view.y,view.x);
    for (var i: i32 = 0; i < 3; i++) {
        var k: f32 = f32(i);
        var site: vec2f = view*(6.6+4.1*k)+vec2f(14.73*k,0.47*k);
        var peak: f32 = fbm4(site);
        var crest: f32 = 0.228*peak+0.052*abs(noise2(site*3.77)-0.61)-0.073*k-0.021;
        var basin: f32 = crest-ray.y;
        if (basin < -0.003 || basin>0.241) { continue; }
        var rockSite: vec2f = site+7.5*basin*slope;
        var strata: f32 = fbm4(rockSite*2.84+vec2f(7.0,1.0)*basin);
        var face: f32 = noise2(rockSite+slope*0.12)-noise2(rockSite-slope*0.12);
        var rime: f32 = smoothstep(0.22,0.61,strata+face-1.23*basin);
        var rock: vec3f = mix(vec3f(0.154,0.262,0.418),vec3f(0.91,1.132,1.543),rime);
        var veil: f32 = (0.367+0.174*k)*(1.0-smoothstep(0.017,0.211,basin));
        c = mix(c,rock,veil*smoothstep(-0.0017,0.0023,basin));
    }
    return c;
}

fn draw(uv: vec2f) -> vec4f {
    var t: f32 = TAU*fract(uniforms.time);
    var eye: vec3f = station(t);
    var ray: vec3f = gaze(uv,t);
    var floorT: f32 = eye.y/max(0.00001,-ray.y);
    if (rigChanged() && eye.y<=0.0) { floorT = rangeIce(eye); }
    var dims: vec2i = vec2i(textureDimensions(pathTex,0));
    var pathData: vec4f = textureLoad(pathTex,clamp(vec2i(uv*vec2f(dims)),vec2i(0),dims-vec2i(1)),0);
    if (rigChanged() && (pathData.x==0.0 || pathData.x>=rangeIce(eye)*0.999999) &&
        (eye.y<=0.0 || mapGlacier(eye)<0.0)) {
        // Light transmitted through the shelf dies away at grazing
        // incidence. A ray trapped in ice sees only its deep blue strata.
        var nearIce: vec3f = eye+ray*2.9;
        var bed: f32 = fbm4(vec2f(nearIce.x+0.31*nearIce.y,2.4*nearIce.y+0.27*sin(nearIce.z*(TAU/PERIOD_Z))));
        var rift: f32 = noise2Z(vec2f(nearIce.x-3.7*nearIce.y+bed,nearIce.z*0.5),12.0);
        var band: f32 = sin(37.0*nearIce.y+rift*4.6+bed*8.0);
        var deep: vec3f = vec3f(0.012,0.052,0.091)*(0.37+bed+0.48*rift+0.12*band);
        if (pathData.x==0.0) { return vec4f(deep,0.0); }
        var elevation: f32 = (ray.y-0.095)*(4.0+max(0.0,eye.y));
        var through: f32 = smoothstep(0.0,1.67,elevation)*(0.71+0.29*bed);
        return vec4f(mix(deep,divideLight(ray,t),through),pathData.x);
    }
    var start: vec3f = eye;
    var dir: vec3f = ray;
    var n: vec3f = vec3f(0.0,1.0,0.0);
    var stop: f32 = min(rangeIce(eye),floorT);
    if (pathData.x < 0.0) {
        var p: vec3f = eye+ray*floorT;
        start = p+vec3f(0.0,0.00043,0.0);
        n = waterNormal(p,ray,t);
        dir = waterRay(ray,n);
        stop = 54.0;
    }
    var shot: vec4f = cavern(start,dir,stop,t,pathData);
    var col: vec3f = shot.rgb;
    var d: f32 = shot.a;
    if (pathData.x < 0.0) {
        d = floorT;
        col = channel(eye+ray*d,ray,t,shot,n,dir);
    }
    col = distanceIce(col,d,eye.y+ray.y*d);
    var scatter: f32 = 1.0-exp(-max(0.0,d-3.21)*(0.009+0.016*uniforms.spindrift));
    var fog: vec3f = mix(vec3f(0.139,0.246,0.336),vec3f(0.43,0.67,0.92),sat(ray.y*1.56+0.23));
    var beam: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        var s: f32 = (f32(i)+0.57)*min(d,17.6)/6.0;
        var u: vec3f = eye+s*ray;
        var z: f32 = wrapMod(u.z-7.72+6.0,12.0)-6.0;
        var width: f32 = smoothstep(1.61,3.31,abs(z));
        var steam: f32 = noise2Z(vec2f(u.x-u.y*0.451+0.47*sin(t),1.25*u.z),30.0);
        beam += width*bell(0.89*(u.x-0.31*u.y))*steam;
    }
    var air: vec3f = fog*scatter+vec3f(0.324,0.601,0.812)*beam*min(1.0,d*0.084)*uniforms.spindrift*0.039;
    if (rigChanged() && eye.y>4.0 && d>0.51*rangeIce(eye)) {
        var distanceHaze: f32 = smoothstep(0.0,9.0,eye.y-4.0)*smoothstep(0.51,1.0,d/rangeIce(eye));
        air += distanceHaze*(divideLight(ray,t)-col*(1.0-0.58*scatter)-air);
    }
    return vec4f(max(col*(1.0-0.58*scatter)+air,vec3f(0.0)),d);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
