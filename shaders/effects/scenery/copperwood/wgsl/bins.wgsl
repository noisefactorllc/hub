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
    spread: f32,
    twist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var boundsTex: texture_2d<f32>;

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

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
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.28*sin(phase)+0.69*(uniforms.travel-0.5),1.07+0.53*uniforms.altitude,1.11*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    var origin: vec3f = authoredEye();
    if (!rigChanged()) { return origin; }
    var pos: vec3f = rigOrigin(origin,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.2);
    var delta: vec3f = pos-origin;
    // Pass outside the flared trunk on a left orbit. Forward tracks
    // thread the opening between its long root and the low bough.
    var west: f32 = smoothstep(-0.63,0.63,-delta.x-0.53*delta.z+1.24*smoothstep(2.05,3.74,-delta.x));
    var lane: f32 = 1.0-smoothstep(0.45,2.35,abs(delta.x));
    var turnIn: f32 = smoothstep(0.4,1.5,length(delta.xz));
    var bend: f32 = smoothstep(0.25,2.94,pos.z)*(1.0-smoothstep(4.78+1.28*lane,7.45+1.24*lane,pos.z));
    bend *= turnIn*(1.0-smoothstep(4.0,10.0,pos.y));
    pos.x += bend*mix(max(0.0,1.16-0.78*origin.x-0.88*delta.x),-2.71,west);
    pos.z -= 0.84*bend*west;
    var bough: f32 = (1.0-smoothstep(0.72,3.74,abs(pos.z-4.1)))*(1.0-smoothstep(0.91,3.01,abs(pos.x-0.74)));
    pos.y -= 0.66*max(0.0,delta.y)*bough*turnIn*(1.0-smoothstep(4.52,7.18,pos.y));

    // Ease up from the moss to the higher banks and exposed roots.
    var bank: f32 = 0.61+1.27*smoothstep(0.5,3.1,length(pos.xz));
    var root: f32 = 0.47*(1.0-smoothstep(0.8,2.87,length(pos.xz-vec2f(-2.77,2.7))));
    var lift: f32 = max(0.0,bank+root-pos.y);
    pos.y += lift*lift/(0.16+lift);
    return pos;
}

// Conservative azimuth and elevation intervals in x/(abs(x)+z), y/(abs(y)+z).
fn draw(pixel: vec2f) -> vec4f {
    var size: vec2f = vec2f(48.0,36.0);
    // Each bank occupies a row of tiles, with a column for each hemisphere.
    var bank: i32 = i32(pixel.y)/72;
    var rear: bool = pixel.x>=96.0;
    var cell: vec2f = pixel-floor(pixel/vec2f(96.0,72.0))*vec2f(96.0,72.0);
    var l: vec2f = floor(cell)/size-vec2f(1.0);
    var h: vec2f = l+vec2f(1.0)/size;
    var eye: vec3f = camera();
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane < 4; lane++) {
        var mask: u32 = 0u;
        for (var j: i32 = 0; j < 17; j++) {
            var g: i32 = bank*68+lane*17+j;
            var lo: vec3f = textureLoad(boundsTex,vec2i(0,g),0).xyz-eye;
            var hi: vec3f = textureLoad(boundsTex,vec2i(1,g),0).xyz-eye;
            if (rear) {
                var oldZ: f32 = lo.z;
                lo.z = -hi.z;
                hi.z = -oldZ;
            }
            var nearL: vec2f = hi.xy*(vec2f(1.0)-abs(l))-min(l*lo.z,l*hi.z);
            var nearR: vec2f = max(h*lo.z,h*hi.z)-lo.xy*(vec2f(1.0)-abs(h));
            if (hi.z>0.0 && min(min(nearL.x,nearL.y),min(nearR.x,nearR.y)) > -0.009) {
                mask = mask | (1u<<u32(j));
            }
        }
        words[lane] = f32(mask);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
