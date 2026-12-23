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

// The seeds of a whole cell and of the next cell on each axis: 100 times
// (1031 * cell) mod 10000. The next one is 1031 further on. Each step is an
// exact integer for every whole cell that a float can hold. The half
// protects the floor, and the bound keeps the two scales apart.
vec4 nm_scenery_cells(vec2 i) {
    vec2 m = (i-10000.0*roundEven(i*0.0001))*1031.0;
    vec2 a = min((m-10000.0*floor((m+vec2(0.5))*0.0001))*100.0,vec2(999900.0));
    vec2 b = a+mix(vec2(103100.0),vec2(-896900.0),greaterThan(a,vec2(896850.0)));
    return vec4(a,b)*0.000001;
}

float nm_scenery_corners(vec4 k, vec2 u) {
    return mix(mix(nm_scenery_mix(k.xy),nm_scenery_mix(k.zy),u.x),
               mix(nm_scenery_mix(k.xw),nm_scenery_mix(k.zw),u.x),u.y);
}

float nm_scenery_noise(vec2 p) {
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    return nm_scenery_corners(nm_scenery_cells(floor(p)),u);
}

// The period is a whole number. The cell after the last one is cell 0,
// with the seed 0.
float nm_scenery_mapped_noise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    i.y -= period*floor(i.y/period);
    vec4 k = nm_scenery_cells(i);
    if (i.y>period-1.5) { k.w = 0.0; }
    return nm_scenery_corners(k,u);
}
