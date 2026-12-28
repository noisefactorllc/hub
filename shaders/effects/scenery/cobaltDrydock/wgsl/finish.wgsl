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
@group(0) @binding(1) var worldTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}



fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c,vec3f(0.0));
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = dot(light,vec3f(0.24,0.68,0.08));
    var hot: f32 = smoothstep(1.2,6.0,y);
    var x: vec3f = mix(light,vec3f(y),0.26*hot);
    var film: vec3f = x*(x+vec3f(0.046))/(x*(x+vec3f(0.25))+vec3f(0.32));
    var colorGain: vec3f = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    var displayColor: vec3f = sqrt(mix(film,colorGain,0.22-0.17*hot));
    var top: f32 = max(max(displayColor.r,displayColor.g),displayColor.b);
    var bright: f32 = max(0.0,top-0.761);
    return displayColor*((0.761+bright/(1.0+3.51*bright))/max(0.761,top));
}

fn cycle() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }
@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

fn rigDivide(d: f32) -> f32 {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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
fn spacing(i: f32) -> f32 { return 7.117+4.611*i; }
fn lamp(i: f32) -> vec3f { return vec3f(-3.611,4.731,spacing(i*2.0)+0.411); }
fn sodium() -> vec3f { return vec3f(1.0,0.363,0.101)*(0.137+1.61*uniforms.lamps); }

// Wind carries the showers through the whole basin. Weight orthogonal
// curtains by incidence so the streaks keep a finite width on turns.
fn shower(eye: vec3f, ray: vec3f, depth: f32, t: f32, axis: vec2f) -> vec3f {
    var facing: f32 = dot(axis,ray.xz);
    if (abs(facing)<0.17) { return vec3f(0.0); }
    var plane: f32 = dot(axis,eye.xz);
    var stepT: f32 = sign(facing);
    var start: f32 = floor(plane*0.67)+0.5;
    var tangent: vec2f = vec2f(axis.y,-axis.x);
    var radiance: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j<11; j++) {
        var k: f32 = start+stepT*f32(j);
        var d: f32 = (k/0.67-plane)/facing;
        if (d>min(depth,24.0)) { break; }
        if (d<0.09) { continue; }
        var p: vec3f = eye+ray*d;
        var slant: f32 = dot(tangent,vec2f(0.111+0.03*sin(2.0*t+0.171*k),0.067));
        var st: vec2f = vec2f((dot(p.xz,tangent)-slant*p.y)*7.117,p.y*1.713+fract(uniforms.time)*96.0)+vec2f(k*3.711);
        var cell: vec2f = floor(st);
        var seed: f32 = hashCell(vec2i(vec2f(cell.x,cell.y-96.0*floor(cell.y/96.0))));
        var q: vec2f = fract(st)-vec2f(0.5);
        q.x -= 0.339*sin(seed*47.113);
        var radius: f32 = 0.027+0.013*abs(d-1.71-9.311*uniforms.focus);
        var a: f32 = bell(q.x/radius)*bell(q.y/(0.091+0.111*seed));
        var fade: f32 = smoothstep(0.09,0.57,d)*(1.0-smoothstep(10.7,21.0,d));
        var amount: f32 = a*smoothstep(0.591,0.961,seed)*fade*smoothstep(0.0,0.31,depth-d);
        var row: f32 = clamp(floor((p.z-7.528)/9.222+0.5),0.0,6.0);
        var local: f32 = bell(length(p-lamp(row))*0.297)+0.69*bell(length(p-vec3f(1.0,5.0,-11.3))*0.24);
        radiance += amount*(vec3f(0.071,0.103,0.179)+1.49*local*sodium())*(0.021/radius);
    }
    return radiance*uniforms.rain*abs(facing)*smoothstep(0.17,0.36,abs(facing));
}

fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var c: vec3f = vec3f(0.0);
    for (var j: i32 = 0; j<9; j++) {
        var k: f32 = f32(j);
        var z: f32 = 2.117+0.731*k+0.271*k*k;
        var d: f32 = (z-eye.z)/rigDivide(ray.z);
        if (d>depth || d<0.1) { continue; }
        var p: vec3f = eye+ray*d;
        var slant: f32 = 0.111+0.03*sin(t*2.0+k*0.171);
        var st: vec2f = vec2f((p.x-slant*p.y)*7.117,p.y*1.713+fract(uniforms.time)*96.0)+vec2f(3.711*k);
        var coord: vec2f = floor(st);
        var id: f32 = hashCell(vec2i(vec2f(coord.x,coord.y-96.0*floor(coord.y/96.0))));
        var q: vec2f = fract(st)-vec2f(0.5);
        q.x -= 0.339*sin(id*47.113);
        var blur: f32 = 0.013*abs(d-1.71-9.311*uniforms.focus);
        var radius: f32 = 0.027+blur;
        var a: f32 = bell(q.x/radius)*bell(q.y/(0.091+0.111*id));
        var local: f32 = bell(length(p-lamp(0.0))*0.297);
        var brightness: f32 = a*smoothstep(0.591,0.961,id)*smoothstep(0.0,0.31,depth-d);
        c += brightness*(vec3f(0.071,0.103,0.179)+1.49*local*sodium())*(0.021/radius);
    }
    if (rigChanged()) {
        var change: f32 = max(length(eye-authoredEye()),length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0)));
        var shift: f32 = smoothstep(0.0,1.17,change);
        if (shift>0.0) {
            var rainField: vec3f = shower(eye,ray,depth,t,vec2f(0.0,1.0))+shower(eye,ray,depth,t,vec2f(1.0,0.0));
            return mix(c*uniforms.rain,rainField,shift);
        }
    }
    return c*uniforms.rain;
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
    var grain: f32 = (hashCell(vec2i(vec2f(pixel)))-0.5)*0.007;
    return vec4f(clamp(expose(radiance)+vec3f(grain),vec3f(0.0),vec3f(1.0)),1.0);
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
