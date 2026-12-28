// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    turquoise: f32,
    sunlight: f32,
    focus: f32,
    motes: f32,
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

fn phase() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }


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

fn goldView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    var t: f32 = phase();
    return vec3f(-1.111+0.779*(uniforms.travel-0.5),1.277+0.319*(uniforms.altitude-0.5),1.017*(uniforms.approach-0.5)-0.371+0.111*sin(t*2.0));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0);
    // Walk along the pool between the inner walls. Give the piers and
    // their stepped capitals room where the camera crosses the landing.
    if (eye.z>11.0) { eye.z = 11.0+4.0*(eye.z-11.0)/(eye.z-7.0); }
    if (eye.z< -4.0) { eye.z = -4.0+3.0*(eye.z+4.0)/(-1.0-eye.z); }
    var leftPier: f32 = 1.0-smoothstep(0.53,1.8,abs(eye.z-3.127));
    var rightPier: f32 = 1.0-smoothstep(0.65,2.2,abs(eye.z-4.931));
    var upper: f32 = smoothstep(2.41,3.03,eye.y);
    var limitX: f32 = 3.88;
    if (eye.x<0.0) { limitX -= (0.62+0.64*upper)*leftPier; }
    else { limitX -= (2.39+0.57*upper)*rightPier; }
    var overX: f32 = max(0.0,abs(eye.x)-limitX+0.61);
    eye.x = sign(eye.x)*(min(abs(eye.x),limitX-0.61)+0.61*overX/(0.61+overX));
    var landing: f32 = (1.0-smoothstep(1.68,2.59,abs(eye.z-2.941)))*(1.0-smoothstep(0.85,1.36,eye.x));
    var plinth: f32 = (1.0-smoothstep(0.751,1.56,abs(eye.z-4.931)))*smoothstep(1.03,1.61,eye.x);
    var floorY: f32 = 0.213+1.21*max(landing,plinth);
    if (eye.y<floorY+0.19) { eye.y = floorY+0.0361/(floorY+0.38-eye.y); }
    if (eye.y>9.0) { eye.y = 9.0+5.0*(eye.y-9.0)/(eye.y-4.0); }
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = phase();
    var portrait: f32 = 1.0-smoothstep(0.661,1.491,uniforms.resolution.x/uniforms.resolution.y);
    var gate: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.281);
    if (rigChanged()) { gate *= rigFov(); }
    var yz: vec2f = turn(vec2f(gate.y,1.131-0.377*portrait),-0.127+0.017*cos(t));
    var xz: vec2f = turn(vec2f(gate.x,yz.y),0.119+0.041*sin(t)-0.111*portrait);
    let axis = normalize(vec3f(xz.x,yz.x,max(0.001,xz.y)));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c-vec3f(0.013,0.009,0.007),vec3f(0.0));
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = dot(light,vec3f(0.24,0.68,0.08));
    var hot: f32 = smoothstep(1.2,6.0,y);
    var x: vec3f = mix(light,vec3f(y),0.26*hot);
    var film: vec3f = x*(x+vec3f(0.046))/(x*(x+vec3f(0.25))+vec3f(0.32));
    var colorGain: vec3f = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    var displayColor: vec3f = sqrt(mix(film,colorGain,0.22-0.17*hot));
    var top: f32 = max(max(displayColor.r,displayColor.g),displayColor.b);
    var bright: f32 = max(0.0,top-0.791);
    return displayColor*((0.791+bright/(1.0+1.917*bright))/max(0.791,top));
}

// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var dist: f32 = (z-eye.z)/max(0.05,ray.z);
        var incidence: f32 = 1.0;
        var p: vec2f = eye.xy+ray.xy*dist;
        if (rigChanged()) {
            var skew: f32 = goldView()*(f32(k)-3.0)*0.491;
            var axis: vec2f = vec2f(sin(skew),cos(skew));
            var cosine: f32 = dot(ray.xz,axis);
            incidence = smoothstep(0.02,0.12,abs(cosine));
            var plane: f32 = z-goldView()*7.1;
            dist = (plane-dot(eye.xz,axis))*sign(cosine)/max(0.02,abs(cosine));
            p = vec2f(dot(eye.xz+dist*ray.xz,vec2f(axis.y,-axis.x)),eye.y+dist*ray.y);
        }
        if (dist <= 0.25 || dist >= depth) { continue; }

        var span: f32 = 0.56+0.04*z;
        var flow: vec2f = (p-(vec2f(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.541;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var edge: vec2f = abs(fract(flow)-vec2f(0.5));
        var fade: f32 = (1.0-smoothstep(0.371,0.499,max(edge.x,edge.y)))* (1.0-smoothstep(0.19,0.39,ray.y))*(1.0-smoothstep(3.01,6.11,p.y))*smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        fade *= incidence;
        light += vec3f(1.97,0.917,0.137)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes;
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
