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

// The four corners share one reduction per axis and endpoint. A whole
// cell maps to a multiple of 100, exactly representable through 2^26.
// Beyond that point preserve the original rounding of the scaled index.
fn nm_scenery_corners(grid: vec4f, u: vec2f) -> f32 {
    let m: vec4f = (grid-10000.0*floor(grid*0.0001+vec4f(0.5)))*1031.0;
    let hundredths: vec4f = (m-10000.0*floor((m+vec4f(0.5))*0.0001))*100.0;
    // Keep the integer scale separate from normalization.
    var k: vec4f = min(hundredths,vec4f(999900.0))*0.000001;
    if (any(abs(grid)>vec4f(671088.0))) {
        k = nm_scenery_codes(round(grid*100.0));
    }
    return mix(mix(nm_scenery_mix(k.xy),nm_scenery_mix(k.zy),u.x),
               mix(nm_scenery_mix(k.xw),nm_scenery_mix(k.zw),u.x),u.y);
}

fn nm_scenery_noise(p: vec2f) -> f32 {
    let i: vec2f = floor(p);
    let f: vec2f = fract(p);
    let u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    return nm_scenery_corners(vec4f(i,i+vec2f(1.0)),u);
}

fn nm_scenery_mapped_noise(p: vec2f, period: f32) -> f32 {
    let i: vec2f = floor(p);
    let f: vec2f = fract(p);
    let u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y: vec2f = vec2f(i.y,i.y+1.0);
    y -= period*floor(y/vec2f(period));
    return nm_scenery_corners(vec4f(i.x,y.x,i.x+1.0,y.y),u);
}
