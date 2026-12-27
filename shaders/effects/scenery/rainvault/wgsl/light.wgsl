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
    runnel: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fernTex: texture_2d<f32>;
@group(0) @binding(2) var solarTex: texture_2d<f32>;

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

fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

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

fn rainView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    return vec3f(0.791*(uniforms.travel-0.5),0.839+0.37*(uniforms.altitude-0.5),1.37*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    // Follow the valley bend as the dolly passes the lower buttresses.
    var bend: f32 = smoothstep(2.08,4.79,-eye.z)*(1.0-smoothstep(7.43,11.12,-eye.z));
    eye.x -= 1.67*bend;
    var z: f32 = clamp(eye.z,-2.1,11.6);
    var center: f32 = 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
    var rise: f32 = smoothstep(0.38,2.18,abs(eye.x-center));
    var outer: f32 = max(1.0-smoothstep(-1.04,-0.66,eye.z),smoothstep(10.3,11.6,eye.z));
    var floorY: f32 = 0.44+0.90*max(outer,rise);
    eye.y = max(eye.y,mix(min(floorY,shotOrigin().y),floorY,rainView()));
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y,0.89),-(0.099+0.033*(uniforms.altitude-0.5)));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.12*(uniforms.travel-0.5)-0.036);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn sun() -> vec3f { return normalize(vec3f(0.613,0.554,1.0)); }

fn canopySample(p: vec3f, expanded: bool) -> f32 {
    var at: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.045333333+vec2f(287.5,220.0);
    if (expanded) { at = (p.xy-p.z*sun().xy/sun().z)/0.094+vec2f(191.5,115.5); }
    var pos: vec2f = clamp(at,vec2f(0.0),vec2f(382.999,286.999));
    var i: vec2i = vec2i(floor(pos));
    var f: vec2f = fract(pos);
    var cella: vec4f = textureLoad(solarTex,i,0);
    var a: vec2f = cella.xy;
    if (expanded) { a = cella.zw; }
    var cellb: vec4f = textureLoad(solarTex,i+vec2i(1,0),0);
    var b: vec2f = cellb.xy;
    if (expanded) { b = cellb.zw; }
    var cellc: vec4f = textureLoad(solarTex,i+vec2i(0,1),0);
    var c: vec2f = cellc.xy;
    if (expanded) { c = cellc.zw; }
    var celld: vec4f = textureLoad(solarTex,i+vec2i(1,1),0);
    var d: vec2f = celld.xy;
    if (expanded) { d = celld.zw; }
    var lit: vec4f = vec4f(a.y,b.y,c.y,d.y)*smoothstep(vec4f(-0.04),vec4f(0.11),vec4f(p.z+0.083)-vec4f(a.x,b.x,c.x,d.x));
    var sunlit: f32 = mix(mix(lit.x,lit.y,f.x),mix(lit.z,lit.w,f.x),f.y);
    return mix(sunlit,0.22,smoothstep(0.0,16.0,length(pos-at)));
}

fn shaft(p: vec3f) -> f32 {
    var motion: f32 = rainView();
    if (motion<=0.0) { return canopySample(p,false); }
    if (motion>=1.0) { return canopySample(p,true); }
    return mix(canopySample(p,false),canopySample(p,true),motion);
}

// Integrate direct light separately. Upsampling rejects beams behind
// near leaves and tree roots using the opaque distance of each ray.
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var size: vec2f = vec2f(textureDimensions(fernTex,0));
    // Resolve half-texel depth ties toward the higher address.
    let raster = max((vec2i(size)*vec2i(41))/vec2i(100),vec2i(1));
    let sampleCell = vec2i(uv*vec2f(raster));
    let parentCell = ((sampleCell*vec2i(2)+vec2i(1))*vec2i(size))/(raster*vec2i(2));
    var depth: f32 = textureLoad(fernTex,parentCell,0).a;
    var path: f32 = min(depth,20.0);
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var seed: f32 = hashCell(vec2i(vec2f(parentCell)));
    var haze: f32 = 0.0;
    var sunlit: f32 = 0.0;
    for (var j: i32 = 0; j < 19; j++) {
        var d: f32 = (f32(j)+seed)*path/19.0;
        var p: vec3f = eye+ray*d;
        var bank: f32 = (0.36+0.57*exp(-abs(1.07-p.y)*1.07))*smoothstep(1.41,5.71,d);
        var transmission: f32 = shaft(p);
        // Louvered gaps in the high crown cast ribbons along the solar axis.
        var aperture: vec2f = p.xy-p.z*sun().xy/sun().z;
        var lateral: f32 = aperture.y-0.793*aperture.x;
        var sway: f32 = uniforms.wind*0.052*sin(t*2.0+aperture.x*0.71);
        var windowLight: f32 = 1.31*exp(-sq((lateral-0.73+sway)*5.2));
        windowLight += 0.96*exp(-sq((lateral-1.16+sway)*5.7));
        windowLight += 0.84*exp(-sq((lateral-1.96-sway)*6.1));
        windowLight += 0.39*exp(-sq((lateral-2.35+sway)*11.4));
        var wisps: f32 = noise2(vec2f(0.51*p.z+0.32*sin(t),0.68*p.y+0.33*cos(t)));
        haze += bank;
        sunlit += bank*transmission*(wisps+0.39)*(0.089+1.47*windowLight);
    }
    var strength: f32 = (0.25+uniforms.veil)*path/19.0;
    var air: f32 = 1.0-exp(-0.093*haze*strength);
    var halo: f32 = exp(-4.13*length(ray-sun()));
    var scatter: f32 = sunlit*strength*(0.039+0.379*halo);
    return vec4f(air,scatter,halo,path);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
