// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    heat: f32,
    glaze: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }

fn gradeY(z: f32) -> f32 { return 0.117*z; }

// A thrown section is stored as pairs of profile nodes with adjacent slopes.
// The upper nodes turn inward, so the lip and open mouth remain visible.
fn profile(v: f32, family: f32, seed: f32) -> vec2f {
    var y: f32 = min(1.0,v*0.0833333333);
    var belly: f32 = sqrt(max(0.071,1.0-0.681*sq((y-0.437)*2.11)));
    var shoulder: f32 = smoothstep(0.617,0.911,y);
    var radius: f32 = mix(belly,0.51+0.171*seed,shoulder);
    if (family>0.5 && family<1.5) {
        radius = mix(0.27,1.0,sqrt(y))*0.941;
    }
    if (family>1.5 && family<2.5) {
        radius = mix(sqrt(max(0.091,1.0-0.611*sq((y-0.317)*2.49))),0.511,shoulder);
    }
    if (family>2.5) { radius = mix(belly,0.291,shoulder); }
    if (v==11.0) { y = 0.931; radius *= 0.971; }
    if (v==12.0) { y = 0.941; radius *= 1.061; }
    if (v==13.0) { y = 0.977; radius *= 1.123; }
    if (v==14.0) { y = 1.0; radius *= 1.061; }
    if (v==15.0) { y = 1.001; radius *= 0.951; }
    if (v==16.0) { y = 0.981; radius *= 0.897; }
    if (v==17.0) { y = 0.89; radius *= 0.891; }
    if (v==18.0) {
        y = 0.21;
        radius *= 0.89;
        // A shallow bowl narrows sharply below the belly.
        if (family==1.0) { radius = 0.471; }
    }
    return vec2f(radius,y);
}

fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.y);
    var j: i32 = i32(pixel.x);
    var id: f32 = f32(i);
    var a: f32 = hashCell(vec2i(vec2f(id,0.31)));
    var b: f32 = hashCell(vec2i(vec2f(id,3.71)));
    var family: f32 = floor(3.97*b);
    var r: f32 = 0.14+0.091*a;
    var h: f32 = 0.319+0.21*b;
    var slot: i32 = max(i-8,0);
    var block: f32 = f32(slot/12);
    var tier: f32 = f32((slot/4)%3);
    var span: f32 = f32(slot%4);
    var z: f32 = 1.791+2.671*block;
    var floorY: f32 = 0.117*z+0.416+0.689*tier;
    var root: vec3f = vec3f(1.891+0.131*a,floorY,z+(span-1.5)*0.571);
    if (family==1.0) { h *= 0.47; }
    if (i==0) { root = vec3f(1.469,0.6195,1.511); r=0.369; h=0.819; family=0.0; }
    if (i==1) { root = vec3f(1.373,0.6195,2.261); r=0.327; h=0.739; family=2.0; }
    if (i==2) { root = vec3f(1.433,0.6195,3.047); r=0.441; h=1.157; family=0.0; }
    if (i>=3 && i<6) { root = vec3f(0.996,0.6195+0.037*(id-3.0),2.661); r=0.143; h=0.133; family=1.0; }
    if (i==6) { root = vec3f(-1.191,gradeY(6.317)+0.037,6.317); r=0.261; h=0.673; family=3.0; }
    if (i==7) { root = vec3f(1.307,gradeY(4.462)+0.338,4.311); r=0.259; h=0.671; family=0.0; }
    if (block==0.0 && i>=8) {
        root.x = 2.111;
        if (tier<0.5) { root.x = 2.199; r*=0.73; }
    }
    if (j==0) { return vec4f(root,r); }
    if (j==1) { return vec4f(h,family,a,uniforms.glaze); }
    var v: f32 = f32(j-2);
    var ratios: vec2f = vec2f(r,h);
    var below: vec2f = profile(max(0.0,v-1.0),family,a)*ratios;
    var here: vec2f = profile(v,family,a)*ratios;
    var above: vec2f = profile(min(18.0,v+1.0),family,a)*ratios;
    var tangent: vec2f = normalize(above-below);
    return vec4f(here,tangent.y,-tangent.x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
