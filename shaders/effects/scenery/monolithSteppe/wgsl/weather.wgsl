// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunlight: f32,
    clouds: f32,
    wind: f32,
    lichen: f32,
    haze: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var vaporTex: texture_2d<f32>;

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
var<private> moved: bool;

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

// 0 in the original shot, 1 after the first degrees of a turn.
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

fn fbm4Clean(p: vec2f) -> f32 {
    var s: f32 = 0.0;
    var a: f32 = 0.50;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor((l+vec2f(0.5))/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor((b+vec2f(0.5))/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn hill(p: vec2f) -> f32 {
    var a: f32 = cp(p.y);
    var ridge: f32 = 0.261*cos(0.217*p.x+0.361*sin(a)-1.03);
    var swell: f32 = 0.121*sin(a+0.431*p.x)+0.091*cos(2.0*a-0.131*p.x);
    return ridge+swell-0.061+0.153*min(0.0,p.x*0.337+1.23)+0.137*bell((p.x-2.491)*0.49);
}

fn sun() -> vec3f { return normalize(vec3f(-0.09,0.099,1.0)); }
fn camera() -> vec3f {
    var z: f32 = fract(uniforms.travel)*24.0;
    var a: f32 = cp(z);
    var x: f32 = (uniforms.drift-0.5)*0.441-0.091*sin(a)-0.411*(1.0-cos(a));
    return vec3f(x,1.377+0.59*(uniforms.altitude-0.5)+0.053*cos(2.0*wave())+hill(vec2f(x,z)),z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var a: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.601,1.497,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.17);
    film = turn(film,0.008*sin(2.0*a));
    var yaw: f32 = 0.261+0.191*tall+0.071*sin(a)+0.089*(uniforms.drift-0.5);
    var yz: vec2f = turn(vec2f(film.y,0.99-0.251*tall),0.007-0.009*cos(2.0*a)+0.033*tall);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-yaw);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (moved) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

// The axes of the film: right, up and ahead.
fn lens() -> mat3x3f {
    return mat3x3f(normalize(gaze(vec2f(1.0,0.5))-gaze(vec2f(0.0,0.5))),
        normalize(gaze(vec2f(0.5,1.0))-gaze(vec2f(0.5,0.0))),gaze(vec2f(0.5)));
}

fn inLens(v: vec3f) -> vec3f {
    var axes: mat3x3f = lens();
    return vec3f(dot(v,axes[0]),dot(v,axes[1]),dot(v,axes[2]));
}

// The clouds are drawn around the heading of the view, in columns that close
// after a full turn. x is one column, y the bearing in the middle.
fn compass() -> vec2f {
    if (!moved) { return vec2f(6.28318530718/2061.0,0.281); }
    var aim: vec3f = gaze(vec2f(0.5));
    var grain: f32 = 6.28318530718/2061.0;
    return vec2f(grain,0.281+grain*floor((atan2(aim.x,aim.z+0.00001)-0.281)/grain+0.5));
}

fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    let i = vec2i(coord);
    let u = fract(coord);
    let a = mix(textureLoad(vaporTex,i,0),textureLoad(vaporTex,i+vec2i(1,0),0),u.x);
    let b = mix(textureLoad(vaporTex,i+vec2i(0,1),0),textureLoad(vaporTex,i+vec2i(1,1),0),u.x);
    let f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
fn ceiling(p: vec3f) -> f32 {
    var dome: f32 = 0.313+0.087*sin(3.71*p.x+2.671*p.z)-0.043*cos(8.931*p.x+3.73*p.z);
    var opening: f32 = 0.289*bell((p.x-0.631-0.171*p.z)*6.131)+0.261*bell((p.x+0.423+0.117*p.z)*5.11);
    var flank: f32 = 0.071*bell((p.x+0.14-0.23*p.z)*3.19);
    return dome+opening+flank-0.107;
}
fn density(p: vec3f, flux: vec3f) -> f32 {
    var n: f32 = volumeAt(p*vec3f(0.891,1.913,1.471)+flux).x;
    var puff: f32 = volumeAt(p*vec3f(2.731,5.731,3.971)+flux*1.641).x;
    return p.y-ceiling(p)+0.47*(n-0.49)+0.211*(puff-0.511)+0.353*(uniforms.clouds-0.731);
}
// Back-project the angular weather cell into the camera. Leave a
// border for filtered samples, including clamped panorama endpoints.
fn visibleCloud(az: f32, h: f32) -> f32 {
    if (moved) {
        if (h>0.781) { return 1.0; }
        var upright: f32 = 1.0-smoothstep(0.601,1.497,uniforms.resolution.x/uniforms.resolution.y);
        var seen: vec3f = inLens(normalize(vec3f(sin(az),h,cos(az))));
        var film: vec2f = 0.5*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.17);
        var past: vec2f = abs(seen.xy)*(0.99-0.251*upright)/rigFov()-seen.z*film;
        if (seen.z<0.0 || max(past.x,past.y)>0.031*(1.0+max(film.x,film.y))) { return 0.0; }
        return 1.0;
    }
    if (az< -1.077 || az>1.639 || h>0.781) { return 1.0; }
    var a: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.601,1.497,uniforms.resolution.x/uniforms.resolution.y);
    var yaw: f32 = 0.261+0.191*tall+0.071*sin(a)+0.089*(uniforms.drift-0.5);
    var pitch: f32 = 0.007-0.009*cos(2.0*a)+0.033*tall;
    var yz: vec2f = turn(vec2f(h,cos(az-yaw)),-pitch);
    var point: vec2f = turn(vec2f(sin(az-yaw),yz.x),-0.008*sin(2.0*a));
    var halfFilm: vec2f = 0.5*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.17);
    var gap: vec2f = abs(point)*(0.99-0.251*tall)-yz.y*halfFilm;
    if (max(gap.x,gap.y)>0.019*(1.0+max(halfFilm.x,halfFilm.y))) { return 0.0; }
    return 1.0;
}
// Integrate an anvil deck from below. Backlighting uses the distance
// the low sun crosses inside the bank, with a thin transmitted edge.
fn bank(az: f32, h: f32) -> vec4f {
    var rd: vec3f = normalize(vec3f(sin(az),h,cos(az)));
    var dist: f32 = length(sun()-rd);
    var a: f32 = wave();
    var flux: vec3f = vec3f(0.131*sin(a),0.059*cos(a),0.171*cos(a+0.71));
    var rayHeight: f32 = h+0.317;
    var z: f32 = 0.117;
    var trans: f32 = 1.0;
    var sum: vec3f = vec3f(0.0);
    var back: f32 = exp(-3.71*dist);
    for (var i: i32 = 0; i<24; i++) {
        if (trans<0.009 || z>1.67 || h<0.011) { break; }
        var p: vec3f = vec3f(az*(0.757+0.349*z),rayHeight*z-0.351,z);
        var thick: f32 = density(p,flux);
        if (thick< -0.107) { z += min(0.116,0.029-0.181*thick); continue; }
        var fine: vec2f = volumeAt(p*vec3f(10.91,17.313,9.893)+flux*2.71);
        var fineD: f32 = thick+0.087*(fine.x-0.53);
        var core: f32 = smoothstep(-0.031,0.121,fineD);
        var opacity: f32 = core*(1.0-smoothstep(1.37,1.671,z))*smoothstep(0.011,0.097,h);
        opacity *= smoothstep(0.013,0.103,dist)*smoothstep(0.03,0.27,uniforms.clouds);
        if (opacity>0.001) {
            var light: vec3f = normalize(vec3f(-0.14-p.x,0.031,0.491));
            var sampleA: f32 = density(p+light*0.071,flux);
            var sampleB: f32 = density(p+light*0.213,flux);
            var through: f32 = exp(-max(0.0,0.053+sampleA)*11.31-max(0.0,sampleB)*6.37);
            var edge: f32 = bell((fineD-0.007)*17.31);
            var key: f32 = sat(0.393+2.319*(thick-sampleA)+0.038*fine.y);
            var shade: vec3f = mix(vec3f(0.047,0.071,0.097),vec3f(0.151,0.213,0.331),key);
            var chroma: f32 = smoothstep(0.091,0.473,h);
            var lightCol: vec3f = mix(vec3f(0.973,0.77,0.57),vec3f(0.461,0.541,0.731),chroma);
            var beam: vec3f = (0.179+0.417*key)*lightCol+vec3f(1.137,0.863,0.479)*back;
            var local: vec3f = shade*(0.757+0.371*fine.x)+through*beam*(0.271+2.313*edge)*uniforms.sunlight;
            sum += local*trans*opacity;
            trans *= 1.0-opacity;
        }
        z += 0.061;
    }
    return vec4f(sum,trans);
}

// Integrate an anvil deck from below. Backlighting uses the distance
// the low sun crosses inside the bank, with a thin transmitted edge.
fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    var grid: vec2f = compass();
    var h: f32 = pixel.y/288.0*0.811-0.021;
    var az: f32 = (pixel.x-448.0)*grid.x+grid.y;
    az -= 6.28318530718*floor(az/6.28318530718+0.5);
    if (visibleCloud(az,h)<0.5) { return vec4f(0.0,0.0,0.0,1.0); }
    var result: vec4f = bank(az,h);
    var behind: f32 = abs(az)-2.9415927;
    if (behind>0.0 && moved) {
        // Behind the shot both ends of the deck run into each other.
        result = mix(result,bank(az-6.28318530718*(2.0*step(0.0,az)-1.0),h),0.5*smoothstep(0.0,0.2,behind));
    }
    return result;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
