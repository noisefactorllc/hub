struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    gearTurn: f32,
    pendulum: f32,
    sunbeams: f32,
    dialGlow: f32,
    brass: f32,
    dust: f32,
    altitude: f32,
    _pad0: f32,
};

@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldSampler: sampler;
@group(0) @binding(2) var worldTex: texture_2d<f32>;

fn softThresh(c: vec3f, th: f32) -> vec3f {
    let l = max(c.r, max(c.g, c.b));
    return max(c - vec3f(th * 0.70), vec3f(0.0)) * smoothstep(th, th + 0.55, l);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    let uv = pos.xy / max(uniforms.resolution * 0.5, vec2f(1.0));
    let px = 1.0 / max(uniforms.resolution, vec2f(1.0));
    let th = mix(0.86, 0.70, clamp(uniforms.dialGlow, 0.0, 1.0));
    var acc = vec3f(0.0);
    var wSum = 0.0;
    for (var j = -2; j <= 2; j++) {
        for (var i = -2; i <= 2; i++) {
            let fi = f32(i);
            let fj = f32(j);
            let off = vec2f(fi, fj) * px * 3.4;
            let w = exp(-0.22 * (fi * fi + fj * fj));
            let s = textureSample(worldTex, worldSampler, clamp(uv + off, vec2f(0.001), vec2f(0.999))).rgb;
            acc += softThresh(s, th) * w;
            wSum += w;
        }
    }
    let glow = acc / max(wSum, 0.0001);
    return vec4f(glow * mix(vec3f(1.06, 0.94, 0.76), vec3f(1.14, 0.96, 0.72), clamp(uniforms.sunbeams, 0.0, 1.0)), 1.0);
}
