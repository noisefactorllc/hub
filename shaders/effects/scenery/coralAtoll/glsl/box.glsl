#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
uniform sampler2D rootTex;
uniform sampler2D stemTex;
out vec4 fragColor;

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

float bend(float z) {
    float p = z*0.3490658504;
    return 0.303*sin(p)+0.188*cos(2.0*p+1.34)+0.043*sin(5.0*p);
}
vec3 rail() {
    float z = 18.0*fract(travel);
    return vec3(bend(z)+(drift-0.5)*0.93,1.837+1.13*(altitude-0.5),z);
}
vec3 camera() {
    if (!rigChanged()) { return rail(); }
    return rigOrigin(rail(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.32);
}

// Conservative angular rectangles for each spray and its parent colony.
vec4 draw(vec2 pixel) {
    int i = int(pixel.y);
    int bank = i/96;
    i = i%96;
    int arm = int(pixel.x);
    vec3 eye = camera();
    vec4 lohi = vec4(90.0,90.0,-90.0,-90.0);
    if (bank>0 && !rigChanged()) { return lohi; }
    eye.z += 18.0*float(bank);
    vec3 right = rigDirection(vec3(1.0,0.0,0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
    vec3 up = rigDirection(vec3(0.0,1.0,0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
    vec3 forward = rigDirection(vec3(0.0,0.0,1.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
    vec4 gene = texelFetch(rootTex,ivec2(1,i),0);
    for (int j = 0; j<8; j++) {
        int ix = 16*arm+2*j;
        vec4 a = texelFetch(stemTex,ivec2(ix,i),0);
        vec3 b = texelFetch(stemTex,ivec2(ix+1,i),0).xyz;
        vec3 r = vec3(a.w);
        if (gene.z<0.235 && arm>0) {
            r.y *= 0.22;
            a = vec4(b,a.w);
        }
        vec3 lo = min(a.xyz,b)-r-eye;
        vec3 hi = max(a.xyz,b)+r-eye;
        // Project the swept radius along the camera axes. A branch
        // straddling the near plane can cover either side of the frame.
        if (rigChanged()) {
            vec3 u = a.xyz-eye;
            vec3 v = b-eye;
            vec3 p = vec3(dot(u,right),dot(u,up),dot(u,forward));
            vec3 q = vec3(dot(v,right),dot(v,up),dot(v,forward));
            vec3 ext = vec3(dot(r,abs(right)),dot(r,abs(up)),dot(r,abs(forward)));
            lo = min(p,q)-ext;
            hi = max(p,q)+ext;
            if (hi.z<=0.0) { continue; }
        }
        float z0 = max(0.001,lo.z);
        float z1 = max(0.001,hi.z);
        lohi = vec4(min(lohi.xy,min(lo.xy/z0,lo.xy/z1)),max(lohi.zw,max(hi.xy/z0,hi.xy/z1)));
        if (gene.z<0.394 && arm>0) { break; }
    }
    return lohi;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
