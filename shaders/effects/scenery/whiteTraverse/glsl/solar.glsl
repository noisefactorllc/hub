#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float arc;
uniform float drift;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
out vec4 fragColor;

vec3 sun() { return normalize(vec3(0.771,0.281,1.0)); }

// Clip a ray against opposite faces of one bevelled crystal. Keep
// both distances to estimate the optical path through the plate.
vec2 faces(vec2 span, float p, float v, float h) {
    float a = (-h-p)*v;
    float b = (h-p)*v;
    return vec2(max(span.x,min(a,b)),min(span.y,max(a,b)));
}
vec3 inverseRay(vec3 d) {
    vec3 side = step(vec3(0.0),d)*2.0-vec3(1.0);
    return side/max(abs(d),vec3(0.000001));
}
vec2 facetSpan(vec3 p, vec3 d) {
    vec3 inv = inverseRay(d);
    vec3 a = (-vec3(1.0)-p)*inv;
    vec3 b = (vec3(1.0)-p)*inv;
    vec3 nearV = min(a,b);
    vec3 farV = max(a,b);
    vec2 span = vec2(max(nearV.x,max(nearV.y,nearV.z)),min(farV.x,min(farV.y,farV.z)));
    if (span.x>=span.y) { return span; }
    vec3 slant = inverseRay(vec3(d.x+0.53*d.z,d.x-0.81*d.z,d.y-0.37*d.x+0.21*d.z));
    span = faces(span,p.x+0.53*p.z,slant.x,1.317);
    span = faces(span,p.x-0.81*p.z,slant.y,1.493);
    span = faces(span,p.y-0.37*p.x+0.21*p.z,slant.z,1.279);
    return span;
}
// Clip the quadratic to the finite stem. A ray along the axis can
// leave through the cap, and a ray inside starts on the far root.
vec2 pendantSpan(vec3 o, vec3 d) {
    float shift = -dot(o,d)/max(0.0000001,dot(d,d));
    vec3 p = o+shift*d;
    float r = 0.5+0.5*p.y;
    float a = dot(d.xz,d.xz)-0.25*d.y*d.y;
    float b = dot(p.xz,d.xz)-0.5*r*d.y;
    float c = dot(p.xz,p.xz)-r*r;
    vec2 chord = vec2(-10000.0,10000.0);
    if (abs(d.y)>0.0000001) {
        chord = faces(chord,p.y,1.0/d.y,1.0);
    } else if (abs(p.y)>1.0) { return vec2(0.0); }
    if (abs(a)<0.0000001) {
        if (abs(b)<0.0000001) {
            if (c>0.0) { return vec2(0.0); }
        } else {
            float root = -0.5*c/b;
            if (b>0.0) { chord.y = min(chord.y,root); }
            else { chord.x = max(chord.x,root); }
        }
    } else {
        float disc = b*b-a*c;
        if (disc<0.0 && a>0.0) { return vec2(0.0); }
        if (disc>=0.0) {
            float h = -b-(2.0*step(0.0,b)-1.0)*sqrt(disc);
            float first = h/a;
            float last = -b/a;
            if (abs(h)>0.0000001) { last = c/h; }
            float lo = min(first,last);
            float hi = max(first,last);
            if (a>0.0) { chord = vec2(max(chord.x,lo),min(chord.y,hi)); }
            else if (d.y>0.0) { chord.x = max(chord.x,hi); }
            else { chord.y = min(chord.y,lo); }
        }
    }
    return chord+vec2(shift);
}
vec3 trace(vec3 eye, vec3 ray, float limit, float motion) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = inverseRay(ray);
    for (int g = 0; g < 48; g++) {
        if (g>=20 && motion<=0.0) { break; }
        if (ray.y< -0.99 && (g<11 || (g>=20 && g<29))) { continue; }
        vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
        vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
        vec3 t0g = (lo.xyz-eye)*inv;
        vec3 t1g = (hi.xyz-eye)*inv;
        vec3 entry = min(t0g,t1g);
        vec3 exitT = max(t0g,t1g);
        float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (int i = int(lo.w); i < int(hi.w); i++) {
            vec3 rel = eye-texelFetch(poseTex,ivec2(0,i),0).xyz;
            if (i>=460) { rel.y += 6.917*(1.0-motion); }
            vec4 u = texelFetch(poseTex,ivec2(1,i),0);
            vec4 v = texelFetch(poseTex,ivec2(2,i),0);
            vec4 w = texelFetch(poseTex,ivec2(3,i),0);
            vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            vec3 extent = vec3(u.w,v.w,w.w);
            // Analytic tapered icicle, apex at the lower end.
            vec3 a = o/extent;
            vec3 b = d/extent;
            if (motion>0.0) {
                vec2 chord = vec2(0.0);
                if (i<110 || (i>=200 && i<290)) { chord = pendantSpan(a,b); }
                else { chord = facetSpan(a,b); }
                if (chord.x>=chord.y || chord.y<=0.0001) { continue; }
                float depth = chord.x;
                if (depth<=0.0001) { depth = chord.y; }
                if (depth<best.x) { best = vec3(depth,float(i),chord.y-max(0.0,chord.x)); }
                continue;
            }
            if (i>=110) {
                vec2 chord = facetSpan(a,b);
                if (chord.x>0.0 && chord.x<min(best.x,chord.y)) {
                    best = vec3(chord.x,float(i),chord.y-chord.x);
                }
                continue;
            }
            // Shift to closest axis approach before solving the
            // cone. The two roots can be millimetres apart.
            float middle = -dot(a.xz,b.xz)/max(0.000001,dot(b.xz,b.xz));
            a += middle*b;
            float radius = 0.5+0.5*a.y;
            float aa = dot(b.xz,b.xz)-0.25*b.y*b.y;
            float ab = dot(a.xz,b.xz)-radius*0.5*b.y;
            float det = ab*ab-aa*(dot(a.xz,a.xz)-radius*radius);
            if (det < 0.0 || aa < 0.00001) { continue; }
            float nearT = (-ab-sqrt(det))/aa;
            float farT = nearT+2.0*sqrt(det)/aa;
            if (abs(a.y+nearT*b.y) > 1.0) { continue; }
            nearT += middle;
            farT += middle;
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                best = vec3(nearT,float(i),farT-nearT);
            }
        }
    }
    return best;
}
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

