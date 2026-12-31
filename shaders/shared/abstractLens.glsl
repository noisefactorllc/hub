float cycle() {
    if (motion == 0.0) { return TAU * fract(phase); }
    return TAU * fract(fract(time) + phase);
}

float defocus(vec2 uv, float z, float targetZ) {
    float plane = targetZ + (tilt - 0.5) * (uv.x * 0.77 + uv.y * 0.35);
    return smoothstep(0.006, 0.28, abs(z - plane)) * aperture * 0.062 * fullResolution.y;
}

vec4 renderAt(vec2 coord) {
    vec2 uv = (2.0 * coord - fullResolution) / fullResolution.y;
    float sweep = cycle() + 5.3535;
    float targetZ = focus + 0.23 * motion * rack * sin(sweep);
    vec2 projected = coord;
    vec4 baseSample = loadExposure(projected);
    float radius = defocus(uv, baseSample.w, targetZ);
    vec3 accum = baseSample.rgb * abs(baseSample.rgb);
    float total = 1.0;
    // Accumulate signed light with a square-law transfer, preserving extended highlights.
    // Limit defocus bleed where the lens crosses a foreground silhouette.
    vec2 tap = vec2(0.89, 0.45596);
    for (int i = 0; i < 18; i++) {
        if (radius <= 0.04) { break; }
        float reach = sqrt((float(i) + 0.5) / 18.0) * radius;
        vec2 offset = tap * reach;
        vec4 sampleAt = loadExposure(projected + offset);
        float coc = defocus(uv + offset * (2.0 / fullResolution.y), sampleAt.w, targetZ);
        float d = sampleAt.w - baseSample.w;
        float cover = 1.0 - smoothstep(coc - 0.61, coc + 0.61, reach);
        float w = mix(cover, 1.0, smoothstep(0.0, 0.25, -d) * smoothstep(0.1, 1.0, radius));
        w *= 1.0 - smoothstep(0.08, 0.37, abs(d)) * 0.97;
        accum += w * sampleAt.rgb * abs(sampleAt.rgb);
        total += w;
        tap = vec2(-0.737369 * tap.x - 0.67549 * tap.y, 0.67549 * tap.x - 0.737369 * tap.y);
    }
    vec3 c = mix(baseSample.rgb * abs(baseSample.rgb), accum / total, smoothstep(0.04, 0.85, radius));
    c = radius <= 0.04 ? baseSample.rgb : sign(c) * sqrt(abs(c));
    vec3 axis = vec3(0.57735026919);
    float a = TAU * (hueRotation / 360.0);
    vec3 shifted = c * cos(a) + cross(axis, c) * sin(a) + axis * dot(axis, c) * (1.0 - cos(a));
    float vignette = 1.0 / (1.0 + 0.054 * dot(uv, uv));
    if (nmExtendedColor) { return vec4(nmP3ToWorking(shifted * vignette), 1.0); }
    return vec4(clamp(shifted * vignette, vec3(0.0), vec3(1.0)), 1.0);
}
