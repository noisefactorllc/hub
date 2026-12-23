// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    surf: f32,
    sunlight: f32,
    chalk: f32,
    turf: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var weatherTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 48.0;
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hash21(vec2i(i)),hash21(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hash21(vec2i(i+vec2f(0.0,1.0))),hash21(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }

fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(vec2i(vec2f(i.x,y0))),hash21(vec2i(vec2f(i.x+1.0,y0))),u.x),
               mix(hash21(vec2i(vec2f(i.x,y1))),hash21(vec2i(vec2f(i.x+1.0,y1))),u.x),u.y);
}


fn alongNoise(p: vec2f, cycles: f32) -> f32 {
    return mappedNoise(p*(cycles/PERIOD_Z),cycles);
}
fn cove(z: f32) -> f32 { return wrapMod(z+9.0,PERIOD_Z)-24.0; }
fn strata(p: vec3f) -> f32 {
    var z: f32 = TAU*(p.z/PERIOD_Z);
    return p.y+0.187*sin(z*2.0+0.241*p.x)+0.016*p.x+0.056*sin(0.91*p.x+3.0*z);
}
fn inshore(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 0.17+0.89*sin(3.0*a-1.1)+1.11*sin(2.0*a+0.13)-1.171*bell(0.61*(cove(z)-13.0))-3.971*bell(0.41*(cove(z)+10.5));
}
fn weatherAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(weatherTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(weatherTex,i,0),textureLoad(weatherTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(weatherTex,i+vec2i(0,1),0),textureLoad(weatherTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
// Single-scattering approximation near the sun, grading from the
// cool zenith to the maritime haze reflected in the Channel.
fn skyTint(rd: vec3f) -> vec3f {
    var sunDir: vec3f = normalize(vec3f(-0.821,0.197,0.59));
    var sunAmt: f32 = 0.58 + 0.58 * sat(uniforms.sunlight);
    var up: f32 = sat(rd.y);
    var sunCos: f32 = dot(rd, sunDir);
    var sunDot: f32 = sat(sunCos);

    var g: f32 = 0.68;
    var hg: f32 = (1.0 - g * g) / (4.0 * 3.14159265 * pow(max(0.07, 1.0 + g * g - 2.0 * g * sunCos), 1.5));
    var mieGlow: f32 = sat(hg * 0.24) * exp(-up * 4.8);

    var zenBlue: vec3f = vec3f(0.026, 0.119, 0.281);
    var midBlue: vec3f = vec3f(0.091, 0.211, 0.359);
    var coolHor: vec3f = vec3f(0.271, 0.317, 0.351);
    var warmHor: vec3f = vec3f(0.57, 0.413, 0.261) * sunAmt;
    var sunSide: f32 = sat(pow(max(0.0001, sunDot), 1.35) * 0.88 + 0.16);
    var horCol: vec3f = mix(coolHor, warmHor, sunSide);

    var sky: vec3f = mix(horCol, midBlue, smoothstep(0.0, 0.22, up));
    sky = mix(sky, zenBlue, smoothstep(0.18, 0.68, up));
    sky += vec3f(0.98, 0.78, 0.46) * (pow(max(0.0001, sunDot), 14.0) * 0.24 + mieGlow * 0.34) * sunAmt;

    return sky;
}
// Integrate extinction along an oblique path through the layer.
// Following the sun into adjacent columns gives each tower a dark base.
fn draw(pixel: vec2f) -> vec4f {
    var a: f32 = (pixel.x/864.0-0.33)*2.43;
    var h: f32 = 0.91*pixel.y/256.0;
    var horizontal: vec2f = vec2f(sin(a),cos(a));
    var ray: vec3f = vec3f(horizontal.x*sqrt(1.0-h*h),h,horizontal.y*sqrt(1.0-h*h));
    var clearAir: vec3f = skyTint(ray);
    if (h<0.013) { return vec4f(clearAir,1.0); }
    var dir: vec2f = horizontal*(1.045*sqrt(1.0-h*h)/(0.127+h));
    var driftUV: vec2f = vec2f(256.0,64.0);
    var size: vec2f = vec2f(512.0,384.0);
    var thin: vec4f = weatherAt((driftUV+dir*46.0)/size);
    var veil: f32 = smoothstep(0.47,0.811,thin.w)*smoothstep(0.39,0.63,thin.x);
    clearAir += vec3f(0.057,0.054,0.047)*veil;
    var through: f32 = 1.0;
    var cloud: vec3f = vec3f(0.0);
    var key: vec3f = mix(vec3f(0.89,0.831,0.761),vec3f(1.739,1.091,0.531),uniforms.sunlight);
    for (var j: i32 = 0; j<18; j++) {
        var level: f32 = (f32(j)+0.5)/18.0;
        var q: vec2f = driftUV+36.0*dir*(0.887+0.201*level);
        var w: vec4f = weatherAt(q/size);
        var cap: f32 = sat((w.x-0.623)*4.17);
        var mass: f32 = w.x-0.679-0.75*sq(level-0.37-0.27*cap+0.67*(w.y-1.0));
        mass += (w.w-0.47)*0.19*sin(23.1*level+w.z*7.13);
        if (mass<=0.0) { continue; }
        var s: vec4f = weatherAt((q+vec2f(-3.7,-1.1))/size);
        var occlusion: f32 = max(0.0,(s.x-0.573)-0.81*sq(level-0.23));
        mass *= 0.587+0.48*smoothstep(0.29,0.631,w.z);
        var alpha: f32 = 1.0-exp(-mass*6.171/(h+0.47));
        var upwind: vec4f = weatherAt((q+vec2f(-7.97,-2.67))/size);
        var outer: vec4f = weatherAt((q+vec2f(-15.1,-4.31))/size);
        var castDepth: f32 = max(0.0,upwind.x-0.593-sq(level-0.181));
        castDepth += 0.74*max(0.0,outer.x-0.597-sq(level+0.13));
        var solar: f32 = exp(-14.9*occlusion-1.81*mass-9.17*castDepth);
        var light: vec3f = vec3f(0.083,0.107,0.173)*(0.91+level)+key*solar*(0.63+0.731*level)
            +vec3f(0.309,0.187,0.081)*smoothstep(0.019,0.139,mass)*(1.0-occlusion);
        cloud += through*alpha*light;
        through *= 1.0-alpha;
    }
    return vec4f(mix(clearAir,cloud+through*clearAir,smoothstep(0.013,0.189,h)),1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
