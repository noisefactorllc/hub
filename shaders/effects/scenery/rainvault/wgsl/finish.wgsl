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
@group(0) @binding(2) var lightTex: texture_2d<f32>;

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

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(5) var<uniform> alpha: f32;
@group(0) @binding(6) var inputTex: texture_2d<f32>;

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

// World-aligned sheets, each with its own wind phase and focus distance.
fn moteLayer(eye: vec3f, ray: vec3f, depth: f32, t: f32, moved: bool) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var dist: f32 = (z-eye.z)/max(0.05,ray.z);
        if (moved) {
            var side: f32 = sign(ray.z);
            var sheet: f32 = floor((eye.z-1.5)/2.45)+0.5+side*(f32(k)+0.5);
            z = 2.45*sheet+1.5;
            dist = (z-eye.z)/ray.z;
            z = 1.5+2.45*(sheet-7.0*floor(sheet/7.0));
        }
        if (dist <= 0.25 || dist >= depth || (moved && dist>=16.0)) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var span: f32 = 0.56+0.04*z;
        var flow: vec2f = (p-(vec2f(0.43*sin(t+z)+0.057*sin(t*3.0+z),0.17*cos(t*2.0+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.65;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0017+0.0023*id+0.38*blur+dist*0.00061)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        if (moved) { fade *= 1.0-smoothstep(11.0,16.0,dist); }
        light += vec3f(2.71,1.84,0.59)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes;
}

fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var amt: f32 = rainView();
    if (amt<=0.0) { return moteLayer(eye,ray,depth,t,false); }
    // Sunlit uniforms.motes follow the camera lift. Keep the
    // lattice fixed along the channel so lateral movement retains parallax.
    var sprayEye: vec3f = vec3f(eye.x,eye.y-shotOrigin().y,eye.z);
    var mist: vec3f = vec3f(0.0);
    if (abs(ray.z)>0.06) {
        mist += moteLayer(sprayEye,ray,depth,t,true)*smoothstep(0.06,0.59,abs(ray.z));
    }
    if (abs(ray.x)>0.06) {
        mist += moteLayer(sprayEye.zyx,ray.zyx,depth,t,true)*smoothstep(0.06,0.59,abs(ray.x));
    }
    if (abs(ray.y)>0.06) {
        mist += moteLayer(sprayEye.xzy,ray.xzy,depth,t,true)*smoothstep(0.06,0.59,abs(ray.y));
    }
    if (amt>=1.0) { return mist; }
    return mix(moteLayer(eye,ray,depth,t,false),mist,amt);
}

fn tap(pixel: vec2i, d: f32) -> vec4f {
    var fog: vec4f = textureLoad(lightTex,pixel,0);
    var w: f32 = 1.0/(1.0+sq((fog.a-d)*2.1));
    return vec4f(w*fog.rgb,w);
}

fn radianceAt(uv: vec2f, depth: f32) -> vec3f {
    var size: vec2f = vec2f(textureDimensions(lightTex,0));
    var xy: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var d: f32 = min(20.0,depth);
    var sum: vec4f = mix(mix(tap(i,d),tap(i+vec2i(1,0),d),f.x),
                   mix(tap(i+vec2i(0,1),d),tap(i+vec2i(1,1),d),f.x),f.y);
    var air: vec3f = sum.rgb/max(0.002,sum.w);
    var ambient: f32 = mix(1.0-exp(-0.055*d*uniforms.veil),air.r,smoothstep(0.04,0.72,sum.a));
    var scatter: f32 = air.g*smoothstep(0.02,0.62,sum.a);
    return vec3f(0.117,0.281,0.391)*ambient*smoothstep(2.37,12.1,d)+vec3f(1.0,0.81,0.49)*scatter;
}

fn draw(uv: vec2f) -> vec4f {
    var i: vec2i = vec2i(uv*vec2f(textureDimensions(fernTex,0)));
    var s: vec4f = textureLoad(fernTex,i,0);
    var ray: vec3f = viewRay(uv);
    var eye: vec3f = camera();
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var jitter: f32 = hashCell(vec2i(vec2f(i)));
    var light: vec3f = s.rgb*exp(-0.047*min(s.a,23.0)*uniforms.veil);
    light += radianceAt(uv,s.a)+scatter(eye,ray,s.a,t);
    light *= 0.91;
    return vec4f(clamp(expose(light)+vec3f((jitter-0.5)*0.006),vec3f(0.0),vec3f(1.0)),1.0);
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
