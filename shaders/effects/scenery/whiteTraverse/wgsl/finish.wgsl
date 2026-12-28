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
    arc: f32,
    drift: f32,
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

fn snowView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(1.91*(uniforms.travel-0.5),1.41+0.46*uniforms.altitude-0.33*uniforms.approach,4.2*(uniforms.approach-0.5));

}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.1);
    eye = clamp(eye,vec3f(-11.0,0.7,-17.0),vec3f(11.0,26.0,26.0));
    // Follow the inside curve to the open edge, then clear the roof.
    var height: f32 = 3.73+0.991*uniforms.arc;
    var ascent: f32 = smoothstep(height-1.49,height-0.27,eye.y);
    var sideRoom: f32 = sqrt(max(0.0,(height-0.711)*(height-0.711)-(eye.y-0.531)*(eye.y-0.531)));
    var leftWall: f32 = 4.61-0.049*eye.z-8.23*sideRoom/height;
    var apron: f32 = smoothstep(-16.91,-14.13,eye.z)*(1.0-smoothstep(13.51,20.97,eye.z));
    var roof: f32 = 1.0-smoothstep(9.77,15.91,eye.y);
    var edge: f32 = mix(leftWall,10.13,ascent);
    eye.x = mix(eye.x,max(eye.x,edge),apron*roof);
    eye.y = max(eye.y,0.53+0.281*smoothstep(1.4,6.0,abs(eye.x)));
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.032*cos(2.0*phase));
    var yz: vec2f = turn(vec2f(film.y,0.83),-(0.19-0.15*uniforms.approach));
    var xz: vec2f = turn(vec2f(film.x,yz.y),-(0.14*(0.5-uniforms.travel)));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 9; k++) {
        var layer: f32 = f32(k);
        var z: f32 = 1.491+2.637*layer;
        var d: f32 = (z-eye.z)/max(0.051,ray.z);
        if (d <= 0.19 || d>=depth) { continue; }
        var p: vec2f = eye.xy+d*ray.xy;
        var span: f32 = 0.397+0.011*z;
        var angle: f32 = 0.423+0.113*sin(1.37*z+2.0*t);
        var pos: vec2f = turn(p,-0.423)/span;
        var period: f32 = 9.0+floor(3.411*fract(layer*0.641));
        var flow: vec2f = pos+vec2f(-period*fract(uniforms.time),37.17*layer-0.437*uniforms.drift*cos(t+z));
        var cell: vec2f = floor(flow);
        cell.x -= period*floor(cell.x/period);
        var id: f32 = hashCell(vec2i(cell));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(vec2f(id,hashCell(vec2i(cell+vec2f(7.0,31.0))))-vec2f(0.5))*0.479;
        delta.y += 0.091*sin(t*3.0+id*21.7);
        delta = turn(delta,0.423-angle);
        var blur: f32 = min(0.027,0.00073*abs(d-6.0*uniforms.focus-1.2)/span);
        var width: f32 = blur+(0.00181+0.00231*id+0.000281*d)/span;
        var tail: f32 = (0.083+0.147*uniforms.drift)*(0.37+0.63*id);
        var r: f32 = sq(delta.x/(tail+blur))+sq(delta.y/width);
        var spot: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.193,1.371,d)*smoothstep(0.0,0.431,depth-d);
        var lightCone: f32 = exp(-4.911*length(ray-normalize(vec3f(0.771,0.281,1.0))));
        var tint: vec3f = vec3f(1.311,1.671,1.911)+vec3f(2.731,1.37,0.47)*lightCone;
        var falloff: f32 = (1.0-smoothstep(0.159,0.237,abs(delta.x)))*(1.0-smoothstep(0.109,0.137,abs(delta.y)));
        light += tint*exp(-r)*fade*falloff*(0.21+0.791*smoothstep(4.91,13.17,depth))*(0.051+0.631*spot)/(1.0+blur*41.0);
    }
    return light*uniforms.motes;
}

