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
uniform float spines;
uniform float swell;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D crownTex;
out vec4 fragColor;

vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

vec4 skeleton(vec3 normal,float spin) {
    vec2 r = turn(normal.xz,spin);
    float a = 0.0;
    if (dot(r,r)>0.0000001) { a = atan(r.y,r.x); }
    vec2 grid = vec2(a,asin(clamp(normal.y,-1.0,1.0)))*122.2309963+vec2(383.5,191.5);
    grid.y = clamp(grid.y,0.0,382.999);
    vec2 f = fract(grid);
    int i = (int(floor(grid.x))+768)%768;
    int j = (i+1)%768;
    int k = int(grid.y);
    vec4 u = mix(texelFetch(crownTex,ivec2(i,k),0),texelFetch(crownTex,ivec2(j,k),0),f.x);
    vec4 v = mix(texelFetch(crownTex,ivec2(i,k+1),0),texelFetch(crownTex,ivec2(j,k+1),0),f.x);
    return mix(u,v,f.y);
}
float spinOf(float group,float layer) {
    float side = 2.0*step(0.25,fract(0.5*group))-1.0;
    float phase = 6.28318531*fract(time);
    float spin = side*phase;
    if (layer<0.8) { spin = -spin+1.97; }
    if (layer<0.5) { spin = 2.0*side*phase-1.27; }
    return spin+0.713*group;
}
vec3 inverseRay(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.0000001));
}
vec3 trace(vec3 eye, vec3 ray, float limit, float footprint) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = inverseRay(ray);
    bool offshore = texelFetch(poseTex,ivec2(1,384),0).w>0.0;
    for (int g = 0; g < 28; g++) {
        if (g==12 && !offshore) { break; }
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
            vec4 u = texelFetch(poseTex,ivec2(1,i),0);
            vec4 v = texelFetch(poseTex,ivec2(2,i),0);
            vec4 w = texelFetch(poseTex,ivec2(3,i),0);
            vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            vec3 extent = vec3(u.w,v.w,w.w);
            vec3 a = o/extent;
            vec3 b = d/extent;
            float scale = 1.0/dot(b,b);
            float mid = -dot(a,b)*scale;
            vec3 foot = a+b*mid;
            float r2 = 1.0-dot(foot,foot);
            if (r2 <= 0.0) { continue; }
            float halfT = sqrt(r2*scale);
            float nearT = mid-halfT;
            float farT = mid+halfT;
            if (nearT>=best.x || farT<=0.0) { continue; }
            if (i==int(lo.w)) {
                // Scan the near walls first, then the inside of the far
                // walls. Empty openings leave the ray in free space.
                for (int lane = 0;lane<6;lane++) {
                    float layer = 1.0;
                    if (lane==1 || lane==4) { layer = 0.687; }
                    if (lane==2 || lane==3) { layer = 0.396; }
                    float disc = layer*layer-dot(foot,foot);
                    if (disc<=0.0) { continue; }
                    float side = 2.0*step(2.5,float(lane))-1.0;
                    float z = mid+side*sqrt(disc*scale);
                    if (z<=0.0 || z>=best.x) { continue; }
                    vec3 point = normalize(rel+ray*z);
                    float spin = spinOf(float(g),layer);
                    vec4 lattice = skeleton(point,spin);
                    float edge = (layer-1.0)*0.0013;
                    edge += min(0.016,footprint*z/max(0.071,extent.x*layer));
                    if (lattice.x<edge) {
                        best = vec3(z,float(i),side*layer);
                        break;
                    }
                }
            } else if (nearT > 0.0 && nearT < min(farT,best.x)) {
                // Intersect the rounded base with a tapered cap. Work
                // around the chord midpoint to retain precision at range.
                vec3 edge = foot-b*halfT;
                float rim = 1.037-0.947*edge.y;
                float enter = nearT;
                if (dot(edge.xz,edge.xz)>rim*rim) {
                    vec3 stride = 2.0*halfT*b;
                    float tilt = 0.947*stride.y;
                    float qa = dot(stride.xz,stride.xz)-tilt*tilt;
                    float qb = dot(edge.xz,stride.xz)+rim*tilt;
                    float qc = dot(edge.xz,edge.xz)-rim*rim;
                    float root = qb*qb-qa*qc;
                    if (root<=0.0) { continue; }
                    float den = sqrt(root)-qb;
                    if (den<=qc) { continue; }
                    enter += 2.0*halfT*(qc/den);
                }
                if (enter<best.x) { best = vec3(enter,float(i),farT-enter); }
            } else if (offshore && nearT<=0.0 && farT>0.0) {
                // Starting inside a quill's rounded envelope, clip the remaining
                // chord to its tapered tip from whichever end is outside.
                vec3 stepRay = b*farT;
                vec3 endPoint = a+stepRay;
                bool inside = dot(a.xz,a.xz)<=(1.037-0.947*a.y)*(1.037-0.947*a.y);
                vec3 tipPoint = a;
                if (inside) {
                    tipPoint = endPoint;
                    stepRay = -stepRay;
                }
                float cap = 1.037-0.947*tipPoint.y;
                float c0 = dot(tipPoint.xz,tipPoint.xz)-cap*cap;
                float atT = farT;
                if (c0>0.0) {
                    float slope = 0.947*stepRay.y;
                    float c2 = dot(stepRay.xz,stepRay.xz)-slope*slope;
                    float c1 = dot(tipPoint.xz,stepRay.xz)+cap*slope;
                    float disc = c1*c1-c2*c0;
                    if (disc<=0.0) { continue; }
                    float den = sqrt(disc)-c1;
                    if (den<=c0) { continue; }
                    atT = farT*c0/den;
                    if (inside) { atT = farT-atT; }
                }
                if (atT>0.0 && atT<best.x) { best = vec3(atT,float(i),farT-atT); }
            }
        }
    }
    return best;
}
vec3 sun() { return normalize(vec3(0.23,0.24,1.0)); }
// Parallel solar rays through an orthographic slice shared by surfaces and mist.
vec4 draw(vec2 pixel) {
    vec3 axis = sun()/sun().z;
    vec3 start = vec3((pixel-vec2(320.0,128.0))*0.077,0.0)+axis*142.0;
    float stopAt = 150.0;
    if (texelFetch(poseTex,ivec2(1,384),0).w>0.0) { stopAt = 201.0; }
    vec3 hit = trace(start,-axis,stopAt,0.0);
    return vec4(142.0-hit.x,hit.z,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
