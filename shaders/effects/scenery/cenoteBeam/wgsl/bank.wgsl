// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    drift: f32,
    altitude: f32,
    sunbeam: f32,
    clarity: f32,
    caustics: f32,
    ripples: f32,
    foliage: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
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
fn sunSlope() -> vec2f { return vec2f(0.419,0.604); }
fn airSun() -> vec3f { return normalize(vec3f(sunSlope().x,1.0,sunSlope().y)); }
fn underwaterSun() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75019); }
fn camera() -> vec3f {
    var t: f32 = tau();
    return vec3f((uniforms.drift-0.5)*3.19+0.19*sin(t),1.41+1.07*(uniforms.altitude-0.5)+0.069*cos(t),-8.217+0.491*sin(t-0.51));
}
fn sight(uv: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var fwd: vec3f = normalize(vec3f(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.257);
    return normalize(fwd*0.859+p.x*right+p.y*up);
}
fn smin(a: f32, b: f32, k: f32) -> f32 {
    var h: f32 = sat(0.5+0.5*(b-a)/k);
    return mix(b,a,h)-k*h*(1.0-h);
}
// Fragmented littoral apron, with separate trench and drowned benches.
// Depth, dissolution hollows and coloration all follow the same joints.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(320.0,216.0))*(1.0/27.0);
    var k: f32 = fbm(p*0.479);
    var warped: vec2f = p+vec2f(0.373*k+0.127*noise2(3.1*p),0.371*noise2(p*1.971));
    var s: f32 = warped.x+0.287*warped.y+0.77*sin(warped.y*1.47);
    var wall: f32 = -2.1-3.191*smoothstep(0.27,4.11,s)-0.611*k;
    var shore: f32 = 1.0-smoothstep(-5.81,-3.91,s);
    var stepA: f32 = 1.0-smoothstep(-5.61,-5.317,s+1.97*(k-0.5));
    var stepB: f32 = 1.0-smoothstep(-2.373,-1.91,s-1.71*(k-0.5));
    var stepC: f32 = 1.0-smoothstep(-1.171,-0.67,s+0.773*(k-0.5));
    var density: f32 = noise2(0.831*warped);
    var joint: f32 = 1.0-smoothstep(0.007,0.091,abs(noise2(warped*1.19)-0.511));
    var crumb: f32 = fbm(p*2.311);
    var layer: f32 = smoothstep(0.31,0.661,density)*0.441+0.47*(crumb-0.5)-0.139*joint;
    var ridge: f32 = -1.347+0.593*stepB+0.31*stepC+0.457*shore+0.331*stepA+layer;
    ridge += 0.163*smoothstep(-3.31,-1.79,p.y)+0.19*(k-0.5);
    var sink: f32 = smoothstep(0.391,1.791,warped.x+0.219*p.y+1.971*k);
    ridge = mix(ridge,wall+1.271*layer,sink);
    // Carry the submerged shelf below the last row without moving either endpoint.
    let coast = smoothstep(-8.0,-6.0,p.y);
    ridge -= leaving()*(2.9*(1.0-coast)+coast*(1.0-coast)*(2.4*(k-0.5)+0.45*(crumb-0.5)));
    // Sink breaks along two oblique joint sets. Keep the top of each
    // drowned shelf intact between the dark, eroded slots.
    var jointUV: vec2f = vec2f(0.891*p.x+0.461*p.y,-0.41*p.x+0.811*p.y);
    jointUV += vec2f(k+0.117*crumb,density*0.377+0.081*crumb);
    var cuts: vec2f = abs(fract(jointUV*vec2f(0.911,1.171))-vec2f(0.5));
    var groove: f32 = 1.0-smoothstep(0.007,0.053,min(cuts.x,cuts.y));
    ridge -= 0.063*smoothstep(0.29,0.49,fract(3.11*ridge+0.27*k))+0.079*groove;
    return vec4f(ridge+0.061*noise2(p*9.331),layer-0.113*groove,crumb*(0.83+0.25*uniforms.foliage),max(groove,joint));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
