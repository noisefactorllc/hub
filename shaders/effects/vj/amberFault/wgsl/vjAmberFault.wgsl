@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> phase: f32;
@group(0) @binding(7) var<uniform> hue: f32;
@group(0) @binding(8) var<uniform> glow: f32;
@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;

fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn projectPlane(plane: vec2f) -> vec3f {
    if (!rigChanged()) { return vec3f(plane, 1.0); }
    let offset = -viewMatrix[3].xyz;
    let eye = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let localRay = vec3f(2.0 * plane * viewTanHalfFov, -1.0);
    let ray = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    let side = 2.0 * step(0.0, eye.z) - 1.0;
    let facing = -side * ray.z;
    let distanceToPlane = max(0.075, abs(eye.z)) / max(0.045, facing);
    let hit = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    return vec3f(hit, smoothstep(0.045, 0.18, facing));
}

const TAU: f32 = 6.28318530718;

fn cell(x: f32) -> f32 {
    return fract(x + 0.5) - 0.5;
}

fn bell(x: f32) -> f32 {
    return 1.0 / (1.0 + x * x);
}

fn pulse(t: f32) -> f32 {
    return 0.5 + 0.5 * cos(t);
}

fn ridge(x: f32) -> f32 {
    var v: f32 = max(0.0, x);
    var v2: f32 = v * v;
    return v2 * v2 * v2;
}

fn pigment(tint: f32) -> vec3f {
    var dye: vec3f = vec3f(0.5) + 0.5 * cos(TAU * (vec3f(hue + tint) + vec3f(0.0, 0.67, 0.33)));
    return dye * dye + vec3f(0.016, 0.008, 0.028);
}

