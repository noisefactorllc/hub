// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

// Preserve the authored hundredth-cell seeds. Reducing by 970 leaves
// 70 because 970 * 1031 = 1000070. The intermediate products are
// exact integers in a highp float. The half-step protects the last floor.
vec4 nm_scenery_codes(vec4 p) {
    vec4 q = p - 2000000.0*floor(p*0.0000005);
    vec4 h = floor(q*(1.0/970.0));
    vec4 r = (q-h*970.0)*1031.0+h*70.0;
    return (r-1000000.0*floor((r+vec4(0.5))*0.000001))*0.000001;
}

float nm_scenery_mix(vec2 uv) {
    vec3 p3 = uv.xyx;
    // Bound each stage before reducing. A contracted dot product can
    // otherwise move a stone or a tree across the cell boundary.
    vec3 term = min(p3*(p3.yzx+vec3(33.33)),vec3(35.0));
    float pair = min(term.x+term.y,70.0);
    p3 += vec3(min(pair+term.z,105.0));
    return fract((p3.x + p3.y) * p3.z);
}

float nm_scenery_hash(ivec2 p) {
    return nm_scenery_mix(nm_scenery_codes(vec4(vec2(p),vec2(0.0))).xy);
}

// The four corners share one reduction per axis and endpoint. A whole
// cell maps to a multiple of 100, exactly representable through 2^26.
// Beyond that point preserve the original rounding of the scaled index.
float nm_scenery_corners(vec4 grid, vec2 u) {
    vec4 m = (grid-10000.0*floor(grid*0.0001+vec4(0.5)))*1031.0;
    vec4 hundredths = (m-10000.0*floor((m+vec4(0.5))*0.0001))*100.0;
    // Keep the integer scale separate from normalization.
    vec4 k = min(hundredths,vec4(999900.0))*0.000001;
    if (any(greaterThan(abs(grid),vec4(671088.0)))) {
        k = nm_scenery_codes(roundEven(grid*100.0));
    }
    return mix(mix(nm_scenery_mix(k.xy),nm_scenery_mix(k.zy),u.x),
               mix(nm_scenery_mix(k.xw),nm_scenery_mix(k.zw),u.x),u.y);
}

float nm_scenery_noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    return nm_scenery_corners(vec4(i,i+vec2(1.0)),u);
}

float nm_scenery_mapped_noise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    vec2 y = vec2(i.y,i.y+1.0);
    y -= period*floor(y/period);
    return nm_scenery_corners(vec4(i.x,y.x,i.x+1.0,y.y),u);
}
