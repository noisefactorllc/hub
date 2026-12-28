// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    ochre: f32,
    torch: f32,
    karst: f32,
    skylight: f32,
    embers: f32,
    pools: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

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

fn cycle() -> f32 { return 6.28318530718*fract(uniforms.time); }


@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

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

fn horseView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

// Keep the free camera within the limestone passage. Ease toward the
// sides, ceiling and uneven bank while leaving longitudinal uniforms.travel free.
fn clearance(value: f32, anchor: f32, lo: f32, hi: f32) -> f32 {
    var rise: f32 = hi-anchor;
    var fall: f32 = anchor-lo;
    if (value>anchor) { return anchor+rise*(value-anchor)/(rise+value-anchor); }
    return anchor-fall*(anchor-value)/(fall+anchor-value);
}

fn shotEye() -> vec3f {
    var t: f32 = cycle();
    return vec3f(-0.323+0.619*(uniforms.approach-0.5)+0.181*sin(t*2.0),0.989+0.431*uniforms.altitude+0.031*cos(t*5.0),12.0*fract(uniforms.travel));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var place: vec3f = rigOrigin(shotEye(),vec3f(cos(0.637),0.0,-sin(0.637)),vec3f(0.0,1.0,0.0),vec3f(sin(0.637),0.0,cos(0.637)),2.0);
    place.z = 12.0*fract(place.z/12.0);
    var home: vec3f = shotEye();
    place.x = clearance(place.x,home.x,-0.84,1.019);
    place.y = clearance(place.y,home.y,0.932,2.078);
    return place;
}
fn viewRay(uv: vec2f) -> vec3f {
    var portrait: f32 = 1.0-smoothstep(0.63,1.317,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.23);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.019*cos(cycle()));
    var yz: vec2f = turn(vec2f(p.y,0.953-0.31*portrait),-0.089-0.037*sin(cycle()*2.0));
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.637-0.031*cos(cycle())-0.157*portrait);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(cos(0.637),0.0,-sin(0.637)),vec3f(0.0,1.0,0.0),vec3f(sin(0.637),0.0,cos(0.637)));
}

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c,vec3f(0.0));
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = dot(light,vec3f(0.24,0.68,0.08));
    var hot: f32 = smoothstep(1.2,6.0,y);
    var x: vec3f = mix(light,vec3f(y),0.26*hot);
    var film: vec3f = x*(x+vec3f(0.046))/(x*(x+vec3f(0.25))+vec3f(0.32));
    var colorGain: vec3f = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}

// Track sparks in the same periodic corridor as the mural.
fn shotCinders(ray: vec3f, zMax: f32) -> vec3f {
    if (ray.z<0.071) { return vec3f(0.0); }
    var eye: vec3f = camera();
    var total: vec3f = vec3f(0.0);
    var t: f32 = cycle();
    for (var j: i32 = 0; j < 8; j++) {
        var z: f32 = 1.5*f32(j)+0.73;
        var d: f32 = (12.0*fract((z-eye.z)/12.0))/ray.z;
        if (d<0.19 || d>min(zMax,9.731)) { continue; }
        var p: vec2f = eye.xy+ray.xy*d;
        if (p.x<0.217) { continue; }
        var band: f32 = f32(j);
        var m: vec2f = (p-vec2f(0.23*sin(3.0*t+band),0.19*cos(t+band)))/0.391;
        var i: vec2f = floor(m)+vec2f(0.0,band*37.0);
        var seed: f32 = hashCell(vec2i(i));
        var q: vec2f = fract(m)-vec2f(0.5)-0.617*(vec2f(seed,hashCell(vec2i(i+vec2f(1.0,37.0))))-vec2f(0.5));
        q += 0.079*vec2f(sin(2.0*t+seed*137.0),cos(3.0*t+seed*23.0));
        var radius: f32 = (0.0013+0.0041*seed+0.00071*d+0.0021*abs(d-3.7))/0.391;
        var r: f32 = dot(q,q)/sq(radius);
        var light: f32 = sq(sq(sat(0.47+0.53*sin(seed*87.0+t*4.0))));
        var fade: f32 = smoothstep(0.19,1.17,d)*(1.0-smoothstep(5.37,9.61,d))*smoothstep(0.0,0.17,zMax-d);
        var c: vec3f = mix(vec3f(1.37,0.471,0.091),vec3f(0.839,0.361,0.131),smoothstep(2.3,5.37,d));
        total += c*fade*smoothstep(0.217,1.237,p.x)*light*(exp(-r)+0.035*exp(-0.137*r));
    }
    return total*uniforms.embers;
}