// Pixel footprint controls the core. The wider optical halo stays in field units.
fn neon(d: f32, width: f32, tint: f32) -> vec3f {
    var span: f32 = max(width, 0.55 * fwidth(d));
    var core: f32 = bell(d / span) * (width / span);
    var halo: f32 = bell(d / (span + 4.0 * width)) * (width / span);
    return pigment(tint) * (1.95 * core + 0.55 * glow * halo) + vec3f(0.55 * core * core);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    let proj = projectPlane((position.xy - 0.5 * resolution) / resolution.y);
    var delta = (2.0 * position.xy - resolution);
    if (rigChanged()) { delta = 2.0 * proj.xy * resolution.y; }
    var p: vec2f = delta / (resolution.y * zoom);
    var t: f32 = TAU * fract(time + phase);
    var col: vec3f = vec3f(0.0);

    // Amber strata shear above the slower, dark bed of the fissure.
    var shear: f32 = 0.18 * sin(2.0 * t);
    var eye: vec2f = vec2f(p.x, p.y + shear * p.x - 0.152 * sin(2.46 * p.x - 2.0 * t + 0.77 * cos(t + 5.62 * p.x)));
    var vein: f32 = 0.04 * sin(7.2 * eye.x + 2.0 * t) + 0.017 * cos(16.0 * eye.x - 3.0 * t);
    var y: f32 = eye.y - vein;
    var side: f32 = 2.0 * smoothstep(-0.04, 0.04, y) - 1.0;
    var fault: f32 = abs(y) - 0.102 - 0.139 * 0.18f - 0.046 * cos(5.1 * eye.x - 3.0 * t);
    col = pigment(0.636) * (0.026 + 0.072 * bell(8.0 * y));
    col += pigment(0.065) * 0.35 * bell(32.0 * (fault + 0.043));
    for (var i: i32 = 0; i < 4; i++) {
        var k: f32 = f32(i);
        var z: f32 = 0.33333 * k;
        var drift: f32 = 2.0 * t + 1.318 * k;
        var x: f32 = p.x + side * (0.21 + 0.31 * z) * sin(drift) + 0.122 * 0.24f;
        var bank: f32 = fault - 0.49 * z - 0.124 * z * cos(3.9 * x + drift);
        var crackle: f32 = sin(8.8 * x + drift) * cos(17.4 * x - 2.0 * t);
        bank += 0.053 * crackle + 0.013 * sin(49.0 * x + 3.0 * drift);
        var cap: f32 = 1.0 - smoothstep(-0.012, 0.012, -bank);
        var strata: f32 = 8.0 * bank + 0.47 * sin(7.1 * x + 1.51 * bank - 2.0 * t);
        var film: f32 = 0.43 + 0.57 * pulse(strata + 1.16 * crackle);
        var fleck: f32 = ridge(cos(17.37 * x - 3.0 * t + 4.0 * bank));
        var scratch: f32 = cell(4.1 * strata + 0.16 * cos(9.9 * x + drift));
        var line: f32 = bell(26.0 * scratch) * (1.0 - smoothstep(0.21, 0.51, fwidth(strata)));
        var flare: f32 = ridge(cos(2.4 * x + 4.0 * bank - 3.0 * t));
        var stone: vec3f = pigment(0.061 + 0.05 * film) * (0.123 + 0.37 * film + 0.19 * fleck);
        stone += pigment(0.712) * 0.102 * (1.0 - film);
        stone *= 0.53 + 0.51 * line + 0.23 * pulse(11.0 * strata);
        stone += pigment(0.133) * bell(16.0 * bank) * (0.28 + 0.66 * flare + 0.43 * fleck);
        stone += vec3f(0.69, 0.43, 0.184) * bell(11.0 * (bank - 0.122)) * (0.23 + flare);
        var profile: f32 = clamp(bank * 9.3,0.0,1.0);
        var bevel: f32 = sqrt(max(0.0,profile * (2.0 - profile)));
        stone *= 0.36 + 0.64 * bevel;
        stone += pigment(0.137) * bell(11.0 * (bevel - 0.81)) * (0.41 + flare) * cap;
        col = mix(col, stone, cap * (0.83 + 0.14 * z));
        col += neon(bank, 0.005 + 0.003 * 0.16f, 0.149) * (0.22 + 0.47 * flare + 0.38 * fleck);
    }

    // Strain travels through translucent seams. Where they separate, a comb
    // of angular cleavage planes catches the light from the molten bed.
    var strain: f32 = 3.83 * eye.x - 2.0 * t + 1.12 * sin(2.04 * eye.x + t);
    var opening: f32 = 0.37 + 0.63 * pulse(strain);
    var plume: f32 = bell(3.75 * y) * (0.17 + opening);
    col += pigment(0.102) * 0.29 * plume * bell(7.0 * fault);
    for (var layer: i32 = 0; layer < 4; layer++) {
        var depth: f32 = f32(layer) / 3.0;
        var split: f32 = strain - 1.27 * depth;
        var tip: f32 = y + (depth - 0.5) * (0.23 + 0.34 * opening) + 0.042 * sin(2.0 * split + y * 5.9);
        var facetU: f32 = (eye.x + tip * (0.65 - 1.52 * depth)) * (6.8 + 4.0 * depth) + 0.36 * sin(split + 1.93 * y);
        var flank: f32 = cell(facetU);
        var seam: f32 = tip + 0.047 * abs(flank) + 0.053 * abs(cell(facetU * 0.47 + 0.15 * sin(split)));
        var light: f32 = ridge(cos(split + 3.3 * seam));
        var reach: f32 = (0.101 + 0.278 * opening) * (0.74 + 0.26 * sin(1.71 * facetU + 1.08 * tip));
        var face: f32 = abs(seam) / reach + abs(1.28 * flank);
        var lip: f32 = 1.0 - smoothstep(0.62, 1.1, face);
        var relief: f32 = pulse(5.6 * flank + 1.84 * depth + split);
        var glint: f32 = ridge(cos(4.9 * flank - 4.1 * seam - 1.37 * depth + split));
        var stair: f32 = 8.3 * seam + 0.35 * abs(flank) + 0.27 * sin(1.07 * facetU);
        var striae: f32 = bell(18.0 * cell(stair)) * (1.0 - smoothstep(0.29, 0.72, fwidth(stair)));
        var mineral: vec3f = mix(pigment(0.622), pigment(0.099), relief) * (0.09 + 0.61 * relief);
        mineral += vec3f(1.0, 0.69, 0.33) * (0.11 + glint) * (0.41 + striae + light);
        col = mix(col, mineral + col * 0.34, lip * (0.33 + 0.53 * depth));
        col += neon(seam, 0.004 + 0.002 * depth, 0.113 + 0.051 * depth) * (0.18 + 0.92 * light);
        col += vec3f(0.98, 0.84, 0.59) * lip * glint * bell(15.0 * flank);
    }

    // Flecks in the foreground drift at a different speed from the surface.
    for (var j: i32 = 0; j < 3; j++) {
        var depth: f32 = 1.0 + f32(j);
        var stream: vec2f = eye + vec2f(0.36 * side * sin(t + depth), 0.27 * sin(2.0 * t + depth));
        var grid: vec2f = stream * (3.17 * depth);
        var tile: vec3f = vec3f(floor(grid), depth);
        var seed: vec3f = fract(tile * vec3f(0.28, 0.51, 0.63) + vec3f(0.28, 0.59, 0.13));
        seed = fract((seed.xzy + seed.zxy) * (seed.xyz + vec3f(3.43, 5.91, 11.7)));
        var fleck: vec2f = fract(grid) - vec2f(0.21) - 0.58 * seed.xy;
        var size: f32 = 0.017 + 0.026 * seed.z;
        var blur: f32 = 0.43 * length(fwidth(grid)) + 0.026 / depth;
        var distanceToFleck: f32 = length(fleck * vec2f(1.4, 0.66)) / (size + blur);
        var dust: f32 = (1.0 - smoothstep(0.44, 1.25, distanceToFleck)) * size / (size + blur);
        var twinkle: f32 = 0.18 + 0.82 * ridge(cos(3.0 * t + 17.0 * seed.x));
        col += (pigment(0.122) + vec3f(0.46)) * dust * smoothstep(0.47, 0.95, seed.z) * twinkle * 1.31;
    }
    col *= 0.37 + 0.72 * bell(0.58 * length(p));

    // Carry linear light and coverage separately until the final resolve.
    col *= proj.z;
    return vec4f(clamp(col, vec3f(0.0), vec3f(128.0)), 1.0);
}
