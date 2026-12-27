// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    pulse: f32,
    tide: f32,
    radiance: f32,
    sunlight: f32,
    coral: f32,
    particles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn spin(p: vec2f, a: f32) -> vec2f {
    return vec2f(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}


fn square(a: f32) -> f32 {
    return a*a;
}

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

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

fn rigEye() -> vec3f {
    return rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.8);
}

fn eyeShift() -> vec2f {
    return vec2f(1.65*(uniforms.travel-0.5),0.58*(uniforms.altitude-0.5));
}

// Each colony grows by paired forks. Keep perspective depth and radius
// with each projected endpoint for tapered intersections and occlusion.
fn draw(pixel: vec2f) -> vec4f {
    var node: i32 = i32(pixel.x);
    var row: i32 = i32(pixel.y);
    var id: f32 = f32(row);
    var plane: f32 = f32(row/20);
    var cell: f32 = f32(row%20)-9.5;
    var seed: f32 = hashCell(vec2i(vec2f(id,29.0)));
    var z: f32 = 3.417-1.211*plane;
    var x: f32 = cell*0.231+0.069*(seed-0.5);
    var skirt: f32 = smoothstep(0.197,0.937,abs(x));
    var y: f32 = -0.557+0.091*skirt-0.071*plane+0.07*noise2(vec2f(x*4.11,11.71*plane));
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var p: vec3f = vec3f(x*z,y*z,z);
    var r: f32 = 0.0171+0.019*seed;
    if (node>0) {
        var twist: f32 = 0.213*(seed-0.5)+0.213*sin(2.0*t+1.791*id)+0.417*(uniforms.tide-0.5);
        var taper: f32 = 0.513+0.377*hashCell(vec2i(vec2f(id,17.1)))+0.417*skirt;
        var span: f32 = 0.0647*z*taper;
        var angle: f32 = 6.28318531*hashCell(vec2i(vec2f(id,1.791)));
        var level: i32 = i32(bitcast<u32>(f32(node))>>23u)-127;
        for (var j: i32 = 0; j<6; j++) {
            if (j>level) { break; }
            var branch: i32 = node>>u32(level-j);
            var side: f32 = 2.0*f32(branch%2)-1.0;
            var seedB: f32 = hashCell(vec2i(vec2f(id,f32(branch))));
            if (j>0) {
                twist = 0.731*twist+side*(0.191+0.741*seedB);
                angle += 0.311*side+0.613*(seedB-0.5);
                r *= 0.747;
            }
            var flow: f32 = twist+0.14*sin(t*3.0+f32(j)*0.49+id);
            var axis: vec3f = vec3f(sin(flow),cos(flow),0.59*sin(angle)*sin(flow)+0.131*cos(angle));
            p += span*(0.711+0.531*seedB)*axis;
            span *= 0.873;
        }
    }
    var view: vec2f = (p.xy-eyeShift()*vec2f(1.0,0.41))/p.z;
    if (rigChanged()) {
        var rel: vec3f = vec3f((view+vec2f(0.0,0.081))*p.z,p.z*0.519)-rigEye();
        var localPoint: vec3f = (viewMatrix[0].xyz*rel.x+viewMatrix[1].xyz*rel.y-viewMatrix[2].xyz*rel.z)*vec3f(1.0,1.0,-1.0);
        // Keep both ends in homogeneous form, even if the fork crosses
        // the eye plane. A negative radius marks a live camera endpoint.
        var d: f32 = localPoint.z/0.519;
        var clip: vec2f = (localPoint.xy-vec2f(0.0,0.081*d))/rigFov();
        return vec4f(clip,d,-r/min(1.0,rigFov()));
    }
    return vec4f(view,p.z,r/p.z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
