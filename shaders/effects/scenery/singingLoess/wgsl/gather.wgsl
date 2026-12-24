// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    suspension: f32,
    striation: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var lightTex: texture_2d<f32>;
@group(0) @binding(2) var faceTex: texture_2d<f32>;
@group(0) @binding(3) var chartTex: texture_2d<f32>;

// Two eyes stand still in the canyon. One looks in from the near end, the other
// back from behind the shaft. Their views lie side by side in one map.
fn eyePlace(k: i32) -> vec3f { return select(vec3f(0.2,2.4,7.5),vec3f(0.1,2.5,2.4),k==0); }
fn eyeAhead(k: i32) -> vec3f { return select(vec3f(0.0,-0.139173,-0.990268),vec3f(0.0,-0.241922,0.970296),k==0); }
fn eyeRight(k: i32) -> vec3f { return select(vec3f(-1.05,0.0,0.0),vec3f(0.85,0.0,0.0),k==0); }
fn eyeUp(k: i32) -> vec3f { return select(vec3f(0.0,0.742701,-0.10438),vec3f(0.0,0.970296,0.241922),k==0); }

// With CHARTS 1 the guide is one of the charts of world.wgsl, seen flat from the
// middle of the canyon. Otherwise it is the view of one eye.
var<private> eye: i32 = 0;
var<private> chart: i32 = 0;
// A cell of a chart stands at this pixel of a view, with its own face and depth.
var<private> receiver: vec2i = vec2i(-1);
var<private> own: vec4f = vec4f(0.0);

fn chartFace(cell: vec4f) -> vec3f {
    if (chart<2) { return cell.xyz; }
    return vec3f(cell.x,sqrt(max(0.0,1.0-cell.x*cell.x-cell.z*cell.z)),cell.z);
}
fn nm_gi_size() -> vec2i {
    if (CHARTS!=0) { return vec2i(48,select(20,34,chart==2)); }
    return vec2i(96);
}
fn nm_gi_texel(p: vec2i) -> vec4f {
    if (CHARTS!=0) { return textureLoad(lightTex,p+vec2i(0,20*chart),0); }
    if (p.x==receiver.x && p.y==receiver.y) { return vec4f(0.0,0.0,0.0,own.w); }
    return textureLoad(lightTex,p+vec2i(96*eye,0),0);
}
fn nm_gi_normal(p: vec2i) -> vec3f {
    if (CHARTS!=0) { return chartFace(textureLoad(faceTex,p+vec2i(0,20*chart),0)); }
    if (p.x==receiver.x && p.y==receiver.y) { return own.xyz; }
    return textureLoad(faceTex,p+vec2i(96*eye,0),0).xyz;
}
fn nm_gi_parallel() -> bool { return CHARTS!=0; }
fn nm_gi_forward() -> vec3f {
    if (CHARTS==0) { return eyeAhead(eye); }
    if (chart==2) { return vec3f(0.0,-1.0,0.0); }
    return vec3f(select(1.0,-1.0,chart==0),0.0,0.0);
}
fn nm_gi_right() -> vec3f {
    if (CHARTS==0) { return eyeRight(eye); }
    return vec3f(0.0,0.0,4.8);
}
fn nm_gi_up() -> vec3f {
    if (CHARTS==0) { return eyeUp(eye); }
    if (chart==2) { return vec3f(3.4,0.0,0.0); }
    return vec3f(0.0,2.0,0.0);
}
#include "shared/gi.wgsl"

// The light that both eyes find for one cell of a chart. The cell stands in a view
// at sixteen pixels around its place, which hold every order of the gather.
fn gathered(pixel: vec2i) -> vec4f {
    chart = min(pixel.y/20,2);
    var cell: vec4f = textureLoad(chartTex,pixel,0);
    var z: f32 = 0.2*f32(pixel.x)+0.1;
    var place: vec3f = vec3f(cell.y,6.0-cell.w,z);
    if (chart<2) { place = vec3f(select(-1.0,1.0,chart==0)*(6.0-cell.w),0.2*f32(pixel.y-20*chart)+0.3,z); }
    own = vec4f(chartFace(cell),0.0);
    // Always 0, but not for the compiler. It would unroll the loops.
    var first: i32 = select(0,1,cell.w<0.0);
    var sum: vec4f = vec4f(0.0);
    for (var k: i32 = first; k<2; k++) {
        eye = k;
        var way: vec3f = place-eyePlace(k);
        var right: vec3f = nm_gi_right();
        var up: vec3f = nm_gi_up();
        own.w = dot(way,nm_gi_forward());
        if (own.w<=0.2) { continue; }
        var at: vec2f = vec2f(dot(way,right)/dot(right,right),dot(way,up)/dot(up,up))/own.w;
        // A view counts less toward its edge. A cell outside of it stands at the edge and
        // hardly counts.
        var inside: vec2f = smoothstep(vec2f(0.0),vec2f(0.15),vec2f(1.0)-abs(at));
        var trust: f32 = smoothstep(0.2,0.9,own.w)*(0.01+inside.x*inside.y);
        at = clamp(at,vec2f(-0.95),vec2f(0.95));
        var corner: vec2i = vec2i(floor((at+vec2f(1.0))*48.0-vec2f(1.5)));
        var found: vec4f = vec4f(0.0);
        for (var i: i32 = first; i<16; i++) {
            receiver = corner+vec2i(i&3,i>>2);
            if (min(receiver.x,receiver.y)<0 || max(receiver.x,receiver.y)>=96) { continue; }
            // A pixel right beside the pool of sunlight would get far too much, and flicker.
            var one: vec3f = nm_gi_gather(receiver,6.0).rgb;
            found += vec4f(one/max(1.0,one.x),1.0);
        }
        sum += trust*vec4f(found.rgb/max(found.w,1.0),1.0);
    }
    // Such a small view finds a steady share of the light, and less on the walls far
    // behind the shaft.
    var gain: f32 = 2.1;
    if (chart<2) { gain *= 1.0+0.6*smoothstep(7.2,9.5,z); }
    return vec4f(gain*sum.rgb/max(sum.w,0.0001),cell.w);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    var p: vec2i = vec2i(pos.xy);
    if (SPACING==0) { return gathered(p); }
    if (CHARTS!=0) { chart = min(p.y/20,2); p.y -= 20*chart; }
    else { eye = p.x/96; p.x -= 96*eye; }
    return nm_gi_filter(p,SPACING);
}
