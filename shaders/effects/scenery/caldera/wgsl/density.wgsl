// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    eruption: f32,
    wind: f32,
    charge: f32,
    river: f32,
    shimmer: f32,
    embers: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldTex: texture_2d<f32>;
@group(0) @binding(2) var cellsTex: texture_2d<f32>;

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

fn openArc() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var moveBy: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
}
fn sat(a: f32) -> f32 {
    return clamp(a,0.0,1.0);
}

fn sq(x: f32) -> f32 {
    return x*x;
}

fn cloudNoise(p: vec3f) -> f32 {
    var f: vec3f = fract(p);
    f = f*f*(vec3f(3.0)-2.0*f);
    var cell: vec2f = floor(p.xy)+floor(p.z)*vec2f(17.0,7.0);
    cell -= vec2f(128.0,16.0)*floor(cell/vec2f(128.0,16.0));
    var i: vec2i = vec2i(cell);
    var a: vec2f = mix(textureLoad(fieldTex,i,0).xy,textureLoad(fieldTex,i+vec2i(1,0),0).xy,f.x);
    var b: vec2f = mix(textureLoad(fieldTex,i+vec2i(0,1),0).xy,textureLoad(fieldTex,i+vec2i(1),0).xy,f.x);
    var pair: vec2f = mix(a,b,f.y);
    return mix(pair.x,pair.y,f.z);
}
fn draw(pixel: vec2f) -> vec4f {
    var tile: vec2i = vec2i(pixel)/128;
    var z: f32 = (f32(tile.x+8*tile.y)-23.5)*0.01333;
    var xy: vec2f = pixel/128.0-vec2f(tile);
    var x: f32 = (xy.x-0.5)*1.024;
    var h: f32 = xy.y*1.012-0.071;
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var age: f32 = fract(uniforms.time);
    var radius: f32 = 0.078+0.217*smoothstep(0.039,0.212,h)+0.257*max(h-0.14,0.0);
    var shaft: vec2f = vec2f(x+0.037*sin(9.0*h-t),z);
    var radial: f32 = length(shaft*vec2f(0.88,1.27));
    if (h< -0.057 || radial>max(0.222,radius*1.36)) { return vec4f(0.0); }
    var cycle: f32 = 5.63*log((h+0.159)/0.159)-3.0*age;
    var row: i32 = i32(floor(cycle))+8;
    var mass: f32 = -2.0;
    var hot: f32 = 0.0;
    var turn: f32 = 0.0;
    for (var j: i32 = -1; j<=2; j++) {
        var core: vec4f = textureLoad(cellsTex,vec2i(row+j,0),0);
        var orbit: vec4f = textureLoad(cellsTex,vec2i(row+j,1),0);
        var q: vec3f = (vec3f(shaft.x,h,shaft.y)-core.xyz)*core.w;
        var radiusQ: f32 = length(q.xz*vec2f(0.881,1.14));
        var roll: f32 = 0.326-length(vec2f(radiusQ-0.571,2.119*q.y));
        var cap: f32 = 0.573-length(q*vec3f(0.843,2.26,1.071));
        var lobe: vec3f = vec3f(0.79*orbit.x,0.072,0.586*orbit.y);
        var flank: vec3f = vec3f(0.469*orbit.z,-0.061,-0.68);
        var shell: f32 = 0.314-length((q-lobe)*vec3f(0.91,1.72,1.31));
        shell = max(shell,0.293-length((q+vec3f(lobe.x,0.078,lobe.z))*vec3f(0.847,1.61,1.29)));
        shell = max(shell,0.313-length((q-flank)*vec3f(0.93,1.63,1.41)));
        var fold: f32 = max(max(roll,cap),shell);
        var weight: f32 = 1.0-smoothstep(1.26,1.961,abs(f32(j)-fract(cycle)));
        mass = max(mass,fold-1.31*(1.0-weight));
        hot += weight*exp(-5.1*abs(q.y+0.139))*sq(sat(1.0-radiusQ*0.5));
        turn += weight*q.y*exp(-1.81*radiusQ);
    }
    var p: vec3f = vec3f(12.13*x,16.0*h-16.0*age,13.0*z);
    var ridge: f32 = cloudNoise(p+vec3f(0.216*sin(6.0*h+2.0*t),1.67*turn,0.076));
    var uv: vec3f = p+vec3f(1.41*ridge,0.313+0.941*turn,0.813*ridge);
    var a: f32 = cloudNoise(uv);
    var b: f32 = cloudNoise(2.0*uv+vec3f(a*1.81));
    var c: f32 = cloudNoise(4.0*uv+vec3f(b*1.289));
    var wrinkle: f32 = 0.169*(a-0.51)+0.119*(b-0.46)+0.061*(c-0.48)+0.129*(ridge-0.5);
    // Stacked cellular lobes carve scallops from the turbulent envelope.
    var sub: vec3f = vec3f(x*17.113,18.94*h-8.0*age,15.71*z)+vec3f(0.717*a,0.31*b+0.42*turn,0.419*c);
    var d1: vec3f = fract(sub)-vec3f(0.5);
    var d2: vec3f = fract(sub+vec3f(0.57,0.491,0.49))-vec3f(0.5);
    var bubble: f32 = min(dot(d1,d1),dot(d2,d2));
    var clump: f32 = mass+wrinkle-0.392*bubble+0.023;
    var outer: f32 = 1.0-smoothstep(1.071,1.351,radial/radius);
    var envelope: f32 = outer;
    outer *= 1.0-smoothstep(0.251,0.308,abs(z));
    outer *= 1.0-smoothstep(0.427,0.501,abs(x));
    if (rigChanged()) {
        var crossSection: f32 = length(vec2f(x/0.501,z/0.308));
        outer = mix(outer,envelope*(1.0-smoothstep(0.79,1.0,crossSection)),openArc());
    }
    outer *= 1.0-smoothstep(0.841,0.932,h);
    var base: f32 = smoothstep(-0.044,0.084,h);
    // Low toroidal eddies spread away from the vent below the rising core.
    // Their density uses the same world-space shadow and terrain tests.
    var apron: f32 = 0.0;
    if (h<0.153) {
        var distanceOut: f32 = length(vec2f(shaft.x,1.51*z));
        var train: f32 = distanceOut*13.3-2.0*age+0.49*ridge;
        var curl: f32 = cos(6.28318530718*train);
        var sill: f32 = 0.054+0.016*curl-0.19*distanceOut+0.039*(a-0.5);
        var seam: f32 = (h-sill)*17.1;
        var exposed: f32 = 1.0-smoothstep(0.092,0.212,distanceOut);
        apron = (0.71+0.24*curl)*exposed*smoothstep(-0.049,0.052,h);
        apron *= 1.0-smoothstep(0.019,0.96,seam*seam+2.67*bubble-1.73*wrinkle);
    }
    var body: f32 = outer*base*smoothstep(-0.018,0.044,clump);
    var d: f32 = max(body,apron);
    var flame: f32 = (0.097+1.271*hot)*exp(-3.21*radial-2.61*h);
    var opening: f32 = sat((0.163-clump)*6.09);
    return vec4f(d,flame*(1.0-0.81*apron),opening,0.56*a+0.25*c+0.19*ridge);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
