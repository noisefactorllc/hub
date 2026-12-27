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
uniform float weathering;
uniform float rain;
uniform float focus;
uniform float lamps;
uniform highp sampler2D rigTex;
out vec4 fragColor;

float cycle() { return fract(time)*6.28318530718; }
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

vec3 authoredEye() {
    float t = cycle();
    return vec3(0.351+0.537*(travel-0.5),0.871+0.319*(altitude-0.5)+0.027*sin(4.0*t),2.117*(approach-0.5)+0.231*sin(2.0*t));
}
vec3 camera() {
    vec3 origin = authoredEye();
    if (!rigChanged()) { return origin; }
    vec3 pos = rigOrigin(origin,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),12.0);
    // Follow the graving dock when low. The side tracks rise past the
    // hull and the crane rail to carry the camera over the quay.
    float clearance = max(0.0,0.46-pos.y);
    pos.y += clearance*clearance/(clearance+0.23);
    float basin = smoothstep(-18.0,-8.0,pos.z)*(1.0-smoothstep(62.0,83.0,pos.z));
    float port = smoothstep(1.18,5.7,-pos.x);
    float hull = smoothstep(1.03,4.5,pos.x)*(1.0-smoothstep(12.0,21.0,pos.x));
    float quay = smoothstep(10.0,16.5,pos.x);
    float lift = max(11.63*port,max(14.77*hull,9.27*quay));
    lift *= 1.0-smoothstep(28.0,61.0,abs(pos.x));
    float height = basin*lift;
    float climb = max(0.0,height+0.9-pos.y);
    pos.y += smoothstep(0.0,1.21,height)*climb*climb/(0.81+climb);
    // A rising lateral track skims the curved plating before clearing
    // the hatch coamings. Keep the eye outside the metal on the way up.
    float side = 0.657+0.041*(pos.y-7.919)*(pos.y-7.919)+0.00141*(pos.z-22.51)*(pos.z-22.51);
    float approachEdge = smoothstep(-10.7,-4.0,pos.z)*(1.0-smoothstep(61.0,67.0,pos.z));
    float rail = smoothstep(0.03,0.71,hull)*(1.0-smoothstep(12.97,14.53,pos.y));
    float drift = max(0.0,pos.x-side+0.211);
    pos.x -= rail*approachEdge*drift*drift/(0.087+drift);
    return pos;
}
// Each tree has a direction atlas for the real eye and another for the
// reflected eye. Pack the signed X, Y and Z face pairs side by side.
vec4 draw(vec2 pixel) {
    int tree = int(pixel.x)/56;
    int tileX = int(pixel.x)-56*tree;
    int face = min(tileX/18,2);
    int side = int(pixel.y)/23;
    float span = 18.0;
    if (face==2) { span = 20.0; }
    vec3 eye = camera();
    if (side>=2) { eye.y = -eye.y; }
    vec2 tile = vec2(float(tileX-18*face),float(int(pixel.y)-23*side));
    vec2 size = vec2(span,23.0);
    vec2 lo = 2.0*tile/size-vec2(1.0);
    vec2 hi = 2.0*(tile+vec2(1.0))/size-vec2(1.0);
    vec2 l = sqrt(vec2(1.0)+lo*lo);
    vec2 h = sqrt(vec2(1.0)+hi*hi);
    vec4 words = vec4(0.0);
    for (int lane = 0; lane < 4; lane++) {
        uint mask = 0u;
        for (int j = 0; j < 20; j++) {
            int k = 20*lane+j;
            vec4 a = texelFetch(rigTex,ivec2(k,2*tree),0);
            vec4 b = texelFetch(rigTex,ivec2(k,2*tree+1),0);
            a -= vec4(eye,0.0);
            b -= vec4(eye,0.0);
            if (face==0) { a = a.zyxw; b = b.zyxw; }
            if (face==1) { a = a.xzyw; b = b.xzyw; }
            if (side%2==1) { a.z = -a.z; b.z = -b.z; }
            // Expand each half-space by the cable radius and the maximum
            // pixel filter. Keep segments straddling the eye or waterline.
            float radius = max(a.w,b.w)+0.081;
            if (max(a.z,b.z)+radius<=0.0) { continue; }
            vec2 nearL = max(a.xy-a.z*lo,b.xy-b.z*lo)+l*radius;
            vec2 nearR = max(a.z*hi-a.xy,b.z*hi-b.xy)+h*radius;
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))>=0.0) {
                mask = mask | (1u<<uint(j));
            }
        }
        words[lane] = float(mask);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
