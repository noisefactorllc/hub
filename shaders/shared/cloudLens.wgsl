// Reconstruct the half-resolution volume without averaging across silhouettes.
fn cloudReconstruct(coord : vec2f) -> vec4f {
    var center: vec4f = loadExposure(coord);
    var sum: vec4f = center * 2.4;
    var total: f32 = 2.4;
    var tap: vec2f = vec2f(1.33, 0.0);
    for (var i: i32 = 0; i < 4; i++) {
        var neighbor: vec4f = loadExposure(coord + tap);
        var delta: vec4f = neighbor - center;
        var change: f32 = dot(delta.rgb, delta.rgb) + 1.36 * delta.w * delta.w;
        var weight: f32 = 1.0 - smoothstep(0.015, 0.11, change);
        sum += weight * neighbor;
        total += weight;
        tap = vec2f(-tap.y, tap.x);
    }
    return sum / total;
}

// Evaluate the ghosts along the axis between the light and its reflection
// through the optical center. Coordinates are in image-height units.
fn cloudGhost(p : vec2f, radius : f32) -> f32 {
    var d: vec2f = abs(p);
    var r: f32 = max(d.x, dot(d, vec2f(0.5, 0.8660254))) / radius;
    return (1.0 - smoothstep(0.84, 1.0, r)) * (0.32 + 0.68 * r);
}

fn cloudFlare(coord : vec2f, source : vec2f, emitter : vec3f) -> vec3f {
    var shape: vec2f = uniforms.fullResolution / uniforms.fullResolution.y;
    var center: vec2f = (source - vec2f(0.5)) * shape;
    var p: vec2f = (coord - 0.5 * uniforms.fullResolution) / uniforms.fullResolution.y;
    var delta: vec2f = p - center;
    var d: f32 = length(delta);
    var streak: f32 = exp(-abs(delta.y) * 339.0 - abs(delta.x) * 8.4);
    var flare: vec3f = emitter * (0.48 * streak + 0.61 * exp(-d * 23.0));
    flare += vec3f(0.41, 0.75, 0.92) * cloudGhost(p - 0.37 * center, 0.031) * 0.28;
    flare += vec3f(0.74, 0.28, 0.09) * cloudGhost(p + 0.27 * center, 0.017) * 0.46;
    flare += vec3f(0.16, 0.39, 0.34) * cloudGhost(p + 0.76 * center, 0.072) * 0.32;
    var rim: f32 = length(p + center);
    var ring: vec3f = exp(-135.0 * abs(vec3f(rim) - vec3f(0.132, 0.124, 0.116)));
    return flare + 0.11 * ring;
}

// Source visibility is sampled over a small area to avoid flicker when
// wisps pass the sun. Finish the exposure after compositing in linear light.
fn cloudDevelop(radiance : vec3f, coord : vec2f, emitter : vec3f, blur : f32, intensity : f32) -> vec3f {
    var c: vec3f = radiance;
    var solar: vec4f = sunAt(vec2f(0.5));
    // Resolve the limb at output resolution, behind the clouds and terrain.
    if (uniforms.sunDisc > 0.0 && solar.w > 0.0) {
        var radius: f32 = solar.w * uniforms.fullResolution.y;
        var edge: f32 = sqrt(0.36 + blur * blur);
        var distancePx: f32 = length(coord - solar.xy * uniforms.fullResolution);
        var coverage: f32 = 1.0 - smoothstep(radius - edge, radius + edge, distancePx);
        var r: f32 = distancePx / radius;
        var limb: f32 = 0.43 + 0.57 * sqrt(max(0.0, 1.0 - r * r));
        var trans: f32 = sunAt(coord / uniforms.fullResolution).z;
        var energy: f32 = radius * radius / (radius * radius + 0.25 * blur * blur);
        c += emitter * uniforms.sunTint * (intensity * uniforms.sunPower * coverage * limb * energy * trans);
    }
    if (uniforms.lensFlare > 0.0) {
        var border: vec2f = min(solar.xy, vec2f(1.0) - solar.xy);
        var gate: f32 = smoothstep(0.0, 0.055, min(border.x, border.y));
        if (gate > 0.0) {
            var offset: vec2f = vec2f(0.006 * uniforms.fullResolution.y / uniforms.fullResolution.x, 0.006);
            var crossOffset: vec2f = vec2f(-offset.x, offset.y);
            var clear: f32 = 0.4 * sunAt(solar.xy).z;
            clear += 0.15 * (sunAt(solar.xy + offset).z + sunAt(solar.xy - offset).z);
            clear += 0.15 * (sunAt(solar.xy + crossOffset).z + sunAt(solar.xy - crossOffset).z);
            c += cloudFlare(coord, solar.xy, emitter) * uniforms.sunTint * (uniforms.lensFlare * smoothstep(0.007, 1.0, clear) * gate * uniforms.sunPower);
        }
    }
    c = max(c, vec3f(0.0));
    var color: vec3f = sqrt(vec3f(1.0) - exp(-c));
    if (nmExtendedColor) { color += nmHighlight(c); }
    return color;
}
