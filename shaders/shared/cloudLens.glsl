// Reconstruct the half-resolution volume without averaging across silhouettes.
vec4 cloudReconstruct(vec2 coord) {
    vec4 center = loadExposure(coord);
    vec4 sum = center * 2.4;
    float total = 2.4;
    vec2 tap = vec2(1.33, 0.0);
    for (int i = 0; i < 4; i++) {
        vec4 neighbor = loadExposure(coord + tap);
        vec4 delta = neighbor - center;
        float change = dot(delta.rgb, delta.rgb) + 1.36 * delta.w * delta.w;
        float weight = 1.0 - smoothstep(0.015, 0.11, change);
        sum += weight * neighbor;
        total += weight;
        tap = vec2(-tap.y, tap.x);
    }
    return sum / total;
}

// Evaluate the ghosts along the axis between the light and its reflection
// through the optical center. Coordinates are in image-height units.
float cloudGhost(vec2 p, float radius) {
    vec2 d = abs(p);
    float r = max(d.x, dot(d, vec2(0.5, 0.8660254))) / radius;
    return (1.0 - smoothstep(0.84, 1.0, r)) * (0.32 + 0.68 * r);
}

vec3 cloudFlare(vec2 coord, vec2 source, vec3 emitter) {
    vec2 shape = fullResolution / fullResolution.y;
    vec2 center = (source - vec2(0.5)) * shape;
    vec2 p = (coord - 0.5 * fullResolution) / fullResolution.y;
    vec2 delta = p - center;
    float d = length(delta);
    float streak = exp(-abs(delta.y) * 339.0 - abs(delta.x) * 8.4);
    vec3 flare = emitter * (0.48 * streak + 0.61 * exp(-d * 23.0));
    flare += vec3(0.41, 0.75, 0.92) * cloudGhost(p - 0.37 * center, 0.031) * 0.28;
    flare += vec3(0.74, 0.28, 0.09) * cloudGhost(p + 0.27 * center, 0.017) * 0.46;
    flare += vec3(0.16, 0.39, 0.34) * cloudGhost(p + 0.76 * center, 0.072) * 0.32;
    float rim = length(p + center);
    vec3 ring = exp(-135.0 * abs(vec3(rim) - vec3(0.132, 0.124, 0.116)));
    return flare + 0.11 * ring;
}

// Source visibility is sampled over a small area to avoid flicker when
// wisps pass the sun. Finish the exposure after compositing in linear light.
vec3 cloudDevelop(vec3 radiance, vec2 coord, vec3 emitter, float blur, float intensity) {
    vec3 c = radiance;
    vec4 solar = sunAt(vec2(0.5));
    // Resolve the limb at output resolution, behind the clouds and terrain.
    if (sunDisc > 0.0 && solar.w > 0.0) {
        float radius = solar.w * fullResolution.y;
        float edge = sqrt(0.36 + blur * blur);
        float distancePx = length(coord - solar.xy * fullResolution);
        float coverage = 1.0 - smoothstep(radius - edge, radius + edge, distancePx);
        float r = distancePx / radius;
        float limb = 0.43 + 0.57 * sqrt(max(0.0, 1.0 - r * r));
        float trans = sunAt(coord / fullResolution).z;
        float energy = radius * radius / (radius * radius + 0.25 * blur * blur);
        c += emitter * sunTint * (intensity * sunPower * coverage * limb * energy * trans);
    }
    if (lensFlare > 0.0) {
        vec2 border = min(solar.xy, vec2(1.0) - solar.xy);
        float gate = smoothstep(0.0, 0.055, min(border.x, border.y));
        if (gate > 0.0) {
            vec2 offset = vec2(0.006 * fullResolution.y / fullResolution.x, 0.006);
            vec2 crossOffset = vec2(-offset.x, offset.y);
            float clear = 0.4 * sunAt(solar.xy).z;
            clear += 0.15 * (sunAt(solar.xy + offset).z + sunAt(solar.xy - offset).z);
            clear += 0.15 * (sunAt(solar.xy + crossOffset).z + sunAt(solar.xy - crossOffset).z);
            c += cloudFlare(coord, solar.xy, emitter) * sunTint * (lensFlare * smoothstep(0.007, 1.0, clear) * gate * sunPower);
        }
    }
    c = max(c, vec3(0.0));
    vec3 color = sqrt(vec3(1.0) - exp(-c));
    if (nmExtendedColor) { color += nmHighlight(c); }
    return color;
}
