// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunset: f32,
    storm: f32,
    curl: f32,
    ferrous: f32,
    sway: f32,
    charge: f32,
    buoyancy: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var rootTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;
@group(0) @binding(4) var seedTex: texture_2d<f32>;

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

fn sweep() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(d: f32) -> f32 { return exp(-d*d); }

@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(7) var<uniform> alpha: f32;
@group(0) @binding(8) var inputTex: texture_2d<f32>;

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

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn podView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = sweep();
    var tall: f32 = 1.0-smoothstep(0.731,1.491,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.23*uniforms.resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.017*sin(t));
    var yz: vec2f = turn(vec2f(p.y,1.03-0.291*tall),-0.011-0.057*sin(t*2.0)-0.109*tall);
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.071*cos(t+1.1)+0.041*sin(2.0*t));
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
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

// Distance to a tapered strand in the plane normal to the view ray.
// Soft coverage preserves narrow wires and the current moving along them.
fn arcLight(ray: vec3f, scene: vec4f) -> vec3f {
    var away: f32 = podView();
    var q: vec2f = ray.xy/(abs(ray.xy)+vec2f(max(0.00001,abs(ray.z))));
    var tile: vec2i = clamp(vec2i(floor((q+vec2f(1.0))*vec2f(28.0,23.0))),vec2i(0),vec2i(55,45));
    if (ray.z<0.0) { tile.y += 46; }
    var t: f32 = sweep();
    var px: f32 = 1.0/min(uniforms.resolution.y,uniforms.resolution.x);
    if (rigChanged()) { px *= rigFov(); }
    var depth: f32 = scene.a;
    var c: vec3f = scene.rgb;
    var halo: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<32; i++) {
        if (away<=0.0 && i>=16) { break; }
        var words: vec4f = textureLoad(binsTex,tile+vec2i(56*i,0),0);
        if (dot(words,vec4f(1.0))<0.5) { continue; }
        var seedId: i32 = i%8+80*(i/16);
        var prop: vec4f = textureLoad(seedTex,vec2i(seedId,1),0);
        if (prop.x<0.001) { continue; }
        for (var lane: i32 = 0; lane<4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j<20; j++) {
                if (bits==0u) { break; }
                var k: i32 = lane*20+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var a: vec4f = textureLoad(rootTex,vec2i(k,2*i),0);
                var b: vec4f = textureLoad(rootTex,vec2i(k,2*i+1),0);
                var v: vec3f = b.xyz-a.xyz;
                var tangent: vec3f = v-dot(v,ray)*ray;
                var raw: f32 = -dot(a.xyz,tangent)/max(0.0000001,dot(tangent,tangent));
                var h: f32 = sat(raw);
                // Clip the segment itself before computing its nearest
                // point. A segment can straddle the eye or a dune crest.
                var nearD: f32 = mix(0.05,0.001,away);
                if (away>0.0) {
                    var za: f32 = dot(ray,a.xyz);
                    var zb: f32 = dot(ray,b.xyz);
                    var farD: f32 = scene.a+max(a.w,b.w);
                    if (max(za,zb)<nearD || min(za,zb)>farD) { continue; }
                    if (abs(zb-za)>0.0000001) {
                        var lo: f32 = (nearD-za)/(zb-za);
                        var hi: f32 = (farD-za)/(zb-za);
                        h = clamp(h,sat(min(lo,hi)),sat(max(lo,hi)));
                    }
                }
                var p: vec4f = mix(a,b,h);
                var z: f32 = dot(ray,p.xyz);
                if (z<nearD || z>scene.a+p.w) { continue; }
                var delta: f32 = length(p.xyz-ray*z);
                var width: f32 = max(0.0001,px*z);
                var dist: f32 = max(0.0,delta-p.w);
                if (dist>0.019+0.009*z) { continue; }
                var cover: f32 = sat(0.5+(p.w-delta)/width)*sat(2.0*p.w/width);
                var u: f32 = (f32(k%12)+h)/12.0;
                var fog: f32 = exp(-0.049*max(0.0,z-4.0));
                var id: f32 = f32(k/12)*7.31+f32(i%16)*3.79+prop.w;
                var pulse: f32 = fract(id+3.0*fract(uniforms.time));
                var gate: f32 = smoothstep(0.0,0.061,pulse)*(1.0-smoothstep(0.937,1.0,pulse));
                var fire: f32 = 12.0*pulse-f32(k%12);
                var spark: f32 = 0.0;
                if (fire>=0.0 && fire<1.0) {
                    var pos: vec3f = mix(a.xyz,b.xyz,fire);
                    var sep: f32 = length(pos-ray*dot(pos,ray));
                    var w: f32 = 0.0031+0.0013*z;
                    spark = gate*(bell(sep/w)+0.071*bell(sep/(2.917*w)));
                    if (away>0.0) {
                        var sparkT: f32 = dot(pos,ray);
                        var vis: f32 = smoothstep(0.0,0.061,sparkT)*smoothstep(-w,w,scene.a-sparkT);
                        spark *= mix(1.0,vis,away);
                    }
                }
                var hot: f32 = 0.61+0.39*cos(id+u*3.71-t*3.0);
                var red: vec3f = vec3f(2.711,0.053,0.009)*fog*prop.x*uniforms.charge;
                var heat: f32 = (0.007+0.073*sq(hot)+spark*5.37)*hot;
                var wire: vec3f = vec3f(0.043,0.027,0.057)*fog+red*heat;
                if (k>=72) {
                    heat = 0.0;
                    spark = 0.0;
                    var crossProfile: f32 = dot(a.xyz-ray*dot(a.xyz,ray),cross(ray,v/max(0.00001,length(v))))/max(p.w,0.0001);
                    wire = vec3f(0.067,0.051,0.097)+vec3f(0.87,0.57,1.11)*bell((crossProfile-0.53)*4.31);
                    if (raw<0.0 && k>72) { cover *= 1.0-smoothstep(0.0,p.w,abs(raw)*length(tangent)); }
                    if (raw>1.0 && k<79) { cover *= 1.0-smoothstep(0.0,p.w,abs(raw-1.0)*length(tangent)); }
                }
                if (z<depth && cover>0.0) {
                    c = mix(c,wire,cover*prop.x);
                    if (cover>0.61) { depth=z; }
                }
                var radius: f32 = 0.0031+0.0013*z;
                halo += red*(heat*0.491*bell(dist/radius)+2.17*spark);
            }
        }
    }
    return c+halo;
}

fn draw(uv: vec2f) -> vec4f {
    var scene: vec4f = textureLoad(worldTex,vec2i(uv*vec2f(textureDimensions(worldTex,0))),0);
    var grit: f32 = hashCell(vec2i(floor(uv*uniforms.resolution)))-0.5;
    return vec4f(clamp(expose(arcLight(viewRay(uv),scene))+vec3f(0.013*grit),vec3f(0.0),vec3f(1.0)),1.0);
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
