#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float breath;
uniform float curl;
uniform highp sampler2D poseTex;
uniform highp sampler2D boundsTex;
out vec4 fragColor;

vec3 sun() { return normalize(vec3(1.213,0.396,1.0)); }
vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = vec3(1.0)/(ray+vec3(1e-8));
    for (int g = 0; g < 28; g++) {
        vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
        vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
        vec3 t0g = (lo.xyz-eye)*inv;
        vec3 t1g = (hi.xyz-eye)*inv;
        vec3 entry = min(t0g,t1g);
        vec3 exitT = max(t0g,t1g);
        float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (int i = int(lo.w); i < int(hi.w); i++) {

            // A swept sphere with linearly changing radius. Intersect the
            // tangent cone between its end caps and both spherical joints.
            vec4 startP = texelFetch(poseTex,ivec2(0,i),0);
            vec4 endP = texelFetch(poseTex,ivec2(1,i),0);
            vec4 basis = texelFetch(poseTex,ivec2(2,i),0);
            vec3 o = eye-startP.xyz;
            float len = abs(basis.w);
            float k = (startP.w-endP.w)/len;
            float axial = dot(o,basis.xyz);
            float proj = dot(ray,basis.xyz);
            float rel = dot(o,ray);
            float rem = dot(o,o);
            float ortho = 1.0-k*k;
            float a = ortho-proj*proj;
            float b = ortho*rel+proj*(k*startP.w-axial);
            float c = ortho*rem-axial*axial+2.0*k*startP.w*axial-startP.w*startP.w;
            float disc = b*b-a*c;
            if (disc>0.0 && abs(a)>0.0000001) {
                float at = (-b-sqrt(disc))/a;
                float h = axial+at*proj;
                if (h>=k*startP.w && h<=len+k*endP.w && at>0.0 && at<best.x) {
                    best = vec3(at,float(i),sqrt(disc));
                }
            }
            float r = rel*rel-rem+startP.w*startP.w;
            if (r>0.0) {
                float t = -rel-sqrt(r);
                if (t>0.0 && t<best.x) { best = vec3(t,float(i),sqrt(r)); }
            }
            // Assign shared joints to the next segment's initial sphere,
            // including the transverse connector back to the first rib.
            // Preserve an enlarged cap when the taper had to be limited.
            vec3 tail = eye-endP.xyz;
            float u = dot(tail,ray);
            float v = u*u-dot(tail,tail)+endP.w*endP.w;
            if (v>0.0 && basis.w>0.0) {
                float t = -u-sqrt(v);
                if (t>0.0 && t<best.x) { best = vec3(t,float(i),sqrt(v)); }
            }
        }
    }
    return best;
}

vec4 draw(vec2 pixel) {
    vec3 axis = sun()/sun().z;
    vec3 start = vec3((pixel-vec2(458.0,171.0))*0.091,0.0)+axis*41.0;
    vec3 hit = trace(start,-sun(),69.0);
    if (hit.y<0.0) { return vec4(-12.0,0.0,0.0,1.0); }
    return vec4(41.0-hit.x*sun().z,hit.z,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
