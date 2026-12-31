fn cycle() -> f32 {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(fract(time) + phase);
}

fn defocus(uv: vec2f, z: f32, targetZ: f32) -> f32 {
    var plane: f32 = targetZ + (tilt - 0.5) * (uv.x * 0.77 + uv.y * 0.35);
    return smoothstep(0.006, 0.28, abs(z - plane)) * aperture * 0.062 * fullResolution.y;
}

fn renderAt(coord: vec2f) -> vec4f {
    var uv: vec2f = (2.0 * coord - fullResolution) / fullResolution.y;
    var sweep: f32 = cycle() + 5.3535;
    var targetZ: f32 = focus + 0.23 * motion * rack * sin(sweep);
    let projected = coord;
    var baseSample: vec4f = loadExposure(projected);
    var radius: f32 = defocus(uv, baseSample.w, targetZ);
    var accum: vec3f = baseSample.rgb * abs(baseSample.rgb);
    var total: f32 = 1.0;
    // Accumulate signed light with a square-law transfer, preserving extended highlights.
    // Limit defocus bleed where the lens crosses a foreground silhouette.
    var tap: vec2f = vec2f(0.89, 0.45596);
    for (var i: i32 = 0; i < 18; i++) {
        if (radius <= 0.04) { break; }
        var reach: f32 = sqrt((f32(i) + 0.5) / 18.0) * radius;
        var offset: vec2f = tap * reach;
        var sampleAt: vec4f = loadExposure(projected + offset);
        var coc: f32 = defocus(uv + offset * (2.0 / fullResolution.y), sampleAt.w, targetZ);
        var d: f32 = sampleAt.w - baseSample.w;
        var cover: f32 = 1.0 - smoothstep(coc - 0.61, coc + 0.61, reach);
        var w: f32 = mix(cover, 1.0, smoothstep(0.0, 0.25, -d) * smoothstep(0.1, 1.0, radius));
        w *= 1.0 - smoothstep(0.08, 0.37, abs(d)) * 0.97;
        accum += w * sampleAt.rgb * abs(sampleAt.rgb);
        total += w;
        tap = vec2f(-0.737369 * tap.x - 0.67549 * tap.y, 0.67549 * tap.x - 0.737369 * tap.y);
    }
    var c: vec3f = mix(baseSample.rgb * abs(baseSample.rgb), accum / total, smoothstep(0.04, 0.85, radius));
    c = select(sign(c) * sqrt(abs(c)), baseSample.rgb, radius <= 0.04);
    var axis: vec3f = vec3f(0.57735026919);
    var a: f32 = TAU * (hueRotation / 360.0);
    var shifted: vec3f = c * cos(a) + cross(axis, c) * sin(a) + axis * dot(axis, c) * (1.0 - cos(a));
    var vignette: f32 = 1.0 / (1.0 + 0.054 * dot(uv, uv));
    if (nmExtendedColor) { return vec4f(nmP3ToWorking(shifted * vignette), 1.0); }
    return vec4f(clamp(shifted * vignette, vec3f(0.0), vec3f(1.0)), 1.0);
}
