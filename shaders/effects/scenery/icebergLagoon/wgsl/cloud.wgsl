// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    icebergs: f32,
    glacierBlue: f32,
    ripples: f32,
    twilight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var grainSampler: sampler;
@group(0) @binding(2) var grainTex: texture_2d<f32>;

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


fn swing() -> f32 {
    if (!rigChanged()) { return 0.0; }
    // Resolve the quarter-turn through the dominant component. The
    // matrix can carry a signed zero exactly on the transverse axis.
    var x: f32 = -viewMatrix[0].z;
    var z: f32 = viewMatrix[2].z;
    if (abs(x)>abs(z)) { return sign(x)*(1.57079632679-atan(z/abs(x))); }
    if (abs(z)<0.000001) { return 0.0; }
    return atan2(x,z);
}

fn survey() -> f32 {
    var pitch: f32 = abs(viewMatrix[1].z);
    // A frustum containing the pole needs all longitudes. Overscan
    // the wrap by a texel on either side for the filtered lookups.
    var lens: f32 = max(0.0,rigFov()-1.0);
    var pole: f32 = pitch+0.235*lens;
    return min(6.31,2.24+1.19*lens+4.07*smoothstep(0.31,0.84,pole));
}

fn principal(a: f32) -> f32 {
    return a-6.28318530718*floor(a/6.28318530718+0.5);
}


fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn mineral(p: vec2f) -> vec4f {
    let p0 = abs(fract(p*0.5)*2.0-vec2f(1.0))*574.999;
    return textureSampleLevel(grainTex,grainSampler,(p0+vec2f(0.5))/576.0,0.0);
}

// A high layer of wind-streaked cirrus. Integrate optical thickness
// and sample the same layer toward the low sun for shadowing.
fn vapour(p: vec3f) -> f32 {
    var q: vec2f = vec2f(0.59,0.27)+p.xz*vec2f(0.036,0.053)+vec2f(0.03,0.17)*p.y;
    var broad: f32 = mineral(q).x;
    var striae: f32 = mineral(q*3.111+vec2f(0.19*broad)).x;
    return sat(3.12*(0.57*broad+0.43*striae-0.391)-1.11*sq(p.y-1.17));
}

fn filaments(az: f32, y: f32, t: f32, slit: f32, strength: f32, inputColor: vec3f) -> vec4f {
    var column = inputColor;
    // Thin, stretched filaments above a narrow opening at sundown.
    var uv: vec2f = vec2f(az*0.139-0.02*sin(t),y*2.19+0.159*az+0.007*cos(t));
    var veil: f32 = mineral(uv).x;
    var curl: f32 = mineral(uv*vec2f(2.78,4.39)+vec2f(0.16,0.067*veil)).x;
    var fibre: f32 = mineral(uv*vec2f(6.13,9.17)+vec2f(0.047*curl,0.23*veil)).x;
    var bank: f32 = sat(0.49+0.82*(veil-0.5)+0.47*(curl-0.5)+0.31*(fibre-0.5));
    var gate: f32 = bell((y+0.053*az-0.061+0.006*curl)*27.0);
    var twilightBand: f32 = bell((y+0.031*az-0.109+0.011*veil)*8.9);
    var ember: vec3f = vec3f(1.0,0.431,0.159)*slit;
    // The longitude-dependent veil thins before the pole. The
    // underlying cirrus volume remains continuous in world space.
    bank = mix(bank,0.5,smoothstep(0.76,0.946,y));
    column *= 0.761+0.441*bank;
    column += ember*(gate*0.235+twilightBand*(0.166+0.37*bank))*strength;
    column += vec3f(0.328,0.163,0.082)*bank*slit*gate*uniforms.twilight;
    return vec4f(column,1.0);
}

fn draw(pixel: vec2f) -> vec4f {
    var az: f32 = (pixel.x/704.0-0.5)*survey()-0.479+swing();
    var y: f32 = sq(pixel.y/176.0);
    var rd: vec3f = vec3f(sin(az)*sqrt(1.0-y*y),y,cos(az)*sqrt(1.0-y*y));
    var sun: vec3f = normalize(vec3f(-0.883,0.039,0.469));
    var mu: f32 = sat(dot(rd,sun));
    var slit: f32 = bell(principal(az+1.111)*1.479)*(1.0-smoothstep(0.76,0.946,y));
    var strength: f32 = (0.149+1.31*uniforms.twilight);
    var gold: vec3f = vec3f(1.0,0.521,0.231)*strength;
    var sky: vec3f = mix(vec3f(0.029,0.079,0.168),vec3f(0.156,0.213,0.323),exp(-5.71*y));
    sky += gold*slit*(0.039+0.897*exp(-5.93*y))*bell(4.53*(y-0.113));
    var trans: f32 = 1.0;
    var scatter: vec3f = vec3f(0.0);
    var t: f32 = phase();
    var stepSize: f32 = 0.142/(0.042+y);
    var forward: f32 = 0.087/pow(1.49-1.4*mu,1.5);
    for (var k: i32 = 0; k<9; k++) {
        var h: f32 = 0.541+0.142*f32(k);
        var p: vec3f = vec3f(rd.x*h/(y+0.042)+1.071*cos(t),h,rd.z*h/(y+0.042)+0.47*sin(t));
        var d: f32 = vapour(p);
        if (d<=0.0) { continue; }
        var vis: f32 = exp(-2.31*vapour(p+sun*1.61)-0.87*d);
        var opacity: f32 = 1.0-exp(-d*stepSize*0.479);
        var fill: vec3f = vec3f(0.053,0.087,0.143)*(0.71+vis);
        var warm: vec3f = gold*(0.161*slit+forward*(0.131+0.681*vis));
        scatter += (fill+warm)*trans*opacity;
        trans *= 1.0-opacity;
    }
    var column: vec3f = scatter+sky*trans;
    // Only the nonperiodic cirrus coordinates need overlapping charts.
    var x: f32 = principal(az);
    var color: vec4f = filaments(x,y,t,slit,strength,column);
    if (abs(x)>2.65) {
        var opposite: f32 = x-6.28318530718*sign(x);
        return mix(color,filaments(opposite,y,t,slit,strength,column),smoothstep(2.65,3.63318530718,abs(x)));
    }
    return color;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
