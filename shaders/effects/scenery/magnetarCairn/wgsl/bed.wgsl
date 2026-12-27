// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    umbra: f32,
    storm: f32,
    corona: f32,
    current: f32,
    flux: f32,
    lift: f32,
    mercury: f32,
    roughness: f32,
    dustfall: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var mistTex: texture_2d<f32>;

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

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn magView() -> f32 {
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn atlasAngle() -> f32 {
    // Once a ray can cross a pole, sample the entire circumference.
    return mix(2.431,6.28318530718,magView());
}

fn shotEye() -> vec3f {
    var t: f32 = clockPhase();
    var x: f32 = 2.18*(uniforms.travel-0.5)+0.366*sin(2.0*t);
    var y: f32 = 1.614+0.761*(uniforms.altitude-0.5)+0.053*sin(t*3.0);
    var z: f32 = 2.99*(uniforms.approach-0.5);
    return vec3f(x,y,z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Follow the rising basalt beyond the river with a smooth lower bound.
    var radius: f32 = length(eye.xz);
    if (radius>20.0) {
        var scale: f32 = (20.0+10.0*(radius-20.0)/(radius-10.0))/radius;
        eye.x *= scale;
        eye.z *= scale;
    }
    var bank: f32 = abs(eye.x)+2.1;
    var clearance: f32 = 1.15+0.93*smoothstep(2.1,14.0,length(eye.xz))*smoothstep(2.21,11.71,bank)
        +2.78*smoothstep(3.1,19.0,bank)*smoothstep(7.71,27.17,abs(eye.z));
    if (eye.y<clearance+0.16) {
        var floorY: f32 = clearance+0.0256/(clearance+0.32-eye.y);
        eye.y = mix(eye.y,floorY,smoothstep(0.0,0.11,length(eye-shotEye())));
    }
    if (eye.y>7.0) { eye.y = 7.0+5.0*(eye.y-7.0)/(eye.y-2.0); }
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var up: f32 = 1.0-smoothstep(0.62,1.55,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.188);
    p = turn(p,0.032*sin(2.0*t+0.451));
    var yz: vec2f = turn(vec2f(p.y,0.967-0.437*up-0.061*(uniforms.approach-0.5)),-0.003+0.064*(uniforms.altitude-0.5)+0.024*cos(t+0.17));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.127*(uniforms.travel-0.5)+0.079*up+0.056*sin(t));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }

fn eclipseAxis(t: f32) -> vec3f {
    return normalize(vec3f(0.342+0.026*cos(t),0.332+0.019*sin(t),1.0));
}

fn clouds(p: vec2f) -> vec4f {
    var uv: vec2f = fract(p)*512.0-vec2f(0.5);
    var a: vec2i = (vec2i(floor(uv))+vec2i(512))%vec2i(512);
    var b: vec2i = (a+vec2i(1))%vec2i(512);
    var x: vec4f = textureLoad(mistTex,a,0);
    var y: vec4f = textureLoad(mistTex,vec2i(b.x,a.y),0);
    var z: vec4f = textureLoad(mistTex,vec2i(a.x,b.y),0);
    var w: vec4f = textureLoad(mistTex,b,0);
    var f: vec2f = fract(uv);
    return mix(mix(x,y,f.x),mix(z,w,f.x),f.y);
}

fn distanceAt(z: f32) -> f32 { return 0.191+z*(0.0131+0.000241*z); }
// A meander whose wavelength increases down-valley.
fn bend(z: f32) -> f32 {
    var arm: f32 = 1.417-0.411*exp(-sq((z-4.79)*1.161))+0.233*sin(2.49*z+0.78);
    var curve: f32 = 1.579*cos(0.951*z+0.511)+0.973*cos(0.417*z+0.417);
    return mix(arm,curve,smoothstep(4.879,7.271,z));
}

fn channel(p: vec2f) -> vec2f {
    var width: f32 = 1.011+0.131*cos(1.427*p.y)+0.12*sin(p.y*0.43)+0.022*p.y;
    return vec2f(p.x-bend(p.y),width);
}

// Magnetic poles bind the wet basalt pools to their spike clusters.
fn poleSite(k: i32) -> vec2f {
    if (k == 1) { return vec2f(4.73,7.17); }
    if (k == 2) { return vec2f(-6.935,10.754); }
    if (k == 3) { return vec2f(5.5,15.693); }
    if (k == 4) { return vec2f(-6.37,6.17); }
    if (k == 5) { return vec2f(2.613,11.12); }
    return vec2f(-1.477,5.793);
}

fn basin(x: vec2f) -> f32 {
    var depth: f32 = 4.0;
    for (var i: i32 = 0; i<6; i++) {
        var q: vec2f = (x-poleSite(i))*vec2f(1.21,1.771);
        depth = min(depth,dot(q,q));
    }
    return depth;
}
// Distribute the innermost samples down to the point beneath the eye.
// Outside this short interval the authored radial spacing is unchanged.
fn bedRadius(z: f32) -> f32 {
    var spread: f32 = magView();
    if (spread<=0.0) { return distanceAt(z); }
    if (z<=0.5) { return 0.0; }
    return distanceAt(z)-distanceAt(0.5)*spread*(1.0-smoothstep(0.5,31.5,z));
}

// Each polar column is a radial cross section of the moving river
// and its volcanic banks. The section is finer near the viewer.
fn draw(pixel: vec2f) -> vec4f {
    var theta: f32 = (pixel.x/1536.0-0.5)*atlasAngle();
    var r: f32 = bedRadius(pixel.y);
    var eye: vec3f = camera();
    var p: vec2f = eye.xz+r*vec2f(sin(theta),cos(theta));
    var c: vec2f = channel(p);
    var t: f32 = clockPhase();

    // Continue the river through the pass behind the shot. Interpolate
    // the signed channel before taking its absolute bank distance.
    var join: f32 = smoothstep(1.55,4.71,-p.y);
    var returnSite: vec2f = vec2f(-p.x,-p.y-2.27);
    var site: vec2f = p;
    if (join>0.0) {
        var other: vec2f = channel(returnSite);
        c = mix(c,vec2f(-other.x,other.y),join);
        if (join>=1.0) { site = returnSite; }
    }
    var shape: vec4f = clouds(site*0.0531);
    var chips: vec4f = clouds(site*0.131+0.017*shape.xy);
    var slag: vec4f = clouds(site*0.473+0.031*chips.zw);
    if (join>0.0 && join<1.0) {
        var rock: vec4f = clouds(returnSite*0.0531);
        var grain: vec4f = clouds(returnSite*0.131+0.017*rock.xy);
        shape = mix(shape,rock,join);
        chips = mix(chips,grain,join);
        slag = mix(slag,clouds(returnSite*0.473+0.031*grain.zw),join);
    }
    var ridge: f32 = abs(c.x)-c.y+(shape.z-0.51)*0.321+(chips.w-0.48)*0.043;
    var cap: f32 = smoothstep(-0.061,0.143,ridge);
    var swell: f32 = 0.041*sin(1.793*p.y+1.141*c.x-t*2.0);
    var pressure: f32 = sin(1.711*c.x+1.331*p.y+0.721*shape.w-3.0*t);
    var meniscus: f32 = 0.047*exp(-abs(ridge)*10.7);
    var surface: f32 = 0.177+(0.251+uniforms.flux)*(swell+0.027*pressure)+meniscus;
    var scree: f32 = abs(2.0*chips.x-1.0)*0.039+sq(slag.z)*0.053;
    var shards: f32 = 0.343*sq(1.0-abs(2.0*shape.z-1.0))*sq(chips.y);
    var crag: f32 = (0.037+0.079*shape.x+0.073*shape.w+shards)*smoothstep(0.0,1.371,ridge);
    var height: f32 = 0.181+cap*(scree+crag+0.053*chips.z);
    height += 0.037*bell((ridge-0.243)*4.1)*chips.w;
    var bankR: f32 = mix(r,mix(length(p),length(returnSite),join),magView());
    var swellBank: f32 = smoothstep(2.1,14.0,bankR)*smoothstep(2.21,11.71,ridge);
    height += swellBank*(0.107+0.817*sq(shape.y));
    var ravine: vec4f = clouds(site*0.0179+0.019*shape.xy);
    var veins: f32 = 1.0-abs(ravine.z*2.0-0.931);
    var flank: f32 = smoothstep(3.1,19.0,ridge)*smoothstep(7.71,27.17,site.y);
    var massif: f32 = sq(veins)*(0.791+1.671*ravine.x)+0.311*shape.z;
    var rocks: f32 = smoothstep(0.481,0.791,chips.z+0.19*chips.w)*smoothstep(0.071,0.39,ridge);
    height += rocks*(0.037+0.171*sq(slag.x));
    height += flank*massif;
    var pool: f32 = basin(site);
    var ferro: f32 = 0.451+0.033*bell(pool*2.91)+0.019*chips.x;
    height = mix(height,ferro,1.0-smoothstep(0.451,1.17,pool));
    var level: f32 = mix(surface,height,cap);
    return vec4f((level-eye.y)/max(0.00001,r),ridge,pool,level);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
