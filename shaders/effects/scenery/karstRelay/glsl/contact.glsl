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
uniform float sag;
uniform float sunrise;
uniform float overgrowth;
uniform float haze;
uniform float enamel;
uniform float swing;
uniform sampler2D karstTex;
uniform sampler2D sideTex;
uniform sampler2D capTex;
uniform sampler2D peakTex;
uniform sampler2D portalTex;
in vec2 v_texCoord;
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
float cycle() { return 6.28318530718*fract(time); }
float lineHeight(float z) {
    float x = wrap(z-10.0,48.0)/24.0;
    return (x*x-1.0)*(1.171+0.511*sag);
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

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

vec3 shotEye() {
    float z = 48.0*fract(travel);
    float t = cycle();
    return vec3(-2.137+0.111*sin(3.0*t)+0.191*(approach-0.5),lineHeight(z)-3.041+(altitude-0.5)*1.1,z);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 place = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),5.0);
    place.z = 48.0*fract(place.z/48.0);
    return place;
}
vec3 viewRay(vec2 uv) {
    float t = cycle();
    float tall = 1.0-smoothstep(0.69,1.59,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.157*resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.023*sin(3.0*t+0.431)+0.009*cos(t));
    vec2 yz = turn(vec2(p.y,1.073-0.307*tall),0.103+0.031*sin(2.0*t+0.171)+0.031*tall);
    vec2 xz = turn(vec2(p.x,yz.y),-0.057-0.121*(approach-0.5)-0.071*tall);
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 sun() { return normalize(vec3(-0.311,0.049+0.043*sunrise,1.0)); }
vec4 field(vec2 p) {
    vec2 q = vec2(clamp(p.x*10.66666667+511.5,0.0,1022.99),p.y*10.66666667-0.5);
    vec2 f = fract(q);
    int k = int(q.x);
    int m = int(floor(q.y)) & 511;
    int n = (m+1) & 511;
    vec4 a = mix(texelFetch(karstTex,ivec2(k,m),0),texelFetch(karstTex,ivec2(k+1,m),0),f.x);
    vec4 b = mix(texelFetch(karstTex,ivec2(k,n),0),texelFetch(karstTex,ivec2(k+1,n),0),f.x);
    return mix(a,b,f.y);
}
float rock(vec3 p) {
    vec2 h = field(p.xz).xy;
    return max(h.x+taper(p.y)+bedJoint(bedding(p)),p.y-h.y);
}
// A ray crosses a bilinear patch as a quadratic. Keep the entering
// root even when a ray starts in the opposite half of a saddle.
float entering(float a, float b, float c) {
    float det = b*b-4.0*a*c;
    if (det<0.0) { return 131.0; }
    float s = sqrt(det);
    if (b<0.0) { return 2.0*c/max(0.000000001,s-b); }
    if (a< -0.000000001) { return (-b-s)/(2.0*a); }
    return 131.0;
}
float trace(vec3 eye, vec3 ray) {
    float d = 0.19;
    // A camera outside the rock volume can see into it. Advance to the
    // entering plane before testing cells, including on near-parallel rays.
    if (eye.y>10.0) {
        if (ray.y>=0.0) { return 117.0; }
        d = max(d,(10.0-eye.y)/ray.y+0.00002);
    } else if (eye.y< -41.0) {
        if (ray.y<=0.0) { return 117.0; }
        d = max(d,(-41.0-eye.y)/ray.y+0.00002);
    }
    if (abs(eye.x)>47.91) {
        float inward = -sign(eye.x)*ray.x;
        if (inward<=0.0) { return 117.0; }
        d = max(d,(abs(eye.x)-47.91)/inward+0.00002);
    }
    // Match the portal's axis and sign. Steep and out-of-bin rays
    // enter the same field directly without a coarse distance hint.
    bool across = abs(viewMatrix[0].z)>abs(viewMatrix[2].z);
    float heading = viewMatrix[2].z;
    vec3 bundle = ray;
    if (across) {
        bundle = ray.zyx;
        heading = -viewMatrix[0].z;
    }
    if (heading<0.0) { bundle.z = -bundle.z; }
    if (bundle.z>0.01) {
        vec2 bin = (bundle.xy/bundle.z+vec2(1.75,1.25))*64.0;
        if (min(bin.x,bin.y)>=0.0 && bin.x<224.0 && bin.y<160.0) {
            d = max(d,texelFetch(portalTex,ivec2(bin),0).x/bundle.z);
        }
    }
    vec2 edges = step(vec2(0.0),ray.xz);
    vec2 v = ray.xz*10.66666667;
    vec2 inv = vec2(1.0)/max(vec2(0.0000001),abs(v));
    vec2 grade = vec2(0.0171,1.0);
    vec2 polarity = vec2(1.0,-1.0);
    float rate = bedding(ray);
    float rateInv = 1.0/max(0.0000001,abs(rate));
    // Clip empty volumes against conservative bounds at two resolutions.
    for (int k = 0; k<1408; k++) {
        vec3 p = eye+d*ray;
        if (d>=88.0 || p.y< -41.0 || p.y>10.0 || abs(p.x)>47.91) { break; }
        vec2 uv = p.xz*10.66666667-vec2(0.5);
        vec2 lower = mix(ceil(uv)-vec2(1.0),floor(uv),edges);
        ivec2 cell = ivec2(lower);
        cell.x += 512;
        cell.y = cell.y & 511;
        vec2 offsets = vec2(taper(p.y),p.y);
        vec2 next = abs((floor(lower/32.0)+edges)*32.0-uv)*inv;
        float span = min(next.x,next.y);
        vec2 low = offsets+grade*(span*min(ray.y,0.0));
        vec2 peak = texelFetch(peakTex,cell/32,0).xy;
        if (low.x>peak.x || low.y>peak.y) {
            d += span+0.000011;
            continue;
        }
        next = abs((floor(lower*0.125)+edges)*8.0-uv)*inv;
        span = min(next.x,next.y);
        low = offsets+grade*(span*min(ray.y,0.0));
        peak = texelFetch(capTex,cell/8,0).xy;
        if (low.x>peak.x || low.y>peak.y) {
            d += span+0.000011;
            continue;
        }
        vec2 uv0 = (eye.xz-(lower+vec2(0.5))*0.09375+d*ray.xz)*10.66666667;
        next = abs(edges-uv0)*inv;
        span = min(next.x,next.y);
        // Split at the lip and the apex of each inclined bedding joint.
        // Both rock constraints remain quadratic within a segment.
        float layer = bedding(p);
        float start = bedJoint(layer);
        float f = fract(layer*(2.0*step(0.0,rate)-1.0));
        float kink = 0.5-0.107/0.671;
        float limit = 1.0+kink;
        if (f<kink) { limit = kink; }
        else if (f<0.5) { limit = 0.5; }
        else if (f<1.0-kink) { limit = 1.0-kink; }
        span = min(span,(limit-f)*rateInv);
        float slope = (bedJoint(layer+rate*span)-start)/max(0.0000001,span);
        offsets.x += start;
        vec4 row = texelFetch(sideTex,cell,0);
        vec4 head = texelFetch(sideTex,ivec2(cell.x,(cell.y+1) & 511),0);
        vec2 dx = row.zw-row.xy;
        vec2 dz = head.xy-row.xy;
        vec2 twist = head.zw-head.xy-dx;
        vec2 a = polarity*twist*(v.x*v.y);
        vec2 b = grade*ray.y+polarity*(dx*v.x+dz*v.y+twist*(uv0.x*v.y+uv0.y*v.x));
        b.x += slope;
        vec2 c = offsets+polarity*(row.xy+dx*uv0.x+dz*uv0.y+twist*(uv0.x*uv0.y));
        if (max(c.x,c.y)<=0.0) { return d; }
        float t = entering(a.x,b.x,c.x);
        float u = entering(a.y,b.y,c.y);
        float hit = 131.0;
        if (t>=0.0 && t<=span && (a.y*t+b.y)*t+c.y<=0.0) { hit = t; }
        if (u>=0.0 && u<=span && (a.x*u+b.x)*u+c.x<=0.0) { hit = min(hit,u); }
        if (hit<88.0 && hit<=span) { return d+hit; }
        d += span+0.000011;
    }
    return 117.0;
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float d = trace(eye,ray);
    if (d>=88.0) { return vec4(0.0,1.0,0.0,117.0); }
    vec3 p = eye+d*ray;
    vec3 h = vec3(0.023+0.0013*d,0.0,0.0);
    vec3 a = vec3(rock(p+h),rock(p+h.yxy),rock(p+h.yyx));
    vec3 b = vec3(rock(p-h),rock(p-h.yxy),rock(p-h.yyx));
    return vec4(normalize(a-b+vec3(0.000001)),d);
}

void main() { fragColor = draw(v_texCoord); }