float snowView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float phase = 6.28318530718*fract(time);
    return vec3(1.91*(travel-0.5),1.41+0.46*altitude-0.33*approach,4.2*(approach-0.5));

}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.1);
    eye = clamp(eye,vec3(-11.0,0.7,-17.0),vec3(11.0,26.0,26.0));
    // Follow the inside curve to the open edge, then clear the roof.
    float height = 3.73+0.991*arc;
    float ascent = smoothstep(height-1.49,height-0.27,eye.y);
    float sideRoom = sqrt(max(0.0,(height-0.711)*(height-0.711)-(eye.y-0.531)*(eye.y-0.531)));
    float leftWall = 4.61-0.049*eye.z-8.23*sideRoom/height;
    float apron = smoothstep(-16.91,-14.13,eye.z)*(1.0-smoothstep(13.51,20.97,eye.z));
    float roof = 1.0-smoothstep(9.77,15.91,eye.y);
    float edge = mix(leftWall,10.13,ascent);
    eye.x = mix(eye.x,max(eye.x,edge),apron*roof);
    eye.y = max(eye.y,0.53+0.281*smoothstep(1.4,6.0,abs(eye.x)));
    return eye;
}

// Store candidate intersections beside the solar depths. Each texel
// holds a lossless mask for one tile in the camera's slope plane.
float packTile(vec2 pixel) {
    float motion = snowView();
    if (pixel.y>=320.0 || (motion<=0.0 && (pixel.x>=480.0 || pixel.y>=160.0))) { return 0.0; }
    vec2 position = pixel;
    float hemisphere = 1.0;
    if (position.x>=480.0) { position.x -= 480.0; hemisphere = -1.0; }
    vec2 page = floor(position/vec2(96.0,80.0));
    int base = (int(page.x)+int(page.y)*5)*24;
    if (motion<=0.0 && base>=200) { return 0.0; }
    vec2 tile = floor(position)-page*vec2(96.0,80.0);
    vec2 lo = (tile-vec2(48.0,40.0))*0.03125;
    vec2 hi = lo+vec2(0.03125);
    if (tile.x<0.5) { lo.x = -99.0; }
    if (tile.y<0.5) { lo.y = -99.0; }
    if (tile.x>94.5) { hi.x = 99.0; }
    if (tile.y>78.5) { hi.y = 99.0; }
    if (motion>0.0) {
        lo = tile/vec2(48.0,40.0)-vec2(1.0);
        hi = lo+vec2(1.0)/vec2(48.0,40.0);
    }
    vec3 eye = camera();
    uint mask = 0u;
    for (int j = 0; j < 24; j++) {
        int i = base+j;
        if (motion<=0.0 && i>=200) { break; }
        vec3 c = texelFetch(poseTex,ivec2(0,i),0).xyz-eye;
        vec4 u = texelFetch(poseTex,ivec2(1,i),0);
        vec4 v = texelFetch(poseTex,ivec2(2,i),0);
        vec4 w = texelFetch(poseTex,ivec2(3,i),0);
        vec3 r = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w+vec3(0.002);
        vec2 a = c.xy-lo*c.z+r.xy+abs(lo)*r.z;
        vec2 b = hi*c.z-c.xy+r.xy+abs(hi)*r.z;
        if (motion>0.0) {
            c.z *= hemisphere;
            if (c.z+r.z<0.0) { continue; }
            if (i>=460) { c.y -= 6.917*(1.0-motion); }
            a = (c.xy+r.xy)*(vec2(1.0)-abs(lo))-lo*c.z+abs(lo)*r.z;
            b = hi*c.z-(c.xy-r.xy)*(vec2(1.0)-abs(hi))+abs(hi)*r.z;
        }
        if (min(min(a.x,a.y),min(b.x,b.y)) >= 0.0) {
            mask = mask | (1u<<uint(j));
        }
    }
    return float(mask);
}

