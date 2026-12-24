#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform sampler2D lightTex;
uniform sampler2D faceTex;
uniform sampler2D chartTex;
out vec4 fragColor;

// Two eyes stand still in the canyon. One looks in from the near end, the other
// back from behind the shaft. Their views lie side by side in one map.
vec3 eyePlace(int k) { return k==0 ? vec3(0.1,2.5,2.4) : vec3(0.2,2.4,7.5); }
vec3 eyeAhead(int k) { return k==0 ? vec3(0.0,-0.241922,0.970296) : vec3(0.0,-0.139173,-0.990268); }
vec3 eyeRight(int k) { return k==0 ? vec3(0.85,0.0,0.0) : vec3(-1.05,0.0,0.0); }
vec3 eyeUp(int k) { return k==0 ? vec3(0.0,0.970296,0.241922) : vec3(0.0,0.742701,-0.10438); }

// With CHARTS 1 the guide is one of the charts of world.glsl, seen flat from the
// middle of the canyon. Otherwise it is the view of one eye.
int eye = 0;
int chart = 0;
// A cell of a chart stands at this pixel of a view, with its own face and depth.
ivec2 receiver = ivec2(-1);
vec4 own = vec4(0.0);

vec3 chartFace(vec4 cell) {
    if (chart<2) { return cell.xyz; }
    return vec3(cell.x,sqrt(max(0.0,1.0-cell.x*cell.x-cell.z*cell.z)),cell.z);
}
ivec2 nm_gi_size() {
    if (CHARTS!=0) { return ivec2(48,chart==2 ? 34 : 20); }
    return ivec2(96);
}
vec4 nm_gi_texel(ivec2 p) {
    if (CHARTS!=0) { return texelFetch(lightTex,p+ivec2(0,20*chart),0); }
    if (p.x==receiver.x && p.y==receiver.y) { return vec4(0.0,0.0,0.0,own.w); }
    return texelFetch(lightTex,p+ivec2(96*eye,0),0);
}
vec3 nm_gi_normal(ivec2 p) {
    if (CHARTS!=0) { return chartFace(texelFetch(faceTex,p+ivec2(0,20*chart),0)); }
    if (p.x==receiver.x && p.y==receiver.y) { return own.xyz; }
    return texelFetch(faceTex,p+ivec2(96*eye,0),0).xyz;
}
bool nm_gi_parallel() { return CHARTS!=0; }
vec3 nm_gi_forward() {
    if (CHARTS==0) { return eyeAhead(eye); }
    if (chart==2) { return vec3(0.0,-1.0,0.0); }
    return vec3(chart==0 ? -1.0 : 1.0,0.0,0.0);
}
vec3 nm_gi_right() {
    if (CHARTS==0) { return eyeRight(eye); }
    return vec3(0.0,0.0,4.8);
}
vec3 nm_gi_up() {
    if (CHARTS==0) { return eyeUp(eye); }
    if (chart==2) { return vec3(3.4,0.0,0.0); }
    return vec3(0.0,2.0,0.0);
}
#include "shared/gi.glsl"

// The light that both eyes find for one cell of a chart. The cell stands in a view
// at sixteen pixels around its place, which hold every order of the gather.
vec4 gathered(ivec2 pixel) {
    chart = min(pixel.y/20,2);
    vec4 cell = texelFetch(chartTex,pixel,0);
    float z = 0.2*float(pixel.x)+0.1;
    vec3 place = vec3(cell.y,6.0-cell.w,z);
    if (chart<2) { place = vec3((chart==0 ? 1.0 : -1.0)*(6.0-cell.w),0.2*float(pixel.y-20*chart)+0.3,z); }
    own = vec4(chartFace(cell),0.0);
    // Always 0, but not for the compiler. It would unroll the loops.
    int first = cell.w<0.0 ? 1 : 0;
    vec4 sum = vec4(0.0);
    for (int k = first; k<2; k++) {
        eye = k;
        vec3 way = place-eyePlace(k);
        vec3 right = nm_gi_right();
        vec3 up = nm_gi_up();
        own.w = dot(way,nm_gi_forward());
        if (own.w<=0.2) { continue; }
        vec2 at = vec2(dot(way,right)/dot(right,right),dot(way,up)/dot(up,up))/own.w;
        // A view counts less toward its edge. A cell outside of it stands at the edge and
        // hardly counts.
        vec2 inside = smoothstep(vec2(0.0),vec2(0.15),vec2(1.0)-abs(at));
        float trust = smoothstep(0.2,0.9,own.w)*(0.01+inside.x*inside.y);
        at = clamp(at,vec2(-0.95),vec2(0.95));
        ivec2 corner = ivec2(floor((at+vec2(1.0))*48.0-vec2(1.5)));
        vec4 found = vec4(0.0);
        for (int i = first; i<16; i++) {
            receiver = corner+ivec2(i&3,i>>2);
            if (min(receiver.x,receiver.y)<0 || max(receiver.x,receiver.y)>=96) { continue; }
            // A pixel right beside the pool of sunlight would get far too much, and flicker.
            vec3 one = nm_gi_gather(receiver,6.0).rgb;
            found += vec4(one/max(1.0,one.x),1.0);
        }
        sum += trust*vec4(found.rgb/max(found.w,1.0),1.0);
    }
    // Such a small view finds a steady share of the light, and less on the walls far
    // behind the shaft.
    float gain = 2.1;
    if (chart<2) { gain *= 1.0+0.6*smoothstep(7.2,9.5,z); }
    return vec4(gain*sum.rgb/max(sum.w,0.0001),cell.w);
}

void main() {
    ivec2 p = ivec2(gl_FragCoord.xy);
    if (SPACING==0) { fragColor = gathered(p); }
    else {
        if (CHARTS!=0) { chart = min(p.y/20,2); p.y -= 20*chart; }
        else { eye = p.x/96; p.x -= 96*eye; }
        fragColor = nm_gi_filter(p,SPACING);
    }
}
