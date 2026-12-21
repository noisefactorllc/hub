@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> outputMode: i32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> rotation: f32;
@group(0) @binding(4) var<uniform> form: f32;
@group(0) @binding(5) var<uniform> spread: f32;
@group(0) @binding(6) var<uniform> detail: f32;
@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

const TAU: f32 = 6.28318530718;
const PI: f32 = 3.14159265359;

fn grainHash(q: vec2u) -> f32 {
    var bits: u32 = q.x * 1597334677u + q.y * 3812015801u;
    bits = (bits ^ (bits >> 16u)) * 2246822519u;
    bits = (bits ^ (bits >> 13u)) * 3266489917u;
    return f32((bits ^ (bits >> 16u)) & 16777215u) / 16777216.0;
}

// Bias integer lattice addresses by half a cell so reciprocal rounding cannot cross a repeat boundary.
fn grainAt(ij: vec2f, period: vec2f) -> f32 {
    var q: vec2f = ij - period * floor((ij + vec2f(0.5)) / period);
    return grainHash(vec2u(q));
}

fn an(p: vec2f, rate: vec2f) -> f32 {
    var q: vec2f = p * rate;
    var i: vec2f = floor(q);
    var u: vec2f = fract(q);
    var w: vec2f = u * u * (vec2f(3.0) - 2.0 * u);
    var a: f32 = mix(grainAt(i, rate), grainAt(i + vec2f(1.0, 0.0), rate), w.x);
    var b: f32 = mix(grainAt(i + vec2f(0.0, 1.0), rate), grainAt(i + vec2f(1.0), rate), w.x);
    var footprint: vec2f = rate / (zoom * fullResolution);
    return mix(mix(a, b, w.y), 0.5, smoothstep(0.48, 1.6, max(footprint.x, footprint.y)));
}

fn n(p: vec2f, rate: f32) -> f32 {
    return an(p, vec2f(rate));
}



fn ridge(x: f32, w: f32) -> f32 {
    var span: f32 = fwidth(x);
    var width: f32 = max(0.0001, sqrt(w * w + 0.17 * span * span));
    var k: f32 = (fract(x + 0.5) - 0.5) / max(width, 0.00001);
    return mix(exp(-k * k) * w / width, min(1.0, w * 1.77245), smoothstep(0.23, 0.66, span));
}

fn cell(p: vec2f, frequency: f32) -> vec3f {
    var rate: vec2f = vec2f(frequency);
    var lattice: vec2f = floor(p * rate);
    var local: vec2f = fract(p * rate);
    var nearest: f32 = 3.0;
    var second: f32 = 3.0;
    var id: f32 = 0.0;
    for (var j: i32 = 0; j < 9; j++) {
        var delta: vec2f = vec2f(f32(j % 3), f32(j / 3)) - vec2f(1.0);
        var ij: vec2f = lattice + delta;
        var rnd: vec2f = vec2f(grainAt(ij, rate), grainAt(ij + vec2f(7.0, 11.0), rate));
        var r: vec2f = delta + vec2f(0.13) + 0.74 * rnd - local;
        var d: f32 = dot(r, r);
        second = min(second, max(nearest, d));
        if (d < nearest) {
            nearest = d;
            id = grainAt(ij + vec2f(3.0, 1.0), rate);
        }
    }
    return vec3f(sqrt(nearest), sqrt(second) - sqrt(nearest), id);
}

// R stores relief, G the body pigment, B the second material and A the local fibre direction.
fn surfaceField(p: vec2f, px: f32) -> vec4f {
    var tension: f32 = an(p,vec2f(3.0,6.0));
    var foldY: f32 = p.y+0.046*(tension-0.5)+0.025*sin(TAU*(p.x+2.0*p.y));
    var fold: f32 = 8.0*foldY+0.19*an(p,vec2f(4.0,15.0));
    var stress: f32 = smoothstep(0.19,0.89,tension+0.19*(spread-0.5));
    var crease: f32 = ridge(fold,0.065)*stress;
    var creaseLip: f32 = ridge(fold+0.13,0.11)*stress;
    var branch: f32 = ridge(2.0*fold+0.32*sin(TAU*(4.0*p.x+foldY)),0.064)*(1.0-stress);
    var hideUV: vec2f = vec2f(p.x,2.0*foldY);
    var leatherCell: vec3f = cell(hideUV,21.0);
    var pebble: f32 = smoothstep(0.0,0.26,leatherCell.y)*(1.0-0.62*stress);
    var scuff: f32 = an(p,vec2f(47.0,6.0));
    var relief: f32 = 0.39+0.13*tension+0.11*creaseLip-(0.13+0.19*form)*crease-0.083*branch+detail*(0.089*pebble+0.044*scuff);
    var shade: f32 = 0.34+0.25*pebble+0.15*scuff+0.16*tension-0.24*crease-0.12*branch;
    return vec4f(relief,shade,0.45*creaseLip+0.43*stress*scuff,1.40+0.28*tension);
}

fn renderAt(coord: vec2f) -> vec4f {
    var plane: vec2f = coord / fullResolution - vec2f(0.5);
    if (outputMode == 0) {
        plane = (coord - 0.5 * fullResolution) / fullResolution.y;
        var offset: vec3f = -viewMatrix[3].xyz;
        var eye: vec3f = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
        var localRay: vec3f = vec3f(2.0 * plane * viewTanHalfFov, -1.0);
        var ray: vec3f = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
        var side: f32 = 2.0 * step(0.0, eye.z) - 1.0;
        var facing: f32 = -side * ray.z;
        var distanceToPlane: f32 = max(0.075, abs(eye.z)) / max(0.045, facing);
        plane = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    }
    var a: f32 = rotation * (PI / 180.0);
    var p: vec2f = vec2f(0.5) + (cos(a) * plane + sin(a) * vec2f(-plane.y, plane.x)) / zoom;
    var px: f32 = max(length(dpdx(p)), length(dpdy(p)));
    var field: vec4f = surfaceField(p, px);
    var stockUV: vec2f = p + 0.017 * vec2f(field.r, field.g);
    var tooth: f32 = an(stockUV, vec2f(66.0, 55.0)) - 0.5;
    var flecks: f32 = an(stockUV, vec2f(155.0, 164.0)) - 0.5;
    var finishGrain: f32 = detail * (0.82 * tooth + 0.63 * flecks);
    field.r += 0.066 * finishGrain;
    field.g += 0.178 * finishGrain;
    return vec4f(clamp(field.xyz, vec3f(0.0), vec3f(1.0)), field.w - a);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    return renderAt(position.xy);
}