// Parallel solar rays through an orthographic slice shared by surfaces and mist.
vec4 draw(vec2 pixel) {
    float motion = snowView();
    vec3 axis = sun()/sun().z;
    vec2 plane = pixel-vec2(480.0,240.0);
    vec3 hit = vec3(150.0,-1.0,0.0);
    if (motion>0.0 || (abs(plane.x)<256.0 && abs(plane.y)<128.0)) {
        vec3 start = vec3(plane*0.077,0.0)+axis*142.0;
        float limit = 150.0;
        if (motion>0.0) { limit = 192.0; }
        hit = trace(start,-axis,limit,motion);
    }
    float roof = 0.0;
    if (pixel.x<312.0 && pixel.y<173.0) {
        vec2 q = (pixel-vec2(156.0,24.0))*0.063;
        vec3 plate = trace(vec3(q.x,2.97,q.y),vec3(0.0,-1.0,0.0),3.0,motion);
        roof = max(0.0,2.97-plate.x);
    }
    if (pixel.x>=312.0 && motion>0.0) {
        vec2 q = (pixel-vec2(636.0,240.0))*0.111;
        if (abs(q.x)<16.91 && q.y> -24.0 && q.y<24.0) {
            vec3 plate = trace(vec3(q.x,6.97,q.y),vec3(0.0,-1.0,0.0),7.0,motion);
            roof = max(0.0,6.97-plate.x);
        }
    }
    return vec4(142.0-hit.x,hit.z,roof,packTile(pixel));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
