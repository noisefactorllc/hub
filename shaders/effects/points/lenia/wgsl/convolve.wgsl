// Kernel convolution pass - applies K(r) gaussian shell kernel to density field

struct Uniforms {
    resolution: vec2f,
    muK: f32,
    sigmaK: f32,
    searchRadius: f32,
}

@group(0) @binding(0) var densityTex: texture_2d<f32>;
@group(0) @binding(1) var<uniform> uniforms: Uniforms;

const EPSILON: f32 = 0.0001;
const PI: f32 = 3.14159265359;

// Gaussian shell kernel K(r) = exp(-((r - μ) / σ)²)
fn kernel(r: f32, mu: f32, sigma: f32) -> f32 {
    let x = (r - mu) / sigma;
    return exp(-x * x);
}

@fragment
fn main(@builtin(position) fragCoord: vec4f) -> @location(0) vec4f {
    let size = vec2i(textureDimensions(densityTex, 0));
    let center = vec2i(fragCoord.xy);

    // Compute kernel weight for normalization
    var wK: f32 = 0.0;
    let numSamples: i32 = 64;
    let dr = uniforms.searchRadius / f32(numSamples);
    for (var i: i32 = 0; i < numSamples; i++) {
        let r = (f32(i) + 0.5) * dr;
        wK += kernel(r, uniforms.muK, uniforms.sigmaK) * r * dr;
    }
    wK = 1.0 / max(wK * 2.0 * PI, EPSILON);

    // The circular shell has the same weight at reflected offsets.
    // Walk each quadrant together, counting each axis only once.
    var U = vec3f(0.0);
    let radius = i32(floor(uniforms.searchRadius));
    var lo = center;
    var hi = center;
    for (var dy = 0; dy <= radius; dy++) {
        let y2 = f32(dy * dy);
        let span = i32(sqrt(max(0.0, uniforms.searchRadius * uniforms.searchRadius - y2)));
        lo.x = center.x;
        hi.x = center.x;
        var axis = textureLoad(densityTex, lo, 0).rgb;
        if (dy > 0) { axis += textureLoad(densityTex, hi, 0).rgb; }
        U += axis * (kernel(f32(dy), uniforms.muK, uniforms.sigmaK) * wK);
        for (var dx = 1; dx <= span; dx++) {
            lo.x = select(lo.x - 1, size.x - 1, lo.x == 0);
            hi.x = select(hi.x + 1, 0, hi.x + 1 == size.x);
            var density = textureLoad(densityTex, lo, 0).rgb + textureLoad(densityTex, vec2i(hi.x, lo.y), 0).rgb;
            if (dy > 0) {
                density += textureLoad(densityTex, vec2i(lo.x, hi.y), 0).rgb + textureLoad(densityTex, hi, 0).rgb;
            }
            let r = sqrt(f32(dx * dx) + y2);
            U += density * (kernel(r, uniforms.muK, uniforms.sigmaK) * wK);
        }
        lo.y = select(lo.y - 1, size.y - 1, lo.y == 0);
        hi.y = select(hi.y + 1, 0, hi.y + 1 == size.y);
    }

    // Keep narrow shell peaks finite in the half-float field.
    return vec4f(clamp(U, vec3f(-65504.0), vec3f(65504.0)), 1.0);
}
