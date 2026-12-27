#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float sag;
uniform float sunrise;
uniform float overgrowth;
uniform float haze;
uniform float enamel;
uniform float swing;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}
float wrap(float v, float per) { return per*fract(v/per+0.5)-0.5*per; }
float bell(float v) { return exp(-v*v); }
float taper(float y) { return 0.0171*(y+13.0); }
float bedJoint(float layer) {
    return max(0.0,0.107-0.671*abs(fract(layer)-0.5));
}
float bedding(vec3 p) { return 0.431*p.y+0.079*p.x; }
// The summits, cliff gardens and way stations share these coordinates.
vec4 summit(int k) {
    if (k==0) { return vec4(-11.113,10.671,4.017,-1.937); }
    if (k==1) { return vec4(-11.31,18.79,2.317,-12.791); }
    if (k==2) { return vec4(-14.63,26.5,2.17,-13.7); }
    if (k==3) { return vec4(-17.8,39.2,3.35,-16.2); }
    if (k==4) { return vec4(12.731,17.2,2.57,-16.8); }
    if (k==5) { return vec4(10.91,39.97,3.171,-7.291); }
    if (k==6) { return vec4(9.8,43.2,2.55,-11.4); }
    if (k==7) { return vec4(3.41,6.8,1.93,-22.9); }
    if (k==8) { return vec4(-3.8,28.8,1.85,-18.2); }
    return vec4(0.0,34.0,3.85,-13.631);
}
// Lay out a repeating valley. Store the signed radius of each column,
// its crown height, and two scales of erosion at the same horizontal point.
vec2 crag(vec2 p, vec2 axis, float w, float h, vec2 prev) {
    vec2 v = p-axis;
    v.y -= 48.0*floor(v.y/48.0+0.5);
    vec2 local = v/max(w,0.001);
    float d = length(v)-w;
    float flute = max(abs(local.x+0.161*local.y),abs(local.y-0.117*local.x))-0.91;
    d = mix(d,max(d,flute*w),0.431);
    if (d < prev.x) { return vec2(d,h); }
    return prev;
}
vec4 draw(vec2 pixel) {
    vec2 p = (pixel - vec2(512.0, 0.0)) * 0.09375;
    vec2 s = vec2(71.0, -43.0);
    float side = mix(-1.0, 1.0, step(0.0, p.x));
    float row = floor(p.y / 12.0);
    float lane = max(0.0, floor((abs(p.x) - 13.5) / 9.5));
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            float u = lane + float(i);
            if (u < 0.0) { continue; }
            float v = row + float(j);
            float id = 4.0 * fract(v * 0.25);
            vec2 k = vec2((1.0 + u) * side, id);
            float x = 16.5 + 9.5 * u + 5.4 * hashCell(ivec2(k));
            float z = (0.20 + hashCell(ivec2(k + vec2(5.0))) * 0.54 + v) * 12.0;
            float h = -27.5 + 24.5 * hashCell(ivec2(k + vec2(13.0))) + u * 1.65;
            float w = 1.65 + 2.35 * hashCell(ivec2(k + vec2(131.0)));
            s = crag(p, vec2(x * side, z), w, h, s);
        }
    }
    for (int k = 0; k<10; k++) {
        vec4 a = summit(k);
        s = crag(p,a.xy,a.z,a.w,s);
    }
    // Slender satellite stacks break up the broad foot of each ridge.
    s = crag(p,vec2(-6.71,38.71),1.31,-17.71,s);
    s = crag(p,vec2(-9.371,35.11),1.771,-13.71,s);
    s = crag(p,vec2(4.81,31.31),1.131,-14.831,s);
    s = crag(p,vec2(5.917,33.37),1.417,-16.79,s);
    s = crag(p,vec2(9.131,27.61),1.391,-12.71,s);
    s = crag(p,vec2(-7.77,25.13),1.93,-16.27,s);
    s = crag(p,vec2(-6.171,23.19),1.031,-17.63,s);
    s = crag(p,vec2(7.41,13.11),1.471,-17.79,s);
    s = crag(p,vec2(4.19,17.81),1.071,-18.97,s);
    vec2 q = p;
    q.y = abs(q.y - 24.0);
    q.x += 0.41 * q.y;
    float grit = fbm(q * 2.45);
    float lobe = fbm(q * 0.58 + vec2(17.0));
    float channel = abs(fbm(q*vec2(0.73,1.79))-0.49);
    float d = s.x+0.691*bell(channel*14.17) + (1.51 + 0.43 * overgrowth) * (lobe - 0.51) + 0.85 * (grit - 0.511);
    float h = s.y + 3.531*(lobe-0.491)+1.361*(grit-0.517)-0.37*max(0.0,s.x+0.55);
    float rib = smoothstep(0.43,0.56,lobe+0.21*(grit-0.5));
    h += 0.931*(rib-0.53)-0.371*bell(channel*17.1);
    float shoulder = bell((s.x+0.27)*0.891);
    d += 0.231*shoulder*(grit-0.617);
    float pillar = length(vec2(p.x-summit(0).x,wrap(p.y-summit(0).y,48.0)));
    h -= (1.0-smoothstep(4.7,6.73,pillar))*max(0.0,0.691*(abs(p.x-summit(0).x)-1.27)+0.71*(q.y-14.131));
    float flank = (1.0-smoothstep(3.79,5.91,pillar))*smoothstep(2.57,4.91,pillar);
    float incision = smoothstep(0.23,0.71,lobe+0.53*(grit-0.571));
    h -= flank*(0.47+1.13*incision);
    d += 0.177*flank-0.431*shoulder;
    vec2 base = p-summit(9).xy;
    float apron = 1.0 - smoothstep(1.71, 3.85, length(base));
    float pad = 1.0 - smoothstep(0.491, 1.871, length(p-summit(5).xy));
    h = mix(h, -13.141 + 0.11 * grit, apron);
    h = mix(h, summit(5).w+0.101 + 0.09 * grit, pad);
    return vec4(d, h, grit, lobe);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
