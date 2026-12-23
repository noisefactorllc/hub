// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

// Preserve the authored hundredth-cell seeds. Reducing by 970 leaves
// 70 because 970 * 1031 = 1000070. The intermediate products are
// exact integers in a highp float. The half-step protects the last floor.
fn nm_scenery_codes(p: vec4f) -> vec4f {
    let q: vec4f = p - 2000000.0*floor(p*0.0000005);
    let h: vec4f = floor(q*(1.0/970.0));
    let r: vec4f = (q-h*970.0)*1031.0+h*70.0;
    return (r-1000000.0*floor((r+vec4f(0.5))*0.000001))*0.000001;
}

fn nm_scenery_mix(uv: vec2f) -> f32 {
    var p3: vec3f = uv.xyx;
    // Bound each stage before reducing. A contracted dot product can
    // otherwise move a stone or a tree across the cell boundary.
    let term: vec3f = min(p3*(p3.yzx+vec3f(33.33)),vec3f(35.0));
    let pair: f32 = min(term.x+term.y,70.0);
    p3 += vec3f(min(pair+term.z,105.0));
    return fract((p3.x + p3.y) * p3.z);
}

fn nm_scenery_hash(p: vec2i) -> f32 {
    return nm_scenery_mix(nm_scenery_codes(vec4f(vec2f(p),vec2f(0.0))).xy);
}

// The seeds of a whole cell and of the next cell on each axis: 100 times
// (1031 * cell) mod 10000. The next one is 1031 further on. Each step is an
// exact integer for every whole cell that a float can hold. The half
// protects the floor, and the bound keeps the two scales apart.
fn nm_scenery_cells(i: vec2f) -> vec4f {
    let m: vec2f = (i-10000.0*round(i*0.0001))*1031.0;
    let a: vec2f = min((m-10000.0*floor((m+vec2f(0.5))*0.0001))*100.0,vec2f(999900.0));
    let b: vec2f = a+select(vec2f(103100.0),vec2f(-896900.0),a>vec2f(896850.0));
    return vec4f(a,b)*0.000001;
}

fn nm_scenery_corners(k: vec4f, u: vec2f) -> f32 {
    return mix(mix(nm_scenery_mix(k.xy),nm_scenery_mix(k.zy),u.x),
               mix(nm_scenery_mix(k.xw),nm_scenery_mix(k.zw),u.x),u.y);
}

fn nm_scenery_noise(p: vec2f) -> f32 {
    let f: vec2f = fract(p);
    let u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    return nm_scenery_corners(nm_scenery_cells(floor(p)),u);
}

// The period is a whole number. The cell after the last one is cell 0,
// with the seed 0.
fn nm_scenery_mapped_noise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    let f: vec2f = fract(p);
    let u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    i.y -= period*floor(i.y/period);
    var k: vec4f = nm_scenery_cells(i);
    if (i.y>period-1.5) { k.w = 0.0; }
    return nm_scenery_corners(k,u);
}
