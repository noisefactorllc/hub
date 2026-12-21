@group(0) @binding(0) var<uniform> time: f32;
@group(0) @binding(1) var<uniform> phase: f32;
@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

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

fn rigProject(point: vec3f, focusDistance: f32) -> vec3f {
    let projected = (viewMatrix * vec4f(point * (5.0 / focusDistance), 1.0)).xyz;
    return projected * (focusDistance / 5.0) + vec3f(0.0, 0.0, focusDistance);
}


const TAU: f32 = 6.28318530718;

fn rot(v: vec2f, a: f32) -> vec2f {
    return cos(a) * v + sin(a) * vec2f(-v.y, v.x);
}

fn ridge(x: f32) -> f32 {
    var v: f32 = max(0.0, x);
    var v2: f32 = v * v;
    return v2 * v2 * v2;
}

fn pathPoint(a: f32, t: f32, side: f32) -> vec3f {
    // Two windings exchange energy along a common current.
    var pair: f32 = 2.0 * side - 1.0;
    var lag: f32 = t - 0.81 * sin(a) + 0.17 * pair;
    var h: f32 = a + 0.103 * sin(3.0 * a - 2.0 * t);
    var twist: f32 = 3.0 * h - 2.0 * t + 0.38 * sin(2.0 * a + lag);
    var crest: f32 = ridge(cos(2.0 * lag + h));
    var width: f32 = 0.219 + 0.078 * crest + 0.066 * sin(2.0 * a + t);
    var q: vec3f = vec3f(1.23 * sin(h), 0.36 * sin(2.0 * h + 0.57 * sin(t)) + 0.115 * cos(3.0 * h - t), 0.56 * cos(h));
    q += pair * width * vec3f(0.31 * sin(twist + a), cos(twist), sin(twist));
    q = vec3f(q.x, rot(q.yz, 0.31 * sin(t - 0.46 * q.x)));
    if (rigChanged()) {
        var projected: vec3f = rigProject(q, 3.3);
        var magnification: f32 = 3.3 / max(0.05, 3.3 - projected.z);
        return vec3f(projected.xy * magnification / rigFov(), projected.z);
    }
    var perspective: f32 = 3.3 / (3.3 - q.z);
    return vec3f(q.xy * perspective, q.z);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var t: f32 = TAU * fract(time + phase);
    var coord: vec2f = floor(position.xy);
    var side: f32 = coord.y;
    var intervals: f32 = 48.0;
    var u: f32 = min(coord.x, intervals) / intervals;
    var angle: f32 = TAU * u;
    return vec4f(pathPoint(angle, t, side), 1.0);
}
