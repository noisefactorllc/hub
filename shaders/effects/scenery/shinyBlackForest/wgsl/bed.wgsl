// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    bloom: f32,
    fracture: f32,
    fissure: f32,
    power: f32,
    current: f32,
    spores: f32,
    focus: f32,
    hue: f32,
    gloss: f32,
    halo: f32,
    trailIntensity: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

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

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn bedOrigin(eye: vec3f) -> vec2f {
    // Move the relief cache by whole texels so the bed, glass and
    // scattered light sample the same world positions as the view turns.
    var base: vec2f = eye.xz;
    if (rigChanged()) {
        var heading: vec3f = rigDirection(vec3f(0.0,0.0,1.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
        // Extend coverage beneath the lens before the near plates enter view.
        let rail = 2.1+4.8*uniforms.altitude;
        let lead = smoothstep(0.83,min(3.4,rail),eye.y);
        base += mix(vec2f(0.0,-256.0/12.0),vec2f(8.0*heading.x,20.0*(heading.z-1.0)),lead);
    }
    return floor(base*12.0)/12.0;
}

fn camera(phase: f32) -> vec3f {
    var eye: vec3f = vec3f(44.0*(uniforms.travel-0.5),2.1+4.8*uniforms.altitude,8.0*(uniforms.approach-0.5));
    if (rigChanged()) { eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0); }
    return eye;
}

// The two nearest nuclei define a bisector. Each plate has its own tilted
// mirror normal, with a bevel and a pulsing light source below the gap.
fn floorCell(p: vec2f, phase: f32) -> vec4f {
    var q: vec2f = p*0.43;
    var cell: vec2f = floor(q);
    var first: f32 = 100.0;
    var second: f32 = 100.0;
    var a: vec2f = vec2f(0.0);
    var b: vec2f = vec2f(0.0);
    var id: f32 = 0.0;
    for (var j: i32 = -1; j <= 1; j++) {
        for (var i: i32 = -1; i <= 1; i++) {
            var key: vec2f = cell+vec2f(f32(i),f32(j));
            var seed: f32 = hashCell(vec2i(key));
            var d: vec2f = key+vec2f(0.5)+0.34*vec2f(cos(seed*6.28+0.23*sin(phase)),sin(seed*6.28+0.23*sin(phase)))-q;
            var ds: f32 = dot(d,d);
            if (ds < first) { second = first; b = a; first = ds; a = d; id = seed; }
            else if (ds < second) { second = ds; b = d; }
        }
    }
    var edge: f32 = (second-first)/max(0.01,2.0*length(a-b));
    return vec4f(normalize(b-a),edge,id);
}

fn swell(p: vec2f, phase: f32) -> f32 {
    return 0.26*sin(0.61*p.x+0.31*p.y-2.0*phase)+0.18*sin(0.43*p.y+phase);
}

// Snap the moving window to world texels. The surface remains stationary
// under camera translation, while its plates rise independently.
fn draw(pixel: vec2f) -> vec4f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var origin: vec2f = bedOrigin(camera(phase));
    var p: vec2f = origin+(pixel-vec2f(256.0,0.0))/12.0;
    var cell: vec4f = floorCell(p,phase);
    var lift: f32 = 0.5+0.5*sin(phase*2.0+cell.w*19.0);
    var h: f32 = swell(p,phase)+min(cell.z*(0.36+1.8*lift),0.13+0.23*lift);
    var wave: f32 = 0.5+0.5*sin(0.82*p.x+0.41*p.y-3.0*phase+1.3*sin(p.y*0.45+phase));
    var emission: f32 = exp(-cell.z*13.0)*wave*wave;
    // Store a warped light column and its drift with the emitting fracture.
    var shear: f32 = 0.51*sin(2.18*p.x+1.17*p.y+phase)+0.23*sin(5.2*p.y-3.0*phase);
    var streak: f32 = 0.5+0.5*sin(13.6*p.x-6.3*p.y+shear*4.2+3.0*phase);
    var shaft: f32 = wave*exp(-cell.z*4.7)*streak*streak;
    return vec4f(h,emission,shaft,shear);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
