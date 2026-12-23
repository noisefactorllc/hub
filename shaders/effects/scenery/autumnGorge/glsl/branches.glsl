#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float rapids;
uniform float maple;
uniform float mist;
uniform float sunbeams;
uniform float leaves;
uniform float warmth;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 36.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}
float gorgeX(float z) {
    float a = z*TAU/PERIOD_Z;
    return 0.71*sin(a)-0.36*cos(2.0*a+0.35)+0.13*cos(4.0*a);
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

vec3 boat() {
    float z = fract(travel)*PERIOD_Z;
    float t = TAU*fract(time);
    return vec3(gorgeX(z)+1.15*(sat(drift)-0.5)+0.091*sin(t),1.08+0.045*cos(2.0*t),z);
}

mat3 gorgeAxes() {
    vec3 eye = boat();
    vec3 aim = vec3(gorgeX(eye.z+13.5),1.43,eye.z+13.5);
    vec3 front = normalize(aim-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),front));
    return mat3(right,cross(front,right),front);
}

vec3 gorgeEye() {
    vec3 eye = boat();
    if (rigChanged()) {
        mat3 axes = gorgeAxes();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.12);
    }
    return eye;
}

mat3 gorgeFrame() {
    mat3 a = gorgeAxes();
    return mat3(rigDirection(a[0],a[0],a[1],a[2]),rigDirection(a[1],a[0],a[1],a[2]),rigDirection(a[2],a[0],a[1],a[2]));
}


// Every fork inherits its parent's end point, bend and taper. Keep the
// coordinates unwrapped across the loop so no limb stretches over the seam.
vec4 draw(vec2 pixel) {
    int id = int(pixel.x);
    int slot = id%64;
    int station = id/128-2;
    float side = 2.0*float((id/64)%2)-1.0;
    float cell = floor(boat().z/3.0)+float(station);
    // Keep the same periodic stations when the view turns upstream.
    if (rigChanged()) {
        float lookBack = 4.5*(1.0-clamp(gorgeFrame()[2].z*1.06,-1.0,1.0));
        cell = floor(gorgeEye().z/3.0-lookBack)+float(station);
    }
    vec2 key = vec2(wrapMod(cell,12.0),side);
    float a = hash21(ivec2(floor((key)*vec2(71.0,83.0)+vec2(4.0,3.0))));
    float b = hash21(ivec2(floor((key+vec2(0.0,8.0))*vec2(71.0,83.0)+vec2(4.0,3.0))));
    float c = hash21(ivec2(floor((key+vec2(3.0,2.0))*vec2(71.0,83.0)+vec2(4.0,3.0))));
    float z = 3.0*cell+0.28+2.43*a;
    float rootX = gorgeX(z)+side*(3.55+0.62*b);
    float rise = 0.51+0.43*b+0.91*c;
    vec3 root = vec3(rootX,0.065,z);
    vec3 bend = root+vec3(-side*0.33,1.52+rise,0.52*a-0.21);
    vec3 hub = bend+vec3(side*(0.27-0.88*c),0.86+0.32*b,0.52*c-0.19);
    vec3 start = root;
    vec3 end = bend;
    float r0 = 0.23+0.077*a;
    float r1 = 0.145;
    if (slot==1) {
        start = bend;
        end = hub;
        r0 = 0.155;
        r1 = 0.105;
    } else if (slot==2) {
        start = mix(root,bend,0.61);
        end = root+vec3(-side*(0.18+0.38*c),-0.079,-0.73);
        r0 = 0.081;
        r1 = 0.023;
    } else if (slot>=4) {
        int groupId = slot-4;
        if (slot>=8) { groupId = (slot-8)/2; }
        if (slot>=16) { groupId = (slot-16)/4; }
        if (slot>=32) { groupId = (slot-32)/8; }
        float f = float(groupId);
        float phi = (f-1.39)*1.27+0.83*(a-0.5);
        vec2 seed = key+vec2(3.09*f);
        float j = hash21(ivec2(floor((seed+vec2(4.7))*vec2(71.0,83.0)+vec2(4.0,3.0))));
        vec3 axis = vec3(-side*cos(phi),0.08+0.93*j,sin(phi));
        start = hub;
        if (groupId==0 || groupId==2) { start = bend; }
        end = start+axis*(0.67+0.56*b);
        r0 = 0.078+0.021*j;
        r1 = 0.047;
        for (int k = 0; k<3; k++) {
            if (slot<(8<<uint(k))) { break; }
            int bit = (slot>>uint(2-k))%2;
            if (slot<32) { bit = (slot>>uint(1-min(k,1)))%2; }
            if (slot<16) { bit = slot%2; }
            float m = 2.0*float(bit)-1.0;
            seed += vec2(17.3+7.2*m,3.4*m);
            j = hash21(ivec2(floor((seed)*vec2(71.0,83.0)+vec2(4.0,3.0))));
            phi += m*(0.38+0.72*j);
            float pitch = 0.69*axis.y+0.73*(j-0.62);
            axis = vec3(-side*cos(phi),pitch,sin(phi));
            start = end;
            end = start+axis*(0.634-0.127*float(k))*(0.72+0.51*j);
            r0 = r1;
            r1 *= 0.54;
        }
    }
    // A low, pendulous fork grows down the bank beside the exposed roots.
    if (slot==3) {
        start = mix(root,bend,0.67);
        end = start+vec3(-side*(0.57+0.52*c),0.085+0.38*b,0.61*a-0.35);
        r0 = 0.057;
        r1 = 0.014;
    }
    if (pixel.y<1.0) { return vec4(start,r0); }
    return vec4(end,r1);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
