// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    azure: f32,
    dunes: f32,
    breach: f32,
    lift: f32,
    gilt: f32,
    sunburst: f32,
    spindrift: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }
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
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}

fn lap() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn runZ() -> f32 { return 64.0*fract(uniforms.travel); }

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

fn chinaView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = lap();
    var sway: f32 = 0.67*sin(2.0*t)+0.12*sin(5.0*t);
    return vec3f(sway+1.358*(uniforms.approach-0.5),1.306+1.06*(uniforms.altitude-0.5)+0.085*sin(3.0*t),0.0);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0);
    // Clear the salt envelope along the track and over the high lateral banks.
    var route: f32 = 0.09817477*(eye.z+64.0*fract(uniforms.travel));
    var trail: f32 = 2.83*sin(3.0*route+0.51)+0.811*cos(5.0*route+0.31);
    var bound: f32 = 0.71+(0.37+0.73*uniforms.dunes)*0.558*smoothstep(0.39,4.73,abs(eye.x-trail)+0.17);
    bound += (0.36+1.23*uniforms.dunes)*1.784*smoothstep(2.21,10.91,abs(eye.x)+2.0);
    eye.y = max(eye.y,mix(min(bound,shotOrigin().y),bound,chinaView()));
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = lap();
    var up: f32 = 1.0-smoothstep(0.56,1.61,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.041*sin(2.0*t)+0.019*sin(5.0*t));
    var yz: vec2f = turn(vec2f(p.y,0.94-0.321*up+0.033*cos(t)),-0.097-0.046*sin(2.0*t+0.3));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.079*sin(2.0*t)+0.061*(uniforms.approach-0.5));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// World-aligned sheets, each with its own wind phase and focus distance.
fn driftPlane(eye: vec3f, ray: vec3f, depth: f32, t: f32, startZ: f32, plane: i32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 7; k++) {
        var anchor: f32 = floor(runZ()*0.375)+f32(k)+1.0;
        var row: f32 = anchor-24.0*floor(anchor/24.0);
        var z: f32 = anchor*2.66666667-runZ();
        var dist: f32 = (z-eye.z)/max(0.05,ray.z);
        if (plane>0) {
            var stepZ: f32 = sign(ray.z);
            anchor = floor((eye.z+startZ)*0.375)+0.5+stepZ*(f32(k)+0.5);
            row = anchor-24.0*floor(anchor/24.0);
            z = anchor*2.66666667-startZ;
            dist = (z-eye.z)/ray.z;
            z = abs(z-eye.z);
        }
        if (dist <= 0.25 || dist >= depth || z >= 16.0) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var span: f32 = 0.61+0.103*sin(row);
        var flow: vec2f = (p-(vec2f(sin(2.0*t+row),0.34*cos(t+2.03*row))))/span+vec2f(row*17.0);
        // Repeat the cells along the path, including the transverse sheets.
        var period: f32 = floor(64.0/span+0.5);
        if (plane==2) { flow.x += p.x*(period/64.0-1.0/span); }
        if (plane==3) { flow.y += p.y*(period/64.0-1.0/span); }
        var cell: vec2f = floor(flow);
        if (plane==2) { cell.x -= period*floor(cell.x/period); }
        if (plane==3) { cell.y -= period*floor(cell.y/period); }
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.65;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3f(0.513,0.437,0.298)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine*(1.0-smoothstep(13.0,16.0,z))/(1.0+blur*82.0);
    }
    return light*uniforms.spindrift;
}

fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    if (!rigChanged()) { return driftPlane(eye,ray,depth,t,runZ(),0); }
    var amount: f32 = chinaView();
    var glow: vec3f = vec3f(0.0);
    if (amount<1.0) { glow = driftPlane(eye,ray,depth,t,runZ(),0); }
    var moving: vec3f = vec3f(0.0);
    if (abs(ray.z)>0.07) {
        moving += driftPlane(eye,ray,depth,t,runZ(),1)*smoothstep(0.07,0.41,abs(ray.z));
    }
    var path: vec3f = eye;
    path.z += runZ();
    if (abs(ray.x)>0.07) {
        moving += driftPlane(path.zyx,ray.zyx,depth,t,0.0,2)*smoothstep(0.07,0.41,abs(ray.x));
    }
    if (abs(ray.y)>0.07) {
        moving += driftPlane(path.xzy,ray.xzy,depth,t,0.0,3)*smoothstep(0.07,0.41,abs(ray.y));
    }
    return mix(glow,moving,amount);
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