// Trace the occupied cells along the sightline. Each ember and its halo
// stay inside one cell, including at the wrap between corridor sections.
fn cinders(ray: vec3f, zMax: f32) -> vec3f {
    var motion: f32 = horseView();
    if (motion<=0.0) { return shotCinders(ray,zMax); }
    var stopAt: f32 = min(zMax,9.61);
    if (stopAt<0.19 || uniforms.embers<=0.0) { return vec3f(0.0); }
    var eye: vec3f = camera();
    var t: f32 = cycle();
    var total: vec3f = vec3f(0.0);
    var cell: vec3f = floor((eye+ray*0.19)/0.6);
    var side: vec3f = step(vec3f(0.0),ray);
    var stride: vec3f = side*2.0-vec3f(1.0);
    var inv: vec3f = vec3f(1.0)/max(abs(ray),vec3f(0.0000001));
    var next: vec3f = ((cell+side)*0.6-eye)*stride*inv;
    for (var j: i32 = 0; j<32; j++) {
        var key: vec2f = vec2f(cell.x+37.0*cell.y,cell.z-20.0*floor(cell.z/20.0));
        var seed: f32 = hashCell(vec2i(key));
        var west: f32 = hashCell(vec2i(key+vec2f(13.0,41.0)));
        var north: f32 = hashCell(vec2i(key+vec2f(71.0,53.0)));
        var offset: vec3f = vec3f(seed,west,north)-vec3f(0.5);
        var drift: vec3f = vec3f(sin(3.0*t+west*89.1),cos(2.0*t+seed*53.3),sin(t+north*39.1));
        var center: vec3f = (cell+vec3f(0.5))*0.6+offset*0.311+drift*vec3f(0.057,0.079,0.043);
        var gap: vec3f = center-eye;
        var d: f32 = dot(gap,ray);
        if (d>0.19 && d<stopAt && center.y>0.163) {
            var offsetRay: vec3f = gap-ray*d;
            var radius: f32 = 0.0013+0.0041*seed+0.00071*d+0.0021*abs(d-3.7);
            var r: f32 = dot(offsetRay,offsetRay)/sq(radius);
            if (r<31.0) {
                var heat: f32 = sq(sq(sat(0.47+0.53*sin(seed*87.0+t*4.0))));
                var fade: f32 = smoothstep(0.19,1.17,d)*(1.0-smoothstep(5.37,9.61,d))*smoothstep(0.0,0.17,zMax-d);
                var firelight: f32 = 0.17+0.83*smoothstep(-0.63,1.237,center.x);
                var glow: vec3f = mix(vec3f(1.37,0.471,0.091),vec3f(0.839,0.361,0.131),smoothstep(2.3,5.37,d));
                var halo: f32 = (exp(-r)+0.035*exp(-0.137*r))*(1.0-smoothstep(0.049,0.064,length(offsetRay)));
                total += glow*fade*firelight*heat*halo;
            }
        }
        var leave: f32 = min(next.x,min(next.y,next.z));
        if (leave>=stopAt) { break; }
        var crossed: vec3f = step(next,vec3f(leave));
        cell += stride*crossed;
        next += inv*0.6*crossed;
    }
    total *= uniforms.embers;
    if (motion<1.0) { total = mix(shotCinders(ray,zMax),total,motion); }
    return total;
}

fn draw(uv: vec2f) -> vec4f {
    var pos: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var scene: vec4f = textureLoad(worldTex,pos,0);
    var grit: f32 = hashCell(vec2i(floor(uv*uniforms.resolution)))-0.5;
    return vec4f(clamp(expose(scene.rgb+cinders(viewRay(uv),abs(scene.a)))+vec3f(0.013*grit),vec3f(0.0),vec3f(1.0)),1.0);
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@location(0) uv: vec2f, @builtin(position) position: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(draw(vec2f(uv.x,1.0-uv.y)), position.xy);
}