// Trace wind-aligned cells in world space so a streak seen from its
// end becomes a point, including when looking straight into the gust.
fn spindrift(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var movement: f32 = snowView();
    if (movement<=0.0) { return scatter(eye,ray,depth,t); }
    var light: vec3f = vec3f(0.0);
    var air: vec3f = vec3f(0.21*cos(t),0.19*sin(2.0*t),0.27*cos(t+0.3))*uniforms.drift;
    var start: vec3f = (eye-air)/0.837-vec3f(7.0,0.0,3.0)*fract(uniforms.time);
    var axis: vec3f = normalize(vec3f(0.91,0.141*sin(2.0*t),0.393));
    var along: vec3f = axis-dot(axis,ray)*ray;
    var span: f32 = length(along);
    along /= max(0.00001,span);
    var cell: vec3f = floor(start);
    var positive: vec3f = step(vec3f(0.0),ray);
    var direction: vec3f = 2.0*positive-vec3f(1.0);
    var period: vec3f = vec3f(0.837)/max(abs(ray),vec3f(0.000001));
    var edge: vec3f = (cell+positive-start)*direction*period;
    var bound: f32 = min(depth,20.0);
    var lightCone: f32 = exp(-4.911*length(ray-normalize(vec3f(0.771,0.281,1.0))));
    var tint: vec3f = vec3f(1.311,1.671,1.911)+vec3f(2.731,1.37,0.47)*lightCone;
    for (var k: i32 = 0; k < 46; k++) {
        var key: vec2f = vec2f(cell.x*3.0-7.0*cell.z,cell.y);
        var id: f32 = hashCell(vec2i(key));
        var seed: vec3f = vec3f(id,hashCell(vec2i(key+vec2f(13.0,41.0))),hashCell(vec2i(key+vec2f(71.0,19.0))));
        var rel: vec3f = (cell+vec3f(0.22)+0.56*seed-start)*0.837;
        rel.y += 0.051*sin(3.0*t+id*21.7);
        var d: f32 = dot(rel,ray);
        if (d>0.19 && d<bound) {
            var delta: vec3f = rel-ray*d;
            var x: f32 = dot(delta,along);
            var side: vec3f = delta-along*x;
            var blur: f32 = 0.00073*abs(d-6.0*uniforms.focus-1.2);
            var width: f32 = blur+0.00181+0.00231*id+0.000281*d;
            var tail: f32 = (0.041+0.074*uniforms.drift)*(0.37+0.63*id);
            var r: f32 = sq(x/(span*tail+width))+dot(side,side)/sq(width);
            if (r<12.0) {
                var spot: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
                var fade: f32 = smoothstep(0.193,1.371,d)*smoothstep(0.0,0.431,depth-d);
                fade *= (1.0-smoothstep(16.0,20.0,d))*(1.0-smoothstep(0.087,0.123,length(delta)));
                light += tint*exp(-r)*fade*(0.21+0.791*smoothstep(4.91,13.17,depth))*(0.051+0.631*spot)/(1.0+blur*81.0);
            }
        }
        if (min(edge.x,min(edge.y,edge.z))>=bound) { break; }
        if (edge.x<=min(edge.y,edge.z)) {
            cell.x += direction.x;
            edge.x += period.x;
        } else if (edge.y<=edge.z) {
            cell.y += direction.y;
            edge.y += period.y;
        } else {
            cell.z += direction.z;
            edge.z += period.z;
        }
    }
    light *= uniforms.motes;
    if (movement>=1.0) { return light; }
    return mix(scatter(eye,ray,depth,t),light,movement);
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var radiance: vec3f = sampleColor.rgb+spindrift(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(uniforms.time));
    var halo: vec3f = vec3f(0.0);
    var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    for (var i: i32 = 0; i < 8; i++) {
        var a: f32 = f32(i)*2.39996;
        var delta: vec2f = vec2f(cos(a),sin(a))*(0.96+0.14*f32(i*i))*uniforms.resolution.y/720.0;
        var spill: vec3f = textureLoad(worldTex,clamp(pixel+vec2i(round(delta)),vec2i(0),hi),0).rgb;
        halo += max(spill-vec3f(0.54),vec3f(0.0));
    }
    radiance += halo*0.026;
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
