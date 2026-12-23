// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    surf: f32,
    foam: f32,
    basalt: f32,
    horizonGlow: f32,
    mist: f32,
    exposure: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var vaporTex: texture_2d<f32>;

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

fn rigBlend() -> f32 {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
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

fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    let f = textureSampleLevel(vaporTex,fieldSampler,(coord+vec2f(0.5))/520.0,0.0);
    return mix(f.xz,f.yw,fract(q.z));
}

// Sheared cellular folds in the lower deck and a faster ragged underlayer.
fn deck(p: vec3f) -> f32 {
    var uv: vec3f = p*vec3f(0.076,0.139,0.083)+vec3f(0.579,0.413,0.769);
    var base: vec2f = volumeAt(uv+vec3f(0.171,0.0,-0.117)*p.y);
    var scud: vec2f = volumeAt(uv*3.27+vec3f(0.134*base.x,0.0,-0.091*base.x));
    var center: f32 = 1.49+0.28*(base.x-0.5);
    var depth: f32 = 0.457+0.66*base.x;
    var loft: f32 = 1.0-sq((p.y-center)/depth);
    return sat(0.71*loft+2.77*(base.x-0.511)+0.81*(scud.x-0.51)+0.021*base.y);
}

// A storm deck lit from the sea. Advect the density, probe into the sun
// for self-shadow, and accumulate single scattering front to back.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    // Preserve the original angular grid. Only a free view needs the rear sky.
    if (!rigChanged() && (pixel.x<224.0 || pixel.x>=800.0)) { return vec4f(0.0); }
    var az: f32 = ((pixel.x-224.0)/576.0-0.5)*3.6;
    var el: f32 = pixel.y/208.0;
    // Change from equal heights to finer angles as the eye turns up.
    // Match the slope at the join and end the map on the zenith.
    if (rigChanged() && el>0.7) {
        let bend: f32 = rigBlend();
        let u: f32 = (208.0-0.5*bend-pixel.y)/(62.4-0.5*bend);
        let delta: f32 = bend*u*(1.0-u);
        el = 1.0-0.3*(u-delta)/(1.0-delta);
    }
    var rd: vec3f = vec3f(sin(az)*sqrt(1.0-el*el),el,cos(az)*sqrt(1.0-el*el));
    var sun: vec3f = normalize(vec3f(0.639,0.022,1.0));
    var mu: f32 = sat(dot(sun,rd));
    var glow: f32 = 0.36+0.94*uniforms.horizonGlow;
    var slit: f32 = exp(-sq((az-0.569)*5.91));
    var rift: f32 = fbm(vec2f(az*9.1+0.27*sin(t),el*157.0-0.51*cos(t)));
    var fray: f32 = fbm(vec2f(az*29.1+0.61*sin(t),el*107.0-0.77*cos(t)));
    if (abs(az)>2.81) {
        var wrapAz: f32 = az-sign(az)*6.28318530718;
        var blend: f32 = 0.5*smoothstep(2.81,3.141592654,abs(az));
        rift = mix(rift,fbm(vec2f(wrapAz*9.1+0.27*sin(t),el*157.0-0.51*cos(t))),blend);
        fray = mix(fray,fbm(vec2f(wrapAz*29.1+0.61*sin(t),el*107.0-0.77*cos(t))),blend);
    }
    // The azimuth collapses at the zenith. Sample the tangent plane there.
    var pole: f32 = smoothstep(0.77,0.98,el)*rigBlend();
    if (pole>0.0) {
        slit *= 1.0-pole;
        rift = mix(rift,fbm(rd.xz*9.1+vec2f(0.27*sin(t),-0.51*cos(t))),pole);
        fray = mix(fray,fbm(rd.xz*29.1+vec2f(0.61*sin(t),-0.77*cos(t))),pole);
    }
    var rayleigh: f32 = 1.0-exp(-5.1*el);
    var sky: vec3f = mix(vec3f(0.292,0.387,0.472),vec3f(0.087,0.148,0.259),rayleigh);
    sky += glow*vec3f(0.852,0.371,0.021)*slit*exp(-el*9.17);
    sky += glow*vec3f(8.51,3.31,0.339)*slit*(0.014+1.91*smoothstep(0.32,0.64,rift))*exp(-sq((el-0.041)*122.0));
    var tau: f32 = 1.0;
    var clouds: vec3f = vec3f(0.0);
    var range: f32 = 1.68/(0.101+el);
    var origin: vec3f = vec3f(0.61*sin(t),0.0,0.32*cos(t));
    var phase: f32 = 0.067/pow(1.4489-1.34*mu,1.5);
    for (var i: i32 = 0; i<12; i++) {
        var s: f32 = (f32(i)+0.5)/12.0;
        var distance: f32 = (0.571+1.68*s)/(el+0.061);
        var q: vec3f = rd*distance+origin;
        q.y += 0.019*distance;
        var rho: f32 = deck(q);
        if (rho<=0.0) { continue; }
        var d: f32 = 0.68*deck(q+sun*0.27)+0.32*deck(q+sun*0.74);
        var light: f32 = exp(-4.21*d-0.73*rho);
        var stepA: f32 = 1.0-exp(-rho*range*0.43);
        var ambient: vec3f = mix(vec3f(0.123,0.191,0.263),vec3f(0.413,0.588,0.795),sat(0.38+0.77*(q.y-1.21)-0.42*rho));
        var gold: vec3f = glow*vec3f(1.0,0.549,0.216)*(0.019+0.32*phase)*light*(0.183+slit);
        var local: vec3f = ambient+gold+vec3f(0.081,0.122,0.197)*light;
        clouds += tau*stepA*local;
        tau *= 1.0-stepA;
        if (tau<0.01) { break; }
    }
    var cloudMask: f32 = smoothstep(0.001,0.029+0.051*slit,el+0.039*(rift-0.5));
    var rim: f32 = exp(-sq((el-0.056)*77.0))*slit;
    var storm: vec3f = (clouds+tau*sky)*(0.563+0.478*fray+0.129*rift);
    return vec4f(mix(sky,storm,cloudMask)+vec3f(4.11,1.97,0.24)*rim*glow*rift,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
